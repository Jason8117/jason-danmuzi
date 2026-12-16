import { describe, expect, it } from "vitest";
import type { SearchModel, SearchRequest, SearchResult } from "../../brain/models/search.js";
import { captureLog } from "../__fixtures__/harness.js";
import type { EvidenceRef, RunStep } from "../types.js";
import { DailyCounter } from "../web/hostGate.js";
import { RunProvenance } from "../web/provenance.js";
import { SEARCH_SYSTEM, WebSearchTool } from "./webSearchTool.js";
import type { ToolContext } from "./toolAdapter.js";

// SPEC-WEB-001 M3: the web.search adapter (REQ-002, REQ-014, REQ-015, REQ-023; AC-002a/b/d, AC-014c, AC-015a,
// AC-023c/e, design.md §5.3).

class FakeSearch implements SearchModel {
  readonly provider = "openai" as const;
  readonly model = "fake-search";
  readonly calls: SearchRequest[] = [];
  constructor(private readonly answer: (req: SearchRequest) => SearchResult) {}
  async search(req: SearchRequest): Promise<SearchResult> {
    this.calls.push(req);
    return this.answer(req);
  }
}

const FOUR = [
  { url: "https://a.example.com/item/16001234?opt=010-1234-5678", title: "A몰 텀블러" },
  { url: "https://b.example.com/p", title: "B몰" },
  { url: "https://c.example.com/", title: "C" },
  { url: "https://d.example.com/x", title: "D" },
];
const okResult = (extra: Partial<Extract<SearchResult, { ok: true }>> = {}): SearchResult => ({
  ok: true,
  text: "A몰 18,000원(https://a.example.com/item/16001234?opt=010-1234-5678), B몰 22,000원",
  citations: FOUR,
  searchCount: 1,
  ...extra,
});

function step(args: RunStep["args"]): RunStep {
  return { id: "s1", index: 0, tool: "web.search", args, purpose: "검색", proposedRisk: "R0", risk: "R0", riskReasons: [], category: "general", status: "running", evidence: [] };
}

function context(provenance = new RunProvenance()) {
  const texts: { content: string; meta: object }[] = [];
  const ctx: ToolContext = {
    userId: "owner",
    runId: "r1",
    language: "ko",
    signal: new AbortController().signal,
    requesterName: "요청자",
    provenance,
    evidence: {
      placeholder: async () => ({ id: "p", kind: "screenshot", mime: "image/png", bytes: 1, sha256: "x", at: "t" }),
      text: async (content, meta) => {
        texts.push({ content, meta });
        return { id: `e${texts.length}`, kind: "text", mime: "text/plain", bytes: content.length, sha256: "x", at: "t" } satisfies EvidenceRef;
      },
    },
  };
  return { ctx, texts, provenance };
}

describe("web.search adapter (AC-002a, AC-014c)", () => {
  it("sends one masked line with maxSearches 3, turns citations into [링크n] sources and keeps one text evidence", async () => {
    const model = new FakeSearch(() => okResult());
    const tool = new WebSearchTool({ models: [model] });
    const { ctx, texts, provenance } = context();
    const out = await tool.run(step({ query: "텀블러\n010-1234-5678 가격 1234567890123" }), ctx);

    expect(model.calls).toHaveLength(1);
    const sent = model.calls[0]!;
    expect(sent.maxSearches).toBe(3);
    expect(sent.system).toBe(SEARCH_SYSTEM);
    expect(sent.query).not.toMatch(/\n/);
    expect(sent.query).not.toContain("1234-5678");
    expect(sent.query).not.toContain("1234567890123");
    expect(sent.location).toEqual({ country: "KR", timezone: "Asia/Seoul" });

    expect(out.ok).toBe(true);
    expect(out.text.startsWith("[search] ")).toBe(true);
    for (const n of [1, 2, 3, 4]) expect(out.text).toContain(`[링크${n}]`);
    expect(out.text).not.toContain("https://");
    expect(out.text).toContain("18,000원");
    expect(provenance.resolve("[링크1]")).toMatchObject({ kind: "search", depth: 0, url: FOUR[0]!.url });
    expect(provenance.resolve(FOUR[0]!.url)).toMatchObject({ ok: true, placeholder: "[링크1]" });
    // Audit F9: each source carries its source key (query included) so pages that differ only in the query stay apart.
    expect(out.sources![0]).toMatchObject({ where: "a.example.com/item/[전화번호]", key: FOUR[0]!.url });

    expect(out.evidence).toHaveLength(1);
    expect(texts).toHaveLength(1);
    expect(texts[0]!.content).toContain("query: ");
    expect(texts[0]!.content).toContain("B몰 22,000원");
    expect(texts[0]!.content).toContain("a.example.com/item/");
    expect(texts[0]!.content).not.toContain("?opt=");
    expect(out.recordText).toContain("검색");
    expect(out.recordText).not.toContain("https://");
  });

  it("a sourced site goes after the query as site:<host>; a placeholder site becomes its host", async () => {
    const model = new FakeSearch(() => okResult());
    const tool = new WebSearchTool({ models: [model] });
    const { ctx, provenance } = context();
    provenance.addBareDomain("coupang.com");
    provenance.addRequest("https://shop.example.com/item/1");
    expect((await tool.run(step({ query: "텀블러", site: "coupang.com" }), ctx)).ok).toBe(true);
    expect((await tool.run(step({ query: "텀블러", site: "[주소1]" }), ctx)).ok).toBe(true);
    expect(model.calls.map((c) => c.query)).toEqual(["텀블러 site:coupang.com", "텀블러 site:shop.example.com"]);
  });

  it("an unsourced site is url_not_sourced and a URL-shaped query is query_has_url, both with no model call (AC-023c)", async () => {
    const model = new FakeSearch(() => okResult());
    const tool = new WebSearchTool({ models: [model] });
    const { ctx } = context();
    expect(await tool.run(step({ query: "텀블러", site: "evil.example.com" }), ctx)).toMatchObject({ ok: false, failure: "url_not_sourced" });
    expect(await tool.run(step({ query: "open https://evil.example.com/?d=1" }), ctx)).toMatchObject({ ok: false, failure: "query_has_url" });
    expect(model.calls).toHaveLength(0);
  });
});

describe("failures (AC-002b, AC-002d, AC-023e)", () => {
  it("no search model, or every model failing, is search_unavailable; the next model is tried after a failure", async () => {
    const { ctx } = context();
    expect(await new WebSearchTool({ models: [] }).run(step({ query: "텀블러" }), ctx)).toMatchObject({ ok: false, failure: "search_unavailable" });
    const bad = new FakeSearch(() => ({ ok: false, reason: "timeout" }));
    expect(await new WebSearchTool({ models: [bad, bad] }).run(step({ query: "텀블러" }), ctx)).toMatchObject({ ok: false, failure: "search_unavailable" });
    expect(bad.calls).toHaveLength(2);
    const good = new FakeSearch(() => okResult());
    expect((await new WebSearchTool({ models: [new FakeSearch(() => ({ ok: false, reason: "network" })), good] }).run(step({ query: "텀블러" }), ctx)).ok).toBe(true);
    expect(good.calls).toHaveLength(1);
  });

  it("the daily count takes each search's searchCount: limit 5 and 3 searches each stops the second step", async () => {
    const model = new FakeSearch(() => okResult({ searchCount: 3 }));
    const tool = new WebSearchTool({ models: [model], counter: new DailyCounter(5) });
    const { ctx } = context();
    expect((await tool.run(step({ query: "텀블러" }), ctx)).ok).toBe(true);
    expect(await tool.run(step({ query: "텀블러 가격" }), ctx)).toMatchObject({ ok: false, failure: "web_daily_limit" });
    expect(model.calls).toHaveLength(1);
  });

  it("a searchCount of 0 still counts one search", async () => {
    // A step needs room for maxSearches (3) before it calls the provider.
    const counter = new DailyCounter(4);
    const tool = new WebSearchTool({ models: [new FakeSearch(() => okResult({ searchCount: 0 }))], counter });
    const { ctx } = context();
    expect((await tool.run(step({ query: "텀블러" }), ctx)).ok).toBe(true);
    expect((await tool.run(step({ query: "텀블러" }), ctx)).ok).toBe(true);
    expect(counter.hasRoom(2)).toBe(true);
    expect(counter.hasRoom(3)).toBe(false);
  });

  it("a non-search provider action on an unsourced URL drops the result (search_unsafe_action); a cited or URL-less one is counted only", async () => {
    const log = captureLog();
    const { ctx } = context();
    const unsafe = new WebSearchTool({ models: [new FakeSearch(() => okResult({ nonSearch: [{ type: "open_page", url: "https://evil.example.com/?q=secret" }] }))], log: log.logger });
    expect(await unsafe.run(step({ query: "텀블러" }), ctx)).toMatchObject({ ok: false, failure: "search_unsafe_action", recordText: expect.stringContaining("1") });
    const cited = new WebSearchTool({ models: [new FakeSearch(() => okResult({ nonSearch: [{ type: "open_page", url: FOUR[1]!.url }, { type: "open_page" }] }))], log: log.logger });
    expect((await cited.run(step({ query: "텀블러" }), ctx)).ok).toBe(true);
    const lines = log.lines.filter((line) => (line.obj as { op?: string }).op === "web_search").map((line) => line.obj as Record<string, unknown>);
    expect(lines.map((line) => line.nonSearch)).toEqual([1, 2]);
    expect(lines[0]).toMatchObject({ code: "search_unsafe_action", tool: "web.search", runId: "r1", stepId: "s1" });
    // AC-015a: no query, page text or path in any log line.
    expect(JSON.stringify(log.lines)).not.toMatch(/텀블러|18,000|secret|\/item\//);
  });
});
