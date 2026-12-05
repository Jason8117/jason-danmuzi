import { unexpiredBusyTimes } from "../domain/busyTimes.js";
import { seoulTodayLine } from "../domain/seoulTime.js";
export { GUIDANCE_FRAME } from "../domain/guidance.js";
import type { CallTask, CallTaskInput, Language } from "../domain/types.js";
import { callSafetyBlock, fill, type PromptId, type PromptSet } from "./promptFiles.js";
import type { JsonPromptId } from "./promptSafety.js";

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

/** The call agent's instructions. `now` feeds the Today line (SPEC-SRV-001 REQ-007). */
export function buildAgentInstructions(set: PromptSet, task: CallTask, now: Date = new Date()): string {
  const plan = task.plan;
  const person = task.targetKind === "person";
  const list = (items: string[] | undefined) =>
    items && items.length ? items.map((s) => `- ${s}`).join("\n") : "- (none)";

  const tuning = [fill(set.get("call-agent"), { requesterName: task.requesterName, languageName: LANGUAGE_NAME[task.language] })];
  if (person) tuning.push(fill(set.get("call-person"), { requesterName: task.requesterName }));

  const information = `${task.context?.trim() || "(only the requester's name)"}${task.callbackNumber ? `\nCallback number: ${task.callbackNumber}` : ""}`;
  const data = [
    `# Today\n${seoulTodayLine(now)}`,
    `# Who you are calling\n${task.targetName}`,
    `# Goal\n${task.goal}`,
    ...(task.conditions?.length ? [`# Conditions\n${list(task.conditions)}`] : []),
    `# Approval points\n${list(plan?.approvalPoints)}`,
    ...unavailableSection(task, now),
    `# Information you may share\n${information}`,
    [
      "# Plan",
      `Opening line: ${plan?.openingLine ?? openingLine(set, task)}`,
      "Steps:",
      list(plan?.steps),
      "Questions to ask:",
      list(plan?.questionsToAsk),
      `Fallback if the goal cannot be met: ${plan?.fallback ?? "Collect the reason and any alternative, then end politely."}`,
    ].join("\n"),
  ];

  return [...tuning, ...data, callSafetyBlock(person)].join("\n\n");
}
