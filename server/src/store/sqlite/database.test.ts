import { spawnSync } from "node:child_process";
import { chmodSync, existsSync, mkdtempSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { type AppDatabase, applySchema, closeQuietly, openDatabase, SCHEMA_VERSION } from "./database.js";
import { checkNodeVersion } from "./nodeVersion.js";

// SPEC-AUTH-001 REQ-013, design.md §6 (AC-013 c, d, e; AC-002 f).

let dir: string;
let path: string;
const opened: AppDatabase[] = [];
const logger = { info: vi.fn(), warn: vi.fn(), error: vi.fn() };
const open = async (options = {}) => {
  const db = await openDatabase(path, { logger, ...options });
  opened.push(db);
  return db;
};
const mode = (file: string) => (statSync(file).mode & 0o777).toString(8);

beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), "sqlite-db-"));
  path = join(dir, "nested", "kolbi.db");
});
afterEach(() => {
  for (const db of opened.splice(0)) closeQuietly(db);
  rmSync(dir, { recursive: true, force: true });
});

describe("opening the database", () => {
  it("is 0600, WAL, with foreign keys and secure_delete on, at the current schema version (d)", async () => {
    const db = await open();
    expect(mode(path)).toBe("600");
    expect(mode(`${path}-wal`)).toBe("600");
    const pragma = (name: string) => Object.values(db.prepare(`PRAGMA ${name}`).get()!)[0];
    expect(pragma("journal_mode")).toBe("wal");
    expect(pragma("foreign_keys")).toBe(1);
    expect(pragma("secure_delete")).toBe(1);
    expect(pragma("user_version")).toBe(SCHEMA_VERSION);
  });

  it("an existing file that others could read is closed to them", async () => {
    (await open()).close();
    chmodSync(path, 0o644);
    await open();
    expect(mode(path)).toBe("600");
  });

  it("a file that is not a database stops the start and stays as it was (c)", async () => {
    path = join(dir, "broken.db");
    writeFileSync(path, "this is not a database, but somebody's text".repeat(20));
    const before = statSync(path).size;
    await expect(open()).rejects.toThrow(/DATABASE_FILE/);
    expect(statSync(path).size).toBe(before);
  });

  it("a folder where the file should be stops the start (c)", async () => {
    path = dir;
    await expect(open()).rejects.toThrow(/DATABASE_FILE/);
  });

  it("a database of a newer server, or of another program, is refused", async () => {
    const newer = await open();
    newer.exec(`PRAGMA user_version = ${SCHEMA_VERSION + 1}`);
    newer.close();
    await expect(open()).rejects.toThrow(/newer/);

  });

  it.each([
    ["no version", "PRAGMA user_version = 0"],
    ["the version number we use", `PRAGMA user_version = ${SCHEMA_VERSION}`],
    ["a higher version", "PRAGMA user_version = 99"],
    ["its own WAL", "PRAGMA journal_mode = WAL"],
    ["a WAL left by a crash", "PRAGMA journal_mode = WAL", true],
  ] as const)("another program's database with %s is refused, its bytes and mode untouched", async (_name, setup, crash = false) => {
    path = join(dir, "other.db");
    const script = `const { DatabaseSync } = await import("node:sqlite");
      const db = new DatabaseSync(process.argv[1]);
      db.exec(process.argv[2]); db.exec("CREATE TABLE notes (a); INSERT INTO notes VALUES ('x')");
      if (process.argv[3]) process.kill(process.pid, "SIGKILL"); db.close();`;
    spawnSync(process.execPath, ["--input-type=module", "-e", script, path, setup, crash ? "crash" : ""]);
    chmodSync(path, 0o644);
    const files = crash ? [path, `${path}-wal`] : [path];
    const look = () => files.map((file) => [mode(file), readFileSync(file).toString("hex")]);
    const before = look();
    expect(before.every(([, hex]) => hex !== "")).toBe(true);
    await expect(open()).rejects.toThrow(/DATABASE_FILE .*(another program|newer)/);
    expect(look()).toEqual(before);
  });

  it("a schema step that fails leaves no part of the schema", async () => {
    const db = await open();
    expect(() => applySchema(db, ["CREATE TABLE half (a)", "CREATE TABLE broken ("], 7)).toThrow();
    expect(db.prepare("SELECT 1 FROM sqlite_master WHERE name = 'half'").get()).toBeUndefined();
    expect(db.prepare("PRAGMA user_version").get()).toEqual({ user_version: SCHEMA_VERSION });
  });

  it("a database of version 1 gets the login tables and keeps its rows", async () => {
    const old = await open();
    // A file of version 1 has none of the tables of versions 2, 3 and 4.
    for (const table of ["token_pairs", "sessions", "identities", "challenges", "used_id_tokens", "withdrawals", "withdrawn_tokens", "provider_events", "provider_revocations", "phone_codes", "phones"]) {
      old.exec(`DROP TABLE ${table}`);
    }
    old.exec("PRAGMA user_version = 1; INSERT INTO accounts VALUES ('a', 'then'); INSERT INTO consents VALUES ('a', '1', '1', 1, 'then')");
    old.close();
    const db = await open();
    expect(db.prepare("PRAGMA user_version").get()).toEqual({ user_version: SCHEMA_VERSION });
    expect(db.prepare("SELECT id FROM accounts").all()).toEqual([{ id: "a" }]);
    db.exec("INSERT INTO sessions VALUES ('s', 'a', 1, 1, NULL); INSERT INTO token_pairs VALUES ('s', 1, 'x', 'y', 2, NULL)");
    // Everything of a login goes with its account.
    db.exec("DELETE FROM accounts");
    expect(db.prepare("SELECT 1 FROM token_pairs").get()).toBeUndefined();
  });

  it("mustExist never makes a new file", async () => {
    await expect(open({ mustExist: true })).rejects.toThrow(/DATABASE_FILE/);
    expect(existsSync(path)).toBe(false);
  });
});

describe("one server per database (e)", () => {
  it("a second open fails while the first is open, and works after it closed", async () => {
    const first = await open();
    await expect(open()).rejects.toThrow(/in use/);
    first.close();
    await open();
  });

  it("another process cannot read or write it either", async () => {
    const db = await open();
    const script = `const { DatabaseSync } = await import("node:sqlite");
      const db = new DatabaseSync(process.argv[1]);
      try { db.prepare("SELECT count(*) FROM tasks").get(); console.log("opened"); } catch (error) { console.log(error.message); }`;
    const run = () => spawnSync(process.execPath, ["--input-type=module", "-e", script, path], { encoding: "utf8" }).stdout.trim();
    expect(run()).toBe("database is locked");
    db.close();
    expect(run()).toBe("opened");
  });
});

describe("checkNodeVersion (AC-002 f)", () => {
  const check = (version: string, realCalls: boolean) => {
    const log = { info: vi.fn(), warn: vi.fn(), error: vi.fn() };
    checkNodeVersion(version, { realCalls, logger: log });
    return log.warn.mock.calls.length;
  };

  it("real calls need 24.15 or later", () => {
    for (const version of ["22.13.0", "23.7.0", "24.14.9"]) expect(() => check(version, true)).toThrow(/24\.15/);
    for (const version of ["24.15.0", "24.24.0", "26.0.0"]) expect(check(version, true)).toBe(0);
  });

  it("practice calls start from 22.13 with a warning below 24.15", () => {
    for (const version of ["20.19.0", "22.12.0", "23.3.0"]) expect(() => check(version, false)).toThrow(/Node/);
    for (const version of ["22.13.0", "23.7.0", "24.14.0"]) expect(check(version, false)).toBe(1);
    expect(check("24.15.0", false)).toBe(0);
  });
});

describe("a static server never loads node:sqlite", () => {
  // A child process: this one has loaded it already. The list is Node's own record of the built-in modules it loaded.
  const load = (modules: string[], then = "") => {
    const script = `${modules.map((m) => `await import(${JSON.stringify(new URL(`../../${m}`, import.meta.url).href)});`).join("\n")}
      ${then}
      console.log(JSON.stringify(process.moduleLoadList.filter((name) => /sqlite/i.test(name))));`;
    const root = fileURLToPath(new URL("../../../", import.meta.url));
    const result = spawnSync(process.execPath, ["--import", "tsx", "--input-type=module", "-e", script], { cwd: root, encoding: "utf8" });
    expect(result.stderr).toBe("");
    return JSON.parse(result.stdout.trim().split("\n").at(-1)!) as string[];
  };
  const db = new URL("./database.ts", import.meta.url).href;

  it("none of the modules index.ts uses, nor a static container, loads it", () => {
    const container = new URL("../../container.ts", import.meta.url).href;
    const config = new URL("../../config.ts", import.meta.url).href;
    const tasks = new URL("../taskStore.ts", import.meta.url).href;
    expect(
      load(
        ["config.js", "container.js", "http/app.js", "shutdown.js", "startup.js", "services/scheduler.js", "routines/routineStore.js", "store/taskStore.js", "agent/runStore.js"].map((m) => m.replace(/js$/, "ts")),
        `const { createContainer } = await import(${JSON.stringify(container)});
         const { loadConfig } = await import(${JSON.stringify(config)});
         const { InMemoryTaskStore } = await import(${JSON.stringify(tasks)});
         const log = { info() {}, warn() {}, error() {} };
         createContainer(loadConfig({ CALL_PROVIDER: "simulated" }), new InMemoryTaskStore(), log).runs.stop();`,
      ),
    ).toEqual([]);
  }, 30_000);

  it("opening a database does load it, so the check above sees a load", () => {
    const script = `process.removeAllListeners("warning"); const { openDatabase } = await import(${JSON.stringify(db)});
      process.on("warning", () => {});
      await openDatabase(${JSON.stringify(path)}, { logger: { info() {}, warn() {}, error() {} } });`;
    expect(load([], script).length).toBeGreaterThan(0);
  }, 30_000);
});
