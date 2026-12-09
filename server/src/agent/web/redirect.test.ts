import { describe, expect, it } from "vitest";
import { isRedirect, nextHop, PAGE_REDIRECTS, ROBOTS_REDIRECTS } from "./redirect.js";

// SPEC-WEB-001 REQ-005, design.md §3.3, AC-005d: every redirect target passes the address-shape gate again.

describe("redirect", () => {
  it("knows the redirect statuses", () => {
    for (const status of [301, 302, 303, 307, 308]) expect(isRedirect(status)).toBe(true);
    for (const status of [200, 300, 304, 305, 306, 400, 500]) expect(isRedirect(status)).toBe(false);
  });

  it("fixes the hop limits", () => {
    expect(PAGE_REDIRECTS).toBe(3);
    expect(ROBOTS_REDIRECTS).toBe(5);
  });

  const from = new URL("https://shop.example.com/a/b");

  it.each([
    ["/c", "https://shop.example.com/c"],
    ["c", "https://shop.example.com/a/c"],
    ["https://other.example.com/x?y=1", "https://other.example.com/x?y=1"],
    ["//cdn.example.com/p", "https://cdn.example.com/p"],
    ["https://shop.example.com/z#frag", "https://shop.example.com/z"],
  ])("follows %s", (location, expected) => {
    const hop = nextHop(from, location, 0, PAGE_REDIRECTS);
    expect(hop.ok && hop.url.href).toBe(expected);
  });

  it.each([
    ["https://10.0.0.5/", "url_blocked"],
    ["http://shop.example.com/", "url_blocked"],
    ["https://shop.example.com:8443/", "url_blocked"],
    ["https://metadata.internal/", "url_blocked"],
    ["https://user@shop.example.com/", "url_blocked"],
  ])("blocks %s", (location, code) => {
    const hop = nextHop(from, location, 0, PAGE_REDIRECTS);
    expect(hop.ok).toBe(false);
    if (!hop.ok) expect(hop.code).toBe(code);
  });

  it("fails without a Location and past the hop limit", () => {
    expect(nextHop(from, undefined, 0, PAGE_REDIRECTS)).toEqual({ ok: false, code: "fetch_failed" });
    expect(nextHop(from, "", 0, PAGE_REDIRECTS)).toEqual({ ok: false, code: "fetch_failed" });
    expect(nextHop(from, "/x", 3, PAGE_REDIRECTS)).toEqual({ ok: false, code: "fetch_failed" });
    expect(nextHop(from, "/x", 2, PAGE_REDIRECTS).ok).toBe(true);
  });

  it("fails on a Location that does not parse", () => {
    expect(nextHop(from, "https://[bad", 0, PAGE_REDIRECTS)).toEqual({ ok: false, code: "url_blocked" });
  });
});
