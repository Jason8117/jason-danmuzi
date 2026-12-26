import { AccountService } from "./auth/accounts.js";
import type { AccountStore } from "./auth/accountStore.js";
import type { Fetch } from "./auth/identity/limitedFetch.js";
import { createProviders } from "./auth/identity/providers.js";
import { ipKey, RateLimit } from "./auth/rateLimit.js";
import { deriveKey } from "./auth/secrets.js";
import { FakePhoneCodeSender, type PhoneCodeSender, SolapiCodeSender } from "./auth/phone/phoneCodeSender.js";
import { type PhoneGate, type PhoneStore, PhoneVerificationService } from "./auth/phone/phoneVerification.js";
import type { DailyUsage } from "./domain/userQuota.js";
import { SessionService } from "./auth/session.js";
import { SessionStreams } from "./auth/sessionStreams.js";
import { WithdrawalState } from "./auth/withdrawal.js";
import type { AppConfig } from "./config.js";
import type { Logger } from "./logger.js";

/** Everything buildApp needs to run in accounts mode. */
export interface AccountsAuth {
  accounts: AccountService;
  sessions: SessionService;
  streams: SessionStreams;
  /** Users being withdrawn and revocations on their way (design.md §7.1, §7.2); memory only. */
  state: WithdrawalState;
  /** The provider HTTP and the clock the login service uses; the withdrawal tells the providers with the same. */
  fetch: Fetch;
  clock: () => number;
  /** Proxies whose X-Forwarded-For is believed (TRUST_PROXY); undefined means the connection's own address counts. */
  trustProxy: string[] | undefined;
  /** Counts one attempt of this kind from this address; returns the seconds to wait, or 0. */
  attempt(kind: "challenge" | "login" | "refresh" | "phone", ip: string): number;
  /** SPEC-AUTH-001 REQ-015: wired when a text-message sender is set and the phone tables are given. */
  phones?: PhoneVerificationService;
  /** Confirmed numbers for CallService (REQ-016); wired whenever the phone tables are given, sender or not. */
  phoneGate?: PhoneGate;
}

export interface AccountsAuthOptions {
  logger: Logger;
  fetch?: Fetch;
  clock?: () => number;
  /** The accounts storage's phone tables and day counts (design.md §8); without them no number can be confirmed. */
  phoneStore?: { phones: PhoneStore; usage: DailyUsage };
  /** Test seam: replaces the sender the settings name. */
  phoneSender?: PhoneCodeSender;
}

/** What the operator should know at the start of an accounts server. Names settings, never values. */
export function startWarnings(config: Pick<AppConfig, "accounts" | "PUBLIC_BASE_URL">): string[] {
  if (!config.accounts) return [];
  return [
    ...(config.accounts.providers.fake ? ["FAKE_LOGIN is on: anyone who can reach this server can log in. Practice only."] : []),
    ...(config.accounts.sms && "fake" in config.accounts.sms ? ["FAKE_SMS is on: every phone code is 000000 and no message is sent. Practice only."] : []),
    // Behind a proxy or tunnel every request comes from its address, so one client could use up everyone's attempts.
    ...(config.PUBLIC_BASE_URL && !config.accounts.trustProxy
      ? ["PUBLIC_BASE_URL is set without TRUST_PROXY: if a proxy or tunnel is in front, all users share one attempt limit and one client can keep everyone from logging in or refreshing."]
      : []),
  ];
}

/** SPEC-AUTH-001 design.md §3: the login service of AUTH_MODE=accounts. `fetch` and `clock` are for tests. */
export async function createAccountsAuth(
  config: Pick<AppConfig, "accounts" | "consentVersions">,
  store: AccountStore,
  { logger, fetch = (url, init) => globalThis.fetch(url, init), clock = Date.now, phoneStore, phoneSender }: AccountsAuthOptions,
): Promise<AccountsAuth> {
  const settings = config.accounts;
  if (!settings) throw new Error("AUTH_MODE is not accounts");
  const streams = new SessionStreams(clock);
  const sender = phoneSender ?? (settings.sms && ("fake" in settings.sms ? new FakePhoneCodeSender() : new SolapiCodeSender(settings.sms.solapi, fetch, clock)));
  const verification =
    phoneStore &&
    new PhoneVerificationService(phoneStore.phones, sender ?? new FakePhoneCodeSender(), {
      codeKey: deriveKey(settings.secret, "phone-code"),
      subjectKey: deriveKey(settings.secret, "phone-subject"),
      usage: phoneStore.usage,
      clock,
      logger,
    });
  const phones = sender ? verification : undefined;
  const state = new WithdrawalState();
  const options = {
    accessTtlMs: settings.accessTtlMs,
    refreshIdleMs: settings.refreshIdleMs,
    refreshesPerMinute: settings.refreshesPerMinute,
    clock,
    streams,
    logger,
    versions: config.consentVersions,
    providerTokenKey: deriveKey(settings.secret, "provider-token"),
    subjectKey: deriveKey(settings.secret, "subject"),
    revoking: state.revoking,
    ...(phones && { phones }),
  };
  const sessions = new SessionService(store, options);
  const accounts = new AccountService(store, sessions, await createProviders(settings.providers, fetch), options);
  const limits = {
    challenge: new RateLimit(settings.attemptsPerIp, 60_000, clock),
    login: new RateLimit(settings.attemptsPerIp, 60_000, clock),
    refresh: new RateLimit(settings.attemptsPerIp, 60_000, clock),
    phone: new RateLimit(settings.attemptsPerIp, 60_000, clock),
  };
  return {
    accounts,
    sessions,
    streams,
    state,
    fetch,
    clock,
    trustProxy: settings.trustProxy,
    attempt: (kind, ip) => limits[kind].take(ipKey(ip)),
    ...(phones && { phones }),
    ...(verification && { phoneGate: verification }),
  };
}
