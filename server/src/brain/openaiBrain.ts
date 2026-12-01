import { AiBrain } from "./aiBrain.js";
import { OpenAiTextModel } from "./models/openaiText.js";
import { ModelRouter } from "./models/router.js";
import { taskRoute } from "./models/routes.js";
import { MODEL_TASKS, type ModelLogger, type ModelTask, type TaskRoute } from "./models/types.js";

export { SUMMARY_TIMEZONE } from "./aiBrain.js";

/** Planning and summarizing budget per LLM call (one provider). */
export const LLM_TIMEOUT_MS = 30_000;
/** Intake budget: below the app's 20 s request timeout so the heuristic fallback still reaches the app (SPEC-INTAKE-001 REQ-009). */
export const INTAKE_LLM_TIMEOUT_MS = 15_000;

export interface OpenAiBrainOptions {
  /** Injectable for tests; defaults to INTAKE_LLM_TIMEOUT_MS. */
  intakeTimeoutMs?: number;
  /** Injectable clock for the `now` the prompts carry (SPEC-SRV-001 REQ-007). */
  clock?: () => Date;
}

/**
 * The OpenAI-only brain kept as a thin facade over AiBrain: every task runs one `openai:<model>` step with the
 * budgets it always had (SPEC-SRV-001 design.md §1.1). Constructor and options are unchanged.
 */
export class OpenAiBrain extends AiBrain {
  constructor(apiKey: string, model: string, log: ModelLogger, options: OpenAiBrainOptions = {}) {
    const text = new OpenAiTextModel(apiKey, model);
    const routes = {} as Record<ModelTask, TaskRoute>;
    for (const task of MODEL_TASKS) {
      routes[task] = taskRoute(task, [text], task === "intake" ? (options.intakeTimeoutMs ?? INTAKE_LLM_TIMEOUT_MS) : undefined);
    }
    super(new ModelRouter(routes, log), log, { name: "openai", clock: options.clock });
  }
}
