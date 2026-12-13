import http from "node:http";
import net from "node:net";
import { afterEach, describe, expect, it, vi } from "vitest";
import { isLoopbackHost, takeViolations } from "./networkGuard.js";

// SPEC-WEB-001 AC-022a: outside connections and unswapped fetch calls fail the test; loopback and stubbed fetch pass.

describe("internet guard (AC-022a)", () => {
  afterEach(() => vi.unstubAllGlobals());

  it("blocks a real fetch to a public host", async () => {
    await expect(fetch("https://example.com/")).rejects.toThrow(/networkGuard/);
    expect(takeViolations()).toEqual(["fetch example.com"]);
  });

  it("blocks a socket to a public or private address, with every connect call shape", () => {
    expect(() => net.connect({ host: "93.184.216.34", port: 443 })).toThrow(/networkGuard/);
    expect(() => net.connect(443, "10.0.0.1")).toThrow(/networkGuard/);
    expect(() => new net.Socket().connect({ host: "shop.example.com", port: 443 })).toThrow(/networkGuard/);
    expect(takeViolations()).toEqual(["socket 93.184.216.34", "socket 10.0.0.1", "socket shop.example.com"]);
  });

  it("lets loopback through: a real fetch to a local server", async () => {
    const server = http.createServer((_req, res) => res.end("ok"));
    await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
    const { port } = server.address() as net.AddressInfo;
    const res = await fetch(`http://127.0.0.1:${port}/`);
    expect(await res.text()).toBe("ok");
    server.closeAllConnections();
    await new Promise((resolve) => server.close(resolve));
    expect(takeViolations()).toEqual([]);
  });

  it("leaves a stubbed fetch alone", async () => {
    vi.stubGlobal("fetch", async () => new Response("stub"));
    expect(await (await fetch("https://example.com/")).text()).toBe("stub");
    expect(takeViolations()).toEqual([]);
  });

  it("knows loopback names", () => {
    expect(["localhost", "127.0.0.1", "127.1.2.3", "::1", "[::1]", "a.localhost"].every(isLoopbackHost)).toBe(true);
    expect(["example.com", "10.0.0.1", "0.0.0.0", "128.0.0.1"].some(isLoopbackHost)).toBe(false);
  });
});
