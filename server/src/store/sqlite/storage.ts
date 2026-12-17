import type { AppConfig } from "../../config.js";
import { DailyUserQuota } from "../../domain/userQuota.js";
import type { Logger } from "../../logger.js";
import type { FinalFlushResult } from "../writeQueue.js";
import { SqliteAccountStore } from "./accountStore.js";
import { openDatabase } from "./database.js";
import { checkNodeVersion } from "./nodeVersion.js";
import { eraseUserRecords, SqliteRoutineStore, SqliteRunStore, SqliteTaskStore } from "./recordStores.js";
import { SqliteDailyUsage } from "./usage.js";

/** Everything accounts mode keeps, in one database this process alone has open. */
export interface AccountsStorage {
  tasks: SqliteTaskStore;
  runs: SqliteRunStore;
  routines: SqliteRoutineStore;
  usage: SqliteDailyUsage;
  /** The one limit object for createContainer (plan §F.2). */
  quota: DailyUserQuota;
  /** Accounts, logins and consents; every change is written before it is answered, so there is nothing to flush. */
  accounts: SqliteAccountStore;
  eraseUserRecords(userId: string): void;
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
  { logger, nodeVersion = process.versions.node, clock }: { logger: Logger; nodeVersion?: string; clock?: () => Date },
): Promise<AccountsStorage> {
  checkNodeVersion(nodeVersion, { realCalls: config.provider === "kat", logger });
  const path = config.databaseFile;
  const db = await openDatabase(path, { logger });
  try {
    const options = { path, logger };
    const tasks = new SqliteTaskStore(db, options);
    const runs = new SqliteRunStore(db, options);
    const routines = new SqliteRoutineStore(db, options);
    const usage = new SqliteDailyUsage(db, { ...options, ...(clock && { clock }) });
    return {
      tasks,
      runs,
      routines,
      usage,
      quota: new DailyUserQuota(config.userLimits, usage),
      accounts: new SqliteAccountStore(db),
      eraseUserRecords: (userId) => eraseUserRecords(db, userId, { tasks, runs, routines }),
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
