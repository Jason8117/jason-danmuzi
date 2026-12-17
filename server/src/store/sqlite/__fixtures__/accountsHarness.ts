import { randomBytes } from "node:crypto";
import { exportJWK, exportPKCS8, generateKeyPair, type JWTPayload, SignJWT } from "jose";
import { AccountService } from "../../../auth/accounts.js";
import { createProviders, type ProviderSettings } from "../../../auth/identity/providers.js";
import { SessionService } from "../../../auth/session.js";
import { SessionStreams } from "../../../auth/sessionStreams.js";
import { SqliteAccountStore } from "../accountStore.js";
import { openDatabase } from "../database.js";

// Pretend login providers: real RS256 signatures, keys served by a pretend fetch. Nothing leaves the process.

export const DAY = 24 * 60 * 60 * 1000;
export const START = Date.parse("2026-12-17T03:00:00.000Z");
export type ProviderName = "kakao" | "apple" | "google";

const rsa = await generateKeyPair("RS256", { extractable: true });
const stranger = await generateKeyPair("RS256", { extractable: true });
const appleKey = await generateKeyPair("ES256", { extractable: true });
export const publicJwk = { ...(await exportJWK(rsa.publicKey)), kid: "k1", alg: "RS256", use: "sig" };
export const strangerKey = stranger.privateKey;
export const applePublicKey = appleKey.publicKey;

export const SETTINGS: ProviderSettings & Required<Pick<ProviderSettings, ProviderName>> = {
  kakao: { nativeAppKey: "kakao-native" },
  apple: { teamId: "TEAM", keyId: "KEY", privateKey: await exportPKCS8(appleKey.privateKey), clientId: "com.example.app" },
  google: { clientIds: ["google-server", "google-ios"] },
};

const CLAIMS: Record<ProviderName, { iss: string; aud: string }> = {
  kakao: { iss: "https://kauth.kakao.com", aud: "kakao-native" },
  apple: { iss: "https://appleid.apple.com", aud: "com.example.app" },
  google: { iss: "https://accounts.google.com", aud: "google-server" },
};

export interface TokenOptions {
  provider?: ProviderName;
  sub?: string;
  nonce?: string;
  claims?: JWTPayload;
  kid?: string;
  key?: Parameters<SignJWT["sign"]>[0];
}

export class Clock {
  ms = START;
  now = () => this.ms;
  forward(ms: number) {
    this.ms += ms;
  }
}

export function idToken(clock: Clock, { provider = "kakao", sub = "person-1", nonce, claims = {}, kid = "k1", key = rsa.privateKey }: TokenOptions = {}): Promise<string> {
  const iat = Math.floor(clock.ms / 1000);
  return new SignJWT({ ...CLAIMS[provider], sub, iat, exp: iat + 3600, ...(nonce && { nonce }), ...claims })
    .setProtectedHeader({ alg: "RS256", kid })
    .sign(key);
}

/** Any claims, signed with the pretend providers' key: the provider notices of PR②c. */
export function signed(claims: JWTPayload, { kid = "k1", key = rsa.privateKey }: Pick<TokenOptions, "kid" | "key"> = {}): Promise<string> {
  return new SignJWT(claims).setProtectedHeader({ alg: "RS256", kid }).sign(key);
}

/** Answers the key addresses; `requests` lists every address asked. */
export function pretendFetch() {
  const state = {
    requests: [] as string[],
    bodies: [] as string[],
    keys: (): Response | Promise<Response> => Response.json({ keys: [publicJwk] }),
    token: (): Response | Promise<Response> => new Response("{}", { status: 400 }),
    /** Apple's auth/revoke and Kakao's unlink (withdrawal, PR②c); their bodies and headers are kept apart. */
    revoke: (): Response | Promise<Response> => new Response("", { status: 200 }),
    unlink: (): Response | Promise<Response> => Response.json({ id: 1 }),
    revocations: [] as { url: string; body: string; authorization: string | null }[],
  };
  const fetch = async (url: string, init: RequestInit) => {
    state.requests.push(url);
    if (url === "https://appleid.apple.com/auth/revoke" || url === "https://kapi.kakao.com/v1/user/unlink") {
      state.revocations.push({ url, body: String(init.body), authorization: new Headers(init.headers).get("authorization") });
      return url.includes("apple") ? state.revoke() : state.unlink();
    }
    if (url !== "https://appleid.apple.com/auth/token") return state.keys();
    state.bodies.push(String(init.body));
    return state.token();
  };
  return { state, fetch };
}

export const VERSIONS = { termsVersion: "1", privacyVersion: "1" };

export async function openAccounts(path: string, clock: Clock, settings: ProviderSettings = SETTINGS) {
  const logs: { data: object; message: string }[] = [];
  const log = (data: object, message: string) => void logs.push({ data, message });
  const db = await openDatabase(path, { logger: { info: () => undefined, warn: () => undefined, error: () => undefined } });
  const { state, fetch } = pretendFetch();
  const store = new SqliteAccountStore(db);
  const streams = new SessionStreams(clock.now);
  const options = {
    accessTtlMs: 30 * 60_000,
    refreshIdleMs: 90 * DAY,
    refreshesPerMinute: 10,
    clock: clock.now,
    streams,
    logger: { info: log, warn: log },
    versions: VERSIONS,
    providerTokenKey: randomBytes(32),
    subjectKey: randomBytes(32),
  };
  const sessions = new SessionService(store, options);
  const accounts = new AccountService(store, sessions, await createProviders(settings, fetch), options);
  /** A whole login as the app makes it. */
  const login = async ({ previous, code, ...token }: TokenOptions & { previous?: string; code?: string } = {}) => {
    const provider = token.provider ?? "kakao";
    const { challengeId, nonce } = await accounts.challenge(provider);
    return accounts.login({
      provider,
      challengeId,
      idToken: await idToken(clock, { nonce, ...token }),
      authorizationCode: code,
      previousRefreshToken: previous,
    });
  };
  const use = (accessToken: string) => sessions.authenticate({ headers: { authorization: `Bearer ${accessToken}` }, url: "/v1/tasks" });
  const count = (table: string) => Number(db.prepare(`SELECT count(*) AS n FROM ${table}`).get()!.n);
  return { db, store, streams, sessions, accounts, options, login, use, count, logs, net: state, close: () => db.close() };
}
