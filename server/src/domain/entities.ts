import { dialableNumberSpans } from "./intake.js";
import type { EntitySpan, Mention } from "./types.js";

const ZONED_DATE_TIME = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:\d{2})$/;
const MAX_AMOUNT = 100_000_000;

/** Phone spans by the intake number rule; the value is E.164 and blocked numbers get none (design.md §6.1). */
export function phoneSpans(text: string): EntitySpan[] {
  return dialableNumberSpans(text).map(({ start, end, e164 }) => ({ kind: "phone", start, end, value: e164 }));
}

/** The span's value, or undefined when it is not a well-formed time or amount. */
function cleanValue(kind: unknown, value: unknown): string | undefined {
  if (kind === "time") {
    if (typeof value !== "string" || !ZONED_DATE_TIME.test(value) || Number.isNaN(Date.parse(value))) return undefined;
    return value;
  }
  if (kind === "amount") {
    const number = typeof value === "number" ? value : typeof value === "string" && /^\d+$/.test(value) ? Number(value) : NaN;
    if (!Number.isInteger(number) || number < 1 || number >= MAX_AMOUNT) return undefined;
    return String(number);
  }
  return undefined;
}

const overlaps = (start: number, end: number, spans: readonly EntitySpan[]) => spans.some((s) => start < s.end && s.start < end);

// @MX:NOTE: [AUTO] The model never counts positions (design.md §6.1): it repeats the words, the server finds them.
/**
 * Finds each mention's words in `text` (first free occurrence, never overlapping `taken` or an earlier mention).
 * Mentions whose words are missing or whose value is malformed are dropped.
 */
export function locateMentions(text: string, mentions: readonly Mention[] | unknown, taken: readonly EntitySpan[]): EntitySpan[] {
  if (!Array.isArray(mentions)) return [];
  const found: EntitySpan[] = [];
  for (const raw of mentions as unknown[]) {
    if (typeof raw !== "object" || raw === null) continue;
    const mention = raw as Partial<Record<keyof Mention, unknown>>;
    const kind = mention.kind;
    if ((kind !== "time" && kind !== "amount") || typeof mention.text !== "string" || mention.text === "") continue;
    const value = cleanValue(kind, mention.value);
    if (value === undefined) continue;
    let from = 0;
    for (;;) {
      const start = text.indexOf(mention.text, from);
      if (start === -1) break;
      const end = start + mention.text.length;
      if (!overlaps(start, end, taken) && !overlaps(start, end, found)) {
        found.push({ kind, start, end, value });
        break;
      }
      from = start + 1;
    }
  }
  return found;
}

/** Phone spans by rule plus the located mentions, in text order. */
export function entitySpans(text: string, mentions: unknown): EntitySpan[] {
  const phones = phoneSpans(text);
  return [...phones, ...locateMentions(text, mentions, phones)].sort((a, b) => a.start - b.start);
}
