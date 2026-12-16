import { describe, expect, it } from "vitest";
import type { SearchModel, SearchResult } from "../../brain/models/search.js";
import { DEFAULT_USER_LIMITS, MemoryUserQuota } from "../../domain/userQuota.js";
import { quietLog } from "../__fixtures__/harness.js";
import type { RunStep } from "../types.js";
import { extractPage } from "../web/extract.js";
import type { PageReader } from "../web/hostGate.js";
import type { ToolContext } from "./toolAdapter.js";
import { WebReadTool } from "./webReadTool.js";
import { WebSearchTool } from "./webSearchTool.js";

// SPEC-AUTH-001 REQ-012 (AC-012 d, e, g): web work inside a run counts on the run's user.

const quotaOf = (web: number) => new MemoryUserQuota({ ...DEFAULT_USER_LIMITS, perDay: { ...DEFAULT_USER_LIMITS.perDay, web } });
const step = (tool: "web.read" | "web.search", args: RunStep["args"]): RunStep => ({
  id: "s1", index: 0, tool, args, purpose: "p", proposedRisk: "R0", risk: "R0", riskReasons: [], category: "general", status: "running", evidence: [],
});
const ctx = (userId: string): ToolContext => ({
  userId,
  runId: "r1",
  language: "ko",
  requesterName: "김민수",
  signal: new AbortController().signal,
  evidence: {
    placeholder: async () => ({ id: "p", kind: "screenshot", mime: "image/png", bytes: 1, sha256: "x", at: "t" }),
    text: async () => ({ id: "e", kind: "text", mime: "text/plain", bytes: 1, sha256: "x", at: "t" }),
  },
});

const URL_A = "https://shop.example.com/a";
function reader() {
  const seen = { reads: 0 };
  const page: PageReader = {
    read: async (url) => {
      seen.reads++;
      return {
        ok: true, url, finalUrl: url, status: 200, fetchedAt: "2026-12-02T01:00:00.000Z",
        page: extractPage("글", new URL(url), "text/plain"), truncated: false, received: 3, cached: seen.reads > 1,
      };
    },
  };
  return { page, seen };
}

describe("web.read", () => {
  it("counts a page from the cache too, and reads nothing past the user's limit", async () => {
    const { page, seen } = reader();
    const tool = new WebReadTool({ reader: page, log: quietLog as never, quota: quotaOf(2) });
    const read = (user: string) => tool.run(step("web.read", { url: URL_A }), ctx(user));
    expect((await read("A")).ok).toBe(true);
    expect((await read("A")).ok).toBe(true);
    expect(await read("A")).toMatchObject({ ok: false, failure: "web_daily_limit" });
    expect(seen.reads).toBe(2);
    expect((await read("B")).ok).toBe(true);
  });

  it("gives the count back when the server's own limit stopped the read", async () => {
    let busy = true;
    const { page } = reader();
    const tool = new WebReadTool({
      reader: { read: async (url, signal) => (busy ? { ok: false, code: "web_daily_limit", host: "shop.example.com" } : page.read(url, signal)) },
      log: quietLog as never,
      quota: quotaOf(1),
    });
    expect(await tool.run(step("web.read", { url: URL_A }), ctx("A"))).toMatchObject({ failure: "web_daily_limit" });
    busy = false;
    expect((await tool.run(step("web.read", { url: URL_A }), ctx("A"))).ok).toBe(true);
  });
});

describe("web.search", () => {
  function search(answer: SearchResult, web: number) {
    const seen = { searches: 0 };
    const model: SearchModel = {
      provider: "openai",
      model: "fake",
      search: async () => {
        seen.searches++;
        return answer;
      },
    };
    const tool = new WebSearchTool({ models: [model], log: quietLog as never, quota: quotaOf(web) });
    return { seen, run: (user: string) => tool.run(step("web.search", { query: "텀블러 가격" }), ctx(user)) };
  }
  const found: SearchResult = { ok: true, text: "답", citations: [], searchCount: 1 };

  it("needs room for three searches, counts the ones made, and calls no model past the limit", async () => {
    const s = search(found, 4);
    expect((await s.run("A")).ok).toBe(true);
    expect((await s.run("A")).ok).toBe(true);
    expect(await s.run("A")).toMatchObject({ ok: false, failure: "web_daily_limit" });
    expect(s.seen.searches).toBe(2);
    expect((await s.run("B")).ok).toBe(true);
  });

  it("two at once cannot share the last room", async () => {
    const s = search(found, 3);
    const answers = await Promise.all([s.run("A"), s.run("A")]);
    expect(answers.map((a) => a.failure)).toEqual([undefined, "web_daily_limit"]);
    expect(s.seen.searches).toBe(1);
  });

  it("a search no model answered costs nothing", async () => {
    const s = search({ ok: false, reason: "timeout" }, 3);
    for (let i = 0; i < 3; i++) expect(await s.run("A")).toMatchObject({ failure: "search_unavailable" });
  });
});
