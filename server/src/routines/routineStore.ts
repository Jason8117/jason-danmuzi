import * as nodeFs from "node:fs/promises";
import { dirname } from "node:path";
import { z } from "zod";
import { logger as defaultLogger, type Logger } from "../logger.js";
import { OWNERLESS_ROUTINE_USER_ID, type Routine } from "./types.js";

// SPEC-ROUTINE-001 design.md D2 (OD-4): its own JSON file beside the task file, written through on every change.
// Deliberately not built on store/taskStore: same atomic write, no debounce, no shutdown flush.

/** The file system calls the store needs; injectable so tests can simulate disk failures. */
export interface RoutineStoreFs {
  readFile(path: string, encoding: "utf8"): Promise<string>;
  writeFile(path: string, data: string, encoding: "utf8"): Promise<void>;
  rename(from: string, to: string): Promise<void>;
  mkdir(path: string, options: { recursive: true }): Promise<unknown>;
}

export interface RoutineStore {
  /** The list as last saved (or loaded at start). */
  initial(): Routine[];
  /**
   * Persists the whole list; rejects when it could not be written. False when the store refused the list because it
   * holds a routine of an erased user (design.md §7.1); void counts as saved.
   */
  save(routines: readonly Routine[]): Promise<boolean | void>;
}

export class InMemoryRoutineStore implements RoutineStore {
  private routines: Routine[];

  constructor(routines: readonly Routine[] = []) {
    this.routines = [...routines];
  }

  initial(): Routine[] {
    return [...this.routines];
  }

  async save(routines: readonly Routine[]): Promise<void> {
    this.routines = [...routines];
  }
}

const StoredRoutine = z.object({
  id: z.string().min(1),
  userId: z.string().min(1).default(OWNERLESS_ROUTINE_USER_ID),
  kind: z.literal("reminder"),
  title: z.string().min(1),
  schedule: z.object({
    freq: z.enum(["daily", "weekly", "monthly"]),
    time: z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/),
    weekdays: z.array(z.number().int().min(1).max(7)).min(1).optional(),
    dayOfMonth: z.number().int().min(1).max(31).optional(),
    tz: z.literal("Asia/Seoul"),
  }),
  openUrl: z.string().nullable(),
  enabled: z.boolean(),
  createdAt: z.string(),
  updatedAt: z.string(),
  version: z.number().int(),
});

export interface JsonFileRoutineStoreOptions {
  fs?: RoutineStoreFs;
  logger?: Logger;
}

export class JsonFileRoutineStore implements RoutineStore {
  private constructor(
    private readonly path: string,
    private readonly fs: RoutineStoreFs,
    private readonly logger: Logger,
    private routines: Routine[],
  ) {}

  /** A missing file is an empty list; a file that is not JSON fails the start, like the task store. */
  static async open(path: string, options: JsonFileRoutineStoreOptions = {}): Promise<JsonFileRoutineStore> {
    const fs = options.fs ?? nodeFs;
    const logger = options.logger ?? defaultLogger;
    let routines: Routine[] = [];
    let raw: string | undefined;
    try {
      raw = await fs.readFile(path, "utf8");
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code !== "ENOENT") throw error;
    }
    if (raw !== undefined) {
      const parsed: unknown = JSON.parse(raw);
      const entries: unknown[] = Array.isArray(parsed) ? parsed : [];
      routines = entries.flatMap((entry) => {
        const result = StoredRoutine.safeParse(entry);
        return result.success ? [result.data as Routine] : [];
      });
      const skipped = entries.length - routines.length;
      // Only the count: titles and urls never reach the logs (REQ-008).
      if (skipped > 0) logger.warn({ skipped }, "Routines file entries skipped");
    }
    return new JsonFileRoutineStore(path, fs, logger, routines);
  }

  initial(): Routine[] {
    return [...this.routines];
  }

  /** Temp file + rename, so a crash never leaves a half-written file. */
  async save(routines: readonly Routine[]): Promise<void> {
    const tmp = `${this.path}.tmp`;
    try {
      await this.fs.mkdir(dirname(this.path), { recursive: true });
      await this.fs.writeFile(tmp, JSON.stringify(routines, null, 2), "utf8");
      await this.fs.rename(tmp, this.path);
    } catch (error) {
      this.logger.error({ path: this.path, code: (error as NodeJS.ErrnoException).code }, "Routines write failed");
      throw error;
    }
    this.routines = [...routines];
  }
}
