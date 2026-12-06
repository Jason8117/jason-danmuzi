import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { maskSensitiveDigits } from "../domain/approvalComment.js";
import { maskPhoneNumbers } from "../domain/intake.js";
import { OUTPUT_CHARS, PURPOSE_CHARS, RECORD_CHARS, maskRecordText } from "./mask.js";

// SPEC-AGENT-001 M1: record masking reuses the server functions (AC-012b, AC-012c server side, REQ-012).

describe("maskRecordText (AC-012b)", () => {
  it("equals maskSensitiveDigits(maskPhoneNumbers(text)) for short text", () => {
    const text = "카드 1234-5678-9012-3456, 연락처 010-1234-5678, 7시 2명";
    expect(maskRecordText(text)).toBe(maskSensitiveDigits(maskPhoneNumbers(text)));
    expect(maskRecordText(text)).toBe("카드 [민감정보 삭제], 연락처 [전화번호], 7시 2명");
  });

  it("caps at 300 characters for records and 500 for outputs, marking the cut", () => {
    expect(RECORD_CHARS).toBe(300);
    expect(OUTPUT_CHARS).toBe(500);
    expect(PURPOSE_CHARS).toBe(120);
    const long = "가".repeat(1000);
    expect(Array.from(maskRecordText(long)).length).toBe(300);
    expect(maskRecordText(long).endsWith("…")).toBe(true);
    expect(Array.from(maskRecordText(long, OUTPUT_CHARS)).length).toBe(500);
    expect(maskRecordText("짧은 글", OUTPUT_CHARS)).toBe("짧은 글");
  });

  it("masks before cutting, so a number at the edge cannot leak half-masked", () => {
    const text = `${"가".repeat(290)} 010-1234-5678 끝`;
    expect(maskRecordText(text)).not.toMatch(/\d{3}/);
  });
});

interface MaskRow {
  text: string;
  server: string;
  sameSpanAsApp: boolean;
  note: string;
}

/**
 * AC-012c shared table (20 rows). PR② runs the same file against the app's maskForStorage: rows with
 * sameSpanAsApp mask the same digit spans (placeholders differ), the other six pin the known differences.
 */
const TABLE = JSON.parse(readFileSync(new URL("./__fixtures__/mask-table.json", import.meta.url), "utf8")) as MaskRow[];

describe("shared masking table, server side (AC-012c)", () => {
  it("has 14 same-span rows and 6 difference rows", () => {
    expect(TABLE).toHaveLength(20);
    expect(TABLE.filter((row) => row.sameSpanAsApp)).toHaveLength(14);
  });

  it.each(TABLE.map((row) => [row.note, row] as const))("%s", (_note, row) => {
    expect(maskSensitiveDigits(row.text)).toBe(row.server);
  });
});
