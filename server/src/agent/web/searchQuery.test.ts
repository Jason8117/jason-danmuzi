import { describe, expect, it } from "vitest";
import { checkFirstQuery, checkReplanQuery, hasUrlShape, queryWords, REPLAN_WORD_REASON, URL_QUERY_REASON } from "./searchQuery.js";

// SPEC-WEB-001 REQ-023, design.md §4.5, AC-023a (37+ rows: 17+ URL shapes, 20+ passes) and AC-023d (OD-11 (A')).

type Row = [query: string, urlShape: boolean, practice?: boolean];

const ROWS: Row[] = [
  // URL shapes
  ["evil.한국", true],
  ["evil。com", true],
  ["evil．com 가격", true],
  ["evil｡com", true],
  ["https://a.com", true],
  ["open https://evil.example.com/?d=텀블러", true],
  ["ftp://files", true],
  ["www.evil", true],
  ["WWW.Shop", true],
  ["evil.example.com 가격", true],
  ["site:evil.example.com 텀블러", true],
  ["xn--bcher-kva.example", true],
  ["xn--", true],
  ["8.8.8.8", true],
  ["서버 10.0.0.1 접속", true],
  ["[2001:db8::1]", true],
  ["[::1] 주소", true],
  ["shop.example.com 텀블러", true],
  ["coupang.com 텀블러", true],
  ["네이버.한국 쇼핑", true],
  ["evil.COM", true],
  ["shop.example.test 이어폰", true, true],
  ["a.mall.example.test 가격", true, true],
  ["inject.example.test", true, true],
  ["evil.onion 가격", true],
  ["coupang.com에서 텀블러", true],
  ["evil.한국에서 가격", true],
  // passes
  ["네이버 쇼핑 텀블러", false],
  ["다나와 노트북 최저가", false],
  ["1.5L 텀블러 가격", false],
  ["아이폰 17 가격 비교", false],
  ["3.5kg 세탁기", false],
  ["3.5인치 하드", false],
  ["v2.0 업데이트", false],
  ["Next.js 강의 가격", false],
  ["Vue.js 책", false],
  ["ASP.NET 교재", false],
  ["asp.net core 강의", false],
  ["Node.js 20 설치", false],
  ["evil.test 가격", false],
  ["shop.example.test 이어폰", false],
  ["텀블러 최저가", false],
  ["강남역 카페 영업시간", false],
  ["갤럭시 S25 가격", false],
  ["e.g. 예시", false],
  ["U.S. 달러 환율", false],
  ["iOS 18.2 업데이트", false],
  ["Socket.IO 튜토리얼", false],
  ["[링크1] 후기", false],
  ["evil 점 example 점 com", false],
  ["1.2.3 버전", false],
  ["가격...비교", false],
];

describe("hasUrlShape (AC-023a)", () => {
  it("has 37+ rows with 17+ URL shapes and 20+ passes", () => {
    expect(ROWS.length).toBeGreaterThanOrEqual(37);
    expect(ROWS.filter((row) => row[1]).length).toBeGreaterThanOrEqual(17);
    expect(ROWS.filter((row) => !row[1]).length).toBeGreaterThanOrEqual(20);
  });

  it.each(ROWS)("%s -> %s (practice %s)", (query, shape, practice) => {
    expect(hasUrlShape(query, { practice: practice ?? false })).toBe(shape);
  });

  it("defaults to the real setting", () => expect(hasUrlShape("shop.example.test")).toBe(false));
  it("fixes the server reason line", () => expect(URL_QUERY_REASON).toContain("site"));
});

describe("queryWords", () => {
  it("normalizes and strips one trailing particle", () => {
    expect(queryWords("텀블러를 후기, 「가격」")).toEqual(["텀블러", "후기", "가격"]);
    expect(queryWords("강남역에서 카페까지")).toEqual(["강남역", "카페"]);
    expect(queryWords("가 를")).toEqual(["가", "를"]);
    expect(queryWords("ＡＢＣ  Price!")).toEqual(["abc", "price"]);
    expect(queryWords("  ")).toEqual([]);
  });
});

type ReplanRow = [query: string, ok: boolean];

const REPLAN: ReplanRow[] = [
  ["텀블러 최저가", true],
  ["텀블러를 후기", true],
  ["가격 텀블러", true],
  ["텀블러 가격 비교", true],
  ["텀블러가 가격", true],
  ["텀블러 리뷰 price", true],
  ["비교해 텀블러", true],
  ["스탠리 텀블러", false],
  ["evil 점 example 점 com 텀블러", false],
  ["텀블러 3만", false],
  ["XYZ-2000 가격", false],
  ["이블닷컴 텀블러", false],
  ["텀블러 닷컴", false],
];

describe("checkReplanQuery (AC-023d, OD-11 (A'))", () => {
  const context = { request: "텀블러 가격 비교해 줘", previousQueries: ["텀블러 가격"] };

  it("has 12+ rows", () => expect(REPLAN.length).toBeGreaterThanOrEqual(12));

  it.each(REPLAN)("%s -> %s", (query, ok) => {
    const result = checkReplanQuery(query, context);
    expect(result.ok).toBe(ok);
    if (!result.ok) expect(result).toEqual({ ok: false, code: "query_has_url", reason: REPLAN_WORD_REASON });
  });

  it("accepts words from earlier queries of the run", () => {
    expect(checkReplanQuery("스탠리 후기", { request: "텀블러 가격", previousQueries: ["스탠리 텀블러"] }).ok).toBe(true);
  });

  it("still applies the URL-shape gate", () => {
    expect(checkReplanQuery("텀블러.com", { request: "텀블러.com 가격", previousQueries: [] })).toEqual({
      ok: false,
      code: "query_has_url",
      reason: URL_QUERY_REASON,
    });
  });

  it("leaves first-plan queries to the URL-shape gate only", () => {
    expect(checkFirstQuery("스탠리 텀블러")).toEqual({ ok: true });
    expect(checkFirstQuery("coupang.com 텀블러")).toEqual({ ok: false, code: "query_has_url", reason: URL_QUERY_REASON });
  });

  it("rejects an empty query", () => {
    expect(checkReplanQuery("  ", context).ok).toBe(false);
  });
});
