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
}

export interface AccountStore {
  /** Runs `work` as one transaction. Nothing of it stays when it throws, so a refusal that must be kept is returned instead. */
  run<T>(work: (tx: AccountTx) => T): Promise<T>;
}
