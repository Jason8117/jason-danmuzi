import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { Writable } from "node:stream";
import pino from "pino";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { quietLog } from "./agent/__fixtures__/harness.js";
import { createAccountsAuth, startWarnings } from "./accountsAuth.js";
import { FakePhoneCodeSender, type PhoneCodeSender } from "./auth/phone/phoneCodeSender.js";
import { SMS_LIMITS } from "./auth/phone/phoneVerification.js";
import { loadConfig } from "./config.js";
import { appDeps, createContainer } from "./container.js";
import { SERVER_SUBJECT } from "./domain/userQuota.js";
import { buildApp } from "./http/app.js";
import type { Logger } from "./logger.js";
import { Clock, idToken, pretendFetch } from "./store/sqlite/__fixtures__/accountsHarness.js";
import { openAccountsStorage } from "./store/sqlite/storage.js";

// SPEC-AUTH-001 M7 through HTTP: phone numbers on a practice accounts server (AC-015 a-d, AC-021 h server side, AC-022
// number line, AC-025 a d). The real-call gate is in services/phoneGate.test.ts (AC-016).

const CONSENT = { termsVersion: "1", privacyVersion: "1", over14: true };
const ENV = {
  CALL_PROVIDER: "simulated",
  SIMULATION_SPEED: "0.01",
  AUTH_MODE: "accounts",
  AUTH_SECRET: Buffer.alloc(32, 9).toString("base64"),
  KAKAO_NATIVE_APP_KEY: "kakao-native",
  KAKAO_REST_API_KEY: "rest",
  KAKAO_ADMIN_KEY: "admin",
  KAKAO_APP_ID: "1",
  AUTH_IP_PER_MINUTE: "1000",
};
const NUMBER = "010-1234-5678";
const CALL = { targetName: "라 파스타", phoneNumber: "02-1234-5678", goal: "영업시간 문의", requesterName: "김민수" };

/** A sender that draws real codes, so a test reads each one from the message it would have sent. */
class Inbox implements PhoneCodeSender {
  readonly name = "inbox";
  readonly messages: { to: string; text: string }[] = [];
  fail = false;
  async send(to: string, text: string): Promise<void> {
    if (this.fail) throw new Error("vendor down");
    this.messages.push({ to, text });
  }
  get lastCode(): string {
    return /\d{6}/.exec(this.messages.at(-1)!.text)![0];
  }
}

let dir: string;
let clock: Clock;
const closers: (() => Promise<void>)[] = [];
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), "accounts-phone-"));
  clock = new Clock();
});
afterEach(async () => {
  for (const close of closers.splice(0)) await close();
  rmSync(dir, { recursive: true, force: true });
});

type Body = Record<string, unknown> & { accessToken: string; next: string[]; account: Record<string, unknown>; error?: string };

async function serve({ env = {}, sender = new Inbox() as PhoneCodeSender | null, log = quietLog }: { env?: Record<string, string>; sender?: PhoneCodeSender | null; log?: Logger } = {}) {
  const config = loadConfig({ ...ENV, DATA_FILE: join(dir, "tasks.json"), ...env });
  const storage = await openAccountsStorage(config, { logger: quietLog, nodeVersion: "24.24.0", clock: () => new Date(clock.ms) });
  const { fetch } = pretendFetch();
  const auth = await createAccountsAuth(config, storage.accounts, {
    logger: log,
    fetch,
    clock: clock.now,
    phoneStore: { phones: storage.phones, usage: storage.usage },
    ...(sender && { phoneSender: sender }),
  });
  const container = createContainer(config, storage.tasks, quietLog, storage.routines, undefined, { runStore: storage.runs }, {
    quota: storage.quota,
    auth,
    erased: storage.erased,
    eraser: storage,
  });
  const app = await buildApp({ ...appDeps(config, container), logger: false });
  closers.push(async () => {
    await container.withdrawals?.idle();
    container.runs?.stop();
    container.calls.beginShutdown();
    await container.calls.terminateActiveCalls({ deadlineMs: 100 });
    await app.close();
    await storage.finalFlush();
    storage.close();
  });
  const call = async (method: "GET" | "POST", url: string, token?: string, body?: object, ip?: string) => {
    const res = await app.inject({ method, url, headers: token ? { authorization: `Bearer ${token}` } : {}, ...(body && { payload: body }), ...(ip && { remoteAddress: ip }) });
    return { status: res.statusCode, headers: res.headers, body: (res.body ? res.json() : {}) as Body };
  };
  const login = async (sub: string) => {
    const challenge = (await call("POST", "/v1/auth/challenge", undefined, { provider: "kakao" })).body;
    const token = await idToken(clock, { sub, nonce: String(challenge.nonce) });
    const res = await call("POST", "/v1/auth/login", undefined, { provider: "kakao", challengeId: challenge.challengeId, idToken: token });
    expect(res.status).toBe(200);
    return res.body;
  };
  const enter = async (sub: string) => {
    const tokens = await login(sub);
    expect((await call("POST", "/v1/account/consents", tokens.accessToken, CONSENT)).status).toBe(200);
    return tokens.accessToken;
  };
  const start = (token: string, phoneNumber = NUMBER, ip?: string) => call("POST", "/v1/account/phone/start", token, { phoneNumber }, ip);
  const verify = (token: string, code: string) => call("POST", "/v1/account/phone/verify", token, { code });
  return { app, auth, storage, container, call, login, enter, start, verify, sender: sender as Inbox };
}

describe("the steps and the account view (AC-021 h, AC-022)", () => {
  it("a server that sends codes says so, asks for the number after consent, and shows it masked once confirmed", async () => {
    const s = await serve();
    const first = await s.login("a");
    expect(first.next).toEqual(["consent", "phone", "name"]);
    expect(first.account).toMatchObject({ phoneVerification: true });
    expect(first.account).not.toHaveProperty("phone");
    await s.call("POST", "/v1/account/consents", first.accessToken, CONSENT);
    expect((await s.call("GET", "/v1/account", first.accessToken)).body.next).toEqual(["phone", "name"]);
    // The routes need consent like every other (REQ-004).
    const fresh = await s.login("b");
    expect((await s.start(fresh.accessToken)).body.error).toBe("consent_required");

    const sent = await s.start(first.accessToken);
    expect(sent.status).toBe(200);
    expect(sent.headers["cache-control"]).toBe("no-store");
    expect(Date.parse(String(sent.body.expiresAt)) - clock.ms).toBe(3 * 60_000);
    expect(s.sender.messages.map((m) => m.to)).toEqual(["+821012345678"]);
    const done = await s.verify(first.accessToken, s.sender.lastCode);
    expect(done.status).toBe(200);
    expect(done.body).toMatchObject({ phoneVerification: true, phone: "010-****-5678", next: ["name"] });
    expect((await s.call("GET", "/v1/account", first.accessToken)).body.phone).toBe("010-****-5678");
  });

  it("a server without a sender confirms no numbers: no step, no number line, no routes (AC-021 g)", async () => {
    const s = await serve({ sender: null });
    const tokens = await s.login("a");
    expect(tokens.next).toEqual(["consent", "name"]);
    expect(tokens.account).toMatchObject({ phoneVerification: false });
    await s.call("POST", "/v1/account/consents", tokens.accessToken, CONSENT);
    expect((await s.start(tokens.accessToken)).status).toBe(404);
  });

  it("FAKE_SMS sends nothing and takes 000000, and the start warns about it", async () => {
    const env = { FAKE_LOGIN: "true", KAKAO_NATIVE_APP_KEY: "", KAKAO_REST_API_KEY: "", KAKAO_ADMIN_KEY: "", KAKAO_APP_ID: "", FAKE_SMS: "true" };
    expect(startWarnings(loadConfig({ ...ENV, ...env }))).toContain("FAKE_SMS is on: every phone code is 000000 and no message is sent. Practice only.");
    const fake = new FakePhoneCodeSender();
    const s = await serve({ env, sender: fake });
    const challenge = (await s.call("POST", "/v1/auth/challenge", undefined, { provider: "fake", practiceUser: "a" })).body;
    const tokens = (await s.call("POST", "/v1/auth/login", undefined, { provider: "fake", challengeId: challenge.challengeId, idToken: challenge.idToken })).body;
    await s.call("POST", "/v1/account/consents", tokens.accessToken, CONSENT);
    expect((await s.start(tokens.accessToken)).status).toBe(200);
    expect((await s.verify(tokens.accessToken, "000000")).body.phone).toBe("010-****-5678");
  });

  it("only Korean mobile numbers are taken; a code is six digits", async () => {
    const s = await serve();
    const token = await s.enter("a");
    for (const number of ["02-1234-5678", "+1 415 555 0100", "112", "0101234"]) {
      expect((await s.start(token, number)).body.error, number).toBe("invalid_phone");
    }
    expect(s.sender.messages).toEqual([]);
    expect((await s.verify(token, "12345")).status).toBe(400);
  });
});

describe("codes (AC-015 a, b)", () => {
  it("is right within 3 minutes; 3 minutes and 1 second later it fails", async () => {
    const s = await serve();
    const token = await s.enter("a");
    await s.start(token);
    clock.forward(3 * 60_000 + 1_000);
    expect((await s.verify(token, s.sender.lastCode)).body.error).toBe("code_expired");
    expect((await s.call("GET", "/v1/account", token)).body).not.toHaveProperty("phone");
  });

  it("five wrong tries throw the code away; the right one after them fails", async () => {
    const s = await serve();
    const token = await s.enter("a");
    await s.start(token);
    const right = s.sender.lastCode;
    const wrong = right === "000001" ? "000002" : "000001";
    for (let i = 0; i < 5; i++) expect((await s.verify(token, wrong)).body.error).toBe("code_mismatch");
    expect((await s.verify(token, right)).body.error).toBe("code_expired");
  });

  it("four wrong tries leave the right one working", async () => {
    const s = await serve();
    const token = await s.enter("a");
    await s.start(token);
    const right = s.sender.lastCode;
    const wrong = right === "000001" ? "000002" : "000001";
    for (let i = 0; i < 4; i++) await s.verify(token, wrong);
    expect((await s.verify(token, right)).status).toBe(200);
  });

  it("a new code makes the earlier one useless", async () => {
    const s = await serve();
    const token = await s.enter("a");
    await s.start(token);
    const earlier = s.sender.lastCode;
    clock.forward(61_000);
    await s.start(token);
    const later = s.sender.lastCode;
    if (earlier !== later) expect((await s.verify(token, earlier)).body.error).toBe("code_mismatch");
    expect((await s.verify(token, later)).status).toBe(200);
  });

  it("a code is the user's own: another account cannot use it", async () => {
    const s = await serve();
    const a = await s.enter("a");
    const b = await s.enter("b");
    await s.start(a);
    expect((await s.verify(b, s.sender.lastCode)).body.error).toBe("code_expired");
  });

  it("a code that could not be sent is not kept, and says so without the number", async () => {
    const s = await serve();
    const token = await s.enter("a");
    s.sender.fail = true;
    const res = await s.start(token);
    expect([res.status, res.body.error]).toEqual([502, "sms_failed"]);
    expect(JSON.stringify(res.body)).not.toContain("5678");
    expect(s.storage.phones.code((await s.call("GET", "/v1/account", token)).body.id as string)).toBeUndefined();
  });
});

describe("one number, one owner (AC-015 c)", () => {
  it("B confirms A's number: B has it, A has none, A's records stay A's and B sees none of them", async () => {
    const s = await serve();
    const a = await s.enter("a");
    const b = await s.enter("b");
    await s.start(a);
    await s.verify(a, s.sender.lastCode);
    const task = await s.call("POST", "/v1/tasks", a, CALL);
    expect(task.status).toBe(201);
    clock.forward(61_000);
    await s.start(b);
    expect((await s.verify(b, s.sender.lastCode)).body.phone).toBe("010-****-5678");
    expect((await s.call("GET", "/v1/account", a)).body).not.toHaveProperty("phone");
    expect((await s.call("GET", "/v1/account", a)).body.next).toContain("phone");
    const listA = (await s.call("GET", "/v1/tasks", a)).body as unknown as { tasks: { id: string }[] };
    const listB = (await s.call("GET", "/v1/tasks", b)).body as unknown as { tasks: { id: string }[] };
    expect(listA.tasks.map((t) => t.id)).toEqual([task.body.id]);
    expect(listB.tasks).toEqual([]);
  });
});

describe("limits on sending (AC-015 d, AC-025 d)", () => {
  it("a number gets one message a minute and five a day; over that it is 429 and nothing is sent", async () => {
    const s = await serve();
    const tokens = await Promise.all(["a", "b", "c"].map((sub) => s.enter(sub)));
    expect((await s.start(tokens[0]!)).status).toBe(200);
    const again = await s.start(tokens[1]!);
    expect([again.status, again.body.error]).toEqual([429, "too_many_requests"]);
    expect(Number(again.headers["retry-after"])).toBeGreaterThan(0);
    for (let i = 1; i < SMS_LIMITS.perNumber; i++) {
      clock.forward(61_000);
      expect((await s.start(tokens[i % 3]!)).status).toBe(200);
    }
    clock.forward(61_000);
    expect((await s.start(tokens[2]!)).status).toBe(429);
    expect(s.sender.messages).toHaveLength(SMS_LIMITS.perNumber);
  });

  it("an account gets five a day whatever the numbers", async () => {
    const s = await serve();
    const token = await s.enter("a");
    for (let i = 0; i < SMS_LIMITS.perAccount; i++) expect((await s.start(token, `010-0000-000${i}`)).status).toBe(200);
    expect((await s.start(token, "010-0000-0009")).status).toBe(429);
    expect(s.sender.messages).toHaveLength(SMS_LIMITS.perAccount);
  });

  it("an address gets a hundred a day; another address still can", async () => {
    const s = await serve();
    let sent = 0;
    for (let user = 0; sent < SMS_LIMITS.perIp; user++) {
      const token = await s.enter(`ip-user-${user}`);
      for (let i = 0; i < SMS_LIMITS.perAccount && sent < SMS_LIMITS.perIp; i++, sent++) {
        expect((await s.start(token, `010-1${String(user).padStart(3, "0")}-000${i}`, "203.0.113.7")).status).toBe(200);
      }
    }
    const next = await s.enter("ip-user-last");
    expect((await s.start(next, "010-9000-0001", "203.0.113.7")).status).toBe(429);
    expect((await s.start(next, "010-9000-0001", "203.0.113.8")).status).toBe(200);
  });

  it("the server stops at 500 a day", async () => {
    const s = await serve();
    const token = await s.enter("a");
    s.storage.usage.today().add(SERVER_SUBJECT, "sms", SMS_LIMITS.server);
    expect((await s.start(token)).status).toBe(429);
    expect(s.sender.messages).toEqual([]);
  });

  it("leaving and joining again keeps the number's count of today", async () => {
    const s = await serve();
    const a = await s.enter("a");
    for (let i = 0; i < SMS_LIMITS.perNumber; i++) {
      expect((await s.start(a)).status).toBe(200);
      clock.forward(61_000);
    }
    expect((await s.call("POST", "/v1/account/withdraw", a, { confirm: true, hangUp: false })).status).toBe(200);
    await s.container.withdrawals?.idle();
    const again = await s.enter("a");
    expect((await s.start(again)).status).toBe(429);
    // The account's own count came back with it too.
    expect((await s.start(again, "010-7777-6666")).status).toBe(429);
  });
});

describe("PR④ review", () => {
  it("S1: a number confirmed with the practice codes does not count where codes go through the vendor", async () => {
    const practice = await serve({ sender: new FakePhoneCodeSender() });
    const token = await practice.enter("a");
    await practice.start(token);
    expect((await practice.verify(token, "000000")).body.phone).toBe("010-****-5678");
    const id = (await practice.call("GET", "/v1/account", token)).body.id as string;
    expect(practice.auth.phones?.verified(id)?.number).toBe("+821012345678");
    for (const close of closers.splice(0)) await close();

    // The same database behind a server whose codes go through the vendor.
    const vendor = await serve();
    expect(vendor.auth.phones?.verified(id)).toBeUndefined();
    const view = (await vendor.call("GET", "/v1/account", await vendor.enter("a"))).body;
    expect(view).not.toHaveProperty("phone");
    expect(view.next).toContain("phone");
  });

  it("Nit2: a send that fails late does not throw away a code sent after it", async () => {
    const inbox = new Inbox();
    let release!: () => void;
    let sends = 0;
    const slow: PhoneCodeSender = {
      name: "inbox",
      send: async (to, text) => {
        if (sends++ === 0) {
          await new Promise<void>((resolve) => (release = resolve));
          throw new Error("vendor down");
        }
        await inbox.send(to, text);
      },
    };
    const s = await serve({ sender: slow });
    const token = await s.enter("a");
    const first = s.start(token, "010-1111-2222");
    await new Promise((resolve) => setTimeout(resolve, 20));
    expect((await s.start(token, "010-3333-4444")).status).toBe(200);
    release();
    expect((await first).status).toBe(502);
    expect((await s.verify(token, inbox.lastCode)).status).toBe(200);
  });

  it("Nit3: a confirmed code is gone at once", async () => {
    const s = await serve();
    const token = await s.enter("a");
    await s.start(token);
    await s.verify(token, s.sender.lastCode);
    const id = (await s.call("GET", "/v1/account", token)).body.id as string;
    expect(s.storage.phones.code(id)).toBeUndefined();
  });
});

describe("the log (AC-025 a)", () => {
  it("holds no number, in any spelling, and no code across sending, a wrong try, a failure and confirming", async () => {
    const lines: string[] = [];
    const stream = new Writable({ write: (chunk, _encoding, done) => void (lines.push(String(chunk)), done()) });
    const log = pino({ level: "debug" }, stream) as unknown as Logger;
    const s = await serve({ log });
    const token = await s.enter("a");
    await s.start(token);
    const code = s.sender.lastCode;
    await s.verify(token, code === "000001" ? "000002" : "000001");
    await s.verify(token, code);
    s.sender.fail = true;
    clock.forward(61_000);
    await s.start(token, "010-2222-3333");
    // The 80% line: names counts only.
    s.storage.usage.today().add(SERVER_SUBJECT, "sms", 400);
    s.sender.fail = false;
    clock.forward(61_000);
    await s.start(token, "010-4444-5555");
    const text = lines.join("");
    expect(text).toContain("A phone code could not be sent");
    expect(text).toContain("80%");
    for (const secret of ["01012345678", "1012345678", "+821012345678", "5678", "2222", "3333", "4444", "5555", code, s.sender.lastCode]) {
      expect(text, secret).not.toContain(secret);
    }
  });
});
