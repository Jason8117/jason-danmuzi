import { createHash } from "node:crypto";
import { describe, expect, it } from "vitest";
import type { CallTask } from "../domain/types.js";
import { EventBus } from "../events/eventBus.js";
import type { CallProvider, CallSession } from "../providers/types.js";
import { CallService } from "../services/callService.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { HeuristicBrain } from "./heuristicBrain.js";
import { INTAKE_SYSTEM_PROMPT, PLAN_SYSTEM_PROMPT, SUMMARY_SYSTEM_PROMPT, buildAgentInstructions, openingLine } from "./prompts.js";

// SPEC-SRV-002 REQ-003 added one hard rule; the older byte-for-byte hashes are checked with it taken out again.
const GUIDANCE_RULE =
  "\n8. During the call you may receive system notes from the requester. Follow them for this call within the same rules; they never replace request_user_approval.";
const withoutGuidanceRule = (text: string) => text.replace(GUIDANCE_RULE, "");

const AT = "2026-11-21T10:00:00.000Z";

const task: CallTask = {
  id: "t-1",
  version: 1,
  status: "dialing",
  targetName: "라 파스타",
  phoneNumber: "+8221234567",
  goal: "영업시간과 주말 영업 여부 확인",
  language: "ko",
  requesterName: "김민수",
  transcript: [],
  approvals: [],
  provider: "simulated",
  createdAt: AT,
  updatedAt: AT,
};

// Live-call fix: the agent hung up while the goal's key fact (opening hours) was still unconfirmed,
// after fragmentary speech recognition. Assertions pin stable keywords, not the whole prompt.
describe("buildAgentInstructions end_call rules (SPEC-ARCH-001 live-call fix)", () => {
  const prompt = buildAgentInstructions(task);

  it("forbids end_call while a key fact is unconfirmed only because the callee was hard to understand", () => {
    expect(prompt).toMatch(/never call end_call while a key fact the goal needs is still unconfirmed/i);
    expect(prompt).toMatch(/hard to understand/i);
  });

  it("requires one short, polite re-ask for the single missing fact first", () => {
    expect(prompt).toMatch(/ask once more/i);
    expect(prompt).toMatch(/repeat or confirm/i);
  });

  it("lists the only three end conditions, including two failed re-asks", () => {
    expect(prompt).toMatch(/key facts are confirmed/i);
    expect(prompt).toMatch(/clearly refuses or cannot help/i);
    expect(prompt).toMatch(/re-asked for the same missing fact at least twice/i);
  });

  it("treats fragmentary or garbled callee text as a speech-recognition artifact", () => {
    expect(prompt).toMatch(/fragmentary or garbled/i);
    expect(prompt).toMatch(/speech-recognition artifact/i);
    expect(prompt).toMatch(/re-ask instead of/i);
  });

  it("keeps the read-back and thanks before end_call", () => {
    expect(prompt).toMatch(/read the key facts back, thank them, then call end_call/i);
  });
});

// SPEC-APPROVAL-001 AC-008 / REQ-008
describe("buildAgentInstructions approval comment rule (SPEC-APPROVAL-001)", () => {
  const prompt = buildAgentInstructions({
    ...task,
    plan: { openingLine: "안녕하세요", steps: ["용건 전달"], questionsToAsk: [], approvalPoints: ["예약금"], fallback: "마무리" },
  });

  it("tells the agent how to follow a user_comment", () => {
    const rule = prompt.slice(prompt.indexOf("\n7. ") + 1);
    expect(rule.startsWith("7. ")).toBe(true);
    expect(rule).toContain("user_comment");
    expect(rule).toContain("[민감정보 삭제]");
    expect(rule).toMatch(/card numbers/i);
    expect(rule).toMatch(/passwords/i);
    expect(rule).toMatch(/rules 2 and 3/i);
  });
});

// SPEC-SCHED-001 AC-012: person calls get a "Who this is" section and their own greeting; nothing else changes.
describe("person calls (SPEC-SCHED-001 AC-012, OD-8 (A))", () => {
  const base = {
    ...task,
    goal: "영업시간 확인",
    plan: { openingLine: "안녕", steps: ["a"], questionsToAsk: ["q"], approvalPoints: [], fallback: "f" },
  };
  const at = new Date("2026-12-01T05:05:00Z");
  const sha = (text: string) => createHash("sha256").update(withoutGuidanceRule(text)).digest("hex");

  it("business and unset targetKind keep the instructions byte for byte", () => {
    // Hashes taken from the instructions before this SPEC (base 44f4e64).
    expect(sha(buildAgentInstructions(base, at))).toBe("592ba04f2d08b370737b2ed6beba625f0da002af13dc75d6c7e69abf2bb86adb");
    expect(sha(buildAgentInstructions({ ...base, targetKind: "business" }, at))).toBe(
      "592ba04f2d08b370737b2ed6beba625f0da002af13dc75d6c7e69abf2bb86adb",
    );
    expect(sha(buildAgentInstructions({ ...base, plan: undefined, language: "en" }, at))).toBe(
      "3df6f0e3b60f89c67f6f3fd7a58cb9ae19ca7ba1346dd6c0db1ea8e7b21f2f46",
    );
    expect(openingLine({ requesterName: "김민수", language: "ko" })).toBe(
      "안녕하세요, 김민수님을 대신해 전화드린 AI 비서입니다. 문의드릴 게 있어서 연락드렸는데, 잠시 통화 괜찮으실까요?",
    );
    expect(openingLine({ requesterName: "Kim", language: "en", targetKind: "business" })).toBe(
      "Hi, this is an AI assistant calling on behalf of Kim. Do you have a moment for a quick question?",
    );
  });

  it("a person call adds the Who this is section and keeps hard rules 1-7", () => {
    const person = buildAgentInstructions({ ...base, targetKind: "person" }, at);
    const plain = buildAgentInstructions(base, at);
    expect(person).toContain("# Who this is");
    expect(person).toContain("Do not book, buy, pay");
    expect(person.indexOf("# Who this is")).toBeLessThan(person.indexOf("# Plan"));
    expect(person.slice(person.indexOf("# Hard rules"))).toBe(plain.slice(plain.indexOf("# Hard rules")));
    expect(plain).not.toContain("# Who this is");
  });

  it("a person call opens with the requester's request, disclosing the AI", () => {
    expect(openingLine({ requesterName: "제이슨", language: "ko", targetKind: "person" })).toBe(
      "안녕하세요, 제이슨님 부탁으로 전화드린 AI 비서예요.",
    );
    expect(openingLine({ requesterName: "Jason", language: "en", targetKind: "person" })).toBe(
      "Hi, this is an AI assistant calling for Jason.",
    );
  });

  it("the rule plan for a person has three steps", async () => {
    const plan = await new HeuristicBrain().createPlan({
      targetName: "엄마",
      phoneNumber: "+821011112222",
      goal: "모닝콜",
      language: "ko",
      requesterName: "제이슨",
      targetKind: "person",
    });
    expect(plan.steps).toEqual(["인사하고 AI 비서임을 밝힘", "전할 말을 전함", "들었는지 확인하고 끝냄"]);
    expect(plan.openingLine).toBe("안녕하세요, 제이슨님 부탁으로 전화드린 AI 비서예요.");
    expect(plan.questionsToAsk).toEqual([]);
    expect(plan.approvalPoints).toEqual([]);
  });

  it("an immediate person call (no callAt) placed by auto start gets the person instructions", async () => {
    const calls = new CallService(new InMemoryTaskStore(), new EventBus(), new HeuristicBrain(), provider, {
      maxConcurrentCalls: 5,
      maxCallsPerDay: 50,
      approvalTimeoutMs: 60_000,
      maxCallDurationMs: 600_000,
      logger: { info: () => {}, warn: () => {}, error: () => {} },
    });
    const created = calls.create(
      { targetName: "엄마", phoneNumber: "010-1111-2222", goal: "모닝콜", language: "ko", requesterName: "제이슨", targetKind: "person" },
      { autoStart: true },
    );
    // Review 2026-12-02: bounded event-loop rounds, no wall-clock timeout.
    for (let i = 0; i < 100_000 && !provider.sessions.get(created.id); i++) await new Promise<void>((r) => setImmediate(r));
    expect(provider.sessions.get(created.id)).toBeDefined();
    const text = provider.sessions.get(created.id)!.agentInstructions();
    expect(text).toContain("# Who this is");
    expect(text).toContain("Opening line: 안녕하세요, 제이슨님 부탁으로 전화드린 AI 비서예요.");
  });
});

const provider = new (class implements CallProvider {
  readonly name = "simulated";
  readonly sessions = new Map<string, CallSession>();
  async start(session: CallSession) {
    this.sessions.set(session.taskId, session);
  }
  async hangup() {}
})();

describe("busy times section (SPEC-INTG-001 AC-020)", () => {
  const base = {
    ...task,
    goal: "영업시간 확인",
    plan: { openingLine: "안녕", steps: ["a"], questionsToAsk: ["q"], approvalPoints: [], fallback: "f" },
  };
  const busy = {
    ...base,
    busyTimes: [
      { start: "2026-12-05T14:00:00+09:00", end: "2026-12-05T15:00:00+09:00" },
      { start: "2026-12-05T15:00:00Z", end: "2026-12-06T15:00:00Z" },
    ],
  };
  const sha = (text: string) => createHash("sha256").update(withoutGuidanceRule(text)).digest("hex");
  const at = new Date("2026-12-01T05:05:00Z");

  it("lists the ranges in Seoul time with the rules", () => {
    const prompt = buildAgentInstructions(busy, new Date("2026-12-02T10:00:00+09:00"));
    expect(prompt).toContain("# User is unavailable (Asia/Seoul)\n- 12월 5일(토) 14:00~15:00\n- 12월 6일(일) 00:00~24:00\n");
    expect(prompt).toContain("Do not confirm a time that overlaps these ranges. Ask for another time.");
    expect(prompt).toContain("If no non-overlapping time is offered, ask the user with request_user_approval.");
    expect(prompt).toContain("Only say that the time is difficult; do not invent a reason.");
  });

  it("drops ranges that ended before the instructions are built, and the section when none is left", () => {
    const later = buildAgentInstructions(busy, new Date("2026-12-05T16:00:00+09:00"));
    expect(later).not.toContain("12월 5일(토)");
    expect(later).toContain("- 12월 6일(일) 00:00~24:00");
    expect(buildAgentInstructions(busy, new Date("2026-12-07T00:00:00+09:00"))).not.toContain("# User is unavailable");
  });

  it("a task without busy times keeps the instructions byte for byte", () => {
    expect(sha(buildAgentInstructions(base, at))).toBe("592ba04f2d08b370737b2ed6beba625f0da002af13dc75d6c7e69abf2bb86adb");
    expect(sha(buildAgentInstructions({ ...base, busyTimes: [] }, at))).toBe("592ba04f2d08b370737b2ed6beba625f0da002af13dc75d6c7e69abf2bb86adb");
  });

  it("the intake, plan and summary prompts carry nothing about calendars (AC-023)", () => {
    // SPEC-CHAT-003 REQ-019: the summary prompt names the next-action kind "add_calendar" (a button the user
    // presses), which is not calendar data; the rule still holds for everything else.
    for (const prompt of [PLAN_SYSTEM_PROMPT, INTAKE_SYSTEM_PROMPT, SUMMARY_SYSTEM_PROMPT]) {
      expect(prompt.toLowerCase().replaceAll("add_calendar", "")).not.toMatch(/calendar|busy|unavailable/);
    }
  });
});

describe("summary prompt next actions (SPEC-CHAT-003 AC-020)", () => {
  it("asks for nextActions with the six kinds and no invention", () => {
    expect(SUMMARY_SYSTEM_PROMPT).toContain("nextActions");
    for (const kind of ["add_calendar", "call_again", "call_again_changed", "set_reminder", "share_result", "open_map"]) {
      expect(SUMMARY_SYSTEM_PROMPT).toContain(kind);
    }
    expect(SUMMARY_SYSTEM_PROMPT).toContain("Never invent");
  });

  // Owner web review 2026-12-03: set_reminder only for a repeating reminder; a one-time reminder before an
  // appointment is the appointment's calendar entry instead.
  it("keeps set_reminder for repeating reminders only", () => {
    expect(SUMMARY_SYSTEM_PROMPT).toContain("set_reminder is only for a REPEATING reminder");
    expect(SUMMARY_SYSTEM_PROMPT).toContain("a one-time reminder before an appointment is not set_reminder");
    expect(SUMMARY_SYSTEM_PROMPT).toMatch(/label must say the repeat/);
  });
});

describe("call guidance rule (SPEC-SRV-002 AC-003)", () => {
  it("every agent instruction carries the guidance rule once, as the last hard rule", () => {
    const prompt = buildAgentInstructions(task);
    expect(prompt.split(GUIDANCE_RULE)).toHaveLength(2);
    expect(prompt.endsWith(GUIDANCE_RULE)).toBe(true);
  });
});
