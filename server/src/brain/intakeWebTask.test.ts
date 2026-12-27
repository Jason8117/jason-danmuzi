import { createHash } from "node:crypto";
import { describe, expect, it } from "vitest";
import { testPromptSet } from "./promptFiles.js";

// SPEC-WEB-001 M6 (REQ-016, AC-016a): intake version 7 tells web comparisons, page reads and sourced findings
// (task) from one-search questions (lookup), only inside the [agentRuns] block; without agentRuns the system
// prompt is the pre-SPEC one byte for byte.

const hash8 = (text: string) => createHash("sha256").update(text).digest("hex").slice(0, 8);

describe("intake version 7 web task lines (SPEC-WEB-001 REQ-016)", () => {
  const set = testPromptSet();

  // Screen check 1 (finding 9): version 8 added one line inside the block; version 9 narrows it (intake9).
  // SPEC-INTG-002 M2: version 10 adds the [mail] block, version 11 tunes it; the [agentRuns] lines below are unchanged.
  it("is version 13 (SPEC-MEM-001 M5 live tuning 1)", () => {
    expect(set.get("intake").tag).toMatch(/^intake@13#[0-9a-f]{8}$/);
  });

  // Screen check 1 (finding 9): after a comparison, "강남역 스타벅스 몇 시까지 해?" went to a task card.
  // Version 9 (intake9): the rule names only a task finished earlier, not every earlier sentence.
  it("does not let a finished earlier task make the next request a task, only with agentRuns", () => {
    const on = set.system("intake", { agentRuns: true });
    const off = set.system("intake");
    for (const text of ['A task finished earlier in "history" does not make the next request a task']) {
      expect(on).toContain(text);
      expect(off).not.toContain(text);
    }
    // The version 8 wording told the model to ignore earlier sentences altogether.
    expect(on).not.toContain("Decide from this sentence, not from earlier ones");
  });

  // intake9: a short answer to the assistant's last question carries that question on (at10/at11 shape).
  it("keeps a short reply to the assistant's last question on that question, only with agentRuns", () => {
    const on = set.system("intake", { agentRuns: true });
    const off = set.system("intake");
    for (const text of ["A short reply to the assistant's last question", "carries that question on", 'never "chitchat"']) {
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
