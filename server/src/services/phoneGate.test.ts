import { describe, expect, it, vi } from "vitest";
import { quietLog } from "../agent/__fixtures__/harness.js";
import type { PhoneGate, VerifiedPhone } from "../auth/phone/phoneVerification.js";
import type { CallBrain } from "../brain/types.js";
import type { CallPlan } from "../domain/types.js";
import { DEFAULT_USER_LIMITS, MemoryUserQuota } from "../domain/userQuota.js";
import { EventBus } from "../events/eventBus.js";
import type { CallProvider, CallSession } from "../providers/types.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { CallService } from "./callService.js";
import { callStarterFor } from "./runCallStarter.js";

// SPEC-AUTH-001 REQ-016, REQ-012 (AC-016 a-d, AC-012 h): a real-call accounts server dials only for a confirmed number,
// says only that number back, and counts the calls of a number whoever confirmed it.

const PLAN: CallPlan = { openingLine: "안녕하세요", steps: [], questionsToAsk: [], approvalPoints: [], fallback: "" };
const CALL = { targetName: "라 파스타", phoneNumber: "02-1234-5678", goal: "영업시간 문의", requesterName: "김민수" };
const MINE = "+821012345678";
const OTHER = "+821077776666";

/** A pretend real-call provider: it records every dial and never ends a call by itself. */
class Dialer implements CallProvider {
  readonly name = "simulated" as const;
  readonly dialed: string[] = [];
  /** The callback number each dialed call's task carries when it dials (what the live agent is told). */
  readonly said: (string | undefined)[] = [];
  async start(session: CallSession): Promise<void> {
    this.dialed.push(session.taskId);
    this.said.push(session.task().callbackNumber);
  }
  async hangup(): Promise<void> {}
}

/** The confirmed numbers, as PhoneVerificationService answers them; tests move a number between users. */
class Phones implements PhoneGate {
  readonly numbers = new Map<string, string>();
  verified(userId: string): VerifiedPhone | undefined {
    const number = this.numbers.get(userId);
    return number === undefined ? undefined : { number, subject: `phone:${number}` };
  }
}

function setup({ requirePhone = true, gate = true, perDayCalls = 10 }: { requirePhone?: boolean; gate?: boolean; perDayCalls?: number } = {}) {
  const clock = { now: new Date("2026-12-02T03:00:00.000Z") };
  const phones = new Phones();
  const provider = new Dialer();
  const brain: CallBrain = {
    name: "heuristic",
    createPlan: async () => PLAN,
    summarize: async () => ({ result: "success", summary: "요약", keyFacts: [], followUps: [] }),
    draftIntake: async () => ({ targetName: "라 파스타", goal: "예약", conditions: [], context: null, source: "llm" }),
  };
  const quota = new MemoryUserQuota({ ...DEFAULT_USER_LIMITS, concurrentCalls: 50, pendingScheduled: 50, perDay: { ...DEFAULT_USER_LIMITS.perDay, calls: perDayCalls, task_create: 100 } }, () => clock.now);
  const bus = new EventBus();
  const calls = new CallService(new InMemoryTaskStore(), bus, brain, provider, {
    maxConcurrentCalls: 100,
    maxCallsPerDay: 1000,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger: quietLog,
    clock: () => clock.now,
    quota,
    ...(gate && { phones }),
    requirePhone,
  });
  return { calls, phones, provider, clock, bus, brain };
}

const refused = (work: () => unknown) => {
  try {
    work();
  } catch (error) {
    return (error as { statusCode: number; code: string }).code;
  }
  return "created";
};

describe("a real-call accounts server needs a confirmed number (AC-016 a)", () => {
  it("dialing now, starting by itself, a schedule and a run's call are all phone_verification_required; nothing dials", async () => {
    const s = setup();
    expect(refused(() => s.calls.create("a", CALL))).toBe("phone_verification_required");
    expect(refused(() => s.calls.create("a", CALL, { autoStart: true }))).toBe("phone_verification_required");
    expect(refused(() => s.calls.create("a", CALL, { callAt: "2026-12-02T05:00:00.000Z" }))).toBe("phone_verification_required");
    await expect(callStarterFor(s.calls, s.bus).createTask("a", CALL)).rejects.toMatchObject({ statusCode: 403, code: "phone_verification_required" });
    expect(s.calls.list("a")).toEqual([]);
    expect(s.provider.dialed).toEqual([]);
  });

  it("a number confirmed after the task was made is checked again when the call starts", async () => {
    const s = setup();
    s.phones.numbers.set("a", MINE);
    const task = s.calls.create("a", CALL);
    await vi.waitFor(() => expect(s.calls.get("a", task.id).status).toBe("awaiting_approval"));
    s.phones.numbers.delete("a");
    await expect(s.calls.approvePlan("a", task.id)).rejects.toMatchObject({ code: "phone_verification_required" });
    expect(s.provider.dialed).toEqual([]);
    s.phones.numbers.set("a", MINE);
    await s.calls.approvePlan("a", task.id);
    expect(s.provider.dialed).toEqual([task.id]);
  });
});

describe("the callback number is the confirmed one (AC-016 b)", () => {
  it("another number is 400 callback_not_verified; the confirmed one, in any spelling, is taken", () => {
    const s = setup();
    s.phones.numbers.set("a", MINE);
    expect(refused(() => s.calls.create("a", { ...CALL, callbackNumber: "010-9999-0000" }))).toBe("callback_not_verified");
    expect(s.calls.create("a", { ...CALL, callbackNumber: "010-1234-5678" }).callbackNumber).toBe(MINE);
  });

  it("owner decision 2026-12-26: without a callback number the plan and the call get the confirmed one; nothing stale is stored", async () => {
    const s = setup();
    const createPlan = vi.spyOn(s.brain, "createPlan");
    s.phones.numbers.set("a", MINE);
    const task = s.calls.create("a", CALL);
    expect(task.callbackNumber).toBeUndefined();
    await vi.waitFor(() => expect(s.calls.get("a", task.id).status).toBe("awaiting_approval"));
    expect(createPlan.mock.calls[0]![0].callbackNumber).toBe(MINE);
    await s.calls.approvePlan("a", task.id);
    expect(s.provider.said).toEqual([MINE]);
  });

  it("PR④ re-review S-B: a plan waiting for approval calls with the number confirmed when it is approved", async () => {
    const s = setup();
    s.phones.numbers.set("a", MINE);
    const task = s.calls.create("a", CALL);
    await vi.waitFor(() => expect(s.calls.get("a", task.id).status).toBe("awaiting_approval"));
    s.phones.numbers.set("a", OTHER);
    await expect(s.calls.approvePlan("a", task.id)).resolves.toBeDefined();
    expect(s.provider.said).toEqual([OTHER]);
  });

  it("PR④ re-review S-B: a schedule calls at its time with the number confirmed then", async () => {
    const s = setup();
    const createPlan = vi.spyOn(s.brain, "createPlan");
    s.phones.numbers.set("a", MINE);
    const task = s.calls.create("a", { ...CALL, language: "ko" }, { callAt: "2026-12-02T03:30:00.000Z" });
    expect(task.callbackNumber).toBeUndefined();
    s.phones.numbers.set("a", OTHER);
    s.clock.now = new Date("2026-12-02T03:30:00.000Z");
    expect(s.calls.fireScheduled(task.id)).toMatchObject({ event: "fire" });
    await vi.waitFor(() => expect(s.provider.dialed).toEqual([task.id]));
    expect(createPlan.mock.calls.at(-1)![0].callbackNumber).toBe(OTHER);
    expect(s.provider.said).toEqual([OTHER]);
  });

  it("a run's call says the confirmed number", async () => {
    const s = setup();
    s.phones.numbers.set("a", MINE);
    const { id } = await callStarterFor(s.calls, s.bus).createTask("a", { ...CALL, language: "ko" });
    await vi.waitFor(() => expect(s.provider.dialed).toEqual([id]));
    expect(s.provider.said).toEqual([MINE]);
  });

  it("a number the user sent is still compared after a change: the old one is callback_not_verified", async () => {
    const s = setup();
    s.phones.numbers.set("a", MINE);
    const task = s.calls.create("a", { ...CALL, callbackNumber: "010-1234-5678" });
    await vi.waitFor(() => expect(s.calls.get("a", task.id).status).toBe("awaiting_approval"));
    s.phones.numbers.set("a", OTHER);
    await expect(s.calls.approvePlan("a", task.id)).rejects.toMatchObject({ code: "callback_not_verified" });
    expect(s.provider.dialed).toEqual([]);
  });

  it("a practice accounts server takes a number nobody confirmed, and fills in none", async () => {
    const s = setup({ requirePhone: false });
    s.phones.numbers.set("a", MINE);
    expect(s.calls.create("a", { ...CALL, callbackNumber: "010-9999-0000" }).callbackNumber).toBe("+821099990000");
    const task = s.calls.create("a", CALL);
    expect(task.callbackNumber).toBeUndefined();
    await vi.waitFor(() => expect(s.calls.get("a", task.id).status).toBe("awaiting_approval"));
    await s.calls.approvePlan("a", task.id);
    expect(s.provider.said).toEqual([undefined]);
  });
});

describe("a schedule whose number was unconfirmed meanwhile (AC-016 c)", () => {
  it("is not dialed at its time and says why", async () => {
    const s = setup();
    s.phones.numbers.set("a", MINE);
    const task = s.calls.create("a", CALL, { callAt: "2026-12-02T03:30:00.000Z" });
    // REQ-015: another account confirmed the same number.
    s.phones.numbers.delete("a");
    s.clock.now = new Date("2026-12-02T03:30:00.000Z");
    expect(s.calls.fireScheduled(task.id)).toMatchObject({ event: "blocked", code: "phone_verification_required" });
    const after = s.calls.get("a", task.id);
    expect(after.status).toBe("failed");
    expect(after.error).toContain("휴대폰 번호 확인이 풀려");
    expect(s.provider.dialed).toEqual([]);
  });

  it("a confirmed number that the stored callback number no longer matches is not dialed either", () => {
    const s = setup();
    s.phones.numbers.set("a", MINE);
    const task = s.calls.create("a", { ...CALL, callbackNumber: MINE }, { callAt: "2026-12-02T03:30:00.000Z" });
    s.phones.numbers.set("a", "+821077776666");
    s.clock.now = new Date("2026-12-02T03:30:00.000Z");
    expect(s.calls.fireScheduled(task.id)).toMatchObject({ event: "blocked", code: "callback_not_verified" });
    expect(s.provider.dialed).toEqual([]);
  });
});

describe("practice and static servers are not stopped (AC-016 d)", () => {
  it("without requirePhone, or without a gate at all, an unconfirmed user calls as before", async () => {
    for (const s of [setup({ requirePhone: false }), setup({ requirePhone: false, gate: false })]) {
      const task = s.calls.create("a", CALL);
      await vi.waitFor(() => expect(s.calls.get("a", task.id).status).toBe("awaiting_approval"));
      await s.calls.approvePlan("a", task.id);
      expect(s.provider.dialed).toEqual([task.id]);
    }
  });
});

describe("calls are counted on the confirmed number too (AC-012 h)", () => {
  it("A and B confirm the same number in turn; 10 calls between them, the eleventh is 429 for either, deleting changes nothing", async () => {
    const s = setup();
    const dial = async (user: string) => {
      const task = s.calls.create(user, CALL);
      await vi.waitFor(() => expect(s.calls.get(user, task.id).status).toBe("awaiting_approval"));
      return task.id;
    };
    s.phones.numbers.set("a", MINE);
    for (let i = 0; i < 5; i++) await s.calls.approvePlan("a", await dial("a"));
    // REQ-015: B takes the number over; A has none now.
    s.phones.numbers.delete("a");
    s.phones.numbers.set("b", MINE);
    for (let i = 0; i < 5; i++) await s.calls.approvePlan("b", await dial("b"));
    expect(s.provider.dialed).toHaveLength(10);
    const eleventh = await dial("b");
    await expect(s.calls.approvePlan("b", eleventh)).rejects.toMatchObject({ statusCode: 429, code: "daily_limit" });
    // A confirms it again: still the same number's day.
    s.phones.numbers.delete("b");
    s.phones.numbers.set("a", MINE);
    await expect(s.calls.approvePlan("a", await dial("a"))).rejects.toMatchObject({ code: "daily_limit" });
    for (const task of s.calls.list("b")) await s.calls.cancel("b", task.id);
    for (const task of s.calls.list("b")) s.calls.delete("b", task.id);
    await expect(s.calls.approvePlan("a", await dial("a"))).rejects.toMatchObject({ code: "daily_limit" });
    expect(s.provider.dialed).toHaveLength(10);
  });

  it("a user with another number keeps their own day", async () => {
    const s = setup({ perDayCalls: 1 });
    s.phones.numbers.set("a", MINE);
    s.phones.numbers.set("b", "+821077776666");
    for (const user of ["a", "b"]) {
      const task = s.calls.create(user, CALL);
      await vi.waitFor(() => expect(s.calls.get(user, task.id).status).toBe("awaiting_approval"));
      await s.calls.approvePlan(user, task.id);
      expect(s.provider.dialed).toContain(task.id);
    }
  });
});
