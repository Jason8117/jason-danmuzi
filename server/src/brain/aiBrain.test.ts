import { afterEach, describe, expect, it, vi } from "vitest";
import { OpenAiBrain } from "./openaiBrain.js";
import { buildAgentInstructions } from "./prompts.js";
import { testPromptSet } from "./promptFiles.js";
import type { CallTask } from "../domain/types.js";
import { AiBrain } from "./aiBrain.js";
import { HeuristicBrain } from "./heuristicBrain.js";
import { ModelRouter } from "./models/router.js";
import { taskRoute } from "./models/routes.js";
import type { TextModel } from "./models/types.js";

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
    const plain = buildAgentInstructions(testPromptSet(), task, FIXED);
    expect(plain).toContain("# Today\n2026-12-01 (Tue) 14:05, Asia/Seoul");
    // The section heading line; the fixed safety block (S7, S8) names # Conditions inside its sentences.
    expect(plain).not.toContain("\n# Conditions\n");
    const withConditions = buildAgentInstructions(testPromptSet(), { ...task, conditions: ["8시도 괜찮음", "창가"] }, FIXED);
    expect(withConditions).toContain("# Conditions\n- 8시도 괜찮음\n- 창가");
  });
});

// SPEC-CHAT-003 AC-019 (REQ-019): nextActions come from the same summary call, checked item by item.
describe("AiBrain summary nextActions (SPEC-CHAT-003 AC-019)", () => {
  const finished: CallTask = {
    id: "t-next",
    version: 1,
    status: "summarizing",
    targetName: "강남치과",
    phoneNumber: "+8225551234",
    goal: "진료 예약",
    language: "ko",
    requesterName: "김민수",
    transcript: [{ id: "l1", speaker: "callee", text: "12월 5일 오후 3시로 예약됐어요.", at: "2026-12-01T05:00:00Z" }],
    approvals: [],
    provider: "simulated",
    createdAt: "2026-12-01T05:00:00Z",
    updatedAt: "2026-12-01T05:05:00Z",
    endedAt: "2026-12-01T05:05:00Z",
  };
  const brainAnswering = (value: object) => {
    const model: TextModel = { provider: "openai", model: "fake", completeJson: async () => ({ ok: true, value }) };
    return new AiBrain(new ModelRouter({ summarize: taskRoute("summarize", [model]) }, quiet), quiet, { clock: () => FIXED });
  };
  const base = {
    result: "success",
    summary: "12월 5일 오후 3시로 예약했어요.",
    keyFacts: ["진료비 약 3만 원"],
    followUps: ["신분증 챙기기", "예약 하루 전 확인 전화"],
    appointment: { title: "강남치과 진료", startsAt: "2026-12-05T15:00:00+09:00" },
  };

  it("keeps the checked next actions", async () => {
    const outcome = await brainAnswering({
      ...base,
      nextActions: [
        { kind: "add_calendar", label: "12월 5일 캘린더에 넣기" },
        {
          kind: "set_reminder",
          label: "매달 검진 알림",
          followUp: 1,
          reminder: { title: "강남치과 정기 검진", schedule: { freq: "monthly", dayOfMonth: 5, time: "09:00" } },
        },
        { kind: "send_sms", label: "문자" },
      ],
    }).summarize(finished);
    expect(outcome.source).toBe("llm");
    expect(outcome.nextActions).toEqual([
      { kind: "add_calendar", label: "12월 5일 캘린더에 넣기" },
      {
        kind: "set_reminder",
        label: "매달 검진 알림",
        followUp: 1,
        reminder: { title: "강남치과 정기 검진", schedule: { freq: "monthly", time: "09:00", tz: "Asia/Seoul", dayOfMonth: 5 } },
      },
    ]);
  });

  it("a malformed nextActions costs only that field", async () => {
    for (const nextActions of ["three", { kind: "add_calendar" }, 7, [{ kind: 1 }]]) {
      const outcome = await brainAnswering({ ...base, nextActions }).summarize(finished);
      expect(outcome.source).toBe("llm");
      expect(outcome.summary).toBe(base.summary);
      expect(outcome).not.toHaveProperty("nextActions");
    }
  });

  it("a failed result drops calendar and share", async () => {
    const outcome = await brainAnswering({
      ...base,
      result: "failed",
      nextActions: [
        { kind: "add_calendar", label: "캘린더" },
        { kind: "share_result", label: "공유" },
        { kind: "call_again_changed", label: "조건 바꿔 다시" },
      ],
    }).summarize(finished);
    expect(outcome.nextActions).toEqual([{ kind: "call_again_changed", label: "조건 바꿔 다시" }]);
  });

  it("the rule interpreter never sends nextActions", async () => {
    const outcome = await new HeuristicBrain().summarize({ ...finished, status: "summarizing" });
    expect(outcome).not.toHaveProperty("nextActions");
  });
});
