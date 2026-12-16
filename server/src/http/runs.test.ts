import { createHash } from "node:crypto";
import { existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { FastifyInstance } from "fastify";
import { afterEach, describe, expect, it, vi } from "vitest";
import { FakePlanner, plan, quietLog } from "../agent/__fixtures__/harness.js";
import { PLACEHOLDER_PNG, EvidenceStore } from "../agent/evidenceStore.js";
import { PRACTICE_ALLOWLIST } from "../agent/allowlist.js";
import { InMemoryRunStore } from "../agent/runStore.js";
import { RunService } from "../agent/runService.js";
import type { AgentRun } from "../agent/types.js";
import { HeuristicBrain } from "../brain/heuristicBrain.js";
import { EventBus } from "../events/eventBus.js";
import { SimulatedCallProvider } from "../providers/simulatedProvider.js";
import { CallService } from "../services/callService.js";
import { callStarterFor } from "../services/runCallStarter.js";
import { bridgeRunEvents } from "../services/runEvents.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { buildApp } from "./app.js";

// SPEC-AGENT-001 M4 (REQ-020; AC-020a, AC-020c, AC-006/AC-008 HTTP codes, AC-013, AC-014b): the /v1/runs contract.

const TOKEN = "test-token";
const auth = { authorization: `Bearer ${TOKEN}` };
const INTERNAL = ["approvedFingerprints", "requestNumbers", "promptTags"];

let app: FastifyInstance | undefined;
let cleanup: (() => void) | undefined;
afterEach(async () => {
  await app?.close();
  cleanup?.();
  app = undefined;
  cleanup = undefined;
});

async function setup(replies: unknown[] = []) {
  const bus = new EventBus();
  const calls = new CallService(new InMemoryTaskStore(), bus, new HeuristicBrain(), new SimulatedCallProvider(1000), {
    maxConcurrentCalls: 2,
    maxCallsPerDay: 20,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger: quietLog,
  });
  const evidenceDir = mkdtempSync(join(tmpdir(), "runs-http-"));
  const planner = new FakePlanner(replies);
  const runs = new RunService({
    store: new InMemoryRunStore(),
    evidence: new EvidenceStore(evidenceDir),
    planner,
    calls: callStarterFor(calls, bus),
    realCalls: false,
    allowlist: PRACTICE_ALLOWLIST,
    logger: quietLog,
    requesterName: "김민수",
  });
  const unbridge = bridgeRunEvents(runs, bus);
  app = await buildApp({
    config: { API_TOKEN: TOKEN, CORS_ORIGINS: undefined, provider: "simulated", llm: "heuristic" },
    calls,
    bus,
    runs,
    logger: false,
  });
  cleanup = () => {
    unbridge();
    runs.stop();
    rmSync(evidenceDir, { recursive: true, force: true });
  };
  return { app, runs, calls, bus, planner, evidenceDir };
}

const post = (a: FastifyInstance, url: string, payload?: unknown, headers: Record<string, string> = {}) =>
  a.inject({ method: "POST", url, headers: { ...auth, ...headers }, ...(payload !== undefined && { payload: payload as object }) });

function expectPublic(run: object) {
  for (const key of INTERNAL) expect(run, key).not.toHaveProperty(key);
}

/** Creates a run over HTTP and waits until its driver rests. */
async function createRun(ctx: { app: FastifyInstance; runs: RunService }, text = "이번 주 일정 보고 초안 써 줘") {
  const res = await post(ctx.app, "/v1/runs", { text });
  expect(res.statusCode).toBe(201);
  const run = res.json<AgentRun>();
  await ctx.runs.settled(run.id);
  return ctx.runs.get("owner", run.id);
}

async function toConfirm(ctx: { app: FastifyInstance; runs: RunService }, text?: string) {
  const run = await createRun(ctx, text);
  expect(run.status).toBe("awaiting_plan_approval");
  const approved = await post(ctx.app, `/v1/runs/${run.id}/approve-plan`, { version: run.planVersion });
  expect(approved.statusCode).toBe(200);
  await ctx.runs.settled(run.id);
  const waiting = ctx.runs.get("owner", run.id);
  expect(waiting.status).toBe("awaiting_confirm");
  const step = waiting.steps.find((s) => s.status === "awaiting_confirm")!;
  return { run: waiting, step, confirmId: step.confirm!.id };
}

describe("POST /v1/runs and reads (AC-020a)", () => {
  it("creates a planned run (201) without internal fields, lists it and reads it", async () => {
    const ctx = await setup([{ steps: [plan.calendar(), plan.draft()] }]);
    const res = await post(ctx.app, "/v1/runs", { text: "010-2345-6789 번호로 일정 보내기 전에 이번 주 일정 봐 줘" });
    expect(res.statusCode).toBe(201);
    const run = res.json<AgentRun>();
    expect(run.status).toBe("awaiting_plan_approval");
    expect(run.steps).toHaveLength(2);
    expectPublic(run);
    // The run does keep its request numbers and prompt tag inside the server.
    expect(ctx.runs.get("owner", run.id).requestNumbers).toHaveLength(1);
    expect(res.body).not.toContain("2345-6789");

    const list = await ctx.app.inject({ method: "GET", url: "/v1/runs", headers: auth });
    expect(list.statusCode).toBe(200);
    expect(list.json().runs.map((r: AgentRun) => r.id)).toEqual([run.id]);
    for (const r of list.json().runs) expectPublic(r);

    const one = await ctx.app.inject({ method: "GET", url: `/v1/runs/${run.id}`, headers: auth });
    expect(one.statusCode).toBe(200);
    expectPublic(one.json());
    expect((await ctx.app.inject({ method: "GET", url: "/v1/runs/00000000-0000-4000-8000-000000000000", headers: auth })).statusCode).toBe(404);
  });

  it("answers 400 for a bad body and 503 while shutting down", async () => {
    const ctx = await setup();
    for (const body of [{}, { text: "" }, { text: "   " }, { text: "가".repeat(501) }, { text: "일정", language: "fr" }, { text: 3 }]) {
      const res = await post(ctx.app, "/v1/runs", body);
      expect(res.statusCode, JSON.stringify(body)).toBe(400);
      expect(res.json().error).toBe("invalid_request");
    }
    expect(ctx.planner.planCalls).toHaveLength(0);
    ctx.runs.beginShutdown();
    const res = await post(ctx.app, "/v1/runs", { text: "일정 봐 줘" });
    expect(res.statusCode).toBe(503);
    expect(res.json().error).toBe("shutting_down");
  });

  it("an Idempotency-Key replays the same run (200) and refuses a different body with 409", async () => {
    const ctx = await setup([{ steps: [plan.calendar()] }, { steps: [plan.calendar()] }]);
    const key = { "idempotency-key": "run-key-1" };
    const first = await post(ctx.app, "/v1/runs", { text: "일정 봐 줘" }, key);
    expect(first.statusCode).toBe(201);
    const again = await post(ctx.app, "/v1/runs", { text: "일정 봐 줘" }, key);
    expect(again.statusCode).toBe(200);
    expect(again.headers["idempotent-replayed"]).toBe("true");
    expect(again.json().id).toBe(first.json().id);
    expectPublic(again.json());
    const other = await post(ctx.app, "/v1/runs", { text: "다른 일" }, key);
    expect(other.statusCode).toBe(409);
    expect(other.json().error).toBe("idempotency_key_reused");
    expect(ctx.planner.planCalls).toHaveLength(1);
    const badKey = await post(ctx.app, "/v1/runs", { text: "일정 봐 줘" }, { "idempotency-key": "has space" });
    expect(badKey.statusCode).toBe(400);
    expect(badKey.json().error).toBe("invalid_idempotency_key");
  });
});

describe("approve-plan (AC-006g HTTP)", () => {
  it("needs version (400), refuses another plan version with 409 plan_changed and the run, then starts", async () => {
    const ctx = await setup([{ steps: [plan.calendar(), plan.draft()] }]);
    const run = await createRun(ctx);
    const empty = await post(ctx.app, `/v1/runs/${run.id}/approve-plan`, {});
    expect(empty.statusCode).toBe(400);
    const noBody = await post(ctx.app, `/v1/runs/${run.id}/approve-plan`);
    expect(noBody.statusCode).toBe(400);
    const stale = await post(ctx.app, `/v1/runs/${run.id}/approve-plan`, { version: run.planVersion + 1 });
    expect(stale.statusCode).toBe(409);
    expect(stale.json().error).toBe("plan_changed");
    expect(stale.json().run.id).toBe(run.id);
    expect(stale.json().run.planVersion).toBe(run.planVersion);
    expectPublic(stale.json().run);

    const ok = await post(ctx.app, `/v1/runs/${run.id}/approve-plan`, { version: run.planVersion });
    expect(ok.statusCode).toBe(200);
    expect(ok.json().status).toBe("running");
    expectPublic(ok.json());
    await ctx.runs.settled(run.id);
    const twice = await post(ctx.app, `/v1/runs/${run.id}/approve-plan`, { version: run.planVersion });
    expect(twice.statusCode).toBe(409);
    expect(twice.json().error).toBe("invalid_state");
    expect((await post(ctx.app, "/v1/runs/00000000-0000-4000-8000-000000000000/approve-plan", { version: 1 })).statusCode).toBe(404);
  });
});

describe("step confirm (AC-006a~d HTTP)", () => {
  it("maps via_required, missing confirmId, ai_not_allowed and confirm_closed, then approves with a button", async () => {
    // An R2 send decided after a replanAfter read: [시작] does not approve it, so it waits for its own confirm (owner review 1).
    const ctx = await setup([{ steps: [plan.search("가격", { replanAfter: true }), plan.send("엄마", { dependsOn: [0] })] }, { steps: [plan.send()] }]);
    const { run, step, confirmId } = await toConfirm(ctx);
    const url = `/v1/runs/${run.id}/steps/${step.id}/confirm`;

    const noVia = await post(ctx.app, url, { confirmId, decision: "approve" });
    expect(noVia.statusCode).toBe(400);
    expect(noVia.json().error).toBe("via_required");
    const noId = await post(ctx.app, url, { decision: "approve", via: "button" });
    expect(noId.statusCode).toBe(400);
    expect(noId.json().error).toBe("invalid_request");
    const ai = await post(ctx.app, url, { confirmId, decision: "approve", via: "ai" });
    expect(ai.statusCode).toBe(400);
    expect(ai.json().error).toBe("ai_not_allowed");
    const wrongId = await post(ctx.app, url, { confirmId: "other", decision: "approve", via: "button" });
    expect(wrongId.statusCode).toBe(409);
    expect(wrongId.json().error).toBe("confirm_closed");
    const handoff = await post(ctx.app, url, { confirmId, decision: "handoff", via: "button", reason: "contact_not_found" });
    expect(handoff.statusCode).toBe(400);
    expect(ctx.runs.get("owner", run.id).steps[1]!.confirm!.status).toBe("pending");
    expect((await post(ctx.app, `/v1/runs/${run.id}/steps/nope/confirm`, { confirmId, decision: "approve", via: "button" })).statusCode).toBe(404);

    const ok = await post(ctx.app, url, { confirmId, decision: "approve", via: "spoken" });
    expect(ok.statusCode).toBe(200);
    expectPublic(ok.json());
    const closed = await post(ctx.app, url, { confirmId, decision: "approve", via: "button" });
    expect(closed.statusCode).toBe(409);
    expect(closed.json().error).toBe("confirm_closed");
  });

  it("keeps R3 to buttons (400 button_required) and lets ai decline", async () => {
    const ctx = await setup([{ steps: [plan.pay()] }]);
    const { run, step, confirmId } = await toConfirm(ctx);
    const url = `/v1/runs/${run.id}/steps/${step.id}/confirm`;
    const spoken = await post(ctx.app, url, { confirmId, decision: "approve", via: "spoken" });
    expect(spoken.statusCode).toBe(400);
    expect(spoken.json().error).toBe("button_required");
    const decline = await post(ctx.app, url, { confirmId, decision: "reject", via: "ai" });
    expect(decline.statusCode).toBe(200);
  });

  it("contact calls: number required, invalid_phone, handoff with a reason, then handoff-done", async () => {
    const ctx = await setup([{ steps: [plan.phone({ numberSource: "contact", contactQuery: "엄마" })] }]);
    const { run, step, confirmId } = await toConfirm(ctx, "엄마한테 전화해서 저녁 먹었는지 물어봐 줘");
    const url = `/v1/runs/${run.id}/steps/${step.id}/confirm`;
    expect(step.confirm!.call!.source).toBe("contact");

    const noNumber = await post(ctx.app, url, { confirmId, decision: "approve", via: "button" });
    expect(noNumber.statusCode).toBe(400);
    const badNumber = await post(ctx.app, url, { confirmId, decision: "approve", via: "button", contactNumber: "abc" });
    expect(badNumber.statusCode).toBe(400);
    expect(badNumber.json().error).toBe("invalid_phone");
    const noReason = await post(ctx.app, url, { confirmId, decision: "handoff", via: "button" });
    expect(noReason.statusCode).toBe(400);

    const notWaiting = await post(ctx.app, `/v1/runs/${run.id}/handoff-done`, {});
    expect(notWaiting.statusCode).toBe(409);
    expect(notWaiting.json().error).toBe("invalid_state");

    const handoff = await post(ctx.app, url, { confirmId, decision: "handoff", via: "button", reason: "contact_permission_denied" });
    expect(handoff.statusCode).toBe(200);
    expect(handoff.json().status).toBe("waiting_user");
    expect(handoff.json().steps[0].handoff.reason).toBe("contact_permission_denied");

    const done = await post(ctx.app, `/v1/runs/${run.id}/handoff-done`, {});
    expect(done.statusCode).toBe(200);
    expectPublic(done.json());
    expect((await post(ctx.app, "/v1/runs/00000000-0000-4000-8000-000000000000/handoff-done", {})).statusCode).toBe(404);
  });
});

describe("cancel, delete and evidence (AC-013, AC-014b)", () => {
  it("cancel returns the run, and a finished run as it is", async () => {
    const ctx = await setup([{ steps: [plan.calendar()] }]);
    const run = await createRun(ctx);
    const res = await post(ctx.app, `/v1/runs/${run.id}/cancel`, {});
    expect(res.statusCode).toBe(200);
    expect(res.json().status).toBe("canceled");
    expectPublic(res.json());
    const again = await post(ctx.app, `/v1/runs/${run.id}/cancel`);
    expect(again.statusCode).toBe(200);
    expect(again.json().status).toBe("canceled");
    expect((await post(ctx.app, "/v1/runs/00000000-0000-4000-8000-000000000000/cancel", {})).statusCode).toBe(404);
  });

  it("serves the evidence bytes with the recorded type, 404 for other runs, dot-dot and unknown ids", async () => {
    const ctx = await setup([{ steps: [plan.search()] }, { steps: [plan.search()] }]);
    const run = await createRun(ctx, "가격 알아봐 줘");
    expect(run.status).toBe("completed");
    const ref = run.steps[0]!.evidence[0]!;
    const res = await ctx.app.inject({ method: "GET", url: `/v1/runs/${run.id}/evidence/${ref.id}`, headers: auth });
    expect(res.statusCode).toBe(200);
    expect(res.headers["content-type"]).toBe("image/png");
    expect(res.rawPayload.equals(readFileSync(PLACEHOLDER_PNG))).toBe(true);
    expect(createHash("sha256").update(res.rawPayload).digest("hex")).toBe(ref.sha256);
    expect(res.rawPayload.length).toBe(ref.bytes);

    const other = await createRun(ctx, "가격 알아봐 줘");
    const cross = await ctx.app.inject({ method: "GET", url: `/v1/runs/${other.id}/evidence/${ref.id}`, headers: auth });
    expect(cross.statusCode).toBe(404);
    for (const bad of ["..%2F..%2Fpackage.json", "00000000-0000-4000-8000-000000000000", `..%2F${other.id}%2F${ref.id}`]) {
      const res404 = await ctx.app.inject({ method: "GET", url: `/v1/runs/${run.id}/evidence/${bad}`, headers: auth });
      expect(res404.statusCode, bad).toBe(404);
    }
    expect((await ctx.app.inject({ method: "GET", url: `/v1/runs/00000000-0000-4000-8000-000000000000/evidence/${ref.id}`, headers: auth })).statusCode).toBe(404);
  });

  it("DELETE answers 204, removes the run and its evidence folder and publishes run.deleted", async () => {
    const ctx = await setup([{ steps: [plan.search()] }]);
    const run = await createRun(ctx, "가격 알아봐 줘");
    expect(existsSync(join(ctx.evidenceDir, run.id))).toBe(true);
    const events: { type: string; runId?: string }[] = [];
    ctx.bus.subscribe((event) => events.push(event as { type: string }));
    const res = await ctx.app.inject({ method: "DELETE", url: `/v1/runs/${run.id}`, headers: auth });
    expect(res.statusCode).toBe(204);
    expect(existsSync(join(ctx.evidenceDir, run.id))).toBe(false);
    expect((await ctx.app.inject({ method: "GET", url: `/v1/runs/${run.id}`, headers: auth })).statusCode).toBe(404);
    expect(events).toContainEqual({ type: "run.deleted", userId: "owner", runId: run.id });
    expect((await ctx.app.inject({ method: "DELETE", url: `/v1/runs/${run.id}`, headers: auth })).statusCode).toBe(404);
  });

  it("DELETE cancels a run that is still going first", async () => {
    const ctx = await setup([{ steps: [plan.calendar()] }]);
    const run = await createRun(ctx);
    expect(run.status).toBe("awaiting_plan_approval");
    expect((await ctx.app.inject({ method: "DELETE", url: `/v1/runs/${run.id}`, headers: auth })).statusCode).toBe(204);
    expect(ctx.runs.list("owner")).toHaveLength(0);
  });

  it("every run route needs the token", async () => {
    const ctx = await setup();
    expect((await ctx.app.inject({ method: "GET", url: "/v1/runs" })).statusCode).toBe(401);
    expect((await ctx.app.inject({ method: "POST", url: "/v1/runs", payload: { text: "x" } })).statusCode).toBe(401);
  });
});

describe("features and the stream (AC-020b, AC-020c)", () => {
  it("lists agent_runs only when the run service is wired", async () => {
    const ctx = await setup();
    const features = (await ctx.app.inject({ method: "GET", url: "/v1/config", headers: auth })).json().features as string[];
    expect(features).toContain("agent_runs");
  });

  it("the snapshot carries runs and run.updated carries public runs; task events keep their shape", async () => {
    const ctx = await setup([{ steps: [plan.calendar()] }, { steps: [plan.calendar()] }]);
    const before = await createRun(ctx, "010-2345-6789 일정 봐 줘");
    const messages: Record<string, unknown>[] = [];
    const ws = await ctx.app.injectWS("/v1/stream", { headers: auth }, {
      onInit: (socket) => socket.on("message", (data) => messages.push(JSON.parse(data.toString()) as Record<string, unknown>)),
    });
    await vi.waitFor(() => expect(messages.length).toBeGreaterThan(0));
    const snapshot = messages[0]!;
    expect(Object.keys(snapshot).sort()).toEqual(["runs", "tasks", "type"]);
    const snapRuns = snapshot.runs as AgentRun[];
    expect(snapRuns.map((r) => r.id)).toEqual([before.id]);
    for (const r of snapRuns) expectPublic(r);

    await post(ctx.app, "/v1/runs", { text: "010-3456-7890 일정 봐 줘" });
    await post(ctx.app, "/v1/tasks", { targetName: "라 파스타", phoneNumber: "010-1234-5678", goal: "영업시간 문의", requesterName: "김민수" }, { "idempotency-key": "task-key-1" });
    await vi.waitFor(() => {
      expect(messages.some((m) => m.type === "run.updated")).toBe(true);
      expect(messages.some((m) => m.type === "task.updated")).toBe(true);
    });
    ws.terminate();
    const runEvents = messages.filter((m) => m.type === "run.updated");
    for (const event of runEvents) {
      expect(Object.keys(event).sort()).toEqual(["run", "type"]);
      expectPublic(event.run as object);
    }
    expect(JSON.stringify(runEvents)).not.toContain("3456-7890");
    for (const event of messages.filter((m) => m.type === "task.updated")) {
      expect(Object.keys(event).sort()).toEqual(["task", "type"]);
      expect(event.task).not.toHaveProperty("idempotencyKey");
      expect(event.task).not.toHaveProperty("requestFingerprint");
    }
  });
});
