import { sanitizeApprovalComment } from "./approvalComment.js";
import type { ApprovalDetails, ApprovalKind } from "./types.js";

export const APPROVAL_KINDS: readonly ApprovalKind[] = ["payment", "fee", "contract", "booking_confirm", "personal_info", "other"];

const MAX_AMOUNT = 100_000_000;
const MAX_OPTIONS = 3;
const MAX_OPTION_CHARS = 30;
/** A match is rejected when the character right before it continues a number (design.md §4.3 (1)). */
const NUMBER_BEFORE = /[0-9,.만천백억]/;

/** The written forms of an amount this rule recognizes: digits, three-digit commas, and 만/천 forms. */
function amountForms(n: number): string[] {
  const forms = [String(n), n.toLocaleString("en-US")];
  if (n % 10000 === 0) forms.push(`${n / 10000}만`);
  else if (n % 1000 === 0 && n >= 10000) forms.push(`${Math.floor(n / 10000)}만${(n % 10000) / 1000}천`);
  if (n < 10000 && n % 1000 === 0) forms.push(`${n / 1000}천`);
  return [...new Set(forms)];
}

// @MX:NOTE: [AUTO] Builds the candidate forms and looks for them; it never parses the question (that is the model's job).
// Missing an amount only hides the chip; a wrong amount would show a wrong limit, so the rule errs toward missing.
/** True when `n` is written in the question as an amount in won (design.md §4.3 boundary rules). */
export function amountAppearsIn(question: string, n: number): boolean {
  const text = question.replace(/\s/g, "");
  for (const form of amountForms(n)) {
    let from = 0;
    for (;;) {
      const at = text.indexOf(form, from);
      if (at === -1) break;
      from = at + 1;
      const before = at > 0 ? text[at - 1]! : "";
      const after = text.slice(at + form.length);
      if (before && NUMBER_BEFORE.test(before)) continue;
      if (after.startsWith("원") || after.slice(0, 3).toLowerCase() === "won") return true;
    }
  }
  return false;
}

/**
 * SPEC-SRV-001 REQ-015: each detail is checked on its own; a bad one is dropped without touching the others.
 * The same check runs for every provider (live model and simulator).
 */
export function checkApprovalDetails(question: string, raw: { kind?: unknown; amountWon?: unknown; options?: unknown }): ApprovalDetails {
  const details: ApprovalDetails = {};
  if (typeof raw.kind === "string" && (APPROVAL_KINDS as readonly string[]).includes(raw.kind)) details.kind = raw.kind as ApprovalKind;
  const amount = raw.amountWon;
  if (typeof amount === "number" && Number.isInteger(amount) && amount >= 1 && amount < MAX_AMOUNT && amountAppearsIn(question, amount)) {
    details.amountWon = amount;
  }
  if (Array.isArray(raw.options)) {
    const options = raw.options
      .filter((option): option is string => typeof option === "string")
      .map((option) => sanitizeApprovalComment(option)?.trim() ?? "")
      .filter((option) => option.length > 0 && [...option].length <= MAX_OPTION_CHARS)
      .slice(0, MAX_OPTIONS);
    if (options.length > 0) details.options = options;
  }
  return details;
}
