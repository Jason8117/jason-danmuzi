import { existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { RUN_STORE_WRITE_FAILED } from "../../agent/runStore.js";
import type { AgentRun } from "../../agent/types.js";
import { OWNER_USER_ID } from "../../auth/principal.js";
import type { CallTask } from "../../domain/types.js";
import type { Routine } from "../../routines/types.js";
import { type AppDatabase, closeQuietly, openDatabase } from "./database.js";
import { eraseUserRecords, SqliteRoutineStore, SqliteRunStore, SqliteTaskStore } from "./recordStores.js";

// SPEC-AUTH-001 REQ-013, REQ-014, design.md §6 (AC-013 a, c; AC-014): the records of accounts mode. The behaviour
// shared with the JSON task store (debounce, retry, final flush) is in store/taskStore.test.ts, run for both.

const AT = "2026-12-01T00:00:00.000Z";
const task = (id: string, userId?: string, extra = {}) =>
  ({ id, ...(userId && { userId }), version: 1, status: "completed", goal: "문의", createdAt: AT, updatedAt: AT, transcript: [], approvals: [], ...extra }) as unknown as CallTask;
const run = (id: string, userId?: string, extra = {}) =>
  ({ id, ...(userId && { userId }), version: 1, status: "completed", request: "부탁", createdAt: AT, updatedAt: AT, steps: [], records: [], ...extra }) as unknown as AgentRun;
const routine = (id: string, userId: string, extra = {}) =>
  ({ id, userId, kind: "reminder", title: "출석", schedule: { freq: "daily", time: "21:00", tz: "Asia/Seoul" }, openUrl: null, enabled: true, createdAt: AT, updatedAt: AT, version: 1, ...extra }) as Routine;

let dir: string;
let path: string;
let db: AppDatabase;
const logger = { info: vi.fn(), warn: vi.fn(), error: vi.fn() };
const options = () => ({ path, logger });
const reopen = async () => {
  closeQuietly(db);
  db = await openDatabase(path, { logger });
};

beforeEach(async () => {
  vi.clearAllMocks();
  dir = mkdtempSync(join(tmpdir(), "sqlite-records-"));
  path = join(dir, "kolbi.db");
  await reopen();
});
afterEach(() => {
  closeQuietly(db);
  rmSync(dir, { recursive: true, force: true });
});

describe("after a restart (a)", () => {
  it("tasks, runs and routines come back as they were, with their owners and order", async () => {
    const tasks = new SqliteTaskStore(db, options());
    const runs = new SqliteRunStore(db, options());
    const routines = new SqliteRoutineStore(db, options());
    const saved = { a: task("t1", "A", { idempotencyKey: "k1" }), b: task("t2", "B"), r: run("r1", "A") };
    tasks.save(saved.a);
    tasks.save(saved.b);
    runs.save(saved.r);
    await routines.save([routine("z", "A"), routine("y", "B"), routine("x", "A")]);
    await Promise.all([tasks.flush(), runs.flush()]);
    await reopen();
    expect(new SqliteTaskStore(db, options()).listByUser("A")).toEqual([saved.a]);
    expect(new SqliteTaskStore(db, options()).getOwned("A", "t2")).toBeUndefined();
    expect(new SqliteRunStore(db, options()).listAll()).toEqual([saved.r]);
    expect(new SqliteRoutineStore(db, options()).initial().map((r) => r.id)).toEqual(["z", "y", "x"]);
    expect(db.prepare("SELECT user_id, idempotency_key, updated_at FROM tasks WHERE id = 't1'").get()).toEqual({ user_id: "A", idempotency_key: "k1", updated_at: AT });
  });

  it("a deleted record stays deleted, and one changed after save is written as it is at the write", async () => {
    const tasks = new SqliteTaskStore(db, options());
    const live = task("t1", "A");
    tasks.save(live);
    tasks.save(task("t2", "A"));
    await tasks.flush();
    live.goal = "바뀐 문의";
    tasks.save(live);
    live.version = 9;
    tasks.delete("t2");
    await tasks.flush();
    await reopen();
    expect(new SqliteTaskStore(db, options()).listAll()).toMatchObject([{ id: "t1", goal: "바뀐 문의", version: 9 }]);
  });

  it("only changed rows are written", async () => {
    const tasks = new SqliteTaskStore(db, options());
    for (let i = 0; i < 20; i++) tasks.save(task(`t${i}`, "A"));
    await tasks.flush();
    const changes = () => Number(db.prepare("SELECT total_changes() AS n").get()!.n);
    const before = changes();
    tasks.save(tasks.get("t3")!);
    await tasks.flush();
    expect(changes() - before).toBe(1);
  });

  it("a run is written without its place candidates (SPEC-AGENT-001 AC-018g)", async () => {
    const runs = new SqliteRunStore(db, options());
    const step = { id: "s", confirm: { call: { source: "place", candidates: [{ label: "역삼점", number: "+82211110002" }] } } };
    runs.save(run("r1", "A", { steps: [step] }));
    await runs.flush();
    expect(String(db.prepare("SELECT json FROM runs").get()!.json)).not.toMatch(/candidates|82211110002/);
    expect(runs.get("r1")!.steps[0]!.confirm!.call!.candidates).toHaveLength(1);
  });
});

describe("a failed run write (the JSON run store's test, agent/runStore.test.ts)", () => {
  it("is logged with the path and error code only, rejects, and the next flush writes it", async () => {
    let fail = true;
    const runs = new SqliteRunStore(db, {
      ...options(),
      commit: async (write) => {
        if (fail) throw Object.assign(new Error("secret body"), { code: "ENOSPC" });
        write();
      },
    });
    runs.save(run("r1", "A"));
    await expect(runs.flush()).rejects.toThrow();
    expect(logger.error.mock.calls).toEqual([[{ path, code: "ENOSPC", consecutiveFailures: 1 }, RUN_STORE_WRITE_FAILED]]);
    fail = false;
    await expect(runs.finalFlush()).resolves.toEqual({ ok: true });
    expect(db.prepare("SELECT id FROM runs").all()).toEqual([{ id: "r1" }]);
  });
});

describe("a record without an owner is refused, never given to anyone (REQ-014)", () => {
  it.each([undefined, "", OWNER_USER_ID])("owner %j", async (userId) => {
    const tasks = new SqliteTaskStore(db, options());
    const runs = new SqliteRunStore(db, options());
    const routines = new SqliteRoutineStore(db, options());
    const orphan = { ...task("t1", "A"), userId } as CallTask;
    expect(() => tasks.save(orphan)).toThrow(/owner/);
    expect(orphan.userId).toBe(userId);
    expect(() => runs.save({ ...run("r1", "A"), userId } as AgentRun)).toThrow(/owner/);
    await expect(routines.save([{ ...routine("x", "A"), userId } as Routine])).rejects.toThrow(/owner/);
    expect([tasks.listAll(), runs.listAll(), routines.initial()]).toEqual([[], [], []]);
  });

  it("a row whose owner column and record disagree stops the start", async () => {
    const tasks = new SqliteTaskStore(db, options());
    tasks.save(task("t1", "A"));
    await tasks.flush();
    db.exec("UPDATE tasks SET user_id = 'B'");
    expect(() => new SqliteTaskStore(db, options())).toThrow(/owner/);
  });
});

describe("the routine store", () => {
  it("writes changes and removals through, and a failed save leaves memory and rows as they were", async () => {
    const store = new SqliteRoutineStore(db, options());
    await store.save([routine("a", "A"), routine("b", "B")]);
    await store.save([routine("a", "A", { title: "바꿈" })]);
    await reopen();
    const after = new SqliteRoutineStore(db, options());
    expect(after.initial()).toEqual([routine("a", "A", { title: "바꿈" })]);
    db.exec("CREATE TRIGGER refuse BEFORE INSERT ON routines BEGIN SELECT RAISE(ABORT, 'no'); END");
    await expect(after.save([routine("c", "C")])).rejects.toThrow();
    expect(after.initial().map((r) => r.id)).toEqual(["a"]);
    expect(db.prepare("SELECT id FROM routines").all()).toEqual([{ id: "a" }]);
    expect(logger.error).toHaveBeenCalledWith({ path, code: "ERR_SQLITE_ERROR" }, "Routines write failed");
  });
});

describe("erasing one user's records (design.md §6)", () => {
  const SECRET = "지워야-하는-비밀-문장";
  const bytes = () => [path, `${path}-wal`, `${path}-shm`, `${path}-journal`].map((file) => (existsSync(file) ? readFileSync(file).toString("latin1") : "")).join("");
  const has = (text: string) => bytes().includes(Buffer.from(text, "utf8").toString("latin1"));

  it("leaves nothing of them in the database file or the WAL, and keeps the others", async () => {
    const tasks = new SqliteTaskStore(db, options());
    const runs = new SqliteRunStore(db, options());
    const routines = new SqliteRoutineStore(db, options());
    for (let i = 0; i < 50; i++) {
      tasks.save(task(`a${i}`, "user-gone", { goal: `${SECRET} `.repeat(400) }));
      tasks.save(task(`b${i}`, "user-stays", { goal: `남는-문장 ` }));
    }
    runs.save(run("r1", "user-gone", { request: SECRET }));
    await routines.save([routine("x", "user-gone", { title: SECRET }), routine("y", "user-stays")]);
    await Promise.all([tasks.flush(), runs.flush()]);
    db.exec("PRAGMA wal_checkpoint(TRUNCATE)");
    // A later, shorter version of a record: its old bytes must go too.
    tasks.get("a1")!.goal = SECRET;
    tasks.save(tasks.get("a1")!);
    await tasks.flush();
    expect(has(SECRET)).toBe(true);

    tasks.save(tasks.get("a2")!); // still waiting for its write
    eraseUserRecords(db, "user-gone", { tasks, runs, routines });
    await tasks.flush();

    expect(tasks.listByUser("user-gone")).toEqual([]);
    expect(runs.listAll()).toEqual([]);
    expect(routines.initial().map((r) => r.id)).toEqual(["y"]);
    expect(has(SECRET)).toBe(false);
    expect(has("user-gone")).toBe(false);
    expect(has("남는-문장")).toBe(true);
    await reopen();
    expect(new SqliteTaskStore(db, options()).listAll()).toHaveLength(50);
  });
});
