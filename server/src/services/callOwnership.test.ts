import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, describe, expect, it, vi } from "vitest";
import { type Harness, harness, plan } from "../agent/__fixtures__/harness.js";
import type { TaskEvent } from "../agent/tools/phoneTool.js";
import type { CallBrain } from "../brain/types.js";
import type { CallPlan, CallTask, CallTaskInput } from "../domain/types.js";
import { EventBus, type ServerEvent } from "../events/eventBus.js";
import type { CallProvider, CallSession } from "../providers/types.js";
import { InMemoryTaskStore, JsonFileTaskStore, type TaskStore } from "../store/taskStore.js";
import { CallService } from "./callService.js";
import { callStarterFor } from "./runCallStarter.js";

// SPEC-AUTH-001 REQ-008..011 (AC-008, AC-010, AC-011): call tasks of two users.

const PLAN: CallPlan = { openingLine: "안녕하세요", steps: [], questionsToAsk: [], approvalPoints: [], fallback: "" };
const INPUT: CallTaskInput = { targetName: "라 파스타", phoneNumber: "010-1234-5678", goal: "영업시간 문의", language: "ko", requesterName: "김민수" };
const quiet = { info() {}, warn() {}, error() {} };

class HeldProvider implements CallProvider {
  readonly name = "simulated" as const;
  readonly sessions = new Map<string, CallSession>();
  async start(session: CallSession): Promise<void> {
    this.sessions.set(session.taskId, session);
  }
  async hangup(): Promise<void> {}
}

function setup(options: { store?: TaskStore; at?: string; maxConcurrentCalls?: number } = {}) {
  const clock = { now: new Date(options.at ?? "2026-12-02T03:00:00.000Z") };
  const store = options.store ?? new InMemoryTaskStore();
  const bus = new EventBus();
  const provider = new HeldProvider();
  const masked: string[] = [];
  const brain: CallBrain = {
    name: "heuristic",
    createPlan: async () => PLAN,
    summarize: async () => ({ result: "success", summary: "요약", keyFacts: [], followUps: [] }),
    draftIntake: async (text) => {
      masked.push(text);
      return { targetName: "라 파스타", goal: "예약", conditions: [], context: null, source: "llm" };
    },
  };
  const calls = new CallService(store, bus, brain, provider, {
    maxConcurrentCalls: options.maxConcurrentCalls ?? 5,
    maxCallsPerDay: 30,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger: quiet,
    clock: () => clock.now,
  });
  return { calls, store, bus, provider, masked, clock };
}

const failure = async (attempt: () => unknown) => {
  try {
    await attempt();
  } catch (error) {
    const { statusCode, code, message } = error as { statusCode: number; code: string; message: string };
    return { statusCode, code, message };
  }
  throw new Error("expected a failure");
};

let dir: string | undefined;
afterEach(() => {
  if (dir) rmSync(dir, { recursive: true, force: true });
  dir = undefined;
});

describe("a task belongs to the user who made it", () => {
  it("lists one user's tasks; every action on another user's task is the missing task's 404 and changes nothing", async () => {
    const { calls } = setup();
    const a = calls.create("A", INPUT);
    const b = calls.create("B", INPUT);
    await vi.waitFor(() => expect(calls.get("A", a.id).status).toBe("awaiting_approval"));
    expect(calls.list("A").map((t) => t.id)).toEqual([a.id]);
    expect(calls.list("B").map((t) => t.id)).toEqual([b.id]);
    const before = structuredClone(calls.get("A", a.id));
    const actions = (id: string) => [
      () => calls.get("B", id),
      () => calls.approvePlan("B", id),
      () => calls.cancel("B", id),
      () => calls.reschedule("B", id, "2026-12-03T10:00:00+09:00"),
      () => calls.respondToApproval("B", id, "x", { approve: true }),
      () => calls.addGuidance("B", id, "메모"),
      () => calls.delete("B", id),
    ];
    const missing = actions("none");
    for (const [i, action] of actions(a.id).entries()) expect(await failure(action), String(i)).toEqual(await failure(missing[i]!));
    expect(calls.get("A", a.id)).toEqual(before);
  });

  it("the same Idempotency-Key and body give each user a new task; a replay stays with its user", async () => {
    const { calls } = setup();
    const idempotency = { key: "k", fingerprint: "f" };
    const a = calls.createOnce("A", INPUT, { idempotency });
    const b = calls.createOnce("B", INPUT, { idempotency });
    expect([a.replayed, b.replayed]).toEqual([false, false]);
    expect(b.task.id).not.toBe(a.task.id);
    expect(calls.createOnce("A", INPUT, { idempotency })).toEqual({ task: a.task, replayed: true });
    expect(calls.createOnce("B", INPUT, { idempotency: { key: "new", fingerprint: "g" } }).replayed).toBe(false);
    expect(() => calls.createOnce("B", INPUT, { idempotency: { key: "k", fingerprint: "other" } })).toThrow();
  });

  it("intake finds numbers and names in the user's own calls only (AC-010 c)", async () => {
    const { calls, provider } = setup();
    const a = calls.create("A", INPUT);
    await vi.waitFor(() => expect(calls.get("A", a.id).status).toBe("awaiting_approval"));
    await calls.approvePlan("A", a.id);
    const session = provider.sessions.get(a.id)!;
    session.markConnected();
    session.appendTranscript("callee", "네, 라 파스타입니다.");
    session.end();
    await vi.waitFor(() => expect(calls.get("A", a.id).status).toBe("completed"));

    const mine = await calls.draftIntake("A", "라 파스타에 전화해 줘");
    expect(mine).toMatchObject({ phoneSource: "history", draft: { phoneNumber: "+821012345678" } });
    const theirs = await calls.draftIntake("B", "라 파스타에 전화해 줘");
    expect(theirs).toMatchObject({ phoneSource: null, draft: { phoneNumber: null } });
    expect(JSON.stringify(theirs)).not.toContain("12345678");
  });
});

describe("background work keeps the owner (REQ-011)", () => {
  it("a schedule fires as its owner's call, also after a restart (AC-011 a)", async () => {
    dir = mkdtempSync(join(tmpdir(), "call-ownership-"));
    const path = join(dir, "tasks.json");
    const first = setup({ store: await JsonFileTaskStore.open(path, { logger: quiet }) });
    const a = first.calls.create("A", INPUT, { callAt: "2026-12-02T13:00:00+09:00" });
    await first.store.flush();

    const second = setup({ store: await JsonFileTaskStore.open(path, { logger: quiet }), at: "2026-12-02T04:00:01.000Z" });
    await second.calls.recoverInterruptedTasks();
    const events: ServerEvent[] = [];
    second.bus.subscribe((event) => events.push(event));
    expect(second.calls.scheduledIds()).toEqual([a.id]);
    expect(second.calls.fireScheduled(a.id)).toMatchObject({ event: "fire" });
    await vi.waitFor(() => expect(second.provider.sessions.has(a.id)).toBe(true));
    expect(second.calls.get("A", a.id)).toMatchObject({ status: "dialing", userId: "A" });
    expect(second.calls.list("B")).toEqual([]);
    expect(new Set(events.map((event) => event.userId))).toEqual(new Set(["A"]));
    await second.store.flush();
  });

  it("a provider's session changes and deletes are published as the owner's (AC-009 c)", async () => {
    const { calls, bus, provider } = setup();
    const a = calls.create("A", INPUT);
    await vi.waitFor(() => expect(calls.get("A", a.id).status).toBe("awaiting_approval"));
    await calls.approvePlan("A", a.id);
    const events: ServerEvent[] = [];
    bus.subscribe((event) => events.push(event));
    provider.sessions.get(a.id)!.markRinging();
    provider.sessions.get(a.id)!.end();
    await vi.waitFor(() => expect(calls.get("A", a.id).status).toBe("failed"));
    calls.delete("A", a.id);
    expect(events.at(-1)).toEqual({ type: "task.deleted", userId: "A", taskId: a.id });
    expect(new Set(events.map((event) => event.userId))).toEqual(new Set(["A"]));
  });
});

describe("the call starter acts for the run's user (AC-008 f, AC-011 b)", () => {
  it("creates, finds, cancels and hears that user's tasks only", async () => {
    const { calls, bus } = setup();
    const starter = callStarterFor(calls, bus);
    const { id } = await starter.createTask("A", INPUT);
    expect(calls.get("A", id).userId).toBe("A");
    expect(starter.get("A", id)?.id).toBe(id);
    expect(starter.get("B", id)).toBeUndefined();
    await expect(starter.cancel("B", id)).rejects.toMatchObject({ statusCode: 404 });

    const heard: TaskEvent[] = [];
    const stop = starter.subscribe("A", (event) => heard.push(event));
    const b = calls.create("B", INPUT) as CallTask;
    await calls.cancel("B", b.id);
    calls.delete("B", b.id);
    expect(heard).toEqual([]);
    await starter.cancel("A", id);
    expect(heard.length).toBeGreaterThan(0);
    stop();
  });
});

describe("a run ends its own user's call (REQ-011)", () => {
  let h: Harness | undefined;
  afterEach(() => h?.cleanup());

  /** A's run up to its call task; A is not the static owner, so a hard-coded "owner" anywhere on the way shows. */
  async function runWithCall(s: ReturnType<typeof setup>, callStartTimeoutMs?: number) {
    h = harness({
      replies: [{ steps: [plan.phone({ numberSource: "request", numberRef: "request:1" })] }],
      calls: callStarterFor(s.calls, s.bus),
      requesterName: "김민수",
      callStartTimeoutMs,
    });
    const run = await h.service.create("A", { text: "02-111-0000 라 파스타에 문의해 줘" });
    h.service.approvePlan("A", run.id, run.planVersion);
    await vi.waitFor(() => expect(s.calls.list("A")).toHaveLength(1));
    return { service: h.service, runId: run.id, taskId: s.calls.list("A")[0]!.id };
  }

  it("canceling the run cancels the call", async () => {
    const s = setup();
    const { service, runId, taskId } = await runWithCall(s);
    await vi.waitFor(() => expect(s.calls.get("A", taskId).status).toBe("dialing"));
    await service.cancel("A", runId);
    expect(s.calls.get("A", taskId).status).toBe("canceled");
  });

  it("a call that does not start in time is canceled", async () => {
    const s = setup({ maxConcurrentCalls: 0 });
    const { service, runId, taskId } = await runWithCall(s, 80);
    await service.settled(runId);
    expect(service.get("A", runId)).toMatchObject({ status: "failed", failureCode: "call_not_started" });
    await vi.waitFor(() => expect(s.calls.get("A", taskId).status).toBe("canceled"));
  });
});
