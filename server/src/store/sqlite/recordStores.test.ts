import { existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { inspect } from "node:util";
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
    expect(logger.error).toHaveBeenCalledWith({ path, code: "ERR_SQLITE_ERROR", errcode: 1811 }, "Routines write failed");
  });
});

/** A seeded random number generator (mulberry32), so a failure can be run again. */
function random(seed: number): () => number {
  let a = seed;
  return () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

describe("erasing one user's records (design.md §6)", () => {
  const SECRET = "지워야-하는-비밀-문장";
  const bytes = () => [path, `${path}-wal`, `${path}-shm`, `${path}-journal`].map((file) => (existsSync(file) ? readFileSync(file).toString("latin1") : "")).join("");
  const has = (text: string) => bytes().includes(Buffer.from(text, "utf8").toString("latin1"));
  const openStores = () => ({ tasks: new SqliteTaskStore(db, options()), runs: new SqliteRunStore(db, options()), routines: new SqliteRoutineStore(db, options()) });

  it("leaves nothing of them in the database file or the WAL, and keeps the others in all three tables", async () => {
    const stores = openStores();
    const { tasks, runs, routines } = stores;
    const kept = {
      tasks: Array.from({ length: 50 }, (_, i) => task(`b${i}`, "user-stays", { goal: `남는-문장 ${i}` })),
      runs: Array.from({ length: 5 }, (_, i) => run(`s${i}`, "user-stays", { request: `남는 부탁 ${i}` })),
      routines: [routine("y", "user-stays", { title: "남는 알림" }), routine("w", "user-stays"), routine("a", "user-stays")],
    };
    for (let i = 0; i < 50; i++) {
      tasks.save(task(`a${i}`, "user-gone", { goal: `${SECRET} `.repeat(400) }));
      tasks.save(kept.tasks[i]!);
    }
    for (const r of kept.runs) runs.save(r);
    runs.save(run("r1", "user-gone", { request: SECRET }));
    await routines.save([kept.routines[0]!, routine("x", "user-gone", { title: SECRET }), ...kept.routines.slice(1)]);
    await Promise.all([tasks.flush(), runs.flush()]);
    expect(has(SECRET)).toBe(true);

    tasks.save(tasks.get("a2")!); // still waiting for its write
    eraseUserRecords(db, "user-gone", stores);
    await tasks.flush();
    expect(has(SECRET)).toBe(false);
    expect(has("user-gone")).toBe(false);

    const check = ({ tasks, runs, routines }: typeof stores) => {
      expect(tasks.listAll().sort((a, b) => a.id.localeCompare(b.id))).toEqual([...kept.tasks].sort((a, b) => a.id.localeCompare(b.id)));
      expect(runs.listAll().sort((a, b) => a.id.localeCompare(b.id))).toEqual(kept.runs);
      expect(routines.initial()).toEqual(kept.routines);
    };
    check(stores);
    await reopen();
    check(openStores());
  });

  it("SPEC-MEM-001 AC-018d: a run's said / context / memory go with the withdrawal", async () => {
    const stores = openStores();
    stores.runs.save(run("kept", "user-stays", { said: "남는 문장" }));
    stores.runs.save(
      run("m1", "user-gone", {
        said: "MEMTRACE_said",
        context: { history: [{ role: "run", text: "MEMTRACE_ctx" }], carry: "MEMTRACE_carry" },
        memory: [{ id: "a", category: "places", text: "MEMTRACE_mem" }],
        memoryUsed: ["a"],
      }),
    );
    await stores.runs.flush();
    expect(has("MEMTRACE_ctx")).toBe(true);
    eraseUserRecords(db, "user-gone", stores);
    for (const marker of ["MEMTRACE_said", "MEMTRACE_ctx", "MEMTRACE_carry", "MEMTRACE_mem"]) expect(has(marker)).toBe(false);
    expect(stores.runs.listAll().map((r) => r.id)).toEqual(["kept"]);
  });

  it("leaves nothing after records of mixed sizes were added, changed, deleted and checkpointed in any order", async () => {
    const left: string[] = [];
    for (let seed = 1; seed <= 120; seed++) {
      closeQuietly(db);
      path = join(dir, `mixed-${seed}.db`);
      await reopen();
      const next = random(seed);
      const int = (n: number) => Math.floor(next() * n);
      const stores = openStores();
      for (let step = 0; step < 120; step++) {
        const user = next() < 0.5 ? "user-gone" : "user-stays";
        const id = `${user}-${int(25)}`;
        const body = (user === "user-gone" ? SECRET : "남는-문장").repeat(1 + int([4, 20, 70][int(3)]!));
        const kind = next();
        if (kind < 0.55) stores.tasks.save(task(id, user, { goal: body }));
        else if (kind < 0.75) stores.runs.save(run(id, user, { request: body }));
        else if (kind < 0.9) stores.tasks.delete(id);
        else if (kind < 0.95) db.exec("PRAGMA wal_checkpoint(TRUNCATE)");
        if (next() < 0.5) await Promise.all([stores.tasks.flush(), stores.runs.flush()]);
      }
      await Promise.all([stores.tasks.flush(), stores.runs.flush()]);
      const stay = [...stores.tasks.listByUser("user-stays"), ...stores.runs.listByUser("user-stays")];
      eraseUserRecords(db, "user-gone", stores);
      if (has(SECRET)) left.push(`seed ${seed}: content`);
      else if (has("user-gone")) left.push(`seed ${seed}: user id`);
      const again = openStores();
      expect([...again.tasks.listAll(), ...again.runs.listAll()].map((r) => r.id).sort()).toEqual(stay.map((r) => r.id).sort());
    }
    expect(left).toEqual([]);
  }, 60_000);

  it("a file that could not be rewritten is an error; the records stay erased and a second try finishes", async () => {
    const stores = openStores();
    for (const id of ["t1", "t2"]) stores.tasks.save(task(id, "user-gone", { goal: SECRET }));
    for (const id of ["t3", "t4"]) stores.tasks.save(task(id, "user-stays"));
    await stores.tasks.flush();
    // A statement that is still being read makes VACUUM fail, as a full disk would.
    const reading = db.prepare("WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 9) SELECT i FROM n").iterate();
    reading.next();
    expect(() => eraseUserRecords(db, "user-gone", stores)).toThrow(/erased, but/);
    reading.return?.();
    expect(stores.tasks.listByUser("user-gone")).toEqual([]);
    expect(db.prepare("SELECT id FROM tasks ORDER BY id").all()).toEqual([{ id: "t3" }, { id: "t4" }]);
    eraseUserRecords(db, "user-gone", stores);
    expect(has("user-gone")).toBe(false);
  });
});

describe("what a failure tells", () => {
  it("a damaged row stops the start without quoting the record", async () => {
    const tasks = new SqliteTaskStore(db, options());
    tasks.save(task("t1", "A"));
    await tasks.flush();
    db.exec("UPDATE tasks SET json = '비밀 부탁 010-1234-5678'");
    const error = await Promise.resolve().then(() => new SqliteTaskStore(db, options())).then(() => undefined, (e: unknown) => e as Error);
    expect(error?.message).toMatch(/tasks/);
    expect(inspect(error, { depth: 9 })).not.toMatch(/비밀|010-1234/);
  });

  it("a failed write logs SQLite's own code too", async () => {
    const tasks = new SqliteTaskStore(db, options());
    const routines = new SqliteRoutineStore(db, options());
    for (const table of ["tasks", "routines"]) db.exec(`CREATE TRIGGER refuse_${table} BEFORE INSERT ON ${table} BEGIN SELECT RAISE(ABORT, 'no'); END`);
    tasks.save(task("t1", "A"));
    await expect(tasks.flush()).rejects.toThrow();
    await expect(routines.save([routine("x", "A")])).rejects.toThrow();
    const codes = { path, code: "ERR_SQLITE_ERROR", errcode: 1811 };
    expect(logger.error.mock.calls).toEqual([
      [{ ...codes, consecutiveFailures: 1 }, "Store write failed"],
      [codes, "Routines write failed"],
    ]);
    await tasks.finalFlush();
  });
});
