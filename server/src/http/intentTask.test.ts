import type { FastifyInstance } from "fastify";
import { afterEach, describe, expect, it } from "vitest";
import type { RunService } from "../agent/runService.js";
import { AiBrain } from "../brain/aiBrain.js";
import { ModelRouter } from "../brain/models/router.js";
import { taskRoute } from "../brain/models/routes.js";
import type { Completion, CompletionRequest, TextModel } from "../brain/models/types.js";
import { testPromptSet } from "../brain/promptFiles.js";
import { CONTRACTS, CONTRACTS_WITH_AGENT_RUNS } from "../brain/promptSafety.js";
import { INTENTS, parseIntakeContext, resolveIntent, withAgentRuns } from "../domain/intent.js";
import { EventBus } from "../events/eventBus.js";
import type { CallProvider, CallSession } from "../providers/types.js";
import { CallService } from "../services/callService.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { buildApp } from "./app.js";

// SPEC-AGENT-001 M6 (REQ-021; AC-021a, AC-021b): the intake intent "task", allowed only with the app's
// context.agentRuns and the server's agent_runs feature together.

const FIXED = new Date("2026-12-06T05:05:00Z");
const quiet = { info: () => {}, warn: () => {}, error: () => {} };

class FakeProvider implements CallProvider {
  readonly name = "simulated";
  async start(_session: CallSession): Promise<void> {}
  async hangup(): Promise<void> {}
}

class FakeModel implements TextModel {
  readonly provider = "openai" as const;
  readonly model = "fake";
  readonly users: string[] = [];
  readonly systems: string[] = [];
  constructor(private readonly answer: unknown) {}
  async completeJson(req: CompletionRequest): Promise<Completion<unknown>> {
    this.users.push(req.user);
    this.systems.push(req.system);
    return { ok: true, value: this.answer };
  }
}

const TASK = { targetName: null, goal: "일정 보고 초안", conditions: [], context: null, intent: "task", intentConfidence: 0.88 };

let apps: FastifyInstance[] = [];
afterEach(async () => {
  await Promise.all(apps.map((app) => app.close()));
  apps = [];
});

/** featureOn: the server has the agent_runs feature (container.ts wires a RunService only then). */
async function appWith(model: TextModel, featureOn: boolean) {
  const router = new ModelRouter({ intake: taskRoute("intake", [model]) }, quiet);
  const brain = new AiBrain(router, quiet, { clock: () => FIXED });
  const calls = new CallService(new InMemoryTaskStore(), new EventBus(), brain, new FakeProvider(), {
    maxConcurrentCalls: 5,
    maxCallsPerDay: 50,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger: quiet,
    clock: () => FIXED,
  });
  const app = await buildApp({
    config: { API_TOKEN: undefined, CORS_ORIGINS: undefined, provider: "simulated", llm: "openai" },
    calls,
    bus: new EventBus(),
    // Only the presence matters here: /v1/intake never calls the run service.
    ...(featureOn && { runs: {} as RunService }),
    logger: false,
  });
  apps.push(app);
  return app;
}

async function intake(app: FastifyInstance, payload: object) {
  const res = await app.inject({ method: "POST", url: "/v1/intake", payload });
  expect(res.statusCode).toBe(200);
  return res.json() as Record<string, unknown>;
}

describe("intent task (AC-021a)", () => {
  it("is a known intent, and the intake contract lists it with its condition", () => {
    expect(INTENTS).toContain("task");
    expect(CONTRACTS_WITH_AGENT_RUNS.intake).toContain('"task"');
    expect(CONTRACTS_WITH_AGENT_RUNS.intake).toContain('"agentRuns": true');
  });

  // M6 live 1 diagnosis (intake version 6): the task lines and the task contract reach the model only with agentRuns.
  it("the intake prompt names task and agentRuns only for a request with agentRuns", () => {
    const set = testPromptSet();
    const on = set.system("intake", { agentRuns: true });
    const off = set.system("intake");
    expect(on).toContain('"task" (ONLY when the input has "agentRuns": true');
    expect(on).toContain(CONTRACTS_WITH_AGENT_RUNS.intake!);
    expect(off).toContain(CONTRACTS.intake);
    for (const word of ['"task"', "agentRuns", "[agentRuns]", "[/agentRuns]"]) expect(off).not.toContain(word);
    for (const word of ["[agentRuns]", "[/agentRuns]"]) expect(on).not.toContain(word);
    // Every other line is shared: the version 6 body with agentRuns is the version 4 body plus the task lines.
    const offLines = new Set(off.split("\n"));
    const added = on.split("\n").filter((line) => !offLines.has(line));
    expect(added.every((line) => /task|agentRuns|일정|메일|문서/.test(line))).toBe(true);
  });

  it("a. context agentRuns true + feature on + model task → task with the model's confidence", async () => {
    const model = new FakeModel(TASK);
    const app = await appWith(model, true);
    const body = await intake(app, { text: "내일 일정 보고 늦는다고 메일 초안 써 줘", agentRuns: true });
    expect(body).toMatchObject({ intent: "task", intentConfidence: 0.88, intentSource: "llm" });
    // The model is told the app can run multi-step tasks, and only then sees the task lines.
    expect(JSON.parse(model.users[0]!)).toMatchObject({ agentRuns: true });
    expect(model.systems[0]).toBe(testPromptSet().system("intake", { agentRuns: true }));
  });
});

describe("intent task is closed elsewhere (AC-021b)", () => {
  it("b. no agentRuns in the context (old app): task → unclear 0, and the model message has no agentRuns", async () => {
    const model = new FakeModel(TASK);
    const app = await appWith(model, true);
    const body = await intake(app, { text: "내일 일정 보고 늦는다고 메일 초안 써 줘" });
    expect(body).toMatchObject({ intent: "unclear", intentConfidence: 0 });
    expect(JSON.parse(model.users[0]!)).not.toHaveProperty("agentRuns");
    expect(model.systems[0]).toBe(testPromptSet().system("intake"));
  });

  it("b. agentRuns true but the feature off (real-call server): task → unclear 0, the server overwrote it", async () => {
    const model = new FakeModel(TASK);
    const app = await appWith(model, false);
    const body = await intake(app, { text: "내일 일정 보고 늦는다고 메일 초안 써 줘", agentRuns: true });
    expect(body).toMatchObject({ intent: "unclear", intentConfidence: 0 });
    // Byte for byte what a real-call server sent before: no agentRuns key at all, and the version 4 instructions.
    expect(JSON.parse(model.users[0]!)).not.toHaveProperty("agentRuns");
    expect(model.systems[0]).toBe(testPromptSet().system("intake"));
  });

  it("b. the overwrite gives the resolver agentRuns false when the feature is off, true only with both", () => {
    expect(withAgentRuns(parseIntakeContext({ agentRuns: true }), false).agentRuns).toBe(false);
    expect(withAgentRuns(parseIntakeContext({ agentRuns: true }), true).agentRuns).toBe(true);
    expect(withAgentRuns(parseIntakeContext({}), true).agentRuns).toBe(false);
    // Only a real boolean true counts.
    expect(parseIntakeContext({ agentRuns: "true" }).agentRuns).toBeUndefined();
    expect(parseIntakeContext({ agentRuns: 1 }).agentRuns).toBeUndefined();
  });

  it("b. an attachment alone never produces task, even with agentRuns", () => {
    const context = withAgentRuns(parseIntakeContext({ agentRuns: true, fromAttachment: true }), true);
    expect(context.emptyText).toBe(true);
    const got = resolveIntent({ intent: "task", intentConfidence: 0.9, intentSource: "llm" }, context);
    expect(got).toMatchObject({ intent: "unclear", intentConfidence: 0 });
  });

  it("other intents are unchanged by agentRuns", () => {
    for (const agentRuns of [true, false]) {
      const context = withAgentRuns(parseIntakeContext({ agentRuns: true }), agentRuns);
      expect(resolveIntent({ intent: "call", intentConfidence: 0.9, intentSource: "llm" }, context)).toMatchObject({ intent: "call" });
      expect(resolveIntent({ intent: "lookup", intentConfidence: 0.9, intentSource: "llm" }, context)).toMatchObject({ intent: "lookup" });
    }
  });
});
