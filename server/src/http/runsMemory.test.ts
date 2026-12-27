import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { FastifyInstance } from "fastify";
import { afterEach, describe, expect, it } from "vitest";
import { FakePlanner, plan, quietLog } from "../agent/__fixtures__/harness.js";
import { PRACTICE_ALLOWLIST } from "../agent/allowlist.js";
import { EvidenceStore } from "../agent/evidenceStore.js";
import { InMemoryRunStore } from "../agent/runStore.js";
import { RunService } from "../agent/runService.js";
import { HeuristicBrain } from "../brain/heuristicBrain.js";
import { EventBus } from "../events/eventBus.js";
import { SimulatedCallProvider } from "../providers/simulatedProvider.js";
import { CallService } from "../services/callService.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { buildApp } from "./app.js";

// SPEC-MEM-001 M1 design.md §3.1, §3.4 through POST /v1/runs (AC-019c, AC-020b).

let app: FastifyInstance | undefined;
let dir: string | undefined;
let runs: RunService | undefined;
let store: InMemoryRunStore | undefined;
afterEach(async () => {
  // A run that is still working would write evidence into the folder while it is being removed.
  if (runs && store) for (const run of store.listAll()) await runs.settled(run.id);
  runs?.stop();
  await app?.close();
  if (dir) rmSync(dir, { recursive: true, force: true });
  app = undefined;
  dir = undefined;
  runs = undefined;
  store = undefined;
});

async function setup(contextMemory: boolean) {
  const bus = new EventBus();
  const calls = new CallService(new InMemoryTaskStore(), bus, new HeuristicBrain(), new SimulatedCallProvider(1000), {
    maxConcurrentCalls: 2,
    maxCallsPerDay: 20,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger: quietLog,
  });
  dir = mkdtempSync(join(tmpdir(), "runs-mem-"));
  const planner = new FakePlanner(Array.from({ length: 6 }, () => ({ steps: [plan.search()] })));
  runs = new RunService({
    store: (store = new InMemoryRunStore()),
    evidence: new EvidenceStore(dir),
    planner,
    realCalls: false,
    allowlist: PRACTICE_ALLOWLIST,
    logger: quietLog,
  });
  app = await buildApp({
    config: { API_TOKEN: undefined, CORS_ORIGINS: undefined, provider: "simulated", llm: "openai" },
    calls,
    bus,
    runs,
    contextMemory,
    logger: false,
  });
  return { app, planner, runs };
}

const BODY = { text: "젠틀몬스터 선글라스 최저가 세일 찾아 줘", language: "ko" };
const CONTEXT = { history: [{ role: "run", text: "[할 일] 젠틀몬스터 선글라스 가격 비교 → A몰" }], carry: "선글라스 최저가 찾는 중" };
const NEW = { said: "최저가 세일로 찾아줘", context: CONTEXT, memory: [{ id: "m1", category: "places", text: "집 근처는 정자동" }] };

const post = (a: FastifyInstance, payload: object, key?: string) =>
  a.inject({ method: "POST", url: "/v1/runs", headers: key ? { "idempotency-key": key } : {}, payload });

describe("POST /v1/runs with the new fields", () => {
  it("feature on: said and memoryUsed are shown, context is not; the planner gets all three", async () => {
    const { app, planner } = await setup(true);
    const res = await post(app, { ...BODY, ...NEW });
    expect(res.statusCode).toBe(201);
    expect(res.json()).toMatchObject({ said: "최저가 세일로 찾아줘", memoryUsed: ["m1"] });
    expect(res.json()).not.toHaveProperty("context");
    expect(res.json()).not.toHaveProperty("memory");
    expect(planner.planCalls[0]).toMatchObject({ said: NEW.said, context: CONTEXT, memory: NEW.memory });
  });

  it("feature off: the new fields are ignored and the answer has today's shape (AC-019c)", async () => {
    const { app, planner } = await setup(false);
    const res = await post(app, { ...BODY, ...NEW });
    expect(res.statusCode).toBe(201);
    for (const key of ["said", "memoryUsed", "context", "memory"]) expect(res.json()).not.toHaveProperty(key);
    expect(Object.keys(planner.planCalls[0]!).sort()).toEqual(["kind", "language", "request", "sites", "tools"]);
  });

  it("same key: a different context is refused like any other body change today (409), the same body replays (AC-020b)", async () => {
    const { app } = await setup(true);
    const first = await post(app, { ...BODY, ...NEW }, "k-1");
    expect(first.statusCode).toBe(201);
    const same = await post(app, { ...BODY, ...NEW }, "k-1");
    expect(same.statusCode).toBe(200);
    expect(same.json().id).toBe(first.json().id);
    const other = await post(app, { ...BODY, ...NEW, context: { ...CONTEXT, carry: "다른 이야기" } }, "k-1");
    // acceptance.md says 422; today's /v1/runs answers 409 idempotency_key_reused (runService.ts createOnce). Kept as is.
    expect(other.statusCode).toBe(409);
    expect(other.json().error).toBe("idempotency_key_reused");
  });

  it("feature off: bodies that differ only in the new fields are the same request", async () => {
    const { app } = await setup(false);
    const first = await post(app, { ...BODY, ...NEW }, "k-2");
    const second = await post(app, { ...BODY, said: "다른 말" }, "k-2");
    expect(second.statusCode).toBe(200);
    expect(second.json().id).toBe(first.json().id);
  });
});
