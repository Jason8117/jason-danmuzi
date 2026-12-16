import { chmodSync, closeSync, existsSync, mkdirSync, openSync } from "node:fs";
import { dirname } from "node:path";
import type { DatabaseSync } from "node:sqlite";
import type { Logger } from "../../logger.js";

// SPEC-AUTH-001 REQ-013 (OD-4 A), design.md §6: the one database of accounts mode. Static mode never loads
// node:sqlite, so it is imported here, when a database is opened, and nowhere else.

export type AppDatabase = DatabaseSync;

/** One entry per schema version; entry n brings a database from version n to n + 1. Never edit a released entry. */
const MIGRATIONS = [
  `CREATE TABLE accounts (
     id TEXT PRIMARY KEY,
     created_at TEXT NOT NULL
   ) STRICT;
   CREATE TABLE consents (
     user_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
     terms_version TEXT NOT NULL,
     privacy_version TEXT NOT NULL,
     over_14 INTEGER NOT NULL CHECK (over_14 = 1),
     agreed_at TEXT NOT NULL,
     PRIMARY KEY (user_id, terms_version, privacy_version)
   ) STRICT;
   CREATE TABLE usage (
     subject TEXT NOT NULL,
     day TEXT NOT NULL,
     kind TEXT NOT NULL,
     count INTEGER NOT NULL,
     PRIMARY KEY (subject, day, kind)
   ) STRICT;
   ${["tasks", "runs", "routines"]
     .map(
       (table) => `CREATE TABLE ${table} (
     id TEXT PRIMARY KEY,
     user_id TEXT NOT NULL,
     ${table === "tasks" ? "idempotency_key TEXT," : ""}
     updated_at TEXT NOT NULL,
     json TEXT NOT NULL
   ) STRICT;
   CREATE INDEX ${table}_by_user ON ${table}(user_id);`,
     )
     .join("\n")}`,
];

export const SCHEMA_VERSION = MIGRATIONS.length;

export interface OpenDatabaseOptions {
  logger: Logger;
  /** Refuse instead of making a new database (the move command). */
  mustExist?: boolean;
}

/**
 * Opens (or makes) the database and keeps it for this process alone until it is closed. Any failure rejects: the server
 * must not start on an empty store instead.
 */
// @MX:ANCHOR: [AUTO] The single way to open the accounts database: 0600, exclusive lock, WAL, secure_delete, schema.
// @MX:REASON: Two servers on one database would both place each scheduled call, and without secure_delete an erased
// user's records stay in the file (AC-013 d, e).
// @MX:SPEC: SPEC-AUTH-001 REQ-013
export async function openDatabase(path: string, { logger, mustExist = false }: OpenDatabaseOptions): Promise<AppDatabase> {
  if (mustExist && !existsSync(path)) throw new Error("DATABASE_FILE does not exist");
  const { DatabaseSync } = await import("node:sqlite");
  let db: AppDatabase | undefined;
  try {
    const created = prepareFile(path);
    db = new DatabaseSync(path, { timeout: 0 });
    // Before the first read: in this mode SQLite takes the lock once and keeps it, also against readers.
    db.exec("PRAGMA locking_mode = EXCLUSIVE");
    db.exec("PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON; PRAGMA secure_delete = ON; PRAGMA temp_store = MEMORY");
    db.exec("BEGIN EXCLUSIVE; COMMIT");
    if (pragma(db, "journal_mode") !== "wal" || pragma(db, "secure_delete") !== 1) throw new Error("WAL or secure_delete is not available");
    migrateSchema(db);
    if (created) logger.info({ path }, "Accounts database created");
    return db;
  } catch (error) {
    closeQuietly(db);
    // SQLITE_BUSY, in its plain or extended form.
    const busy = ((error as { errcode?: number }).errcode ?? 0) % 256 === 5;
    throw new Error(
      busy ? "DATABASE_FILE is in use by another server; stop it first" : `DATABASE_FILE could not be opened: ${(error as Error).message}`,
      { cause: error },
    );
  }
}

/** Runs `work` as one transaction; nothing of it stays when it throws. */
export function transaction<T>(db: AppDatabase, work: () => T): T {
  db.exec("BEGIN IMMEDIATE");
  try {
    const result = work();
    db.exec("COMMIT");
    return result;
  } catch (error) {
    try {
      db.exec("ROLLBACK");
    } catch {
      // SQLite already rolled back on its own (a full disk, an I/O error).
    }
    throw error;
  }
}

/** Empties the WAL, where the pages from before an erase would otherwise stay. */
export function emptyWal(db: AppDatabase): void {
  const result = db.prepare("PRAGMA wal_checkpoint(TRUNCATE)").get();
  if (result?.busy !== 0) throw new Error("The WAL could not be emptied");
}

/** True when the file is new. SQLite gives the WAL the mode of the database file, so it is set before the first open. */
function prepareFile(path: string): boolean {
  mkdirSync(dirname(path), { recursive: true });
  const created = !existsSync(path);
  // An existing file is never opened here: closing it would drop the locks this process holds on it (POSIX).
  if (created) closeSync(openSync(path, "wx", 0o600));
  for (const file of [path, `${path}-wal`, `${path}-shm`]) if (existsSync(file)) chmodSync(file, 0o600);
  return created;
}

/** `isOpen` is missing below Node 23.11, so closing twice is answered by the error instead. */
export function closeQuietly(db: AppDatabase | undefined): void {
  try {
    db?.close();
  } catch {
    // Never opened, or closed already.
  }
}

function pragma(db: AppDatabase, name: string): unknown {
  return Object.values(db.prepare(`PRAGMA ${name}`).get() ?? {})[0];
}

function migrateSchema(db: AppDatabase): void {
  const version = Number(pragma(db, "user_version"));
  if (version > SCHEMA_VERSION) throw new Error("it was written by a newer server");
  if (version === 0 && db.prepare("SELECT 1 FROM sqlite_master LIMIT 1").get()) throw new Error("it belongs to another program");
  if (version === SCHEMA_VERSION) return;
  transaction(db, () => {
    for (const step of MIGRATIONS.slice(version)) db.exec(step);
    db.exec(`PRAGMA user_version = ${SCHEMA_VERSION}`);
  });
}
