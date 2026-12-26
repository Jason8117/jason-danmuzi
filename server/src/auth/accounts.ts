import { randomUUID } from "node:crypto";
import type { Account, AccountStore, ConsentVersions } from "./accountStore.js";
import { AuthError, invalidLogin, withdrawalInProgress } from "./errors.js";
import type { IdentityProvider } from "./identity/identityProvider.js";
import { hashOf, newToken, seal, subjectKeyOf } from "./secrets.js";
import type { SessionOptions, SessionService, TokenPair } from "./session.js";

const CHALLENGE_MS = 10 * 60_000;
const CLEANUP_EVERY_MS = 60 * 60_000;

export interface AccountView {
  id: string;
  /** How this account logs in; one way per account (OD-8). */
  provider: string;
  /** True when this server can confirm phone numbers (a text-message sender is set, design.md §8). */
  phoneVerification: boolean;
  /** The confirmed number, masked as 010-****-1234; absent while none is confirmed. */
  phone?: string;
  /** The versions POST /v1/account/consents must name. */
  consent: ConsentVersions;
}

/** Steps left; the app skips names it does not know, and "name" when the phone already has one. */
export type NextStep = "consent" | "phone" | "name";

export interface LoginRequest {
  provider: string;
  challengeId: string;
  idToken: string;
  authorizationCode?: string | undefined;
  previousRefreshToken?: string | undefined;
}

export interface AccountsOptions extends SessionOptions {
  versions: ConsentVersions;
  /** Encrypts Apple's refresh token; made from AUTH_SECRET for this use only. */
  providerTokenKey: Uint8Array;
  /** Names a (provider, sub) without saying who (subjectKeyOf); made from AUTH_SECRET for this use only. */
  subjectKey: Uint8Array;
  /** Revocations on their way to a provider (design.md §7.2). */
  revoking?: ReadonlySet<string>;
  /** SPEC-AUTH-001 REQ-015: present when the server can confirm numbers; the view asks it for the masked one. */
  phones?: { maskedNumber(userId: string): string | undefined };
}

/** A login on a phone that still held a token of a withdrawn account (design.md §3.1, §9.4). */
export type PreviousLogin = "withdrawn";

/** What a provider token is bound to when it is encrypted; PR②c opens it with the same value. */
export const providerTokenContext = (provider: string, subject: string) => JSON.stringify([provider, subject]);

/** SPEC-AUTH-001 REQ-003, REQ-004, design.md §3.1: login, account and consent. */
export class AccountService {
  private readonly providers: ReadonlyMap<string, IdentityProvider>;
  private cleanedAt = Number.NEGATIVE_INFINITY;

  constructor(
    private readonly store: AccountStore,
    private readonly sessions: SessionService,
    providers: readonly IdentityProvider[],
    private readonly options: AccountsOptions,
  ) {
    this.providers = new Map(providers.map((provider) => [provider.name, provider]));
  }

  get providerNames(): string[] {
    return [...this.providers.keys()];
  }

  /** The withdrawal asks Apple's provider to revoke a token. */
  provider(name: string): IdentityProvider | undefined {
    return this.providers.get(name);
  }

  /** `practiceUser` asks the practice provider for the ID token a phone would get; other providers refuse it. */
  async challenge(providerName: string, practiceUser?: string): Promise<{ challengeId: string; nonce: string; idToken?: string }> {
    const provider = this.providerOf(providerName);
    if (practiceUser !== undefined && !provider.practiceToken) throw new AuthError(400, "invalid_request", "practiceUser is for the practice login");
    const now = this.options.clock();
    const id = randomUUID();
    const nonce = newToken();
    await this.store.run((tx) => {
      tx.deleteExpiredLoginData(now);
      if (Math.abs(now - this.cleanedAt) >= CLEANUP_EVERY_MS) {
        this.sessions.deleteOld(tx);
        this.cleanedAt = now;
      }
      tx.addChallenge({ id, provider: provider.name, nonceHash: hashOf(nonce), expiresAt: now + CHALLENGE_MS });
    });
    const idToken = practiceUser === undefined ? undefined : await provider.practiceToken!(practiceUser, nonce, now);
    return { challengeId: id, nonce, ...(idToken && { idToken }) };
  }

  // @MX:ANCHOR: [AUTO] The only way an account or a login comes into being.
  // @MX:REASON: The account is chosen by (provider, sub) of the verified token alone; matching e-mails or numbers would let
  // one person into another's account (REQ-004). The challenge is spent first, so a failed try cannot be repeated on it.
  // @MX:SPEC: SPEC-AUTH-001 REQ-003, REQ-004
  async login(request: LoginRequest): Promise<TokenPair & { account: AccountView; next: NextStep[]; previousLogin?: PreviousLogin }> {
    const provider = this.providerOf(request.provider);
    const { clock, logger, streams } = this.options;
    const challenge = await this.store.run((tx) => tx.takeChallenge(request.challengeId));
    if (!challenge || challenge.provider !== provider.name || clock() >= challenge.expiresAt) throw invalidLogin();
    const identity = await provider.verify(request.idToken, challenge.nonceHash, clock());

    const now = clock();
    const result = await this.store.run((tx) => {
      if (!tx.rememberIdToken(identity.tokenHash, identity.expiresAtSec * 1000)) return undefined;
      let userId = tx.accountByIdentity(provider.name, identity.subject);
      // design.md §7.2: neither into the account being erased nor a new one beside it.
      if (userId && tx.withdrawalOfUser(userId)) return { refuse: withdrawalInProgress() };
      if (!userId) {
        const key = subjectKeyOf(this.options.subjectKey, provider.name, identity.subject);
        const left = tx.withdrawalsOfSubject(key);
        if (left.some((row) => row.stage !== "notify") || this.options.revoking?.has(key)) return { refuse: withdrawalInProgress() };
        // A revocation called now would cut the new login's link too (design.md §7.2): the rest of it is dropped.
        for (const row of left) {
          if (row.calls.length > 0) tx.updateWithdrawal(row.id, { revokeSub: null, revokeToken: null });
          else tx.deleteWithdrawal(row.id);
        }
        userId = randomUUID();
        tx.addAccount({ id: userId, provider: provider.name, subject: identity.subject, at: now });
        // Leaving and joining again on the same day gives no new limits (design.md §7.1).
        tx.handOverUsage(key, userId);
      }
      tx.noteLogin(provider.name, identity.subject, identity.issuedAtSec, now);
      const previous = request.previousRefreshToken;
      const replaced = previous === undefined ? undefined : this.sessions.replace(tx, previous);
      const withdrawn = previous !== undefined && tx.withdrawnToken(hashOf(previous));
      const tokens = this.sessions.start(tx, userId);
      return {
        tokens,
        replaced,
        ...this.viewOf({ id: userId, provider: provider.name }, tx.hasConsent(userId, this.options.versions)),
        ...(withdrawn && { previousLogin: "withdrawn" as const }),
      };
    });
    if (!result) throw invalidLogin();
    if ("refuse" in result) throw result.refuse;
    if (result.replaced) streams.endSession(result.replaced);

    if (provider.exchangeCode) {
      // The login stands whatever happens here; an earlier token stays, and the next Apple login tries again (design.md §3.1).
      const stored = await this.keepProviderToken(provider, request.authorizationCode, identity.subject).catch(() => false);
      if (!stored) logger.warn({ provider: provider.name }, "No provider token for a later withdrawal was received");
    }
    const { replaced: _replaced, tokens, ...rest } = result;
    return { ...tokens, ...rest };
  }

  async view(userId: string): Promise<AccountView & { next: NextStep[] }> {
    const { account, next } = await this.store.run((tx) => {
      const found = tx.account(userId);
      if (!found) throw new Error("An authenticated user has no account");
      return this.viewOf(found, tx.hasConsent(userId, this.options.versions));
    });
    return { ...account, next };
  }

  /** The caller has checked that the user is 14 or older. Only the versions the server has now can be agreed to. */
  async consent(userId: string, versions: ConsentVersions): Promise<AccountView & { next: NextStep[] }> {
    const { termsVersion, privacyVersion } = this.options.versions;
    if (versions.termsVersion !== termsVersion || versions.privacyVersion !== privacyVersion) {
      throw new AuthError(409, "consent_outdated", "The terms have changed; read the current version");
    }
    await this.store.run((tx) => tx.addConsent(userId, this.options.versions, this.options.clock()));
    return this.view(userId);
  }

  async requireConsent(userId: string): Promise<void> {
    if (await this.store.run((tx) => tx.hasConsent(userId, this.options.versions))) return;
    throw new AuthError(403, "consent_required", "Agree to the terms first");
  }

  private async keepProviderToken(provider: IdentityProvider, code: string | undefined, subject: string): Promise<boolean> {
    const token = code && (await provider.exchangeCode!(code, subject, this.options.clock()));
    if (!token) return false;
    const sealed = seal(this.options.providerTokenKey, token, providerTokenContext(provider.name, subject));
    await this.store.run((tx) => tx.setProviderToken(provider.name, subject, sealed));
    return true;
  }

  private viewOf(account: Account, consented: boolean): { account: AccountView; next: NextStep[] } {
    const { phones } = this.options;
    const phone = phones?.maskedNumber(account.id);
    return {
      account: { id: account.id, provider: account.provider, phoneVerification: phones !== undefined, ...(phone && { phone }), consent: this.options.versions },
      // design.md §3.1: "phone" only from a server that can confirm numbers, and only while none is confirmed.
      next: [...(consented ? [] : (["consent"] as const)), ...(phones && !phone ? (["phone"] as const) : []), "name"],
    };
  }

  private providerOf(name: string): IdentityProvider {
    const provider = this.providers.get(name);
    if (!provider) throw new AuthError(400, "unknown_provider", "This login method is not available");
    return provider;
  }
}
