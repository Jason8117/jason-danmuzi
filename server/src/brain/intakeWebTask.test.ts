import { createHash } from "node:crypto";
import { describe, expect, it } from "vitest";
import { testPromptSet } from "./promptFiles.js";

// SPEC-WEB-001 M6 (REQ-016, AC-016a): intake version 7 tells web comparisons, page reads and sourced findings
// (task) from one-search questions (lookup), only inside the [agentRuns] block; without agentRuns the system
// prompt is the pre-SPEC one byte for byte.

const hash8 = (text: string) => createHash("sha256").update(text).digest("hex").slice(0, 8);

describe("intake version 7 web task lines (SPEC-WEB-001 REQ-016)", () => {
  const set = testPromptSet();

  // Screen check 1 (finding 9): version 8 keeps these lines and adds one more inside the block.
  it("is version 8", () => {
    expect(set.get("intake").tag).toMatch(/^intake@8#[0-9a-f]{8}$/);
  });

  // Screen check 1 (finding 9): after a comparison, "강남역 스타벅스 몇 시까지 해?" went to a task card.
  it("decides from this sentence, not from a task earlier in history, only with agentRuns", () => {
    const on = set.system("intake", { agentRuns: true });
    const off = set.system("intake");
    for (const text of ["Decide from this sentence, not from earlier ones", 'does not make the next sentence a task']) {
      expect(on).toContain(text);
      expect(off).not.toContain(text);
    }
  });

  it("shows the compare / page / sources → task and one search → lookup lines only with agentRuns", () => {
    const on = set.system("intake", { agentRuns: true });
    const off = set.system("intake");
    for (const text of ["compares several sites or stores", "reads a given page", "must keep its sources", 'stays "lookup", not task']) {
      expect(on).toContain(text);
      expect(off).not.toContain(text);
    }
  });

  it("AC-016a: without agentRuns the system prompt is unchanged (c03fd440)", () => {
    expect(hash8(set.system("intake"))).toBe("c03fd440");
    expect(set.system("intake", { agentRuns: false })).toBe(set.system("intake"));
  });
});
