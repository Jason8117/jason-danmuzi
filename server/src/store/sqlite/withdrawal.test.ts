import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { hashOf } from "../../auth/secrets.js";
import { Clock, DAY, openAccounts } from "./__fixtures__/accountsHarness.js";
import { openDatabase, SCHEMA_VERSION } from "./database.js";

// SPEC-AUTH-001 REQ-017, design.md §3.2 and §6 (AC-017 i): the tables of a withdrawal and the first line of the refresh table.

const quiet = { info: () => undefined, warn: () => undefined, error: () => undefined };
let dir: string;
let clock: Clock;
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), "withdrawal-"));
  clock = new Clock();
});
afterEach(() => rmSync(dir, { recursive: true, force: true }));

describe("schema version 3", () => {
  it("is version 3 by number, so a new version must come with its own test", () => {
    expect(SCHEMA_VERSION).toBe(3);
  });

  it("a database of version 2 gets the withdrawal tables and keeps its logins", async () => {
    const path = join(dir, "kolbi.db");
    const s = await openAccounts(path, clock);
    await s.login();
    for (const table of ["withdrawals", "withdrawn_tokens", "provider_events", "provider_revocations"]) s.db.exec(`DROP TABLE IF EXISTS ${table}`);
    s.db.exec("PRAGMA user_version = 2");
    s.close();
    const db = await openDatabase(path, { logger: quiet });
    expect(db.prepare("PRAGMA user_version").get()).toEqual({ user_version: 3 });
    expect(db.prepare("SELECT count(*) AS n FROM sessions").get()).toEqual({ n: 1 });
    expect(db.prepare("SELECT count(*) AS n FROM identities").get()).toEqual({ n: 1 });
    const columns = (table: string) => db.prepare(`PRAGMA table_info(${table})`).all().map((row) => row.name);
    // Nothing in them names a user (design.md §7).
    expect(columns("withdrawn_tokens")).toEqual(["hash", "expires_at"]);
    expect(columns("provider_events")).toEqual(["provider", "jti", "received_at"]);
    expect(columns("provider_revocations")).toEqual(["subject", "started_at", "ended_at"]);
    expect(columns("withdrawals")).toContain("user_id");
    db.close();
  });
});

describe("the first line of the refresh table (AC-017 i)", () => {
  it("a token whose hash is in withdrawn_tokens is account_withdrawn, before any other line, also with no login behind it", async () => {
    const s = await openAccounts(join(dir, "kolbi.db"), clock);
    const first = await s.login();
    s.db.prepare("INSERT INTO withdrawn_tokens (hash, expires_at) VALUES (?, ?)").run(hashOf(first.refreshToken), clock.ms + 90 * DAY);
    await expect(s.sessions.refresh(first.refreshToken)).rejects.toMatchObject({ statusCode: 401, code: "account_withdrawn" });
    s.db.exec("DELETE FROM sessions");
    await expect(s.sessions.refresh(first.refreshToken)).rejects.toMatchObject({ statusCode: 401, code: "account_withdrawn" });
    s.db.prepare("INSERT INTO withdrawn_tokens (hash, expires_at) VALUES (?, ?)").run(hashOf("unknown"), clock.ms + 90 * DAY);
    await expect(s.sessions.refresh("unknown")).rejects.toMatchObject({ code: "account_withdrawn" });
    s.close();
  });
});
