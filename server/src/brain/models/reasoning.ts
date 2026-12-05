// SPEC-SRV-002 model replacement (owner decision 2026-12-05, research R8): the one place that decides which OpenAI
// models are reasoning models and what reasoning effort they get. Non-reasoning models (gpt-4.1-mini, gpt-4o, …) never
// receive the field, so an older model in AI_ROUTE_* keeps working.

/** The values the chat/completions reference lists for `reasoning_effort`; not every model accepts every value. */
export const REASONING_EFFORTS = ["none", "minimal", "low", "medium", "high", "xhigh", "max"] as const;
export type ReasoningEffort = (typeof REASONING_EFFORTS)[number];

/** `low`: accepted by both gpt-6-luna and the gpt-5 family, and short enough for the 9 s first intake attempt. */
export const DEFAULT_REASONING_EFFORT: ReasoningEffort = "low";

/** gpt-5*, gpt-6* and o<digit>* are reasoning models; `-chat` variants (e.g. gpt-5-chat-latest) are not. */
export function isReasoningModel(model: string): boolean {
  return /^(gpt-5|gpt-6|o\d)/.test(model) && !model.includes("-chat");
}

/** The effort to send for this model, or undefined when the field must be left out. */
export function reasoningEffortFor(model: string, effort: ReasoningEffort = DEFAULT_REASONING_EFFORT): ReasoningEffort | undefined {
  return isReasoningModel(model) ? effort : undefined;
}

/** Reads OPENAI_REASONING_EFFORT; unset means the default. The error names the key and the allowed values only. */
export function parseReasoningEffort(value: string | undefined): ReasoningEffort {
  const raw = value?.trim();
  if (!raw) return DEFAULT_REASONING_EFFORT;
  if ((REASONING_EFFORTS as readonly string[]).includes(raw)) return raw as ReasoningEffort;
  throw new Error(`OPENAI_REASONING_EFFORT must be one of ${REASONING_EFFORTS.join(", ")}`);
}
