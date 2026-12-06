import { sanitizeApprovalComment } from "./approvalComment.js";
import type { ApprovalDetails, ApprovalKind } from "./types.js";

export const APPROVAL_KINDS: readonly ApprovalKind[] = ["payment", "fee", "contract", "booking_confirm", "personal_info", "other"];

/**
 * SPEC-AGENT-001 REQ-019 (design.md §3.2): money and commitment kinds, a missing kind and an unknown kind are R3;
 * booking_confirm, personal_info and other are R2. Closed side: anything not named as R2 is R3.
 */
export function approvalRisk(kind: ApprovalKind | undefined): "R2" | "R3" {
  return kind === "booking_confirm" || kind === "personal_info" || kind === "other" ? "R2" : "R3";
}

const MAX_AMOUNT = 100_000_000;
const MAX_OPTIONS = 3;
const MAX_OPTION_CHARS = 30;
/** A match is rejected when the character right before it continues a number (design.md §4.3 (1)). */
const NUMBER_BEFORE = /[0-9,.만천백억]/;

/**
 * What may be written right after the unit 원 with no space (sync audit 1 N1): a particle or a counter word. Anything
 * else in Hangul means 원 starts another word ("2 원하시면" → 원하다), so the number is not an amount in won.
 */
const AFTER_WON = ["을", "를", "이", "은", "는", "의", "에", "으로", "로", "까지", "만", "씩", "도", "과", "와", "부터", "권", "어치", "짜리", "입니다", "인데", "정도"];
const HANGUL = /[\u3131-\u318e\uac00-\ud7a3]/;
const LATIN = /[a-z]/i;

/** True when the unit ending at `end` in `question` stands on its own: end of text, a space, a non-letter, or (원) a particle. */
function unitEndsAt(question: string, end: number, unit: "원" | "won"): boolean {
  const next = question[end];
  if (next === undefined || /\s/.test(next)) return true;
  if (unit === "won") return !LATIN.test(next);
  if (!HANGUL.test(next)) return true;
  const rest = question.slice(end);
  return AFTER_WON.some((word) => rest.startsWith(word));
}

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
  // Where each character of `text` sits in `question`, to read what follows the unit before the spaces were dropped.
  const origin: number[] = [];
  for (let i = 0; i < question.length; i++) if (!/\s/.test(question[i]!)) origin.push(i);
  for (const form of amountForms(n)) {
    let from = 0;
    for (;;) {
      const at = text.indexOf(form, from);
      if (at === -1) break;
      from = at + 1;
      const before = at > 0 ? text[at - 1]! : "";
      const after = text.slice(at + form.length);
      if (before && NUMBER_BEFORE.test(before)) continue;
      const unitAt = at + form.length;
      if (after.startsWith("원") && unitEndsAt(question, origin[unitAt]! + 1, "원")) return true;
      if (after.slice(0, 3).toLowerCase() === "won" && unitEndsAt(question, origin[unitAt + 2]! + 1, "won")) return true;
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
