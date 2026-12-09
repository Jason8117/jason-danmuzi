// SPEC-WEB-001 REQ-017, design.md §3.0 (audit 2 N-3): the practice host list. With WEB_FETCH_FAKE the reader sends
// these hosts to the fake fetcher before the address gate; without it they fail the shape gate (".test").

/** Fixed practice hosts. mall.example.test also covers its subdomains. */
export const PRACTICE_HOSTS: readonly string[] = ["shop.example.test", "mall.example.test", "form.example.test", "inject.example.test"];

/** True for a practice host (lowercase, a trailing dot ignored). */
export function isPracticeHost(host: string): boolean {
  const name = host.toLowerCase().replace(/\.+$/, "");
  return PRACTICE_HOSTS.includes(name) || name.endsWith(".mall.example.test");
}
