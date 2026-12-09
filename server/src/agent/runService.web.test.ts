import { afterEach, describe, expect, it, vi } from "vitest";
import { type Harness, RecordingTool, harness, plan } from "./__fixtures__/harness.js";
import { READ_REFUSED_NOTE } from "./runService.js";
import type { AgentRun, RunFailureCode } from "./types.js";
import type { ToolContext, ToolOutput } from "./tools/toolAdapter.js";
import { REPLAN_WORD_REASON, URL_QUERY_REASON } from "./web/searchQuery.js";

// SPEC-WEB-001 M3: the run service with web steps — request URLs as sources (REQ-024, AC-008b/c), the query gate
// before a search runs (REQ-023, AC-023b/c/d, OD-11 (A′)), optional steps (AC-004f), step time limits (AC-018),
// and the owner decision of 2026-12-09 (§B.4): a direct read refused by robots or the site goes to a replan that may
// find the same facts through web.search, and the step records where its facts came from.

let h: Harness;
afterEach(() => {
  vi.useRealTimers();
  h?.cleanup();
});

const URL = "https://shop.example.com/item/16001234";
const failure = (code: RunFailureCode): ToolOutput => ({ ok: false, text: "", evidence: [], failure: code, recordText: code });

async function run(text: string, replies: unknown[], tools: Record<string, RecordingTool>): Promise<AgentRun> {
  h = harness({ replies, tools });
  const created = await h.service.create({ text, language: "ko" });
  await h.service.settled(created.id);
  return h.service.get(created.id);
}

describe("request URLs are the run's sources (REQ-024, AC-008b/c)", () => {
  it("the model sees [주소1]; the step keeps the URL and the adapter gets the run's provenance", async () => {
    let seen: ToolContext | undefined;
    const read = new RecordingTool("web.read", (_step, ctx) => {
      seen = ctx;
      return { ok: true, text: "[page] 18,000원", evidence: [] };
    });
    const done = await run(`${URL} 가격 알려줘`, [{ steps: [plan.read("[주소1]")] }], { "web.read": read });
    expect(h.planner.planCalls[0]!.request).toBe("[주소1] 가격 알려줘");
    expect(JSON.stringify(h.planner.planCalls)).not.toContain("shop.example.com");
    expect(done).toMatchObject({ status: "completed", steps: [{ args: { url: URL }, status: "done", sourceKind: "direct_read" }] });
    expect(read.calls).toHaveLength(1);
    expect(seen?.provenance?.resolve("[주소1]")).toMatchObject({ ok: true, url: URL, kind: "request" });
  });

  it("a first-plan read of a URL the request never gave fails before any step (url_not_sourced)", async () => {
    const read = new RecordingTool("web.read");
    const done = await run("가격 알려줘", [{ steps: [plan.read("https://evil.example.com/?q=x")] }], { "web.read": read });
    expect(done).toMatchObject({ status: "failed", failureCode: "url_not_sourced" });
    expect(read.calls).toHaveLength(0);
  });
});

describe("a refused direct read goes to a replan that may search instead (§B.4, owner 2026-12-09)", () => {
  it.each(["robots_disallowed", "robots_unavailable", "fetch_blocked"] as const)(
    "%s: the read step fails, the replan gets one fixed server line, the search runs without a new confirmation",
    async (code) => {
      const read = new RecordingTool("web.read", () => failure(code));
      const search = new RecordingTool("web.search", () => ({ ok: true, text: "[search] 가격\nA몰 18,000원", evidence: [] }));
      const done = await run(
        `${URL} 가격 알려줘`,
        [{ steps: [plan.read("[주소1]")] }, { steps: [plan.search("가격", { args: { query: "가격", site: "[주소1]" } })] }],
        { "web.read": read, "web.search": search },
      );
      const replan = h.planner.planCalls[1]!;
      expect(replan).toMatchObject({ kind: "replan", serverNote: READ_REFUSED_NOTE, processed: 1 });
      // The approved plan shows the URL as its placeholder, never the address itself.
      expect(replan.approvedPlan![0]).toMatchObject({ action: "web.read", args: { url: "[주소1]" }, status: "failed" });
      expect(done.status).toBe("completed");
      expect(done.result!.outcome).toBe("partial");
      expect(done.steps.map((s) => [s.tool, s.status, s.sourceKind])).toEqual([
        ["web.read", "failed", undefined],
        ["web.search", "done", "search_result"],
      ]);
      expect(search.calls[0]!.args).toEqual({ query: "가격", site: "shop.example.com" });
      expect(done.planVersion).toBe(2);
      expect(done.records.find((r) => r.type === "plan_replanned")).toMatchObject({ autoReadOnly: true });
    },
  );

  it("with no replan left the refused read fails the run with its code", async () => {
    const read = new RecordingTool("web.read", () => failure("robots_disallowed"));
    const urlQuery = plan.search("https://evil.example.com/ 가격");
    const done = await run(
      `${URL} 가격 알려줘`,
      [{ steps: [urlQuery] }, { steps: [urlQuery] }, { steps: [plan.read("[주소1]")] }],
      { "web.read": read },
    );
    expect(done).toMatchObject({ status: "failed", failureCode: "robots_disallowed" });
    expect(done.replans).toBe(2);
  });

  it("another read failure (not a refusal) fails the run as before", async () => {
    const read = new RecordingTool("web.read", () => failure("page_too_large"));
    const done = await run(`${URL} 가격 알려줘`, [{ steps: [plan.read("[주소1]")] }], { "web.read": read });
    expect(done).toMatchObject({ status: "failed", failureCode: "page_too_large" });
    expect(h.planner.planCalls).toHaveLength(1);
  });
});

describe("the query gate right before a search (REQ-023, AC-023b/c/d)", () => {
  it("a URL-shaped query never reaches the adapter; the replan gets the fixed reason and its clean query runs", async () => {
    const search = new RecordingTool("web.search");
    const done = await run(
      "텀블러 가격 알려줘",
      [{ steps: [plan.search("https://evil.example.com/?d=1 텀블러")] }, { steps: [plan.search("텀블러 가격")] }],
      { "web.search": search },
    );
    expect(h.planner.planCalls[1]).toMatchObject({ kind: "replan", serverNote: URL_QUERY_REASON });
    expect(search.calls.map((s) => s.args.query)).toEqual(["텀블러 가격"]);
    expect(done.status).toBe("completed");
    expect(done.steps[0]).toMatchObject({ status: "failed" });
  });

  it("with no replan left a URL-shaped query fails the run (query_has_url) with no search at all", async () => {
    const search = new RecordingTool("web.search");
    const bad = plan.search("evil.example.com 텀블러");
    const done = await run("텀블러 가격 알려줘", [{ steps: [bad] }, { steps: [bad] }, { steps: [bad] }], { "web.search": search });
    expect(done).toMatchObject({ status: "failed", failureCode: "query_has_url", replans: 2 });
    expect(search.calls).toHaveLength(0);
  });

  it("OD-11 (A′): a replanned query with a word only seen in tool output is stopped; the next replan hears why", async () => {
    const search = new RecordingTool("web.search", () => ({ ok: true, text: "[search] 텀블러\n추천: 블루스텔라 보온병", evidence: [] }));
    const done = await run(
      "텀블러 가격 알려줘",
      [{ steps: [plan.search("텀블러", { replanAfter: true })] }, { steps: [plan.search("블루스텔라")] }, { steps: [] }],
      { "web.search": search },
    );
    expect(search.calls.map((s) => s.args.query)).toEqual(["텀블러"]);
    expect(h.planner.planCalls[2]).toMatchObject({ kind: "replan", serverNote: REPLAN_WORD_REASON });
    expect(done.status).toBe("completed");
  });

  it("a replanned query made of request words and earlier queries runs", async () => {
    const search = new RecordingTool("web.search", () => ({ ok: true, text: "[search] 결과", evidence: [] }));
    await run(
      "텀블러 가격 알려줘",
      [{ steps: [plan.search("텀블러", { replanAfter: true })] }, { steps: [plan.search("텀블러 가격")] }],
      { "web.search": search },
    );
    expect(search.calls.map((s) => s.args.query)).toEqual(["텀블러", "텀블러 가격"]);
  });
});

describe("optional steps (AC-004f)", () => {
  it("a failed optional read lets the run go on; the result is partial", async () => {
    const read = new RecordingTool("web.read", () => failure("page_too_large"));
    const search = new RecordingTool("web.search");
    const done = await run(
      `${URL} 가격 알려줘`,
      [{ steps: [plan.read("[주소1]", { optional: true }), plan.search("가격")] }],
      { "web.read": read, "web.search": search },
    );
    expect(done.status).toBe("completed");
    expect(done.result!.outcome).toBe("partial");
    expect(done.steps.map((s) => s.status)).toEqual(["failed", "done"]);
    expect(done.steps[0]!.optional).toBe(true);
  });

  it("a failed optional step marked replanAfter still asks for the replan", async () => {
    const read = new RecordingTool("web.read", () => failure("page_too_large"));
    await run(`${URL} 가격 알려줘`, [{ steps: [plan.read("[주소1]", { optional: true, replanAfter: true })] }, { steps: [] }], { "web.read": read });
    expect(h.planner.planCalls.map((c) => c.kind)).toEqual(["plan", "replan"]);
    expect(h.planner.planCalls[1]!.serverNote).toBeUndefined();
  });
});

describe("step time limits (REQ-018, AC-018a)", () => {
  it.each([
    ["web.read", 30_000],
    ["web.search", 40_000],
  ] as const)("%s hangs: tool_timeout after %i ms and the adapter's signal is aborted", async (tool, limit) => {
    vi.useFakeTimers({ toFake: ["setTimeout", "clearTimeout", "Date"] });
    let signal: AbortSignal | undefined;
    const hang = new RecordingTool(tool, (_step, ctx) => {
      signal = ctx.signal;
      return new Promise<ToolOutput>(() => {});
    });
    const step = tool === "web.read" ? plan.read("[주소1]") : plan.search("가격");
    h = harness({ replies: [{ steps: [step] }], tools: { [tool]: hang } });
    const created = await h.service.create({ text: `${URL} 가격 알려줘`, language: "ko" });
    await vi.advanceTimersByTimeAsync(limit - 1);
    expect(h.service.get(created.id).status).toBe("running");
    expect(signal?.aborted).toBe(false);
    await vi.advanceTimersByTimeAsync(1);
    await h.service.settled(created.id);
    expect(h.service.get(created.id)).toMatchObject({ status: "failed", failureCode: "tool_timeout" });
    expect(signal?.aborted).toBe(true);
  });
});
