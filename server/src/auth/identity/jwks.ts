import { createRemoteJWKSet, customFetch, errors, type JWTVerifyGetKey } from "jose";
import { providerUnavailable } from "./identityProvider.js";
import { type Fetch, fetchJson } from "./limitedFetch.js";

const TIMEOUT_MS = 5_000;
/** An unknown key id asks the provider again at most this often. */
const COOLDOWN_MS = 30_000;
/** After a failed request, logins fail at once for this long instead of each asking again. */
const FAILURE_PAUSE_MS = 10_000;

// @MX:ANCHOR: [AUTO] The only place a provider's public keys are fetched.
// @MX:REASON: Key ids come from unverified tokens. The library waits 30 s between requests only after one succeeded, so a
// failed one needs its own pause, or every forged token would cause a request while the provider is down.
// @MX:SPEC: SPEC-AUTH-001 REQ-003
export function remoteKeys(url: string, fetchImpl: Fetch, timeoutMs = TIMEOUT_MS): JWTVerifyGetKey {
  let failedAt: number | undefined;
  const keys = createRemoteJWKSet(new URL(url), {
    cooldownDuration: COOLDOWN_MS,
    cacheMaxAge: 600_000,
    [customFetch]: async (href: string, { headers, method }: RequestInit) => {
      const since = failedAt === undefined ? Infinity : Date.now() - failedAt;
      if (since >= 0 && since < FAILURE_PAUSE_MS) throw new Error("The login provider failed a moment ago");
      try {
        const body = await fetchJson(fetchImpl, href, { headers, method }, timeoutMs);
        failedAt = undefined;
        return Response.json(body);
      } catch (error) {
        failedAt = Date.now();
        throw error;
      }
    },
  });
  return async (header, token) => {
    try {
      return await keys(header, token);
    } catch (error) {
      // The keys are there and this token names none of them: the token is at fault, not the provider.
      if (error instanceof errors.JWKSNoMatchingKey || error instanceof errors.JWKSMultipleMatchingKeys) throw error;
      throw providerUnavailable();
    }
  };
}
