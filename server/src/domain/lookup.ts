import type { Citation } from "../brain/models/search.js";
import { stripPhoneNumbers } from "./intake.js";
import { checkTargetNumber } from "./phone.js";

// SPEC-INTENT-001 REQ-013, REQ-018, REQ-020 (design.md §3.2-5): the deterministic checks on a lookup answer. Sources
// come only from the provider's citation metadata; every other item is checked on its own and a bad one is dropped.

export const LOOKUP_NOTICES = ["medical", "legal", "financial"] as const;
export const LOOKUP_NEXT_ACTIONS = ["call_ask", "open_map", "booking_call"] as const;

export interface LookupSource {
  id: string;
  url: string;
  title: string;
}

export interface LookupCandidate {
  name: string;
  address?: string;
  phone?: string;
  sourceIds: string[];
}

export interface LookupAnswer {
  answer: string;
  candidates: LookupCandidate[];
  sources: LookupSource[];
  notice: (typeof LOOKUP_NOTICES)[number] | null;
  nextActions: { kind: (typeof LOOKUP_NEXT_ACTIONS)[number]; candidate: number }[];
  /** REQ-018: no source at all; the app shows "출처를 찾지 못한 답이에요". */
  noSource: boolean;
  searched: boolean;
  limitReached: boolean;
}

const ANSWER_CHARS = 400;
const MAX_CANDIDATES = 5;
const MAX_SOURCES = 8;
const MAX_ACTIONS = 3;

const cut = (text: string, max: number) => Array.from(text).slice(0, max).join("");
const isObject = (value: unknown): value is Record<string, unknown> =>
  typeof value === "object" && value !== null && !Array.isArray(value);
/** Any URL the model wrote in its own text; sources never come from there (REQ-018). */
const URL_IN_TEXT = /\bhttps?:\/\/\S+/gi;

/** The sources a lookup may show: https citations only, each URL once, at most 8, numbered s1, s2, … */
export function sourcesFrom(citations: readonly Citation[]): LookupSource[] {
  const seen = new Set<string>();
  const sources: LookupSource[] = [];
  for (const citation of citations) {
    let url: URL;
    try {
      url = new URL(citation.url);
    } catch {
      continue;
    }
    if (url.protocol !== "https:" || seen.has(url.href)) continue;
    seen.add(url.href);
    sources.push({ id: `s${sources.length + 1}`, url: url.href, title: cut(citation.title.trim(), 120) || url.hostname });
    if (sources.length === MAX_SOURCES) break;
  }
  return sources;
}

function cleanText(value: unknown, max: number): string {
  if (typeof value !== "string") return "";
  return cut(stripPhoneNumbers(value.replace(URL_IN_TEXT, " ")), max).trim();
}

function candidatesFrom(raw: unknown, sources: readonly LookupSource[]): LookupCandidate[] {
  if (!Array.isArray(raw)) return [];
  const ids = new Set(sources.map((source) => source.id));
  const kept: LookupCandidate[] = [];
  for (const item of raw) {
    if (!isObject(item)) continue;
    const name = cleanText(item.name, 80);
    if (!name) continue;
    const sourceIds = Array.isArray(item.sourceIds)
      ? [...new Set(item.sourceIds.filter((id): id is string => typeof id === "string" && ids.has(id)))]
      : [];
    const address = cleanText(item.address, 120);
    // REQ-013: a number only with a source of its own and only when the dialing rule accepts it.
    const check = typeof item.phone === "string" && sourceIds.length > 0 ? checkTargetNumber(item.phone) : undefined;
    kept.push({
      name,
      ...(address && { address }),
      ...(check?.kind === "ok" && { phone: check.e164 }),
      sourceIds,
    });
    if (kept.length === MAX_CANDIDATES) break;
  }
  return kept;
}

function nextActionsFrom(raw: unknown, candidateCount: number): LookupAnswer["nextActions"] {
  if (!Array.isArray(raw)) return [];
  return raw
    .filter(isObject)
    .filter(
      (item) =>
        (LOOKUP_NEXT_ACTIONS as readonly unknown[]).includes(item.kind) &&
        Number.isInteger(item.candidate) &&
        (item.candidate as number) >= 0 &&
        (item.candidate as number) < candidateCount,
    )
    .map((item) => ({ kind: item.kind as (typeof LOOKUP_NEXT_ACTIONS)[number], candidate: item.candidate as number }))
    .slice(0, MAX_ACTIONS);
}

// @MX:ANCHOR: [AUTO] The only place a lookup answer is shaped for the app; sources, numbers and actions are fixed here.
// @MX:REASON: Web text is data (REQ-020): whatever the organize model writes, the app only ever gets cited https
// sources, sourced and dialable numbers and the three fixed action kinds.
// @MX:SPEC: SPEC-INTENT-001 REQ-013
/** The answer the app sees, from the organize model's raw JSON (or none) and the search's citations. */
export function shapeLookupAnswer(
  raw: unknown,
  citations: readonly Citation[],
  fallbackText: string,
  searched: boolean,
  /** Sync audit 1 N2: the search step's field, used only when the organize step gave nothing. */
  fallbackNotice: LookupAnswer["notice"] = null,
): LookupAnswer {
  const sources = sourcesFrom(citations);
  const organized = isObject(raw) ? raw : {};
  const answer = cleanText(organized.answer, ANSWER_CHARS) || cleanText(fallbackText, ANSWER_CHARS);
  let candidates = candidatesFrom(organized.candidates, sources);
  const noSource = sources.length === 0;
  if (noSource) candidates = candidates.map(({ phone: _phone, ...rest }) => rest);
  const notice = (LOOKUP_NOTICES as readonly unknown[]).includes(organized.notice)
    ? (organized.notice as LookupAnswer["notice"])
    : isObject(raw)
      ? null
      : fallbackNotice;
  return {
    answer,
    candidates,
    sources,
    notice,
    nextActions: nextActionsFrom(organized.nextActions, candidates.length),
    noSource,
    searched,
    limitReached: false,
  };
}

/** REQ-021: the empty answer for a day that reached its limit; no provider was called. */
export const LIMIT_REACHED: LookupAnswer = {
  answer: "",
  candidates: [],
  sources: [],
  notice: null,
  nextActions: [],
  noSource: true,
  searched: false,
  limitReached: true,
};
