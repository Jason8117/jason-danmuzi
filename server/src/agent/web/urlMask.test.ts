import { describe, expect, it } from "vitest";
import { RunProvenance } from "./provenance.js";
import { extractRequestUrls, maskToolText, prepareRequest, recordUrl } from "./urlMask.js";

// SPEC-WEB-001 REQ-024, design.md §4.3: URLs are taken out before masking. AC-024a (20+ request rows), AC-024b, AC-024d.

type Row = [text: string, urls: string[], placeheld: string];

const ROWS: Row[] = [
  ["https://a.com/x에서 가격 봐줘", ["https://a.com/x"], "[주소1]에서 가격 봐줘"],
  ["(https://a.com/x) 요약", ["https://a.com/x"], "([주소1]) 요약"],
  ["링크 https://a.com/x. 봐 줘", ["https://a.com/x"], "링크 [주소1]. 봐 줘"],
  ["https://a.com/x.", ["https://a.com/x"], "[주소1]."],
  ["https://shop.example.com/item/16001234 요약해 줘", ["https://shop.example.com/item/16001234"], "[주소1] 요약해 줘"],
  ["https://a.com/u/0101234567890123 봐", ["https://a.com/u/0101234567890123"], "[주소1] 봐"],
  ["https://a.com/p?tel=01012345678 가격", ["https://a.com/p?tel=01012345678"], "[주소1] 가격"],
  ["https://a.com/1 와 https://b.com/2 비교", ["https://a.com/1", "https://b.com/2"], "[주소1] 와 [주소2] 비교"],
  ["같은 https://a.com/1 두 번 https://a.com/1", ["https://a.com/1"], "같은 [주소1] 두 번 [주소1]"],
  ['"https://a.com/q"를 열어', ["https://a.com/q"], '"[주소1]"를 열어'],
  ["「https://a.com/q」 봐", ["https://a.com/q"], "「[주소1]」 봐"],
  ["<https://a.com/q>", ["https://a.com/q"], "<[주소1]>"],
  ["https://a.com/q, https://b.com/r", ["https://a.com/q", "https://b.com/r"], "[주소1], [주소2]"],
  ["https://a.com/q!", ["https://a.com/q"], "[주소1]!"],
  ["HTTPS://A.COM/Q 봐", ["https://a.com/Q"], "[주소1] 봐"],
  ["https://a.com/x#frag 봐", ["https://a.com/x"], "[주소1] 봐"],
  ["http://a.com/x 는 그대로", [], "http://a.com/x 는 그대로"],
  ["https:// 끊긴 주소", [], "https:// 끊긴 주소"],
  ["https://a.com/검색?q=텀블러 봐", ["https://a.com/"], "[주소1]검색?q=텀블러 봐"],
  ["https://a.com/%EA%B0%80 봐", ["https://a.com/%EA%B0%80"], "[주소1] 봐"],
  ["주소 없는 글 010-1234-5678", [], "주소 없는 글 010-1234-5678"],
];

describe("extractRequestUrls (AC-024a)", () => {
  it("has at least 20 rows", () => expect(ROWS.length).toBeGreaterThanOrEqual(20));

  it.each(ROWS)("%s", (text, urls, placeheld) => {
    const out = extractRequestUrls(text);
    expect(out.urls).toEqual(urls);
    expect(out.text).toBe(placeheld);
  });

  it("stops after ten URLs and leaves the rest as text", () => {
    const text = Array.from({ length: 12 }, (_, i) => `https://a.com/${i}`).join(" ");
    const out = extractRequestUrls(text);
    expect(out.urls).toHaveLength(10);
    expect(out.text.endsWith("https://a.com/10 https://a.com/11")).toBe(true);
  });
});

describe("bare domains (REQ-008 (1), AC-023c, AC-024a)", () => {
  it.each([
    ["coupang.com에서 텀블러 찾아 줘", ["coupang.com"]],
    ["Coupang.COM 과 danawa.com 비교", ["coupang.com", "danawa.com"]],
    ["prod.danawa.com 가격", ["prod.danawa.com"]],
    ["ASP.NET 교재 가격", []],
    ["Next.js 강의", []],
    ["메일 me@coupang.com 로", []],
    ["https://a.com/x 와 a.com", ["a.com"]],
    ["1.5L 텀블러", []],
    ["shop.example.test에서 이어폰 가격", []],
  ])("%s", (text, hosts) => {
    expect(extractRequestUrls(text).bareHosts).toEqual(hosts);
  });

  it("takes practice hosts in the practice setting (m-2)", () => {
    expect(extractRequestUrls("shop.example.test에서 이어폰 가격", { practice: true }).bareHosts).toEqual(["shop.example.test"]);
    expect(extractRequestUrls("a.mall.example.test 와 other.example.test", { practice: true }).bareHosts).toEqual(["a.mall.example.test"]);
  });
});

describe("prepareRequest order: URLs -> numbers -> masking (REQ-024)", () => {
  it("masks phone numbers outside URLs but keeps URL digits in the source set", () => {
    const provenance = new RunProvenance();
    const out = prepareRequest("https://shop.example.com/item/16001234?tel=01012345678 가격, 연락은 010-9876-5432, 카드 1234567890123456", provenance);
    expect(out.masked).toBe("[주소1] 가격, 연락은 [전화번호1], 카드 [민감정보 삭제]");
    expect(out.numbers).toEqual(["+821098765432"]);
    expect(provenance.resolve("[주소1]")).toMatchObject({ ok: true, url: "https://shop.example.com/item/16001234?tel=01012345678" });
  });

  it("puts bare domains in the source set without changing the text", () => {
    const provenance = new RunProvenance();
    const out = prepareRequest("coupang.com에서 텀블러 찾아 줘", provenance);
    expect(out.masked).toBe("coupang.com에서 텀블러 찾아 줘");
    expect(provenance.checkSite("coupang.com")).toEqual({ ok: true, host: "coupang.com" });
    expect(provenance.resolve("https://coupang.com/")).toMatchObject({ ok: true, kind: "request" });
  });

  it("handles practice bare hosts only in the practice setting", () => {
    const real = new RunProvenance();
    prepareRequest("shop.example.test에서 이어폰 가격", real);
    expect(real.checkSite("shop.example.test").ok).toBe(false);
    const practice = new RunProvenance();
    prepareRequest("shop.example.test에서 이어폰 가격", practice, { practice: true });
    expect(practice.checkSite("shop.example.test").ok).toBe(true);
  });
});

describe("maskToolText (AC-024b)", () => {
  it("turns sourced URLs into placeholders and masks the rest", () => {
    const provenance = new RunProvenance();
    provenance.addSearchSources(["https://shop.example.com/item/16001234?opt=010-1234-5678"]);
    const text = "가격은 https://shop.example.com/item/16001234?opt=010-1234-5678 에, 문의 02-123-4567, 깊은 링크 https://x.example.com/u/0101234567890123";
    expect(maskToolText(text, provenance)).toBe("가격은 [링크1] 에, 문의 [전화번호], 깊은 링크 https://x.example.com/u/[민감정보 삭제]");
  });
});

describe("recordUrl (AC-024d, REQ-015)", () => {
  it("keeps host and masked path, never the query", () => {
    expect(recordUrl("https://a.com/u/0101234567890123?x=1")).toBe("a.com/u/[민감정보 삭제]");
    expect(recordUrl("https://a.com/")).toBe("a.com/");
    expect(recordUrl("not a url")).toBe("");
  });
});
