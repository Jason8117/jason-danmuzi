import { describe, expect, it } from "vitest";
import type { CallTask } from "../domain/types.js";
import { hash8, testPromptSet } from "./promptFiles.js";
import { JSON_PROMPT_IDS } from "./promptSafety.js";
import { buildAgentInstructions, callPromptTag } from "./prompts.js";
import { intakeUserMessage } from "./aiBrain.js";
import { planUserMessage, resultUserMessage } from "../agent/modelPlanner.js";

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

// SPEC-MEM-001 design.md §4.5 (D5, N9): the baseline before the context / memory variants. Taken from main 6c0f1b1
// (M1 first commit, before any behavior change). Requests without the new flags must keep these values (AC-019b).
const BASELINE_SYSTEMS: Record<string, { id: "intake" | "agent-plan" | "agent-result"; flags?: { agentRuns?: boolean; mail?: boolean }; hash: string }> = {
  "intake (no flags)": { id: "intake", hash: "c03fd440" },
  "intake +agentRuns": { id: "intake", flags: { agentRuns: true }, hash: "f42a55b8" },
  "intake +mail": { id: "intake", flags: { mail: true }, hash: "ec7705c7" },
  "intake +agentRuns +mail": { id: "intake", flags: { agentRuns: true, mail: true }, hash: "e333000c" },
  "agent-plan": { id: "agent-plan", hash: "cc917efb" },
  "agent-result": { id: "agent-result", hash: "e11e6918" },
};

const PIN_REQUEST = "젠틀몬스터 선글라스 가격 비교해 줘 [전화번호1]";

const BASELINE_USER_MESSAGES: Record<string, { message: () => string; hash: string }> = {
  "intake without context": {
    message: () => intakeUserMessage("최저가 세일로 찾아줘", "ko", AT, {}),
    hash: "dbfd532e",
  },
  "intake with context": {
    message: () =>
      intakeUserMessage("거기 내일 7시 2명 예약 전화해 줘", "ko", AT, {
        history: [
          { role: "user", text: "강남역 파스타집 찾아 줘" },
          { role: "assistant", text: "라 파스타를 찾았어요." },
          { role: "mail", text: "예약 확인 메일 …" },
          { role: "attachment", text: "메뉴판 사진" },
        ],
        pending: { card: "placeChoice", placeNames: ["라 파스타", "파스타 하우스"], lookupCandidates: [] },
        tasks: [{ id: "t1", name: "라 파스타", kind: "business", status: "completed" }],
        attachmentNotes: "메뉴: 봉골레 15000원",
        agentRuns: true,
        mailConnected: true,
      }),
    hash: "d4b7edc1",
  },
  "agent-plan first plan": {
    message: () =>
      planUserMessage({
        kind: "plan",
        request: PIN_REQUEST,
        language: "ko",
        tools: ["web.search", "web.read", "phone.call"],
        sites: [{ domain: "a-shop.example.com", actions: ["web.submit"] }],
      }),
    hash: "a35129e5",
  },
  "agent-plan replan": {
    message: () =>
      planUserMessage({
        kind: "replan",
        request: PIN_REQUEST,
        language: "ko",
        tools: ["web.search", "web.read"],
        sites: [],
        approvedPlan: [
          {
            index: 0,
            action: "web.search",
            args: { query: "젠틀몬스터 선글라스 가격" },
            purpose: "가격 찾기",
            risk: "R0",
            category: "general",
            dependsOn: [],
            status: "done",
            replanAfter: true,
          },
        ],
        processed: 1,
        toolOutputs: [{ stepIndex: 0, tool: "web.search", text: "A몰 129,000원 / B몰 135,000원" }],
        serverNote: "query_has_url",
      }),
    hash: "e81d9c84",
  },
  "agent-result": {
    message: () =>
      resultUserMessage({
        request: PIN_REQUEST,
        language: "ko",
        steps: [
          { index: 0, action: "web.search", purpose: "가격 찾기", status: "done", output: "A몰 129,000원" },
          { index: 1, action: "web.read", purpose: "상세 보기", status: "skipped" },
        ],
      }),
    hash: "25920d28",
  },
};

describe("SPEC-MEM-001 baseline: prompts and user messages without the new flags (design.md §4.5, AC-019b)", () => {
  for (const [name, pin] of Object.entries(BASELINE_SYSTEMS)) {
    it(`${name} system prompt is byte for byte the 6c0f1b1 one`, () => {
      expect(hash8(set.system(pin.id, pin.flags))).toBe(pin.hash);
    });
  }

  for (const [name, pin] of Object.entries(BASELINE_USER_MESSAGES)) {
    it(`${name} user message is byte for byte the 6c0f1b1 one`, () => {
      expect(hash8(pin.message())).toBe(pin.hash);
    });
  }
});
