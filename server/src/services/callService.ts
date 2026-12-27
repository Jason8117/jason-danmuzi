import { randomUUID } from "node:crypto";
import { HeuristicBrain } from "../brain/heuristicBrain.js";
import { bundledPromptSet, type PromptSet } from "../brain/promptFiles.js";
import { callPromptTag, composeAgentInstructions, openingLine } from "../brain/prompts.js";
import type { CallBrain } from "../brain/types.js";
import { sanitizeApprovalComment } from "../domain/approvalComment.js";
import { approvalRisk, checkApprovalDetails } from "../domain/approvalDetails.js";
import { INVALID_BUSY_TIMES_MESSAGE, busyTimesShapeOk, keepBusyTimes, unexpiredBusyTimes } from "../domain/busyTimes.js";
import { entitySpans } from "../domain/entities.js";
import {
  answeredHistory,
  findHistoryNumber,
  findKnownName,
  findPhoneNumberInText,
  maskPhoneNumbers,
  contactQueriesFor,
  normalizeName,
  stripPhoneNumbers,
} from "../domain/intake.js";
import { stripConditionsTail, withinIdempotencyWindow } from "../domain/idempotency.js";
import { heuristicIntent, resolveIntent, type IntakeContext } from "../domain/intent.js";
import { checkTargetNumber } from "../domain/phone.js";
import { usableCallAt } from "../domain/seoulTime.js";
import { MAX_PENDING_SCHEDULED, dueDecision, validCallAt } from "../domain/schedule.js";
import { cleanPlaceQuery, placeQueryFor } from "../domain/placeQuery.js";
import { gateIntakeMemory } from "../domain/memoryWebGate.js";
import { assertTransition } from "../domain/stateMachine.js";
import {
  type ApprovalDecision,
  type ApprovalDecisionReason,
  type ApprovalRequest,
  type ApprovalStatus,
  type CallPlan,
  type CallTask,
  type CallTaskInput,
  type CreateTaskOptions,
  type EntitySpan,
  type IntakeMissingField,
  type IntakeContent,
  type IntakeResult,
  type Language,
  type Speaker,
  type TaskStatus,
  isActiveCall,
  isTerminal,
} from "../domain/types.js";
import type { PhoneGate } from "../auth/phone/phoneVerification.js";
import type { UserQuota } from "../domain/userQuota.js";
import type { EventBus } from "../events/eventBus.js";
import { logger as defaultLogger, type Logger } from "../logger.js";
import { GUIDANCE_PER_SESSION } from "../domain/guidance.js";
import type {
  ApprovalToolDetails,
  CallProvider,
  CallSession,
  EndOptions,
  GuidanceDelivery,
  GuidanceNote,
  HangupOutcome,
} from "../providers/types.js";
import type { TaskStore } from "../store/taskStore.js";

export class ServiceError extends Error {
  constructor(
    readonly statusCode: number,
    readonly code: string,
    message: string,
  ) {
    super(message);
  }
}

export interface CallServiceOptions {
  maxConcurrentCalls: number;
  maxCallsPerDay: number;
  approvalTimeoutMs: number;
  maxCallDurationMs: number;
  logger?: Logger;
  /** Injectable clock: task timestamps, the Idempotency-Key window and the agent's Today line (SPEC-SRV-001). */
  clock?: () => Date;
  /** SPEC-PROMPT-001: the loaded prompt set for call instructions and rule plans; the repository set when omitted. */
  prompts?: PromptSet;
  /**
   * SPEC-AUTH-001 REQ-012: one user's limits, checked before the server-wide ones. With it a server-wide limit answers
   * service_busy; absent (static mode), the limits and codes are the server-wide ones alone, as before.
   */
  quota?: UserQuota;
  /** SPEC-AUTH-001 design.md §7.1: users being withdrawn; nothing new starts for them. */
  closing?: ReadonlySet<string>;
  /**
   * SPEC-AUTH-001 REQ-016, design.md §5: users' confirmed numbers (accounts mode). Calls are also counted on the number;
   * with `requirePhone` (a real-call server) nothing dials or is scheduled without one, and the callback number must be it.
   */
  phones?: PhoneGate;
  requirePhone?: boolean;
}

interface PendingApproval {
  taskId: string;
  resolve: (decision: ApprovalDecision) => void;
  timer: NodeJS.Timeout;
}

export interface ApprovalResponseInput {
  approve: boolean;
  comment?: string;
}

interface RunningSession {
  controller: AbortController;
  durationTimer: NodeJS.Timeout;
  ending: boolean;
  /** SPEC-SRV-002 REQ-002: the provider's note listener; absent means notes are dropped. */
  guidance?: (note: GuidanceNote) => GuidanceDelivery;
  /** Notes accepted this session (OD-5 (A)); memory only, never stored. */
  guidanceCount: number;
}

/** SPEC-SRV-002 REQ-001: what POST /v1/tasks/:id/guidance answers besides the task. */
export interface GuidanceResult {
  id: string;
  text: string;
  delivery: Exclude<GuidanceDelivery, "dropped">;
  at: string;
}

const now = () => new Date().toISOString();

export const SHUTDOWN_CALL_ERROR = "서버가 종료되어 통화를 끊었습니다.";
const INVALID_PHONE_MESSAGE = "전화번호 형식이 올바르지 않습니다.";
const BLOCKED_NUMBER_MESSAGE = "긴급·특수번호에는 전화할 수 없습니다.";
/** Recorded when an auto start fails outside the ServiceError checks (SPEC-INTAKE-001 design.md §5). */
const AUTO_START_FAILED_MESSAGE = "자동으로 통화를 시작하지 못했어요.";
/** The auto start never dials before the task is on disk (SPEC-SRV-001 REQ-004, REQ-008). */
const STORE_UNAVAILABLE_MESSAGE = "작업을 저장하지 못해 자동으로 전화를 걸지 않았어요. 확인하고 시작해 주세요.";
/** SPEC-SCHED-001 design.md §3.1. */
const INVALID_CALL_AT_MESSAGE = "예약 시각은 지금부터 30일 안에서 골라 주세요";
const TOO_MANY_SCHEDULED_MESSAGE = "예약은 20개까지 할 수 있어요";
/** SPEC-SCHED-001 REQ-006/025: why a scheduled call did not happen at its time. */
const MISSED_MESSAGE = "정한 시각에 걸지 못했어요";
const SCHEDULE_BLOCKED_MESSAGES: Record<string, string> = {
  too_many_active_calls: "다른 통화가 이어지고 있어 정한 시각에 걸지 못했어요",
  daily_limit: "오늘 걸 수 있는 통화 수를 넘어 걸지 못했어요",
  service_busy: "지금 전화가 몰려 정한 시각에 걸지 못했어요",
  invalid_phone: "걸 수 없는 번호라 걸지 못했어요",
  // SPEC-AUTH-001 AC-016 c: the number was confirmed by another account meanwhile (REQ-015).
  phone_verification_required: "휴대폰 번호 확인이 풀려 정한 시각에 걸지 못했어요. 번호를 다시 확인해 주세요",
  callback_not_verified: "회신 번호가 확인한 번호와 달라 정한 시각에 걸지 못했어요",
  blocked_number: "걸 수 없는 번호라 걸지 못했어요",
};
const IDEMPOTENCY_REUSED_MESSAGE = "같은 Idempotency-Key로 다른 요청이 이미 처리되었습니다.";
const dailyLimit = (message: string) => new ServiceError(429, "daily_limit", message);
/** SPEC-AUTH-001 design.md §9.5: the app answers it with [번호 확인하기]. */
const phoneVerificationRequired = () => new ServiceError(403, "phone_verification_required", "Confirm your phone number before calling");
const callbackNotVerified = () => new ServiceError(400, "callback_not_verified", "The callback number must be your confirmed number");
/** SPEC-AUTH-001 design.md §5: the server is full, not the user; only with user limits. */
const serviceBusy = () => new ServiceError(429, "service_busy", "The service is busy. Try again later.");
/** Upper bound on how long startup waits for restart-recovery hang-ups. */
const RECOVERY_DEADLINE_MS = 10_000;
/** Prefix of the transcript line that records a user's approval comment (SPEC-APPROVAL-001 OD-3). */
const GUIDANCE_PREFIX: Record<Language, string> = { ko: "사용자 안내:", en: "User guidance:" };
/** Prefix of the transcript line that records a requester's note during the call (SPEC-SRV-002 REQ-002). */
const NOTE_PREFIX: Record<Language, string> = { ko: "요청자 지시:", en: "Requester note:" };

/** What one schedule check did; logged by the runner as `{taskId, event, lateMs, code?}` only. */
export interface ScheduleOutcome {
  event: "fire" | "missed" | "deferred_concurrency" | "blocked";
  lateMs: number;
  code?: string;
}

export interface TerminateActiveCallsOptions {
  /** The termination step's share of the shutdown budget; unfinished hang-ups are abandoned after it. */
  deadlineMs: number;
}

export class CallService {
  private readonly pendingApprovals = new Map<string, PendingApproval>();
  private readonly sessions = new Map<string, RunningSession>();
  private readonly log: Logger;
  private readonly clock: () => Date;
  private readonly prompts: PromptSet;
  /** Deterministic intake and rule plans, built on the same prompt set (REQ-010). */
  private readonly rules: HeuristicBrain;
  /** Auto-start tasks whose AI plan may still replace the rule plan (SPEC-SRV-001 REQ-008, design.md §7). */
  private readonly refinable = new Set<string>();
  /**
   * SPEC-SCHED-001 REQ-005: tasks the runner moved to planning that have not dialed yet. Memory only, so tasks left
   * by an earlier process or stuck in awaiting_approval never hold a seat. Emptied by transition().
   * Task id to its user, so a seat counts for the user and for the server (SPEC-AUTH-001 design.md §4.3).
   */
  private readonly starting = new Map<string, string>();
  /** Summaries and transcript passes still running, by task id: a withdrawal waits for them (design.md §7.1 step 4). */
  private readonly background = new Map<string, Promise<void>>();
  private shuttingDown = false;

  constructor(
    private readonly store: TaskStore,
    private readonly bus: EventBus,
    private readonly brain: CallBrain,
    private readonly provider: CallProvider,
    private readonly options: CallServiceOptions,
  ) {
    this.log = options.logger ?? defaultLogger;
    this.clock = options.clock ?? (() => new Date());
    this.prompts = options.prompts ?? bundledPromptSet();
    this.rules = new HeuristicBrain(this.prompts);
  }

  /**
   * Calls interrupted by a server restart cannot be resumed; mark them so the user is not left waiting.
   * A call that may still be ringing or talking at the provider is hung up first (bounded by `deadlineMs`),
   * so nobody is left on a line without an agent.
   */
  // @MX:WARN: [AUTO] Hangs up live provider calls found in DATA_FILE; assumes one server process per DATA_FILE.
  // @MX:REASON: Two instances sharing a DATA_FILE (e.g. blue/green) would cut the other's healthy calls (SPEC-LIFECYCLE-001 §4).
  // @MX:SPEC: SPEC-LIFECYCLE-001
  async recoverInterruptedTasks({ deadlineMs = RECOVERY_DEADLINE_MS }: { deadlineMs?: number } = {}): Promise<void> {
    const toHangUp: CallTask[] = [];
    for (const task of this.store.listAll()) {
      // SPEC-SCHED-001 REQ-007: schedules survive a restart; the runner's late window decides them later.
      if (task.status === "scheduled") continue;
      if (task.callAt && !task.startedAt && (task.status === "planning" || task.status === "awaiting_approval")) {
        this.returnToSchedule(task);
        continue;
      }
      if (isTerminal(task.status) || task.status === "awaiting_approval") continue;
      if (!isActiveCall(task.status)) {
        this.markInterrupted(task);
      } else if (!task.providerCallId) {
        this.log.warn({ taskId: task.id, reason: "no_provider_call_id" }, "Recovery cannot hang up the call");
        this.markInterrupted(task);
      } else if (task.provider !== this.provider.name || !this.provider.terminateByProviderCallId) {
        this.log.warn(
          { taskId: task.id, reason: "provider_mismatch", taskProvider: task.provider, activeProvider: this.provider.name },
          "Recovery cannot hang up the call",
        );
        this.markInterrupted(task);
      } else {
        toHangUp.push(task);
      }
    }

    const pending = new Set(toHangUp.map((task) => task.id));
    const hangups = toHangUp.map((task) =>
      Promise.resolve()
        .then(() => this.provider.terminateByProviderCallId!(task.providerCallId!))
        .catch((error: unknown) =>
          this.log.warn({ taskId: task.id, err: (error as Error).message }, "Recovery hangup failed"),
        )
        .finally(() => pending.delete(task.id)),
    );
    let timer: NodeJS.Timeout | undefined;
    const deadline = new Promise<void>((resolve) => {
      timer = setTimeout(resolve, deadlineMs);
    });
    try {
      if (hangups.length > 0) await Promise.race([Promise.all(hangups), deadline]);
    } finally {
      clearTimeout(timer);
    }
    if (pending.size > 0) {
      this.log.warn({ taskIds: [...pending], deadlineMs }, "Recovery hangup did not finish in time");
    }

    // Marked failed whether or not the hang-up went through.
    for (const task of toHangUp) this.markInterrupted(task);
  }

  /**
   * SPEC-SCHED-001 REQ-007/025: a scheduled-origin task that has not dialed goes back to `scheduled` (restart, or a
   * 503 while shutting down). Only tasks with callAt take the planning/awaiting_approval -> scheduled transitions.
   */
  private returnToSchedule(task: CallTask): void {
    if (!task.callAt) return;
    delete task.plan;
    delete task.autoStartBlocked;
    this.transition(task, "scheduled");
  }

  private markInterrupted(task: CallTask): void {
    task.status = "failed";
    task.error = "서버가 재시작되어 작업이 중단되었습니다.";
    task.failureCode = "interrupted";
    task.endedAt ??= now();
    for (const approval of task.approvals) if (approval.status === "pending") approval.status = "expired";
    this.persist(task);
  }

  /** Shutdown step 0: from now on no new task, no new call and no new mid-call approval. */
  beginShutdown(): void {
    this.shuttingDown = true;
  }

  /**
   * Shutdown step 1: asks the provider to hang up every live call, waits at most `deadlineMs`,
   * then closes each call as failed without a summary. Must run before the HTTP server closes,
   * because app.close() also closes the provider's media sockets.
   */
  // @MX:WARN: [AUTO] Races provider hang-ups against a timer; abandoned hang-ups keep running in the background.
  // @MX:REASON: The shutdown budget (SPEC-LIFECYCLE-001 REQ-003) must hold even when the provider never answers.
  // @MX:SPEC: SPEC-LIFECYCLE-001
  async terminateActiveCalls({ deadlineMs }: TerminateActiveCallsOptions): Promise<void> {
    const tasks = this.store.listAll().filter((task) => isActiveCall(task.status));
    if (tasks.length === 0) return;

    for (const task of tasks) {
      const session = this.sessions.get(task.id);
      if (!session) continue;
      // Ignore provider callbacks that would end the call normally and summarize it meanwhile.
      session.ending = true;
      clearTimeout(session.durationTimer);
    }

    const pending = new Set(tasks.map((task) => task.id));
    const hangups = tasks.map((task) => {
      if (this.provider.terminateByProviderCallId && !task.providerCallId) {
        this.log.warn({ taskId: task.id, status: task.status }, "Shutdown hangup without a provider call id");
      }
      return this.provider
        .hangup(task.id)
        .catch((error: unknown) => this.log.warn({ taskId: task.id, err: (error as Error).message }, "Shutdown hangup failed"))
        .finally(() => pending.delete(task.id));
    });

    let timer: NodeJS.Timeout | undefined;
    const deadline = new Promise<void>((resolve) => {
      timer = setTimeout(resolve, deadlineMs);
    });
    try {
      await Promise.race([Promise.all(hangups), deadline]);
    } finally {
      clearTimeout(timer);
    }
    if (pending.size > 0) {
      this.log.warn({ taskIds: [...pending], deadlineMs }, "Shutdown hangup did not finish in time");
    }

    for (const task of tasks) {
      const current = this.store.get(task.id);
      if (!current || !isActiveCall(current.status)) continue;
      for (const approval of current.approvals) if (approval.status === "pending") approval.status = "expired";
      current.error = SHUTDOWN_CALL_ERROR;
      current.failureCode ??= "interrupted";
      this.finishWithoutCall(current, "failed");
    }
  }

  // @MX:NOTE: [AUTO] Every method the HTTP layer or a run may call takes the acting user first and goes through
  // listByUser or getOwned; methods without a userId are the server's own work on a record (schedules, sessions, plans).
  // @MX:SPEC: SPEC-AUTH-001 REQ-008
  list(userId: string): CallTask[] {
    return this.store.listByUser(userId);
  }

  /** Another user's task is the same 404 as a missing one. */
  get(userId: string, id: string): CallTask {
    return this.found(this.store.getOwned(userId, id));
  }

  /** By id alone: only after the owner was checked, or for work no user asked for right now. */
  private getInternal(id: string): CallTask {
    return this.found(this.store.get(id));
  }

  private found(task: CallTask | undefined): CallTask {
    if (!task) throw new ServiceError(404, "not_found", "Task not found");
    return task;
  }

  /** Throws 503 while shutting down; the HTTP layer checks this before anything else (SPEC-SRV-001 REQ-004 (1)). */
  ensureAcceptingWork(): void {
    this.assertNotShuttingDown();
  }

  // @MX:WARN: [AUTO] Must stay synchronous from the key lookup to create(): an await in between lets two requests
  // with the same Idempotency-Key both create a task (and both dial).
  // @MX:REASON: SPEC-SRV-001 REQ-004 / AC-004 concurrent-request row; the fingerprint is computed with createHash for the same reason.
  // @MX:SPEC: SPEC-SRV-001
  /** Creates the task once per user and Idempotency-Key within 24 hours; a replay returns the same task (REQ-004 (4)(5)). */
  createOnce(
    userId: string,
    input: CallTaskInput,
    options: CreateTaskOptions & { idempotency: { key: string; fingerprint: string } },
  ): { task: CallTask; replayed: boolean } {
    this.assertNotShuttingDown();
    const { key, fingerprint } = options.idempotency;
    const at = this.clock();
    const earlier = this.store
      .listByUser(userId)
      .find((task) => task.idempotencyKey === key && withinIdempotencyWindow(task.createdAt, at));
    if (earlier) {
      if (earlier.requestFingerprint !== fingerprint) {
        throw new ServiceError(422, "idempotency_key_reused", IDEMPOTENCY_REUSED_MESSAGE);
      }
      return { task: earlier, replayed: true };
    }
    return { task: this.create(userId, input, options), replayed: false };
  }

  create(userId: string, input: CallTaskInput, options: CreateTaskOptions = {}): CallTask {
    this.assertNotShuttingDown();
    this.assertNotClosing(userId);
    // Nothing is stored, published or planned before the number passes the policy (SPEC-POLICY-001 REQ-001..003).
    const conditions = input.conditions ?? [];
    const { conditions: _ignored, ...rest } = input;
    const checked: CallTaskInput = {
      ...rest,
      // SPEC-SRV-001 REQ-006: the goal keeps the app's "\n조건: …" tail only when no separate conditions match it.
      goal: stripConditionsTail(input.goal, conditions),
      phoneNumber: this.requireDialableNumber(input.phoneNumber),
      callbackNumber: this.allowedCallbackNumber(input.callbackNumber),
      ...(conditions.length > 0 && { conditions }),
    };
    // SPEC-AUTH-001 REQ-016: before anything is stored, planned or counted (AC-016 a, b).
    this.assertPhone(userId, checked.callbackNumber);
    // SPEC-INTG-001 REQ-019: clock-free shape check first; only this one may refuse the busy ranges.
    if (options.busyTimes && !busyTimesShapeOk(options.busyTimes)) {
      throw new ServiceError(400, "invalid_busy_times", INVALID_BUSY_TIMES_MESSAGE);
    }
    // SPEC-SCHED-001 REQ-002/003: after the number check, on the injected clock, still inside the same sync step.
    let callAt: string | undefined;
    if (options.callAt !== undefined) {
      callAt = validCallAt(options.callAt, this.clock()) ?? undefined;
      if (!callAt) throw new ServiceError(400, "invalid_call_at", INVALID_CALL_AT_MESSAGE);
      const { quota } = this.options;
      if (quota && this.store.listByUser(userId).filter((t) => t.status === "scheduled").length >= quota.pendingScheduled) {
        throw new ServiceError(429, "too_many_scheduled", TOO_MANY_SCHEDULED_MESSAGE);
      }
      if (this.countScheduled() >= MAX_PENDING_SCHEDULED) {
        throw quota ? serviceBusy() : new ServiceError(429, "too_many_scheduled", TOO_MANY_SCHEDULED_MESSAGE);
      }
    }
    // SPEC-INTG-001 REQ-019: ranges that ended before the call time or start 15+ days after it are dropped silently.
    const busyTimes = options.busyTimes
      ? keepBusyTimes(options.busyTimes, callAt ? new Date(callAt) : this.clock())
      : [];
    // The last check, so a refused request costs nothing; still before the AI plan (SPEC-AUTH-001 REQ-012).
    this.takeDaily(userId, "task_create");
    const timestamp = this.clock().toISOString();
    const task: CallTask = {
      ...checked,
      id: randomUUID(),
      userId,
      version: 0,
      status: callAt ? "scheduled" : "planning",
      transcript: [],
      approvals: [],
      provider: this.provider.name,
      createdAt: timestamp,
      updatedAt: timestamp,
      // A schedule always starts by itself at its time, whatever autoStart said (REQ-002).
      ...((options.autoStart === true || callAt) && { autoStart: true }),
      ...(callAt && { callAt }),
      ...(options.idempotency && { idempotencyKey: options.idempotency.key, requestFingerprint: options.idempotency.fingerprint }),
      ...(busyTimes.length > 0 && { busyTimes }),
    };
    // REQ-021: the count only, never a time.
    if (options.busyTimes) this.log.info({ taskId: task.id, busyCount: busyTimes.length }, "Busy times received");
    this.persist(task);
    if (!callAt) void this.plan(task.id, this.withConfirmedCallback(userId, checked));
    return task;
  }

  /** SPEC-SCHED-001 REQ-003: every user's scheduled tasks not placed yet (the server-wide limit, the start log). */
  countScheduled(): number {
    return this.store.listAll().filter((task) => task.status === "scheduled").length;
  }

  /** Waits for the data file write; a failure is only logged (the store keeps retrying, spec §4, S-6). */
  async flushStore(): Promise<void> {
    try {
      await this.store.flush();
    } catch (error) {
      this.log.warn({ err: (error as Error).message }, "Schedule change not yet on disk");
    }
  }

  /** SPEC-SCHED-001 REQ-009: one synchronous step from the read to the change. */
  reschedule(userId: string, id: string, rawCallAt: string): CallTask {
    this.assertNotShuttingDown();
    const task = this.get(userId, id);
    if (task.status !== "scheduled") throw new ServiceError(409, "invalid_state", "The call is no longer scheduled");
    const callAt = validCallAt(rawCallAt, this.clock());
    if (!callAt) throw new ServiceError(400, "invalid_call_at", INVALID_CALL_AT_MESSAGE);
    task.callAt = callAt;
    // SPEC-INTG-001 REQ-019: the ranges were read for the old time's window.
    delete task.busyTimes;
    this.persist(task);
    return task;
  }

  /** SPEC-SCHED-001 REQ-005: ids of scheduled tasks, earliest callAt first. */
  scheduledIds(): string[] {
    return this.store
      .listAll()
      .filter((task) => task.status === "scheduled")
      .sort((a, b) => Date.parse(a.callAt ?? "") - Date.parse(b.callAt ?? "") || a.createdAt.localeCompare(b.createdAt))
      .map((task) => task.id);
  }

  // @MX:WARN: [AUTO] Must stay synchronous from the re-read to the planning transition: an await in between lets a
  // cancel, a reschedule or a second tick act on a stale task, or two schedules take the same last seat.
  // @MX:REASON: SPEC-SCHED-001 REQ-005, AC-005 (c)(e)(f); the plan itself runs unawaited afterwards.
  // @MX:SPEC: SPEC-SCHED-001
  /**
   * One schedule check for one task (SPEC-SCHED-001 REQ-005/006/025). Returns what happened, or undefined when the
   * task is no longer scheduled or not due yet.
   */
  fireScheduled(id: string): ScheduleOutcome | undefined {
    if (this.shuttingDown) return undefined;
    const task = this.store.get(id);
    if (!task || task.status !== "scheduled" || !task.callAt) return undefined;
    // SPEC-AUTH-001 AC-011 e: the withdrawal cancels it; until then it is not placed.
    if (this.options.closing?.has(task.userId)) return undefined;
    const at = this.clock();
    const lateMs = Math.max(0, at.getTime() - Date.parse(task.callAt));
    const decision = dueDecision(task.callAt, at);
    if (decision === "wait") return undefined;
    if (decision === "missed") {
      task.error = MISSED_MESSAGE;
      task.failureCode = "missed";
      this.finishWithoutCall(task, "failed");
      return { event: "missed", lateMs };
    }
    // SPEC-AUTH-001 AC-016 c: the number was unconfirmed since the schedule was made; the reason shows on the task.
    const phoneProblem = this.phoneProblem(task.userId, task.callbackNumber);
    if (phoneProblem) {
      this.failSchedule(task, phoneProblem, false);
      return { event: "blocked", lateMs, code: phoneProblem };
    }
    // SPEC-AUTH-001 design.md §5: the user's limits first; the call itself is counted when it dials (startCall).
    const { quota } = this.options;
    if (quota) {
      if (this.seatsOf(task.userId) >= quota.concurrentCalls) return { event: "deferred_concurrency", lateMs };
      if (!this.callsHaveRoom(task.userId)) {
        this.failSchedule(task, "daily_limit", false);
        return { event: "blocked", lateMs, code: "daily_limit" };
      }
    }
    const live = this.store.listAll().filter((t) => isActiveCall(t.status)).length;
    if (live + this.starting.size >= this.options.maxConcurrentCalls) return { event: "deferred_concurrency", lateMs };
    if (this.callsInLastDay() >= this.options.maxCallsPerDay) {
      const code = quota ? "service_busy" : "daily_limit";
      this.failSchedule(task, code, false);
      return { event: "blocked", lateMs, code };
    }
    task.autoStart = true;
    this.starting.set(id, task.userId);
    this.transition(task, "planning");
    // Sync audit 1 N5: whatever the plan step does, the seat is freed when it settles; a throw ends the schedule.
    void this.plan(id, this.withConfirmedCallback(task.userId, this.inputOf(task)))
      .catch(() => {
        const current = this.store.get(id);
        if (current?.callAt && (current.status === "planning" || current.status === "awaiting_approval")) {
          this.failSchedule(current, "auto_start_failed");
        }
      })
      .finally(() => this.starting.delete(id));
    return { event: "fire", lateMs };
  }

  /** The task's own input, as create() checked it, for the plan step of a fired schedule. */
  private inputOf(task: CallTask): CallTaskInput {
    const { targetName, phoneNumber, goal, context, language, requesterName, callbackNumber, conditions, targetKind } = task;
    return {
      targetName,
      phoneNumber,
      goal,
      language,
      requesterName,
      ...(context !== undefined && { context }),
      ...(callbackNumber !== undefined && { callbackNumber }),
      ...(conditions !== undefined && { conditions }),
      ...(targetKind !== undefined && { targetKind }),
    };
  }

  /** SPEC-SCHED-001 REQ-025 (OD-10 (A)): a scheduled-origin task never waits in awaiting_approval; it ends with a reason. */
  private failSchedule(task: CallTask, code: string, log = true): void {
    delete task.autoStartBlocked;
    task.error = SCHEDULE_BLOCKED_MESSAGES[code] ?? MISSED_MESSAGE;
    task.failureCode = "schedule_blocked";
    // The runner logs blocks it decides itself; this covers failures after the fire, in the auto-start path.
    if (log) this.log.info({ taskId: task.id, event: "blocked", code }, "Scheduled call blocked");
    this.finishWithoutCall(task, "failed");
  }

  /**
   * Turns a one-line request into a plan-card draft. Creates nothing: no task, no event, no provider call, and
   * nothing about the request is logged (SPEC-INTAKE-001 REQ-001..012). Numbers come only from the request text or
   * from a counterparty who answered before, and every one passes checkTargetNumber.
   */
  // @MX:ANCHOR: [AUTO] Sole owner of intake post-processing: masking before the brain, invented-number removal and
  // the name-containment check after it. Both brains and the HTTP route rely on this being the only place.
  // @MX:REASON: REQ-007/REQ-008 put masking and post-processing in one service layer; a second copy would drift.
  // SPEC-AUTH-001 REQ-010: the history is the acting user's calls; nobody sees who another user called.
  // @MX:SPEC: SPEC-INTAKE-001
  async draftIntake(userId: string, text: string, language: Language = "ko", intakeContext: IntakeContext = {}): Promise<IntakeResult> {
    this.assertNotShuttingDown();
    this.takeDaily(userId, "intake");
    const fromText = findPhoneNumberInText(text);
    const masked = maskPhoneNumbers(text);
    const content = this.brain.draftIntake
      ? await this.brain.draftIntake(masked, language, intakeContext)
      : await this.rules.draftIntake(masked, language);

    const cleanName = content.targetName === null ? "" : stripPhoneNumbers(content.targetName);
    // SPEC-SRV-002 REQ-020: a name may also come from what was read from the user's attachment (never invented).
    const named = intakeContext.attachmentNotes ? `${text}\n${intakeContext.attachmentNotes}` : text;
    const mentioned = cleanName !== "" && normalizeName(named).includes(normalizeName(cleanName));
    const history = answeredHistory(this.store.listByUser(userId));
    const targetName = mentioned ? cleanName : findKnownName(history, named);

    let phoneNumber = fromText.phoneNumber;
    let phoneSource: IntakeResult["phoneSource"] = phoneNumber ? "text" : null;
    if (!phoneNumber && !fromText.numberIssue && targetName) {
      phoneNumber = findHistoryNumber(history, targetName);
      if (phoneNumber) phoneSource = "history";
    }
    // SPEC-SRV-002 REQ-020 (OD-14 (A)): last, and only when exactly one number was read; checked again here.
    const attached = intakeContext.attachmentPhones ?? [];
    if (!phoneNumber && !fromText.numberIssue && attached.length === 1) {
      const check = checkTargetNumber(attached[0]!);
      if (check.kind === "ok") {
        phoneNumber = check.e164;
        phoneSource = "attachment";
      }
    }

    const goal = stripPhoneNumbers(content.goal);
    const context = content.context === null ? "" : stripPhoneNumbers(content.context);
    const missing: IntakeMissingField[] = [];
    if (!targetName) missing.push("targetName");
    if (!phoneNumber) missing.push("phoneNumber");
    if (!goal) missing.push("goal");

    // SPEC-SRV-001 REQ-010: an AI interpretation uses only the model's term; the sentence rule is the rules path's.
    const fromModel = content.source === "llm";
    const placeQuery = fromModel
      ? cleanPlaceQuery(content.placeQuery) || null
      : cleanPlaceQuery(content.placeQuery) || placeQueryFor(masked, targetName || null);
    const placeQuerySource: IntakeResult["placeQuerySource"] = placeQuery ? (fromModel ? "llm" : "rule") : null;
    const targetKind = content.targetKind ?? "unknown";
    // REQ-009: any non-empty call time blocks auto start, even when it cannot be read or is in the past.
    const callAtRequested = typeof content.callAt === "string" && content.callAt.trim() !== "";

    const result: IntakeResult = {
      draft: {
        targetName: targetName || null,
        phoneNumber,
        goal,
        conditions: content.conditions.map(stripPhoneNumbers).filter((condition) => condition !== ""),
        context: context || null,
        language,
      },
      missing,
      phoneSource,
      numberIssue: fromText.numberIssue,
      source: content.source,
      placeQuery,
      targetKind,
      placeQuerySource,
      nearby: content.nearby ?? false,
      callAt: callAtRequested ? this.usableCallAt(content.callAt as string) : null,
      callAtRequested,
      // REQ-018: phone spans by rule on the original text, plus the model's time and amount mentions.
      entities: entitySpans(text, content.mentions),
      contactQueries: contactQueriesFor(targetKind, content.contactQueries, targetName || null),
      // SPEC-INTENT-001 REQ-002: a brain without an intent answer (older fakes) reads as the rules path's.
      ...resolveIntent(content.intent ?? { ...heuristicIntent(masked), intentSource: "heuristic" }, intakeContext, language),
    };
    return this.withContextMemory(result, text, intakeContext, content);
  }

  // @MX:NOTE: [AUTO] SPEC-MEM-001 design.md §3.3, §3.6, §3.8: the new answer keys exist only in their flag variants
  // (context: request, carry; memory: memoryUsed, memoryCandidate, memoryRefused, placeSearchHold), after the code gate.
  // Only counts are logged; no request, carry or memory text (REQ-017).
  private withContextMemory(result: IntakeResult, text: string, context: IntakeContext, content: IntakeContent): IntakeResult {
    const flagContext = context.conversation === true;
    const flagMemory = context.memory !== undefined;
    if (!flagContext && !flagMemory) return result;
    const answer = content.contextAnswer ?? {};
    const gated = gateIntakeMemory({
      intent: result.intent,
      userText: text,
      memory: context.memory ?? [],
      history: context.history ?? [],
      answer,
      lookupQuery: result.lookupQuery,
      placeQuery: result.placeQuery,
      targetName: result.draft.targetName,
      hasNumber: result.draft.phoneNumber !== null || result.numberIssue !== null,
      callText: [result.draft.goal, ...result.draft.conditions, ...(result.draft.context ? [result.draft.context] : [])],
    });
    const { counts } = gated;
    if (Object.values(counts).some((n) => n > 0)) this.log.info({ memoryGate: counts }, "Intake memory gate");
    const placeChanged = gated.placeQuery !== result.placeQuery;
    return {
      ...result,
      lookupQuery: gated.lookupQuery,
      placeQuery: gated.placeQuery,
      placeQuerySource: placeChanged && gated.placeQuery === null ? null : result.placeQuerySource,
      ...(flagContext && {
        request: gated.request === null ? null : maskPhoneNumbers(gated.request),
        carry: gated.carry === null ? null : maskPhoneNumbers(gated.carry),
      }),
      ...(flagMemory && {
        memoryUsed: gated.memoryUsed,
        memoryCandidate: gated.memoryCandidate,
        ...(gated.memoryRefused && { memoryRefused: gated.memoryRefused }),
        ...(gated.placeSearchHold && { placeSearchHold: gated.placeSearchHold }),
      }),
    };
  }

  /** A call time is kept only when it names its offset and lies between one minute and 366 days ahead. */
  private usableCallAt(raw: string): string | null {
    return usableCallAt(raw, this.clock());
  }

  /** User reviewed the plan (optionally edited it) and wants the call placed now. */
  async approvePlan(userId: string, id: string, planOverride?: Partial<CallPlan>): Promise<CallTask> {
    // Check order is fixed: 503 shutting_down -> 404 -> 409 -> 400 number -> 429
    // (SPEC-LIFECYCLE-001 REQ-001 (d), SPEC-POLICY-001 REQ-007).
    this.assertNotShuttingDown();
    this.get(userId, id);
    return this.startCall(id, planOverride);
  }

  /** Places the call of a task whose owner was checked (approvePlan) or that starts by itself (autoStart). */
  private async startCall(id: string, planOverride?: Partial<CallPlan>): Promise<CallTask> {
    this.assertNotShuttingDown();
    const task = this.getInternal(id);
    this.assertNotClosing(task.userId);
    if (task.status !== "awaiting_approval" || !task.plan) {
      throw new ServiceError(409, "invalid_state", "The plan is not waiting for approval");
    }
    // Tasks loaded from the data file never went through create(), so the stored number is re-checked here.
    this.requireDialableNumber(task.phoneNumber);
    this.assertWithinLimits(task);
    // Owner decision 2026-12-26 (PR④ re-review S-B): the number said is the one confirmed now, never a stored copy.
    const confirmed = this.withConfirmedCallback(task.userId, task).callbackNumber;
    if (confirmed !== undefined) task.callbackNumber = confirmed;

    task.plan = { ...task.plan, ...planOverride };
    // A user-edited plan is never replaced by a late AI plan (design.md §7).
    if (planOverride?.questionsToAsk) this.refinable.delete(id);
    // A successful start, manual or automatic, supersedes an earlier blocked auto start (SPEC-INTAKE-001 REQ-015).
    delete task.autoStartBlocked;
    // Sync audit 1 N3: the same clock the daily limit counts with.
    task.startedAt = this.clock().toISOString();
    this.transition(task, "dialing");

    const session = this.openSession(task.id);
    try {
      await this.provider.start(session);
    } catch (error) {
      session.end({ error: `전화 연결에 실패했습니다: ${(error as Error).message}`, failureCode: "dial_failed" });
    }
    return this.getInternal(id);
  }

  async cancel(userId: string, id: string): Promise<CallTask> {
    const task = this.get(userId, id);
    if (isTerminal(task.status) || task.status === "summarizing") return task;

    if (isActiveCall(task.status)) {
      const connected = task.status === "in_progress";
      await this.provider.hangup(id);
      // A connected call already produced something worth summarizing.
      if (connected) this.endSession(id, {});
      else this.finishWithoutCall(task, "canceled");
    } else {
      this.finishWithoutCall(task, "canceled");
    }
    return this.get(userId, id);
  }

  respondToApproval(userId: string, taskId: string, approvalId: string, input: ApprovalResponseInput): CallTask {
    const task = this.get(userId, taskId);
    const approval = task.approvals.find((a) => a.id === approvalId);
    const pending = this.pendingApprovals.get(approvalId);
    if (!approval || !pending || approval.status !== "pending") {
      throw new ServiceError(409, "approval_closed", "This approval is no longer pending");
    }
    // Sanitized after the 409 check, so a closed approval is left untouched (SPEC-APPROVAL-001 REQ-002, REQ-010).
    this.resolveApproval(approvalId, {
      status: input.approve ? "approved" : "rejected",
      reason: input.approve ? "user_approved" : "user_rejected",
      comment: input.comment === undefined ? undefined : sanitizeApprovalComment(input.comment),
    });
    return this.get(userId, taskId);
  }

  /**
   * SPEC-SRV-002 REQ-001..003: passes the requester's note to the live call. Check order: 404 -> 409 not_in_call ->
   * 400 empty after masking -> 429 guidance_limit -> provider (dropped -> 409 not_deliverable). Never approves,
   * creates, cancels or hangs up; nothing about the note is logged and the count lives in session memory only.
   */
  // @MX:ANCHOR: [AUTO] The only path from the user's words to a live call outside the approval tool.
  // @MX:REASON: REQ-003 structure test keeps approvals, task creation and hang-up out of this method.
  // @MX:SPEC: SPEC-SRV-002
  addGuidance(userId: string, taskId: string, rawText: string): { task: CallTask; guidance: GuidanceResult } {
    const task = this.get(userId, taskId);
    const running = this.sessions.get(taskId);
    if (task.status !== "in_progress" || !running || running.ending) {
      throw new ServiceError(409, "not_in_call", "The call is not in progress");
    }
    const text = sanitizeApprovalComment(rawText);
    if (text === undefined) throw new ServiceError(400, "invalid_request", "text is empty");
    if (running.guidanceCount >= GUIDANCE_PER_SESSION) {
      throw new ServiceError(429, "guidance_limit", "No more notes for this call");
    }
    const note: GuidanceNote = { id: randomUUID(), text };
    const delivery: GuidanceDelivery = running.guidance ? running.guidance(note) : "dropped";
    this.log.info({ op: "guidance", taskId, chars: [...text].length, delivery }, "Call guidance");
    if (delivery === "dropped") {
      throw new ServiceError(409, "not_deliverable", "The call cannot take notes now");
    }
    running.guidanceCount += 1;
    const at = now();
    const current = this.store.get(taskId);
    if (current && isActiveCall(current.status)) {
      current.transcript.push({ id: randomUUID(), speaker: "system", text: `${NOTE_PREFIX[current.language]} ${text}`, at });
      this.persist(current);
    }
    return { task: this.get(userId, taskId), guidance: { id: note.id, text, delivery, at } };
  }

  delete(userId: string, id: string): void {
    const task = this.get(userId, id);
    if (!isTerminal(task.status) && task.status !== "awaiting_approval") {
      throw new ServiceError(409, "invalid_state", "Finish or cancel the call before deleting it");
    }
    this.store.delete(id);
    this.refinable.delete(id);
    this.bus.publish({ type: "task.deleted", userId: task.userId, taskId: id });
  }

  /** SPEC-PROMPT-001 REQ-005: the tag of the prompt file the brain used, kept on the task (internal field). */
  private recordPromptTag(task: CallTask, prompt: "plan" | "summary"): void {
    const tag = this.brain.promptTag?.(prompt);
    if (tag) task.promptTags = { ...task.promptTags, [prompt]: tag };
  }

  private async plan(id: string, input: CallTaskInput): Promise<void> {
    if (this.store.get(id)?.autoStart) return this.planForAutoStart(id, input);
    let planned: CallTask | undefined;
    try {
      const plan = await this.brain.createPlan(input);
      const task = this.store.get(id);
      if (!task || task.status !== "planning") return;
      task.plan = plan;
      this.recordPromptTag(task, "plan");
      this.transition(task, "awaiting_approval");
      planned = task;
    } catch (error) {
      const task = this.store.get(id);
      if (!task || task.status !== "planning") return;
      task.error = `통화 계획을 세우지 못했습니다: ${(error as Error).message}`;
      this.transition(task, "failed");
    }
    // Outside the try: an auto-start error must never reach the catch above, which would swallow it silently.
    // This is the only auto-start trigger, so loaded, canceled or failed tasks never start (SPEC-INTAKE-001 REQ-016).
    if (planned?.autoStart) await this.autoStart(planned);
  }

  // @MX:WARN: [AUTO] Runs unawaited from create(); the AI plan keeps running after the call was placed.
  // @MX:REASON: OD-4 (A): dial at once with the rule plan, swap in the AI plan only while it can still reach the call.
  // @MX:SPEC: SPEC-SRV-001
  /**
   * SPEC-SRV-001 REQ-008 (OD-4 (A)): the rule plan goes in at once, the task is written to disk, then the call is
   * placed through the usual auto-start checks. The AI plan is asked for first and swapped in later (refinePlan).
   */
  private async planForAutoStart(id: string, input: CallTaskInput): Promise<void> {
    // Asked first, so the AI has the most time; a failure only means the call keeps the rule plan.
    let aiPlan: Promise<CallPlan | undefined>;
    try {
      aiPlan = this.brain.createPlan(input).catch(() => undefined);
    } catch {
      aiPlan = Promise.resolve(undefined);
    }

    const plan = await this.rules.createPlan(input);
    const task = this.store.get(id);
    if (!task || task.status !== "planning") return;
    task.plan = plan;
    this.transition(task, "awaiting_approval");
    this.refinable.add(id);
    void aiPlan.then((ai) => this.refinePlan(id, ai));

    try {
      await this.store.flush();
    } catch {
      const current = this.store.get(id);
      if (!current || current.status !== "awaiting_approval") return;
      if (current.callAt) return this.failSchedule(current, "store_unavailable");
      current.autoStartBlocked = { code: "store_unavailable", message: STORE_UNAVAILABLE_MESSAGE };
      this.persist(current);
      return;
    }
    await this.autoStart(task);
  }

  /** Replaces the rule plan's body with the AI plan while no agent instructions were built yet (design.md §7). */
  private refinePlan(id: string, plan: CallPlan | undefined): void {
    const allowed = this.refinable.delete(id);
    if (!plan || !allowed) return;
    const task = this.store.get(id);
    if (!task?.plan) return;
    const live = task.status === "dialing" || task.status === "ringing";
    const waiting = task.status === "awaiting_approval";
    if (!live && !waiting) return;
    task.plan = {
      ...task.plan,
      steps: plan.steps,
      questionsToAsk: plan.questionsToAsk,
      approvalPoints: plan.approvalPoints,
      fallback: plan.fallback,
      ...(plan.doneWhen && { doneWhen: plan.doneWhen }),
    };
    this.recordPromptTag(task, "plan");
    this.persist(task);
  }

  /**
   * Places the call the user already confirmed on the plan card, through the same checks as a manual approval.
   * Never throws: any failure is recorded on the task as autoStartBlocked and the task stays awaiting_approval.
   */
  // @MX:WARN: [AUTO] Runs unawaited from create() (via plan()); a throw here would be an unhandled rejection.
  // @MX:REASON: SPEC-INTAKE-001 REQ-015 requires every auto-start failure to be recorded, never propagated (design.md §5).
  // @MX:SPEC: SPEC-INTAKE-001
  private async autoStart(task: CallTask): Promise<void> {
    try {
      // The template greeting always discloses the AI; the user never saw the plan body (OD-7, REQ-014).
      await this.startCall(task.id, { openingLine: openingLine(this.prompts, task) });
    } catch (error) {
      try {
        const current = this.store.get(task.id);
        if (!current || current.status !== "awaiting_approval") return;
        // SPEC-SCHED-001 REQ-007/025: only scheduled-origin tasks take these branches.
        if (current.callAt) {
          if (error instanceof ServiceError && error.code === "shutting_down") return this.returnToSchedule(current);
          return this.failSchedule(current, error instanceof ServiceError ? error.code : "auto_start_failed");
        }
        current.autoStartBlocked =
          error instanceof ServiceError
            ? { code: error.code, message: error.message }
            : { code: "auto_start_failed", message: AUTO_START_FAILED_MESSAGE };
        this.persist(current);
      } catch {
        this.log.warn({ taskId: task.id, reason: "auto_start_not_recorded" }, "Auto start failure could not be recorded");
      } finally {
        this.starting.delete(task.id);
      }
    }
  }

  private assertNotClosing(userId: string): void {
    if (this.options.closing?.has(userId)) throw new ServiceError(409, "withdrawal_in_progress", "This account is being withdrawn");
  }

  // ── withdrawal (SPEC-AUTH-001 design.md §7.1) ───────────────────────────

  // @MX:NOTE: [AUTO] Synchronous, so the withdrawal can check and lock in one step (step 1): a seat taken by a fired
  // schedule counts as a live call although it has not dialed yet.
  // @MX:SPEC: SPEC-AUTH-001 REQ-017
  hasLiveCall(userId: string): boolean {
    return this.store.listByUser(userId).some((task) => isActiveCall(task.status)) || [...this.starting.values()].includes(userId);
  }

  /**
   * Step 3: hangs up the user's live calls and cancels the rest of their unfinished tasks (schedules included), without a
   * summary. Returns the provider call ids whose hang-up failed, to be hung up again.
   */
  async stopUser(userId: string): Promise<string[]> {
    const failed: string[] = [];
    const live = this.store.listByUser(userId).filter((task) => isActiveCall(task.status));
    for (const task of live) {
      const session = this.sessions.get(task.id);
      if (!session) continue;
      // Provider callbacks of these calls end nothing normally from now on.
      session.ending = true;
      clearTimeout(session.durationTimer);
    }
    await Promise.all(
      live.map(async (task) => {
        const outcome: HangupOutcome = await (this.provider.tryHangup
          ? this.provider.tryHangup(task.id)
          : this.provider.hangup(task.id).then((): HangupOutcome => ({ ok: true }))
        ).catch((): HangupOutcome => ({ ok: false }));
        const callId = outcome.ok ? undefined : (outcome.providerCallId ?? this.store.get(task.id)?.providerCallId ?? task.providerCallId);
        if (callId) failed.push(callId);
      }),
    );
    for (const task of this.store.listByUser(userId)) {
      if (isTerminal(task.status) || task.status === "summarizing") continue;
      for (const approval of task.approvals) if (approval.status === "pending") approval.status = "expired";
      this.finishWithoutCall(task, "canceled");
    }
    return failed;
  }

  /** Step 4: resolves when the summaries and transcript passes of the user's calls that were already running ended. */
  async settleUser(userId: string): Promise<void> {
    const mine = [...this.background].filter(([taskId]) => this.store.get(taskId)?.userId === userId).map(([, work]) => work);
    await Promise.all(mine.map((work) => work.catch(() => undefined)));
  }

  /** Step 5, after the rows: what memory still holds of these tasks (design.md §4.3). */
  forgetTasks(taskIds: readonly string[]): void {
    const ids = new Set(taskIds);
    for (const id of ids) {
      const session = this.sessions.get(id);
      if (session) {
        session.ending = true;
        clearTimeout(session.durationTimer);
        session.controller.abort();
        this.sessions.delete(id);
      }
      this.refinable.delete(id);
      this.starting.delete(id);
      this.background.delete(id);
    }
    for (const [approvalId, pending] of this.pendingApprovals) {
      if (!ids.has(pending.taskId)) continue;
      clearTimeout(pending.timer);
      this.pendingApprovals.delete(approvalId);
    }
  }

  private assertNotShuttingDown(): void {
    if (this.shuttingDown) {
      throw new ServiceError(503, "shutting_down", "서버가 종료 중입니다. 잠시 후 다시 시도해 주세요.");
    }
  }

  /** Maps the domain number rule to a ServiceError; returns the E.164 value to dial. */
  private requireDialableNumber(phoneNumber: string): string {
    const check = checkTargetNumber(phoneNumber);
    if (check.kind === "invalid") throw new ServiceError(400, "invalid_phone", INVALID_PHONE_MESSAGE);
    if (check.kind === "blocked") throw new ServiceError(400, "blocked_number", BLOCKED_NUMBER_MESSAGE);
    return check.e164;
  }

  /**
   * Same number rule as the target, but never an error: invalid or blocked callback numbers are
   * dropped (stored as undefined) so the task is still created (SPEC-POLICY-001 REQ-004, owner decision).
   */
  private allowedCallbackNumber(raw: string | undefined): string | undefined {
    if (!raw) return undefined;
    const check = checkTargetNumber(raw);
    return check.kind === "ok" ? check.e164 : undefined;
  }

  // @MX:WARN: [AUTO] Checks and counts the user's call in one synchronous step, right before the task turns to dialing.
  // @MX:REASON: An await in between would let two approvals share the last seat or the last call of the day (AC-012 e).
  // @MX:SPEC: SPEC-AUTH-001 REQ-012
  private assertWithinLimits(task: CallTask): void {
    this.assertPhone(task.userId, task.callbackNumber);
    const { quota } = this.options;
    if (quota) {
      if (this.seatsOf(task.userId, task.id) >= quota.concurrentCalls) {
        throw new ServiceError(429, "too_many_active_calls", "Too many calls are in progress");
      }
      if (!this.callsHaveRoom(task.userId)) throw dailyLimit("Daily call limit reached");
    }
    const tasks = this.store.listAll();
    if (tasks.filter((t) => isActiveCall(t.status)).length >= this.options.maxConcurrentCalls) {
      if (quota) throw serviceBusy();
      throw new ServiceError(429, "too_many_active_calls", "Too many calls are in progress");
    }
    if (this.callsInLastDay() >= this.options.maxCallsPerDay) {
      throw quota ? serviceBusy() : dailyLimit("Daily call limit reached");
    }
    // Counted only once nothing else can refuse the call.
    if (quota?.take(task.userId, "calls")) {
      const phone = this.options.phones?.verified(task.userId);
      if (phone) quota.addToSubject(phone.subject, "calls");
    }
  }

  /** AC-012 h: the user's calls and, once a number is confirmed, that number's calls by any account. */
  private callsHaveRoom(userId: string): boolean {
    const { quota, phones } = this.options;
    if (!quota) return true;
    const phone = phones?.verified(userId);
    return quota.hasRoom(userId, "calls") && (!phone || quota.subjectHasRoom(phone.subject, "calls"));
  }

  // @MX:NOTE: [AUTO] Owner decision 2026-12-26: a real-call server says the account's confirmed number when the app sent
  // none (it sends none there). Never stored before the dial, so a number changed meanwhile is not left behind
  // (PR④ re-review S-B); only a number the user sent is compared (phoneProblem). Practice servers fill nothing (§8).
  // @MX:SPEC: SPEC-AUTH-001 REQ-016
  private withConfirmedCallback<T extends { callbackNumber?: string }>(userId: string, input: T): T {
    if (!this.options.requirePhone || input.callbackNumber !== undefined) return input;
    const number = this.options.phones?.verified(userId)?.number;
    return number === undefined ? input : { ...input, callbackNumber: number };
  }

  private assertPhone(userId: string, callbackNumber: string | undefined): void {
    const problem = this.phoneProblem(userId, callbackNumber);
    if (problem === "phone_verification_required") throw phoneVerificationRequired();
    if (problem === "callback_not_verified") throw callbackNotVerified();
  }

  // @MX:WARN: [AUTO] Synchronous like the limit checks: a number unconfirmed between the check and the dial would let an
  // account call without one (REQ-016).
  // @MX:REASON: create, startCall and fireScheduled all decide in one step; an await here would open that gap.
  // @MX:SPEC: SPEC-AUTH-001 REQ-016
  private phoneProblem(userId: string, callbackNumber: string | undefined): "phone_verification_required" | "callback_not_verified" | undefined {
    const { phones, requirePhone } = this.options;
    if (!requirePhone) return undefined;
    const phone = phones?.verified(userId);
    if (!phone) return "phone_verification_required";
    if (callbackNumber !== undefined && callbackNumber !== phone.number) return "callback_not_verified";
    return undefined;
  }

  /** The user's live calls and fired schedules that have not dialed yet, without `exceptId` (its own seat). */
  private seatsOf(userId: string, exceptId?: string): number {
    const live = this.store.listByUser(userId).filter((t) => isActiveCall(t.status)).length;
    return live + [...this.starting].filter(([id, owner]) => owner === userId && id !== exceptId).length;
  }

  /** Counts one unit of the user's day, or 429 daily_limit. Nothing to count without a quota (static mode). */
  private takeDaily(userId: string, kind: "task_create" | "intake"): void {
    const { quota } = this.options;
    if (quota && !quota.take(userId, kind)) throw dailyLimit("Daily limit reached");
  }

  /**
   * The server-wide count behind maxCallsPerDay. With user limits it is today's started calls from the usage counts
   * (SPEC-AUTH-001 plan §F.2), which deleting a task does not lower; otherwise calls started in the last 24 hours on
   * the injected clock (SPEC-SCHED-001 REQ-025).
   */
  private callsInLastDay(): number {
    if (this.options.quota) return this.options.quota.usedByServer("calls");
    const since = this.clock().getTime() - 24 * 60 * 60 * 1000;
    return this.store.listAll().filter((t) => t.startedAt && Date.parse(t.startedAt) >= since).length;
  }

  private openSession(taskId: string): CallSession {
    const controller = new AbortController();
    const durationTimer = setTimeout(() => {
      void this.provider.hangup(taskId);
      this.endSession(taskId, {});
    }, this.options.maxCallDurationMs);
    this.sessions.set(taskId, { controller, durationTimer, ending: false, guidanceCount: 0 });

    const updateActive = (fn: (task: CallTask) => void) => {
      const task = this.store.get(taskId);
      if (task && isActiveCall(task.status)) fn(task);
    };

    return {
      taskId,
      signal: controller.signal,
      task: () => this.getInternal(taskId),
      agentInstructions: () => {
        // From here on the call uses these instructions; a later AI plan would only make the record disagree.
        this.refinable.delete(taskId);
        const task = this.getInternal(taskId);
        const built = composeAgentInstructions(this.prompts, task, this.clock());
        // SPEC-PROMPT-001 REQ-005/008: the record keeps which files the call used and whether the opening line was
        // swapped; the stored plan text stays what the user saw. Never the instructions themselves.
        const stored = this.store.get(taskId);
        if (stored) {
          stored.promptTags = { ...stored.promptTags, call: callPromptTag(this.prompts, stored) };
          if (built.openingLineReplaced) {
            stored.openingLineReplaced = true;
            this.log.info({ taskId, openingLineReplaced: true }, "Opening line replaced by the template");
          }
          this.persist(stored);
        }
        return built.text;
      },
      promptTag: () => callPromptTag(this.prompts, this.getInternal(taskId)),
      markRinging: () =>
        updateActive((task) => {
          if (task.status === "dialing") this.transition(task, "ringing");
        }),
      markConnected: () =>
        updateActive((task) => {
          if (task.status === "in_progress") return;
          task.connectedAt = now();
          this.transition(task, "in_progress");
        }),
      appendTranscript: (speaker: Speaker, text: string) =>
        updateActive((task) => {
          const trimmed = text.trim();
          if (!trimmed) return;
          task.transcript.push({ id: randomUUID(), speaker, text: trimmed, at: now() });
          this.persist(task);
        }),
      requestApproval: (question: string, details?: ApprovalToolDetails) =>
        this.requestApproval(taskId, question, controller.signal, details),
      onGuidance: (listener: (note: GuidanceNote) => GuidanceDelivery) => {
        const running = this.sessions.get(taskId);
        if (!running) return () => {};
        running.guidance = listener;
        return () => {
          if (running.guidance === listener) delete running.guidance;
        };
      },
      recordProviderCallId: (providerCallId: string) =>
        updateActive((task) => {
          if (!providerCallId || task.providerCallId === providerCallId) return;
          task.providerCallId = providerCallId;
          this.persist(task);
        }),
      end: (options?: EndOptions) => this.endSession(taskId, options ?? {}),
    };
  }

  private requestApproval(
    taskId: string,
    question: string,
    signal: AbortSignal,
    raw?: ApprovalToolDetails,
  ): Promise<ApprovalDecision> {
    const declined: ApprovalDecision = { approved: false, reason: "canceled" };
    const task = this.store.get(taskId);
    if (!task || !isActiveCall(task.status) || signal.aborted || this.shuttingDown) return Promise.resolve(declined);

    const requestedAt = new Date();
    // SPEC-SRV-001 REQ-015: the same check for every provider; a bad detail is dropped alone.
    const details = raw ? checkApprovalDetails(question, raw) : {};
    const approval: ApprovalRequest = {
      id: randomUUID(),
      question,
      status: "pending",
      requestedAt: requestedAt.toISOString(),
      expiresAt: new Date(requestedAt.getTime() + this.options.approvalTimeoutMs).toISOString(),
      ...details,
      // SPEC-AGENT-001 REQ-019: display-only risk from the checked kind; enforcement below is unchanged.
      risk: approvalRisk(details.kind),
    };
    task.approvals.push(approval);
    this.persist(task);

    return new Promise<ApprovalDecision>((resolve) => {
      const timer = setTimeout(
        () => this.resolveApproval(approval.id, { status: "expired", reason: "expired" }),
        this.options.approvalTimeoutMs,
      );
      this.pendingApprovals.set(approval.id, { taskId, resolve, timer });
      signal.addEventListener(
        "abort",
        () => this.resolveApproval(approval.id, { status: "expired", reason: "canceled" }),
        { once: true },
      );
    });
  }

  private resolveApproval(
    approvalId: string,
    input: { status: Extract<ApprovalStatus, "approved" | "rejected" | "expired">; reason: ApprovalDecisionReason; comment?: string },
  ): void {
    const pending = this.pendingApprovals.get(approvalId);
    if (!pending) return;
    this.pendingApprovals.delete(approvalId);
    clearTimeout(pending.timer);

    const task = this.store.get(pending.taskId);
    const approval = task?.approvals.find((a) => a.id === approvalId);
    if (task && approval && approval.status === "pending") {
      approval.status = input.status;
      approval.resolvedAt = now();
      if (input.comment) {
        approval.userComment = input.comment;
        // Written by the service for every provider, and before resolve() wakes the provider,
        // so the guidance precedes the agent's next line (SPEC-APPROVAL-001 REQ-006).
        if (isActiveCall(task.status)) {
          const text = `${GUIDANCE_PREFIX[task.language]} ${input.comment}`;
          task.transcript.push({ id: randomUUID(), speaker: "system", text, at: now() });
        }
      }
      this.persist(task);
    }
    pending.resolve({
      approved: input.status === "approved",
      comment: input.comment,
      reason: input.reason,
    });
  }

  private endSession(taskId: string, options: EndOptions): void {
    const session = this.sessions.get(taskId);
    if (!session || session.ending) return;
    session.ending = true;
    clearTimeout(session.durationTimer);
    session.controller.abort();
    this.sessions.delete(taskId);

    const task = this.store.get(taskId);
    if (!task || !isActiveCall(task.status)) return;
    task.endedAt = now();
    if (options.error) task.error = options.error;
    // The first code decided is kept; summarize() only fills a missing one (design.md §8.1).
    if (options.failureCode) task.failureCode ??= options.failureCode;
    // SPEC-AUTH-001 design.md §7.1 step 3: no new AI summary for a user being withdrawn.
    if (this.options.closing?.has(task.userId)) {
      this.transition(task, "canceled");
      return;
    }
    this.transition(task, "summarizing");
    const work = this.summarize(taskId).finally(() => {
      if (this.background.get(taskId) === work) this.background.delete(taskId);
    });
    this.background.set(taskId, work);
  }

  private async summarize(taskId: string): Promise<void> {
    const task = this.store.get(taskId);
    if (!task) return;
    const hadSpeech = task.transcript.some((t) => t.speaker === "callee" || t.speaker === "agent");
    // Answered-but-silent (no media / Realtime) used to become status=completed with empty transcript.
    if (!hadSpeech && !task.error) {
      task.error = task.connectedAt
        ? "상대가 전화를 받았지만 대화가 기록되지 않았습니다. 음성 AI/미디어 스트림 연결을 확인해 주세요."
        : "통화가 연결되지 않았습니다.";
    }
    if (!hadSpeech) task.failureCode ??= task.connectedAt ? "no_conversation" : "dial_failed";
    try {
      task.outcome = await this.brain.summarize(task);
      if (task.outcome.source === "llm") this.recordPromptTag(task, "summary");
      // SPEC-CHAT-003 REQ-020: counts per kind only; labels and reminder titles never reach the log.
      const actions = task.outcome.nextActions ?? [];
      if (actions.length > 0) {
        const counts: Record<string, number> = {};
        for (const action of actions) counts[action.kind] = (counts[action.kind] ?? 0) + 1;
        this.log.info({ taskId, nextActions: counts }, "Next actions suggested");
      }
    } catch (error) {
      task.error ??= `요약에 실패했습니다: ${(error as Error).message}`;
    }
    const status = task.error && !hadSpeech ? "failed" : "completed";
    // The reason line is for failed tasks only: a call with a conversation completed (callService.ts:612 rule).
    if (status === "completed") delete task.failureCode;
    this.transition(task, status);
    if (hadSpeech) await this.attachTranscriptEntities(taskId);
  }

  /** SPEC-SRV-001 REQ-019 (OD-3 (B)): one entities call after the summary, then one more save. Failure leaves no spans. */
  private async attachTranscriptEntities(taskId: string): Promise<void> {
    const task = this.store.get(taskId);
    if (!task || !this.brain.extractEntities) return;
    let spans: Map<string, EntitySpan[]> | undefined;
    try {
      spans = await this.brain.extractEntities(task);
    } catch {
      spans = undefined;
    }
    if (!spans || spans.size === 0) return;
    // Deleted meanwhile: never brought back.
    const current = this.store.get(taskId);
    if (!current) return;
    for (const entry of current.transcript) {
      const found = spans.get(entry.id);
      if (found) entry.entities = found;
    }
    this.persist(current);
  }

  private finishWithoutCall(task: CallTask, status: "canceled" | "failed"): void {
    const session = this.sessions.get(task.id);
    if (session) {
      session.ending = true;
      clearTimeout(session.durationTimer);
      session.controller.abort();
      this.sessions.delete(task.id);
    }
    task.endedAt = now();
    this.transition(task, status);
  }

  private transition(task: CallTask, to: TaskStatus): void {
    assertTransition(task.status, to);
    // A fired schedule holds a seat only until it dials, ends, is blocked or goes back to scheduled.
    if (to !== "planning" && to !== "awaiting_approval") this.starting.delete(task.id);
    task.status = to;
    this.persist(task);
  }

  // @MX:NOTE: [AUTO] SPEC-INTG-001 REQ-019: the one place busy ranges are cleared, so every path (transition, restart
  // recovery, shutdown) drops them: all of them on a finished task, ended ones (on the injected clock) otherwise.
  private persist(task: CallTask): void {
    if (task.busyTimes) {
      const left = isTerminal(task.status) ? [] : unexpiredBusyTimes(task.busyTimes, this.clock());
      if (left.length > 0) task.busyTimes = left;
      else delete task.busyTimes;
    }
    task.version += 1;
    task.updatedAt = now();
    // A late save of an erased user is refused by the store, and then nothing is published (design.md §7.1).
    if (this.store.save(task) === false) return;
    this.bus.publish({ type: "task.updated", userId: task.userId, task });
  }
}
