import { describe, expect, it } from "vitest";
import { PracticeWebSearch } from "./practiceSearch.js";

// SPEC-WEB-001 screen check 1 (finding 4): the practice web.search answers from the practice pages only.

const ask = (query: string) => new PracticeWebSearch().search({ system: "", query, maxSearches: 3, location: undefined as never, signal: new AbortController().signal });

describe("PracticeWebSearch", () => {
  it("site: narrows to that practice host (subdomains included) and cites its product pages", async () => {
    const shop = await ask("무선 이어폰 가격 site:shop.example.test");
    expect(shop.ok && shop.citations.map((c) => c.url)).toEqual(["https://shop.example.test/", "https://shop.example.test/item/2"]);
    expect(shop.ok && shop.text).toContain("59,000원");
    const mall = await ask("무선 이어폰 가격 site:mall.example.test");
    expect(mall.ok && mall.citations.map((c) => c.url)).toEqual(["https://mall.example.test/", "https://www.mall.example.test/sale"]);
  });

  it("no site: every practice product page; a non-practice site: nothing; never the injection or form page", async () => {
    const all = await ask("무선 이어폰 가격");
    const urls = all.ok ? all.citations.map((c) => c.url) : [];
    expect(urls).toHaveLength(4);
    expect(urls.some((u) => u.includes("inject") || u.includes("form"))).toBe(false);
    const other = await ask("무선 이어폰 가격 site:coupang.com");
    expect(other.ok && other.citations).toEqual([]);
    expect(all.ok && all.text).toContain("연습 서버의 가짜 검색 결과");
  });
});
