import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, describe, expect, it, vi } from "vitest";
import { HeuristicBrain } from "../brain/heuristicBrain.js";
import type { CallBrain } from "../brain/types.js";
import type { CallPlan, CallTask, CallTaskInput, ProviderId } from "../domain/types.js";
import { EventBus } from "../events/eventBus.js";
import type { Logger } from "../logger.js";
import type { CallProvider, CallSession } from "../providers/types.js";
import { InMemoryTaskStore, JsonFileTaskStore, type TaskStore } from "../store/taskStore.js";
import { CallService, type CallServiceOptions } from "./callService.js";
import { ScheduleRunner, schedulerStartInfo } from "./scheduler.js";

const PLAN: CallPlan = { openingLine: "안녕하세요", steps: ["용건"], questionsToAsk: [], approvalPoints: [], fallback: "마무리" };
const CALL_AT = "2026-12-03T10:00:00+09:00";
const GOAL = "모닝콜: 일어나라고 깨워 주기";
const NAME = "단무지";

const INPUT: CallTaskInput = {
  targetName: NAME,
  phoneNumber: "010-1234-5678",
  goal: GOAL,
  language: "ko",
  requesterName: "제이슨",
  targetKind: "person",
};

class FakeProvider implements CallProvider {
  readonly starts: string[] = [];
  readonly hangups: string[] = [];
  readonly sessions = new Map<string, CallSession>();
  constructor(readonly name: ProviderId = "simulated") {}
  async start(session: CallSession): Promise<void> {
    this.starts.push(session.taskId);
    this.sessions.set(session.taskId, session);
  }
  async hangup(taskId: string): Promise<void> {
    this.hangups.push(taskId);
  }
}

/** A store whose flushes wait for the test, or fail when told to. */
class HeldFlushStore extends InMemoryTaskStore {
  held: { resolve: () => void; reject: (error: Error) => void }[] = [];
  override flush(): Promise<void> {
    return new Promise((resolve, reject) => this.held.push({ resolve, reject }));
  }
}

function recordingLogger() {
  const entries: { level: string; obj: Record<string, unknown>; msg: string }[] = [];
  const logger: Logger = {
    info: (obj, msg) => entries.push({ level: "info", obj: obj as Record<string, unknown>, msg }),
    warn: (obj, msg) => entries.push({ level: "warn", obj: obj as Record<string, unknown>, msg }),
    error: (obj, msg) => entries.push({ level: "error", obj: obj as Record<string, unknown>, msg }),
  };
  return { logger, entries, events: () => entries.map((e) => e.obj.event).filter(Boolean) };
}

const brain: CallBrain = {
  name: "heuristic",
  createPlan: () => new Promise<CallPlan>(() => {}),
  async summarize() {
    return { result: "success", summary: "요약", keyFacts: [], followUps: [] };
  },
};

function liveTask(id: string, status: CallTask["status"], extra: Partial<CallTask> = {}): CallTask {
  return {
    ...INPUT,
    phoneNumber: "+821099990000",
    id,
    version: 1,
    status,
    plan: PLAN,
    transcript: [],
    approvals: [],
    provider: "simulated",
    createdAt: "2026-12-02T00:00:00.000Z",
    updatedAt: "2026-12-02T00:00:00.000Z",
    ...extra,
  };
}

function make(options: { store?: TaskStore; tasks?: CallTask[]; service?: Partial<CallServiceOptions>; at?: string } = {}) {
  const clock = { now: new Date(options.at ?? "2026-12-02T23:30:00+09:00") };
  const store = options.store ?? new InMemoryTaskStore();
  for (const task of options.tasks ?? []) store.save(task);
  const provider = new FakeProvider();
  const log = recordingLogger();
  const calls = new CallService(store, new EventBus(), brain, provider, {
    maxConcurrentCalls: 2,
    maxCallsPerDay: 30,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger: log.logger,
    clock: () => clock.now,
    ...options.service,
  });
  const runner = new ScheduleRunner(calls, log.logger);
  const at = (iso: string) => {
    clock.now = new Date(iso);
  };
  const schedule = (input: Partial<CallTaskInput> = {}, callAt = CALL_AT) =>
    calls.create("owner", { ...INPUT, ...input }, { callAt });
  return { store, provider, calls, runner, log, at, schedule, clock };
}

// Review 2026-12-02: no wall-clock waits. Every step here is a promise, an I/O callback or a zero-delay store timer,
// so the tests yield to the event loop a bounded number of rounds instead of racing a timeout under load.
const nextRound = () => new Promise<void>((resolve) => setImmediate(resolve));

/** Runs [check] after each event-loop round until it passes; fails with its last error after [rounds] rounds. */
async function until(check: () => void, rounds = 100_000): Promise<void> {
  let last: unknown;
  for (let i = 0; i < rounds; i++) {
    try {
      check();
      return;
    } catch (error) {
      last = error;
    }
    await nextRound();
  }
  throw last;
}

/** Lets queued work finish before asserting that something did NOT happen. */
async function settle(): Promise<void> {
  for (let i = 0; i < 50; i++) await nextRound();
}

afterEach(() => {
  vi.restoreAllMocks();
});

describe("ScheduleRunner fires due schedules (SPEC-SCHED-001 AC-005)", () => {
  it("(a) waits before callAt", async () => {
    const s = make();
    const task = s.schedule();
    s.at("2026-12-03T09:59:59+09:00");
    await s.runner.tick();
    await settle();
    expect(s.calls.get("owner", task.id).status).toBe("scheduled");
    expect(s.provider.starts).toEqual([]);
  });

  it("(b) fires once at callAt through planning and the auto-start path; a second tick does nothing", async () => {
    const s = make();
    const task = s.schedule();
    s.at("2026-12-03T10:00:00+09:00");
    const seen: string[] = [];
    const statuses = vi.spyOn(s.store, "save").mockImplementation(function (this: InMemoryTaskStore, t: CallTask) {
      if (t.id === task.id) seen.push(t.status);
      InMemoryTaskStore.prototype.save.call(this, t);
    });
    await s.runner.tick();
    expect(s.calls.get("owner", task.id).autoStart).toBe(true);
    await until(() => expect(s.provider.starts).toEqual([task.id]));
    expect(s.calls.get("owner", task.id).status).toBe("dialing");
    expect(s.calls.get("owner", task.id).callAt).toBe(CALL_AT);
    expect(seen).toEqual(["planning", "awaiting_approval", "dialing"]);
    statuses.mockRestore();
    await s.runner.tick();
    await settle();
    expect(s.provider.starts).toEqual([task.id]);
    expect(s.log.events()).toEqual(["fire"]);
    // Logs carry ids, events and lateness only: no goal, name or number (spec §4).
    const text = JSON.stringify(s.log.entries);
    for (const secret of [GOAL, NAME, "1234-5678", "+821012345678"]) expect(text).not.toContain(secret);
  });

  it("(c) one free seat: A fires, B stays scheduled and fires after A ends; B never waits for approval", async () => {
    const s = make({ tasks: [liveTask("live-1", "in_progress")] });
    const a = s.schedule();
    const b = s.schedule();
    s.at("2026-12-03T10:00:00+09:00");
    await s.runner.tick();
    expect(s.calls.get("owner", a.id).status).not.toBe("scheduled");
    expect(s.calls.get("owner", b.id).status).toBe("scheduled");
    expect(s.log.entries.find((e) => e.obj.taskId === b.id)?.obj).toMatchObject({ event: "deferred_concurrency" });
    await until(() => expect(s.provider.starts).toEqual([a.id]));

    await s.calls.cancel("owner", a.id);
    s.at("2026-12-03T10:05:00+09:00");
    await s.runner.tick();
    await until(() => expect(s.provider.starts).toEqual([a.id, b.id]));
    expect(s.calls.get("owner", b.id).status).toBe("dialing");
    expect(s.calls.get("owner", b.id).autoStartBlocked).toBeUndefined();
  });

  it("(d) both seats busy: deferred, then fires once a seat frees", async () => {
    const s = make({ tasks: [liveTask("live-1", "in_progress"), liveTask("live-2", "in_progress")] });
    const task = s.schedule();
    s.at("2026-12-03T10:00:00+09:00");
    await s.runner.tick();
    expect(s.calls.get("owner", task.id).status).toBe("scheduled");
    s.store.save({ ...s.store.get("live-2")!, status: "completed" });
    s.at("2026-12-03T10:05:00+09:00");
    await s.runner.tick();
    await until(() => expect(s.provider.starts).toEqual([task.id]));
  });

  it("(e) only one tick runs at a time", async () => {
    const store = new HeldFlushStore();
    const s = make({ store });
    const task = s.schedule();
    s.at("2026-12-03T10:00:00+09:00");
    const first = s.runner.tick();
    const second = s.runner.tick();
    await Promise.all([first, second]);
    await until(() => expect(store.held).toHaveLength(1));
    // The second tick returned at once; the first already moved the task on.
    await s.runner.tick();
    store.held[0]!.resolve();
    await until(() => expect(s.provider.starts).toEqual([task.id]));
    await settle();
    expect(s.provider.starts).toEqual([task.id]);
  });

  it("(f) a task canceled after the listing stays canceled; the other task still fires", async () => {
    const s = make({ service: { maxConcurrentCalls: 5 } });
    const a = s.schedule();
    const b = s.schedule();
    const list = s.calls.scheduledIds.bind(s.calls);
    vi.spyOn(s.calls, "scheduledIds").mockImplementation(() => {
      const ids = list();
      void s.calls.cancel("owner", a.id);
      return ids;
    });
    s.at("2026-12-03T10:00:00+09:00");
    await s.runner.tick();
    expect(s.calls.get("owner", a.id).status).toBe("canceled");
    await until(() => expect(s.provider.starts).toEqual([b.id]));
  });

  it("(g) one task throwing is logged as tick_failed; the others and the next tick go on", async () => {
    const s = make({ service: { maxConcurrentCalls: 5 } });
    const a = s.schedule();
    const b = s.schedule();
    const fire = s.calls.fireScheduled.bind(s.calls);
    let thrown = false;
    vi.spyOn(s.calls, "fireScheduled").mockImplementation((id) => {
      if (id === a.id && !thrown) {
        thrown = true;
        throw new Error("boom");
      }
      return fire(id);
    });
    s.at("2026-12-03T10:00:00+09:00");
    await s.runner.tick();
    expect(s.log.entries.find((e) => e.obj.event === "tick_failed")?.obj).toMatchObject({ taskId: a.id });
    await until(() => expect(s.provider.starts).toEqual([b.id]));
    await s.runner.tick();
    await until(() => expect(s.provider.starts).toEqual([b.id, a.id]));
  });

  it("(h) stale awaiting_approval and autoStartBlocked tasks do not take a seat", async () => {
    const s = make({
      tasks: [
        liveTask("blocked", "awaiting_approval", { autoStart: true, autoStartBlocked: { code: "too_many_active_calls", message: "x" } }),
        liveTask("live-1", "in_progress"),
      ],
    });
    const task = s.schedule();
    s.at("2026-12-03T10:00:00+09:00");
    await s.runner.tick();
    await until(() => expect(s.provider.starts).toEqual([task.id]));
  });

  it("(i) a fired task stops counting as starting once it dials (no double count)", async () => {
    const s = make({ tasks: [liveTask("live-1", "in_progress")], service: { maxConcurrentCalls: 3 } });
    const a = s.schedule();
    s.at("2026-12-03T10:00:00+09:00");
    await s.runner.tick();
    await until(() => expect(s.calls.get("owner", a.id).status).toBe("dialing"));
    const b = s.schedule({}, "2026-12-03T10:01:00+09:00");
    s.at("2026-12-03T10:01:00+09:00");
    await s.runner.tick();
    await until(() => expect(s.provider.starts).toEqual([a.id, b.id]));
  });
});

describe("late window (SPEC-SCHED-001 AC-006)", () => {
  it("(a) fires on the 10-minute edge", async () => {
    const s = make();
    const task = s.schedule();
    s.at("2026-12-03T10:10:00+09:00");
    await s.runner.tick();
    await until(() => expect(s.provider.starts).toEqual([task.id]));
  });

  it("(b) one second past the window ends missed without dialing", async () => {
    const s = make();
    const task = s.schedule();
    s.at("2026-12-03T10:10:01+09:00");
    await s.runner.tick();
    await settle();
    expect(s.calls.get("owner", task.id)).toMatchObject({ status: "failed", failureCode: "missed", error: "정한 시각에 걸지 못했어요" });
    expect(s.calls.get("owner", task.id).endedAt).toBeDefined();
    expect(s.provider.starts).toEqual([]);
    expect(s.log.events()).toEqual(["missed"]);
  });

  it("(c) seats busy for the whole window: scheduled until 10:10:00, then missed", async () => {
    const s = make({ tasks: [liveTask("live-1", "in_progress"), liveTask("live-2", "in_progress")] });
    const task = s.schedule();
    const start = Date.parse("2026-12-03T10:00:00+09:00");
    for (let t = start; t <= Date.parse("2026-12-03T10:10:00+09:00"); t += 15_000) {
      s.at(new Date(t).toISOString());
      await s.runner.tick();
      expect(s.calls.get("owner", task.id).status).toBe("scheduled");
    }
    s.at("2026-12-03T10:10:01+09:00");
    await s.runner.tick();
    expect(s.calls.get("owner", task.id)).toMatchObject({ status: "failed", failureCode: "missed" });
    expect(s.provider.starts).toEqual([]);
  });
});

describe("restart, shutdown and SCHEDULER_ENABLED (SPEC-SCHED-001 AC-007)", () => {
  let dir: string | undefined;
  afterEach(() => {
    if (dir) rmSync(dir, { recursive: true, force: true });
    dir = undefined;
  });

  it("a reopened data file keeps the schedule, recovery leaves it alone, and the runner fires it", async () => {
    dir = mkdtempSync(join(tmpdir(), "sched-"));
    const file = join(dir, "tasks.json");
    const first = await JsonFileTaskStore.open(file, { debounceMs: 0 });
    const s1 = make({ store: first });
    const task = s1.schedule();
    first.save(liveTask("live", "dialing"));
    const sp = s1.schedule({}, "2026-12-03T10:00:00+09:00");
    // An undialed scheduled-origin task left in planning by the previous process.
    first.save({ ...first.get(sp.id)!, status: "planning", autoStart: true });
    const late = s1.schedule({}, "2026-12-03T09:00:00+09:00");
    first.save({ ...first.get(late.id)!, status: "awaiting_approval", plan: PLAN });
    const plain = liveTask("plain", "planning", { plan: undefined });
    first.save(plain);
    await first.flush();
    const version = first.get(task.id)!.version;

    const reopened = await JsonFileTaskStore.open(file, { debounceMs: 0 });
    const s2 = make({ store: reopened });
    await s2.calls.recoverInterruptedTasks();
    expect(s2.calls.get("owner", task.id)).toMatchObject({ status: "scheduled", version });
    expect(s2.calls.get("owner", "live")).toMatchObject({ status: "failed", failureCode: "interrupted" });
    expect(s2.calls.get("owner", sp.id).status).toBe("scheduled");
    expect(s2.calls.get("owner", late.id).status).toBe("scheduled");
    expect(s2.calls.get("owner", "plain")).toMatchObject({ status: "failed", failureCode: "interrupted" });

    s2.at("2026-12-03T10:00:30+09:00");
    await s2.runner.tick();
    await until(() => expect(s2.provider.starts.sort()).toEqual([task.id, sp.id].sort()));
    // Placed at 09:00, so 10:00:30 is outside its late window.
    expect(s2.calls.get("owner", late.id)).toMatchObject({ status: "failed", failureCode: "missed" });
    // Nothing may still be writing into the directory afterEach removes.
    await first.finalFlush();
    await reopened.finalFlush();
  });

  it("after stop() (shutdown step 0) a tick places nothing and the task stays scheduled", async () => {
    const s = make();
    const task = s.schedule();
    s.runner.stop();
    s.calls.beginShutdown();
    s.at("2026-12-03T10:00:00+09:00");
    await s.runner.tick();
    await settle();
    expect(s.calls.get("owner", task.id).status).toBe("scheduled");
    expect(s.provider.starts).toEqual([]);
  });

  it("a 503 while shutting down returns the fired task to scheduled, not schedule_blocked", async () => {
    const store = new HeldFlushStore();
    const s = make({ store });
    const task = s.schedule();
    s.at("2026-12-03T10:00:00+09:00");
    await s.runner.tick();
    await until(() => expect(store.held).toHaveLength(1));
    s.calls.beginShutdown();
    store.held[0]!.resolve();
    await until(() => expect(s.calls.get("owner", task.id).status).toBe("scheduled"));
    expect(s.calls.get("owner", task.id).failureCode).toBeUndefined();
    expect(s.provider.starts).toEqual([]);
  });

  it("start() ticks once at once and on an unref'd interval; stop() clears it", () => {
    const s = make();
    const handle = { unref: vi.fn() };
    const setIntervalFn = vi.fn(() => handle as unknown as NodeJS.Timeout);
    const clearIntervalFn = vi.fn();
    const runner = new ScheduleRunner(s.calls, s.log.logger, {
      tickMs: 15_000,
      setInterval: setIntervalFn as unknown as typeof setInterval,
      clearInterval: clearIntervalFn as unknown as typeof clearInterval,
    });
    const tick = vi.spyOn(runner, "tick");
    runner.start();
    expect(tick).toHaveBeenCalledTimes(1);
    expect(setIntervalFn).toHaveBeenCalledWith(expect.any(Function), 15_000);
    expect(handle.unref).toHaveBeenCalled();
    runner.stop();
    expect(clearIntervalFn).toHaveBeenCalledWith(handle);
  });

  it("the start log names on/off and the count only", () => {
    const s = make();
    s.schedule();
    s.schedule();
    expect(schedulerStartInfo(false, s.calls)).toEqual({ scheduler: "off", scheduledTasks: 2 });
    expect(schedulerStartInfo(true, s.calls)).toEqual({ scheduler: "on", scheduledTasks: 2 });
  });
});

describe("start failures at the scheduled time (SPEC-SCHED-001 AC-025)", () => {
  it("(a) a call that takes the last seat after the seat check: schedule_blocked, never awaiting_approval", async () => {
    const store = new HeldFlushStore();
    const s = make({ store, tasks: [liveTask("live-1", "in_progress"), liveTask("other", "awaiting_approval")] });
    const task = s.schedule();
    s.at("2026-12-03T10:00:00+09:00");
    await s.runner.tick();
    await until(() => expect(store.held).toHaveLength(1));
    await s.calls.approvePlan("owner", "other");
    store.held[0]!.resolve();
    await until(() => expect(s.calls.get("owner", task.id).status).toBe("failed"));
    expect(s.calls.get("owner", task.id)).toMatchObject({
      failureCode: "schedule_blocked",
      error: "다른 통화가 이어지고 있어 정한 시각에 걸지 못했어요",
    });
    expect(s.calls.get("owner", task.id).autoStartBlocked).toBeUndefined();
    expect(s.provider.starts).toEqual(["other"]);
    expect(s.log.entries.find((e) => e.obj.event === "blocked")?.obj).toMatchObject({ taskId: task.id, code: "too_many_active_calls" });
  });

  it("(b) the daily limit, counted on the injected clock, fails at the tick without dialing", async () => {
    const s = make({
      service: { maxCallsPerDay: 2 },
      tasks: [
        liveTask("d1", "completed", { startedAt: "2026-12-03T00:30:00.000Z" }),
        liveTask("d2", "completed", { startedAt: "2026-12-02T12:00:00.000Z" }),
      ],
    });
    const task = s.schedule();
    s.at("2026-12-03T10:00:00+09:00");
    await s.runner.tick();
    await settle();
    expect(s.calls.get("owner", task.id)).toMatchObject({
      status: "failed",
      failureCode: "schedule_blocked",
      error: "오늘 걸 수 있는 통화 수를 넘어 걸지 못했어요",
    });
    expect(s.provider.starts).toEqual([]);
  });

  it("(c) a number that became blocked in the data file", async () => {
    const s = make();
    const task = s.schedule();
    s.store.save({ ...s.store.get(task.id)!, phoneNumber: "112" });
    s.at("2026-12-03T10:00:00+09:00");
    await s.runner.tick();
    await until(() => expect(s.calls.get("owner", task.id).status).toBe("failed"));
    expect(s.calls.get("owner", task.id)).toMatchObject({ failureCode: "schedule_blocked", error: "걸 수 없는 번호라 걸지 못했어요" });
    expect(s.provider.starts).toEqual([]);
  });

  it("(d) a failed flush before dialing", async () => {
    const store = new HeldFlushStore();
    const s = make({ store });
    const task = s.schedule();
    s.at("2026-12-03T10:00:00+09:00");
    await s.runner.tick();
    await until(() => expect(store.held).toHaveLength(1));
    store.held[0]!.reject(new Error("disk full"));
    await until(() => expect(s.calls.get("owner", task.id).status).toBe("failed"));
    expect(s.calls.get("owner", task.id)).toMatchObject({ failureCode: "schedule_blocked", error: "정한 시각에 걸지 못했어요" });
    expect(s.calls.get("owner", task.id).autoStartBlocked).toBeUndefined();
    expect(s.provider.starts).toEqual([]);
  });

  it("(e) the daily limit uses the injected clock, not the real one", async () => {
    // The fake clock sits years before the real one: by Date.now() these starts are long gone.
    const s = make({
      at: "2020-03-01T09:00:00+09:00",
      service: { maxCallsPerDay: 2 },
      tasks: [
        liveTask("d1", "completed", { startedAt: "2020-03-01T00:00:00.000Z" }),
        liveTask("d2", "completed", { startedAt: "2020-02-29T02:00:00.000Z" }),
      ],
    });
    const task = s.schedule({}, "2020-03-01T10:00:00+09:00");
    s.at("2020-03-01T10:00:00+09:00");
    await s.runner.tick();
    await settle();
    expect(s.calls.get("owner", task.id)).toMatchObject({ status: "failed", failureCode: "schedule_blocked" });
  });

  it("(f) tasks without callAt keep today's blocked auto start (awaiting_approval + autoStartBlocked)", async () => {
    const busy = make({ tasks: [liveTask("live-1", "in_progress"), liveTask("live-2", "in_progress")] });
    const a = busy.calls.create("owner", INPUT, { autoStart: true });
    await until(() => expect(busy.calls.get("owner", a.id).autoStartBlocked?.code).toBe("too_many_active_calls"));
    expect(busy.calls.get("owner", a.id).status).toBe("awaiting_approval");

    const blocked = make();
    const b = blocked.calls.create("owner", INPUT, { autoStart: true });
    blocked.store.save({ ...blocked.store.get(b.id)!, phoneNumber: "112" });
    // create() already checked the number; a later edit is caught by approvePlan.
    await until(() => expect(blocked.calls.get("owner", b.id).autoStartBlocked).toBeDefined());
    expect(blocked.calls.get("owner", b.id).status).toBe("awaiting_approval");

    const store = new HeldFlushStore();
    const flushing = make({ store });
    const c = flushing.calls.create("owner", INPUT, { autoStart: true });
    await until(() => expect(store.held).toHaveLength(1));
    store.held[0]!.reject(new Error("disk full"));
    await until(() => expect(flushing.calls.get("owner", c.id).autoStartBlocked?.code).toBe("store_unavailable"));
    expect(flushing.calls.get("owner", c.id).status).toBe("awaiting_approval");
  });
});

describe("sync audit 1 follow-ups", () => {
  it("N3: startedAt comes from the injected clock, like the daily limit", async () => {
    const s = make({ at: "2020-03-01T09:00:00+09:00" });
    const task = s.schedule({}, "2020-03-01T10:00:00+09:00");
    s.at("2020-03-01T10:00:00+09:00");
    await s.runner.tick();
    await until(() => expect(s.provider.starts).toEqual([task.id]));
    expect(s.calls.get("owner", task.id).startedAt).toBe(new Date("2020-03-01T10:00:00+09:00").toISOString());
  });

  it("N5: a rule plan that throws frees the seat and ends the schedule as blocked", async () => {
    const spy = vi.spyOn(HeuristicBrain.prototype, "createPlan").mockRejectedValueOnce(new Error("rules broke"));
    const s = make({ service: { maxConcurrentCalls: 1 } });
    const a = s.schedule();
    const b = s.schedule({}, "2026-12-03T10:01:00+09:00");
    s.at("2026-12-03T10:00:00+09:00");
    await s.runner.tick();
    await until(() => expect(s.calls.get("owner", a.id).status).toBe("failed"));
    expect(s.calls.get("owner", a.id).failureCode).toBe("schedule_blocked");
    spy.mockRestore();
    s.at("2026-12-03T10:01:00+09:00");
    await s.runner.tick();
    await until(() => expect(s.provider.starts).toEqual([b.id]));
  });
});
