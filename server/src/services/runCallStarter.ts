import type { CallStarter } from "../agent/tools/phoneTool.js";
import type { EventBus } from "../events/eventBus.js";
import type { CallService } from "./callService.js";

// SPEC-AGENT-001 design.md §2.8: the CallStarter port over the existing CallService and event bus. Runs create call
// tasks through the same create path as POST /v1/tasks (number rule, masking, plan, auto-start checks) and cancel them
// through the same CallService.cancel as the task tab's hang-up button (owner decisions D-C, N-7). Nothing new.
// SPEC-AUTH-001 REQ-011: every call acts for the run's user, and events of other users' tasks are dropped here.
export function callStarterFor(calls: CallService, bus: EventBus): CallStarter {
  return {
    async createTask(userId, input) {
      return { id: calls.create(userId, input, { autoStart: true }).id };
    },
    get(userId, id) {
      return calls.list(userId).find((task) => task.id === id);
    },
    cancel: (userId, id) => calls.cancel(userId, id),
    subscribe(userId, listener) {
      return bus.subscribe((event) => {
        if (event.userId !== userId) return;
        if (event.type === "task.updated" || event.type === "task.deleted") listener(event);
      });
    },
  };
}
