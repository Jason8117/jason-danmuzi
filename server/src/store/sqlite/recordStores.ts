import { InMemoryRunStore, RUN_STORE_WRITE_FAILED, serializeRun } from "../../agent/runStore.js";
import type { AgentRun } from "../../agent/types.js";
import { OWNER_USER_ID } from "../../auth/principal.js";
import type { CallTask } from "../../domain/types.js";
import type { Logger } from "../../logger.js";
import type { RoutineStore } from "../../routines/routineStore.js";
import type { Routine } from "../../routines/types.js";
import { InMemoryTaskStore } from "../taskStore.js";
import type { ErasedUsers } from "../erasedUsers.js";
import { errorCodes, type FinalFlushResult, WriteQueue, type WriteQueueTiming } from "../writeQueue.js";
import { type AppDatabase, rewriteFile, transaction } from "./database.js";

// SPEC-AUTH-001 REQ-013, design.md §6: tasks, runs and routines of accounts mode. As with the JSON files, everything is
// kept in memory, so the services' synchronous steps stay synchronous; only changed rows are written.

interface StoredRecord {
  id: string;
  userId?: string;
  updatedAt: string;
  idempotencyKey?: string;
}

type RecordTable = "tasks" | "runs" | "routines";

export interface SqliteStoreOptions extends WriteQueueTiming {
  /** Only used to say which file failed to save. */
  path: string;
  logger: Logger;
  /** Wraps each write attempt; a test seam for failing writes. */
  commit?: (write: () => void) => Promise<void>;
  /** Users whose records a withdrawal erased; their late saves are refused (design.md §7.1). */
  erased?: ErasedUsers;
}

/** REQ-014: a record without an owner, or of the static user, belongs to no account and is never given to one. */
function ownerOf(record: StoredRecord): string {
  if (!record.userId || record.userId === OWNER_USER_ID) throw new Error("A record in accounts mode needs the user who owns it (owner missing)");
  return record.userId;
}

/** One JSON record per row, in the shape the static files have. */
export class RecordRows<T extends StoredRecord> {
  private readonly keyed: boolean;

  constructor(
    private readonly db: AppDatabase,
    private readonly table: RecordTable,
    private readonly serialize: (record: T) => T = (record) => record,
  ) {
    this.keyed = table === "tasks";
  }

  load(): T[] {
    return this.db
      .prepare(`SELECT user_id, json FROM ${this.table} ORDER BY rowid`)
      .all()
      .map((row) => {
        const record = this.parse(String(row.json));
        if (ownerOf(record) !== row.user_id) throw new Error(`A row of ${this.table} names another owner than its record`);
        return record;
      });
  }

  /** The parser's own message would quote the record into the start log. */
  private parse(json: string): T {
    try {
      return JSON.parse(json) as T;
    } catch {
      throw new Error(`A row of ${this.table} is damaged (not valid JSON)`);
    }
  }

  put(record: T): void {
    const common = [record.id, ownerOf(record), record.updatedAt, JSON.stringify(this.serialize(record))];
    this.db
      .prepare(
        `INSERT INTO ${this.table} (id, user_id, updated_at, json${this.keyed ? ", idempotency_key" : ""}) VALUES (?, ?, ?, ?${this.keyed ? ", ?" : ""})
         ON CONFLICT (id) DO UPDATE SET user_id = excluded.user_id, updated_at = excluded.updated_at, json = excluded.json${this.keyed ? ", idempotency_key = excluded.idempotency_key" : ""}`,
      )
      .run(...common, ...(this.keyed ? [record.idempotencyKey ?? null] : []));
  }

  remove(id: string): void {
    this.db.prepare(`DELETE FROM ${this.table} WHERE id = ?`).run(id);
  }
}

/** The ids changed since the last good write; the rows are read from memory when the write runs. */
class ChangedRows<T extends StoredRecord> {
  readonly queue: WriteQueue;
  private changed = new Set<string>();

  constructor(
    private readonly db: AppDatabase,
    private readonly rows: RecordRows<T>,
    private readonly records: ReadonlyMap<string, T>,
    options: SqliteStoreOptions & { failedMessage?: string },
  ) {
    const commit = options.commit ?? (async (write) => write());
    this.queue = new WriteQueue(async () => {
      const batch = this.changed;
      this.changed = new Set();
      try {
        await commit(() => this.write(batch));
      } catch (error) {
        for (const id of batch) this.changed.add(id);
        throw error;
      }
    }, options);
  }

  mark(id: string): void {
    this.changed.add(id);
    this.queue.schedule();
  }

  private write(batch: ReadonlySet<string>): void {
    if (batch.size === 0) return;
    transaction(this.db, () => {
      for (const id of batch) {
        const record = this.records.get(id);
        if (record) this.rows.put(record);
        else this.rows.remove(id);
      }
    });
  }
}

export class SqliteTaskStore extends InMemoryTaskStore {
  private readonly changes: ChangedRows<CallTask>;
  private readonly erased: ErasedUsers | undefined;

  constructor(db: AppDatabase, options: SqliteStoreOptions) {
    super();
    this.erased = options.erased;
    const rows = new RecordRows<CallTask>(db, "tasks");
    for (const task of rows.load()) this.tasks.set(task.id, task);
    this.changes = new ChangedRows(db, rows, this.tasks, options);
  }

  override save(task: CallTask): boolean {
    // The owner is checked first and always: `erased?.` would skip its argument when there is no erased list.
    const owner = ownerOf(task);
    if (this.erased?.hasUser(owner)) return false;
    super.save(task);
    this.changes.mark(task.id);
    return true;
  }

  override delete(id: string): boolean {
    const deleted = super.delete(id);
    if (deleted) this.changes.mark(id);
    return deleted;
  }

  override flush(): Promise<void> {
    return this.changes.queue.flush();
  }

  finalFlush(): Promise<FinalFlushResult> {
    return this.changes.queue.finalFlush();
  }
}

export class SqliteRunStore extends InMemoryRunStore {
  private readonly changes: ChangedRows<AgentRun>;
  private readonly erased: ErasedUsers | undefined;

  constructor(db: AppDatabase, options: SqliteStoreOptions) {
    super();
    this.erased = options.erased;
    // serializeRun stays the one place a stored run is shaped (SPEC-AGENT-001 REQ-018).
    const rows = new RecordRows<AgentRun>(db, "runs", serializeRun);
    for (const run of rows.load()) this.runs.set(run.id, run);
    this.changes = new ChangedRows(db, rows, this.runs, { ...options, failedMessage: RUN_STORE_WRITE_FAILED });
  }

  override save(run: AgentRun): boolean {
    const owner = ownerOf(run);
    if (this.erased?.hasUser(owner) || this.erased?.hasRun(run.id)) return false;
    super.save(run);
    this.changes.mark(run.id);
    return true;
  }

  override delete(id: string): boolean {
    const deleted = super.delete(id);
    if (deleted) this.changes.mark(id);
    return deleted;
  }

  override flush(): Promise<void> {
    return this.changes.queue.flush();
  }

  finalFlush(): Promise<FinalFlushResult> {
    return this.changes.queue.finalFlush();
  }
}

/** Written through on every change, like the JSON file (SPEC-ROUTINE-001 design.md D2); only the changed rows. */
export class SqliteRoutineStore implements RoutineStore {
  private readonly rows: RecordRows<Routine>;
  private routines: Routine[];
  /** The routines of erased users as the store last had them, by id (save). */
  private readonly forgotten = new Map<string, Routine>();

  constructor(
    private readonly db: AppDatabase,
    private readonly options: SqliteStoreOptions,
  ) {
    this.rows = new RecordRows<Routine>(db, "routines");
    this.routines = this.rows.load();
  }

  initial(): Routine[] {
    return [...this.routines];
  }

  async save(all: readonly Routine[]): Promise<boolean> {
    // review N-4: the service forgets an erased user after the store; until then its list still holds that user's
    // routines as they were. Those are left out; a new or changed one of an erased user refuses the whole save.
    const routines: Routine[] = [];
    for (const routine of all) {
      if (!this.options.erased?.hasUser(routine.userId)) routines.push(routine);
      else if (this.forgotten.get(routine.id) !== routine) return false;
    }
    // The service replaces a changed routine with a new object and never edits one in place.
    const known = new Map(this.routines.map((routine) => [routine.id, routine]));
    const kept = new Set(routines.map((routine) => routine.id));
    try {
      transaction(this.db, () => {
        for (const routine of routines) if (known.get(routine.id) !== routine) this.rows.put(routine);
        for (const id of known.keys()) if (!kept.has(id)) this.rows.remove(id);
      });
    } catch (error) {
      this.options.logger.error({ path: this.options.path, ...errorCodes(error) }, "Routines write failed");
      throw error;
    }
    this.routines = routines;
    // Once the service's list has none of them, they are not looked for again.
    const listed = new Set(all.map((routine) => routine.id));
    for (const id of this.forgotten.keys()) if (!listed.has(id)) this.forgotten.delete(id);
    return true;
  }

  /** Memory only, for eraseUserRecords. */
  forget(userId: string): void {
    for (const routine of this.routines) if (routine.userId === userId) this.forgotten.set(routine.id, routine);
    this.routines = this.routines.filter((routine) => routine.userId !== userId);
  }
}

/** The rows are erased, but the file still holds parts of them: rewrite it again later (design.md §6). */
export class RewriteFailedError extends Error {}

export interface EraseOptions {
  /** More of the user's rows, removed in the same transaction (the withdrawal's account rows and usage). */
  also?: () => void;
  /** Test seam: replaces the rewrite of the file. */
  rewrite?: (db: AppDatabase) => void;
}

/**
 * Removes one user's records from the database and the stores' memory, then rewrites the file and empties the WAL:
 * afterwards neither holds them. When the rewrite fails the records stay erased and it throws RewriteFailedError; call
 * the rewrite again later, until it succeeds. The withdrawal marks the user erased first, so a late save is refused.
 */
// @MX:WARN: [AUTO] The services may still hold the erased objects; only the stores' refusal keeps them out.
// @MX:REASON: A summary or a run step that ends after the erase saves what it holds (design.md §7.1, AC-017 f).
// @MX:SPEC: SPEC-AUTH-001 REQ-017
export function eraseUserRecords(
  db: AppDatabase,
  userId: string,
  stores: { tasks: SqliteTaskStore; runs: SqliteRunStore; routines: SqliteRoutineStore },
  { also, rewrite = rewriteFile }: EraseOptions = {},
): void {
  transaction(db, () => {
    for (const table of ["tasks", "runs", "routines"] as const) db.prepare(`DELETE FROM ${table} WHERE user_id = ?`).run(userId);
    also?.();
  });
  // A row still waiting for its write is now absent from memory, so that write deletes instead of inserting.
  for (const task of stores.tasks.listByUser(userId)) stores.tasks.delete(task.id);
  for (const run of stores.runs.listByUser(userId)) stores.runs.delete(run.id);
  stores.routines.forget(userId);
  try {
    rewrite(db);
  } catch (error) {
    throw new RewriteFailedError("The records are erased, but the database file could not be rewritten and may still hold parts of them", { cause: error });
  }
}
