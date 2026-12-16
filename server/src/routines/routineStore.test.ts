import * as nodeFs from "node:fs/promises";
import { mkdtemp, readFile, rm, stat, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { loadConfig } from "../config.js";
import { EventBus } from "../events/eventBus.js";
import type { Logger } from "../logger.js";
import { JsonFileRoutineStore, type RoutineStoreFs } from "./routineStore.js";
import { RoutineService } from "./routineService.js";
import type { Routine } from "./types.js";

const dirs: string[] = [];
afterEach(async () => {
  await Promise.all(dirs.splice(0).map((dir) => rm(dir, { recursive: true, force: true })));
});

async function tempDir(): Promise<string> {
  const dir = await mkdtemp(join(tmpdir(), "routines-"));
  dirs.push(dir);
  return dir;
}

function capturingLogger(): Logger & { lines: string[] } {
  const lines: string[] = [];
  const push = (level: string) => (obj: object, msg: string) => lines.push(JSON.stringify({ level, msg, ...obj }));
  return { lines, info: push("info"), warn: push("warn"), error: push("error") };
}

/** Real fs, with every call recorded in order. */
function recordingFs(calls: string[], failWrites = 0): RoutineStoreFs {
  let failures = failWrites;
  return {
    readFile: (path, encoding) => nodeFs.readFile(path, encoding),
    mkdir: (path, options) => nodeFs.mkdir(path, options),
    writeFile: async (path, data, encoding) => {
      calls.push(`writeFile ${path}`);
      if (failures > 0) {
        failures--;
        throw Object.assign(new Error("disk full"), { code: "ENOSPC" });
      }
      await nodeFs.writeFile(path, data, encoding);
    },
    rename: async (from, to) => {
      calls.push(`rename ${from} -> ${to}`);
      await nodeFs.rename(from, to);
    },
  };
}

const input = {
  title: "○○앱 출석",
  schedule: { freq: "daily" as const, time: "21:00", tz: "Asia/Seoul" as const },
  openUrl: "https://m.example.com/attend",
};

function validRoutine(id: string, title: string): Routine {
  return {
    id,
    kind: "reminder",
    title,
    schedule: { freq: "daily", time: "09:00", tz: "Asia/Seoul" },
    openUrl: null,
    enabled: true,
    createdAt: "2026-11-01T00:00:00.000Z",
    updatedAt: "2026-11-01T00:00:00.000Z",
    version: 1,
  };
}

describe("routine store (SPEC-ROUTINE-001 design.md D2)", () => {
  // AC-005 (1) (2) / REQ-005
  it("routines are written through atomically beside the task file", async () => {
    const dir = await tempDir();
    const config = loadConfig({ DATA_FILE: join(dir, "tasks.json") });
    expect(config.routinesFile).toBe(join(dir, "routines.json"));

    const calls: string[] = [];
    const store = await JsonFileRoutineStore.open(config.routinesFile, { fs: recordingFs(calls) });
    const service = new RoutineService(store, new EventBus());
    const created = await service.create("owner", input);

    // Written by the time the call returned: temp file, then rename.
    const onDisk = JSON.parse(await readFile(join(dir, "routines.json"), "utf8")) as Routine[];
    expect(onDisk).toEqual([created]);
    expect(calls).toEqual([
      `writeFile ${join(dir, "routines.json")}.tmp`,
      `rename ${join(dir, "routines.json")}.tmp -> ${join(dir, "routines.json")}`,
    ]);
    await expect(stat(join(dir, "tasks.json"))).rejects.toMatchObject({ code: "ENOENT" });

    const reopened = await JsonFileRoutineStore.open(config.routinesFile);
    expect(new RoutineService(reopened, new EventBus()).list("owner")).toEqual([created]);

    // (2) an explicit ROUTINES_FILE, in a folder that does not exist yet
    const other = join(dir, "other", "r.json");
    const explicit = loadConfig({ DATA_FILE: join(dir, "tasks.json"), ROUTINES_FILE: other });
    expect(explicit.routinesFile).toBe(other);
    const otherService = new RoutineService(await JsonFileRoutineStore.open(explicit.routinesFile), new EventBus());
    const second = await otherService.create("owner", input);
    expect(JSON.parse(await readFile(other, "utf8"))).toEqual([second]);
  });

  // AC-005 (4) (5)
  it("a broken file fails the start; malformed entries are skipped by count only", async () => {
    const dir = await tempDir();
    const broken = join(dir, "broken.json");
    await writeFile(broken, "{not json", "utf8");
    await expect(JsonFileRoutineStore.open(broken)).rejects.toThrow();

    const mixed = join(dir, "mixed.json");
    const bad = { ...validRoutine("33333333-3333-4333-8333-333333333333", "표식제목-9d9d"), schedule: { freq: "yearly" } };
    await writeFile(mixed, JSON.stringify([bad, validRoutine("11111111-1111-4111-8111-111111111111", "출석")]), "utf8");
    const log = capturingLogger();
    const store = await JsonFileRoutineStore.open(mixed, { logger: log });
    expect(store.initial().map((r) => r.title)).toEqual(["출석"]);
    expect(log.lines).toHaveLength(1);
    expect(JSON.parse(log.lines[0]!)).toMatchObject({ level: "warn", skipped: 1 });
    expect(log.lines.join("\n")).not.toContain("표식제목-9d9d");

    // A missing file is an empty list.
    expect((await JsonFileRoutineStore.open(join(dir, "none.json"))).initial()).toEqual([]);
  });

  // AC-005 (3)
  it("a failed write logs only the path and code", async () => {
    const dir = await tempDir();
    const log = capturingLogger();
    const file = join(dir, "routines.json");
    const store = await JsonFileRoutineStore.open(file, { fs: recordingFs([], 1), logger: log });
    await expect(store.save([validRoutine("11111111-1111-4111-8111-111111111111", "표식출석-7c7c")])).rejects.toThrow();
    expect(log.lines).toHaveLength(1);
    expect(JSON.parse(log.lines[0]!)).toEqual({ level: "error", msg: "Routines write failed", path: file, code: "ENOSPC" });
  });

  // AC-005 (6)
  it("the routines file must differ from the task file", async () => {
    const dir = await tempDir();
    const cases = [
      { DATA_FILE: join(dir, "tasks.json"), ROUTINES_FILE: join(dir, "tasks.json") },
      { DATA_FILE: join(dir, "tasks.json"), ROUTINES_FILE: join(dir, "x", "..", "tasks.json") },
      { DATA_FILE: join(dir, "routines.json") },
    ];
    for (const env of cases) {
      let message = "";
      expect(() => {
        try {
          loadConfig(env);
        } catch (error) {
          message = error instanceof Error ? error.message : String(error);
          throw error;
        }
      }).toThrow();
      expect(message).toContain("the routines file must differ from DATA_FILE");
      expect(message).not.toContain(dir);
    }
    expect(loadConfig({}).routinesFile).toBe(join("data", "routines.json"));
  });
});
