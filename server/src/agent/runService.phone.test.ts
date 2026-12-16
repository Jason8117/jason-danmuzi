import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, describe, expect, it, vi } from "vitest";
import { HeuristicBrain } from "../brain/heuristicBrain.js";
import type { CallTask } from "../domain/types.js";
import { EventBus } from "../events/eventBus.js";
import type { PlaceSearch } from "../places/placeSearch.js";
import { SimulatedCallProvider } from "../providers/simulatedProvider.js";
import type { CallProvider, CallSession } from "../providers/types.js";
import { CallService } from "../services/callService.js";
import { callStarterFor } from "../services/runCallStarter.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { type Harness, captureLog, harness, plan } from "./__fixtures__/harness.js";
import { JsonFileRunStore } from "./runStore.js";
import { publicRun } from "./runView.js";
import { RunServiceError } from "./runService.js";
import type { AgentRun } from "./types.js";

// SPEC-AGENT-001 M2: phone.call through the existing CallService (REQ-001, REQ-018; AC-001c/d, AC-018a~g).
// Simulated provider or a hand-driven fake provider only (D-6).

const quiet = { info: () => {}, warn: () => {}, error: () => {} };

class HandProvider implements CallProvider {
  readonly name = "simulated";
  readonly sessions = new Map<string, CallSession>();
  readonly hangups: string[] = [];
  async start(session: CallSession) {
    this.sessions.set(session.taskId, session);
  }
  async hangup(id: string) {
    this.hangups.push(id);
  }
}

function callService(provider: CallProvider, store = new InMemoryTaskStore(), bus = new EventBus(), limits = { maxConcurrentCalls: 5 }) {
  const calls = new CallService(store, bus, new HeuristicBrain(), provider, {
    maxConcurrentCalls: limits.maxConcurrentCalls,
    maxCallsPerDay: 50,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger: quiet,
  });
  return { calls, bus, store };
}

const places = (found: { name: string; phone: string | null }[]): PlaceSearch => ({
  source: "simulated",
  search: async () => ({
    source: "simulated",
    places: found.map((place, i) => ({
      id: `p${i}`,
      name: place.name,
      category: null,
      address: null,
      distanceM: null,
      phone: place.phone,
      phoneNumber: place.phone === null ? null : place.phone.startsWith("+") ? place.phone : `+82${place.phone.replace(/\D/g, "").slice(1)}`,
      phoneCheck: place.phone === null ? "missing" : place.phone.startsWith("112") ? "blocked" : "ok",
    })),
  }),
});

let h: Harness;
afterEach(() => h?.cleanup());

async function phoneRun(args: object, opts: { provider?: CallProvider; text?: string; places?: PlaceSearch; extra?: object; limits?: { maxConcurrentCalls: number } } = {}) {
  const provider = opts.provider ?? new SimulatedCallProvider(1000);
  const svc = callService(provider, undefined, undefined, opts.limits);
  h = harness({
    replies: [{ steps: [plan.phone(args)] }],
    calls: callStarterFor(svc.calls, svc.bus),
    places: opts.places,
    requesterName: "김민수",
    ...opts.extra,
  });
  let run = await h.service.create("owner", { text: opts.text ?? "02-111-0000 라 파스타에 예약 문의 전화해 줘" });
  await h.service.settled(run.id);
  run = h.service.get("owner", run.id);
  if (run.status === "awaiting_plan_approval") {
    h.service.approvePlan("owner", run.id, run.planVersion);
    // A request-number call is approved by [시작] (owner review 1) and its call task starts at once: wait until the
    // step is running or the run stops for the user, not for the whole call.
    await vi.waitFor(() => {
      const now = h.service.get("owner", run.id);
      expect(now.status !== "running" || now.steps[0]!.status === "running").toBe(true);
    });
  }
  return { ...svc, provider, run: h.service.get("owner", run.id) };
}

const confirmOf = (run: AgentRun) => run.steps[0]!.confirm!;

async function approveCall(run: AgentRun, extra: object = {}) {
  // Nothing to answer when [시작] already approved the call (a request number shown on the plan card).
  if (confirmOf(run).approvedAtStart) return;
  h.service.confirmStep("owner", run.id, run.steps[0]!.id, { confirmId: confirmOf(run).id, decision: "approve", via: "button", ...extra });
}

async function finished(runId: string): Promise<AgentRun> {
  await vi.waitFor(() => expect(["completed", "failed", "canceled"]).toContain(h.service.get("owner", runId).status), { timeout: 5000 });
  return h.service.get("owner", runId);
}

describe("number sources (AC-018a)", () => {
  it("request: the plan card shows the full number and its source; [시작] places it; one existing-shape call task; result copied back", async () => {
    const { calls, run } = await phoneRun({ numberSource: "request", numberRef: "request:1" });
    // Owner review 1: the number from the request is on the plan card, so [시작] approves the call; no second card.
    expect(publicRun(run).steps[0]!.startPreview).toMatchObject({ sourceLabel: "요청에서", number: "+8221110000", to: "라 파스타에 전화" });
    expect(publicRun(run).steps[0]!.confirm).toMatchObject({ status: "approved", approvedAtStart: true, call: { source: "request", number: "+8221110000" } });
    expect(run.records.some((r) => r.type === "confirm_requested")).toBe(false);
    const done = await finished(run.id);
    expect(done.status).toBe("completed");
    const [task] = calls.list("owner");
    expect(task).toMatchObject({ phoneNumber: "+8221110000", targetName: "라 파스타", requesterName: "김민수", status: "completed" });
    expect(done.steps[0]).toMatchObject({ status: "done", callTaskId: task!.id });
    expect(done.steps[0]!.output!.summary.length).toBeGreaterThan(0);
    for (const record of done.records) expect(record.text).not.toMatch(/111-?0000|\+8221110000/);
  });

  it("place: the server searches; the card shows the candidate number and 'place search' source", async () => {
    const { calls, run } = await phoneRun(
      { numberSource: "place", placeQuery: "라 파스타 강남" },
      { places: places([{ name: "라 파스타 강남점", phone: "02-333-4444" }]) },
    );
    const call = publicRun(run).steps[0]!.confirm!.call!;
    expect(call).toMatchObject({ source: "place", sourceLabel: "장소 검색: 라 파스타 강남" });
    expect(call.candidates).toEqual([{ label: "라 파스타 강남점", number: "+8223334444" }]);
    await approveCall(run);
    await finished(run.id);
    expect(calls.list("owner")[0]!.phoneNumber).toBe("+8223334444");
  });

  it("contact: the card has the name to look up and no number; the app's number is checked and stored", async () => {
    const { calls, run } = await phoneRun({ numberSource: "contact", contactQuery: "엄마" });
    const call = publicRun(run).steps[0]!.confirm!.call!;
    expect(call).toEqual({ source: "contact", sourceLabel: "연락처에서 '엄마'", contactQuery: "엄마" });
    await approveCall(run, { contactNumber: "010-5555-6666" });
    const done = await finished(run.id);
    expect(done.steps[0]!.confirm!.call!.number).toBe("+821055556666");
    expect(calls.list("owner")[0]!.phoneNumber).toBe("+821055556666");
  });
});

describe("hand-offs and refusals (AC-018b, AC-018c, AC-018f)", () => {
  it("found: no call task, the run waits for the user with the page-number hand-off", async () => {
    const { calls, run } = await phoneRun({ numberSource: "found" });
    expect(run.status).toBe("waiting_user");
    expect(run.steps[0]).toMatchObject({ status: "handoff", handoff: { reason: "found_number" } });
    expect(run.records.find((r) => r.type === "handoff_requested")!.text).toContain("페이지에서 찾은 번호로는 콜비가 걸지 않아요");
    expect(calls.list("owner")).toHaveLength(0);
  });

  it("place with several candidates needs numberChoice; contact approval needs contactNumber (400)", async () => {
    let { run } = await phoneRun(
      { numberSource: "place", placeQuery: "라 파스타" },
      { places: places([{ name: "A", phone: "02-333-4441" }, { name: "B", phone: "02-333-4442" }]) },
    );
    await expect(approveCall(run)).rejects.toMatchObject({ statusCode: 400 });
    await expect(approveCall(run, { numberChoice: 5 })).rejects.toMatchObject({ statusCode: 400 });
    await approveCall(run, { numberChoice: 1 });
    expect((await finished(run.id)).steps[0]!.confirm!.call!.number).toBe("+8223334442");

    h.cleanup();
    ({ run } = await phoneRun({ numberSource: "contact", contactQuery: "엄마" }));
    await expect(approveCall(run)).rejects.toMatchObject({ statusCode: 400 });
    await expect(approveCall(run, { contactNumber: "abc" })).rejects.toMatchObject({ statusCode: 400 });
    expect(h.service.get("owner", run.id).status).toBe("awaiting_confirm");
  });

  it.each([
    ["request without a number in the text", { numberSource: "request", numberRef: "request:1" }, "번호 없는 요청", undefined, "no_number"],
    ["place search with no result", { numberSource: "place", placeQuery: "없는 곳" }, undefined, [], "no_number"],
    ["place search with only a blocked number", { numberSource: "place", placeQuery: "경찰" }, undefined, [{ name: "x", phone: "112" }], "number_blocked"],
  ])("%s → failed step, no call task (AC-018c)", async (_name, args, text, found, code) => {
    const { calls, run } = await phoneRun(args, { text, places: found ? places(found) : places([]) });
    expect(run).toMatchObject({ status: "failed", failureCode: code, steps: [{ status: "failed" }] });
    expect(calls.list("owner")).toHaveLength(0);
  });

  it.each(["contact_not_found", "contact_permission_denied"])("contact hand-off %s is not a rejection (AC-018f)", async (reason) => {
    const { run } = await phoneRun({ numberSource: "contact", contactQuery: "엄마" });
    h.service.confirmStep("owner", run.id, run.steps[0]!.id, { confirmId: confirmOf(run).id, decision: "handoff", via: "button", reason });
    const now = h.service.get("owner", run.id);
    expect(now.status).toBe("waiting_user");
    expect(now.steps[0]).toMatchObject({ status: "handoff", handoff: { reason }, confirm: { status: "handed_off" } });
    expect(now.failureCode).toBeUndefined();
    expect(now.records.find((r) => r.type === "handoff_requested")).toMatchObject({ actor: "system" });
  });

  it("hand-off without a reason, or on a request-source step, is 400", async () => {
    let { run } = await phoneRun({ numberSource: "contact", contactQuery: "엄마" });
    expect(() => h.service.confirmStep("owner", run.id, run.steps[0]!.id, { confirmId: confirmOf(run).id, decision: "handoff", via: "button" })).toThrow(RunServiceError);
    h.cleanup();
    ({ run } = await phoneRun({ numberSource: "request", numberRef: "request:1" }));
    expect(() =>
      h.service.confirmStep("owner", run.id, run.steps[0]!.id, { confirmId: confirmOf(run).id, decision: "handoff", via: "button", reason: "contact_not_found" }),
    ).toThrow(RunServiceError);
  });

  it("after a no-output hand-off, dependents are skipped, the rest runs, and the run completes partially (M-4)", async () => {
    const svc = callService(new SimulatedCallProvider(1000));
    h = harness({
      replies: [{ steps: [plan.phone({ numberSource: "contact", contactQuery: "엄마" }), plan.doc("통화 정리", { dependsOn: [0] }), plan.doc("별도 메모")] }],
      calls: callStarterFor(svc.calls, svc.bus),
    });
    let run = await h.service.create("owner", { text: "엄마한테 전화하고 정리해 줘" });
    await h.service.settled(run.id);
    h.service.approvePlan("owner", run.id, 1);
    await h.service.settled(run.id);
    run = h.service.get("owner", run.id);
    h.service.confirmStep("owner", run.id, run.steps[0]!.id, { confirmId: confirmOf(run).id, decision: "handoff", via: "button", reason: "contact_not_found" });
    h.service.handoffDone("owner", run.id);
    await h.service.settled(run.id);
    run = h.service.get("owner", run.id);
    expect(run.status).toBe("completed");
    expect(run.failureCode).toBeUndefined();
    expect(run.result!.outcome).toBe("partial");
    expect(run.steps.map((s) => s.status)).toEqual(["handoff", "skipped", "done"]);
  });
});

describe("call task follow-up (AC-018d)", () => {
  it("a canceled call task fails the step (call_canceled) and the run", async () => {
    const provider = new HandProvider();
    const { calls, run } = await phoneRun({ numberSource: "request", numberRef: "request:1" }, { provider });
    await approveCall(run);
    await vi.waitFor(() => expect(calls.list("owner")[0]?.status).toBe("dialing"));
    await calls.cancel("owner", calls.list("owner")[0]!.id);
    const done = await finished(run.id);
    expect(done).toMatchObject({ status: "failed", failureCode: "call_canceled", steps: [{ status: "failed" }] });
  });

  it("a call stuck awaiting approval past AGENT_CALL_START_TIMEOUT_SEC is canceled: call_not_started", async () => {
    const { calls, run } = await phoneRun(
      { numberSource: "request", numberRef: "request:1" },
      { provider: new HandProvider(), limits: { maxConcurrentCalls: 0 }, extra: { callStartTimeoutMs: 80 } },
    );
    await approveCall(run);
    await vi.waitFor(() => expect(calls.list("owner")[0]?.autoStartBlocked).toBeDefined());
    const done = await finished(run.id);
    expect(done).toMatchObject({ status: "failed", failureCode: "call_not_started" });
    expect(calls.list("owner")[0]!.status).toBe("canceled");
  });
});

describe("cancel and restart with calls (AC-001c, AC-001d)", () => {
  it("canceling a run hangs up its connected call through CallService.cancel; finished calls are untouched", async () => {
    const provider = new HandProvider();
    const { calls, run } = await phoneRun({ numberSource: "request", numberRef: "request:1" }, { provider });
    await approveCall(run);
    await vi.waitFor(() => expect(provider.sessions.size).toBe(1));
    const session = [...provider.sessions.values()][0]!;
    session.markRinging();
    session.markConnected();
    session.appendTranscript("callee", "네 라 파스타입니다");
    const canceled = await h.service.cancel("owner", run.id);
    expect(canceled.status).toBe("canceled");
    expect(provider.hangups).toEqual([calls.list("owner")[0]!.id]);
    await vi.waitFor(() => expect(calls.list("owner")[0]!.status).toBe("completed"));
  });

  it("idle_timeout cancels the run's call task waiting for approval", async () => {
    let now = Date.parse("2026-12-06T00:00:00.000Z");
    const svc = callService(new HandProvider(), undefined, undefined, { maxConcurrentCalls: 0 });
    const blocked = svc.calls.create(
      "owner", { targetName: "x", phoneNumber: "02-111-0000", goal: "g", language: "ko", requesterName: "r" },
      { autoStart: true },
    );
    const unrelated = svc.calls.create("owner", { targetName: "y", phoneNumber: "02-111-0001", goal: "g", language: "ko", requesterName: "r" });
    await vi.waitFor(() => expect(svc.calls.get("owner", blocked.id).status).toBe("awaiting_approval"));
    await vi.waitFor(() => expect(svc.calls.get("owner", unrelated.id).status).toBe("awaiting_approval"));
    h = harness({ replies: [{ steps: [plan.calendar()] }], calls: callStarterFor(svc.calls, svc.bus), clock: () => new Date(now) });
    const run = await h.service.create("owner", { text: "x" });
    const stored = h.store.get(run.id)!;
    stored.status = "waiting_user";
    stored.steps[0]!.callTaskId = blocked.id;
    now += 8 * 24 * 3600_000;
    await h.service.sweep();
    expect(h.store.get(run.id)).toMatchObject({ status: "canceled", cancelReason: "idle_timeout" });
    expect(svc.calls.get("owner", blocked.id).status).toBe("canceled");
    expect(svc.calls.get("owner", unrelated.id).status).toBe("awaiting_approval");
  });

  it("restart: after recoverInterruptedTasks, the interrupted run's waiting call task is canceled; unrelated ones stay (AC-001c)", async () => {
    const dir = mkdtempSync(join(tmpdir(), "restart-"));
    try {
      const at = "2026-12-06T00:00:00.000Z";
      const task = (id: string): CallTask => ({
        id,
        version: 1,
        status: "awaiting_approval",
        autoStart: true,
        autoStartBlocked: { code: "too_many_active_calls", message: "m" },
        targetName: "x",
        phoneNumber: "+82211110000",
        goal: "g",
        language: "ko",
        requesterName: "r",
        transcript: [],
        approvals: [],
        provider: "simulated",
        createdAt: at,
        updatedAt: at,
        plan: { openingLine: "o", steps: [], questionsToAsk: [], approvalPoints: [], fallback: "f" },
      });
      const tasks = new InMemoryTaskStore();
      tasks.save(task("run-task"));
      tasks.save(task("other-task"));
      const svc = callService(new HandProvider(), tasks);
      const path = join(dir, "runs.json");
      const runStore = await JsonFileRunStore.open(path);
      runStore.save({
        id: "b1111111-1111-4111-8111-111111111111",
        version: 1,
        planVersion: 1,
        status: "running",
        request: "x",
        language: "ko",
        steps: [
          {
            id: "s",
            index: 0,
            tool: "phone.call",
            args: { target: "x", goal: "g", numberSource: "request", numberRef: "request:1" },
            purpose: "p",
            proposedRisk: "R2",
            risk: "R2",
            riskReasons: ["ai", "tool", "recipient"],
            category: "general",
            status: "running",
            evidence: [],
            callTaskId: "run-task",
          },
        ],
        records: [],
        replans: 0,
        createdAt: at,
        updatedAt: at,
      });
      await svc.calls.recoverInterruptedTasks();
      const log = captureLog();
      h = harness({ store: runStore, calls: callStarterFor(svc.calls, svc.bus), logger: log.logger });
      await h.service.recover();
      expect(h.store.get("b1111111-1111-4111-8111-111111111111")).toMatchObject({ status: "failed", failureCode: "interrupted" });
      expect(svc.calls.get("owner", "run-task").status).toBe("canceled");
      expect(svc.calls.get("owner", "other-task").status).toBe("awaiting_approval");
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });
});

describe("place candidates stay in memory (AC-018g)", () => {
  it("candidates reach only the public view while pending; runs.json, records and logs never hold them", async () => {
    const dir = mkdtempSync(join(tmpdir(), "cand-"));
    try {
      const path = join(dir, "runs.json");
      const log = captureLog();
      const svc = callService(new SimulatedCallProvider(1000));
      h = harness({
        replies: [{ steps: [plan.phone({ numberSource: "place", placeQuery: "라 파스타" })] }],
        calls: callStarterFor(svc.calls, svc.bus),
        places: places([{ name: "A", phone: "02-333-4441" }, { name: "B", phone: "02-333-4442" }, { name: "C", phone: "02-333-4443" }]),
        store: await JsonFileRunStore.open(path, { debounceMs: 1 }),
        logger: log.logger,
      });
      let run = await h.service.create("owner", { text: "라 파스타 예약 문의" });
      await h.service.settled(run.id);
      h.service.approvePlan("owner", run.id, 1);
      await h.service.settled(run.id);
      run = h.service.get("owner", run.id);
      expect(publicRun(run).steps[0]!.confirm!.call!.candidates).toHaveLength(3);
      await h.store.flush();
      const pendingFile = readFileSync(path, "utf8");
      for (const n of ["33334441", "33334442", "33334443", "333-444"]) {
        expect(pendingFile).not.toContain(n);
        expect(JSON.stringify(run.records)).not.toContain(n);
        expect(JSON.stringify(log.lines)).not.toContain(n);
      }
      await approveCall(run, { numberChoice: 2 });
      await finished(run.id);
      await h.store.flush();
      const doneFile = readFileSync(path, "utf8");
      expect(doneFile).toContain("+8223334443");
      expect(doneFile).not.toContain("+8223334441");
      expect(publicRun(h.service.get("owner", run.id)).steps[0]!.confirm!.call).not.toHaveProperty("candidates");
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });
});
