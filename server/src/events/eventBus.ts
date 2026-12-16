import { EventEmitter } from "node:events";
import type { CallTask } from "../domain/types.js";
import type { PublicRun } from "../agent/runView.js";
import type { Routine } from "../routines/types.js";

/**
 * Every change is broadcast as a full task snapshot. Clients replace their copy
 * instead of applying diffs, which keeps them correct after missed messages.
 */
// @MX:ANCHOR: [AUTO] Every event names the owner of its record; subscribers must compare it before acting or sending.
// @MX:REASON: A delete event holds only an id, so without `userId` nobody could tell whose it is (REQ-009).
// @MX:SPEC: SPEC-AUTH-001 REQ-009
export type ServerEvent = { userId: string } & (
  | { type: "task.updated"; task: CallTask }
  | { type: "task.deleted"; taskId: string }
  // SPEC-ROUTINE-001 design.md D3: sent after the routine file is written; old apps ignore unknown types.
  | { type: "routine.updated"; routine: Routine }
  | { type: "routine.deleted"; routineId: string }
  // SPEC-AGENT-001 REQ-020: published only on servers with agent runs on, always as publicRun copies (runEvents.ts).
  | { type: "run.updated"; run: PublicRun }
  | { type: "run.deleted"; runId: string }
);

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
