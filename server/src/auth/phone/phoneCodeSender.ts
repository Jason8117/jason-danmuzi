import { createHmac, randomBytes } from "node:crypto";
import { type Fetch, fetchStatus } from "../identity/limitedFetch.js";

// SPEC-AUTH-001 design.md §8: who delivers a phone code. One vendor and one practice sender; nothing else knows which.

export interface PhoneCodeSender {
  /** "fake" or the vendor's name; for the start log only. */
  readonly name: string;
  /** The practice sender's fixed code; a real sender leaves it undefined and the server draws one. */
  readonly fixedCode?: string;
  /** Rejects when the message was not accepted. `to` is E.164; neither it nor the text may be logged. */
  send(to: string, text: string): Promise<void>;
}

/** PR④ review S2: a vendor that does not answer in time is a failed send (502 sms_failed), never a hanging start. */
export const SOLAPI_TIMEOUT_MS = 10_000;

/** design.md §8: practice servers only (config refuses it with real calls). Sends nothing; every code is 000000. */
export class FakePhoneCodeSender implements PhoneCodeSender {
  readonly name = "fake";
  readonly fixedCode = "000000";
  /** How many messages it was asked to send (tests count "no message"). */
  sent = 0;

  async send(): Promise<void> {
    this.sent += 1;
  }
}

export interface SolapiSettings {
  apiKey: string;
  apiSecret: string;
  /** The registered sender number, as the vendor knows it. */
  from: string;
  baseUrl?: string;
}

/**
 * Solapi's message API (OD-2 (A)): one SMS per call, signed with the API secret. Not tried against the vendor yet: the
 * contract and the sender number come first (plan §A.4 step 4), so it only runs when all three settings are given.
 */
// @MX:NOTE: [AUTO] Unverified against the live vendor; the owner checks the first real message (plan M7 "실제 문자는 소유자 확인").
// @MX:SPEC: SPEC-AUTH-001 REQ-015
export class SolapiCodeSender implements PhoneCodeSender {
  readonly name = "solapi";

  constructor(
    private readonly settings: SolapiSettings,
    private readonly fetch: Fetch,
    private readonly clock: () => number = Date.now,
  ) {}

  async send(to: string, text: string): Promise<void> {
    const date = new Date(this.clock()).toISOString();
    const salt = randomBytes(16).toString("hex");
    const signature = createHmac("sha256", this.settings.apiSecret).update(date + salt).digest("hex");
    // Within SOLAPI_TIMEOUT_MS, aborted after it, and no redirects (the same limits as the login providers' calls).
    const status = await fetchStatus(
      this.fetch,
      `${this.settings.baseUrl ?? "https://api.solapi.com"}/messages/v4/send`,
      {
        method: "POST",
        headers: {
          "content-type": "application/json",
          authorization: `HMAC-SHA256 apiKey=${this.settings.apiKey}, date=${date}, salt=${salt}, signature=${signature}`,
        },
        body: JSON.stringify({ message: { to: domestic(to), from: domestic(this.settings.from), text } }),
      },
      SOLAPI_TIMEOUT_MS,
    );
    // The status only: the body could echo the number.
    if (status < 200 || status > 299) throw new Error(`The text-message vendor answered ${status}`);
  }
}

/** 01012345678 from +821012345678; the vendor takes Korean numbers in the domestic form. */
const domestic = (number: string): string => (number.startsWith("+82") ? `0${number.slice(3)}` : number.replace(/\D/g, ""));
