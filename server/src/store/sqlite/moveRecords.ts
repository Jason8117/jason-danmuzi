import { JsonFileRunStore, serializeRun } from "../../agent/runStore.js";
import { isTerminalRun } from "../../agent/stateMachine.js";
import type { AgentRun } from "../../agent/types.js";
import type { ConsentVersions } from "../../auth/accountStore.js";
import { OWNER_USER_ID } from "../../auth/principal.js";
import type { AppConfig } from "../../config.js";
import { type CallTask, isTerminal } from "../../domain/types.js";
import type { Logger } from "../../logger.js";
import { JsonFileRoutineStore } from "../../routines/routineStore.js";
import { OWNERLESS_ROUTINE_USER_ID, type Routine } from "../../routines/types.js";
import { JsonFileTaskStore } from "../taskStore.js";
import { hasConsent } from "./accountStore.js";
import { closeQuietly, openDatabase, transaction } from "./database.js";
import { RecordRows } from "./recordStores.js";

// SPEC-AUTH-001 REQ-014 (OD-5): the static server's JSON records go to an account only by this explicit move. The
// files are read, never written.

export interface SourceCount<T> {
  records: T[];
  /** Waiting, scheduled or running: the new server would act on them, so they stay behind. */
  unfinished: number;
  /** Already somebody's: never given to another account. */
  otherOwner: number;
}

export interface Movable {
  tasks: SourceCount<CallTask>;
  runs: SourceCount<AgentRun>;
  routines: SourceCount<Routine>;
}

export type Moved = Record<keyof Movable, { moved: number; skipped: number }>;

type Files = Pick<AppConfig, "DATA_FILE" | "runsFile" | "routinesFile">;

/** The stores' own readers give a record without an owner to the static user; a missing file holds no records. */
export async function readMovable(files: Files, logger: Logger): Promise<Movable> {
  const split = <T extends { userId: string }>(all: readonly T[], finished: (record: T) => boolean, staticUser = OWNER_USER_ID): SourceCount<T> => {
    const mine = all.filter((record) => record.userId === staticUser);
    const records = mine.filter(finished);
    return { records, unfinished: mine.length - records.length, otherOwner: all.length - mine.length };
  };
  const tasks = await JsonFileTaskStore.open(files.DATA_FILE, { logger });
  const runs = await JsonFileRunStore.open(files.runsFile, { logger });
  const routines = await JsonFileRoutineStore.open(files.routinesFile, { logger });
  return {
    tasks: split(tasks.list(), (task) => isTerminal(task.status)),
    runs: split(runs.list(), (run) => isTerminalRun(run.status)),
    routines: split(routines.initial(), () => true, OWNERLESS_ROUTINE_USER_ID),
  };
}

/**
 * Moves everything or nothing, to an account that has agreed to the versions the server asks for now. Each record moves once ever: `moved_records`
 * remembers its kind and id (no user), so one the user deleted later, or whose account is gone, never comes back.
 */
export async function moveTo(userId: string, movable: Movable, databaseFile: string, versions: ConsentVersions, logger: Logger): Promise<Moved> {
  // Taking the lock also makes sure no accounts server is running on this database.
  const db = await openDatabase(databaseFile, { logger, mustExist: true });
  try {
    return transaction(db, () => {
      if (!db.prepare("SELECT 1 FROM accounts WHERE id = ?").get(userId)) throw new Error("There is no account with this id");
      if (!hasConsent(db, userId, versions)) throw new Error("This account has not agreed to the current terms yet");
      const mark = db.prepare("INSERT INTO moved_records (kind, id) VALUES (?, ?) ON CONFLICT DO NOTHING");
      const insert = <T extends CallTask | AgentRun | Routine>(kind: keyof Movable, records: readonly T[], serialize?: (record: T) => T) => {
        const rows = new RecordRows<T>(db, kind, serialize);
        let moved = 0;
        for (const record of records) {
          if (mark.run(kind, record.id).changes === 0) continue;
          rows.put({ ...record, userId });
          moved += 1;
        }
        return { moved, skipped: records.length - moved };
      };
      return {
        tasks: insert("tasks", movable.tasks.records),
        runs: insert("runs", movable.runs.records, serializeRun),
        routines: insert("routines", movable.routines.records),
      };
    });
  } finally {
    closeQuietly(db);
  }
}
