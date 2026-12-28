import { dirname, join, resolve } from "node:path";
import { isIP } from "node:net";
import { z } from "zod";
import type { ProviderSettings } from "./auth/identity/providers.js";
import { decodeAuthSecret } from "./auth/secrets.js";
import type { ConsentVersions } from "./auth/accountStore.js";
import { DEFAULT_USER_LIMITS, type UserLimits } from "./domain/userQuota.js";
import { DEFAULT_REASONING_EFFORT, REASONING_EFFORTS } from "./brain/models/reasoning.js";
import { parseRouteValue, resolveRouteSpecs, visionRouteSpecs, withoutGemini } from "./brain/models/routes.js";
import { MODEL_TASKS, type ModelTask, type RouteSpec } from "./brain/models/types.js";

const optional = z
  .string()
  .optional()
  .transform((v) => (v && v.trim() ? v.trim() : undefined));

function isSafeKakaoBaseUrl(value: string): boolean {
  let url: URL;
  try {
    url = new URL(value);
  } catch {
    return false;
  }
  if (url.protocol === "https:") return true;
  return url.protocol === "http:" && (url.hostname === "127.0.0.1" || url.hostname === "localhost");
}

const userLimit = (value: number) => z.coerce.number().int().positive().default(value);

const consentVersion = optional.pipe(z.string().regex(/^[\w.-]{1,40}$/).default("1"));

const EnvSchema = z.object({
  PORT: z.coerce.number().int().positive().default(8787),
  HOST: z.string().default("127.0.0.1"),
  API_TOKEN: optional,
  /** SPEC-AUTH-001 REQ-002: how requests are authenticated: the one API_TOKEN, or a login per user. */
  AUTH_MODE: optional.pipe(z.enum(["static", "accounts"]).default("static")),
  /** SPEC-AUTH-001 plan §A.3, accounts mode only (accountsConfig below checks them). Never logged. */
  AUTH_SECRET: optional,
  ACCESS_TOKEN_TTL_SEC: z.coerce.number().int().min(60).max(86_400).default(1_800),
  REFRESH_IDLE_DAYS: z.coerce.number().int().min(1).max(365).default(90),
  /** Attempts per minute: each of login, challenge and refresh from one address, and refreshes of one login. */
  AUTH_IP_PER_MINUTE: z.coerce.number().int().positive().default(120),
  AUTH_REFRESH_PER_MINUTE: z.coerce.number().int().positive().default(10),
  TRUST_PROXY: optional,
  KAKAO_NATIVE_APP_KEY: optional,
  KAKAO_ADMIN_KEY: optional,
  KAKAO_APP_ID: optional,
  APPLE_TEAM_ID: optional,
  APPLE_KEY_ID: optional,
  APPLE_PRIVATE_KEY: optional,
  APPLE_CLIENT_ID: optional,
  GOOGLE_CLIENT_IDS: optional,
  /** SPEC-AUTH-001 design.md §11: the practice login. */
  FAKE_LOGIN: z
    .enum(["true", "false", ""])
    .default("false")
    .transform((v) => v === "true"),
  /** SPEC-AUTH-001 design.md §8: the practice text-message sender (every code is 000000). Never with real calls. */
  FAKE_SMS: z
    .enum(["true", "false", ""])
    .default("false")
    .transform((v) => v === "true"),
  /** SPEC-AUTH-001 OD-2 (A): the text-message vendor (Solapi). All three or none; never logged. */
  SOLAPI_API_KEY: optional,
  SOLAPI_API_SECRET: optional,
  SMS_FROM_NUMBER: optional,
  NODE_ENV: optional,
  /** Comma-separated origins allowed to call the API from a browser (Flutter web). Mobile apps need none. */
  CORS_ORIGINS: optional,
  DATA_FILE: z.string().default("data/tasks.json"),
  /** SPEC-ROUTINE-001: the routines file; without it, routines.json beside DATA_FILE. */
  ROUTINES_FILE: optional,
  /** SPEC-AGENT-001: the agent runs file; without it, runs.json beside DATA_FILE (evidence in run-evidence/ beside it). */
  RUNS_FILE: optional,
  /**
   * SPEC-AGENT-001 REQ-020: unset stays undefined here; container.ts decides `AGENT_RUNS_ENABLED ?? !realCalls` once the
   * provider is assembled (off on real-call servers, on for simulated ones). An explicit value wins.
   */
  AGENT_RUNS_ENABLED: optional.pipe(z.enum(["true", "false"]).optional()).transform((v) => (v === undefined ? undefined : v === "true")),
  /**
   * SPEC-MEM-001 design.md §3.1 (REQ-019): "off" turns conversation_context and memory off (not announced, the new
   * request fields read as absent); unset or "on" turns them on wherever the AI brain is wired.
   */
  CONTEXT_MEMORY: optional.pipe(z.enum(["on", "off"]).optional()).transform((v) => v ?? "on"),
  /** SPEC-AGENT-001 design.md §3.2: an R2/R3 step confirmation expires (= declined) after this many seconds. */
  AGENT_CONFIRM_TIMEOUT_SEC: z.coerce.number().int().positive().default(600),
  /** SPEC-AGENT-001 design.md §2.8: a run's call task still waiting for approval after this long is canceled. */
  AGENT_CALL_START_TIMEOUT_SEC: z.coerce.number().int().min(60).max(3600).default(600),
  /** SPEC-AGENT-001 REQ-014: a finished run (records and evidence) is deleted this many days after it ended. */
  AGENT_RECORD_DAYS: z.coerce.number().int().min(1).max(365).default(30),
  /** SPEC-AGENT-001 REQ-014: a run waiting on the user this many days is canceled (idle_timeout). */
  AGENT_IDLE_DAYS: z.coerce.number().int().min(1).max(30).default(7),
  /** SPEC-AUTH-001 REQ-013: the database of accounts mode; without it, kolbi.db beside DATA_FILE. Static mode never opens it. */
  DATABASE_FILE: optional,
  /** SPEC-AUTH-001 REQ-004: the terms and privacy notice in force; a new value asks every user to agree again. */
  TERMS_VERSION: consentVersion,
  PRIVACY_VERSION: consentVersion,
  /** SPEC-AUTH-001 REQ-012, design.md §5: what one user may use in accounts mode (owner decision OD-6). */
  USER_CONCURRENT_CALLS: userLimit(DEFAULT_USER_LIMITS.concurrentCalls),
  USER_PENDING_SCHEDULED: userLimit(DEFAULT_USER_LIMITS.pendingScheduled),
  USER_CALLS_PER_DAY: userLimit(DEFAULT_USER_LIMITS.perDay.calls),
  USER_TASK_CREATE_PER_DAY: userLimit(DEFAULT_USER_LIMITS.perDay.task_create),
  USER_RUN_CREATE_PER_DAY: userLimit(DEFAULT_USER_LIMITS.perDay.run_create),
  USER_LOOKUP_PER_DAY: userLimit(DEFAULT_USER_LIMITS.perDay.lookup),
  USER_ATTACHMENT_PER_DAY: userLimit(DEFAULT_USER_LIMITS.perDay.attachment),
  USER_MAIL_READ_PER_DAY: userLimit(DEFAULT_USER_LIMITS.perDay.mail),
  USER_WEB_PER_DAY: userLimit(DEFAULT_USER_LIMITS.perDay.web),
  USER_INTAKE_PER_DAY: userLimit(DEFAULT_USER_LIMITS.perDay.intake),
  USER_PLACE_SEARCH_PER_DAY: userLimit(DEFAULT_USER_LIMITS.perDay.place_search),
  CALL_PROVIDER: z.enum(["auto", "simulated", "kat"]).default("auto"),
  PUBLIC_BASE_URL: optional,
  OPENAI_API_KEY: optional,
  /** gpt-4.1-mini (retires 2027-01-14) and gpt-realtime (2027-01-20) replaced by their listed successors (owner decision 2026-12-05). */
  OPENAI_MODEL: z.string().default("gpt-6-luna"),
  OPENAI_REALTIME_MODEL: z.string().default("gpt-realtime-2.1"),
  /** Reasoning effort for OpenAI reasoning models only (reasoning.ts); empty means the default, anything else must be listed. */
  OPENAI_REASONING_EFFORT: optional.pipe(z.enum(REASONING_EFFORTS).default(DEFAULT_REASONING_EFFORT)),
  OPENAI_REALTIME_VOICE: z.string().default("marin"),
  /** SPEC-SRV-001: optional text-model providers; names only, never logged or sent anywhere but their own API. */
  ANTHROPIC_API_KEY: optional,
  GEMINI_API_KEY: optional,
  /** `provider:model,provider:model` per task; unset means `openai:${OPENAI_MODEL}` (OD-2 (A)). */
  AI_ROUTE_INTAKE: optional,
  AI_ROUTE_PLAN: optional,
  AI_ROUTE_SUMMARIZE: optional,
  AI_ROUTE_ENTITIES: optional,
  AI_ROUTE_RELEVANCE: optional,
  /** SPEC-INTENT-001 REQ-014: the lookup route; unset means openai:gpt-6-luna (OD-6 (A), LOOKUP_DEFAULT_MODEL); gemini steps are dropped (OD-10). */
  AI_ROUTE_LOOKUP: optional,
  /** SPEC-AGENT-001: the run plan and result route (agent-plan / agent-result prompts); unset means openai:${OPENAI_MODEL}. */
  AI_ROUTE_AGENT: optional,
  /** Whole-task budget per task in ms (design.md §1.3 defaults). */
  AI_TIMEOUT_INTAKE_MS: z.coerce.number().int().positive().optional(),
  AI_TIMEOUT_PLAN_MS: z.coerce.number().int().positive().optional(),
  AI_TIMEOUT_SUMMARIZE_MS: z.coerce.number().int().positive().optional(),
  AI_TIMEOUT_ENTITIES_MS: z.coerce.number().int().positive().optional(),
  AI_TIMEOUT_RELEVANCE_MS: z.coerce.number().int().positive().optional(),
  AI_TIMEOUT_LOOKUP_MS: z.coerce.number().int().positive().optional(),
  AI_TIMEOUT_AGENT_MS: z.coerce.number().int().positive().optional(),
  /** SPEC-INTENT-001 REQ-021 (OD-6 (A)): lookups started per Seoul day, server-wide. */
  LOOKUP_DAILY_LIMIT: z.coerce.number().int().positive().default(200),
  /** Practice servers only (plan §D web review): a fixed fake lookup answer without any AI key. */
  LOOKUP_PRACTICE_FAKE: z
    .enum(["true", "false"])
    .default("false")
    .transform((v) => v === "true"),
  /** SPEC-WEB-001 REQ-004 (OD-5 (A)): web work per Seoul day, server-wide (a page fetch 1, a provider search 1). */
  WEB_DAILY_LIMIT: z.coerce.number().int().positive().default(500),
  /** SPEC-WEB-001 REQ-017: practice servers only; practice hosts go to the fake fetcher ahead of the address gate. */
  WEB_FETCH_FAKE: z
    .enum(["true", "false"])
    .default("false")
    .transform((v) => v === "true"),
  /** SPEC-SRV-002 REQ-015: the attachment-read route; unset means openai:${OPENAI_MODEL}; gemini steps are dropped (OD-10). */
  AI_ROUTE_VISION: optional,
  /** SPEC-SRV-002 REQ-014 (OD-9 (A)): attachment reads started per Seoul day, server-wide. */
  ATTACHMENT_DAILY_LIMIT: z.coerce.number().int().positive().default(100),
  /** SPEC-INTG-002 REQ-015: the mail-read route; unset means the vision route's providers and models; gemini dropped. */
  AI_ROUTE_MAIL: optional,
  /** SPEC-INTG-002 REQ-012 (OD-11 (A)): mail reads started per Seoul day, server-wide. */
  MAIL_READ_DAILY_LIMIT: z.coerce.number().int().positive().default(50),
  /** Practice servers only (plan §D web review): a fixed fake attachment reading without any AI key. */
  ATTACHMENT_PRACTICE_FAKE: z
    .enum(["true", "false"])
    .default("false")
    .transform((v) => v === "true"),
  KAT_API_KEY: optional,
  KAT_GROUP_ID: optional,
  KAT_FROM_NUMBER: optional,
  /** From GET /webhook/secret (whsec_…). Used to verify status webhooks and media-stream upgrades. */
  KAT_WEBHOOK_SECRET: optional,
  KAT_API_BASE_URL: z.string().default("https://studio-gateway.zerocall.kr"),
  MAX_CONCURRENT_CALLS: z.coerce.number().int().positive().default(2),
  MAX_CALLS_PER_DAY: z.coerce.number().int().positive().default(30),
  APPROVAL_TIMEOUT_SEC: z.coerce.number().int().positive().default(90),
  MAX_CALL_DURATION_SEC: z.coerce.number().int().positive().default(600),
  SIMULATION_SPEED: z.coerce.number().positive().default(1),
  /** SPEC-SCHED-001 REQ-007: "false" keeps the schedule runner off; schedules are still accepted, canceled and moved. */
  SCHEDULER_ENABLED: z
    .enum(["true", "false"])
    .default("true")
    .transform((v) => v === "true"),
  /** Kakao Local REST API key for place search (SPEC-PLACE-001). Server-side only; never sent to the app or logged. */
  KAKAO_REST_API_KEY: optional,
  /**
   * SPEC-PROMPT-001 REQ-003 (OD-2 (A)): a folder whose <id>.md files replace the bundled prompt files of the same name.
   * Checked like the bundled files at start; a missing folder stops the start. Read once: restart to apply edits.
   */
  PROMPTS_DIR: optional,
  // The Kakao key travels in a header, so only https leaves the machine; plain http is for loopback test servers.
  // The message never repeats the value (sync audit 1 I3).
  KAKAO_LOCAL_BASE_URL: z
    .string()
    .default("https://dapi.kakao.com")
    .refine(isSafeKakaoBaseUrl, { message: "KAKAO_LOCAL_BASE_URL must be an https URL (http only for localhost)" }),
});

type Env = z.infer<typeof EnvSchema>;

/** SPEC-AUTH-001 design.md §3: what the login service needs. */
export interface AccountsConfig {
  secret: Buffer;
  providers: ProviderSettings;
  accessTtlMs: number;
  refreshIdleMs: number;
  attemptsPerIp: number;
  refreshesPerMinute: number;
  trustProxy: string[] | undefined;
  /** Kakao's server-side keys: the unlink at a withdrawal and the account notices (design.md §7.1, §7.2). */
  kakaoServer?: { restApiKey: string; adminKey: string; appId: string };
  /** design.md §8: who sends the phone codes; absent means the server cannot confirm numbers (phoneVerification false). */
  sms?: { fake: true } | { solapi: { apiKey: string; apiSecret: string; from: string } };
}

const listOf = (value: string | undefined): string[] => (value ?? "").split(",").map((item) => item.trim()).filter(Boolean);

function isLoopback(host: string): boolean {
  const name = host.trim().toLowerCase();
  return name === "localhost" || name === "::1" || (isIP(name) === 4 && name.startsWith("127."));
}

/** An address or a network. Never "true" or a number of hops: then any client could name its own address. */
function isProxyAddress(value: string): boolean {
  const [address = "", bits, ...rest] = value.split("/");
  const version = isIP(address);
  if (version === 0 || rest.length > 0) return false;
  return bits === undefined || (/^\d{1,3}$/.test(bits) && Number(bits) >= 1 && Number(bits) <= (version === 4 ? 32 : 128));
}

/** The settings of one provider: all of them, or undefined when none is set. */
function complete<K extends string>(
  env: Partial<Record<K, string | undefined>>,
  names: readonly K[],
  turnedOnBy: readonly K[],
  what = "This login provider",
): Record<K, string> | undefined {
  if (turnedOnBy.every((name) => !env[name])) return undefined;
  const missing = names.filter((name) => !env[name]);
  if (missing.length > 0) throw new Error(`${what} also needs ${missing.join(", ")}`);
  return Object.fromEntries(names.map((name) => [name, env[name]])) as Record<K, string>;
}

// @MX:ANCHOR: [AUTO] Every reason AUTH_MODE=accounts may not start (REQ-002). Messages name settings, never values.
// @MX:REASON: Each check closes a way to run open to everyone: a shared token beside logins, a guessable secret, or the
// practice login on a server with real calls or real users.
// @MX:SPEC: SPEC-AUTH-001 REQ-002
function accountsConfig(env: Env, realCalls: boolean): AccountsConfig | undefined {
  if (env.AUTH_MODE !== "accounts") return undefined;
  if (env.FAKE_LOGIN) {
    if (realCalls || env.NODE_ENV?.toLowerCase() === "production") {
      throw new Error("FAKE_LOGIN is only allowed with simulated calls and outside production");
    }
    // Anyone who reaches the server can log in, so only this machine may reach it.
    if (!isLoopback(env.HOST)) throw new Error("FAKE_LOGIN is only allowed when HOST is a loopback address such as localhost");
    if (env.PUBLIC_BASE_URL) throw new Error("FAKE_LOGIN is not allowed together with PUBLIC_BASE_URL");
  }
  // SPEC-AUTH-001 REQ-002: the fake codes would let anyone confirm any number and so dial for real.
  if (env.FAKE_SMS) {
    if (realCalls) throw new Error("FAKE_SMS is only allowed with simulated calls");
    // PR④ review S1: the same fences as FAKE_LOGIN; a number confirmed with 000000 is nobody's proof.
    if (env.NODE_ENV?.toLowerCase() === "production") throw new Error("FAKE_SMS is only allowed outside production");
    if (!isLoopback(env.HOST)) throw new Error("FAKE_SMS is only allowed when HOST is a loopback address such as localhost");
    if (env.PUBLIC_BASE_URL) throw new Error("FAKE_SMS is not allowed together with PUBLIC_BASE_URL");
  }
  const solapiNames = ["SOLAPI_API_KEY", "SOLAPI_API_SECRET", "SMS_FROM_NUMBER"] as const;
  const solapi = complete(env, solapiNames, solapiNames, "The text-message sender");
  if (env.FAKE_SMS && solapi) throw new Error("FAKE_SMS is not allowed together with SOLAPI_API_KEY");
  // REQ-016: a real call needs a confirmed number, so a real-call server that cannot send codes could never call.
  if (realCalls && !solapi) throw new Error("Real phone calls with user logins need a text-message sender: SOLAPI_API_KEY, SOLAPI_API_SECRET and SMS_FROM_NUMBER");
  if (env.API_TOKEN) throw new Error("API_TOKEN must not be set together with user logins (AUTH_MODE)");
  const secret = env.AUTH_SECRET && decodeAuthSecret(env.AUTH_SECRET);
  if (!secret) throw new Error("AUTH_SECRET must be base64 of at least 32 random bytes");

  const kakao = complete(env, ["KAKAO_NATIVE_APP_KEY", "KAKAO_REST_API_KEY", "KAKAO_ADMIN_KEY", "KAKAO_APP_ID"], ["KAKAO_NATIVE_APP_KEY", "KAKAO_ADMIN_KEY", "KAKAO_APP_ID"]);
  const appleNames = ["APPLE_TEAM_ID", "APPLE_KEY_ID", "APPLE_PRIVATE_KEY", "APPLE_CLIENT_ID"] as const;
  const apple = complete(env, appleNames, appleNames);
  const clientIds = listOf(env.GOOGLE_CLIENT_IDS);
  const providers: ProviderSettings = {
    ...(kakao && { kakao: { nativeAppKey: kakao.KAKAO_NATIVE_APP_KEY } }),
    ...(apple && {
      // A .env file holds the key on one line, with \n for its line breaks.
      apple: { teamId: apple.APPLE_TEAM_ID, keyId: apple.APPLE_KEY_ID, privateKey: apple.APPLE_PRIVATE_KEY.replace(/\\n/g, "\n"), clientId: apple.APPLE_CLIENT_ID },
    }),
    ...(clientIds.length > 0 && { google: { clientIds } }),
  };
  const real = Object.keys(providers).length;
  if (env.FAKE_LOGIN && real > 0) throw new Error("FAKE_LOGIN is not allowed on a server with a real login provider");
  if (!env.FAKE_LOGIN && real === 0) {
    throw new Error("User logins need a provider: KAKAO_NATIVE_APP_KEY, APPLE_CLIENT_ID or GOOGLE_CLIENT_IDS (FAKE_LOGIN on a practice server)");
  }
  const proxies = listOf(env.TRUST_PROXY);
  if (!proxies.every(isProxyAddress)) throw new Error("TRUST_PROXY must list IP addresses or networks");
  return {
    secret,
    providers: env.FAKE_LOGIN ? { fake: true } : providers,
    accessTtlMs: env.ACCESS_TOKEN_TTL_SEC * 1000,
    refreshIdleMs: env.REFRESH_IDLE_DAYS * 24 * 60 * 60 * 1000,
    attemptsPerIp: env.AUTH_IP_PER_MINUTE,
    refreshesPerMinute: env.AUTH_REFRESH_PER_MINUTE,
    trustProxy: proxies.length > 0 ? proxies : undefined,
    ...(env.FAKE_SMS && { sms: { fake: true as const } }),
    ...(solapi && { sms: { solapi: { apiKey: solapi.SOLAPI_API_KEY, apiSecret: solapi.SOLAPI_API_SECRET, from: solapi.SMS_FROM_NUMBER } } }),
    ...(kakao && !env.FAKE_LOGIN && { kakaoServer: { restApiKey: kakao.KAKAO_REST_API_KEY, adminKey: kakao.KAKAO_ADMIN_KEY, appId: kakao.KAKAO_APP_ID } }),
  };
}

export type AppConfig = Env & {
  provider: "simulated" | "kat";
  /** /v1/config `brain`: "openai" means "an AI model interprets requests" (the old value name), whichever provider. */
  llm: "openai" | "heuristic";
  /** Each task's providers in order, without the ones that have no key (SPEC-SRV-001 REQ-001). */
  aiRoutes: Record<ModelTask, RouteSpec[]>;
  /** OD-10 (A): Gemini steps removed from AI_ROUTE_LOOKUP (a count only, for the start warning). */
  lookupGeminiDropped: number;
  /** SPEC-SRV-002 REQ-015: the vision route without the providers that have no key (Gemini dropped, OD-10 (A)). */
  visionRoute: (RouteSpec & { provider: "openai" | "anthropic" })[];
  /** Gemini steps removed from AI_ROUTE_VISION (a count only, for the start warning). */
  visionGeminiDropped: number;
  /** SPEC-INTG-002 REQ-015: the mail-read route (text models) without keyless providers; empty means no mail_read. */
  mailRoute: (RouteSpec & { provider: "openai" | "anthropic" })[];
  /** AI_TIMEOUT_<TASK>_MS values that were set. */
  aiTimeouts: Partial<Record<ModelTask, number>>;
  /** The routines file actually used; computed once here, never again elsewhere (SPEC-ROUTINE-001 design.md D2). */
  routinesFile: string;
  /** SPEC-AGENT-001: the runs file and the evidence folder beside it, computed once here. */
  runsFile: string;
  runEvidenceDir: string;
  /** SPEC-AUTH-001: the accounts database, computed once here. */
  databaseFile: string;
  /** SPEC-AUTH-001: present exactly when AUTH_MODE=accounts. */
  accounts?: AccountsConfig;
  /** SPEC-AUTH-001 REQ-004: TERMS_VERSION and PRIVACY_VERSION together. */
  consentVersions: ConsentVersions;
  /** SPEC-AUTH-001 REQ-012: the USER_* settings together; used in accounts mode only. */
  userLimits: UserLimits;
};

/** Where each mode keeps run evidence; the move command copies from the first to the second (SPEC-AUTH-001 plan §F.3). */
export function evidenceDirs(runsFile: string, databaseFile: string): { static: string; accounts: string } {
  return { static: join(dirname(runsFile), "run-evidence"), accounts: join(dirname(databaseFile), "accounts-run-evidence") };
}

export function loadConfig(env: NodeJS.ProcessEnv = process.env): AppConfig {
  const parsed = EnvSchema.parse(env);
  const katReady = Boolean(
    parsed.KAT_API_KEY &&
      parsed.KAT_GROUP_ID &&
      parsed.KAT_FROM_NUMBER &&
      parsed.KAT_WEBHOOK_SECRET &&
      parsed.PUBLIC_BASE_URL &&
      parsed.OPENAI_API_KEY,
  );

  if (parsed.CALL_PROVIDER === "kat" && !katReady) {
    throw new Error(
      "CALL_PROVIDER=kat requires KAT_API_KEY, KAT_GROUP_ID, KAT_FROM_NUMBER, KAT_WEBHOOK_SECRET, PUBLIC_BASE_URL and OPENAI_API_KEY",
    );
  }

  const provider =
    parsed.CALL_PROVIDER === "simulated" || !katReady ? "simulated" : "kat";

  const accounts = accountsConfig(parsed, provider === "kat");

  // Real calls cost money and reach real people, so the API must never be open. Accounts mode has its own logins
  // and refuses API_TOKEN (SPEC-AUTH-001 plan §A: PR④ keeps this rule for static only).
  if (provider === "kat" && !accounts && !parsed.API_TOKEN) {
    throw new Error("API_TOKEN is required when real phone calls are enabled");
  }

  // SPEC-INTENT-001 plan §D: the fake lookup answer is for practice servers; a real-call server never shows it.
  if (provider === "kat" && parsed.LOOKUP_PRACTICE_FAKE) {
    throw new Error("LOOKUP_PRACTICE_FAKE is only allowed with simulated calls");
  }
  // SPEC-SRV-002 REQ-023: judged on the assembled provider, so CALL_PROVIDER=auto with full KAT settings is refused too.
  if (provider === "kat" && parsed.ATTACHMENT_PRACTICE_FAKE) {
    throw new Error("ATTACHMENT_PRACTICE_FAKE is only allowed with simulated calls");
  }

  // SPEC-WEB-001 REQ-017: practice pages are never offered on a real-call server.
  if (provider === "kat" && parsed.WEB_FETCH_FAKE) {
    throw new Error("WEB_FETCH_FAKE is only allowed with simulated calls");
  }

  // Two stores writing one file (and one .tmp) would lose task history; the message carries no path.
  const routinesFile = parsed.ROUTINES_FILE ?? join(dirname(parsed.DATA_FILE), "routines.json");
  if (resolve(routinesFile) === resolve(parsed.DATA_FILE)) {
    throw new Error("the routines file must differ from DATA_FILE");
  }
  const runsFile = parsed.RUNS_FILE ?? join(dirname(parsed.DATA_FILE), "runs.json");
  if (resolve(runsFile) === resolve(parsed.DATA_FILE) || resolve(runsFile) === resolve(routinesFile)) {
    throw new Error("the runs file must differ from DATA_FILE and the routines file");
  }

  const databaseFile = parsed.DATABASE_FILE ?? join(dirname(parsed.DATA_FILE), "kolbi.db");
  if ([parsed.DATA_FILE, routinesFile, runsFile].some((file) => resolve(file) === resolve(databaseFile))) {
    throw new Error("DATABASE_FILE must differ from DATA_FILE, the routines file and the runs file");
  }

  // A malformed AI_ROUTE_* stops the start; the message names the key, never the value.
  const aiRoutes = resolveRouteSpecs(parsed, parsed.OPENAI_MODEL, {
    openai: parsed.OPENAI_API_KEY,
    anthropic: parsed.ANTHROPIC_API_KEY,
    gemini: parsed.GEMINI_API_KEY,
  });
  const aiTimeouts: Partial<Record<ModelTask, number>> = {};
  for (const task of MODEL_TASKS) {
    const budget = parsed[`AI_TIMEOUT_${task.toUpperCase()}_MS` as `AI_TIMEOUT_${Uppercase<ModelTask>}_MS`];
    if (budget !== undefined) aiTimeouts[task] = budget;
  }

  const vision = visionRouteSpecs(parsed.AI_ROUTE_VISION, parsed.OPENAI_MODEL, {
    openai: parsed.OPENAI_API_KEY,
    anthropic: parsed.ANTHROPIC_API_KEY,
    gemini: parsed.GEMINI_API_KEY,
  });

  // SPEC-INTG-002 run first check 6: AI_ROUTE_MAIL, or the vision route's provider and model as a text model.
  const mailRoute = parsed.AI_ROUTE_MAIL?.trim()
    ? visionRouteSpecs(parsed.AI_ROUTE_MAIL, parsed.OPENAI_MODEL, { openai: parsed.OPENAI_API_KEY, anthropic: parsed.ANTHROPIC_API_KEY, gemini: parsed.GEMINI_API_KEY }, "AI_ROUTE_MAIL").specs
    : vision.specs;

  return {
    ...parsed,
    mailRoute,
    visionRoute: vision.specs,
    visionGeminiDropped: vision.geminiDropped,
    routinesFile,
    runsFile,
    // accounts: beside its database and under another name, because DATABASE_FILE is beside DATA_FILE by default and a
    // run deleted in one mode must not take the other mode's files.
    runEvidenceDir: evidenceDirs(runsFile, databaseFile)[accounts ? "accounts" : "static"],
    databaseFile,
    ...(accounts && { accounts }),
    consentVersions: { termsVersion: parsed.TERMS_VERSION, privacyVersion: parsed.PRIVACY_VERSION },
    userLimits: {
      concurrentCalls: parsed.USER_CONCURRENT_CALLS,
      pendingScheduled: parsed.USER_PENDING_SCHEDULED,
      perDay: {
        calls: parsed.USER_CALLS_PER_DAY,
        task_create: parsed.USER_TASK_CREATE_PER_DAY,
        run_create: parsed.USER_RUN_CREATE_PER_DAY,
        lookup: parsed.USER_LOOKUP_PER_DAY,
        attachment: parsed.USER_ATTACHMENT_PER_DAY,
        mail: parsed.USER_MAIL_READ_PER_DAY,
        web: parsed.USER_WEB_PER_DAY,
        intake: parsed.USER_INTAKE_PER_DAY,
        place_search: parsed.USER_PLACE_SEARCH_PER_DAY,
      },
    },
    provider,
    llm: aiRoutes.intake.length > 0 ? "openai" : "heuristic",
    aiRoutes,
    aiTimeouts,
    lookupGeminiDropped: parsed.AI_ROUTE_LOOKUP ? withoutGemini(parseRouteValue("AI_ROUTE_LOOKUP", parsed.AI_ROUTE_LOOKUP)).dropped : 0,
  };
}
