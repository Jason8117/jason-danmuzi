import type { AppConfig } from "../../config.js";
import { DailyUserQuota } from "../../domain/userQuota.js";
import type { Logger } from "../../logger.js";
import type { FinalFlushResult } from "../writeQueue.js";
import { SqliteAccountStore } from "./accountStore.js";
import { ErasedUsers } from "../erasedUsers.js";
import { type AppDatabase, openDatabase, rewriteFile } from "./database.js";
import { checkNodeVersion } from "./nodeVersion.js";
import { eraseUserRecords, RewriteFailedError, SqliteRoutineStore, SqliteRunStore, SqliteTaskStore } from "./recordStores.js";
import { SqliteDailyUsage } from "./usage.js";
import { SqlitePhoneStore } from "./phoneStore.js";

/** Everything accounts mode keeps, in one database this process alone has open. */
export interface AccountsStorage {
  /** The open database, for the withdrawal's own rows (design.md §7.1). */
  db: AppDatabase;
  /** Users and runs whose records a withdrawal erased; their late saves are refused. */
  erased: ErasedUsers;
  tasks: SqliteTaskStore;
  runs: SqliteRunStore;
  routines: SqliteRoutineStore;
  usage: SqliteDailyUsage;
  /** The one limit object for createContainer (plan §F.2). */
  quota: DailyUserQuota;
  /** Accounts, logins and consents; every change is written before it is answered, so there is nothing to flush. */
  accounts: SqliteAccountStore;
  /** Confirmed numbers and waiting codes (design.md §8); they go with the account. */
  phones: SqlitePhoneStore;
  eraseUserRecords(userId: string): void;
  /**
   * design.md §7.1 step 5: marks the user and their runs erased (later saves are refused), then removes their records,
   * account, logins and consents, moves today's counts to `subjectKey` and drops the user id from the withdrawal row, in
   * one transaction, then rewrites the file. `rewritten` false: call rewrite() until it succeeds.
   */
  eraseUser(userId: string, withdrawalId: string, subjectKey: string): { taskIds: string[]; runIds: string[]; rewritten: boolean };
  /** VACUUM and an empty WAL; false when it failed. */
  rewrite(): boolean;
  /** The shutdown handler's `store`: every store's last write, and the first failure if any. */
  finalFlush(): Promise<FinalFlushResult>;
  /** Frees the lock; only after finalFlush. */
  close(): void;
}

/**
 * SPEC-AUTH-001 design.md §6. Rejects when Node is too old, the database cannot be opened or another server has it;
 * the caller must then not start. index.ts calls it for AUTH_MODE=accounts only.
 */
export async function openAccountsStorage(
  config: Pick<AppConfig, "databaseFile" | "provider" | "userLimits">,
  {
    logger,
    nodeVersion = process.versions.node,
    clock,
    rewrite,
  }: { logger: Logger; nodeVersion?: string; clock?: () => Date; /** Test seam: replaces the file rewrite after an erase. */ rewrite?: () => void },
): Promise<AccountsStorage> {
  checkNodeVersion(nodeVersion, { realCalls: config.provider === "kat", logger });
  const path = config.databaseFile;
  const db = await openDatabase(path, { logger });
  try {
    const erased = new ErasedUsers();
    const rewriteDb = rewrite ? () => rewrite() : (database: AppDatabase) => rewriteFile(database);
    const options = { path, logger, erased };
    const tasks = new SqliteTaskStore(db, options);
    const runs = new SqliteRunStore(db, options);
    const routines = new SqliteRoutineStore(db, options);
    const usage = new SqliteDailyUsage(db, { ...options, ...(clock && { clock }) });
    return {
      db,
      erased,
      tasks,
      runs,
      routines,
      usage,
      quota: new DailyUserQuota(config.userLimits, usage),
      accounts: new SqliteAccountStore(db, usage),
      phones: new SqlitePhoneStore(db),
      eraseUserRecords: (userId) => eraseUserRecords(db, userId, { tasks, runs, routines }, { rewrite: rewriteDb }),
      eraseUser(userId, withdrawalId, subjectKey) {
        erased.markUser(userId);
        const taskIds = tasks.listByUser(userId).map((task) => task.id);
        const runIds = runs.listByUser(userId).map((run) => run.id);
        for (const id of runIds) erased.markRun(id);
        const also = () => {
          // Identities, logins, token pairs and consents go with the account (ON DELETE CASCADE).
          db.prepare("DELETE FROM accounts WHERE id = ?").run(userId);
          usage.handOver(userId, subjectKey);
          db.prepare("UPDATE withdrawals SET user_id = NULL, stage = 'rewrite' WHERE id = ?").run(withdrawalId);
        };
        try {
          eraseUserRecords(db, userId, { tasks, runs, routines }, { also, rewrite: rewriteDb });
          return { taskIds, runIds, rewritten: true };
        } catch (error) {
          if (!(error instanceof RewriteFailedError)) throw error;
          logger.error({ path }, "The database file could not be rewritten after a withdrawal; it is tried again");
          return { taskIds, runIds, rewritten: false };
        }
      },
      rewrite() {
        try {
          rewriteDb(db);
          return true;
        } catch {
          logger.error({ path }, "The database file could not be rewritten after a withdrawal; it is tried again");
          return false;
        }
      },
      async finalFlush() {
        const results = await Promise.all([tasks, runs, usage].map((store) => store.finalFlush()));
        return results.find((result) => !result.ok) ?? { ok: true };
      },
      close: () => db.close(),
    };
  } catch (error) {
    db.close();
    throw error;
  }
}
