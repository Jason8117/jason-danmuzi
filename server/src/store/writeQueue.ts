import { logger as defaultLogger, type Logger } from "../logger.js";

export const STORE_WRITE_FAILED = "Store write failed";
export const STORE_WRITE_RECOVERED = "Store write recovered";
/** Logged once by the shutdown path when the final flush fails; the process then exits with code 1. */
// @MX:NOTE: [AUTO] Operators and SPEC-STORE-001 AC-013 count this exact "msg" value; keep the string stable.
// @MX:SPEC: SPEC-STORE-001
export const FINAL_STORE_FLUSH_FAILED = "Final store flush failed";

export type FinalFlushResult = { ok: true } | { ok: false; reason: "error" | "timeout"; error?: unknown };

/** What a log may say about a failed write: codes, never the message. SQLite's `code` is always the same, so errcode too. */
export function errorCodes(error: unknown): { code?: string; errcode?: number } {
  const { code, errcode } = (error ?? {}) as { code?: string; errcode?: number };
  return { code, ...(errcode !== undefined && { errcode }) };
}

export interface WriteQueueTiming {
  debounceMs?: number;
  /** Delay before the first retry after a failed write; doubles per failure up to `retryMaxMs`. */
  retryInitialMs?: number;
  retryMultiplier?: number;
  retryMaxMs?: number;
  /** Deadline for the final flush on shutdown (the last stage of the overall shutdown budget). */
  finalFlushTimeoutMs?: number;
}

export interface WriteQueueOptions extends WriteQueueTiming {
  /** Only used to say which file failed to save. */
  path: string;
  logger?: Logger;
  failedMessage?: string;
}

/** When a store writes: debounced, one write at a time, retried after a failure, once more at shutdown. */
export class WriteQueue {
  private timer: NodeJS.Timeout | undefined;
  /** Serializes writes. Never rejects, so one failed write cannot fail the next one. */
  private writing: Promise<void> = Promise.resolve();
  private readonly path: string;
  private readonly logger: Logger;
  private readonly failedMessage: string;
  private readonly debounceMs: number;
  private readonly retryInitialMs: number;
  private readonly retryMultiplier: number;
  private readonly retryMaxMs: number;
  private readonly finalFlushTimeoutMs: number;
  private consecutiveFailures = 0;
  /** Set by finalFlush(); no timer is scheduled afterwards. */
  private closed = false;

  constructor(
    private readonly write: () => Promise<void>,
    options: WriteQueueOptions,
  ) {
    this.path = options.path;
    this.logger = options.logger ?? defaultLogger;
    this.failedMessage = options.failedMessage ?? STORE_WRITE_FAILED;
    this.debounceMs = options.debounceMs ?? 300;
    this.retryInitialMs = options.retryInitialMs ?? 1000;
    this.retryMultiplier = options.retryMultiplier ?? 2;
    this.retryMaxMs = options.retryMaxMs ?? 30_000;
    this.finalFlushTimeoutMs = options.finalFlushTimeoutMs ?? 5000;
  }

  schedule(): void {
    if (this.timer || this.closed) return;
    this.timer = setTimeout(() => this.flushInBackground(), this.debounceMs);
  }

  async flush(): Promise<void> {
    clearTimeout(this.timer);
    this.timer = undefined;
    try {
      await this.enqueue();
    } catch (error) {
      this.retryLater(error);
      throw error;
    }
    if (this.consecutiveFailures > 0) {
      this.logger.info({ path: this.path, consecutiveFailures: this.consecutiveFailures }, STORE_WRITE_RECOVERED);
      this.consecutiveFailures = 0;
    }
  }

  /**
   * Shutdown path: cancels pending timers, makes one last write within the deadline,
   * and reports the outcome instead of rejecting or hanging.
   */
  // @MX:NOTE: [AUTO] The 5 s default deadline is the last stage of the 9 s shutdown budget owned by SPEC-LIFECYCLE-001.
  // @MX:SPEC: SPEC-STORE-001
  async finalFlush(): Promise<FinalFlushResult> {
    this.closed = true;
    clearTimeout(this.timer);
    this.timer = undefined;
    let deadline: NodeJS.Timeout | undefined;
    const timedOut = new Promise<FinalFlushResult>((resolve) => {
      deadline = setTimeout(() => resolve({ ok: false, reason: "timeout" }), this.finalFlushTimeoutMs);
    });
    const written = this.enqueue().then(
      (): FinalFlushResult => ({ ok: true }),
      (error: unknown): FinalFlushResult => ({ ok: false, reason: "error", error }),
    );
    try {
      return await Promise.race([written, timedOut]);
    } finally {
      clearTimeout(deadline);
    }
  }

  /**
   * Logs the failure and schedules the next attempt with capped exponential backoff.
   * Attempts never stop while changes are unsaved; the retry timer absorbs further saves.
   */
  private retryLater(error: unknown): void {
    this.consecutiveFailures++;
    this.logger.error({ path: this.path, ...errorCodes(error), consecutiveFailures: this.consecutiveFailures }, this.failedMessage);
    const delay = Math.min(this.retryInitialMs * this.retryMultiplier ** (this.consecutiveFailures - 1), this.retryMaxMs);
    clearTimeout(this.timer);
    this.timer = this.closed ? undefined : setTimeout(() => this.flushInBackground(), delay);
  }

  /** Timer-started flushes have no caller to report to; failures are already logged and retried. */
  private flushInBackground(): void {
    this.flush().catch(() => {});
  }

  private enqueue(): Promise<void> {
    const run = this.writing.then(() => this.write());
    this.writing = run.catch(() => {});
    return run;
  }
}
