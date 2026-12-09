import { checkUrlShape } from "./url.js";

// SPEC-WEB-001 REQ-005, design.md §3.3: redirects are never followed automatically. Each Location is resolved against
// the current URL and sent back through the whole gate (shape, name lookup, pinned connect, robots) by the caller.

/** Page redirects allowed per read. */
export const PAGE_REDIRECTS = 3;
/** robots.txt redirects allowed (RFC 9309 §2.3.1.2 recommends at least five). */
export const ROBOTS_REDIRECTS = 5;

const REDIRECT_STATUSES = new Set([301, 302, 303, 307, 308]);

export function isRedirect(status: number): boolean {
  return REDIRECT_STATUSES.has(status);
}

export type Hop = { ok: true; url: URL } | { ok: false; code: "url_blocked" | "fetch_failed" };

/**
 * The next URL after a redirect: `hops` redirects were already followed. A missing Location or one hop too many is
 * fetch_failed; a target that fails the shape gate is url_blocked (checked before any second connection).
 */
export function nextHop(current: URL, location: string | undefined, hops: number, maxHops: number): Hop {
  if (location === undefined || location.trim() === "" || hops >= maxHops) return { ok: false, code: "fetch_failed" };
  let target: URL;
  try {
    target = new URL(location.trim(), current);
  } catch {
    return { ok: false, code: "url_blocked" };
  }
  const shape = checkUrlShape(target);
  return shape.ok ? { ok: true, url: shape.url } : { ok: false, code: "url_blocked" };
}
