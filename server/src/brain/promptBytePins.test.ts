import { describe, expect, it } from "vitest";
import type { CallTask } from "../domain/types.js";
import { hash8, testPromptSet } from "./promptFiles.js";
import { JSON_PROMPT_IDS } from "./promptSafety.js";
import { buildAgentInstructions, callPromptTag } from "./prompts.js";

// SPEC-WEB-001 AC-011c: the web reading SPEC changes the agent-plan / agent-result contracts and A7, so the server-wide
// fixed8 / set8 move. The call instructions (business and person, Korean and English) and the intake / lookup
// system prompts must stay byte for byte what they were before the SPEC (values taken at 0fe0701, before M4).
const set = testPromptSet();
const NOW = new Date("2026-12-09T03:00:00.000Z");
const AT = "2026-12-09T03:00:00.000Z";

function task(targetKind: "business" | "person", language: "ko" | "en"): CallTask {
  return {
    id: "pin",
    version: 1,
    status: "dialing",
    targetName: targetKind === "person" ? "엄마" : "라 파스타",
    targetKind,
    phoneNumber: "+8221234567",
    goal: "금요일 저녁 7시 2명 예약 문의",
    conditions: ["창가 자리면 좋음"],
    language,
    requesterName: "김민수",
    transcript: [],
    approvals: [],
    provider: "simulated",
    createdAt: AT,
    updatedAt: AT,
  } as CallTask;
}

const CALLS: Record<string, { task: CallTask; hash: string; tag: string }> = {
  "business-ko": { task: task("business", "ko"), hash: "0a4c112f", tag: "call-agent@5#147ac48e" },
  "business-en": { task: task("business", "en"), hash: "154aa0f2", tag: "call-agent@5#147ac48e" },
  "person-ko": { task: task("person", "ko"), hash: "15e23817", tag: "call-agent@5#147ac48e,call-person@2#9e347bb6" },
  "person-en": { task: task("person", "en"), hash: "43fe9f26", tag: "call-agent@5#147ac48e,call-person@2#9e347bb6" },
};

const SYSTEMS: Record<string, string> = {
  intake: "c03fd440",
  "lookup-search": "e83d86e9",
  "lookup-organize": "a618e867",
};

describe("call, intake and lookup prompts are unchanged by SPEC-WEB-001 (AC-011c)", () => {
  for (const [name, pin] of Object.entries(CALLS)) {
    it(`call instructions ${name} are byte for byte the same`, () => {
      expect(hash8(buildAgentInstructions(set, pin.task, NOW))).toBe(pin.hash);
      expect(callPromptTag(set, pin.task)).toBe(pin.tag);
    });
  }

  for (const [id, hash] of Object.entries(SYSTEMS)) {
    it(`${id} system prompt is byte for byte the same`, () => {
      expect((JSON_PROMPT_IDS as readonly string[]).includes(id)).toBe(true);
      expect(hash8(set.system(id as never))).toBe(hash);
    });
  }
});
