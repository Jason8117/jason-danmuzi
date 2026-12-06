import { RoutineScheduleBody } from "../routines/schedule.js";
import { maskSensitiveDigits } from "./approvalComment.js";
import { checkTargetNumber } from "./phone.js";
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
  // SPEC-SRV-002 REQ-004: allowed only with the matching card / live call (resolveIntent); old apps never see them.
  "call_guidance",
  "approval_reply",
  "call_hangup",
  // SPEC-AGENT-001 REQ-021: a multi-step run; allowed only with context.agentRuns (set from the server feature).
  "task",
] as const;
export type Intent = (typeof INTENTS)[number];
export type IntentSource = "llm" | "heuristic" | "fallback";

export const PENDING_CARDS = [
  "confirm",
  "countdown",
  "placeChoice",
  "nameForm",
  "reminderForm",
  "none",
  // SPEC-SRV-002 REQ-004/005: no request card but a call is live; an approval card holds the slot.
  "inCall",
  "approval",
] as const;
export const APPROVAL_DECISIONS = ["approve", "reject", "condition", "question", "other"] as const;
export type ApprovalReplyDecision = (typeof APPROVAL_DECISIONS)[number];

/** SPEC-SRV-002 REQ-004: the live call a sentence may be about. Untrusted text from the call; never stored or logged. */
export interface PendingCall {
  taskId: string;
  targetName: string;
  approval?: { question: string; kind: string; amountWon?: number; options: string[] };
}
export const CARD_ACTIONS = ["cancel", "edit", "start", "save", "pick"] as const;

export interface IntakeContext {
  /** SPEC-SRV-002 REQ-020: "attachment" items are AI-read attachment summaries, kept apart from the conversation. */
  history?: { role: "user" | "assistant" | "attachment"; text: string }[];
  pending?: { card: (typeof PENDING_CARDS)[number]; placeNames: string[]; lookupCandidates: string[]; call?: PendingCall };
  tasks?: { id: string; name: string; kind: "business" | "person"; status: string; callAt?: string }[];
  /** SPEC-SRV-002 REQ-020: what AI read from the user's attachments (masked, 600 chars); data, never the request. */
  attachmentNotes?: string;
  /** SPEC-SRV-002 REQ-020: numbers read from the attachments that passed the target-number check (3 at most). */
  attachmentPhones?: string[];
  /** SPEC-SRV-002 REQ-021: the request belongs to an attachment flow. */
  fromAttachment?: boolean;
  /** SPEC-SRV-002 REQ-021: the user typed nothing (only an attachment). */
  emptyText?: boolean;
  /**
   * SPEC-AGENT-001 REQ-021: the app can show agent runs. The server overwrites it with its own feature value
   * ([withAgentRuns]) before the model sees it, so only true + feature on reaches the model and the allowance table.
   */
  agentRuns?: boolean;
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
  /** SPEC-SRV-002 REQ-004: with approval_reply only. */
  approvalReply: { decision: ApprovalReplyDecision } | null;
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

/** Phone numbers and 13+ digit runs (card, resident numbers) out, before any text may reach the model (SPEC-SRV-002 REQ-004). */
const maskUntrusted = (text: string) => maskSensitiveDigits(maskPhoneNumbers(text));

const CALL_TEXT_CHARS = 200;
const ATTACHMENT_NOTES_CHARS = 600;
const OPTION_CHARS = 60;

/** SPEC-SRV-002 REQ-004: field by field; a bad field is left out and a bad whole is no call at all, never a 400. */
function pendingCallOf(value: unknown): PendingCall | undefined {
  if (!isObject(value)) return undefined;
  const taskId = shortString(value.taskId, 64);
  if (!taskId) return undefined;
  const call: PendingCall = { taskId, targetName: maskUntrusted(shortString(value.targetName, NAME_CHARS) ?? "") };
  const approval = isObject(value.approval) ? value.approval : undefined;
  const question = approval && shortString(approval.question, CALL_TEXT_CHARS);
  if (approval && question) {
    const amount = approval.amountWon;
    const options = Array.isArray(approval.options)
      ? approval.options
          .map((option) => shortString(option, OPTION_CHARS))
          .filter((option): option is string => option !== undefined)
          .slice(0, 3)
          .map(maskUntrusted)
      : [];
    call.approval = {
      question: maskUntrusted(question),
      kind: shortString(approval.kind, 32) ?? "unknown",
      ...(Number.isInteger(amount) && (amount as number) >= 0 && { amountWon: amount as number }),
      options,
    };
  }
  return call;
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
      .filter((item) => (item.role === "user" || item.role === "assistant" || item.role === "attachment") && typeof item.text === "string")
      .map((item) => ({
        role: item.role as "user" | "assistant" | "attachment",
        text: maskUntrusted(cut(String(item.text), HISTORY_CHARS)),
      }))
      .filter((item) => item.text.trim() !== "");
    if (items.length > 0) context.history = items;
  }

  if (isObject(raw.pending) && (PENDING_CARDS as readonly unknown[]).includes(raw.pending.card)) {
    const call = pendingCallOf(raw.pending.call);
    context.pending = {
      card: raw.pending.card as (typeof PENDING_CARDS)[number],
      placeNames: names(raw.pending.placeNames),
      lookupCandidates: names(raw.pending.lookupCandidates),
      ...(call && { call }),
    };
  }

  // SPEC-SRV-002 REQ-020: lenient like the rest; masked before it may reach the model.
  const notes = shortString(raw.attachmentNotes, ATTACHMENT_NOTES_CHARS);
  if (notes) context.attachmentNotes = maskUntrusted(notes);
  if (Array.isArray(raw.attachmentPhones)) {
    const phones = raw.attachmentPhones
      .filter((phone): phone is string => typeof phone === "string" && phone.trim().length <= 20)
      .map((phone) => phone.trim())
      .filter((phone) => checkTargetNumber(phone).kind === "ok")
      .slice(0, 3);
    if (phones.length > 0) context.attachmentPhones = phones;
  }
  if (raw.fromAttachment === true) context.fromAttachment = true;
  // SPEC-AGENT-001 REQ-021: only a real boolean true; the server overwrites it with its feature value.
  if (raw.agentRuns === true) context.agentRuns = true;
  if (typeof raw.text !== "string" || raw.text.trim() === "") context.emptyText = true;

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

// @MX:NOTE: [AUTO] SPEC-AGENT-001 REQ-021 (OD-8 (A)): the server, not the app, decides whether task may be read.
// @MX:SPEC: SPEC-AGENT-001 REQ-021
/** The context with agentRuns := (the app asked) && (the server's agent_runs feature is on). */
export function withAgentRuns(context: IntakeContext, featureOn: boolean): IntakeContext {
  return { ...context, agentRuns: context.agentRuns === true && featureOn };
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
  approvalReply?: unknown;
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
  // SPEC-SRV-002 REQ-004: the allowance table is deterministic; a model answer outside it reads as unclear at 0.
  const allowed = known && intentAllowed(raw.intent as Intent, raw.cardAction, context);
  // Without a model the rules never guess a guidance or an approval answer from words (REQ-004 last sentence).
  const rulesInCall = raw.intentSource !== "llm" && callTurn(context);
  const intent: Intent = allowed && !rulesInCall ? (raw.intent as Intent) : "unclear";
  const confidence =
    allowed && !rulesInCall && typeof raw.intentConfidence === "number" && raw.intentConfidence >= 0 && raw.intentConfidence <= 1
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
    approvalReply: intent === "approval_reply" ? { decision: decisionFor(raw.approvalReply, context) } : null,
  };
}

/** SPEC-SRV-002: the sentence is about a live call or an approval card. */
function callTurn(context: IntakeContext): boolean {
  const card = context.pending?.card;
  return card === "inCall" || card === "approval" || context.pending?.call !== undefined;
}

/** Intents an attachment alone (no typed sentence) must never produce (REQ-021, design.md §3.3 third row). */
const NOT_FROM_ATTACHMENT_ALONE: readonly Intent[] = [
  "call",
  "task_cancel",
  "task_edit",
  "schedule_change",
  "card_action",
  "call_guidance",
  "call_hangup",
  // SPEC-AGENT-001 REQ-021: an attachment reading never starts a run by itself.
  "task",
];

// @MX:ANCHOR: [AUTO] The deterministic allowance table for every model intent (design.md §3.3).
// @MX:REASON: SPEC-SRV-002 REQ-004/021: approval and in-call answers only with their card or call, and text read from
// an attachment never starts, cancels or changes anything by itself; the app gates again on its own state.
// @MX:SPEC: SPEC-SRV-002 REQ-004
function intentAllowed(intent: Intent, cardAction: unknown, context: IntakeContext): boolean {
  const card = context.pending?.card;
  if (context.fromAttachment) {
    if (context.emptyText && NOT_FROM_ATTACHMENT_ALONE.includes(intent)) return false;
    const kind = isObject(cardAction) ? cardAction.kind : undefined;
    if (intent === "card_action" && (kind === "start" || kind === "pick")) return false;
  }
  if (intent === "approval_reply") return card === "approval";
  // SPEC-AGENT-001 REQ-021: only when the app shows runs and the server's feature is on (withAgentRuns).
  if (intent === "task") return context.agentRuns === true;
  if (intent === "call_guidance" || intent === "call_hangup") return context.pending?.call !== undefined && card !== "approval";
  return true;
}

/** Audit 3 P1: no approval or rejection without the user's own sentence, and never from an attachment reading. */
function decisionFor(value: unknown, context: IntakeContext): ApprovalReplyDecision {
  const decision = decisionOf(value);
  if ((decision === "approve" || decision === "reject") && (context.fromAttachment || context.emptyText)) return "other";
  return decision;
}

/** Unknown or missing decisions read as "other", which never sends anything. */
function decisionOf(value: unknown): ApprovalReplyDecision {
  const decision = isObject(value) ? value.decision : value;
  return (APPROVAL_DECISIONS as readonly unknown[]).includes(decision) ? (decision as ApprovalReplyDecision) : "other";
}
