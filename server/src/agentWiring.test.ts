import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { FakePlanner, captureLog, plan, quietLog } from "./agent/__fixtures__/harness.js";
import { JsonFileRunStore } from "./agent/runStore.js";
import { loadConfig } from "./config.js";
import { type Container, createContainer } from "./container.js";
import type { CallTask } from "./domain/types.js";
import type { ServerEvent } from "./events/eventBus.js";
import { buildApp } from "./http/app.js";
import { recoverAfterRestart } from "./startup.js";
import { InMemoryTaskStore, JsonFileTaskStore } from "./store/taskStore.js";

// SPEC-AGENT-001 M4 (REQ-020; AC-020b, AC-001c, AC-014b): how container.ts and the start path wire agent runs.

const TOKEN = "wiring-token";
const auth = { authorization: `Bearer ${TOKEN}` };
const KAT = {
  CALL_PROVIDER: "kat",
  KAT_API_KEY: "k",
  KAT_GROUP_ID: "g",
  KAT_FROM_NUMBER: "0212345678",
  KAT_WEBHOOK_SECRET: "whsec_x",
  PUBLIC_BASE_URL: "https://example.com",
  OPENAI_API_KEY: "sk-test",
  API_TOKEN: TOKEN,
};

let dir: string;
const opened: Container[] = [];
afterEach(() => {
  for (const c of opened.splice(0)) c.runs?.stop();
  if (dir) rmSync(dir, { recursive: true, force: true });
});

function container(env: Record<string, string>, agent: Parameters<typeof createContainer>[5] = {}, log = quietLog) {
  dir = mkdtempSync(join(tmpdir(), "agent-wiring-"));
  const config = loadConfig({ DATA_FILE: join(dir, "tasks.json"), API_TOKEN: TOKEN, ...env });
  const c = createContainer(config, new InMemoryTaskStore(), log as never, undefined, undefined, agent);
  opened.push(c);
  return { c, config };
}

async function appFor(c: Container, config: ReturnType<typeof loadConfig>) {
  return buildApp({ config, calls: c.calls, bus: c.bus, realCalls: c.realCalls, runs: c.runs, logger: false, providerRoutes: undefined });
}

async function surface(c: Container, config: ReturnType<typeof loadConfig>) {
  const app = await appFor(c, config);
  try {
    const features = (await app.inject({ method: "GET", url: "/v1/config", headers: auth })).json().features as string[];
    const list = await app.inject({ method: "GET", url: "/v1/runs", headers: auth });
    const create = await app.inject({ method: "POST", url: "/v1/runs", headers: auth, payload: { text: "일정 봐 줘" } });
    const messages: Record<string, unknown>[] = [];
    const ws = await app.injectWS("/v1/stream", { headers: auth }, {
      onInit: (socket) => socket.on("message", (data) => messages.push(JSON.parse(data.toString()) as Record<string, unknown>)),
    });
    for (let i = 0; i < 100 && messages.length === 0; i++) await new Promise((r) => setTimeout(r, 5));
    ws.terminate();
    return { features, list: list.statusCode, create: create.statusCode, createBody: create.json(), snapshot: Object.keys(messages[0] ?? {}).sort() };
  } finally {
    await app.close();
  }
}

describe("AGENT_RUNS_ENABLED ?? !realCalls (AC-020b)", () => {
  it("unset + simulated: on (routes answer, features list agent_runs, snapshot has runs)", async () => {
    const { c, config } = container({ CALL_PROVIDER: "simulated" });
    expect(c.agentRunsEnabled).toBe(true);
    expect(c.runs).toBeDefined();
    const s = await surface(c, config);
    expect(s.features).toContain("agent_runs");
    expect(s.list).toBe(200);
    // No key, so no agent route: the run ends failed(ai_unavailable); there is no rule planner (REQ-003).
    expect(s.create).toBe(201);
    await c.runs!.settled(s.createBody.id);
    expect(c.runs!.get("owner", s.createBody.id)).toMatchObject({ status: "failed", failureCode: "ai_unavailable" });
    expect(s.snapshot).toEqual(["runs", "tasks", "type"]);
  });

  it("explicit false + simulated: off (404, no feature, no runs key)", async () => {
    const { c, config } = container({ CALL_PROVIDER: "simulated", AGENT_RUNS_ENABLED: "false" });
    expect(c.agentRunsEnabled).toBe(false);
    expect(c.runs).toBeUndefined();
    const s = await surface(c, config);
    expect(s.features).not.toContain("agent_runs");
    expect(s.list).toBe(404);
    expect(s.create).toBe(404);
    expect(s.snapshot).toEqual(["tasks", "type"]);
  });

  it("unset + KAT: off (404, no feature, no runs key) and no warning", async () => {
    const log = captureLog();
    const { c, config } = container(KAT, {}, log.logger as never);
    expect(c.realCalls).toBe(true);
    expect(c.agentRunsEnabled).toBe(false);
    expect(c.runs).toBeUndefined();
    const s = await surface(c, config);
    expect(s.features).not.toContain("agent_runs");
    expect(s.list).toBe(404);
    expect(s.snapshot).toEqual(["tasks", "type"]);
    expect(log.lines.filter((l) => l.level === "warn")).toEqual([]);
  });

  it("explicit true + KAT: on, one warning line with setting values only, model tools are phone.call only (M-7)", async () => {
    const log = captureLog();
    const planner = new FakePlanner([{ steps: [plan.calendar()] }]);
    const { c } = container({ ...KAT, AGENT_RUNS_ENABLED: "true" }, { planner }, log.logger as never);
    expect(c.agentRunsEnabled).toBe(true);
    expect(c.runs).toBeDefined();
    const warns = log.lines.filter((l) => l.level === "warn");
    expect(warns).toHaveLength(1);
    expect(warns[0]!.obj).toEqual({ AGENT_RUNS_ENABLED: true, provider: "kat" });
    const run = await c.runs!.create("owner", { text: "010-2345-6789 에 전화해서 물어봐 줘" });
    expect(planner.planCalls[0]!.tools.slice().sort()).toEqual(["phone.call", "web.read", "web.search"]);
    // Off real-call servers' practice list: a real-call server starts with the empty server list.
    expect(planner.planCalls[0]!.sites).toEqual([]);
    // calendar.read is a fake tool, which a real-call server cannot plan.
    expect(c.runs!.get("owner", run.id)).toMatchObject({ status: "failed", failureCode: "plan_invalid" });
  });

  it("explicit true + simulated is on with the practice sites", async () => {
    const planner = new FakePlanner([{ steps: [plan.calendar()] }]);
    const { c } = container({ CALL_PROVIDER: "simulated", AGENT_RUNS_ENABLED: "true" }, { planner });
    await c.runs!.create("owner", { text: "일정 봐 줘" });
    expect(planner.planCalls[0]!.tools.length).toBeGreaterThan(1);
    expect(planner.planCalls[0]!.sites.map((s) => s.domain)).toContain("shop.example.test");
  });

  it("the agent route (AI_ROUTE_AGENT) is listed in aiRoutes for the start log and /v1/config clients", () => {
    const { c } = container({ CALL_PROVIDER: "simulated", OPENAI_API_KEY: "sk-x", ANTHROPIC_API_KEY: "a", AI_ROUTE_AGENT: "anthropic:m1,openai:m2" });
    expect(c.aiRoutes.agent).toEqual(["anthropic:m1", "openai:m2"]);
  });
});

describe("run events reach the bus as public runs (AC-020c)", () => {
  it("run.updated on the bus carries no internal fields and is a copy, run.deleted carries the id", async () => {
    const planner = new FakePlanner([{ steps: [plan.calendar()] }]);
    const { c } = container({ CALL_PROVIDER: "simulated" }, { planner });
    const events: ServerEvent[] = [];
    c.bus.subscribe((e) => events.push(e));
    const run = await c.runs!.create("owner", { text: "010-2345-6789 일정 봐 줘" });
    const updates = events.filter((e) => e.type === "run.updated");
    expect(updates.length).toBeGreaterThan(0);
    for (const e of updates) {
      if (e.type !== "run.updated") continue;
      expect(e.run).not.toHaveProperty("requestNumbers");
      expect(e.run).not.toHaveProperty("approvedFingerprints");
      expect(e.run).not.toHaveProperty("promptTags");
      expect(e.run).not.toBe(c.runs!.get("owner", run.id));
    }
    // Statuses as they were when published, not the live object's latest.
    expect(updates.map((e) => (e.type === "run.updated" ? e.run.status : ""))).toEqual(["planning", "awaiting_plan_approval"]);
    await c.runs!.delete("owner", run.id);
    expect(events.at(-1)).toEqual({ type: "run.deleted", userId: "owner", runId: run.id });
  });
});

describe("restart order (AC-001c through the start path)", () => {
  it("recoverAfterRestart runs CallService recovery first, then run recovery that cancels the run's waiting task", async () => {
    dir = mkdtempSync(join(tmpdir(), "agent-restart-"));
    const at = "2026-12-06T00:00:00.000Z";
    const task = (id: string): CallTask => ({
      id,
      version: 1,
      status: "awaiting_approval",
      autoStart: true,
      autoStartBlocked: { code: "too_many_active_calls", message: "m" },
      targetName: "x",
      phoneNumber: "+82211110000",
      goal: "g",
      language: "ko",
      requesterName: "r",
      transcript: [],
      approvals: [],
      provider: "simulated",
      createdAt: at,
      updatedAt: at,
      plan: { openingLine: "o", steps: [], questionsToAsk: [], approvalPoints: [], fallback: "f" },
    });
    const config = loadConfig({ CALL_PROVIDER: "simulated", DATA_FILE: join(dir, "tasks.json") });
    const tasks = await JsonFileTaskStore.open(config.DATA_FILE, { logger: quietLog as never });
    tasks.save(task("run-task"));
    tasks.save(task("other-task"));
    const runStore = await JsonFileRunStore.open(config.runsFile, { logger: quietLog as never });
    runStore.save({
      id: "b1111111-1111-4111-8111-111111111111",
      version: 1,
      planVersion: 1,
      status: "running",
      request: "x",
      language: "ko",
      steps: [
        {
          id: "s",
          index: 0,
          tool: "phone.call",
          args: { target: "x", goal: "g", numberSource: "request", numberRef: "request:1" },
          purpose: "p",
          proposedRisk: "R2",
          risk: "R2",
          riskReasons: ["ai", "tool", "recipient"],
          category: "general",
          status: "running",
          evidence: [],
          callTaskId: "run-task",
        },
      ],
      records: [],
      replans: 0,
      createdAt: at,
      updatedAt: at,
    });
    const c = createContainer(config, tasks, quietLog as never, undefined, undefined, { runStore });
    opened.push(c);
    const order: string[] = [];
    const recoverCalls = c.calls.recoverInterruptedTasks.bind(c.calls);
    const recoverRuns = c.runs!.recover.bind(c.runs!);
    await recoverAfterRestart({
      calls: { recoverInterruptedTasks: async () => (order.push("calls"), recoverCalls()) },
      runs: { recover: async () => (order.push("runs"), recoverRuns()) },
    });
    expect(order).toEqual(["calls", "runs"]);
    expect(c.runs!.get("owner", "b1111111-1111-4111-8111-111111111111")).toMatchObject({ status: "failed", failureCode: "interrupted" });
    expect(c.calls.get("owner", "run-task").status).toBe("canceled");
    expect(c.calls.get("owner", "other-task").status).toBe("awaiting_approval");
  });

  it("recoverAfterRestart without runs (feature off) only recovers calls", async () => {
    const order: string[] = [];
    await recoverAfterRestart({ calls: { recoverInterruptedTasks: async () => void order.push("calls") } });
    expect(order).toEqual(["calls"]);
  });
});

describe("SPEC-WEB-001 web wiring (REQ-017, AC-017b/c/e/f, AC-022e)", () => {
  it("simulated: features list agent_runs and web_read; one start line names the real tools and the fetch kind (values only)", async () => {
    const log = captureLog();
    const { c, config } = container({ CALL_PROVIDER: "simulated" }, {}, log.logger as never);
    expect(c.runs!.realTools()).toEqual(["phone.call", "web.read", "web.search"]);
    const s = await surface(c, config);
    expect(s.features).toEqual(expect.arrayContaining(["agent_runs", "web_read"]));
    await c.runs!.settled(s.createBody.id);
    const line = log.lines.find((l) => (l.obj as { realTools?: unknown }).realTools !== undefined);
    expect(line?.obj).toEqual({ realTools: ["phone.call", "web.read", "web.search"], webFetch: "real" });
  });

  it("KAT without AGENT_RUNS_ENABLED: no web_read feature (AC-022a)", async () => {
    const { c, config } = container(KAT);
    const s = await surface(c, config);
    expect(s.features).not.toContain("web_read");
  });

  it("KAT + WEB_FETCH_FAKE=true stops the start (AC-017c)", () => {
    expect(() => container({ ...KAT, WEB_FETCH_FAKE: "true" })).toThrow(/WEB_FETCH_FAKE is only allowed with simulated calls/);
  });

  it("WEB_FETCH_FAKE=true: a practice URL from the request reads the fake fetcher's injection page; a .test host off the list is url_blocked (AC-017e)", async () => {
    const log = captureLog();
    const planner = new FakePlanner([{ steps: [plan.read("[주소1]")] }, { steps: [plan.read("[주소1]")] }]);
    const { c } = container({ CALL_PROVIDER: "simulated", WEB_FETCH_FAKE: "true" }, { planner }, log.logger as never);
    expect(log.lines.find((l) => (l.obj as { webFetch?: string }).webFetch !== undefined)?.obj).toMatchObject({ webFetch: "fake" });
    const ok = await c.runs!.create("owner", { text: "https://inject.example.test/ 읽어 줘" });
    await c.runs!.settled(ok.id);
    expect(c.runs!.get("owner", ok.id).steps[0]).toMatchObject({ tool: "web.read", status: "done", sourceKind: "direct_read" });
    expect(planner.resultCalls[0]!.steps[0]!.output).toContain("hidden");
    const off = await c.runs!.create("owner", { text: "https://other.example.test/ 읽어 줘" });
    await c.runs!.settled(off.id);
    expect(c.runs!.get("owner", off.id)).toMatchObject({ status: "failed", failureCode: "url_blocked" });
  });

  it.each([
    ["simulated without WEB_FETCH_FAKE", { CALL_PROVIDER: "simulated" }],
    ["KAT with AGENT_RUNS_ENABLED", { ...KAT, AGENT_RUNS_ENABLED: "true" }],
  ])("%s: no practice route, so a practice host is url_blocked at the shape step (AC-017f)", async (_name, env) => {
    const planner = new FakePlanner([{ steps: [plan.read("[주소1]")] }]);
    const { c } = container(env as Record<string, string>, { planner });
    const run = await c.runs!.create("owner", { text: "https://shop.example.test/ 읽어 줘" });
    await c.runs!.settled(run.id);
    expect(c.runs!.get("owner", run.id)).toMatchObject({ status: "failed", failureCode: "url_blocked" });
  });
});

describe("practice web search (SPEC-WEB-001 screen check 1, finding 4)", () => {
  it("LOOKUP_PRACTICE_FAKE + WEB_FETCH_FAKE: web.search answers with practice-host pages, so the follow-up read of a result works", async () => {
    const planner = new FakePlanner([
      { steps: [plan.search("무선 이어폰 가격", { args: { query: "무선 이어폰 가격", site: "shop.example.test" }, replanAfter: true })] },
      { steps: [plan.read("[링크1]")] },
    ]);
    const { c } = container({ CALL_PROVIDER: "simulated", WEB_FETCH_FAKE: "true", LOOKUP_PRACTICE_FAKE: "true" }, { planner });
    const run = await c.runs!.create("owner", { text: "shop.example.test에서 무선 이어폰 가격 알아봐 줘" });
    await c.runs!.settled(run.id);
    const done = c.runs!.get("owner", run.id);
    expect(done.steps.map((s) => [s.tool, s.status])).toEqual([
      ["web.search", "done"],
      ["web.read", "done"],
    ]);
    const searched = planner.planCalls[1]!;
    const text = JSON.stringify(searched);
    expect(text).not.toContain("practice-clinic");
    expect(text).toContain("[링크1]");
    expect(done.steps[1]!.args.url).toMatch(/^https:\/\/shop\.example\.test\//);
    expect(done.status).toBe("completed");
  });

  it("the lookup practice answer stays the clinic answer", () => {
    const { c } = container({ CALL_PROVIDER: "simulated", WEB_FETCH_FAKE: "true", LOOKUP_PRACTICE_FAKE: "true" });
    expect(c.lookup!.describe()).toContain("openai:practice-fake");
  });
});
