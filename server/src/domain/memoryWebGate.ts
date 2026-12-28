import { maskPhoneNumbers } from "./intake.js";
import type { Intent, MemoryItem } from "./intent.js";
import {
  WEB_ALLOWED_CATEGORIES,
  contentTokens,
  gateMemoryCandidate,
  type HistoryLine,
  matchesAny,
  type MemoryCandidate,
} from "./memoryTokens.js";

// @MX:ANCHOR: [AUTO] SPEC-MEM-001 design.md §3.6, §3.8 (REQ-015, OD-10 (A)): the one code gate on saved facts that
// leave without a card (search terms, place searches, carry) and on the memory lines a card must show.
// @MX:REASON: intake (CallService) and the run planner (memoryStepGate) both decide with memoryHits; two copies would drift.
// @MX:SPEC: SPEC-MEM-001

const REQUEST_CHARS = 500;
const CARRY_CHARS = 200;
/** design.md §3.3: request is the standalone errand of these intents only. */
const REQUEST_INTENTS: readonly Intent[] = ["task", "lookup", "call"];
/** design.md §3.8 table: the intents whose lookupQuery goes to the search service. */
const LOOKUP_INTENTS: readonly Intent[] = ["lookup", "answer"];

const allowedCategory = (item: MemoryItem) => WEB_ALLOWED_CATEGORIES.includes(item.category);

/**
 * design.md §3.8-2: which saved facts a value uses, by words the user did not type in `said`. A blocked fact counts
 * when a word equals one of its words, or matches one by prefix only while no allowed fact matches that word too.
 */
export function memoryHits(value: string, memory: readonly MemoryItem[], said: string): { blocked: string[]; allowed: string[] } {
  const saidWords = contentTokens(said);
  const words = contentTokens(value).filter((word) => !matchesAny(word, saidWords));
  const blocked = new Set<string>();
  const allowed = new Set<string>();
  for (const word of words) {
    const allowedHere = memory.filter((item) => allowedCategory(item) && matchesAny(word, contentTokens(item.text)));
    for (const item of allowedHere) allowed.add(item.id);
    for (const item of memory) {
      if (allowedCategory(item)) continue;
      const own = contentTokens(item.text);
      if (own.includes(word) || (matchesAny(word, own) && allowedHere.length === 0)) blocked.add(item.id);
    }
  }
  const order = (ids: Set<string>) => memory.map((item) => item.id).filter((id) => ids.has(id));
  return { blocked: order(blocked), allowed: order(allowed) };
}

export interface IntakeGateInput {
  intent: Intent;
  /** The user's sentence this turn (the only words that open the gate, §3.8-2 (가)). */
  userText: string;
  memory: readonly MemoryItem[];
  history: readonly HistoryLine[];
  /** The model's raw context / memory keys (design.md §3.3). */
  answer: { request?: unknown; carry?: unknown; memoryUsed?: unknown; memoryCandidate?: unknown };
  lookupQuery: string | null;
  placeQuery: string | null;
  targetName: string | null;
  /** A number is known, so the target name is never searched on the map. */
  hasNumber: boolean;
  /** design.md §3.6: the call draft's goal, conditions and context. */
  callText: readonly string[];
}

export interface IntakeGateOutput {
  request: string | null;
  carry: string | null;
  lookupQuery: string | null;
  placeQuery: string | null;
  placeSearchHold?: true;
  memoryUsed: string[];
  memoryCandidate: MemoryCandidate | null;
  memoryRefused?: "sensitive";
  /** design.md §3.8-7: numbers only, for the log. */
  counts: { lookupQuery: number; request: number; placeQuery: number; carry: number; added: number; callAdded: number };
}

function cutText(value: unknown, max: number): string | null {
  if (typeof value !== "string") return null;
  const text = Array.from(value.trim()).slice(0, max).join("").trim();
  return text === "" ? null : text;
}

/** design.md §3.3, §3.6, §3.8: the post-gate request / carry / memory fields of one intake answer. */
export function gateIntakeMemory(input: IntakeGateInput): IntakeGateOutput {
  const { intent, userText, memory, answer } = input;
  const received = new Set(memory.map((item) => item.id));
  const used = new Set(
    Array.isArray(answer.memoryUsed) ? answer.memoryUsed.filter((id): id is string => typeof id === "string" && received.has(id)) : [],
  );
  const counts = { lookupQuery: 0, request: 0, placeQuery: 0, carry: 0, added: 0, callAdded: 0 };
  const add = (ids: readonly string[], key: "added" | "callAdded" = "added") => {
    for (const id of ids) {
      if (used.has(id)) continue;
      used.add(id);
      counts[key] += 1;
    }
  };
  const hits = (value: string) => memoryHits(value, memory, userText);

  let request = REQUEST_INTENTS.includes(intent) ? cutText(answer.request, REQUEST_CHARS) : null;
  let carry = cutText(answer.carry, CARRY_CHARS);
  let { lookupQuery, placeQuery } = input;
  let placeSearchHold: true | undefined;

  if (LOOKUP_INTENTS.includes(intent)) {
    if (lookupQuery !== null) {
      const found = hits(lookupQuery);
      if (found.blocked.length > 0) {
        lookupQuery = null;
        counts.lookupQuery += 1;
        for (const id of found.blocked) used.delete(id);
      } else add(found.allowed);
    }
    if (request !== null && hits(request).blocked.length > 0) {
      request = null;
      counts.request += 1;
    }
  }

  if (intent === "call") {
    // design.md §3.8-3: what the app would search before the card: placeQuery, else the name when no number is known.
    const searched = placeQuery ?? (input.hasNumber ? null : input.targetName);
    if (searched !== null) {
      const found = hits(searched);
      if (found.blocked.length > 0) {
        placeQuery = null;
        placeSearchHold = true;
        counts.placeQuery += 1;
      } else if (placeQuery !== null) add(found.allowed);
    }
    // design.md §3.6: a saved fact written into the draft shows on the card even when the model did not report it.
    for (const text of input.callText) {
      const found = hits(text);
      add([...found.blocked, ...found.allowed], "callAdded");
    }
  }

  if (carry !== null && hits(carry).blocked.length > 0) {
    carry = null;
    counts.carry += 1;
  }

  if (intent === "task") {
    // design.md §3.8-5: what the planner reads may carry a fact into a search; run.memory must know it.
    for (const text of [request, carry]) {
      if (text === null) continue;
      const found = hits(text);
      add([...found.blocked, ...found.allowed]);
    }
  }

  const candidate = gateMemoryCandidate(answer.memoryCandidate, userText, input.history);
  return {
    request,
    carry,
    lookupQuery,
    placeQuery,
    ...(placeSearchHold && { placeSearchHold }),
    memoryUsed: memory.map((item) => item.id).filter((id) => used.has(id)),
    memoryCandidate: candidate.candidate,
    ...(candidate.refused && { memoryRefused: candidate.refused }),
    counts,
  };
}

/**
 * design.md §3.3: the answer keys of the flag variants after the gate (context: request, carry; memory: memoryUsed,
 * memoryCandidate, memoryRefused, placeSearchHold). CallService and the offline eval both read the answer through this.
 */
export function intakeAnswerFields(gated: IntakeGateOutput, flags: { context: boolean; memory: boolean }) {
  return {
    ...(flags.context && {
      request: gated.request === null ? null : maskPhoneNumbers(gated.request),
      carry: gated.carry === null ? null : maskPhoneNumbers(gated.carry),
    }),
    ...(flags.memory && {
      memoryUsed: gated.memoryUsed,
      memoryCandidate: gated.memoryCandidate,
      ...(gated.memoryRefused && { memoryRefused: gated.memoryRefused }),
      ...(gated.placeSearchHold && { placeSearchHold: gated.placeSearchHold }),
    }),
  };
}
