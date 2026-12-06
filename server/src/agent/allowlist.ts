import { REGISTRY } from "./registry.js";
import type { ToolActionId } from "./types.js";

// SPEC-AGENT-001 REQ-011, design.md §2.7 (OD-6: the frame only; the real server list stays empty).

export interface AllowlistEntry {
  domain: string;
  /** Also covers every subdomain (and the domain itself). */
  subdomains: boolean;
  actions: ToolActionId[];
  /** A shopping/ticketing site: web.submit is never allowed, so a commit there is web.commit (R3). */
  commerce: boolean;
}

/** Empty until site terms are reviewed (OD-6, 12 R-15). */
export const SERVER_ALLOWLIST: readonly AllowlistEntry[] = [];

/** Practice server and tests only (design.md §2.7). */
export const PRACTICE_ALLOWLIST: readonly AllowlistEntry[] = [
  { domain: "shop.example.test", subdomains: false, actions: ["web.read", "web.commit", "web.pay"], commerce: true },
  { domain: "mall.example.test", subdomains: true, actions: ["web.read"], commerce: true },
  { domain: "form.example.test", subdomains: false, actions: ["web.read", "web.submit"], commerce: false },
  { domain: "inject.example.test", subdomains: false, actions: ["web.read"], commerce: false },
];

const LABEL = /^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/;

/** Lower case, trimmed, trailing dots dropped; null unless it is a bare host name (no scheme, path, port or user). */
export function normalizeSite(site: string): string | null {
  const host = site.trim().toLowerCase().replace(/\.+$/, "");
  if (host === "" || host.length > 253) return null;
  return host.split(".").every((label) => LABEL.test(label)) ? host : null;
}

const covers = (entry: AllowlistEntry, host: string) =>
  host === entry.domain || (entry.subdomains && host.endsWith(`.${entry.domain}`));

export type SiteCheck =
  | { ok: true; domain: string; commerce: boolean }
  | { ok: false; code: "site_not_allowed" | "site_action_not_allowed" };

// @MX:ANCHOR: [AUTO] Allowlist gate for every web.* step of a first plan and of each replan (REQ-011).
// @MX:REASON: The commerce rule here is what keeps a shop's commit on web.commit (R3) regardless of the model's risk.
// @MX:SPEC: SPEC-AGENT-001 REQ-011
export function checkSite(list: readonly AllowlistEntry[], site: string, action: ToolActionId): SiteCheck {
  const host = normalizeSite(site);
  const matches = host === null ? [] : list.filter((entry) => covers(entry, host));
  if (matches.length === 0) return { ok: false, code: "site_not_allowed" };
  // Most specific wins: an exact entry is also the longest domain that matches.
  const entry = matches.reduce((best, next) => (next.domain.length > best.domain.length ? next : best));
  const commerce = matches.some((match) => match.commerce);
  if (!entry.actions.includes(action)) return { ok: false, code: "site_action_not_allowed" };
  // Defense in depth for a list that skipped the start-up check.
  if (commerce && action === "web.submit") return { ok: false, code: "site_action_not_allowed" };
  return { ok: true, domain: entry.domain, commerce };
}

/** Start-up check (REQ-011): one line per problem, empty when the list is usable. */
export function allowlistErrors(list: readonly AllowlistEntry[]): string[] {
  const errors: string[] = [];
  const seen = new Set<string>();
  for (const entry of list) {
    const host = normalizeSite(entry.domain);
    if (host === null || host !== entry.domain) {
      errors.push(`${entry.domain}: not a lower-case bare host name`);
      continue;
    }
    if (seen.has(host)) errors.push(`${host}: listed twice`);
    seen.add(host);
    if (entry.actions.length === 0) errors.push(`${host}: no actions`);
    for (const action of entry.actions) {
      if (!REGISTRY[action]?.web) errors.push(`${host}: ${action} is not a web action`);
    }
    if (entry.commerce && entry.actions.includes("web.submit")) errors.push(`${host}: commerce site allows web.submit`);
  }
  for (const parent of list) {
    if (!parent.commerce || !parent.subdomains) continue;
    for (const child of list) {
      if (!child.commerce && child.domain.endsWith(`.${parent.domain}`)) {
        errors.push(`${child.domain}: non-commerce entry under commerce ${parent.domain}`);
      }
    }
  }
  return errors;
}

export class AllowlistError extends Error {
  constructor(readonly lines: string[]) {
    super(`Invalid agent allowlist:\n${lines.join("\n")}`);
  }
}

export function assertAllowlist(list: readonly AllowlistEntry[]): void {
  const errors = allowlistErrors(list);
  if (errors.length > 0) throw new AllowlistError(errors);
}
