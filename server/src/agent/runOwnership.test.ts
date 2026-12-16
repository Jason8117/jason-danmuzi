import { randomUUID } from "node:crypto";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, describe, expect, it, vi } from "vitest";
import { type Harness, harness, plan } from "./__fixtures__/harness.js";
import { InMemoryRunStore, JsonFileRunStore } from "./runStore.js";
import type { AgentRun } from "./types.js";

// SPEC-AUTH-001 REQ-008, REQ-010, REQ-011 (AC-008, AC-010 b, AC-011 c, d): runs of two users.

const DAY = 24 * 60 * 60 * 1000;
const NOW = new Date("2026-12-10T03:00:00.000Z");
let h: Harness;
let dir: string | undefined;
afterEach(() => {
  h.cleanup();
  if (dir) rmSync(dir, { recursive: true, force: true });
  dir = undefined;
});

const failure = async (attempt: () => unknown) => {
  try {
    await attempt();
  } catch (error) {
    const { statusCode, code, message } = error as { statusCode: number; code: string; message: string };
    return { statusCode, code, message };
  }
  throw new Error("expected a failure");
};
const stored = (userId: string, extra: Partial<AgentRun> = {}): AgentRun => ({
  id: randomUUID(),
  userId,
  version: 1,
  planVersion: 1,
  status: "completed",
  request: "x",
  language: "ko",
  steps: [],
  records: [],
  replans: 0,
  createdAt: NOW.toISOString(),
  updatedAt: NOW.toISOString(),
  ...extra,
});

describe("a run belongs to the user who made it", () => {
  it("lists the newest 50 of one user, not of everyone (AC-008 b)", () => {
    const store = new InMemoryRunStore();
    const b = stored("B", { createdAt: new Date(NOW.getTime() - DAY).toISOString() });
    store.save(b);
    for (let i = 0; i < 60; i++) store.save(stored("A"));
    h = harness({ store });
    expect(h.service.list("A")).toHaveLength(50);
    expect(h.service.list("B")).toEqual([b]);
    expect(h.service.countAll()).toBe(61);
  });

  it("every action on another user's run is the missing run's 404 and changes nothing", async () => {
    h = harness({ replies: [{ steps: [plan.calendar(), plan.doc()] }] });
    const run = await h.service.create("A", { text: "정리해 줘" });
    expect(run).toMatchObject({ userId: "A", status: "awaiting_plan_approval" });
    const before = structuredClone(run);
    const actions = (id: string) => [
      () => h.service.get("B", id),
      () => h.service.approvePlan("B", id, 1),
      () => h.service.confirmStep("B", id, "s", { decision: "approve" } as never),
      () => h.service.handoffDone("B", id),
      () => h.service.cancel("B", id),
      () => h.service.delete("B", id),
    ];
    const missing = actions(randomUUID());
    for (const [i, action] of actions(run.id).entries()) expect(await failure(action), String(i)).toEqual(await failure(missing[i]!));
    expect(h.service.get("A", run.id)).toEqual(before);
  });

  it("another user's evidence is undefined without touching a file (AC-008 e)", async () => {
    h = harness({ replies: [{ steps: [plan.search()] }] });
    const { id } = await h.service.create("A", { text: "가격 봐 줘" });
    await h.service.settled(id);
    const ref = h.service.get("A", id).steps[0]!.evidence[0]!;
    const read = vi.spyOn(h.evidence, "read");
    expect(await h.service.readEvidence("B", id, ref.id)).toBeUndefined();
    expect(read).not.toHaveBeenCalled();
    expect((await h.service.readEvidence("A", id, ref.id))?.mime).toBe("image/png");
  });

  it("the same Idempotency-Key gives each user a run, also when both arrive at once (AC-010 b)", async () => {
    h = harness({ replies: [{ steps: [plan.calendar(), plan.doc()] }, { steps: [plan.calendar(), plan.doc()] }] });
    const idempotency = { key: "k", fingerprint: "f" };
    const [a, b] = await Promise.all([
      h.service.createOnce("A", { text: "정리해 줘" }, idempotency),
      h.service.createOnce("B", { text: "정리해 줘" }, idempotency),
    ]);
    expect([a!.replayed, b!.replayed]).toEqual([false, false]);
    expect([a!.run.userId, b!.run.userId]).toEqual(["A", "B"]);
    const again = await h.service.createOnce("A", { text: "정리해 줘" }, idempotency);
    expect(again).toMatchObject({ replayed: true, run: { id: a!.run.id } });
    expect((await h.service.createOnce("B", { text: "정리해 줘" }, idempotency)).run.id).toBe(b!.run.id);
  });

  it("a user id and a key never run into another pair", async () => {
    h = harness({ replies: [{ steps: [plan.calendar(), plan.doc()] }, { steps: [plan.calendar(), plan.doc()] }] });
    await h.service.createOnce("A", { text: "x" }, { key: "Bk", fingerprint: "f" });
    expect((await h.service.createOnce("AB", { text: "x" }, { key: "k", fingerprint: "f" })).replayed).toBe(false);
  });
});

describe("background work keeps the owner (REQ-011)", () => {
  it("sweep deletes and idles runs of every user, each published as its owner's (AC-011 d)", async () => {
    const store = new InMemoryRunStore();
    const old = new Date(NOW.getTime() - 31 * DAY).toISOString();
    const idle = new Date(NOW.getTime() - 8 * DAY).toISOString();
    const expired = { A: stored("A", { createdAt: old, endedAt: old }), B: stored("B", { createdAt: old, endedAt: old }) };
    const waiting = stored("B", { status: "awaiting_plan_approval", updatedAt: idle });
    const kept = stored("A");
    for (const run of [expired.A, expired.B, waiting, kept]) store.save(run);
    h = harness({ store, clock: () => NOW });
    const deleted = vi.spyOn(h.evidence, "deleteRun");
    await h.service.sweep();
    expect(deleted.mock.calls.map(([id]) => id).sort()).toEqual([expired.A.id, expired.B.id].sort());
    expect(h.events.filter((e) => e.type === "run.deleted")).toEqual(
      expect.arrayContaining([
        { type: "run.deleted", userId: "A", runId: expired.A.id },
        { type: "run.deleted", userId: "B", runId: expired.B.id },
      ]),
    );
    expect(h.service.get("B", waiting.id)).toMatchObject({ status: "canceled", cancelReason: "idle_timeout" });
    expect(h.events.filter((e) => e.type === "run.updated").map((e) => e.userId)).toEqual(["B"]);
    expect(h.service.list("A")).toEqual([kept]);
  });

  it("a restart ends an interrupted run as its owner's (AC-011 c)", async () => {
    dir = mkdtempSync(join(tmpdir(), "run-ownership-"));
    const path = join(dir, "runs.json");
    const first = await JsonFileRunStore.open(path);
    const running = stored("A", { status: "running" });
    first.save(running);
    await first.flush();
    h = harness({ store: await JsonFileRunStore.open(path) });
    await h.service.recover();
    expect(h.service.get("A", running.id)).toMatchObject({ status: "failed", failureCode: "interrupted", userId: "A" });
    expect(h.service.list("B")).toEqual([]);
    expect(new Set(h.events.map((e) => e.userId))).toEqual(new Set(["A"]));
    await h.store.flush();
  });
});
