/** The text tasks the model layer runs (lookup: the organize step of SPEC-INTENT-001; its search models are built apart; agent: the run plan and result of SPEC-AGENT-001). Each name is also the log `op`, the AI_ROUTE_<TASK> suffix and the eval --task value. */
export const MODEL_TASKS = ["intake", "plan", "summarize", "entities", "relevance", "lookup", "agent"] as const;
export type ModelTask = (typeof MODEL_TASKS)[number];

export const PROVIDER_NAMES = ["openai", "anthropic", "gemini"] as const;
export type ProviderName = (typeof PROVIDER_NAMES)[number];

/** Why a model call failed. Only these categories are logged, never error messages or response text. */
export type FailureReason = "timeout" | "http_status" | "invalid_json" | "schema_mismatch" | "empty_content" | "network";

export type Completion<T> = { ok: true; value: T } | { ok: false; reason: FailureReason; status?: number };

export interface CompletionRequest {
  system: string;
  user: string;
  signal: AbortSignal;
  maxTokens?: number;
  /** Told the provider's total token count when the response reports one (eval --live only; never logged). */
  onUsage?: (tokens: number) => void;
}

export interface TextModel {
  readonly provider: ProviderName;
  readonly model: string;
  /** One JSON object answer. Never throws; never puts request or response text in the result. */
  completeJson(req: CompletionRequest): Promise<Completion<unknown>>;
}

export interface RouteStep {
  model: TextModel;
  attemptTimeoutMs: number;
}

export interface TaskRoute {
  task: ModelTask;
  steps: RouteStep[];
  budgetMs: number;
}

/** `provider:model`, as written in AI_ROUTE_* and reported in /v1/config intakeRoute. */
export interface RouteSpec {
  provider: ProviderName;
  model: string;
}

export interface ModelLogger {
  warn(obj: object, msg: string): void;
  info?(obj: object, msg: string): void;
}
