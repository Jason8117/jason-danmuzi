import { rawTokens } from "./memoryTokens.js";

// SPEC-MEM-001 REQ-013, design.md §2.5: a fact that is a secret or a number run is never kept as a memory. Code
// decides, not the model. The same rule lives in kolbi_core (Dart); both read packages/kolbi_core/test/fixtures/
// sensitive_memory.json.

export type SensitiveReason = "card" | "account" | "resident_id" | "otp" | "password" | "digits";

/** Rule 1: six or more half- or full-width digits with only spaces, - . / · _ between them. */
const DIGIT_RUN = /[0-9０-９](?:[\s\-./·_]*[0-9０-９]){5,}/gu;
/**
 * Rule 1 exception (owner decision 2026-12-27): a run that is exactly one date (YYYY-MM-DD, YYYY.MM.DD or
 * YYYY/MM/DD, one separator, half-width digits) is a date, not a number. A run with anything more stays refused.
 */
const DATE_RUN = /^(?:19|20)[0-9]{2}([-./])(?:0?[1-9]|1[0-2])\1(?:0?[1-9]|[12][0-9]|3[01])$/u;
/** Rule 2: whole tokens (or two neighbouring tokens joined) only, never a substring. */
const WORDS = new Map<string, SensitiveReason>();
for (const [reason, words] of [
  ["password", "비밀번호|비번|패스워드|암호|핀번호|pin번호"],
  ["otp", "인증번호|인증코드|otp|일회용비밀번호"],
  ["card", "카드번호|cvc|cvv"],
  ["account", "계좌번호|통장번호|계좌"],
  ["resident_id", "주민번호|주민등록번호|외국인등록번호|여권번호"],
] as const) {
  for (const word of words.split("|")) WORDS.set(word, reason);
}
const ENGLISH = /\b(password|pin|otp|cvc|cvv)\b/i;
const ENGLISH_REASON: Record<string, SensitiveReason> = { password: "password", pin: "password", otp: "otp", cvc: "card", cvv: "card" };

// @MX:ANCHOR: [AUTO] The sensitive-fact check every memory candidate and every memory item the server receives passes.
// @MX:REASON: REQ-013: a card, account, ID number, code or password must never be stored or sent back as a memory.
// @MX:SPEC: SPEC-MEM-001 REQ-013
/** The refusal reason, or null for a normal fact. At each position the two-token join is checked before the token. */
export function sensitiveMemoryReason(text: string): SensitiveReason | null {
  for (const run of text.matchAll(DIGIT_RUN)) if (!DATE_RUN.test(run[0])) return "digits";
  const tokens = rawTokens(text);
  for (let i = 0; i < tokens.length; i++) {
    const joined = i + 1 < tokens.length ? WORDS.get(tokens[i]! + tokens[i + 1]!) : undefined;
    const reason = joined ?? WORDS.get(tokens[i]!);
    if (reason !== undefined) return reason;
  }
  const english = ENGLISH.exec(text);
  return english ? ENGLISH_REASON[english[1]!.toLowerCase()]! : null;
}
