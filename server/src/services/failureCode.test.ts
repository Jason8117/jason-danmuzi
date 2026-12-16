import { describe, expect, it, vi } from "vitest";
import { HeuristicBrain } from "../brain/heuristicBrain.js";
import type { CallTask, CallTaskInput, ProviderId } from "../domain/types.js";
import { EventBus } from "../events/eventBus.js";
import { SimulatedCallProvider } from "../providers/simulatedProvider.js";
import type { CallProvider, CallSession } from "../providers/types.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { CallService } from "./callService.js";

const quiet = { info: () => {}, warn: () => {}, error: () => {} };

const INPUT: CallTaskInput = {
  targetName: "라 파스타",
  phoneNumber: "02-111-0000",
  goal: "영업시간 문의",
  language: "ko",
  requesterName: "김민수",
};

class FakeProvider implements CallProvider {
  readonly sessions = new Map<string, CallSession>();
  startImpl: (session: CallSession) => Promise<void> = async () => {};
  constructor(readonly name: ProviderId = "simulated") {}
  async start(session: CallSession): Promise<void> {
    this.sessions.set(session.taskId, session);
    await this.startImpl(session);
  }
  async hangup(): Promise<void> {}
}

function setup(provider: CallProvider = new FakeProvider(), tasks: CallTask[] = []) {
  const store = new InMemoryTaskStore();
  for (const task of tasks) store.save(task);
  const calls = new CallService(store, new EventBus(), new HeuristicBrain(), provider, {
    maxConcurrentCalls: 5,
    maxCallsPerDay: 50,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger: quiet,
  });
  return { store, calls };
}

async function placed(provider = new FakeProvider()) {
  const { calls } = setup(provider);
  const task = calls.create("owner", INPUT);
  await vi.waitFor(() => expect(calls.get("owner", task.id).status).toBe("awaiting_approval"));
  await calls.approvePlan("owner", task.id);
  return { calls, id: task.id, session: provider.sessions.get(task.id)! };
}

async function finished(calls: CallService, id: string) {
  await vi.waitFor(() => expect(["completed", "failed"]).toContain(calls.get("owner", id).status));
  return calls.get("owner", id);
}

describe("failureCode on failed tasks (SPEC-SRV-001 AC-022)", () => {
  it("(e) a provider start error is dial_failed with the existing message", async () => {
    const provider = new FakeProvider();
    provider.startImpl = async () => {
      throw new Error("boom");
    };
    const { calls, id } = await placed(provider);
    const task = await finished(calls, id);
    expect(task.status).toBe("failed");
    expect(task.failureCode).toBe("dial_failed");
    expect(task.error).toBe("전화 연결에 실패했습니다: boom");
  });

  it("(f) a restart is interrupted with the existing message", async () => {
    const live: CallTask = {
      ...INPUT,
      phoneNumber: "+8221110000",
      id: "t-r",
      version: 1,
      status: "planning",
      transcript: [],
      approvals: [],
      provider: "simulated",
      createdAt: "2026-12-01T00:00:00Z",
      updatedAt: "2026-12-01T00:00:00Z",
    };
    const { calls } = setup(new FakeProvider(), [live]);
    await calls.recoverInterruptedTasks();
    expect(calls.get("owner", "t-r")).toMatchObject({ status: "failed", failureCode: "interrupted", error: "서버가 재시작되어 작업이 중단되었습니다." });
  });

  it("(g) answered without any conversation is no_conversation", async () => {
    const { calls, id, session } = await placed();
    session.markRinging();
    session.markConnected();
    session.end();
    const task = await finished(calls, id);
    expect(task).toMatchObject({ status: "failed", failureCode: "no_conversation" });
    expect(task.error).toBe("상대가 전화를 받았지만 대화가 기록되지 않았습니다. 음성 AI/미디어 스트림 연결을 확인해 주세요.");
  });

  it("(d, simulator wording) never answered is dial_failed with the existing sentence", async () => {
    const { calls, id, session } = await placed();
    session.markRinging();
    session.end();
    const task = await finished(calls, id);
    expect(task).toMatchObject({ status: "failed", failureCode: "dial_failed", error: "통화가 연결되지 않았습니다." });
  });

  it("(h) an AI failure before any conversation is ai_failed; an earlier code is never overwritten", async () => {
    const { calls, id, session } = await placed();
    session.markRinging();
    session.markConnected();
    session.end({ error: "음성 AI 오류로 통화를 종료합니다: quota", failureCode: "ai_failed" });
    const task = await finished(calls, id);
    expect(task).toMatchObject({ status: "failed", failureCode: "ai_failed", error: "음성 AI 오류로 통화를 종료합니다: quota" });
  });

  it("(k) an AI failure after a conversation completes the task without a code", async () => {
    const { calls, id, session } = await placed();
    session.markRinging();
    session.markConnected();
    session.appendTranscript("callee", "네, 라 파스타입니다.");
    session.end({ error: "음성 AI 오류로 통화를 종료합니다: quota", failureCode: "ai_failed" });
    const task = await finished(calls, id);
    expect(task.status).toBe("completed");
    expect("failureCode" in task).toBe(false);
  });

  it("a successful call has no failureCode", async () => {
    const { calls, id, session } = await placed();
    session.markRinging();
    session.markConnected();
    session.appendTranscript("callee", "네");
    session.end();
    const task = await finished(calls, id);
    expect(task.status).toBe("completed");
    expect("failureCode" in task).toBe(false);
  });
});

describe("simulator failure numbers (SPEC-SRV-001 AC-022 (i), OD-7 (A))", () => {
  it.each([
    ["02-111-0486", "busy", "상대방이 통화 중입니다."],
    ["02-111-0487", "no_answer", "상대방이 전화를 받지 않았습니다."],
    ["02-111-0488", "rejected", "상대방이 전화를 거절했습니다."],
  ])("%s ends as %s after ringing, without connecting", async (phoneNumber, code, message) => {
    const { calls } = setup(new SimulatedCallProvider(1000));
    const task = calls.create("owner", { ...INPUT, phoneNumber });
    await vi.waitFor(() => expect(calls.get("owner", task.id).status).toBe("awaiting_approval"));
    await calls.approvePlan("owner", task.id);
    const done = await finished(calls, task.id);
    expect(done).toMatchObject({ status: "failed", failureCode: code, error: message });
    expect(done.connectedAt).toBeUndefined();
    expect(done.transcript).toEqual([]);
  });

  it("other numbers still complete normally", async () => {
    const { calls } = setup(new SimulatedCallProvider(1000));
    const task = calls.create("owner", INPUT);
    await vi.waitFor(() => expect(calls.get("owner", task.id).status).toBe("awaiting_approval"));
    await calls.approvePlan("owner", task.id);
    await vi.waitFor(() => expect(calls.get("owner", task.id).approvals.length + Number(calls.get("owner", task.id).status === "completed")).toBeGreaterThan(0), {
      timeout: 3000,
    });
    expect(calls.get("owner", task.id).failureCode).toBeUndefined();
  });
});
