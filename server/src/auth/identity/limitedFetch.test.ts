import { createServer, type Server } from "node:http";
import type { AddressInfo } from "node:net";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { fetchJson } from "./limitedFetch.js";

// SPEC-AUTH-001 design.md §3.1: what is accepted from a login provider, against a real server on this machine.

const MB = 1024 * 1024;
let server: Server;
let base: string;
let asked: string[];
let sent: number;
beforeEach(async () => {
  asked = [];
  sent = 0;
  server = createServer((req, res) => {
    asked.push(req.url!);
    if (req.url === "/moved") return void res.writeHead(302, { location: "/elsewhere" }).end();
    if (req.url === "/elsewhere") return void res.end('{"keys":[]}');
    if (req.url === "/small") return void res.end(`"${"x".repeat(MB - 2)}"`);
    // No content-length, and it never ends by itself.
    const more = () => {
      while (!res.destroyed && res.write(" ".repeat(64 * 1024))) sent += 64 * 1024;
    };
    res.on("drain", more);
    more();
  });
  await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
  base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
});
afterEach(async () => {
  server.closeAllConnections();
  await new Promise((resolve) => server.close(resolve));
});

const get = (path: string) => fetchJson((url, init) => fetch(url, init), base + path, {}, 5_000);

describe("fetchJson", () => {
  it("does not follow a redirect", async () => {
    await expect(get("/moved")).rejects.toThrow();
    expect(asked).toEqual(["/moved"]);
  });

  it("reads up to 1 MB, counted as it arrives", async () => {
    expect(await get("/small")).toHaveLength(MB - 2);
    const started = Date.now();
    await expect(get("/endless")).rejects.toThrow(/too large/);
    expect(Date.now() - started).toBeLessThan(3_000);
    expect(sent).toBeLessThan(50 * MB);
  });

  it("does not believe a small content-length", async () => {
    const body = new ReadableStream({ start: (c) => (c.enqueue(new Uint8Array(MB)), c.enqueue(new Uint8Array(1)), c.close()) });
    const answer = new Response(body, { headers: { "content-length": "5" } });
    await expect(fetchJson(async () => answer, "https://example.test", {}, 1_000)).rejects.toThrow(/too large/);
  });
});
