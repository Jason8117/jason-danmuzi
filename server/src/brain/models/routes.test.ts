import { readFileSync } from "node:fs";
import { afterEach, describe, expect, it, vi } from "vitest";
import { loadConfig } from "../../config.js";
import { createContainer } from "../../container.js";
import { buildApp } from "../../http/app.js";
import { InMemoryTaskStore } from "../../store/taskStore.js";
import { MODEL_TASKS } from "./types.js";

const quiet = { info: () => {}, warn: () => {}, error: () => {} };
const A_KEY = "anthropic-key-DO-NOT-LOG-7781";
const O_KEY = "openai-key-DO-NOT-LOG-7782";
const G_KEY = "gemini-key-DO-NOT-LOG-7783";

afterEach(() => {
  vi.unstubAllGlobals();
});

describe("AI_ROUTE_* settings (SPEC-SRV-001 AC-001)", () => {
  it("without AI_ROUTE_* every task is one openai:${OPENAI_MODEL} step", () => {
    const config = loadConfig({ OPENAI_API_KEY: O_KEY, OPENAI_MODEL: "gpt-z" });
    for (const task of MODEL_TASKS.filter((t) => t !== "lookup")) expect(config.aiRoutes[task]).toEqual([{ provider: "openai", model: "gpt-z" }]);
    // SPEC-INTENT-001 OD-6 (A): the lookup task defaults to the cheapest model with Responses web_search.
    expect(config.aiRoutes.lookup).toEqual([{ provider: "openai", model: "gpt-6-luna" }]);
    expect(config.llm).toBe("openai");
  });

  it("drops providers without a key and keeps the order of the rest", () => {
    const route = "anthropic:m-a,gemini:m-g,openai:m-o";
    expect(loadConfig({ AI_ROUTE_INTAKE: route, OPENAI_API_KEY: O_KEY }).aiRoutes.intake).toEqual([{ provider: "openai", model: "m-o" }]);
    expect(loadConfig({ AI_ROUTE_INTAKE: route, OPENAI_API_KEY: O_KEY, ANTHROPIC_API_KEY: A_KEY }).aiRoutes.intake).toEqual([
      { provider: "anthropic", model: "m-a" },
      { provider: "openai", model: "m-o" },
    ]);
    expect(loadConfig({ AI_ROUTE_INTAKE: route, GEMINI_API_KEY: G_KEY }).aiRoutes.intake).toEqual([{ provider: "gemini", model: "m-g" }]);
    expect(loadConfig({}).aiRoutes.intake).toEqual([]);
    expect(loadConfig({}).llm).toBe("heuristic");
  });

  it.each(["openai", "openai:", ":m", "mistral:m", "openai:m,,anthropic:x", "openai:m x"])(
    "stops on a malformed route %j, naming the key but never the value",
    (value) => {
      let message = "";
      try {
        loadConfig({ AI_ROUTE_PLAN: value, OPENAI_API_KEY: O_KEY });
      } catch (error) {
        message = error instanceof Error ? error.message : String(error);
      }
      expect(message).toContain("AI_ROUTE_PLAN");
      if (value.length > 3 && value !== "openai") expect(message).not.toContain(value);
      expect(message).not.toContain(O_KEY);
    },
  );

  it("AI_TIMEOUT_<TASK>_MS changes only that task's budget", () => {
    const config = loadConfig({ OPENAI_API_KEY: O_KEY, AI_TIMEOUT_RELEVANCE_MS: "1500" });
    expect(config.aiTimeouts).toEqual({ relevance: 1500 });
  });

  it("calls only the first provider of the route, with the key in a header and never in the URL", async () => {
    const fetchMock = vi.fn(async (_url: string, _init: RequestInit) =>
      new Response(JSON.stringify({ content: [{ type: "text", text: JSON.stringify({ targetName: "라 파스타", goal: "예약", conditions: [], context: null }) }] }), {
        status: 200,
      }),
    );
    vi.stubGlobal("fetch", fetchMock);
    const config = loadConfig({
      AI_ROUTE_INTAKE: "anthropic:m-a,openai:m-o",
      ANTHROPIC_API_KEY: A_KEY,
      OPENAI_API_KEY: O_KEY,
      CALL_PROVIDER: "simulated",
    });
    const { calls } = createContainer(config, new InMemoryTaskStore(), quiet);

    const result = await calls.draftIntake("owner", "라 파스타에 예약 전화해 줘", "ko");

    expect(result.source).toBe("llm");
    expect(fetchMock).toHaveBeenCalledTimes(1);
    const [url, init] = fetchMock.mock.calls[0]!;
    expect(url).toBe("https://api.anthropic.com/v1/messages");
    expect(url).not.toContain(A_KEY);
    expect((init.headers as Record<string, string>)["x-api-key"]).toBe(A_KEY);
  });

  // OD-8 keeps AI provider SDKs out. jose is no such SDK: it checks login tokens (SPEC-AUTH-001 design.md §10).
  it("adds no dependency to package.json (OD-8)", () => {
    const pkg = JSON.parse(readFileSync(new URL("../../../package.json", import.meta.url), "utf8")) as {
      dependencies: Record<string, string>;
      devDependencies: Record<string, string>;
    };
    expect(Object.keys(pkg.dependencies).sort()).toEqual(["@fastify/cors", "@fastify/formbody", "@fastify/websocket", "fastify", "jose", "ws", "zod"]);
    expect(Object.keys(pkg.devDependencies).sort()).toEqual(["@types/node", "@types/ws", "tsx", "typescript", "vitest"]);
  });
});

describe("/v1/config brain and intakeRoute (SPEC-SRV-001 AC-003)", () => {
  const KAT = {
    KAT_API_KEY: "k",
    KAT_GROUP_ID: "g",
    KAT_FROM_NUMBER: "+8215880000",
    KAT_WEBHOOK_SECRET: "whsec_x",
    PUBLIC_BASE_URL: "https://example.test",
    API_TOKEN: "t",
  };

  it("real calls still need OPENAI_API_KEY even when another provider has a key", () => {
    expect(() => loadConfig({ ...KAT, CALL_PROVIDER: "kat", ANTHROPIC_API_KEY: A_KEY })).toThrow(/OPENAI_API_KEY/);
  });

  async function configOf(env: Record<string, string>) {
    const config = loadConfig({ CALL_PROVIDER: "simulated", ...env });
    const container = createContainer(config, new InMemoryTaskStore(), quiet);
    const app = await buildApp({ config, ...container, logger: false });
    const body = (await app.inject({ method: "GET", url: "/v1/config" })).json();
    await app.close();
    return body as { brain: string; intakeRoute: string[] };
  }

  it("brain keeps its old meaning; intakeRoute names the providers in order", async () => {
    expect(await configOf({ AI_ROUTE_INTAKE: "anthropic:m-a", ANTHROPIC_API_KEY: A_KEY })).toMatchObject({
      brain: "openai",
      intakeRoute: ["anthropic:m-a"],
    });
    expect(await configOf({})).toMatchObject({ brain: "heuristic", intakeRoute: [] });
    expect(await configOf({ OPENAI_API_KEY: O_KEY })).toMatchObject({ brain: "openai", intakeRoute: ["openai:gpt-6-luna"] });
  });
});
