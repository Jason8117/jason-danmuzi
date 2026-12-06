import type { RunStatus } from "./types.js";

// SPEC-AGENT-001 design.md §2.3. "Any open state -> canceled" is spelled out per state; running/awaiting_confirm ->
// failed also covers the restart case (interrupted).
export const RUN_TRANSITIONS: Readonly<Record<RunStatus, readonly RunStatus[]>> = {
  planning: ["awaiting_plan_approval", "running", "refused", "failed", "canceled"],
  awaiting_plan_approval: ["running", "canceled"],
  running: ["awaiting_confirm", "waiting_user", "awaiting_plan_approval", "refused", "summarizing", "failed", "canceled"],
  awaiting_confirm: ["running", "waiting_user", "failed", "canceled"],
  waiting_user: ["running", "canceled"],
  summarizing: ["completed", "canceled"],
  completed: [],
  failed: [],
  canceled: [],
  refused: [],
};

export class InvalidRunTransitionError extends Error {
  constructor(
    readonly from: RunStatus,
    readonly to: RunStatus,
  ) {
    super(`Cannot move run from "${from}" to "${to}"`);
  }
}

export function canRunTransition(from: RunStatus, to: RunStatus): boolean {
  return RUN_TRANSITIONS[from].includes(to);
}

export function assertRunTransition(from: RunStatus, to: RunStatus): void {
  if (!canRunTransition(from, to)) throw new InvalidRunTransitionError(from, to);
}

export function isTerminalRun(status: RunStatus): boolean {
  return RUN_TRANSITIONS[status].length === 0;
}
