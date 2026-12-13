import { describe, expect, it } from "vitest";
import { isAllowed, parseRobots, robotsStatusVerdict, ROBOTS_AGENT } from "./robots.js";

// SPEC-WEB-001 REQ-009, design.md §3.4 (RFC 9309), AC-009a (20+ rows) and the status table of AC-009b.

type Row = [name: string, robots: string, path: string, allowed: boolean];

const ROWS: Row[] = [
  ["empty file allows all", "", "/item/1", true],
  ["star group disallow", "User-agent: *\nDisallow: /item/", "/item/1", false],
  ["star group other path", "User-agent: *\nDisallow: /item/", "/cart", true],
  ["disallow root", "User-agent: *\nDisallow: /", "/anything", false],
  ["robots.txt always allowed", "User-agent: *\nDisallow: /", "/robots.txt", true],
  ["empty disallow allows all", "User-agent: *\nDisallow:", "/x", true],
  ["own group wins over star", "User-agent: *\nDisallow: /\n\nUser-agent: KolbiReader\nDisallow: /private", "/public", true],
  ["own group case-insensitive", "User-agent: *\nDisallow: /\n\nuser-agent: kolbireader\nAllow: /", "/x", true],
  ["own group with version token", "User-agent: KolbiReader/1.0\nDisallow: /a", "/a/b", false],
  ["other bot group ignored", "User-agent: Googlebot\nAllow: /vp/products/\n\nUser-agent: *\nDisallow: /vp/", "/vp/products/1", false],
  ["same-name groups merge", "User-agent: KolbiReader\nDisallow: /a\n\nUser-agent: KolbiReader\nDisallow: /b", "/b/1", false],
  ["shared group lines", "User-agent: other\nUser-agent: KolbiReader\nDisallow: /shared", "/shared/x", false],
  ["longest match wins (allow)", "User-agent: *\nDisallow: /a\nAllow: /a/b", "/a/b/c", true],
  ["longest match wins (disallow)", "User-agent: *\nAllow: /a\nDisallow: /a/b", "/a/b/c", false],
  ["tie goes to allow", "User-agent: *\nDisallow: /a\nAllow: /a", "/a", true],
  ["star wildcard", "User-agent: *\nDisallow: /*.pdf", "/docs/x.pdf", false],
  ["star wildcard no match", "User-agent: *\nDisallow: /*.pdf", "/docs/x.html", true],
  ["dollar anchors end", "User-agent: *\nDisallow: /*.php$", "/x.php", false],
  ["dollar anchors end (query)", "User-agent: *\nDisallow: /*.php$", "/x.php?y=1", true],
  ["query in pattern", "User-agent: *\nDisallow: /search?q=", "/search?q=tumbler", false],
  ["percent-encoded unreserved equals plain", "User-agent: *\nDisallow: /%7Ejoe", "/~joe/x", false],
  ["plain pattern matches encoded path", "User-agent: *\nDisallow: /~joe", "/%7ejoe", false],
  ["non-ASCII pattern matches encoded path", "User-agent: *\nDisallow: /상품", "/%EC%83%81%ED%92%88/1", false],
  ["comments and spaces", "# hi\nUser-agent: * # all\n  Disallow:  /x  # no\n", "/x", false],
  ["BOM before first line", "﻿User-agent: *\nDisallow: /", "/x", false],
  ["CRLF line ends", "User-agent: *\r\nDisallow: /x\r\n", "/x", false],
  ["rules before any group ignored", "Disallow: /\nUser-agent: *\nAllow: /", "/x", true],
  ["unknown lines ignored", "User-agent: *\nSitemap: https://a.example.com/s.xml\nFoo: bar\nDisallow: /x", "/x", false],
  ["no star group, no own group", "User-agent: Googlebot\nDisallow: /", "/x", true],
];

describe("robots rules (AC-009a)", () => {
  it("has at least 20 rows", () => expect(ROWS.length).toBeGreaterThanOrEqual(20));

  it.each(ROWS)("%s", (_name, robots, path, allowed) => {
    expect(isAllowed(parseRobots(robots), path)).toBe(allowed);
  });

  it("uses the fixed service name", () => expect(ROBOTS_AGENT).toBe("KolbiReader"));

  it("reads Crawl-delay above one second, capped at ten", () => {
    expect(parseRobots("User-agent: *\nCrawl-delay: 4").crawlDelayMs).toBe(4000);
    expect(parseRobots("User-agent: *\nCrawl-delay: 60").crawlDelayMs).toBe(10_000);
    expect(parseRobots("User-agent: *\nCrawl-delay: 0.5").crawlDelayMs).toBeUndefined();
    expect(parseRobots("User-agent: *\nCrawl-delay: x").crawlDelayMs).toBeUndefined();
    expect(parseRobots("User-agent: Other\nCrawl-delay: 5").crawlDelayMs).toBeUndefined();
  });
});

describe("robots status (AC-009b)", () => {
  it.each([
    [200, "parse"],
    [204, "parse"],
    [404, "allow_all"],
    [401, "allow_all"],
    [403, "allow_all"],
    [410, "allow_all"],
    [429, "unreachable"],
    [500, "unreachable"],
    [503, "unreachable"],
    [302, "unreachable"],
    [100, "unreachable"],
  ] as const)("%i -> %s", (status, verdict) => expect(robotsStatusVerdict(status)).toBe(verdict));
});
