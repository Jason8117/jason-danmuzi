import { describe, expect, it } from "vitest";
import { parseIntakeContext } from "../domain/intent.js";
import { AiBrain } from "./aiBrain.js";
import { ModelRouter } from "./models/router.js";
import { taskRoute } from "./models/routes.js";
import type { Completion, CompletionRequest, TextModel } from "./models/types.js";
import { hash8, renderBody, testPromptSet } from "./promptFiles.js";
import {
  CARRY_MEMORY_SAFETY_LINE,
  CONTEXT_HISTORY_SAFETY_LINE,
  INTAKE_CONTEXT_CONTRACT_LINES,
  INTAKE_MEMORY_CONTRACT_LINES,
  MEMORY_CANDIDATE_SAFETY_LINE,
} from "./promptSafety.js";

// SPEC-MEM-001 M1 design.md §3.1, §4.1: the intake context / memory variants (AC-001, AC-019a).

const quiet = { warn: () => {}, info: () => {}, error: () => {} };

class Capture implements TextModel {
  readonly provider = "openai" as const;
  readonly model = "fake";
  readonly requests: CompletionRequest[] = [];
  constructor(private readonly answer: unknown) {}
  async completeJson(req: CompletionRequest): Promise<Completion<unknown>> {
    this.requests.push(req);
    return { ok: true, value: this.answer };
  }
}

const ANSWER = {
  goal: "x",
  intent: "task",
  request: "젠틀몬스터 선글라스 최저가 세일 찾아 줘",
  carry: "선글라스 최저가 찾는 중",
  memoryUsed: ["m1"],
  memoryCandidate: { kind: "noticed", category: "places", text: "집 근처는 정자동" },
};
const RUN_LINE = { role: "run", text: "[할 일] 젠틀몬스터 선글라스 가격 비교 → A몰 · 129,000원" };
const MEMORY = [{ id: "m1", category: "places", text: "집 근처는 정자동" }];

async function ask(body: Record<string, unknown>, answer: unknown = ANSWER) {
  const model = new Capture(answer);
  const brain = new AiBrain(new ModelRouter({ intake: taskRoute("intake", [model]) }, quiet), quiet, { clock: () => new Date("2026-12-27T01:00:00Z") });
  const text = "최저가 세일로 찾아줘";
  const content = await brain.draftIntake(text, "ko", parseIntakeContext({ text, ...body }));
  const request = model.requests[0]!;
  const main = JSON.parse(request.user.split("\n\n")[0]!) as Record<string, unknown>;
  return { content, request, main };
}

describe("intake prompt variants (design.md §4.1)", () => {
  const set = testPromptSet();

  it("the context variant adds the [context] block, the request / carry keys and the run / lookup and carry lines", () => {
    const system = set.system("intake", { context: true });
    for (const line of INTAKE_CONTEXT_CONTRACT_LINES) expect(system).toContain(line);
    for (const line of INTAKE_MEMORY_CONTRACT_LINES) expect(system).not.toContain(line);
    expect(system).toContain(CONTEXT_HISTORY_SAFETY_LINE);
    expect(system).toContain(CARRY_MEMORY_SAFETY_LINE);
    expect(system).not.toContain(MEMORY_CANDIDATE_SAFETY_LINE);
    expect(system).toContain('"conversation": true means');
    expect(system).not.toContain('"memory" lists facts the user saved');
    // The safety block stays last.
    expect(system.trimEnd().endsWith(CARRY_MEMORY_SAFETY_LINE)).toBe(true);
  });

  it("the memory variant adds the memory keys and the candidate line, not the context lines", () => {
    const system = set.system("intake", { memory: true });
    for (const line of INTAKE_MEMORY_CONTRACT_LINES) expect(system).toContain(line);
    for (const line of INTAKE_CONTEXT_CONTRACT_LINES) expect(system).not.toContain(line);
    expect(system).not.toContain(CONTEXT_HISTORY_SAFETY_LINE);
    expect(system).toContain(MEMORY_CANDIDATE_SAFETY_LINE);
    expect(system).toContain('"memory" lists facts the user saved');
    expect(system.trimEnd().endsWith(MEMORY_CANDIDATE_SAFETY_LINE)).toBe(true);
  });

  it("without the new flags the four older systems keep their pins (AC-019b)", () => {
    expect(hash8(set.system("intake"))).toBe("c03fd440");
    expect(hash8(set.system("intake", { agentRuns: true }))).toBe("f42a55b8");
    expect(hash8(set.system("intake", { mail: true }))).toBe("ec7705c7");
    expect(hash8(set.system("intake", { agentRuns: true, mail: true }))).toBe("e333000c");
    expect(renderBody(set.get("intake").body)).not.toContain("[context]");
  });
});

describe("intake model input with the conversation marker and memory (design.md §3.1-3.2)", () => {
  it("no marker: today's system and message, the new fields never reach the model, the answer keys are dropped", async () => {
    const { request, main, content } = await ask({ history: [{ role: "user", text: "선글라스 비교해 줘" }, RUN_LINE], carry: "x" });
    expect(hash8(request.system)).toBe("c03fd440");
    expect(main.history).toEqual([{ role: "user", text: "선글라스 비교해 줘" }]);
    expect(Object.keys(main)).toEqual(["language", "request", "now", "timezone", "history"]);
    expect(content.contextAnswer).toBeUndefined();
  });

  it("conversation: true picks the context system and sends the marker, the run line and carry", async () => {
    const { request, main, content } = await ask({ conversation: true, history: [RUN_LINE], carry: "선글라스 비교 중" });
    expect(request.system).toBe(testPromptSet().system("intake", { context: true }));
    expect(main.conversation).toBe(true);
    expect(main.history).toEqual([RUN_LINE]);
    expect(main.carry).toBe("선글라스 비교 중");
    expect("memory" in main).toBe(false);
    expect(content.contextAnswer).toEqual({ request: ANSWER.request, carry: ANSWER.carry });
  });

  it("a memory array picks the memory system; with the marker too, both flags", async () => {
    const memoryOnly = await ask({ memory: MEMORY });
    expect(memoryOnly.request.system).toBe(testPromptSet().system("intake", { memory: true }));
    expect(memoryOnly.main.memory).toEqual(MEMORY);
    expect(memoryOnly.content.contextAnswer).toEqual({ memoryUsed: ["m1"], memoryCandidate: ANSWER.memoryCandidate });
    const both = await ask({ conversation: true, memory: [], agentRuns: true });
    expect(both.request.system).toBe(testPromptSet().system("intake", { agentRuns: true, context: true, memory: true }));
    expect(both.main.memory).toEqual([]);
    expect(both.content.contextAnswer).toEqual({ request: ANSWER.request, carry: ANSWER.carry, memoryUsed: ["m1"], memoryCandidate: ANSWER.memoryCandidate });
  });

  it("a bad new answer key costs only itself", async () => {
    const { content } = await ask({ conversation: true }, { goal: "x", intent: "task", request: 42, carry: ["x"] });
    expect(content.intent?.intent).toBe("task");
    expect(content.contextAnswer).toEqual({ request: 42, carry: ["x"] });
  });
});
