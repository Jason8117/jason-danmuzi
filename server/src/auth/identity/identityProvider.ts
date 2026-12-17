import { AuthError } from "../errors.js";

/** What a verified ID token says. Nothing else of it is read: no e-mail, no name (design.md §3.1). */
export interface VerifiedIdentity {
  subject: string;
  issuedAtSec: number;
  expiresAtSec: number;
  /** SHA-256 of `header.payload`, the part the signature covers (design.md §3.1). */
  tokenHash: string;
}

export interface IdentityProvider {
  readonly name: string;
  /** Rejects with invalidLogin() or providerUnavailable(), never with a library error: those can quote the token. */
  verify(idToken: string, nonceHash: string, nowMs: number): Promise<VerifiedIdentity>;
  /** Apple only: trades the code for the token that a withdrawal revokes. undefined when Apple gave none. */
  exchangeCode?(code: string, subject: string, nowMs: number): Promise<string | undefined>;
  /** Apple only: revokes that token at a withdrawal (design.md §7.1 step 6). False when Apple did not take it. */
  revoke?(token: string, nowMs: number): Promise<boolean>;
  /** The practice login only: the ID token a phone would get from a provider. */
  practiceToken?(user: string, nonce: string, nowMs: number): Promise<string>;
}

/** The provider's keys could not be read: nobody is logged in on a guess (AC-003 e). */
export const providerUnavailable = () =>
  new AuthError(503, "provider_unavailable", "The login provider cannot be reached; try again later");
