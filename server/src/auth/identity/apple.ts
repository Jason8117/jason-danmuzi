import { type CryptoKey, decodeJwt, importPKCS8, type JWTVerifyGetKey, SignJWT } from "jose";
import { IdTokenProvider } from "./idToken.js";
import { type Fetch, fetchJson, fetchStatus } from "./limitedFetch.js";

const APPLE = "https://appleid.apple.com";
const TIMEOUT_MS = 5_000;
/** design.md §7.2: a revocation that has not answered by then is taken as answered. */
export const REVOKE_TIMEOUT_MS = 10_000;

export interface AppleSettings {
  teamId: string;
  keyId: string;
  /** PKCS #8 PEM of the Sign in with Apple key. */
  privateKey: string;
  clientId: string;
}

export class AppleProvider extends IdTokenProvider {
  private constructor(
    private readonly settings: AppleSettings,
    private readonly key: CryptoKey,
    keys: JWTVerifyGetKey,
    private readonly fetchImpl: Fetch,
  ) {
    super({ name: "apple", issuers: [APPLE], audiences: [settings.clientId], keys, nonce: "required" });
  }

  /** A key that cannot be read stops the start; the message names the setting only. */
  static async create(settings: AppleSettings, keys: JWTVerifyGetKey, fetchImpl: Fetch): Promise<AppleProvider> {
    let key: CryptoKey;
    try {
      key = await importPKCS8(settings.privateKey, "ES256");
    } catch {
      throw new Error("APPLE_PRIVATE_KEY is not a readable ES256 key");
    }
    return new AppleProvider(settings, key, keys, fetchImpl);
  }

  /** Apple's client secret: a short ES256 token of the team, signed with the Sign in with Apple key. */
  private clientSecret(nowMs: number): Promise<string> {
    const { teamId, keyId, clientId } = this.settings;
    const now = Math.floor(nowMs / 1000);
    return new SignJWT()
      .setProtectedHeader({ alg: "ES256", kid: keyId })
      .setIssuer(teamId)
      .setSubject(clientId)
      .setAudience(APPLE)
      .setIssuedAt(now)
      .setExpirationTime(now + 300)
      .sign(this.key);
  }

  async revoke(token: string, nowMs: number): Promise<boolean> {
    const { clientId } = this.settings;
    const body = new URLSearchParams({ client_id: clientId, client_secret: await this.clientSecret(nowMs), token, token_type_hint: "refresh_token" });
    return (await fetchStatus(this.fetchImpl, `${APPLE}/auth/revoke`, { method: "POST", body }, REVOKE_TIMEOUT_MS)) === 200;
  }

  async exchangeCode(code: string, subject: string, nowMs: number): Promise<string | undefined> {
    const { clientId } = this.settings;
    const secret = await this.clientSecret(nowMs);
    const answer = (await fetchJson(
      this.fetchImpl,
      `${APPLE}/auth/token`,
      { method: "POST", body: new URLSearchParams({ client_id: clientId, client_secret: secret, code, grant_type: "authorization_code" }) },
      TIMEOUT_MS,
    )) as { refresh_token?: unknown; id_token?: unknown } | null;
    // Another person's code must not put their token on this account.
    if (typeof answer?.id_token !== "string" || decodeJwt(answer.id_token).sub !== subject) return undefined;
    return typeof answer.refresh_token === "string" ? answer.refresh_token : undefined;
  }
}
