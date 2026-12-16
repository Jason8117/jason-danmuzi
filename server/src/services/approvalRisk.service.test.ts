import { describe, expect, it, vi } from "vitest";
import { HeuristicBrain } from "../brain/heuristicBrain.js";
import { approvalRisk } from "../domain/approvalDetails.js";
import type { ApprovalKind } from "../domain/types.js";
import { EventBus } from "../events/eventBus.js";
import type { CallProvider, CallSession } from "../providers/types.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { CallService } from "./callService.js";

// SPEC-AGENT-001 M2: the optional risk field on mid-call approvals (REQ-019, AC-019a, AC-019c). Additive only: the
// approval flow and its enforcement are unchanged.

class FakeProvider implements CallProvider {
  readonly name = "simulated";
  readonly sessions = new Map<string, CallSession>();
  async start(session: CallSession) {
    this.sessions.set(session.taskId, session);
  }
  async hangup() {}
}

async function liveSession() {
  const provider = new FakeProvider();
  const calls = new CallService(new InMemoryTaskStore(), new EventBus(), new HeuristicBrain(), provider, {
    maxConcurrentCalls: 5,
    maxCallsPerDay: 50,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger: { info: () => {}, warn: () => {}, error: () => {} },
  });
  const task = calls.create("owner", { targetName: "라 파스타", phoneNumber: "02-111-0000", goal: "예약", language: "ko", requesterName: "김민수" });
  await vi.waitFor(() => expect(calls.get("owner", task.id).status).toBe("awaiting_approval"));
  await calls.approvePlan("owner", task.id);
  const session = provider.sessions.get(task.id)!;
  session.markRinging();
  session.markConnected();
  return { calls, id: task.id, session };
}

const ROWS: [string, unknown, "R2" | "R3"][] = [
  ["payment", "payment", "R3"],
  ["fee", "fee", "R3"],
  ["contract", "contract", "R3"],
  ["booking_confirm", "booking_confirm", "R2"],
  ["personal_info", "personal_info", "R2"],
  ["other", "other", "R2"],
  ["no kind", undefined, "R3"],
  ["unknown kind", "tip", "R3"],
];

describe("approval risk (REQ-019)", () => {
  it.each(ROWS)("%s (kind %s) → %s (AC-019a)", async (_name, kind, risk) => {
    const { calls, id, session } = await liveSession();
    void session.requestApproval("진행할까요?", kind === undefined ? undefined : { kind });
    expect(calls.get("owner", id).approvals[0]!.risk).toBe(risk);
  });

  it("the pure mapping matches the same table", () => {
    for (const [, kind, risk] of ROWS) expect(approvalRisk(kind as ApprovalKind | undefined)).toBe(risk);
  });

  it("an R3 approval without a kind is still answered as before; the server does not enforce buttons (AC-019c)", async () => {
    const { calls, id, session } = await liveSession();
    const decision = session.requestApproval("진행할까요?");
    const approval = calls.get("owner", id).approvals[0]!;
    expect(approval.risk).toBe("R3");
    calls.respondToApproval("owner", id, approval.id, { approve: true });
    await expect(decision).resolves.toMatchObject({ approved: true, reason: "user_approved" });
  });
});
