import { existsSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { EvidenceStore } from "../../agent/evidenceStore.js";
import type { AgentRun } from "../../agent/types.js";
import type { CallBrain } from "../../brain/types.js";
import type { CallTask } from "../../domain/types.js";
import { EventBus, type ServerEvent } from "../../events/eventBus.js";
import { RoutineService } from "../../routines/routineService.js";
import type { Routine } from "../../routines/types.js";
import { CallService } from "../../services/callService.js";
import { InMemoryTaskStore } from "../taskStore.js";
import { ErasedUsers } from "../erasedUsers.js";
import { type AppDatabase, openDatabase } from "./database.js";
import { SqliteRoutineStore, SqliteRunStore, SqliteTaskStore } from "./recordStores.js";
import { SqliteDailyUsage } from "./usage.js";

// SPEC-AUTH-001 REQ-017, design.md §7.1 (AC-017 f): a save of an erased user is refused by the store, whoever makes it.

const AT = "2026-12-01T00:00:00.000Z";
const A = "00000000-0000-4000-8000-00000000000a";
const B = "00000000-0000-4000-8000-00000000000b";
const RUN = "11111111-1111-4111-8111-111111111111";
const task = (id: string, userId: string) =>
  ({ id, userId, version: 1, status: "completed", goal: "문의", createdAt: AT, updatedAt: AT, transcript: [], approvals: [] }) as unknown as CallTask;
const run = (id: string, userId: string) =>
  ({ id, userId, version: 1, status: "completed", request: "부탁", createdAt: AT, updatedAt: AT, steps: [], records: [] }) as unknown as AgentRun;
const routine = (id: string, userId: string) =>
  ({ id, userId, kind: "reminder", title: "출석", schedule: { freq: "daily", time: "21:00", tz: "Asia/Seoul" }, openUrl: null, enabled: true, createdAt: AT, updatedAt: AT, version: 1 }) as Routine;
const quiet = { info: () => undefined, warn: () => undefined, error: () => undefined };

let dir: string;
let db: AppDatabase;
let erased: ErasedUsers;
const options = () => ({ path: join(dir, "kolbi.db"), logger: quiet, erased });
const rows = (table: string) => db.prepare(`SELECT user_id FROM ${table}`).all().map((row) => row.user_id);
beforeEach(async () => {
  dir = mkdtempSync(join(tmpdir(), "late-saves-"));
  db = await openDatabase(join(dir, "kolbi.db"), { logger: quiet });
  erased = new ErasedUsers();
});
afterEach(() => {
  db.close();
  rmSync(dir, { recursive: true, force: true });
});

describe("the record stores refuse an erased user's save", () => {
  it("tasks and runs: false, nothing in memory or the file; another user's save goes on", async () => {
    const tasks = new SqliteTaskStore(db, options());
    const runs = new SqliteRunStore(db, options());
    erased.markUser(A);
    expect(tasks.save(task("t-a", A))).toBe(false);
    expect(runs.save(run("r-a", A))).toBe(false);
    expect(tasks.save(task("t-b", B))).toBe(true);
    expect(runs.save(run("r-b", B))).toBe(true);
    await tasks.flush();
    await runs.flush();
    expect([tasks.get("t-a"), runs.get("r-a")]).toEqual([undefined, undefined]);
    expect([rows("tasks"), rows("runs")]).toEqual([[B], [B]]);
  });

  it("routines: a list with an erased user's routine is not written", async () => {
    const routines = new SqliteRoutineStore(db, options());
    expect(await routines.save([routine("x-b", B)])).toBe(true);
    erased.markUser(A);
    expect(await routines.save([routine("x-b", B), routine("x-a", A)])).toBe(false);
    expect(rows("routines")).toEqual([B]);
    expect(routines.initial().map((r) => r.id)).toEqual(["x-b"]);
  });

  // PR②c review N-4: the service forgets A after the store does; B's change in between is not lost.
  it("routines: A's leftovers in another user's list are left out, and B's change is written", async () => {
    const routines = new SqliteRoutineStore(db, options());
    const mine = routine("x-b", B);
    const theirs = routine("x-a", A);
    expect(await routines.save([mine, theirs])).toBe(true);
    erased.markUser(A);
    db.exec("DELETE FROM routines WHERE user_id = '" + A + "'");
    routines.forget(A);
    const changed = { ...mine, enabled: false, version: 2 };
    expect(await routines.save([changed, theirs])).toBe(true);
    expect(rows("routines")).toEqual([B]);
    expect(JSON.parse(String(db.prepare("SELECT json FROM routines").get()!.json)).enabled).toBe(false);
    expect(routines.initial()).toEqual([changed]);
    // A change of A's own is still refused.
    expect(await routines.save([changed, { ...theirs, version: 2 }])).toBe(false);
  });

  it("usage: an erased user's late count is dropped", async () => {
    const usage = new SqliteDailyUsage(db, options());
    erased.markUser(A);
    usage.today().add(A, "calls", 1);
    usage.today().add(B, "calls", 1);
    await usage.flush();
    expect([usage.today().used(A, "calls"), usage.today().used(B, "calls")]).toEqual([0, 1]);
    expect(db.prepare("SELECT subject FROM usage").all().map((row) => row.subject)).toEqual([B]);
  });
});

describe("the services send no event for a refused save", () => {
  it("CallService: no task.updated", async () => {
    const store = new SqliteTaskStore(db, options());
    const bus = new EventBus();
    const events: ServerEvent[] = [];
    bus.subscribe((event) => void events.push(event));
    const brain = { name: "heuristic", createPlan: async () => ({}), summarize: async () => ({}) } as unknown as CallBrain;
    const provider = { name: "simulated" as const, start: async () => undefined, hangup: async () => undefined };
    const calls = new CallService(store, bus, brain, provider, { maxConcurrentCalls: 1, maxCallsPerDay: 1, approvalTimeoutMs: 1, maxCallDurationMs: 1, logger: quiet, clock: () => new Date(AT) });
    const created = calls.create(A, { targetName: "가게", phoneNumber: "010-1234-5678", goal: "문의", language: "ko", requesterName: "김" }, { callAt: "2026-12-02T10:00:00.000Z" });
    erased.markUser(A);
    events.length = 0;
    await calls.cancel(A, created.id).catch(() => undefined);
    expect(events.filter((event) => event.type === "task.updated")).toEqual([]);
  });

  it("a store whose save returns nothing is not refusing (the static stores and older fakes)", async () => {
    class Quiet extends InMemoryTaskStore {
      override save(item: CallTask): void {
        super.save(item);
      }
    }
    const bus = new EventBus();
    const events: ServerEvent[] = [];
    bus.subscribe((event) => void events.push(event));
    const brain = { name: "heuristic", createPlan: async () => ({}), summarize: async () => ({}) } as unknown as CallBrain;
    const provider = { name: "simulated" as const, start: async () => undefined, hangup: async () => undefined };
    const calls = new CallService(new Quiet(), bus, brain, provider, { maxConcurrentCalls: 1, maxCallsPerDay: 1, approvalTimeoutMs: 1, maxCallDurationMs: 1, logger: quiet, clock: () => new Date(AT) });
    const created = calls.create(A, { targetName: "가게", phoneNumber: "010-1234-5678", goal: "문의", language: "ko", requesterName: "김" }, { callAt: "2026-12-02T10:00:00.000Z" });
    events.length = 0;
    await calls.cancel(A, created.id);
    expect(events.filter((event) => event.type === "task.updated").length).toBeGreaterThan(0);
  });

  it("RoutineService: a refused list is 404, memory and events unchanged", async () => {
    const store = new SqliteRoutineStore(db, options());
    const bus = new EventBus();
    const events: ServerEvent[] = [];
    bus.subscribe((event) => void events.push(event));
    const service = new RoutineService(store, bus);
    erased.markUser(A);
    await expect(service.create(A, { title: "출석", schedule: { freq: "daily", time: "21:00", tz: "Asia/Seoul" }, openUrl: null } as never)).rejects.toMatchObject({ statusCode: 404 });
    expect(service.list(A)).toEqual([]);
    expect(events).toEqual([]);
    expect(rows("routines")).toEqual([]);
  });
});

describe("evidence of an erased run", () => {
  it("is not written, and a write that ends after the erase takes its folder with it", async () => {
    const root = join(dir, "accounts-run-evidence");
    let checks = 0;
    const evidence = new EvidenceStore(root, { erased: { hasRun: (id) => id === RUN && checks++ > 0 } });
    // Erased between the check before and the one after the write.
    await expect(evidence.addText(RUN, "본문", { where: "a.test/", fetchedAt: AT })).rejects.toThrow(/erased/);
    expect(existsSync(join(root, RUN))).toBe(false);
    await expect(evidence.addPlaceholder(RUN)).rejects.toThrow(/erased/);
    expect(existsSync(join(root, RUN))).toBe(false);
  });
});
