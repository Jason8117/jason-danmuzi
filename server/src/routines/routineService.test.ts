import * as nodeFs from "node:fs/promises";
import { mkdtemp, readFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { ZodError } from "zod";
import { EventBus, type ServerEvent } from "../events/eventBus.js";
import { RoutineInputBody, RoutinePatchBody } from "../http/schemas.js";
import { InMemoryRoutineStore, JsonFileRoutineStore, type RoutineStoreFs } from "./routineStore.js";
import { RoutineService } from "./routineService.js";
import { MAX_ROUTINES, type Routine, RoutineError } from "./types.js";

const dirs: string[] = [];
afterEach(async () => {
  await Promise.all(dirs.splice(0).map((dir) => rm(dir, { recursive: true, force: true })));
});

function recordEvents(bus: EventBus): ServerEvent[] {
  const events: ServerEvent[] = [];
  bus.subscribe((event) => events.push(event));
  return events;
}

/** A clock that moves one second per call, so every change gets a distinct updatedAt. */
function steppingClock(start = Date.UTC(2026, 10, 29, 11)) {
  let t = start;
  return () => new Date((t += 1000));
}

const daily = (title = "○○앱 출석") => RoutineInputBody.parse({ title, schedule: { freq: "daily", time: "21:00" } });

describe("routine service (SPEC-ROUTINE-001 design.md D1, D2)", () => {
  // AC-001 / REQ-001
  it("routine input is validated and normalized", async () => {
    const service = new RoutineService(new InMemoryRoutineStore(), new EventBus());
    const created = await service.create(
      "owner", RoutineInputBody.parse({ title: "  ○○앱 출석 ", schedule: { freq: "daily", time: "21:00" } }),
    );
    expect(created).toMatchObject({
      title: "○○앱 출석",
      kind: "reminder",
      enabled: true,
      version: 1,
      openUrl: null,
      schedule: { freq: "daily", time: "21:00", tz: "Asia/Seoul" },
    });
    expect(created.id).toMatch(/^[0-9a-f-]{36}$/);
    expect(created.createdAt).toBe(created.updatedAt);

    const weekly = RoutineInputBody.parse({ title: "운동", schedule: { freq: "weekly", time: "07:30", weekdays: [5, 1, 3, 3] } });
    expect(weekly.schedule.weekdays).toEqual([1, 3, 5]);

    const bad: unknown[] = [
      { title: "x", schedule: { freq: "weekly", time: "07:30", weekdays: [] } },
      { title: "x", schedule: { freq: "monthly", time: "09:00" } },
      { title: "x", schedule: { freq: "monthly", time: "09:00", dayOfMonth: 32 } },
      { title: "x", schedule: { freq: "daily", time: "24:00" } },
      { title: "x", schedule: { freq: "daily", time: "9:00" } },
      { title: "x", schedule: { freq: "daily", time: "09:00", tz: "UTC" } },
      { title: "가".repeat(41), schedule: { freq: "daily", time: "09:00" } },
      { title: "   ", schedule: { freq: "daily", time: "09:00" } },
    ];
    for (const body of bad) {
      expect(() => RoutineInputBody.parse(body), JSON.stringify(body)).toThrow(ZodError);
    }
    expect(RoutineInputBody.parse({ title: "가".repeat(40), schedule: { freq: "daily", time: "09:00" } }).title).toHaveLength(40);

    const extra = RoutineInputBody.parse({
      title: "x",
      schedule: { freq: "daily", time: "09:00", weekdays: [1], dayOfMonth: 3 },
      extra: 1,
    });
    expect(extra.schedule).toEqual({ freq: "daily", time: "09:00", tz: "Asia/Seoul" });
    expect(extra).not.toHaveProperty("extra");
    expect(RoutineInputBody.parse({ title: "x", schedule: { freq: "daily", time: "09:00" }, openUrl: "   " }).openUrl).toBeNull();

    // A patch needs at least one field; openUrl null or blank clears the address.
    expect(() => RoutinePatchBody.parse({})).toThrow(ZodError);
    expect(RoutinePatchBody.parse({ openUrl: null })).toEqual({ openUrl: null });
    expect(RoutinePatchBody.parse({ openUrl: "" })).toEqual({ openUrl: null });
    expect(() => RoutinePatchBody.parse({ openUrl: "tel:112" })).toThrow(ZodError);
  });

  // AC-003 / REQ-003
  it("version moves only on real changes", async () => {
    const bus = new EventBus();
    const service = new RoutineService(new InMemoryRoutineStore(), bus, { now: steppingClock() });
    const created = await service.create("owner", daily());
    const events = recordEvents(bus);

    const paused = await service.pause("owner", created.id);
    const pausedAgain = await service.pause("owner", created.id);
    const resumed = await service.resume("owner", created.id);
    const resumedAgain = await service.resume("owner", created.id);
    const edited = await service.update(
      "owner", created.id,
      RoutinePatchBody.parse({ schedule: { freq: "weekly", time: "18:00", weekdays: [5], dayOfMonth: 9 } }),
    );

    expect([paused, pausedAgain, resumed, resumedAgain, edited].map((r) => r.version)).toEqual([2, 2, 3, 3, 4]);
    expect([paused.enabled, resumed.enabled]).toEqual([false, true]);
    expect(pausedAgain.updatedAt).toBe(paused.updatedAt);
    expect(resumedAgain.updatedAt).toBe(resumed.updatedAt);
    expect(resumed.updatedAt).not.toBe(paused.updatedAt);
    expect(events).toHaveLength(3);
    expect(events.every((e) => e.type === "routine.updated")).toBe(true);
    expect(edited.schedule).toEqual({ freq: "weekly", time: "18:00", weekdays: [5], tz: "Asia/Seoul" });

    await expect(service.pause("owner", "11111111-1111-4111-8111-111111111111")).rejects.toMatchObject({
      statusCode: 404,
      code: "routine_not_found",
    });
    await service.delete("owner", created.id);
    expect(events.at(-1)).toEqual({ type: "routine.deleted", userId: "owner", routineId: created.id });
    expect(service.list("owner")).toEqual([]);
    await expect(service.delete("owner", created.id)).rejects.toBeInstanceOf(RoutineError);
  });

  // AC-005 (7) / REQ-005
  it("mutations run one at a time", async () => {
    const dir = await mkdtemp(join(tmpdir(), "routines-"));
    dirs.push(dir);
    const file = join(dir, "routines.json");
    const fs = { ...nodeFs } as RoutineStoreFs;
    const bus = new EventBus();
    const store = await JsonFileRoutineStore.open(file, { fs, logger: { info() {}, warn() {}, error() {} } });
    const service = new RoutineService(store, bus, { now: steppingClock() });
    const created = await service.create("owner", daily());
    const events = recordEvents(bus);

    // Only the first write fails.
    let failNext = true;
    fs.writeFile = async (path, data, encoding) => {
      if (failNext) {
        failNext = false;
        throw Object.assign(new Error("disk full"), { code: "ENOSPC" });
      }
      await nodeFs.writeFile(path, data, encoding);
    };
    const [first, second] = await Promise.allSettled([
      service.update("owner", created.id, RoutinePatchBody.parse({ title: "첫째-실패" })),
      service.update("owner", created.id, RoutinePatchBody.parse({ title: "둘째-성공" })),
    ]);
    expect(first.status).toBe("rejected");
    expect((first as PromiseRejectedResult).reason).toMatchObject({ statusCode: 500, code: "routine_save_failed" });
    expect(second.status).toBe("fulfilled");
    expect((second as PromiseFulfilledResult<Routine>).value).toMatchObject({ title: "둘째-성공", version: 2 });

    const onDisk = await readFile(file, "utf8");
    for (const surface of [JSON.stringify(service.list("owner")), onDisk, JSON.stringify(events)]) {
      expect(surface).toContain("둘째-성공");
      expect(surface).not.toContain("첫째-실패");
    }
    expect(events).toHaveLength(1);
  });

  // AC-007 (1) / REQ-007
  it("at most ten routines", async () => {
    const service = new RoutineService(new InMemoryRoutineStore(), new EventBus());
    const ids: string[] = [];
    for (let i = 0; i < MAX_ROUTINES; i++) ids.push((await service.create("owner", daily(`반복 ${i}`))).id);
    for (const id of ids.slice(0, 3)) await service.pause("owner", id);

    await expect(service.create("owner", daily("열한째"))).rejects.toMatchObject({ statusCode: 409, code: "routine_limit" });
    expect(service.list("owner")).toHaveLength(10);
    // Paused ones count, so resuming never passes the limit.
    await service.resume("owner", ids[0]!);
    await service.delete("owner", ids[1]!);
    expect((await service.create("owner", daily("다시"))).title).toBe("다시");
    expect(service.list("owner").map((r) => r.title).at(-1)).toBe("다시");
  });

  // AC-007 (2) / REQ-007
  it("concurrent creates cannot pass the limit", async () => {
    const bus = new EventBus();
    const store = new InMemoryRoutineStore();
    const service = new RoutineService(store, bus);
    for (let i = 0; i < MAX_ROUTINES - 1; i++) await service.create("owner", daily(`반복 ${i}`));
    const events = recordEvents(bus);

    const results = await Promise.allSettled([service.create("owner", daily("a")), service.create("owner", daily("b"))]);
    expect(results.filter((r) => r.status === "fulfilled")).toHaveLength(1);
    const rejected = results.find((r) => r.status === "rejected") as PromiseRejectedResult;
    expect(rejected.reason).toMatchObject({ statusCode: 409, code: "routine_limit" });
    expect(service.list("owner")).toHaveLength(10);
    expect(store.initial()).toHaveLength(10);
    expect(events.filter((e) => e.type === "routine.updated")).toHaveLength(1);
  });
});
