import { RoutineScheduleBody } from "../routines/schedule.js";
import { maskPhoneNumbers } from "./intake.js";
import type { NextAction, NextActionKind, OutcomeResult } from "./types.js";

export const NEXT_ACTION_KINDS: readonly NextActionKind[] = [
  "add_calendar",
  "call_again",
  "call_again_changed",
  "set_reminder",
  "share_result",
  "open_map",
];

const MAX_ACTIONS = 3;
const LABEL_MAX = 24;
const TITLE_MAX = 40;

const codePoints = (text: string) => Array.from(text).length;

/** A trimmed, phone-masked string of 1..max code points, or undefined. */
function shortText(value: unknown, max: number): string | undefined {
  if (typeof value !== "string") return undefined;
  const text = value.trim();
  if (text.length === 0 || codePoints(text) > max) return undefined;
  return maskPhoneNumbers(text);
}

export interface NextActionContext {
  result: OutcomeResult;
  hasAppointment: boolean;
  followUpCount: number;
}

// @MX:NOTE: [AUTO] The model picks the next steps (AI first, 12 §1.2); this only checks their form, item by item,
// so a bad item never fails the summary. Same lenient pattern as confirmedAppointment in aiBrain.ts.
// @MX:SPEC: SPEC-CHAT-003 REQ-019
/** The usable next actions from the model's raw value; undefined when none is left (the field is then omitted). */
export function sanitizeNextActions(raw: unknown, context: NextActionContext): NextAction[] | undefined {
  if (!Array.isArray(raw)) return undefined;
  const out: NextAction[] = [];
  for (const item of raw) {
    if (out.length === MAX_ACTIONS) break;
    if (typeof item !== "object" || item === null || Array.isArray(item)) continue;
    const candidate = item as Record<string, unknown>;
    const kind = NEXT_ACTION_KINDS.find((k) => k === candidate.kind);
    if (kind === undefined) continue;
    if (kind === "add_calendar" && (!context.hasAppointment || context.result === "failed")) continue;
    if (kind === "share_result" && context.result === "failed") continue;
    const label = shortText(candidate.label, LABEL_MAX);
    if (label === undefined) continue;
    const action: NextAction = { kind, label };
    const followUp = candidate.followUp;
    if (typeof followUp === "number" && Number.isInteger(followUp) && followUp >= 0 && followUp < context.followUpCount) {
      action.followUp = followUp;
    }
    if (kind === "set_reminder") {
      const reminder = candidate.reminder;
      if (typeof reminder !== "object" || reminder === null) continue;
      const fields = reminder as Record<string, unknown>;
      const title = shortText(fields.title, TITLE_MAX);
      if (title === undefined) continue;
      // Owner web review 2026-12-03: a reminder routine always repeats (daily/weekly/monthly); without a schedule
      // that passes the routine check the item would open a default daily form for a one-time note, so it goes.
      const schedule = RoutineScheduleBody.safeParse(fields.schedule);
      if (!schedule.success) continue;
      action.reminder = { title, schedule: schedule.data };
    }
    out.push(action);
  }
  return out.length > 0 ? out : undefined;
}
