import { type AllowlistEntry, checkSite } from "./allowlist.js";
import { matchReplan, stepFingerprint } from "./fingerprint.js";
import { type PlannedStep, checkPlan, stepSite } from "./planCheck.js";
import { finalRisk, isForbiddenCategory, refusalMessage } from "./risk.js";
import type { ApprovedFingerprints, RefusalCode, RiskLevel, RiskReason, StepArgs } from "./types.js";

// SPEC-AGENT-001 REQ-008 and design.md §2.5.1: one gate order for a first plan and for every replan.
// ① plan check → ② category (forbidden refuses, identity verification becomes a hand-off slot) → ③ allowlist and
// per-site actions → ④ final risk → ⑤ fingerprints (replan only). An earlier gate stops the later ones, so a forbidden
// step never reaches a confirmation card just because it is also outside the approved plan.

export interface GateContext {
  realCalls: boolean;
  allowlist: readonly AllowlistEntry[];
  language?: "ko" | "en";
  /** Present for a replan: steps already processed and the fingerprints the user (or the R0 auto start) confirmed. */
  replan?: { processed: number; approved: ApprovedFingerprints; processedSearches?: number };
  /**
   * SPEC-WEB-001 design.md §2.2 (AC-008b, AC-012f): the run's source set applied before fingerprints. Returns the
   * step's args with a web.read placeholder replaced by its URL, or null when the URL (or a web.search site) is not a
   * source of the run. Without it, args are used as written (AGENT-001 callers and tests).
   */
  sources?: (step: PlannedStep) => StepArgs | null;
}

export interface GatedStep extends PlannedStep {
  risk: RiskLevel;
  riskReasons: RiskReason[];
  /** Identity verification: the user does this step; the run stops before it (REQ-010). */
  handoff: boolean;
  fingerprint: string;
  /** Replan only: outside the approved fingerprints (new, reordered, repeated or riskier). */
  changed: boolean;
  /** Replan only: the user declined this step before (design.md §2.4). */
  previouslyDeclined: boolean;
}

export type GateOutcome =
  | { status: "failed"; failureCode: "plan_invalid" | "plan_empty" | "plan_too_long" | "url_not_sourced" }
  | { status: "refused"; refusal: { category: RefusalCode; message: string }; stepIndex: number }
  | { status: "summarizing" }
  | { status: "running"; steps: GatedStep[]; approvedBy?: "auto_r0"; autoReadOnly?: true }
  | { status: "awaiting_plan_approval"; steps: GatedStep[] };

// @MX:ANCHOR: [AUTO] The deterministic gate order for first plans and replans (REQ-008, audit 2 N-1, audit 3 M-3).
// @MX:REASON: Reordering the gates lets a forbidden or off-allowlist step reach the user as an ordinary confirmation.
// @MX:SPEC: SPEC-AGENT-001 REQ-008
export function gatePlan(raw: unknown, ctx: GateContext): GateOutcome {
  const language = ctx.language ?? "ko";
  const refuse = (category: RefusalCode, stepIndex: number): GateOutcome => ({
    status: "refused",
    refusal: { category, message: refusalMessage(category, language) },
    stepIndex,
  });

  // ① plan check
  const checked = checkPlan(raw, {
    realCalls: ctx.realCalls,
    processed: ctx.replan?.processed ?? 0,
    allowEmpty: ctx.replan !== undefined,
    processedSearches: ctx.replan?.processedSearches ?? 0,
  });
  if (!checked.ok) return { status: "failed", failureCode: checked.code };
  if (checked.steps.length === 0) return { status: "summarizing" };
  // ① (SPEC-WEB-001) sources: placeholders become their URLs before any fingerprint is computed.
  if (ctx.sources !== undefined) {
    for (const step of checked.steps) {
      const args = ctx.sources(step);
      if (args === null) return { status: "failed", failureCode: "url_not_sourced" };
      step.args = args;
    }
  }

  // ② category
  const forbidden = checked.steps.findIndex((step) => isForbiddenCategory(step.category));
  if (forbidden !== -1) return refuse(checked.steps[forbidden]!.category, forbidden);

  // ③ allowlist and per-site actions
  for (const [i, step] of checked.steps.entries()) {
    const site = stepSite(step);
    if (site === null) continue;
    const result = checkSite(ctx.allowlist, site, step.action);
    if (!result.ok) return refuse(result.code, i);
  }

  // ④ final risk
  const steps: GatedStep[] = checked.steps.map((step) => {
    const decision = finalRisk({ action: step.action, args: step.args, proposedRisk: step.proposedRisk });
    return {
      ...step,
      risk: decision.risk,
      riskReasons: decision.riskReasons,
      handoff: step.category === "identity_verification",
      fingerprint: stepFingerprint({ tool: step.action, args: step.args, replanAfter: step.replanAfter, optional: step.optional }),
      changed: false,
      previouslyDeclined: false,
    };
  });

  if (ctx.replan === undefined) {
    return steps.every((step) => step.risk === "R0")
      ? { status: "running", steps, approvedBy: "auto_r0" }
      : { status: "awaiting_plan_approval", steps };
  }

  // ⑤ fingerprints
  const match = matchReplan(ctx.replan.approved, steps);
  if (match.within) {
    return {
      status: "running",
      steps: steps.map((step, i) => {
        const level = match.levels[i]!;
        return { ...step, risk: level.risk, category: level.category, handoff: level.category === "identity_verification" };
      }),
    };
  }
  const auto = autoReadOnly(ctx.replan.approved, steps);
  if (auto !== null) return { status: "running", steps: auto, autoReadOnly: true };
  return {
    status: "awaiting_plan_approval",
    steps: steps.map((step, i) => ({
      ...step,
      changed: match.changed.includes(i),
      previouslyDeclined: match.previouslyDeclined.includes(i),
    })),
  };
}

/** A step the replan may add without the user: a final-R0 web.search or web.read of the general category. */
const isAutoRead = (step: GatedStep) => step.risk === "R0" && step.category === "general" && (step.action === "web.search" || step.action === "web.read");

// @MX:WARN: [AUTO] The only path where a replan adds steps the user never confirmed (SPEC-WEB-001 REQ-012, OD-3).
// @MX:REASON: Widening isAutoRead (another action, R1+, another category) would let page text add work silently.
// @MX:SPEC: SPEC-WEB-001 REQ-012
/**
 * design.md §5.2: when the fingerprint match fails, drop the new R0 read steps and match the rest. If that rest is an
 * ordered subsequence of the open approved list with no risk going up, the replan runs as is; limits were already
 * checked in ①, sources and queries are checked again right before each step runs.
 */
function autoReadOnly(approved: ApprovedFingerprints, steps: GatedStep[]): GatedStep[] | null {
  const kept = steps.filter((step) => !isAutoRead(step));
  const match = matchReplan(approved, kept);
  if (!match.within) return null;
  let k = 0;
  return steps.map((step) => {
    if (isAutoRead(step)) return step;
    const level = match.levels[k++]!;
    return { ...step, risk: level.risk, category: level.category, handoff: level.category === "identity_verification" };
  });
}
