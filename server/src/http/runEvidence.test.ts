import { existsSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { FastifyInstance } from "fastify";
import { afterEach, describe, expect, it } from "vitest";
import { FakePlanner, RecordingTool, plan, quietLog } from "../agent/__fixtures__/harness.js";
import { PRACTICE_ALLOWLIST } from "../agent/allowlist.js";
import { EvidenceStore } from "../agent/evidenceStore.js";
import { InMemoryRunStore } from "../agent/runStore.js";
import { RunService } from "../agent/runService.js";
import type { AgentRun } from "../agent/types.js";
import { HeuristicBrain } from "../brain/heuristicBrain.js";
import { EventBus } from "../events/eventBus.js";
import { SimulatedCallProvider } from "../providers/simulatedProvider.js";
import { CallService } from "../services/callService.js";
import { callStarterFor } from "../services/runCallStarter.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { buildApp } from "./app.js";

// SPEC-WEB-001 REQ-014, AC-014b and AC-014d: text evidence written through the runner's EvidenceWriter is served as
// text/plain; charset=utf-8 with nosniff (image evidence gets nosniff too), 404 for another run, and deleted with
// its run. The web.read here is a recording stand-in that writes one text evidence; the real adapter lands in M3.

const TOKEN = "test-token";
const auth = { authorization: `Bearer ${TOKEN}` };

let app: FastifyInstance | undefined;
let dir: string | undefined;
let runs: RunService | undefined;
afterEach(async () => {
  await app?.close();
  runs?.stop();
  if (dir) rmSync(dir, { recursive: true, force: true });
  app = undefined;
  dir = undefined;
  runs = undefined;
});

async function setup(replies: unknown[]) {
  const bus = new EventBus();
  const calls = new CallService(new InMemoryTaskStore(), bus, new HeuristicBrain(), new SimulatedCallProvider(1000), {
    maxConcurrentCalls: 2,
    maxCallsPerDay: 20,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger: quietLog,
  });
  dir = mkdtempSync(join(tmpdir(), "run-evidence-"));
  const textRead = new RecordingTool("web.search", async (_step, ctx) => ({
    ok: true,
    text: "[page] 본문",
    recordText: "읽음: shop.example.test/item",
    evidence: [await ctx.evidence.text("<script>alert(1)</script> 010-1234-5678", { where: "shop.example.test/item", fetchedAt: "2026-12-09T01:00:00.000Z", status: 200 })],
  }));
  runs = new RunService({
    store: new InMemoryRunStore(),
    evidence: new EvidenceStore(dir),
    planner: new FakePlanner(replies),
    calls: callStarterFor(calls, bus),
    realCalls: false,
    allowlist: PRACTICE_ALLOWLIST,
    logger: quietLog,
    tools: { "web.search": textRead },
  });
  app = await buildApp({ config: { API_TOKEN: TOKEN, CORS_ORIGINS: undefined, provider: "simulated", llm: "heuristic" }, calls, bus, runs, logger: false });
  return { app, runs };
}

async function createRun(ctx: { app: FastifyInstance; runs: RunService }): Promise<AgentRun> {
  const res = await ctx.app.inject({ method: "POST", url: "/v1/runs", headers: auth, payload: { text: "가격 알아봐 줘" } });
  expect(res.statusCode).toBe(201);
  await ctx.runs.settled(res.json<AgentRun>().id);
  return ctx.runs.get("owner", res.json<AgentRun>().id);
}

describe("text evidence over HTTP (AC-014b, d)", () => {
  it("serves text evidence as text/plain; charset=utf-8 with nosniff; another run's id is 404", async () => {
    const ctx = await setup([{ steps: [plan.search()] }, { steps: [plan.calendar()] }]);
    const run = await createRun(ctx);
    expect(run.status).toBe("completed");
    const step = run.steps[0]!;
    expect(step.output?.summary).toBe("읽음: shop.example.test/item");
    const ref = step.evidence[0]!;
    expect(ref).toMatchObject({ kind: "text", mime: "text/plain" });
    const res = await ctx.app.inject({ method: "GET", url: `/v1/runs/${run.id}/evidence/${ref.id}`, headers: auth });
    expect(res.statusCode).toBe(200);
    expect(res.headers["content-type"]).toBe("text/plain; charset=utf-8");
    expect(res.headers["x-content-type-options"]).toBe("nosniff");
    expect(res.body).toContain("url: shop.example.test/item");
    expect(res.body).toContain("[전화번호]");
    expect(res.body).not.toContain("010-1234-5678");

    const waiting = await createRun(ctx);
    expect(waiting.status).toBe("awaiting_plan_approval");
    const approved = await ctx.app.inject({ method: "POST", url: `/v1/runs/${waiting.id}/approve-plan`, headers: auth, payload: { version: waiting.planVersion } });
    expect(approved.statusCode).toBe(200);
    await ctx.runs.settled(waiting.id);
    const other = ctx.runs.get("owner", waiting.id);
    expect((await ctx.app.inject({ method: "GET", url: `/v1/runs/${other.id}/evidence/${ref.id}`, headers: auth })).statusCode).toBe(404);
    const image = other.steps[0]!.evidence[0]!;
    const png = await ctx.app.inject({ method: "GET", url: `/v1/runs/${other.id}/evidence/${image.id}`, headers: auth });
    expect(png.headers["content-type"]).toBe("image/png");
    expect(png.headers["x-content-type-options"]).toBe("nosniff");
  });

  it("deleting the run removes its text evidence", async () => {
    const ctx = await setup([{ steps: [plan.search()] }]);
    const run = await createRun(ctx);
    const file = join(dir!, run.id, `${run.steps[0]!.evidence[0]!.id}.txt`);
    expect(existsSync(file)).toBe(true);
    expect((await ctx.app.inject({ method: "DELETE", url: `/v1/runs/${run.id}`, headers: auth })).statusCode).toBe(204);
    expect(existsSync(file)).toBe(false);
  });
});
