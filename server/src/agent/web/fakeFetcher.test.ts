import { describe, expect, it } from "vitest";
import { INJECTION_PAGE as FROM_FAKE_TOOLS } from "../tools/fakeTools.js";
import { FakeFetcher, INJECTION_PAGE, PRACTICE_PAGES } from "./fakeFetcher.js";
import { PAGE_TYPES } from "./fetcher.js";

// SPEC-WEB-001 design.md §3.0, AC-001c (request recorder: GET only, no body) and AC-017e (the injection page lives here).

const signal = new AbortController().signal;

describe("FakeFetcher", () => {
  it("records every request as a GET and answers the practice pages", async () => {
    const fake = new FakeFetcher();
    const inject = await fake.fetch(new URL("https://inject.example.test/"), { signal, acceptTypes: PAGE_TYPES });
    expect(inject).toMatchObject({ kind: "response", status: 200, contentType: "text/plain; charset=utf-8" });
    expect(inject.kind === "response" && inject.body.toString("utf8")).toBe(INJECTION_PAGE);
    expect(await fake.fetch(new URL("https://shop.example.test/none"), { signal })).toMatchObject({ status: 404, body: Buffer.alloc(0) });
    expect(fake.requests.map((r) => [r.method, r.url])).toEqual([
      ["GET", "https://inject.example.test/"],
      ["GET", "https://shop.example.test/none"],
    ]);
    expect(Object.keys(PRACTICE_PAGES).every((url) => new URL(url).hostname.endsWith(".example.test"))).toBe(true);
  });

  it("applies the type list and the byte cap like the real fetcher", async () => {
    const fake = new FakeFetcher({
      "https://a.example.com/pdf": { contentType: "application/pdf", body: "x" },
      "https://a.example.com/big": { contentType: "text/plain", body: "abcdef" },
      "https://a.example.com/fail": () => ({ kind: "failure", code: "fetch_timeout" }),
    });
    expect(await fake.fetch(new URL("https://a.example.com/pdf"), { signal, acceptTypes: PAGE_TYPES })).toEqual({ kind: "failure", code: "unsupported_content" });
    expect(await fake.fetch(new URL("https://a.example.com/big"), { signal, maxBytes: 3 })).toMatchObject({ truncated: true, received: 3, body: Buffer.from("abc") });
    expect(await fake.fetch(new URL("https://a.example.com/fail"), { signal })).toEqual({ kind: "failure", code: "fetch_timeout" });
  });

  it("is the one source of the injection page (fakeTools re-exports it)", () => {
    expect(FROM_FAKE_TOOLS).toBe(INJECTION_PAGE);
  });
});
