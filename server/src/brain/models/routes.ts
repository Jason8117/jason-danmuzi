import { AnthropicTextModel } from "./anthropicText.js";
import { GeminiTextModel } from "./geminiText.js";
import { OpenAiTextModel } from "./openaiText.js";
import { MODEL_TASKS, PROVIDER_NAMES, type ModelTask, type ProviderName, type RouteSpec, type TaskRoute, type TextModel } from "./types.js";

/** design.md §1.3: per-attempt limits, the whole-task budget, and the single-provider limit (the old behaviour). */
export const TASK_TIMEOUTS: Record<ModelTask, { first: number; next: number; budget: number; single: number }> = {
  intake: { first: 9_000, next: 5_000, budget: 15_000, single: 15_000 },
  plan: { first: 20_000, next: 20_000, budget: 30_000, single: 30_000 },
  summarize: { first: 25_000, next: 20_000, budget: 45_000, single: 30_000 },
  entities: { first: 10_000, next: 5_000, budget: 15_000, single: 15_000 },
  relevance: { first: 2_500, next: 500, budget: 3_000, single: 3_000 },
};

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
    const specs = raw ? parseRouteValue(key, raw) : [{ provider: "openai" as const, model: defaultModel }];
    routes[task] = specs.filter((spec) => Boolean(keys[spec.provider]));
  }
  return routes;
}

export function createTextModel(spec: RouteSpec, keys: ProviderKeys): TextModel {
  const key = keys[spec.provider]!;
  switch (spec.provider) {
    case "openai":
      return new OpenAiTextModel(key, spec.model);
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
): Record<ModelTask, TaskRoute> {
  const routes = {} as Record<ModelTask, TaskRoute>;
  for (const task of MODEL_TASKS) {
    routes[task] = taskRoute(
      task,
      specs[task].map((spec) => createTextModel(spec, keys)),
      budgets[task],
    );
  }
  return routes;
}
