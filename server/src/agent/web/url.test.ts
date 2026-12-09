import { describe, expect, it } from "vitest";
import { checkUrlShape, hostAndPath, normalizeUrl, sameSource, sourceKey } from "./url.js";

// SPEC-WEB-001 REQ-005, AC-005a (address table, 50+ rows) and design.md §4.2 normalization (AC-008a, 20+ rows).

type Row = [input: string, expected: "ok" | "blocked", reason?: string];

const SHAPES: Row[] = [
  ["http://shop.example.com/", "blocked", "scheme"],
  ["ftp://shop.example.com/", "blocked", "scheme"],
  ["javascript:alert(1)", "blocked", "scheme"],
  ["data:text/html,hi", "blocked", "scheme"],
  ["file:///etc/passwd", "blocked", "scheme"],
  ["https://host.example.com:8443/", "blocked", "port"],
  ["https://host.example.com:80/", "blocked", "port"],
  ["https://host.example.com:0/", "blocked", "port"],
  ["https://user:pw@host.example.com/", "blocked", "userinfo"],
  ["https://user@host.example.com/", "blocked", "userinfo"],
  ["https://:pw@host.example.com/", "blocked", "userinfo"],
  ["https://127.0.0.1/", "blocked", "ip_literal"],
  ["https://8.8.8.8/", "blocked", "ip_literal"],
  ["https://[::1]/", "blocked", "ip_literal"],
  ["https://[2606:4700::1111]/", "blocked", "ip_literal"],
  ["https://2130706433/", "blocked", "ip_literal"],
  ["https://0x7f.1/", "blocked", "ip_literal"],
  ["https://0177.0.0.1/", "blocked", "ip_literal"],
  ["https://127.1/", "blocked", "ip_literal"],
  ["https://127.0.0.1./", "blocked", "ip_literal"],
  ["https://intranet/", "blocked", "single_label"],
  ["https://intranet./", "blocked", "single_label"],
  ["https://router/admin", "blocked", "single_label"],
  ["https://localhost/", "blocked", "single_label"],
  ["https://a.localhost/", "blocked", "special_name"],
  ["https://a.local/", "blocked", "special_name"],
  ["https://printer.LOCAL/", "blocked", "special_name"],
  ["https://metadata.internal/", "blocked", "special_name"],
  ["https://metadata.google.internal/", "blocked", "special_name"],
  ["https://x.home.arpa/", "blocked", "special_name"],
  ["https://shop.example.test/", "blocked", "special_name"],
  ["https://evil.test/", "blocked", "special_name"],
  ["https://a.invalid/", "blocked", "special_name"],
  ["https://a.example/", "blocked", "special_name"],
  ["https://x.onion/", "blocked", "special_name"],
  ["https://a.b.onion./", "blocked", "special_name"],
  ["not a url", "blocked", "parse"],
  ["", "blocked", "parse"],
  [`https://a.example.com/${"x".repeat(2100)}`, "blocked", "too_long"],
  ["https://shop.example.com/", "ok"],
  ["https://shop.example.com", "ok"],
  ["https://SHOP.Example.COM/item", "ok"],
  ["https://shop.example.com:443/item", "ok"],
  ["https://shop.example.com./item", "ok"],
  ["https://www.coupang.com/vp/products/9161569383", "ok"],
  ["https://prod.danawa.com/info/?pcode=989", "ok"],
  ["https://shop.example.com/item/16001234?opt=010-1234-5678", "ok"],
  ["https://shop.example.com/a#frag", "ok"],
  ["https://네이버.한국/", "ok"],
  ["https://xn--bcher-kva.example.com/", "ok"],
  ["https://m.ssg.com/item/itemView.ssg?itemId=1000645258383", "ok"],
  ["https://news.khan.co.kr/article/1", "ok"],
  ["https://localhost.example.com/", "ok"],
  ["https://test.example.com/", "ok"],
];

describe("checkUrlShape (AC-005a)", () => {
  it("has at least 50 rows", () => expect(SHAPES.length).toBeGreaterThanOrEqual(50));

  it.each(SHAPES)("%s -> %s %s", (input, expected, reason) => {
    const result = checkUrlShape(input);
    expect(result.ok ? "ok" : "blocked").toBe(expected);
    if (!result.ok) expect(result.reason).toBe(reason);
  });

  it("lowercases the host, drops a trailing dot and the fragment", () => {
    const result = checkUrlShape("https://SHOP.Example.com./a/b?x=1#top");
    expect(result.ok && result.url.href).toBe("https://shop.example.com/a/b?x=1");
    expect(result.ok && result.host).toBe("shop.example.com");
  });

  it("keeps the punycode host the URL parser gives for an IDN", () => {
    const result = checkUrlShape("https://네이버.한국/");
    expect(result.ok && result.host).toBe("xn--950bt9s8xi.xn--3e0b707e");
  });

  it("accepts a URL object", () => {
    expect(checkUrlShape(new URL("https://a.example.com/")).ok).toBe(true);
  });
});

type SameRow = [a: string, b: string, same: boolean];

const SAME: SameRow[] = [
  ["https://a.example.com/p", "https://A.EXAMPLE.COM/p", true],
  ["https://a.example.com/p", "HTTPS://a.example.com/p", true],
  ["https://a.example.com/p", "https://a.example.com:443/p", true],
  ["https://a.example.com/p", "https://a.example.com/p#x", true],
  ["https://a.example.com/p", "https://a.example.com/p/", true],
  ["https://a.example.com/", "https://a.example.com", true],
  ["https://a.example.com/a/b", "https://a.example.com/a/./b", true],
  ["https://a.example.com/a/b", "https://a.example.com/a/c/../b", true],
  ["https://a.example.com/p", "https://a.example.com./p", true],
  ["https://a.example.com/p?x=1", "https://a.example.com/p?x=1#y", true],
  ["https://a.example.com/p?x=1", "https://a.example.com/p/?x=1", true],
  ["https://a.example.com/%7Eu", "https://a.example.com/%7Eu", true],
  ["https://a.example.com/p?a=1&b=2", "https://a.example.com/p?b=2&a=1", false],
  ["https://a.example.com/p?id=1", "https://a.example.com/p?id=1&ref=abc", false],
  ["https://a.example.com/p", "https://a.example.com/q", false],
  ["https://a.example.com/p", "https://a.example.com/P", false],
  ["https://a.example.com/p", "https://b.example.com/p", false],
  ["https://a.example.com/p", "http://a.example.com/p", false],
  ["https://a.example.com/p", "https://a.example.com:8443/p", false],
  ["https://a.example.com/p", "https://a.example.com/p?", true],
  ["https://a.example.com/p", "https://a.example.com/p//", false],
  ["https://a.example.com/p?x=1", "https://a.example.com/p?x=2", false],
];

describe("normalization and source matching (AC-008a)", () => {
  it("has at least 20 rows", () => expect(SAME.length).toBeGreaterThanOrEqual(20));

  it.each(SAME)("%s vs %s -> %s", (a, b, same) => {
    expect(sameSource(a, b)).toBe(same);
  });

  it("normalizeUrl keeps the query as written and drops the fragment", () => {
    expect(normalizeUrl("https://A.example.com:443/x/../y?b=2&a=1#f")).toBe("https://a.example.com/y?b=2&a=1");
    expect(normalizeUrl("http://a.example.com/")).toBeNull();
    expect(normalizeUrl("nope")).toBeNull();
  });

  it("sourceKey treats one trailing slash as the same address", () => {
    expect(sourceKey("https://a.example.com/p/")).toBe(sourceKey("https://a.example.com/p"));
    expect(sourceKey("https://a.example.com/")).toBe("https://a.example.com/");
    expect(sourceKey("bad")).toBeNull();
  });

  it("hostAndPath drops the query and the fragment (records, REQ-015)", () => {
    expect(hostAndPath("https://a.example.com/u/1?x=1#y")).toBe("a.example.com/u/1");
    expect(hostAndPath(new URL("https://a.example.com"))).toBe("a.example.com/");
    expect(hostAndPath("bad")).toBe("");
  });
});
