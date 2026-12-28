import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { sensitiveMemoryReason } from "./sensitiveMemory.js";

// SPEC-MEM-001 REQ-013, design.md §2.5, AC-013 (a, c, d): the server checker reads the same JSON the kolbi_core
// checker reads (repository-relative path; run pre-check 4: the only CI workflow checks out the whole repository).
const FIXTURE = fileURLToPath(new URL("../../../packages/kolbi_core/test/fixtures/sensitive_memory.json", import.meta.url));
const rows = JSON.parse(readFileSync(FIXTURE, "utf8")) as { text: string; expect: string | null }[];

describe("sensitiveMemoryReason on the shared fixture", () => {
  it("has the registered row counts (30+ refusals, 25+ normal rows, observe rows)", () => {
    expect(rows.filter((row) => row.expect !== null && row.expect !== "observe").length).toBeGreaterThanOrEqual(30);
    expect(rows.filter((row) => row.expect === null).length).toBeGreaterThanOrEqual(25);
    expect(rows.some((row) => row.expect === "observe")).toBe(true);
  });

  for (const row of rows.filter((r) => r.expect !== "observe")) {
    it(`${JSON.stringify(row.text)} -> ${row.expect}`, () => {
      expect(sensitiveMemoryReason(row.text)).toBe(row.expect);
    });
  }

  it("observe rows: the value is recorded, not pinned (AC-013 d)", () => {
    const observed = rows.filter((row) => row.expect === "observe").map((row) => [row.text, sensitiveMemoryReason(row.text)]);
    // The count of refused observe rows goes to progress.md; both checkers must report the same list (M3 Dart side).
    expect(observed.length).toBeGreaterThan(0);
  });
});
