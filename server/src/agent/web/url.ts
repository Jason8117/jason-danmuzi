// SPEC-WEB-001 REQ-005, design.md §3.1 step 1 and §4.2: the address-shape gate and URL normalization. Pure functions.

/** Longest URL the reader accepts (design.md §2.1). */
export const MAX_URL_CHARS = 2048;

export type UrlBlockReason = "parse" | "scheme" | "port" | "userinfo" | "ip_literal" | "single_label" | "special_name" | "too_long";

export type UrlShape = { ok: true; url: URL; host: string } | { ok: false; reason: UrlBlockReason };

/** Names that never point at the public internet (RFC 6761, 6762, 7686, 8375 and the cloud ".internal"). */
const SPECIAL_SUFFIXES = [".localhost", ".local", ".internal", ".home.arpa", ".test", ".invalid", ".example", ".onion"];

const IPV4_TEXT = /^\d{1,3}(\.\d{1,3}){3}$/;

function parse(input: string | URL): URL | null {
  if (input instanceof URL) return new URL(input.href);
  try {
    return new URL(input);
  } catch {
    return null;
  }
}

// @MX:ANCHOR: [AUTO] The address-shape gate: every page, robots and redirect URL passes here before any name lookup.
// @MX:REASON: A URL that slips through (IP literal, internal name, other port) is the first step of an SSRF.
// @MX:SPEC: SPEC-WEB-001 REQ-005
/**
 * Accepts only https on port 443, no user info, and a dotted public-looking host name. The WHATWG parser already
 * turns decimal, hex and octal IPv4 forms into dotted quads, so one dotted-quad test covers them all.
 */
export function checkUrlShape(input: string | URL): UrlShape {
  const url = parse(input);
  if (url === null) return { ok: false, reason: "parse" };
  if (url.protocol !== "https:") return { ok: false, reason: "scheme" };
  if (url.port !== "") return { ok: false, reason: "port" };
  if (url.username !== "" || url.password !== "") return { ok: false, reason: "userinfo" };
  url.hash = "";
  const host = url.hostname.toLowerCase().replace(/\.+$/, "");
  if (host.startsWith("[") || IPV4_TEXT.test(host)) return { ok: false, reason: "ip_literal" };
  if (!host.includes(".")) return { ok: false, reason: "single_label" };
  if (SPECIAL_SUFFIXES.some((suffix) => host.endsWith(suffix))) return { ok: false, reason: "special_name" };
  url.hostname = host;
  if (url.href.length > MAX_URL_CHARS) return { ok: false, reason: "too_long" };
  return { ok: true, url, host };
}

/** The https URL as the reader fetches it: lowercase host without a trailing dot, no default port, no fragment. */
export function normalizeUrl(input: string | URL): string | null {
  const url = parse(input);
  if (url === null || url.protocol !== "https:") return null;
  url.hash = "";
  url.hostname = url.hostname.replace(/\.+$/, "");
  return url.href.endsWith("?") ? url.href.slice(0, -1) : url.href;
}

/** The comparison key of design.md §4.2: the normalized URL with one trailing "/" of a non-root path ignored. */
export function sourceKey(input: string | URL): string | null {
  const href = normalizeUrl(input);
  if (href === null) return null;
  const url = new URL(href);
  if (url.pathname.length > 1 && url.pathname.endsWith("/") && !url.pathname.endsWith("//")) url.pathname = url.pathname.slice(0, -1);
  return url.href;
}

/** True when the two URLs are the same source after normalization (query order and values count). */
export function sameSource(a: string, b: string): boolean {
  const ka = sourceKey(a);
  return ka !== null && ka === sourceKey(b);
}

/** Host and path only, for records and logs (REQ-015). Empty for text that is not a URL. */
export function hostAndPath(input: string | URL): string {
  const url = parse(input);
  if (url === null) return "";
  return `${url.hostname.replace(/\.+$/, "")}${url.pathname}`;
}
