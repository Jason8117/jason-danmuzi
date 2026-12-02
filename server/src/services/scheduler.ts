import { SCHEDULER_TICK_MS } from "../domain/schedule.js";
import type { Logger } from "../logger.js";
import type { CallService } from "./callService.js";

export interface ScheduleRunnerOptions {
  tickMs?: number;
  /** Replaceable in tests. */
  setInterval?: typeof setInterval;
  clearInterval?: typeof clearInterval;
}

/**
 * SPEC-SCHED-001 REQ-005..007 (OD-1 (A)): places scheduled calls at their time. A short interval instead of one long
 * timer, because Node timers cannot wait 30 days (design.md §4). One process per DATA_FILE (spec §4, S-8).
 */
// @MX:WARN: [AUTO] Assumes it is the only runner for its DATA_FILE; two servers on one file would both place each call.
// @MX:REASON: The task store has no file lock (spec §4, risk S-8); every check server needs its own DATA_FILE.
// @MX:SPEC: SPEC-SCHED-001
export class ScheduleRunner {
  private running = false;
  private stopped = false;
  private handle: ReturnType<typeof setInterval> | undefined;
  private readonly tickMs: number;
  private readonly setIntervalFn: typeof setInterval;
  private readonly clearIntervalFn: typeof clearInterval;

  constructor(
    private readonly calls: Pick<CallService, "scheduledIds" | "fireScheduled">,
    private readonly log: Logger,
    options: ScheduleRunnerOptions = {},
  ) {
    this.tickMs = options.tickMs ?? SCHEDULER_TICK_MS;
    this.setIntervalFn = options.setInterval ?? setInterval;
    this.clearIntervalFn = options.clearInterval ?? clearInterval;
  }

  /** Checks once at once (a restart inside the late window still places the call), then every tickMs. */
  start(): void {
    this.stopped = false;
    void this.tick();
    this.handle = this.setIntervalFn(() => void this.tick(), this.tickMs);
    this.handle.unref?.();
  }

  /** Shutdown step 0: no new call is placed from here on; scheduled tasks stay scheduled. */
  stop(): void {
    this.stopped = true;
    if (this.handle !== undefined) this.clearIntervalFn(this.handle);
    this.handle = undefined;
  }

  /** One check of every scheduled task; a tick that is already running makes this one return at once. */
  async tick(): Promise<void> {
    if (this.running || this.stopped) return;
    this.running = true;
    try {
      for (const taskId of this.calls.scheduledIds()) {
        if (this.stopped) return;
        // Each task is handled in one synchronous step inside fireScheduled; one failure never stops the rest.
        try {
          const outcome = this.calls.fireScheduled(taskId);
          if (outcome) this.log.info({ taskId, ...outcome }, "Schedule check");
        } catch (error) {
          this.log.warn({ taskId, event: "tick_failed", err: (error as Error).message }, "Schedule check failed");
        }
        await Promise.resolve();
      }
    } finally {
      this.running = false;
    }
  }
}

/** The start log's fields: on/off and a count, never names or times (REQ-007). */
export function schedulerStartInfo(
  enabled: boolean,
  calls: Pick<CallService, "countScheduled">,
): { scheduler: "on" | "off"; scheduledTasks: number } {
  return { scheduler: enabled ? "on" : "off", scheduledTasks: calls.countScheduled() };
}
