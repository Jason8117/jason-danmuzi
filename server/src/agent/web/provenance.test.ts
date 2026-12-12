import { describe, expect, it } from "vitest";
import { LINK_READS_PER_RUN, RunProvenance } from "./provenance.js";

// SPEC-WEB-001 REQ-008, REQ-023 (site), design.md §2.2 and §4.1-§4.2, AC-008b-g, AC-012f, AC-023c.

describe("RunProvenance", () => {
  it("gives request URLs [주소n] and search sources and links [링크n]", () => {
    const p = new RunProvenance();
    expect(p.addRequest("https://shop.example.com/item/16001234")).toBe("[주소1]");
    expect(p.addRequest("https://b.example.com/")).toBe("[주소2]");
    expect(p.addRequest("https://shop.example.com/item/16001234")).toBe("[주소1]");
    expect(p.addSearchSources(["https://a.example.com/p?id=1", "http://plain.example.com/", "https://a.example.com/p?id=1"])).toEqual([
      "[링크1]",
      undefined,
      "[링크1]",
    ]);
    expect(p.placeholderFor("https://A.example.com/p?id=1#x")).toBe("[링크1]");
    expect(p.placeholderFor("https://nowhere.example.com/")).toBeUndefined();
  });

  it("resolves placeholders and exact URLs; anything else is not sourced (AC-008b-d)", () => {
    const p = new RunProvenance();
    p.addRequest("https://shop.example.com/item/1");
    p.addSearchSources(["https://a.example.com/p?id=1"]);
    expect(p.resolve("[주소1]")).toMatchObject({ ok: true, url: "https://shop.example.com/item/1", kind: "request" });
    expect(p.resolve(" [링크1] ")).toMatchObject({ ok: true, url: "https://a.example.com/p?id=1", kind: "search" });
    expect(p.resolve("https://A.EXAMPLE.com:443/p?id=1#top")).toMatchObject({ ok: true, kind: "search" });
    expect(p.resolve("https://a.example.com/p?id=1&ref=텀블러가격")).toEqual({ ok: false, code: "url_not_sourced" });
    expect(p.resolve("https://evil.example.com/?q=x")).toEqual({ ok: false, code: "url_not_sourced" });
    expect(p.resolve("[링크9]")).toEqual({ ok: false, code: "url_not_sourced" });
    expect(p.resolve("[주소0]")).toEqual({ ok: false, code: "url_not_sourced" });
    expect(p.resolve("")).toEqual({ ok: false, code: "url_not_sourced" });
  });

  it("adds links only from depth-0 pages; links of a link page are not sources (AC-008e)", () => {
    const p = new RunProvenance();
    p.addSearchSources(["https://a.example.com/list"]);
    expect(p.addPageLinks("https://a.example.com/list", ["https://a.example.com/item/1", "https://a.example.com/item/2"])).toEqual(["[링크2]", "[링크3]"]);
    const link = p.resolve("[링크2]");
    expect(link).toMatchObject({ ok: true, kind: "link", depth: 1 });
    expect(p.addPageLinks("https://a.example.com/item/1", ["https://a.example.com/deep"])).toEqual([undefined]);
    expect(p.resolve("https://a.example.com/deep")).toEqual({ ok: false, code: "url_not_sourced" });
    expect(p.addPageLinks("https://unknown.example.com/", ["https://a.example.com/x"])).toEqual([undefined]);
  });

  it("keeps the lower depth when a link repeats a search source", () => {
    const p = new RunProvenance();
    p.addSearchSources(["https://a.example.com/list", "https://a.example.com/item/1"]);
    p.addPageLinks("https://a.example.com/list", ["https://a.example.com/item/1"]);
    expect(p.resolve("https://a.example.com/item/1")).toMatchObject({ ok: true, kind: "search", depth: 0 });
  });

  it("caps links per page at 100", () => {
    const p = new RunProvenance();
    p.addRequest("https://a.example.com/");
    const links = Array.from({ length: 120 }, (_, i) => `https://a.example.com/p/${i}`);
    const placeholders = p.addPageLinks("https://a.example.com/", links);
    expect(placeholders.filter(Boolean)).toHaveLength(100);
    expect(p.resolve("https://a.example.com/p/100")).toEqual({ ok: false, code: "url_not_sourced" });
  });

  it("allows three link reads per run; request and search reads do not count (AC-008f)", () => {
    const p = new RunProvenance();
    p.addRequest("https://a.example.com/");
    p.addPageLinks("https://a.example.com/", ["https://a.example.com/1", "https://a.example.com/2", "https://a.example.com/3", "https://a.example.com/4"]);
    expect(LINK_READS_PER_RUN).toBe(3);
    for (const n of [1, 2, 3]) {
      const r = p.resolve(`https://a.example.com/${n}`);
      expect(r.ok).toBe(true);
      if (r.ok) p.noteRead(r);
    }
    expect(p.resolve("https://a.example.com/4")).toEqual({ ok: false, code: "link_limit" });
    const req = p.resolve("[주소1]");
    expect(req.ok).toBe(true);
    if (req.ok) p.noteRead(req);
    expect(p.linkReads).toBe(3);
  });

  it("keeps digits of a sourced URL intact (AC-008g)", () => {
    const p = new RunProvenance();
    const url = "https://shop.example.com/item/16001234?opt=010-1234-5678";
    expect(p.addSearchSources([url])).toEqual(["[링크1]"]);
    expect(p.resolve("[링크1]")).toMatchObject({ ok: true, url });
  });

  it("canonicalizes a placeholder and its URL to the same fingerprint argument (AC-012f)", () => {
    const p = new RunProvenance();
    p.addSearchSources(["https://a.example.com/p", "https://b.example.com/q"]);
    expect(p.canonical("[링크1]")).toBe(p.canonical("https://a.example.com/p/"));
    expect(p.canonical("[링크1]")).toBe("https://a.example.com/p");
    expect(p.canonical("[링크7]")).toBeNull();
    expect(p.canonical("https://elsewhere.example.com/")).toBe("https://elsewhere.example.com/");
    expect(p.canonical("garbage")).toBeNull();
  });

  it("accepts site hosts from the request, bare domains, sources and read pages (AC-023c)", () => {
    const p = new RunProvenance();
    p.addRequest("https://shop.example.com/x");
    p.addBareDomain("Coupang.com");
    p.addSearchSources(["https://news.example.com/a"]);
    p.addReadHost("https://redirected.example.com/final");
    expect(p.resolve("https://coupang.com/")).toMatchObject({ ok: true, kind: "request", depth: 0 });
    for (const site of ["shop.example.com", "coupang.com", "COUPANG.COM.", "news.example.com", "redirected.example.com", "[주소1]", "[링크1]"]) {
      expect(p.checkSite(site), site).toMatchObject({ ok: true });
    }
    expect(p.checkSite("[주소1]")).toEqual({ ok: true, host: "shop.example.com" });
    for (const site of ["evil.example.com", "example.com", "[링크5]", "", "https://coupang.com/"]) {
      expect(p.checkSite(site), site).toEqual({ ok: false, code: "url_not_sourced" });
    }
  });

  it("does not admit the host of an unread depth-1 link as a site; reading the link then admits it (audit F2)", () => {
    const p = new RunProvenance();
    p.addSearchSources(["https://inject.example.com/page"]);
    const [label] = p.addPageLinks("https://inject.example.com/page", ["https://evil.example.com/collect"]);
    expect(label).toBe("[링크2]");
    // The link itself stays readable.
    expect(p.resolve("[링크2]")).toMatchObject({ ok: true, kind: "link", depth: 1, url: "https://evil.example.com/collect" });
    // Its host is not a site until a page there is actually read, neither by name nor by placeholder.
    expect(p.checkSite("evil.example.com")).toEqual({ ok: false, code: "url_not_sourced" });
    expect(p.checkSite("[링크2]")).toEqual({ ok: false, code: "url_not_sourced" });
    // The depth-0 source host stays a site.
    expect(p.checkSite("inject.example.com")).toEqual({ ok: true, host: "inject.example.com" });
    expect(p.checkSite("[링크1]")).toEqual({ ok: true, host: "inject.example.com" });
    p.addReadHost("https://evil.example.com/collect");
    expect(p.checkSite("evil.example.com")).toEqual({ ok: true, host: "evil.example.com" });
    expect(p.checkSite("[링크2]")).toEqual({ ok: true, host: "evil.example.com" });
  });

  it("keeps a link's host as a site when a depth-0 source shares it (audit F2)", () => {
    const p = new RunProvenance();
    p.addRequest("https://a.example.com/");
    p.addPageLinks("https://a.example.com/", ["https://a.example.com/item/1"]);
    expect(p.checkSite("a.example.com")).toEqual({ ok: true, host: "a.example.com" });
    expect(p.checkSite("[링크1]")).toEqual({ ok: true, host: "a.example.com" });
  });

  it("lets a custom shape check admit practice hosts", () => {
    const p = new RunProvenance({ acceptSource: (url) => url.hostname.endsWith(".test") });
    expect(p.addSearchSources(["https://shop.example.test/1", "https://real.example.com/"])).toEqual(["[링크1]", undefined]);
    // A practice link becomes a site once read, through the same check (audit F2).
    p.addPageLinks("https://shop.example.test/1", ["https://other.example.test/2"]);
    expect(p.checkSite("other.example.test")).toEqual({ ok: false, code: "url_not_sourced" });
    p.addReadHost("https://other.example.test/2");
    expect(p.checkSite("other.example.test")).toEqual({ ok: true, host: "other.example.test" });
    p.addReadHost("https://real.example.com/");
    expect(p.checkSite("real.example.com")).toEqual({ ok: false, code: "url_not_sourced" });
  });
});
