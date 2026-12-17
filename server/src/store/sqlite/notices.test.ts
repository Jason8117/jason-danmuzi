import { randomUUID } from "node:crypto";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import Fastify from "fastify";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { registerNoticeRoutes } from "../../http/noticeRoutes.js";
import { Clock, DAY, idToken, signed, strangerKey } from "./__fixtures__/accountsHarness.js";
import { CALL, openServer, type Server, type ServerOptions } from "./__fixtures__/withdrawalHarness.js";

// SPEC-AUTH-001 REQ-018 and design.md §7.2 (AC-018 c e h i j): Apple's server notices and Kakao's account state
// webhook, signed with the pretend providers' key. Nothing leaves the process.

let dir: string;
let clock: Clock;
const servers: Server[] = [];
const open = async (options: ServerOptions = {}) => {
  const s = await openServer(dir, clock, options);
  servers.push(s);
  return s;
};
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), "notices-"));
  clock = new Clock();
});
afterEach(async () => {
  for (const s of servers.splice(0)) await s.close();
  rmSync(dir, { recursive: true, force: true });
});

const sec = (ms: number) => Math.floor(ms / 1000);
const UNLINKED = "https://schemas.openid.net/secevent/oauth/event-type/user-unlinked";

interface AppleOptions {
  sub: string;
  type?: string;
  eventMs?: number;
  /** Apple's example gives seconds; milliseconds are told apart by their size. */
  inSeconds?: boolean;
  jti?: string;
  aud?: string;
  key?: CryptoKey;
  eventsAsObject?: boolean;
}
const appleNotice = ({ sub, type = "consent-revoked", eventMs = clock.ms, inSeconds = false, jti = randomUUID(), aud = "com.example.app", key, eventsAsObject = false }: AppleOptions) => {
  const events = { type, sub, event_time: inSeconds ? sec(eventMs) : eventMs };
  return signed({ iss: "https://appleid.apple.com", aud, iat: sec(clock.ms), jti, events: eventsAsObject ? events : JSON.stringify(events) }, key ? { key } : {});
};

interface KakaoOptions {
  sub: string;
  reason?: string;
  toeMs?: number;
  jti?: string;
  aud?: string;
  appId?: string;
  event?: string;
  key?: CryptoKey;
}
const kakaoNotice = ({ sub, reason = "UNLINK_FROM_APPS", toeMs = clock.ms, jti = randomUUID(), aud = "kakao-rest", appId = "4321", event = UNLINKED, key }: KakaoOptions) =>
  signed({ iss: "https://kauth.kakao.com", aud, iat: sec(clock.ms), jti, toe: toeMs, sub, app_id: appId, events: { [event]: { subject: { sub }, reason } } }, key ? { key } : {});

/** Gone: no account, login or identity of `userId` is left. */
const gone = (s: Server, userId: string) => s.count("accounts") === 0 || s.rows("SELECT id FROM accounts WHERE id = ?", userId).length === 0;

describe("only a genuine notice counts, and each one once (AC-018 c)", () => {
  it("a wrong signature, audience or app id changes nothing; a right one starts the withdrawal", async () => {
    const s = await open();
    const a = await s.enter({ sub: "kakao-a" });
    const apple = await s.enter({ provider: "apple", sub: "apple-a" });
    clock.forward(60_000);
    const refused = [
      ["kakao", await kakaoNotice({ sub: "kakao-a", key: strangerKey })],
      ["kakao", await kakaoNotice({ sub: "kakao-a", aud: "another-app" })],
      ["kakao", await kakaoNotice({ sub: "kakao-a", appId: "9999" })],
      ["kakao", "not.a.token"],
      ["apple", await appleNotice({ sub: "apple-a", key: strangerKey })],
      ["apple", await appleNotice({ sub: "apple-a", aud: "com.example.other" })],
    ] as const;
    for (const [provider, raw] of refused) await expect(s.withdrawals.receive(provider, raw), `${provider} ${raw.slice(-12)}`).rejects.toThrow(/notice/i);
    expect([s.count("withdrawals"), s.count("provider_events")]).toEqual([0, 0]);
    await s.withdrawals.receive("kakao", await kakaoNotice({ sub: "kakao-a" }));
    await s.withdrawals.receive("apple", await appleNotice({ sub: "apple-a", type: "account-delete" }));
    await s.withdrawals.idle();
    expect([gone(s, a.account.id), gone(s, apple.account.id)]).toEqual([true, true]);
  });

  it("the same jti twice is handled once, also after the person joined again", async () => {
    const s = await open();
    await s.enter({ sub: "kakao-a" });
    clock.forward(60_000);
    const jti = randomUUID();
    await s.withdrawals.receive("kakao", await kakaoNotice({ sub: "kakao-a", jti }));
    await s.withdrawals.idle();
    clock.forward(60_000);
    const again = await s.enter({ sub: "kakao-a" });
    clock.forward(60_000);
    await s.withdrawals.receive("kakao", await kakaoNotice({ sub: "kakao-a", jti }));
    await s.withdrawals.idle();
    expect(gone(s, again.account.id)).toBe(false);
    expect(s.count("provider_events")).toBe(1);
  });

  it("a notice of nobody we know, or of another kind, keeps only its jti and is a success", async () => {
    const s = await open();
    const a = await s.enter({ sub: "kakao-a" });
    clock.forward(60_000);
    await s.withdrawals.receive("kakao", await kakaoNotice({ sub: "kakao-stranger" }));
    await s.withdrawals.receive("kakao", await kakaoNotice({ sub: "kakao-a", event: "https://schemas.openid.net/secevent/oauth/event-type/user-linked" }));
    await s.withdrawals.receive("apple", await appleNotice({ sub: "apple-nobody", type: "email-disabled" }));
    await s.withdrawals.idle();
    expect(gone(s, a.account.id)).toBe(false);
    expect([s.count("provider_events"), s.count("withdrawals")]).toEqual([3, 0]);
  });

  it("Apple's events may come as a string or an object, and its time in seconds or milliseconds", async () => {
    const s = await open();
    const one = await s.enter({ provider: "apple", sub: "apple-1" });
    const two = await s.enter({ provider: "apple", sub: "apple-2" });
    clock.forward(60_000);
    await s.withdrawals.receive("apple", await appleNotice({ sub: "apple-1", inSeconds: true }));
    await s.withdrawals.receive("apple", await appleNotice({ sub: "apple-2", eventsAsObject: true }));
    await s.withdrawals.idle();
    expect([gone(s, one.account.id), gone(s, two.account.id)]).toEqual([true, true]);
  });
});

describe("a notice older than the last login is not acted on (AC-018 e)", () => {
  it("after a withdrawal and a new join, a notice from before the join keeps the new account; one from after removes it", async () => {
    const s = await open();
    const a = await s.enter({ sub: "kakao-a" });
    await s.withdrawals.withdraw(a.account.id, { hangUp: false });
    await s.withdrawals.idle();
    const before = clock.ms;
    clock.forward(60_000);
    const again = await s.enter({ sub: "kakao-a" });
    await s.withdrawals.receive("kakao", await kakaoNotice({ sub: "kakao-a", toeMs: before }));
    await s.withdrawals.idle();
    expect(gone(s, again.account.id)).toBe(false);
    clock.forward(60_000);
    await s.withdrawals.receive("kakao", await kakaoNotice({ sub: "kakao-a" }));
    await s.withdrawals.idle();
    expect(gone(s, again.account.id)).toBe(true);
  });

  it("two logins handled out of order keep the later iat; Kakao's own unlink (UNLINK_FROM_SERVICE) is ignored", async () => {
    const s = await open();
    const first = await s.auth.accounts.challenge("kakao");
    const early = await idToken(clock, { sub: "kakao-a", nonce: first.nonce });
    const earlyMs = clock.ms;
    clock.forward(120_000);
    const late = await s.login({ sub: "kakao-a" });
    await s.auth.accounts.consent(late.account.id, { termsVersion: "1", privacyVersion: "1" });
    await s.auth.accounts.login({ provider: "kakao", challengeId: first.challengeId, idToken: early });
    expect(s.rows("SELECT last_iat FROM identities")).toEqual([{ last_iat: sec(clock.ms) }]);
    await s.withdrawals.receive("kakao", await kakaoNotice({ sub: "kakao-a", toeMs: earlyMs + 60_000 }));
    clock.forward(60_000);
    await s.withdrawals.receive("kakao", await kakaoNotice({ sub: "kakao-a", reason: "UNLINK_FROM_SERVICE" }));
    await s.withdrawals.idle();
    expect(gone(s, late.account.id)).toBe(false);
  });
});

// PR②c review N-7: Kakao's member numbers are numbers; a SET may carry one unquoted.
describe("Kakao's member number as a JSON number", () => {
  it("is read like the same number in a string", async () => {
    const s = await open();
    const a = await s.enter({ sub: "4100000001" });
    clock.forward(60_000);
    await s.withdrawals.receive("kakao", await kakaoNotice({ sub: 4100000001 as unknown as string }));
    await s.withdrawals.idle();
    expect(s.findAnywhere(a.account.id)).toEqual([]);
  });

  it("a number that is not a safe whole number is no member number", async () => {
    const s = await open();
    const a = await s.enter({ sub: "4100000001" });
    clock.forward(60_000);
    await s.withdrawals.receive("kakao", await kakaoNotice({ sub: 4100000001.5 as unknown as string }));
    await s.withdrawals.receive("kakao", await kakaoNotice({ sub: 2 ** 53 as unknown as string }));
    await s.withdrawals.idle();
    expect(s.count("withdrawals")).toBe(0);
    expect(await s.auth.accounts.view(a.account.id)).toMatchObject({ id: a.account.id });
  });
});

// SPEC-AUTH-001 0.2.2 REQ-018 (AC-018 k): the provider that sent the notice has cut the link already; it is not called,
// and its value goes at once.
describe("a withdrawal a notice started does not call that provider (AC-018 k)", () => {
  const APPLE_TOKEN = () => Response.json({ refresh_token: "apple-refresh-1", id_token: "x.eyJzdWIiOiJhcHBsZS0xIn0.x" });
  /** The provider values of every withdrawal row when step 6 begins. */
  const atSix = (seen: unknown[][]) => ({
    hooks: { beforeStep: async (step: number) => void (step === 6 && seen.push(servers.at(-1)!.rows("SELECT revoke_sub, revoke_token FROM withdrawals"))) },
  });

  it.each([
    { name: "Kakao's unlink", provider: "kakao" as const, sub: "kakao-a" },
    { name: "Apple's account-delete", provider: "apple" as const, sub: "apple-1", type: "account-delete" },
    { name: "Apple's consent-revoked", provider: "apple" as const, sub: "apple-1", type: "consent-revoked" },
  ])("$name: no unlink or revoke, no value kept, nothing tried again", async ({ provider, sub, type }) => {
    const seen: unknown[][] = [];
    const s = await open(atSix(seen));
    s.net.token = APPLE_TOKEN;
    const a = await s.enter(provider === "apple" ? { provider, sub, code: "code-1" } : { sub });
    clock.forward(60_000);
    const raw = provider === "apple" ? await appleNotice({ sub, type: type! }) : await kakaoNotice({ sub });
    await s.withdrawals.receive(provider, raw);
    // Right after step 2 the row holds no value of that provider.
    expect(s.rows("SELECT revoke_sub, revoke_token FROM withdrawals")).toEqual([{ revoke_sub: null, revoke_token: null }]);
    await s.withdrawals.idle();
    expect(seen).toEqual([[{ revoke_sub: null, revoke_token: null }]]);
    expect(gone(s, a.account.id)).toBe(true);
    expect(s.count("withdrawals")).toBe(0);
    expect(s.count("provider_revocations")).toBe(0);
    expect(s.findAnywhere(sub).filter((name) => !name.startsWith("kolbi.db"))).toEqual([]);
    expect(s.findAnywhere("apple-refresh-1").filter((name) => !name.startsWith("kolbi.db"))).toEqual([]);
    for (const days of [1, 8]) {
      clock.forward(days * DAY);
      await s.withdrawals.tick();
    }
    expect(s.net.revocations).toEqual([]);
  });

  it("the same accounts withdrawn in the app, or swept without consent, are told once (AC-018 a)", async () => {
    const s = await open();
    s.net.token = APPLE_TOKEN;
    const kakao = await s.enter({ sub: "kakao-a" });
    const apple = await s.enter({ provider: "apple", sub: "apple-1", code: "code-1" });
    await s.withdrawals.withdraw(kakao.account.id, { hangUp: false });
    await s.withdrawals.withdraw(apple.account.id, { hangUp: false });
    await s.withdrawals.idle();
    const urls = () => s.net.revocations.map((call) => call.url).sort();
    expect(urls()).toEqual(["https://appleid.apple.com/auth/revoke", "https://kapi.kakao.com/v1/user/unlink"]);

    s.net.revocations.length = 0;
    await s.login({ sub: "kakao-b" });
    s.net.token = () => Response.json({ refresh_token: "apple-refresh-2", id_token: `x.${Buffer.from('{"sub":"apple-2"}').toString("base64url")}.x` });
    await s.login({ provider: "apple", sub: "apple-2", code: "code-2" });
    clock.forward(24 * 60 * 60_000);
    await s.withdrawals.sweepUnconsented();
    await s.withdrawals.idle();
    expect(urls()).toEqual(["https://appleid.apple.com/auth/revoke", "https://kapi.kakao.com/v1/user/unlink"]);
  });
});

describe("Kakao's reasons (AC-018 j, OD-9 A)", () => {
  it.each(["ACCOUNT_DELETE", "FORCED_ACCOUNT_DELETE", "UNLINK_FROM_APPS"])("%s starts the withdrawal, a live call is hung up", async (reason) => {
    const s = await open();
    const a = await s.enter({ sub: "kakao-a" });
    const task = s.calls.create(a.account.id, CALL);
    await new Promise((resolve) => setTimeout(resolve, 20));
    await s.calls.approvePlan(a.account.id, task.id).catch(() => undefined);
    clock.forward(60_000);
    await s.withdrawals.receive("kakao", await kakaoNotice({ sub: "kakao-a", reason }));
    await s.withdrawals.idle();
    expect(gone(s, a.account.id)).toBe(true);
    expect(s.calls.hasLiveCall(a.account.id)).toBe(false);
  });
});

describe("our own Apple revocation (AC-018 h)", () => {
  const withRevocation = async (s: Server) => {
    s.net.token = () => Response.json({ refresh_token: "apple-refresh-1", id_token: "x.eyJzdWIiOiJhcHBsZS0xIn0.x" });
    const first = await s.enter({ provider: "apple", sub: "apple-1", code: "code-1" });
    await s.withdrawals.withdraw(first.account.id, { hangUp: false });
    await s.withdrawals.idle();
    expect(s.net.revocations).toHaveLength(1);
    const [row] = s.rows("SELECT started_at AS startedAt, ended_at AS endedAt FROM provider_revocations") as { startedAt: number; endedAt: number }[];
    clock.forward(30_000);
    const again = await s.enter({ provider: "apple", sub: "apple-1" });
    return { row: row!, again };
  };

  it("consent-revoked from the call up to a minute after the answer is ignored, also when it comes three hours late", async () => {
    const s = await open();
    const { row, again } = await withRevocation(s);
    clock.forward(3 * 60 * 60_000);
    await s.withdrawals.receive("apple", await appleNotice({ sub: "apple-1", eventMs: row.endedAt + 59_000 }));
    await s.withdrawals.receive("apple", await appleNotice({ sub: "apple-1", eventMs: row.startedAt, inSeconds: true }));
    await s.withdrawals.idle();
    expect(gone(s, again.account.id)).toBe(false);
  });

  it("one a minute and a second after the answer, later than the new login, removes the new account", async () => {
    const s = await open();
    const { row, again } = await withRevocation(s);
    await s.withdrawals.receive("apple", await appleNotice({ sub: "apple-1", eventMs: row.endedAt + 61_000 }));
    await s.withdrawals.idle();
    expect(gone(s, again.account.id)).toBe(true);
  });

  it("the times of the last try count; a day after it the row is gone", async () => {
    const s = await open();
    s.net.revoke = () => new Response("", { status: 503 });
    s.net.token = () => Response.json({ refresh_token: "apple-refresh-1", id_token: "x.eyJzdWIiOiJhcHBsZS0xIn0.x" });
    const first = await s.enter({ provider: "apple", sub: "apple-1", code: "code-1" });
    await s.withdrawals.withdraw(first.account.id, { hangUp: false });
    await s.withdrawals.idle();
    s.net.revoke = () => new Response("", { status: 200 });
    clock.forward(10 * 60_000);
    await s.withdrawals.tick();
    expect(s.net.revocations).toHaveLength(2);
    expect(s.rows("SELECT started_at FROM provider_revocations")).toEqual([{ started_at: clock.ms }]);
    clock.forward(DAY + 1);
    await s.withdrawals.tick();
    expect(s.count("provider_revocations")).toBe(0);
  });
});

describe("the answer comes after the store (AC-018 i)", () => {
  const app = async (s: Server) => {
    const server = Fastify();
    registerNoticeRoutes(server, s.withdrawals);
    await server.ready();
    return server;
  };
  const toKakao = (server: Awaited<ReturnType<typeof app>>, body: string) =>
    server.inject({ method: "POST", url: "/webhooks/kakao/account", headers: { "content-type": "application/secevent+jwt" }, payload: body });
  const toApple = (server: Awaited<ReturnType<typeof app>>, payload: unknown) => server.inject({ method: "POST", url: "/webhooks/apple", payload });

  it("Kakao gets 202 for a stored notice and 400 for a false one; Apple 200 and 400", async () => {
    const s = await open();
    const a = await s.enter({ sub: "kakao-a" });
    const apple = await s.enter({ provider: "apple", sub: "apple-a" });
    clock.forward(60_000);
    const server = await app(s);
    expect((await toKakao(server, await kakaoNotice({ sub: "kakao-a", key: strangerKey }))).statusCode).toBe(400);
    expect((await toKakao(server, await kakaoNotice({ sub: "kakao-a" }))).statusCode).toBe(202);
    expect((await toApple(server, { payload: await appleNotice({ sub: "apple-a", aud: "other" }) })).statusCode).toBe(400);
    expect((await toApple(server, { nothing: true })).statusCode).toBe(400);
    expect((await toApple(server, { payload: await appleNotice({ sub: "apple-a" }) })).statusCode).toBe(200);
    await s.withdrawals.idle();
    expect([gone(s, a.account.id), gone(s, apple.account.id), s.count("provider_events")]).toEqual([true, true, 2]);
    await server.close();
  });

  it("a notice that could not be stored is not a success; sent again it is handled", async () => {
    const s = await open();
    const a = await s.enter({ sub: "kakao-a" });
    clock.forward(60_000);
    const server = await app(s);
    const notice = await kakaoNotice({ sub: "kakao-a" });
    s.db.exec("CREATE TRIGGER refuse BEFORE INSERT ON provider_events BEGIN SELECT RAISE(ABORT, 'no'); END");
    expect((await toKakao(server, notice)).statusCode).toBe(500);
    expect([s.count("withdrawals"), s.auth.state.closing.size]).toEqual([0, 0]);
    s.db.exec("DROP TRIGGER refuse");
    expect((await toKakao(server, notice)).statusCode).toBe(202);
    await s.withdrawals.idle();
    expect(gone(s, a.account.id)).toBe(true);
    await server.close();
  });

  it("stopped right after the answer, the next start erases everything", async () => {
    let stop = () => undefined as void;
    const s0 = await open({ hooks: { beforeStep: async (step) => (step === 3 ? stop() : undefined) } });
    const a = await s0.enter({ sub: "kakao-a" });
    clock.forward(60_000);
    const server = await app(s0);
    stop = () => s0.crash();
    expect((await toKakao(server, await kakaoNotice({ sub: "kakao-a" }))).statusCode).toBe(202);
    await server.close();
    const s = await open();
    expect(s.count("withdrawals")).toBe(1);
    await s.withdrawals.resume();
    await s.withdrawals.idle();
    expect(s.findAnywhere(a.account.id)).toEqual([]);
  });

  it("a jti is kept 30 days", async () => {
    const s = await open();
    clock.forward(60_000);
    await s.withdrawals.receive("kakao", await kakaoNotice({ sub: "kakao-nobody" }));
    clock.forward(30 * DAY - 1_000);
    await s.withdrawals.tick();
    expect(s.count("provider_events")).toBe(1);
    clock.forward(2_000);
    await s.withdrawals.tick();
    expect(s.count("provider_events")).toBe(0);
  });
});

describe("what the store keeps of a provider (AC-018 d)", () => {
  it("no column for Kakao's or Google's access token, and no ID token as it came, for any provider", async () => {
    const s = await open();
    s.net.token = () => Response.json({ refresh_token: "apple-refresh-1", access_token: "apple-access-1", id_token: "x.eyJzdWIiOiJhcHBsZS0xIn0.x" });
    const raw: string[] = [];
    for (const [provider, sub] of [["kakao", "kakao-1"], ["google", "google-1"], ["apple", "apple-1"]] as const) {
      const { challengeId, nonce } = await s.auth.accounts.challenge(provider);
      const token = await idToken(clock, { provider, sub, nonce });
      raw.push(token, token.slice(0, token.lastIndexOf(".")), token.slice(token.lastIndexOf(".") + 1));
      await s.auth.accounts.login({ provider, challengeId, idToken: token, ...(provider === "apple" && { authorizationCode: "code-1" }) });
    }
    const columns = (s.rows("SELECT m.name AS t, p.name AS c FROM sqlite_master m, pragma_table_info(m.name) p WHERE m.type = 'table'") as { t: string; c: string }[]).map((row) => `${row.t}.${row.c}`);
    // Our own access token, as its hash and expiry; nothing of the providers' access tokens or ID tokens.
    expect(columns.filter((name) => /access/i.test(name))).toEqual(["token_pairs.access_hash", "token_pairs.access_expires_at"]);
    expect(columns.filter((name) => /access_token|^[a-z_]+\.id_token|idtoken/i.test(name))).toEqual([]);
    await s.storage.finalFlush();
    for (const needle of [...raw, "apple-access-1", "apple-refresh-1"]) expect(s.findAnywhere(needle), needle.slice(0, 16)).toEqual([]);
  });
});
