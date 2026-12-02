import { describe, expect, it } from "vitest";
import {
  MAX_PENDING_SCHEDULED,
  SCHEDULE_HORIZON_MS,
  SCHEDULE_LATE_WINDOW_MS,
  SCHEDULE_MIN_LEAD_MS,
  SCHEDULER_TICK_MS,
  dueDecision,
  validCallAt,
} from "./schedule.js";
import { canTransition } from "./stateMachine.js";
import { type TaskStatus, isActiveCall, isTerminal } from "./types.js";

// acceptance.md: "now" = 2026-12-02T23:30:00+09:00 (Wednesday).
const NOW = new Date("2026-12-02T14:30:00Z");

describe("schedule limits (SPEC-SCHED-001 OD-2, OD-4)", () => {
  it("uses the decided values", () => {
    expect(SCHEDULE_MIN_LEAD_MS).toBe(60_000);
    expect(SCHEDULE_HORIZON_MS).toBe(30 * 24 * 3600_000);
    expect(SCHEDULE_LATE_WINDOW_MS).toBe(10 * 60_000);
    expect(MAX_PENDING_SCHEDULED).toBe(20);
    expect(SCHEDULER_TICK_MS).toBe(15_000);
  });
});

describe("validCallAt (SPEC-SCHED-001 REQ-002, AC-002 table)", () => {
  it.each([
    ["2026-12-03T10:00:00+09:00", true, "tomorrow 10:00 Seoul, across midnight"],
    ["2026-12-03T01:00:00Z", true, "the same instant in UTC"],
    ["2026-12-02T23:31:00+09:00", true, "exactly one minute ahead"],
    ["2026-12-02T23:30:59+09:00", false, "inside one minute"],
    ["2026-12-02T23:00:00+09:00", false, "in the past"],
    ["2027-01-01T23:30:00+09:00", true, "exactly 30 days ahead"],
    ["2027-01-01T23:30:01+09:00", false, "beyond 30 days"],
    ["2026-12-03T10:00:00", false, "no offset"],
    ["2026-12-30T24:00:00+09:00", false, "hour 24 does not exist"],
    ["2026-12-32T10:00:00+09:00", false, "day 32 does not exist"],
    ["2026-12-31T10:00:00+09:00", true, "last day of the month"],
    ["내일 10시", false, "not a timestamp"],
    ["2026-02-30T10:00:00+09:00", false, "Feb 30 (Date.parse rolls it over)"],
    ["2026-13-01T10:00:00+09:00", false, "month 13"],
    ["2026-12-03T10:00:00.500+09:00", true, "fractional seconds"],
    ["2026-12-03T01:00:00-00:00", true, "negative zero offset"],
  ])("%s -> %s (%s)", (raw, ok) => {
    expect(validCallAt(raw, NOW)).toBe(ok ? raw : null);
  });
});

describe("dueDecision (SPEC-SCHED-001 REQ-005, REQ-006)", () => {
  const callAt = "2026-12-03T10:00:00+09:00";
  it.each([
    ["2026-12-03T09:59:59+09:00", "wait"],
    ["2026-12-03T10:00:00+09:00", "fire"],
    ["2026-12-03T10:05:00+09:00", "fire"],
    ["2026-12-03T10:10:00+09:00", "fire"],
    ["2026-12-03T10:10:01+09:00", "missed"],
  ])("at %s -> %s", (at, decision) => {
    expect(dueDecision(callAt, new Date(at))).toBe(decision);
  });
});

describe("scheduled state machine (SPEC-SCHED-001 AC-001)", () => {
  const ALL: TaskStatus[] = [
    "scheduled",
    "planning",
    "awaiting_approval",
    "dialing",
    "ringing",
    "in_progress",
    "summarizing",
    "completed",
    "failed",
    "canceled",
  ];

  it("leaves scheduled only for planning, canceled or failed", () => {
    const allowed = ALL.filter((to) => canTransition("scheduled", to));
    expect(allowed).toEqual(["planning", "failed", "canceled"]);
  });

  it("adds the schedule-branch transitions and nothing else", () => {
    expect(canTransition("awaiting_approval", "failed")).toBe(true);
    expect(canTransition("planning", "scheduled")).toBe(true);
    expect(canTransition("awaiting_approval", "scheduled")).toBe(true);
    for (const from of ["dialing", "ringing", "in_progress", "summarizing", "completed", "failed", "canceled"] as const) {
      expect(canTransition(from, "scheduled")).toBe(false);
    }
  });

  it("is neither a live call nor terminal", () => {
    expect(isActiveCall("scheduled")).toBe(false);
    expect(isTerminal("scheduled")).toBe(false);
  });
});
