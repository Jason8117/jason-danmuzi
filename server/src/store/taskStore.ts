import * as nodeFs from "node:fs/promises";
import { dirname } from "node:path";
import { OWNER_USER_ID } from "../auth/principal.js";
import type { CallTask } from "../domain/types.js";
import type { Logger } from "../logger.js";
import { type FinalFlushResult, WriteQueue, type WriteQueueTiming } from "./writeQueue.js";

export { FINAL_STORE_FLUSH_FAILED, type FinalFlushResult, STORE_WRITE_FAILED, STORE_WRITE_RECOVERED } from "./writeQueue.js";

/** The file system calls the store needs; injectable so tests can simulate disk failures. */
export interface StoreFs {
  readFile(path: string, encoding: "utf8"): Promise<string>;
  writeFile(path: string, data: string, encoding: "utf8"): Promise<void>;
  rename(from: string, to: string): Promise<void>;
  mkdir(path: string, options: { recursive: true }): Promise<unknown>;
}

export interface JsonFileTaskStoreOptions extends WriteQueueTiming {
  fs?: StoreFs;
  logger?: Logger;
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
  /** False when the store refused it (an erased user, design.md §7.1); then nothing is published. void counts as saved. */
  save(task: CallTask): boolean | void;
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
  private readonly fs: StoreFs;
  private readonly queue: WriteQueue;

  private constructor(
    private readonly path: string,
    options: JsonFileTaskStoreOptions,
  ) {
    super();
    this.fs = options.fs ?? nodeFs;
    this.queue = new WriteQueue(() => this.write(), { path, ...options });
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
    this.queue.schedule();
  }

  override delete(id: string): boolean {
    const deleted = super.delete(id);
    if (deleted) this.queue.schedule();
    return deleted;
  }

  override flush(): Promise<void> {
    return this.queue.flush();
  }

  finalFlush(): Promise<FinalFlushResult> {
    return this.queue.finalFlush();
  }

  /** The snapshot is taken when the write starts, so it holds the latest state. */
  private async write(): Promise<void> {
    const snapshot = JSON.stringify(this.list(), null, 2);
    await this.fs.mkdir(dirname(this.path), { recursive: true });
    const tmp = `${this.path}.tmp`;
    await this.fs.writeFile(tmp, snapshot, "utf8");
    await this.fs.rename(tmp, this.path);
  }
}
