import { describe, expect, it } from "vitest";
import { planUserMessage, resultUserMessage } from "../agent/modelPlanner.js";
import { hash8, testPromptSet } from "./promptFiles.js";

// SPEC-MEM-001 design.md §4.5: the new flag variants get their own pins (the flagless ones stay in promptBytePins).
// M5 live tuning 1: intake 13 (memory written into the errand) and agent-plan 11 (no domain in a query) change the
// memory and agent-plan context pins (were 01d67079, 75083319, ad4cff02, 1478c7cb); intake+context and agent-result stay.
// M5 live tuning 2: intake 14 and agent-plan 12 (were ef4704eb, fb2b6cdd, e36f0153, ea5706a7).
const set = testPromptSet();

const SYSTEMS: [string, "intake" | "agent-plan" | "agent-result", Record<string, boolean>, string][] = [
  ["intake+context", "intake", { context: true }, "1723451e"],
  ["intake+memory", "intake", { memory: true }, "0d2a92e6"],
  ["intake+context+memory", "intake", { context: true, memory: true }, "52688c20"],
  ["intake+agentRuns+mail+context+memory", "intake", { agentRuns: true, mail: true, context: true, memory: true }, "5abf7a9c"],
  ["agent-plan+context", "agent-plan", { context: true }, "72d5fe23"],
  ["agent-result+context", "agent-result", { context: true }, "c990ef39"],
];

const CONTEXT = {
  said: "최저가 세일로 찾아줘",
  context: { history: [{ role: "run", text: "[할 일] 젠틀몬스터 선글라스 가격 비교 → A몰 · 129,000원" }], carry: "선글라스 최저가 찾는 중" },
  memory: [{ id: "m1", category: "places" as const, text: "집 근처는 정자동" }],
};

const USERS: [string, string, string][] = [
  [
    "plan+context",
    planUserMessage({ kind: "plan", request: "젠틀몬스터 선글라스 최저가 세일 찾아 줘", language: "ko", tools: ["web.search"], sites: [], ...CONTEXT }),
    "4173649d",
  ],
  [
    "result+context",
    resultUserMessage({ request: "젠틀몬스터 선글라스 최저가 세일 찾아 줘", language: "ko", steps: [{ index: 0, action: "web.search", purpose: "찾기", status: "done", output: "A몰 99,000원" }], ...CONTEXT }),
    "a9ebf264",
  ],
];

describe("SPEC-MEM-001 flag variants are pinned", () => {
  for (const [name, id, flags, pin] of SYSTEMS) {
    it(`${name} system prompt`, () => expect(hash8(set.system(id, flags))).toBe(pin));
  }
  for (const [name, text, pin] of USERS) {
    it(`${name} user message`, () => expect(hash8(text)).toBe(pin));
  }

  it("the context variants of agent-plan / agent-result carry the fixed A8 line; the flagless ones do not (AC-003b)", () => {
    for (const id of ["agent-plan", "agent-result"] as const) {
      expect(set.system(id, { context: true })).toContain("A8.");
      expect(set.system(id)).not.toContain("A8.");
    }
  });
});
