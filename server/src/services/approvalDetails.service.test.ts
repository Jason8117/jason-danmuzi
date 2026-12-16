import { describe, expect, it, vi } from "vitest";
import { HeuristicBrain } from "../brain/heuristicBrain.js";
import type { CallTaskInput } from "../domain/types.js";
import { EventBus } from "../events/eventBus.js";
import { SimulatedCallProvider } from "../providers/simulatedProvider.js";
import type { CallProvider, CallSession } from "../providers/types.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { CallService } from "./callService.js";

const quiet = { info: () => {}, warn: () => {}, error: () => {} };
const INPUT: CallTaskInput = { targetName: "라 파스타", phoneNumber: "02-111-0000", goal: "금요일 7시 2명 예약", language: "ko", requesterName: "김민수" };

class FakeProvider implements CallProvider {
  readonly name = "simulated";
  readonly sessions = new Map<string, CallSession>();
  async start(session: CallSession): Promise<void> {
    this.sessions.set(session.taskId, session);
  }
  async hangup(): Promise<void> {}
}

function setup(provider: CallProvider = new FakeProvider()) {
  return new CallService(new InMemoryTaskStore(), new EventBus(), new HeuristicBrain(), provider, {
    maxConcurrentCalls: 5,
    maxCallsPerDay: 50,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger: quiet,
  });
}

async function liveSession(input: CallTaskInput = INPUT) {
  const provider = new FakeProvider();
  const calls = setup(provider);
  const task = calls.create("owner", input);
  await vi.waitFor(() => expect(calls.get("owner", task.id).status).toBe("awaiting_approval"));
  await calls.approvePlan("owner", task.id);
  const session = provider.sessions.get(task.id)!;
  session.markRinging();
  session.markConnected();
  return { calls, id: task.id, session };
}

describe("approval details on the service layer (SPEC-SRV-001 AC-015)", () => {
  it("stores checked kind, amountWon and options; a bad field drops alone", async () => {
    const { calls, id, session } = await liveSession();
    void session.requestApproval("예약금 1만 원을 결제할까요?", { kind: "payment", amountWon: 10000, options: ["1만 원까지만"] });
    void session.requestApproval("예약금 1만 원을 결제할까요?", { kind: "payment", amountWon: 20000 });
    void session.requestApproval("예약금 1만 원을 결제할까요?", { kind: "tip", amountWon: 10000 });
    void session.requestApproval("진행해도 될까요?");
    const [a, b, c, e] = calls.get("owner", id).approvals;
    expect(a).toMatchObject({ kind: "payment", amountWon: 10000, options: ["1만 원까지만"] });
    expect(b).toMatchObject({ kind: "payment" });
    expect(b).not.toHaveProperty("amountWon");
    expect(c).toMatchObject({ amountWon: 10000, question: "예약금 1만 원을 결제할까요?" });
    expect(c).not.toHaveProperty("kind");
    for (const key of ["kind", "amountWon", "options"]) expect(e).not.toHaveProperty(key);
  });

  it("simulator approvals carry kind and amount through the same check", async () => {
    const cases: [string, Record<string, unknown>, string][] = [
      ["금요일 7시 2명 예약", { kind: "payment", amountWon: 10000 }, "1인당 예약금 1만 원을 결제할까요?"],
      ["요금 할인 문의", { kind: "contract", amountWon: 44000 }, "할인 뒤 월 요금은 44,000원이고 12개월 약정이 붙습니다. 진행할까요?"],
      ["주문 취소", { kind: "fee" }, "취소 수수료 10%가 차감됩니다. 그래도 취소할까요?"],
    ];
    for (const [goal, details, question] of cases) {
      const calls = setup(new SimulatedCallProvider(1000));
      const task = calls.create("owner", { ...INPUT, goal });
      await vi.waitFor(() => expect(calls.get("owner", task.id).status).toBe("awaiting_approval"));
      await calls.approvePlan("owner", task.id);
      await vi.waitFor(() => expect(calls.get("owner", task.id).approvals).toHaveLength(1), { timeout: 3000 });
      const approval = calls.get("owner", task.id).approvals[0]!;
      expect(approval.question, goal).toBe(question);
      expect(approval, goal).toMatchObject(details);
      if (!("amountWon" in details)) expect(approval).not.toHaveProperty("amountWon");
      await calls.cancel("owner", task.id);
    }
  });
});
