import type { Account, AccountStore, AccountTx, ConsentVersions, Identity, PairRow, SessionRow, WithdrawalRow } from "../../auth/accountStore.js";
import { type AppDatabase, transaction } from "./database.js";

const PAIR = "SELECT session_id AS sessionId, seq, access_expires_at AS accessExpiresAt, used_at AS usedAt FROM token_pairs";

/**
 * SPEC-AUTH-001 REQ-004~007: accounts, logins and consents. Written at once, unlike the record stores: an answer that
 * carries a token must not be sent before the token is stored.
 */
export class SqliteAccountStore implements AccountStore {
  private readonly tx: AccountTx;

  /** `usage` moves the counts of a withdrawn (provider, sub) to its new account; without it they stay where they are. */
  constructor(
    private readonly db: AppDatabase,
    usage?: { handOver(from: string, to: string): void },
  ) {
    this.tx = steps(db, usage);
  }

  async run<T>(work: (tx: AccountTx) => T): Promise<T> {
    return transaction(this.db, () => work(this.tx));
  }
}

/** The move command asks before an account exists in this process (design.md §6). */
export function hasConsent(db: AppDatabase, userId: string, versions: ConsentVersions): boolean {
  return (
    db
      .prepare("SELECT 1 FROM consents WHERE user_id = ? AND terms_version = ? AND privacy_version = ?")
      .get(userId, versions.termsVersion, versions.privacyVersion) !== undefined
  );
}

const DAY_MS = 24 * 60 * 60 * 1000;
const WITHDRAWAL = `SELECT id, user_id AS userId, provider, subject_key AS subjectKey, stage, revoke_sub AS revokeSub,
  revoke_token AS revokeToken, started_at AS startedAt, tries, next_try_at AS nextTryAt, calls FROM withdrawals`;
const IDENTITY = "SELECT provider, sub AS subject, provider_token AS providerToken, last_iat AS lastIatSec, user_id AS userId FROM identities";
const COLUMNS = { stage: "stage", revokeSub: "revoke_sub", revokeToken: "revoke_token", tries: "tries", nextTryAt: "next_try_at", calls: "calls" } as const;

function withdrawalOf(row: Record<string, unknown> | undefined): WithdrawalRow | undefined {
  return row && ({ ...row, calls: JSON.parse(String(row.calls)) } as WithdrawalRow);
}

function steps(db: AppDatabase, usage?: { handOver(from: string, to: string): void }): AccountTx {
  const sql = (text: string) => db.prepare(text);
  const session = sql("SELECT id, user_id AS userId, last_issued_at AS lastIssuedAt, revoked_at AS revokedAt FROM sessions WHERE id = ?");
  const addSession = sql("INSERT INTO sessions (id, user_id, created_at, last_issued_at) VALUES (?, ?, ?, ?)");
  const setLastIssued = sql("UPDATE sessions SET last_issued_at = ? WHERE id = ?");
  const revokeSession = sql("UPDATE sessions SET revoked_at = ? WHERE id = ? AND revoked_at IS NULL");
  const byAccess = sql(`${PAIR} WHERE access_hash = ?`);
  const byRefresh = sql(`${PAIR} WHERE refresh_hash = ?`);
  const addPair = sql("INSERT INTO token_pairs (session_id, seq, access_hash, refresh_hash, access_expires_at) VALUES (?, ?, ?, ?, ?)");
  const markUsed = sql("UPDATE token_pairs SET used_at = ? WHERE session_id = ? AND seq = ? AND used_at IS NULL");
  const lastSeq = sql("SELECT coalesce(max(seq), 0) AS seq FROM token_pairs WHERE session_id = ?");
  const laterUsed = sql("SELECT 1 FROM token_pairs WHERE session_id = ? AND seq > ? AND used_at IS NOT NULL LIMIT 1");
  const deleteSessions = sql("DELETE FROM sessions WHERE revoked_at < ? OR last_issued_at < ?");
  const addChallenge = sql("INSERT INTO challenges (id, provider, nonce_hash, expires_at) VALUES (?, ?, ?, ?)");
  const takeChallenge = sql("DELETE FROM challenges WHERE id = ? RETURNING provider, nonce_hash AS nonceHash, expires_at AS expiresAt");
  const deleteChallenges = sql("DELETE FROM challenges WHERE expires_at <= ?");
  const deleteIdTokens = sql("DELETE FROM used_id_tokens WHERE expires_at <= ?");
  const rememberIdToken = sql("INSERT INTO used_id_tokens (hash, expires_at) VALUES (?, ?) ON CONFLICT DO NOTHING");
  const byIdentity = sql("SELECT user_id AS userId FROM identities WHERE provider = ? AND sub = ?");
  const addAccount = sql("INSERT INTO accounts (id, created_at) VALUES (?, ?)");
  const addIdentity = sql("INSERT INTO identities (provider, sub, user_id, last_login_at) VALUES (?, ?, ?, ?)");
  const noteLogin = sql("UPDATE identities SET last_iat = max(last_iat, ?), last_login_at = ? WHERE provider = ? AND sub = ?");
  const setProviderToken = sql("UPDATE identities SET provider_token = ? WHERE provider = ? AND sub = ?");
  const account = sql("SELECT user_id AS id, provider FROM identities WHERE user_id = ?");
  const addConsent = sql(
    "INSERT INTO consents (user_id, terms_version, privacy_version, over_14, agreed_at) VALUES (?, ?, ?, 1, ?) ON CONFLICT DO NOTHING",
  );
  const withdrawn = sql("SELECT 1 FROM withdrawn_tokens WHERE hash = ?");
  const identityOf = sql(`${IDENTITY} WHERE user_id = ?`);
  const identityBySubject = sql(`${IDENTITY} WHERE provider = ? AND sub = ?`);
  const anyConsent = sql("SELECT 1 FROM consents WHERE user_id = ? LIMIT 1");
  const unconsented = sql("SELECT user_id AS id FROM identities i WHERE last_login_at <= ? AND NOT EXISTS (SELECT 1 FROM consents c WHERE c.user_id = i.user_id)");
  const sessionIds = sql("SELECT id FROM sessions WHERE user_id = ?");
  const refreshHashes = sql("SELECT refresh_hash AS hash FROM token_pairs WHERE session_id IN (SELECT id FROM sessions WHERE user_id = ?)");
  const revokeAll = sql("UPDATE sessions SET revoked_at = ? WHERE user_id = ? AND revoked_at IS NULL");
  const addWithdrawn = sql("INSERT INTO withdrawn_tokens (hash, expires_at) VALUES (?, ?) ON CONFLICT DO NOTHING");
  const addWithdrawal = sql(
    "INSERT INTO withdrawals (id, user_id, provider, subject_key, stage, revoke_sub, revoke_token, started_at, tries, next_try_at, calls) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
  );
  const withdrawal = sql(`${WITHDRAWAL} WHERE id = ?`);
  const allWithdrawals = sql(`${WITHDRAWAL} ORDER BY started_at`);
  const withdrawalOfUser = sql(`${WITHDRAWAL} WHERE user_id = ?`);
  const withdrawalsOfSubject = sql(`${WITHDRAWAL} WHERE subject_key = ?`);
  const deleteWithdrawal = sql("DELETE FROM withdrawals WHERE id = ?");
  const addEvent = sql("INSERT INTO provider_events (provider, jti, received_at) VALUES (?, ?, ?) ON CONFLICT DO NOTHING");
  const revocation = sql("SELECT started_at AS startedAt, ended_at AS endedAt FROM provider_revocations WHERE subject = ?");
  const noteRevocation = sql(
    "INSERT INTO provider_revocations (subject, started_at, ended_at) VALUES (?, ?, ?) ON CONFLICT (subject) DO UPDATE SET started_at = excluded.started_at, ended_at = excluded.ended_at",
  );
  const expiredTokens = sql("DELETE FROM withdrawn_tokens WHERE expires_at <= ?");
  const expiredEvents = sql("DELETE FROM provider_events WHERE received_at <= ?");
  const expiredRevocations = sql("DELETE FROM provider_revocations WHERE started_at <= ?");
  return {
    withdrawnToken: (hash) => withdrawn.get(hash) !== undefined,
    session: (id) => session.get(id) as unknown as SessionRow | undefined,
    addSession: ({ id, userId, at }) => void addSession.run(id, userId, at, at),
    setLastIssued: (id, at) => void setLastIssued.run(at, id),
    revokeSession: (id, at) => void revokeSession.run(at, id),
    pairByAccess: (hash) => byAccess.get(hash) as unknown as PairRow | undefined,
    pairByRefresh: (hash) => byRefresh.get(hash) as unknown as PairRow | undefined,
    addPair: (pair) => void addPair.run(pair.sessionId, pair.seq, pair.accessHash, pair.refreshHash, pair.accessExpiresAt),
    markUsed: (id, seq, at) => void markUsed.run(at, id, seq),
    lastSeq: (id) => Number(lastSeq.get(id)?.seq),
    laterPairUsed: (id, seq) => laterUsed.get(id, seq) !== undefined,
    deleteSessionsBefore: (revoked, lastIssued) => void deleteSessions.run(revoked, lastIssued),
    addChallenge: ({ id, provider, nonceHash, expiresAt }) => void addChallenge.run(id, provider, nonceHash, expiresAt),
    takeChallenge: (id) => takeChallenge.get(id) as unknown as ReturnType<AccountTx["takeChallenge"]>,
    deleteExpiredLoginData: (now) => {
      deleteChallenges.run(now);
      deleteIdTokens.run(now);
    },
    rememberIdToken: (hash, expiresAt) => Number(rememberIdToken.run(hash, expiresAt).changes) === 1,
    accountByIdentity: (provider, subject) => byIdentity.get(provider, subject)?.userId as string | undefined,
    addAccount: ({ id, provider, subject, at }) => {
      addAccount.run(id, new Date(at).toISOString());
      addIdentity.run(provider, subject, id, at);
    },
    noteLogin: (provider, subject, iat, at) => void noteLogin.run(iat, at, provider, subject),
    setProviderToken: (provider, subject, sealed) => void setProviderToken.run(sealed, provider, subject),
    account: (userId) => account.get(userId) as unknown as Account | undefined,
    hasConsent: (userId, versions) => hasConsent(db, userId, versions),
    addConsent: (userId, versions, at) => void addConsent.run(userId, versions.termsVersion, versions.privacyVersion, new Date(at).toISOString()),
    identityOf: (userId) => {
      const row = identityOf.get(userId) as (Identity & { userId?: string }) | undefined;
      if (!row) return undefined;
      const { userId: _owner, ...identity } = row;
      return identity;
    },
    identityBySubject: (provider, subject) => identityBySubject.get(provider, subject) as unknown as (Identity & { userId: string }) | undefined,
    hasAnyConsent: (userId) => anyConsent.get(userId) !== undefined,
    unconsentedBefore: (at) => unconsented.all(at).map((row) => String(row.id)),
    sessionIdsOf: (userId) => sessionIds.all(userId).map((row) => String(row.id)),
    refreshHashesOf: (userId) => refreshHashes.all(userId).map((row) => String(row.hash)),
    revokeSessionsOf: (userId, at) => void revokeAll.run(at, userId),
    addWithdrawnTokens: (hashes, expiresAt) => {
      for (const hash of hashes) addWithdrawn.run(hash, expiresAt);
    },
    addWithdrawal: (row) =>
      void addWithdrawal.run(row.id, row.userId, row.provider, row.subjectKey, row.stage, row.revokeSub, row.revokeToken, row.startedAt, row.tries, row.nextTryAt, JSON.stringify(row.calls)),
    withdrawal: (id) => withdrawalOf(withdrawal.get(id)),
    withdrawals: () => allWithdrawals.all().map((row) => withdrawalOf(row)!),
    withdrawalOfUser: (userId) => withdrawalOf(withdrawalOfUser.get(userId)),
    withdrawalsOfSubject: (key) => withdrawalsOfSubject.all(key).map((row) => withdrawalOf(row)!),
    updateWithdrawal: (id, change) => {
      for (const [field, value] of Object.entries(change)) {
        const column = COLUMNS[field as keyof typeof COLUMNS];
        db.prepare(`UPDATE withdrawals SET ${column} = ? WHERE id = ?`).run(field === "calls" ? JSON.stringify(value) : (value as string | number | null), id);
      }
    },
    deleteWithdrawal: (id) => void deleteWithdrawal.run(id),
    handOverUsage: (from, to) => usage?.handOver(from, to),
    rememberProviderEvent: (provider, jti, at) => Number(addEvent.run(provider, jti, at).changes) === 1,
    revocationOf: (key) => revocation.get(key) as unknown as { startedAt: number; endedAt: number | null } | undefined,
    noteRevocation: (key, startedAt, endedAt) => void noteRevocation.run(key, startedAt, endedAt),
    deleteExpiredWithdrawalData: (now) => {
      expiredTokens.run(now);
      expiredEvents.run(now - 30 * DAY_MS);
      expiredRevocations.run(now - DAY_MS);
    },
  };
}
