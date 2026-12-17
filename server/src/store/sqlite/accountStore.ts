import type { Account, AccountStore, AccountTx, ConsentVersions, PairRow, SessionRow } from "../../auth/accountStore.js";
import { type AppDatabase, transaction } from "./database.js";

const PAIR = "SELECT session_id AS sessionId, seq, access_expires_at AS accessExpiresAt, used_at AS usedAt FROM token_pairs";

/**
 * SPEC-AUTH-001 REQ-004~007: accounts, logins and consents. Written at once, unlike the record stores: an answer that
 * carries a token must not be sent before the token is stored.
 */
export class SqliteAccountStore implements AccountStore {
  private readonly tx: AccountTx;

  constructor(private readonly db: AppDatabase) {
    this.tx = steps(db);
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

function steps(db: AppDatabase): AccountTx {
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
  };
}
