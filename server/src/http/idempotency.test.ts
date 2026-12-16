import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { FastifyInstance } from "fastify";
import { afterEach, describe, expect, it, vi } from "vitest";
import { HeuristicBrain } from "../brain/heuristicBrain.js";
import type { CallTask, ProviderId } from "../domain/types.js";
import { EventBus } from "../events/eventBus.js";
import type { CallProvider, CallSession } from "../providers/types.js";
import { CallService } from "../services/callService.js";
import { InMemoryTaskStore, JsonFileTaskStore, type TaskStore } from "../store/taskStore.js";
import { buildApp } from "./app.js";

const quiet = { info: () => {}, warn: () => {}, error: () => {} };

class FakeProvider implements CallProvider {
  readonly starts: string[] = [];
  readonly sessions = new Map<string, CallSession>();
  constructor(readonly name: ProviderId = "simulated") {}
  async start(session: CallSession): Promise<void> {
    this.starts.push(session.taskId);
    this.sessions.set(session.taskId, session);
  }
  async hangup(): Promise<void> {}
}

/** An in-memory store whose flush waits until the test releases (or fails) it. */
class HeldFlushStore extends InMemoryTaskStore {
  held: { resolve: () => void; reject: (error: Error) => void }[] = [];
  flushes = 0;
  override flush(): Promise<void> {
    this.flushes++;
    return new Promise((resolve, reject) => this.held.push({ resolve, reject }));
  }
}

const BODY = {
  targetName: "라 파스타",
  phoneNumber: "02-111-0000",
  goal: "금요일 7시 2명 예약",
  requesterName: "김민수",
  autoStart: true,
};

function make(options: { store?: TaskStore; clock?: () => Date; provider?: FakeProvider } = {}) {
  const store = options.store ?? new InMemoryTaskStore();
  const bus = new EventBus();
  const provider = options.provider ?? new FakeProvider();
  const calls = new CallService(store, bus, new HeuristicBrain(), provider, {
    maxConcurrentCalls: 5,
    maxCallsPerDay: 50,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger: quiet,
    ...(options.clock && { clock: options.clock }),
  });
  return { store, bus, provider, calls };
}

let apps: FastifyInstance[] = [];
async function appFor(parts: ReturnType<typeof make>, cors?: string) {
  const app = await buildApp({
    config: { API_TOKEN: undefined, CORS_ORIGINS: cors, provider: "simulated", llm: "heuristic" },
    calls: parts.calls,
    bus: parts.bus,
    logger: false,
  });
  apps.push(app);
  await app.ready();
  return app;
}

function post(app: FastifyInstance, payload: object, key?: string) {
  return app.inject({
    method: "POST",
    url: "/v1/tasks",
    headers: key === undefined ? {} : { "idempotency-key": key },
    payload,
  });
}

afterEach(async () => {
  await Promise.all(apps.map((app) => app.close()));
  apps = [];
  vi.useRealTimers();
});

describe("POST /v1/tasks Idempotency-Key (SPEC-SRV-001 AC-004)", () => {
  it("replays the same task for the same key and body, once planned and dialed", async () => {
    const parts = make();
    const app = await appFor(parts);

    const first = await post(app, BODY, "k-1");
    await vi.waitFor(() => expect(parts.provider.starts).toHaveLength(1));
    const second = await post(app, BODY, "k-1");

    expect(first.statusCode).toBe(201);
    expect(first.headers["idempotent-replayed"]).toBeUndefined();
    expect(second.statusCode).toBe(200);
    expect(second.headers["idempotent-replayed"]).toBe("true");
    expect(second.json().id).toBe(first.json().id);
    expect(parts.calls.list("owner")).toHaveLength(1);
    await new Promise((resolve) => setTimeout(resolve, 20));
    expect(parts.provider.starts).toEqual([first.json().id]);
  });

  it("two concurrent requests with one key make one task: one 201 and one 200", async () => {
    const parts = make();
    const app = await appFor(parts);

    const responses = await Promise.all([post(app, BODY, "k-c"), post(app, BODY, "k-c")]);

    expect(responses.map((r) => r.statusCode).sort()).toEqual([200, 201]);
    expect(new Set(responses.map((r) => r.json().id)).size).toBe(1);
    expect(parts.calls.list("owner")).toHaveLength(1);
  });

  it("rejects the same key with a different body (even only the number) with 422", async () => {
    const parts = make();
    const app = await appFor(parts);
    await post(app, BODY, "k-2");

    for (const body of [{ ...BODY, phoneNumber: "02-111-0001" }, { ...BODY, goal: "다른 용건" }, { ...BODY, phoneNumber: "119" }]) {
      const res = await post(app, body, "k-2");
      expect(res.statusCode, JSON.stringify(body)).toBe(422);
      expect(res.json().error).toBe("idempotency_key_reused");
    }
    expect(parts.calls.list("owner")).toHaveLength(1);
  });

  it("computes the fingerprint after zod defaults (language omitted = \"ko\")", async () => {
    const parts = make();
    const app = await appFor(parts);
    const created = await post(app, BODY, "k-3");
    const replay = await post(app, { ...BODY, language: "ko" }, "k-3");
    expect(replay.statusCode).toBe(200);
    expect(replay.json().id).toBe(created.json().id);
  });

  it("checks the key shape before the body, and the body before the key lookup", async () => {
    const parts = make();
    const app = await appFor(parts);
    for (const key of ["", "a".repeat(129), "a b", "키"]) {
      const res = await post(app, BODY, key);
      expect(res.statusCode, JSON.stringify(key)).toBe(400);
      expect(res.json().error).toBe("invalid_idempotency_key");
    }
    const badBody = await post(app, { ...BODY, goal: "" }, "k-4");
    expect(badBody.statusCode).toBe(400);
    expect(badBody.json().error).toBe("invalid_request");
    expect(parts.calls.list("owner")).toHaveLength(0);
  });

  it("answers 503 while shutting down, whatever the key", async () => {
    const parts = make();
    const app = await appFor(parts);
    parts.calls.beginShutdown();
    for (const key of [undefined, "k-5", ""]) {
      const res = await post(app, BODY, key);
      expect(res.statusCode, String(key)).toBe(503);
    }
  });

  it("requests without a key behave as before", async () => {
    const parts = make();
    const app = await appFor(parts);
    const a = await post(app, BODY);
    const b = await post(app, BODY);
    expect([a.statusCode, b.statusCode]).toEqual([201, 201]);
    expect(a.json().id).not.toBe(b.json().id);
  });

  it("a key is usable again after 24 hours", async () => {
    let now = new Date("2026-12-01T00:00:00Z");
    const parts = make({ clock: () => now });
    const app = await appFor(parts);
    const first = await post(app, BODY, "k-6");
    now = new Date(now.getTime() + 24 * 60 * 60 * 1000 + 1000);
    const later = await post(app, BODY, "k-6");
    expect(later.statusCode).toBe(201);
    expect(later.json().id).not.toBe(first.json().id);
  });

  it("survives a restart through the data file", async () => {
    const dir = mkdtempSync(join(tmpdir(), "srv001-idem-"));
    try {
      const file = join(dir, "tasks.json");
      const one = make({ store: await JsonFileTaskStore.open(file, { logger: quiet, debounceMs: 5 }) });
      const app1 = await appFor(one);
      const created = await post(app1, { ...BODY, autoStart: false }, "k-7");
      await one.store.flush();

      const two = make({ store: await JsonFileTaskStore.open(file, { logger: quiet, debounceMs: 5 }) });
      const app2 = await appFor(two);
      const replay = await post(app2, { ...BODY, autoStart: false }, "k-7");
      expect(replay.statusCode).toBe(200);
      expect(replay.json().id).toBe(created.json().id);
      expect(two.calls.list("owner")).toHaveLength(1);
      await two.store.flush();
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });

  it("auto start dials only after the store flush finished", async () => {
    const store = new HeldFlushStore();
    const parts = make({ store });
    const app = await appFor(parts);

    const res = await post(app, BODY, "k-8");
    await vi.waitFor(() => expect(store.held.length).toBeGreaterThan(0));
    await new Promise((resolve) => setTimeout(resolve, 20));
    expect(parts.provider.starts).toEqual([]);
    expect(parts.calls.get("owner", res.json().id).status).toBe("awaiting_approval");

    store.held.forEach((h) => h.resolve());
    await vi.waitFor(() => expect(parts.provider.starts).toEqual([res.json().id]));
  });

  it("a crash before the flush dials nothing; the resend with the same key dials once", async () => {
    const store = new HeldFlushStore();
    const crashed = make({ store });
    const app1 = await appFor(crashed);
    await post(app1, BODY, "k-9");
    await vi.waitFor(() => expect(store.held.length).toBeGreaterThan(0));
    // The process dies here: the held flush never completes, so the disk has nothing.
    expect(crashed.provider.starts).toEqual([]);

    const restarted = make({ store: new InMemoryTaskStore() });
    const app2 = await appFor(restarted);
    const resend = await post(app2, BODY, "k-9");
    const again = await post(app2, BODY, "k-9");
    expect(resend.statusCode).toBe(201);
    expect(again.statusCode).toBe(200);
    await vi.waitFor(() => expect(restarted.provider.starts).toHaveLength(1));
    await new Promise((resolve) => setTimeout(resolve, 20));
    expect(restarted.provider.starts).toHaveLength(1);
    expect(crashed.provider.starts).toEqual([]);
  });

  it("a failed flush blocks the auto start with store_unavailable", async () => {
    const store = new HeldFlushStore();
    const parts = make({ store });
    const app = await appFor(parts);
    const res = await post(app, BODY, "k-10");
    await vi.waitFor(() => expect(store.held.length).toBeGreaterThan(0));
    store.held.forEach((h) => h.reject(new Error("disk full")));

    await vi.waitFor(() => expect(parts.calls.get("owner", res.json().id).autoStartBlocked?.code).toBe("store_unavailable"));
    expect(parts.calls.get("owner", res.json().id).status).toBe("awaiting_approval");
    expect(parts.provider.starts).toEqual([]);
  });

  it("never shows the key or fingerprint on any of the eight exits", async () => {
    const parts = make();
    const app = await appFor(parts);
    const hidden = (task: object) => !("idempotencyKey" in task) && !("requestFingerprint" in task);

    const messages: { type: string; task?: object; tasks?: object[] }[] = [];
    const ws = await app.injectWS("/v1/stream", {}, {
      onInit: (socket) => socket.on("message", (data) => messages.push(JSON.parse(data.toString()) as (typeof messages)[number])),
    });

    const created = await post(app, { ...BODY, autoStart: false }, "k-11");
    const replay = await post(app, { ...BODY, autoStart: false }, "k-11");
    const id = created.json().id as string;
    await vi.waitFor(() => expect(parts.calls.get("owner", id).status).toBe("awaiting_approval"));
    expect((parts.calls.get("owner", id) as CallTask & { idempotencyKey?: string }).idempotencyKey).toBe("k-11");

    const list = await app.inject({ method: "GET", url: "/v1/tasks" });
    const one = await app.inject({ method: "GET", url: `/v1/tasks/${id}` });
    const approved = await app.inject({ method: "POST", url: `/v1/tasks/${id}/approve-plan`, payload: {} });
    const session = parts.provider.sessions.get(id)!;
    session.markRinging();
    session.markConnected();
    const decision = session.requestApproval("진행할까요?");
    const approvalId = parts.calls.get("owner", id).approvals[0]!.id;
    const approval = await app.inject({ method: "POST", url: `/v1/tasks/${id}/approvals/${approvalId}`, payload: { decision: "approve" } });
    await decision;
    const canceled = await app.inject({ method: "POST", url: `/v1/tasks/${id}/cancel` });

    for (const [name, task] of [
      ["201", created.json()],
      ["200 replay", replay.json()],
      ["GET /v1/tasks/:id", one.json()],
      ["approve-plan", approved.json()],
      ["approval decision", approval.json()],
      ["cancel", canceled.json()],
      ...list.json().tasks.map((t: object) => ["GET /v1/tasks", t]),
    ] as [string, object][]) {
      expect(hidden(task), name).toBe(true);
    }

    // A second socket sees the snapshot with this task in it.
    const snapshotMessages: { type: string; tasks?: object[] }[] = [];
    const ws2 = await app.injectWS("/v1/stream", {}, {
      onInit: (socket) => socket.on("message", (data) => snapshotMessages.push(JSON.parse(data.toString()) as (typeof snapshotMessages)[number])),
    });
    await vi.waitFor(() => expect(snapshotMessages.length).toBeGreaterThan(0));
    expect(snapshotMessages[0]!.type).toBe("snapshot");
    expect(snapshotMessages[0]!.tasks!.length).toBe(1);
    expect(snapshotMessages[0]!.tasks!.every(hidden)).toBe(true);

    const updates = messages.filter((m) => m.type === "task.updated");
    expect(updates.length).toBeGreaterThan(2);
    expect(updates.every((m) => hidden(m.task!))).toBe(true);
    ws.terminate();
    ws2.terminate();
  });

  it("lets a browser send the Idempotency-Key header (CORS preflight, plan R10)", async () => {
    const parts = make();
    const app = await appFor(parts, "http://localhost:5000");
    const res = await app.inject({
      method: "OPTIONS",
      url: "/v1/tasks",
      headers: {
        origin: "http://localhost:5000",
        "access-control-request-method": "POST",
        "access-control-request-headers": "content-type,idempotency-key",
      },
    });
    expect(res.statusCode).toBeLessThan(300);
    expect(String(res.headers["access-control-allow-headers"]).toLowerCase()).toContain("idempotency-key");
  });
});

describe("POST /v1/tasks conditions (SPEC-SRV-001 AC-006)", () => {
  it("stores conditions separately and strips the exact goal tail", async () => {
    const parts = make();
    const app = await appFor(parts);
    const res = await post(app, {
      ...BODY,
      autoStart: false,
      goal: "예약\n조건: 8시도 괜찮음 / 창가",
      conditions: ["8시도 괜찮음", "창가"],
    });
    expect(res.statusCode).toBe(201);
    expect(res.json().goal).toBe("예약");
    expect(res.json().conditions).toEqual(["8시도 괜찮음", "창가"]);

    const other = await post(app, { ...BODY, autoStart: false, goal: "예약 해 주세요", conditions: ["창가"] });
    expect(other.json().goal).toBe("예약 해 주세요");
    expect(other.json().conditions).toEqual(["창가"]);

    const old = await post(app, { ...BODY, autoStart: false, goal: "예약\n조건: 창가" });
    expect(old.json().goal).toBe("예약\n조건: 창가");
    expect("conditions" in old.json()).toBe(false);
  });

  it("rejects 6 conditions or a 201-character one", async () => {
    const parts = make();
    const app = await appFor(parts);
    expect((await post(app, { ...BODY, conditions: ["a", "b", "c", "d", "e", "f"] })).statusCode).toBe(400);
    expect((await post(app, { ...BODY, conditions: ["가".repeat(201)] })).statusCode).toBe(400);
    expect((await post(app, { ...BODY, conditions: [] })).statusCode).toBe(201);
  });
});
