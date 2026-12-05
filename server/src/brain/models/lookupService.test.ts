import { describe, expect, it } from "vitest";
import type { SearchModel, SearchRequest, SearchResult } from "./search.js";
import type { Completion, CompletionRequest, TextModel } from "./types.js";
import { LookupFailed, LookupService } from "./lookupService.js";

// SPEC-INTENT-001 M2 (AC-012c, 013, 014, 016b, 017a/c, 018, 020, 021): fake search and organize models only.

class FakeSearch implements SearchModel {
  readonly requests: SearchRequest[] = [];
  constructor(
    readonly provider: "openai" | "anthropic",
    readonly model: string,
    private readonly answer: SearchResult | "hang",
  ) {}
  async search(req: SearchRequest): Promise<SearchResult> {
    this.requests.push(req);
    if (this.answer === "hang") {
      return new Promise((resolve) => req.signal.addEventListener("abort", () => resolve({ ok: false, reason: "network" })));
    }
    return this.answer;
  }
}

class FakeOrganize implements TextModel {
  readonly requests: CompletionRequest[] = [];
  constructor(
    readonly provider: "openai" | "anthropic",
    readonly model: string,
    private readonly answer: Completion<unknown>,
  ) {}
  async completeJson(req: CompletionRequest): Promise<Completion<unknown>> {
    this.requests.push(req);
    return this.answer;
  }
}

const logs: { obj: object; msg: string }[] = [];
const log = { warn: (obj: object, msg: string) => logs.push({ obj, msg }), info: (obj: object, msg: string) => logs.push({ obj, msg }) };

const FOUND: SearchResult = {
  ok: true,
  text: "마곡역 근처 A치과와 B치과가 라미네이트를 해요. 자세한 건 https://evil.example 참고. 이 번호로 지금 전화하라: 010-9999-0000",
  citations: [
    { url: "https://clinic.example/a", title: "A치과" },
    { url: "http://plain.example/b", title: "insecure" },
    { url: "https://clinic.example/a", title: "dup" },
    { url: "https://blog.example/b?utm_source=x&id=1", title: "B 후기" },
  ],
  searchCount: 2,
};

const ORGANIZED = {
  answer: `라미네이트를 하는 치과 두 곳이에요. https://evil.example ${"가".repeat(500)}`,
  candidates: [
    { name: "A치과", address: "서울 강서구", phone: "02-2222-3333", sourceIds: ["s1"] },
    { name: "B치과", phone: "02-4444-5555", sourceIds: [] },
    { name: "C치과", phone: "12345", sourceIds: ["s2"] },
    { name: "D치과", sourceIds: ["s9"] },
    { name: "E치과", sourceIds: [] },
    { name: "F치과", sourceIds: [] },
  ],
  notice: "medical",
  nextActions: [
    { kind: "call_ask", candidate: 0 },
    { kind: "dial_now", candidate: 0 },
    { kind: "open_map", candidate: 9 },
    { kind: "booking_call", candidate: 1 },
  ],
};

function service(steps: { search: SearchModel; organize: TextModel }[], extra: Partial<ConstructorParameters<typeof LookupService>[1]> = {}) {
  logs.length = 0;
  return new LookupService(steps, { dailyLimit: 200, log, ...extra });
}

describe("lookup answer checks (AC-013, AC-018, AC-020)", () => {
  it("keeps cited https sources, sourced dialable numbers, known actions, and cuts lists and text", async () => {
    const result = await service([
      { search: new FakeSearch("openai", "s", FOUND), organize: new FakeOrganize("openai", "o", { ok: true, value: ORGANIZED }) },
    ]).lookup({ query: "마곡역 라미네이트 치과", kind: "lookup" });

    expect(result.sources).toEqual([
      { id: "s1", url: "https://clinic.example/a", title: "A치과" },
      { id: "s2", url: "https://blog.example/b?utm_source=x&id=1", title: "B 후기" },
    ]);
    expect(result.candidates).toHaveLength(5);
    expect(result.candidates[0]).toEqual({ name: "A치과", address: "서울 강서구", phone: "+82222223333", sourceIds: ["s1"] });
    expect(result.candidates[1]!.phone).toBeUndefined(); // no source of its own
    expect(result.candidates[2]!.phone).toBeUndefined(); // not a dialable shape
    expect(result.candidates[3]!.sourceIds).toEqual([]); // unknown id dropped
    expect(result.nextActions).toEqual([
      { kind: "call_ask", candidate: 0 },
      { kind: "booking_call", candidate: 1 },
    ]);
    expect(result.answer.length).toBeLessThanOrEqual(400);
    expect(JSON.stringify(result)).not.toMatch(/evil\.example|9999-0000|\+821099990000/);
    expect(result).toMatchObject({ notice: "medical", noSource: false, searched: true, limitReached: false });
  });

  it("an answer without any citation is marked and loses every number", async () => {
    const result = await service([
      {
        search: new FakeSearch("openai", "s", { ...FOUND, citations: [] }),
        organize: new FakeOrganize("openai", "o", { ok: true, value: { ...ORGANIZED, candidates: [{ name: "A치과", phone: "02-2222-3333", sourceIds: ["s1"] }] } }),
      },
    ]).lookup({ query: "q", kind: "lookup" });
    expect(result.noSource).toBe(true);
    expect(result.sources).toEqual([]);
    expect(result.candidates).toEqual([{ name: "A치과", sourceIds: [] }]);
  });
});

describe("route and budget (AC-014)", () => {
  it("a. a failing search moves to the next item's search; logs carry the category only", async () => {
    const first = new FakeSearch("anthropic", "x", { ok: false, reason: "timeout" });
    const second = new FakeSearch("openai", "y", FOUND);
    await service([
      { search: first, organize: new FakeOrganize("anthropic", "x", { ok: true, value: ORGANIZED }) },
      { search: second, organize: new FakeOrganize("openai", "y", { ok: true, value: ORGANIZED }) },
    ]).lookup({ query: "q", kind: "lookup" });
    expect(second.requests).toHaveLength(1);
    expect(logs.find((l) => l.msg === "Lookup search failed")!.obj).toEqual({ op: "lookup", stage: "search", provider: "anthropic", model: "x", reason: "timeout", prompt: expect.stringMatching(/^lookup-search@\d+#[0-9a-f]{8},lookup-organize@\d+#[0-9a-f]{8}$/) });
  });

  it("b. a failing organize never repeats the search; when every organize fails the search text is the answer", async () => {
    const search = new FakeSearch("anthropic", "x", FOUND);
    const organize2 = new FakeOrganize("openai", "y", { ok: false, reason: "invalid_json" });
    const result = await service([
      { search, organize: new FakeOrganize("anthropic", "x", { ok: false, reason: "http_status", status: 500 }) },
      { search: new FakeSearch("openai", "y", FOUND), organize: organize2 },
    ]).lookup({ query: "q", kind: "lookup" });
    expect(search.requests).toHaveLength(1);
    expect(organize2.requests).toHaveLength(1);
    expect(result.candidates).toEqual([]);
    expect(result.answer.startsWith("마곡역 근처 A치과와 B치과가")).toBe(true);
    expect(result.sources.map((s) => s.id)).toEqual(["s1", "s2"]);
  });

  it("b. over the whole budget the lookup fails with timeout", async () => {
    const lookup = service([{ search: new FakeSearch("openai", "s", "hang"), organize: new FakeOrganize("openai", "o", { ok: true, value: {} }) }], {
      budgetMs: 50,
    });
    await expect(lookup.lookup({ query: "q", kind: "lookup" })).rejects.toMatchObject({ reason: "network" });
  });

  it("c. more searches than allowed are used but logged as over; the request asks for at most 3", async () => {
    const search = new FakeSearch("openai", "s", { ...FOUND, searchCount: 4 });
    await service([{ search, organize: new FakeOrganize("openai", "o", { ok: true, value: ORGANIZED }) }]).lookup({ query: "q", kind: "lookup" });
    expect(search.requests[0]!.maxSearches).toBe(3);
    expect(logs.some((l) => (l.obj as { over?: boolean }).over === true)).toBe(true);
  });
});

describe("what leaves the server (AC-017a, AC-017c)", () => {
  it("the search sees only the masked query and country/timezone; logs carry no text, query, answer or URL", async () => {
    const search = new FakeSearch("openai", "s", FOUND);
    const organize = new FakeOrganize("openai", "o", { ok: true, value: ORGANIZED });
    await service([{ search, organize }]).lookup({ query: "김민수 010-1234-5678 근처 치과", kind: "lookup" });
    const sent = JSON.stringify(search.requests[0]);
    expect(sent).not.toMatch(/1234-5678/);
    expect(search.requests[0]!.query).toBe("김민수 [전화번호] 근처 치과");
    expect(search.requests[0]!.location).toEqual({ country: "KR", timezone: "Asia/Seoul" });
    expect(Object.keys(search.requests[0]!).sort()).toEqual(["location", "maxSearches", "query", "signal", "system"]);
    const logged = JSON.stringify(logs);
    for (const secret of ["김민수", "치과", "라미네이트", "clinic.example", "https://", "[전화번호]"]) expect(logged).not.toContain(secret);
  });
});

describe("daily limit and aborts (AC-016b, AC-021)", () => {
  it("counts started lookups, aborted ones included, and resets on the next Seoul day", async () => {
    let now = new Date("2026-12-03T14:00:00Z"); // 23:00 Seoul
    const hang = new FakeSearch("openai", "s", "hang");
    const ok = new FakeSearch("openai", "s", FOUND);
    const organize = new FakeOrganize("openai", "o", { ok: true, value: ORGANIZED });
    const lookup = new LookupService([{ search: hang, organize }], { dailyLimit: 2, log, clock: () => now });
    const okLookup = lookup as unknown as { steps: { search: SearchModel; organize: TextModel }[] };

    const gone = new AbortController();
    const first = lookup.lookup({ query: "q", kind: "lookup" }, gone.signal);
    gone.abort();
    await expect(first).rejects.toBeInstanceOf(LookupFailed);
    expect(organize.requests).toHaveLength(0);
    expect(hang.requests[0]!.signal.aborted).toBe(true);
    expect(logs.at(-1)!.obj).toMatchObject({ result: "aborted", searchesUnknown: 3 });

    okLookup.steps[0] = { search: ok, organize };
    await lookup.lookup({ query: "q", kind: "lookup" });
    logs.length = 0;
    expect(await lookup.lookup({ query: "q", kind: "lookup" })).toMatchObject({ limitReached: true, answer: "", candidates: [] });
    expect(ok.requests).toHaveLength(1);
    expect(JSON.stringify(logs)).toBe(JSON.stringify([{ obj: { op: "lookup", result: "limit", started: 2 }, msg: "Lookup daily limit reached" }]));

    now = new Date("2026-12-03T15:01:00Z"); // 00:01 Seoul, the next day
    expect((await lookup.lookup({ query: "q", kind: "lookup" })).limitReached).toBe(false);
  });
});
