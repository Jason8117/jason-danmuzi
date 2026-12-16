import { describe, expect, it } from "vitest";
import type { AgentRun } from "../agent/types.js";
import type { CallTask } from "../domain/types.js";
import type { ServerEvent } from "../events/eventBus.js";
import type { Routine } from "../routines/types.js";
import { publicEvent } from "./app.js";

// SPEC-AUTH-001 REQ-009, AC-008 d: an event leaves only to its owner, and never with the owner's id.

const record = { id: "x", userId: "A", steps: [], records: [], request: "r", language: "ko" };
const events: [ServerEvent, string][] = [
  [{ type: "task.updated", userId: "A", task: record as unknown as CallTask }, "task"],
  [{ type: "task.deleted", userId: "A", taskId: "x" }, "taskId"],
  [{ type: "run.updated", userId: "A", run: record as unknown as AgentRun }, "run"],
  [{ type: "run.deleted", userId: "A", runId: "x" }, "runId"],
  [{ type: "routine.updated", userId: "A", routine: record as unknown as Routine }, "routine"],
  [{ type: "routine.deleted", userId: "A", routineId: "x" }, "routineId"],
];

describe("publicEvent", () => {
  it.each(events)("%o goes to its owner without userId, and to nobody else", (event, key) => {
    const sent = publicEvent(event, "A");
    expect(Object.keys(sent!)).toEqual(["type", key]);
    expect(JSON.stringify(sent)).not.toContain("userId");
    expect(publicEvent(event, "B")).toBeUndefined();
  });
});
