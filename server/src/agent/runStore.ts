import * as nodeFs from "node:fs/promises";
import { dirname } from "node:path";
import { OWNER_USER_ID } from "../auth/principal.js";
import { logger as defaultLogger, type Logger } from "../logger.js";
import { isTerminalRun } from "./stateMachine.js";
import type { AgentRun } from "./types.js";

// SPEC-AGENT-001 REQ-001, REQ-014: runs in memory, written to runs.json next to DATA_FILE (atomic temp + rename,
// the same way as the task store). serializeRun is the one place the file is shaped.

export interface RunStore {
  /**
   * Every user's records, for background work and server-wide counts only. The files that may call it are fixed in
   * architecture.test.ts (SPEC-AUTH-001 design.md §4.3); a request uses listByUser or getOwned.
   */
  listAll(): AgentRun[];
  /** Newest first. */
  listByUser(userId: string): AgentRun[];
  /** Undefined for another user's record exactly as for a missing one. */
  getOwned(userId: string, id: string): AgentRun | undefined;
  /** By id alone: for work the server does on a record whose owner was already checked. */
  get(id: string): AgentRun | undefined;
  /** False when the store refused it (an erased user, design.md §7.1); then nothing is published. void counts as saved. */
  save(run: AgentRun): boolean | void;
  delete(id: string): boolean;
  flush(): Promise<void>;
}

// @MX:ANCHOR: [AUTO] The single serialization point of runs.json: place candidates never reach the disk (epic D-8).
// @MX:REASON: Any other write path (or a spread that keeps `candidates`) would store numbers the user never chose.
// @MX:SPEC: SPEC-AGENT-001 REQ-018
export function serializeRun(run: AgentRun): AgentRun {
  return {
    ...run,
    steps: run.steps.map((step) => {
      if (!step.confirm?.call?.candidates) return step;
      const { candidates: _memoryOnly, ...call } = step.confirm.call;
      return { ...step, confirm: { ...step.confirm, call } };
    }),
  };
}

export class InMemoryRunStore implements RunStore {
  protected readonly runs = new Map<string, AgentRun>();

  list(): AgentRun[] {
    return [...this.runs.values()].sort((a, b) => b.createdAt.localeCompare(a.createdAt));
  }

  listAll(): AgentRun[] {
    return this.list();
  }

  listByUser(userId: string): AgentRun[] {
    return this.list().filter((run) => run.userId === userId);
  }

  getOwned(userId: string, id: string): AgentRun | undefined {
    const run = this.runs.get(id);
    return run?.userId === userId ? run : undefined;
  }

  get(id: string): AgentRun | undefined {
    return this.runs.get(id);
  }

  /** Static mode only: a record saved without an owner is the static user's, like one read from an old file. */
  save(run: AgentRun): void {
    run.userId ??= OWNER_USER_ID;
    this.runs.set(run.id, run);
  }

  delete(id: string): boolean {
    return this.runs.delete(id);
  }

  async flush(): Promise<void> {}
}

export interface RunStoreFs {
  readFile(path: string, encoding: "utf8"): Promise<string>;
  writeFile(path: string, data: string, encoding: "utf8"): Promise<void>;
  rename(from: string, to: string): Promise<void>;
  mkdir(path: string, options: { recursive: true }): Promise<unknown>;
}

export interface JsonFileRunStoreOptions {
  fs?: RunStoreFs;
  logger?: Logger;
  debounceMs?: number;
  /** Delay before retrying a failed background write. */
  retryMs?: number;
}

export const RUN_STORE_WRITE_FAILED = "Run store write failed";

/** Debounced, serialized, atomic writes; a failure is logged with the path and error code only, then retried. */
export class JsonFileRunStore extends InMemoryRunStore {
  private timer: NodeJS.Timeout | undefined;
  private writing: Promise<void> = Promise.resolve();
  private readonly fs: RunStoreFs;
  private readonly logger: Logger;
  private readonly debounceMs: number;
  private readonly retryMs: number;

  private constructor(
    private readonly path: string,
    options: JsonFileRunStoreOptions,
  ) {
    super();
    this.fs = options.fs ?? nodeFs;
    this.logger = options.logger ?? defaultLogger;
    this.debounceMs = options.debounceMs ?? 300;
    this.retryMs = options.retryMs ?? 5000;
  }

  static async open(path: string, options: JsonFileRunStoreOptions = {}): Promise<JsonFileRunStore> {
    const store = new JsonFileRunStore(path, options);
    try {
      const raw = await store.fs.readFile(path, "utf8");
      for (const run of JSON.parse(raw) as AgentRun[]) {
        // SPEC-AUTH-001 REQ-014: files written before runs had an owner belong to the static user.
        store.runs.set(run.id, { ...run, userId: run.userId ?? OWNER_USER_ID });
      }
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code !== "ENOENT") throw error;
    }
    return store;
  }

  override save(run: AgentRun): void {
    super.save(run);
    this.schedule(this.debounceMs);
  }

  override delete(id: string): boolean {
    const deleted = super.delete(id);
    if (deleted) this.schedule(this.debounceMs);
    return deleted;
  }

  override async flush(): Promise<void> {
    clearTimeout(this.timer);
    this.timer = undefined;
    try {
      await this.write();
    } catch (error) {
      this.logger.error({ path: this.path, code: (error as NodeJS.ErrnoException).code }, RUN_STORE_WRITE_FAILED);
      this.schedule(this.retryMs);
      throw error;
    }
  }

  private write(): Promise<void> {
    const run = this.writing.then(async () => {
      const snapshot = JSON.stringify(this.list().map(serializeRun), null, 2);
      await this.fs.mkdir(dirname(this.path), { recursive: true });
      const tmp = `${this.path}.tmp`;
      await this.fs.writeFile(tmp, snapshot, "utf8");
      await this.fs.rename(tmp, this.path);
    });
    this.writing = run.catch(() => {});
    return run;
  }

  private schedule(delay: number): void {
    if (this.timer) return;
    this.timer = setTimeout(() => {
      this.timer = undefined;
      this.flush().catch(() => {});
    }, delay);
    this.timer.unref?.();
  }
}

const DAY_MS = 24 * 60 * 60 * 1000;

/**
 * REQ-014: a finished run is deleted `recordDays` after it ended; a run waiting on the user (plan approval or a
 * hand-off) for `idleDays` since its last change is canceled (idle_timeout) and then follows the same rule.
 */
export function retentionDecision(run: AgentRun, now: Date, limits: { recordDays: number; idleDays: number }): "delete" | "idle" | "keep" {
  const at = now.getTime();
  if (isTerminalRun(run.status)) {
    const ended = Date.parse(run.endedAt ?? run.updatedAt);
    return at - ended > limits.recordDays * DAY_MS ? "delete" : "keep";
  }
  if (run.status === "awaiting_plan_approval" || run.status === "waiting_user") {
    return at - Date.parse(run.updatedAt) > limits.idleDays * DAY_MS ? "idle" : "keep";
  }
  return "keep";
}
