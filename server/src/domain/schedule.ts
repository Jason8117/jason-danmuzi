import { ZONED } from "./seoulTime.js";

/** SPEC-SCHED-001 OD-4: a schedule starts at least one minute ahead ... */
export const SCHEDULE_MIN_LEAD_MS = 60_000;
/** ... and at most 30 days ahead. */
export const SCHEDULE_HORIZON_MS = 30 * 24 * 3600_000;
/** SPEC-SCHED-001 OD-2: how late a scheduled call may still be placed. */
export const SCHEDULE_LATE_WINDOW_MS = 10 * 60_000;
/** SPEC-SCHED-001 OD-4: scheduled tasks that have not been placed yet. */
export const MAX_PENDING_SCHEDULED = 20;
/** How often the schedule runner looks for due tasks; a single long timer cannot cover 30 days (design.md §4). */
export const SCHEDULER_TICK_MS = 15_000;

const PARTS = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2}))?/;
const OFFSET = /(Z|([+-])(\d{2}):(\d{2}))$/;
const pad = (n: number) => String(n).padStart(2, "0");

/**
 * Date.parse silently rolls impossible values over (Feb 30 becomes Mar 2, 24:00 the next day), so the instant is
 * rebuilt in the text's own offset and must give back the same calendar date and wall time.
 */
function calendarRoundTrips(raw: string, at: number): boolean {
  const parts = PARTS.exec(raw);
  const offset = OFFSET.exec(raw);
  if (!parts || !offset) return false;
  const offsetMinutes = offset[1] === "Z" ? 0 : (offset[2] === "-" ? -1 : 1) * (Number(offset[3]) * 60 + Number(offset[4]));
  const wall = new Date(at + offsetMinutes * 60_000);
  const rebuilt =
    `${wall.getUTCFullYear()}-${pad(wall.getUTCMonth() + 1)}-${pad(wall.getUTCDate())}` +
    `T${pad(wall.getUTCHours())}:${pad(wall.getUTCMinutes())}:${pad(wall.getUTCSeconds())}`;
  const written = `${parts[1]}-${parts[2]}-${parts[3]}T${parts[4]}:${parts[5]}:${parts[6] ?? "00"}`;
  return rebuilt === written;
}

/**
 * The clock-free half of the callAt check: an offset-bearing timestamp that exists on the calendar, as epoch ms, or
 * null. Shared with the busy-time shape check (SPEC-INTG-001 REQ-019).
 */
export function zonedInstant(raw: string): number | null {
  if (!ZONED.test(raw)) return null;
  const at = Date.parse(raw);
  return Number.isNaN(at) || !calendarRoundTrips(raw, at) ? null : at;
}

/**
 * SPEC-SCHED-001 REQ-002: an offset-bearing timestamp that exists on the calendar and lies between one minute and
 * 30 days after `now` (both ends included). Returns the text unchanged, or null.
 */
export function validCallAt(raw: string, now: Date): string | null {
  const at = zonedInstant(raw);
  if (at === null) return null;
  const lead = at - now.getTime();
  if (lead < SCHEDULE_MIN_LEAD_MS || lead > SCHEDULE_HORIZON_MS) return null;
  return raw;
}

export type DueDecision = "wait" | "fire" | "missed";

/** SPEC-SCHED-001 REQ-005/006: absolute instants only; the late-window edge still fires. */
export function dueDecision(callAt: string, now: Date): DueDecision {
  const at = Date.parse(callAt);
  if (Number.isNaN(at)) return "missed";
  if (at > now.getTime()) return "wait";
  return now.getTime() - at <= SCHEDULE_LATE_WINDOW_MS ? "fire" : "missed";
}
