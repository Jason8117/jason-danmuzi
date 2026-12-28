import { describe, expect, it } from "vitest";
import { PROMPT_IDS, hash8, renderBody, testPromptSet } from "./promptFiles.js";

// SPEC-PROMPT-001 OD-4 (A): when you change a prompt file's body, raise its `version` and update its line here.
// A body change without a version bump fails this test, so every tag in the logs names one exact text.
// fixed8 pins the fixed contracts and safety blocks in promptSafety.ts the same way.
const PINS: Record<(typeof PROMPT_IDS)[number], string> = {
  "call-agent": "5#147ac48e",
  "call-person": "2#9e347bb6",
  "opening-business-ko": "1#4b026bc0",
  "opening-business-en": "1#2ebdb0a0",
  "opening-person-ko": "1#fbf054f2",
  "opening-person-en": "1#71eaea7e",
  plan: "2#e2dd9d95",
  // SPEC-AGENT-001 M6 (REQ-021): version 5 adds the task intent (was 4#5374cf3d).
  // SPEC-AGENT-001 M6 live 1 diagnosis: version 6 shows the task lines only with "agentRuns": true (was 5#7a8a0dc2).
  // SPEC-WEB-001 M6 (REQ-016): version 7 adds the web compare / page / sources → task lines inside [agentRuns] (was 6#906b9e94).
  // SPEC-WEB-001 screen check 1 (finding 9): version 8 decides from this sentence, not an earlier task in history (was 7#4fb88e9a).
  // SPEC-WEB-001 review 1 intake9: version 9 narrows that line to a finished task and keeps a short reply on the last question (was 8#f0bd4602).
  // SPEC-INTG-002 M2 (REQ-011): version 10 adds the mail_lookup lines inside [mail] (was 9#cfd1699e).
  // SPEC-INTG-002 live tuning 1: version 11 keeps a pay / open-link / call request that points at a "mail" item off task and call (was 10#0e204a98).
  // SPEC-MEM-001 M1: version 12 adds the [context] and [memory] blocks (was 11#615a94e6).
  // SPEC-MEM-001 M5 live tuning 1: version 13 writes a used memory into the errand itself (was 12#70445d88).
  // SPEC-MEM-001 M5 live tuning 2: version 14 keeps about_me and people facts out of every search field (was 13#3935f374).
  intake: "14#9daba761",
  summary: "2#069d5f04",
  entities: "1#17f41518",
  relevance: "1#da08fc25",
  "lookup-search": "1#696df4d7",
  "lookup-organize": "1#0e90d93c",
  vision: "1#21d80723",
  // SPEC-AGENT-001 REQ-016.
  // SPEC-AGENT-001 live 1 diagnosis: version 2 (whole errand at once, no dropped forbidden part, identity step, no repeated done step).
  // SPEC-WEB-001 design §6.1: version 7 adds web reading (was 6#26724ab0).
  // SPEC-WEB-001 live 1 fix: version 8 checks every part of the request and adds no unasked call or write in a replan (was 7#217fbb24).
  // SPEC-WEB-001 screen check 1 (finding 3): version 9 gives every site named by its domain its own step (was 8#5721f137).
  // SPEC-MEM-001 M1: version 10 adds the [context] block (was 9#70572845).
  // SPEC-MEM-001 M5 live tuning 1: version 11 keeps addresses and domains out of a query in the [context] block (was 10#53c48476).
  // SPEC-MEM-001 M5 live tuning 2: version 12 keeps the later steps after a site search (was 11#b7c2c294).
  "agent-plan": "12#1520fe3e",
  // SPEC-WEB-001 design §6.1: version 2 adds the comparison table and loginLikely (was 1#4698046c).
  // SPEC-WEB-001 live 1 fix: version 3 puts one final price per price cell, other amounts in their own columns (was 2#e51e3b39).
  // SPEC-WEB-001 screen check 2 (finding C): version 4 writes the Korean summary and follow-ups in 해요체 (was 3#da350553).
  // SPEC-MEM-001 M1: version 5 adds the [context] block (was 4#aa687b40).
  "agent-result": "5#1b4afb69",
  // SPEC-INTG-002 REQ-016; live tuning 1: version 2 gives no item for a payment demand and works out no unwritten time (was 1#a2228f34).
  "mail-read": "3#3a03d0e1",
};
// SPEC-AGENT-001 (G-7): the agent-plan / agent-result contracts and safety blocks joined the fixed text (was 21bcc0cc).
// SPEC-AGENT-001 live 1 diagnosis: the agent-plan contract no longer allows an empty first plan (was d43d9743).
// SPEC-AGENT-001 M6 (REQ-021): the intake contract lists "task" (was ba7513c4).
// SPEC-AGENT-001 M6 live 1 diagnosis: the "task" intent line moved to the agentRuns contract variant (was 1b35ab95).
// SPEC-WEB-001 (AC-011b): the new A7 and the agent-plan / agent-result contracts (was f0b201d6).
// SPEC-INTG-002 (AC-011e, AC-016): the intake mail contracts, the mail safety variant and the mail-read blocks (was 6b296715).
// SPEC-MEM-001 M1 (design.md §4): the intake context / memory lines and the agent A8 variants (was 6246ad1e).
const FIXED8 = "d5576fa0";

describe("prompt file pins (SPEC-PROMPT-001 REQ-005, OD-4 (A))", () => {
  const set = testPromptSet();

  for (const id of PROMPT_IDS) {
    it(`${id} is pinned to its version and body hash`, () => {
      expect(set.get(id).tag).toBe(`${id}@${PINS[id]}`);
    });
  }

  it("the fixed blocks are pinned", () => {
    expect(set.fixed8).toBe(FIXED8);
  });

  // SPEC-AGENT-001 M6 live 1 diagnosis: without "agentRuns": true the intake prompt is the pre-M6 one byte for byte
  // (intake@4 body 5374cf3d; the whole system prompt as sent at 0a355a3 hashed c03fd440), so real-call servers, old
  // apps and every intent row without agentRuns see exactly what the version 4 baseline saw.
  it("intake without agentRuns is the version 4 prompt byte for byte", () => {
    expect(hash8(renderBody(set.get("intake").body))).toBe("5374cf3d");
    expect(hash8(set.system("intake"))).toBe("c03fd440");
    expect(set.system("intake", { agentRuns: false })).toBe(set.system("intake"));
  });
});
