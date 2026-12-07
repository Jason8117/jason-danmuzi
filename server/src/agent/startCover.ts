import { decidePhoneSource, sourceLabel } from "./numberSource.js";
import type { RunStep, StartPreview } from "./types.js";

// SPEC-AGENT-001 REQ-006 (owner review 1, 2026-12-06, OD-2 revision): an R2 step whose whole content the plan card
// shows is approved by [시작] itself. The card shows exactly what the step will send; the server runs it without a
// second confirm only while the step's fingerprint is the one approved at [시작] (runService). R3 never: money and
// commitments keep their button confirm right before the step (D-7).

/** Whether the plan card can show this step's whole content, so that [시작] approves it (pure, deterministic). */
export function startCovers(step: RunStep, steps: readonly RunStep[]): boolean {
  if (step.risk !== "R2" || step.category !== "general" || step.status !== "pending") return false;
  // A step that changed in a replan, or one the user declined before, is asked right before it runs.
  if (step.changed === true || step.previouslyDeclined === true) return false;
  // A step that relies on a replanAfter read has content decided after that read ("읽은 뒤 정함").
  if ((step.dependsOn ?? []).some((index) => steps[index]?.replanAfter === true)) return false;
  // A call needs its number on the card: only a number from the request text is known before the run.
  if (step.tool === "phone.call" && step.args.numberSource !== "request") return false;
  return true;
}

const str = (value: unknown): string => (typeof value === "string" ? value : "");

/** Who or where a covered step reaches, as the plan card's line above the full content. */
function startTo(step: RunStep, language: "ko" | "en"): string {
  const a = step.args;
  const ko = language === "ko";
  switch (step.tool) {
    case "message.send":
      return ko ? `${str(a.recipient)}에게` : `To ${str(a.recipient)}`;
    case "phone.call":
      return ko ? `${str(a.target)}에 전화` : `Call ${str(a.target)}`;
    case "web.submit":
      return ko ? `${str(a.site)}의 '${str(a.form)}' 양식` : `'${str(a.form)}' on ${str(a.site)}`;
    default:
      return step.purpose;
  }
}

/** What the plan card shows for a covered step: who it reaches and the same full preview as the step confirm. */
export function startPreview(step: RunStep, preview: string, requestNumbers: readonly string[], language: "ko" | "en"): StartPreview | undefined {
  const to = startTo(step, language);
  if (step.tool !== "phone.call") return { to, preview };
  const decision = decidePhoneSource(step.args, requestNumbers);
  if (decision.kind !== "number") return undefined;
  return { to, preview, number: decision.number, sourceLabel: sourceLabel({ source: "request" }, language) };
}
