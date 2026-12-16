import { bundledPromptSet, type PromptSet } from "../promptFiles.js";
import type { SearchFailure, SearchModel } from "./search.js";
import { timeoutSignal } from "./timeoutSignal.js";
import type { FailureReason, ModelLogger, TextModel } from "./types.js";
import { maskPhoneNumbers } from "../../domain/intake.js";
import { maskPersonNames } from "../../domain/intent.js";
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
  /** SPEC-PROMPT-001: the loaded prompt set; the repository set when omitted. */
  prompts?: PromptSet;
}

export const MAX_SEARCHES = 3;
/** The app waits 50 s for /v1/lookup, so the server's lookup budget never exceeds 40 s (REQ-012). */
export const LOOKUP_MAX_BUDGET_MS = 40_000;
const QUERY_CHARS = 300;
/** OD-5 (A): the only location that leaves the server. */
export const LOOKUP_LOCATION = { country: "KR", timezone: "Asia/Seoul" } as const;

const FIELD_LINE = /\n?[ \t]*FIELD:[ \t]*(medical|legal|financial|none)[ \t]*$/i;

/** The search text without its "FIELD: …" line, and the field it named (sync audit 1 N2). */
export function takeFieldLine(text: string): { text: string; field: "medical" | "legal" | "financial" | null } {
  const match = FIELD_LINE.exec(text.trimEnd());
  if (!match) return { text, field: null };
  const field = match[1]!.toLowerCase();
  return {
    text: text.trimEnd().slice(0, match.index).trimEnd(),
    field: field === "none" ? null : (field as "medical" | "legal" | "financial"),
  };
}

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
  private readonly prompts: PromptSet;
  private day = "";
  private started = 0;

  constructor(
    private readonly steps: readonly LookupStep[],
    private readonly options: LookupOptions,
  ) {
    this.clock = options.clock ?? (() => new Date());
    this.budgetMs = Math.min(options.budgetMs ?? LOOKUP_MAX_BUDGET_MS, LOOKUP_MAX_BUDGET_MS);
    this.searchAttemptMs = options.searchAttemptMs ?? 25_000;
    this.minOrganizeMs = options.minOrganizeMs ?? 5_000;
    this.prompts = options.prompts ?? bundledPromptSet();
  }

  /** The server-wide daily limit, for a caller that also keeps the day's count in storage (SPEC-AUTH-001 REQ-012). */
  get dailyLimit(): number {
    return this.options.dailyLimit;
  }

  /** `provider:model` per step, names only. */
  describe(): string[] {
    return this.steps.map((step) => `${step.search.provider}:${step.search.model}`);
  }

  /** The whole lookup budget in ms (AI_TIMEOUT_LOOKUP_MS, at most 40 s). */
  budget(): number {
    return this.budgetMs;
  }

  /** Lookups started on today's Seoul date. */
  startedToday(): number {
    return this.today() === this.day ? this.started : 0;
  }

  private today(): string {
    return seoulIso(this.clock()).slice(0, 10);
  }

  /** Answers a lookup, or throws LookupFailed. `signal` is the client going away (app timeout or [그만 찾기]). */
  async lookup(
    input: { query: string; kind: "lookup" | "answer"; personNames?: readonly string[] },
    signal?: AbortSignal,
  ): Promise<LookupAnswer> {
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
    // REQ-017 / sync audit 1 S1: person names first, then numbers; only the masked sentence leaves the server.
    const query = Array.from(maskPhoneNumbers(maskPersonNames(input.query, input.personNames ?? []))).slice(0, QUERY_CHARS).join("");
    this.started++;

    const begin = Date.now();
    // SPEC-PROMPT-001 REQ-005: the two prompt files a lookup sends, as tags only.
    const prompt = `${this.prompts.get("lookup-search").tag},${this.prompts.get("lookup-organize").tag}`;
    const budget = timeoutSignal(this.budgetMs);
    const outer = signal ? AbortSignal.any([budget, signal]) : budget;
    let searches = 0;
    let searchesUnknown = 0;
    let lastReason: SearchFailure = "timeout";

    for (let i = 0; i < this.steps.length; i++) {
      const step = this.steps[i]!;
      const remaining = this.budgetMs - (Date.now() - begin);
      if (remaining <= 0 || outer.aborted) break;
      const attempt = AbortSignal.any([timeoutSignal(Math.min(this.searchAttemptMs, remaining)), outer]);
      const found = await step.search.search({ system: this.prompts.system("lookup-search"), query, maxSearches: MAX_SEARCHES, location: LOOKUP_LOCATION, signal: attempt });
      if (!found.ok) {
        lastReason = found.reason;
        // An aborted call returns no body, so its searches are unknown; estimate the maximum (REQ-016, design.md §4).
        if (found.reason === "timeout" || attempt.aborted) searchesUnknown += MAX_SEARCHES;
        if (signal?.aborted) break;
        log.warn({ op: "lookup", stage: "search", provider: step.search.provider, model: step.search.model, reason: found.reason, prompt }, "Lookup search failed");
        continue;
      }
      searches += found.searchCount;
      // Sync audit 1 N2: the search step names the field on its last line, kept for when organize fails.
      const { text: foundText, field } = takeFieldLine(found.text);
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
          system: this.prompts.system("lookup-organize"),
          user: JSON.stringify({ query, kind: input.kind, text: foundText, sources }),
          signal: AbortSignal.any([timeoutSignal(left), outer]),
        });
        if (answer.ok) organized = answer.value;
        else {
          organizeReason = answer.reason;
          log.warn({ op: "lookup", stage: "organize", provider: model.provider, model: model.model, reason: answer.reason, prompt }, "Lookup organize failed");
        }
      }
      if (signal?.aborted) break;
      const result = shapeLookupAnswer(organized, found.citations, foundText, found.searchCount > 0, field);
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
          prompt,
        },
        "Lookup answered",
      );
      return result;
    }

    const aborted = signal?.aborted === true;
    log.warn(
      { op: "lookup", result: aborted ? "aborted" : "failed", reason: aborted ? "aborted" : lastReason, searches, searchesUnknown, ms: Date.now() - begin, prompt },
      aborted ? "Lookup aborted by the client" : "Lookup failed",
    );
    throw new LookupFailed(aborted ? "aborted" : lastReason);
  }
}
