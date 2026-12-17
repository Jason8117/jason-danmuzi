import { jwtVerify, type JWTPayload, type JWTVerifyGetKey } from "jose";
import { AuthError } from "../errors.js";
import { remoteKeys } from "./jwks.js";
import type { Fetch } from "./limitedFetch.js";

// SPEC-AUTH-001 REQ-018, design.md §7.2: Apple's server notices and Kakao's account state webhook (a signed SET).
// What either says is believed only after its signature, issuer and audience are checked; the time is the provider's.

export type NoticeProvider = "apple" | "kakao";

export interface ProviderNotice {
  provider: NoticeProvider;
  jti: string;
  /** The provider's member id; undefined when the notice names nobody. */
  subject: string | undefined;
  /** The event's time on the provider's clock, milliseconds; undefined when it has none (then nothing is done). */
  eventMs: number | undefined;
  /** "consent-revoked" is Apple's and may be the echo of our own revocation (design.md §7.2). */
  kind: "withdraw" | "consent-revoked" | "ignore";
}

/** A notice that is not genuine: 400, and nothing is stored. */
export class NoticeRejected extends Error {
  constructor() {
    super("The provider notice could not be verified");
  }
}

export interface NoticeSettings {
  apple?: { clientId: string };
  kakao?: { restApiKey: string; appId: string };
}

export type NoticeVerifier = (raw: string) => Promise<ProviderNotice>;

const APPLE_ISSUER = "https://appleid.apple.com";
const KAKAO_ISSUER = "https://kauth.kakao.com";
/** Kakao reasons for an unlink we made ourselves (design.md §7.2). */
const OUR_UNLINK = "UNLINK_FROM_SERVICE";

/** Seconds and milliseconds are told apart by size: 1e11 seconds is the year 5138, 1e11 ms is 1973. */
export const toMs = (value: unknown): number | undefined => {
  const number = typeof value === "string" && /^\d+$/.test(value) ? Number(value) : value;
  if (typeof number !== "number" || !Number.isFinite(number) || number <= 0) return undefined;
  return number > 1e11 ? number : number * 1000;
};

const text = (value: unknown): string | undefined => (typeof value === "string" && value !== "" && value.length <= 255 ? value : undefined);
/** Kakao's member number: a string, or a JSON number when it is a safe whole number (review N-7). */
const memberNumber = (value: unknown): string | undefined =>
  typeof value === "number" ? (Number.isSafeInteger(value) && value >= 0 ? String(value) : undefined) : text(value);
const record = (value: unknown): Record<string, unknown> | undefined =>
  typeof value === "object" && value !== null && !Array.isArray(value) ? (value as Record<string, unknown>) : undefined;

async function verified(raw: string, keys: JWTVerifyGetKey, issuer: string, audience: string): Promise<JWTPayload & { jti: string }> {
  if (raw.length > 16_000) throw new NoticeRejected();
  try {
    const { payload } = await jwtVerify(raw, keys, { algorithms: ["RS256"], issuer, audience });
    const jti = text(payload.jti);
    if (!jti) throw new NoticeRejected();
    return { ...payload, jti };
  } catch (error) {
    // The keys could not be read: the provider sends the notice again later (503, never a 2xx).
    if (error instanceof AuthError) throw error;
    // Library errors may quote the token; only our own leaves.
    throw new NoticeRejected();
  }
}

function appleNotice(payload: JWTPayload & { jti: string }): ProviderNotice {
  let events: unknown = payload.events;
  if (typeof events === "string") {
    try {
      events = JSON.parse(events);
    } catch {
      throw new NoticeRejected();
    }
  }
  const event = record(events);
  if (!event) throw new NoticeRejected();
  const type = event.type;
  const kind = type === "consent-revoked" ? "consent-revoked" : type === "account-delete" || type === "account-deleted" ? "withdraw" : "ignore";
  return { provider: "apple", jti: payload.jti, subject: text(event.sub), eventMs: toMs(event.event_time), kind };
}

function kakaoNotice(payload: JWTPayload & { jti: string }, appId: string): ProviderNotice {
  const events = record(payload.events);
  if (!events) throw new NoticeRejected();
  const [unlink] = Object.entries(events).filter(([type]) => /unlink/i.test(type));
  const event = record(unlink?.[1]);
  const appOf = payload.app_id ?? event?.app_id;
  if (appOf === undefined || String(appOf) !== appId) throw new NoticeRejected();
  const subject = memberNumber(event && record(event.subject)?.sub) ?? memberNumber(payload.sub);
  const kind = !event ? "ignore" : event.reason === OUR_UNLINK ? "ignore" : "withdraw";
  return { provider: "kakao", jti: payload.jti, subject, eventMs: toMs(payload.toe), kind };
}

// @MX:ANCHOR: [AUTO] The only place a provider's withdrawal notice is believed.
// @MX:REASON: A notice that passes removes an account with no confirmation screen; RS256, issuer, audience and Kakao's
// app id are checked before anything is read from it (AC-018 c).
// @MX:SPEC: SPEC-AUTH-001 REQ-018
export function createNoticeVerifiers(settings: NoticeSettings, fetchImpl: Fetch): Partial<Record<NoticeProvider, NoticeVerifier>> {
  const verifiers: Partial<Record<NoticeProvider, NoticeVerifier>> = {};
  const { apple, kakao } = settings;
  if (apple) {
    const keys = remoteKeys("https://appleid.apple.com/auth/keys", fetchImpl);
    verifiers.apple = async (raw) => appleNotice(await verified(raw, keys, APPLE_ISSUER, apple.clientId));
  }
  if (kakao) {
    const keys = remoteKeys("https://kauth.kakao.com/.well-known/jwks.json", fetchImpl);
    verifiers.kakao = async (raw) => kakaoNotice(await verified(raw, keys, KAKAO_ISSUER, kakao.restApiKey), kakao.appId);
  }
  return verifiers;
}
