import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { FAKE_SENDER } from "../../auth/phone/phoneVerification.js";
import { Clock, openAccounts } from "./__fixtures__/accountsHarness.js";
import { openDatabase, SCHEMA_VERSION } from "./database.js";
import { SqlitePhoneStore } from "./phoneStore.js";

// SPEC-AUTH-001 design.md §6, §8: the phone tables (schema version 4).

const quiet = { info: () => undefined, warn: () => undefined, error: () => undefined };
let dir: string;
let clock: Clock;
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), "phones-"));
  clock = new Clock();
});
afterEach(() => rmSync(dir, { recursive: true, force: true }));

describe("schema version 4", () => {
  it("is version 4 by number, so a new version must come with its own test", () => {
    expect(SCHEMA_VERSION).toBe(4);
  });

  it("a database of version 3 gets the phone tables and keeps its logins", async () => {
    const path = join(dir, "kolbi.db");
    const s = await openAccounts(path, clock);
    await s.login();
    s.db.exec("DROP TABLE phone_codes; DROP TABLE phones; PRAGMA user_version = 3");
    s.close();
    const db = await openDatabase(path, { logger: quiet });
    expect(db.prepare("PRAGMA user_version").get()).toEqual({ user_version: 4 });
    expect(db.prepare("SELECT count(*) AS n FROM identities").get()).toEqual({ n: 1 });
    const columns = (table: string) => db.prepare(`PRAGMA table_info(${table})`).all().map((row) => row.name);
    expect(columns("phones")).toEqual(["user_id", "phone", "verified_at", "verified_by"]);
    expect(columns("phone_codes")).toEqual(["user_id", "phone", "code_hash", "expires_at", "tries"]);
    db.close();
  });
});

describe("the phone store", () => {
  it("one owner per number; a number and a code go with their account", async () => {
    const s = await openAccounts(join(dir, "kolbi.db"), clock);
    const a = (await s.login({ sub: "a" })).account.id;
    const b = (await s.login({ sub: "b" })).account.id;
    const phones = new SqlitePhoneStore(s.db);
    phones.putCode(a, { phone: "+821012345678", codeHash: "h", expiresAt: clock.ms + 1, tries: 0 });
    phones.confirm(a, "+821012345678", clock.ms, "solapi");
    expect([phones.verifiedNumber(a, true), phones.code(a)]).toEqual(["+821012345678", undefined]);
    phones.confirm(b, "+821012345678", clock.ms, "solapi");
    expect([phones.verifiedNumber(a, true), phones.verifiedNumber(b, true)]).toEqual([undefined, "+821012345678"]);
    phones.putCode(b, { phone: "+821099990000", codeHash: "h", expiresAt: clock.ms + 1, tries: 0 });
    expect(phones.addTry(b)).toBe(1);
    expect(phones.addTry("nobody")).toBe(Number.POSITIVE_INFINITY);
    s.db.prepare("DELETE FROM accounts WHERE id = ?").run(b);
    expect([s.count("phones"), s.count("phone_codes")]).toEqual([0, 0]);
    s.close();
  });
});

describe("PR④ review S1, Nit2", () => {
  it("a practice-code number counts only where practice codes are sent; a code goes only by its own hash", async () => {
    const s = await openAccounts(join(dir, "kolbi.db"), clock);
    const a = (await s.login({ sub: "a" })).account.id;
    const phones = new SqlitePhoneStore(s.db);
    phones.confirm(a, "+821012345678", clock.ms, FAKE_SENDER);
    expect([phones.verifiedNumber(a, false), phones.verifiedNumber(a, true)]).toEqual(["+821012345678", undefined]);
    phones.confirm(a, "+821012345678", clock.ms, "solapi");
    expect(phones.verifiedNumber(a, true)).toBe("+821012345678");

    phones.putCode(a, { phone: "+821099990000", codeHash: "later", expiresAt: clock.ms + 1, tries: 0 });
    phones.deleteCode(a, "earlier");
    expect(phones.code(a)?.codeHash).toBe("later");
    phones.deleteCode(a, "later");
    expect(phones.code(a)).toBeUndefined();
    s.close();
  });
});

describe("PR④ re-review Nit-B", () => {
  it("a version-4 database from the early build (phones without verified_by) is refused by name", async () => {
    const path = join(dir, "kolbi.db");
    const s = await openAccounts(path, clock);
    s.db.exec("DROP TABLE phones; CREATE TABLE phones (user_id TEXT PRIMARY KEY, phone TEXT NOT NULL UNIQUE, verified_at INTEGER NOT NULL) STRICT;");
    s.close();
    await expect(openDatabase(path, { logger: quiet })).rejects.toThrow(/verified_by/);
  });
});
