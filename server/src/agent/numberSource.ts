import { maskSensitiveDigits } from "../domain/approvalComment.js";
import { dialableNumberSpans, maskPhoneNumbers } from "../domain/intake.js";
import { checkTargetNumber } from "../domain/phone.js";
import type { ArgValue, HandoffReason } from "./types.js";

// SPEC-AGENT-001 REQ-003, REQ-018, owner decision D-B, design.md §2.6. A phone.call number comes from the request
// text, the device contacts or the server place search, never from the model and never from tool output.

/** numberRef allows request:1..request:9. */
const MAX_REQUEST_NUMBERS = 9;

/**
 * The request as the model may see it: each dialable number becomes [전화번호n] (same number, same n), other
 * number shapes become [전화번호] and 13+ digit runs [민감정보 삭제]. The originals stay on the server, in order.
 */
export function extractRequestNumbers(text: string): { masked: string; numbers: string[] } {
  const numbers: string[] = [];
  let out = "";
  let last = 0;
  for (const span of dialableNumberSpans(text)) {
    let n = numbers.indexOf(span.e164) + 1;
    if (n === 0 && numbers.length < MAX_REQUEST_NUMBERS) n = numbers.push(span.e164);
    out += text.slice(last, span.start) + (n === 0 ? text.slice(span.start, span.end) : `[전화번호${n}]`);
    last = span.end;
  }
  out += text.slice(last);
  // Numbers past the ninth were left in place above, so maskPhoneNumbers turns them into the plain placeholder.
  return { masked: maskSensitiveDigits(maskPhoneNumbers(out)), numbers };
}

export type PhoneSourceDecision =
  | { kind: "number"; source: "request"; number: string }
  | { kind: "needs_contact"; contactQuery: string }
  | { kind: "needs_place"; placeQuery: string }
  | { kind: "handoff"; reason: Extract<HandoffReason, "found_number"> }
  | { kind: "failed"; code: "no_number" | "number_blocked" };

// @MX:ANCHOR: [AUTO] Where a run's phone.call number comes from (D-B); every other source is a hand-off.
// @MX:REASON: A number taken from tool output or written by the model is exactly what an injected page would steer.
// @MX:SPEC: SPEC-AGENT-001 REQ-018
export function decidePhoneSource(args: Record<string, ArgValue | undefined>, requestNumbers: readonly string[]): PhoneSourceDecision {
  switch (args.numberSource) {
    case "request": {
      const ref = typeof args.numberRef === "string" ? /^request:([1-9])$/.exec(args.numberRef) : null;
      const raw = ref ? requestNumbers[Number(ref[1]) - 1] : undefined;
      if (raw === undefined) return { kind: "failed", code: "no_number" };
      const check = checkTargetNumber(raw);
      if (check.kind === "ok") return { kind: "number", source: "request", number: check.e164 };
      return { kind: "failed", code: check.kind === "blocked" ? "number_blocked" : "no_number" };
    }
    case "contact":
      return typeof args.contactQuery === "string" ? { kind: "needs_contact", contactQuery: args.contactQuery } : { kind: "failed", code: "no_number" };
    case "place":
      return typeof args.placeQuery === "string" ? { kind: "needs_place", placeQuery: args.placeQuery } : { kind: "failed", code: "no_number" };
    default:
      return { kind: "handoff", reason: "found_number" };
  }
}

/** The number the app found in the device contacts: only the number rules apply (same trust as /v1/tasks). */
export function checkContactNumber(raw: string): { ok: true; number: string } | { ok: false; code: "invalid" | "number_blocked" } {
  const check = checkTargetNumber(raw);
  if (check.kind === "ok") return { ok: true, number: check.e164 };
  return { ok: false, code: check.kind === "blocked" ? "number_blocked" : "invalid" };
}

const MAX_PLACE_CANDIDATES = 3;

/** Place search results reduced to callable candidates (memory only, never stored: epic D-8). */
export function placeCandidates(
  places: readonly { name: string; phoneNumber: string | null; phoneCheck: string }[],
):
  | { kind: "candidates"; candidates: { label: string; number: string }[] }
  | { kind: "failed"; code: "no_number" | "number_blocked" } {
  const candidates = places
    .filter((place) => place.phoneCheck === "ok" && place.phoneNumber !== null)
    .slice(0, MAX_PLACE_CANDIDATES)
    .map((place) => ({ label: place.name, number: place.phoneNumber! }));
  if (candidates.length > 0) return { kind: "candidates", candidates };
  return { kind: "failed", code: places.some((place) => place.phoneCheck === "blocked") ? "number_blocked" : "no_number" };
}

/** The confirmation card's source line (REQ-018). */
export function sourceLabel(
  source: { source: "request" } | { source: "contact"; contactQuery: string } | { source: "place"; placeQuery: string },
  language: "ko" | "en",
): string {
  switch (source.source) {
    case "request":
      return language === "ko" ? "요청에서" : "From your request";
    case "contact":
      return language === "ko" ? `연락처에서 '${source.contactQuery}'` : `From contacts: '${source.contactQuery}'`;
    case "place":
      return language === "ko" ? `장소 검색: ${source.placeQuery}` : `Place search: ${source.placeQuery}`;
  }
}
