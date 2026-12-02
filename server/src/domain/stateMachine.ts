import type { TaskStatus } from "./types.js";

// SPEC-SCHED-001 design.md §1: planning/awaiting_approval -> scheduled and awaiting_approval -> failed are used only by
// the schedule branch (tasks with callAt); CallService checks callAt before taking them.
const TRANSITIONS: Record<TaskStatus, readonly TaskStatus[]> = {
  scheduled: ["planning", "failed", "canceled"],
  planning: ["awaiting_approval", "failed", "canceled", "scheduled"],
  awaiting_approval: ["dialing", "canceled", "failed", "scheduled"],
  dialing: ["ringing", "in_progress", "summarizing", "failed", "canceled"],
  ringing: ["in_progress", "summarizing", "failed", "canceled"],
  in_progress: ["summarizing", "failed", "canceled"],
  summarizing: ["completed", "failed"],
  completed: [],
  failed: [],
  canceled: [],
};

export class InvalidTransitionError extends Error {
  constructor(
    readonly from: TaskStatus,
    readonly to: TaskStatus,
  ) {
    super(`Cannot move task from "${from}" to "${to}"`);
  }
}

export function canTransition(from: TaskStatus, to: TaskStatus): boolean {
  return TRANSITIONS[from].includes(to);
}

export function assertTransition(from: TaskStatus, to: TaskStatus): void {
  if (!canTransition(from, to)) throw new InvalidTransitionError(from, to);
}
