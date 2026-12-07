import { EventEmitter } from "node:events";
import type { CallTask } from "../domain/types.js";
import type { AgentRun } from "../agent/types.js";
import type { Routine } from "../routines/types.js";

/**
 * Every change is broadcast as a full task snapshot. Clients replace their copy
 * instead of applying diffs, which keeps them correct after missed messages.
 */
export type ServerEvent =
  | { type: "task.updated"; task: CallTask }
  | { type: "task.deleted"; taskId: string }
  // SPEC-ROUTINE-001 design.md D3: sent after the routine file is written; old apps ignore unknown types.
  | { type: "routine.updated"; routine: Routine }
  | { type: "routine.deleted"; routineId: string }
  // SPEC-AGENT-001 REQ-020: published only on servers with agent runs on, always as publicRun copies (runEvents.ts).
  | { type: "run.updated"; run: AgentRun }
  | { type: "run.deleted"; runId: string };

export class EventBus {
  private readonly emitter = new EventEmitter().setMaxListeners(0);

  publish(event: ServerEvent): void {
    this.emitter.emit("event", event);
  }

  subscribe(listener: (event: ServerEvent) => void): () => void {
    this.emitter.on("event", listener);
    return () => this.emitter.off("event", listener);
  }
}
