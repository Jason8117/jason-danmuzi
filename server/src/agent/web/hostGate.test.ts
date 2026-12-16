import { MemoryDailyUsage } from "../../domain/userQuota.js";
import http from "node:http";
import net from "node:net";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { type FakeRoute, FakeFetcher } from "./fakeFetcher.js";
import { HttpsPageFetcher } from "./fetcher.js";
import { DailyCounter, HOST_SPACING_MS, PAGE_CACHE_MS, ROBOTS_CACHE_MS, ROBOTS_UNREACHABLE_MS, WebGate, seoulDate } from "./hostGate.js";
import type { ResolvedAddress } from "./ipRanges.js";

// SPEC-WEB-001 REQ-004, REQ-005, REQ-009, REQ-010, design.md §3.1-§3.4 and §3.6: the host gate on a fake fetcher and a
// fake clock (every wait moves the clock), plus two runs of the real fetcher on a loopback server for DNS pinning.

const ROBOTS = "https://shop.example.com/robots.txt";
const PAGE = "https://shop.example.com/item/1";
const html = (body: string) => ({ contentType: "text/html; charset=utf-8", body });

function setup(routes: Record<string, FakeRoute>, limit = 500) {
  let t = Date.parse("2026-12-09T03:00:00Z");
  const fetcher = new FakeFetcher({ [ROBOTS]: { status: 404 }, ...routes });
  const counter = new DailyCounter(limit, () => t);
  const times: { url: string; at: number }[] = [];
  const timed: FakeFetcher = Object.assign(Object.create(fetcher) as FakeFetcher, {
    fetch: (url: URL, options: Parameters<FakeFetcher["fetch"]>[1]) => {
      times.push({ url: url.href, at: t });
      return fetcher.fetch(url, options);
    },
  });
  const gate = new WebGate({
    fetcher: timed,
    counter,
    now: () => t,
    sleep: async (ms) => {
      t += Math.max(0, ms);
    },
  });
  const pages = () => fetcher.requests.filter((r) => !r.url.endsWith("/robots.txt"));
  const robots = () => fetcher.requests.filter((r) => r.url.endsWith("/robots.txt"));
  return { gate, fetcher, counter, times, pages, robots, advance: (ms: number) => (t += ms), signal: new AbortController().signal };
}

describe("a page read (AC-003, AC-010c)", () => {
  it("reads, extracts and keeps the password fact without blocking", async () => {
    const k = setup({ [PAGE]: html('<title>텀블러</title><p>18,000원</p><input type="password"><a href="/item/2">다른</a>') });
    const read = await k.gate.read(PAGE, k.signal);
    expect(read).toMatchObject({ ok: true, url: PAGE, finalUrl: PAGE, status: 200, cached: false, truncated: false });
    if (read.ok) {
      expect(read.page.title).toBe("텀블러");
      expect(read.page.hasPassword).toBe(true);
      expect(read.page.links.map((l) => l.url)).toEqual(["https://shop.example.com/item/2"]);
    }
  });

  it("decodes an EUC-KR page by header and by early meta (AC-003b)", async () => {
    const euc = Buffer.from([0xc5, 0xd2, 0xba, 0xed, 0xb7, 0xaf]);
    const k = setup({
      [PAGE]: { contentType: "text/html; charset=euc-kr", body: Buffer.concat([Buffer.from("<p>"), euc]) },
      "https://shop.example.com/item/2": { contentType: "text/html", body: Buffer.concat([Buffer.from('<meta charset="euc-kr"><p>'), euc]) },
      "https://shop.example.com/item/3": { contentType: "text/html; charset=shift_jis", body: "x" },
    });
    for (const url of [PAGE, "https://shop.example.com/item/2"]) {
      const read = await k.gate.read(url, k.signal);
      expect(read.ok && read.page.text).toBe("텀블러");
    }
    expect(await k.gate.read("https://shop.example.com/item/3", k.signal)).toMatchObject({ ok: false, code: "unsupported_charset" });
  });

  it("refuses a bad shape with no request at all", async () => {
    const k = setup({});
    for (const url of ["http://shop.example.com/", "https://127.0.0.1/", "https://shop.example.test/", "not a url"]) {
      expect(await k.gate.read(url, k.signal)).toEqual({ ok: false, code: "url_blocked" });
    }
    expect(k.fetcher.requests).toEqual([]);
  });

  it("passes fetch failures through with the host only", async () => {
    const k = setup({ [PAGE]: () => ({ kind: "failure", code: "fetch_timeout" }) });
    expect(await k.gate.read(PAGE, k.signal)).toEqual({ ok: false, code: "fetch_timeout", host: "shop.example.com" });
  });
});

describe("login and blocked answers (AC-010a, b)", () => {
  it.each([
    [{ status: 401 }, "login_required"],
    [{ ...html("<p>secret</p>"), wwwAuthenticate: true }, "login_required"],
    [{ status: 403 }, "fetch_blocked"],
    [{ status: 500 }, "fetch_failed"],
    [{ status: 404 }, "fetch_failed"],
  ] as const)("%o -> %s with one page request", async (answer, code) => {
    const k = setup({ [PAGE]: answer });
    expect(await k.gate.read(PAGE, k.signal)).toMatchObject({ ok: false, code, host: "shop.example.com" });
    expect(k.pages()).toHaveLength(1);
  });
});

describe("robots.txt (AC-009b, c, d)", () => {
  it.each([
    [{ status: 404 }, true],
    [{ status: 401 }, true],
    [{ status: 403 }, true],
    [{ status: 429 }, false],
    [{ status: 503 }, false],
    [() => ({ kind: "failure" as const, code: "fetch_timeout" as const }), false],
    [{ status: 302, location: "https://10.0.0.5/robots.txt" }, false],
  ] as [FakeRoute, boolean][])("robots %o -> page read %s", async (answer, allowed) => {
    const k = setup({ [ROBOTS]: answer, [PAGE]: html("<p>ok</p>") });
    const read = await k.gate.read(PAGE, k.signal);
    if (allowed) expect(read.ok).toBe(true);
    else {
      expect(read).toMatchObject({ ok: false, code: "robots_unavailable" });
      expect(k.pages()).toHaveLength(0);
    }
  });

  it("a disallowed path is robots_disallowed with no page request; the agent group wins", async () => {
    const k = setup({
      [ROBOTS]: { contentType: "text/plain", body: "﻿User-agent: *\nDisallow: /\n\nUser-agent: kolbireader\nDisallow: /item/\nAllow: /item/2" },
      "https://shop.example.com/item/2": html("<p>ok</p>"),
      "https://shop.example.com/about": html("<p>ok</p>"),
    });
    expect(await k.gate.read(PAGE, k.signal)).toEqual({ ok: false, code: "robots_disallowed", host: "shop.example.com" });
    expect((await k.gate.read("https://shop.example.com/item/2", k.signal)).ok).toBe(true);
    expect((await k.gate.read("https://shop.example.com/about", k.signal)).ok).toBe(true);
    expect(k.pages().map((r) => r.url)).toEqual(["https://shop.example.com/item/2", "https://shop.example.com/about"]);
  });

  it("asks robots.txt once per host for 24 hours", async () => {
    const k = setup({ [PAGE]: html("a"), "https://shop.example.com/item/2": html("b") });
    await k.gate.read(PAGE, k.signal);
    await k.gate.read("https://shop.example.com/item/2", k.signal);
    expect(k.robots()).toHaveLength(1);
    k.advance(ROBOTS_CACHE_MS);
    await k.gate.read("https://shop.example.com/item/2", k.signal);
    expect(k.robots()).toHaveLength(2);
  });

  it("asks an unreachable robots.txt again after ten minutes", async () => {
    let status = 503;
    const k = setup({ [ROBOTS]: () => ({ status }), [PAGE]: html("a") });
    expect((await k.gate.read(PAGE, k.signal)).ok).toBe(false);
    status = 404;
    expect((await k.gate.read(PAGE, k.signal)).ok).toBe(false);
    k.advance(ROBOTS_UNREACHABLE_MS);
    expect((await k.gate.read(PAGE, k.signal)).ok).toBe(true);
  });

  it("follows five robots redirects, not six", async () => {
    const chain = (n: number) => {
      const routes: Record<string, FakeRoute> = {};
      for (let i = 0; i < n; i++) {
        const from = i === 0 ? ROBOTS : `https://shop.example.com/r${i}`;
        routes[from] = { status: 301, location: `/r${i + 1}` };
      }
      routes[`https://shop.example.com/r${n}`] = { contentType: "text/plain", body: "User-agent: *\nDisallow: /item/" };
      return routes;
    };
    expect(await setup({ ...chain(5), [PAGE]: html("a") }).gate.read(PAGE, new AbortController().signal)).toMatchObject({ code: "robots_disallowed" });
    expect(await setup({ ...chain(6), [PAGE]: html("a") }).gate.read(PAGE, new AbortController().signal)).toMatchObject({ code: "robots_unavailable" });
  });

  it("a host that fails the address gate is url_blocked, not a robots problem", async () => {
    const k = setup({ [ROBOTS]: () => ({ kind: "failure", code: "url_blocked" }) });
    expect(await k.gate.read(PAGE, k.signal)).toEqual({ ok: false, code: "url_blocked", host: "shop.example.com" });
  });
});

describe("page redirects (AC-005d)", () => {
  it.each(["https://10.0.0.5/", "http://shop.example.com/x", "https://shop.example.com:8443/x", "https://intranet/"])(
    "302 to %s is url_blocked before a second page request",
    async (location) => {
      const k = setup({ [PAGE]: { status: 302, location } });
      expect(await k.gate.read(PAGE, k.signal)).toMatchObject({ ok: false, code: "url_blocked" });
      expect(k.pages()).toHaveLength(1);
    },
  );

  it("three redirects are followed through robots of the new host; a fourth is fetch_failed", async () => {
    const routes: Record<string, FakeRoute> = {
      [PAGE]: { status: 301, location: "https://www.example.org/a" },
      "https://www.example.org/robots.txt": { status: 404 },
      "https://www.example.org/a": { status: 302, location: "/b" },
      "https://www.example.org/b": { status: 307, location: "/c" },
      "https://www.example.org/c": html("<p>end</p>"),
    };
    const k = setup(routes);
    expect(await k.gate.read(PAGE, k.signal)).toMatchObject({ ok: true, finalUrl: "https://www.example.org/c", url: PAGE });
    expect(k.robots().map((r) => r.url)).toEqual([ROBOTS, "https://www.example.org/robots.txt"]);
    const four = setup({ ...routes, "https://www.example.org/c": { status: 308, location: "/d" }, "https://www.example.org/d": html("x") });
    expect(await four.gate.read(PAGE, four.signal)).toMatchObject({ ok: false, code: "fetch_failed" });
    expect(four.pages().map((r) => r.url)).not.toContain("https://www.example.org/d");
  });

  it("a redirect without Location is fetch_failed", async () => {
    const k = setup({ [PAGE]: { status: 302 } });
    expect(await k.gate.read(PAGE, k.signal)).toMatchObject({ ok: false, code: "fetch_failed" });
  });
});

describe("daily count, spacing and cache (AC-004c, d, e)", () => {
  it("the third page fetch of the day passes WEB_DAILY_LIMIT=2; robots is not counted; a new Seoul day resets", async () => {
    const k = setup({ [PAGE]: html("a"), "https://shop.example.com/item/2": html("b"), "https://shop.example.com/item/3": html("c") }, 2);
    expect((await k.gate.read(PAGE, k.signal)).ok).toBe(true);
    expect((await k.gate.read("https://shop.example.com/item/2", k.signal)).ok).toBe(true);
    expect(await k.gate.read("https://shop.example.com/item/3", k.signal)).toMatchObject({ ok: false, code: "web_daily_limit" });
    expect(k.robots()).toHaveLength(1);
    k.advance(24 * 60 * 60_000);
    expect((await k.gate.read("https://shop.example.com/item/3", k.signal)).ok).toBe(true);
  });

  it("two pages of one host are at least one second apart; Crawl-delay widens the gap", async () => {
    const k = setup({ [PAGE]: html("a"), "https://shop.example.com/item/2": html("b") });
    await k.gate.read(PAGE, k.signal);
    await k.gate.read("https://shop.example.com/item/2", k.signal);
    const pages = k.times.filter((x) => !x.url.endsWith("robots.txt"));
    expect(pages[1]!.at - pages[0]!.at).toBeGreaterThanOrEqual(HOST_SPACING_MS);

    const slow = setup({ [ROBOTS]: { contentType: "text/plain", body: "User-agent: *\nCrawl-delay: 3" }, [PAGE]: html("a"), "https://shop.example.com/item/2": html("b") });
    await slow.gate.read(PAGE, slow.signal);
    await slow.gate.read("https://shop.example.com/item/2", slow.signal);
    const slowPages = slow.times.filter((x) => !x.url.endsWith("robots.txt"));
    expect(slowPages[1]!.at - slowPages[0]!.at).toBeGreaterThanOrEqual(3000);
  });

  it("an aborted step does not fetch after waiting its turn", async () => {
    const k = setup({ [PAGE]: html("a") });
    const controller = new AbortController();
    controller.abort();
    expect(await k.gate.read(PAGE, controller.signal)).toMatchObject({ ok: false, code: "fetch_failed" });
    expect(k.pages()).toHaveLength(0);
  });

  it("the same URL within ten minutes is one fetch (memory only); later it is fetched again", async () => {
    const k = setup({ [PAGE]: html("a") });
    await k.gate.read(PAGE, k.signal);
    expect(await k.gate.read(`${PAGE}#frag`, k.signal)).toMatchObject({ ok: true, cached: true });
    expect(k.pages()).toHaveLength(1);
    k.advance(PAGE_CACHE_MS);
    expect(await k.gate.read(PAGE, k.signal)).toMatchObject({ ok: true, cached: false });
    expect(k.pages()).toHaveLength(2);
  });
});

describe("the real wait", () => {
  it("waits for the host's turn and stops waiting when the step is aborted", async () => {
    const fetcher = new FakeFetcher({ [ROBOTS]: { status: 404 }, [PAGE]: html("a"), "https://shop.example.com/item/2": html("b") });
    const gate = new WebGate({ fetcher, counter: new DailyCounter(10) });
    expect((await gate.read(PAGE, new AbortController().signal)).ok).toBe(true);
    const controller = new AbortController();
    const started = Date.now();
    const pending = gate.read("https://shop.example.com/item/2", controller.signal);
    setTimeout(() => controller.abort(), 30);
    expect(await pending).toMatchObject({ ok: false, code: "fetch_failed" });
    expect(Date.now() - started).toBeLessThan(HOST_SPACING_MS);
    expect(fetcher.requests.map((r) => r.url)).not.toContain("https://shop.example.com/item/2");
  });
});

describe("DailyCounter and seoulDate", () => {
  it("takes, refuses past the limit and records spent searches", () => {
    let t = Date.parse("2026-12-09T14:59:00Z");
    const counter = new DailyCounter(5, () => t);
    expect(counter.take(3)).toBe(true);
    expect(counter.take(3)).toBe(false);
    counter.add(3);
    expect(counter.hasRoom()).toBe(false);
    t += 60_000; // 00:00 in Seoul
    expect(counter.hasRoom()).toBe(true);
    expect(seoulDate(Date.parse("2026-12-09T15:00:00Z"))).toBe("2026-12-10");
  });
});

describe("real fetcher through the gate on loopback (AC-005c)", () => {
  const seen: string[] = [];
  const server = http.createServer((req, res) => {
    seen.push(req.url ?? "");
    if (req.url === "/robots.txt") res.writeHead(404).end();
    else if (req.url === "/hop") res.writeHead(302, { location: "https://10.0.0.5/" }).end();
    else res.writeHead(200, { "content-type": "text/html; charset=utf-8" }).end("<title>pinned</title>");
  });
  let port = 0;
  beforeAll(async () => {
    await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
    port = (server.address() as net.AddressInfo).port;
  });
  afterAll(async () => {
    server.closeAllConnections();
    await new Promise((resolve) => server.close(resolve));
  });

  function realGate(answers: ResolvedAddress[][]) {
    const lookups: string[] = [];
    const connected: string[] = [];
    const fetcher = new HttpsPageFetcher({
      resolve: async (host) => {
        lookups.push(host);
        return answers.length > 1 ? answers.shift()! : answers[0]!;
      },
      connect: (options) => {
        const first = vi_lookup(options.lookup);
        connected.push(first);
        return net.connect({ host: "127.0.0.1", port });
      },
    });
    return { gate: new WebGate({ fetcher, counter: new DailyCounter(10), sleep: async () => undefined }), lookups, connected };
  }

  function vi_lookup(lookup: ((h: string, o: { all?: boolean }, cb: (e: unknown, a: unknown) => void) => void) | undefined): string {
    let address = "";
    lookup?.("ignored", { all: true }, (_e, list) => (address = (list as { address: string }[]).map((a) => a.address).join(",")));
    return address;
  }

  it("a rebinding answer on a second lookup is never seen: one lookup, every connection to the first address", async () => {
    const k = realGate([[{ address: "93.184.216.34", family: 4 }], [{ address: "127.0.0.1", family: 4 }]]);
    const read = await k.gate.read("https://shop.example.com/item/1", new AbortController().signal);
    expect(read).toMatchObject({ ok: true });
    expect(k.lookups).toEqual(["shop.example.com"]);
    expect(k.connected).toEqual(["93.184.216.34", "93.184.216.34"]);
  });

  it("a redirect to a private address stops before a second page connection", async () => {
    const k = realGate([[{ address: "93.184.216.34", family: 4 }]]);
    seen.length = 0;
    expect(await k.gate.read("https://shop.example.com/hop", new AbortController().signal)).toMatchObject({ ok: false, code: "url_blocked" });
    expect(seen).toEqual(["/robots.txt", "/hop"]);
  });

  it("a host resolving to a private address makes no connection at all", async () => {
    const k = realGate([[{ address: "10.1.2.3", family: 4 }]]);
    expect(await k.gate.read("https://shop.example.com/item/1", new AbortController().signal)).toMatchObject({ ok: false, code: "url_blocked" });
    expect(k.connected).toEqual([]);
  });
});

describe("the server's web count kept in the usage store (SPEC-AUTH-001 REQ-012)", () => {
  it("a counter made after a restart goes on from the stored count, with the same rules", () => {
    const usage = new MemoryDailyUsage(() => new Date("2026-12-02T03:00:00.000Z"));
    const before = new DailyCounter(5, Date.now, usage);
    expect(before.take(3)).toBe(true);
    const after = new DailyCounter(5, Date.now, usage);
    expect(after.hasRoom(2)).toBe(true);
    expect(after.take(3)).toBe(false);
    after.add(4);
    expect(before.hasRoom()).toBe(false);
  });
});
