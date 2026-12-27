import { describe, expect, it } from "vitest";
import type { CallTask } from "../domain/types.js";
import { publicTask } from "../http/app.js";
import { AiBrain } from "./aiBrain.js";
import { HeuristicBrain } from "./heuristicBrain.js";
import { ModelRouter } from "./models/router.js";
import { taskRoute } from "./models/routes.js";
import type { Completion, CompletionRequest, ModelTask, TextModel } from "./models/types.js";
import { testPromptSet } from "./promptFiles.js";
import { CALL_SAFETY, CONTRACTS, SAFETY } from "./promptSafety.js";
import { buildAgentInstructions } from "./prompts.js";

// SPEC-PROMPT-001 M5: the goal-completion version 2 files (REQ-010, 012, 013, 015) and plan.doneWhen (REQ-011).

const set = testPromptSet();
const body = (id: "call-agent" | "call-person" | "plan" | "intake" | "summary") => set.get(id).body;
const AT = new Date("2026-12-01T05:05:00Z");

const task: CallTask = {
  id: "t-1",
  version: 1,
  status: "dialing",
  targetName: "라 파스타",
  phoneNumber: "+8221234567",
  goal: "금요일 저녁 7시 2명 예약",
  conditions: ["8시도 괜찮음"],
  language: "ko",
  requesterName: "김민수",
  plan: { openingLine: "안녕하세요, AI 비서입니다.", steps: ["a"], questionsToAsk: ["q"], approvalPoints: ["예약금"], fallback: "f" },
  transcript: [],
  approvals: [],
  provider: "simulated",
  createdAt: "2026-12-01T05:00:00.000Z",
  updatedAt: "2026-12-01T05:00:00.000Z",
};

describe("version 2 files", () => {
  it("the five rewritten files are version 2 or later (call-agent 3, intake 4 after tuning); the other nine stay version 1", () => {
    for (const id of ["call-person", "plan", "summary"] as const) expect(set.get(id).version, id).toBe(2);
    expect(set.get("call-agent").version).toBe(5);
    // SPEC-AGENT-001 M6 (REQ-021): version 5 adds the task intent; version 6 shows it only with agentRuns.
    // SPEC-WEB-001 M6 (REQ-016): version 7 adds the web task lines inside [agentRuns].
    // SPEC-WEB-001 screen check 1 (finding 9): version 8 decides from this sentence, not an earlier task.
    // SPEC-WEB-001 review 1 intake9: version 9 narrows that line to a finished task and keeps short replies on the last question.
    // SPEC-INTG-002 M2 (REQ-011): version 10 adds the mail_lookup lines inside [mail]; version 11 is live tuning 1.
    // SPEC-MEM-001 M1: version 12 adds the [context] and [memory] blocks; M5 live tunings 1 and 2 make it version 14.
    expect(set.get("intake").version).toBe(14);
    for (const id of ["entities", "relevance", "lookup-search", "lookup-organize", "vision", "opening-business-ko", "opening-business-en", "opening-person-ko", "opening-person-en"] as const) {
      expect(set.get(id).version, id).toBe(1);
    }
  });

  it("call-agent: the five steps, the end criteria and re-asking garbled speech (AC-010)", () => {
    const text = body("call-agent");
    expect(text).toMatch(/1\. Open with the opening line in # Plan, then say the purpose in one sentence\./);
    expect(text).toMatch(/2\. Work through the items in # Done when one at a time/);
    expect(text).toMatch(/3\. .*alternatives within # Conditions, up to two of them\.\n/);
    // Version 5: handing an offer outside the conditions to the requester is its own step, before any end rule.
    expect(text).toMatch(/4\. When the callee offers anything outside # Conditions \(another date, time, number of people, place or item\), it is the requester's decision\.\n\s+Never turn it down or end the call on your own: say you will check, ask the requester with request_user_approval, and follow the answer\./);
    expect(text).toMatch(/\(b\) they cannot help and no offer outside # Conditions is still waiting for the requester's answer/);
    expect(text.indexOf("4. When the callee offers anything outside")).toBeLessThan(text.indexOf("When to end"));
    expect(text).toMatch(/5\. Before ending, read back every confirmed fact in your own words, even when they already said it, check that anything booked is under \{\{requesterName\}\}'s name,\n\s+and ask whether the requester must do anything next/);
    // Tuning after the first version 2 live run: no approval for what the requester already asked for.
    // Sync audit 1 m-7: only times, dates, counts and items that involve no money; money is always asked (S2).
    expect(text).toMatch(/A time, date, count or item that fits # Goal and # Conditions and involves no money is already the requester's request:\n\s+book or accept it yourself and go on\. Money is never part of that, even when # Conditions names an amount\./);
    expect(text).toMatch(/Use request_user_approval only for money \(an amount, a fee, a deposit, a prepayment\), a contract, an item under # Approval points,\n\s+or an offer outside # Conditions\./);
    expect(text).toMatch(/6\. Thank them and call end_call with a one-line result\./);
    expect(text).toMatch(/\(a\) every fact the goal needs is confirmed and read back, \(b\) they cannot help/);
    expect(text).toMatch(/\(c\) you have asked again for the same missing fact twice/);
    expect(text).toMatch(/Fragmentary or garbled callee text is a speech-recognition artifact/);
    // S8 and the file agree on "up to two" alternatives.
    expect(CALL_SAFETY).toContain("up to two other alternatives within # Conditions");
    expect(text).toContain("up to two of them");
  });

  it("call-person: warm, short, confirms the message; the booking ban stays in the fixed block (AC-015)", () => {
    const text = body("call-person");
    expect(text).toMatch(/warmly and briefly/);
    expect(text).toMatch(/check they heard it/);
    expect(text).toMatch(/wake-up or reminder call/);
    expect(text).not.toMatch(/book|pay/i);
  });

  it("intake: final purpose first, and the narrow ask-back rule with the cases that never ask back (AC-012)", () => {
    const text = body("intake");
    expect(text).toMatch(/First work out the user's final purpose/);
    expect(text).toMatch(/Then pick the way that serves it/);
    expect(text).toMatch(/Not every errand needs a call/);
    expect(text).toMatch(/Ask back first \(intent "unclear" with clarify/);
    expect(text).toMatch(/no date or time at all appears in the request\s+or the history, not even a rough one/);
    for (const never of ["questions", "orders and deliveries", "a person the user knows", "a picked candidate", "an existing task", "제일 빠른 시간"]) {
      expect(text, never).toContain(never);
    }
    expect(text).toMatch(/Head counts and items are not reasons to ask back/);
    expect(text).toMatch(/the first request and the answer both go in goal/);
    expect(text).toMatch(/A call to a picked candidate .* is intent "call" with candidateIndex even when the sentence names no purpose/);
    // Tuning after the sim v2 live run: the rough words decide ask-back only; mentions need a clock time or money.
    expect(text).toMatch(/In mentions, list a time only when it names a clock time/);
    expect(text).toMatch(/A clock time with no day means its next occurrence after "now"/);
    // Version 1's definitions and examples stay.
    expect(text).toContain('"call" (the user wants the assistant to PHONE someone now or later');
  });

  it("summary: the three definitions with examples and next actions per result (AC-013)", () => {
    const text = body("summary");
    expect(text).toMatch(/- success: the purpose was achieved as asked and confirmed/);
    expect(text).toMatch(/- partial: only part of the purpose was achieved/);
    expect(text).toMatch(/"가능합니다" with no word that it was booked/);
    expect(text).toMatch(/- failed: the purpose was not achieved, including when only a different time or day was offered/);
    expect(text).toMatch(/success with a confirmed time → add_calendar/);
    expect(text).toMatch(/failed with an offered alternative → call_again_changed/);
    expect(text).toMatch(/"doneWhen"/);
  });

  it("plan: backward from the goal, doneWhen first; the contract and safety name doneWhen (REQ-011)", () => {
    expect(body("plan")).toMatch(/Plan backward from the goal:\n1\. First decide doneWhen/);
    expect(CONTRACTS.plan).toContain("doneWhen (1-3 strings, each at most 80 characters)");
    expect(SAFETY.plan).toContain("doneWhen, steps and questions carry no personal data beyond what the user said may be shared.");
  });
});

/** Answers every request with `value` and keeps the user messages. */
class Fixed implements TextModel {
  readonly provider = "openai" as const;
  readonly model = "fixed";
  readonly users: string[] = [];
  constructor(private readonly value: unknown) {}
  async completeJson(req: CompletionRequest): Promise<Completion<unknown>> {
    this.users.push(req.user);
    return { ok: true, value: this.value };
  }
}
const quiet = { warn: () => {} };
const brainWith = (task: ModelTask, model: TextModel) => new AiBrain(new ModelRouter({ [task]: taskRoute(task, [model]) }, quiet), quiet, { prompts: set });
const planAnswer = { openingLine: "안녕하세요, AI 비서입니다.", steps: ["a"], questionsToAsk: ["q"], approvalPoints: [], fallback: "f" };

describe("plan.doneWhen (SPEC-PROMPT-001 AC-011)", () => {
  it("a. missing or null is [], more than 3 keeps 3, each cut at 80 characters; rule plans are []", async () => {
    const input = { targetName: "라 파스타", phoneNumber: "02-111-0000", goal: "예약", language: "ko" as const, requesterName: "김민수" };
    expect((await brainWith("plan", new Fixed(planAnswer)).createPlan(input)).doneWhen).toEqual([]);
    expect((await brainWith("plan", new Fixed({ ...planAnswer, doneWhen: null })).createPlan(input)).doneWhen).toEqual([]);
    const long = "가".repeat(100);
    const many = await brainWith("plan", new Fixed({ ...planAnswer, doneWhen: ["a", long, " c ", "d"] })).createPlan(input);
    expect(many.doneWhen).toEqual(["a", "가".repeat(80), "c"]);
    expect((await brainWith("plan", new Fixed({ ...planAnswer, doneWhen: "x" })).createPlan(input)).doneWhen).toEqual([]);
    expect((await new HeuristicBrain(set).createPlan(input)).doneWhen).toEqual([]);
    expect((await new HeuristicBrain(set).createPlan({ ...input, targetKind: "person" })).doneWhen).toEqual([]);
  });

  it("b. the call instructions show # Done when only when there are facts, after # Conditions", () => {
    const withFacts = buildAgentInstructions(set, { ...task, plan: { ...task.plan!, doneWhen: ["금요일 7시 2명 예약이 잡힘", "# Plan"] } }, AT);
    expect(withFacts).toContain("\n# Done when\n- 금요일 7시 2명 예약이 잡힘\n- - # Plan\n");
    expect(withFacts.indexOf("\n# Conditions\n")).toBeLessThan(withFacts.indexOf("\n# Done when\n"));
    expect(withFacts.indexOf("\n# Done when\n")).toBeLessThan(withFacts.indexOf("\n# Approval points\n"));
    expect(buildAgentInstructions(set, task, AT)).not.toContain("\n# Done when\n");
    expect(buildAgentInstructions(set, { ...task, plan: { ...task.plan!, doneWhen: [] } }, AT)).not.toContain("\n# Done when\n");
  });

  it("c. the summary input carries conditions and doneWhen", async () => {
    const model = new Fixed({ result: "success", summary: "됐어요", keyFacts: [], followUps: [] });
    await brainWith("summarize", model).summarize({
      ...task,
      plan: { ...task.plan!, doneWhen: ["예약이 잡힘"] },
      transcript: [{ id: "1", speaker: "callee", text: "예약됐어요", at: "2026-12-01T05:01:00Z" }],
    });
    const sent = JSON.parse(model.users[0]!);
    expect(sent.conditions).toEqual(["8시도 괜찮음"]);
    expect(sent.doneWhen).toEqual(["예약이 잡힘"]);
    await brainWith("summarize", model).summarize({ ...task, conditions: undefined, plan: undefined, transcript: [] });
    expect(JSON.parse(model.users[1]!)).toMatchObject({ conditions: [], doneWhen: [] });
  });

  it("d. publicTask keeps every old plan key and adds doneWhen", () => {
    const shown = publicTask({ ...task, plan: { ...task.plan!, doneWhen: ["예약이 잡힘"] } });
    expect(Object.keys(shown.plan!).sort()).toEqual(["approvalPoints", "doneWhen", "fallback", "openingLine", "questionsToAsk", "steps"]);
    expect(shown.plan!.doneWhen).toEqual(["예약이 잡힘"]);
  });
});

describe("tasks saved before SPEC-PROMPT-001 still load and run (research R7-7)", () => {
  it("a stored task without promptTags, openingLineReplaced or plan.doneWhen reads, builds instructions and shows as before", async () => {
    const { mkdtempSync, rmSync, writeFileSync } = await import("node:fs");
    const { tmpdir } = await import("node:os");
    const { join } = await import("node:path");
    const { JsonFileTaskStore } = await import("../store/taskStore.js");
    const dir = mkdtempSync(join(tmpdir(), "old-store-"));
    try {
      const old = {
        ...task,
        status: "completed",
        plan: { openingLine: "안녕하세요, 김민수님을 대신해 전화드린 AI 비서입니다.", steps: ["a"], questionsToAsk: ["q"], approvalPoints: [], fallback: "f" },
      };
      const file = join(dir, "tasks.json");
      writeFileSync(file, JSON.stringify([old]));
      const store = await JsonFileTaskStore.open(file);
      const loaded = store.get("t-1")!;
      expect(loaded).toMatchObject({ id: "t-1", goal: task.goal });
      expect(loaded.promptTags).toBeUndefined();
      expect(loaded.openingLineReplaced).toBeUndefined();
      expect(loaded.plan!.doneWhen).toBeUndefined();
      const text = buildAgentInstructions(set, loaded, AT);
      expect(text).not.toContain("\n# Done when\n");
      expect(text.endsWith(CALL_SAFETY)).toBe(true);
      expect(publicTask(loaded)).toEqual(old);
      const model = new Fixed({ result: "success", summary: "됐어요", keyFacts: [], followUps: [] });
      await brainWith("summarize", model).summarize(loaded);
      expect(JSON.parse(model.users[0]!).doneWhen).toEqual([]);
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });
});
