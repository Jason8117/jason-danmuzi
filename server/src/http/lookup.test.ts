import { request as httpRequest } from "node:http";
import type { AddressInfo } from "node:net";
import type { FastifyInstance } from "fastify";
import { afterEach, describe, expect, it } from "vitest";
import { HeuristicBrain } from "../brain/heuristicBrain.js";
import type { SearchModel, SearchRequest, SearchResult } from "../brain/models/search.js";
import type { Completion, TextModel } from "../brain/models/types.js";
import { loadConfig } from "../config.js";
import { createContainer } from "../container.js";
import { EventBus } from "../events/eventBus.js";
import type { CallProvider } from "../providers/types.js";
import { CallService } from "../services/callService.js";
import { LookupService } from "../brain/models/lookupService.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { buildApp } from "./app.js";

// SPEC-INTENT-001 M2: POST /v1/lookup, features and client-gone detection (AC-016b, AC-023).

class Provider implements CallProvider {
  readonly name = "simulated";
  async start(): Promise<void> {}
  async hangup(): Promise<void> {}
}

class SlowSearch implements SearchModel {
  readonly provider = "openai" as const;
  readonly model = "slow";
  signals: AbortSignal[] = [];
  constructor(private readonly delayMs: number) {}
  search(req: SearchRequest): Promise<SearchResult> {
    this.signals.push(req.signal);
    return new Promise((resolve) => {
      const timer = setTimeout(() => resolve({ ok: true, text: "답", citations: [{ url: "https://a.example", title: "A" }], searchCount: 1 }), this.delayMs);
      req.signal.addEventListener("abort", () => {
        clearTimeout(timer);
        resolve({ ok: false, reason: "network" });
      });
    });
  }
}

class Organize implements TextModel {
  readonly provider = "openai" as const;
  readonly model = "o";
  calls = 0;
  async completeJson(): Promise<Completion<unknown>> {
    this.calls++;
    return { ok: true, value: { answer: "정리된 답", candidates: [], notice: null, nextActions: [] } };
  }
}

const quiet = { warn: () => {}, info: () => {} };
let apps: FastifyInstance[] = [];
afterEach(async () => {
  await Promise.all(apps.map((app) => app.close()));
  apps = [];
});

async function appWith(lookup?: LookupService) {
  const calls = new CallService(new InMemoryTaskStore(), new EventBus(), new HeuristicBrain(), new Provider(), {
    maxConcurrentCalls: 1,
    maxCallsPerDay: 5,
    approvalTimeoutMs: 1000,
    maxCallDurationMs: 1000,
    logger: { info: () => {}, warn: () => {}, error: () => {} },
  });
  const app = await buildApp({
    config: { API_TOKEN: undefined, CORS_ORIGINS: undefined, provider: "simulated", llm: "heuristic" },
    calls,
    bus: new EventBus(),
    logger: false,
    ...(lookup && { lookup }),
  });
  apps.push(app);
  return app;
}

describe("POST /v1/lookup", () => {
  it("answers 503 lookup_unavailable and lists no lookup feature without a route", async () => {
    const app = await appWith();
    const res = await app.inject({ method: "POST", url: "/v1/lookup", payload: { query: "치과", kind: "lookup" } });
    expect(res.statusCode).toBe(503);
    expect(res.json()).toMatchObject({ error: "lookup_unavailable" });
    expect((await app.inject({ method: "GET", url: "/v1/config" })).json().features).not.toContain("lookup");
  });

  it("answers the shaped result and lists lookup; a failed lookup is 503 lookup_failed", async () => {
    const organize = new Organize();
    const app = await appWith(new LookupService([{ search: new SlowSearch(1), organize }], { dailyLimit: 5, log: quiet }));
    const res = await app.inject({ method: "POST", url: "/v1/lookup", payload: { query: "치과", kind: "lookup" } });
    expect(res.statusCode).toBe(200);
    expect(res.headers["cache-control"]).toBe("no-store");
    expect(res.json()).toMatchObject({ answer: "정리된 답", sources: [{ id: "s1", url: "https://a.example/" }], limitReached: false });
    expect((await app.inject({ method: "GET", url: "/v1/config" })).json().features).toEqual(expect.arrayContaining(["intent", "lookup"]));

    const failing = await appWith(new LookupService([{ search: new SlowSearch(10_000), organize }], { dailyLimit: 5, log: quiet, budgetMs: 30 }));
    const failed = await failing.inject({ method: "POST", url: "/v1/lookup", payload: { query: "치과" } });
    expect(failed.statusCode).toBe(503);
    expect(failed.json()).toMatchObject({ error: "lookup_failed" });
    expect((await failing.inject({ method: "POST", url: "/v1/lookup", payload: { query: "" } })).statusCode).toBe(400);
  });

  async function post(app: FastifyInstance, abortAfterMs?: number): Promise<number | "aborted"> {
    await app.listen({ port: 0, host: "127.0.0.1" });
    const { port } = app.server.address() as AddressInfo;
    return new Promise((resolve) => {
      const req = httpRequest({ host: "127.0.0.1", port, method: "POST", path: "/v1/lookup", headers: { "content-type": "application/json" } }, (res) => {
        res.resume();
        res.on("end", () => resolve(res.statusCode ?? 0));
      });
      req.on("error", () => resolve("aborted"));
      req.end(JSON.stringify({ query: "치과", kind: "lookup" }));
      if (abortAfterMs !== undefined) setTimeout(() => req.destroy(), abortAfterMs);
    });
  }

  it("b. a client that goes away before the answer aborts the search, skips organize and still counts", async () => {
    const search = new SlowSearch(5_000);
    const organize = new Organize();
    const lookup = new LookupService([{ search, organize }], { dailyLimit: 5, log: quiet });
    const app = await appWith(lookup);
    expect(await post(app, 100)).toBe("aborted");
    await new Promise((resolve) => setTimeout(resolve, 50));
    expect(search.signals[0]!.aborted).toBe(true);
    expect(organize.calls).toBe(0);
    expect(lookup.startedToday()).toBe(1);
  });

  it("b. a normally finished response is not taken for a client going away", async () => {
    const search = new SlowSearch(1);
    const lookup = new LookupService([{ search, organize: new Organize() }], { dailyLimit: 5, log: quiet });
    const app = await appWith(lookup);
    expect(await post(app)).toBe(200);
    await new Promise((resolve) => setTimeout(resolve, 20));
    expect(search.signals[0]!.aborted).toBe(false);
  });
});

describe("wiring (AC-014a, AC-023)", () => {
  const base = { CALL_PROVIDER: "simulated", DATA_FILE: "/tmp/kolbi-test/tasks.json" };
  it("a server without keys has intent but no lookup", () => {
    expect(createContainer(loadConfig(base), new InMemoryTaskStore(), { ...quiet, error: () => {} } as never).lookup).toBeUndefined();
  });
  it("the lookup route defaults to openai:gpt-5-nano and drops gemini with a warning", () => {
    const warns: object[] = [];
    const log = { info: () => {}, warn: (obj: object) => warns.push(obj), error: () => {} } as never;
    expect(createContainer(loadConfig({ ...base, OPENAI_API_KEY: "sk-x" }), new InMemoryTaskStore(), log).lookup!.describe()).toEqual(["openai:gpt-5-nano"]);
    const config = loadConfig({ ...base, OPENAI_API_KEY: "sk-x", GEMINI_API_KEY: "g", ANTHROPIC_API_KEY: "a", AI_ROUTE_LOOKUP: "gemini:z,anthropic:x,openai:y" });
    expect(createContainer(config, new InMemoryTaskStore(), log).lookup!.describe()).toEqual(["anthropic:x", "openai:y"]);
    expect(warns).toContainEqual({ op: "lookup", dropped: 1 });
    expect(JSON.stringify(warns)).not.toContain("gemini:z");
  });
  it("the practice fake lookup is refused on a real-call server and wired on a simulated one", () => {
    expect(createContainer(loadConfig({ ...base, LOOKUP_PRACTICE_FAKE: "true" }), new InMemoryTaskStore(), quiet as never).lookup!.describe()).toEqual([
      "openai:practice-fake",
    ]);
    expect(() =>
      loadConfig({
        CALL_PROVIDER: "kat",
        KAT_API_KEY: "k",
        KAT_GROUP_ID: "g",
        KAT_FROM_NUMBER: "0212345678",
        KAT_WEBHOOK_SECRET: "whsec_x",
        PUBLIC_BASE_URL: "https://example.com",
        OPENAI_API_KEY: "sk",
        API_TOKEN: "t",
        LOOKUP_PRACTICE_FAKE: "true",
      }),
    ).toThrow(/LOOKUP_PRACTICE_FAKE is only allowed with simulated calls/);
  });
});
