import { describe, expect, it } from "vitest";
import { InvalidRunTransitionError, RUN_TRANSITIONS, assertRunTransition, canRunTransition, isTerminalRun } from "./stateMachine.js";
import type { RunStatus } from "./types.js";

// SPEC-AGENT-001 M1: run status transitions (REQ-001, design §2.3; AC-001a table side, AC-008e "all transitions in the table").

const ALL: RunStatus[] = [
  "planning",
  "awaiting_plan_approval",
  "running",
  "awaiting_confirm",
  "waiting_user",
  "summarizing",
  "completed",
  "failed",
  "canceled",
  "refused",
];

/** design.md §2.3, row by row (the "any open state -> canceled" row is expanded). */
const ALLOWED: [RunStatus, RunStatus][] = [
  ["planning", "awaiting_plan_approval"],
  ["planning", "running"],
  ["planning", "refused"],
  ["planning", "failed"],
  ["planning", "canceled"],
  ["awaiting_plan_approval", "running"],
  ["awaiting_plan_approval", "canceled"],
  ["running", "awaiting_confirm"],
  ["running", "waiting_user"],
  ["running", "awaiting_plan_approval"],
  ["running", "refused"],
  ["running", "summarizing"],
  ["running", "failed"],
  ["running", "canceled"],
  ["awaiting_confirm", "running"],
  ["awaiting_confirm", "waiting_user"],
  ["awaiting_confirm", "failed"],
  ["awaiting_confirm", "canceled"],
  ["waiting_user", "running"],
  ["waiting_user", "canceled"],
  ["summarizing", "completed"],
  ["summarizing", "canceled"],
];

describe("run state machine (design §2.3)", () => {
  it("allows exactly the table's transitions", () => {
    const actual = ALL.flatMap((from) => ALL.filter((to) => canRunTransition(from, to)).map((to) => `${from}->${to}`)).sort();
    expect(actual).toEqual(ALLOWED.map(([from, to]) => `${from}->${to}`).sort());
    expect(Object.keys(RUN_TRANSITIONS).sort()).toEqual([...ALL].sort());
  });

  it("the happy path of AC-001a is valid, and anything outside the table throws", () => {
    const path: RunStatus[] = ["planning", "awaiting_plan_approval", "running", "summarizing", "completed"];
    for (let i = 1; i < path.length; i++) expect(() => assertRunTransition(path[i - 1]!, path[i]!)).not.toThrow();
    expect(() => assertRunTransition("completed", "running")).toThrow(InvalidRunTransitionError);
    expect(() => assertRunTransition("planning", "completed")).toThrow(InvalidRunTransitionError);
    expect(() => assertRunTransition("awaiting_plan_approval", "awaiting_confirm")).toThrow(InvalidRunTransitionError);
    expect(() => assertRunTransition("waiting_user", "summarizing")).toThrow(InvalidRunTransitionError);
  });

  it("terminal states have no way out", () => {
    for (const status of ALL) {
      const terminal = ["completed", "failed", "canceled", "refused"].includes(status);
      expect(isTerminalRun(status)).toBe(terminal);
      if (terminal) expect(RUN_TRANSITIONS[status]).toEqual([]);
    }
  });

  it("restart interruption: running and awaiting_confirm may fail (interrupted)", () => {
    expect(canRunTransition("running", "failed")).toBe(true);
    expect(canRunTransition("awaiting_confirm", "failed")).toBe(true);
    expect(canRunTransition("awaiting_plan_approval", "failed")).toBe(false);
    expect(canRunTransition("waiting_user", "failed")).toBe(false);
  });
});
