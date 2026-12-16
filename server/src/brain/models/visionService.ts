import { bundledPromptSet, type PromptSet } from "../promptFiles.js";
import { ATTACHMENT_LIMIT_REACHED, shapeAttachmentRead, type AttachmentReadResult, type CheckedAttachment } from "../../domain/attachments.js";
import { maskPhoneNumbers } from "../../domain/intake.js";
import { seoulIso } from "../../domain/seoulTime.js";
import type { FailureReason, ModelLogger } from "./types.js";
import type { VisionModel } from "./vision.js";

// SPEC-SRV-002 REQ-014, REQ-015 (design.md §4.2, §4.4): daily limit → each provider in order with its own attempt
// limit inside one budget → deterministic clean-up. Nothing about the bytes or the text read is kept or logged.

export interface VisionOptions {
  /** ATTACHMENT_DAILY_LIMIT (OD-9 (A): 100); reads started per Seoul day, aborted ones included. */
  dailyLimit: number;
  log: ModelLogger;
  clock?: () => Date;
  budgetMs?: number;
  attemptMs?: number;
  /** SPEC-PROMPT-001: the loaded prompt set; the repository set when omitted. */
  prompts?: PromptSet;
}

/** The app waits 45 s for /v1/attachments/read, so the server never spends more than 35 s. */
export const VISION_BUDGET_MS = 35_000;
export const VISION_ATTEMPT_MS = 20_000;
const TEXT_CHARS = 1000;

/** A timer-backed signal that is cleared when the read ends (no stray timers, nothing left to garbage collection). */
function deadline(ms: number): { signal: AbortSignal; clear: () => void } {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(new DOMException("The read timed out", "TimeoutError")), ms);
  return { signal: controller.signal, clear: () => clearTimeout(timer) };
}

export class VisionFailed extends Error {
  constructor(readonly reason: FailureReason | "aborted" | "no_route") {
    super("attachment read failed");
  }
}

// @MX:WARN: [AUTO] A started read may already be billed by the provider, even when the client goes away.
// @MX:REASON: The day count is taken before any provider call and never given back (REQ-014, spec I-8).
export class VisionService {
  private readonly clock: () => Date;
  private readonly budgetMs: number;
  private readonly attemptMs: number;
  private readonly prompts: PromptSet;
  private day = "";
  private started = 0;

  constructor(
    private readonly models: readonly VisionModel[],
    private readonly options: VisionOptions,
  ) {
    this.clock = options.clock ?? (() => new Date());
    this.budgetMs = Math.min(options.budgetMs ?? VISION_BUDGET_MS, VISION_BUDGET_MS);
    this.attemptMs = options.attemptMs ?? VISION_ATTEMPT_MS;
    this.prompts = options.prompts ?? bundledPromptSet();
  }

  /** The server-wide daily limit, for a caller that also keeps the day's count in storage (SPEC-AUTH-001 REQ-012). */
  get dailyLimit(): number {
    return this.options.dailyLimit;
  }

  /** `provider:model` per step, names only. */
  describe(): string[] {
    return this.models.map((model) => `${model.provider}:${model.model}`);
  }

  private today(): string {
    return seoulIso(this.clock()).slice(0, 10);
  }

  /** Reads [items] (already checked), or throws VisionFailed. `signal` is the client going away. */
  async read(input: { text?: string; items: readonly CheckedAttachment[] }, signal?: AbortSignal): Promise<AttachmentReadResult> {
    const log = this.options.log;
    const today = this.today();
    if (today !== this.day) {
      this.day = today;
      this.started = 0;
    }
    if (this.started >= this.options.dailyLimit) {
      log.info?.({ op: "vision", outcome: "limit", started: this.started }, "Attachment read daily limit reached");
      return ATTACHMENT_LIMIT_REACHED;
    }
    if (this.models.length === 0) throw new VisionFailed("no_route");
    this.started++;

    const kinds = input.items.map((item) => item.kind);
    const bytes = input.items.reduce((sum, item) => sum + item.bytes, 0);
    // The user's sentence goes masked; the bytes go as sent (OD-8 (A): the picture itself is not masked).
    const user = JSON.stringify({
      request: input.text ? maskPhoneNumbers(Array.from(input.text).slice(0, TEXT_CHARS).join("")) : "",
      items: kinds.map((kind, index) => ({ index, kind })),
      now: seoulIso(this.clock()),
    });
    const parts = input.items.map((item) => ({ kind: item.kind, mime: item.mime, base64: item.base64 }));
    const begin = Date.now();
    // SPEC-PROMPT-001 REQ-005: the prompt file version, as a tag only.
    const prompt = this.prompts.get("vision").tag;
    const budget = deadline(this.budgetMs);
    const outer = signal ? AbortSignal.any([budget.signal, signal]) : budget.signal;
    let lastReason: FailureReason = "timeout";
    try {
      for (const model of this.models) {
        const remaining = this.budgetMs - (Date.now() - begin);
        if (remaining <= 0 || outer.aborted) break;
        const limit = deadline(Math.min(this.attemptMs, remaining));
        const attempt = AbortSignal.any([limit.signal, outer]);
        const answer = await model.readJson({ system: this.prompts.system("vision"), user, parts, signal: attempt }).finally(limit.clear);
        if (signal?.aborted) break;
        if (!answer.ok) {
          lastReason = answer.reason;
          log.warn(
            { op: "vision", provider: model.provider, model: model.model, outcome: "failed", reason: answer.reason, ...(answer.status && { status: answer.status }), prompt },
            "Attachment read failed",
          );
          continue;
        }
        const result = shapeAttachmentRead(answer.value, kinds);
        log.info?.(
          { op: "vision", provider: model.provider, model: model.model, ms: Date.now() - begin, items: kinds.length, bytes, outcome: "ok", read: result.items.length, prompt },
          "Attachment read",
        );
        return result;
      }
    } finally {
      budget.clear();
    }

    const aborted = signal?.aborted === true;
    log.warn(
      { op: "vision", outcome: aborted ? "aborted" : "failed", reason: aborted ? "aborted" : lastReason, items: kinds.length, bytes, ms: Date.now() - begin, prompt },
      aborted ? "Attachment read aborted by the client" : "Attachment read failed",
    );
    throw new VisionFailed(aborted ? "aborted" : lastReason);
  }
}
