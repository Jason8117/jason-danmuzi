import type { z } from "zod";
import { timeoutSignal } from "./timeoutSignal.js";
import type { FailureReason, ModelLogger, ModelTask, ProviderName, TaskRoute } from "./types.js";

export type RouteResult<T> =
  | { ok: true; value: T; provider: ProviderName; model: string }
  | { ok: false; reason: FailureReason; status?: number };

// @MX:ANCHOR: [AUTO] Every text model call (intake, plan, summarize, entities, relevance) goes through run().
// @MX:REASON: Budget, next-provider fallback and the text-free log shapes (SPEC-SRV-001 REQ-001, REQ-002) live only here.
// @MX:SPEC: SPEC-SRV-001
/** Runs a task's providers in order inside the task budget; a schema mismatch also moves to the next provider. */
export class ModelRouter {
  constructor(
    private readonly routes: Partial<Record<ModelTask, TaskRoute>>,
    private readonly log: ModelLogger,
    private readonly clock: () => number = () => Date.now(),
  ) {}

  /** True when the task has at least one provider step. */
  has(task: ModelTask): boolean {
    return (this.routes[task]?.steps.length ?? 0) > 0;
  }

  /** `provider:model` for each step, in order (names only, never keys). */
  describe(task: ModelTask): string[] {
    return (this.routes[task]?.steps ?? []).map((step) => `${step.model.provider}:${step.model.model}`);
  }

  async run<T>(
    task: ModelTask,
    prompt: { system: string; user: string; maxTokens?: number; promptTag?: string },
    schema: z.ZodType<T>,
    ctx: { taskId?: string } = {},
  ): Promise<RouteResult<T>> {
    const route = this.routes[task];
    const steps = route?.steps ?? [];
    if (!route || steps.length === 0) return { ok: false, reason: "empty_content" };

    const started = this.clock();
    const budget = timeoutSignal(route.budgetMs);
    const taskId = ctx.taskId !== undefined ? { taskId: ctx.taskId } : {};
    // SPEC-PROMPT-001 REQ-005: which prompt file version this call sent; the tag only, never the text.
    const tag = prompt.promptTag !== undefined ? { prompt: prompt.promptTag } : {};
    let last: { reason: FailureReason; status?: number } = { reason: "timeout" };

    for (let i = 0; i < steps.length; i++) {
      const step = steps[i]!;
      // The first attempt never exceeds the budget by construction; later ones get what is left.
      const remaining = route.budgetMs - (this.clock() - started);
      if (i > 0 && remaining <= 0) {
        last = { reason: "timeout" };
        break;
      }
      const attemptMs = i === 0 ? step.attemptTimeoutMs : Math.min(step.attemptTimeoutMs, remaining);
      const signal = AbortSignal.any([timeoutSignal(attemptMs), budget]);
      const answer = await step.model.completeJson({ system: prompt.system, user: prompt.user, signal, maxTokens: prompt.maxTokens });

      if (answer.ok) {
        const checked = schema.safeParse(answer.value);
        if (checked.success) {
          this.log.info?.({ op: task, provider: step.model.provider, model: step.model.model, ms: this.clock() - started, ...tag }, "Model call succeeded");
          return { ok: true, value: checked.data, provider: step.model.provider, model: step.model.model };
        }
        last = { reason: "schema_mismatch" };
      } else {
        last = { reason: answer.reason, ...(answer.status !== undefined && { status: answer.status }) };
      }

      if (i < steps.length - 1) {
        this.log.warn(
          { op: task, provider: step.model.provider, model: step.model.model, ...last, ...taskId, ...tag },
          "Model call failed, trying next provider",
        );
      }
    }

    // The same shape and words as before the model layer existed (SPEC-OUTCOME-001 / SPEC-INTAKE-001 tests).
    this.log.warn({ op: task, ...last, ...taskId, ...tag }, "LLM call failed, using heuristic fallback");
    return { ok: false, ...last };
  }
}
