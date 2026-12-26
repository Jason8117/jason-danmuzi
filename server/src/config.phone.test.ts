import { describe, expect, it } from "vitest";
import { loadConfig } from "./config.js";

// SPEC-AUTH-001 REQ-002, design.md §8, plan §A.0 ④: the phone-code sender settings and the gates they open or close.

const SECRET = Buffer.alloc(32, 1).toString("base64");
const KAT = { CALL_PROVIDER: "kat", KAT_API_KEY: "k", KAT_GROUP_ID: "g", KAT_FROM_NUMBER: "+8215880000", KAT_WEBHOOK_SECRET: "whsec_x", PUBLIC_BASE_URL: "https://example.test", OPENAI_API_KEY: "sk-x" };
const KAKAO = { KAKAO_NATIVE_APP_KEY: "native-71c2", KAKAO_REST_API_KEY: "rest-71c2", KAKAO_ADMIN_KEY: "admin-71c2", KAKAO_APP_ID: "71" };
const SOLAPI = { SOLAPI_API_KEY: "key-71c2", SOLAPI_API_SECRET: "secret-71c2", SMS_FROM_NUMBER: "0215880000" };
const accounts = (env: Record<string, string>) => loadConfig({ AUTH_MODE: "accounts", AUTH_SECRET: SECRET, ...env });
function refusal(env: Record<string, string>): string {
  try {
    accounts(env);
  } catch (error) {
    return (error as Error).message;
  }
  throw new Error("it started");
}

describe("phone-code sender settings (SPEC-AUTH-001 REQ-002, design.md §8)", () => {
  it("a real-call accounts server starts with the vendor's three settings and no API_TOKEN", () => {
    const config = accounts({ ...KAT, ...KAKAO, ...SOLAPI });
    expect(config.provider).toBe("kat");
    expect(config.accounts!.sms).toEqual({ solapi: { apiKey: "key-71c2", apiSecret: "secret-71c2", from: "0215880000" } });
  });

  it("a practice server may send fake codes; a server without either confirms no numbers", () => {
    expect(accounts({ CALL_PROVIDER: "simulated", FAKE_LOGIN: "true", FAKE_SMS: "true" }).accounts!.sms).toEqual({ fake: true });
    expect(accounts({ CALL_PROVIDER: "simulated", FAKE_LOGIN: "true" }).accounts!.sms).toBeUndefined();
  });

  it.each<[string, Record<string, string>, string]>([
    ["fake codes with real calls", { ...KAT, ...KAKAO, FAKE_SMS: "true" }, "FAKE_SMS is only allowed with simulated calls"],
    ["real calls without a sender", { ...KAT, ...KAKAO }, "need a text-message sender: SOLAPI_API_KEY"],
    ["fake codes beside the vendor", { CALL_PROVIDER: "simulated", FAKE_LOGIN: "true", FAKE_SMS: "true", ...SOLAPI }, "FAKE_SMS"],
    ["the vendor without its secret", { CALL_PROVIDER: "simulated", FAKE_LOGIN: "true", SOLAPI_API_KEY: "key-71c2", SMS_FROM_NUMBER: "0215880000" }, "SOLAPI_API_SECRET"],
    ["the vendor without a sender number", { ...KAT, ...KAKAO, SOLAPI_API_KEY: "key-71c2", SOLAPI_API_SECRET: "secret-71c2" }, "SMS_FROM_NUMBER"],
  ])("refuses %s, naming the setting and not the value", (_name, env, setting) => {
    const message = refusal(env);
    expect(message).toContain(setting);
    expect(message).not.toMatch(/71c2/);
  });

  it.each<[string, Record<string, string>, string]>([
    ["fake codes in production", { CALL_PROVIDER: "simulated", FAKE_LOGIN: "", ...KAKAO, FAKE_SMS: "true", NODE_ENV: "production" }, "FAKE_SMS"],
    ["fake codes on a public address", { CALL_PROVIDER: "simulated", ...KAKAO, FAKE_SMS: "true", PUBLIC_BASE_URL: "https://example.test" }, "FAKE_SMS"],
    ["fake codes beyond this machine", { CALL_PROVIDER: "simulated", ...KAKAO, FAKE_SMS: "true", HOST: "0.0.0.0" }, "FAKE_SMS"],
  ])("PR④ review S1: refuses %s, like the practice login", (_name, env, setting) => {
    expect(refusal(env)).toContain(setting);
  });

  it("PR④ review Nit1: a partial vendor setting is named as the text-message sender's, not a login provider's", () => {
    const message = refusal({ CALL_PROVIDER: "simulated", FAKE_LOGIN: "true", SOLAPI_API_KEY: "key-71c2" });
    expect(message).toContain("text-message sender");
    expect(message).not.toContain("login provider");
  });

  it("static mode reads none of it, and real calls there still need API_TOKEN", () => {
    expect(loadConfig({ CALL_PROVIDER: "simulated", FAKE_SMS: "true", ...SOLAPI }).accounts).toBeUndefined();
    expect(() => loadConfig({ ...KAT })).toThrow("API_TOKEN");
    expect(loadConfig({ ...KAT, API_TOKEN: "t" }).provider).toBe("kat");
  });
});
