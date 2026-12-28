import type { IntentFields, RawIntent } from "./intent.js";
import type { BusyTime } from "./busyTimes.js";
export type Language = "ko" | "en";

export type TaskStatus =
  /** SPEC-SCHED-001 REQ-001: waiting on the server for its callAt; neither a live call nor terminal. */
  | "scheduled"
  | "planning"
  | "awaiting_approval"
  | "dialing"
  | "ringing"
  | "in_progress"
  | "summarizing"
  | "completed"
  | "failed"
  | "canceled";

export type Speaker = "agent" | "callee" | "system";

export interface TranscriptEntry {
  id: string;
  speaker: Speaker;
  text: string;
  at: string;
  /** Spans in `text`, added once after the call (SPEC-SRV-001 REQ-019); absent when there are none. */
  entities?: EntitySpan[];
}

/** A phone number, time or amount inside a text, in UTF-16 positions of that exact text (SPEC-SRV-001 REQ-018). */
export interface EntitySpan {
  kind: "phone" | "time" | "amount";
  start: number;
  end: number;
  /** phone: E.164; time: ISO 8601 with offset; amount: integer won as a string. */
  value: string;
}

/** What a model reports: the words as written in the text plus the value; the server finds the position. */
export interface Mention {
  kind: "time" | "amount";
  text: string;
  value: string | number;
}

export interface CallPlan {
  openingLine: string;
  steps: string[];
  questionsToAsk: string[];
  /** Decisions the agent must not make alone; it pauses the call and asks the user. */
  approvalPoints: string[];
  fallback: string;
  /**
   * SPEC-PROMPT-001 REQ-011 (OD-9 (A)): the facts that, once confirmed on the call, mean it is done (0-3, each at most
   * 80 characters). The call instructions show them under # Done when and the summary judges against them. Absent on
   * plans saved before this field existed; empty for rule plans. Clients may ignore it.
   */
  doneWhen?: string[];
}

export type ApprovalStatus = "pending" | "approved" | "rejected" | "expired";

export type ApprovalDecisionReason = "user_approved" | "user_rejected" | "expired" | "canceled";

/** Result of a mid-call approval pause (user decision or timeout). */
export interface ApprovalDecision {
  approved: boolean;
  comment?: string;
  reason: ApprovalDecisionReason;
}

export interface ApprovalRequest {
  id: string;
  question: string;
  status: ApprovalStatus;
  requestedAt: string;
  resolvedAt?: string;
  expiresAt: string;
  /** Optional guidance the user attached when approving or rejecting. */
  userComment?: string;
  /** SPEC-SRV-001 REQ-015: checked details from the live model; each absent when missing or invalid. */
  kind?: ApprovalKind;
  amountWon?: number;
  options?: string[];
  /**
   * SPEC-AGENT-001 REQ-019: the approval's risk level, derived from `kind` by the server (approvalRisk). Display only:
   * the app gates R3 to buttons; the server's approval handling is unchanged. Absent on approvals saved before it.
   */
  risk?: "R2" | "R3";
}

export type ApprovalKind = "payment" | "fee" | "contract" | "booking_confirm" | "personal_info" | "other";

/** The checked details CallService stores on an approval. */
export interface ApprovalDetails {
  kind?: ApprovalKind;
  amountWon?: number;
  options?: string[];
}

/** `unverified`: a summary no LLM checked against the goal, so it must not claim success (SPEC-OUTCOME-001). */
export type OutcomeResult = "success" | "partial" | "failed" | "unverified";

/** How the outcome was produced. The server attaches it; the LLM is never asked for it. */
export type OutcomeSource = "llm" | "heuristic";

export interface CallOutcome {
  result: OutcomeResult;
  /** Always set on new outcomes. Optional only because tasks saved before this field existed lack it. */
  source?: OutcomeSource;
  summary: string;
  keyFacts: string[];
  followUps: string[];
  /** A date and time the call confirmed. Only on LLM `success`/`partial` outcomes; absent everywhere else (SPEC-FOLLOWUP-001). */
  appointment?: Appointment;
  /** Spans in `summary` (SPEC-SRV-001 REQ-018); only when there is at least one. */
  entities?: EntitySpan[];
  /** SPEC-CHAT-003 REQ-019: 1-3 next steps the summary model picked; LLM outcomes only, absent when none. */
  nextActions?: NextAction[];
}

export type NextActionKind = "add_calendar" | "call_again" | "call_again_changed" | "set_reminder" | "share_result" | "open_map";

/** A follow-up the app can offer as a chip. `label`/`reminder.title` are phone-masked; `followUp` indexes `followUps`. */
export interface NextAction {
  kind: NextActionKind;
  label: string;
  followUp?: number;
  reminder?: {
    title: string;
    /** Always set: a reminder routine repeats (owner web review 2026-12-03). */
    schedule?: { freq: "daily" | "weekly" | "monthly"; time: string; tz: string; weekdays?: number[]; dayOfMonth?: number };
  };
}

/** `startsAt`/`endsAt` are ISO 8601 date-times with an explicit offset (`Z` or `±hh:mm`). */
export interface Appointment {
  title: string;
  startsAt: string;
  endsAt?: string;
}

/**
 * Which call provider placed a task ("simulated", "kat", ...). A plain string so a new provider needs no
 * domain change; stored tasks keep whatever id they were created with.
 */
export type ProviderId = string;

export interface CallTaskInput {
  targetName: string;
  phoneNumber: string;
  goal: string;
  context?: string;
  language: Language;
  requesterName: string;
  callbackNumber?: string;
  /** Constraints the user set apart from the goal (SPEC-SRV-001 REQ-006); absent when there are none. */
  conditions?: string[];
  /** SPEC-SCHED-001 REQ-012/015: who the callee is; absent on tasks created before this SPEC. */
  targetKind?: TargetKind;
}

export interface CallTask extends CallTaskInput {
  id: string;
  /** Internal, SPEC-AUTH-001 REQ-008: the user this task belongs to; never sent to clients or models. */
  userId: string;
  /** Increments on every change. HTTP responses and stream events can arrive out of order; clients keep the highest. */
  version: number;
  status: TaskStatus;
  plan?: CallPlan;
  transcript: TranscriptEntry[];
  approvals: ApprovalRequest[];
  outcome?: CallOutcome;
  error?: string;
  provider: ProviderId;
  /** The provider's own id for the placed call (KAT callId). Lets a restarted server hang the call up. Absent for simulated calls and tasks saved before this field existed. */
  providerCallId?: string;
  createdAt: string;
  updatedAt: string;
  startedAt?: string;
  connectedAt?: string;
  endedAt?: string;
  /** The user tapped the plan card's single start button; the server places the call once planning finishes (SPEC-INTAKE-001). */
  autoStart?: boolean;
  /** Why the automatic start did not happen; cleared by a later successful manual plan approval. */
  autoStartBlocked?: AutoStartBlocked;
  /** Why a failed call failed (SPEC-SRV-001 REQ-022); only on `failed` tasks. */
  failureCode?: FailureCode;
  /** SPEC-SCHED-001 REQ-001: when the user asked the call to be placed (ISO with offset, as sent). Kept after firing. */
  callAt?: string;
  /** Internal: the Idempotency-Key the task was created with; never sent to clients (REQ-004). */
  idempotencyKey?: string;
  /** Internal: SHA-256 of the creating request body; never sent to clients (REQ-004). */
  requestFingerprint?: string;
  /**
   * Internal, SPEC-INTG-001 REQ-019: the user's busy ranges (start/end only) for the call instructions. Never sent to
   * clients; pruned on every save and removed once the task finishes or is rescheduled.
   */
  busyTimes?: BusyTime[];
  /**
   * Internal, SPEC-PROMPT-001 REQ-005 (OD-13 (A)): the prompt tags ("<id>@<version>#<hash8>") the plan, the call and
   * the summary used. Never sent to clients.
   */
  promptTags?: PromptTags;
  /** Internal, SPEC-PROMPT-001 REQ-008: the call used the opening-* file line because the plan's did not disclose the AI. */
  openingLineReplaced?: boolean;
}

export interface PromptTags {
  plan?: string;
  call?: string;
  summary?: string;
}

/** design.md §8.1. The app reads unknown values as "전화를 마치지 못했어요". */
export type FailureCode =
  | "busy"
  | "no_answer"
  | "rejected"
  | "dial_failed"
  | "media_failed"
  | "ai_failed"
  | "no_conversation"
  | "interrupted"
  /** SPEC-SCHED-001 REQ-006: the late window passed before the scheduled call could be placed. */
  | "missed"
  /** SPEC-SCHED-001 REQ-025: the scheduled call could not start at its time; `error` says why. */
  | "schedule_blocked";

export interface AutoStartBlocked {
  code: string;
  message: string;
}

/** How a one-line request was interpreted: by the LLM or by the deterministic rules. */
export type IntakeSource = "llm" | "heuristic";

/** What the brain extracts from a (number-masked) one-line request. It never carries a phone number (REQ-007 (b)). */
export interface IntakeContent {
  targetName: string | null;
  goal: string;
  conditions: string[];
  context: string | null;
  source: IntakeSource;
  /** The place search term the brain proposes (SPEC-PLACE-001 REQ-023); absent when it has none. */
  placeQuery?: string;
  /** SPEC-SRV-001 REQ-009: present only when the model gave a valid value; the service fills the defaults. */
  targetKind?: TargetKind;
  nearby?: boolean;
  /** The model's raw call time; the service checks it and derives callAtRequested. */
  callAt?: string | null;
  mentions?: Mention[];
  /** SPEC-SCHED-001 REQ-011: the model's raw value, present only when it was an array; CallService checks each item. */
  contactQueries?: unknown[];
  /** SPEC-INTENT-001 REQ-002: the brain's raw intent answer; CallService checks every field (domain/intent.ts). */
  intent?: RawIntent;
  /**
   * SPEC-MEM-001 design.md §3.3: the model's raw request / carry (context variant) and memoryUsed / memoryCandidate
   * (memory variant); only keys the model gave, only in those variants. CallService checks every one.
   */
  contextAnswer?: RawContextAnswer;
}

/** SPEC-MEM-001: unchecked on purpose, like RawIntent; a bad key costs only itself. */
export interface RawContextAnswer {
  request?: unknown;
  carry?: unknown;
  memoryUsed?: unknown;
  memoryCandidate?: unknown;
}

export type TargetKind = "business" | "person" | "unknown";

/** The plan-card draft returned by POST /v1/intake. No task is created (SPEC-INTAKE-001 REQ-001, REQ-003). */
export interface IntakeDraft {
  targetName: string | null;
  /** E.164, taken only from the request text or from a counterparty who answered before. */
  phoneNumber: string | null;
  goal: string;
  conditions: string[];
  context: string | null;
  language: Language;
}

export type IntakeMissingField = "targetName" | "phoneNumber" | "goal";

export interface IntakeResult extends IntentFields {
  draft: IntakeDraft;
  missing: IntakeMissingField[];
  /** SPEC-SRV-002 REQ-020 (OD-14 (A)): text → history → the one attachment number. */
  phoneSource: "text" | "history" | "attachment" | null;
  numberIssue: "blocked" | null;
  source: IntakeSource;
  /** Place name or category only, for place search; never stored or logged (SPEC-PLACE-001 REQ-023, REQ-024). */
  placeQuery: string | null;
  /** SPEC-SRV-001 REQ-009: always present on new servers. */
  targetKind: TargetKind;
  placeQuerySource: "llm" | "rule" | null;
  nearby: boolean;
  callAt: string | null;
  callAtRequested: boolean;
  entities: EntitySpan[];
  /** SPEC-SCHED-001 REQ-011: names to search in the phone's contacts; [] unless targetKind is "person". */
  contactQueries: string[];
  /** SPEC-MEM-001 design.md §3.3 (context variant only): the standalone errand of a task / lookup / call. */
  request?: string | null;
  /** SPEC-MEM-001 (context variant only): the ongoing topic in one line, after the memory gate. */
  carry?: string | null;
  /** SPEC-MEM-001 (memory variant only): ids of the saved facts used, after the gate and its corrections. */
  memoryUsed?: string[];
  memoryCandidate?: { kind: "told" | "noticed"; category: "about_me" | "places" | "people" | "preferences"; text: string } | null;
  memoryRefused?: "sensitive";
  /** SPEC-MEM-001 design.md §3.8-3: the gate stopped the place search; the app opens the card without searching. */
  placeSearchHold?: true;
}

/** SPEC-SRV-001 REQ-013: is the first callable place what the user asked for, found in a clear area? */
export type PlaceRelevance = "relevant" | "not_relevant" | "unknown";

/** The only place data the relevance task sees. */
export interface PlaceJudgeInput {
  query: string;
  usedNear: boolean;
  first: { name: string; category: string | null; address: string | null };
}

/** Execution options for task creation, kept apart from the task input itself. */
export interface CreateTaskOptions {
  autoStart?: boolean;
  /** Set when the request carried an Idempotency-Key (SPEC-SRV-001 REQ-004). */
  idempotency?: { key: string; fingerprint: string };
  /** SPEC-SCHED-001 REQ-002: place the call at this time instead of now; checked by CallService. */
  callAt?: string;
  /** SPEC-INTG-001 REQ-019: busy ranges; shape-checked and pruned by CallService after the key lookup. */
  busyTimes?: BusyTime[];
}

export const ACTIVE_CALL_STATUSES: readonly TaskStatus[] = ["dialing", "ringing", "in_progress"];
export const TERMINAL_STATUSES: readonly TaskStatus[] = ["completed", "failed", "canceled"];

export function isActiveCall(status: TaskStatus): boolean {
  return ACTIVE_CALL_STATUSES.includes(status);
}

export function isTerminal(status: TaskStatus): boolean {
  return TERMINAL_STATUSES.includes(status);
}
