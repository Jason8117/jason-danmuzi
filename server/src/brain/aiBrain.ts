import { z } from "zod";
import { SEOUL_TIMEZONE, seoulIso } from "../domain/seoulTime.js";
import type { Appointment, CallOutcome, CallPlan, CallTask, CallTaskInput, IntakeContent, Language } from "../domain/types.js";
import { HeuristicBrain } from "./heuristicBrain.js";
import type { ModelRouter } from "./models/router.js";
import type { ModelLogger } from "./models/types.js";
import { INTAKE_SYSTEM_PROMPT, PLAN_SYSTEM_PROMPT, SUMMARY_SYSTEM_PROMPT } from "./prompts.js";
import type { CallBrain } from "./types.js";

const PlanSchema = z.object({
  openingLine: z.string().min(1),
  steps: z.array(z.string()).max(8),
  questionsToAsk: z.array(z.string()).max(8),
  approvalPoints: z.array(z.string()).max(5),
  fallback: z.string(),
});

/** A list the model may omit or send as null when it has nothing to report; both mean "none". */
const OptionalList = z
  .array(z.string())
  .nullish()
  .transform((items) => items ?? []);

// @MX:NOTE: [AUTO] Lenient only where the meaning is unambiguous: missing/null lists become [] and unknown keys
// are stripped. `result` stays strict (no casing or synonym mapping) so nothing unvalidated becomes "success".
const OutcomeSchema = z.object({
  result: z.enum(["success", "partial", "failed"]),
  summary: z.string(),
  keyFacts: OptionalList,
  followUps: OptionalList,
  // Unknown on purpose: a malformed appointment must not fail the whole outcome (SPEC-FOLLOWUP-001 REQ-002).
  appointment: z.unknown().optional(),
});

/** Time zone the summary prompt resolves relative dates in (SPEC-FOLLOWUP-001 REQ-003). */
export const SUMMARY_TIMEZONE = SEOUL_TIMEZONE;

const HOUR_MS = 60 * 60 * 1000;
const DAY_MS = 24 * HOUR_MS;
const TITLE_MAX_CODE_POINTS = 80;
/** ISO 8601 date-time that names its offset; a local time without `Z`/`±hh:mm` is ambiguous and rejected. */
export const ZONED_DATE_TIME = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:\d{2})$/;

export function zonedTime(value: unknown): number | undefined {
  if (typeof value !== "string" || !ZONED_DATE_TIME.test(value)) return undefined;
  const time = Date.parse(value);
  return Number.isNaN(time) ? undefined : time;
}

// @MX:NOTE: [AUTO] REQ-002 (b)-(e) of SPEC-FOLLOWUP-001: keep the appointment only when every check holds; otherwise
// return undefined so the caller drops just this field. No log line: a bad appointment is not an LLM failure.
function confirmedAppointment(raw: unknown, referenceTime: number, targetName: string): Appointment | undefined {
  if (typeof raw !== "object" || raw === null || Array.isArray(raw)) return undefined;
  const candidate = raw as Record<string, unknown>;
  const startsAt = zonedTime(candidate.startsAt);
  if (startsAt === undefined) return undefined;
  if (startsAt < referenceTime - DAY_MS || startsAt > referenceTime + 366 * DAY_MS) return undefined;

  const hasEnd = candidate.endsAt !== undefined && candidate.endsAt !== null;
  if (hasEnd) {
    const endsAt = zonedTime(candidate.endsAt);
    if (endsAt === undefined || endsAt <= startsAt || endsAt - startsAt > DAY_MS) return undefined;
  }

  if (candidate.title !== undefined && candidate.title !== null && typeof candidate.title !== "string") return undefined;
  const trimmed = Array.from(((candidate.title as string | null | undefined) ?? "").trim())
    .slice(0, TITLE_MAX_CODE_POINTS)
    .join("");
  return {
    title: trimmed || `${targetName} 일정`,
    startsAt: candidate.startsAt as string,
    ...(hasEnd && { endsAt: candidate.endsAt as string }),
  };
}

// The intake draft has no phone number field: the LLM never receives one and is never asked for one (SPEC-INTAKE-001 REQ-007 (b)).
const IntakeSchema = z.object({
  targetName: z
    .string()
    .max(80)
    .nullish()
    .transform((value) => value ?? null),
  goal: z.string().min(1).max(1000),
  conditions: z
    .array(z.string().min(1).max(200))
    .max(5)
    .nullish()
    .transform((items) => items ?? []),
  context: z
    .string()
    .max(1000)
    .nullish()
    .transform((value) => value ?? null),
  // Lenient on purpose: a bad search term must not send the whole intake to the heuristic (SPEC-PLACE-001 D10).
  placeQuery: z.string().max(100).optional().catch(undefined),
});

export interface AiBrainOptions {
  /** "openai" only for the OpenAiBrain facade; the container's brain is "ai". */
  name?: "ai" | "openai";
  /** Injectable clock for the `now` the prompts carry (SPEC-SRV-001 REQ-007). */
  clock?: () => Date;
}

/**
 * The CallBrain on top of the model layer. Any failure of every provider degrades to the heuristic brain instead of
 * failing the task; the router logs the fallback by category and the heuristic outcome carries `source: "heuristic"`.
 */
export class AiBrain implements CallBrain {
  readonly name: "ai" | "openai";
  protected readonly fallback = new HeuristicBrain();
  protected readonly clock: () => Date;

  constructor(
    protected readonly router: ModelRouter,
    protected readonly log: ModelLogger,
    options: AiBrainOptions = {},
  ) {
    this.name = options.name ?? "ai";
    this.clock = options.clock ?? (() => new Date());
  }

  /**
   * Sends the text exactly as given; the caller (CallService) masks numbers first and post-processes the answer,
   * so the validated values are returned unchanged (SPEC-INTAKE-001 REQ-008). No task id: none exists yet.
   */
  async draftIntake(maskedText: string, language: Language): Promise<IntakeContent> {
    const user = JSON.stringify({ language, request: maskedText, now: seoulIso(this.clock()), timezone: SEOUL_TIMEZONE });
    const answer = await this.router.run("intake", { system: INTAKE_SYSTEM_PROMPT, user }, IntakeSchema);
    if (!answer.ok) return this.fallback.draftIntake(maskedText, language);
    const { placeQuery, ...rest } = answer.value;
    return { ...rest, ...(placeQuery !== undefined && { placeQuery }), source: "llm" };
  }

  async createPlan(input: CallTaskInput): Promise<CallPlan> {
    const user = JSON.stringify({
      language: input.language,
      requesterName: input.requesterName,
      calleeName: input.targetName,
      goal: input.goal,
      conditions: input.conditions ?? [],
      shareableInfo: input.context ?? "",
      now: seoulIso(this.clock()),
      timezone: SEOUL_TIMEZONE,
    });
    const answer = await this.router.run("plan", { system: PLAN_SYSTEM_PROMPT, user }, PlanSchema);
    return answer.ok ? answer.value : this.fallback.createPlan(input);
  }

  async summarize(task: CallTask): Promise<CallOutcome> {
    const referenceTime = Date.parse(task.endedAt ?? "") || Date.now();
    const user = JSON.stringify({
      language: task.language,
      referenceTime: new Date(referenceTime).toISOString(),
      timezone: SUMMARY_TIMEZONE,
      goal: task.goal,
      approvals: task.approvals.map((a) => ({
        question: a.question,
        status: a.status,
        userComment: a.userComment,
      })),
      transcript: task.transcript.map((t) => `${t.speaker}: ${t.text}`),
    });
    const answer = await this.router.run("summarize", { system: SUMMARY_SYSTEM_PROMPT, user }, OutcomeSchema, { taskId: task.id });
    if (!answer.ok) return this.fallback.summarize(task);
    const { appointment: raw, ...rest } = answer.value;
    const appointment = rest.result === "failed" ? undefined : confirmedAppointment(raw, referenceTime, task.targetName);
    return { ...rest, source: "llm", ...(appointment && { appointment }) };
  }
}
