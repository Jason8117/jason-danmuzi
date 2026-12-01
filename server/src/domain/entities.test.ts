import { describe, expect, it } from "vitest";
import { locateMentions, phoneSpans } from "./entities.js";

describe("entity spans (SPEC-SRV-001 AC-018)", () => {
  const TEXT = "라 파스타 02-111-0000 금요일 7시 예약";

  it("finds phone numbers by the intake rule, as E.164, in UTF-16 positions", () => {
    expect(phoneSpans(TEXT)).toEqual([{ kind: "phone", start: 6, end: 17, value: "+8221110000" }]);
    expect(TEXT.slice(6, 17)).toBe("02-111-0000");
    expect(phoneSpans("119에 전화해 줘")).toEqual([]);
    expect(phoneSpans("😀 010-1234-5678")).toEqual([{ kind: "phone", start: 3, end: 16, value: "+821012345678" }]);
  });

  it("locates the model's mentions in the text and drops what is not there or malformed", () => {
    const taken = phoneSpans(TEXT);
    const spans = locateMentions(
      TEXT,
      [
        { kind: "time", text: "금요일 7시", value: "2026-12-04T19:00:00+09:00" },
        { kind: "amount", text: "없는 말", value: "1000" },
      ],
      taken,
    );
    expect(spans).toEqual([{ kind: "time", start: 18, end: 24, value: "2026-12-04T19:00:00+09:00" }]);
  });

  it.each([
    [{ kind: "time", text: "7시", value: "2026-12-04T19:00:00" }],
    [{ kind: "time", text: "7시", value: "내일" }],
    [{ kind: "amount", text: "1만 원", value: "10000.5" }],
    [{ kind: "amount", text: "1만 원", value: 100_000_000 }],
    [{ kind: "amount", text: "1만 원", value: 0 }],
    [{ kind: "phone", text: "1만 원", value: "10000" }],
    [{ kind: "amount", text: "", value: "10000" }],
  ])("drops a malformed mention %j", (mention) => {
    expect(locateMentions("7시 예약, 1만 원", [mention as never], [])).toEqual([]);
  });

  it("accepts integer amounts given as numbers or strings, and skips overlaps", () => {
    const text = "예약금 1만 원, 1만 원 더";
    const spans = locateMentions(
      text,
      [
        { kind: "amount", text: "1만 원", value: 10000 },
        { kind: "amount", text: "1만 원", value: "10000" },
        { kind: "amount", text: "만 원", value: "10000" },
      ],
      [],
    );
    expect(spans).toEqual([
      { kind: "amount", start: 4, end: 8, value: "10000" },
      { kind: "amount", start: 10, end: 14, value: "10000" },
    ]);
  });

  it("ignores a list that is not an array", () => {
    expect(locateMentions("7시", "x" as never, [])).toEqual([]);
  });
});
