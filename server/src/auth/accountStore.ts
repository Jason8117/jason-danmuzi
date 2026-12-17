// SPEC-AUTH-001 design.md §6: the port to accounts and logins. Times are milliseconds; tokens appear as hashes only.

export interface SessionRow {
  id: string;
  userId: string;
  /** When the last pair was issued; the login expires REFRESH_IDLE_DAYS later. */
  lastIssuedAt: number;
  revokedAt: number | null;
}

/** One access and refresh token given out together. The pair with the highest `seq` of a login is the current one. */
export interface PairRow {
  sessionId: string;
  seq: number;
  accessExpiresAt: number;
  /** First time the server accepted a token of this pair; null while nobody has used it. */
  usedAt: number | null;
}

export interface NewPair {
  sessionId: string;
  seq: number;
  accessHash: string;
  refreshHash: string;
  accessExpiresAt: number;
}

export interface Account {
  id: string;
  provider: string;
}

export interface ConsentVersions {
  termsVersion: string;
  privacyVersion: string;
}

/** A provider call id hung up again after a failed hang-up, until `until` (design.md §7.1). */
export interface RetryCall {
  id: string;
  until: number;
}

/**
 * design.md §7.1. `userId` is set until the records are erased; `revokeSub` (Kakao) and `revokeToken` (Apple, encrypted)
 * until the provider was told, at most 7 days. `subjectKey` is an HMAC of (provider, sub) and names nobody.
 */
export interface WithdrawalRow {
  id: string;
  userId: string | null;
  provider: string;
  subjectKey: string;
  stage: "erase" | "rewrite" | "notify";
  revokeSub: string | null;
  revokeToken: string | null;
  startedAt: number;
  tries: number;
  nextTryAt: number | null;
  calls: RetryCall[];
}

export interface Identity {
  provider: string;
  subject: string;
  providerToken: string | null;
  /** The provider's clock, seconds: the latest `iat` of a login (design.md §7.2). */
  lastIatSec: number;
}

/** Every step of one transaction; nothing here waits. */
export interface AccountTx {
  /** design.md §3.2, the first line: a refresh token of a withdrawn account. */
  withdrawnToken(hash: string): boolean;
  session(id: string): SessionRow | undefined;
  addSession(session: { id: string; userId: string; at: number }): void;
  setLastIssued(sessionId: string, at: number): void;
  revokeSession(sessionId: string, at: number): void;
  pairByAccess(hash: string): PairRow | undefined;
  pairByRefresh(hash: string): PairRow | undefined;
  addPair(pair: NewPair): void;
  markUsed(sessionId: string, seq: number, at: number): void;
  lastSeq(sessionId: string): number;
  /** Whether a pair issued after `seq` was ever used, expired or not. */
  laterPairUsed(sessionId: string, seq: number): boolean;
  /** Removes logins revoked, or last issued, before these times. */
  deleteSessionsBefore(revokedBefore: number, lastIssuedBefore: number): void;

  addChallenge(challenge: { id: string; provider: string; nonceHash: string; expiresAt: number }): void;
  /** Returns and removes it: a challenge works once. */
  takeChallenge(id: string): { provider: string; nonceHash: string; expiresAt: number } | undefined;
  deleteExpiredLoginData(now: number): void;
  /** False when this ID token was used before. */
  rememberIdToken(hash: string, expiresAt: number): boolean;

  accountByIdentity(provider: string, subject: string): string | undefined;
  addAccount(account: { id: string; provider: string; subject: string; at: number }): void;
  /** Keeps the later of the stored and the new `iat` (provider clock, seconds) and the time of this login. */
  noteLogin(provider: string, subject: string, issuedAtSec: number, at: number): void;
  setProviderToken(provider: string, subject: string, sealed: string): void;
  account(userId: string): Account | undefined;
  hasConsent(userId: string, versions: ConsentVersions): boolean;
  addConsent(userId: string, versions: ConsentVersions, at: number): void;

  // Withdrawals (design.md §7).
  identityOf(userId: string): Identity | undefined;
  identityBySubject(provider: string, subject: string): (Identity & { userId: string }) | undefined;
  hasAnyConsent(userId: string): boolean;
  /** Accounts without any consent whose last login was at or before `at`. */
  unconsentedBefore(at: number): string[];
  sessionIdsOf(userId: string): string[];
  /** The refresh token hashes of every pair of every login of the user, replaced ones too. */
  refreshHashesOf(userId: string): string[];
  revokeSessionsOf(userId: string, at: number): void;
  addWithdrawnTokens(hashes: readonly string[], expiresAt: number): void;
  addWithdrawal(row: WithdrawalRow): void;
  withdrawal(id: string): WithdrawalRow | undefined;
  withdrawals(): WithdrawalRow[];
  withdrawalOfUser(userId: string): WithdrawalRow | undefined;
  withdrawalsOfSubject(subjectKey: string): WithdrawalRow[];
  updateWithdrawal(id: string, change: Partial<Pick<WithdrawalRow, "stage" | "revokeSub" | "revokeToken" | "tries" | "nextTryAt" | "calls">>): void;
  deleteWithdrawal(id: string): void;
  /** Moves today's counts of a withdrawn (provider, sub) to its new account (design.md §7.1). */
  handOverUsage(from: string, to: string): void;
  /** False when this provider notice was handled before. */
  rememberProviderEvent(provider: string, jti: string, at: number): boolean;
  revocationOf(subjectKey: string): { startedAt: number; endedAt: number | null } | undefined;
  noteRevocation(subjectKey: string, startedAt: number, endedAt: number | null): void;
  /** withdrawn_tokens past their date, notice ids after 30 days, revocation times a day after the last call. */
  deleteExpiredWithdrawalData(now: number): void;
}

export interface AccountStore {
  /** Runs `work` as one transaction. Nothing of it stays when it throws, so a refusal that must be kept is returned instead. */
  run<T>(work: (tx: AccountTx) => T): Promise<T>;
}
