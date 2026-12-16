import { createHmac } from "node:crypto";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createLocalJWKSet, decodeProtectedHeader, jwtVerify } from "jose";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { providerTokenContext } from "../../auth/accounts.js";
import { createProviders, type ProviderSettings } from "../../auth/identity/providers.js";
import { remoteKeys } from "../../auth/identity/jwks.js";
import { unseal } from "../../auth/secrets.js";
import { applePublicKey, Clock, DAY, idToken, openAccounts, pretendFetch, type ProviderName, publicJwk, SETTINGS, strangerKey, type TokenOptions, VERSIONS } from "./__fixtures__/accountsHarness.js";

// SPEC-AUTH-001 REQ-003, REQ-004, design.md §3.1, §11 (AC-003, AC-004): who a login token makes you.

let dir: string;
let clock: Clock;
let s: Awaited<ReturnType<typeof openAccounts>>;
beforeEach(async () => {
  dir = mkdtempSync(join(tmpdir(), "login-"));
  clock = new Clock();
  s = await openAccounts(join(dir, "kolbi.db"), clock);
});
afterEach(() => {
  vi.useRealTimers();
  s.close();
  rmSync(dir, { recursive: true, force: true });
});

const INVALID = { statusCode: 401, code: "invalid_login", message: "The login could not be verified" };
const UNAVAILABLE = { statusCode: 503, code: "provider_unavailable" };
const PROVIDERS: ProviderName[] = ["kakao", "apple", "google"];
const seconds = () => Math.floor(clock.ms / 1000);
/** Sends this exact token with a new challenge. */
const send = async (token: string, provider: ProviderName = "kakao") =>
  s.accounts.login({ provider, challengeId: (await s.accounts.challenge(provider)).challengeId, idToken: token });

describe.each(PROVIDERS)("an ID token of %s (AC-003 a, b)", (provider) => {
  it("logs in", async () => {
    expect(await s.login({ provider })).toMatchObject({ account: { provider }, next: ["consent", "name"] });
    expect(s.count("accounts")).toBe(1);
  });

  const others = PROVIDERS.filter((name) => name !== provider);
  it.each<[string, () => TokenOptions]>([
    ["another signer's key", () => ({ key: strangerKey })],
    ["another issuer", () => ({ claims: { iss: "https://evil.example" } })],
    ["another app's audience", () => ({ claims: { aud: "another-app" } })],
    ["several audiences, ours among them", () => ({ claims: { aud: ["kakao-native", "com.example.app", "google-server", "another-app"] } })],
    ["no audience", () => ({ claims: { aud: undefined } })],
    ["an expiry in the past", () => ({ claims: { exp: seconds() - 1 } })],
    ["no expiry", () => ({ claims: { exp: undefined } })],
    ["an issue time eleven minutes ago", () => ({ claims: { iat: seconds() - 660 } })],
    ["an issue time in the future", () => ({ claims: { iat: seconds() + 120 } })],
    ["no issue time", () => ({ claims: { iat: undefined } })],
    ["no subject", () => ({ claims: { sub: undefined } })],
    ["an empty subject", () => ({ claims: { sub: "" } })],
    ...others.map((name): [string, () => TokenOptions] => [
      `the claims of ${name}`,
      () => ({ claims: { kakao: { iss: "https://kauth.kakao.com", aud: "kakao-native" }, apple: { iss: "https://appleid.apple.com", aud: "com.example.app" }, google: { iss: "accounts.google.com", aud: "google-server" } }[name] }),
    ]),
  ])("with %s is refused and makes no account", async (_name, options) => {
    await expect(s.login({ provider, ...options() })).rejects.toMatchObject(INVALID);
    expect(s.count("accounts")).toBe(0);
    expect(s.count("sessions")).toBe(0);
  });

  it("is refused when its algorithm is none or HS256 keyed with the public key, without asking for keys", async () => {
    const part = (value: object) => Buffer.from(JSON.stringify(value)).toString("base64url");
    const good = await idToken(clock, { provider, nonce: "n" });
    const body = good.split(".")[1]!;
    const hs = `${part({ alg: "HS256", kid: "k1" })}.${body}`;
    const hmac = createHmac("sha256", JSON.stringify(publicJwk)).update(hs).digest("base64url");
    for (const token of [`${part({ alg: "none" })}.${body}.`, `${part({ alg: "none", kid: "k1" })}.${body}.${good.split(".")[2]}`, `${hs}.${hmac}`, "not-a-token", "a.b.c", ""]) {
      await expect(send(token, provider)).rejects.toMatchObject(INVALID);
    }
    expect(s.net.requests).toEqual([]);
    expect(s.count("accounts")).toBe(0);
  });
});

it("ten minutes is the limit of the age, not eleven", async () => {
  expect((await s.login({ claims: { iat: seconds() - 600 } })).accessToken).toBeTruthy();
  await expect(s.login({ claims: { iat: seconds() - 601 } })).rejects.toMatchObject(INVALID);
});

it("a token may start to be valid up to a minute from now, and that minute does not lengthen its life", async () => {
  expect((await s.login({ claims: { nbf: seconds() + 60 } })).accessToken).toBeTruthy();
  await expect(s.login({ claims: { nbf: seconds() + 61 } })).rejects.toMatchObject(INVALID);
  await expect(s.login({ claims: { nbf: "soon" as never } })).rejects.toMatchObject(INVALID);
  for (const late of [0, 1, 59, 60]) await expect(s.login({ claims: { exp: seconds() - late } }), String(late)).rejects.toMatchObject(INVALID);
  expect((await s.login({ claims: { exp: seconds() + 1 } })).accessToken).toBeTruthy();
});

it("a subject may have 255 letters, not more", async () => {
  expect((await s.login({ sub: "s".repeat(255) })).accessToken).toBeTruthy();
  await expect(s.login({ sub: "s".repeat(256) })).rejects.toMatchObject(INVALID);
  expect(s.count("accounts")).toBe(1);
});

describe("nonce and challenge (AC-003 b, c)", () => {
  it.each(["kakao", "apple"] as const)("%s needs the nonce of this challenge", async (provider) => {
    for (const options of [{ nonce: "another" }, { claims: { nonce: undefined } }, { claims: { nonce: 5 } }]) {
      await expect(s.login({ provider, ...options } as TokenOptions)).rejects.toMatchObject(INVALID);
    }
    const other = await s.accounts.challenge(provider);
    await expect(s.login({ provider, nonce: other.nonce })).rejects.toMatchObject(INVALID);
  });

  it("works once, also after a failed try, for ten minutes, and for its own provider", async () => {
    const attempt = async (challengeId: string, nonce: string, provider = "kakao") =>
      s.accounts.login({ provider, challengeId, idToken: await idToken(clock, { provider: provider as ProviderName, nonce, sub: `p-${Math.random()}` }) });
    const used = await s.accounts.challenge("kakao");
    await attempt(used.challengeId, used.nonce);
    await expect(attempt(used.challengeId, used.nonce)).rejects.toMatchObject(INVALID);

    const failed = await s.accounts.challenge("kakao");
    await expect(attempt(failed.challengeId, "wrong")).rejects.toMatchObject(INVALID);
    await expect(attempt(failed.challengeId, failed.nonce)).rejects.toMatchObject(INVALID);

    const late = await s.accounts.challenge("kakao");
    clock.forward(10 * 60_000);
    await expect(attempt(late.challengeId, late.nonce)).rejects.toMatchObject(INVALID);

    const kakaos = await s.accounts.challenge("kakao");
    await expect(attempt(kakaos.challengeId, kakaos.nonce, "google")).rejects.toMatchObject(INVALID);
    await expect(attempt("made-up", "n")).rejects.toMatchObject(INVALID);
  });

  it("old challenges and used tokens are removed", async () => {
    await s.accounts.challenge("kakao");
    await s.login();
    expect([s.count("challenges"), s.count("used_id_tokens")]).toEqual([1, 1]);
    clock.forward(2 * 60 * 60_000);
    await s.accounts.challenge("kakao");
    expect([s.count("challenges"), s.count("used_id_tokens")]).toEqual([1, 0]);
  });
});

describe("an ID token works once (AC-003 c)", () => {
  it("also with another last letter of the signature, which the signature check alone lets through", async () => {
    const token = await idToken(clock, { provider: "google" });
    await send(token, "google");
    await expect(send(token, "google")).rejects.toMatchObject(INVALID);

    const letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
    const last = letters.indexOf(token.at(-1)!);
    const altered = token.slice(0, -1) + letters[last ^ 1];
    expect(altered).not.toBe(token);
    await expect(jwtVerify(altered, createLocalJWKSet({ keys: [publicJwk] }), { currentDate: new Date(clock.ms) })).resolves.toBeTruthy();
    await expect(send(altered, "google")).rejects.toMatchObject(INVALID);
    expect(s.count("sessions")).toBe(1);
  });

  it("two logins with one token at the same time make one login", async () => {
    const token = await idToken(clock, { provider: "google" });
    const results = await Promise.allSettled([send(token, "google"), send(token, "google")]);
    expect(results.map((result) => result.status).sort()).toEqual(["fulfilled", "rejected"]);
    expect(s.count("sessions")).toBe(1);
  });
});

describe("provider keys (AC-003 e)", () => {
  it.each<[string, () => Response | Promise<Response>]>([
    ["no connection", () => Promise.reject(new TypeError("fetch failed"))],
    ["an error answer", () => new Response("busy", { status: 503 })],
    ["something that is no key set", () => Response.json({ hello: "world" })],
    ["no JSON", () => new Response("<html>")],
    ["good keys with an error status", () => Response.json({ keys: [publicJwk] }, { status: 500 })],
    ["good keys with a status other than 200", () => Response.json({ keys: [publicJwk] }, { status: 203 })],
    ["an answer that is too large", () => Response.json({ keys: [publicJwk], padding: "x".repeat(1024 * 1024) })],
  ])("%s means 503 and no login", async (_name, keys) => {
    s.net.keys = keys;
    await expect(s.login()).rejects.toMatchObject(UNAVAILABLE);
    expect([s.count("accounts"), s.count("sessions")]).toEqual([0, 0]);
  });

  it.each<[string, () => Response | Promise<Response>]>([
    ["never answers", () => new Promise<Response>(() => undefined)],
    ["stops in the middle of the body", () => new Response(new ReadableStream({ start: (body) => body.enqueue(new TextEncoder().encode('{"keys":[')) }))],
  ])("a provider that %s is given up on", async (_name, answer) => {
    const { state, fetch } = pretendFetch();
    state.keys = answer;
    const keys = remoteKeys("https://kauth.kakao.com/.well-known/jwks.json", fetch, 30);
    await expect((async () => keys({ alg: "RS256", kid: "k1" }, { payload: "", signature: "" }))()).rejects.toMatchObject(UNAVAILABLE);
  });

  it("unknown key ids ask the provider again at most every 30 seconds", async () => {
    vi.useFakeTimers({ toFake: ["Date"], now: clock.ms });
    await s.login();
    const many = async () => {
      for (let n = 0; n < 5; n += 1) await expect(s.login({ kid: `unknown-${n}` })).rejects.toMatchObject(INVALID);
    };
    await many();
    expect(s.net.requests).toHaveLength(1);
    vi.setSystemTime(clock.ms + 31_000);
    await many();
    expect(s.net.requests).toHaveLength(2);
  });

  it("and at most every 10 seconds while the provider fails, with known keys kept for their time", async () => {
    vi.useFakeTimers({ toFake: ["Date"], now: clock.ms });
    s.net.keys = () => new Response("busy", { status: 503 });
    const at = async (ms: number) => {
      vi.setSystemTime(clock.ms + ms);
      for (let n = 0; n < 5; n += 1) await expect(s.login({ kid: `unknown-${n}` })).rejects.toMatchObject(UNAVAILABLE);
      return s.net.requests.length;
    };
    expect(await at(0)).toBe(1);
    expect(await at(9_999)).toBe(1);
    expect(await at(10_000)).toBe(2);
    s.net.keys = () => Response.json({ keys: [publicJwk] });
    vi.setSystemTime(clock.ms + 20_001);
    expect((await s.login()).accessToken).toBeTruthy();
  });

  it("each provider has its own keys", async () => {
    for (const provider of PROVIDERS) await s.login({ provider });
    expect(s.net.requests).toEqual([
      "https://kauth.kakao.com/.well-known/jwks.json",
      "https://appleid.apple.com/auth/keys",
      "https://www.googleapis.com/oauth2/v3/certs",
    ]);
  });
});

describe("accounts (AC-004)", () => {
  it("the same person of the same provider is one account, also twice at once (a, c)", async () => {
    const [one, two] = await Promise.all([s.login(), s.login()]);
    expect(one!.account.id).toBe(two!.account.id);
    expect((await s.login()).account.id).toBe(one!.account.id);
    expect([s.count("accounts"), s.count("sessions")]).toEqual([1, 3]);
  });

  it("the same e-mail, or the same sub, at another provider is another account, and the answer does not mention it (b)", async () => {
    const claims = { email: "same@example.com", email_verified: true };
    const kakao = await s.login({ provider: "kakao", claims });
    const google = await s.login({ provider: "google", claims });
    expect(google.account.id).not.toBe(kakao.account.id);
    const shape = (answer: typeof kakao) => ({ ...answer, accessToken: "", refreshToken: "", account: { ...answer.account, id: "", provider: "" } });
    expect(shape(google)).toEqual(shape(kakao));
    expect(JSON.stringify(s.db.prepare("SELECT * FROM identities").all())).not.toContain("same@example.com");
  });

  it("keeps the latest issue time of a login, also when an earlier token is handled later (§3.1)", async () => {
    const stored = () => s.db.prepare("SELECT last_iat, last_login_at FROM identities").get();
    await s.login({ claims: { iat: seconds() } });
    const latest = seconds();
    clock.forward(1000);
    await s.login({ claims: { iat: latest - 300 } });
    expect(stored()).toEqual({ last_iat: latest, last_login_at: clock.ms });
  });

  it("consent to the current versions opens the server; a new version closes it again (d)", async () => {
    const { account } = await s.login();
    const required = { statusCode: 403, code: "consent_required" };
    await expect(s.accounts.requireConsent(account.id)).rejects.toMatchObject(required);
    await expect(s.accounts.consent(account.id, { ...VERSIONS, termsVersion: "0" })).rejects.toMatchObject({ statusCode: 409, code: "consent_outdated" });
    expect(s.count("consents")).toBe(0);
    expect(await s.accounts.consent(account.id, VERSIONS)).toMatchObject({ id: account.id, next: ["name"], phoneVerification: false });
    await s.accounts.requireConsent(account.id);
    const stored = { user_id: account.id, terms_version: "1", privacy_version: "1", over_14: 1, agreed_at: new Date(clock.ms).toISOString() };
    expect(s.db.prepare("SELECT * FROM consents").all()).toEqual([stored]);
    // Agreeing twice keeps the first time.
    clock.forward(DAY);
    await s.accounts.consent(account.id, VERSIONS);
    expect(s.db.prepare("SELECT * FROM consents").all()).toEqual([stored]);

    s.options.versions = { termsVersion: "1", privacyVersion: "2" };
    await expect(s.accounts.requireConsent(account.id)).rejects.toMatchObject(required);
    expect((await s.accounts.view(account.id)).next).toEqual(["consent", "name"]);
    await s.accounts.consent(account.id, s.options.versions);
    await s.accounts.requireConsent(account.id);
  });
});

describe("Apple's refresh token (design.md §3.1)", () => {
  const answer = async (sub = "person-1") => Response.json({ refresh_token: "apple-refresh-secret", id_token: await idToken(clock, { provider: "apple", sub }) });
  const stored = () => s.db.prepare("SELECT provider_token AS token FROM identities").get()!.token as string | null;

  it("is fetched with a signed request and stored encrypted, for this account only", async () => {
    s.net.token = () => answer();
    await s.login({ provider: "apple", code: "apple-code" });
    const body = new URLSearchParams(s.net.bodies[0]);
    expect(Object.fromEntries(body)).toMatchObject({ client_id: "com.example.app", code: "apple-code", grant_type: "authorization_code" });
    const secret = body.get("client_secret")!;
    expect(decodeProtectedHeader(secret)).toEqual({ alg: "ES256", kid: "KEY" });
    const { payload } = await jwtVerify(secret, applePublicKey, { currentDate: new Date(clock.ms) });
    expect(payload).toEqual({ iss: "TEAM", sub: "com.example.app", aud: "https://appleid.apple.com", iat: seconds(), exp: seconds() + 300 });

    expect(stored()).not.toContain("apple-refresh-secret");
    expect(unseal(s.options.providerTokenKey, stored()!, providerTokenContext("apple", "person-1"))).toBe("apple-refresh-secret");
    expect(unseal(s.options.providerTokenKey, stored()!, providerTokenContext("apple", "person-2"))).toBeUndefined();
  });

  it.each<[string, () => Response | Promise<Response>]>([
    ["refuses the code", () => new Response("{}", { status: 400 })],
    ["cannot be reached", () => Promise.reject(new TypeError("fetch failed"))],
    ["answers for another person", () => answer("person-2")],
    ["answers something else", () => Response.json(null)],
  ])("when Apple %s the login works, and an earlier token stays", async (_name, token) => {
    s.net.token = token;
    expect((await s.login({ provider: "apple", code: "apple-code" })).accessToken).toBeTruthy();
    expect(stored()).toBeNull();
    expect(s.logs).toEqual([{ data: { provider: "apple" }, message: "No provider token for a later withdrawal was received" }]);
    s.net.token = () => answer();
    await s.login({ provider: "apple", code: "apple-code" });
    const kept = stored();
    expect(kept).not.toBeNull();
    s.net.token = token;
    await s.login({ provider: "apple", code: "apple-code" });
    await s.login({ provider: "apple" });
    expect(stored()).toBe(kept);
  });

  it("a key that cannot be read stops the start without showing it", async () => {
    const settings: ProviderSettings = { apple: { ...SETTINGS.apple, privateKey: "secret-key-text" } };
    const failure = await createProviders(settings, pretendFetch().fetch).catch((error: Error) => error);
    expect(String(failure)).toContain("APPLE_PRIVATE_KEY");
    expect(String(failure)).not.toContain("secret-key-text");
  });
});

describe("the practice login (design.md §11)", () => {
  it("hands out a signed token with the challenge, and checks it like any other", async () => {
    s.close();
    s = await openAccounts(join(dir, "fake.db"), clock, { fake: true });
    expect(s.accounts.providerNames).toEqual(["fake"]);
    const enter = async (user: string) => {
      const { challengeId, idToken: token } = await s.accounts.challenge("fake", user);
      return s.accounts.login({ provider: "fake", challengeId, idToken: token! });
    };
    const a = await enter("A");
    expect((await enter("A")).account.id).toBe(a.account.id);
    expect((await enter("B")).account.id).not.toBe(a.account.id);

    const { challengeId } = await s.accounts.challenge("fake");
    const { idToken: other } = await s.accounts.challenge("fake", "A");
    await expect(s.accounts.login({ provider: "fake", challengeId, idToken: other! })).rejects.toMatchObject(INVALID);
    const next = await s.accounts.challenge("fake");
    const forged = await idToken(clock, { nonce: next.nonce, kid: "practice", claims: { iss: "https://fake-login.invalid", aud: "kolbi-practice" } });
    await expect(s.accounts.login({ provider: "fake", challengeId: next.challengeId, idToken: forged })).rejects.toMatchObject(INVALID);
  });

  it("does not exist unless it is turned on, and real providers hand out no token", async () => {
    expect(s.accounts.providerNames).toEqual(["kakao", "apple", "google"]);
    await expect(s.accounts.challenge("fake", "A")).rejects.toMatchObject({ statusCode: 400, code: "unknown_provider" });
    await expect(s.accounts.challenge("kakao", "A")).rejects.toMatchObject({ statusCode: 400, code: "invalid_request" });
  });
});
