import { unexpiredBusyTimes } from "../domain/busyTimes.js";
import { seoulTodayLine } from "../domain/seoulTime.js";
export { GUIDANCE_FRAME } from "../domain/guidance.js";
import type { CallTask, CallTaskInput, Language } from "../domain/types.js";
import { callSafetyBlock, fill, type PromptId, type PromptSet } from "./promptFiles.js";
import { hasAiDisclosure } from "../domain/aiDisclosure.js";
import { normalizeDataValue, type JsonPromptId } from "./promptSafety.js";

// SPEC-PROMPT-001 (design.md §3.1): every instruction is ① tuning body → ② data sections (call only) → ③ fixed contract
// → ④ fixed safety block, the last always a constant from promptSafety.ts.

/** The opening line from the opening-* file for the call's target kind and language (SPEC-SCHED-001 REQ-012). */
export function openingLine(
  set: PromptSet,
  input: Pick<CallTaskInput, "requesterName" | "language" | "targetKind">,
): string {
  const kind = input.targetKind === "person" ? "person" : "business";
  const id = `opening-${kind}-${input.language === "ko" ? "ko" : "en"}` as PromptId;
  return fill(set.get(id), { requesterName: input.requesterName });
}

/** A JSON prompt exactly as the model receives it. */
export function composeSystemPrompt(set: PromptSet, id: JsonPromptId): string {
  return set.system(id);
}

const LANGUAGE_NAME: Record<Language, string> = { ko: "Korean", en: "English" };

const SEOUL_MS = 9 * 3600_000;
const WEEKDAYS = ["일", "월", "화", "수", "목", "금", "토"];
const two = (n: number) => String(n).padStart(2, "0");

/** "12월 5일(토) 14:00~15:00" in Seoul time; an end at the next midnight reads 24:00. */
function seoulRangeLine(start: string, end: string): string {
  const s = new Date(Date.parse(start) + SEOUL_MS);
  const e = new Date(Date.parse(end) + SEOUL_MS);
  const sameDayMidnight =
    e.getUTCHours() === 0 && e.getUTCMinutes() === 0 && e.getTime() - s.getTime() <= 24 * 3600_000 && e.getUTCDate() !== s.getUTCDate();
  const endClock = sameDayMidnight ? "24:00" : `${two(e.getUTCHours())}:${two(e.getUTCMinutes())}`;
  const endDate = sameDayMidnight || e.getUTCDate() === s.getUTCDate() ? "" : `${e.getUTCMonth() + 1}월 ${e.getUTCDate()}일 `;
  return `- ${s.getUTCMonth() + 1}월 ${s.getUTCDate()}일(${WEEKDAYS[s.getUTCDay()]}) ${two(s.getUTCHours())}:${two(s.getUTCMinutes())}~${endDate}${endClock}`;
}

// @MX:NOTE: [AUTO] SPEC-INTG-001 REQ-020: times only, never a reason; ranges already over at [now] are left out and
// the whole section is absent when none is left, so a task without busy times keeps its instructions byte for byte.
function unavailableSection(task: CallTask, now: Date): string[] {
  const left = unexpiredBusyTimes(task.busyTimes ?? [], now);
  if (left.length === 0) return [];
  return [
    `# User is unavailable (Asia/Seoul)
${left.map(({ start, end }) => seoulRangeLine(start, end)).join("\n")}
Do not confirm a time that overlaps these ranges. Ask for another time. If no non-overlapping time is offered, ask the user with request_user_approval. Only say that the time is difficult; do not invent a reason.`,
  ];
}

export interface AgentInstructions {
  text: string;
  /** REQ-008: the plan's opening line did not disclose the AI and the opening-* file line was used instead. */
  openingLineReplaced: boolean;
}

// @MX:ANCHOR: [AUTO] The one place a live call's instructions are assembled (CallService, tests, eval call simulation).
// @MX:REASON: SPEC-PROMPT-001 REQ-006/008, OD-16 (A): the safety block is always last, data values cannot fake a
// section heading, and every path that set the opening line (model plan, late AI plan, app edit) meets the AI check here.
// @MX:SPEC: SPEC-PROMPT-001
/** The call agent's instructions and whether the opening line was replaced. `now` feeds the Today line. */
export function composeAgentInstructions(set: PromptSet, task: CallTask, now: Date = new Date()): AgentInstructions {
  const plan = task.plan;
  const person = task.targetKind === "person";
  const value = normalizeDataValue;
  const list = (items: string[] | undefined) =>
    items && items.length ? items.map((s) => `- ${value(s)}`).join("\n") : "- (none)";

  const tuning = [fill(set.get("call-agent"), { requesterName: task.requesterName, languageName: LANGUAGE_NAME[task.language] })];
  if (person) tuning.push(fill(set.get("call-person"), { requesterName: task.requesterName }));

  const planned = plan?.openingLine;
  const openingLineReplaced = planned !== undefined && !hasAiDisclosure(planned);
  const opening = planned !== undefined && !openingLineReplaced ? value(planned) : openingLine(set, task);

  const information = `${value(task.context?.trim() || "(only the requester's name)")}${task.callbackNumber ? `\nCallback number: ${value(task.callbackNumber)}` : ""}`;
  const data = [
    `# Today\n${seoulTodayLine(now)}`,
    `# Who you are calling\n${value(task.targetName)}`,
    `# Goal\n${value(task.goal)}`,
    ...(task.conditions?.length ? [`# Conditions\n${list(task.conditions)}`] : []),
    // REQ-011: only when the plan names done-when facts; rule plans and older plans have none.
    ...(plan?.doneWhen?.length ? [`# Done when\n${list(plan.doneWhen)}`] : []),
    `# Approval points\n${list(plan?.approvalPoints)}`,
    ...unavailableSection(task, now),
    `# Information you may share\n${information}`,
    [
      "# Plan",
      `Opening line: ${opening}`,
      "Steps:",
      list(plan?.steps),
      "Questions to ask:",
      list(plan?.questionsToAsk),
      `Fallback if the goal cannot be met: ${plan?.fallback !== undefined ? value(plan.fallback) : "Collect the reason and any alternative, then end politely."}`,
    ].join("\n"),
  ];

  return { text: [...tuning, ...data, callSafetyBlock(person)].join("\n\n"), openingLineReplaced };
}

/** The call agent's instructions as text (see composeAgentInstructions). */
export function buildAgentInstructions(set: PromptSet, task: CallTask, now: Date = new Date()): string {
  return composeAgentInstructions(set, task, now).text;
}

/** REQ-005: the tags of the files a call's instructions use, e.g. "call-agent@1#…" or "call-agent@1#…,call-person@1#…". */
export function callPromptTag(set: PromptSet, task: Pick<CallTask, "targetKind">): string {
  const tags = [set.get("call-agent").tag];
  if (task.targetKind === "person") tags.push(set.get("call-person").tag);
  return tags.join(",");
}
