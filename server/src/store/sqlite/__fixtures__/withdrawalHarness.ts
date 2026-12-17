import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { createAccountsAuth } from "../../../accountsAuth.js";
import { PRACTICE_ALLOWLIST } from "../../../agent/allowlist.js";
import { EvidenceStore } from "../../../agent/evidenceStore.js";
import { FakePlanner, quietLog, type RecordingTool } from "../../../agent/__fixtures__/harness.js";
import { RunService } from "../../../agent/runService.js";
import type { CallBrain } from "../../../brain/types.js";
import { loadConfig } from "../../../config.js";
import type { CallTaskInput } from "../../../domain/types.js";
import { EventBus, type ServerEvent } from "../../../events/eventBus.js";
import type { CallProvider, CallSession, HangupOutcome } from "../../../providers/types.js";
import { RoutineService } from "../../../routines/routineService.js";
import { CallService } from "../../../services/callService.js";
import { createWithdrawals, type WithdrawalHooks } from "../../../withdrawalWiring.js";
import { openAccountsStorage } from "../storage.js";
import { type Clock, idToken, pretendFetch, SETTINGS, type TokenOptions } from "./accountsHarness.js";

// SPEC-AUTH-001 PR②c test kit: an accounts server without HTTP, with a call provider, a summary and run tools that the
// test holds and lets go, so the end of each piece of work can be put before or after a withdrawal.

export const ENV = {
  CALL_PROVIDER: "simulated",
  AUTH_MODE: "accounts",
  AUTH_SECRET: Buffer.alloc(32, 7).toString("base64"),
  KAKAO_NATIVE_APP_KEY: "kakao-native",
  KAKAO_REST_API_KEY: "kakao-rest",
  KAKAO_ADMIN_KEY: "kakao-admin",
  KAKAO_APP_ID: "4321",
  APPLE_TEAM_ID: SETTINGS.apple.teamId,
  APPLE_KEY_ID: SETTINGS.apple.keyId,
  APPLE_PRIVATE_KEY: SETTINGS.apple.privateKey.replace(/\n/g, "\\n"),
  APPLE_CLIENT_ID: SETTINGS.apple.clientId,
  GOOGLE_CLIENT_IDS: "google-server",
};
export const CONSENT = { termsVersion: "1", privacyVersion: "1" };
export const CALL: CallTaskInput = { targetName: "라 파스타", phoneNumber: "010-1234-5678", goal: "영업시간 문의", language: "ko", requesterName: "김민수" };

/** Opened by the test. */
export class Gate {
  open!: () => void;
  readonly promise = new Promise<void>((resolve) => (this.open = resolve));
}

/** Keeps every session; hang-ups succeed unless told otherwise. */
export class HeldProvider implements CallProvider {
  readonly name = "simulated" as const;
  readonly sessions = new Map<string, CallSession>();
  readonly starts: string[] = [];
  readonly hangups: string[] = [];
  readonly terminated: string[] = [];
  failHangup = false;
  failTerminate = false;
  async start(session: CallSession): Promise<void> {
    this.starts.push(session.taskId);
    this.sessions.set(session.taskId, session);
    session.recordProviderCallId(`pc-${session.taskId}`);
  }
  async hangup(taskId: string): Promise<void> {
    this.hangups.push(taskId);
  }
  async tryHangup(taskId: string): Promise<HangupOutcome> {
    this.hangups.push(taskId);
    return this.failHangup ? { ok: false, providerCallId: `pc-${taskId}` } : { ok: true };
  }
  async tryTerminate(providerCallId: string): Promise<boolean> {
    this.terminated.push(providerCallId);
    return !this.failTerminate;
  }
}

export interface Held {
  summary?: Gate;
  entities?: Gate;
  /** Resolves when the held work has started. */
  started: string[];
}

function heldBrain(held: Held): CallBrain {
  return {
    name: "heuristic",
    createPlan: async () => ({ openingLine: "안녕하세요", steps: [], questionsToAsk: [], approvalPoints: [], fallback: "" }),
    summarize: async () => {
      held.started.push("summary");
      // Each gate holds one summary, so a later call is not held by it.
      const gate = held.summary;
      held.summary = undefined;
      await gate?.promise;
      return { result: "success", summary: "요약", keyFacts: [], followUps: [] };
    },
    extractEntities: async (task) => {
      held.started.push("entities");
      const gate = held.entities;
      held.entities = undefined;
      await gate?.promise;
      return new Map(task.transcript.map((entry) => [entry.id, [{ start: 0, end: 1, type: "place" }]])) as never;
    },
  } as CallBrain;
}

export interface ServerOptions {
  env?: Record<string, string>;
  tools?: Record<string, RecordingTool>;
  replies?: unknown[];
  hooks?: WithdrawalHooks;
  settleMs?: number;
  /** Replaces the file rewrite after an erase (a failing disk). */
  rewrite?: () => void;
  /** Another call provider than HeldProvider (KAT with a pretend fetch); the test holds it itself. */
  provider?: CallProvider;
}

export async function openServer(dir: string, clock: Clock, options: ServerOptions = {}) {
  const config = loadConfig({ ...ENV, DATA_FILE: join(dir, "tasks.json"), DATABASE_FILE: join(dir, "kolbi.db"), ...options.env });
  const now = () => new Date(clock.ms);
  const storage = await openAccountsStorage(config, { logger: quietLog, nodeVersion: "24.24.0", clock: now, ...(options.rewrite && { rewrite: options.rewrite }) });
  const { state: net, fetch } = pretendFetch();
  const logs: { data: object; message: string }[] = [];
  const log = (data: object, message: string) => void logs.push({ data, message });
  const logger = { info: log, warn: log, error: log };
  const auth = await createAccountsAuth(config, storage.accounts, { logger, fetch, clock: clock.now });
  const bus = new EventBus();
  const events: ServerEvent[] = [];
  bus.subscribe((event) => void events.push(event));
  const provider = (options.provider ?? new HeldProvider()) as HeldProvider;
  const held: Held = { started: [] };
  const calls = new CallService(storage.tasks, bus, heldBrain(held), provider, {
    maxConcurrentCalls: 5,
    maxCallsPerDay: 50,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger: quietLog,
    clock: now,
    quota: storage.quota,
    closing: auth.state.closing,
  });
  const planner = new FakePlanner(options.replies ?? []);
  const runs = new RunService({
    realCalls: false,
    allowlist: PRACTICE_ALLOWLIST,
    logger: quietLog,
    store: storage.runs,
    evidence: new EvidenceStore(config.runEvidenceDir, { erased: storage.erased, clock: now }),
    planner,
    quota: storage.quota,
    closing: auth.state.closing,
    clock: now,
    ...(options.tools && { tools: options.tools }),
  });
  runs.subscribe((event) => void events.push(event as unknown as ServerEvent));
  const routines = new RoutineService(storage.routines, bus, { now });
  const withdrawals = createWithdrawals(config, storage, auth, { calls, runs, routines, provider }, {
    fetch,
    clock: clock.now,
    logger,
    ...(options.hooks && { hooks: options.hooks }),
    ...(options.settleMs !== undefined && { settleMs: options.settleMs }),
  });

  const login = async ({ previous, code, ...token }: TokenOptions & { previous?: string; code?: string } = {}) => {
    const provider = token.provider ?? "kakao";
    const { challengeId, nonce } = await auth.accounts.challenge(provider);
    return auth.accounts.login({ provider, challengeId, idToken: await idToken(clock, { nonce, ...token }), authorizationCode: code, previousRefreshToken: previous });
  };
  /** A login that agreed to the terms. */
  const enter = async (options: TokenOptions & { code?: string } = {}) => {
    const tokens = await login(options);
    await auth.accounts.consent(tokens.account.id, CONSENT);
    return tokens;
  };
  const { db } = storage;
  const rows = (sql: string, ...values: (string | number)[]) => db.prepare(sql).all(...values);
  const count = (table: string) => Number(db.prepare(`SELECT count(*) AS n FROM ${table}`).get()!.n);
  /** Every table and column, and the database files themselves, where `needle` appears. */
  const findAnywhere = (needle: string): string[] => {
    const found: string[] = [];
    for (const { name } of db.prepare("SELECT name FROM sqlite_master WHERE type = 'table'").all() as { name: string }[]) {
      for (const row of db.prepare(`SELECT * FROM ${name}`).all()) if (JSON.stringify(row).includes(needle)) found.push(name);
    }
    for (const file of readdirSync(dir).filter((name) => name.startsWith("kolbi.db"))) {
      if (readFileSync(join(dir, file)).includes(needle)) found.push(file);
    }
    return found;
  };
  let open = true;
  const close = async () => {
    if (!open) return;
    open = false;
    withdrawals.stop();
    runs.stop();
    await storage.finalFlush();
    storage.close();
  };
  /** Stops as a crash would: nothing more is written. */
  const crash = () => {
    if (!open) return;
    open = false;
    withdrawals.stop();
    runs.stop();
    storage.close();
  };
  return { config, storage, auth, bus, events, provider, held, calls, planner, runs, routines, withdrawals, net, logs, login, enter, db, rows, count, findAnywhere, close, crash };
}

export type Server = Awaited<ReturnType<typeof openServer>>;
