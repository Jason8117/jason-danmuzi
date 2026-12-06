import { afterEach, describe, expect, it, vi } from "vitest";
import { visionRouteSpecs } from "./routes.js";
import { AnthropicVisionModel, OpenAiVisionModel, type MediaPart } from "./vision.js";
import { VisionFailed, VisionService } from "./visionService.js";
import type { Completion } from "./types.js";
import type { VisionModel, VisionRequest } from "./vision.js";
import type { CheckedAttachment } from "../../domain/attachments.js";

// SPEC-SRV-002 AC-014, AC-015: request shapes per provider, the route, fallthrough, the daily limit and aborts.

const parts: MediaPart[] = [
  { kind: "image", mime: "image/jpeg", base64: "AAAA" },
  { kind: "pdf", mime: "application/pdf", base64: "BBBB" },
];

function stubFetch(answer: object) {
  const bodies: Record<string, any>[] = [];
  const urls: string[] = [];
  vi.stubGlobal(
    "fetch",
    vi.fn(async (url: string, init: { body: string }) => {
      urls.push(url);
      bodies.push(JSON.parse(init.body));
      return new Response(JSON.stringify(answer), { status: 200 });
    }),
  );
  return { bodies, urls };
}

afterEach(() => vi.unstubAllGlobals());

const reading = { items: [{ index: 0, summary: "OO치과 전단지", phones: ["02-123-4567"] }], combined: "OO치과" };

describe("vision request shapes (AC-015 a, AC-014 a)", () => {
  it("OpenAI: an image data URL and a PDF file_data, inline, chat completions only", async () => {
    const { bodies, urls } = stubFetch({ choices: [{ message: { content: JSON.stringify(reading) } }] });
    const answer = await new OpenAiVisionModel("sk", "gpt-4.1-mini").readJson({ system: "S", user: "U", parts, signal: AbortSignal.timeout(1000) });
    expect(answer).toEqual({ ok: true, value: reading });
    expect(urls).toEqual(["https://api.openai.com/v1/chat/completions"]);
    const content = bodies[0]!.messages[1].content;
    expect(content[0]).toEqual({ type: "text", text: "U" });
    expect(content[1]).toEqual({ type: "image_url", image_url: { url: "data:image/jpeg;base64,AAAA", detail: "high" } });
    expect(content[2]).toEqual({ type: "file", file: { filename: "attachment-1.pdf", file_data: "data:application/pdf;base64,BBBB" } });
  });

  it("Anthropic: image and document base64 blocks, then the text", async () => {
    const { bodies, urls } = stubFetch({ content: [{ type: "text", text: JSON.stringify(reading) }] });
    const answer = await new AnthropicVisionModel("ak", "claude-haiku-4-5-20251001").readJson({ system: "S", user: "U", parts, signal: AbortSignal.timeout(1000) });
    expect(answer).toEqual({ ok: true, value: reading });
    expect(urls).toEqual(["https://api.anthropic.com/v1/messages"]);
    const content = bodies[0]!.messages[0].content;
    expect(content[0]).toEqual({ type: "image", source: { type: "base64", media_type: "image/jpeg", data: "AAAA" } });
    expect(content[1]).toEqual({ type: "document", source: { type: "base64", media_type: "application/pdf", data: "BBBB" } });
    expect(content[2]).toEqual({ type: "text", text: "U" });
  });
});

describe("visionRouteSpecs (AC-015 b)", () => {
  it("defaults to openai:OPENAI_MODEL, drops gemini and steps without a key", () => {
    expect(visionRouteSpecs(undefined, "gpt-4.1-mini", { openai: "k" })).toEqual({ specs: [{ provider: "openai", model: "gpt-4.1-mini" }], geminiDropped: 0 });
    expect(visionRouteSpecs("anthropic:claude-haiku-4-5-20251001,openai:gpt-4.1-mini", "x", { openai: "k" }).specs).toEqual([
      { provider: "openai", model: "gpt-4.1-mini" },
    ]);
    expect(visionRouteSpecs("gemini:gemini-2.5-flash,openai:gpt-4.1-mini", "x", { openai: "k", gemini: "g" })).toEqual({
      specs: [{ provider: "openai", model: "gpt-4.1-mini" }],
      geminiDropped: 1,
    });
    expect(visionRouteSpecs(undefined, "gpt-4.1-mini", {}).specs).toEqual([]);
    expect(() => visionRouteSpecs("bad", "x", {})).toThrow(/AI_ROUTE_VISION/);
  });
});

class FakeVision implements VisionModel {
  readonly requests: VisionRequest[] = [];
  constructor(
    readonly provider: "openai" | "anthropic",
    readonly model: string,
    private readonly answer: Completion<unknown> | "hang",
  ) {}
  async readJson(req: VisionRequest): Promise<Completion<unknown>> {
    this.requests.push(req);
    if (this.answer !== "hang") return this.answer;
    return new Promise((resolve) => req.signal.addEventListener("abort", () => resolve({ ok: false, reason: "timeout" }), { once: true }));
  }
}

const items: CheckedAttachment[] = [{ kind: "image", mime: "image/jpeg", base64: "AAAA", bytes: 3 }];
const logs: object[] = [];
const log = { warn: (obj: object) => logs.push(obj), info: (obj: object) => logs.push(obj) };

describe("VisionService (AC-014 b, AC-015 b)", () => {
  it("goes to the next provider after a timeout and shapes the answer", async () => {
    const first = new FakeVision("openai", "a", "hang");
    const second = new FakeVision("anthropic", "b", { ok: true, value: reading });
    const service = new VisionService([first, second], { dailyLimit: 5, log, attemptMs: 30 });
    const result = await service.read({ text: "이 가게에 010-2222-3333로 예약", items });
    expect(result.items[0]).toMatchObject({ index: 0, kind: "image", phones: ["02-123-4567"] });
    expect(first.requests[0]!.signal.aborted).toBe(true);
    expect(JSON.parse(second.requests[0]!.user).request).not.toContain("010-2222-3333");
  });

  it("an OpenAI model that refuses a PDF (gpt-6-luna lists no PDF input) hands the read to Anthropic", async () => {
    const urls: string[] = [];
    vi.stubGlobal(
      "fetch",
      vi.fn(async (url: string) => {
        urls.push(url);
        return url.includes("openai.com")
          ? new Response(JSON.stringify({ error: { message: "unsupported file" } }), { status: 400 })
          : new Response(JSON.stringify({ content: [{ type: "text", text: JSON.stringify(reading) }] }), { status: 200 });
      }),
    );
    const pdf: CheckedAttachment[] = [{ kind: "pdf", mime: "application/pdf", base64: "BBBB", bytes: 3 }];
    const service = new VisionService(
      [new OpenAiVisionModel("sk", "gpt-6-luna"), new AnthropicVisionModel("ak", "claude-haiku-4-5-20251001")],
      { dailyLimit: 5, log },
    );
    const result = await service.read({ items: pdf });
    expect(urls).toEqual(["https://api.openai.com/v1/chat/completions", "https://api.anthropic.com/v1/messages"]);
    expect(result.items[0]).toMatchObject({ index: 0, kind: "pdf" });
    expect(logs).toContainEqual(expect.objectContaining({ op: "vision", provider: "openai", outcome: "failed", reason: "http_status", status: 400 }));
  });

  it("every provider failing is VisionFailed", async () => {
    const service = new VisionService([new FakeVision("openai", "a", { ok: false, reason: "http_status", status: 500 })], { dailyLimit: 5, log });
    await expect(service.read({ items })).rejects.toBeInstanceOf(VisionFailed);
  });

  it("the client going away aborts the provider call", async () => {
    const model = new FakeVision("openai", "a", "hang");
    const service = new VisionService([model], { dailyLimit: 5, log });
    const gone = new AbortController();
    const reading = service.read({ items }, gone.signal);
    await new Promise((r) => setTimeout(r, 5));
    gone.abort();
    await expect(reading).rejects.toMatchObject({ reason: "aborted" });
    expect(model.requests[0]!.signal.aborted).toBe(true);
  });

  it("the 101st read of the day calls no provider and answers limitReached", async () => {
    const model = new FakeVision("openai", "a", { ok: true, value: reading });
    const service = new VisionService([model], { dailyLimit: 100, log, clock: () => new Date("2026-12-04T03:00:00Z") });
    for (let i = 0; i < 100; i++) await service.read({ items });
    const over = await service.read({ items });
    expect(over.limitReached).toBe(true);
    expect(model.requests).toHaveLength(100);
  });
});

describe("vision prompt tag in the logs (SPEC-PROMPT-001 AC-005b, e)", () => {
  it("success and failure lines carry the vision tag, never the prompt text", async () => {
    const { testPromptSet } = await import("../promptFiles.js");
    const set = testPromptSet();
    const lines: object[] = [];
    const sink = { warn: (obj: object) => lines.push(obj), info: (obj: object) => lines.push(obj) };
    const failing = new FakeVision("openai", "a", { ok: false, reason: "http_status", status: 500 });
    const working = new FakeVision("anthropic", "b", { ok: true, value: reading });
    await new VisionService([failing, working], { dailyLimit: 5, log: sink, prompts: set }).read({ text: "", items });
    expect(lines).toEqual([
      expect.objectContaining({ outcome: "failed", prompt: set.get("vision").tag }),
      expect.objectContaining({ outcome: "ok", prompt: set.get("vision").tag }),
    ]);
    expect(working.requests[0]!.system).toBe(set.system("vision"));
    expect(JSON.stringify(lines)).not.toContain(set.get("vision").body.split("\n")[0]!);
  });
});
