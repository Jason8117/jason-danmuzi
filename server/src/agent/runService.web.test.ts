import { afterEach, describe, expect, it, vi } from "vitest";
import { type Harness, RecordingTool, harness, plan } from "./__fixtures__/harness.js";
import { READ_REFUSED_NOTE, SEARCH_INSTEAD_NOTE } from "./runService.js";
import { publicRun } from "./runView.js";
import type { AgentRun, RunFailureCode } from "./types.js";
import type { ToolContext, ToolOutput } from "./tools/toolAdapter.js";
import { REPLAN_WORD_REASON, URL_QUERY_REASON } from "./web/searchQuery.js";
import { sourceKey } from "./web/url.js";
import { recordUrl } from "./web/urlMask.js";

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
  const created = await h.service.create("owner", { text, language: "ko" });
  await h.service.settled(created.id);
  return h.service.get("owner", created.id);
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
    const created = await h.service.create("owner", { text: `${URL} 가격 알려줘`, language: "ko" });
    await vi.advanceTimersByTimeAsync(limit - 1);
    expect(h.service.get("owner", created.id).status).toBe("running");
    expect(signal?.aborted).toBe(false);
    await vi.advanceTimersByTimeAsync(1);
    await h.service.settled(created.id);
    expect(h.service.get("owner", created.id)).toMatchObject({ status: "failed", failureCode: "tool_timeout" });
    expect(signal?.aborted).toBe(true);
  });
});

describe("the result: comparison grounding, sources, disclosure and loginLikely (REQ-013, REQ-025, design.md §2.3)", () => {
  const searchOut = (text: string): ToolOutput => ({
    ok: true,
    text,
    evidence: [],
    sources: [{ where: "a.example.com/item", title: "A몰" }, { where: "b.example.com/p" }],
  });

  it("checks each number cell against its source step only, marks search rows and adds the server's best line", async () => {
    const search = new RecordingTool("web.search", () => searchOut("[search] 텀블러\nA몰 18,000원 B몰 22,000원"));
    const read = new RecordingTool("web.read", () => ({ ok: true, text: "[page] C몰 25,000원 010-1234-5678", evidence: [], sources: [{ where: "shop.example.com/item/16001234", title: "C몰" }] }));
    h = harness({ replies: [{ steps: [plan.search("텀블러"), plan.read("[주소1]")] }], tools: { "web.search": search, "web.read": read } });
    h.planner.result = {
      outcome: "success",
      summary: "세 곳 가격을 찾았어요",
      claimedActions: ["web.search", "web.read"],
      followUps: [],
      comparison: {
        title: "텀블러 가격",
        columns: ["가격", "문의"],
        rows: [
          { label: "A몰", cells: ["18,000원", ""], sourceStep: 0 },
          { label: "B몰", cells: ["21,000원", ""], sourceStep: 0 },
          { label: "C몰", cells: ["25,000원", "010-1234-5678"], sourceStep: 1, url: "[주소1]" },
        ],
      },
      loginLikely: [1, 0, 7],
    };
    const created = await h.service.create("owner", { text: `${URL} 이랑 다른 곳 텀블러 가격 비교해 줘`, language: "ko" });
    await h.service.settled(created.id);
    const done = h.service.get("owner", created.id);
    const table = done.result!.comparison!;
    expect(table.rows[0]!.cells[0]).toEqual({ text: "18,000원", check: "verified", won: 18000, basis: "search_result" });
    // 21,000 is in no source text: unverified, still marked as a search-result row.
    expect(table.rows[1]!.cells[0]).toEqual({ text: "21,000원", check: "unverified", basis: "search_result" });
    expect(table.rows[2]!.cells[0]).toEqual({ text: "25,000원", check: "verified", won: 25000 });
    // A phone number a model copied into a cell is masked for showing; the row URL becomes host and path.
    expect(table.rows[2]!.cells[1]!.text).not.toContain("1234-5678");
    // Record URLs pass the record masking (REQ-024), as the tools' own source lines do.
    expect(table.rows[2]!.url).toBe(recordUrl(URL));
    expect(table.bestLine).toMatchObject({ column: 0, row: 0 });
    expect(done.result!.sources).toEqual([
      { where: "a.example.com/item", title: "A몰", kind: "search_result" },
      { where: "b.example.com/p", kind: "search_result" },
      { where: "shop.example.com/item/16001234", title: "C몰", kind: "direct_read" },
    ]);
    expect(done.result!.sourceKinds).toEqual(["search_result", "direct_read"]);
    // loginLikely is kept only on a done web.read step.
    expect(done.steps.map((s) => s.loginLikely)).toEqual([undefined, true]);
    // No refused read: no disclosure line.
    expect(done.result!.summary).toBe("세 곳 가격을 찾았어요");
    // publicRun carries the table, sources and source kinds as they are; internal fields stay out.
    const shown = publicRun(done);
    expect(shown.result).toEqual(done.result);
    expect(shown).not.toHaveProperty("approvedFingerprints");
    // The result model saw the masked tool text, not only the record line.
    expect(h.planner.resultCalls[0]!.steps[0]!.output).toContain("18,000원");
  });

  it("§B.4: a refused read replaced by a search ends the summary with the server's disclosure line (AC-025d)", async () => {
    const read = new RecordingTool("web.read", () => failure("robots_disallowed"));
    const search = new RecordingTool("web.search", () => searchOut("[search] 가격\nA몰 18,000원"));
    h = harness({
      replies: [{ steps: [plan.read("[주소1]")] }, { steps: [plan.search("가격", { args: { query: "가격", site: "[주소1]" } })] }],
      tools: { "web.read": read, "web.search": search },
    });
    h.planner.result = { outcome: "success", summary: "18,000원이에요", claimedActions: ["web.search"], followUps: [] };
    const created = await h.service.create("owner", { text: `${URL} 가격 알려줘`, language: "ko" });
    await h.service.settled(created.id);
    const done = h.service.get("owner", created.id);
    expect(done.result!.summary).toBe(`18,000원이에요 ${SEARCH_INSTEAD_NOTE.ko}`);
    expect(done.result!.sourceKinds).toEqual(["search_result"]);
    expect(done.result!.comparison).toBeUndefined();
  });

  it("a refused read with no search after it gets no disclosure line; more than 10 sources are cut to 10", async () => {
    const many: ToolOutput = { ok: true, text: "[search] x", evidence: [], sources: Array.from({ length: 12 }, (_, i) => ({ where: `s${i}.example.com/` })) };
    const search = new RecordingTool("web.search", () => many);
    h = harness({ replies: [{ steps: [plan.search("가격")] }], tools: { "web.search": search } });
    const created = await h.service.create("owner", { text: "가격 알려줘", language: "en" });
    await h.service.settled(created.id);
    const done = h.service.get("owner", created.id);
    expect(done.result!.sources).toHaveLength(10);
    expect(done.result!.summary).not.toContain(SEARCH_INSTEAD_NOTE.en);
  });
});

describe("placeholders never reach the screen (screen check 1, finding 2; REQ-024)", () => {
  it("the public run shows the user's URL (host and path) for [주소n] and the source for [링크n]; models still get placeholders", async () => {
    const read = new RecordingTool("web.read", () => ({ ok: true, text: "[page] 무선 이어폰 A 59,000원", evidence: [] }));
    const search = new RecordingTool("web.search", (_step, ctx) => {
      const [link] = ctx.provenance!.addSearchSources(["https://mall.example.com/sale"]);
      return { ok: true, text: `[search] 이어폰\n${link} 57,000원`, evidence: [] };
    });
    h = harness({ replies: [{ steps: [plan.read("[주소1]", { purpose: "[주소1] 가격 읽기" }), plan.search("이어폰")] }], tools: { "web.read": read, "web.search": search } });
    h.planner.result = {
      outcome: "success",
      summary: "[주소1]은 59,000원, [링크1]은 57,000원이에요. [링크9]는 없어요",
      followUps: ["[주소1] 다시 보기"],
      comparison: {
        title: "[주소1] 비교",
        columns: ["가격", "주소"],
        rows: [
          { label: "[주소1]", cells: ["59,000원", "주소: [주소1]"], sourceStep: 0 },
          { label: "[링크1]", cells: ["57,000원", "[링크1]"], sourceStep: 1 },
        ],
      },
    };
    const created = await h.service.create("owner", { text: `${URL} 랑 mall.example.com 에서 이어폰 가격 비교해 줘`, language: "ko" });
    await h.service.settled(created.id);
    const internal = h.service.get("owner", created.id);
    expect(h.planner.planCalls[0]!.request).toContain("[주소1]");
    const shown = publicRun(internal);
    const text = JSON.stringify(shown);
    expect(text).not.toMatch(/\[(주소|링크)\d+\]/);
    expect(shown.request).toBe(`${recordUrl(URL)} 랑 mall.example.com 에서 이어폰 가격 비교해 줘`);
    expect(shown.steps[0]!.purpose).toBe(`${recordUrl(URL)} 가격 읽기`);
    expect(shown.result!.summary).toContain(`${recordUrl(URL)}은 59,000원, mall.example.com/sale은 57,000원`);
    expect(shown.result!.followUps).toEqual([`${recordUrl(URL)} 다시 보기`]);
    expect(shown.result!.comparison!.rows[0]!.label).toBe(recordUrl(URL));
    expect(shown.result!.comparison!.rows[0]!.cells[1]!.text).toBe(`주소: ${recordUrl(URL)}`);
    expect(shown.result!.comparison!.rows[1]!.cells[1]!.text).toBe("mall.example.com/sale");
    expect(Object.keys(shown)).not.toContain("sourceNames");
  });
});

describe("the cheapest line names the store (screen check 1, finding 5)", () => {
  it("two reads of named sites with the same product label: the line names the cheaper site's host", async () => {
    const read = new RecordingTool("web.read", (step) => ({ ok: true, text: `[page] 무선 이어폰 A ${String(step.args.url).includes("mall") ? "57,000원" : "59,000원"}`, evidence: [] }));
    h = harness({
      replies: [{ steps: [plan.read("https://shop.example.com/", { optional: true }), plan.read("https://mall.example.com/", { optional: true })] }],
      tools: { "web.read": read },
    });
    h.planner.result = {
      outcome: "success",
      summary: "비교했어요",
      followUps: [],
      comparison: { title: "무선 이어폰 A", columns: ["가격"], rows: [{ label: "무선 이어폰 A", cells: ["59,000원"], sourceStep: 0 }, { label: "무선 이어폰 A", cells: ["57,000원"], sourceStep: 1 }] },
    };
    const created = await h.service.create("owner", { text: "shop.example.com랑 mall.example.com에서 무선 이어폰 가격 비교해 줘", language: "ko" });
    await h.service.settled(created.id);
    expect(h.service.get("owner", created.id).result!.comparison!.bestLine!.text).toBe("가장 싼 곳은 mall.example.com의 무선 이어폰 A(57,000원)예요");
  });
});

describe("a source read directly is shown as read, not as a search result (screen check 2, finding A; REQ-025)", () => {
  const A = "https://shop.example.com/";
  const B = "https://mall.example.com/sale";
  const where = (url: string) => recordUrl(url);
  const search = () =>
    new RecordingTool("web.search", () => ({ ok: true, text: "[search] 이어폰\nA 59,000원 B 57,000원", evidence: [], sources: [{ where: where(A), title: "A몰" }, { where: where(B) }] }));
  const read = () =>
    new RecordingTool("web.read", (step) => ({ ok: true, text: "[page] 이어폰 59,000원", evidence: [], sources: [{ where: where(String(step.args.url)), title: "읽은 쪽" }] }));

  // The page's own title (from the read) replaces the search's title for that source.
  it("a site search whose pages were all read: every source is direct_read and the run has no search-result kind", async () => {
    const done = await run(
      `${A} 랑 ${B} 이어폰 가격 비교해 줘`,
      [{ steps: [plan.search("이어폰"), plan.read("[주소1]", { optional: true }), plan.read("[주소2]", { optional: true })] }],
      { "web.search": search(), "web.read": read() },
    );
    expect(done.status).toBe("completed");
    expect(done.result!.sources).toEqual([
      { where: where(A), title: "읽은 쪽", kind: "direct_read" },
      { where: where(B), title: "읽은 쪽", kind: "direct_read" },
    ]);
    expect(done.result!.sourceKinds).toEqual(["direct_read"]);
  });

  it("a search source never read stays a search result next to a read one", async () => {
    const done = await run(`${A} 랑 ${B} 이어폰 가격 비교해 줘`, [{ steps: [plan.search("이어폰"), plan.read("[주소1]", { optional: true })] }], {
      "web.search": search(),
      "web.read": read(),
    });
    expect(done.result!.sources).toEqual([
      { where: where(A), title: "읽은 쪽", kind: "direct_read" },
      { where: where(B), kind: "search_result" },
    ]);
    expect(done.result!.sourceKinds).toEqual(["direct_read", "search_result"]);
  });

  it("a search with no sources still counts as a search-result kind", async () => {
    const quiet = new RecordingTool("web.search", () => ({ ok: true, text: "[search] 이어폰\n57,000원", evidence: [] }));
    const done = await run(`${A} 이어폰 가격 알려줘`, [{ steps: [plan.search("이어폰"), plan.read("[주소1]")] }], { "web.search": quiet, "web.read": read() });
    expect(done.result!.sources).toEqual([{ where: where(A), title: "읽은 쪽", kind: "direct_read" }]);
    expect(done.result!.sourceKinds).toEqual(["search_result", "direct_read"]);
  });
});

describe("sources that differ only in the query stay two pages (audit F9; REQ-025)", () => {
  const ONE = "https://shop.example.com/p?id=1";
  const TWO = "https://shop.example.com/p?id=2";
  const source = (url: string, title?: string) => ({ where: recordUrl(url), key: sourceKey(url)!, ...(title !== undefined && { title }) });

  it("a search listing ?id=1 and ?id=2 shows two search results", async () => {
    const search = new RecordingTool("web.search", () => ({ ok: true, text: "[search] 이어폰", evidence: [], sources: [source(ONE, "하나"), source(TWO, "둘")] }));
    const done = await run("이어폰 가격 알려줘", [{ steps: [plan.search("이어폰")] }], { "web.search": search });
    expect(done.result!.sources).toEqual([
      { where: "shop.example.com/p", title: "하나", kind: "search_result" },
      { where: "shop.example.com/p", title: "둘", kind: "search_result" },
    ]);
    expect(done.result!.sourceKinds).toEqual(["search_result"]);
  });

  it("a search result ?id=1 and a direct read of ?id=2 are not one direct read", async () => {
    const search = new RecordingTool("web.search", () => ({ ok: true, text: "[search] 이어폰", evidence: [], sources: [source(ONE, "하나")] }));
    const read = new RecordingTool("web.read", () => ({ ok: true, text: "[page] 이어폰 59,000원", evidence: [], sources: [source(TWO, "읽은 쪽")] }));
    const done = await run(`${TWO} 이어폰 가격 알려줘`, [{ steps: [plan.search("이어폰"), plan.read("[주소1]")] }], { "web.search": search, "web.read": read });
    expect(done.result!.sources).toEqual([
      { where: "shop.example.com/p", title: "하나", kind: "search_result" },
      { where: "shop.example.com/p", title: "읽은 쪽", kind: "direct_read" },
    ]);
    expect(done.result!.sourceKinds).toEqual(["search_result", "direct_read"]);
    expect(JSON.stringify(done.result)).not.toContain("id=");
  });
});

describe("the cheapest line names the store once when the row label is its address (screen check 2, finding B)", () => {
  it("rows labelled [주소1] / [주소2]: the shown line is the host once, never 'host의 host/'", async () => {
    const read = new RecordingTool("web.read", (step) => ({ ok: true, text: `[page] 무선 이어폰 A ${String(step.args.url).includes("mall") ? "57,000원" : "59,000원"}`, evidence: [] }));
    h = harness({ replies: [{ steps: [plan.read("[주소1]", { optional: true }), plan.read("[주소2]", { optional: true })] }], tools: { "web.read": read } });
    h.planner.result = {
      outcome: "success",
      summary: "비교했어요",
      followUps: [],
      comparison: { title: "무선 이어폰 A", columns: ["가격"], rows: [{ label: "[주소1]", cells: ["59,000원"], sourceStep: 0 }, { label: "[주소2]", cells: ["57,000원"], sourceStep: 1 }] },
    };
    const created = await h.service.create("owner", { text: "https://shop.example.com/ 랑 https://mall.example.com/ 에서 무선 이어폰 A 가격 비교해 줘", language: "ko" });
    await h.service.settled(created.id);
    const shown = publicRun(h.service.get("owner", created.id));
    expect(shown.result!.comparison!.rows.map((r) => r.label)).toEqual(["shop.example.com/", "mall.example.com/"]);
    expect(shown.result!.comparison!.bestLine!.text).toBe("가장 싼 곳은 mall.example.com(57,000원)예요");
  });
});
