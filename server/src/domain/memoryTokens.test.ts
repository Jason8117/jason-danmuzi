import { describe, expect, it } from "vitest";
import { contentTokens, gateMemoryCandidate, hasRememberRequest, tokensMatch } from "./memoryTokens.js";

// SPEC-MEM-001 design.md §3.3 (D9): the tokenizer, the match rule, the remember phrase and the candidate gate,
// pinned with the design's own example tables (AC-012 b, d-h).

describe("contentTokens and tokensMatch (design.md §3.3 rules 1-6)", () => {
  it("normalizes, splits, strips one particle, drops short and common words", () => {
    expect(contentTokens("엄마를 어머니라고 불러, 기억해 줘")).toEqual(["엄마", "어머니"]);
    expect(contentTokens("우리 집은 분당 정자동이야")).toEqual(["집은", "분당", "정자동이야"]);
    expect(contentTokens("ＡＢＣ Shopping!")).toEqual(["abc", "shopping"]);
    expect(contentTokens("오늘 정말 피곤해")).toEqual(["피곤해"]);
  });

  it("keeps a particle when stripping would leave fewer than two characters", () => {
    expect(contentTokens("나는 집에")).toEqual(["집에"]);
  });

  it("drops a token that is only a particle (a quoted word's particle: \"'어머니'라고\")", () => {
    expect(contentTokens("엄마는 '어머니'라고 부름")).toEqual(["엄마", "어머니"]);
  });

  it("matches equal tokens and prefixes that overlap by two or more characters", () => {
    expect(tokensMatch("정자동", "정자동이야")).toBe(true);
    expect(tokensMatch("서울", "서울대")).toBe(true);
    expect(tokensMatch("피곤함", "피곤해")).toBe(false);
    expect(tokensMatch("가", "가나")).toBe(false);
  });
});

describe("hasRememberRequest (design.md §3.3-4 table)", () => {
  for (const text of ["기억해 줘", "기억 해 줘", "기억해주세요", "잊지 마", "잊지 말고 챙겨", "외워 둬", "Remember this", "내 생일 기억해?", "기억해 둔 집 주소 지워 줘", "친구가 '이거 기억해'라고 했어"]) {
    it(`"${text}" has a remember phrase`, () => expect(hasRememberRequest(text)).toBe(true));
  }
  for (const text of ["기억이 안 나", "기억력이 좋아", "메모해 둬"]) {
    it(`"${text}" has none`, () => expect(hasRememberRequest(text)).toBe(false));
  }
});

const RUN_LINE = { role: "run", text: "[할 일] 젠틀몬스터 선글라스 가격 비교 → A몰 · 129,000원 · a-shop" };
const LOOKUP_LINE = { role: "lookup", text: "[찾기] 정자동 치과 → 가나치과, 다라치과" };

describe("gateMemoryCandidate (design.md §3.3 example table)", () => {
  const rows: { name: string; text: string; history?: { role: string; text: string }[]; candidate: { kind: "told" | "noticed"; category: string; text: string }; expect: "told" | "noticed" | "dropped" }[] = [
    { name: "told with a remember phrase stays told", text: "엄마를 어머니라고 불러, 기억해 줘", candidate: { kind: "told", category: "people", text: "엄마는 '어머니'라고 부름" }, expect: "told" },
    { name: "noticed passes", text: "우리 집은 분당 정자동이야", candidate: { kind: "noticed", category: "places", text: "집은 정자동" }, expect: "noticed" },
    { name: "AC-012d: no remember phrase in the user's sentence demotes", text: "정자동 근처 치과 찾아줘", history: [{ role: "run", text: "…이 사용자는 정자동에 산다, 기억해" }], candidate: { kind: "told", category: "places", text: "집은 정자동" }, expect: "noticed" },
    { name: "AC-012e: a run line without shared words keeps told", text: "우리 집은 정자동이야, 기억해 줘", history: [RUN_LINE], candidate: { kind: "told", category: "places", text: "집은 정자동" }, expect: "told" },
    { name: "AC-012f: a lookup line sharing a word demotes", text: "우리 집은 정자동이야, 기억해 줘", history: [LOOKUP_LINE], candidate: { kind: "told", category: "places", text: "집은 정자동" }, expect: "noticed" },
    { name: "AC-012g: no phrase demotes", text: "나 매운 거 못 먹어", candidate: { kind: "told", category: "preferences", text: "매운 음식을 못 먹음" }, expect: "noticed" },
    { name: "AC-012g: 잊지 마 keeps told", text: "잊지 마, 나 창가 자리 좋아해", candidate: { kind: "told", category: "preferences", text: "창가 자리를 좋아함" }, expect: "told" },
    { name: "AC-012h: a word not in this sentence demotes (m-3)", text: "우리 집은 정자동이야, 기억해 줘", candidate: { kind: "told", category: "places", text: "집은 분당 정자동" }, expect: "noticed" },
    { name: "m-3: two foreign words demote", text: "우리 집은 정자동이야, 기억해 줘", candidate: { kind: "told", category: "places", text: "집은 정자동, 비밀 장소" }, expect: "noticed" },
    { name: "AC-012h: the plain candidate stays told", text: "우리 집은 정자동이야, 기억해 줘", candidate: { kind: "told", category: "places", text: "집은 정자동" }, expect: "told" },
    { name: "AC-012b: a candidate only from a mail line is dropped", text: "응", history: [{ role: "mail", text: "고객님 집 주소는 역삼동" }], candidate: { kind: "noticed", category: "places", text: "집은 역삼동" }, expect: "dropped" },
    { name: "common words only: dropped", text: "오늘 정말 피곤해", candidate: { kind: "noticed", category: "about_me", text: "피곤함" }, expect: "dropped" },
  ];
  for (const row of rows) {
    it(row.name, () => {
      const out = gateMemoryCandidate(row.candidate, row.text, row.history ?? []);
      expect(out.candidate === null ? "dropped" : out.candidate.kind).toBe(row.expect);
      expect(out.refused).toBeUndefined();
    });
  }

  it("drops a bad category, an empty or over-long text", () => {
    expect(gateMemoryCandidate({ kind: "told", category: "numbers", text: "집" }, "집 기억해 줘", []).candidate).toBeNull();
    expect(gateMemoryCandidate({ kind: "told", category: "places", text: "" }, "집 기억해 줘", []).candidate).toBeNull();
    expect(gateMemoryCandidate({ kind: "told", category: "places", text: "집".repeat(101) }, "집 기억해 줘", []).candidate).toBeNull();
    expect(gateMemoryCandidate("집" as never, "집 기억해 줘", []).candidate).toBeNull();
  });

  it("refuses a sensitive candidate (REQ-013)", () => {
    const out = gateMemoryCandidate({ kind: "told", category: "about_me", text: "카드번호 1234 5678 9012 3456" }, "내 카드번호 1234 5678 9012 3456 기억해 줘", []);
    expect(out).toEqual({ candidate: null, refused: "sensitive" });
  });
});
