import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { FastifyInstance } from "fastify";
import { afterEach, describe, expect, it, vi } from "vitest";
import { HeuristicBrain } from "../brain/heuristicBrain.js";
import type { ProviderId } from "../domain/types.js";
import { EventBus, type ServerEvent } from "../events/eventBus.js";
import type { CallProvider, CallSession } from "../providers/types.js";
import { CallService } from "../services/callService.js";
import { ScheduleRunner } from "../services/scheduler.js";
import { InMemoryTaskStore, JsonFileTaskStore, type TaskStore } from "../store/taskStore.js";
import { buildApp } from "./app.js";

const quiet = { info: () => {}, warn: () => {}, error: () => {} };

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

/** Counts flushes; everything else is the in-memory store. */
class CountingStore extends InMemoryTaskStore {
  flushes = 0;
  /** When set, flushes never finish (a fired schedule stays before dialing). */
  hold = false;
  override async flush(): Promise<void> {
    this.flushes++;
    if (this.hold) await new Promise(() => {});
  }
}

const BODY = {
  targetName: "단무지",
  phoneNumber: "010-1234-5678",
  goal: "모닝콜: 일어나라고 깨워 주기",
  requesterName: "제이슨",
  targetKind: "person" as const,
  callAt: "2026-12-03T10:00:00+09:00",
};

function make(options: { store?: TaskStore; at?: string; schedulerEnabled?: boolean } = {}) {
  const clock = { now: new Date(options.at ?? "2026-12-02T23:30:00+09:00") };
  const store = options.store ?? new CountingStore();
  const bus = new EventBus();
  const provider = new FakeProvider();
  const calls = new CallService(store, bus, new HeuristicBrain(), provider, {
    maxConcurrentCalls: 2,
    maxCallsPerDay: 30,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger: quiet,
    clock: () => clock.now,
  });
  const runner = new ScheduleRunner(calls, quiet);
  return { store, bus, provider, calls, runner, clock, at: (iso: string) => (clock.now = new Date(iso)) };
}

let apps: FastifyInstance[] = [];
async function appFor(parts: ReturnType<typeof make>, schedulerEnabled?: boolean) {
  const app = await buildApp({
    config: { API_TOKEN: undefined, CORS_ORIGINS: undefined, provider: "simulated", llm: "heuristic" },
    calls: parts.calls,
    bus: parts.bus,
    logger: false,
    ...(schedulerEnabled !== undefined && { schedulerEnabled }),
  });
  apps.push(app);
  await app.ready();
  return app;
}

function post(app: FastifyInstance, payload: object, key?: string) {
  return app.inject({ method: "POST", url: "/v1/tasks", headers: key === undefined ? {} : { "idempotency-key": key }, payload });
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

afterEach(async () => {
  await Promise.all(apps.map((app) => app.close()));
  apps = [];
});

describe("POST /v1/tasks with callAt (SPEC-SCHED-001 AC-002)", () => {
  it.each([
    ["2026-12-03T10:00:00+09:00", 201],
    ["2026-12-03T01:00:00Z", 201],
    ["2026-12-02T23:31:00+09:00", 201],
    ["2026-12-02T23:30:59+09:00", 400],
    ["2026-12-02T23:00:00+09:00", 400],
    ["2027-01-01T23:30:00+09:00", 201],
    ["2027-01-01T23:30:01+09:00", 400],
    ["2026-12-03T10:00:00", 400],
    ["2026-12-30T24:00:00+09:00", 400],
    ["2026-12-32T10:00:00+09:00", 400],
    ["2026-12-31T10:00:00+09:00", 201],
    ["내일 10시", 400],
  ])("callAt %s -> %i", async (callAt, status) => {
    const parts = make();
    const app = await appFor(parts);
    const res = await post(app, { ...BODY, callAt });
    expect(res.statusCode).toBe(status);
    if (status === 400) {
      expect(res.json()).toEqual({ error: "invalid_call_at", message: "예약 시각은 지금부터 30일 안에서 골라 주세요" });
      expect(parts.calls.list("owner")).toHaveLength(0);
      return;
    }
    const task = res.json();
    expect(task).toMatchObject({ status: "scheduled", callAt, targetKind: "person", autoStart: true });
    expect(task.plan).toBeUndefined();
    await settle();
    expect(parts.provider.starts).toEqual([]);
    expect(parts.calls.get("owner", task.id).status).toBe("scheduled");
    expect((parts.store as CountingStore).flushes).toBe(1);
  });

  it("checks the number before the time, and ignores autoStart: false", async () => {
    const parts = make();
    const app = await appFor(parts);
    const blocked = await post(app, { ...BODY, phoneNumber: "112", callAt: "nonsense" });
    expect(blocked.statusCode).toBe(400);
    expect(blocked.json().error).toBe("blocked_number");
    expect(parts.calls.list("owner")).toHaveLength(0);

    const res = await post(app, { ...BODY, autoStart: false });
    expect(res.json()).toMatchObject({ status: "scheduled", autoStart: true });
  });

  it("writes callAt as sent to the data file before answering", async () => {
    const dir = mkdtempSync(join(tmpdir(), "sched-http-"));
    try {
      const file = join(dir, "tasks.json");
      const store = await JsonFileTaskStore.open(file, { debounceMs: 60_000 });
      const parts = make({ store });
      const app = await appFor(parts);
      const res = await post(app, { ...BODY, callAt: "2026-12-03T01:00:00Z" });
      expect(res.statusCode).toBe(201);
      const saved = JSON.parse(readFileSync(file, "utf8"));
      expect(saved[0]).toMatchObject({ status: "scheduled", callAt: "2026-12-03T01:00:00Z" });
      await store.finalFlush();
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });
});

describe("pending schedule limit (SPEC-SCHED-001 AC-003)", () => {
  it("rejects the 21st schedule with 429 and accepts again after a cancel; now-calls are not limited", async () => {
    const parts = make();
    const app = await appFor(parts);
    // Canceled and failed tasks do not count.
    for (let i = 0; i < 5; i++) {
      const extra = (await post(app, BODY)).json();
      if (i < 3) await parts.calls.cancel("owner", extra.id);
      else parts.store.save({ ...parts.store.get(extra.id)!, status: "failed" });
    }
    const ids: string[] = [];
    for (let i = 0; i < 20; i++) ids.push((await post(app, BODY)).json().id);
    expect(parts.calls.list("owner").filter((t) => t.status === "scheduled")).toHaveLength(20);
    const over = await post(app, BODY);
    expect(over.statusCode).toBe(429);
    expect(over.json()).toEqual({ error: "too_many_scheduled", message: "예약은 20개까지 할 수 있어요" });
    expect(parts.calls.list("owner")).toHaveLength(25);

    const { callAt: _callAt, ...now } = BODY;
    expect((await post(app, now)).statusCode).toBe(201);

    await app.inject({ method: "POST", url: `/v1/tasks/${ids[0]}/cancel` });
    expect((await post(app, BODY)).statusCode).toBe(201);
  });
});

describe("Idempotency-Key with callAt (SPEC-SCHED-001 AC-004)", () => {
  it("1: same body twice replays; 2: a different callAt is 422", async () => {
    const parts = make();
    const app = await appFor(parts);
    const first = await post(app, BODY, "k-s1");
    const second = await post(app, BODY, "k-s1");
    expect(first.statusCode).toBe(201);
    expect(second.statusCode).toBe(200);
    expect(second.headers["idempotent-replayed"]).toBe("true");
    expect(second.json().id).toBe(first.json().id);
    const other = await post(app, { ...BODY, callAt: "2026-12-03T11:00:00+09:00" }, "k-s1");
    expect(other.statusCode).toBe(422);
    expect(other.json().error).toBe("idempotency_key_reused");
    expect(parts.calls.list("owner")).toHaveLength(1);
  });

  it("3: two concurrent requests make one schedule", async () => {
    const parts = make();
    const app = await appFor(parts);
    const responses = await Promise.all([post(app, BODY, "k-c"), post(app, BODY, "k-c")]);
    expect(responses.map((r) => r.statusCode).sort()).toEqual([200, 201]);
    expect(parts.calls.list("owner")).toHaveLength(1);
  });

  it("4: a resend after callAt slipped inside one minute still replays", async () => {
    const parts = make();
    const app = await appFor(parts);
    const callAt = "2026-12-02T23:31:05+09:00";
    const first = await post(app, { ...BODY, callAt }, "k-edge");
    expect(first.statusCode).toBe(201);
    parts.at("2026-12-02T23:30:10+09:00");
    const again = await post(app, { ...BODY, callAt }, "k-edge");
    expect(again.statusCode).toBe(200);
    expect(again.json()).toMatchObject({ id: first.json().id, status: "scheduled" });
  });

  it("5: a resend of the 20th schedule is replayed, not 429", async () => {
    const parts = make();
    const app = await appFor(parts);
    let last = "";
    for (let i = 0; i < 20; i++) {
      const res = await post(app, BODY, `k-${i}`);
      expect(res.statusCode).toBe(201);
      last = res.json().id;
    }
    const again = await post(app, BODY, "k-19");
    expect(again.statusCode).toBe(200);
    expect(again.json().id).toBe(last);
    expect(parts.calls.list("owner")).toHaveLength(20);
  });
});

describe("cancel and delete a schedule (SPEC-SCHED-001 AC-008)", () => {
  it("delete is 409, cancel is 200 without the provider and with a flush, then delete is 204", async () => {
    const parts = make();
    const app = await appFor(parts);
    const id = (await post(app, BODY)).json().id;
    const store = parts.store as CountingStore;
    const before = store.flushes;

    const del = await app.inject({ method: "DELETE", url: `/v1/tasks/${id}` });
    expect(del.statusCode).toBe(409);
    expect(del.json().error).toBe("invalid_state");

    const cancel = await app.inject({ method: "POST", url: `/v1/tasks/${id}/cancel` });
    expect(cancel.statusCode).toBe(200);
    expect(cancel.json().status).toBe("canceled");
    expect(store.flushes).toBe(before + 1);
    expect(parts.provider.hangups).toEqual([]);
    expect(parts.provider.starts).toEqual([]);

    parts.at("2026-12-03T10:00:00+09:00");
    await parts.runner.tick();
    await settle();
    expect(parts.provider.starts).toEqual([]);

    expect((await app.inject({ method: "DELETE", url: `/v1/tasks/${id}` })).statusCode).toBe(204);
  });

  it("a task the runner already fired cancels under today's rules", async () => {
    const parts = make();
    const app = await appFor(parts);
    const id = (await post(app, BODY)).json().id;
    // The fired task is held before dialing (its flush waits), like a plan still in progress.
    (parts.store as CountingStore).hold = true;
    parts.at("2026-12-03T10:00:00+09:00");
    await parts.runner.tick();
    expect(parts.calls.get("owner", id).status).toBe("awaiting_approval");
    const cancel = await app.inject({ method: "POST", url: `/v1/tasks/${id}/cancel` });
    expect(cancel.json().status).toBe("canceled");
    await settle();
    expect(parts.provider.starts).toEqual([]);
  });
});

describe("POST /v1/tasks/:id/reschedule (SPEC-SCHED-001 AC-009)", () => {
  it("(a) moves callAt, bumps the version once, emits one update, flushes; the runner follows the new time", async () => {
    const parts = make();
    const app = await appFor(parts);
    const created = (await post(app, BODY)).json();
    const store = parts.store as CountingStore;
    const flushes = store.flushes;
    const events: ServerEvent[] = [];
    parts.bus.subscribe((event) => events.push(event));

    const res = await app.inject({
      method: "POST",
      url: `/v1/tasks/${created.id}/reschedule`,
      payload: { callAt: "2026-12-03T11:00:00+09:00" },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json()).toMatchObject({ callAt: "2026-12-03T11:00:00+09:00", version: created.version + 1, status: "scheduled" });
    expect(events.filter((e) => e.type === "task.updated")).toHaveLength(1);
    expect(store.flushes).toBe(flushes + 1);
    expect(res.json().idempotencyKey).toBeUndefined();

    parts.at("2026-12-03T10:00:00+09:00");
    await parts.runner.tick();
    expect(parts.calls.get("owner", created.id).status).toBe("scheduled");
    parts.at("2026-12-03T11:00:00+09:00");
    await parts.runner.tick();
    await until(() => expect(parts.provider.starts).toEqual([created.id]));
  });

  it.each([["2026-12-02T23:00:00+09:00"], ["2027-01-05T10:00:00+09:00"], ["2026-12-30T24:00:00+09:00"]])(
    "(b)(c)(d) %s is 400 invalid_call_at and leaves the task alone",
    async (callAt) => {
      const parts = make();
      const app = await appFor(parts);
      const created = (await post(app, BODY)).json();
      const res = await app.inject({ method: "POST", url: `/v1/tasks/${created.id}/reschedule`, payload: { callAt } });
      expect(res.statusCode).toBe(400);
      expect(res.json().error).toBe("invalid_call_at");
      expect(parts.calls.get("owner", created.id)).toMatchObject({ callAt: BODY.callAt, version: created.version });
    },
  );

  it("(e) a task the runner already fired is 409; (f) an unknown id is 404", async () => {
    const parts = make();
    const app = await appFor(parts);
    const created = (await post(app, BODY)).json();
    parts.at("2026-12-03T10:00:00+09:00");
    await parts.runner.tick();
    expect(parts.calls.get("owner", created.id).status).not.toBe("scheduled");
    const res = await app.inject({
      method: "POST",
      url: `/v1/tasks/${created.id}/reschedule`,
      payload: { callAt: "2026-12-03T11:00:00+09:00" },
    });
    expect(res.statusCode).toBe(409);
    expect(res.json().error).toBe("invalid_state");
    expect(parts.calls.get("owner", created.id).callAt).toBe(BODY.callAt);

    const missing = await app.inject({
      method: "POST",
      url: "/v1/tasks/00000000-0000-4000-8000-000000000000/reschedule",
      payload: { callAt: "2026-12-03T11:00:00+09:00" },
    });
    expect(missing.statusCode).toBe(404);
  });

  it("is 503 while shutting down", async () => {
    const parts = make();
    const app = await appFor(parts);
    const created = (await post(app, BODY)).json();
    parts.calls.beginShutdown();
    const res = await app.inject({
      method: "POST",
      url: `/v1/tasks/${created.id}/reschedule`,
      payload: { callAt: "2026-12-03T11:00:00+09:00" },
    });
    expect(res.statusCode).toBe(503);
  });
});

describe("features and task output (SPEC-SCHED-001 AC-010)", () => {
  it.each([
    [true, true],
    [false, false],
    [undefined, false],
  ])("SCHEDULER_ENABLED=%s -> scheduled_calls listed: %s", async (enabled, listed) => {
    const parts = make();
    const app = await appFor(parts, enabled);
    const features: string[] = (await app.inject({ method: "GET", url: "/v1/config" })).json().features;
    expect(features.includes("scheduled_calls")).toBe(listed);
    expect(features.filter((f) => f !== "scheduled_calls")).toEqual([
      "idempotency",
      "task_conditions",
      "intake_target",
      "approval_details",
      "failure_code",
      "busy_times",
      "next_actions",
      "intent",
      "call_guidance",
      "approval_reply",
    ]);
  });

  it("lists and returns scheduled tasks with callAt and targetKind, never the internal fields", async () => {
    const parts = make();
    const app = await appFor(parts, false);
    // With the runner off, schedules are still accepted.
    const id = (await post(app, BODY, "k-out")).json().id;
    const list = (await app.inject({ method: "GET", url: "/v1/tasks" })).json().tasks;
    const one = (await app.inject({ method: "GET", url: `/v1/tasks/${id}` })).json();
    for (const task of [list[0], one]) {
      expect(task).toMatchObject({ status: "scheduled", callAt: BODY.callAt, targetKind: "person" });
      expect(task.idempotencyKey).toBeUndefined();
      expect(task.requestFingerprint).toBeUndefined();
    }
  });

  it("an immediate call keeps targetKind", async () => {
    const parts = make();
    const app = await appFor(parts);
    const { callAt: _c, ...now } = BODY;
    const res = await post(app, { ...now, autoStart: true });
    expect(res.json()).toMatchObject({ targetKind: "person", status: "planning" });
    expect(res.json().callAt).toBeUndefined();
  });
});
