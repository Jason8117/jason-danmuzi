import { randomUUID } from "node:crypto";
import type { EventBus } from "../events/eventBus.js";
import type { RoutineStore } from "./routineStore.js";
import { MAX_ROUTINES, type Routine, RoutineError, type RoutineInput, type RoutinePatch } from "./types.js";

export interface RoutineServiceOptions {
  now?: () => Date;
  newId?: () => string;
}

const notFound = () => new RoutineError(404, "routine_not_found", "Routine not found");

// @MX:ANCHOR: [AUTO] Every routine change (six routes, the container) goes through this service's serial section.
// @MX:REASON: design.md D2: read → check (incl. the limit) → save → swap memory → publish must never interleave,
// and memory changes only after a successful write.
// @MX:SPEC: SPEC-ROUTINE-001
export class RoutineService {
  private routines: Routine[];
  /** Serializes mutations. Never rejects, so a failed operation cannot block the next one. */
  private tail: Promise<unknown> = Promise.resolve();
  private readonly now: () => Date;
  private readonly newId: () => string;

  constructor(
    private readonly store: RoutineStore,
    private readonly bus: EventBus,
    options: RoutineServiceOptions = {},
  ) {
    this.routines = store.initial();
    this.now = options.now ?? (() => new Date());
    this.newId = options.newId ?? randomUUID;
  }

  /** One user's routines in creation order, oldest first. Reads never wait for the serial section. */
  list(userId: string): Routine[] {
    return this.routines.filter((r) => r.userId === userId);
  }

  /** Every user's routines, for the start log: a count only. */
  countAll(): number {
    return this.routines.length;
  }

  create(userId: string, input: RoutineInput): Promise<Routine> {
    return this.serial(async () => {
      if (this.list(userId).length >= MAX_ROUTINES) {
        throw new RoutineError(409, "routine_limit", `At most ${MAX_ROUTINES} routines`);
      }
      const at = this.now().toISOString();
      const routine: Routine = {
        id: this.newId(),
        userId,
        kind: "reminder",
        title: input.title,
        schedule: input.schedule,
        openUrl: input.openUrl,
        enabled: true,
        createdAt: at,
        updatedAt: at,
        version: 1,
      };
      await this.commit([...this.routines, routine]);
      this.bus.publish({ type: "routine.updated", userId: routine.userId, routine });
      return routine;
    });
  }

  update(userId: string, id: string, patch: RoutinePatch): Promise<Routine> {
    return this.change(userId, id, (current) => ({
      ...current,
      ...(patch.title !== undefined ? { title: patch.title } : {}),
      ...(patch.schedule !== undefined ? { schedule: patch.schedule } : {}),
      ...(patch.openUrl !== undefined ? { openUrl: patch.openUrl } : {}),
    }));
  }

  pause(userId: string, id: string): Promise<Routine> {
    return this.change(userId, id, (current) => (current.enabled ? { ...current, enabled: false } : undefined));
  }

  resume(userId: string, id: string): Promise<Routine> {
    return this.change(userId, id, (current) => (current.enabled ? undefined : { ...current, enabled: true }));
  }

  delete(userId: string, id: string): Promise<void> {
    return this.serial(async () => {
      const routine = this.owned(userId, id);
      if (!routine) throw notFound();
      await this.commit(this.routines.filter((r) => r.id !== id));
      this.bus.publish({ type: "routine.deleted", userId: routine.userId, routineId: id });
    });
  }

  /** Undefined for another user's routine exactly as for a missing one (SPEC-AUTH-001 REQ-008). */
  /** SPEC-AUTH-001 design.md §7.1 step 5: the user's routines leave memory after their rows. */
  forgetUser(userId: string): Promise<void> {
    return this.serial(async () => {
      this.routines = this.routines.filter((routine) => routine.userId !== userId);
    });
  }

  private owned(userId: string, id: string): Routine | undefined {
    return this.routines.find((r) => r.id === id && r.userId === userId);
  }

  /** `edit` returns the new value, or undefined when nothing changes (no version, no event). */
  private change(userId: string, id: string, edit: (current: Routine) => Routine | undefined): Promise<Routine> {
    return this.serial(async () => {
      const current = this.owned(userId, id);
      if (!current) throw notFound();
      const edited = edit(current);
      if (!edited) return current;
      const routine: Routine = { ...edited, version: current.version + 1, updatedAt: this.now().toISOString() };
      await this.commit(this.routines.map((r) => (r.id === id ? routine : r)));
      this.bus.publish({ type: "routine.updated", userId: routine.userId, routine });
      return routine;
    });
  }

  /** Saves, then swaps memory; a failed write leaves memory as it was. */
  private async commit(next: Routine[]): Promise<void> {
    let saved: boolean | void;
    try {
      saved = await this.store.save(next);
    } catch {
      throw new RoutineError(500, "routine_save_failed", "Routine could not be saved");
    }
    // The store refused a routine of an erased user (design.md §7.1): as if it was never there.
    if (saved === false) throw notFound();
    this.routines = next;
  }

  private serial<T>(operation: () => Promise<T>): Promise<T> {
    const run = this.tail.then(operation);
    this.tail = run.catch(() => {});
    return run;
  }
}
