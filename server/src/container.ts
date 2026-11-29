import { HeuristicBrain } from "./brain/heuristicBrain.js";
import { OpenAiBrain } from "./brain/openaiBrain.js";
import type { CallBrain } from "./brain/types.js";
import type { AppConfig } from "./config.js";
import { EventBus } from "./events/eventBus.js";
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
import type { TaskStore } from "./store/taskStore.js";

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
}

/** Wires concrete implementations from configuration. The only place that knows which ones exist. */
/** `routineStore` is optional so three-argument callers keep working; only index.ts passes the JSON file store. */
export function createContainer(
  config: AppConfig,
  store: TaskStore,
  log: Logger,
  routineStore: RoutineStore = new InMemoryRoutineStore(),
): Container {
  const bus = new EventBus();

  const brain: CallBrain =
    config.llm === "openai" && config.OPENAI_API_KEY
      ? new OpenAiBrain(config.OPENAI_API_KEY, config.OPENAI_MODEL, log)
      : new HeuristicBrain();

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

  return { calls, bus, providerRoutes: provider.routes?.(), realCalls, places, routines };
}
