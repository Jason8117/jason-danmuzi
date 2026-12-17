import { existsSync, lstatSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, statSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { closeQuietly, openDatabase } from "./database.js";
import { main } from "./moveRecordsCli.js";

// SPEC-AUTH-001 REQ-014, OD-5 (AC-014 c): the command that moves the static server's records to one account. Every file
// here is made up, in a temporary folder.

const AT = "2026-12-01T00:00:00.000Z";
const quiet = { info: () => {}, warn: () => {}, error: () => {} };
const task = (id: string, status = "completed", extra = {}) => ({ id, version: 1, status, targetName: "가게", createdAt: AT, updatedAt: AT, transcript: [], approvals: [], ...extra });
const run = (id: string, status = "completed", extra = {}) => ({ id, version: 1, status, request: "부탁", createdAt: AT, updatedAt: AT, steps: [], records: [], ...extra });
const routine = (id: string, extra = {}) => ({ id, kind: "reminder", title: "출석", schedule: { freq: "daily", time: "21:00", tz: "Asia/Seoul" }, openUrl: null, enabled: true, createdAt: AT, updatedAt: AT, version: 1, ...extra });

let dir: string;
const file = (name: string) => join(dir, name);
const SOURCES = ["tasks.json", "runs.json", "routines.json"];
const write = (name: string, content: unknown) => writeFileSync(file(name), JSON.stringify(content));
const sources = () => SOURCES.filter((name) => existsSync(file(name))).map((name) => [name, readFileSync(file(name), "utf8"), statSync(file(name)).mtimeMs]);

async function command(...args: string[]) {
  const lines: string[] = [];
  const before = sources();
  const code = await main(args, { CALL_PROVIDER: "simulated", DATA_FILE: file("tasks.json") }, (line) => lines.push(line));
  expect(sources()).toEqual(before);
  return { code, text: lines.join("\n") };
}

const commandWith = (env: NodeJS.ProcessEnv, ...args: string[]) =>
  main(args, { CALL_PROVIDER: "simulated", DATA_FILE: file("tasks.json"), ...env }, () => undefined);

async function inDatabase<T>(work: (db: Awaited<ReturnType<typeof openDatabase>>) => T): Promise<T> {
  const db = await openDatabase(file("kolbi.db"), { logger: quiet });
  try {
    return work(db);
  } finally {
    closeQuietly(db);
  }
}
const stored = () =>
  inDatabase((db) => ["tasks", "runs", "routines"].map((table) => db.prepare(`SELECT id, user_id FROM ${table} ORDER BY id`).all().map((row) => `${row.id}:${row.user_id}`)));

beforeEach(async () => {
  dir = mkdtempSync(join(tmpdir(), "move-records-"));
  write("tasks.json", [task("t1"), task("t2", "failed", { userId: "owner" }), task("t3", "scheduled"), task("t4", "awaiting_approval"), task("t5", "completed", { userId: "somebody" })]);
  write("runs.json", [run("r1"), run("r2", "waiting_user")]);
  write("routines.json", [routine("x"), routine("y")]);
  await inDatabase((db) => {
    db.exec(`INSERT INTO accounts VALUES ('agreed', '${AT}'), ('undecided', '${AT}')`);
    db.exec(`INSERT INTO consents VALUES ('agreed', '1', '1', 1, '${AT}')`);
  });
});
afterEach(() => rmSync(dir, { recursive: true, force: true }));

describe("the default shows counts only", () => {
  it("says what would move and what would not, and opens no database", async () => {
    rmSync(file("kolbi.db"));
    const { code, text } = await command();
    expect(code).toBe(0);
    expect(text).toContain("tasks: 2 to move, 2 unfinished (not moved), 1 of another owner (not moved)");
    expect(text).toContain("runs: 1 to move, 1 unfinished (not moved)");
    expect(text).toContain("routines: 2 to move");
    expect(text).not.toMatch(/가게|출석|부탁/);
    expect(readdirSync(dir).sort()).toEqual([...SOURCES].sort());
  });

  it("naming an account without --apply still moves nothing", async () => {
    expect((await command("--user", "agreed")).code).toBe(0);
    expect(await stored()).toEqual([[], [], []]);
  });

  it("a missing file is named and counts as none; with no file at all the command fails", async () => {
    rmSync(file("runs.json"));
    const some = await command();
    expect(some.code).toBe(0);
    expect(some.text).toMatch(/RUNS_FILE.*not found/);
    expect(some.text).toContain("runs: 0 to move");
    expect(some.text).not.toMatch(/DATA_FILE.*not found/);
    for (const name of SOURCES) rmSync(file(name), { force: true });
    for (const args of [[], ["--apply", "--user", "agreed"]]) {
      expect(await command(...args)).toMatchObject({ code: 1, text: expect.stringMatching(/No records file/) });
    }
  });
});

describe("--apply", () => {
  it("moves the finished records to the account, once", async () => {
    const first = await command("--apply", "--user", "agreed");
    expect(first).toMatchObject({ code: 0 });
    expect(first.text).toContain("tasks: 2 moved, 0 skipped (moved before)");
    const expected = [["t1:agreed", "t2:agreed"], ["r1:agreed"], ["x:agreed", "y:agreed"]];
    expect(await stored()).toEqual(expected);
    const again = await command("--apply", "--user", "agreed");
    expect(again.text).toContain("tasks: 0 moved, 2 skipped (moved before)");
    expect(await stored()).toEqual(expected);
    const body = await inDatabase((db) => JSON.parse(String(db.prepare("SELECT json FROM tasks WHERE id = 't1'").get()!.json)) as object);
    expect(body).toEqual({ ...task("t1"), userId: "agreed" });
  });

  it("never takes a record that is already another account's", async () => {
    await command("--apply", "--user", "agreed");
    await inDatabase((db) => db.exec(`INSERT INTO consents VALUES ('undecided', '1', '1', 1, '${AT}')`));
    expect((await command("--apply", "--user", "undecided")).text).toContain("tasks: 0 moved, 2 skipped (moved before)");
    expect((await stored())[0]).toEqual(["t1:agreed", "t2:agreed"]);
  });

  it("asks for consent to the versions the server uses now, both of them", async () => {
    const args = ["--apply", "--user", "agreed"];
    expect(await commandWith({ TERMS_VERSION: "2" }, ...args)).toBe(1);
    expect(await commandWith({ PRIVACY_VERSION: "2" }, ...args)).toBe(1);
    expect(await stored()).toEqual([[], [], []]);
    await inDatabase((db) => db.exec(`INSERT INTO consents VALUES ('agreed', '2', '2', 1, '${AT}')`));
    expect(await commandWith({ TERMS_VERSION: "2", PRIVACY_VERSION: "2" }, ...args)).toBe(0);
  });

  it("a record deleted after the move does not come back, for this account or another", async () => {
    await command("--apply", "--user", "agreed");
    await inDatabase((db) => {
      db.exec("DELETE FROM tasks WHERE id = 't1'; DELETE FROM runs; DELETE FROM routines WHERE id = 'x'");
      db.exec(`INSERT INTO consents VALUES ('undecided', '1', '1', 1, '${AT}')`);
    });
    for (const user of ["agreed", "undecided"]) {
      const { code, text } = await command("--apply", "--user", user);
      expect(code).toBe(0);
      for (const line of ["tasks: 0 moved, 2 skipped", "runs: 0 moved, 1 skipped", "routines: 0 moved, 2 skipped"]) expect(text).toContain(line);
      expect(await stored()).toEqual([["t2:agreed"], [], ["y:agreed"]]);
    }
    const columns = await inDatabase((db) => db.prepare("SELECT name FROM pragma_table_info('moved_records')").all().map((row) => row.name));
    expect(columns).toEqual(["kind", "id"]);
  });

  it("a run is moved without its place candidates (SPEC-AGENT-001 AC-018g)", async () => {
    write("runs.json", [run("r1", "completed", { steps: [{ id: "s", confirm: { call: { source: "place", candidates: [{ label: "역삼점", number: "+82211110002" }] } } }] })]);
    expect((await command("--apply", "--user", "agreed")).code).toBe(0);
    const json = await inDatabase((db) => String(db.prepare("SELECT json FROM runs").get()!.json));
    expect(json).toContain('"source":"place"');
    expect(json).not.toMatch(/candidates|82211110002/);
  });

  it.each([
    ["an account that has not agreed", ["--user", "undecided"], /agree/],
    ["an unknown account", ["--user", "nobody"], /account/],
    ["no account", [], /--user/],
  ])("refuses %s", async (_name, args, message) => {
    const { code, text } = await command("--apply", ...args);
    expect(code).toBe(1);
    expect(text).toMatch(message);
    expect(await stored()).toEqual([[], [], []]);
  });

  it("a failure in the middle leaves nothing of the move", async () => {
    write("runs.json", [run("r1"), run("bad", "completed", { updatedAt: undefined })]);
    const { code, text } = await command("--apply", "--user", "agreed");
    expect(code).toBe(1);
    expect(text).toMatch(/nothing was moved/);
    expect(await stored()).toEqual([[], [], []]);
    write("runs.json", [run("r1")]);
    expect((await command("--apply", "--user", "agreed")).text).toContain("tasks: 2 moved, 0 skipped");
  });

  it("refuses while a server has the database, and never makes a new database", async () => {
    const db = await openDatabase(file("kolbi.db"), { logger: quiet });
    const busy = await command("--apply", "--user", "agreed");
    closeQuietly(db);
    expect(busy).toMatchObject({ code: 1, text: expect.stringMatching(/in use/) });
    rmSync(file("kolbi.db"));
    expect((await command("--apply", "--user", "agreed")).text).toMatch(/does not exist/);
    expect(existsSync(file("kolbi.db"))).toBe(false);
  });

  it("an unknown option or a broken file stops it", async () => {
    expect((await command("--aply")).code).toBe(1);
    writeFileSync(file("runs.json"), "[비밀 부탁");
    const broken = await command("--apply", "--user", "agreed");
    expect(broken).toMatchObject({ code: 1, text: expect.stringMatching(/not valid JSON/) });
    expect(broken.text).not.toContain("비밀");
    expect(await stored()).toEqual([[], [], []]);
  });
});

// plan §F.3: the runs' evidence moves with them, from RUNS_FILE's run-evidence to DATABASE_FILE's accounts-run-evidence.
describe("--apply copies the evidence of the runs it moved", () => {
  const DONE = "11111111-1111-4111-8111-111111111111";
  const OPEN = "22222222-2222-4222-8222-222222222222";
  const PNG = "33333333-3333-4333-8333-333333333333.png";
  const TXT = "44444444-4444-4444-8444-444444444444.txt";
  const from = (...parts: string[]) => join(dir, "run-evidence", ...parts);
  const to = (...parts: string[]) => join(dir, "accounts-run-evidence", ...parts);
  const evidence = () => {
    for (const id of [DONE, OPEN]) {
      mkdirSync(from(id), { recursive: true });
      writeFileSync(from(id, PNG), `그림 ${id}`, { mode: 0o644 });
      writeFileSync(from(id, TXT), `글 ${id}`, { mode: 0o644 });
    }
  };
  const sourceFiles = () => [DONE, OPEN].flatMap((id) => [PNG, TXT].map((name) => [readFileSync(from(id, name), "utf8"), statSync(from(id, name)).mtimeMs]));

  beforeEach(() => {
    write("runs.json", [run(DONE), run(OPEN, "waiting_user")]);
    evidence();
  });

  it("copies only the moved runs' files, readable by the owner only, and leaves the originals as they were", async () => {
    const before = sourceFiles();
    const { code, text } = await command("--apply", "--user", "agreed");
    expect(code).toBe(0);
    expect(text).toContain("evidence: 2 files copied");
    expect(readdirSync(to()).sort()).toEqual([DONE]);
    expect(readdirSync(to(DONE)).sort()).toEqual([PNG, TXT].sort());
    expect(readFileSync(to(DONE, PNG), "utf8")).toBe(`그림 ${DONE}`);
    for (const name of [PNG, TXT]) expect(statSync(to(DONE, name)).mode & 0o777).toBe(0o600);
    expect(sourceFiles()).toEqual(before);
  });

  it("run again, the result is the same; a run deleted after the move gets no files back", async () => {
    await command("--apply", "--user", "agreed");
    const again = await command("--apply", "--user", "agreed");
    expect(again).toMatchObject({ code: 0 });
    expect(readdirSync(to(DONE)).sort()).toEqual([PNG, TXT].sort());
    expect(readFileSync(to(DONE, TXT), "utf8")).toBe(`글 ${DONE}`);
    rmSync(to(), { recursive: true });
    await inDatabase((db) => db.exec("DELETE FROM runs"));
    expect((await command("--apply", "--user", "agreed")).text).toContain("evidence: 0 files copied");
    expect(existsSync(to(DONE))).toBe(false);
  });

  it("a link or a folder in the evidence is not followed", async () => {
    symlinkSync(file("tasks.json"), from(DONE, "55555555-5555-4555-8555-555555555555.txt"));
    mkdirSync(from(DONE, "nested"));
    await command("--apply", "--user", "agreed");
    expect(readdirSync(to(DONE)).sort()).toEqual([PNG, TXT].sort());
  });

  // PR②c review N-6.
  it("a link already at the target is replaced, not followed; the copy is 0600 from the start", async () => {
    const outside = file("outside.txt");
    writeFileSync(outside, "그대로", { mode: 0o644 });
    mkdirSync(to(DONE), { recursive: true });
    symlinkSync(outside, to(DONE, TXT));
    expect((await command("--apply", "--user", "agreed")).code).toBe(0);
    expect(readFileSync(outside, "utf8")).toBe("그대로");
    expect(statSync(outside).mode & 0o777).toBe(0o644);
    expect(lstatSync(to(DONE, TXT)).isFile()).toBe(true);
    expect(readFileSync(to(DONE, TXT), "utf8")).toBe(`글 ${DONE}`);
    expect(statSync(to(DONE, TXT)).mode & 0o777).toBe(0o600);
  });

  it("a run folder at the target that is a link is not written through", async () => {
    const elsewhere = file("elsewhere");
    mkdirSync(elsewhere);
    mkdirSync(to(), { recursive: true });
    symlinkSync(elsewhere, to(DONE));
    expect((await command("--apply", "--user", "agreed")).code).not.toBe(0);
    expect(readdirSync(elsewhere)).toEqual([]);
  });
});
