import { describe, expect, it } from "vitest";
import { SEOUL_TIMEZONE, seoulIso, seoulTodayLine } from "./seoulTime.js";

describe("Seoul time text (SPEC-SRV-001 AC-007)", () => {
  it("formats the agent's Today line and the ISO now", () => {
    const at = new Date("2026-12-01T05:05:00Z");
    expect(seoulTodayLine(at)).toBe("2026-12-01 (Tue) 14:05, Asia/Seoul");
    expect(seoulIso(at)).toBe("2026-12-01T14:05:00+09:00");
    expect(SEOUL_TIMEZONE).toBe("Asia/Seoul");
  });

  it("crosses the date line at 15:00 UTC", () => {
    const at = new Date("2026-12-31T15:30:09Z");
    expect(seoulTodayLine(at)).toBe("2027-01-01 (Fri) 00:30, Asia/Seoul");
    expect(seoulIso(at)).toBe("2027-01-01T00:30:09+09:00");
  });
});
