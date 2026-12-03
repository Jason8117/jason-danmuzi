import { RoutineScheduleBody } from "../routines/schedule.js";
import { maskPhoneNumbers, normalizeName, PHONE_PLACEHOLDER, stripPhoneNumbers } from "./intake.js";

// SPEC-INTENT-001 REQ-001, REQ-002, REQ-017, REQ-022: what the user wants, read by the intake model call. Every field
// is checked on its own so one bad value never costs the rest (SRV-001 REQ-009 rule); nothing here is logged or stored.

export const INTENTS = [
  "call",
  "lookup",
  "answer",
  "reminder",
  "schedule_change",
  "task_cancel",
  "task_edit",
  "card_action",
  "chitchat",
  "unclear",
] as const;
export type Intent = (typeof INTENTS)[number];
export type IntentSource = "llm" | "heuristic" | "fallback";

export const PENDING_CARDS = ["confirm", "countdown", "placeChoice", "nameForm", "reminderForm", "none"] as const;
export const CARD_ACTIONS = ["cancel", "edit", "start", "save", "pick"] as const;

export interface IntakeContext {
  history?: { role: "user" | "assistant"; text: string }[];
  pending?: { card: (typeof PENDING_CARDS)[number]; placeNames: string[]; lookupCandidates: string[] };
  tasks?: { id: string; name: string; kind: "business" | "person"; status: string; callAt?: string }[];
}

export interface IntentFields {
  intent: Intent;
  intentConfidence: number;
  intentSource: IntentSource;
  clarify: { question: string; choices: string[] } | null;
  lookupQuery: string | null;
  /** Sync audit 1 S1: why the model's lookupQuery was dropped; the app then asks again instead of sending the sentence. */
  lookupQueryDropped: "person_name" | null;
  candidateIndex: number | null;
  reminder: { title: string; schedule: unknown } | null;
  cardAction: { kind: (typeof CARD_ACTIONS)[number]; index?: number } | null;
  taskId: string | null;
  reply: string | null;
}

const HISTORY_ITEMS = 6;
const HISTORY_CHARS = 300;
const LIST_ITEMS = 5;
const NAME_CHARS = 80;
const TASK_ITEMS = 5;
const LOOKUP_QUERY_CHARS = 200;
const REPLY_CHARS = 200;
const CHOICE_CHARS = 40;

const isObject = (value: unknown): value is Record<string, unknown> =>
  typeof value === "object" && value !== null && !Array.isArray(value);
const cut = (text: string, max: number) => Array.from(text).slice(0, max).join("");
const shortString = (value: unknown, max: number): string | undefined =>
  typeof value === "string" && value.trim() !== "" ? cut(value.trim(), max) : undefined;

function names(value: unknown): string[] {
  if (!Array.isArray(value)) return [];
  return value
    .map((item) => shortString(item, NAME_CHARS))
    .filter((item): item is string => item !== undefined)
    .slice(0, LIST_ITEMS)
    .map(maskPhoneNumbers);
}

/**
 * The optional context of POST /v1/intake (REQ-001): a field with the wrong shape is left out, items are checked one
 * by one, and every text is masked like the request itself before it may reach the model.
 */
export function parseIntakeContext(body: unknown): IntakeContext {
  const raw = isObject(body) ? body : {};
  const context: IntakeContext = {};

  if (Array.isArray(raw.history)) {
    // The newest six items as sent, then the bad ones dropped (AC-001a).
    const items = raw.history
      .slice(-HISTORY_ITEMS)
      .filter(isObject)
      .filter((item) => (item.role === "user" || item.role === "assistant") && typeof item.text === "string")
      .map((item) => ({ role: item.role as "user" | "assistant", text: maskPhoneNumbers(cut(String(item.text), HISTORY_CHARS)) }))
      .filter((item) => item.text.trim() !== "");
    if (items.length > 0) context.history = items;
  }

  if (isObject(raw.pending) && (PENDING_CARDS as readonly unknown[]).includes(raw.pending.card)) {
    context.pending = {
      card: raw.pending.card as (typeof PENDING_CARDS)[number],
      placeNames: names(raw.pending.placeNames),
      lookupCandidates: names(raw.pending.lookupCandidates),
    };
  }

  if (Array.isArray(raw.tasks)) {
    const tasks = raw.tasks
      .filter(isObject)
      .flatMap((item) => {
        const id = shortString(item.id, 64);
        const name = shortString(item.name, NAME_CHARS);
        if (!id || !name || (item.kind !== "business" && item.kind !== "person")) return [];
        const callAt = shortString(item.callAt, 40);
        return [
          {
            id,
            name: maskPhoneNumbers(name),
            kind: item.kind as "business" | "person",
            status: shortString(item.status, 32) ?? "unknown",
            ...(callAt && { callAt }),
          },
        ];
      })
      .slice(0, TASK_ITEMS);
    if (tasks.length > 0) context.tasks = tasks;
  }
  return context;
}

/** REQ-022 / design.md §2.4: "전화"/"연락" used as a request verb; "전화는", "전화가" are nouns and do not count. */
const CALL_VERB = /(전화|연락)\s*(해|걸어|해서|좀|부탁)/;

// @MX:NOTE: [AUTO] The one deterministic intent rule, used only when no model answered (OD-8 (A)). The app never
// auto-starts a heuristic or fallback call, so a false "call" (e.g. "전화 좀 하지 마") only opens the card.
// @MX:SPEC: SPEC-INTENT-001 REQ-022
/** The rules path's intent for masked text: a number placeholder or a call verb is a call (0.7), anything else unclear (0). */
export function heuristicIntent(maskedText: string): { intent: "call" | "unclear"; intentConfidence: number } {
  const call = maskedText.includes(PHONE_PLACEHOLDER) || CALL_VERB.test(maskedText);
  return call ? { intent: "call", intentConfidence: 0.7 } : { intent: "unclear", intentConfidence: 0 };
}

/** Raw intent values as the brain received them; each is checked by resolveIntent. */
export interface RawIntent {
  intent?: unknown;
  intentConfidence?: unknown;
  intentSource: IntentSource;
  clarify?: unknown;
  lookupQuery?: unknown;
  candidateIndex?: unknown;
  reminder?: unknown;
  cardAction?: unknown;
  taskId?: unknown;
  reply?: unknown;
}

function clarifyOf(value: unknown): IntentFields["clarify"] {
  if (!isObject(value)) return null;
  const question = shortString(value.question, REPLY_CHARS);
  if (!question) return null;
  const choices = Array.isArray(value.choices)
    ? value.choices.map((choice) => shortString(choice, CHOICE_CHARS)).filter((choice): choice is string => choice !== undefined)
    : [];
  return { question: stripPhoneNumbers(question), choices: choices.slice(0, 3).map(stripPhoneNumbers) };
}

function reminderOf(value: unknown): IntentFields["reminder"] {
  if (!isObject(value)) return null;
  const title = shortString(value.title, 40);
  const schedule = RoutineScheduleBody.safeParse(value.schedule);
  return title && schedule.success ? { title: stripPhoneNumbers(title), schedule: schedule.data } : null;
}

function cardActionOf(value: unknown): IntentFields["cardAction"] {
  if (!isObject(value) || !(CARD_ACTIONS as readonly unknown[]).includes(value.kind)) return null;
  const kind = value.kind as (typeof CARD_ACTIONS)[number];
  if (kind !== "pick") return { kind };
  return Number.isInteger(value.index) && (value.index as number) >= 0 ? { kind, index: value.index as number } : null;
}

/** Stands in for a person's name in a search query (sync audit 1 S1). */
export const PERSON_PLACEHOLDER = "그분";

const escapeChar = (ch: string) => ch.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");

/**
 * REQ-017 / sync audit 1 S1: every occurrence of each name (2+ characters, spaces between its letters allowed)
 * becomes [PERSON_PLACEHOLDER]. Deterministic, so a name never reaches a web search whatever the model wrote.
 */
export function maskPersonNames(text: string, names: readonly string[]): string {
  let out = text;
  for (const name of names) {
    const letters = Array.from(name.replace(/\s/g, ""));
    if (letters.length < 2) continue;
    out = out.replace(new RegExp(letters.map(escapeChar).join("\\s*"), "g"), PERSON_PLACEHOLDER);
  }
  return out;
}

/** REQ-017: a search query never carries a person counterparty's name from the request's tasks. */
function lookupQueryOf(value: unknown, context: IntakeContext): { query: string | null; dropped: "person_name" | null } {
  const query = shortString(value, 1000);
  if (!query) return { query: null, dropped: null };
  const clean = cut(stripPhoneNumbers(query), LOOKUP_QUERY_CHARS).trim();
  if (!clean) return { query: null, dropped: null };
  const people = (context.tasks ?? []).filter((task) => task.kind === "person").map((task) => task.name);
  const masked = maskPersonNames(clean, people);
  if (masked === clean) return { query: clean, dropped: null };
  // Nothing left to search once the name is out: drop it and let the app ask again.
  const rest = masked.split(PERSON_PLACEHOLDER).join("").replace(/\s/g, "");
  return rest.length < 2 ? { query: null, dropped: "person_name" } : { query: masked, dropped: null };
}

// @MX:ANCHOR: [AUTO] The only checker of the model's intent answer; every intent field reaches the app through here.
// @MX:REASON: Each field is kept only with its own intent and only when it points at something the request sent
// (tasks, lookup candidates), so a model answer can never name a task or candidate the app did not show.
// @MX:SPEC: SPEC-INTENT-001 REQ-002
export function resolveIntent(raw: RawIntent, context: IntakeContext): IntentFields {
  const known = (INTENTS as readonly unknown[]).includes(raw.intent);
  const intent: Intent = known ? (raw.intent as Intent) : "unclear";
  const confidence =
    known && typeof raw.intentConfidence === "number" && raw.intentConfidence >= 0 && raw.intentConfidence <= 1
      ? raw.intentConfidence
      : 0;

  const candidates = context.pending?.lookupCandidates ?? [];
  const candidateIndex =
    intent === "call" && Number.isInteger(raw.candidateIndex) && (raw.candidateIndex as number) >= 0 && (raw.candidateIndex as number) < candidates.length
      ? (raw.candidateIndex as number)
      : null;
  const taskIds = new Set((context.tasks ?? []).map((task) => task.id));
  const taskId =
    (intent === "schedule_change" || intent === "task_cancel" || intent === "task_edit") &&
    typeof raw.taskId === "string" &&
    taskIds.has(raw.taskId)
      ? raw.taskId
      : null;
  const reply = shortString(raw.reply, REPLY_CHARS);

  return {
    intent,
    intentConfidence: confidence,
    intentSource: raw.intentSource,
    clarify: clarifyOf(raw.clarify),
    ...(intent === "lookup" || intent === "answer"
      ? (({ query, dropped }) => ({ lookupQuery: query, lookupQueryDropped: dropped }))(lookupQueryOf(raw.lookupQuery, context))
      : { lookupQuery: null, lookupQueryDropped: null }),
    candidateIndex,
    reminder: intent === "reminder" ? reminderOf(raw.reminder) : null,
    cardAction: intent === "card_action" ? cardActionOf(raw.cardAction) : null,
    taskId,
    reply: reply ? stripPhoneNumbers(reply) || null : null,
  };
}
