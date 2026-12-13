import { createHash } from "node:crypto";
import { dialableNumberSpans } from "../domain/intake.js";
import { normalizeSite } from "./allowlist.js";
import { maxRisk, strongerCategory } from "./risk.js";
import { sourceKey } from "./web/url.js";
import type { ApprovedFingerprints, ApprovedLevel, ArgValue, CategoryId, RiskLevel, StepArgs, ToolActionId } from "./types.js";

// SPEC-AGENT-001 REQ-008, design.md §2.4: what the user confirmed is an ordered list of step fingerprints.
// A replan may only run without a new confirmation when its steps are an ordered subsequence of the unprocessed part.

/** Dialable numbers to E.164, so "010-1234-5678" and "01012345678" are one value. */
function normalizeNumbers(text: string): string {
  let out = "";
  let last = 0;
  for (const span of dialableNumberSpans(text)) {
    out += text.slice(last, span.start) + span.e164;
    last = span.end;
  }
  return out + text.slice(last);
}

function normalizeValue(key: string, value: ArgValue): ArgValue {
  if (typeof value === "number") return Math.round(value);
  if (typeof value === "boolean") return value;
  if (Array.isArray(value)) return value.map((item) => normalizeValue(key, item) as string);
  if (key === "site") return normalizeSite(value) ?? value.trim().toLowerCase();
  // SPEC-WEB-001 design.md §2.2: a URL is compared by its source key (query order and values kept).
  if (key === "url") return sourceKey(value.trim()) ?? value.trim();
  return normalizeNumbers(value.normalize("NFC")).replace(/\s+/g, " ").trim().toLowerCase();
}

/** Spacing, letter case and number formatting do not change what a step does (AC-008b). Keys sorted. */
export function normalizeArgs(args: StepArgs): StepArgs {
  const out: StepArgs = {};
  for (const key of Object.keys(args).sort()) {
    const value = args[key];
    if (value !== undefined) out[key] = normalizeValue(key, value);
  }
  return out;
}

/**
 * sha256(tool \n canonical args \n replanAfter [\n optional]). phone.call's number source lives in args, so it is
 * covered. `optional` is appended only when true, so every fingerprint from before SPEC-WEB-001 stays the same.
 */
export function stepFingerprint(step: { tool: ToolActionId; args: StepArgs; replanAfter?: boolean; optional?: boolean }): string {
  const body = `${step.tool}\n${JSON.stringify(normalizeArgs(step.args))}\n${step.replanAfter ? "1" : "0"}${step.optional ? "\noptional" : ""}`;
  return createHash("sha256").update(body).digest("hex");
}

export interface FingerprintedStep {
  fingerprint: string;
  risk: RiskLevel;
  category: CategoryId;
}

const levelOf = (step: FingerprintedStep): ApprovedLevel => ({ risk: step.risk, category: step.category });

/** At plan approval, or at the R0-only auto start (REQ-006). */
export function approveSteps(steps: FingerprintedStep[], approvedBy: ApprovedFingerprints["approvedBy"]): ApprovedFingerprints {
  return { list: steps.map((step) => step.fingerprint), levels: steps.map(levelOf), usedUpTo: 0, approvedBy, declined: [] };
}

/**
 * A step at `position` was processed (done, failed, skipped, rejected, expired or handed off): usedUpTo moves to the
 * position after it and never back. A rejected or expired step's fingerprint is kept in `declined`.
 */
export function markProcessed(state: ApprovedFingerprints, position: number, options: { declined?: boolean } = {}): ApprovedFingerprints {
  const fingerprint = state.list[position];
  return {
    ...state,
    usedUpTo: Math.max(state.usedUpTo, position + 1),
    declined: options.declined && fingerprint !== undefined ? [...state.declined, fingerprint] : state.declined,
  };
}

export type ReplanMatch =
  | { within: true; levels: ApprovedLevel[] }
  | { within: false; changed: number[]; previouslyDeclined: number[] };

// @MX:ANCHOR: [AUTO] The fingerprint gate (⑤) of every replan: decides whether new steps run without the user.
// @MX:REASON: A looser match lets tool output (prompt injection) add, reorder, repeat or escalate steps silently.
// @MX:SPEC: SPEC-AGENT-001 REQ-008
export function matchReplan(state: ApprovedFingerprints, next: FingerprintedStep[]): ReplanMatch {
  const open = state.list.slice(state.usedUpTo);
  const openLevels = state.levels.slice(state.usedUpTo);
  const changed: number[] = [];
  const levels: ApprovedLevel[] = [];
  let cursor = 0;
  next.forEach((step, i) => {
    // Earliest match keeps the most room for the remaining steps, so greedy finds a subsequence when one exists.
    const j = open.indexOf(step.fingerprint, cursor);
    if (j === -1) {
      changed.push(i);
      levels.push(levelOf(step));
      return;
    }
    cursor = j + 1;
    const approved = openLevels[j]!;
    if (maxRisk(step.risk, approved.risk) !== approved.risk) changed.push(i); // risk went up
    // Audit 3 M-1: a matched step never becomes weaker than what the user confirmed.
    levels.push({ risk: maxRisk(step.risk, approved.risk), category: strongerCategory(approved.category, step.category) });
  });
  if (changed.length === 0) return { within: true, levels };
  const previouslyDeclined = next.flatMap((step, i) => (state.declined.includes(step.fingerprint) ? [i] : []));
  return { within: false, changed, previouslyDeclined };
}

/**
 * An accepted replan (gate passed, or the user confirmed it again): list := processed prefix + new steps,
 * usedUpTo unchanged. `next` carries the levels that will apply (after M-1 strengthening).
 */
export function acceptReplan(
  state: ApprovedFingerprints,
  next: FingerprintedStep[],
  approvedBy: ApprovedFingerprints["approvedBy"] = state.approvedBy,
): ApprovedFingerprints {
  return {
    ...state,
    list: [...state.list.slice(0, state.usedUpTo), ...next.map((step) => step.fingerprint)],
    levels: [...state.levels.slice(0, state.usedUpTo), ...next.map(levelOf)],
    approvedBy,
  };
}

/** Audit 3 M-2: steps := processed steps + new steps, renumbered from 0, so list position = index. */
export function rewriteSteps<T extends { index: number }>(processed: readonly T[], next: readonly T[]): T[] {
  return [...processed, ...next].map((step, index) => ({ ...step, index }));
}
