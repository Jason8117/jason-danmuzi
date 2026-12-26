import { createAccountsAuth, startWarnings } from "./accountsAuth.js";
import { loadConfig } from "./config.js";
import { agentRunsEnabledFor, appDeps, createContainer } from "./container.js";
import { startPromptSet } from "./brain/promptFiles.js";
import { buildApp } from "./http/app.js";
import { logger } from "./logger.js";
import { JsonFileRoutineStore } from "./routines/routineStore.js";
import { ScheduleRunner, schedulerStartInfo } from "./services/scheduler.js";
import { createShutdownHandler } from "./shutdown.js";
import { JsonFileTaskStore } from "./store/taskStore.js";
import { JsonFileRunStore } from "./agent/runStore.js";
import { recoverAfterRestart } from "./startup.js";

const config = loadConfig();
// SPEC-PROMPT-001 REQ-002/003: a bad prompt file (or PROMPTS_DIR) stops the start before anything else opens.
const prompts = startPromptSet({ overrideDir: config.PROMPTS_DIR, log: logger, exit: (code) => process.exit(code) })!;
// SPEC-AUTH-001 design.md §6: accounts mode keeps every record in its database and leaves the JSON files closed; static
// mode never loads SQLite.
const accounts =
  config.AUTH_MODE === "accounts"
    ? await (await import("./store/sqlite/storage.js")).openAccountsStorage(config, { logger })
    : undefined;
const auth = accounts && (await createAccountsAuth(config, accounts.accounts, { logger, phoneStore: { phones: accounts.phones, usage: accounts.usage } }));
const store = accounts?.tasks ?? (await JsonFileTaskStore.open(config.DATA_FILE, { logger }));
// Written through on every change, so shutdown needs no extra flush (SPEC-ROUTINE-001 design.md D2).
const routineStore = accounts?.routines ?? (await JsonFileRoutineStore.open(config.routinesFile, { logger }));
// SPEC-AGENT-001: opened only when agent runs are on (AGENT_RUNS_ENABLED, default !realCalls); the container decides,
// so a real-call server without the setting never opens runs.json.
const runStore = agentRunsEnabledFor(config) ? (accounts?.runs ?? (await JsonFileRunStore.open(config.runsFile, { logger }))) : undefined;
const container = createContainer(config, store, logger, routineStore, prompts, { runStore }, {
  quota: accounts?.quota,
  auth,
  erased: accounts?.erased,
  eraser: accounts,
});
const { calls, places, routines, aiRoutes, lookup, vision, mailReader, agentRunsEnabled, runs, withdrawals } = container;
// Before listen(): hangs up calls a previous process left behind (bounded to 10 s), then marks runs that were
// running as interrupted and cancels the call tasks they made (SPEC-AGENT-001 AC-001c).
await recoverAfterRestart({ calls, runs });
// SPEC-AUTH-001 design.md §7.1: withdrawals written before a stop go on from step 3, before schedules and logins.
await withdrawals?.resume();

const app = await buildApp(appDeps(config, container));

if (config.AUTH_MODE === "static" && !config.API_TOKEN) {
  logger.warn({}, "API_TOKEN is not set: the API is open to anyone who can reach it. Use only on a trusted network.");
}

for (const warning of startWarnings(config)) logger.warn({}, warning);

await app.listen({ port: config.PORT, host: config.HOST });
// SPEC-SCHED-001 REQ-007: after recovery and listen(); SCHEDULER_ENABLED=false leaves schedules in place, unplaced.
const scheduler = new ScheduleRunner(calls, logger);
if (config.SCHEDULER_ENABLED) scheduler.start();
// Retries of provider revocations and hang-ups, and the 24-hour sweep of accounts that never agreed (REQ-004, REQ-017).
withdrawals?.start();
logger.info(
  {
    provider: config.provider,
    // SPEC-AUTH-001: the login providers that are on, by name; static servers log what they always did.
    ...(auth && { loginProviders: auth.accounts.providerNames }),
    // SPEC-AUTH-001 design.md §8: who sends phone codes ("fake" or the vendor), never a key.
    ...(auth && { phoneCodes: config.accounts?.sms ? ("fake" in config.accounts.sms ? "fake" : "solapi") : "off" }),
    brain: config.llm,
    // provider:model per task, never keys (SPEC-SRV-001 REQ-001, plan R3).
    aiRoutes,
    // SPEC-INTENT-001: "off", or the lookup route as provider:model names (["openai:practice-fake"] when
    // LOOKUP_PRACTICE_FAKE serves the fixed fake answer; no OpenAI call is made then).
    lookup: lookup?.describe() ?? "off",
    // SPEC-SRV-002: "off", or the attachment-read route as provider:model names.
    vision: vision?.describe() ?? "off",
    // SPEC-INTG-002: "off", or the mail-read route as provider:model names.
    mailRead: mailReader?.describe() ?? "off",
    port: config.PORT,
    // Which place search is wired, never the key (SPEC-PLACE-001 AC-001).
    placeSearch: places?.source ?? "off",
    // The count only, never titles or urls (SPEC-ROUTINE-001 REQ-008).
    routines: routines.countAll(),
    // SPEC-AGENT-001: on/off and the count only, never requests.
    agentRuns: agentRunsEnabled ? (runs?.countAll() ?? 0) : "off",
    // On/off and the count only, never names or times (SPEC-SCHED-001 REQ-007).
    ...schedulerStartInfo(config.SCHEDULER_ENABLED, calls),
    // Host only — so we can catch stale tunnel URLs without logging secrets.
    publicBaseHost: config.PUBLIC_BASE_URL ? new URL(config.PUBLIC_BASE_URL).host : undefined,
  },
  "CallMate server ready",
);

// Live calls are hung up before app.close(), which also closes the media sockets; total budget 9 s.
const onSignal = createShutdownHandler({
  scheduler: {
    stop: () => {
      scheduler.stop();
      withdrawals?.stop();
    },
  },
  runs,
  calls,
  app,
  store: accounts ?? store,
  logger,
  exit: (code) => process.exit(code),
  dataFile: accounts ? config.databaseFile : config.DATA_FILE,
});
// `on`, not `once`: the second signal must reach the handler so it can exit 1 immediately.
for (const signal of ["SIGINT", "SIGTERM"] as const) {
  process.on(signal, () => onSignal(signal));
}
