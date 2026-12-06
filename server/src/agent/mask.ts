import { maskSensitiveDigits } from "../domain/approvalComment.js";
import { maskPhoneNumbers } from "../domain/intake.js";

/** Stored record text (REQ-012). */
export const RECORD_CHARS = 300;
/** Stored step output summary (design.md §2.1). */
export const OUTPUT_CHARS = 500;
/** Step purpose line (design.md §2.1). */
export const PURPOSE_CHARS = 120;

const CUT = "…";

// @MX:NOTE: [AUTO] No new regex: the same combination as intent.ts maskUntrusted (audit 1 F-13). Mask first, then cut,
// so a number sitting on the cut line is already a placeholder.
// @MX:SPEC: SPEC-AGENT-001 REQ-012
/** Phone numbers to [전화번호], then 13+ digit runs to [민감정보 삭제], then capped at `maxChars` code points. */
export function maskRecordText(text: string, maxChars = RECORD_CHARS): string {
  const masked = maskSensitiveDigits(maskPhoneNumbers(text));
  const chars = Array.from(masked);
  if (chars.length <= maxChars) return masked;
  return chars.slice(0, maxChars - 1).join("") + CUT;
}
