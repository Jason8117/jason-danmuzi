import type { RunService } from "../agent/runService.js";
import { publicRun } from "../agent/runView.js";
import type { EventBus } from "../events/eventBus.js";

// SPEC-AGENT-001 REQ-020 (AC-020c): run events reach the bus as public copies. RunService emits its live run object,
// which keeps changing after the event; every subscriber gets the run as it was, without internal fields.
export function bridgeRunEvents(runs: RunService, bus: EventBus): () => void {
  return runs.subscribe((event) =>
    bus.publish(event.type === "run.updated" ? { type: "run.updated", userId: event.userId, run: structuredClone(publicRun(event.run)) } : event),
  );
}
