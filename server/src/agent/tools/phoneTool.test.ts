import { afterEach, describe, expect, it, vi } from "vitest";
import type { CallTask, CallTaskInput, TaskStatus } from "../../domain/types.js";
import type { RunStep } from "../types.js";
import { type CallStarter, type TaskEvent, createPhoneTool } from "./phoneTool.js";
import type { ToolContext } from "./toolAdapter.js";

// SPEC-AGENT-001 M2: the phone.call adapter on the CallStarter port (REQ-018, design.md §2.8, AC-018d).

class FakeCalls implements CallStarter {
  readonly created: CallTaskInput[] = [];
  readonly canceled: string[] = [];
  readonly tasks = new Map<string, CallTask>();
  private readonly listeners = new Set<(event: TaskEvent) => void>();
  failWith?: Error & { code?: string };

  async createTask(_userId: string, input: CallTaskInput): Promise<{ id: string }> {
    if (this.failWith) throw this.failWith;
    this.created.push(input);
    const id = `t${this.created.length}`;
    this.tasks.set(id, { ...input, id, version: 0, status: "planning", transcript: [], approvals: [], provider: "fake", createdAt: "", updatedAt: "" });
    return { id };
  }
  get(_userId: string, id: string) {
    return this.tasks.get(id);
  }
  async cancel(_userId: string, id: string) {
    this.canceled.push(id);
    this.set(id, "canceled");
    return this.tasks.get(id);
  }
  subscribe(_userId: string, listener: (event: TaskEvent) => void) {
    this.listeners.add(listener);
    return () => this.listeners.delete(listener);
  }
  set(id: string, status: TaskStatus, extra: Partial<CallTask> = {}) {
    const task = { ...this.tasks.get(id)!, status, ...extra };
    this.tasks.set(id, task);
    for (const listener of this.listeners) listener({ type: "task.updated", task });
  }
  remove(id: string) {
    this.tasks.delete(id);
    for (const listener of this.listeners) listener({ type: "task.deleted", taskId: id });
  }
  listenerCount() {
    return this.listeners.size;
  }
}

const step: RunStep = {
  id: "s",
  index: 0,
  tool: "phone.call",
  args: { target: "라 파스타", goal: "금요일 7시 2명 예약", conditions: ["창가 자리"], numberSource: "request", numberRef: "request:1" },
  purpose: "전화",
  proposedRisk: "R2",
  risk: "R2",
  riskReasons: ["ai", "tool", "recipient"],
  category: "general",
  status: "running",
  evidence: [],
};

function ctx(extra: Partial<ToolContext> = {}): ToolContext & { tasks: string[] } {
  const tasks: string[] = [];
  return {
    userId: "owner",
    runId: "r",
    language: "ko",
    signal: new AbortController().signal,
    requesterName: "김민수",
    evidence: { placeholder: async () => ({ id: "e", kind: "screenshot", mime: "image/png", bytes: 1, sha256: "x", at: "t" }) },
    phone: { number: "+82211110000", source: "request" },
    onCallTask: (id) => tasks.push(id),
    tasks,
    ...extra,
  };
}

afterEach(() => vi.useRealTimers());

describe("phone.call adapter", () => {
  it("creates one call task through the port with the resolved number and waits for its end", async () => {
    const calls = new FakeCalls();
    const c = ctx();
    const pending = createPhoneTool(calls, { callStartTimeoutMs: 60_000 }).run(step, c);
    await vi.waitFor(() => expect(c.tasks).toEqual(["t1"]));
    expect(calls.created).toEqual([
      { targetName: "라 파스타", phoneNumber: "+82211110000", goal: "금요일 7시 2명 예약", conditions: ["창가 자리"], language: "ko", requesterName: "김민수" },
    ]);
    calls.set("t1", "in_progress");
    calls.set("t1", "completed", { outcome: { result: "success", summary: "예약했어요. 담당 010-9999-8888", keyFacts: [], followUps: [] } });
    const out = await pending;
    expect(out).toMatchObject({ ok: true, callTaskId: "t1" });
    expect(out.text).toContain("예약했어요");
    expect(calls.listenerCount()).toBe(0);
  });

  it("a failed call is a failed step with its reason", async () => {
    const calls = new FakeCalls();
    const pending = createPhoneTool(calls, { callStartTimeoutMs: 60_000 }).run(step, ctx());
    await vi.waitFor(() => expect(calls.created).toHaveLength(1));
    calls.set("t1", "failed", { error: "상대방이 전화를 받지 않았습니다." });
    expect(await pending).toMatchObject({ ok: false, failure: "tool_failed", callTaskId: "t1" });
  });

  it.each(["canceled", "deleted"] as const)("a %s call task fails the step with call_canceled (AC-018d 1, 2)", async (how) => {
    const calls = new FakeCalls();
    const pending = createPhoneTool(calls, { callStartTimeoutMs: 60_000 }).run(step, ctx());
    await vi.waitFor(() => expect(calls.created).toHaveLength(1));
    if (how === "canceled") calls.set("t1", "canceled");
    else calls.remove("t1");
    expect(await pending).toMatchObject({ ok: false, failure: "call_canceled" });
  });

  it("a call stuck before dialing past the start timeout is canceled through the port: call_not_started (AC-018d 3)", async () => {
    vi.useFakeTimers();
    const calls = new FakeCalls();
    const pending = createPhoneTool(calls, { callStartTimeoutMs: 600_000 }).run(step, ctx());
    await vi.advanceTimersByTimeAsync(0);
    calls.set("t1", "awaiting_approval", { autoStartBlocked: { code: "too_many_active_calls", message: "x" } });
    await vi.advanceTimersByTimeAsync(599_000);
    expect(calls.canceled).toEqual([]);
    await vi.advanceTimersByTimeAsync(1_000);
    expect(await pending).toMatchObject({ ok: false, failure: "call_not_started" });
    expect(calls.canceled).toEqual(["t1"]);
  });

  it("the start timeout does nothing once the call dialed", async () => {
    vi.useFakeTimers();
    const calls = new FakeCalls();
    const pending = createPhoneTool(calls, { callStartTimeoutMs: 1_000 }).run(step, ctx());
    await vi.advanceTimersByTimeAsync(0);
    calls.set("t1", "dialing");
    await vi.advanceTimersByTimeAsync(5_000);
    expect(calls.canceled).toEqual([]);
    calls.set("t1", "completed", { outcome: { result: "partial", summary: "일부", keyFacts: [], followUps: [] } });
    expect(await pending).toMatchObject({ ok: true });
  });

  it("maps a blocked number from the existing number rule to number_blocked; no number is no_number", async () => {
    const calls = new FakeCalls();
    calls.failWith = Object.assign(new Error("blocked"), { code: "blocked_number" });
    expect(await createPhoneTool(calls, { callStartTimeoutMs: 1 }).run(step, ctx())).toMatchObject({ ok: false, failure: "number_blocked" });
    expect(await createPhoneTool(new FakeCalls(), { callStartTimeoutMs: 1 }).run(step, ctx({ phone: undefined }))).toMatchObject({
      ok: false,
      failure: "no_number",
    });
  });

  it("PR④ review S5: a refusal for an unconfirmed number reaches the run as phone_verification_required", async () => {
    const calls = new FakeCalls();
    calls.failWith = Object.assign(new Error("phone"), { code: "phone_verification_required" });
    expect(await createPhoneTool(calls, { callStartTimeoutMs: 1 }).run(step, ctx())).toMatchObject({ ok: false, failure: "phone_verification_required" });
  });

  it("stops waiting when the run is aborted (the run cancels the call task itself)", async () => {
    const calls = new FakeCalls();
    const controller = new AbortController();
    const pending = createPhoneTool(calls, { callStartTimeoutMs: 60_000 }).run(step, ctx({ signal: controller.signal }));
    await vi.waitFor(() => expect(calls.created).toHaveLength(1));
    controller.abort();
    expect(await pending).toMatchObject({ ok: false, failure: "tool_failed" });
    expect(calls.listenerCount()).toBe(0);
  });
});
