import type { PageFetcher } from "./fetcher.js";

// SPEC-WEB-001 REQ-017, design.md §3.0 (audit 2 N-3): the practice host list. With WEB_FETCH_FAKE the reader sends
// these hosts to the fake fetcher before the address gate; without it they fail the shape gate (".test").

/** Fixed practice hosts. mall.example.test also covers its subdomains. */
export const PRACTICE_HOSTS: readonly string[] = ["shop.example.test", "mall.example.test", "form.example.test", "inject.example.test"];

/** True for a practice host (lowercase, a trailing dot ignored). */
export function isPracticeHost(host: string): boolean {
  const name = host.toLowerCase().replace(/\.+$/, "");
  return PRACTICE_HOSTS.includes(name) || name.endsWith(".mall.example.test");
}

// @MX:NOTE: [AUTO] Built only when WEB_FETCH_FAKE is on (container, M4). It holds the fake fetcher alone, never the
// HTTPS fetcher, so a practice host can never reach a real connection (AC-017f).
// @MX:SPEC: SPEC-WEB-001 REQ-017
/** Routes practice hosts (https only, no port or user info) to the fake fetcher, ahead of the address gate. */
export class PracticeRoute {
  constructor(readonly fetcher: PageFetcher) {}

  /** The URL when it is a practice URL, else undefined. */
  match(written: string): URL | undefined {
    let url: URL;
    try {
      url = new URL(written);
    } catch {
      return undefined;
    }
    if (url.protocol !== "https:" || url.port !== "" || url.username !== "" || url.password !== "") return undefined;
    if (!isPracticeHost(url.hostname)) return undefined;
    url.hash = "";
    return url;
  }
}
