import { bundledPromptSet, type PromptSet } from "../promptFiles.js";
import { MAIL_READ_LIMIT_REACHED, mailReadUserMessage, shapeMailReading, type MailReading, type MailReadInput } from "../../domain/mailRead.js";
import { seoulIso } from "../../domain/seoulTime.js";
import type { FailureReason, ModelLogger, TextModel } from "./types.js";

// SPEC-INTG-002 REQ-012..015, REQ-022 (design.md §4.2): daily limit → each model in order inside one budget →
// deterministic shape check. The mail text is held only for the call; logs carry counts, sizes and times only.

export interface MailReadOptions {
  /** MAIL_READ_DAILY_LIMIT (OD-11 (A): 50); reads started per Seoul day, server-wide. */
  dailyLimit: number;
  log: ModelLogger;
  clock?: () => Date;
  budgetMs?: number;
  attemptMs?: number;
  /** SPEC-PROMPT-001: the loaded prompt set; the repository set when omitted. */
  prompts?: PromptSet;
}

/** The app waits about 45 s like the attachment route, so the server never spends more than 35 s. */
export const MAIL_READ_BUDGET_MS = 35_000;
export const MAIL_READ_ATTEMPT_MS = 20_000;

function deadline(ms: number): { signal: AbortSignal; clear: () => void } {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(new DOMException("The read timed out", "TimeoutError")), ms);
  return { signal: controller.signal, clear: () => clearTimeout(timer) };
}

export class MailReadFailed extends Error {
  constructor(readonly reason: FailureReason | "aborted" | "no_route") {
    super("mail read failed");
  }
}

// @MX:WARN: [AUTO] A started read may already be billed by the provider, even when the client goes away.
// @MX:REASON: The day count is taken before any model call and never given back (REQ-012, like VisionService).
export class MailReadService {
  private readonly clock: () => Date;
  private readonly budgetMs: number;
  private readonly attemptMs: number;
  private readonly prompts: PromptSet;
  private day = "";
  private started = 0;

  constructor(
    private readonly models: readonly TextModel[],
    private readonly options: MailReadOptions,
  ) {
    this.clock = options.clock ?? (() => new Date());
    this.budgetMs = Math.min(options.budgetMs ?? MAIL_READ_BUDGET_MS, MAIL_READ_BUDGET_MS);
    this.attemptMs = options.attemptMs ?? MAIL_READ_ATTEMPT_MS;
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

  /** Reads [input] (already checked and masked), or throws MailReadFailed. `signal` is the client going away. */
  async read(input: MailReadInput, signal?: AbortSignal): Promise<MailReading> {
    const log = this.options.log;
    const today = seoulIso(this.clock()).slice(0, 10);
    if (today !== this.day) {
      this.day = today;
      this.started = 0;
    }
    if (this.started >= this.options.dailyLimit) {
      log.info?.({ op: "mail_read", outcome: "limit", started: this.started }, "Mail read daily limit reached");
      return MAIL_READ_LIMIT_REACHED;
    }
    if (this.models.length === 0) throw new MailReadFailed("no_route");
    this.started++;

    const messages = input.messages.length;
    const chars = input.messages.reduce((sum, m) => sum + Array.from(m.from).length + Array.from(m.subject).length + Array.from(m.body).length, 0);
    const user = mailReadUserMessage(input, input.now ?? seoulIso(this.clock()));
    const system = this.prompts.system("mail-read");
    const prompt = this.prompts.get("mail-read").tag;
    const begin = Date.now();
    const budget = deadline(this.budgetMs);
    const outer = signal ? AbortSignal.any([budget.signal, signal]) : budget.signal;
    let lastReason: FailureReason = "timeout";
    try {
      for (const model of this.models) {
        const remaining = this.budgetMs - (Date.now() - begin);
        if (remaining <= 0 || outer.aborted) break;
        const limit = deadline(Math.min(this.attemptMs, remaining));
        const attempt = AbortSignal.any([limit.signal, outer]);
        const answer = await model.completeJson({ system, user, signal: attempt }).finally(limit.clear);
        if (signal?.aborted) break;
        if (!answer.ok) {
          lastReason = answer.reason;
          log.warn(
            { op: "mail_read", provider: model.provider, model: model.model, outcome: "failed", reason: answer.reason, ...(answer.status && { status: answer.status }), prompt },
            "Mail read failed",
          );
          continue;
        }
        const { reading, dropped } = shapeMailReading(answer.value, messages);
        log.info?.(
          { op: "mail_read", provider: model.provider, model: model.model, ms: Date.now() - begin, messages, chars, outcome: "ok", items: reading.items.length, dropped, prompt },
          "Mail read",
        );
        return reading;
      }
    } finally {
      budget.clear();
    }

    const aborted = signal?.aborted === true;
    log.warn(
      { op: "mail_read", outcome: aborted ? "aborted" : "failed", reason: aborted ? "aborted" : lastReason, messages, chars, ms: Date.now() - begin, prompt },
      aborted ? "Mail read aborted by the client" : "Mail read failed",
    );
    throw new MailReadFailed(aborted ? "aborted" : lastReason);
  }
}
