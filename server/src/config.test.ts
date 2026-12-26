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

  // SPEC-AUTH-001 REQ-002, plan §A.0 ②b: the login work is in, so accounts starts with simulated calls once it has its secret.
  it("accounts starts with AUTH_SECRET and a login provider; a refusal names the setting, not the value", () => {
    expect(accounts().accounts).toMatchObject({ providers: { fake: true }, accessTtlMs: 1_800_000, refreshIdleMs: 90 * 86_400_000 });
    expect(accounts().accounts!.secret).toEqual(Buffer.alloc(32, 1));
    const message = refusal({ AUTH_SECRET: "" });
    expect(message).toContain("AUTH_SECRET");
    expect(message).not.toContain("accounts");
  });

  it("static has no accounts settings, whatever else is set", () => {
    expect(loadConfig({ CALL_PROVIDER: "simulated", AUTH_SECRET: "x", KAKAO_REST_API_KEY: "k" }).accounts).toBeUndefined();
  });
});

const SECRET = Buffer.alloc(32, 1).toString("base64");
const accounts = (env: Record<string, string> = {}) => loadConfig({ CALL_PROVIDER: "simulated", AUTH_MODE: "accounts", AUTH_SECRET: SECRET, FAKE_LOGIN: "true", ...env });
function refusal(env: Record<string, string>): string {
  try {
    accounts(env);
  } catch (error) {
    return (error as Error).message;
  }
  throw new Error("it started");
}
const KAT = { CALL_PROVIDER: "kat", KAT_API_KEY: "k", KAT_GROUP_ID: "g", KAT_FROM_NUMBER: "+8215880000", KAT_WEBHOOK_SECRET: "whsec_x", PUBLIC_BASE_URL: "https://example.test", OPENAI_API_KEY: "sk-x" };
const KAKAO = { KAKAO_NATIVE_APP_KEY: "native-71c2", KAKAO_REST_API_KEY: "rest-71c2", KAKAO_ADMIN_KEY: "admin-71c2", KAKAO_APP_ID: "71" };
const APPLE = { APPLE_TEAM_ID: "team-71c2", APPLE_KEY_ID: "key-71c2", APPLE_PRIVATE_KEY: "pem-71c2\\nline", APPLE_CLIENT_ID: "com.example.71c2" };

describe("AUTH_MODE=accounts refuses to start (SPEC-AUTH-001 REQ-002, AC-002 b, d)", () => {
  it.each<[string, Record<string, string>, string]>([
    ["AUTH_SECRET shorter than 32 bytes", { AUTH_SECRET: Buffer.alloc(31, 1).toString("base64") }, "AUTH_SECRET"],
    ["AUTH_SECRET that is not base64", { AUTH_SECRET: "value-71c2 is long enough but is not base64 at all" }, "AUTH_SECRET"],
    ["API_TOKEN as well", { API_TOKEN: "value-71c2" }, "API_TOKEN"],
    ["no login provider", { FAKE_LOGIN: "false" }, "KAKAO_NATIVE_APP_KEY"],
    ["a file limit that is no proxy address", { TRUST_PROXY: "true" }, "TRUST_PROXY"],
    ["a network that is too large to be one", { TRUST_PROXY: "10.0.0.0/99" }, "TRUST_PROXY"],
    ["a consent version with spaces", { TERMS_VERSION: "value 71c2" }, "TERMS_VERSION"],
    // PR④ (plan §A.0): real calls are allowed once codes can be sent; without a sender they still cannot start.
    ["real calls without a text-message sender", { ...KAT, FAKE_LOGIN: "false", ...KAKAO }, "SOLAPI_API_KEY"],
    ["real calls with the practice login", KAT, "FAKE_LOGIN"],
    ["the practice login in production", { NODE_ENV: "production" }, "FAKE_LOGIN"],
    ["the practice login in production, written otherwise", { NODE_ENV: " Production " }, "FAKE_LOGIN"],
    ["the practice login on every address", { HOST: "0.0.0.0" }, "HOST"],
    ["the practice login on every IPv6 address", { HOST: "::" }, "HOST"],
    ["the practice login on a home network", { HOST: "192.168.0.10" }, "HOST"],
    ["the practice login on a name that only looks local", { HOST: "127.0.0.1.71c2.example" }, "HOST"],
    ["the practice login behind a public address", { PUBLIC_BASE_URL: "https://71c2.example" }, "PUBLIC_BASE_URL"],
    ["the practice login beside a real one", KAKAO, "FAKE_LOGIN"],
  ])("with %s", (_name, env, setting) => {
    const message = refusal(env);
    expect(message).toContain(setting);
    expect(message).not.toMatch(/71c2/);
  });

  it.each([
    ["Kakao", KAKAO],
    ["Apple", APPLE],
  ])("with any one setting of %s missing", (_name, all) => {
    expect(accounts({ FAKE_LOGIN: "", ...all }).accounts).toBeDefined();
    for (const missing of Object.keys(all)) {
      const rest = Object.fromEntries(Object.entries(all).filter(([name]) => name !== missing));
      const message = refusal({ FAKE_LOGIN: "", GOOGLE_CLIENT_IDS: "g", ...rest });
      expect(message).toContain(missing);
      expect(message).not.toMatch(/71c2/);
    }
  });

  it("the Kakao place-search key alone does not turn Kakao login on", () => {
    expect(accounts({ KAKAO_REST_API_KEY: "k" }).accounts!.providers).toEqual({ fake: true });
  });

  it("reads the providers' settings", () => {
    const { providers, trustProxy } = accounts({ FAKE_LOGIN: "", ...KAKAO, ...APPLE, GOOGLE_CLIENT_IDS: "web, ios,", TRUST_PROXY: "10.0.0.1, 10.1.0.0/16" }).accounts!;
    expect(providers).toEqual({
      kakao: { nativeAppKey: "native-71c2" },
      apple: { teamId: "team-71c2", keyId: "key-71c2", privateKey: "pem-71c2\nline", clientId: "com.example.71c2" },
      google: { clientIds: ["web", "ios"] },
    });
    expect(trustProxy).toEqual(["10.0.0.1", "10.1.0.0/16"]);
  });

  it("the practice login starts on loopback addresses; a real provider on any", () => {
    for (const HOST of ["127.0.0.1", "127.0.0.2", "::1", "localhost"]) expect(accounts({ HOST }).accounts!.providers).toEqual({ fake: true });
    expect(accounts({ FAKE_LOGIN: "", ...KAKAO, HOST: "0.0.0.0", PUBLIC_BASE_URL: "https://example.test" }).accounts).toBeDefined();
  });

  it("keeps evidence files beside its database, in another folder than the static server's even with the default paths", () => {
    expect(accounts({ DATABASE_FILE: "/srv/kolbi/kolbi.db" }).runEvidenceDir).toBe("/srv/kolbi/accounts-run-evidence");
    expect(accounts().runEvidenceDir).toBe("data/accounts-run-evidence");
    expect(loadConfig({ CALL_PROVIDER: "simulated", DATABASE_FILE: "/srv/kolbi/kolbi.db" }).runEvidenceDir).toBe("data/run-evidence");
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
