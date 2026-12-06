import { describe, expect, it } from "vitest";
import { checkContactNumber, decidePhoneSource, extractRequestNumbers, placeCandidates, sourceLabel } from "./numberSource.js";

// SPEC-AGENT-001 M1: phone.call number sources (REQ-018, owner decision D-B, design §2.6; AC-003a, AC-018a~c input side).

describe("extractRequestNumbers (AC-003a)", () => {
  it("replaces each dialable number with a numbered placeholder and keeps the originals in order", () => {
    const result = extractRequestNumbers("010-1234-5678 말고 02 987 6543로 전화해서 7시 2명 예약해 줘");
    expect(result.masked).toBe("[전화번호1] 말고 [전화번호2]로 전화해서 7시 2명 예약해 줘");
    expect(result.numbers).toEqual(["+821012345678", "+8229876543"]);
  });

  it("the same number twice gets the same placeholder", () => {
    const result = extractRequestNumbers("01012345678, 010-1234-5678 같은 번호");
    expect(result.masked).toBe("[전화번호1], [전화번호1] 같은 번호");
    expect(result.numbers).toEqual(["+821012345678"]);
  });

  it("other number shapes and 13+ digit runs are masked without a number slot", () => {
    const result = extractRequestNumbers("1588-1234 고객센터, 카드 1234 5678 9012 3456, 금요일 7시");
    expect(result.numbers).toEqual([]);
    expect(result.masked).toBe("[전화번호] 고객센터, 카드 [민감정보 삭제], 금요일 7시");
  });

  it("no original number survives in the masked text", () => {
    const text = "+82 10 2222 3333 또는 031-123-4567, 070 1234 5678";
    const result = extractRequestNumbers(text);
    expect(result.numbers).toHaveLength(3);
    expect(result.masked).not.toMatch(/\d{3,}/);
  });

  it("stops numbering after nine (numberRef allows request:1..request:9) and masks the rest", () => {
    const text = Array.from({ length: 10 }, (_, i) => `010-1000-${String(1000 + i)}`).join(" ");
    const result = extractRequestNumbers(text);
    expect(result.numbers).toHaveLength(9);
    expect(result.masked.endsWith("[전화번호]")).toBe(true);
    expect(result.masked).toContain("[전화번호9]");
  });
});

describe("decidePhoneSource (REQ-018)", () => {
  const base = { target: "가게", goal: "문의" };
  const numbers = ["+821012345678"];

  it("request: the server picks the number from the request text", () => {
    expect(decidePhoneSource({ ...base, numberSource: "request", numberRef: "request:1" }, numbers)).toEqual({
      kind: "number",
      source: "request",
      number: "+821012345678",
    });
  });

  it("request without that number is no_number (AC-018c)", () => {
    expect(decidePhoneSource({ ...base, numberSource: "request", numberRef: "request:2" }, numbers)).toEqual({ kind: "failed", code: "no_number" });
    expect(decidePhoneSource({ ...base, numberSource: "request", numberRef: "request:1" }, [])).toEqual({ kind: "failed", code: "no_number" });
  });

  it("request with a number the policy blocks is number_blocked", () => {
    expect(decidePhoneSource({ ...base, numberSource: "request", numberRef: "request:1" }, ["119"])).toEqual({ kind: "failed", code: "number_blocked" });
  });

  it("contact and place wait for the app or the place search; found is a hand-off (AC-018b)", () => {
    expect(decidePhoneSource({ ...base, numberSource: "contact", contactQuery: "엄마" }, numbers)).toEqual({ kind: "needs_contact", contactQuery: "엄마" });
    expect(decidePhoneSource({ ...base, numberSource: "place", placeQuery: "라 파스타 강남" }, numbers)).toEqual({
      kind: "needs_place",
      placeQuery: "라 파스타 강남",
    });
    expect(decidePhoneSource({ ...base, numberSource: "found" }, numbers)).toEqual({ kind: "handoff", reason: "found_number" });
  });

  it("anything else is treated as a hand-off, never as a number (closed side)", () => {
    expect(decidePhoneSource({ ...base, numberSource: "web" }, numbers)).toEqual({ kind: "handoff", reason: "found_number" });
  });
});

describe("checkContactNumber: number rules only (D-B, same trust as /v1/tasks phoneNumber)", () => {
  it.each([
    ["010-1234-5678", { ok: true, number: "+821012345678" }],
    ["+82 2 987 6543", { ok: true, number: "+8229876543" }],
    ["119", { ok: false, code: "number_blocked" }],
    ["112", { ok: false, code: "number_blocked" }],
    ["abc", { ok: false, code: "invalid" }],
    ["", { ok: false, code: "invalid" }],
  ])("%s", (raw, expected) => {
    expect(checkContactNumber(raw)).toEqual(expected);
  });
});

describe("placeCandidates (AC-018a, AC-018c)", () => {
  const place = (name: string, phoneNumber: string | null, phoneCheck: "ok" | "invalid" | "blocked" | "missing") => ({ name, phoneNumber, phoneCheck });

  it("keeps up to three places with an accepted number", () => {
    const result = placeCandidates([
      place("라 파스타 강남점", "+8221234567", "ok"),
      place("번호 없음", null, "missing"),
      place("라 파스타 역삼점", "+8227654321", "ok"),
      place("라 파스타 3", "+8221111111", "ok"),
      place("라 파스타 4", "+8222222222", "ok"),
    ]);
    expect(result).toEqual({
      kind: "candidates",
      candidates: [
        { label: "라 파스타 강남점", number: "+8221234567" },
        { label: "라 파스타 역삼점", number: "+8227654321" },
        { label: "라 파스타 3", number: "+8221111111" },
      ],
    });
  });

  it("no results or no numbers is no_number; only blocked numbers is number_blocked", () => {
    expect(placeCandidates([])).toEqual({ kind: "failed", code: "no_number" });
    expect(placeCandidates([place("a", null, "missing"), place("b", null, "invalid")])).toEqual({ kind: "failed", code: "no_number" });
    expect(placeCandidates([place("a", null, "blocked")])).toEqual({ kind: "failed", code: "number_blocked" });
  });
});

describe("sourceLabel", () => {
  it("names where the number came from", () => {
    expect(sourceLabel({ source: "request" }, "ko")).toBe("요청에서");
    expect(sourceLabel({ source: "contact", contactQuery: "엄마" }, "ko")).toBe("연락처에서 '엄마'");
    expect(sourceLabel({ source: "place", placeQuery: "라 파스타" }, "ko")).toBe("장소 검색: 라 파스타");
    expect(sourceLabel({ source: "request" }, "en")).toBe("From your request");
  });
});
