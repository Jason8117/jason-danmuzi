import { createWriteStream, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { quietLog } from "./agent/__fixtures__/harness.js";
import { createAccountsAuth, startWarnings } from "./accountsAuth.js";
import { providerTokenContext } from "./auth/accounts.js";
import { deriveKey, unseal } from "./auth/secrets.js";
import { loadConfig } from "./config.js";
import { appDeps, createContainer } from "./container.js";
import { buildApp } from "./http/app.js";
import type { Logger } from "./logger.js";
import { InMemoryTaskStore } from "./store/taskStore.js";
import { Clock, DAY, idToken, pretendFetch, SETTINGS, type TokenOptions } from "./store/sqlite/__fixtures__/accountsHarness.js";
import { openDatabase } from "./store/sqlite/database.js";
import { openAccountsStorage } from "./store/sqlite/storage.js";

// SPEC-AUTH-001 M3 through HTTP: the server as index.ts wires it for AUTH_MODE=accounts, with pretend login providers
// (AC-001 c, AC-002, AC-003 c d, AC-004 d e, AC-005 a, AC-006 c, AC-007 a, AC-009 d, AC-013 a, AC-025 a b c).

// Every route with its settings, so a new public route cannot slip in (AC-001 c).
const routes = vi.hoisted(() => [] as { method: string; url: string; isPublic: boolean }[]);
vi.mock("fastify", async (original) => {
  const actual = await original<typeof import("fastify")>();
  const create = (options?: object) => {
    const instance = actual.default(options);
    instance.addHook("onRoute", (route) => {
      const isPublic = Boolean((route.config as { public?: boolean } | undefined)?.public);
      for (const method of [route.method].flat()) if (method !== "HEAD" && method !== "OPTIONS") routes.push({ method, url: route.url, isPublic });
    });
    return instance;
  };
  return { ...actual, default: create, fastify: create };
});

const PUBLIC = ["GET /v1/auth/config", "POST /v1/auth/challenge", "POST /v1/auth/login", "POST /v1/auth/refresh"];
const CALL = { targetName: "라 파스타", phoneNumber: "010-1234-5678", goal: "영업시간 문의", requesterName: "김민수" };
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
  GOOGLE_CLIENT_IDS: "google-server",
};

let dir: string;
let clock: Clock;
const servers: { close(): Promise<void> }[] = [];
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), "accounts-server-"));
  clock = new Clock();
  routes.length = 0;
});
afterEach(async () => {
  vi.useRealTimers();
  for (const server of servers.splice(0)) await server.close();
  rmSync(dir, { recursive: true, force: true });
});

type Tokens = { accessToken: string; refreshToken: string; accessExpiresAt: string; account: { id: string; provider: string }; next: string[]; error?: string };
const bearer = (token: string) => ({ authorization: `Bearer ${token}` });

async function serve(env: Record<string, string> = {}, { log = quietLog, stream }: { log?: Logger; stream?: NodeJS.WritableStream } = {}) {
  const config = loadConfig({ ...ENV, DATA_FILE: join(dir, "tasks.json"), ...env });
  const storage = await openAccountsStorage(config, { logger: quietLog, nodeVersion: "24.24.0", clock: () => new Date(clock.ms) });
  const { state: net, fetch } = pretendFetch();
  const auth = await createAccountsAuth(config, storage.accounts, { logger: log, fetch, clock: clock.now });
  const container = createContainer(config, storage.tasks, quietLog, storage.routines, undefined, { runStore: storage.runs }, {
    quota: storage.quota,
    auth,
    erased: storage.erased,
    eraser: storage,
  });
  const app = await buildApp({ ...appDeps(config, container), logger: stream ? { stream } : false });
  let open = true;
  const close = async () => {
    if (!open) return;
    open = false;
    await container.withdrawals?.idle();
    container.runs!.stop();
    container.calls.beginShutdown();
    await container.calls.terminateActiveCalls({ deadlineMs: 100 });
    await app.close();
    await storage.finalFlush();
    storage.close();
  };
  servers.push({ close });
  const call = async (method: "GET" | "POST" | "DELETE", url: string, { token, body, ip, headers }: { token?: string; body?: object; ip?: string; headers?: Record<string, string> } = {}) => {
    const res = await app.inject({ method, url, headers: { ...(token && bearer(token)), ...headers }, ...(body && { payload: body }), ...(ip && { remoteAddress: ip }) });
    return { status: res.statusCode, headers: res.headers, text: res.body, body: (res.body ? res.json() : {}) as Tokens & Record<string, unknown> };
  };
  const post = (url: string, body: object, more: Parameters<typeof call>[2] = {}) => call("POST", url, { body, ...more });
  const tryLogin = async ({ extra, ...options }: TokenOptions & { extra?: object } = {}) => {
    const provider = options.provider ?? "kakao";
    const { body } = await post("/v1/auth/challenge", { provider });
    const token = await idToken(clock, { provider, nonce: String(body.nonce), ...options });
    return { idToken: token, nonce: String(body.nonce), challengeId: String(body.challengeId), ...(await post("/v1/auth/login", { provider, challengeId: body.challengeId, idToken: token, ...extra })) };
  };
  const login = async (options: TokenOptions & { extra?: object } = {}) => {
    const answer = await tryLogin(options);
    expect(answer.status, answer.text).toBe(200);
    return answer.body;
  };
  /** A login that has agreed to the terms. */
  const enter = async (sub: string) => {
    const tokens = await login({ sub });
    expect((await post("/v1/account/consents", CONSENT, { token: tokens.accessToken })).status).toBe(200);
    return tokens;
  };
  const refresh = (refreshToken: string, more = {}) => post("/v1/auth/refresh", { refreshToken }, more);
  return { app, auth, container, storage, net, call, post, tryLogin, login, enter, refresh, close };
}

describe("which routes are open (AC-001 c, AC-002)", () => {
  it("exactly four are public; every other /v1 route is 401 without a token, however it is written", async () => {
    const s = await serve();
    await s.app.ready();
    const name = (route: (typeof routes)[number]) => `${route.method} ${route.url}`;
    expect(routes.filter((route) => route.isPublic).map(name).sort()).toEqual(PUBLIC);
    const others = routes.filter((route) => route.url.startsWith("/v1/") && !route.isPublic);
    expect(others.length).toBeGreaterThan(25);
    for (const route of others) {
      const path = route.url.replace(/:\w+/g, "x");
      for (const url of [path, path.replace("/v1/", "/%761/"), `http://host${path}`, `${path}?token=abc`]) {
        const res = await s.call(route.method as "GET", url, route.method === "GET" ? {} : { body: {} });
        expect([res.status, res.body.error], `${route.method} ${url}`).toEqual([401, "unauthorized"]);
      }
    }
  });

  it("an unknown /v1 path is 401 without a token and 404 with one", async () => {
    const s = await serve();
    const { accessToken } = await s.enter("a");
    for (const [method, url] of [["GET", "/v1/none"], ["POST", "/v1/account/phone/start"]] as const) {
      const body = method === "POST" ? { body: {} } : {};
      expect((await s.call(method, url, body)).status).toBe(401);
      expect((await s.call(method, url, { token: accessToken, ...body })).status).toBe(404);
    }
  });

  it("the mode and its providers are public", async () => {
    const s = await serve();
    expect((await s.call("GET", "/v1/auth/config")).body).toEqual({ mode: "accounts", providers: ["kakao", "google"] });
  });

  it("buildApp refuses accounts mode without its login service, also when an authenticator is given", async () => {
    const config = loadConfig({ ...ENV, DATA_FILE: join(dir, "tasks.json") });
    const container = createContainer(config, new InMemoryTaskStore(), quietLog);
    const deps = { ...appDeps(config, container), logger: false as const };
    await expect(buildApp(deps)).rejects.toThrow(/accounts/);
    await expect(buildApp({ ...deps, authenticator: { authenticate: async () => null } })).rejects.toThrow(/accounts/);
    container.runs!.stop();
  });

  it("a static server answers its mode without a token and has no account routes", async () => {
    const config = loadConfig({ CALL_PROVIDER: "simulated", API_TOKEN: "static-token", DATA_FILE: join(dir, "tasks.json") });
    const container = createContainer(config, new InMemoryTaskStore(), quietLog);
    const app = await buildApp({ ...appDeps(config, container), logger: false });
    const res = await app.inject({ method: "GET", url: "/v1/auth/config" });
    expect([res.statusCode, res.body]).toEqual([200, '{"mode":"static"}']);
    expect(routes.filter((route) => route.isPublic).map((route) => route.url)).toEqual(["/v1/auth/config"]);
    for (const [method, url] of [["POST", "/v1/auth/challenge"], ["POST", "/v1/auth/login"], ["POST", "/v1/auth/refresh"], ["POST", "/v1/auth/logout"], ["GET", "/v1/account"], ["POST", "/v1/account/consents"]] as const) {
      const ask = (headers = {}) => app.inject({ method, url, headers, ...(method === "POST" && { payload: {} }) });
      expect((await ask()).statusCode, url).toBe(401);
      expect((await ask(bearer("static-token"))).statusCode, url).toBe(404);
    }
    await app.close();
    container.runs!.stop();
  });

  it("a static server without API_TOKEN answers the same", async () => {
    const config = loadConfig({ CALL_PROVIDER: "simulated", DATA_FILE: join(dir, "tasks.json") });
    const container = createContainer(config, new InMemoryTaskStore(), quietLog);
    const app = await buildApp({ ...appDeps(config, container), logger: false });
    const res = await app.inject({ method: "GET", url: "/v1/auth/config" });
    expect([res.statusCode, res.body]).toEqual([200, '{"mode":"static"}']);
    expect((await app.inject({ method: "POST", url: "/v1/auth/login", payload: {} })).statusCode).toBe(404);
    await app.close();
    container.runs!.stop();
  });
});

describe("login and account", () => {
  it("answers what design.md §3.1 says, and keeps it out of caches", async () => {
    const s = await serve();
    const { status, headers, body } = await s.tryLogin();
    expect(status).toBe(200);
    expect(headers["cache-control"]).toBe("no-store");
    const account = { id: expect.stringMatching(/^[0-9a-f-]{36}$/), provider: "kakao", phoneVerification: false, consent: { termsVersion: "1", privacyVersion: "1" } };
    expect(body).toEqual({ accessToken: expect.any(String), accessExpiresAt: new Date(clock.ms + 30 * 60_000).toISOString(), refreshToken: expect.any(String), account, next: ["consent", "name"] });
    expect((await s.call("GET", "/v1/account", { token: body.accessToken })).body).toEqual({ ...account, next: ["consent", "name"] });
  });

  it("a user id, sub or e-mail in the body changes nothing (AC-003 d)", async () => {
    const s = await serve();
    const a = await s.login({ sub: "a" });
    const b = await s.login({ sub: "b", extra: { sub: "a", userId: a.account.id, email: "a@example.com" } });
    expect(b.account.id).not.toBe(a.account.id);
    expect((await s.tryLogin({ key: undefined, nonce: "wrong", extra: { userId: a.account.id, sub: "a" } })).status).toBe(401);
  });

  it("an old refresh token of the wrong shape is ignored, like an unknown one; a body that is too large is not read", async () => {
    const s = await serve();
    for (const previousRefreshToken of ["", "x".repeat(201), 5, null, ["x"], { a: 1 }]) {
      expect((await s.tryLogin({ extra: { previousRefreshToken } })).status, JSON.stringify(previousRefreshToken)).toBe(200);
    }
    const old = await s.login();
    expect((await s.tryLogin({ extra: { previousRefreshToken: old.refreshToken } })).status).toBe(200);
    expect((await s.refresh(old.refreshToken)).body.error).toBe("session_revoked");
    expect((await s.tryLogin({ extra: { previousRefreshToken: "x".repeat(70_000) } })).status).toBe(413);
  });

  it("Apple's token is encrypted with a key made from AUTH_SECRET for this use, not with AUTH_SECRET itself", async () => {
    const { teamId, keyId, privateKey, clientId } = SETTINGS.apple;
    const s = await serve({ APPLE_TEAM_ID: teamId, APPLE_KEY_ID: keyId, APPLE_PRIVATE_KEY: privateKey.replace(/\n/g, "\\n"), APPLE_CLIENT_ID: clientId });
    const answer = { refresh_token: "apple-refresh", id_token: await idToken(clock, { provider: "apple" }) };
    s.net.token = () => Response.json(answer);
    await s.login({ provider: "apple", extra: { authorizationCode: "code" } });
    await s.close();
    const db = await openDatabase(join(dir, "kolbi.db"), { logger: quietLog });
    const sealed = String(db.prepare("SELECT provider_token FROM identities").get()!.provider_token);
    db.close();
    const secret = Buffer.from(ENV.AUTH_SECRET, "base64");
    const context = providerTokenContext("apple", "person-1");
    expect(unseal(deriveKey(secret, "provider-token"), sealed, context)).toBe("apple-refresh");
    expect(unseal(secret, sealed, context)).toBeUndefined();
  });

  it("every failed login gets the same answer (AC-025 c); a bad shape is 400 and an unreachable provider 503", async () => {
    const s = await serve();
    await s.login({ sub: "known" });
    const failures = [await s.tryLogin({ sub: "known", nonce: "x" }), await s.tryLogin({ sub: "new", claims: { aud: "x" } }), await s.tryLogin({ claims: { iat: 1 } }), await s.tryLogin({ kid: "x" })];
    for (const failure of failures) {
      expect([failure.status, failure.body]).toEqual([401, { error: "invalid_login", message: "The login could not be verified" }]);
    }
    expect((await s.post("/v1/auth/login", { provider: "kakao" })).status).toBe(400);
    expect((await s.post("/v1/auth/challenge", { provider: "naver" })).body.error).toBe("unknown_provider");
    const down = await serve({ DATABASE_FILE: join(dir, "down.db") });
    down.net.keys = () => Promise.reject(new TypeError("fetch failed"));
    expect([(await down.tryLogin()).status, (await down.tryLogin()).body.error]).toEqual([503, "provider_unavailable"]);
  });

  it("before consent only the account routes work; consent needs the age check (AC-004 d, e)", async () => {
    const s = await serve();
    const { accessToken: token } = await s.login();
    for (const url of ["/v1/tasks", "/v1/config", "/v1/runs"]) {
      const res = await s.call("GET", url, { token });
      expect([res.status, res.body.error], url).toEqual([403, "consent_required"]);
    }
    await expect(s.app.injectWS("/v1/stream", { headers: bearer(token) })).rejects.toThrow(/403/);
    for (const over14 of [undefined, false, "true", 1]) {
      const res = await s.post("/v1/account/consents", { ...CONSENT, over14 }, { token });
      expect([res.status, res.body.error]).toEqual([400, "invalid_request"]);
    }
    expect((await s.post("/v1/account/consents", { ...CONSENT, privacyVersion: "0" }, { token })).body.error).toBe("consent_outdated");
    expect((await s.call("GET", "/v1/tasks", { token })).status).toBe(403);
    expect((await s.post("/v1/account/consents", CONSENT, { token })).body.next).toEqual(["name"]);
    expect((await s.call("GET", "/v1/tasks", { token })).body).toEqual({ tasks: [] });

    await s.close();
    const next = await serve({ TERMS_VERSION: "2" });
    expect((await next.call("GET", "/v1/tasks", { token })).status).toBe(403);
    expect((await next.call("GET", "/v1/account", { token })).body).toMatchObject({ next: ["consent", "name"], consent: { termsVersion: "2", privacyVersion: "1" } });
    expect((await next.post("/v1/account/consents", { ...CONSENT, termsVersion: "2" }, { token })).status).toBe(200);
    expect((await next.call("GET", "/v1/tasks", { token })).status).toBe(200);
  });

  it("two users see their own records, and a restart keeps the logins and the records (AC-013 a)", async () => {
    const s = await serve();
    const a = await s.enter("a");
    const b = await s.enter("b");
    const made = await s.post("/v1/tasks", CALL, { token: a.accessToken });
    expect(made.status).toBe(201);
    const mine = `/v1/tasks/${String(made.body.id)}`;
    expect((await s.call("GET", "/v1/tasks", { token: b.accessToken })).body).toEqual({ tasks: [] });
    expect((await s.call("GET", mine, { token: b.accessToken })).status).toBe(404);
    await s.close();

    const again = await serve();
    expect((await again.call("GET", mine, { token: a.accessToken })).status).toBe(200);
    expect((await again.call("GET", mine, { token: b.accessToken })).status).toBe(404);
    const next = (await again.refresh(a.refreshToken)).body;
    expect((await again.call("GET", mine, { token: next.accessToken })).status).toBe(200);
  });
});

describe("tokens through HTTP", () => {
  it("says why a token no longer works (AC-005 a, AC-006 a, AC-007 a)", async () => {
    const s = await serve();
    const first = await s.enter("a");
    const otherPhone = await s.enter("a");
    clock.forward(30 * 60_000);
    const tasks = async (token: string) => {
      const res = await s.call("GET", "/v1/tasks", { token });
      return [res.status, res.body.error];
    };
    expect(await tasks(first.accessToken)).toEqual([401, "token_expired"]);
    const second = (await s.refresh(first.refreshToken)).body;
    expect(Object.keys(second).sort()).toEqual(["accessExpiresAt", "accessToken", "refreshToken"]);
    const others = (await s.refresh(otherPhone.refreshToken)).body;
    const out = await s.call("POST", "/v1/auth/logout", { token: second.accessToken });
    expect([out.status, out.text]).toEqual([204, ""]);
    expect(await tasks(second.accessToken)).toEqual([401, "session_revoked"]);
    expect((await s.refresh(second.refreshToken)).body.error).toBe("session_revoked");
    expect(await tasks(others.accessToken)).toEqual([200, undefined]);
    clock.forward(91 * DAY);
    expect((await s.refresh(others.refreshToken)).body.error).toBe("session_expired");
  });

  it("a request, also one that is refused later, counts as use of the new pair (AC-006 c)", async () => {
    const s = await serve();
    const first = await s.login();
    const second = (await s.refresh(first.refreshToken)).body;
    expect((await s.call("GET", "/v1/none", { token: second.accessToken })).status).toBe(404);
    expect((await s.refresh(first.refreshToken)).body.error).toBe("session_revoked");
  });
});

describe("attempt limits (AC-025 b)", () => {
  it.each([
    ["/v1/auth/challenge", { provider: "kakao" }, 200],
    ["/v1/auth/login", { provider: "kakao", challengeId: "x", idToken: "x" }, 401],
    ["/v1/auth/refresh", { refreshToken: "x" }, 401],
  ])("%s: 120 a minute from one address, then 429 with Retry-After; another address goes on", async (url, body, normal) => {
    const s = await serve();
    for (let n = 0; n < 120; n += 1) expect((await s.post(url, body, { ip: "203.0.113.1" })).status).toBe(normal);
    clock.forward(15_000);
    const over = await s.post(url, body, { ip: "203.0.113.1" });
    expect([over.status, over.headers["retry-after"], over.body.error]).toEqual([429, "45", "too_many_requests"]);
    expect((await s.post(url, body, { ip: "203.0.113.2" })).status).toBe(normal);
    clock.forward(45_000);
    expect((await s.post(url, body, { ip: "203.0.113.1" })).status).toBe(normal);
  });

  it("each route counts for itself, and a refusal by the login's own limit also says when to come back", async () => {
    const s = await serve({ AUTH_IP_PER_MINUTE: "11" });
    let { refreshToken } = await s.login();
    for (let n = 0; n < 10; n += 1) refreshToken = (await s.refresh(refreshToken)).body.refreshToken;
    const over = await s.refresh(refreshToken);
    expect([over.status, over.headers["retry-after"]]).toEqual([429, "60"]);
    expect((await s.refresh(refreshToken)).status).toBe(429);
    expect((await s.refresh(refreshToken, { ip: "203.0.113.2" })).status).toBe(429);
    expect((await s.post("/v1/auth/challenge", { provider: "kakao" })).status).toBe(200);
  });

  it("addresses of one IPv6 /64 share the limit", async () => {
    const s = await serve({ AUTH_IP_PER_MINUTE: "2" });
    const ask = async (ip: string) => (await s.post("/v1/auth/challenge", { provider: "kakao" }, { ip })).status;
    expect([await ask("2001:db8:1:2::1"), await ask("2001:db8:1:2:a:b:c:d"), await ask("2001:db8:1:2::3"), await ask("2001:db8:1:3::1")]).toEqual([200, 200, 429, 200]);
  });

  it("without TRUST_PROXY a public server warns at the start, naming settings only", () => {
    const warnings = (env: Record<string, string>) => startWarnings(loadConfig({ ...ENV, ...env }));
    const PUBLIC_BASE_URL = "https://host-71c2.example";
    expect(warnings({})).toEqual([]);
    expect(warnings({ PUBLIC_BASE_URL })).toEqual([expect.stringMatching(/^PUBLIC_BASE_URL is set without TRUST_PROXY/)]);
    expect(warnings({ PUBLIC_BASE_URL }).join()).not.toContain("71c2");
    expect(warnings({ PUBLIC_BASE_URL, TRUST_PROXY: "127.0.0.1" })).toEqual([]);
    expect(startWarnings(loadConfig({ CALL_PROVIDER: "simulated", PUBLIC_BASE_URL }))).toEqual([]);
    expect(startWarnings(loadConfig({ CALL_PROVIDER: "simulated", AUTH_MODE: "accounts", AUTH_SECRET: ENV.AUTH_SECRET, FAKE_LOGIN: "true" }))).toEqual([expect.stringMatching(/^FAKE_LOGIN is on/)]);
  });

  it("the forwarded address counts only when a named proxy sent it", async () => {
    const from = (forwarded: string, ip: string) => ({ ip, headers: { "x-forwarded-for": forwarded } });
    const ask = async (s: Awaited<ReturnType<typeof serve>>, more: object) => (await s.post("/v1/auth/challenge", { provider: "kakao" }, more)).status;
    const direct = await serve({ AUTH_IP_PER_MINUTE: "1" });
    expect(await ask(direct, from("198.51.100.1", "10.0.0.1"))).toBe(200);
    expect(await ask(direct, from("198.51.100.2", "10.0.0.1"))).toBe(429);
    const behind = await serve({ AUTH_IP_PER_MINUTE: "1", TRUST_PROXY: "10.0.0.1", DATABASE_FILE: join(dir, "two.db") });
    expect(await ask(behind, from("198.51.100.1", "10.0.0.1"))).toBe(200);
    expect(await ask(behind, from("198.51.100.2", "10.0.0.1"))).toBe(200);
    expect(await ask(behind, from("198.51.100.2", "10.0.0.1"))).toBe(429);
    // A client cannot pass itself off as another by adding an address in front.
    expect(await ask(behind, from("198.51.100.9, 198.51.100.2", "10.0.0.1"))).toBe(429);
    expect(await ask(behind, from("198.51.100.3", "10.0.0.2"))).toBe(200);
    expect(await ask(behind, from("198.51.100.4", "10.0.0.2"))).toBe(429);
  });
});

describe("live connections (AC-007 a, AC-009 d)", () => {
  type Socket = Awaited<ReturnType<Awaited<ReturnType<typeof serve>>["app"]["injectWS"]>>;
  const connect = async (s: Awaited<ReturnType<typeof serve>>, token: string) => {
    const messages: { type: string; tasks?: object[] }[] = [];
    let closed: { code: number; reason: string } | undefined;
    const socket: Socket = await s.app.injectWS("/v1/stream", { headers: bearer(token) }, {
      onInit: (ws) => {
        ws.on("message", (data) => messages.push(JSON.parse(String(data)) as { type: string }));
        ws.on("close", (code, reason) => (closed = { code, reason: String(reason) }));
      },
    });
    await vi.waitFor(() => expect(messages[0]?.type).toBe("snapshot"));
    return { socket, messages, closed: () => closed };
  };

  it("take the token in the header only", async () => {
    const s = await serve();
    const { accessToken } = await s.enter("a");
    await expect(s.app.injectWS(`/v1/stream?token=${accessToken}`)).rejects.toThrow(/401/);
    (await connect(s, accessToken)).socket.terminate();
  });

  it("stay open over a refresh, close at the first token's expiry, and a new one starts with the snapshot; the call goes on", async () => {
    const s = await serve({ ACCESS_TOKEN_TTL_SEC: "60" });
    const first = await s.enter("a");
    const made = await s.post("/v1/tasks", CALL, { token: first.accessToken });
    const id = String(made.body.id);
    const status = () => s.container.calls.get(first.account.id, id).status;
    await vi.waitFor(() => expect(status()).toBe("awaiting_approval"));
    expect((await s.post(`/v1/tasks/${id}/approve-plan`, {}, { token: first.accessToken })).status).toBe(200);
    // Connected 400 ms before the token expires; the exact moment is checked in store/sqlite/sessions.test.ts.
    clock.forward(59_600);
    const stream = await connect(s, first.accessToken);
    const second = (await s.refresh(first.refreshToken)).body;
    await new Promise((resolve) => setTimeout(resolve, 100));
    expect(stream.closed()).toBeUndefined();
    clock.forward(400);
    await vi.waitFor(() => expect(stream.closed()).toEqual({ code: 4401, reason: "token_expired" }));
    const before = s.container.calls.get(first.account.id, id).version;
    expect(["dialing", "in_progress", "awaiting_user"]).toContain(status());
    const again = await connect(s, second.accessToken);
    expect(again.messages[0]!.tasks).toEqual([expect.objectContaining({ id })]);
    expect(s.container.calls.get(first.account.id, id).version).toBeGreaterThanOrEqual(before);
    again.socket.terminate();
  });

  it("close at logout and get nothing afterwards; another phone's stay", async () => {
    const s = await serve();
    const here = await s.enter("a");
    const there = await s.enter("a");
    const [mine, other] = [await connect(s, here.accessToken), await connect(s, there.accessToken)];
    await s.call("POST", "/v1/auth/logout", { token: here.accessToken });
    await vi.waitFor(() => expect(mine.closed()).toEqual({ code: 4401, reason: "session_revoked" }));
    const count = mine.messages.length;
    await s.post("/v1/tasks", CALL, { token: there.accessToken });
    await vi.waitFor(() => expect(other.messages.some((message) => message.type === "task.updated")).toBe(true));
    expect(mine.messages).toHaveLength(count);
    expect(other.closed()).toBeUndefined();
    other.socket.terminate();
  });

  it("one the phone closed is forgotten", async () => {
    const s = await serve();
    const { accessToken } = await s.enter("a");
    const [one, two] = [await connect(s, accessToken), await connect(s, accessToken)];
    expect(s.auth.streams.size).toBe(2);
    one.socket.terminate();
    await vi.waitFor(() => expect(s.auth.streams.size).toBe(1));
    two.socket.terminate();
    await vi.waitFor(() => expect(s.auth.streams.size).toBe(0));
  });

  it("a connection is a use of its pair (AC-006 c)", async () => {
    const s = await serve();
    const first = await s.enter("a");
    const second = (await s.refresh(first.refreshToken)).body;
    const stream = await connect(s, second.accessToken);
    expect((await s.refresh(first.refreshToken)).body.error).toBe("session_revoked");
    await vi.waitFor(() => expect(stream.closed()?.code).toBe(4401));
  });
});

describe("withdrawing through HTTP (AC-007 b, AC-017 b, AC-021 f)", () => {
  const WITHDRAW = "/v1/account/withdraw";
  const connect = async (s: Awaited<ReturnType<typeof serve>>, token: string) => {
    let closed: { code: number; reason: string } | undefined;
    const messages: string[] = [];
    const socket = await s.app.injectWS("/v1/stream", { headers: bearer(token) }, {
      onInit: (ws) => {
        ws.on("message", (data) => messages.push(String(data)));
        ws.on("close", (code, reason) => (closed = { code, reason: String(reason) }));
      },
    });
    await vi.waitFor(() => expect(messages).not.toHaveLength(0));
    return { socket, closed: () => closed };
  };

  it("needs a login and the app's confirmation; a body without it changes nothing", async () => {
    const s = await serve();
    expect((await s.post(WITHDRAW, { confirm: true, hangUp: false })).body.error).toBe("unauthorized");
    const a = await s.enter("a");
    for (const body of [{}, { confirm: false, hangUp: false }, { confirm: true }, { confirm: "true", hangUp: false }]) {
      expect((await s.post(WITHDRAW, body, { token: a.accessToken })).status, JSON.stringify(body)).toBe(400);
    }
    expect((await s.call("GET", "/v1/account", { token: a.accessToken })).status).toBe(200);
    expect(s.storage.db.prepare("SELECT count(*) AS n FROM withdrawals").get()).toEqual({ n: 0 });
  });

  it("the provider notice routes are outside /v1 and its login: a false Kakao notice is 400, not 401", async () => {
    const s = await serve();
    const res = await s.app.inject({ method: "POST", url: "/webhooks/kakao/account", headers: { "content-type": "application/secevent+jwt" }, payload: "not.a.token" });
    expect([res.statusCode, res.json().error]).toEqual([400, "invalid_notice"]);
    // No Apple settings on this server: no Apple route.
    expect((await s.app.inject({ method: "POST", url: "/webhooks/apple", payload: { payload: "x" } })).statusCode).toBe(404);
  });

  it("works before the terms are agreed: the account goes, its token says account_withdrawn, a new login is a new account", async () => {
    const s = await serve();
    const a = await s.login({ sub: "a" });
    const answer = await s.post(WITHDRAW, { confirm: true, hangUp: false }, { token: a.accessToken });
    expect([answer.status, answer.body]).toEqual([200, {}]);
    await s.container.withdrawals!.idle();
    expect((await s.call("GET", "/v1/account", { token: a.accessToken })).status).toBe(401);
    expect((await s.refresh(a.refreshToken)).body.error).toBe("account_withdrawn");
    const again = await s.login({ sub: "a", extra: { previousRefreshToken: a.refreshToken } });
    expect(again.account.id).not.toBe(a.account.id);
    expect(again.previousLogin).toBe("withdrawn");
  });

  it("a live call without hangUp is 409 and the next request works; with hangUp every phone's connection closes", async () => {
    const s = await serve();
    const here = await s.enter("a");
    const there = await s.login({ sub: "a" });
    const made = await s.post("/v1/tasks", CALL, { token: here.accessToken });
    const id = String(made.body.id);
    await vi.waitFor(() => expect(s.container.calls.get(here.account.id, id).status).toBe("awaiting_approval"));
    expect((await s.post(`/v1/tasks/${id}/approve-plan`, {}, { token: here.accessToken })).status).toBe(200);
    await vi.waitFor(() => expect(s.container.calls.hasLiveCall(here.account.id)).toBe(true));
    const refused = await s.post(WITHDRAW, { confirm: true, hangUp: false }, { token: here.accessToken });
    expect([refused.status, refused.body.error]).toEqual([409, "call_in_progress"]);
    expect((await s.call("GET", `/v1/tasks/${id}`, { token: here.accessToken })).status).toBe(200);
    const [mine, other] = [await connect(s, here.accessToken), await connect(s, there.accessToken)];
    expect((await s.post(WITHDRAW, { confirm: true, hangUp: true }, { token: here.accessToken })).status).toBe(200);
    await vi.waitFor(() => expect([mine.closed(), other.closed()]).toEqual([
      { code: 4401, reason: "account_withdrawn" },
      { code: 4401, reason: "account_withdrawn" },
    ]));
    for (const refreshToken of [here.refreshToken, there.refreshToken]) expect((await s.refresh(refreshToken)).body.error).toBe("account_withdrawn");
    await s.container.withdrawals!.idle();
    expect(s.container.calls.hasLiveCall(here.account.id)).toBe(false);
    expect(s.storage.db.prepare("SELECT count(*) AS n FROM tasks").get()).toEqual({ n: 0 });
  });
});

describe("what the log may hold (AC-025 a)", () => {
  it("no token, nonce, ID token, provider id, e-mail or number, in the log or in an error", async () => {
    const path = join(dir, "server.log");
    const stream = createWriteStream(path);
    const write = (level: string) => (data: object, message: string) => void stream.write(`${JSON.stringify({ level, ...data, message })}\n`);
    const s = await serve({}, { stream, log: { info: write("info"), warn: write("warn"), error: write("error") } });
    const secrets: string[] = ["sub-secret-71c2", "secret-71c2@example.com", "01012345678", "010-1234-5678"];
    const answers: string[] = [];
    const options = { sub: "sub-secret-71c2", claims: { email: "secret-71c2@example.com" } };
    const note = (answer: Awaited<ReturnType<typeof s.tryLogin>>) => {
      secrets.push(answer.idToken, answer.nonce, answer.challengeId);
      if (answer.status !== 200) answers.push(answer.text);
      return answer.body;
    };
    const keep = (tokens: Tokens) => (secrets.push(tokens.accessToken, tokens.refreshToken), tokens);

    const first = keep(note(await s.tryLogin(options)));
    await s.post("/v1/account/consents", CONSENT, { token: first.accessToken });
    for (const bad of [{ nonce: "x" }, { claims: { ...options.claims, aud: "x" } }, { claims: { ...options.claims, iat: 1 } }, { kid: "x" }]) note(await s.tryLogin({ ...options, ...bad }));
    s.net.keys = () => Promise.reject(new TypeError("fetch failed"));
    const second = keep((await s.refresh(first.refreshToken)).body);
    const third = keep((await s.refresh(first.refreshToken)).body);
    await s.post("/v1/tasks", CALL, { token: third.accessToken });
    answers.push((await s.refresh(first.refreshToken)).text, (await s.call("GET", "/v1/tasks", { token: third.accessToken })).text);
    // Tokens where they do not belong: addresses, unknown paths, broken bodies.
    for (const url of [`/v1/stream?token=${second.accessToken}`, `/v1/stream?%74oken=${second.accessToken}`, `/v1/auth/refresh?refreshToken=${second.refreshToken}`, `/none?idToken=${second.accessToken}`]) {
      answers.push((await s.call("GET", url)).text);
    }
    for (const payload of [`{"refreshToken": ${second.refreshToken}}`, `${second.refreshToken}`]) {
      answers.push((await s.app.inject({ method: "POST", url: "/v1/auth/refresh", headers: { "content-type": "application/json" }, payload })).body);
    }
    answers.push((await s.post("/v1/auth/login", { provider: second.refreshToken, challengeId: 5, idToken: [second.accessToken] })).text);
    await s.call("POST", "/v1/auth/logout", { token: keep((await s.tryLogin(options)).body).accessToken ?? "" });
    await s.close();
    await new Promise((resolve) => stream.end(resolve));

    const log = readFileSync(path, "utf8");
    expect(log).toContain("/v1/auth/login"); // requests were logged, and so were the events of the login service
    expect(log).toContain("New tokens were given for a replaced refresh token");
    expect(log).toContain("the login was ended");
    for (const secret of secrets.filter(Boolean)) {
      expect(log.includes(secret), `log holds ${secret.slice(0, 12)}…`).toBe(false);
      for (const answer of answers) expect(answer).not.toContain(secret);
    }
  });
});
