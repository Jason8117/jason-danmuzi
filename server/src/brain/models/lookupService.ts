import { LOOKUP_ORGANIZE_PROMPT, LOOKUP_SYSTEM_PROMPT } from "../prompts.js";
import type { SearchFailure, SearchModel } from "./search.js";
import type { FailureReason, ModelLogger, TextModel } from "./types.js";
import { maskPhoneNumbers } from "../../domain/intake.js";
import { LIMIT_REACHED, shapeLookupAnswer, type LookupAnswer } from "../../domain/lookup.js";
import { seoulIso } from "../../domain/seoulTime.js";

// SPEC-INTENT-001 REQ-012..021 (design.md §3.2, §4): one lookup = daily limit → mask → search (next provider on
// failure) → organize (next provider's organize model on failure, never a second search) → deterministic checks.

/** One route item: the provider's search model and its text model for the organize step. */
export interface LookupStep {
  search: SearchModel;
  organize: TextModel;
}

export interface LookupOptions {
  /** LOOKUP_DAILY_LIMIT (OD-6 (A): 200); counts lookups started, aborted ones included (REQ-021). */
  dailyLimit: number;
  log: ModelLogger;
  clock?: () => Date;
  /** Whole lookup budget; the app waits 10 s longer (REQ-012). */
  budgetMs?: number;
  searchAttemptMs?: number;
  /** An organize attempt needs at least this much budget left. */
  minOrganizeMs?: number;
}

export const MAX_SEARCHES = 3;
const QUERY_CHARS = 300;
/** OD-5 (A): the only location that leaves the server. */
export const LOOKUP_LOCATION = { country: "KR", timezone: "Asia/Seoul" } as const;

export class LookupFailed extends Error {
  constructor(readonly reason: SearchFailure | "aborted") {
    super("lookup failed");
  }
}

// @MX:WARN: [AUTO] Each started lookup may already be billed by the provider, even when the client goes away.
// @MX:REASON: The day count is taken before any provider call and never given back (REQ-021, spec I-6, I-12).
export class LookupService {
  private readonly clock: () => Date;
  private readonly budgetMs: number;
  private readonly searchAttemptMs: number;
  private readonly minOrganizeMs: number;
  private day = "";
  private started = 0;

  constructor(
    private readonly steps: readonly LookupStep[],
    private readonly options: LookupOptions,
  ) {
    this.clock = options.clock ?? (() => new Date());
    this.budgetMs = options.budgetMs ?? 40_000;
    this.searchAttemptMs = options.searchAttemptMs ?? 25_000;
    this.minOrganizeMs = options.minOrganizeMs ?? 5_000;
  }

  /** `provider:model` per step, names only. */
  describe(): string[] {
    return this.steps.map((step) => `${step.search.provider}:${step.search.model}`);
  }

  /** Lookups started on today's Seoul date. */
  startedToday(): number {
    return this.today() === this.day ? this.started : 0;
  }

  private today(): string {
    return seoulIso(this.clock()).slice(0, 10);
  }

  /** Answers a lookup, or throws LookupFailed. `signal` is the client going away (app timeout or [그만 찾기]). */
  async lookup(input: { query: string; kind: "lookup" | "answer" }, signal?: AbortSignal): Promise<LookupAnswer> {
    const log = this.options.log;
    const today = this.today();
    if (today !== this.day) {
      this.day = today;
      this.started = 0;
    }
    if (this.started >= this.options.dailyLimit) {
      log.info?.({ op: "lookup", result: "limit", started: this.started }, "Lookup daily limit reached");
      return LIMIT_REACHED;
    }
    const query = Array.from(maskPhoneNumbers(input.query)).slice(0, QUERY_CHARS).join("");
    this.started++;

    const begin = Date.now();
    const budget = AbortSignal.timeout(this.budgetMs);
    const outer = signal ? AbortSignal.any([budget, signal]) : budget;
    let searches = 0;
    let searchesUnknown = 0;
    let lastReason: SearchFailure = "timeout";

    for (let i = 0; i < this.steps.length; i++) {
      const step = this.steps[i]!;
      const remaining = this.budgetMs - (Date.now() - begin);
      if (remaining <= 0 || outer.aborted) break;
      const attempt = AbortSignal.any([AbortSignal.timeout(Math.min(this.searchAttemptMs, remaining)), outer]);
      const found = await step.search.search({ system: LOOKUP_SYSTEM_PROMPT, query, maxSearches: MAX_SEARCHES, location: LOOKUP_LOCATION, signal: attempt });
      if (!found.ok) {
        lastReason = found.reason;
        // An aborted call returns no body, so its searches are unknown; estimate the maximum (REQ-016, design.md §4).
        if (found.reason === "timeout" || attempt.aborted) searchesUnknown += MAX_SEARCHES;
        if (signal?.aborted) break;
        log.warn({ op: "lookup", stage: "search", provider: step.search.provider, model: step.search.model, reason: found.reason }, "Lookup search failed");
        continue;
      }
      searches += found.searchCount;
      if (found.searchCount > MAX_SEARCHES) {
        log.warn({ op: "lookup", stage: "search", provider: step.search.provider, searches: found.searchCount, over: true }, "Lookup searched more than allowed");
      }

      // design.md §4: the organize models from this item on; the search is never repeated.
      let organized: unknown;
      let organizeReason: FailureReason | undefined;
      for (let j = i; j < this.steps.length && organized === undefined; j++) {
        const left = this.budgetMs - (Date.now() - begin);
        if (left < this.minOrganizeMs || outer.aborted) {
          organizeReason = "timeout";
          break;
        }
        const model = this.steps[j]!.organize;
        const sources = shapeLookupAnswer(undefined, found.citations, "", true).sources;
        const answer = await model.completeJson({
          system: LOOKUP_ORGANIZE_PROMPT,
          user: JSON.stringify({ query, kind: input.kind, text: found.text, sources }),
          signal: AbortSignal.any([AbortSignal.timeout(left), outer]),
        });
        if (answer.ok) organized = answer.value;
        else {
          organizeReason = answer.reason;
          log.warn({ op: "lookup", stage: "organize", provider: model.provider, model: model.model, reason: answer.reason }, "Lookup organize failed");
        }
      }
      if (signal?.aborted) break;
      const result = shapeLookupAnswer(organized, found.citations, found.text, found.searchCount > 0);
      log.info?.(
        {
          op: "lookup",
          provider: step.search.provider,
          model: step.search.model,
          ms: Date.now() - begin,
          searches,
          searchesUnknown,
          candidates: result.candidates.length,
          sources: result.sources.length,
          notice: result.notice,
          organized: organized !== undefined,
          ...(organizeReason && organized === undefined && { organizeReason }),
        },
        "Lookup answered",
      );
      return result;
    }

    const aborted = signal?.aborted === true;
    log.warn(
      { op: "lookup", result: aborted ? "aborted" : "failed", reason: aborted ? "aborted" : lastReason, searches, searchesUnknown, ms: Date.now() - begin },
      aborted ? "Lookup aborted by the client" : "Lookup failed",
    );
    throw new LookupFailed(aborted ? "aborted" : lastReason);
  }
}
