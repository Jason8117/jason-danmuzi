import { describe, expect, it } from "vitest";
import { loadConfig } from "./config.js";
import { DEFAULT_USER_LIMITS } from "./domain/userQuota.js";

describe("KAKAO_LOCAL_BASE_URL (SPEC-PLACE-001 sync audit 1 I3)", () => {
  it("accepts https and loopback http only, without echoing the value", () => {
    expect(loadConfig({}).KAKAO_LOCAL_BASE_URL).toBe("https://dapi.kakao.com");
    expect(loadConfig({ KAKAO_LOCAL_BASE_URL: "https://kakao-proxy.example" }).KAKAO_LOCAL_BASE_URL).toBe(
      "https://kakao-proxy.example",
    );
    for (const local of ["http://127.0.0.1:9", "http://localhost:8080/"]) {
      expect(loadConfig({ KAKAO_LOCAL_BASE_URL: local }).KAKAO_LOCAL_BASE_URL).toBe(local);
    }

    for (const bad of ["http://marker-host-71c2.example", "ftp://marker-host-71c2.example", "marker-host-71c2", "http://localhost.marker-host-71c2.example"]) {
      let message = "";
      expect(() => {
        try {
          loadConfig({ KAKAO_LOCAL_BASE_URL: bad, KAKAO_REST_API_KEY: "marker-key-71c2" });
        } catch (error) {
          message = error instanceof Error ? error.message : String(error);
          throw error;
        }
      }, bad).toThrow();
      expect(message).toContain("KAKAO_LOCAL_BASE_URL");
      expect(message).not.toContain("marker-host-71c2");
      expect(message).not.toContain("marker-key-71c2");
    }
  });
});

describe("SCHEDULER_ENABLED (SPEC-SCHED-001 AC-007)", () => {
  it("defaults to on, reads true/false, and stops on anything else naming only the key", () => {
    expect(loadConfig({}).SCHEDULER_ENABLED).toBe(true);
    expect(loadConfig({ SCHEDULER_ENABLED: "true" }).SCHEDULER_ENABLED).toBe(true);
    expect(loadConfig({ SCHEDULER_ENABLED: "false" }).SCHEDULER_ENABLED).toBe(false);
    let message = "";
    try {
      loadConfig({ SCHEDULER_ENABLED: "maybe-71c2" });
    } catch (error) {
      message = error instanceof Error ? error.message : String(error);
    }
    expect(message).toContain("SCHEDULER_ENABLED");
    expect(message).not.toContain("maybe-71c2");
  });
});

describe("PROMPTS_DIR (SPEC-PROMPT-001 REQ-003)", () => {
  it("is optional and trimmed", () => {
    expect(loadConfig({}).PROMPTS_DIR).toBeUndefined();
    expect(loadConfig({ PROMPTS_DIR: "  /tmp/prompts  " }).PROMPTS_DIR).toBe("/tmp/prompts");
    expect(loadConfig({ PROMPTS_DIR: "   " }).PROMPTS_DIR).toBeUndefined();
  });
});

describe("AUTH_MODE (SPEC-AUTH-001 AC-002 a, d)", () => {
  it("is static when unset or blank", () => {
    for (const env of [{}, { AUTH_MODE: "" }, { AUTH_MODE: "static" }]) expect(loadConfig({ CALL_PROVIDER: "simulated", ...env }).AUTH_MODE).toBe("static");
  });

  it("accounts stops the start until the login PR; the message names the setting, not the value", () => {
    let message = "";
    try {
      loadConfig({ CALL_PROVIDER: "simulated", AUTH_MODE: "accounts" });
    } catch (error) {
      message = (error as Error).message;
    }
    expect(message).toContain("AUTH_MODE");
    expect(message).not.toContain("accounts");
  });
});

describe("accounts storage and per-user limits (SPEC-AUTH-001 plan §A.3, design.md §5)", () => {
  const load = (env: Record<string, string> = {}) => loadConfig({ CALL_PROVIDER: "simulated", ...env });

  it("the database is kolbi.db beside DATA_FILE unless DATABASE_FILE says otherwise, and never one of the JSON files", () => {
    expect(load({ DATA_FILE: "/srv/data/tasks.json" }).databaseFile).toBe("/srv/data/kolbi.db");
    expect(load({ DATA_FILE: "/srv/data/tasks.json", DATABASE_FILE: "/srv/db/a.db" }).databaseFile).toBe("/srv/db/a.db");
    for (const name of ["tasks", "runs", "routines"]) {
      expect(() => load({ DATA_FILE: "/srv/data/tasks.json", DATABASE_FILE: `/srv/data/${name}.json` })).toThrow(/DATABASE_FILE/);
    }
  });

  it("the limits are the owner's decision OD-6 unless set", () => {
    expect(load().userLimits).toEqual(DEFAULT_USER_LIMITS);
    const names = ["CALLS", "TASK_CREATE", "RUN_CREATE", "LOOKUP", "ATTACHMENT", "MAIL_READ", "WEB", "INTAKE", "PLACE_SEARCH"];
    const env = Object.fromEntries(names.map((name, i) => [`USER_${name}_PER_DAY`, String(i + 1)]));
    expect(load({ ...env, USER_CONCURRENT_CALLS: "3", USER_PENDING_SCHEDULED: "4" }).userLimits).toEqual({
      concurrentCalls: 3,
      pendingScheduled: 4,
      perDay: { calls: 1, task_create: 2, run_create: 3, lookup: 4, attachment: 5, mail: 6, web: 7, intake: 8, place_search: 9 },
    });
    expect(() => load({ USER_CALLS_PER_DAY: "-1" })).toThrow(/USER_CALLS_PER_DAY/);
  });
});
