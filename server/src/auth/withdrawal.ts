import { randomUUID } from "node:crypto";
import type { AccountStore, AccountTx, RetryCall, WithdrawalRow } from "./accountStore.js";
import { providerTokenContext } from "./accounts.js";
import { AuthError, withdrawalInProgress } from "./errors.js";
import { NoticeRejected, type NoticeProvider, type NoticeVerifier, type ProviderNotice } from "./identity/notices.js";
import { seal, subjectKeyOf, unseal } from "./secrets.js";
import type { SessionStreams } from "./sessionStreams.js";

// SPEC-AUTH-001 REQ-004, REQ-017, REQ-018, design.md §7.1 and §7.2: the steps of a withdrawal.

const MINUTE_MS = 60_000;
const DAY_MS = 24 * 60 * MINUTE_MS;
/** Step 4: how long running work may take before the records are erased anyway. */
export const SETTLE_MS = 15_000;
/** A hang-up that failed is tried again for this long. */
export const CALL_RETRY_MS = 15 * MINUTE_MS;
/** Then the provider values go, told or not. */
export const REVOKE_FOR_MS = 7 * DAY_MS;
/** The refresh token hashes of a withdrawn account answer account_withdrawn this long. */
export const WITHDRAWN_TOKENS_MS = 90 * DAY_MS;
/** An account without any consent goes this long after its last login (OD-13). */
export const UNCONSENTED_MS = 24 * 60 * MINUTE_MS;
/** Apple's consent-revoked this long after our revocation was answered is its echo (design.md §7.2). */
export const ECHO_AFTER_MS = MINUTE_MS;
/** A revocation without an answer counts as answered when its time limit ended (REVOKE_TIMEOUT_MS of apple.ts). */
const REVOKE_LIMIT_MS = 10_000;
const TICK_MS = MINUTE_MS;
const SWEEP_MS = 60 * MINUTE_MS;
const LONGEST_WAIT_MS = 6 * 60 * MINUTE_MS;

/** In memory only: users between step 1 and the end of step 5, and revocations on their way (design.md §7.1, §7.2). */
export class WithdrawalState {
  readonly closing = new Set<string>();
  readonly revoking = new Set<string>();
}

/** What the services do for a withdrawal; the wiring joins calls, runs and routines (withdrawalWiring.ts). */
export interface UserWork {
  /** Step 1, synchronous: a live call, or one about to dial. */
  hasLiveCall(userId: string): boolean;
  /** Step 3: stops everything; returns the provider call ids whose hang-up failed. */
  stop(userId: string): Promise<string[]>;
  /** Step 4: resolves when the work that was running has ended. */
  settle(userId: string): Promise<void>;
  /** Step 5, after the rows: memory and evidence folders. */
  forget(userId: string, erased: { taskIds: string[]; runIds: string[] }): Promise<void>;
  /** True when the call is gone. */
  hangUpAgain(providerCallId: string): Promise<boolean>;
}

export interface Eraser {
  erase(userId: string, withdrawalId: string, subjectKey: string): { taskIds: string[]; runIds: string[]; rewritten: boolean };
  rewrite(): boolean;
}

/** Tells a provider that the account is gone: Apple gets the token, Kakao the member number. True when it took it. */
export type Revoker = (value: string) => Promise<boolean>;

export type WithdrawalStep = 3 | 4 | 5 | 6;
export interface WithdrawalHooks {
  /** Test seam: awaited before each step. */
  beforeStep?: (step: WithdrawalStep) => Promise<void>;
}

export interface WithdrawalOptions {
  store: AccountStore;
  streams: SessionStreams;
  state: WithdrawalState;
  work: UserWork;
  eraser: Eraser;
  revokers: { apple?: Revoker; kakao?: Revoker };
  providerTokenKey: Uint8Array;
  subjectKey: Uint8Array;
  clock: () => number;
  logger: { info(data: object, message: string): void; warn(data: object, message: string): void; error(data: object, message: string): void };
  settleMs?: number;
  hooks?: WithdrawalHooks;
  /** The providers whose notices are taken (REQ-018); a provider without one has no webhook route. */
  verifiers?: Partial<Record<NoticeProvider, NoticeVerifier>>;
}

interface Begun {
  id: string;
  userId: string;
  sessionIds: string[];
  manualRevoke: boolean;
}

/** What one try of step 6 does, decided in the transaction that read the row (review S-5). */
type NotifyPlan = { row: WithdrawalRow; then: "settle" | "drop" | "expire" } | { row: WithdrawalRow; then: "call"; revoker: Revoker; value: string; startedAt: number };

/** Apple's token sits in the withdrawal row bound to that row, so it opens nowhere else. */
const withdrawalContext = (id: string) => JSON.stringify(["withdrawal", id]);

const callInProgress = () => new AuthError(409, "call_in_progress", "A call is going on; agree to hang it up first");

export class WithdrawalService {
  readonly hooks: WithdrawalHooks;
  private readonly jobs = new Set<Promise<void>>();
  /** Withdrawal ids whose steps run now: one run of each at a time, whoever starts it (review S-1, N-3). */
  private readonly running = new Set<string>();
  private readonly reachedSteps = new Set<WithdrawalStep>();
  private timers: NodeJS.Timeout[] = [];
  private ticking: Promise<void> | undefined;

  constructor(private readonly options: WithdrawalOptions) {
    this.hooks = options.hooks ?? {};
  }

  // @MX:ANCHOR: [AUTO] The one way a user leaves: steps 1 and 2 here, the rest in finish().
  // @MX:REASON: Nothing may change when a call is live and hangUp is false, and step 2 is the promise the app is given:
  // once it is written the erase must end, also across a restart (REQ-017, AC-017 b c).
  // @MX:SPEC: SPEC-AUTH-001 REQ-017
  async withdraw(userId: string, { hangUp }: { hangUp: boolean }): Promise<{ manualRevoke?: ["apple"] }> {
    const { state, work, store } = this.options;
    // Step 1, without a wait between the check and the lock.
    if (state.closing.has(userId)) throw withdrawalInProgress();
    if (!hangUp && work.hasLiveCall(userId)) throw callInProgress();
    state.closing.add(userId);
    let begun: Begun | undefined;
    try {
      begun = await store.run((tx) => this.begin(tx, userId, { keepTokens: true }));
    } catch (error) {
      state.closing.delete(userId);
      throw error;
    }
    if (!begun) throw withdrawalInProgress();
    this.started(begun);
    return begun.manualRevoke ? { manualRevoke: ["apple"] } : {};
  }

  /** True when notices of this provider are taken. */
  accepts(provider: NoticeProvider): boolean {
    return this.options.verifiers?.[provider] !== undefined;
  }

  // @MX:ANCHOR: [AUTO] A provider notice: verified, then its jti and step 2 written in one transaction, then answered.
  // @MX:REASON: Answering before the write loses the withdrawal when the server stops in between; a late notice must
  // not remove an account made again after it (AC-018 e i). Steps 3 to 6 run after the answer.
  // @MX:SPEC: SPEC-AUTH-001 REQ-018
  /** Rejects with NoticeRejected when the notice is not genuine; any other rejection means it was not stored. */
  async receive(provider: NoticeProvider, raw: string): Promise<void> {
    const verify = this.options.verifiers?.[provider];
    if (!verify) throw new NoticeRejected();
    const notice = await verify(raw);
    const { store, state, clock } = this.options;
    let locked: string | undefined;
    let begun: Begun | undefined;
    try {
      begun = await store.run((tx) => {
        if (!tx.rememberProviderEvent(notice.provider, notice.jti, clock())) return undefined;
        const userId = this.actedOn(tx, notice);
        if (!userId || state.closing.has(userId)) return undefined;
        const started = this.begin(tx, userId, { keepTokens: true, notice: notice.provider });
        // There is no confirmation screen for a notice: a live call is hung up (design.md §7.2).
        if (started) state.closing.add((locked = userId));
        return started;
      });
    } catch (error) {
      if (locked) state.closing.delete(locked);
      throw error;
    }
    if (!begun) return;
    this.options.logger.info({ provider }, "A provider notice started a withdrawal");
    this.started(begun);
  }

  /** The user a notice removes, or undefined when it is to be ignored (design.md §7.2). */
  private actedOn(tx: AccountTx, notice: ProviderNotice): string | undefined {
    if (notice.kind === "ignore" || !notice.subject || notice.eventMs === undefined) return undefined;
    const identity = tx.identityBySubject(notice.provider, notice.subject);
    if (!identity) return undefined;
    // Both times are the provider's clock: anything up to the last login happened before this account.
    if (notice.eventMs / 1000 <= identity.lastIatSec) return undefined;
    if (notice.kind === "consent-revoked") {
      const ours = tx.revocationOf(subjectKeyOf(this.options.subjectKey, notice.provider, notice.subject));
      if (ours) {
        // event_time may be in seconds: the call's time loses its milliseconds before the comparison.
        const from = Math.floor(ours.startedAt / 1000) * 1000;
        const to = (ours.endedAt ?? ours.startedAt + REVOKE_LIMIT_MS) + ECHO_AFTER_MS;
        if (notice.eventMs >= from && notice.eventMs <= to) return undefined;
      }
    }
    return identity.userId;
  }

  /** Resolves when every withdrawal and provider call started so far has ended (tests, shutdown). */
  async idle(): Promise<void> {
    while (this.jobs.size > 0) await Promise.all([...this.jobs]);
  }

  /** Test seam: a step was reached. */
  reached(step: WithdrawalStep): boolean {
    return this.reachedSteps.has(step);
  }

  /**
   * At the start, before the scheduler and the first login: withdrawals that were written (step 2) go on from step 3
   * (design.md §7.1). Provider calls are left to the timer.
   */
  async resume(): Promise<void> {
    const rows = (await this.options.store.run((tx) => tx.withdrawals())).filter((row) => row.userId && row.stage === "erase");
    // All of them are locked first, then they run side by side: the slowest one bounds the start (review N-1).
    for (const row of rows) this.options.state.closing.add(row.userId!);
    await Promise.all(rows.map((row) => this.finishOnce(row.id, row.userId!, row.subjectKey)));
  }

  /** Timers of the retries and the hourly sweep; tick() and sweepUnconsented() once now. */
  start(): void {
    if (this.timers.length > 0) return;
    const tick = setInterval(() => void this.tick().catch(() => undefined), TICK_MS);
    const sweep = setInterval(() => void this.sweepUnconsented().catch(() => undefined), SWEEP_MS);
    for (const timer of [tick, sweep]) timer.unref();
    this.timers = [tick, sweep];
    void this.tick().catch(() => undefined);
    void this.sweepUnconsented().catch(() => undefined);
  }

  stop(): void {
    for (const timer of this.timers) clearInterval(timer);
    this.timers = [];
  }

  /** Retries and expiries; one at a time. */
  tick(): Promise<void> {
    this.ticking ??= this.tickOnce().finally(() => (this.ticking = undefined));
    return this.ticking;
  }

  // @MX:NOTE: [AUTO] Measured on identities.last_login_at, and only accounts without any consent row: one that agreed to an
  // earlier version keeps its records and is asked again (AC-004 f). The consent is checked again in the transaction.
  // @MX:SPEC: SPEC-AUTH-001 REQ-004
  /** Accounts that never agreed, 24 hours after their last login; no token hash is kept, nobody holds their records. */
  async sweepUnconsented(): Promise<void> {
    const { store, state, clock } = this.options;
    const ids = await store.run((tx) => tx.unconsentedBefore(clock() - UNCONSENTED_MS));
    for (const userId of ids) {
      if (state.closing.has(userId)) continue;
      state.closing.add(userId);
      const begun = await store.run((tx) => this.begin(tx, userId, { keepTokens: false, onlyUnconsented: true })).catch(() => undefined);
      if (!begun) {
        state.closing.delete(userId);
        continue;
      }
      this.options.logger.info({}, "An account without consent was removed after 24 hours");
      // design.md §9.2: the app goes back to the login screen without the withdrawal message (review N-5).
      this.started(begun, "session_revoked");
    }
  }

  // ── steps ────────────────────────────────────────────────────────────────

  /**
   * Step 2 in the caller's transaction. Undefined when the user is withdrawing already, or has agreed meanwhile.
   * `notice`: the provider whose notice started it; that provider cut the link already and keeps no value here
   * (REQ-018 0.2.2, design.md §7.2, AC-018 k).
   */
  private begin(
    tx: AccountTx,
    userId: string,
    { keepTokens, onlyUnconsented = false, notice }: { keepTokens: boolean; onlyUnconsented?: boolean; notice?: NoticeProvider },
  ): Begun | undefined {
    if (tx.withdrawalOfUser(userId)) return undefined;
    const identity = tx.identityOf(userId);
    if (!identity) throw new Error("A withdrawing user has no account");
    if (onlyUnconsented && tx.hasAnyConsent(userId)) return undefined;
    const { clock, providerTokenKey, revokers } = this.options;
    const now = clock();
    const id = randomUUID();
    if (keepTokens) tx.addWithdrawnTokens(tx.refreshHashesOf(userId), now + WITHDRAWN_TOKENS_MS);
    const sessionIds = tx.sessionIdsOf(userId);
    tx.revokeSessionsOf(userId, now);
    let revokeSub: string | null = null;
    let revokeToken: string | null = null;
    let manualRevoke = false;
    const told = identity.provider === notice;
    if (identity.provider === "kakao" && revokers.kakao && !told) revokeSub = identity.subject;
    if (identity.provider === "apple" && !told) {
      // plan §F.3: no value, or one that does not open (AUTH_SECRET changed), is no token.
      const token = identity.providerToken ? unseal(providerTokenKey, identity.providerToken, providerTokenContext("apple", identity.subject)) : undefined;
      if (token && revokers.apple) revokeToken = seal(providerTokenKey, token, withdrawalContext(id));
      else manualRevoke = true;
    }
    tx.addWithdrawal({
      id,
      userId,
      provider: identity.provider,
      subjectKey: subjectKeyOf(this.options.subjectKey, identity.provider, identity.subject),
      stage: "erase",
      revokeSub,
      revokeToken,
      startedAt: now,
      tries: 0,
      nextTryAt: null,
      calls: [],
    });
    return { id, userId, sessionIds, manualRevoke };
  }

  /** After step 2 is written: every login's live connections close, and steps 3 to 6 run. */
  private started(begun: Begun, reason: "account_withdrawn" | "session_revoked" = "account_withdrawn"): void {
    for (const sessionId of begun.sessionIds) this.options.streams.endSession(sessionId, reason);
    void this.track(
      this.options.store.run((tx) => tx.withdrawal(begun.id)).then((row) => (row ? this.finishOnce(row.id, begun.userId, row.subjectKey) : undefined)),
    );
  }

  /** Runs `job` unless the same withdrawal runs already; tracked for idle(). */
  private once(id: string, job: () => Promise<void>): Promise<void> {
    if (this.running.has(id)) return Promise.resolve();
    this.running.add(id);
    return this.track(job().finally(() => this.running.delete(id)));
  }

  private finishOnce(id: string, userId: string, subjectKey: string): Promise<void> {
    return this.once(id, () => this.finish(id, userId, subjectKey));
  }

  private track(job: Promise<void>): Promise<void> {
    const tracked: Promise<void> = job
      .catch((error: unknown) => this.options.logger.error({ err: (error as Error).name }, "A withdrawal step failed; it goes on at the next start"))
      .finally(() => this.jobs.delete(tracked));
    this.jobs.add(tracked);
    return tracked;
  }

  private async step(step: WithdrawalStep): Promise<void> {
    this.reachedSteps.add(step);
    await this.hooks.beforeStep?.(step);
  }

  // @MX:WARN: [AUTO] The user leaves closing only once the row has left stage erase: a step that fails before that
  // (a full disk, a failed stop) keeps the login at 409 until the tick runs this again (review S-1).
  // @MX:REASON: Letting the person in while their rows are still there would hand them the records being erased.
  private async finish(id: string, userId: string, subjectKey: string): Promise<void> {
    const { store, state } = this.options;
    let rewritten: boolean;
    try {
      rewritten = await this.erase(id, userId, subjectKey);
    } finally {
      const row = await store.run((tx) => tx.withdrawal(id)).catch(() => "unknown" as const);
      if (row !== "unknown" && row?.stage !== "erase") state.closing.delete(userId);
    }
    if (!rewritten) return; // tick() rewrites, then tells the provider
    await store.run((tx) => tx.updateWithdrawal(id, { stage: "notify" }));
    await this.step(6);
    // Inside this run, so a tick that reads the row as notify meanwhile leaves it alone (review N-3).
    await this.notify(id);
  }

  /** Steps 3 to 5 of one withdrawal; true when the file was rewritten. */
  private async erase(id: string, userId: string, subjectKey: string): Promise<boolean> {
    const { work, eraser, store, clock, settleMs = SETTLE_MS } = this.options;
    await this.step(3);
    const failed = await work.stop(userId);
    if (failed.length > 0) {
      const until = clock() + CALL_RETRY_MS;
      await store.run((tx) => tx.updateWithdrawal(id, { calls: failed.map((callId): RetryCall => ({ id: callId, until })) }));
    }

    await this.step(4);
    let timer: NodeJS.Timeout | undefined;
    await Promise.race([work.settle(userId), new Promise<void>((resolve) => (timer = setTimeout(resolve, settleMs)))]);
    clearTimeout(timer);

    await this.step(5);
    const erased = eraser.erase(userId, id, subjectKey);
    await work.forget(userId, erased);
    return erased.rewritten;
  }

  // @MX:NOTE: [AUTO] The row is read, the revocation marked (state.revoking) and its value taken in one transaction: a
  // login of the same person queued behind it gets 409 instead of dropping the row while the call goes out (review S-5).
  // @MX:SPEC: SPEC-AUTH-001 REQ-018
  /** Step 6: one try to tell the provider, when it is due. */
  private async notify(id: string): Promise<void> {
    const { store, clock, revokers, state, providerTokenKey } = this.options;
    let marked: string | undefined;
    let plan: NotifyPlan | undefined;
    try {
      plan = await store.run((tx): NotifyPlan | undefined => {
        const row = tx.withdrawal(id);
        if (!row || row.stage !== "notify") return undefined;
        const now = clock();
        if (!row.revokeSub && !row.revokeToken) return { row, then: "settle" };
        if (now - row.startedAt >= REVOKE_FOR_MS) return { row, then: "expire" };
        if (row.nextTryAt !== null && now < row.nextTryAt) return undefined;
        const revoker = row.revokeSub ? revokers.kakao : revokers.apple;
        const value = row.revokeSub ?? unseal(providerTokenKey, row.revokeToken!, withdrawalContext(id));
        if (!revoker || value === undefined) return { row, then: "drop" };
        // design.md §7.2: Apple's notice of our own revocation is told apart by these times.
        if (row.revokeToken) tx.noteRevocation(row.subjectKey, now, null);
        state.revoking.add((marked = row.subjectKey));
        return { row, then: "call", revoker, value, startedAt: now };
      });
    } catch (error) {
      if (marked) state.revoking.delete(marked);
      throw error;
    }
    if (!plan) return;
    const { row } = plan;
    if (plan.then === "settle") return this.settleRow(row);
    if (plan.then === "expire") {
      this.options.logger.warn({ provider: row.provider }, "The provider could not be told of a withdrawal in 7 days; its values are removed");
      return this.dropValues(row);
    }
    let ok = true;
    if (plan.then === "call") {
      try {
        ok = await plan.revoker(plan.value).catch(() => false);
      } finally {
        try {
          if (row.revokeToken) await store.run((tx) => tx.noteRevocation(row.subjectKey, plan.startedAt, clock()));
        } finally {
          state.revoking.delete(row.subjectKey);
        }
      }
    }
    // A new login of the same person may have dropped the row meanwhile (design.md §7.2).
    const current = await store.run((tx) => tx.withdrawal(id));
    if (!current || (!current.revokeSub && !current.revokeToken)) return;
    if (ok) return this.dropValues(current);
    const tries = current.tries + 1;
    const wait = Math.min(MINUTE_MS * 2 ** tries, LONGEST_WAIT_MS);
    this.options.logger.warn({ provider: current.provider, tries }, "The provider could not be told of a withdrawal; it is tried again");
    await store.run((tx) => tx.updateWithdrawal(id, { tries, nextTryAt: clock() + wait }));
  }

  /**
   * The provider values go and the file is rewritten so no copy of them stays; then the row goes too unless call ids
   * wait. A failed rewrite puts the row back at stage rewrite, for the tick to do it again (review N-2).
   */
  private async dropValues(row: WithdrawalRow): Promise<void> {
    const { store, eraser } = this.options;
    await store.run((tx) => tx.updateWithdrawal(row.id, { revokeSub: null, revokeToken: null }));
    if (!eraser.rewrite()) {
      await store.run((tx) => tx.updateWithdrawal(row.id, { stage: "rewrite" }));
      return;
    }
    await this.settleRow({ ...row, revokeSub: null, revokeToken: null });
  }

  private async settleRow(row: WithdrawalRow): Promise<void> {
    if (row.stage === "notify" && !row.revokeSub && !row.revokeToken && row.calls.length === 0) {
      await this.options.store.run((tx) => tx.deleteWithdrawal(row.id));
    }
  }

  private async tickOnce(): Promise<void> {
    const { store, clock, state } = this.options;
    await store.run((tx) => tx.deleteExpiredWithdrawalData(clock()));
    for (const row of await store.run((tx) => tx.withdrawals())) {
      // A withdrawal whose steps 3 to 5 failed (a full disk, a failed stop) runs again; it was never let go (review S-1).
      if (row.stage === "erase") {
        if (row.userId && !this.running.has(row.id)) {
          state.closing.add(row.userId);
          await this.finishOnce(row.id, row.userId, row.subjectKey);
        }
        continue;
      }
      await this.once(row.id, () => this.retry(row));
    }
  }

  /** The tick's part of one row past step 5: hang-ups again, the rewrite, then step 6. */
  private async retry(row: WithdrawalRow): Promise<void> {
    const { store, clock, work, eraser } = this.options;
    if (row.calls.length > 0) {
      const left: RetryCall[] = [];
      for (const call of row.calls) {
        if (call.until <= clock()) continue;
        if (!(await work.hangUpAgain(call.id).catch(() => false))) left.push(call);
      }
      await store.run((tx) => tx.updateWithdrawal(row.id, { calls: left }));
      row.calls = left;
      await this.settleRow(row);
    }
    if (row.stage === "rewrite") {
      if (!eraser.rewrite()) return;
      await store.run((tx) => tx.updateWithdrawal(row.id, { stage: "notify" }));
      row.stage = "notify";
    }
    if (row.stage === "notify") await this.notify(row.id);
  }
}
