import { describe, expect, it, vi } from "vitest";
import { HeuristicBrain } from "../brain/heuristicBrain.js";
import { openingLine } from "../brain/prompts.js";
import { testPromptSet } from "../brain/promptFiles.js";
import type { CallBrain } from "../brain/types.js";
import type { CallPlan, CallTask, CallTaskInput, ProviderId } from "../domain/types.js";
import { EventBus } from "../events/eventBus.js";
import type { CallProvider, CallSession } from "../providers/types.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { CallService, type CallServiceOptions } from "./callService.js";

const quiet = { info: () => {}, warn: () => {}, error: () => {} };

const INPUT: CallTaskInput = {
  targetName: "라 파스타",
  phoneNumber: "02-111-0000",
  goal: "금요일 7시 2명 예약",
  language: "ko",
  requesterName: "김민수",
};

const AI_PLAN: CallPlan = {
  openingLine: "AI가 만든 인사",
  steps: ["AI 단계"],
  questionsToAsk: ["AI 질문: 창가 자리가 있나요?"],
  approvalPoints: ["AI 승인 지점"],
  fallback: "AI 대안",
};

class FakeProvider implements CallProvider {
  readonly starts: string[] = [];
  readonly sessions = new Map<string, CallSession>();
  constructor(readonly name: ProviderId = "simulated") {}
  async start(session: CallSession): Promise<void> {
    this.starts.push(session.taskId);
    this.sessions.set(session.taskId, session);
  }
  async hangup(): Promise<void> {}
}

class HeldFlushStore extends InMemoryTaskStore {
  held: (() => void)[] = [];
  override flush(): Promise<void> {
    return new Promise((resolve) => this.held.push(resolve));
  }
}

/** An AI brain whose plans resolve (or fail) only when the test says so. */
function gatedBrain() {
  const waiting: { resolve: (plan: CallPlan) => void; reject: (error: Error) => void }[] = [];
  const brain: CallBrain = {
    name: "ai",
    createPlan: () => new Promise<CallPlan>((resolve, reject) => waiting.push({ resolve, reject })),
    async summarize() {
      return { result: "success", summary: "요약", keyFacts: [], followUps: [] };
    },
  };
  return { brain, waiting };
}

function setup(brain: CallBrain, options: { store?: InMemoryTaskStore; tasks?: CallTask[]; service?: Partial<CallServiceOptions> } = {}) {
  const store = options.store ?? new InMemoryTaskStore();
  for (const task of options.tasks ?? []) store.save(task);
  const provider = new FakeProvider();
  const calls = new CallService(store, new EventBus(), brain, provider, {
    maxConcurrentCalls: 5,
    maxCallsPerDay: 50,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger: quiet,
    ...options.service,
  });
  return { store, provider, calls };
}

const settle = () => new Promise((resolve) => setTimeout(resolve, 15));

describe("fast plan for auto start (SPEC-SRV-001 AC-008, OD-4 (A))", () => {
  it("dials with the rule plan without waiting, then swaps in the AI plan while ringing", async () => {
    const { brain, waiting } = gatedBrain();
    const { calls, provider } = setup(brain);
    const rule = await new HeuristicBrain().createPlan(INPUT);

    const task = calls.create("owner", INPUT, { autoStart: true });
    await vi.waitFor(() => expect(provider.starts).toEqual([task.id]));

    const dialing = calls.get("owner", task.id);
    expect(dialing.status).toBe("dialing");
    expect(dialing.plan!.questionsToAsk).toEqual(rule.questionsToAsk);
    expect(dialing.plan!.openingLine).toBe(openingLine(testPromptSet(), INPUT));
    expect(waiting).toHaveLength(1);

    provider.sessions.get(task.id)!.markRinging();
    waiting[0]!.resolve(AI_PLAN);
    await vi.waitFor(() => expect(calls.get("owner", task.id).plan!.questionsToAsk).toEqual(AI_PLAN.questionsToAsk));

    const swapped = calls.get("owner", task.id).plan!;
    // The rule plan's empty doneWhen stays when the AI plan brings none (SPEC-PROMPT-001 REQ-011).
    expect(swapped).toEqual({ ...AI_PLAN, doneWhen: [], openingLine: openingLine(testPromptSet(), INPUT) });
    expect(provider.sessions.get(task.id)!.agentInstructions()).toContain("AI 질문: 창가 자리가 있나요?");
  });

  it("drops an AI plan that arrives after the agent instructions were built", async () => {
    const { brain, waiting } = gatedBrain();
    const { calls, provider } = setup(brain);
    const rule = await new HeuristicBrain().createPlan(INPUT);

    const task = calls.create("owner", INPUT, { autoStart: true });
    await vi.waitFor(() => expect(provider.starts).toEqual([task.id]));
    const session = provider.sessions.get(task.id)!;
    session.markRinging();
    session.markConnected();
    session.agentInstructions();

    waiting[0]!.resolve(AI_PLAN);
    await settle();
    expect(calls.get("owner", task.id).plan!.questionsToAsk).toEqual(rule.questionsToAsk);
  });

  it("keeps the call going when the AI plan fails", async () => {
    const { brain, waiting } = gatedBrain();
    const { calls, provider } = setup(brain);
    const task = calls.create("owner", INPUT, { autoStart: true });
    await vi.waitFor(() => expect(provider.starts).toEqual([task.id]));

    waiting[0]!.reject(new Error("model down"));
    await settle();
    expect(calls.get("owner", task.id).status).toBe("dialing");
    expect(calls.get("owner", task.id).error).toBeUndefined();
  });

  it("a blocked auto start keeps the AI plan for the user's own start", async () => {
    const { brain, waiting } = gatedBrain();
    const busy: CallTask = {
      ...INPUT,
      phoneNumber: "+82211110000",
      id: "live",
      version: 1,
      status: "in_progress",
      transcript: [],
      approvals: [],
      provider: "simulated",
      createdAt: new Date().toISOString(),
      updatedAt: new Date().toISOString(),
    };
    const { calls, provider } = setup(brain, { tasks: [busy], service: { maxConcurrentCalls: 1 } });

    const task = calls.create("owner", INPUT, { autoStart: true });
    await vi.waitFor(() => expect(calls.get("owner", task.id).autoStartBlocked).toEqual({ code: "too_many_active_calls", message: "Too many calls are in progress" }));
    waiting[0]!.resolve(AI_PLAN);
    await vi.waitFor(() => expect(calls.get("owner", task.id).plan!.questionsToAsk).toEqual(AI_PLAN.questionsToAsk));

    busy.status = "completed";
    await calls.approvePlan("owner", task.id);
    expect(provider.starts).toEqual([task.id]);
    expect(provider.sessions.get(task.id)!.agentInstructions()).toContain("AI 질문: 창가 자리가 있나요?");
  });

  it("never brings back a task deleted before the AI plan arrived", async () => {
    const { brain, waiting } = gatedBrain();
    const busy: CallTask = {
      ...INPUT,
      phoneNumber: "+82211110000",
      id: "live",
      version: 1,
      status: "in_progress",
      transcript: [],
      approvals: [],
      provider: "simulated",
      createdAt: new Date().toISOString(),
      updatedAt: new Date().toISOString(),
    };
    const { calls, store } = setup(brain, { tasks: [busy], service: { maxConcurrentCalls: 1 } });
    const task = calls.create("owner", INPUT, { autoStart: true });
    await vi.waitFor(() => expect(calls.get("owner", task.id).autoStartBlocked).toBeDefined());
    calls.delete("owner", task.id);

    waiting[0]!.resolve(AI_PLAN);
    await settle();
    expect(store.get(task.id)).toBeUndefined();
  });

  it("canceling right after create (flush still pending) never dials", async () => {
    const { brain } = gatedBrain();
    const store = new HeldFlushStore();
    const { calls, provider } = setup(brain, { store });

    const task = calls.create("owner", INPUT, { autoStart: true });
    await calls.cancel("owner", task.id);
    await settle();
    store.held.forEach((release) => release());
    await settle();

    expect(calls.get("owner", task.id).status).toBe("canceled");
    expect(provider.starts).toEqual([]);
  });

  it("a task without autoStart still waits for the AI plan", async () => {
    const { brain, waiting } = gatedBrain();
    const { calls, provider } = setup(brain);
    const task = calls.create("owner", INPUT);
    await settle();
    expect(calls.get("owner", task.id).status).toBe("planning");
    waiting[0]!.resolve(AI_PLAN);
    await vi.waitFor(() => expect(calls.get("owner", task.id).status).toBe("awaiting_approval"));
    expect(calls.get("owner", task.id).plan).toEqual(AI_PLAN);
    expect(provider.starts).toEqual([]);
  });
});

describe("Today and conditions reach the call (SPEC-SRV-001 AC-006, AC-007)", () => {
  it("the plan input and the agent instructions carry now, timezone and conditions", async () => {
    const inputs: CallTaskInput[] = [];
    const brain: CallBrain = {
      name: "heuristic",
      async createPlan(input) {
        inputs.push(input);
        return new HeuristicBrain().createPlan(input);
      },
      async summarize() {
        return { result: "success", summary: "요약", keyFacts: [], followUps: [] };
      },
    };
    const fixed = new Date("2026-12-01T05:05:00Z");
    const { calls, provider } = setup(brain, { service: { clock: () => fixed } });
    const task = calls.create("owner", { ...INPUT, goal: "예약\n조건: 8시도 괜찮음 / 창가", conditions: ["8시도 괜찮음", "창가"] });
    await vi.waitFor(() => expect(calls.get("owner", task.id).status).toBe("awaiting_approval"));
    expect(calls.get("owner", task.id).goal).toBe("예약");
    expect(inputs[0]!.conditions).toEqual(["8시도 괜찮음", "창가"]);

    await calls.approvePlan("owner", task.id);
    const text = provider.sessions.get(task.id)!.agentInstructions();
    expect(text).toContain("2026-12-01 (Tue) 14:05, Asia/Seoul");
    expect(text).toMatch(/# Conditions\n- 8시도 괜찮음\n- 창가/);
  });
});
