/** Asia/Seoul has had a fixed +09:00 offset with no daylight saving since 1988, so plain arithmetic is exact. */
export const SEOUL_TIMEZONE = "Asia/Seoul";
const OFFSET_MS = 9 * 60 * 60 * 1000;
const WEEKDAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"] as const;

const pad = (n: number) => String(n).padStart(2, "0");

function seoulParts(at: Date) {
  const shifted = new Date(at.getTime() + OFFSET_MS);
  return {
    date: `${shifted.getUTCFullYear()}-${pad(shifted.getUTCMonth() + 1)}-${pad(shifted.getUTCDate())}`,
    time: `${pad(shifted.getUTCHours())}:${pad(shifted.getUTCMinutes())}`,
    seconds: pad(shifted.getUTCSeconds()),
    weekday: WEEKDAYS[shifted.getUTCDay()]!,
  };
}

/** ISO 8601 with the Seoul offset, to the second: "2026-12-01T14:05:00+09:00" (SPEC-SRV-001 REQ-007). */
export function seoulIso(at: Date): string {
  const p = seoulParts(at);
  return `${p.date}T${p.time}:${p.seconds}+09:00`;
}

/** The agent instructions' Today line: "2026-12-01 (Tue) 14:05, Asia/Seoul" (SPEC-SRV-001 REQ-007). */
export function seoulTodayLine(at: Date): string {
  const p = seoulParts(at);
  return `${p.date} (${p.weekday}) ${p.time}, ${SEOUL_TIMEZONE}`;
}
