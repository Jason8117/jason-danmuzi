import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { DailyUserQuota, DEFAULT_USER_LIMITS } from "../../domain/userQuota.js";
import { type AppDatabase, closeQuietly, openDatabase } from "./database.js";
import { SqliteDailyUsage } from "./usage.js";

// SPEC-AUTH-001 REQ-012, design.md §5 (AC-012 c): the day's counts in the usage table.

let dir: string;
let db: AppDatabase;
let now: Date;
const logger = { info: vi.fn(), warn: vi.fn(), error: vi.fn() };
const path = () => join(dir, "kolbi.db");
const usage = (extra = {}) => new SqliteDailyUsage(db, { path: path(), logger, clock: () => now, ...extra });
const quota = (counts: SqliteDailyUsage, calls = 2) =>
  new DailyUserQuota({ ...DEFAULT_USER_LIMITS, perDay: { ...DEFAULT_USER_LIMITS.perDay, calls } }, counts);
const restart = async () => {
  closeQuietly(db);
  db = await openDatabase(path(), { logger });
};
const rows = () => db.prepare("SELECT subject, day, kind, count FROM usage ORDER BY day, subject, kind").all();

beforeEach(async () => {
  now = new Date("2026-12-02T03:00:00.000Z");
  dir = mkdtempSync(join(tmpdir(), "sqlite-usage-"));
  db = await openDatabase(path(), { logger });
});
afterEach(() => {
  closeQuietly(db);
  rmSync(dir, { recursive: true, force: true });
});

describe("SqliteDailyUsage", () => {
  it("counts survive a restart and start again at Seoul midnight", async () => {
    const before = usage();
    const limits = quota(before);
    limits.take("A", "calls");
    limits.take("A", "calls");
    limits.take("B", "lookup")!.settle(0);
    await before.flush();
    expect(rows()).toEqual([
      { subject: "A", day: "2026-12-02", kind: "calls", count: 2 },
      { subject: "B", day: "2026-12-02", kind: "lookup", count: 0 },
      { subject: "server", day: "2026-12-02", kind: "calls", count: 2 },
      { subject: "server", day: "2026-12-02", kind: "lookup", count: 0 },
    ]);
    await restart();
    const after = quota(usage());
    expect(after.take("A", "calls")).toBeUndefined();
    expect(after.usedByServer("calls")).toBe(2);
    expect(after.take("B", "calls")).toBeDefined();
    now = new Date("2026-12-02T15:00:00.000Z");
    expect(after.take("A", "calls")).toBeDefined();
    expect(after.usedByServer("calls")).toBe(1);
  });

  it("is on disk right after the turn that counted, without waiting for the records' 300 ms", async () => {
    quota(usage()).take("A", "calls");
    await new Promise((resolve) => setTimeout(resolve, 20));
    expect(rows()).toHaveLength(2);
  });

  it("settling after midnight corrects the day it was taken on", async () => {
    const counts = usage();
    const limits = quota(counts, 10);
    const hold = limits.take("A", "web", 4)!;
    await counts.flush();
    now = new Date("2026-12-02T15:00:01.000Z");
    expect(limits.take("A", "web")).toBeDefined();
    hold.settle(1);
    await counts.flush();
    expect(rows().filter((row) => row.kind === "web")).toEqual([
      { subject: "A", day: "2026-12-02", kind: "web", count: 1 },
      { subject: "A", day: "2026-12-03", kind: "web", count: 1 },
    ]);
  });

  it("counts older than yesterday are removed as the days go on", async () => {
    const counts = usage();
    for (const day of ["02", "03", "04"]) {
      now = new Date(`2026-12-${day}T03:00:00.000Z`);
      quota(counts).take("A", "calls");
      await counts.flush();
    }
    expect(new Set(rows().map((row) => row.day))).toEqual(new Set(["2026-12-03", "2026-12-04"]));
  });

  it("old days go on a server that is restarted every day too", async () => {
    for (const day of ["02", "03", "04"]) {
      now = new Date(`2026-12-${day}T03:00:00.000Z`);
      await restart();
      const counts = usage();
      quota(counts).take("A", "calls");
      await counts.flush();
    }
    expect(new Set(rows().map((row) => row.day))).toEqual(new Set(["2026-12-03", "2026-12-04"]));
  });

  it("a clock that steps back over midnight stays on the later day, also after a restart", async () => {
    now = new Date("2026-12-02T15:00:01.000Z"); // 3 December in Seoul
    const counts = usage();
    const limits = quota(counts, 1);
    expect(limits.take("A", "calls")).toBeDefined();
    now = new Date("2026-12-02T14:59:59.000Z");
    expect(limits.take("A", "calls")).toBeUndefined();
    await counts.flush();
    await restart();
    expect(quota(usage(), 1).take("A", "calls")).toBeUndefined();
  });

  it("a clock that was far ahead and came back locks nobody out, and gives nothing back either", async () => {
    const counts = usage();
    const limits = quota(counts, 2);
    const hold = limits.take("A", "calls")!;
    await counts.flush();
    now = new Date("2027-12-02T03:00:00.000Z");
    limits.take("A", "calls");
    limits.take("A", "calls");
    await counts.flush();
    expect(rows()).toContainEqual({ subject: "A", day: "2026-12-02", kind: "calls", count: 1 });
    now = new Date("2026-12-02T04:00:00.000Z");
    expect(limits.take("A", "calls")).toBeDefined();
    expect(limits.take("A", "calls")).toBeUndefined();
    hold.settle(0); // taken before the clock moved; it is still the same day's count
    expect(limits.take("A", "calls")).toBeDefined();
    expect(limits.take("A", "calls")).toBeUndefined();
    await counts.flush();
    await restart();
    expect(quota(usage(), 2).take("A", "calls")).toBeUndefined();
  });

  it("a failed write keeps the counts in memory, so the limit still holds, and is written by the next one", async () => {
    let fail = true;
    const counts = usage({
      commit: async (write: () => void) => {
        if (fail) throw Object.assign(new Error("full"), { code: "ENOSPC" });
        write();
      },
    });
    const limits = quota(counts, 1);
    limits.take("A", "calls");
    await expect(counts.flush()).rejects.toThrow();
    expect(limits.take("A", "calls")).toBeUndefined();
    fail = false;
    await expect(counts.finalFlush()).resolves.toEqual({ ok: true });
    expect(rows()).toHaveLength(2);
  });
});
