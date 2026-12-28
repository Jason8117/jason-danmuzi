import { describe, expect, it } from "vitest";
import type { CallPlan, CallTask, Speaker } from "../domain/types.js";
import { SimulatedCallProvider } from "./simulatedProvider.js";
import type { CallSession } from "./types.js";

const AT = "2026-12-28T10:00:00.000Z";

function plan(questionsToAsk: string[]): CallPlan {
  return { openingLine: "안녕하세요, AI 비서입니다.", steps: [], questionsToAsk, approvalPoints: [], fallback: "", doneWhen: [] };
}

function task(goal: string, questions: string[]): CallTask {
  return {
    id: "t-1",
    userId: "u-1",
    version: 1,
    targetName: "신나는 둘째딸",
    phoneNumber: "+821012345678",
    goal,
    language: "ko",
    requesterName: "김민수",
    status: "dialing",
    plan: plan(questions),
    transcript: [],
    approvals: [],
    provider: "simulated",
    createdAt: AT,
    updatedAt: AT,
  } as CallTask;
}

/** Runs one practice call; `onLine` may change the task while the script plays. */
function play(current: CallTask, onLine: (speaker: Speaker, text: string) => void = () => {}) {
  const lines: { speaker: Speaker; text: string }[] = [];
  const controller = new AbortController();
  return new Promise<typeof lines>((resolve) => {
    const session = {
      taskId: current.id,
      task: () => current,
      agentInstructions: () => "",
      signal: controller.signal,
      markRinging: () => {},
      markConnected: () => {},
      appendTranscript: (speaker: Speaker, text: string) => {
        lines.push({ speaker, text });
        onLine(speaker, text);
      },
      requestApproval: async () => ({ approved: true }),
      onGuidance: () => () => {},
      recordProviderCallId: () => {},
      end: () => resolve(lines),
    } as unknown as CallSession;
    void new SimulatedCallProvider(10_000).start(session);
  });
}

const agentLines = (lines: { speaker: Speaker; text: string }[]) => lines.filter((l) => l.speaker === "agent").map((l) => l.text);

describe("SimulatedCallProvider plan refresh", () => {
  it("asks the questions of a plan replaced after the call started", async () => {
    const current = task("딸에게 언제 오는지 확인", ["OLD-1", "OLD-2"]);
    const lines = await play(current, (speaker, text) => {
      if (speaker === "callee" && text.includes("신나는 둘째딸")) current.plan = plan(["NEW-1", "NEW-2", "NEW-3"]);
    });
    const asked = agentLines(lines);
    expect(asked).toEqual(expect.arrayContaining(["NEW-1", "NEW-2", "NEW-3"]));
    expect(asked).not.toContain("OLD-1");
    expect(asked).not.toContain("OLD-2");
  });

  it("keeps its place when the plan changes between questions and never repeats one", async () => {
    const current = task("딸에게 언제 오는지 확인", ["OLD-1", "OLD-2", "OLD-3"]);
    const lines = await play(current, (speaker, text) => {
      if (speaker === "agent" && text === "OLD-1") current.plan = plan(["NEW-1", "NEW-2", "NEW-3"]);
    });
    const asked = agentLines(lines);
    expect(asked.filter((q) => /OLD|NEW/.test(q))).toEqual(["OLD-1", "NEW-2", "NEW-3"]);
    expect(asked[0]).toBe("안녕하세요, AI 비서입니다.");
  });

  it("finishes the call when the plan has more questions than scripted answers", async () => {
    const questions = ["Q1", "Q2", "Q3", "Q4", "Q5"];
    const lines = await play(task("딸에게 언제 오는지 확인", questions));
    expect(agentLines(lines)).toEqual(expect.arrayContaining(questions));
    expect(lines.at(-1)?.speaker).toBe("callee");
  });
});
