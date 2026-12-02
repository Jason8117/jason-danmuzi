import { describe, expect, it } from "vitest";
import { BUSY_KEEP_HORIZON_MS, busyTimesShapeOk, keepBusyTimes, unexpiredBusyTimes } from "./busyTimes.js";

// SPEC-INTG-001 REQ-019, AC-019: the shape check knows no clock; dropping by time is a separate, clock-bound step.
const range = (start: string, end: string) => ({ start, end });

describe("busyTimesShapeOk (clock-free)", () => {
  const rows: Array<[string, { start: string; end: string }[], boolean]> = [
    ["+09:00 hour", [range("2026-12-05T14:00:00+09:00", "2026-12-05T15:00:00+09:00")], true],
    ["Z of the same instant", [range("2026-12-05T05:00:00Z", "2026-12-05T06:00:00Z")], true],
    ["exactly 24 hours", [range("2026-12-05T00:00:00+09:00", "2026-12-06T00:00:00+09:00")], true],
    ["empty list", [], true],
    ["start == end", [range("2026-12-05T14:00:00+09:00", "2026-12-05T14:00:00+09:00")], false],
    ["end before start", [range("2026-12-05T15:00:00+09:00", "2026-12-05T14:00:00+09:00")], false],
    ["25 hours", [range("2026-12-05T00:00:00+09:00", "2026-12-06T01:00:00+09:00")], false],
    ["no offset", [range("2026-12-05T14:00:00", "2026-12-05T15:00:00+09:00")], false],
    ["no such date", [range("2026-12-32T10:00:00+09:00", "2026-12-32T11:00:00+09:00")], false],
    ["Feb 30 rolls over", [range("2026-02-30T10:00:00+09:00", "2026-02-30T11:00:00+09:00")], false],
    ["one bad in two", [range("2026-12-05T14:00:00+09:00", "2026-12-05T15:00:00+09:00"), range("x", "y")], false],
  ];
  for (const [name, list, ok] of rows) {
    it(`${name} → ${ok}`, () => expect(busyTimesShapeOk(list)).toBe(ok));
  }
});

describe("keepBusyTimes (callTime-bound, never rejects)", () => {
  const now = new Date("2026-12-02T10:00:00+09:00");
  it("drops ranges that ended by the call time and ranges starting 15 days or more after it", () => {
    const kept = keepBusyTimes(
      [
        range("2026-12-02T08:00:00+09:00", "2026-12-02T09:00:00+09:00"),
        range("2026-12-02T09:00:00+09:00", "2026-12-02T10:00:00+09:00"),
        range("2026-12-02T09:30:00+09:00", "2026-12-02T10:30:00+09:00"),
        range("2026-12-05T14:00:00+09:00", "2026-12-05T15:00:00+09:00"),
        range("2026-12-18T09:00:00+09:00", "2026-12-18T10:00:00+09:00"),
      ],
      now,
    );
    expect(kept).toEqual([
      range("2026-12-02T09:30:00+09:00", "2026-12-02T10:30:00+09:00"),
      range("2026-12-05T14:00:00+09:00", "2026-12-05T15:00:00+09:00"),
    ]);
    expect(BUSY_KEEP_HORIZON_MS).toBe(15 * 24 * 3600_000);
  });

  it("uses callAt as the call time when scheduled", () => {
    const callAt = new Date(now.getTime() + 20 * 24 * 3600_000);
    const plus2 = new Date(callAt.getTime() + 2 * 24 * 3600_000);
    const later = range(plus2.toISOString(), new Date(plus2.getTime() + 3600_000).toISOString());
    const early = range("2026-12-03T10:00:00+09:00", "2026-12-03T11:00:00+09:00");
    expect(keepBusyTimes([early, later], callAt)).toEqual([later]);
  });
});

describe("unexpiredBusyTimes (persist-time pruning)", () => {
  it("keeps only ranges that have not ended at now", () => {
    const list = [range("2026-12-02T08:00:00+09:00", "2026-12-02T10:00:00+09:00"), range("2026-12-02T09:00:00+09:00", "2026-12-02T11:00:00+09:00")];
    expect(unexpiredBusyTimes(list, new Date("2026-12-02T10:00:00+09:00"))).toEqual([list[1]]);
  });
});
