import { describe, expect, it } from "vitest";
import { IDEMPOTENCY_WINDOW_MS, isValidIdempotencyKey, requestFingerprint, stripConditionsTail, withinIdempotencyWindow } from "./idempotency.js";

describe("Idempotency-Key rules (SPEC-SRV-001 AC-004)", () => {
  it("accepts 1-128 visible ASCII characters only", () => {
    expect(isValidIdempotencyKey("k-1")).toBe(true);
    expect(isValidIdempotencyKey("3f1c2b9e-1d2a-4c3b-9e8f-0a1b2c3d4e5f")).toBe(true);
    expect(isValidIdempotencyKey("a".repeat(128))).toBe(true);
    for (const bad of ["", "a".repeat(129), "a b", "a\tb", "a\u0001b", "키", undefined, ["a", "b"]]) {
      expect(isValidIdempotencyKey(bad), JSON.stringify(bad)).toBe(false);
    }
  });

  it("fingerprints the parsed body independently of key order", () => {
    const a = requestFingerprint({ targetName: "A", goal: "g", conditions: ["x", "y"], language: "ko" });
    const b = requestFingerprint({ language: "ko", conditions: ["x", "y"], goal: "g", targetName: "A" });
    expect(a).toBe(b);
    expect(a).toMatch(/^[0-9a-f]{64}$/);
    expect(requestFingerprint({ targetName: "A", goal: "g", conditions: ["y", "x"], language: "ko" })).not.toBe(a);
    expect(requestFingerprint({ targetName: "A", goal: "g", conditions: ["x", "y"], language: "en" })).not.toBe(a);
    // undefined fields are not part of the body
    expect(requestFingerprint({ targetName: "A", context: undefined })).toBe(requestFingerprint({ targetName: "A" }));
  });

  it("keeps keys for 24 hours", () => {
    const created = "2026-12-01T00:00:00.000Z";
    const at = (ms: number) => new Date(Date.parse(created) + ms);
    expect(IDEMPOTENCY_WINDOW_MS).toBe(24 * 60 * 60 * 1000);
    expect(withinIdempotencyWindow(created, at(IDEMPOTENCY_WINDOW_MS - 1))).toBe(true);
    expect(withinIdempotencyWindow(created, at(IDEMPOTENCY_WINDOW_MS + 1000))).toBe(false);
  });
});

describe("conditions tail (SPEC-SRV-001 AC-006)", () => {
  it("strips the app's exact `\\n조건: a / b` tail only", () => {
    expect(stripConditionsTail("예약\n조건: 8시도 괜찮음 / 창가", ["8시도 괜찮음", "창가"])).toBe("예약");
    expect(stripConditionsTail("예약 조건: 8시도 괜찮음 / 창가", ["8시도 괜찮음", "창가"])).toBe("예약 조건: 8시도 괜찮음 / 창가");
    expect(stripConditionsTail("예약\n조건: 창가 / 8시도 괜찮음", ["8시도 괜찮음", "창가"])).toBe("예약\n조건: 창가 / 8시도 괜찮음");
    expect(stripConditionsTail("예약\n조건: 창가", [])).toBe("예약\n조건: 창가");
    expect(stripConditionsTail("예약", ["창가"])).toBe("예약");
    // A goal that is only the tail keeps its text so it never becomes empty.
    expect(stripConditionsTail("\n조건: 창가", ["창가"])).toBe("\n조건: 창가");
  });
});
