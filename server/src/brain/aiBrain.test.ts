import { afterEach, describe, expect, it, vi } from "vitest";
import { OpenAiBrain } from "./openaiBrain.js";
import { buildAgentInstructions } from "./prompts.js";
import type { CallTask } from "../domain/types.js";

const FIXED = new Date("2026-12-01T05:05:00Z");
const quiet = { warn: () => {} };

function stubAnswer(content: object) {
  const bodies: string[] = [];
  vi.stubGlobal(
    "fetch",
    vi.fn(async (_url: unknown, init?: RequestInit) => {
      bodies.push(String(init?.body));
      return new Response(JSON.stringify({ choices: [{ message: { content: JSON.stringify(content) } }] }), { status: 200 });
    }),
  );
  return bodies;
}

const userOf = (body: string) => JSON.parse((JSON.parse(body) as { messages: { content: string }[] }).messages[1]!.content);

afterEach(() => {
  vi.unstubAllGlobals();
});

describe("AiBrain prompt inputs (SPEC-SRV-001 AC-006, AC-007)", () => {
  it("the plan input carries now, timezone and the conditions", async () => {
    const bodies = stubAnswer({ openingLine: "o", steps: [], questionsToAsk: [], approvalPoints: [], fallback: "f" });
    const brain = new OpenAiBrain("k", "m", quiet, { clock: () => FIXED });
    await brain.createPlan({
      targetName: "라 파스타",
      phoneNumber: "+8221110000",
      goal: "예약",
      conditions: ["8시도 괜찮음", "창가"],
      language: "ko",
      requesterName: "김민수",
    });
    expect(userOf(bodies[0]!)).toMatchObject({
      now: "2026-12-01T14:05:00+09:00",
      timezone: "Asia/Seoul",
      conditions: ["8시도 괜찮음", "창가"],
    });
  });

  it("the agent instructions carry the Today line and, only when present, the conditions", () => {
    const task = {
      id: "t",
      version: 1,
      status: "dialing",
      targetName: "라 파스타",
      phoneNumber: "+8221110000",
      goal: "예약",
      language: "ko",
      requesterName: "김민수",
      transcript: [],
      approvals: [],
      provider: "simulated",
      createdAt: "",
      updatedAt: "",
    } as CallTask;
    const plain = buildAgentInstructions(task, FIXED);
    expect(plain).toContain("# Today\n2026-12-01 (Tue) 14:05, Asia/Seoul");
    expect(plain).not.toContain("# Conditions");
    const withConditions = buildAgentInstructions({ ...task, conditions: ["8시도 괜찮음", "창가"] }, FIXED);
    expect(withConditions).toContain("# Conditions\n- 8시도 괜찮음\n- 창가");
  });
});
