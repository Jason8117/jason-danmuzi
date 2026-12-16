import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { FastifyInstance } from "fastify";
import { afterEach, describe, expect, it, vi } from "vitest";
import { FakePlanner, plan, quietLog } from "../agent/__fixtures__/harness.js";
import { JsonFileRunStore } from "../agent/runStore.js";
import { loadConfig } from "../config.js";
import { createContainer } from "../container.js";
import { JsonFileRoutineStore } from "../routines/routineStore.js";
import { JsonFileTaskStore } from "../store/taskStore.js";
import { buildApp } from "./app.js";

// SPEC-AUTH-001 AC-014 a (REQ-014): a static server started on files written before records had an owner answers the
// very bytes it answered before the change. `staticGolden.json` was recorded on the code before records had owners
// (UPDATE_STATIC_GOLDEN=1 rewrites it; do that only when a response is meant to change).

const ids = vi.hoisted(() => ({ next: 0 }));
vi.mock("node:crypto", async (original) => ({
  ...(await original<typeof import("node:crypto")>()),
  randomUUID: () => `00000000-0000-4000-8000-${String(++ids.next).padStart(12, "0")}`,
}));

const GOLDEN = new URL("./__fixtures__/staticGolden.json", import.meta.url);
const TOKEN = "golden-token";
const auth = { authorization: `Bearer ${TOKEN}` };
const AT = "2026-12-02T01:00:00.000Z";
const DONE = "a0000000-0000-4000-8000-000000000001";
const WAITING = "a0000000-0000-4000-8000-000000000002";
const RUN_DONE = "b0000000-0000-4000-8000-000000000001";
const RUN_WAITING = "b0000000-0000-4000-8000-000000000002";
const ROUTINE = "c0000000-0000-4000-8000-000000000001";
const MISSING = "d0000000-0000-4000-8000-000000000001";

const PLAN = { openingLine: "안녕하세요, AI 비서입니다.", steps: ["문의"], questionsToAsk: ["몇 시까지 하나요?"], approvalPoints: [], fallback: "마무리" };
const task = { version: 3, goal: "영업시간 문의", language: "ko", requesterName: "김민수", transcript: [], approvals: [], provider: "simulated", updatedAt: AT };
const TASKS = [
  {
    ...task,
    id: DONE,
    status: "completed",
    targetName: "라 파스타",
    phoneNumber: "+8221110000",
    plan: PLAN,
    transcript: [{ id: "t1", speaker: "callee", text: "네, 라 파스타입니다.", at: AT }],
    outcome: { result: "success", summary: "10시까지 해요", keyFacts: [], followUps: [] },
    createdAt: "2026-12-01T01:00:00.000Z",
    startedAt: "2026-12-01T01:00:01.000Z",
    connectedAt: "2026-12-01T01:00:02.000Z",
    endedAt: "2026-12-01T01:01:00.000Z",
    idempotencyKey: "old-key",
    requestFingerprint: "f",
    promptTags: { plan: "plan@1#abcdef12" },
  },
  { ...task, id: WAITING, status: "awaiting_approval", targetName: "OO치과", phoneNumber: "+8221110001", plan: PLAN, createdAt: "2026-12-01T02:00:00.000Z" },
];
const run = { version: 4, planVersion: 1, language: "ko", records: [], replans: 0, updatedAt: AT };
const step = { id: "s1", index: 0, tool: "calendar.read", args: { range: "이번 주" }, purpose: "내 일정 보기", proposedRisk: "R1", risk: "R1", riskReasons: ["tool"], category: "general", evidence: [] };
const RUNS = [
  {
    ...run,
    id: RUN_DONE,
    status: "completed",
    request: "[주소1] 읽어 줘",
    steps: [{ ...step, status: "done" }],
    result: { outcome: "success", summary: "[주소1]에서 확인했어요", doneSteps: ["s1"], followUps: [] },
    createdAt: "2026-12-01T01:00:00.000Z",
    endedAt: "2026-12-01T01:01:00.000Z",
    requestNumbers: ["+8221110000"],
    sourceNames: { "[주소1]": "shop.example.test/a" },
    promptTags: { plan: "agent-plan@1#abcdef12" },
  },
  { ...run, id: RUN_WAITING, status: "awaiting_plan_approval", request: "일정 봐 줘", steps: [{ ...step, status: "pending" }], createdAt: "2026-12-01T02:00:00.000Z" },
];
const ROUTINES = [
  { id: ROUTINE, kind: "reminder", title: "출석", schedule: { freq: "daily", time: "21:00", tz: "Asia/Seoul" }, openUrl: null, enabled: true, createdAt: AT, updatedAt: AT, version: 1 },
];

let dir: string | undefined;
let stop: (() => Promise<void>) | undefined;
afterEach(async () => {
  await stop?.();
  stop = undefined;
  vi.useRealTimers();
  if (dir) rmSync(dir, { recursive: true, force: true });
});

async function start() {
  dir = mkdtempSync(join(tmpdir(), "static-golden-"));
  writeFileSync(join(dir, "tasks.json"), JSON.stringify(TASKS));
  writeFileSync(join(dir, "runs.json"), JSON.stringify(RUNS));
  writeFileSync(join(dir, "routines.json"), JSON.stringify(ROUTINES));
  const config = loadConfig({ DATA_FILE: join(dir, "tasks.json"), API_TOKEN: TOKEN, CALL_PROVIDER: "simulated", SIMULATION_SPEED: "1000", LOOKUP_PRACTICE_FAKE: "true" });
  const logger = quietLog as never;
  const tasks = await JsonFileTaskStore.open(config.DATA_FILE, { logger });
  const routineStore = await JsonFileRoutineStore.open(config.routinesFile, { logger });
  const runStore = await JsonFileRunStore.open(config.runsFile, { logger });
  const planner = new FakePlanner([{ steps: [plan.calendar(), plan.draft()] }, { steps: [plan.calendar()] }]);
  const c = createContainer(config, tasks, logger, routineStore, undefined, { runStore, planner });
  const app = await buildApp({ config, ...c, logger: false });
  stop = async () => {
    c.runs?.stop();
    await app.close();
    await tasks.finalFlush();
    await runStore.flush();
  };
  await app.ready();
  return { app, runs: c.runs! };
}

type Method = "GET" | "POST" | "DELETE";

async function record(app: FastifyInstance, settled: (id: string) => Promise<void>) {
  const log: { request: string; status: number; type?: string; replayed?: string; body: string }[] = [];
  const stream: string[] = [];
  const ws = await app.injectWS("/v1/stream", { headers: auth }, { onInit: (socket) => socket.on("message", (data) => stream.push(data.toString())) });
  const call = async (method: Method, url: string, payload?: object, headers: Record<string, string> = {}) => {
    const res = await app.inject({ method, url, headers: { ...auth, ...headers }, ...(payload && { payload }) });
    const type = res.headers["content-type"];
    const replayed = res.headers["idempotent-replayed"];
    log.push({ request: `${method} ${url}`, status: res.statusCode, ...(type && { type: String(type) }), ...(replayed && { replayed: String(replayed) }), body: res.body });
    return res;
  };

  log.push({ request: "GET /v1/tasks (no token)", status: 401, body: (await app.inject({ method: "GET", url: "/v1/tasks" })).body });
  for (const url of ["/v1/tasks", `/v1/tasks/${DONE}`, "/v1/runs", `/v1/runs/${RUN_DONE}`, "/v1/routines", "/v1/config", "/v1/none"]) await call("GET", url);
  for (const url of [`/v1/tasks/${MISSING}`, `/v1/runs/${MISSING}`, `/v1/runs/${MISSING}/evidence/${MISSING}`]) await call("GET", url);
  for (const url of [`/v1/tasks/${MISSING}`, `/v1/runs/${MISSING}`, `/v1/routines/${MISSING}`]) await call("DELETE", url);

  const made = (await call("POST", "/v1/routines", { title: "운동", schedule: { freq: "weekly", time: "07:30", weekdays: [1, 3] } })).json<{ id: string }>();
  await call("POST", `/v1/routines/${ROUTINE}`, { title: "출석 확인" });
  await call("POST", `/v1/routines/${ROUTINE}/pause`);
  await call("POST", `/v1/routines/${ROUTINE}/resume`);
  await call("DELETE", `/v1/routines/${made.id}`);

  await call("POST", "/v1/intake", { text: "라 파스타에 전화해서 영업시간 물어봐 줘" });
  await call("POST", "/v1/lookup", { query: "근처 치과", kind: "lookup" });
  await call("POST", "/v1/places/search", { query: "치과" });

  const body = { targetName: "라 파스타", phoneNumber: "010-1234-5678", goal: "영업시간 문의", requesterName: "김민수" };
  const scheduled = { ...body, callAt: "2026-12-03T10:00:00+09:00" };
  const first = (await call("POST", "/v1/tasks", scheduled, { "idempotency-key": "k-1" })).json<{ id: string }>();
  await call("POST", "/v1/tasks", scheduled, { "idempotency-key": "k-1" });
  await call("POST", "/v1/tasks", body, { "idempotency-key": "k-1" });
  await call("POST", `/v1/tasks/${first.id}/reschedule`, { callAt: "2026-12-04T10:00:00+09:00" });
  await call("POST", `/v1/tasks/${first.id}/cancel`);
  await call("DELETE", `/v1/tasks/${first.id}`);
  await call("POST", `/v1/tasks/${DONE}/guidance`, { text: "주차도 물어봐 줘" });
  await call("POST", `/v1/tasks/${WAITING}/approvals/${MISSING}`, { decision: "approve" });

  await call("POST", `/v1/tasks/${WAITING}/approve-plan`, {});
  const finished = () => stream.some((line) => line.startsWith('{"type":"task.updated"') && line.includes(`"id":"${WAITING}"`) && line.includes('"status":"completed"'));
  // Not vi.waitFor: with a fake Date it would move the clock, and the recorded times with it.
  for (let i = 0; i < 400 && !finished(); i++) await new Promise((resolve) => setTimeout(resolve, 5));
  expect(finished(), stream.at(-1)).toBe(true);
  await call("GET", `/v1/tasks/${WAITING}`);

  const asked = { text: "이번 주 일정 보고 초안 써 줘" };
  const planned = (await call("POST", "/v1/runs", asked, { "idempotency-key": "r-1" })).json<{ id: string }>();
  await call("POST", "/v1/runs", asked, { "idempotency-key": "r-1" });
  await call("POST", "/v1/runs", { text: "다른 부탁" }, { "idempotency-key": "r-1" });
  await call("POST", `/v1/runs/${planned.id}/approve-plan`, { version: 9 });
  await call("POST", `/v1/runs/${RUN_WAITING}/cancel`);
  await call("POST", `/v1/runs/${planned.id}/handoff-done`);
  await call("POST", `/v1/runs/${planned.id}/steps/${MISSING}/confirm`, { via: "button" });
  await call("POST", `/v1/runs/${planned.id}/approve-plan`, { version: 1 });
  await settled(planned.id);
  await call("GET", `/v1/runs/${planned.id}`);
  await call("DELETE", `/v1/runs/${RUN_DONE}`);
  await call("GET", "/v1/tasks");
  await call("GET", "/v1/runs");
  await call("GET", "/v1/routines");
  await new Promise((resolve) => setTimeout(resolve, 20));
  ws.terminate();
  return { responses: log, stream };
}

describe("a static server on ownerless files (SPEC-AUTH-001 AC-014 a)", () => {
  it("answers and streams the same bytes as before records had owners", async () => {
    vi.useFakeTimers({ toFake: ["Date"], now: new Date("2026-12-02T03:00:00.000Z") });
    ids.next = 0;
    const { app, runs } = await start();
    const now = await record(app, (id) => runs.settled(id));
    if (process.env.UPDATE_STATIC_GOLDEN === "1") writeFileSync(GOLDEN, `${JSON.stringify(now, null, 2)}\n`);
    expect(existsSync(GOLDEN)).toBe(true);
    const before = JSON.parse(readFileSync(GOLDEN, "utf8")) as typeof now;
    expect(now.responses).toEqual(before.responses);
    expect(now.stream).toEqual(before.stream);
    expect(JSON.stringify(now)).not.toContain("userId");
  });
});
