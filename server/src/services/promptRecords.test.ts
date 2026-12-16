import { describe, expect, it, vi } from "vitest";
import { AiBrain } from "../brain/aiBrain.js";
import { HeuristicBrain } from "../brain/heuristicBrain.js";
import { ModelRouter } from "../brain/models/router.js";
import { taskRoute } from "../brain/models/routes.js";
import type { Completion, CompletionRequest, ModelTask, ProviderName, TextModel } from "../brain/models/types.js";
import { testPromptSet } from "../brain/promptFiles.js";
import { openingLine } from "../brain/prompts.js";
import { hasAiDisclosure } from "../domain/aiDisclosure.js";
import type { CallPlan, CallTaskInput } from "../domain/types.js";
import { EventBus } from "../events/eventBus.js";
import { publicTask } from "../http/app.js";
import type { CallProvider, CallSession } from "../providers/types.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { CallService } from "./callService.js";

// SPEC-PROMPT-001 M2: the opening-line gate on all three paths (AC-008b), prompt tags on the task (AC-005d) and in the
// model-call logs (AC-005b), and no prompt text in any log (AC-005e).

const set = testPromptSet();

const INPUT: CallTaskInput = {
  targetName: "라 파스타",
  phoneNumber: "02-111-0000",
  goal: "금요일 7시 2명 예약",
  language: "ko",
  requesterName: "김민수",
};

const NO_AI_PLAN: CallPlan = {
  openingLine: "안녕하세요, 예약 문의드려요.",
  steps: ["용건"],
  questionsToAsk: ["자리 있나요?"],
  approvalPoints: ["예약금"],
  fallback: "대안",
};

/** A text model answering each task with a fixed body (plan / summary), never the network. */
class FixedModel implements TextModel {
  readonly provider: ProviderName = "openai";
  readonly model = "fixed";
  readonly systems: string[] = [];
  constructor(private readonly answers: Partial<Record<"plan" | "summary", unknown>>) {}
  async completeJson(req: CompletionRequest): Promise<Completion<unknown>> {
    this.systems.push(req.system);
    const which = req.system.startsWith("You plan") ? "plan" : "summary";
    const value = this.answers[which];
    return value === undefined ? { ok: false, reason: "empty_content" } : { ok: true, value };
  }
}

function aiBrain(model: TextModel, logs: { obj: object; msg: string }[], gate?: Promise<void>) {
  const log = { info: (obj: object, msg: string) => logs.push({ obj, msg }), warn: (obj: object, msg: string) => logs.push({ obj, msg }) };
  const routes = Object.fromEntries((["plan", "summarize"] as ModelTask[]).map((task) => [task, taskRoute(task, [model])]));
  const brain = new AiBrain(new ModelRouter(routes, log), log, { prompts: set });
  if (gate) {
    const original = brain.createPlan.bind(brain);
    brain.createPlan = async (input) => {
      await gate;
      return original(input);
    };
  }
  return brain;
}

class FakeProvider implements CallProvider {
  readonly name = "simulated" as const;
  readonly sessions = new Map<string, CallSession>();
  async start(session: CallSession): Promise<void> {
    this.sessions.set(session.taskId, session);
  }
  async hangup(): Promise<void> {}
}

function setup(model: TextModel, gate?: Promise<void>) {
  const logs: { obj: object; msg: string }[] = [];
  const provider = new FakeProvider();
  const store = new InMemoryTaskStore();
  const log = {
    info: (obj: object, msg: string) => logs.push({ obj, msg }),
    warn: (obj: object, msg: string) => logs.push({ obj, msg }),
    error: (obj: object, msg: string) => logs.push({ obj, msg }),
  };
  const calls = new CallService(store, new EventBus(), aiBrain(model, logs, gate), provider, {
    maxConcurrentCalls: 5,
    maxCallsPerDay: 50,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger: log,
    prompts: set,
  });
  return { calls, provider, logs };
}

const openingOf = (text: string) => /^Opening line: (.*)$/m.exec(text)![1]!;

describe("opening line gate on every path (SPEC-PROMPT-001 AC-008b)", () => {
  it("path 1: a model plan without the AI is replaced in the call instructions only", async () => {
    const { calls, provider, logs } = setup(new FixedModel({ plan: NO_AI_PLAN }));
    const task = calls.create("owner", INPUT);
    await vi.waitFor(() => expect(calls.get("owner", task.id).status).toBe("awaiting_approval"));
    await calls.approvePlan("owner", task.id);
    const text = provider.sessions.get(task.id)!.agentInstructions();
    expect(openingOf(text)).toBe(openingLine(set, INPUT));
    expect(calls.get("owner", task.id).plan!.openingLine).toBe(NO_AI_PLAN.openingLine);
    expect(calls.get("owner", task.id).openingLineReplaced).toBe(true);
    expect(logs.find((l) => l.msg === "Opening line replaced by the template")?.obj).toEqual({ taskId: task.id, openingLineReplaced: true });
  });

  it("path 2: a late AI plan on an auto-started call never brings a non-disclosing opening line", async () => {
    let release!: () => void;
    const gate = new Promise<void>((resolve) => (release = resolve));
    const { calls, provider } = setup(new FixedModel({ plan: NO_AI_PLAN }), gate);
    const task = calls.create("owner", INPUT, { autoStart: true });
    await vi.waitFor(() => expect(provider.sessions.get(task.id)).toBeDefined());
    release();
    await vi.waitFor(() => expect(calls.get("owner", task.id).plan!.steps).toEqual(NO_AI_PLAN.steps));
    const text = provider.sessions.get(task.id)!.agentInstructions();
    expect(hasAiDisclosure(openingOf(text))).toBe(true);
    expect(openingOf(text)).toBe(openingLine(set, INPUT));
  });

  it("path 3: the app's edited opening line at approval is replaced; the stored plan keeps the user's text", async () => {
    const good = { ...NO_AI_PLAN, openingLine: "안녕하세요, 김민수님을 대신한 AI 비서입니다." };
    const { calls, provider } = setup(new FixedModel({ plan: good }));
    const task = calls.create("owner", INPUT);
    await vi.waitFor(() => expect(calls.get("owner", task.id).status).toBe("awaiting_approval"));
    await calls.approvePlan("owner", task.id, { openingLine: "안녕하세요, 예약 문의드려요." });
    const text = provider.sessions.get(task.id)!.agentInstructions();
    expect(openingOf(text)).toBe(openingLine(set, INPUT));
    expect(calls.get("owner", task.id).plan!.openingLine).toBe("안녕하세요, 예약 문의드려요.");
    expect(calls.get("owner", task.id).openingLineReplaced).toBe(true);
    expect(publicTask(calls.get("owner", task.id))).not.toHaveProperty("openingLineReplaced");
  });

  it("an English edit with 'available' is replaced too", async () => {
    const { calls, provider } = setup(new FixedModel({ plan: { ...NO_AI_PLAN, openingLine: "Hi, AI assistant here." } }));
    const task = calls.create("owner", { ...INPUT, language: "en", requesterName: "Kim" });
    await vi.waitFor(() => expect(calls.get("owner", task.id).status).toBe("awaiting_approval"));
    await calls.approvePlan("owner", task.id, { openingLine: "Hi, is a table available for Friday?" });
    expect(openingOf(provider.sessions.get(task.id)!.agentInstructions())).toBe(
      "Hi, this is an AI assistant calling on behalf of Kim. Do you have a moment for a quick question?",
    );
  });

  it("a disclosing plan opening line is used as written, with no replacement flag", async () => {
    const good = { ...NO_AI_PLAN, openingLine: "안녕하세요, 김민수님을 대신한 AI 비서입니다." };
    const { calls, provider } = setup(new FixedModel({ plan: good }));
    const task = calls.create("owner", INPUT);
    await vi.waitFor(() => expect(calls.get("owner", task.id).status).toBe("awaiting_approval"));
    await calls.approvePlan("owner", task.id);
    expect(openingOf(provider.sessions.get(task.id)!.agentInstructions())).toBe(good.openingLine);
    expect(calls.get("owner", task.id).openingLineReplaced).toBeUndefined();
  });
});

describe("prompt tags on the task and in logs (SPEC-PROMPT-001 AC-005b, d, e)", () => {
  it("keeps plan, call and summary tags inside, never in publicTask; logs carry tags but no prompt text", async () => {
    const summary = { result: "success", summary: "예약됐습니다.", keyFacts: [], followUps: [] };
    const plan = { ...NO_AI_PLAN, openingLine: "안녕하세요, AI 비서입니다." };
    const model = new FixedModel({ plan, summary });
    const { calls, provider, logs } = setup(model);
    const task = calls.create("owner", { ...INPUT, targetKind: "person" });
    await vi.waitFor(() => expect(calls.get("owner", task.id).status).toBe("awaiting_approval"));
    await calls.approvePlan("owner", task.id);
    const session = provider.sessions.get(task.id)!;
    const instructions = session.agentInstructions();
    expect(session.promptTag?.()).toBe(`${set.get("call-agent").tag},${set.get("call-person").tag}`);
    session.markConnected();
    session.appendTranscript("callee", "네, 예약됐습니다.");
    session.end();
    await vi.waitFor(() => expect(calls.get("owner", task.id).status).toBe("completed"));

    const done = calls.get("owner", task.id);
    expect(done.promptTags).toEqual({
      plan: set.get("plan").tag,
      call: `${set.get("call-agent").tag},${set.get("call-person").tag}`,
      summary: set.get("summary").tag,
    });
    const shown = publicTask(done);
    expect(shown).not.toHaveProperty("promptTags");
    expect(shown.plan).toEqual(done.plan);

    const succeeded = logs.filter((l) => l.msg === "Model call succeeded").map((l) => l.obj);
    expect(succeeded).toEqual(
      expect.arrayContaining([
        expect.objectContaining({ op: "plan", prompt: set.get("plan").tag }),
        expect.objectContaining({ op: "summarize", prompt: set.get("summary").tag }),
      ]),
    );
    const logged = JSON.stringify(logs);
    const firstLines = [
      ...model.systems.map((s) => s.split("\n")[0]!),
      instructions.split("\n")[0]!.slice(0, 40),
      "# Safety rules",
      set.get("call-person").body.split("\n")[1]!,
    ];
    for (const line of firstLines) expect(logged).not.toContain(line);
  });

  it("the rules brain leaves no plan tag; the call tag is still kept", async () => {
    const provider = new FakeProvider();
    const quiet = { info: () => {}, warn: () => {}, error: () => {} };
    const calls = new CallService(new InMemoryTaskStore(), new EventBus(), new HeuristicBrain(set), provider, {
      maxConcurrentCalls: 5,
      maxCallsPerDay: 50,
      approvalTimeoutMs: 60_000,
      maxCallDurationMs: 600_000,
      logger: quiet,
      prompts: set,
    });
    const task = calls.create("owner", INPUT);
    await vi.waitFor(() => expect(calls.get("owner", task.id).status).toBe("awaiting_approval"));
    await calls.approvePlan("owner", task.id);
    provider.sessions.get(task.id)!.agentInstructions();
    expect(calls.get("owner", task.id).promptTags).toEqual({ call: set.get("call-agent").tag });
  });
});
