import { afterEach, describe, expect, it, vi } from "vitest";
import { AnthropicSearchModel, OpenAiSearchModel, parseAnthropicSearch, parseOpenAiSearch } from "./search.js";

// SPEC-INTENT-001 REQ-014 (AC-012c, AC-014, AC-017a): provider request and response shapes (research R8.2).

const LOCATION = { country: "KR", timezone: "Asia/Seoul" };
const req = (signal = AbortSignal.timeout(5_000)) => ({ system: "SYS", query: "마곡역 치과", maxSearches: 3, location: LOCATION, signal });

afterEach(() => vi.unstubAllGlobals());

function stub(...bodies: object[]) {
  const sent: { url: string; body: Record<string, unknown> }[] = [];
  let i = 0;
  vi.stubGlobal(
    "fetch",
    vi.fn(async (url: string, init: RequestInit) => {
      sent.push({ url, body: JSON.parse(String(init.body)) });
      return new Response(JSON.stringify(bodies[Math.min(i++, bodies.length - 1)]), { status: 200 });
    }),
  );
  return sent;
}

const OPENAI_BODY = {
  output: [
    { type: "web_search_call", id: "ws_1", status: "completed", action: { type: "search", query: "마곡역 치과" } },
    { type: "web_search_call", id: "ws_2", status: "completed", action: { type: "open_page" } },
    {
      type: "message",
      content: [
        {
          type: "output_text",
          text: "두 곳이 있어요.",
          annotations: [{ type: "url_citation", start_index: 0, end_index: 4, url: "https://clinic.example/a", title: "A치과" }],
        },
      ],
    },
  ],
};

const ANTHROPIC_BODY = {
  content: [
    { type: "server_tool_use", id: "srv_1", name: "web_search", input: { query: "마곡역 치과" } },
    { type: "web_search_tool_result", tool_use_id: "srv_1", content: [{ type: "web_search_result", url: "https://clinic.example/a", title: "A" }] },
    { type: "text", text: "두 곳이 ", citations: [{ type: "web_search_result_location", url: "https://clinic.example/a", title: "A치과", cited_text: "…" }] },
    { type: "text", text: "있어요." },
  ],
  usage: { input_tokens: 10, output_tokens: 5, server_tool_use: { web_search_requests: 2 } },
  stop_reason: "end_turn",
};

describe("OpenAI Responses web_search", () => {
  it("parses text, url_citation annotations and counts only search actions", () => {
    expect(parseOpenAiSearch(OPENAI_BODY)).toEqual({
      ok: true,
      text: "두 곳이 있어요.",
      citations: [{ url: "https://clinic.example/a", title: "A치과" }],
      searchCount: 1,
      nonSearch: [{ type: "open_page" }],
    });
    expect(parseOpenAiSearch({ output: [] })).toEqual({ ok: false, reason: "empty_content" });
  });

  it("sends the instructions, the query and only country and timezone; gpt-5 models get a low reasoning effort", async () => {
    const sent = stub(OPENAI_BODY);
    await new OpenAiSearchModel("sk", "gpt-5-nano").search(req());
    expect(sent[0]!.url).toBe("https://api.openai.com/v1/responses");
    expect(sent[0]!.body).toEqual({
      model: "gpt-5-nano",
      instructions: "SYS",
      input: "마곡역 치과",
      tools: [{ type: "web_search", user_location: { type: "approximate", country: "KR", timezone: "Asia/Seoul" } }],
      tool_choice: "auto",
      reasoning: { effort: "low" },
    });
    await new OpenAiSearchModel("sk", "gpt-4.1-mini").search(req());
    expect(sent[1]!.body.reasoning).toBeUndefined();
  });

  it("maps an HTTP error to a category only", async () => {
    vi.stubGlobal("fetch", vi.fn(async () => new Response("secret body", { status: 429 })));
    expect(await new OpenAiSearchModel("sk", "m").search(req())).toEqual({ ok: false, reason: "http_status", status: 429 });
  });
});

describe("Anthropic web_search_20250305", () => {
  it("parses text blocks, web_search_result_location citations and the usage search count", () => {
    expect(parseAnthropicSearch(ANTHROPIC_BODY)).toEqual({
      ok: true,
      text: "두 곳이 있어요.",
      citations: [{ url: "https://clinic.example/a", title: "A치과" }],
      searchCount: 2,
    });
  });

  it("sends max_uses 3 and the location, and continues a pause_turn once", async () => {
    const paused = { ...ANTHROPIC_BODY, content: ANTHROPIC_BODY.content.slice(0, 2), usage: { server_tool_use: { web_search_requests: 1 } }, stop_reason: "pause_turn" };
    const done = { content: ANTHROPIC_BODY.content.slice(2), usage: { server_tool_use: { web_search_requests: 1 } }, stop_reason: "end_turn" };
    const sent = stub(paused, done);
    const result = await new AnthropicSearchModel("k", "claude-haiku-5-5").search(req());
    expect(sent[0]!.body.tools).toEqual([
      { type: "web_search_20250305", name: "web_search", max_uses: 3, user_location: { type: "approximate", country: "KR", timezone: "Asia/Seoul" } },
    ]);
    expect(sent[0]!.body.messages).toEqual([{ role: "user", content: "마곡역 치과" }]);
    expect(sent[1]!.body.messages).toEqual([
      { role: "user", content: "마곡역 치과" },
      { role: "assistant", content: paused.content },
    ]);
    expect(result).toMatchObject({ ok: true, text: "두 곳이 있어요.", searchCount: 2 });
  });

  it("a second pause_turn is incomplete", async () => {
    const paused = { content: [], stop_reason: "pause_turn" };
    stub(paused, paused);
    expect(await new AnthropicSearchModel("k", "m").search(req())).toEqual({ ok: false, reason: "incomplete" });
  });
});
