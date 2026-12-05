import { afterEach, describe, expect, it, vi } from "vitest";
import { loadConfig } from "../../config.js";
import { OpenAiTextModel } from "./openaiText.js";
import { DEFAULT_REASONING_EFFORT, isReasoningModel, parseReasoningEffort, reasoningEffortFor } from "./reasoning.js";
import { buildRoutes, LOOKUP_DEFAULT_MODEL } from "./routes.js";
import { OpenAiSearchModel } from "./search.js";
import { OpenAiVisionModel } from "./vision.js";

// SPEC-SRV-002 model replacement (owner decision 2026-12-05, research R8): defaults, the reasoning-model rule, and
// OPENAI_REASONING_EFFORT reaching every OpenAI request — and never a non-reasoning model's request.

function stubFetch(answer: object) {
  const bodies: Record<string, any>[] = [];
  vi.stubGlobal(
    "fetch",
    vi.fn(async (_url: string, init: { body: string }) => {
      bodies.push(JSON.parse(init.body));
      return new Response(JSON.stringify(answer), { status: 200 });
    }),
  );
  return bodies;
}

const chatAnswer = { choices: [{ message: { content: '{"a":1}' } }] };
const signal = () => AbortSignal.timeout(1000);

afterEach(() => vi.unstubAllGlobals());

describe("model defaults", () => {
  it("text, vision and lookup default to gpt-6-luna; the voice agent to gpt-realtime-2.1; effort low", () => {
    const config = loadConfig({ OPENAI_API_KEY: "sk" });
    expect(config.OPENAI_MODEL).toBe("gpt-6-luna");
    expect(config.OPENAI_REALTIME_MODEL).toBe("gpt-realtime-2.1");
    expect(config.OPENAI_REASONING_EFFORT).toBe("low");
    expect(LOOKUP_DEFAULT_MODEL).toBe("gpt-6-luna");
    expect(config.aiRoutes.intake).toEqual([{ provider: "openai", model: "gpt-6-luna" }]);
    expect(config.aiRoutes.lookup).toEqual([{ provider: "openai", model: "gpt-6-luna" }]);
    expect(config.visionRoute).toEqual([{ provider: "openai", model: "gpt-6-luna" }]);
  });
});

describe("reasoning-model rule", () => {
  it("gpt-5*, gpt-6* and o<digit>* are reasoning models; gpt-4.x, gpt-4o and -chat variants are not", () => {
    for (const model of ["gpt-6-luna", "gpt-5-nano", "gpt-5.2", "o3", "o4-mini"]) expect(isReasoningModel(model)).toBe(true);
    for (const model of ["gpt-4.1-mini", "gpt-4o", "gpt-5-chat-latest", "omni-moderation-latest", "gpt-realtime-2.1"]) {
      expect(isReasoningModel(model)).toBe(false);
    }
    expect(reasoningEffortFor("gpt-6-luna")).toBe(DEFAULT_REASONING_EFFORT);
    expect(reasoningEffortFor("gpt-6-luna", "medium")).toBe("medium");
    expect(reasoningEffortFor("gpt-4.1-mini", "high")).toBeUndefined();
  });

  it("OPENAI_REASONING_EFFORT: unset or empty is low, listed values pass, anything else stops the start without the value", () => {
    expect(parseReasoningEffort(undefined)).toBe("low");
    expect(parseReasoningEffort(" ")).toBe("low");
    expect(parseReasoningEffort("none")).toBe("none");
    expect(() => parseReasoningEffort("turbo-secret")).toThrow(/OPENAI_REASONING_EFFORT must be one of none, minimal, low/);
    expect(() => parseReasoningEffort("turbo-secret")).not.toThrow(/turbo-secret/);

    expect(loadConfig({ OPENAI_REASONING_EFFORT: "" }).OPENAI_REASONING_EFFORT).toBe("low");
    expect(loadConfig({ OPENAI_REASONING_EFFORT: "xhigh" }).OPENAI_REASONING_EFFORT).toBe("xhigh");
    expect(() => loadConfig({ OPENAI_REASONING_EFFORT: "turbo" })).toThrow(/OPENAI_REASONING_EFFORT/);
  });
});

describe("request bodies", () => {
  it("chat/completions text: reasoning_effort beside json_object for gpt-6-luna, absent for gpt-4.1-mini", async () => {
    const bodies = stubFetch(chatAnswer);
    await new OpenAiTextModel("sk", "gpt-6-luna").completeJson({ system: "S", user: "U", signal: signal() });
    await new OpenAiTextModel("sk", "gpt-6-luna", "none").completeJson({ system: "S", user: "U", signal: signal() });
    await new OpenAiTextModel("sk", "gpt-4.1-mini", "high").completeJson({ system: "S", user: "U", signal: signal() });
    expect(bodies[0]).toMatchObject({ model: "gpt-6-luna", response_format: { type: "json_object" }, reasoning_effort: "low" });
    expect(bodies[1]!.reasoning_effort).toBe("none");
    expect(bodies[2]!).not.toHaveProperty("reasoning_effort");
    expect(bodies[2]!).not.toHaveProperty("reasoning");
  });

  it("chat/completions vision: reasoning_effort for gpt-6-luna only", async () => {
    const bodies = stubFetch(chatAnswer);
    const parts = [{ kind: "image" as const, mime: "image/png", base64: "AAAA" }];
    await new OpenAiVisionModel("sk", "gpt-6-luna").readJson({ system: "S", user: "U", parts, signal: signal() });
    await new OpenAiVisionModel("sk", "gpt-4.1-mini").readJson({ system: "S", user: "U", parts, signal: signal() });
    expect(bodies[0]!.reasoning_effort).toBe("low");
    expect(bodies[1]!).not.toHaveProperty("reasoning_effort");
  });

  it("Responses lookup: reasoning.effort (not reasoning_effort) for gpt-6-luna, absent for gpt-4.1-mini", async () => {
    const bodies = stubFetch({ output: [{ type: "message", content: [{ type: "output_text", text: "ok", annotations: [] }] }] });
    const req = { system: "S", query: "Q", maxSearches: 3, location: { country: "KR", timezone: "Asia/Seoul" }, signal: signal() };
    await new OpenAiSearchModel("sk", "gpt-6-luna", "medium").search(req);
    await new OpenAiSearchModel("sk", "gpt-4.1-mini").search(req);
    expect(bodies[0]!.reasoning).toEqual({ effort: "medium" });
    expect(bodies[0]!).not.toHaveProperty("reasoning_effort");
    expect(bodies[1]!).not.toHaveProperty("reasoning");
  });

  it("OPENAI_REASONING_EFFORT reaches the routed text models", async () => {
    const bodies = stubFetch(chatAnswer);
    const config = loadConfig({ OPENAI_API_KEY: "sk", OPENAI_REASONING_EFFORT: "high" });
    const routes = buildRoutes(config.aiRoutes, { openai: "sk" }, {}, config.OPENAI_REASONING_EFFORT);
    await routes.intake.steps[0]!.model.completeJson({ system: "S", user: "U", signal: signal() });
    expect(bodies[0]!.reasoning_effort).toBe("high");
  });
});
