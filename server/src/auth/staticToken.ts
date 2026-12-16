import { timingSafeEqual } from "node:crypto";
import type { AuthRequest, Authenticator } from "./authenticator.js";
import { OWNER_USER_ID, type Principal } from "./principal.js";

const OWNER: Principal = { tenantId: "first-party", appId: "kolbi-app", userId: OWNER_USER_ID, scopes: [], via: "static-token" };

function tokenMatches(expected: string, provided: string | undefined): boolean {
  if (!provided) return false;
  const a = Buffer.from(expected);
  const b = Buffer.from(provided);
  return a.length === b.length && timingSafeEqual(a, b);
}

function providedToken({ headers, url }: AuthRequest): string | undefined {
  const header = headers.authorization;
  if (typeof header === "string" && header.startsWith("Bearer ")) return header.slice(7);
  // Browsers cannot set headers on WebSocket handshakes, so the stream also accepts ?token=.
  const query = url.indexOf("?");
  if (query === -1) return undefined;
  const tokens = new URLSearchParams(url.slice(query + 1)).getAll("token");
  return tokens.length === 1 ? tokens[0] : undefined;
}

// @MX:NOTE: [AUTO] AUTH_MODE=static: the shared API_TOKEN, and one user. An empty token leaves the server open, as before
// (development only; config.ts refuses real calls without API_TOKEN).
// @MX:SPEC: SPEC-AUTH-001 REQ-002
export class StaticTokenAuthenticator implements Authenticator {
  constructor(private readonly apiToken: string | undefined) {}

  async authenticate(request: AuthRequest): Promise<Principal | null> {
    if (!this.apiToken) return OWNER;
    return tokenMatches(this.apiToken, providedToken(request)) ? OWNER : null;
  }
}
