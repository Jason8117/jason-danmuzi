import type { Principal } from "./principal.js";

/** What an authenticator may look at. The HTTP layer leaves the query in `url` only on the stream route. */
export interface AuthRequest {
  headers: Record<string, string | string[] | undefined>;
  url: string;
}

/** SPEC-AUTH-001 REQ-002: the only source of a request's Principal; null is a 401. */
export interface Authenticator {
  authenticate(request: AuthRequest): Promise<Principal | null>;
}
