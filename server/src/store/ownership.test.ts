import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { quietLog } from "../agent/__fixtures__/harness.js";
import { InMemoryRunStore, JsonFileRunStore } from "../agent/runStore.js";
import type { AgentRun } from "../agent/types.js";
import { OWNER_USER_ID } from "../auth/principal.js";
import type { CallTask } from "../domain/types.js";
import { JsonFileRoutineStore } from "../routines/routineStore.js";
import { OWNERLESS_ROUTINE_USER_ID } from "../routines/types.js";
import { InMemoryTaskStore, JsonFileTaskStore } from "./taskStore.js";

// SPEC-AUTH-001 REQ-008, REQ-014 (design.md §4.1): every stored record has an owner; the JSON stores read a record
// without one as the static user's and write the owner from then on.

const AT = "2026-12-01T00:00:00.000Z";
const task = (id: string, userId?: string, createdAt = AT) =>
  ({ id, ...(userId && { userId }), version: 1, status: "completed", createdAt, updatedAt: createdAt, transcript: [], approvals: [] }) as unknown as CallTask;
const run = (id: string, userId?: string, createdAt = AT) =>
  ({ id, ...(userId && { userId }), version: 1, status: "completed", createdAt, updatedAt: createdAt, steps: [], records: [] }) as unknown as AgentRun;
const routine = (id: string, userId?: string) => ({
  id,
  ...(userId && { userId }),
  kind: "reminder",
  title: "출석",
  schedule: { freq: "daily", time: "21:00", tz: "Asia/Seoul" },
  openUrl: null,
  enabled: true,
  createdAt: AT,
  updatedAt: AT,
  version: 1,
});

let dir: string | undefined;
afterEach(() => {
  if (dir) rmSync(dir, { recursive: true, force: true });
  dir = undefined;
});
function file(name: string, content: unknown): string {
  dir ??= mkdtempSync(join(tmpdir(), "ownership-"));
  const path = join(dir, name);
  writeFileSync(path, JSON.stringify(content));
  return path;
}

describe.each([
  ["tasks", () => new InMemoryTaskStore(), task],
  ["runs", () => new InMemoryRunStore(), run],
] as const)("%s by owner", (_name, makeStore, record) => {
  it("listByUser and getOwned see one user's records only, newest first; listAll sees every record", () => {
    const store = makeStore() as unknown as { save(r: unknown): void; listAll(): { id: string }[]; listByUser(u: string): { id: string }[]; getOwned(u: string, id: string): { id: string } | undefined };
    store.save(record("a1", "A", "2026-12-01T00:00:00.000Z"));
    store.save(record("b1", "B", "2026-12-01T00:00:01.000Z"));
    store.save(record("a2", "A", "2026-12-01T00:00:02.000Z"));
    expect(store.listAll().map((r) => r.id)).toEqual(["a2", "b1", "a1"]);
    expect(store.listByUser("A").map((r) => r.id)).toEqual(["a2", "a1"]);
    expect(store.listByUser("B").map((r) => r.id)).toEqual(["b1"]);
    expect(store.listByUser("C")).toEqual([]);
    expect(store.getOwned("A", "a1")?.id).toBe("a1");
    expect(store.getOwned("B", "a1")).toBeUndefined();
    expect(store.getOwned("A", "none")).toBeUndefined();
  });
});

describe("ownerless JSON files belong to the static user", () => {
  it("tasks: read as owner's, an existing owner is kept, and the next write stores it", async () => {
    const path = file("tasks.json", [task("old"), task("new", "A")]);
    const store = await JsonFileTaskStore.open(path, { logger: quietLog as never });
    expect(store.listByUser(OWNER_USER_ID).map((t) => t.id)).toEqual(["old"]);
    expect(store.listByUser("A").map((t) => t.id)).toEqual(["new"]);
    await store.flush();
    const written = JSON.parse(readFileSync(path, "utf8")) as CallTask[];
    expect(Object.fromEntries(written.map((t) => [t.id, t.userId]))).toEqual({ old: "owner", new: "A" });
  });

  it("runs: the same", async () => {
    const path = file("runs.json", [run("old"), run("new", "A")]);
    const store = await JsonFileRunStore.open(path, { logger: quietLog as never });
    expect(store.listByUser(OWNER_USER_ID).map((r) => r.id)).toEqual(["old"]);
    expect(store.getOwned("A", "new")?.userId).toBe("A");
    await store.flush();
    const written = JSON.parse(readFileSync(path, "utf8")) as AgentRun[];
    expect(Object.fromEntries(written.map((r) => [r.id, r.userId]))).toEqual({ old: "owner", new: "A" });
  });

  it("routines: the owner survives the zod shape, and a missing one is the static user", async () => {
    expect(OWNERLESS_ROUTINE_USER_ID).toBe(OWNER_USER_ID);
    const path = file("routines.json", [routine("old"), routine("new", "A")]);
    const store = await JsonFileRoutineStore.open(path, { logger: quietLog as never });
    expect(store.initial().map((r) => [r.id, r.userId])).toEqual([
      ["old", "owner"],
      ["new", "A"],
    ]);
    await store.save(store.initial());
    expect((JSON.parse(readFileSync(path, "utf8")) as { userId: string }[]).map((r) => r.userId)).toEqual(["owner", "A"]);
  });
});
