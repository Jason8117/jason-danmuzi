import { createHmac, randomInt, timingSafeEqual } from "node:crypto";
import { type DailyUsage, SERVER_SUBJECT } from "../../domain/userQuota.js";
import { normalizePhoneNumber } from "../../domain/phone.js";
import { AuthError, tooManyRequests } from "../errors.js";
import { ipKey, RateLimit } from "../rateLimit.js";
import type { PhoneCodeSender } from "./phoneCodeSender.js";

// SPEC-AUTH-001 REQ-015, REQ-016, REQ-025, design.md §8: confirming that a user holds a Korean mobile number.

const CODE_TTL_MS = 3 * 60_000;
const MAX_TRIES = 5;
/** design.md §8 (owner decision): per Seoul day, a number, an account, an address and the whole server. */
export const SMS_LIMITS = { perNumber: 5, perAccount: 5, perIp: 100, server: 500 } as const;
const WARN_AT = SMS_LIMITS.server * 0.8;

/** A code waiting to be typed; the number is kept only until it is confirmed or the code goes. */
export interface PhoneCodeRow {
  phone: string;
  codeHash: string;
  expiresAt: number;
  tries: number;
}

// @MX:NOTE: [AUTO] Synchronous on purpose: CallService asks verifiedNumber inside the step that starts a call (plan §B).
// @MX:SPEC: SPEC-AUTH-001 REQ-016
/** The `phones` and `phone_codes` tables. Every method is one synchronous step. */
export interface PhoneStore {
  /** With `vendorOnly`, a number confirmed with the practice codes ([FAKE_SENDER]) is no number (PR④ review S1). */
  verifiedNumber(userId: string, vendorOnly: boolean): string | undefined;
  code(userId: string): PhoneCodeRow | undefined;
  /** A new code replaces the earlier one (AC-015 b). */
  putCode(userId: string, row: PhoneCodeRow): void;
  /** Counts one wrong try; returns the tries so far. */
  addTry(userId: string): number;
  /** With `codeHash`, only while that code is still the stored one (a later code stays, PR④ review Nit2). */
  deleteCode(userId: string, codeHash?: string): void;
  /**
   * One transaction: whoever had `phone` loses it (REQ-015), this user's number becomes it, confirmed `by` a sender
   * ([FAKE_SENDER] or the vendor's name), the code goes.
   */
  confirm(userId: string, phone: string, at: number, by: string): void;
  deleteExpiredCodes(now: number): void;
}

/** `phones.verified_by` for the practice codes (000000). */
export const FAKE_SENDER = "fake";

/** A user's confirmed number and the `usage` subject it is counted under (design.md §5 "번호로도 센다"). */
export interface VerifiedPhone {
  number: string;
  subject: string;
}

/** What CallService needs: synchronous, no number ever leaves it but the user's own. */
export interface PhoneGate {
  verified(userId: string): VerifiedPhone | undefined;
}

/** +821012345678 → 010-****-5678 (design.md §8). */
export const maskedPhone = (e164: string): string => `0${e164.slice(3, 5)}-****-${e164.slice(-4)}`;

/** A Korean mobile number (010) as E.164, or undefined. */
export function koreanMobile(raw: string): string | undefined {
  const e164 = normalizePhoneNumber(raw);
  return e164 && /^\+8210\d{8}$/.test(e164) ? e164 : undefined;
}

export interface PhoneVerificationOptions {
  /** HKDF keys from AUTH_SECRET: one for codes, one for the anonymous number and address subjects. */
  codeKey: Uint8Array;
  subjectKey: Uint8Array;
  usage: DailyUsage;
  clock: () => number;
  /** Fields and a fixed line only (REQ-025). */
  logger: { warn(fields: object, message: string): void };
}

// @MX:ANCHOR: [AUTO] The only way a number becomes confirmed; CallService, the account view and the routes rely on it.
// @MX:REASON: A number confirmed here may be dialed from and said to strangers as the callback number (REQ-016), so the
// limits, the 3 minutes and the 5 tries must hold on every path, and nothing here may log a number or a code (REQ-025).
// @MX:SPEC: SPEC-AUTH-001 REQ-015, REQ-025
export class PhoneVerificationService implements PhoneGate {
  /** design.md §8: one message a minute per number; in memory, like the login limits. */
  private readonly perMinute: RateLimit;
  private warnedOn = "";

  constructor(
    private readonly store: PhoneStore,
    private readonly sender: PhoneCodeSender,
    private readonly options: PhoneVerificationOptions,
  ) {
    this.perMinute = new RateLimit(1, 60_000, options.clock);
  }

  /** PR④ review S1: a server that sends real codes trusts no number confirmed with the practice ones. */
  private get vendorOnly(): boolean {
    return this.sender.fixedCode === undefined;
  }

  /** What `phones.verified_by` records for a number confirmed here. */
  private get confirmedBy(): string {
    return this.sender.fixedCode === undefined ? this.sender.name : FAKE_SENDER;
  }

  verified(userId: string): VerifiedPhone | undefined {
    const number = this.store.verifiedNumber(userId, this.vendorOnly);
    return number === undefined ? undefined : { number, subject: this.numberSubject(number) };
  }

  /** Masked, for the account screen. */
  maskedNumber(userId: string): string | undefined {
    const number = this.store.verifiedNumber(userId, this.vendorOnly);
    return number === undefined ? undefined : maskedPhone(number);
  }

  /** Sends a code. The answer never says whether the number belongs to another account (design.md §8). */
  async start(userId: string, rawNumber: string, ip: string): Promise<{ expiresAt: string }> {
    const phone = koreanMobile(rawNumber);
    if (!phone) throw new AuthError(400, "invalid_phone", "Only Korean mobile numbers (010) can be confirmed");
    const now = this.options.clock();
    const numberSubject = this.numberSubject(phone);
    const ipSubject = `ip:${this.hmac(this.options.subjectKey, ["ip", ipKey(ip)])}`;
    const day = this.options.usage.today();
    const counts: [string, number][] = [
      [numberSubject, SMS_LIMITS.perNumber],
      [userId, SMS_LIMITS.perAccount],
      [ipSubject, SMS_LIMITS.perIp],
      [SERVER_SUBJECT, SMS_LIMITS.server],
    ];
    // AC-015 d, AC-025 d: over any limit nothing is sent.
    if (counts.some(([subject, max]) => day.used(subject, "sms") >= max)) throw tooManyRequests(secondsToSeoulMidnight(now));
    const wait = this.perMinute.take(numberSubject);
    if (wait) throw tooManyRequests(wait);
    for (const [subject] of counts) day.add(subject, "sms", 1);
    const serverCount = day.used(SERVER_SUBJECT, "sms");
    const today = new Date(now + 9 * 3_600_000).toISOString().slice(0, 10);
    if (serverCount >= WARN_AT && this.warnedOn !== today) {
      this.warnedOn = today;
      this.options.logger.warn({ sms: serverCount, limit: SMS_LIMITS.server }, "Phone codes: 80% of today's server-wide limit is used");
    }

    const code = this.sender.fixedCode ?? String(randomInt(0, 1_000_000)).padStart(6, "0");
    const expiresAt = now + CODE_TTL_MS;
    this.store.deleteExpiredCodes(now);
    const codeHash = this.codeHash(userId, phone, code);
    this.store.putCode(userId, { phone, codeHash, expiresAt, tries: 0 });
    try {
      await this.sender.send(phone, `[콜비] 인증번호 ${code}\n3분 안에 넣어 주세요.`);
    } catch {
      // PR④ review Nit2: only this call's code; one sent meanwhile stays.
      this.store.deleteCode(userId, codeHash);
      // Vendor name only; the number and the code stay out of the log (REQ-025).
      this.options.logger.warn({ sender: this.sender.name }, "A phone code could not be sent");
      throw new AuthError(502, "sms_failed", "The code could not be sent; try again later");
    }
    return { expiresAt: new Date(expiresAt).toISOString() };
  }

  /** AC-015 a: right within 3 minutes and before the fifth wrong try, or nothing. */
  verify(userId: string, code: string): void {
    const row = this.store.code(userId);
    const now = this.options.clock();
    if (!row || now >= row.expiresAt || row.tries >= MAX_TRIES) {
      if (row) this.store.deleteCode(userId);
      throw new AuthError(400, "code_expired", "This code is no longer valid; ask for a new one");
    }
    const expected = Buffer.from(row.codeHash, "hex");
    const given = Buffer.from(this.codeHash(userId, row.phone, code), "hex");
    if (!timingSafeEqual(expected, given)) {
      if (this.store.addTry(userId) >= MAX_TRIES) this.store.deleteCode(userId);
      throw new AuthError(400, "code_mismatch", "The code does not match");
    }
    // PR④ review Nit3: confirm() drops the code in the same transaction.
    this.store.confirm(userId, row.phone, now, this.confirmedBy);
  }

  /** HMAC(server secret, number): the same number is the same subject whoever confirms it. */
  private numberSubject(phone: string): string {
    return `phone:${this.hmac(this.options.subjectKey, ["phone", phone])}`;
  }

  /** Six digits fall to a plain hash, so the code is bound to a secret, the user and the number (design.md §8). */
  private codeHash(userId: string, phone: string, code: string): string {
    return this.hmac(this.options.codeKey, [userId, phone, code]);
  }

  private hmac(key: Uint8Array, parts: string[]): string {
    return createHmac("sha256", key).update(JSON.stringify(parts)).digest("hex");
  }
}

/** Seconds until the next Seoul midnight, when the daily counts start again. */
function secondsToSeoulMidnight(now: number): number {
  const seoul = now + 9 * 3_600_000;
  const next = Math.floor(seoul / 86_400_000 + 1) * 86_400_000;
  return Math.max(1, Math.ceil((next - seoul) / 1000));
}
