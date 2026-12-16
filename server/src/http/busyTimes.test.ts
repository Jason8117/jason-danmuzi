import type { FastifyInstance } from "fastify";
import { afterEach, describe, expect, it } from "vitest";
import { HeuristicBrain } from "../brain/heuristicBrain.js";
import { buildAgentInstructions } from "../brain/prompts.js";
import { testPromptSet } from "../brain/promptFiles.js";
import { requestFingerprint } from "../domain/idempotency.js";
import type { CallTask, ProviderId } from "../domain/types.js";
import { EventBus } from "../events/eventBus.js";
import type { CallProvider, CallSession } from "../providers/types.js";
import { CallService } from "../services/callService.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { buildApp } from "./app.js";
import { CreateTaskBody } from "./schemas.js";

// SPEC-INTG-001 AC-019 (busyTimes on POST /v1/tasks), AC-021 (features, logs carry the count only).

class FakeProvider implements CallProvider {
  readonly sessions = new Map<string, CallSession>();
  constructor(readonly name: ProviderId = "simulated") {}
  async start(session: CallSession): Promise<void> {
    this.sessions.set(session.taskId, session);
  }
  async hangup(): Promise<void> {}
}

const NOW = "2026-12-02T10:00:00+09:00";
const HOUR = 3600_000;
const DAY = 24 * HOUR;
const iso = (ms: number) => new Date(ms).toISOString();
const at = (offsetMs: number, lengthMs = HOUR) => ({ start: iso(Date.parse(NOW) + offsetMs), end: iso(Date.parse(NOW) + offsetMs + lengthMs) });

const BODY = {
  targetName: "강남 미용실",
  phoneNumber: "02-555-1234",
  goal: "토요일 오후 커트 예약",
  requesterName: "제이슨",
};

function logSink() {
  const lines: string[] = [];
  const keep = (...args: unknown[]) => lines.push(JSON.stringify(args));
  return { lines, logger: { info: keep, warn: keep, error: keep } };
}

function make(options: { tasks?: CallTask[] } = {}) {
  const clock = { now: new Date(NOW) };
  const store = new InMemoryTaskStore();
  for (const task of options.tasks ?? []) store.save(task);
  const bus = new EventBus();
  const sink = logSink();
  const calls = new CallService(store, bus, new HeuristicBrain(), new FakeProvider(), {
    maxConcurrentCalls: 2,
    maxCallsPerDay: 30,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger: sink.logger,
    clock: () => clock.now,
  });
  return { store, bus, calls, clock, sink, move: (ms: number) => (clock.now = new Date(Date.parse(NOW) + ms)) };
}

let apps: FastifyInstance[] = [];
async function appFor(parts: ReturnType<typeof make>) {
  const app = await buildApp({
    config: { API_TOKEN: undefined, CORS_ORIGINS: undefined, provider: "simulated", llm: "heuristic" },
    calls: parts.calls,
    bus: parts.bus,
    logger: false,
  });
  apps.push(app);
  await app.ready();
  return app;
}

function post(app: FastifyInstance, payload: object, key?: string) {
  return app.inject({ method: "POST", url: "/v1/tasks", headers: key === undefined ? {} : { "idempotency-key": key }, payload });
}

const nextRound = () => new Promise<void>((resolve) => setImmediate(resolve));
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

afterEach(async () => {
  await Promise.all(apps.map((app) => app.close()));
  apps = [];
});

describe("POST /v1/tasks busyTimes table (SPEC-INTG-001 AC-019)", () => {
  const future = { start: "2026-12-05T14:00:00+09:00", end: "2026-12-05T15:00:00+09:00" };
  const thirty = Array.from({ length: 30 }, (_, i) => at((i + 1) * 2 * HOUR));
  const scheduled = Date.parse(NOW) + 20 * DAY;
  const rows: Array<[string, object, number, unknown]> = [
    ["+09:00 range", { busyTimes: [future] }, 201, [future]],
    ["Z of the same instant", { busyTimes: [{ start: "2026-12-05T05:00:00Z", end: "2026-12-05T06:00:00Z" }] }, 201, [{ start: "2026-12-05T05:00:00Z", end: "2026-12-05T06:00:00Z" }]],
    ["30 ranges", { busyTimes: thirty }, 201, thirty],
    ["one ended + one ahead", { busyTimes: [at(-2 * HOUR), future] }, 201, [future]],
    ["16 days ahead", { busyTimes: [at(16 * DAY)] }, 201, undefined],
    [
      "callAt + 20d, range at callAt + 2d",
      { callAt: "2026-12-22T10:00:00+09:00", busyTimes: [{ start: iso(scheduled + 2 * DAY), end: iso(scheduled + 2 * DAY + HOUR) }] },
      201,
      [{ start: iso(scheduled + 2 * DAY), end: iso(scheduled + 2 * DAY + HOUR) }],
    ],
    ["callAt + 20d, range at now + 1d", { callAt: "2026-12-22T10:00:00+09:00", busyTimes: [at(DAY)] }, 201, undefined],
    ["no busyTimes", {}, 201, undefined],
  ];
  for (const [name, extra, status, stored] of rows) {
    it(`${name} → ${status}`, async () => {
      const parts = make();
      const app = await appFor(parts);
      const res = await post(app, { ...BODY, ...extra });
      expect(res.statusCode).toBe(status);
      const body = res.json();
      expect(body).not.toHaveProperty("busyTimes");
      expect(parts.store.get(body.id)?.busyTimes).toEqual(stored);
      expect((await app.inject({ method: "GET", url: `/v1/tasks/${body.id}` })).json()).not.toHaveProperty("busyTimes");
      expect(JSON.stringify((await app.inject({ method: "GET", url: "/v1/tasks" })).json())).not.toContain("busyTimes");
    });
  }

  const bad: Array<[string, object, string | undefined]> = [
    ["31 ranges (zod)", { busyTimes: Array.from({ length: 31 }, (_, i) => at((i + 1) * 2 * HOUR)) }, undefined],
    ["start == end", { busyTimes: [{ start: future.start, end: future.start }] }, "invalid_busy_times"],
    ["25 hours", { busyTimes: [at(DAY, 25 * HOUR)] }, "invalid_busy_times"],
    ["no offset", { busyTimes: [{ start: "2026-12-05T14:00:00", end: "2026-12-05T15:00:00" }] }, "invalid_busy_times"],
    ["no such date", { busyTimes: [{ start: "2026-12-32T10:00:00+09:00", end: "2026-12-32T11:00:00+09:00" }] }, "invalid_busy_times"],
  ];
  for (const [name, extra, code] of bad) {
    it(`${name} → 400 and no task`, async () => {
      const parts = make();
      const app = await appFor(parts);
      const res = await post(app, { ...BODY, ...extra });
      expect(res.statusCode).toBe(400);
      if (code) expect(res.json()).toMatchObject({ error: code, message: "바쁜 시간 형식이 맞지 않아요" });
      expect(parts.calls.list("owner")).toHaveLength(0);
    });
  }

  it("a range that ended while the request travelled is dropped, not refused", async () => {
    const parts = make();
    const app = await appFor(parts);
    parts.move(3000);
    const res = await post(app, { ...BODY, busyTimes: [at(-HOUR, HOUR + 1000)] });
    expect(res.statusCode).toBe(201);
    expect(parts.store.get(res.json().id)).not.toHaveProperty("busyTimes");
  });
});

describe("Idempotency-Key with busyTimes (AC-019 same-key rows)", () => {
  it("same key and body after the range ended replays 200 with the first task", async () => {
    const parts = make();
    const app = await appFor(parts);
    const payload = { ...BODY, busyTimes: [at(HOUR)] };
    const first = await post(app, payload, "k-1");
    expect(first.statusCode).toBe(201);
    parts.move(3 * HOUR);
    const second = await post(app, payload, "k-1");
    expect(second.statusCode).toBe(200);
    expect(second.json().id).toBe(first.json().id);
    expect(parts.calls.list("owner")).toHaveLength(1);
  });

  it("same key with different busyTimes is 422", async () => {
    const parts = make();
    const app = await appFor(parts);
    await post(app, { ...BODY, busyTimes: [at(HOUR)] }, "k-2");
    const res = await post(app, { ...BODY, busyTimes: [at(2 * HOUR)] }, "k-2");
    expect(res.statusCode).toBe(422);
    expect(res.json().error).toBe("idempotency_key_reused");
  });

  it("a malformed range under a key an older server already used replays 200 (shape check after the lookup)", async () => {
    const payload = { ...BODY, busyTimes: [{ start: "2026-12-05T14:00:00", end: "2026-12-05T15:00:00" }] };
    const earlier: CallTask = {
      ...BODY,
      language: "ko",
      phoneNumber: "+8225551234",
      id: "old-1",
      version: 1,
      status: "awaiting_approval",
      transcript: [],
      approvals: [],
      provider: "simulated",
      createdAt: new Date(NOW).toISOString(),
      updatedAt: new Date(NOW).toISOString(),
      idempotencyKey: "k-3",
      requestFingerprint: requestFingerprint(CreateTaskBody.parse(payload)),
    };
    const parts = make({ tasks: [earlier] });
    const app = await appFor(parts);
    const res = await post(app, payload, "k-3");
    expect(res.statusCode).toBe(200);
    expect(res.json().id).toBe("old-1");
  });
});

describe("clearing busyTimes (AC-019 clearing rows)", () => {
  it("a finished task (canceled) has no busyTimes", async () => {
    const parts = make();
    const app = await appFor(parts);
    const { id } = (await post(app, { ...BODY, busyTimes: [at(HOUR)] })).json();
    await until(() => expect(parts.calls.get("owner", id).status).toBe("awaiting_approval"));
    expect(parts.store.get(id)?.busyTimes).toHaveLength(1);
    await parts.calls.cancel("owner", id);
    expect(parts.store.get(id)?.status).toBe("canceled");
    expect(parts.store.get(id)).not.toHaveProperty("busyTimes");
  });

  it("reschedule drops busyTimes, and the instructions then have no unavailable section", async () => {
    const parts = make();
    const app = await appFor(parts);
    const { id } = (await post(app, { ...BODY, callAt: "2026-12-03T10:00:00+09:00", busyTimes: [at(DAY + HOUR)] })).json();
    expect(parts.store.get(id)?.busyTimes).toHaveLength(1);
    const res = await app.inject({ method: "POST", url: `/v1/tasks/${id}/reschedule`, payload: { callAt: "2026-12-03T11:00:00+09:00" } });
    expect(res.statusCode).toBe(200);
    expect(parts.store.get(id)).not.toHaveProperty("busyTimes");
    expect(buildAgentInstructions(testPromptSet(), parts.calls.get("owner", id), new Date("2026-12-03T11:00:00+09:00"))).not.toContain("# User is unavailable");
  });

  it("restart recovery fails an in-progress task and drops its busyTimes", async () => {
    const live: CallTask = {
      ...BODY,
      language: "ko",
      phoneNumber: "+8225551234",
      id: "live-1",
      version: 3,
      status: "in_progress",
      transcript: [],
      approvals: [],
      provider: "simulated",
      createdAt: new Date(NOW).toISOString(),
      updatedAt: new Date(NOW).toISOString(),
      busyTimes: [at(HOUR)],
    };
    const parts = make({ tasks: [live] });
    await parts.calls.recoverInterruptedTasks();
    expect(parts.store.get("live-1")?.status).toBe("failed");
    expect(parts.store.get("live-1")).not.toHaveProperty("busyTimes");
  });

  it("a task waiting for approval loses ranges as they end on its next save", async () => {
    const parts = make();
    const input = { ...BODY, language: "ko" as const };
    const one = parts.calls.create("owner", input, { busyTimes: [at(HOUR), at(5 * HOUR)] }).id;
    const both = parts.calls.create("owner", input, { busyTimes: [at(HOUR), at(3 * HOUR)] }).id;
    // Same synchronous step: the plan's awaiting_approval save runs later and sees the moved clock.
    parts.move(4.5 * HOUR);
    await until(() => expect(parts.calls.get("owner", one).status).toBe("awaiting_approval"));
    await until(() => expect(parts.calls.get("owner", both).status).toBe("awaiting_approval"));
    expect(parts.store.get(one)?.busyTimes).toEqual([at(5 * HOUR)]);
    expect(parts.store.get(both)).not.toHaveProperty("busyTimes");
  });
});

describe("features and logs (SPEC-INTG-001 AC-021)", () => {
  it("/v1/config lists busy_times; the log has busyCount, never a range time", async () => {
    const parts = make();
    const app = await appFor(parts);
    expect((await app.inject({ method: "GET", url: "/v1/config" })).json().features).toContain("busy_times");
    const res = await post(app, { ...BODY, busyTimes: [at(DAY), at(DAY + 2 * HOUR), at(DAY + 4 * HOUR)] });
    expect(res.statusCode).toBe(201);
    const logs = parts.sink.lines.join("\n");
    expect(logs).toContain('"busyCount":3');
    expect(logs).not.toContain("2026-12-03");
  });
});
