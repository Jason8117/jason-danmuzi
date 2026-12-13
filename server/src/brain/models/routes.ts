import { AnthropicTextModel } from "./anthropicText.js";
import { GeminiTextModel } from "./geminiText.js";
import { OpenAiTextModel } from "./openaiText.js";
import type { ReasoningEffort } from "./reasoning.js";
import { MODEL_TASKS, PROVIDER_NAMES, type ModelTask, type ProviderName, type RouteSpec, type TaskRoute, type TextModel } from "./types.js";

/** design.md §1.3: per-attempt limits, the whole-task budget, and the single-provider limit (the old behaviour). */
export const TASK_TIMEOUTS: Record<ModelTask, { first: number; next: number; budget: number; single: number }> = {
  intake: { first: 9_000, next: 5_000, budget: 15_000, single: 15_000 },
  plan: { first: 20_000, next: 20_000, budget: 30_000, single: 30_000 },
  summarize: { first: 25_000, next: 20_000, budget: 45_000, single: 30_000 },
  entities: { first: 10_000, next: 5_000, budget: 15_000, single: 15_000 },
  relevance: { first: 2_500, next: 500, budget: 3_000, single: 3_000 },
  // SPEC-INTENT-001 design.md §4: LookupService keeps its own 40 s budget; these only shape the unused router route.
  lookup: { first: 25_000, next: 25_000, budget: 40_000, single: 40_000 },
  // SPEC-AGENT-001: a plan or a result of a run (AI_ROUTE_AGENT); the run waits in "planning" meanwhile.
  agent: { first: 25_000, next: 20_000, budget: 45_000, single: 40_000 },
};

/**
 * SPEC-INTENT-001 OD-6 (A): an OpenAI model whose official model page lists Responses `web_search`. gpt-5-nano retires
 * 2026-12-11; its listed replacement gpt-6-luna lists web_search too (SPEC-SRV-002 research R8, owner decision
 * 2026-12-05). AI_ROUTE_LOOKUP replaces it.
 */
export const LOOKUP_DEFAULT_MODEL = "gpt-6-luna";

/** OD-10 (A): Gemini has no search model in this SPEC; such steps are dropped with a start warning. */
export function withoutGemini(specs: RouteSpec[]): { specs: RouteSpec[]; dropped: number } {
  const kept = specs.filter((spec) => spec.provider !== "gemini");
  return { specs: kept, dropped: specs.length - kept.length };
}

const ROUTE_STEP = /^(openai|anthropic|gemini):([A-Za-z0-9._\-/]+)$/;

/** Parses `provider:model,provider:model`. The error names the key only, never the value (config.ts Kakao rule). */
export function parseRouteValue(key: string, value: string): RouteSpec[] {
  const parts = value.split(",").map((part) => part.trim());
  const specs: RouteSpec[] = [];
  for (const part of parts) {
    const match = ROUTE_STEP.exec(part);
    if (!match) {
      throw new Error(`${key} must be a comma-separated list of provider:model with provider one of ${PROVIDER_NAMES.join(", ")}`);
    }
    specs.push({ provider: match[1] as ProviderName, model: match[2]! });
  }
  return specs;
}

export type ProviderKeys = Partial<Record<ProviderName, string | undefined>>;

/** Each task's route: AI_ROUTE_<TASK> or `openai:${defaultModel}`, without the providers that have no key. */
export function resolveRouteSpecs(
  env: Partial<Record<string, unknown>>,
  defaultModel: string,
  keys: ProviderKeys,
): Record<ModelTask, RouteSpec[]> {
  const routes = {} as Record<ModelTask, RouteSpec[]>;
  for (const task of MODEL_TASKS) {
    const key = `AI_ROUTE_${task.toUpperCase()}`;
    const value = env[key];
    const raw = typeof value === "string" ? value.trim() : undefined;
    const fallbackModel = task === "lookup" ? LOOKUP_DEFAULT_MODEL : defaultModel;
    const parsed = raw ? parseRouteValue(key, raw) : [{ provider: "openai" as const, model: fallbackModel }];
    const specs = task === "lookup" ? withoutGemini(parsed).specs : parsed;
    routes[task] = specs.filter((spec) => Boolean(keys[spec.provider]));
  }
  return routes;
}

/** `reasoningEffort` reaches OpenAI steps only (OPENAI_REASONING_EFFORT); reasoning.ts decides whether it is sent. */
export function createTextModel(spec: RouteSpec, keys: ProviderKeys, reasoningEffort?: ReasoningEffort): TextModel {
  const key = keys[spec.provider]!;
  switch (spec.provider) {
    case "openai":
      return new OpenAiTextModel(key, spec.model, reasoningEffort);
    case "anthropic":
      return new AnthropicTextModel(key, spec.model);
    case "gemini":
      return new GeminiTextModel(key, spec.model);
  }
}

/** One task's route from its steps; `budgetMs` overrides the whole-task budget (AI_TIMEOUT_<TASK>_MS). */
export function taskRoute(task: ModelTask, models: TextModel[], budgetMs?: number): TaskRoute {
  const limits = TASK_TIMEOUTS[task];
  if (models.length === 1) {
    const single = budgetMs ?? limits.single;
    return { task, steps: [{ model: models[0]!, attemptTimeoutMs: single }], budgetMs: single };
  }
  const budget = budgetMs ?? limits.budget;
  return {
    task,
    steps: models.map((model, i) => ({ model, attemptTimeoutMs: Math.min(i === 0 ? limits.first : limits.next, budget) })),
    budgetMs: budget,
  };
}

export function buildRoutes(
  specs: Record<ModelTask, RouteSpec[]>,
  keys: ProviderKeys,
  budgets: Partial<Record<ModelTask, number>> = {},
  reasoningEffort?: ReasoningEffort,
): Record<ModelTask, TaskRoute> {
  const routes = {} as Record<ModelTask, TaskRoute>;
  for (const task of MODEL_TASKS) {
    routes[task] = taskRoute(
      task,
      specs[task].map((spec) => createTextModel(spec, keys, reasoningEffort)),
      budgets[task],
    );
  }
  return routes;
}

/**
 * SPEC-SRV-002 REQ-015 (design.md §4.2): AI_ROUTE_VISION, or `openai:${defaultModel}`; Gemini steps dropped (OD-10 (A),
 * research R8 R7-3) and steps without a key left out, like resolveRouteSpecs. Empty means no vision route.
 */
export function visionRouteSpecs(
  raw: string | undefined,
  defaultModel: string,
  keys: ProviderKeys,
  key = "AI_ROUTE_VISION",
): { specs: (RouteSpec & { provider: "openai" | "anthropic" })[]; geminiDropped: number } {
  const value = raw?.trim();
  const parsed = value ? parseRouteValue(key, value) : [{ provider: "openai" as const, model: defaultModel }];
  const { specs, dropped } = withoutGemini(parsed);
  return {
    specs: specs.filter((spec) => Boolean(keys[spec.provider])) as (RouteSpec & { provider: "openai" | "anthropic" })[],
    geminiDropped: dropped,
  };
}
