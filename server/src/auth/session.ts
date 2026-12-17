import { randomUUID } from "node:crypto";
import type { AccountStore, AccountTx } from "./accountStore.js";
import type { Authenticator, AuthRequest } from "./authenticator.js";
import { accountWithdrawn, type AuthError, sessionExpired, sessionRevoked, tokenExpired, tooManyRequests } from "./errors.js";
import type { Principal } from "./principal.js";
import { RateLimit } from "./rateLimit.js";
import { hashOf, newToken } from "./secrets.js";
import type { SessionStreams } from "./sessionStreams.js";

const DAY_MS = 24 * 60 * 60 * 1000;
/** Records of an ended login stay this long, so a late token still gets the right answer (design.md §3.2). */
const KEEP_ENDED_MS = 90 * DAY_MS;

export interface TokenPair {
  accessToken: string;
  accessExpiresAt: string;
  refreshToken: string;
}

export interface SessionOptions {
  accessTtlMs: number;
  refreshIdleMs: number;
  /** Per login (design.md §3.2). */
  refreshesPerMinute: number;
  clock: () => number;
  streams: SessionStreams;
  logger: { info(data: object, message: string): void; warn(data: object, message: string): void };
}

type Refreshed = { tokens: TokenPair; reissued: boolean } | { refuse: AuthError; ended?: string };

/** SPEC-AUTH-001 REQ-005~007, design.md §3.2: Kolbi's own tokens. A login is a family of pairs; the last one is current. */
export class SessionService implements Authenticator {
  private readonly refreshLimit: RateLimit;
  private reissues = 0;

  constructor(
    private readonly store: AccountStore,
    private readonly options: SessionOptions,
  ) {
    this.refreshLimit = new RateLimit(options.refreshesPerMinute, 60_000, options.clock);
  }

  /** Header only: an access token never travels in a URL. */
  async authenticate({ headers }: AuthRequest): Promise<Principal | null> {
    const header = headers.authorization;
    if (typeof header !== "string" || !header.startsWith("Bearer ")) return null;
    const hash = hashOf(header.slice(7));
    const now = this.options.clock();
    const found = await this.store.run((tx): Principal | AuthError | null => {
      const pair = tx.pairByAccess(hash);
      const session = pair && tx.session(pair.sessionId);
      if (!pair || !session) return null;
      // Until its records are gone; then the login is gone too, and the refresh says account_withdrawn (AC-007 b).
      if (tx.withdrawalOfUser(session.userId)) return accountWithdrawn();
      if (session.revokedAt !== null) return sessionRevoked();
      // A token of an older pair is as good as expired: the app has, or can get, a newer one.
      if (pair.seq !== tx.lastSeq(session.id) || now >= pair.accessExpiresAt) return tokenExpired();
      // Before the request is handled: reuse of the previous token is judged by this (AC-006 c).
      if (pair.usedAt === null) tx.markUsed(session.id, pair.seq, now);
      return {
        tenantId: "first-party",
        appId: "kolbi-app",
        userId: session.userId,
        scopes: [],
        via: "user-session",
        session: { id: session.id, accessExpiresAt: pair.accessExpiresAt },
      };
    });
    if (found instanceof Error) throw found;
    return found;
  }

  /** Part of the login transaction. */
  start(tx: AccountTx, userId: string): TokenPair {
    const now = this.options.clock();
    const id = randomUUID();
    tx.addSession({ id, userId, at: now });
    return this.issue(tx, id, now);
  }

  // @MX:ANCHOR: [AUTO] The refresh table of design.md §3.2, top to bottom, in one transaction.
  // @MX:REASON: Order matters: checking expiry before reuse would let a thief's login outlive the owner's return (AC-006 g),
  // and a lost answer must not log the user out (AC-006 b). withdrawn_tokens comes first: those logins are gone (AC-017 i).
  // @MX:SPEC: SPEC-AUTH-001 REQ-006
  async refresh(refreshToken: string): Promise<TokenPair> {
    const hash = hashOf(refreshToken);
    const now = this.options.clock();
    const result = await this.store.run((tx): Refreshed => {
      if (tx.withdrawnToken(hash)) return { refuse: accountWithdrawn() };
      const pair = tx.pairByRefresh(hash);
      const session = pair && tx.session(pair.sessionId);
      if (!pair || !session) return { refuse: sessionExpired() };
      if (session.revokedAt !== null) return { refuse: sessionRevoked() };
      if (tx.laterPairUsed(session.id, pair.seq)) {
        tx.revokeSession(session.id, now);
        return { refuse: sessionRevoked(), ended: session.id };
      }
      if (now - session.lastIssuedAt >= this.options.refreshIdleMs) return { refuse: sessionExpired() };
      const wait = this.refreshLimit.take(session.id);
      if (wait) return { refuse: tooManyRequests(wait) };
      const reissued = pair.seq !== tx.lastSeq(session.id);
      if (pair.usedAt === null) tx.markUsed(session.id, pair.seq, now);
      return { tokens: this.issue(tx, session.id, now), reissued };
    });
    if ("refuse" in result) {
      if (result.ended) {
        this.options.streams.endSession(result.ended);
        this.options.logger.warn({}, "A refresh token was used again after its successor; the login was ended");
      }
      throw result.refuse;
    }
    if (result.reissued) this.options.logger.info({ count: ++this.reissues }, "New tokens were given for a replaced refresh token");
    return result.tokens;
  }

  /** Logout, and the login a new one replaces. */
  async end(sessionId: string): Promise<void> {
    await this.store.run((tx) => tx.revokeSession(sessionId, this.options.clock()));
    this.options.streams.endSession(sessionId);
  }

  /** Part of the login transaction: ends the login `refreshToken` belongs to, whatever state it is in (design.md §3.1). */
  replace(tx: AccountTx, refreshToken: string): string | undefined {
    const pair = tx.pairByRefresh(hashOf(refreshToken));
    if (pair) tx.revokeSession(pair.sessionId, this.options.clock());
    return pair?.sessionId;
  }

  deleteOld(tx: AccountTx): void {
    const now = this.options.clock();
    tx.deleteSessionsBefore(now - KEEP_ENDED_MS, now - this.options.refreshIdleMs - KEEP_ENDED_MS);
  }

  private issue(tx: AccountTx, sessionId: string, now: number): TokenPair {
    const accessToken = newToken();
    const refreshToken = newToken();
    const accessExpiresAt = now + this.options.accessTtlMs;
    tx.addPair({ sessionId, seq: tx.lastSeq(sessionId) + 1, accessHash: hashOf(accessToken), refreshHash: hashOf(refreshToken), accessExpiresAt });
    tx.setLastIssued(sessionId, now);
    return { accessToken, accessExpiresAt: new Date(accessExpiresAt).toISOString(), refreshToken };
  }
}
