import { jwtVerify, type JWTVerifyGetKey } from "jose";
import { AuthError, invalidLogin } from "../errors.js";
import { hashOf } from "../secrets.js";
import type { IdentityProvider, VerifiedIdentity } from "./identityProvider.js";

/** A login must follow the provider's answer within ten minutes (REQ-003). */
const MAX_AGE_SEC = 600;
/** How far the provider's clock may be ahead of ours: for `iat` and `nbf`, never for `exp`. */
const AHEAD_SEC = 60;

export interface IdTokenRules {
  name: string;
  issuers: readonly string[];
  audiences: readonly string[];
  keys: JWTVerifyGetKey;
  /** Google's plugin takes a nonce once per app start only, so there it cannot be required (design.md §3.1). */
  nonce: "required" | "unsupported";
}

// @MX:ANCHOR: [AUTO] Every ID token, the practice login's too, is checked here and nowhere else.
// @MX:REASON: Whoever passes is logged in as `sub`. RS256 only: the algorithm in the token is the sender's claim (none, HS256).
// @MX:SPEC: SPEC-AUTH-001 REQ-003
export class IdTokenProvider implements IdentityProvider {
  readonly name: string;

  constructor(private readonly rules: IdTokenRules) {
    this.name = rules.name;
  }

  async verify(idToken: string, nonceHash: string, nowMs: number): Promise<VerifiedIdentity> {
    const { issuers, audiences, keys, nonce } = this.rules;
    try {
      const { payload } = await jwtVerify(idToken, keys, {
        algorithms: ["RS256"],
        issuer: [...issuers],
        audience: [...audiences],
        requiredClaims: ["sub", "iat", "exp"],
        currentDate: new Date(nowMs),
        // The library applies it to nbf and exp alike; exp is checked again below without it.
        clockTolerance: AHEAD_SEC,
      });
      const { sub, iat, exp, aud } = payload;
      const nowSec = nowMs / 1000;
      if (typeof sub !== "string" || sub === "" || sub.length > 255) throw invalidLogin();
      if (typeof iat !== "number" || typeof exp !== "number" || !Number.isFinite(iat) || !Number.isFinite(exp)) throw invalidLogin();
      if (exp <= nowSec) throw invalidLogin();
      // A token for several apps was not made for this one alone.
      if (typeof aud !== "string") throw invalidLogin();
      if (nowSec - iat > MAX_AGE_SEC || iat - nowSec > AHEAD_SEC) throw invalidLogin();
      if (nonce === "required" && (typeof payload.nonce !== "string" || hashOf(payload.nonce) !== nonceHash)) throw invalidLogin();
      return {
        subject: sub,
        issuedAtSec: Math.floor(iat),
        expiresAtSec: Math.ceil(exp),
        tokenHash: hashOf(idToken.slice(0, idToken.lastIndexOf("."))),
      };
    } catch (error) {
      // Library errors carry the claims; only our own fixed ones leave this method.
      throw error instanceof AuthError ? error : invalidLogin();
    }
  }
}
