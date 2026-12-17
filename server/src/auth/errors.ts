/** SPEC-AUTH-001 design.md §3: an answer of the login routes or the auth hook. Messages are fixed and carry no input. */
export class AuthError extends Error {
  constructor(
    readonly statusCode: number,
    readonly code: string,
    message: string,
    readonly retryAfterSec?: number,
  ) {
    super(message);
    this.name = "AuthError";
  }
}

export const sessionRevoked = () => new AuthError(401, "session_revoked", "This login has ended");
export const sessionExpired = () => new AuthError(401, "session_expired", "This login has expired");
/** The account of this token was withdrawn; the app removes what it kept of that account (design.md §9.4). */
export const accountWithdrawn = () => new AuthError(401, "account_withdrawn", "This account was withdrawn");
export const withdrawalInProgress = () => new AuthError(409, "withdrawal_in_progress", "The withdrawal of this account is being finished; log in again later");
export const tokenExpired = () => new AuthError(401, "token_expired", "The access token has expired");
/** One answer for every reason, so a caller cannot learn which check failed or whether an account exists (AC-025 c). */
export const invalidLogin = () => new AuthError(401, "invalid_login", "The login could not be verified");
export const tooManyRequests = (retryAfterSec: number) => new AuthError(429, "too_many_requests", "Too many attempts; try again later", retryAfterSec);
