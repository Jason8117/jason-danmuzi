import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { type AppDatabase, closeQuietly, openDatabase } from "./database.js";

// SPEC-MEM-001 AC-017c (OD-1 (A)): saved facts live on the phone only; the server database has no memory table.
let db: AppDatabase | undefined;
let dir: string | undefined;
afterEach(() => {
  closeQuietly(db);
  if (dir) rmSync(dir, { recursive: true, force: true });
});

describe("server storage structure", () => {
  it("has no table or column for saved facts", async () => {
    dir = mkdtempSync(join(tmpdir(), "no-memory-"));
    db = await openDatabase(join(dir, "kolbi.db"), { logger: { info: () => {}, warn: () => {}, error: () => {} } });
    const tables = (db.prepare("SELECT name, sql FROM sqlite_master WHERE type = 'table'").all() as { name: string; sql: string }[]);
    expect(tables.length).toBeGreaterThan(0);
    for (const table of tables) expect(`${table.name} ${table.sql}`.toLowerCase()).not.toMatch(/memor/);
  });
});
