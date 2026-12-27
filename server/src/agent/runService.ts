import { randomUUID } from "node:crypto";
import { IDEMPOTENCY_WINDOW_MS } from "../domain/idempotency.js";
import type { UserQuota } from "../domain/userQuota.js";
import type { PlaceSearch } from "../places/placeSearch.js";
import { logger as defaultLogger, type Logger } from "../logger.js";
import { type AllowlistEntry, PRACTICE_ALLOWLIST, assertAllowlist } from "./allowlist.js";
import type { EvidenceStore } from "./evidenceStore.js";
import { acceptReplan, approveSteps, markProcessed, rewriteSteps, stepFingerprint } from "./fingerprint.js";
import { OUTPUT_CHARS, RECORD_CHARS, maskRecordText } from "./mask.js";
import { checkContactNumber, decidePhoneSource, placeCandidates, sourceLabel } from "./numberSource.js";
import type { PlannedStep } from "./planCheck.js";
import type { PlanAnswer, PlanRequest, ResultAnswer, RunPlanner } from "./planner.js";
import { type GateOutcome, type GatedStep, gatePlan } from "./planGate.js";
import { REGISTRY, availableActions } from "./registry.js";
import { type RunStore, retentionDecision } from "./runStore.js";
import { startCovers, startPreview } from "./startCover.js";
import { assertRunTransition, isTerminalRun } from "./stateMachine.js";
import { createFakeTools } from "./tools/fakeTools.js";
import { type CallStarter, createPhoneTool } from "./tools/phoneTool.js";
import type { ToolAdapter, ToolContext, ToolOutput } from "./tools/toolAdapter.js";
import type {
  ActionRecord,
  AgentRun,
  RunSource,
  SourceKindLabel,
  CancelReason,
  HandoffReason,
  PhoneConfirm,
  RecordType,
  RunFailureCode,
  RunResult,
  RunStatus,
  RunStep,
  StepArgs,
  ToolActionId,
} from "./types.js";
import { groundComparison, parseComparisonInput } from "./web/grounding.js";
import { RunProvenance } from "./web/provenance.js";
import { isPracticeHost } from "./web/practiceRoute.js";
import { checkFirstQuery, checkReplanQuery } from "./web/searchQuery.js";
import { alignRequestText, prepareRequest, recordUrl } from "./web/urlMask.js";
import { MEMORY_BLOCKED_NOTE, memoryStepGate } from "./memoryStepGate.js";
import { type MemoryItem, parseIntakeContext, parseMemoryItems, stripContactLike } from "../domain/intent.js";
import { checkUrlShape } from "./web/url.js";

// SPEC-AGENT-001 M2 (REQ-001, 004, 006~010, 012~015, 017, 018): the run executor. Every decision about plans, risk,
// sites, fingerprints and numbers is a call into the M1 pure gates; this class only applies their outcomes, keeps the
// state machine honest (assertRunTransition on every move), records what happened and talks to the ports.

export const MAX_REPLANS = 2;
/** SPEC-WEB-001 REQ-018: step time limits for the real web tools (fake tools keep toolTimeoutMs, phone.call none). */
export const WEB_READ_TIMEOUT_MS = 30_000;
export const WEB_SEARCH_TIMEOUT_MS = 40_000;
/** §B.4 (owner decision 2026-12-09): a direct read refused by robots or the site goes to a replan, not a failed run. */
const READ_REFUSALS: ReadonlySet<RunFailureCode> = new Set(["robots_disallowed", "robots_unavailable", "fetch_blocked"]);
/** The fixed server line a replan receives after a refused direct read (§B.4); never page text. */
export const READ_REFUSED_NOTE = "직접 읽기가 막혔어요. 같은 정보는 web.search로 찾아 주세요";
/** §B.4: the line the summary ends with when a refused direct read was replaced by a search. */
export const SEARCH_INSTEAD_NOTE = { ko: "직접 읽기를 막아서 검색 결과로 확인했어요.", en: "Direct reading was blocked, so this was checked from search results." } as const;
/** design.md §2.3: sources a result lists. */
export const RESULT_SOURCES = 10;
/** Model input cap for one finished step's output (design.md §2.5). */
const TOOL_OUTPUT_CHARS = 4000;
const RESULT_FOLLOW_UPS = 3;
const SWEEP_INTERVAL_MS = 60 * 60 * 1000;
const ACTIVE_CALL = new Set(["dialing", "ringing", "in_progress"]);
const ENDED_CALL = new Set(["completed", "failed", "canceled"]);
const VIAS = ["button", "spoken", "ai"] as const;
const CONTACT_HANDOFFS = ["contact_not_found", "contact_permission_denied"] as const;

export class RunServiceError extends Error {
  constructor(
    readonly statusCode: number,
    readonly code: string,
    message: string,
    /** 409 plan_changed carries the current run (REQ-006). */
    readonly run?: AgentRun,
  ) {
    super(message);
  }
}

/** SPEC-AUTH-001 REQ-009: both name the owner of the run. */
export type RunEvent = { userId: string } & ({ type: "run.updated"; run: AgentRun } | { type: "run.deleted"; runId: string });

export interface ConfirmInput {
  confirmId?: unknown;
  decision?: unknown;
  via?: unknown;
  contactNumber?: unknown;
  numberChoice?: unknown;
  reason?: unknown;
}

export interface RunServiceOptions {
  store: RunStore;
  evidence: EvidenceStore;
  /** Absent: every run ends failed(ai_unavailable); there is no rule planner (REQ-003). */
  planner?: RunPlanner;
  /** The existing CallService behind the CallStarter port; absent means phone.call cannot run. */
  calls?: CallStarter;
  places?: PlaceSearch;
  realCalls: boolean;
  /** Defaults to the practice list off real-call servers and to the (empty) server list on them (OD-6). */
  allowlist?: readonly AllowlistEntry[];
  /** Test and later-SPEC overrides per action. */
  tools?: Partial<Record<ToolActionId, ToolAdapter>>;
  confirmTimeoutMs?: number;
  callStartTimeoutMs?: number;
  toolTimeoutMs?: number;
  recordDays?: number;
  idleDays?: number;
  /** Name the call agent speaks for; POST /v1/runs has no field for it yet (M4 decides). */
  requesterName?: string;
  /** SPEC-WEB-001: practice web setting (WEB_FETCH_FAKE, evals): practice host names are bare domains and URL shapes. */
  practiceWeb?: boolean;
  /** SPEC-AUTH-001 REQ-012: one user's limits (run creations, place searches of a run); absent in the static mode. */
  quota?: UserQuota;
  /** SPEC-AUTH-001 design.md §7.1: users being withdrawn; no new run starts for them. */
  closing?: ReadonlySet<string>;
  clock?: () => Date;
  logger?: Logger;
}

const TEXT = {
  placeLimit: { ko: "오늘 쓸 수 있는 장소 검색 횟수를 모두 썼어요.", en: "Today's place searches are used up." },
  handoff: {
    identity_verification: { ko: "이 단계는 직접 해 주세요(본인 인증·인증서).", en: "Please do this step yourself (identity verification)." },
    found_number: {
      ko: "페이지에서 찾은 번호로는 콜비가 걸지 않아요. 번호를 확인해 직접 걸어 주세요.",
      en: "Kolbi does not call a number found on a page. Please check it and call yourself.",
    },
    contact_not_found: { ko: "연락처에서 번호를 찾지 못했어요. 직접 걸어 주세요.", en: "No number was found in your contacts. Please call yourself." },
    contact_permission_denied: { ko: "연락처에서 번호를 찾지 못했어요. 직접 걸어 주세요.", en: "No number was found in your contacts. Please call yourself." },
  } satisfies Record<HandoffReason, { ko: string; en: string }>,
};

type Lang = "ko" | "en";
const str = (value: unknown): string => (typeof value === "string" ? value : "");

/** What is ordered or paid for; a missing amount is said out loud. A known one is the app's own line (`amountWon`). */
function moneyPreview(args: RunStep["args"], ko: boolean): string {
  const item = str(args.item);
  if (typeof args.amountWon === "number") return item;
  return `${item}\n${ko ? "금액: 아직 확인하지 못했어요" : "Amount: not known yet"}`;
}

function confirmTexts(step: RunStep, language: Lang): { question: string; preview: string } {
  const a = step.args;
  const ko = language === "ko";
  switch (step.tool) {
    case "phone.call":
      return {
        question: ko ? `${str(a.target)}에 전화할까요?` : `Call ${str(a.target)}?`,
        preview: [str(a.goal), ...(Array.isArray(a.conditions) ? a.conditions : [])].join("\n"),
      };
    case "message.send":
      return { question: ko ? `${str(a.recipient)}에게 보낼까요?` : `Send to ${str(a.recipient)}?`, preview: str(a.content) };
    case "web.submit":
      return { question: ko ? `${str(a.site)}에 '${str(a.form)}' 양식을 낼까요?` : `Submit '${str(a.form)}' on ${str(a.site)}?`, preview: str(a.content) };
    case "web.commit":
      return { question: ko ? `${str(a.site)}에서 '${str(a.item)}'을 확정할까요?` : `Confirm '${str(a.item)}' on ${str(a.site)}?`, preview: moneyPreview(a, ko) };
    case "web.pay":
      return { question: ko ? `${str(a.site)}에서 '${str(a.item)}'을 결제할까요?` : `Pay for '${str(a.item)}' on ${str(a.site)}?`, preview: moneyPreview(a, ko) };
    default:
      return { question: ko ? `'${step.purpose}' 단계를 진행할까요?` : `Go ahead with '${step.purpose}'?`, preview: step.purpose };
  }
}

const fingerprintOf = (step: Pick<RunStep, "tool" | "args" | "replanAfter" | "risk" | "category" | "optional">) => ({
  fingerprint: stepFingerprint({ tool: step.tool, args: step.args, replanAfter: step.replanAfter === true, optional: step.optional === true }),
  risk: step.risk,
  category: step.category,
});

/** SPEC-WEB-001: what a run keeps in server memory only (a restart ends running runs as interrupted, nothing to restore). */
interface WebState {
  provenance: RunProvenance;
  /** Fingerprints of the first plan: their web.search queries were written before any tool output (REQ-023). */
  firstPlan: Set<string>;
  /** The fixed server line for the next replan (query gate or refused read), cleared when used. */
  note?: string;
  /** A direct read was refused by robots or the site (§B.4): a later search result gets the disclosure line. */
  refusedRead?: true;
  /**
   * Pages and search sources the finished steps used, in order, host and path only, with the step that used each.
   * `key` is the source key (query included), kept here to tell pages apart and never shown (audit F9).
   */
  sources: (RunSource & { stepId: string; key?: string })[];
}

/** The last record line of a run (screen check 1, finding 8); the failure code stays on the run itself. */
const FINISHED: Record<"completed" | "failed" | "refused", Record<Lang, (code?: string) => string>> = {
  completed: { ko: () => "다 마쳤어요.", en: () => "Completed." },
  failed: { ko: () => "마치지 못했어요.", en: (code) => (code ? `Failed (${code}).` : "Failed.") },
  refused: { ko: () => "할 수 없는 부탁이라 멈췄어요.", en: () => "Refused." },
};

/** Other system lines the user reads in the record (screen check 1, finding 8): no bare English codes in a Korean run. */
const SYSTEM_LINE = {
  idle: { ko: "오래 답이 없어 멈췄어요.", en: "Canceled (idle_timeout)." },
  replanFailed: { ko: (_code: string) => "남은 단계를 다시 계획하지 못했어요.", en: (code: string) => `Replan failed (${code}).` },
} as const;

/** The site a web step looked at, for the cheapest line (screen check 1, finding 5): a read's host or a search's site. */
function stepSite(step: RunStep): string | undefined {
  if (step.tool === "web.search") return typeof step.args.site === "string" ? step.args.site : undefined;
  if (step.tool !== "web.read" || typeof step.args.url !== "string") return undefined;
  try {
    return new URL(step.args.url).hostname;
  } catch {
    return undefined;
  }
}

export class RunService {
  private readonly store: RunStore;
  private readonly evidence: EvidenceStore;
  private readonly planner?: RunPlanner;
  private readonly calls?: CallStarter;
  private readonly places?: PlaceSearch;
  private readonly realCalls: boolean;
  private readonly allowlist: readonly AllowlistEntry[];
  private readonly tools: Partial<Record<ToolActionId, ToolAdapter>>;
  private readonly confirmTimeoutMs: number;
  private readonly toolTimeoutMs: number;
  private readonly limits: { recordDays: number; idleDays: number };
  private readonly requesterName: string | undefined;
  private readonly clock: () => Date;
  private readonly log: Logger;

  private readonly listeners = new Set<(event: RunEvent) => void>();
  /** One driver per run at a time; `again` asks it to look once more when it ends. */
  private readonly drives = new Map<string, Promise<void>>();
  private readonly again = new Set<string>();
  /** Aborts a run's in-flight tool or model call on cancel / delete. */
  private readonly controllers = new Map<string, AbortController>();
  private readonly confirmTimers = new Map<string, NodeJS.Timeout>();
  /** Masked tool output for replan input (memory only; the record keeps 500 characters). */
  private readonly outputs = new Map<string, Map<string, string>>();
  private readonly web = new Map<string, WebState>();
  private readonly practiceWeb: boolean;
  private readonly quota: UserQuota | undefined;
  private readonly closing: ReadonlySet<string> | undefined;
  private readonly idempotency = new Map<string, { fingerprint: string; at: number; run: Promise<AgentRun> }>();
  private sweepTimer: NodeJS.Timeout | undefined;
  private shuttingDown = false;

  constructor(options: RunServiceOptions) {
    this.store = options.store;
    this.evidence = options.evidence;
    this.planner = options.planner;
    this.calls = options.calls;
    this.places = options.places;
    this.realCalls = options.realCalls;
    this.allowlist = options.allowlist ?? (options.realCalls ? [] : PRACTICE_ALLOWLIST);
    // REQ-011: a list that breaks the commerce rules never starts.
    assertAllowlist(this.allowlist);
    this.confirmTimeoutMs = options.confirmTimeoutMs ?? 600_000;
    this.toolTimeoutMs = options.toolTimeoutMs ?? 10_000;
    this.limits = { recordDays: options.recordDays ?? 30, idleDays: options.idleDays ?? 7 };
    this.requesterName = options.requesterName;
    this.practiceWeb = options.practiceWeb ?? false;
    this.quota = options.quota;
    this.closing = options.closing;
    this.clock = options.clock ?? (() => new Date());
    this.log = options.logger ?? defaultLogger;
    this.tools = {
      ...createFakeTools(),
      ...(options.calls && { "phone.call": createPhoneTool(options.calls, { callStartTimeoutMs: options.callStartTimeoutMs ?? 600_000 }) }),
      ...options.tools,
    };
  }

  // ── public API ────────────────────────────────────────────────────────────

  subscribe(listener: (event: RunEvent) => void): () => void {
    this.listeners.add(listener);
    return () => this.listeners.delete(listener);
  }

  /** SPEC-WEB-001 REQ-017: the actions this service runs with real adapters, sorted (the start log, features). */
  realTools(): ToolActionId[] {
    return (Object.keys(this.tools) as ToolActionId[]).filter((id) => this.tools[id]?.kind === "real").sort();
  }

  // @MX:NOTE: [AUTO] Every method the HTTP layer may call takes the acting user first and goes through listByUser or
  // getOwned; recover, sweep and the driver work on every user's runs by the record they hold.
  // @MX:SPEC: SPEC-AUTH-001 REQ-008
  /** The user's newest 50. */
  list(userId: string): AgentRun[] {
    return this.store.listByUser(userId).slice(0, 50);
  }

  /** Every user's runs, for the start log: a count only. */
  countAll(): number {
    return this.store.listAll().length;
  }

  /** Another user's run is the same 404 as a missing one. */
  get(userId: string, id: string): AgentRun {
    const run = this.store.getOwned(userId, id);
    if (!run) throw new RunServiceError(404, "not_found", "Run not found");
    return run;
  }

  /** Resolves once no driver is working on the run (tests, shutdown). */
  async settled(id: string): Promise<void> {
    for (let drive = this.drives.get(id); drive; drive = this.drives.get(id)) await drive;
  }

  /** POST /v1/runs answers 503 before reading the body once shutdown began (same order as POST /v1/tasks). */
  ensureAcceptingWork(): void {
    if (this.shuttingDown) throw new RunServiceError(503, "shutting_down", "서버가 종료 중입니다. 잠시 후 다시 시도해 주세요.");
  }

  /** REQ-001, REQ-003: plans the request and returns the run in its first post-planning state. */
  async create(
    userId: string,
    input: { text: unknown; language?: unknown; requesterName?: unknown; said?: unknown; context?: unknown; memory?: unknown },
  ): Promise<AgentRun> {
    if (this.shuttingDown) throw new RunServiceError(503, "shutting_down", "서버가 종료 중입니다. 잠시 후 다시 시도해 주세요.");
    if (this.closing?.has(userId)) throw new RunServiceError(409, "withdrawal_in_progress", "This account is being withdrawn");
    if (typeof input.text !== "string" || input.text.trim() === "" || [...input.text].length > 500) {
      throw new RunServiceError(400, "invalid_request", "text must be 1-500 characters");
    }
    // Before anything is stored or planned; createOnce only gets here for a new run, so a replay costs nothing.
    if (this.quota && !this.quota.take(userId, "run_create")) throw new RunServiceError(429, "daily_limit", "Daily limit reached");
    const language: Lang = input.language === "en" ? "en" : "ko";
    // SPEC-WEB-001 REQ-024: URLs out first (they become [주소n] and sources), then numbers, then masking.
    const provenance = this.newProvenance();
    // SPEC-MEM-001 design.md §3.4: with `said`, numbers, links and bare domains come only from what the user typed;
    // the standalone request text gets only those placeholders.
    const said = typeof input.said === "string" && input.said.trim() !== "" && [...input.said.trim()].length <= 500 ? input.said.trim() : undefined;
    const prepared = prepareRequest(said ?? input.text.trim(), provenance, { practice: this.practiceWeb });
    const masked = said === undefined ? prepared.masked : alignRequestText(input.text.trim(), prepared, { practice: this.practiceWeb });
    const numbers = prepared.numbers;
    const context = runContextOf(input.context);
    const memory = runMemoryOf(input.memory);
    const at = this.now();
    const run: AgentRun = {
      id: randomUUID(),
      userId,
      version: 0,
      planVersion: 1,
      status: "planning",
      request: maskRecordText(masked, 500),
      language,
      steps: [],
      records: [],
      replans: 0,
      createdAt: at,
      updatedAt: at,
      ...(numbers.length > 0 && { requestNumbers: numbers }),
      ...(said !== undefined && { said: maskRecordText(prepared.masked, 500) }),
      ...(context && { context }),
      ...(memory && { memory, memoryUsed: memory.map((item) => item.id) }),
    };
    this.web.set(run.id, { provenance, firstPlan: new Set(), sources: [] });
    this.persist(run);
    this.logStatus(run);

    const answer = await this.askCheckedPlan(run, { kind: "plan" });
    if (run.status !== "planning" || this.store.get(run.id) !== run) return run;
    if (!answer.ok) {
      this.fail(run, "blocked" in answer ? "plan_invalid" : "ai_unavailable");
      return run;
    }
    if (answer.promptTag) run.promptTags = { ...run.promptTags, plan: answer.promptTag };
    this.applyFirstPlan(run, gatePlan(answer.value, { realCalls: this.realCalls, allowlist: this.allowlist, language, sources: this.sourcesOf(run) }));
    return run;
  }

  /**
   * POST /v1/runs with an Idempotency-Key (design.md §4, same 24-hour window as /v1/tasks): the same key and body
   * gives the same user the first run (replayed), the same key with another body is 409. A second request that arrives while
   * the first is still planning waits for the same run. Keys live in memory only.
   */
  // @MX:DEBT: [AUTO] Idempotency keys for runs are kept in memory, not on the run.
  // @MX:CEILING: A retry after a server restart with the same key plans a second run (nothing runs before approval except R0).
  // @MX:UPGRADE: Store the key on the run (and strip it in publicRun) if apps retry run creation across restarts.
  async createOnce(
    userId: string,
    input: { text: unknown; language?: unknown; said?: unknown; context?: unknown; memory?: unknown },
    idempotency: { key: string; fingerprint: string },
  ): Promise<{ run: AgentRun; replayed: boolean }> {
    this.ensureAcceptingWork();
    const now = this.clock().getTime();
    for (const [key, entry] of this.idempotency) if (now - entry.at > IDEMPOTENCY_WINDOW_MS) this.idempotency.delete(key);
    // SPEC-AUTH-001 REQ-010: keys belong to a user; a header value cannot hold the separator.
    const ownKey = `${userId}\u0000${idempotency.key}`;
    const hit = this.idempotency.get(ownKey);
    if (hit) {
      if (hit.fingerprint !== idempotency.fingerprint) {
        throw new RunServiceError(409, "idempotency_key_reused", "This Idempotency-Key was used with a different request");
      }
      const first = await hit.run;
      return { run: this.store.get(first.id) ?? first, replayed: true };
    }
    const created = this.create(userId, input);
    this.idempotency.set(ownKey, { fingerprint: idempotency.fingerprint, at: now, run: created });
    created.catch(() => this.idempotency.delete(ownKey));
    return { run: await created, replayed: false };
  }

  /** REQ-006: every plan approval carries the planVersion the user saw. */
  approvePlan(userId: string, id: string, version: unknown): AgentRun {
    const run = this.get(userId, id);
    if (typeof version !== "number" || !Number.isInteger(version)) throw new RunServiceError(400, "invalid_request", "version is required");
    if (run.status !== "awaiting_plan_approval") throw new RunServiceError(409, "invalid_state", "The plan is not waiting for approval");
    if (version !== run.planVersion) throw new RunServiceError(409, "plan_changed", "The plan changed", run);

    const state = run.approvedFingerprints;
    run.approvedFingerprints = state
      ? acceptReplan(state, run.steps.slice(state.usedUpTo).map(fingerprintOf), "user")
      : approveSteps(run.steps.map(fingerprintOf), "user");
    // Owner review 1 (OD-2 revision): the R2 steps the card showed in full are approved by this [시작].
    run.startApproved = run.steps.filter((step) => step.startPreview !== undefined && step.status === "pending").map((step) => fingerprintOf(step).fingerprint);
    for (const step of run.steps) delete step.changed;
    run.planApprovedAt = this.now();
    this.record(run, "plan_approved", "user", run.language === "ko" ? `계획 ${run.planVersion}판을 확인했어요.` : `Plan version ${run.planVersion} approved.`);
    this.transition(run, "running");
    this.persist(run);
    this.kick(run.id);
    return run;
  }

  // @MX:ANCHOR: [AUTO] The only way a user decision reaches an R2/R3 step (REQ-006, REQ-018).
  // @MX:REASON: The check order (via, confirmId, open confirmation, ai, button) is what keeps R3 to buttons and stale cards out.
  // @MX:SPEC: SPEC-AGENT-001 REQ-006
  confirmStep(userId: string, id: string, stepId: string, input: ConfirmInput): AgentRun {
    const run = this.get(userId, id);
    const step = run.steps.find((s) => s.id === stepId);
    if (!step) throw new RunServiceError(404, "not_found", "Step not found");
    if (input.via === undefined || input.via === null) throw new RunServiceError(400, "via_required", "via is required");
    if (!(VIAS as readonly unknown[]).includes(input.via)) throw new RunServiceError(400, "invalid_request", "via is not valid");
    const via = input.via as (typeof VIAS)[number];
    if (typeof input.confirmId !== "string" || input.confirmId === "") throw new RunServiceError(400, "invalid_request", "confirmId is required");
    if (input.decision !== "approve" && input.decision !== "reject" && input.decision !== "handoff") {
      throw new RunServiceError(400, "invalid_request", "decision is not valid");
    }
    const confirm = step.confirm;
    if (run.status !== "awaiting_confirm" || step.status !== "awaiting_confirm" || !confirm || confirm.status !== "pending" || confirm.id !== input.confirmId) {
      throw new RunServiceError(409, "confirm_closed", "This confirmation is no longer open");
    }

    if (input.decision === "handoff") {
      const reason = input.reason;
      if (step.tool !== "phone.call" || confirm.call?.source !== "contact" || !(CONTACT_HANDOFFS as readonly unknown[]).includes(reason)) {
        throw new RunServiceError(400, "invalid_request", "handoff is only for a contact-source call with a reason");
      }
      this.closeConfirm(run, step, "handed_off", via);
      this.record(run, "confirm_decided", "user", run.language === "ko" ? "직접 걸기로 했어요." : "The user will call.", step);
      this.handOff(run, step, reason as (typeof CONTACT_HANDOFFS)[number]);
      return run;
    }

    if (input.decision === "reject") {
      this.closeConfirm(run, step, "rejected", via);
      this.record(run, "confirm_decided", "user", run.language === "ko" ? "하지 않기로 했어요." : "Declined.", step);
      this.skipDeclined(run, step);
      return run;
    }

    if (via === "ai") throw new RunServiceError(400, "ai_not_allowed", "R2 and R3 steps need the user");
    if (confirm.risk === "R3" && via !== "button") throw new RunServiceError(400, "button_required", "R3 steps are confirmed with a button");

    if (confirm.call) {
      const chosen = this.chooseNumber(confirm.call, input);
      if (chosen === "blocked") {
        this.closeConfirm(run, step, "approved", via);
        step.status = "failed";
        this.processed(run, step);
        this.fail(run, "number_blocked");
        return run;
      }
      confirm.call.number = chosen;
    }
    this.closeConfirm(run, step, "approved", via);
    this.record(run, "confirm_decided", "user", run.language === "ko" ? `확인했어요(${via}).` : `Approved (${via}).`, step);
    step.status = "pending";
    this.transition(run, "running");
    this.persist(run);
    this.kick(run.id);
    return run;
  }

  /** REQ-010: [다 했어요] after a hand-off. */
  handoffDone(userId: string, id: string): AgentRun {
    const run = this.get(userId, id);
    if (run.status !== "waiting_user") throw new RunServiceError(409, "invalid_state", "The run is not waiting for the user");
    this.record(run, "handoff_done", "user", run.language === "ko" ? "직접 했어요." : "Done by the user.");
    this.transition(run, "running");
    this.persist(run);
    this.kick(run.id);
    return run;
  }

  /** REQ-001 (D-C, N-7): ends the run and cancels its unfinished call tasks through the existing CallService.cancel. */
  async cancel(userId: string, id: string): Promise<AgentRun> {
    return this.cancelRun(this.get(userId, id), "user");
  }

  private async cancelRun(run: AgentRun, reason: CancelReason): Promise<AgentRun> {
    if (isTerminalRun(run.status)) return run;
    this.clearConfirmTimer(run.id);
    for (const step of run.steps) {
      if (step.status === "awaiting_confirm" && step.confirm?.status === "pending") {
        this.closeConfirm(run, step, "expired");
        step.status = "skipped";
      } else if (step.status === "running") {
        step.status = "failed";
      }
    }
    run.cancelReason = reason;
    this.controllers.get(run.id)?.abort();
    this.transition(run, "canceled");
    run.endedAt = this.now();
    this.record(run, "run_canceled", reason === "user" ? "user" : "system", reason === "user" ? (run.language === "ko" ? "취소했어요." : "Canceled.") : SYSTEM_LINE.idle[run.language]);
    this.persist(run);
    this.cleanup(run.id);
    await this.cancelCalls(run, { activeToo: true });
    return run;
  }

  /** REQ-014: DELETE /v1/runs/:id removes the run, its records and its evidence folder. */
  async delete(userId: string, id: string): Promise<void> {
    const run = this.get(userId, id);
    if (!isTerminalRun(run.status)) await this.cancelRun(run, "user");
    this.store.delete(id);
    await this.evidence.deleteRun(id);
    this.cleanup(id);
    this.outputs.delete(id);
    this.emit({ type: "run.deleted", userId: run.userId, runId: id });
  }

  async readEvidence(userId: string, id: string, evidenceId: string): Promise<{ mime: string; bytes: Buffer } | undefined> {
    const run = this.store.getOwned(userId, id);
    const ref = run?.steps.flatMap((step) => step.evidence).find((e) => e.id === evidenceId);
    if (!run || !ref) return undefined;
    const bytes = await this.evidence.read(id, ref);
    return bytes ? { mime: ref.mime, bytes } : undefined;
  }

  // @MX:NOTE: [AUTO] Runs after CallService.recoverInterruptedTasks (index.ts order, AC-001c): that hangs up live calls
  // and leaves awaiting_approval tasks, which are canceled here when an interrupted run made them.
  // @MX:SPEC: SPEC-AGENT-001 REQ-001
  /** Restart: running / awaiting_confirm (and planning) runs end as failed(interrupted); nothing is re-run. */
  async recover(): Promise<void> {
    for (const run of this.store.listAll()) {
      if (run.status === "summarizing") {
        this.complete(run, undefined);
        continue;
      }
      if (run.status !== "running" && run.status !== "awaiting_confirm" && run.status !== "planning") continue;
      for (const step of run.steps) {
        if (step.status === "awaiting_confirm") {
          if (step.confirm?.status === "pending") this.closeConfirm(run, step, "expired");
          step.status = "skipped";
        } else if (step.status === "running") {
          step.status = "failed";
        }
      }
      this.fail(run, "interrupted");
      await this.cancelCalls(run, { activeToo: false });
    }
  }

  /** REQ-014: deletes runs past AGENT_RECORD_DAYS and cancels runs idle past AGENT_IDLE_DAYS. */
  async sweep(): Promise<void> {
    const now = this.clock();
    for (const run of this.store.listAll()) {
      const decision = retentionDecision(run, now, this.limits);
      if (decision === "delete") {
        this.store.delete(run.id);
        await this.evidence.deleteRun(run.id);
        this.outputs.delete(run.id);
        this.emit({ type: "run.deleted", userId: run.userId, runId: run.id });
        this.log.info({ op: "agent_run", runId: run.id, status: "deleted", reason: "retention" }, "Run deleted");
      } else if (decision === "idle") {
        await this.cancelRun(run, "idle_timeout");
      }
    }
  }

  start(): void {
    if (this.sweepTimer) return;
    this.sweepTimer = setInterval(() => void this.sweep().catch(() => {}), SWEEP_INTERVAL_MS);
    this.sweepTimer.unref?.();
  }

  stop(): void {
    clearInterval(this.sweepTimer);
    this.sweepTimer = undefined;
    for (const timer of this.confirmTimers.values()) clearTimeout(timer);
    this.confirmTimers.clear();
  }

  // ── withdrawal (SPEC-AUTH-001 design.md §7.1) ───────────────────────────

  /** Step 3: cancels the user's unfinished runs and the calls they made. */
  async stopUser(userId: string): Promise<void> {
    for (const run of this.store.listByUser(userId)) if (!isTerminalRun(run.status)) await this.cancelRun(run, "user");
  }

  /** Step 4: resolves when no driver works on a run of the user any more (a tool that ignores the abort included). */
  async settleUser(userId: string): Promise<void> {
    await Promise.all(this.store.listByUser(userId).map((run) => this.settled(run.id)));
  }

  /** Step 5, after the rows: the evidence folders and what memory holds of these runs and of the user (design.md §4.3). */
  async forgetUser(userId: string, runIds: readonly string[]): Promise<void> {
    for (const id of runIds) {
      this.cleanup(id);
      this.outputs.delete(id);
      this.again.delete(id);
      this.drives.delete(id);
    }
    for (const key of this.idempotency.keys()) if (key.startsWith(`${userId}\u0000`)) this.idempotency.delete(key);
    await Promise.all(runIds.map((id) => this.evidence.deleteRun(id)));
  }

  /** Shutdown step 0 (E-4): no new run and no new step from now on; a restart marks unfinished runs interrupted. */
  beginShutdown(): void {
    this.shuttingDown = true;
  }

  async flush(): Promise<void> {
    await this.store.flush();
  }

  // ── planning ──────────────────────────────────────────────────────────────

  private async askPlan(run: AgentRun, extra: Pick<PlanRequest, "kind"> & Partial<PlanRequest>): Promise<PlanAnswer> {
    if (!this.planner) return { ok: false };
    const tools = availableActions(this.realCalls);
    // SPEC-WEB-001 AC-007c: the site list names write actions only; web.search and web.read need no listed site.
    const sites = this.allowlist
      .map((entry) => ({ domain: entry.domain, actions: entry.actions.filter((action) => tools.includes(action) && REGISTRY[action].sitePolicy === "allowlist") }))
      .filter((entry) => entry.actions.length > 0);
    try {
      return await this.planner.plan({ request: run.request, language: run.language, tools, sites, ...this.conversationOf(run), ...extra });
    } catch {
      return { ok: false };
    }
  }

  /** SPEC-MEM-001 design.md §3.5: the masked conversation fields a run carries, for the plan and result models. */
  private conversationOf(run: AgentRun): Pick<PlanRequest, "said" | "context" | "memory"> {
    return {
      ...(run.said !== undefined && { said: run.said }),
      ...(run.context !== undefined && { context: run.context }),
      ...(run.memory !== undefined && { memory: run.memory }),
    };
  }

  // @MX:NOTE: [AUTO] SPEC-MEM-001 design.md §3.6, §3.8-3: memoryStepGate before planGate. A blocked answer is dropped
  // and planned once more with a fixed server note; a second blocked answer is a plan gate failure (plan_invalid).
  private async askCheckedPlan(run: AgentRun, extra: Pick<PlanRequest, "kind"> & Partial<PlanRequest>): Promise<PlanAnswer | { ok: false; blocked: true }> {
    const memory = run.memory ?? [];
    const said = run.said ?? run.request;
    const first = await this.askPlan(run, extra);
    if (!first.ok || memoryStepGate(first.value, memory, said).ok) return this.withAllowedMemory(run, first);
    this.log.info({ runId: run.id, memoryGate: { blocked: 1 } }, "Plan used a blocked saved fact");
    const second = await this.askPlan(run, { ...extra, serverNote: MEMORY_BLOCKED_NOTE });
    if (!second.ok || memoryStepGate(second.value, memory, said).ok) return this.withAllowedMemory(run, second);
    this.log.info({ runId: run.id, memoryGate: { blocked: 2 } }, "Plan used a blocked saved fact again");
    return { ok: false, blocked: true };
  }

  /** design.md §3.8-4: an allowed fact a search uses shows as a "기억" line even when nobody reported it. */
  private withAllowedMemory(run: AgentRun, answer: PlanAnswer): PlanAnswer {
    if (!answer.ok || run.memory === undefined) return answer;
    const used = new Set(run.memoryUsed ?? []);
    for (const id of memoryStepGate(answer.value, run.memory, run.said ?? run.request).allowed) used.add(id);
    run.memoryUsed = run.memory.map((item) => item.id).filter((id) => used.has(id));
    return answer;
  }

  private toStep(gated: GatedStep, index: number): RunStep {
    return {
      id: randomUUID(),
      index,
      tool: gated.action,
      args: gated.args,
      purpose: gated.purpose,
      proposedRisk: gated.proposedRisk,
      risk: gated.risk,
      riskReasons: gated.riskReasons,
      category: gated.category,
      status: "pending",
      evidence: [],
      ...(gated.dependsOn.length > 0 && { dependsOn: gated.dependsOn }),
      ...(gated.replanAfter && { replanAfter: true }),
      ...(gated.optional && { optional: true }),
      ...(gated.changed && { changed: true }),
      ...(gated.previouslyDeclined && { previouslyDeclined: true }),
    };
  }

  private applyFirstPlan(run: AgentRun, outcome: GateOutcome): void {
    switch (outcome.status) {
      case "failed":
        return this.fail(run, outcome.failureCode);
      case "summarizing":
        return this.fail(run, "plan_empty");
      case "refused":
        return this.refuse(run, outcome.refusal);
      case "running":
      case "awaiting_plan_approval": {
        run.steps = outcome.steps.map((gated, i) => this.toStep(gated, i));
        this.record(run, "plan_created", "ai", run.language === "ko" ? `단계 ${run.steps.length}개를 계획했어요.` : `Planned ${run.steps.length} steps.`);
        for (const gated of outcome.steps) this.webOf(run).firstPlan.add(gated.fingerprint);
        if (outcome.status === "running") run.approvedFingerprints = approveSteps(outcome.steps, "auto_r0");
        else this.presentPlan(run);
        this.transition(run, outcome.status);
        this.persist(run);
        if (outcome.status === "running") this.kick(run.id);
      }
    }
  }

  // @MX:ANCHOR: [AUTO] Applies a replan's gate outcome: the only place a replan changes steps or the approved list.
  // @MX:REASON: list and steps must be rewritten together (acceptReplan + rewriteSteps, audit 3 M-2) or positions drift.
  // @MX:SPEC: SPEC-AGENT-001 REQ-008
  private async replan(run: AgentRun): Promise<void> {
    if (run.replans >= MAX_REPLANS) return this.fail(run, "replan_limit");
    run.replans += 1;
    this.persist(run);
    const state = run.approvedFingerprints!;
    const outputs = this.outputs.get(run.id);
    const web = this.webOf(run);
    const note = web.note;
    delete web.note;
    const answer = await this.askCheckedPlan(run, {
      kind: "replan",
      approvedPlan: run.steps.map((s) => ({
        index: s.index,
        action: s.tool,
        args: this.modelArgs(run, s.args),
        purpose: s.purpose,
        risk: s.risk,
        category: s.category,
        dependsOn: s.dependsOn ?? [],
        status: s.status,
        replanAfter: s.replanAfter === true,
      })),
      processed: state.usedUpTo,
      toolOutputs: run.steps
        .filter((s) => s.status === "done")
        .map((s) => ({ stepIndex: s.index, tool: s.tool, text: outputs?.get(s.id) ?? s.output?.summary ?? "" })),
      ...(note !== undefined && { serverNote: note }),
    });
    if (run.status !== "running" || this.store.get(run.id) !== run) return;
    if (!answer.ok && "blocked" in answer) {
      this.record(run, "plan_replanned", "system", SYSTEM_LINE.replanFailed[run.language]("plan_invalid"));
      return this.fail(run, "plan_invalid");
    }
    if (!answer.ok) return this.fail(run, "ai_unavailable");
    if (answer.promptTag) run.promptTags = { ...run.promptTags, plan: answer.promptTag };

    const outcome = gatePlan(answer.value, {
      realCalls: this.realCalls,
      allowlist: this.allowlist,
      language: run.language,
      replan: { processed: state.usedUpTo, approved: state, processedSearches: run.steps.slice(0, state.usedUpTo).filter((s) => s.tool === "web.search").length },
      sources: this.sourcesOf(run),
    });
    const processed = run.steps.slice(0, state.usedUpTo);
    const replanned = (count: number) =>
      run.language === "ko" ? `남은 단계를 ${count}개로 다시 계획했어요(앞 계획 ${run.steps.length - processed.length}개).` : `Replanned the rest as ${count} steps (was ${run.steps.length - processed.length}).`;
    switch (outcome.status) {
      case "failed":
        this.record(run, "plan_replanned", "system", SYSTEM_LINE.replanFailed[run.language](outcome.failureCode));
        return this.fail(run, outcome.failureCode);
      case "refused":
        for (const step of run.steps) if (step.status === "pending") step.status = "refused";
        return this.refuse(run, outcome.refusal);
      case "summarizing":
      case "running": {
        const next = outcome.status === "running" ? outcome.steps : [];
        const auto = outcome.status === "running" && outcome.autoReadOnly === true;
        this.record(run, "plan_replanned", "ai", replanned(next.length), undefined, undefined, auto);
        // SPEC-WEB-001 REQ-012: new R0 reads run without a new confirmation, but the plan version still moves.
        if (auto) run.planVersion += 1;
        run.approvedFingerprints = acceptReplan(state, next);
        run.steps = rewriteSteps(processed, next.map((gated) => this.toStep(gated, 0)));
        // The card keeps showing the [시작] content for the steps that are still exactly what was approved.
        for (const step of run.steps) {
          if (step.status === "pending" && run.startApproved?.includes(fingerprintOf(step).fingerprint)) this.showStart(run, step);
        }
        this.persist(run);
        return;
      }
      case "awaiting_plan_approval":
        this.record(run, "plan_replanned", "ai", replanned(outcome.steps.length));
        run.steps = rewriteSteps(processed, outcome.steps.map((gated) => this.toStep(gated, 0)));
        run.planVersion += 1;
        this.presentPlan(run);
        this.transition(run, "awaiting_plan_approval");
        this.persist(run);
    }
  }

  // ── driving ───────────────────────────────────────────────────────────────

  private kick(id: string): void {
    if (this.drives.has(id)) {
      this.again.add(id);
      return;
    }
    const drive = this.drive(id)
      .catch((error: unknown) => {
        this.log.error({ op: "agent_run", runId: id, err: (error as Error).name }, "Run driver failed");
        const run = this.store.get(id);
        if (run && !isTerminalRun(run.status) && run.status !== "awaiting_plan_approval" && run.status !== "waiting_user") {
          try {
            this.fail(run, "tool_failed");
          } catch {
            // The state machine refused; the run stays as it is for a restart to mark.
          }
        }
      })
      .finally(() => {
        this.drives.delete(id);
        if (this.again.delete(id)) this.kick(id);
      });
    this.drives.set(id, drive);
  }

  private async drive(id: string): Promise<void> {
    for (;;) {
      const run = this.store.get(id);
      if (!run || run.status !== "running" || this.shuttingDown) return;
      const step = run.steps.find((s) => s.status === "pending");
      if (!step) return this.summarize(run);

      const dependency = this.dependencyState(run, step);
      if (dependency === "declined") return this.fail(run, "confirm_declined");
      if (dependency === "unmet") {
        // Audit 3 M-4: a step that relies on a hand-off with no output is skipped; the rest goes on.
        step.status = "skipped";
        this.processed(run, step);
        this.persist(run);
        continue;
      }
      if (step.category === "identity_verification") return this.handOff(run, step, "identity_verification");

      if (step.confirm?.status !== "approved" && this.approvedAtStart(run, step)) this.confirmAtStart(run, step);
      if (step.confirm?.status !== "approved") {
        if (step.tool === "phone.call") return this.preparePhone(run, step);
        if (step.risk === "R2" || step.risk === "R3") return this.requestConfirm(run, step);
      }
      await this.execute(run, step);
    }
  }

  private dependencyState(run: AgentRun, step: RunStep): "ok" | "declined" | "unmet" {
    let unmet = false;
    for (const index of step.dependsOn ?? []) {
      const dep = run.steps[index];
      if (!dep || dep.status === "done") continue;
      if (dep.status === "handoff" && dep.handoff?.reason === "identity_verification") continue;
      if (dep.status === "skipped" && (dep.confirm?.status === "rejected" || dep.confirm?.status === "expired")) return "declined";
      unmet = true;
    }
    return unmet ? "unmet" : "ok";
  }

  private async preparePhone(run: AgentRun, step: RunStep): Promise<void> {
    const decision = decidePhoneSource(step.args, run.requestNumbers ?? []);
    const language = run.language;
    switch (decision.kind) {
      case "handoff":
        return this.handOff(run, step, decision.reason);
      case "failed":
        return this.failStep(run, step, decision.code);
      case "number":
        return this.requestConfirm(run, step, { source: "request", sourceLabel: sourceLabel({ source: "request" }, language), number: decision.number });
      case "needs_contact":
        return this.requestConfirm(run, step, {
          source: "contact",
          sourceLabel: sourceLabel({ source: "contact", contactQuery: decision.contactQuery }, language),
          contactQuery: decision.contactQuery,
        });
      case "needs_place": {
        if (!this.places) return this.failStep(run, step, "no_number");
        // SPEC-AUTH-001 design.md §5: past the user's limit the place counts as not found, and the step says why.
        if (this.quota && !this.quota.take(run.userId, "place_search")) {
          step.output = { summary: TEXT.placeLimit[language] };
          this.record(run, "tool_result", "system", TEXT.placeLimit[language], step);
          return this.failStep(run, step, "no_number");
        }
        let found: Awaited<ReturnType<PlaceSearch["search"]>>;
        try {
          found = await this.places.search({ query: decision.placeQuery });
        } catch {
          if (run.status === "running" && this.store.get(run.id) === run) this.failStep(run, step, "tool_failed");
          return;
        }
        if (run.status !== "running" || this.store.get(run.id) !== run || step.status !== "pending") return;
        const result = placeCandidates(found.places);
        if (result.kind === "failed") return this.failStep(run, step, result.code);
        return this.requestConfirm(run, step, {
          source: "place",
          sourceLabel: sourceLabel({ source: "place", placeQuery: decision.placeQuery }, language),
          candidates: result.candidates,
        });
      }
    }
  }

  /** Owner review 1: sets what the plan card shows for each R2 step [시작] would approve; clears the rest. */
  private presentPlan(run: AgentRun): void {
    for (const step of run.steps) {
      delete step.startPreview;
      if (step.status === "pending" && startCovers(step, run.steps)) this.showStart(run, step);
    }
  }

  private showStart(run: AgentRun, step: RunStep): void {
    const preview = startPreview(step, confirmTexts(step, run.language).preview, run.requestNumbers ?? [], run.language);
    // The card must show the whole content: masked digits or a cut-off text would not be what is sent, so such a
    // step is asked right before it runs instead.
    if (!preview || maskRecordText(preview.to, RECORD_CHARS) !== preview.to || maskRecordText(preview.preview, OUTPUT_CHARS) !== preview.preview) return;
    step.startPreview = preview;
  }

  // @MX:WARN: [AUTO] The one path where an R2 step runs without its own confirm card (owner review 1, OD-2 revision).
  // @MX:REASON: Only R2, only a step whose content the plan card showed, and only while its fingerprint is the one
  // approved at [시작]; R3, a replanned (changed) step and a "decided after the read" step always get a confirm.
  // @MX:SPEC: SPEC-AGENT-001 REQ-006
  private approvedAtStart(run: AgentRun, step: RunStep): boolean {
    return step.risk === "R2" && step.category === "general" && run.startApproved?.includes(fingerprintOf(step).fingerprint) === true;
  }

  /** Records the [시작] approval as this step's confirm; a call keeps its request number (the one the card showed). */
  private confirmAtStart(run: AgentRun, step: RunStep): void {
    let call: PhoneConfirm | undefined;
    if (step.tool === "phone.call") {
      const decision = decidePhoneSource(step.args, run.requestNumbers ?? []);
      if (decision.kind !== "number") return;
      call = { source: "request", sourceLabel: sourceLabel({ source: "request" }, run.language), number: decision.number };
    }
    const at = this.now();
    const { question, preview } = confirmTexts(step, run.language);
    step.confirm = {
      id: randomUUID(),
      risk: "R2",
      question: maskRecordText(question, RECORD_CHARS),
      preview: maskRecordText(preview, OUTPUT_CHARS),
      ...(call && { call }),
      status: "approved",
      requestedAt: at,
      expiresAt: at,
      resolvedAt: at,
      approvedAtStart: true,
    };
    this.record(
      run,
      "confirm_decided",
      "user",
      run.language === "ko" ? "시작할 때 확인한 내용 그대로 진행해요." : "Going ahead as approved at start.",
      step,
    );
  }

  private requestConfirm(run: AgentRun, step: RunStep, call?: PhoneConfirm): void {
    const requested = this.clock();
    const { question, preview } = confirmTexts(step, run.language);
    const amount = step.args.amountWon;
    step.confirm = {
      id: randomUUID(),
      risk: step.risk === "R3" ? "R3" : "R2",
      question: maskRecordText(question, RECORD_CHARS),
      preview: maskRecordText(preview, OUTPUT_CHARS),
      ...(typeof amount === "number" && amount > 0 && { amountWon: amount }),
      ...(call && { call }),
      status: "pending",
      requestedAt: requested.toISOString(),
      expiresAt: new Date(requested.getTime() + this.confirmTimeoutMs).toISOString(),
    };
    step.status = "awaiting_confirm";
    this.record(run, "confirm_requested", "system", question, step);
    this.transition(run, "awaiting_confirm");
    this.persist(run);
    const confirmId = step.confirm.id;
    const timer = setTimeout(() => this.expire(run.id, step.id, confirmId), this.confirmTimeoutMs);
    timer.unref?.();
    this.confirmTimers.set(run.id, timer);
  }

  /** Expiry is a rejection, enforced by the server clock (D-7). */
  private expire(runId: string, stepId: string, confirmId: string): void {
    const run = this.store.get(runId);
    const step = run?.steps.find((s) => s.id === stepId);
    if (!run || !step || run.status !== "awaiting_confirm" || step.confirm?.id !== confirmId || step.confirm.status !== "pending") return;
    this.closeConfirm(run, step, "expired");
    this.record(run, "confirm_decided", "system", run.language === "ko" ? "응답이 없어 하지 않았어요." : "Expired without an answer.", step);
    this.skipDeclined(run, step);
  }

  private skipDeclined(run: AgentRun, step: RunStep): void {
    step.status = "skipped";
    this.processed(run, step, true);
    this.transition(run, "running");
    this.persist(run);
    this.kick(run.id);
  }

  private closeConfirm(run: AgentRun, step: RunStep, status: "approved" | "rejected" | "expired" | "handed_off", via?: (typeof VIAS)[number]): void {
    const confirm = step.confirm!;
    confirm.status = status;
    confirm.resolvedAt = this.now();
    if (via) confirm.via = via;
    if (confirm.call?.candidates) delete confirm.call.candidates;
    this.clearConfirmTimer(run.id);
  }

  /** The number the user approved: request as shown, contact as sent by the app, place as chosen. */
  private chooseNumber(call: PhoneConfirm, input: ConfirmInput): string | "blocked" {
    if (call.source === "request") {
      if (!call.number) throw new RunServiceError(400, "invalid_request", "No number to call");
      return call.number;
    }
    if (call.source === "contact") {
      if (typeof input.contactNumber !== "string" || input.contactNumber.trim() === "") {
        throw new RunServiceError(400, "invalid_request", "contactNumber is required");
      }
      const checked = checkContactNumber(input.contactNumber);
      if (checked.ok) return checked.number;
      if (checked.code === "number_blocked") return "blocked";
      throw new RunServiceError(400, "invalid_phone", "contactNumber is not a valid phone number");
    }
    const candidates = call.candidates ?? [];
    const choice = input.numberChoice;
    if (choice === undefined && candidates.length === 1) return candidates[0]!.number;
    if (typeof choice !== "number" || !Number.isInteger(choice) || choice < 0 || choice >= candidates.length) {
      throw new RunServiceError(400, "invalid_request", "numberChoice is required");
    }
    return candidates[choice]!.number;
  }

  private async execute(run: AgentRun, step: RunStep): Promise<void> {
    const adapter = this.tools[step.tool];
    const web = this.webOf(run);
    step.status = "running";
    this.record(run, "step_started", "system", step.purpose, step);
    this.record(run, "tool_called", "ai", step.purpose, step);
    this.persist(run);
    this.log.info({ op: "agent_step", runId: run.id, stepId: step.id, tool: step.tool, risk: step.risk, status: "running" }, "Run step started");

    const controller = this.controllerOf(run.id);
    const stepAbort = new AbortController();
    const onRunAbort = () => stepAbort.abort();
    controller.signal.addEventListener("abort", onRunAbort, { once: true });
    const call = step.confirm?.call;
    const ctx: ToolContext = {
      userId: run.userId,
      runId: run.id,
      language: run.language,
      signal: stepAbort.signal,
      requesterName: this.requesterName ?? (run.language === "ko" ? "요청자" : "the requester"),
      evidence: {
        placeholder: () => this.evidence.addPlaceholder(run.id),
        text: (content, meta) => this.evidence.addText(run.id, content, meta),
      },
      ...(call?.number && call.source && { phone: { number: call.number, source: call.source } }),
      provenance: web.provenance,
      onCallTask: (callTaskId) => {
        step.callTaskId = callTaskId;
        this.persist(run);
      },
    };

    let output: ToolOutput;
    let timer: NodeJS.Timeout | undefined;
    const gate = this.webPreflight(run, step, web);
    try {
      if (gate !== undefined) {
        output = { ok: false, text: "", evidence: [], failure: gate.code, recordText: gate.code };
        if (gate.note !== undefined) web.note = gate.note;
      } else if (!adapter) {
        output = { ok: false, text: "", evidence: [], failure: "tool_failed" };
      } else {
        const work = adapter.run(step, ctx);
        // REQ-018: every tool but phone.call (it waits for its call task, its own start timeout) has a step limit.
        const limit = this.limitFor(step.tool);
        output =
          limit === undefined
            ? await work
            : await Promise.race([
                work,
                new Promise<ToolOutput>((resolve) => {
                  timer = setTimeout(() => {
                    stepAbort.abort();
                    resolve({ ok: false, text: "", evidence: [], failure: "tool_timeout" });
                  }, limit);
                }),
              ]);
      }
    } catch {
      output = { ok: false, text: "", evidence: [], failure: "tool_failed" };
    } finally {
      clearTimeout(timer);
      controller.signal.removeEventListener("abort", onRunAbort);
    }
    if (run.status !== "running" || this.store.get(run.id) !== run) return;

    step.evidence.push(...output.evidence);
    if (output.callTaskId) step.callTaskId = output.callTaskId;
    if (output.text) {
      step.output = { summary: maskRecordText(output.recordText ?? output.text, OUTPUT_CHARS) };
      let texts = this.outputs.get(run.id);
      if (!texts) this.outputs.set(run.id, (texts = new Map()));
      texts.set(step.id, maskRecordText(output.text, TOOL_OUTPUT_CHARS));
    }
    const fallback = output.ok ? (run.language === "ko" ? "끝났어요." : "Done.") : output.failure ?? "tool_failed";
    this.record(run, "tool_result", "ai", output.recordText ?? (output.text || fallback), step, output.evidence[0]?.id);
    this.processed(run, step);
    this.log.info({ op: "agent_step", runId: run.id, stepId: step.id, tool: step.tool, risk: step.risk, status: output.ok ? "done" : "failed" }, "Run step ended");
    if (!output.ok) {
      step.status = "failed";
      return this.afterFailure(run, step, output.failure ?? "tool_failed");
    }
    step.status = "done";
    const kind: SourceKindLabel | undefined = step.tool === "web.read" ? "direct_read" : step.tool === "web.search" ? "search_result" : undefined;
    if (kind !== undefined) {
      step.sourceKind = kind;
      for (const source of output.sources ?? []) web.sources.push({ ...source, kind, stepId: step.id });
    }
    this.persist(run);
    // REQ-007: the only replan trigger is a replanAfter step of the approved plan finishing.
    if (step.replanAfter) await this.replan(run);
  }

  /**
   * A failed step (SPEC-WEB-001): a step the query gate stopped, or a direct read refused by robots or the site (§B.4),
   * goes to a replan with one fixed server line while replans remain; an optional step lets the run go on; anything
   * else fails the run with the step's code.
   */
  private async afterFailure(run: AgentRun, step: RunStep, code: RunFailureCode): Promise<void> {
    const web = this.webOf(run);
    const refused = step.tool === "web.read" && READ_REFUSALS.has(code);
    if (refused) web.refusedRead = true;
    const gated = code === "query_has_url" || refused;
    if (gated && run.replans < MAX_REPLANS) {
      if (code !== "query_has_url") web.note = READ_REFUSED_NOTE;
      this.persist(run);
      return this.replan(run);
    }
    delete web.note;
    if (step.optional === true) {
      this.persist(run);
      if (step.replanAfter && run.replans < MAX_REPLANS) await this.replan(run);
      return;
    }
    return this.fail(run, code);
  }

  /** REQ-018 step limits: none for phone.call, 30 s web.read, 40 s web.search, toolTimeoutMs (10 s) for the rest. */
  private limitFor(tool: ToolActionId): number | undefined {
    if (tool === "phone.call") return undefined;
    if (tool === "web.read") return WEB_READ_TIMEOUT_MS;
    if (tool === "web.search") return WEB_SEARCH_TIMEOUT_MS;
    return this.toolTimeoutMs;
  }

  /**
   * Right before a web step runs (AC-008c, AC-012e, AC-023b/c/d): the URL must still be a source (and the link limit
   * not spent), a site must be a source host, and a query must pass the query gate (with the OD-11 (A′) word limit for
   * a query a replan wrote). A step stopped here never reaches its adapter.
   */
  private webPreflight(run: AgentRun, step: RunStep, web: WebState): { code: RunFailureCode; note?: string } | undefined {
    if (step.tool === "web.read") {
      const resolved = web.provenance.resolve(str(step.args.url));
      return resolved.ok ? undefined : { code: resolved.code };
    }
    if (step.tool !== "web.search") return undefined;
    if (typeof step.args.site === "string" && !web.provenance.checkSite(step.args.site).ok) return { code: "url_not_sourced" };
    const query = str(step.args.query);
    const options = { practice: this.practiceWeb };
    const check = web.firstPlan.has(fingerprintOf(step).fingerprint)
      ? checkFirstQuery(query, options)
      : checkReplanQuery(
          query,
          {
            request: run.request,
            previousQueries: run.steps.filter((s) => s.tool === "web.search" && s.index < step.index && s.status !== "pending").map((s) => str(s.args.query)),
          },
          options,
        );
    return check.ok ? undefined : { code: check.code, note: check.reason };
  }

  /** gatePlan's source hook (design.md §2.2): placeholders become URLs, an unsourced URL or site gives null. */
  private sourcesOf(run: AgentRun): (step: PlannedStep) => StepArgs | null {
    const { provenance } = this.webOf(run);
    return (step) => {
      if (step.action === "web.read") {
        const written = str(step.args.url);
        const resolved = provenance.resolve(written);
        if (resolved.ok) return { ...step.args, url: resolved.url };
        if (resolved.code === "url_not_sourced") return null;
        return { ...step.args, url: provenance.canonical(written) ?? written };
      }
      if (step.action === "web.search" && typeof step.args.site === "string") {
        const site = provenance.checkSite(step.args.site);
        return site.ok ? { ...step.args, site: site.host } : null;
      }
      return step.args;
    };
  }

  /** Step args as models see them: a sourced URL as its placeholder (design.md §2.2). */
  private modelArgs(run: AgentRun, args: StepArgs): StepArgs {
    if (typeof args.url !== "string") return args;
    const placeholder = this.webOf(run).provenance.placeholderFor(args.url);
    return placeholder === undefined ? args : { ...args, url: placeholder };
  }

  /** Screen check 1 (finding 4): on a practice server (WEB_FETCH_FAKE) practice-host search results are sources too. */
  private newProvenance(): RunProvenance {
    return this.practiceWeb ? new RunProvenance({ acceptSource: (url) => checkUrlShape(url).ok || isPracticeHost(url.hostname) }) : new RunProvenance();
  }

  private webOf(run: AgentRun): WebState {
    let state = this.web.get(run.id);
    if (!state) this.web.set(run.id, (state = { provenance: this.newProvenance(), firstPlan: new Set(), sources: [] }));
    return state;
  }

  private async summarize(run: AgentRun): Promise<void> {
    this.transition(run, "summarizing");
    this.persist(run);
    let answer: ResultAnswer = { ok: false };
    if (this.planner) {
      try {
        // SPEC-WEB-001 REQ-013: the result model sees the same masked tool text as a replan (a web step's record line
        // holds only host and path), so its comparison cells can be checked against exactly that text.
        const texts = this.outputs.get(run.id);
        answer = await this.planner.summarize({
          request: run.request,
          language: run.language,
          ...this.conversationOf(run),
          steps: run.steps.map((s) => {
            const output = texts?.get(s.id) ?? s.output?.summary;
            return { index: s.index, action: s.tool, purpose: s.purpose, status: s.status, ...(output !== undefined && { output }) };
          }),
        });
      } catch {
        answer = { ok: false };
      }
    }
    if (run.status !== "summarizing" || this.store.get(run.id) !== run) return;
    this.complete(run, answer);
  }

  /** REQ-017: doneSteps come from the records, never the model; the model's text is only shown. */
  private complete(run: AgentRun, answer: ResultAnswer | undefined): void {
    const value = answer?.ok && typeof answer.value === "object" && answer.value !== null ? (answer.value as Record<string, unknown>) : {};
    const doneSteps = [
      ...new Set(run.records.filter((r) => r.type === "tool_result" && r.stepId !== undefined).map((r) => r.stepId!)),
    ].filter((id) => run.steps.find((s) => s.id === id)?.status === "done");
    const fullySuccessful = run.steps.every((s) => s.status === "done" || (s.status === "handoff" && s.handoff?.reason === "identity_verification"));
    const fallback =
      run.language === "ko" ? `단계 ${run.steps.length}개 가운데 ${doneSteps.length}개를 마쳤어요.` : `Finished ${doneSteps.length} of ${run.steps.length} steps.`;
    const followUps = Array.isArray(value.followUps) ? value.followUps.filter((f): f is string => typeof f === "string") : [];
    const web = this.web.get(run.id);
    const searched = run.steps.some((s) => s.tool === "web.search" && s.status === "done");
    const summary = maskRecordText(typeof value.summary === "string" && value.summary.trim() !== "" ? value.summary : fallback, OUTPUT_CHARS);
    for (const index of Array.isArray(value.loginLikely) ? value.loginLikely : []) {
      const step = run.steps[index as number];
      if (typeof index === "number" && step?.tool === "web.read" && step.status === "done") step.loginLikely = true;
    }
    const comparison = this.comparisonOf(run, value.comparison);
    const shownSources = this.uniqueSources(web?.sources ?? []);
    const sourceKinds = this.sourceKindsOf(run, web?.sources ?? [], shownSources, comparison);
    const sources = shownSources.slice(0, RESULT_SOURCES).map(({ key: _key, ...source }) => source);
    run.result = {
      outcome: fullySuccessful ? "success" : "partial",
      // §B.4: the disclosure is the server's line, added after the model text so a long summary never cuts it.
      summary: web?.refusedRead && searched ? `${summary} ${SEARCH_INSTEAD_NOTE[run.language]}` : summary,
      doneSteps,
      followUps: followUps.slice(0, RESULT_FOLLOW_UPS).map((f) => maskRecordText(f, 120)),
      ...(comparison !== undefined && { comparison }),
      ...(sources.length > 0 && { sources }),
      ...(sourceKinds.length > 0 && { sourceKinds }),
    };
    if (answer?.ok && answer.promptTag) run.promptTags = { ...run.promptTags, result: answer.promptTag };
    this.finish(run, "completed");
  }

  /**
   * REQ-013: the model's comparison checked against the text each row's source step gave the model; a row URL stays
   * only when it is a source of the run (shown as host and path). REQ-025: search rows are marked by groundComparison.
   */
  private comparisonOf(run: AgentRun, raw: unknown): RunResult["comparison"] {
    const input = parseComparisonInput(raw);
    if (input === undefined) return undefined;
    const texts = this.outputs.get(run.id);
    const provenance = this.web.get(run.id)?.provenance;
    const rows = input.rows.map(({ url, ...row }) => {
      const resolved = url !== undefined ? provenance?.resolve(url) : undefined;
      return resolved?.ok ? { ...row, url: recordUrl(resolved.url) } : row;
    });
    const steps = run.steps.map((s) => {
      const where = stepSite(s);
      return { index: s.index, ok: s.status === "done", text: texts?.get(s.id) ?? "", ...(s.sourceKind && { kind: s.sourceKind }), ...(where && { where }) };
    });
    // Screen check 2 (finding B): the cheapest line judges a label as publicRun will show it (placeholders as sources).
    const names = new Map((provenance?.placeholders() ?? []).map(([placeholder, url]) => [placeholder, recordUrl(url)]));
    const shown = (text: string) => text.replace(/\[(?:주소|링크)\d+\]/g, (placeholder) => names.get(placeholder) ?? placeholder);
    const grounded = groundComparison(
      { ...input, title: maskRecordText(input.title, 80), rows: rows.map((row) => ({ ...row, label: maskRecordText(row.label, 60) })) },
      steps,
      run.language,
      shown,
    );
    // Cells are checked as written, then masked for showing (a phone number a model copied never leaves).
    const rowsShown = grounded.rows.map((row) => ({ ...row, cells: row.cells.map((cell) => ({ ...cell, text: maskRecordText(cell.text, 60) })) }));
    return { ...grounded, rows: rowsShown };
  }

  /**
   * One entry per page, in first-use order (screen check 2, finding A; REQ-025): a page a web.read opened is a direct
   * read even when a search listed it first, and it keeps the page's own title; a page only a search listed stays a
   * search result.
   */
  private uniqueSources(sources: readonly (RunSource & { key?: string })[]): (RunSource & { key: string })[] {
    // Audit F9: pages are told apart by their source key (query included), the same key the provenance gate uses;
    // host and path alone would merge "?id=1" and "?id=2". A source with no key falls back to host and path.
    const byKey = new Map<string, RunSource & { key: string }>();
    for (const { where, title, kind, key: written } of sources) {
      const key = written ?? where;
      const seen = byKey.get(key);
      if (seen === undefined) byKey.set(key, { where, ...(title !== undefined && { title }), kind, key });
      else if (seen.kind === "search_result" && kind === "direct_read") byKey.set(key, { where, ...((title ?? seen.title) !== undefined && { title: title ?? seen.title }), kind, key });
    }
    return [...byKey.values()];
  }

  /**
   * The kinds of sources the facts came from (REQ-025), in step order: a finished web step's sources as finally shown
   * (a search page later read counts as read), the step's own kind when it listed no source, and search_result when a
   * comparison cell was checked against a search text. A search whose pages were all read adds no search-result kind.
   */
  private sourceKindsOf(
    run: AgentRun,
    used: readonly (RunSource & { stepId: string; key?: string })[],
    shown: readonly (RunSource & { key: string })[],
    comparison: RunResult["comparison"],
  ): SourceKindLabel[] {
    const finalKind = new Map(shown.map((source) => [source.key, source.kind]));
    const kinds = new Set<SourceKindLabel>();
    for (const step of run.steps) {
      if (step.status !== "done" || step.sourceKind === undefined) continue;
      const own = used.filter((source) => source.stepId === step.id);
      if (own.length === 0) kinds.add(step.sourceKind);
      for (const source of own) kinds.add(finalKind.get(source.key ?? source.where) ?? source.kind);
    }
    if (comparison?.rows.some((row) => row.cells.some((cell) => cell.basis === "search_result"))) kinds.add("search_result");
    return [...kinds];
  }

  // ── state helpers ─────────────────────────────────────────────────────────

  private handOff(run: AgentRun, step: RunStep, reason: HandoffReason): void {
    step.status = "handoff";
    step.handoff = { reason };
    this.processed(run, step);
    this.record(run, "handoff_requested", "system", TEXT.handoff[reason][run.language], step);
    this.transition(run, "waiting_user");
    this.persist(run);
  }

  private failStep(run: AgentRun, step: RunStep, code: RunFailureCode): void {
    step.status = "failed";
    this.processed(run, step);
    this.fail(run, code);
  }

  private processed(run: AgentRun, step: RunStep, declined = false): void {
    if (run.approvedFingerprints) run.approvedFingerprints = markProcessed(run.approvedFingerprints, step.index, { declined });
  }

  private refuse(run: AgentRun, refusal: NonNullable<AgentRun["refusal"]>): void {
    run.refusal = refusal;
    this.record(run, "plan_refused", "system", refusal.message);
    this.finish(run, "refused");
  }

  private fail(run: AgentRun, code: RunFailureCode): void {
    run.failureCode = code;
    this.finish(run, "failed");
  }

  private finish(run: AgentRun, status: Extract<RunStatus, "completed" | "failed" | "refused">): void {
    this.transition(run, status);
    run.endedAt = this.now();
    // Screen check 1 (finding 8): the record is read by the user, so the status is a sentence in the run's language.
    this.record(run, "run_finished", "system", FINISHED[status][run.language](run.failureCode));
    this.persist(run);
    this.cleanup(run.id);
  }

  private cleanup(runId: string): void {
    this.clearConfirmTimer(runId);
    this.controllers.delete(runId);
    this.web.delete(runId);
  }

  private clearConfirmTimer(runId: string): void {
    clearTimeout(this.confirmTimers.get(runId));
    this.confirmTimers.delete(runId);
  }

  private controllerOf(runId: string): AbortController {
    let controller = this.controllers.get(runId);
    if (!controller) this.controllers.set(runId, (controller = new AbortController()));
    return controller;
  }

  /** Cancels the run's call tasks that have not ended (activeToo: also connected ones, which hang up at once). */
  private async cancelCalls(run: AgentRun, { activeToo }: { activeToo: boolean }): Promise<void> {
    if (!this.calls) return;
    for (const step of run.steps) {
      if (!step.callTaskId) continue;
      const task = this.calls.get(run.userId, step.callTaskId);
      if (!task || ENDED_CALL.has(task.status) || (!activeToo && ACTIVE_CALL.has(task.status))) continue;
      try {
        await this.calls.cancel(run.userId, task.id);
      } catch {
        this.log.warn({ op: "agent_run", runId: run.id, stepId: step.id, callTaskId: task.id }, "Run could not cancel its call task");
      }
    }
  }

  private transition(run: AgentRun, to: RunStatus): void {
    assertRunTransition(run.status, to);
    run.status = to;
    this.logStatus(run);
  }

  private logStatus(run: AgentRun): void {
    this.log.info(
      { op: "agent_run", runId: run.id, status: run.status, ...(run.failureCode && { failureCode: run.failureCode }), ...(run.promptTags && { promptTags: run.promptTags }) },
      "Run status",
    );
  }

  /** REQ-012: who did it, which step, which tool, which risk; the text is masked and capped before it is kept. */
  private record(run: AgentRun, type: RecordType, actor: ActionRecord["actor"], text: string, step?: RunStep, evidenceId?: string, autoReadOnly = false): void {
    run.records.push({
      id: randomUUID(),
      at: this.now(),
      actor,
      type,
      ...(step && { stepId: step.id, tool: step.tool, risk: step.risk }),
      text: maskRecordText(text, RECORD_CHARS),
      ...(evidenceId && { evidenceId }),
      ...(autoReadOnly && { autoReadOnly: true }),
    });
  }

  private persist(run: AgentRun): void {
    // Screen check 1 (finding 2): the placeholders handed out so far, kept on the run so publicRun can put the
    // sources back even after a restart (the provenance itself lives in memory only).
    const names = this.web.get(run.id)?.provenance.placeholders() ?? [];
    if (names.length > 0) run.sourceNames = Object.fromEntries(names.map(([placeholder, url]) => [placeholder, recordUrl(url)]));
    run.version += 1;
    run.updatedAt = this.now();
    // A late save of an erased user is refused by the store, and then nothing is published (design.md §7.1).
    if (this.store.save(run) === false) return;
    this.emit({ type: "run.updated", userId: run.userId, run });
  }

  private emit(event: RunEvent): void {
    for (const listener of this.listeners) {
      try {
        listener(event);
      } catch {
        // A listener never stops the run.
      }
    }
  }

  private now(): string {
    return this.clock().toISOString();
  }
}

/** SPEC-MEM-001 design.md §3.4: the run's conversation, with the intake's limits and masking plus the address strip. */
function runContextOf(value: unknown): AgentRun["context"] {
  const raw = typeof value === "object" && value !== null && !Array.isArray(value) ? (value as Record<string, unknown>) : {};
  const parsed = parseIntakeContext({ conversation: true, history: raw.history, carry: raw.carry });
  const history = (parsed.history ?? []).map((item) => ({ role: item.role, text: stripContactLike(item.text) })).filter((item) => item.text.trim() !== "");
  const carry = parsed.carry === undefined ? undefined : stripContactLike(parsed.carry);
  if (history.length === 0 && !carry) return undefined;
  return { ...(history.length > 0 && { history }), ...(carry && { carry }) };
}

/** design.md §3.4: at most ten saved facts (the intake's memoryUsed), checked and masked like the intake's. */
function runMemoryOf(value: unknown): MemoryItem[] | undefined {
  const items = (parseMemoryItems(value, RUN_MEMORY_ITEMS) ?? []).map((item) => ({ ...item, text: stripContactLike(item.text) })).filter((item) => item.text.trim() !== "");
  return items.length > 0 ? items : undefined;
}

const RUN_MEMORY_ITEMS = 10;
