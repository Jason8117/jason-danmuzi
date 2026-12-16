import * as nodeFs from "node:fs/promises";
import { dirname } from "node:path";
import { OWNER_USER_ID } from "../auth/principal.js";
import type { CallTask } from "../domain/types.js";
import { logger as defaultLogger, type Logger } from "../logger.js";

export const STORE_WRITE_FAILED = "Store write failed";
export const STORE_WRITE_RECOVERED = "Store write recovered";
/** Logged once by the shutdown path when the final flush fails; the process then exits with code 1. */
// @MX:NOTE: [AUTO] Operators and SPEC-STORE-001 AC-013 count this exact "msg" value; keep the string stable.
// @MX:SPEC: SPEC-STORE-001
export const FINAL_STORE_FLUSH_FAILED = "Final store flush failed";

export type FinalFlushResult = { ok: true } | { ok: false; reason: "error" | "timeout"; error?: unknown };

/** The file system calls the store needs; injectable so tests can simulate disk failures. */
export interface StoreFs {
  readFile(path: string, encoding: "utf8"): Promise<string>;
  writeFile(path: string, data: string, encoding: "utf8"): Promise<void>;
  rename(from: string, to: string): Promise<void>;
  mkdir(path: string, options: { recursive: true }): Promise<unknown>;
}

export interface JsonFileTaskStoreOptions {
  fs?: StoreFs;
  logger?: Logger;
  debounceMs?: number;
  /** Delay before the first retry after a failed write; doubles per failure up to `retryMaxMs`. */
  retryInitialMs?: number;
  retryMultiplier?: number;
  retryMaxMs?: number;
  /** Deadline for the final flush on shutdown (the last stage of the overall shutdown budget). */
  finalFlushTimeoutMs?: number;
}

export interface TaskStore {
  /**
   * Every user's records, for background work and server-wide counts only. The files that may call it are fixed in
   * architecture.test.ts (SPEC-AUTH-001 design.md §4.3); a request uses listByUser or getOwned.
   */
  listAll(): CallTask[];
  /** Newest first. */
  listByUser(userId: string): CallTask[];
  /** Undefined for another user's record exactly as for a missing one. */
  getOwned(userId: string, id: string): CallTask | undefined;
  /** By id alone: for work the server does on a record whose owner was already checked. */
  get(id: string): CallTask | undefined;
  save(task: CallTask): void;
  delete(id: string): boolean;
  flush(): Promise<void>;
}

export class InMemoryTaskStore implements TaskStore {
  protected readonly tasks = new Map<string, CallTask>();

  list(): CallTask[] {
    return [...this.tasks.values()].sort((a, b) => b.createdAt.localeCompare(a.createdAt));
  }

  listAll(): CallTask[] {
    return this.list();
  }

  listByUser(userId: string): CallTask[] {
    return this.list().filter((task) => task.userId === userId);
  }

  getOwned(userId: string, id: string): CallTask | undefined {
    const task = this.tasks.get(id);
    return task?.userId === userId ? task : undefined;
  }

  get(id: string): CallTask | undefined {
    return this.tasks.get(id);
  }

  /** Static mode only: a record saved without an owner is the static user's, like one read from an old file. */
  save(task: CallTask): void {
    task.userId ??= OWNER_USER_ID;
    this.tasks.set(task.id, task);
  }

  delete(id: string): boolean {
    return this.tasks.delete(id);
  }

  async flush(): Promise<void> {}
}

/**
 * Keeps tasks in memory and persists them to a JSON file with a debounced,
 * atomic write (temp file + rename), so a crash never leaves a half-written file.
 */
export class JsonFileTaskStore extends InMemoryTaskStore {
  private timer: NodeJS.Timeout | undefined;
  /** Serializes writes. Never rejects, so one failed write cannot fail the next one. */
  private writing: Promise<void> = Promise.resolve();
  private readonly fs: StoreFs;
  private readonly logger: Logger;
  private readonly debounceMs: number;
  private readonly retryInitialMs: number;
  private readonly retryMultiplier: number;
  private readonly retryMaxMs: number;
  private readonly finalFlushTimeoutMs: number;
  private consecutiveFailures = 0;
  /** Set by finalFlush(); no timer is scheduled afterwards. */
  private closed = false;

  private constructor(
    private readonly path: string,
    options: JsonFileTaskStoreOptions,
  ) {
    super();
    this.fs = options.fs ?? nodeFs;
    this.logger = options.logger ?? defaultLogger;
    this.debounceMs = options.debounceMs ?? 300;
    this.retryInitialMs = options.retryInitialMs ?? 1000;
    this.retryMultiplier = options.retryMultiplier ?? 2;
    this.retryMaxMs = options.retryMaxMs ?? 30_000;
    this.finalFlushTimeoutMs = options.finalFlushTimeoutMs ?? 5000;
  }

  static async open(path: string, options: JsonFileTaskStoreOptions = {}): Promise<JsonFileTaskStore> {
    const store = new JsonFileTaskStore(path, options);
    try {
      const raw = await store.fs.readFile(path, "utf8");
      for (const task of JSON.parse(raw) as CallTask[]) {
        // SPEC-AUTH-001 REQ-014: files written before tasks had an owner belong to the static user.
        store.tasks.set(task.id, { ...task, version: task.version ?? 0, userId: task.userId ?? OWNER_USER_ID });
      }
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code !== "ENOENT") throw error;
    }
    return store;
  }

  override save(task: CallTask): void {
    super.save(task);
    this.schedule();
  }

  override delete(id: string): boolean {
    const deleted = super.delete(id);
    if (deleted) this.schedule();
    return deleted;
  }

  override async flush(): Promise<void> {
    clearTimeout(this.timer);
    this.timer = undefined;
    try {
      await this.write();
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
    const written = this.write().then(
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
    const code = (error as NodeJS.ErrnoException).code;
    this.logger.error({ path: this.path, code, consecutiveFailures: this.consecutiveFailures }, STORE_WRITE_FAILED);
    const delay = Math.min(this.retryInitialMs * this.retryMultiplier ** (this.consecutiveFailures - 1), this.retryMaxMs);
    clearTimeout(this.timer);
    this.timer = this.closed ? undefined : setTimeout(() => this.flushInBackground(), delay);
  }

  /** Timer-started flushes have no caller to report to; failures are already logged and retried. */
  private flushInBackground(): void {
    this.flush().catch(() => {});
  }

  /** Queues one write; the snapshot is taken when the write starts, so it holds the latest state. */
  private write(): Promise<void> {
    const run = this.writing.then(async () => {
      const snapshot = JSON.stringify(this.list(), null, 2);
      await this.fs.mkdir(dirname(this.path), { recursive: true });
      const tmp = `${this.path}.tmp`;
      await this.fs.writeFile(tmp, snapshot, "utf8");
      await this.fs.rename(tmp, this.path);
    });
    this.writing = run.catch(() => {});
    return run;
  }

  private schedule(): void {
    if (this.timer || this.closed) return;
    this.timer = setTimeout(() => this.flushInBackground(), this.debounceMs);
  }
}
