import { PURPOSE_CHARS, maskRecordText } from "./mask.js";
import { OPTIONAL_ACTIONS, REGISTRY, availableActions, isToolAction, parseStepArgs } from "./registry.js";
import { parseCategory, parseRisk } from "./risk.js";
import type { CategoryId, RiskLevel, StepArgs, ToolActionId } from "./types.js";

// SPEC-AGENT-001 REQ-002, REQ-003, REQ-004: gate ① of design.md §2.5.1, the same for a first plan and a replan.

export const MAX_STEPS = 8;
/** SPEC-WEB-001 REQ-002 (AC-002c): web.search steps per run, counting steps already processed. */
export const MAX_SEARCH_STEPS = 3;

export interface PlannedStep {
  action: ToolActionId;
  args: StepArgs;
  purpose: string;
  /** The model's proposal, null when missing or not R0..R3 (finalRisk reads it as R2). */
  proposedRisk: RiskLevel | null;
  category: CategoryId;
  /** Indexes in the run's numbering (after `processed` steps for a replan), each lower than the step's own. */
  dependsOn: number[];
  replanAfter: boolean;
  /** SPEC-WEB-001 AC-004f: a failed optional web.search / web.read step lets the run go on. */
  optional?: boolean;
}

export type PlanCheck =
  | { ok: true; steps: PlannedStep[] }
  | { ok: false; code: "plan_invalid" | "plan_empty" | "plan_too_long"; reason: string };

export interface PlanCheckOptions {
  realCalls: boolean;
  /** Steps of the run already processed; a replan's steps are numbered after them and count toward MAX_STEPS. */
  processed?: number;
  /** A replan may drop every remaining step (design.md §2.5.1: summarizing). */
  allowEmpty?: boolean;
  /** web.search steps of the run already processed (SPEC-WEB-001 AC-012d). */
  processedSearches?: number;
}

const invalid = (reason: string): PlanCheck => ({ ok: false, code: "plan_invalid", reason });
const isRecord = (value: unknown): value is Record<string, unknown> => typeof value === "object" && value !== null && !Array.isArray(value);

/** Checks the model's plan JSON; the reason names a field, never model text (REQ-015). */
export function checkPlan(raw: unknown, options: PlanCheckOptions): PlanCheck {
  const processed = options.processed ?? 0;
  if (!isRecord(raw) || !Array.isArray(raw.steps)) return invalid("steps");
  const rawSteps: unknown[] = raw.steps;
  if (rawSteps.length === 0 && !options.allowEmpty) return { ok: false, code: "plan_empty", reason: "steps" };
  if (processed + rawSteps.length > MAX_STEPS) return { ok: false, code: "plan_too_long", reason: "steps" };

  const allowed = availableActions(options.realCalls);
  const steps: PlannedStep[] = [];
  for (const [i, step] of rawSteps.entries()) {
    const at = `steps[${i}]`;
    if (!isRecord(step)) return invalid(at);
    const { action } = step;
    if (!isToolAction(action) || !allowed.includes(action)) return invalid(`${at}.action`);
    const args = parseStepArgs(action, step.args);
    if (!args.ok) return invalid(`${at}.args`);
    if (typeof step.purpose !== "string" || step.purpose.trim() === "") return invalid(`${at}.purpose`);
    const category = parseCategory(step.category);
    if (category === null) return invalid(`${at}.category`);
    if (step.replanAfter !== undefined && typeof step.replanAfter !== "boolean") return invalid(`${at}.replanAfter`);
    if (step.optional !== undefined && (typeof step.optional !== "boolean" || !OPTIONAL_ACTIONS.includes(action))) return invalid(`${at}.optional`);

    const own = processed + i;
    const dependsOn = step.dependsOn ?? [];
    if (!Array.isArray(dependsOn) || !dependsOn.every((d) => Number.isInteger(d) && d >= 0 && d < own)) {
      return invalid(`${at}.dependsOn`);
    }
    steps.push({
      action,
      args: args.args,
      purpose: maskRecordText(step.purpose.trim(), PURPOSE_CHARS),
      proposedRisk: parseRisk(step.risk),
      category,
      dependsOn: [...new Set(dependsOn as number[])],
      replanAfter: step.replanAfter === true,
      ...(step.optional === true && { optional: true }),
    });
  }
  const searches = (options.processedSearches ?? 0) + steps.filter((step) => step.action === "web.search").length;
  if (searches > MAX_SEARCH_STEPS) return { ok: false, code: "plan_too_long", reason: "web.search" };
  return { ok: true, steps };
}

/** The site an allowlist web step targets, for the allowlist gate; read steps (sitePolicy "open") give null (AC-001b). */
export function stepSite(step: Pick<PlannedStep, "action" | "args">): string | null {
  return REGISTRY[step.action].sitePolicy === "allowlist" && typeof step.args.site === "string" ? step.args.site : null;
}
