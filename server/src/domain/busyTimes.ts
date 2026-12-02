import { zonedInstant } from "./schedule.js";

/** SPEC-INTG-001 REQ-019: one busy range as the app sends it, start/end only (no title). */
export interface BusyTime {
  start: string;
  end: string;
}

/** OD-11: at most 30 ranges (zod), each at most 24 hours. */
export const MAX_BUSY_TIMES = 30;
export const MAX_BUSY_RANGE_MS = 24 * 3600_000;
/** Ranges starting this far after the call time or later are dropped (the app sends 14 days). */
export const BUSY_KEEP_HORIZON_MS = 15 * 24 * 3600_000;

export const INVALID_BUSY_TIMES_MESSAGE = "바쁜 시간 형식이 맞지 않아요";

// @MX:NOTE: [AUTO] REQ-019: clock-free on purpose. Only this check may refuse (400); anything that depends on the
// clock is dropped silently by keepBusyTimes, so a range ending in flight never blocks a call.
/** Every value is an offset-bearing ISO time on the calendar, start < end, and the range is at most 24 hours. */
export function busyTimesShapeOk(list: readonly BusyTime[]): boolean {
  return list.every(({ start, end }) => {
    const from = zonedInstant(start);
    const to = zonedInstant(end);
    return from !== null && to !== null && from < to && to - from <= MAX_BUSY_RANGE_MS;
  });
}

/** Keeps ranges that end after [callTime] and start before callTime + 15 days. Shape must already be checked. */
export function keepBusyTimes(list: readonly BusyTime[], callTime: Date): BusyTime[] {
  const from = callTime.getTime();
  const until = from + BUSY_KEEP_HORIZON_MS;
  return list.filter(({ start, end }) => Date.parse(end) > from && Date.parse(start) < until);
}

/** Ranges that have not ended at [now] (persist-time pruning). */
export function unexpiredBusyTimes(list: readonly BusyTime[], now: Date): BusyTime[] {
  return list.filter(({ end }) => Date.parse(end) > now.getTime());
}
