import type { AccountsAuth } from "./accountsAuth.js";
import { AiBrain } from "./brain/aiBrain.js";
import { HeuristicBrain } from "./brain/heuristicBrain.js";
import { loadPromptSet, type PromptSet } from "./brain/promptFiles.js";
import { ModelRouter } from "./brain/models/router.js";
import { buildRoutes, createTextModel } from "./brain/models/routes.js";
import { createSearchModel } from "./brain/models/search.js";
import { MODEL_TASKS } from "./brain/models/types.js";
import type { CallBrain } from "./brain/types.js";
import type { AppConfig } from "./config.js";
import type { PlaceJudgeInput, PlaceRelevance } from "./domain/types.js";
import type { DailyUserQuota } from "./domain/userQuota.js";
import { EventBus } from "./events/eventBus.js";
import type { AppDeps } from "./http/app.js";
import type { Logger } from "./logger.js";
import { KakaoLocalPlaceSearch } from "./places/kakaoLocalPlaceSearch.js";
import { createPlaceSearch, type PlaceSearch } from "./places/placeSearch.js";
import { SimulatedPlaceSearch } from "./places/simulatedPlaceSearch.js";
import { KatCallProvider } from "./providers/kat/katProvider.js";
import { SimulatedCallProvider } from "./providers/simulatedProvider.js";
import type { CallProvider, ProviderRoutes } from "./providers/types.js";
import { InMemoryRoutineStore, type RoutineStore } from "./routines/routineStore.js";
import { RoutineService } from "./routines/routineService.js";
import { CallService } from "./services/callService.js";
import { LOOKUP_MAX_BUDGET_MS, LookupService, type LookupStep } from "./brain/models/lookupService.js";
import { practiceLookupSteps } from "./services/practiceLookup.js";
import { practiceVisionModels } from "./services/practiceVision.js";
import { createVisionModel } from "./brain/models/vision.js";
import { VisionService } from "./brain/models/visionService.js";
import { MailReadService } from "./brain/models/mailReadService.js";
import type { TaskStore } from "./store/taskStore.js";
import { createWithdrawals, type WithdrawalStorage } from "./withdrawalWiring.js";
import type { WithdrawalService } from "./auth/withdrawal.js";
import { existsSync } from "node:fs";
import { PRACTICE_ALLOWLIST, SERVER_ALLOWLIST } from "./agent/allowlist.js";
import { EvidenceStore, PLACEHOLDER_PNG } from "./agent/evidenceStore.js";
import { ModelRunPlanner } from "./agent/modelPlanner.js";
import type { RunPlanner } from "./agent/planner.js";
import { InMemoryRunStore, type RunStore } from "./agent/runStore.js";
import { RunService } from "./agent/runService.js";
import { WebReadTool } from "./agent/tools/webReadTool.js";
import { WebSearchTool } from "./agent/tools/webSearchTool.js";
import { FakeFetcher } from "./agent/web/fakeFetcher.js";
import { HttpsPageFetcher } from "./agent/web/fetcher.js";
import { DailyCounter, WebGate } from "./agent/web/hostGate.js";
import { PracticeRoute } from "./agent/web/practiceRoute.js";
import { PracticeWebSearch } from "./agent/web/practiceSearch.js";
import { callStarterFor } from "./services/runCallStarter.js";
import { bridgeRunEvents } from "./services/runEvents.js";

export interface Container {
  calls: CallService;
  bus: EventBus;
  /** Routes the active provider declares (none for the simulated provider). */
  providerRoutes?: ProviderRoutes;
  /** True when the active provider dials real phones. */
  realCalls: boolean;
  /** Place search, or undefined when it is switched off (real calls without a Kakao key, OD-2). */
  places?: PlaceSearch;
  /** Reminder routines (SPEC-ROUTINE-001). */
  routines: RoutineService;
  /** The intake route as `provider:model` names, in order; empty when no provider has a key (SPEC-SRV-001 REQ-003). */
  intakeRoute: string[];
  /** Every task's route, for the start log (names only). */
  aiRoutes: Record<string, string[]>;
  /** SPEC-SRV-001 REQ-013: wired only when a relevance route exists. */
  placeJudge?: (input: PlaceJudgeInput) => Promise<PlaceRelevance>;
  /** SPEC-SRV-001 REQ-019: true when an entities route exists. */
  entitiesEnabled: boolean;
  /** SPEC-INTENT-001 REQ-014, REQ-023: wired only when a lookup route (or the practice fake) exists. */
  lookup?: LookupService;
  /** SPEC-SRV-002 REQ-015, REQ-023: wired only when a vision route (or the practice fake) exists. */
  vision?: VisionService;
  /** SPEC-INTG-002 REQ-015: wired only when a mail route (AI_ROUTE_MAIL or the vision route) has a key. */
  mailReader?: MailReadService;
  /** SPEC-PROMPT-001: the prompt set every brain and service was built with. */
  prompts: PromptSet;
  /** SPEC-MEM-001 design.md §3.1: the AI brain has an intake route and CONTEXT_MEMORY is not "off". */
  contextMemoryEnabled: boolean;
  /** SPEC-AGENT-001 REQ-020: `AGENT_RUNS_ENABLED ?? !realCalls`. */
  agentRunsEnabled: boolean;
  /** SPEC-AGENT-001: wired only when agent runs are on; absent means no /v1/runs routes (404) and no "agent_runs". */
  runs?: RunService;
  /** SPEC-AUTH-001 REQ-012: the users' limits, for buildApp; absent in static mode. */
  quota?: DailyUserQuota;
  /** SPEC-AUTH-001 REQ-002: the login service, for buildApp; absent in static mode. */
  auth?: AccountsAuth;
  /** SPEC-AUTH-001 REQ-017: wired when the accounts storage and the login service are both given. */
  withdrawals?: WithdrawalService;
}

/** Test seams for the agent run wiring; index.ts passes the JSON file store. */
export interface AgentWiring {
  runStore?: RunStore;
  /** Replaces the model planner (tests). Without it the model planner is used when an agent route exists. */
  planner?: RunPlanner;
}

/** SPEC-AUTH-001 plan §F.2: given in accounts mode only (the open AccountsStorage fits). */
export interface AccountsWiring {
  /** One object for CallService, RunService, both web tools and buildApp. Absent: server-wide limits only, as before. */
  quota?: DailyUserQuota;
  auth?: AccountsAuth;
  /** Runs a withdrawal erased: their evidence files are not written (design.md §7.1). */
  erased?: { hasRun(runId: string): boolean };
  /** With `auth`, a withdrawal service is wired (REQ-017). The open AccountsStorage fits. */
  eraser?: WithdrawalStorage;
}

/** What buildApp needs of the wired server; index.ts and the tests pass the same, so no part can be left out. */
export function appDeps(config: AppConfig, container: Container): AppDeps {
  const { calls, bus, providerRoutes, realCalls, places, routines, intakeRoute, placeJudge, entitiesEnabled, lookup, vision, mailReader, runs, quota, auth, withdrawals, contextMemoryEnabled } = container;
  return {
    config,
    calls,
    bus,
    providerRoutes,
    realCalls,
    places,
    routines,
    intakeRoute,
    placeJudge,
    entitiesEnabled,
    schedulerEnabled: config.SCHEDULER_ENABLED,
    lookup,
    vision,
    mailReader,
    runs,
    quota,
    auth,
    withdrawals,
    contextMemory: contextMemoryEnabled,
  };
}

/**
 * SPEC-AGENT-001 REQ-020: `AGENT_RUNS_ENABLED ?? !realCalls`. `realCalls` is true exactly when the assembled provider
 * is KAT (below), which loadConfig already decided as `config.provider`; index.ts asks this before opening runs.json.
 */
export function agentRunsEnabledFor(config: Pick<AppConfig, "AGENT_RUNS_ENABLED" | "provider">): boolean {
  return config.AGENT_RUNS_ENABLED ?? config.provider !== "kat";
}

/** Wires concrete implementations from configuration. The only place that knows which ones exist. */
/** `routineStore` is optional so three-argument callers keep working; only index.ts passes the JSON file store. */
export function createContainer(
  config: AppConfig,
  store: TaskStore,
  log: Logger,
  routineStore: RoutineStore = new InMemoryRoutineStore(),
  prompts: PromptSet = loadPromptSet({ overrideDir: config.PROMPTS_DIR }),
  agent: AgentWiring = {},
  { quota, auth, erased, eraser }: AccountsWiring = {},
): Container {
  const bus = new EventBus();

  // SPEC-SRV-001 REQ-001: one model layer for every text task; the rules brain only when no task has a provider.
  const router = new ModelRouter(
    buildRoutes(
      config.aiRoutes,
      { openai: config.OPENAI_API_KEY, anthropic: config.ANTHROPIC_API_KEY, gemini: config.GEMINI_API_KEY },
      config.aiTimeouts,
      config.OPENAI_REASONING_EFFORT,
    ),
    log,
  );
  const ai = MODEL_TASKS.some((task) => router.has(task)) ? new AiBrain(router, log, { prompts }) : undefined;
  const brain: CallBrain = ai ?? new HeuristicBrain(prompts);
  const aiRoutes = Object.fromEntries(MODEL_TASKS.map((task) => [task, router.describe(task)]));

  let provider: CallProvider;
  let realCalls: boolean;
  if (config.provider === "kat") {
    provider = new KatCallProvider(
      {
        apiKey: config.KAT_API_KEY!,
        groupId: config.KAT_GROUP_ID!,
        fromNumber: config.KAT_FROM_NUMBER!,
        webhookSecret: config.KAT_WEBHOOK_SECRET!,
        publicBaseUrl: config.PUBLIC_BASE_URL!,
        apiBaseUrl: config.KAT_API_BASE_URL,
        maxCallDurationSec: config.MAX_CALL_DURATION_SEC,
        realtime: {
          apiKey: config.OPENAI_API_KEY!,
          model: config.OPENAI_REALTIME_MODEL,
          voice: config.OPENAI_REALTIME_VOICE,
        },
      },
      log,
    );
    realCalls = true;
  } else {
    provider = new SimulatedCallProvider(config.SIMULATION_SPEED);
    realCalls = false;
  }

  const calls = new CallService(store, bus, brain, provider, {
    maxConcurrentCalls: config.MAX_CONCURRENT_CALLS,
    maxCallsPerDay: config.MAX_CALLS_PER_DAY,
    approvalTimeoutMs: config.APPROVAL_TIMEOUT_SEC * 1000,
    maxCallDurationMs: config.MAX_CALL_DURATION_SEC * 1000,
    prompts,
    quota,
    // design.md §7.1 step 1: no new call for a user being withdrawn.
    ...(auth && { closing: auth.state.closing }),
    // SPEC-AUTH-001 REQ-016: calls count on the confirmed number too; a real-call server needs one before it dials.
    ...(auth?.phoneGate && { phones: auth.phoneGate }),
    ...(auth && { requirePhone: realCalls }),
  });

  // Judged on the assembled provider, not CALL_PROVIDER: "auto" without full KAT settings is simulated.
  // A real-call server without a key gets no place search, so practice numbers are never dialed for real.
  let places: PlaceSearch | undefined;
  if (config.KAKAO_REST_API_KEY) {
    places = createPlaceSearch(
      new KakaoLocalPlaceSearch({ apiKey: config.KAKAO_REST_API_KEY, baseUrl: config.KAKAO_LOCAL_BASE_URL, logger: log }),
    );
  } else if (config.provider === "simulated") {
    places = createPlaceSearch(new SimulatedPlaceSearch());
  }

  const routines = new RoutineService(routineStore, bus);

  // SPEC-INTENT-001: one search model + one organize model per lookup route item (OD-10 (A): no Gemini).
  if (config.lookupGeminiDropped > 0) {
    log.warn({ op: "lookup", dropped: config.lookupGeminiDropped }, "AI_ROUTE_LOOKUP: gemini steps have no search model and were dropped");
  }
  const keys = { openai: config.OPENAI_API_KEY, anthropic: config.ANTHROPIC_API_KEY, gemini: config.GEMINI_API_KEY };
  const lookupSteps: LookupStep[] = config.LOOKUP_PRACTICE_FAKE
    ? practiceLookupSteps()
    : config.aiRoutes.lookup.flatMap((spec) =>
        spec.provider === "gemini"
          ? []
          : [
              {
                search: createSearchModel(spec.provider, keys[spec.provider]!, spec.model, config.OPENAI_REASONING_EFFORT),
                organize: createTextModel(spec, keys, config.OPENAI_REASONING_EFFORT),
              },
            ],
      );
  // Sync audit 1 S3: AI_TIMEOUT_LOOKUP_MS sets the lookup budget, capped at 40 s so the app's 50 s wait (budget + 10 s)
  // always outlasts it.
  const lookup =
    lookupSteps.length > 0
      ? new LookupService(lookupSteps, {
          dailyLimit: config.LOOKUP_DAILY_LIMIT,
          log,
          budgetMs: Math.min(config.aiTimeouts.lookup ?? LOOKUP_MAX_BUDGET_MS, LOOKUP_MAX_BUDGET_MS),
          prompts,
        })
      : undefined;

  // SPEC-SRV-002 REQ-015 (OD-10 (A)): OpenAI and Anthropic vision models; Gemini steps were dropped by config.
  if (config.visionGeminiDropped > 0) {
    log.warn({ op: "vision", dropped: config.visionGeminiDropped }, "AI_ROUTE_VISION: gemini steps have no vision model and were dropped");
  }
  const visionModels = config.ATTACHMENT_PRACTICE_FAKE
    ? practiceVisionModels()
    : config.visionRoute.map((spec) => createVisionModel(spec.provider, keys[spec.provider]!, spec.model, config.OPENAI_REASONING_EFFORT));
  const vision =
    visionModels.length > 0 ? new VisionService(visionModels, { dailyLimit: config.ATTACHMENT_DAILY_LIMIT, log, prompts }) : undefined;
  // SPEC-INTG-002 REQ-015 (run first check 6): text models over AI_ROUTE_MAIL, or the vision route's providers.
  const mailModels = config.mailRoute.map((spec) => createTextModel(spec, keys, config.OPENAI_REASONING_EFFORT));
  const mailReader =
    mailModels.length > 0 ? new MailReadService(mailModels, { dailyLimit: config.MAIL_READ_DAILY_LIMIT, log, prompts }) : undefined;

  // SPEC-AGENT-001 REQ-020: decided on the assembled provider, like places above; an explicit setting wins.
  const agentRunsEnabled = config.AGENT_RUNS_ENABLED ?? !realCalls;
  if (agentRunsEnabled !== agentRunsEnabledFor(config)) throw new Error("agent runs: provider and realCalls disagree");
  let runs: RunService | undefined;
  if (agentRunsEnabled) {
    if (config.AGENT_RUNS_ENABLED === true && realCalls) {
      // Audit 3 M-7: setting values only; a real-call server plans phone.call only (the registry's real adapter).
      log.warn({ AGENT_RUNS_ENABLED: true, provider: config.provider }, "Agent runs are on with real phone calls");
    }
    // Fake tools leave this file as evidence; it is read from server/src like the bundled prompts (../../prompts).
    if (!existsSync(PLACEHOLDER_PNG)) {
      throw new Error("Agent runs need src/agent/fixtures/placeholder.png next to the server build (or AGENT_RUNS_ENABLED=false)");
    }
    // SPEC-WEB-001 REQ-017, design.md §3.0/§7: the real web tools share one daily count. The HTTPS fetcher gets no test
    // seam here (AC-022e); practice hosts reach the fake fetcher only with WEB_FETCH_FAKE (refused with KAT by config).
    const webCounter = new DailyCounter(config.WEB_DAILY_LIMIT, Date.now, quota?.usage);
    const webTools = {
      "web.read": new WebReadTool({
        reader: new WebGate({ fetcher: new HttpsPageFetcher(), counter: webCounter }),
        ...(config.WEB_FETCH_FAKE && { practice: new PracticeRoute(new FakeFetcher()) }),
        log,
        quota,
      }),
      // Screen check 1 (finding 4): a practice server searches the practice pages, so its results can be read on.
      "web.search": new WebSearchTool({
        models: config.LOOKUP_PRACTICE_FAKE ? [new PracticeWebSearch()] : lookupSteps.map((step) => step.search),
        counter: webCounter,
        practice: config.WEB_FETCH_FAKE,
        log,
        quota,
      }),
    };
    runs = new RunService({
      store: agent.runStore ?? new InMemoryRunStore(),
      evidence: new EvidenceStore(config.runEvidenceDir, erased ? { erased } : {}),
      // REQ-003: no rule planner; without an agent route every run ends failed(ai_unavailable).
      planner: agent.planner ?? (router.has("agent") ? new ModelRunPlanner(router, { prompts }) : undefined),
      calls: callStarterFor(calls, bus),
      places,
      realCalls,
      // REQ-011 (OD-6): checked by assertAllowlist in the constructor, so a bad list stops the start here.
      allowlist: realCalls ? SERVER_ALLOWLIST : PRACTICE_ALLOWLIST,
      confirmTimeoutMs: config.AGENT_CONFIRM_TIMEOUT_SEC * 1000,
      callStartTimeoutMs: config.AGENT_CALL_START_TIMEOUT_SEC * 1000,
      recordDays: config.AGENT_RECORD_DAYS,
      idleDays: config.AGENT_IDLE_DAYS,
      tools: webTools,
      practiceWeb: config.WEB_FETCH_FAKE,
      logger: log,
      quota,
      ...(auth && { closing: auth.state.closing }),
    });
    // design.md §7: setting values only.
    log.info({ realTools: runs.realTools(), webFetch: config.WEB_FETCH_FAKE ? "fake" : "real" }, "Agent run tools");
    bridgeRunEvents(runs, bus);
    // REQ-014: hourly retention and idle sweep (unref'd timer).
    runs.start();
  }

  const withdrawals = auth && eraser ? createWithdrawals(config, eraser, auth, { calls, runs, routines, provider }, { logger: log }) : undefined;

  return {
    calls,
    bus,
    providerRoutes: provider.routes?.(),
    realCalls,
    places,
    routines,
    intakeRoute: router.describe("intake"),
    aiRoutes,
    ...(ai && router.has("relevance") && { placeJudge: (input: PlaceJudgeInput) => ai.judgePlace(input) }),
    entitiesEnabled: router.has("entities"),
    ...(lookup && { lookup }),
    ...(vision && { vision }),
    ...(mailReader && { mailReader }),
    prompts,
    contextMemoryEnabled: ai !== undefined && router.has("intake") && config.CONTEXT_MEMORY !== "off",
    agentRunsEnabled,
    ...(runs && { runs }),
    ...(quota && { quota }),
    ...(auth && { auth }),
    ...(withdrawals && { withdrawals }),
  };
}
