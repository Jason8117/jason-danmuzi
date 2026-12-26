import type { PhoneCodeRow, PhoneStore } from "../../auth/phone/phoneVerification.js";
import { type AppDatabase, transaction } from "./database.js";

/** SPEC-AUTH-001 design.md §8: the `phones` and `phone_codes` tables. node:sqlite is synchronous, so every step is too. */
export class SqlitePhoneStore implements PhoneStore {
  constructor(private readonly db: AppDatabase) {}

  verifiedNumber(userId: string): string | undefined {
    const row = this.db.prepare("SELECT phone FROM phones WHERE user_id = ?").get(userId);
    return row ? String(row.phone) : undefined;
  }

  code(userId: string): PhoneCodeRow | undefined {
    const row = this.db
      .prepare("SELECT phone, code_hash AS codeHash, expires_at AS expiresAt, tries FROM phone_codes WHERE user_id = ?")
      .get(userId);
    return row && { phone: String(row.phone), codeHash: String(row.codeHash), expiresAt: Number(row.expiresAt), tries: Number(row.tries) };
  }

  putCode(userId: string, row: PhoneCodeRow): void {
    this.db
      .prepare(
        `INSERT INTO phone_codes (user_id, phone, code_hash, expires_at, tries) VALUES (?, ?, ?, ?, ?)
         ON CONFLICT (user_id) DO UPDATE SET phone = excluded.phone, code_hash = excluded.code_hash,
           expires_at = excluded.expires_at, tries = excluded.tries`,
      )
      .run(userId, row.phone, row.codeHash, row.expiresAt, row.tries);
  }

  addTry(userId: string): number {
    const row = this.db.prepare("UPDATE phone_codes SET tries = tries + 1 WHERE user_id = ? RETURNING tries").get(userId);
    return row ? Number(row.tries) : Number.POSITIVE_INFINITY;
  }

  deleteCode(userId: string): void {
    this.db.prepare("DELETE FROM phone_codes WHERE user_id = ?").run(userId);
  }

  confirm(userId: string, phone: string, at: number): void {
    transaction(this.db, () => {
      // REQ-015: the earlier owner's number goes back to unconfirmed; their records stay theirs.
      this.db.prepare("DELETE FROM phones WHERE phone = ? AND user_id <> ?").run(phone, userId);
      this.db
        .prepare(
          "INSERT INTO phones (user_id, phone, verified_at) VALUES (?, ?, ?) ON CONFLICT (user_id) DO UPDATE SET phone = excluded.phone, verified_at = excluded.verified_at",
        )
        .run(userId, phone, at);
      this.db.prepare("DELETE FROM phone_codes WHERE user_id = ?").run(userId);
    });
  }

  deleteExpiredCodes(now: number): void {
    this.db.prepare("DELETE FROM phone_codes WHERE expires_at <= ?").run(now);
  }
}
