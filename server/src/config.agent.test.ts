import { join, resolve } from "node:path";
import { describe, expect, it } from "vitest";
import { loadConfig } from "./config.js";

// SPEC-AGENT-001 M4 design.md §4: the agent run settings. AGENT_RUNS_ENABLED stays undefined when unset; container.ts
// decides the default from the assembled provider.

function message(fn: () => unknown): string {
  try {
    fn();
  } catch (error) {
    return error instanceof Error ? error.message : String(error);
  }
  return "";
}

describe("agent run settings (REQ-020, design.md §4)", () => {
  it("AGENT_RUNS_ENABLED is undefined when unset or empty, and reads true/false", () => {
    expect(loadConfig({}).AGENT_RUNS_ENABLED).toBeUndefined();
    expect(loadConfig({ AGENT_RUNS_ENABLED: "" }).AGENT_RUNS_ENABLED).toBeUndefined();
    expect(loadConfig({ AGENT_RUNS_ENABLED: "true" }).AGENT_RUNS_ENABLED).toBe(true);
    expect(loadConfig({ AGENT_RUNS_ENABLED: "false" }).AGENT_RUNS_ENABLED).toBe(false);
    const text = message(() => loadConfig({ AGENT_RUNS_ENABLED: "maybe-71c2" }));
    expect(text).toContain("AGENT_RUNS_ENABLED");
    expect(text).not.toContain("maybe-71c2");
  });

  it("timeouts and day limits have their defaults and ranges", () => {
    const c = loadConfig({});
    expect(c.AGENT_CONFIRM_TIMEOUT_SEC).toBe(600);
    expect(c.AGENT_CALL_START_TIMEOUT_SEC).toBe(600);
    expect(c.AGENT_RECORD_DAYS).toBe(30);
    expect(c.AGENT_IDLE_DAYS).toBe(7);
    expect(loadConfig({ AGENT_CALL_START_TIMEOUT_SEC: "60" }).AGENT_CALL_START_TIMEOUT_SEC).toBe(60);
    expect(loadConfig({ AGENT_CALL_START_TIMEOUT_SEC: "3600" }).AGENT_CALL_START_TIMEOUT_SEC).toBe(3600);
    expect(loadConfig({ AGENT_RECORD_DAYS: "365", AGENT_IDLE_DAYS: "30" })).toMatchObject({ AGENT_RECORD_DAYS: 365, AGENT_IDLE_DAYS: 30 });
    for (const [key, value] of [
      ["AGENT_CALL_START_TIMEOUT_SEC", "59"],
      ["AGENT_CALL_START_TIMEOUT_SEC", "3601"],
      ["AGENT_RECORD_DAYS", "0"],
      ["AGENT_RECORD_DAYS", "366"],
      ["AGENT_IDLE_DAYS", "0"],
      ["AGENT_IDLE_DAYS", "31"],
      ["AGENT_CONFIRM_TIMEOUT_SEC", "0"],
    ] as const) {
      expect(message(() => loadConfig({ [key]: value })), `${key}=${value}`).toContain(key);
    }
  });

  it("RUNS_FILE defaults to runs.json beside DATA_FILE, evidence beside it, and must differ from the other stores", () => {
    const c = loadConfig({ DATA_FILE: "/srv/kolbi/tasks.json" });
    expect(c.runsFile).toBe(join("/srv/kolbi", "runs.json"));
    expect(c.runEvidenceDir).toBe(join("/srv/kolbi", "run-evidence"));
    const custom = loadConfig({ DATA_FILE: "/srv/kolbi/tasks.json", RUNS_FILE: "/var/runs/r.json" });
    expect(custom.runsFile).toBe("/var/runs/r.json");
    expect(custom.runEvidenceDir).toBe(join("/var/runs", "run-evidence"));
    expect(message(() => loadConfig({ DATA_FILE: "/srv/kolbi/tasks.json", RUNS_FILE: "/srv/kolbi/tasks.json" }))).toBe(
      "the runs file must differ from DATA_FILE and the routines file",
    );
    expect(message(() => loadConfig({ DATA_FILE: "/srv/kolbi/tasks.json", RUNS_FILE: "/srv/kolbi/routines.json" }))).toBe(
      "the runs file must differ from DATA_FILE and the routines file",
    );
    expect(resolve(loadConfig({}).runsFile)).toBe(resolve("data/runs.json"));
  });
});
