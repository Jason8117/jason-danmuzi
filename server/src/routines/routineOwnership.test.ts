import { describe, expect, it } from "vitest";
import { EventBus, type ServerEvent } from "../events/eventBus.js";
import { InMemoryRoutineStore } from "./routineStore.js";
import { RoutineService } from "./routineService.js";
import { MAX_ROUTINES, type RoutineInput } from "./types.js";

// SPEC-AUTH-001 REQ-008, REQ-012 (AC-008): a routine is seen and changed by its owner only.

const input = (title = "출석"): RoutineInput => ({ title, schedule: { freq: "daily", time: "21:00", tz: "Asia/Seoul" }, openUrl: null });

describe("routines of two users", () => {
  it("lists and stores each user's own", async () => {
    const store = new InMemoryRoutineStore();
    const service = new RoutineService(store, new EventBus());
    const a = await service.create("A", input("가"));
    const b = await service.create("B", input("나"));
    expect(service.list("A").map((r) => r.id)).toEqual([a.id]);
    expect(service.list("B").map((r) => r.id)).toEqual([b.id]);
    expect(service.list("C")).toEqual([]);
    expect(store.initial().map((r) => r.userId)).toEqual(["A", "B"]);
    expect(service.countAll()).toBe(2);
  });

  it("another user's routine answers like a missing one and stays as it was", async () => {
    const bus = new EventBus();
    const service = new RoutineService(new InMemoryRoutineStore(), bus);
    const a = await service.create("A", input());
    const events: ServerEvent[] = [];
    bus.subscribe((event) => events.push(event));
    const missing = await service.pause("B", "none").catch((error: unknown) => error);
    for (const attempt of [
      service.update("B", a.id, { title: "x" }),
      service.pause("B", a.id),
      service.resume("B", a.id),
      service.delete("B", a.id),
    ]) {
      const error = await attempt.catch((e: unknown) => e);
      expect(error).toMatchObject({ statusCode: 404, code: "routine_not_found", message: (missing as Error).message });
    }
    expect(service.list("A")).toEqual([a]);
    expect(events).toEqual([]);
  });

  it("the limit of ten counts one user's routines", async () => {
    const service = new RoutineService(new InMemoryRoutineStore(), new EventBus());
    for (let i = 0; i < MAX_ROUTINES; i++) await service.create("A", input(`${i}`));
    await expect(service.create("A", input("열한째"))).rejects.toMatchObject({ statusCode: 409, code: "routine_limit" });
    expect((await service.create("B", input())).userId).toBe("B");
  });

  it("changes keep the owner and name it in events", async () => {
    const bus = new EventBus();
    const service = new RoutineService(new InMemoryRoutineStore(), bus);
    const events: ServerEvent[] = [];
    bus.subscribe((event) => events.push(event));
    const a = await service.create("A", input());
    expect((await service.pause("A", a.id)).userId).toBe("A");
    await service.delete("A", a.id);
    expect(events.map((e) => [e.type, e.userId])).toEqual([
      ["routine.updated", "A"],
      ["routine.updated", "A"],
      ["routine.deleted", "A"],
    ]);
  });
});
