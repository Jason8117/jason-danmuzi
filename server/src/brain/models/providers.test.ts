import { afterEach, describe, expect, it, vi } from "vitest";
import { ANTHROPIC_VERSION, AnthropicTextModel } from "./anthropicText.js";
import { GeminiTextModel } from "./geminiText.js";
import { OpenAiTextModel } from "./openaiText.js";
import type { TextModel } from "./types.js";

const KEY = "key-DO-NOT-LOG-5521";

function stubFetch(impl: (url: string, init: RequestInit) => Promise<Response>) {
  const fetchMock = vi.fn(impl);
  vi.stubGlobal("fetch", fetchMock);
  return fetchMock;
}

const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status });

function ask(model: TextModel) {
  return model.completeJson({ system: "SYS", user: "USER", signal: new AbortController().signal });
}

afterEach(() => {
  vi.unstubAllGlobals();
});

describe("provider request shapes (SPEC-SRV-001 AC-001, design.md §1.4)", () => {
  it("openai: chat/completions with Bearer auth and json_object", async () => {
    const fetchMock = stubFetch(async () => json({ choices: [{ message: { content: '{"a":1}' } }] }));

    expect(await ask(new OpenAiTextModel(KEY, "gpt-x"))).toEqual({ ok: true, value: { a: 1 } });

    const [url, init] = fetchMock.mock.calls[0]!;
    expect(url).toBe("https://api.openai.com/v1/chat/completions");
    expect((init.headers as Record<string, string>).Authorization).toBe(`Bearer ${KEY}`);
    const body = JSON.parse(String(init.body));
    expect(body).toEqual({
      model: "gpt-x",
      response_format: { type: "json_object" },
      messages: [
        { role: "system", content: "SYS" },
        { role: "user", content: "USER" },
      ],
    });
  });

  it("anthropic: messages API with x-api-key, version header and the first text block", async () => {
    const fetchMock = stubFetch(async () =>
      json({
        type: "message",
        content: [
          { type: "thinking", thinking: "" },
          { type: "text", text: '```json\n{"a":2}\n```' },
        ],
        stop_reason: "end_turn",
      }),
    );

    expect(await ask(new AnthropicTextModel(KEY, "m-a"))).toEqual({ ok: true, value: { a: 2 } });

    const [url, init] = fetchMock.mock.calls[0]!;
    expect(url).toBe("https://api.anthropic.com/v1/messages");
    expect(url).not.toContain(KEY);
    const headers = init.headers as Record<string, string>;
    expect(headers["x-api-key"]).toBe(KEY);
    expect(headers["anthropic-version"]).toBe(ANTHROPIC_VERSION);
    expect(headers["content-type"]).toBe("application/json");
    const body = JSON.parse(String(init.body));
    expect(body.model).toBe("m-a");
    expect(body.max_tokens).toBeGreaterThan(0);
    expect(body.system).toContain("SYS");
    expect(body.messages).toEqual([{ role: "user", content: "USER" }]);
    expect(body).not.toHaveProperty("temperature");
  });

  it("gemini: generateContent with x-goog-api-key (not in the URL) and responseMimeType json", async () => {
    const fetchMock = stubFetch(async () =>
      json({ candidates: [{ content: { role: "model", parts: [{ text: '{"a":3}' }] }, finishReason: "STOP" }] }),
    );

    expect(await ask(new GeminiTextModel(KEY, "gemini-x"))).toEqual({ ok: true, value: { a: 3 } });

    const [url, init] = fetchMock.mock.calls[0]!;
    expect(url).toBe("https://generativelanguage.googleapis.com/v1beta/models/gemini-x:generateContent");
    expect(url).not.toContain(KEY);
    expect((init.headers as Record<string, string>)["x-goog-api-key"]).toBe(KEY);
    const body = JSON.parse(String(init.body));
    expect(body.contents).toEqual([{ role: "user", parts: [{ text: "USER" }] }]);
    expect(body.systemInstruction).toEqual({ parts: [{ text: "SYS" }] });
    expect(body.generationConfig.responseMimeType).toBe("application/json");
  });

  const MODELS: [string, () => TextModel][] = [
    ["openai", () => new OpenAiTextModel(KEY, "m")],
    ["anthropic", () => new AnthropicTextModel(KEY, "m")],
    ["gemini", () => new GeminiTextModel(KEY, "m")],
  ];

  it.each(MODELS)("%s: maps failures to a reason without the body text", async (_name, make) => {
    stubFetch(async () => new Response("secret upstream body", { status: 529 }));
    expect(await ask(make())).toEqual({ ok: false, reason: "http_status", status: 529 });

    vi.unstubAllGlobals();
    stubFetch(async () => {
      throw new DOMException("timed out", "TimeoutError");
    });
    expect(await ask(make())).toEqual({ ok: false, reason: "timeout" });

    vi.unstubAllGlobals();
    stubFetch(async () => {
      throw new TypeError("fetch failed");
    });
    expect(await ask(make())).toEqual({ ok: false, reason: "network" });

    vi.unstubAllGlobals();
    stubFetch(async () => new Response("not json at all", { status: 200 }));
    expect(await ask(make())).toEqual({ ok: false, reason: "invalid_json" });

    vi.unstubAllGlobals();
    stubFetch(async () => json(null));
    expect(await ask(make())).toEqual({ ok: false, reason: "empty_content" });
  });

  it("gemini: a blocked prompt or a candidate without text is empty content", async () => {
    stubFetch(async () => json({ promptFeedback: { blockReason: "SAFETY" } }));
    expect(await ask(new GeminiTextModel(KEY, "m"))).toEqual({ ok: false, reason: "empty_content" });
    vi.unstubAllGlobals();
    stubFetch(async () => json({ candidates: [{ content: { parts: [] }, finishReason: "SAFETY" }] }));
    expect(await ask(new GeminiTextModel(KEY, "m"))).toEqual({ ok: false, reason: "empty_content" });
  });

  it("anthropic: text that is not JSON is invalid_json", async () => {
    stubFetch(async () => json({ content: [{ type: "text", text: "Sure! here you go" }] }));
    expect(await ask(new AnthropicTextModel(KEY, "m"))).toEqual({ ok: false, reason: "invalid_json" });
  });
});
