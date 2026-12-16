import { describe, expect, it } from "vitest";
import { DEFAULT_USER_LIMITS, MemoryUserQuota } from "./userQuota.js";

// SPEC-AUTH-001 REQ-012 (design.md §5): one user's daily counts.

function setup(perDay: Partial<typeof DEFAULT_USER_LIMITS.perDay> = {}) {
  const clock = { now: new Date("2026-12-02T14:59:00.000Z") }; // 23:59 in Seoul
  return { clock, quota: new MemoryUserQuota({ ...DEFAULT_USER_LIMITS, perDay: { ...DEFAULT_USER_LIMITS.perDay, ...perDay } }, () => clock.now) };
}

describe("MemoryUserQuota", () => {
  it("has the limits of design.md §5", () => {
    expect(DEFAULT_USER_LIMITS).toEqual({
      concurrentCalls: 1,
      pendingScheduled: 5,
      perDay: { calls: 10, task_create: 30, run_create: 20, lookup: 30, attachment: 20, mail: 20, web: 50, intake: 200, place_search: 100 },
    });
  });

  it("counts each user and each kind alone", () => {
    const { quota } = setup({ lookup: 1, mail: 1 });
    expect(quota.take("A", "lookup")).toBeDefined();
    expect(quota.take("A", "lookup")).toBeUndefined();
    expect(quota.take("A", "mail")).toBeDefined();
    expect(quota.take("B", "lookup")).toBeDefined();
  });

  it("takes all of a count or nothing, and hasRoom takes nothing", () => {
    const { quota } = setup({ web: 4 });
    quota.take("A", "web", 2);
    expect(quota.hasRoom("A", "web", 2)).toBe(true);
    expect(quota.take("A", "web", 3)).toBeUndefined();
    expect(quota.take("A", "web", 2)).toBeDefined();
    expect(quota.hasRoom("A", "web")).toBe(false);
  });

  it("settle puts the real count in place of the reserved one, also past the limit", () => {
    const { quota } = setup({ web: 5 });
    quota.take("A", "web", 3)!.settle(1);
    expect(quota.hasRoom("A", "web", 4)).toBe(true);
    quota.take("A", "web", 3)!.settle(0);
    expect(quota.hasRoom("A", "web", 4)).toBe(true);
    quota.take("A", "web", 3)!.settle(7);
    expect(quota.hasRoom("A", "web")).toBe(false);
  });

  it("starts again at Seoul midnight; a hold from yesterday does not change today", () => {
    const { quota, clock } = setup({ web: 3 });
    const yesterday = quota.take("A", "web", 3)!;
    expect(quota.hasRoom("A", "web")).toBe(false);
    clock.now = new Date("2026-12-02T15:00:00.000Z");
    expect(quota.take("A", "web", 2)).toBeDefined();
    yesterday.settle(0);
    expect(quota.hasRoom("A", "web", 2)).toBe(false);
  });
});

describe("server-wide counts of the same day (REQ-012)", () => {
  it("adds up the users' calls, lookups, attachments and mail, also through settle", () => {
    const { quota, clock } = setup();
    quota.take("A", "calls");
    quota.take("B", "calls");
    quota.take("B", "lookup")!.settle(0);
    expect(quota.usedByServer("calls")).toBe(2);
    expect(quota.usedByServer("lookup")).toBe(0);
    clock.now = new Date("2026-12-02T15:00:00.000Z");
    expect(quota.usedByServer("calls")).toBe(0);
  });

  it("a user cannot be mistaken for the server", () => {
    const { quota } = setup();
    expect(() => quota.take("server", "calls")).toThrow();
  });
});
