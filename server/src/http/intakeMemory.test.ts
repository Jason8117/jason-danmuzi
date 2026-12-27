import type { FastifyInstance } from "fastify";
import { afterEach, describe, expect, it } from "vitest";
import { AiBrain } from "../brain/aiBrain.js";
import { ModelRouter } from "../brain/models/router.js";
import { taskRoute } from "../brain/models/routes.js";
import type { Completion, CompletionRequest, TextModel } from "../brain/models/types.js";
import { EventBus } from "../events/eventBus.js";
import type { CallProvider, CallSession } from "../providers/types.js";
import { CallService } from "../services/callService.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { buildApp } from "./app.js";

// SPEC-MEM-001 M1 design.md §3.1-3.3, §3.7, §3.8 through POST /v1/intake (AC-001c, AC-012, AC-015, AC-017, AC-019c).

const FIXED = new Date("2026-12-27T05:00:00Z");

class FakeProvider implements CallProvider {
  readonly name = "simulated";
  async start(_session: CallSession): Promise<void> {}
  async hangup(): Promise<void> {}
}

class FakeModel implements TextModel {
  readonly provider = "openai" as const;
  readonly model = "fake";
  readonly requests: CompletionRequest[] = [];
  constructor(private readonly answer: unknown) {}
  async completeJson(req: CompletionRequest): Promise<Completion<unknown>> {
    this.requests.push(req);
    return { ok: true, value: this.answer };
  }
}

const lines: string[] = [];
const record = (obj: unknown, msg?: unknown) => lines.push(JSON.stringify([obj, msg ?? null]));
const logger = { info: record, warn: record, error: record, debug: record };

let apps: FastifyInstance[] = [];
afterEach(async () => {
  await Promise.all(apps.map((app) => app.close()));
  apps = [];
  lines.length = 0;
});

async function appWith(answer: unknown, contextMemory: boolean) {
  const model = new FakeModel(answer);
  const brain = new AiBrain(new ModelRouter({ intake: taskRoute("intake", [model]) }, logger), logger, { clock: () => FIXED });
  const store = new InMemoryTaskStore();
  const calls = new CallService(store, new EventBus(), brain, new FakeProvider(), {
    maxConcurrentCalls: 5,
    maxCallsPerDay: 50,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger: logger as never,
    clock: () => FIXED,
  });
  const app = await buildApp({
    config: { API_TOKEN: undefined, CORS_ORIGINS: undefined, provider: "simulated", llm: "openai" },
    calls,
    bus: new EventBus(),
    contextMemory,
    logger: { stream: { write: (line: string) => lines.push(line) } as never },
  });
  apps.push(app);
  return { app, model, store };
}

const DRAFT = { targetName: null, goal: "찾기", conditions: [], context: null };
const RUN_LINE = { role: "run", text: "[할 일] 젠틀몬스터 선글라스 가격 비교 → A몰 · 129,000원" };

describe("POST /v1/intake with conversation context and memory", () => {
  it("feature off: the new fields are dropped before the brain, and no new keys come back (AC-019c)", async () => {
    const { app, model } = await appWith({ ...DRAFT, intent: "task", request: "x", carry: "y", memoryUsed: ["m1"] }, false);
    const res = await app.inject({
      method: "POST",
      url: "/v1/intake",
      payload: { text: "최저가로", conversation: true, carry: "비교 중", memory: [{ id: "m1", category: "places", text: "정자동" }], history: [RUN_LINE] },
    });
    expect(res.statusCode).toBe(200);
    const main = JSON.parse(model.requests[0]!.user.split("\n\n")[0]!) as Record<string, unknown>;
    expect(Object.keys(main)).toEqual(["language", "request", "now", "timezone"]);
    for (const key of ["request", "carry", "memoryUsed", "memoryCandidate", "placeSearchHold", "memoryRefused"]) expect(res.json()).not.toHaveProperty(key);
  });

  it("context only: request and carry come back, memory keys do not", async () => {
    const { app } = await appWith({ ...DRAFT, intent: "lookup", lookupQuery: "젠틀몬스터 선글라스 최저가 세일", request: "젠틀몬스터 선글라스 최저가 세일 찾아 줘", carry: "선글라스 최저가 찾는 중", memoryUsed: ["m1"] }, true);
    const body = (await app.inject({ method: "POST", url: "/v1/intake", payload: { text: "최저가 세일로 찾아줘", conversation: true, history: [RUN_LINE] } })).json();
    expect(body.intent).toBe("lookup");
    expect(body.request).toBe("젠틀몬스터 선글라스 최저가 세일 찾아 줘");
    expect(body.carry).toBe("선글라스 최저가 찾는 중");
    expect(body).not.toHaveProperty("memoryUsed");
    expect(body).not.toHaveProperty("memoryCandidate");
  });

  it("memory: a blocked lookup word is removed, the candidate passes its gate, nothing of the memory is logged (AC-015, AC-017)", async () => {
    const memory = [
      { id: "m1", category: "about_me", text: "MEMTRACE_7f3a 당뇨가 있음" },
      { id: "m2", category: "places", text: "집 근처는 정자동" },
    ];
    const { app, store } = await appWith(
      {
        ...DRAFT,
        intent: "lookup",
        lookupQuery: "당뇨 정자동 병원",
        memoryUsed: ["m1", "m2"],
        memoryCandidate: { kind: "noticed", category: "places", text: "병원은 정자동" },
      },
      true,
    );
    const body = (await app.inject({ method: "POST", url: "/v1/intake", payload: { text: "정자동 병원 찾아 줘", memory } })).json();
    expect(body.lookupQuery).toBeNull();
    expect(body.memoryUsed).toEqual(["m2"]);
    expect(body.memoryCandidate).toEqual({ kind: "noticed", category: "places", text: "병원은 정자동" });
    expect(body).not.toHaveProperty("request");
    expect(lines.join("\n")).not.toContain("MEMTRACE_7f3a");
    expect(lines.join("\n")).not.toContain("당뇨");
    expect(JSON.stringify(store.listByUser("owner"))).not.toContain("MEMTRACE_7f3a");
  });

  it("memory: a blocked call place gets placeSearchHold; a sensitive candidate is refused", async () => {
    const memory = [{ id: "v", category: "about_me", text: "채식을 함" }];
    const { app } = await appWith(
      {
        ...DRAFT,
        intent: "call",
        goal: "회식 장소 예약",
        placeQuery: "채식 식당",
        memoryCandidate: { kind: "told", category: "about_me", text: "비밀번호는 4821" },
      },
      true,
    );
    const body = (await app.inject({ method: "POST", url: "/v1/intake", payload: { text: "회식 장소 예약 전화해 줘", memory } })).json();
    expect(body.placeQuery).toBeNull();
    expect(body.placeSearchHold).toBe(true);
    expect(body.memoryCandidate).toBeNull();
    expect(body.memoryRefused).toBe("sensitive");
  });
});
