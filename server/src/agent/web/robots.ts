// SPEC-WEB-001 REQ-009, design.md §3.4: robots.txt by RFC 9309 (OD-8 (A), strict). Pure parsing and matching; the
// fetch, its status and the 24-hour memory live in hostGate.ts.

/** The product token the reader matches in User-agent lines (case ignored). */
export const ROBOTS_AGENT = "KolbiReader";
/** Bytes of robots.txt parsed (RFC 9309 §2.5 asks for at least 500 KiB). */
export const ROBOTS_MAX_BYTES = 500 * 1024;
const MAX_CRAWL_DELAY_MS = 10_000;

interface Rule {
  allow: boolean;
  pattern: string;
}

export interface RobotsRules {
  rules: Rule[];
  /** Crawl-delay of the matched group when above one second (capped at ten), as a host spacing. */
  crawlDelayMs?: number;
}

interface Group {
  agents: string[];
  rules: Rule[];
  crawlDelay?: number;
}

const UNRESERVED = /[A-Za-z0-9\-._~]/;

/** RFC 9309 §2.2.2: percent-encode non-ASCII, decode encoded unreserved characters, uppercase the rest. */
function canonicalPath(path: string): string {
  const encoded = path.replace(/[^\x21-\x7e]/gu, (ch) => encodeURIComponent(ch));
  return encoded.replace(/%([0-9a-fA-F]{2})/g, (_m, hex: string) => {
    const ch = String.fromCharCode(parseInt(hex, 16));
    return UNRESERVED.test(ch) ? ch : `%${hex.toUpperCase()}`;
  });
}

function token(agent: string): string {
  return (agent.trim().split(/[/\s]/)[0] ?? "").toLowerCase();
}

/** Parses robots.txt and keeps the rules of the reader's group(s), else of the "*" group(s). */
export function parseRobots(text: string, agent = ROBOTS_AGENT): RobotsRules {
  const groups: Group[] = [];
  let current: Group | undefined;
  let lastWasAgent = false;
  for (const raw of text.replace(/^﻿/, "").split(/\r\n|\r|\n/)) {
    const line = raw.replace(/#.*$/, "").trim();
    const colon = line.indexOf(":");
    if (colon < 1) continue;
    const key = line.slice(0, colon).trim().toLowerCase();
    const value = line.slice(colon + 1).trim();
    if (key === "user-agent") {
      if (!lastWasAgent || current === undefined) groups.push((current = { agents: [], rules: [] }));
      current.agents.push(token(value));
      lastWasAgent = true;
      continue;
    }
    lastWasAgent = false;
    if (current === undefined) continue;
    if (key === "allow" || key === "disallow") {
      if (value !== "") current.rules.push({ allow: key === "allow", pattern: canonicalPath(value) });
    } else if (key === "crawl-delay") {
      const seconds = Number(value);
      if (Number.isFinite(seconds)) current.crawlDelay = seconds;
    }
  }
  const own = groups.filter((group) => group.agents.includes(agent.toLowerCase()));
  const chosen = own.length > 0 ? own : groups.filter((group) => group.agents.includes("*"));
  const delay = chosen.map((group) => group.crawlDelay).find((seconds) => seconds !== undefined);
  return {
    rules: chosen.flatMap((group) => group.rules),
    ...(delay !== undefined && delay > 1 && { crawlDelayMs: Math.min(delay * 1000, MAX_CRAWL_DELAY_MS) }),
  };
}

function matches(pattern: string, path: string): boolean {
  const anchored = pattern.endsWith("$");
  const body = anchored ? pattern.slice(0, -1) : pattern;
  const regex = body
    .split("*")
    .map((part) => part.replace(/[.+?^${}()|[\]\\]/g, "\\$&"))
    .join(".*");
  return new RegExp(`^${regex}${anchored ? "$" : ""}`).test(path);
}

// @MX:ANCHOR: [AUTO] The robots gate: a disallowed path is never requested (REQ-009, OD-8 (A)).
// @MX:REASON: Reading a path a site's robots.txt forbids breaks the owner decision and raises the R-15 terms risk.
// @MX:SPEC: SPEC-WEB-001 REQ-009
/** RFC 9309 §2.2.2: the longest matching rule wins, Allow wins a tie, no match allows. "/robots.txt" is always allowed. */
export function isAllowed(rules: RobotsRules, pathAndQuery: string): boolean {
  const path = canonicalPath(pathAndQuery === "" ? "/" : pathAndQuery);
  if (path === "/robots.txt") return true;
  let best: Rule | undefined;
  for (const rule of rules.rules) {
    if (!matches(rule.pattern, path)) continue;
    if (best === undefined || rule.pattern.length > best.pattern.length || (rule.pattern.length === best.pattern.length && rule.allow)) best = rule;
  }
  return best === undefined || best.allow;
}

export type RobotsVerdict = "parse" | "allow_all" | "unreachable";

/**
 * RFC 9309 §2.3.1: 2xx is parsed; 4xx other than 429 is "unavailable" (allow all); 429, 5xx and anything else left
 * after redirects is "unreachable", and the host is not read (OD-8 (A) "못 읽으면 읽지 않음").
 */
export function robotsStatusVerdict(status: number): RobotsVerdict {
  if (status >= 200 && status < 300) return "parse";
  if (status >= 400 && status < 500 && status !== 429) return "allow_all";
  return "unreachable";
}
