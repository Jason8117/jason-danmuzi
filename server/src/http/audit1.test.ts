import type { FastifyInstance } from "fastify";
import { afterEach, describe, expect, it } from "vitest";
import { AiBrain } from "../brain/aiBrain.js";
import { LookupService } from "../brain/models/lookupService.js";
import { ModelRouter } from "../brain/models/router.js";
import { taskRoute } from "../brain/models/routes.js";
import type { SearchModel, SearchRequest, SearchResult } from "../brain/models/search.js";
import type { Completion, CompletionRequest, TextModel } from "../brain/models/types.js";
import { loadConfig } from "../config.js";
import { createContainer } from "../container.js";
import { EventBus } from "../events/eventBus.js";
import type { CallProvider } from "../providers/types.js";
import { CallService } from "../services/callService.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { buildApp } from "./app.js";

// SPEC-INTENT-001 sync audit 1: S1 (no person name reaches search), S3 (lookup budget from config), N2 (notice
// without the organize step).

const quiet = { warn: () => {}, info: () => {} };

class Provider implements CallProvider {
  readonly name = "simulated";
  async start(): Promise<void> {}
  async hangup(): Promise<void> {}
}

class FakeModel implements TextModel {
  readonly provider = "openai" as const;
  readonly model = "fake";
  constructor(private readonly answer: unknown | "fail") {}
  async completeJson(_req: CompletionRequest): Promise<Completion<unknown>> {
    return this.answer === "fail" ? { ok: false, reason: "invalid_json" } : { ok: true, value: this.answer };
  }
}

class RecordingSearch implements SearchModel {
  readonly provider = "openai" as const;
  readonly model = "rec";
  readonly requests: SearchRequest[] = [];
  constructor(private readonly text = "답이에요.") {}
  async search(req: SearchRequest): Promise<SearchResult> {
    this.requests.push(req);
    return { ok: true, text: this.text, citations: [{ url: "https://a.example", title: "A" }], searchCount: 1 };
  }
}

let apps: FastifyInstance[] = [];
afterEach(async () => {
  await Promise.all(apps.map((app) => app.close()));
  apps = [];
});

async function appWith(intakeAnswer: unknown, lookup?: LookupService) {
  const router = new ModelRouter({ intake: taskRoute("intake", [new FakeModel(intakeAnswer)]) }, quiet);
  const calls = new CallService(new InMemoryTaskStore(), new EventBus(), new AiBrain(router, quiet), new Provider(), {
    maxConcurrentCalls: 1,
    maxCallsPerDay: 5,
    approvalTimeoutMs: 1000,
    maxCallDurationMs: 1000,
    logger: { info: () => {}, warn: () => {}, error: () => {} },
  });
  const app = await buildApp({
    config: { API_TOKEN: undefined, CORS_ORIGINS: undefined, provider: "simulated", llm: "openai" },
    calls,
    bus: new EventBus(),
    logger: false,
    ...(lookup && { lookup }),
  });
  apps.push(app);
  return app;
}

const BASE = { targetName: null, goal: "알아보기", conditions: [], context: null };
const tasks = [{ id: "t1", name: "김민수", kind: "person", status: "scheduled" }];

describe("S1: a person's name never goes to search", () => {
  it("/v1/intake replaces the name in lookupQuery with a placeholder", async () => {
    const app = await appWith({ ...BASE, intent: "lookup", intentConfidence: 0.9, lookupQuery: "김민수 씨 다니는 병원" });
    const body = (await app.inject({ method: "POST", url: "/v1/intake", payload: { text: "김민수 씨 다니는 병원 어디야 알아봐 줘", tasks } })).json();
    expect(body.lookupQuery).toBe("그분 씨 다니는 병원");
    expect(body.lookupQueryDropped).toBeNull();
    const spaced = await appWith({ ...BASE, intent: "lookup", intentConfidence: 0.9, lookupQuery: "김 민수 생일 선물 추천" });
    const other = (await spaced.inject({ method: "POST", url: "/v1/intake", payload: { text: "선물 알려줘", tasks } })).json();
    expect(other.lookupQuery).toBe("그분 생일 선물 추천");
  });

  it("/v1/intake drops a query it cannot clean and says why", async () => {
    // nothing is left to search once the name is taken out
    const app = await appWith({ ...BASE, intent: "lookup", intentConfidence: 0.9, lookupQuery: "김 민수" });
    const body = (await app.inject({ method: "POST", url: "/v1/intake", payload: { text: "그 사람 선물 알려줘", tasks } })).json();
    expect(body.lookupQuery).toBeNull();
    expect(body.lookupQueryDropped).toBe("person_name");
  });

  it("/v1/lookup masks the person names the app sends before the search", async () => {
    const search = new RecordingSearch();
    const lookup = new LookupService([{ search, organize: new FakeModel({ answer: "답" }) }], { dailyLimit: 5, log: quiet });
    const app = await appWith(BASE, lookup);
    const res = await app.inject({
      method: "POST",
      url: "/v1/lookup",
      payload: { query: "김민수 씨 다니는 병원 010-1234-5678", kind: "lookup", personNames: ["김민수", "김 민수", 3] },
    });
    expect(res.statusCode).toBe(200);
    const sent = JSON.stringify(search.requests[0]!.query);
    expect(sent).not.toMatch(/김민수|김 민수|1234-5678/);
    expect(search.requests[0]!.query).toBe("그분 씨 다니는 병원 [전화번호]");
  });
});

describe("S3: AI_TIMEOUT_LOOKUP_MS sets the lookup budget, never above 40 s", () => {
  const base = { CALL_PROVIDER: "simulated", DATA_FILE: "/tmp/kolbi-test/tasks.json", OPENAI_API_KEY: "sk-x" };
  it("uses the value and caps it", () => {
    const quietLog = { ...quiet, error: () => {} } as never;
    expect(createContainer(loadConfig({ ...base, AI_TIMEOUT_LOOKUP_MS: "15000" }), new InMemoryTaskStore(), quietLog).lookup!.budget()).toBe(15_000);
    expect(createContainer(loadConfig({ ...base, AI_TIMEOUT_LOOKUP_MS: "90000" }), new InMemoryTaskStore(), quietLog).lookup!.budget()).toBe(40_000);
    expect(createContainer(loadConfig(base), new InMemoryTaskStore(), quietLog).lookup!.budget()).toBe(40_000);
  });
});

describe("N2: the notice holds when the organize step fails", () => {
  it("takes the search step's field line", async () => {
    const search = new RecordingSearch("라미네이트는 치아를 조금 깎아요.\nFIELD: medical");
    const lookup = new LookupService([{ search, organize: new FakeModel("fail") }], { dailyLimit: 5, log: quiet });
    const result = await lookup.lookup({ query: "라미네이트 부작용", kind: "lookup" });
    expect(result.notice).toBe("medical");
    expect(result.answer).not.toContain("FIELD");
  });
});
