import http from "node:http";
import net from "node:net";
import zlib from "node:zlib";
import { afterAll, afterEach, beforeAll, describe, expect, it, vi } from "vitest";
import { type ConnectFunction, FIXED_HEADERS, HttpsPageFetcher, PAGE_MAX_BYTES, PAGE_TYPES, type PinnedLookup, pinnedLookup } from "./fetcher.js";
import type { ResolvedAddress } from "./ipRanges.js";

// SPEC-WEB-001 REQ-004, REQ-005, REQ-006, design.md §3.1 steps 4-7 and §9.1: the real fetcher against a loopback test
// server. A fake resolver answers public addresses; the test-only connect function sends that connection to loopback
// (plain TCP standing in for TLS). No test here reaches the internet.

type Handler = (req: http.IncomingMessage, res: http.ServerResponse) => void;

let handler: Handler = (_req, res) => res.end("ok");
const seen: http.IncomingMessage[] = [];
const server = http.createServer((req, res) => {
  seen.push(req);
  handler(req, res);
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
afterEach(() => {
  seen.length = 0;
  handler = (_req, res) => res.end("ok");
  vi.unstubAllEnvs();
});

const PUBLIC: ResolvedAddress[] = [{ address: "93.184.216.34", family: 4 }];

function kit(answers: ResolvedAddress[][] | (() => Promise<ResolvedAddress[]>) = [PUBLIC]) {
  const lookups: string[] = [];
  const connects: { host?: string | null; servername?: string | null; lookup?: PinnedLookup }[] = [];
  const queue = Array.isArray(answers) ? [...answers] : [];
  const resolve = async (host: string) => {
    lookups.push(host);
    if (!Array.isArray(answers)) return answers();
    return queue.length > 1 ? queue.shift()! : queue[0]!;
  };
  const connect: ConnectFunction = (options) => {
    connects.push({ host: options.host ?? null, servername: options.servername ?? null, ...(options.lookup && { lookup: options.lookup }) });
    return net.connect({ host: "127.0.0.1", port });
  };
  return { fetcher: new HttpsPageFetcher({ resolve, connect }), lookups, connects };
}

const page = (path = "/item/1") => new URL(`https://shop.example.com${path}`);
const signal = () => new AbortController().signal;
const pageOptions = () => ({ signal: signal(), acceptTypes: PAGE_TYPES });

describe("pinnedLookup (AC-005c)", () => {
  const addresses: ResolvedAddress[] = [
    { address: "93.184.216.34", family: 4 },
    { address: "2606:4700::1111", family: 6 },
  ];

  it("answers the checked list for all: true and the first address otherwise, never a fresh lookup", () => {
    const lookup = pinnedLookup(addresses);
    const all = vi.fn();
    lookup("anything.example", { all: true }, all);
    expect(all).toHaveBeenCalledWith(null, addresses);
    const one = vi.fn();
    lookup("anything.example", {}, one);
    expect(one).toHaveBeenCalledWith(null, "93.184.216.34", 4);
    const none = vi.fn();
    lookup("x", undefined, one);
    pinnedLookup([])("x", {}, none);
    expect(none.mock.calls[0]?.[0]).toBeInstanceOf(Error);
  });
});

describe("address gate before connecting (AC-005b)", () => {
  it.each([
    ["loopback", [{ address: "127.0.0.1", family: 4 }]],
    ["private", [{ address: "10.0.0.5", family: 4 }]],
    ["metadata", [{ address: "169.254.169.254", family: 4 }]],
    ["mapped loopback", [{ address: "::ffff:127.0.0.1", family: 6 }]],
    ["unique local", [{ address: "fc00::1", family: 6 }]],
    ["one public, one private", [{ address: "8.8.8.8", family: 4 }, { address: "192.168.0.1", family: 4 }]],
  ] as [string, ResolvedAddress[]][])("%s -> url_blocked, no connection", async (_name, answer) => {
    const { fetcher, connects } = kit([answer]);
    expect(await fetcher.fetch(page(), pageOptions())).toEqual({ kind: "failure", code: "url_blocked" });
    expect(connects).toHaveLength(0);
  });

  it("rejects a bad shape before any lookup", async () => {
    const { fetcher, lookups } = kit();
    expect(await fetcher.fetch(new URL("http://shop.example.com/"), pageOptions())).toEqual({ kind: "failure", code: "url_blocked" });
    expect(await fetcher.fetch(new URL("https://localhost/"), pageOptions())).toEqual({ kind: "failure", code: "url_blocked" });
    expect(lookups).toEqual([]);
  });

  it("a lookup error or an empty answer is fetch_failed", async () => {
    expect(await kit(async () => Promise.reject(new Error("ENOTFOUND"))).fetcher.fetch(page(), pageOptions())).toEqual({ kind: "failure", code: "fetch_failed" });
    expect(await kit([[]]).fetcher.fetch(page(), pageOptions())).toEqual({ kind: "failure", code: "fetch_failed" });
  });

  it("an already aborted signal never looks up", async () => {
    const { fetcher, lookups } = kit();
    const controller = new AbortController();
    controller.abort();
    expect(await fetcher.fetch(page(), { signal: controller.signal })).toEqual({ kind: "failure", code: "fetch_failed" });
    expect(lookups).toEqual([]);
  });
});

describe("one GET exchange (AC-001c, AC-005c, AC-006)", () => {
  it("sends GET with the fixed headers only, pinned to the checked address", async () => {
    handler = (_req, res) => res.writeHead(200, { "content-type": "text/html; charset=utf-8" }).end("<p>안녕</p>");
    const { fetcher, connects } = kit([[{ address: "93.184.216.34", family: 4 }, { address: "2606:4700::1111", family: 6 }]]);
    const result = await fetcher.fetch(page("/item/1?id=7"), pageOptions());
    expect(result).toMatchObject({ kind: "response", status: 200, contentType: "text/html; charset=utf-8", truncated: false });
    if (result.kind === "response") expect(result.body.toString("utf8")).toBe("<p>안녕</p>");
    const req = seen[0]!;
    expect(req.method).toBe("GET");
    expect(req.url).toBe("/item/1?id=7");
    const sent = Object.keys(req.headers).filter((name) => name !== "host" && name !== "connection").sort();
    expect(sent).toEqual(Object.keys(FIXED_HEADERS).map((name) => name.toLowerCase()).sort());
    expect(req.headers["user-agent"]).toBe(FIXED_HEADERS["User-Agent"]);
    expect(req.headers.host).toBe("shop.example.com");
    expect(connects).toHaveLength(1);
    expect(connects[0]).toMatchObject({ host: "shop.example.com", servername: "shop.example.com" });
    const all = vi.fn();
    connects[0]!.lookup!("shop.example.com", { all: true }, all);
    expect(all.mock.calls[0]?.[1]).toEqual([
      { address: "93.184.216.34", family: 4 },
      { address: "2606:4700::1111", family: 6 },
    ]);
  });

  it("never stores a cookie: a Set-Cookie answer leaves the next request without Cookie (AC-006b)", async () => {
    handler = (_req, res) => res.writeHead(200, { "content-type": "text/plain", "set-cookie": "sid=abc; Path=/" }).end("x");
    const { fetcher } = kit();
    await fetcher.fetch(page(), pageOptions());
    await fetcher.fetch(page(), pageOptions());
    expect(seen).toHaveLength(2);
    expect(seen.every((req) => req.headers.cookie === undefined && req.headers.authorization === undefined && req.headers.referer === undefined)).toBe(true);
  });

  it("ignores proxy environment variables (AC-006c)", async () => {
    vi.stubEnv("HTTPS_PROXY", "http://127.0.0.1:9");
    vi.stubEnv("NODE_USE_ENV_PROXY", "1");
    handler = (_req, res) => res.writeHead(200, { "content-type": "text/plain" }).end("direct");
    const { fetcher, connects } = kit();
    const result = await fetcher.fetch(page(), pageOptions());
    expect(result).toMatchObject({ kind: "response", status: 200 });
    expect(connects[0]).toMatchObject({ host: "shop.example.com" });
    expect(seen[0]!.url).toBe("/item/1");
  });

  it("shares one lookup per host through the resolved map", async () => {
    const { fetcher, lookups } = kit([PUBLIC, [{ address: "127.0.0.1", family: 4 }]]);
    const resolved = new Map<string, ResolvedAddress[]>();
    await fetcher.fetch(page("/robots.txt"), { signal: signal(), resolved });
    const second = await fetcher.fetch(page(), { signal: signal(), resolved });
    expect(second).toMatchObject({ kind: "response", status: 200 });
    expect(lookups).toEqual(["shop.example.com"]);
  });
});

describe("status answers (design.md §3.1 step 6)", () => {
  it("a redirect returns its Location without reading the body", async () => {
    handler = (_req, res) => res.writeHead(302, { location: "https://10.0.0.5/" }).end("x".repeat(1000));
    expect(await kit().fetcher.fetch(page(), pageOptions())).toEqual({
      kind: "response",
      status: 302,
      location: "https://10.0.0.5/",
      wwwAuthenticate: false,
      body: Buffer.alloc(0),
      truncated: false,
      received: 0,
    });
  });

  it("401, 403 and a 200 with WWW-Authenticate come back as status facts", async () => {
    handler = (req, res) => {
      if (req.url === "/a") res.writeHead(401).end();
      else if (req.url === "/b") res.writeHead(403).end();
      else res.writeHead(200, { "content-type": "text/html", "www-authenticate": "Basic" }).end("<p>x</p>");
    };
    const { fetcher } = kit();
    expect(await fetcher.fetch(page("/a"), pageOptions())).toMatchObject({ status: 401, body: Buffer.alloc(0) });
    expect(await fetcher.fetch(page("/b"), pageOptions())).toMatchObject({ status: 403 });
    expect(await fetcher.fetch(page("/c"), pageOptions())).toMatchObject({ status: 200, wwwAuthenticate: true });
  });
});

describe("body limits (AC-004a, g, h)", () => {
  it.each(["application/pdf", "image/png", undefined])("Content-Type %s is unsupported_content", async (type) => {
    handler = (_req, res) => {
      if (type !== undefined) res.setHeader("content-type", type);
      res.writeHead(200).end("x");
    };
    expect(await kit().fetcher.fetch(page(), pageOptions())).toEqual({ kind: "failure", code: "unsupported_content" });
  });

  it.each(["gzip, br", "zstd", "compress"])("Content-Encoding %s is unsupported_encoding", async (encoding) => {
    handler = (_req, res) => res.writeHead(200, { "content-type": "text/html", "content-encoding": encoding }).end("x");
    expect(await kit().fetcher.fetch(page(), pageOptions())).toEqual({ kind: "failure", code: "unsupported_encoding" });
  });

  it.each([
    ["gzip", zlib.gzipSync],
    ["x-gzip", zlib.gzipSync],
    ["deflate", zlib.deflateSync],
    ["br", zlib.brotliCompressSync],
    ["identity", (b: Buffer) => b],
  ] as [string, (b: Buffer) => Buffer][])("decodes %s", async (encoding, encode) => {
    handler = (_req, res) => res.writeHead(200, { "content-type": "text/plain; charset=utf-8", "content-encoding": encoding }).end(encode(Buffer.from("텀블러 18,000원")));
    const result = await kit().fetcher.fetch(page(), pageOptions());
    expect(result.kind === "response" && result.body.toString("utf8")).toBe("텀블러 18,000원");
  });

  it("cuts a compression bomb at 2 MB of decoded bytes", async () => {
    const bomb = zlib.gzipSync(Buffer.alloc(3 * 1024 * 1024, 0x61));
    expect(bomb.length).toBeLessThan(100 * 1024);
    handler = (_req, res) => res.writeHead(200, { "content-type": "text/plain", "content-encoding": "gzip" }).end(bomb);
    const result = await kit().fetcher.fetch(page(), pageOptions());
    expect(result).toMatchObject({ kind: "response", truncated: true });
    if (result.kind === "response") expect(result.body.length).toBe(PAGE_MAX_BYTES);
  });

  it("cuts a 3 MB plain body at 2 MB received (no Content-Length)", async () => {
    handler = (_req, res) => {
      res.writeHead(200, { "content-type": "text/plain" });
      for (let i = 0; i < 3; i++) res.write(Buffer.alloc(1024 * 1024, 0x62));
      res.end();
    };
    const result = await kit().fetcher.fetch(page(), pageOptions());
    expect(result).toMatchObject({ kind: "response", truncated: true, received: PAGE_MAX_BYTES });
    if (result.kind === "response") expect(result.body.length).toBe(PAGE_MAX_BYTES);
  });

  it("cuts a large compressed body at 2 MB received", async () => {
    const random = Buffer.from(Array.from({ length: 3 * 1024 * 1024 }, (_, i) => (i * 7919 + (i >> 3)) % 251));
    const packed = zlib.gzipSync(random, { level: 0 });
    handler = (_req, res) => res.writeHead(200, { "content-type": "text/plain", "content-encoding": "gzip" }).end(packed);
    const result = await kit().fetcher.fetch(page(), pageOptions());
    expect(result).toMatchObject({ kind: "response", truncated: true });
    if (result.kind === "response") {
      expect(result.received).toBe(PAGE_MAX_BYTES);
      expect(result.body.length).toBeLessThanOrEqual(PAGE_MAX_BYTES);
    }
  });

  it("refuses Content-Length 3000000 before reading (too_large), unless asked to cut", async () => {
    handler = (_req, res) => res.writeHead(200, { "content-type": "text/plain", "content-length": "3000000" }).end(Buffer.alloc(3_000_000));
    const { fetcher } = kit();
    expect(await fetcher.fetch(page(), pageOptions())).toEqual({ kind: "failure", code: "too_large" });
    const cut = await fetcher.fetch(page(), { signal: signal(), maxBytes: 1000, cutOversize: true });
    expect(cut).toMatchObject({ kind: "response", truncated: true });
    if (cut.kind === "response") expect(cut.body.length).toBe(1000);
  });

  it("a broken compressed body is fetch_failed", async () => {
    handler = (_req, res) => res.writeHead(200, { "content-type": "text/plain", "content-encoding": "gzip" }).end("not gzip at all");
    expect(await kit().fetcher.fetch(page(), pageOptions())).toEqual({ kind: "failure", code: "fetch_failed" });
  });
});

describe("time limits (AC-004b)", () => {
  it("a silent server ends as fetch_timeout and the request is closed", async () => {
    let closed = false;
    handler = (req) => req.socket.on("close", () => (closed = true));
    expect(await kit().fetcher.fetch(page(), { ...pageOptions(), timeoutMs: 50 })).toEqual({ kind: "failure", code: "fetch_timeout" });
    for (let i = 0; i < 50 && !closed; i++) await new Promise((r) => setTimeout(r, 10));
    expect(closed).toBe(true);
  });

  it("the step signal ends the exchange as fetch_failed", async () => {
    handler = () => undefined;
    const controller = new AbortController();
    const pending = kit().fetcher.fetch(page(), { signal: controller.signal, acceptTypes: PAGE_TYPES });
    setTimeout(() => controller.abort(), 20);
    expect(await pending).toEqual({ kind: "failure", code: "fetch_failed" });
  });

  it("a connection error is fetch_failed", async () => {
    const fetcher = new HttpsPageFetcher({
      resolve: async () => PUBLIC,
      connect: () => net.connect({ host: "127.0.0.1", port: 1 }),
    });
    expect(await fetcher.fetch(page(), pageOptions())).toEqual({ kind: "failure", code: "fetch_failed" });
  });
});
