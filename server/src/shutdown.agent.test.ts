import { describe, expect, it, vi } from "vitest";
import type { Logger } from "./logger.js";
import { createShutdownHandler } from "./shutdown.js";

// SPEC-AGENT-001 M4: agent runs join the shutdown at step 0 (no new run, no new step) and their file is flushed with
// the task store; the exit code still follows the task store only.

function run(runsFlush: () => Promise<void>) {
  const order: string[] = [];
  const exits: number[] = [];
  const logger: Logger = { info: () => {}, warn: () => {}, error: () => {} };
  const onSignal = createShutdownHandler({
    scheduler: { stop: () => order.push("scheduler.stop") },
    runs: {
      beginShutdown: () => order.push("runs.beginShutdown"),
      stop: () => order.push("runs.stop"),
      flush: () => {
        order.push("runs.flush");
        return runsFlush();
      },
    },
    calls: {
      beginShutdown: () => order.push("calls.beginShutdown"),
      terminateActiveCalls: async () => void order.push("terminate"),
    },
    app: { close: async () => void order.push("app.close") },
    store: { finalFlush: async () => (order.push("finalFlush"), { ok: true as const }) },
    logger,
    exit: (code) => {
      order.push(`exit(${code})`);
      exits.push(code);
    },
  });
  onSignal("SIGTERM");
  return { order, exits };
}

describe("shutdown with agent runs", () => {
  it("stops new runs before the calls step and flushes the run file before exit", async () => {
    const { order, exits } = run(async () => {});
    await vi.waitFor(() => expect(exits).toEqual([0]));
    expect(order.indexOf("runs.beginShutdown")).toBeLessThan(order.indexOf("calls.beginShutdown"));
    expect(order.indexOf("runs.stop")).toBeLessThan(order.indexOf("terminate"));
    expect(order.indexOf("runs.flush")).toBeGreaterThan(order.indexOf("app.close"));
    expect(order.indexOf("runs.flush")).toBeLessThan(order.indexOf("exit(0)"));
  });

  it("a failed run flush does not change the exit code", async () => {
    const { exits } = run(async () => {
      throw new Error("disk");
    });
    await vi.waitFor(() => expect(exits).toEqual([0]));
  });
});
