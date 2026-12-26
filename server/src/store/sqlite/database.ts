import { chmodSync, closeSync, existsSync, mkdirSync, openSync, rmSync } from "node:fs";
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
   CREATE TABLE moved_records (
     kind TEXT NOT NULL,
     id TEXT NOT NULL,
     PRIMARY KEY (kind, id)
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
  // Version 2, logins (design.md §3). Times are milliseconds, last_iat is the provider's clock in seconds. Tokens, nonces
  // and ID tokens are stored as SHA-256 only; provider_token is encrypted with AUTH_SECRET.
  `CREATE TABLE identities (
     provider TEXT NOT NULL,
     sub TEXT NOT NULL,
     user_id TEXT NOT NULL UNIQUE REFERENCES accounts(id) ON DELETE CASCADE,
     last_iat INTEGER NOT NULL DEFAULT 0,
     last_login_at INTEGER NOT NULL,
     provider_token TEXT,
     PRIMARY KEY (provider, sub)
   ) STRICT;
   CREATE TABLE sessions (
     id TEXT PRIMARY KEY,
     user_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
     created_at INTEGER NOT NULL,
     last_issued_at INTEGER NOT NULL,
     revoked_at INTEGER
   ) STRICT;
   CREATE INDEX sessions_by_user ON sessions(user_id);
   CREATE TABLE token_pairs (
     session_id TEXT NOT NULL REFERENCES sessions(id) ON DELETE CASCADE,
     seq INTEGER NOT NULL,
     access_hash TEXT NOT NULL UNIQUE,
     refresh_hash TEXT NOT NULL UNIQUE,
     access_expires_at INTEGER NOT NULL,
     used_at INTEGER,
     PRIMARY KEY (session_id, seq)
   ) STRICT;
   CREATE TABLE challenges (
     id TEXT PRIMARY KEY,
     provider TEXT NOT NULL,
     nonce_hash TEXT NOT NULL,
     expires_at INTEGER NOT NULL
   ) STRICT;
   CREATE INDEX challenges_by_expiry ON challenges(expires_at);
   CREATE TABLE used_id_tokens (
     hash TEXT PRIMARY KEY,
     expires_at INTEGER NOT NULL
   ) STRICT;
   CREATE INDEX used_id_tokens_by_expiry ON used_id_tokens(expires_at);`,
  // Version 3, withdrawals (design.md §7). A withdrawal row names its user only until the records are erased; then
  // only what the provider needs stays: Kakao's member number or Apple's encrypted token, at most 7 days. subject and
  // subject_key are HMACs of (provider, sub); the other tables name nobody.
  `CREATE TABLE withdrawals (
     id TEXT PRIMARY KEY,
     user_id TEXT UNIQUE,
     provider TEXT NOT NULL,
     subject_key TEXT NOT NULL,
     stage TEXT NOT NULL CHECK (stage IN ('erase', 'rewrite', 'notify')),
     revoke_sub TEXT,
     revoke_token TEXT,
     started_at INTEGER NOT NULL,
     tries INTEGER NOT NULL DEFAULT 0,
     next_try_at INTEGER,
     calls TEXT NOT NULL DEFAULT '[]'
   ) STRICT;
   CREATE INDEX withdrawals_by_subject ON withdrawals(subject_key);
   CREATE TABLE withdrawn_tokens (
     hash TEXT PRIMARY KEY,
     expires_at INTEGER NOT NULL
   ) STRICT;
   CREATE INDEX withdrawn_tokens_by_expiry ON withdrawn_tokens(expires_at);
   CREATE TABLE provider_events (
     provider TEXT NOT NULL,
     jti TEXT NOT NULL,
     received_at INTEGER NOT NULL,
     PRIMARY KEY (provider, jti)
   ) STRICT;
   CREATE TABLE provider_revocations (
     subject TEXT PRIMARY KEY,
     started_at INTEGER NOT NULL,
     ended_at INTEGER
   ) STRICT;`,
  // Version 4, phone numbers (design.md §8). A number has one owner; codes are HMACs and last 3 minutes. Both go with the
  // account (ON DELETE CASCADE), so a withdrawal leaves no number behind. verified_by is "fake" for the practice codes
  // or the vendor's name: a server that sends real codes trusts only the vendor's (PR④ review S1).
  `CREATE TABLE phones (
     user_id TEXT PRIMARY KEY REFERENCES accounts(id) ON DELETE CASCADE,
     phone TEXT NOT NULL UNIQUE,
     verified_at INTEGER NOT NULL,
     verified_by TEXT NOT NULL
   ) STRICT;
   CREATE TABLE phone_codes (
     user_id TEXT PRIMARY KEY REFERENCES accounts(id) ON DELETE CASCADE,
     phone TEXT NOT NULL,
     code_hash TEXT NOT NULL,
     expires_at INTEGER NOT NULL,
     tries INTEGER NOT NULL DEFAULT 0
   ) STRICT;
   CREATE INDEX phone_codes_by_expiry ON phone_codes(expires_at);`,
];

export const SCHEMA_VERSION = MIGRATIONS.length;

/** Tables of version 1; a database without them is another program's, whatever its version number says. */
const OUR_TABLES = ["accounts", "consents", "usage", "moved_records", "tasks", "runs", "routines"];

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
    const created = createFile(path);
    if (!created) {
      // Through a read-only connection first: even closing a writable one changes a file that has a WAL. A file that
      // another server has locked fails here already.
      const look = new DatabaseSync(path, { readOnly: true, timeout: 0 });
      try {
        checkOurs(look);
      } finally {
        closeQuietly(look);
      }
    }
    db = new DatabaseSync(path, { timeout: 0 });
    // Before the first read: in this mode SQLite takes the lock once and keeps it, also against readers.
    db.exec("PRAGMA locking_mode = EXCLUSIVE");
    db.exec("BEGIN EXCLUSIVE; COMMIT");
    checkOurs(db); // again, now that nobody else can change it
    closeToOthers(path);
    db.exec("PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON; PRAGMA secure_delete = ON; PRAGMA temp_store = MEMORY");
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

/**
 * Writes the whole database anew and empties the WAL, so no byte of a deleted row stays in either file. secure_delete
 * alone is not enough: SQLite 3.47 leaves parts of old rows in pages it rearranged (seen in kolbi.db after an erase).
 */
// @MX:WARN: [AUTO] Synchronous: the server answers nothing meanwhile, and VACUUM needs about the database's size in memory.
// @MX:REASON: Measured on an M-series Mac with 10,000 records: about 0.12 s at 42 MB and 0.28 s at 103 MB, growing with the
// size. It also needs free disk space of that size for the WAL.
// @MX:SPEC: SPEC-AUTH-001 REQ-017
export function rewriteFile(db: AppDatabase): void {
  db.exec("VACUUM");
  const result = db.prepare("PRAGMA wal_checkpoint(TRUNCATE)").get();
  if (result?.busy !== 0) throw new Error("The WAL could not be emptied");
}

/** True when the file is new. SQLite gives the WAL the mode of the database file, so it is set before the first open. */
function createFile(path: string): boolean {
  mkdirSync(dirname(path), { recursive: true });
  // An existing file is never opened here: closing it would drop the locks this process holds on it (POSIX).
  if (existsSync(path)) return false;
  closeSync(openSync(path, "wx", 0o600));
  return true;
}

/** Only after the lock, and only for a database of ours. */
function closeToOthers(path: string): void {
  for (const file of [path, `${path}-wal`]) if (existsSync(file)) chmodSync(file, 0o600);
  // Under the exclusive lock SQLite keeps this index in memory; the file is left over from a crash or the first look.
  rmSync(`${path}-shm`, { force: true });
}

/** An empty database is ours to fill. Reads only. */
function checkOurs(db: AppDatabase): void {
  const tables = new Set(db.prepare("SELECT name FROM sqlite_master WHERE type = 'table'").all().map((row) => row.name));
  const version = Number(pragma(db, "user_version"));
  if (version === 0 && tables.size === 0) return;
  if (version === 0 || !OUR_TABLES.every((name) => tables.has(name))) throw new Error("it belongs to another program");
  if (version > SCHEMA_VERSION) throw new Error("it was written by a newer server");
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
  if (version < SCHEMA_VERSION) applySchema(db, MIGRATIONS.slice(version), SCHEMA_VERSION);
  // PR④ re-review Nit-B: an early build of version 4 made `phones` without verified_by; refuse it by name.
  const phones = db.prepare("PRAGMA table_info(phones)").all().map((row) => row.name);
  if (phones.length > 0 && !phones.includes("verified_by")) {
    throw new Error("its phones table is from an early test build (no verified_by); delete this practice database and start again");
  }
}

/** All steps and the version number, or nothing. */
export function applySchema(db: AppDatabase, steps: readonly string[], version: number): void {
  transaction(db, () => {
    for (const step of steps) db.exec(step);
    db.exec(`PRAGMA user_version = ${version}`);
  });
}
