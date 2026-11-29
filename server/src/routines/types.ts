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

export interface Routine {
  id: string;
  kind: "reminder";
  title: string;
  schedule: RoutineSchedule;
  openUrl: string | null;
  enabled: boolean;
  createdAt: string;
  updatedAt: string;
  version: number;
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
