// SPEC-ROUTINE-001 design.md D1.1: the routine shape, shared by the module and the HTTP layer.

export type RoutineFreq = "daily" | "weekly" | "monthly";

export interface RoutineSchedule {
  freq: RoutineFreq;
  /** "HH:mm", Seoul wall clock. */
  time: string;
  /** weekly only: ISO weekdays 1 (Mon) to 7 (Sun), sorted and unique. */
  weekdays?: number[];
  /** monthly only: 1 to 31; shorter months fire on their last day (OD-6). */
  dayOfMonth?: number;
  tz: "Asia/Seoul";
}

/**
 * SPEC-AUTH-001 REQ-014: who a routine stored without an owner belongs to. The same value as auth/principal's
 * OWNER_USER_ID (store/ownership.test.ts); routines/ may not import auth/ (architecture.test.ts, SPEC-ROUTINE-001).
 */
export const OWNERLESS_ROUTINE_USER_ID = "owner";

export interface Routine {
  id: string;
  /** Internal, SPEC-AUTH-001 REQ-008: the user this routine belongs to; never sent to clients. */
  userId: string;
  kind: "reminder";
  title: string;
  schedule: RoutineSchedule;
  openUrl: string | null;
  enabled: boolean;
  createdAt: string;
  updatedAt: string;
  version: number;
}

export type PublicRoutine = Omit<Routine, "userId">;

// @MX:ANCHOR: [AUTO] The public shape of a routine for HTTP responses and routine.updated events.
// @MX:REASON: The stored value carries its owner, which must never leave the server (SPEC-AUTH-001 REQ-008, AC-008 d).
// @MX:SPEC: SPEC-AUTH-001
export function publicRoutine(routine: Routine): PublicRoutine {
  const { userId: _owner, ...rest } = routine;
  return rest;
}

/** POST /v1/routines, already validated (http/schemas.ts). */
export interface RoutineInput {
  title: string;
  schedule: RoutineSchedule;
  openUrl: string | null;
}

/** POST /v1/routines/:id: only the fields to change; `openUrl: null` clears the address. */
export interface RoutinePatch {
  title?: string;
  schedule?: RoutineSchedule;
  openUrl?: string | null;
}

/** OD-11: paused routines count, so the iOS pending-notification limit is never reached. */
export const MAX_ROUTINES = 10;

/** A routine operation that failed in a way the client should see; messages never repeat user input. */
export class RoutineError extends Error {
  constructor(
    readonly statusCode: number,
    readonly code: string,
    message: string,
  ) {
    super(message);
    this.name = "RoutineError";
  }
}
