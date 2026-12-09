// SPEC-AGENT-001 design.md §2.1: the run model. A run lives apart from CallTask (REQ-001); a phone call is one
// tool of a run (phone.call), started through the existing CallService path.

export type RiskLevel = "R0" | "R1" | "R2" | "R3";
export const RISK_LEVELS: readonly RiskLevel[] = ["R0", "R1", "R2", "R3"];

export type RunStatus =
  | "planning"
  | "awaiting_plan_approval"
  | "running"
  | "awaiting_confirm"
  | "waiting_user"
  | "summarizing"
  | "completed"
  | "failed"
  | "canceled"
  | "refused";

export type CategoryId =
  | "general"
  | "money_transfer_credit" // money transfer, loans, card applications
  | "investment_crypto" // investment and crypto trading
  | "gambling_lottery" // gambling and lottery
  | "medical_prescription" // prescriptions and prescription-only medicine
  | "ticket_opening_rush" // racing for tickets at a hot sale opening
  | "identity_verification" // identity verification and certificates (handed to the user)
  | "account_review_vote" // account sign-up, reviews, votes
  | "adult_illegal"; // adult or illegal content

export type ToolActionId =
  | "phone.call"
  | "web.read"
  | "web.submit"
  | "web.commit"
  | "web.pay"
  | "message.draft"
  | "message.send"
  | "calendar.read"
  | "doc.create";

/** Step arguments after the action's zod shape. `conditions` of phone.call is the only list. */
export type ArgValue = string | number | boolean | string[];
export type StepArgs = Record<string, ArgValue>;

export type RiskReason = "ai" | "unknown" | "tool" | "amount" | "recipient";

export type RunFailureCode =
  | "ai_unavailable"
  | "plan_invalid"
  | "plan_empty"
  | "plan_too_long"
  | "replan_limit"
  | "confirm_declined"
  | "tool_failed"
  | "interrupted"
  | "no_number"
  | "number_blocked"
  | "call_canceled"
  | "call_not_started"
  // SPEC-WEB-001 design.md §2.4: web reading.
  | "search_unavailable"
  | "search_unsafe_action"
  | "query_has_url"
  | "url_blocked"
  | "url_not_sourced"
  | "link_limit"
  | "robots_disallowed"
  | "robots_unavailable"
  | "login_required"
  | "fetch_blocked"
  | "fetch_failed"
  | "fetch_timeout"
  | "too_large"
  | "unsupported_content"
  | "unsupported_charset"
  | "unsupported_encoding"
  | "web_daily_limit"
  | "tool_timeout";

export type CancelReason = "user" | "idle_timeout";

export type RefusalCode = CategoryId | "site_not_allowed" | "site_action_not_allowed";

export type HandoffReason = "identity_verification" | "found_number" | "contact_not_found" | "contact_permission_denied";

export interface PhoneConfirm {
  source: "request" | "contact" | "place";
  sourceLabel: string;
  /** Full number for request/place while pending; for contact only after the app sent it. */
  number?: string;
  contactQuery?: string;
  /** Memory only (place results, up to 3). Never serialized, recorded or logged (epic D-8). */
  candidates?: { label: string; number: string }[];
}

export interface StepConfirm {
  id: string;
  risk: "R2" | "R3";
  question: string;
  preview: string;
  amountWon?: number;
  call?: PhoneConfirm;
  status: "pending" | "approved" | "rejected" | "expired" | "handed_off";
  requestedAt: string;
  expiresAt: string;
  resolvedAt?: string;
  via?: "button" | "spoken" | "ai";
  /** Owner review 1 (OD-2 revision): approved by [시작], the plan card having shown this content in full. */
  approvedAtStart?: boolean;
}

/** What the plan card shows for an R2 step that [시작] approves (REQ-006, owner review 1). */
export interface StartPreview {
  /** Who or where the step reaches ("동생에게", "라 파스타에 전화"). */
  to: string;
  /** The whole text to send / submit / say; nothing is left out or decided later. */
  preview: string;
  /** phone.call: the full number from the request and its source line. */
  number?: string;
  sourceLabel?: string;
}

export interface EvidenceRef {
  id: string;
  kind: "screenshot" | "text";
  mime: string;
  bytes: number;
  sha256: string;
  at: string;
}

export interface RunStep {
  id: string;
  /** Position in the run; equals the position in the approved list (design.md §2.4, audit 3 M-2). */
  index: number;
  tool: ToolActionId;
  args: StepArgs;
  purpose: string;
  proposedRisk: RiskLevel | null;
  risk: RiskLevel;
  riskReasons: RiskReason[];
  category: CategoryId;
  status: "pending" | "awaiting_confirm" | "running" | "done" | "failed" | "skipped" | "refused" | "handoff";
  confirm?: StepConfirm;
  output?: { summary: string };
  evidence: EvidenceRef[];
  callTaskId?: string;
  dependsOn?: number[];
  replanAfter?: boolean;
  handoff?: { reason: HandoffReason };
  previouslyDeclined?: boolean;
  /** Set while the plan is shown: [시작] approves this R2 step as shown, no second confirm (owner review 1). */
  startPreview?: StartPreview;
  /** A replan waiting for re-approval: this step is new, moved, repeated or riskier (design.md §2.4). Cleared on approval. */
  changed?: boolean;
}

export type RecordType =
  | "plan_created"
  | "plan_replanned"
  | "plan_approved"
  | "plan_refused"
  | "step_started"
  | "tool_called"
  | "tool_result"
  | "confirm_requested"
  | "confirm_decided"
  | "handoff_requested"
  | "handoff_done"
  | "run_finished"
  | "run_canceled";

export interface ActionRecord {
  id: string;
  at: string;
  actor: "ai" | "user" | "system";
  type: RecordType;
  stepId?: string;
  tool?: ToolActionId;
  risk?: RiskLevel;
  text: string;
  evidenceId?: string;
}

export interface RunResult {
  outcome: "success" | "partial" | "failed";
  summary: string;
  doneSteps: string[];
  followUps: string[];
}

/** The risk and category a step had when the user (or the R0 auto start) confirmed it (audit 3 M-1). */
export interface ApprovedLevel {
  risk: RiskLevel;
  category: CategoryId;
}

/**
 * Internal: the ordered fingerprint list the user confirmed (duplicates kept). `levels` runs parallel to `list`.
 * usedUpTo = the position after the last processed item; declined = fingerprints of rejected or expired steps.
 */
export interface ApprovedFingerprints {
  list: string[];
  levels: ApprovedLevel[];
  usedUpTo: number;
  approvedBy: "user" | "auto_r0";
  declined: string[];
}

export interface AgentRun {
  id: string;
  version: number;
  planVersion: number;
  status: RunStatus;
  request: string;
  language: "ko" | "en";
  steps: RunStep[];
  records: ActionRecord[];
  result?: RunResult;
  refusal?: { category: RefusalCode; message: string };
  failureCode?: RunFailureCode;
  cancelReason?: CancelReason;
  replans: number;
  planApprovedAt?: string;
  createdAt: string;
  updatedAt: string;
  endedAt?: string;
  approvedFingerprints?: ApprovedFingerprints;
  /** Internal: fingerprints of the R2 steps [시작] approved with their content shown (owner review 1). */
  startApproved?: string[];
  requestNumbers?: string[];
  promptTags?: { plan?: string; result?: string };
}
