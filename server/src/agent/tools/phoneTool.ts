import type { CallTask, CallTaskInput } from "../../domain/types.js";
import { maskRecordText } from "../mask.js";
import type { RunStep } from "../types.js";
import type { ToolAdapter, ToolContext, ToolOutput } from "./toolAdapter.js";

// SPEC-AGENT-001 REQ-018, design.md §2.8 (owner decisions D-C, OD-7 "thin"): phone.call starts a call task through the
// existing CallService path and waits for it. This file only knows the CallStarter port, never the CallService class.

export type TaskEvent = { type: "task.updated"; task: CallTask } | { type: "task.deleted"; taskId: string };

/** Every method acts for one user (SPEC-AUTH-001 REQ-011): another user's task is missing, its events never arrive. */
export interface CallStarter {
  /** The existing create path (number rule, masking, plan, auto-start checks), with autoStart. */
  createTask(userId: string, input: CallTaskInput): Promise<{ id: string }>;
  get(userId: string, id: string): CallTask | undefined;
  /** The existing CallService.cancel: a connected call is hung up at once, without a closing line (N-7). */
  cancel(userId: string, id: string): Promise<unknown>;
  subscribe(userId: string, listener: (event: TaskEvent) => void): () => void;
}

export interface PhoneToolOptions {
  /** AGENT_CALL_START_TIMEOUT_SEC in ms: a call task that has not dialed by then is canceled (call_not_started). */
  callStartTimeoutMs: number;
}

const NOT_STARTED = new Set(["scheduled", "planning", "awaiting_approval"]);

const RESULT_LABEL: Record<string, { ko: string; en: string }> = {
  success: { ko: "통화 결과: 성공", en: "Call result: success" },
  partial: { ko: "통화 결과: 일부", en: "Call result: partial" },
  failed: { ko: "통화 결과: 실패", en: "Call result: failed" },
  unverified: { ko: "통화 결과: 확인 안 됨", en: "Call result: unverified" },
};

function outcomeText(task: CallTask, language: "ko" | "en"): string {
  const label = RESULT_LABEL[task.outcome?.result ?? "failed"] ?? RESULT_LABEL.failed!;
  const summary = task.outcome?.summary ?? task.error ?? "";
  return `${label[language]}. ${summary}`.trim();
}

class PhoneTool implements ToolAdapter {
  readonly action = "phone.call" as const;
  readonly kind = "real" as const;

  constructor(
    private readonly calls: CallStarter,
    private readonly options: PhoneToolOptions,
  ) {}

  async run(step: RunStep, ctx: ToolContext): Promise<ToolOutput> {
    if (!ctx.phone) return { ok: false, text: "", evidence: [], failure: "no_number" };
    const args = step.args;
    const conditions = Array.isArray(args.conditions) ? args.conditions.map((c) => maskRecordText(c, 200)) : [];
    let id: string;
    try {
      ({ id } = await this.calls.createTask(ctx.userId, {
        targetName: maskRecordText(String(args.target), 80),
        phoneNumber: ctx.phone.number,
        goal: maskRecordText(String(args.goal), 1000),
        ...(conditions.length > 0 && { conditions }),
        language: ctx.language,
        requesterName: ctx.requesterName,
      }));
    } catch (error) {
      const code = (error as { code?: unknown }).code;
      // PR④ review S5: an unconfirmed number keeps its own code, so the run card can offer [번호 확인하기].
      if (code === "phone_verification_required") return { ok: false, text: "", evidence: [], failure: code };
      return { ok: false, text: "", evidence: [], failure: code === "blocked_number" ? "number_blocked" : "tool_failed" };
    }
    ctx.onCallTask?.(id);
    return this.wait(id, ctx);
  }

  // @MX:WARN: [AUTO] Waits on bus events, a start timer and the run's abort signal; every exit must unsubscribe.
  // @MX:REASON: A leaked listener would keep reacting to a call task after its run ended (D-C, G-11).
  private wait(id: string, ctx: ToolContext): Promise<ToolOutput> {
    return new Promise((resolve) => {
      let done = false;
      let timer: NodeJS.Timeout | undefined;
      let unsubscribe = () => {};
      const onAbort = () => finish({ ok: false, text: "", evidence: [], failure: "tool_failed" });
      const finish = (output: Omit<ToolOutput, "callTaskId">) => {
        if (done) return;
        done = true;
        clearTimeout(timer);
        unsubscribe();
        ctx.signal.removeEventListener("abort", onAbort);
        resolve({ ...output, callTaskId: id });
      };
      const check = (task: CallTask | undefined) => {
        if (!task) return finish({ ok: false, text: "", evidence: [], failure: "call_canceled" });
        if (task.status === "completed") return finish({ ok: true, text: outcomeText(task, ctx.language), evidence: [] });
        if (task.status === "failed") return finish({ ok: false, text: outcomeText(task, ctx.language), evidence: [], failure: "tool_failed" });
        if (task.status === "canceled") return finish({ ok: false, text: "", evidence: [], failure: "call_canceled" });
      };
      unsubscribe = this.calls.subscribe(ctx.userId, (event) => {
        if (event.type === "task.deleted" && event.taskId === id) check(undefined);
        else if (event.type === "task.updated" && event.task.id === id) check(event.task);
      });
      timer = setTimeout(() => {
        const task = this.calls.get(ctx.userId, id);
        if (!task || !NOT_STARTED.has(task.status)) return;
        // Decided before the cancel, whose own task.updated would otherwise read as call_canceled.
        finish({ ok: false, text: "", evidence: [], failure: "call_not_started" });
        void this.calls.cancel(ctx.userId, id).catch(() => {});
      }, this.options.callStartTimeoutMs);
      timer.unref?.();
      if (ctx.signal.aborted) return onAbort();
      ctx.signal.addEventListener("abort", onAbort, { once: true });
      check(this.calls.get(ctx.userId, id));
    });
  }
}

export function createPhoneTool(calls: CallStarter, options: PhoneToolOptions): ToolAdapter {
  return new PhoneTool(calls, options);
}
