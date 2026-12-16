import { type DailyUsage, SERVER_SUBJECT } from "../../domain/userQuota.js";
import { type ExtractedPage, decodeBody, extractPage } from "./extract.js";
import type { ResolvedAddress } from "./ipRanges.js";
import { type FetchOptions, PAGE_MAX_BYTES, PAGE_TIMEOUT_MS, PAGE_TYPES, type FetchResponse, type PageFetcher } from "./fetcher.js";
import { PAGE_REDIRECTS, ROBOTS_REDIRECTS, isRedirect, nextHop } from "./redirect.js";
import { ROBOTS_MAX_BYTES, type RobotsRules, isAllowed, parseRobots, robotsStatusVerdict } from "./robots.js";
import { checkUrlShape, normalizeUrl } from "./url.js";

// SPEC-WEB-001 REQ-004, REQ-005, REQ-009, REQ-010, design.md §3.1 steps 1-9, §3.3, §3.4, §3.6: one page read through
// the whole gate: shape, daily count, cache, robots.txt, same-host spacing, a fetch per hop and the redirect loop.

/** Server-wide daily web count default (WEB_DAILY_LIMIT). */
export const WEB_DAILY_LIMIT = 500;
/** Successful reads are reused for ten minutes, in memory only. */
export const PAGE_CACHE_MS = 10 * 60_000;
/** robots.txt answers are kept for 24 hours per host. */
export const ROBOTS_CACHE_MS = 24 * 60 * 60_000;
/** An unreachable robots.txt is asked again after ten minutes rather than a day (a 503 is often short). */
export const ROBOTS_UNREACHABLE_MS = 10 * 60_000;
/** robots.txt exchange limit. */
export const ROBOTS_TIMEOUT_MS = 5_000;
/** Minimum gap between two page requests to one host. */
export const HOST_SPACING_MS = 1_000;

export type ReadFailureCode =
  | "url_blocked"
  | "robots_disallowed"
  | "robots_unavailable"
  | "login_required"
  | "fetch_blocked"
  | "fetch_failed"
  | "fetch_timeout"
  | "too_large"
  | "unsupported_content"
  | "unsupported_charset"
  | "unsupported_encoding"
  | "web_daily_limit";

export interface PageRead {
  ok: true;
  /** The URL asked for (normalized). */
  url: string;
  /** The URL the page came from after redirects. */
  finalUrl: string;
  status: number;
  fetchedAt: string;
  page: ExtractedPage;
  truncated: boolean;
  received: number;
  cached: boolean;
}

export interface ReadFailure {
  ok: false;
  code: ReadFailureCode;
  /** The host the failure is about (logs keep the host only). */
  host?: string;
  /** login_required / fetch_blocked: the status that was answered. */
  status?: number;
  finalUrl?: string;
}

export type ReadResult = PageRead | ReadFailure;

export interface PageReader {
  read(url: string, signal: AbortSignal): Promise<ReadResult>;
}

/** Seoul calendar date of a time (the daily count resets at Seoul midnight). */
export function seoulDate(ms: number): string {
  return new Intl.DateTimeFormat("en-CA", { timeZone: "Asia/Seoul", year: "numeric", month: "2-digit", day: "2-digit" }).format(ms);
}

// @MX:ANCHOR: [AUTO] The server-wide daily web budget shared by page reads and provider searches.
// @MX:REASON: One count for both keeps a looping run or a prompt-injected page from turning the server into a crawler.
// @MX:SPEC: SPEC-WEB-001 REQ-004
/** Counts web work per Seoul day: a page fetch is 1, a provider search is its searchCount (REQ-004, REQ-002). */
export class DailyCounter {
  private day = "";
  private used = 0;

  constructor(
    private readonly limit: number,
    private readonly now: () => number = Date.now,
    /** SPEC-AUTH-001 REQ-012 (accounts mode): the stored counts, which a restart keeps; they follow their own clock. */
    private readonly usage?: DailyUsage,
  ) {}

  private get spent(): number {
    return this.usage ? this.usage.today().used(SERVER_SUBJECT, "web") : this.used;
  }

  private spend(count: number): void {
    if (this.usage) this.usage.today().add(SERVER_SUBJECT, "web", count);
    else this.used += count;
  }

  private roll(): void {
    const today = seoulDate(this.now());
    if (today !== this.day) {
      this.day = today;
      this.used = 0;
    }
  }

  /** True when `count` more units (default 1) fit today. */
  hasRoom(count = 1): boolean {
    this.roll();
    return this.spent + count <= this.limit;
  }

  /** Takes `count` units; false (and nothing taken) when that would pass the limit. */
  take(count = 1): boolean {
    this.roll();
    if (this.spent + count > this.limit) return false;
    this.spend(count);
    return true;
  }

  /** Records units already spent (a search that already ran), even past the limit. */
  add(count: number): void {
    this.roll();
    this.spend(count);
  }
}

type RobotsAnswer = RobotsRules | "allow_all" | "unreachable";
type RobotsEntry = { rules: RobotsAnswer; until: number };

export interface WebGateOptions {
  fetcher: PageFetcher;
  counter: DailyCounter;
  now?: () => number;
  sleep?: (ms: number, signal: AbortSignal) => Promise<void>;
}

const realSleep = (ms: number, signal: AbortSignal) =>
  new Promise<void>((resolve) => {
    if (ms <= 0 || signal.aborted) return resolve();
    const timer = setTimeout(done, ms);
    function done() {
      clearTimeout(timer);
      signal.removeEventListener("abort", done);
      resolve();
    }
    signal.addEventListener("abort", done, { once: true });
  });

/** Decodes and extracts a 2xx page body (shared with the practice route). */
export function pageFromResponse(response: FetchResponse, url: string, finalUrl: URL, fetchedAt: string): ReadResult {
  const decoded = decodeBody(response.body, response.contentType);
  if (!decoded.ok) return { ok: false, code: decoded.code, host: finalUrl.hostname };
  const mime = (response.contentType ?? "").split(";")[0]?.trim().toLowerCase() ?? "";
  return {
    ok: true,
    url,
    finalUrl: finalUrl.href,
    status: response.status,
    fetchedAt,
    page: extractPage(decoded.text, finalUrl, mime),
    truncated: response.truncated,
    received: response.received,
    cached: false,
  };
}

/** The status rules of design.md §3.1 step 6 for a non-redirect page answer. */
export function statusFailure(response: FetchResponse, host: string): ReadFailure | undefined {
  if (response.status === 401 || response.wwwAuthenticate) return { ok: false, code: "login_required", host, status: response.status };
  if (response.status === 403) return { ok: false, code: "fetch_blocked", host, status: response.status };
  if (response.status < 200 || response.status >= 300) return { ok: false, code: "fetch_failed", host, status: response.status };
  return undefined;
}

// @MX:ANCHOR: [AUTO] The only path from a web.read URL to the network: every hop re-enters shape, robots and pinning.
// @MX:REASON: A redirect that skipped any step would be an SSRF or a robots bypass (REQ-005, REQ-009, design §3.3).
// @MX:SPEC: SPEC-WEB-001 REQ-004, REQ-005, REQ-009
export class WebGate implements PageReader {
  private readonly fetcher: PageFetcher;
  private readonly counter: DailyCounter;
  private readonly now: () => number;
  private readonly sleep: (ms: number, signal: AbortSignal) => Promise<void>;
  private readonly cache = new Map<string, { read: PageRead; until: number }>();
  private readonly robots = new Map<string, RobotsEntry>();
  private readonly nextSlot = new Map<string, number>();

  constructor(options: WebGateOptions) {
    this.fetcher = options.fetcher;
    this.counter = options.counter;
    this.now = options.now ?? Date.now;
    this.sleep = options.sleep ?? realSleep;
  }

  async read(written: string, signal: AbortSignal): Promise<ReadResult> {
    const shape = checkUrlShape(written);
    if (!shape.ok) return { ok: false, code: "url_blocked" };
    const url = normalizeUrl(shape.url) ?? shape.url.href;
    const now = this.now();
    this.prune(now);
    const hit = this.cache.get(url);
    if (hit !== undefined) return { ...hit.read, cached: true };
    if (!this.counter.hasRoom()) return { ok: false, code: "web_daily_limit", host: shape.host };

    let current = new URL(url);
    let counted = false;
    const resolved = new Map<string, ResolvedAddress[]>();
    for (let hops = 0; ; hops++) {
      const host = current.hostname;
      const robots = await this.robotsFor(host, signal, resolved);
      if (robots === "blocked") return { ok: false, code: "url_blocked", host };
      if (robots === "unreachable") return { ok: false, code: "robots_unavailable", host };
      if (robots !== "allow_all" && !isAllowed(robots, `${current.pathname}${current.search}`)) return { ok: false, code: "robots_disallowed", host };
      if (!counted) {
        if (!this.counter.take()) return { ok: false, code: "web_daily_limit", host };
        counted = true;
      }
      await this.waitTurn(host, robots, signal);
      if (signal.aborted) return { ok: false, code: "fetch_failed", host };
      const fetchedAt = new Date(this.now()).toISOString();
      const options: FetchOptions = { signal, maxBytes: PAGE_MAX_BYTES, timeoutMs: PAGE_TIMEOUT_MS, acceptTypes: PAGE_TYPES, resolved };
      const result = await this.fetcher.fetch(current, options);
      if (result.kind === "failure") return { ok: false, code: result.code, host };
      if (isRedirect(result.status)) {
        const hop = nextHop(current, result.location, hops, PAGE_REDIRECTS);
        if (!hop.ok) return { ok: false, code: hop.code, host };
        current = hop.url;
        continue;
      }
      const failure = statusFailure(result, host);
      if (failure !== undefined) return { ...failure, finalUrl: current.href };
      const read = pageFromResponse(result, url, current, fetchedAt);
      if (read.ok) this.cache.set(url, { read, until: this.now() + PAGE_CACHE_MS });
      return read;
    }
  }

  private prune(now: number): void {
    for (const [key, entry] of this.cache) if (entry.until <= now) this.cache.delete(key);
  }

  /** Reserves the host's next slot (1 s apart, or a Crawl-delay up to 10 s) and waits for it; the wait is step time. */
  private async waitTurn(host: string, robots: RobotsRules | "allow_all", signal: AbortSignal): Promise<void> {
    const gap = Math.max(HOST_SPACING_MS, robots === "allow_all" ? 0 : robots.crawlDelayMs ?? 0);
    const now = this.now();
    const at = Math.max(now, this.nextSlot.get(host) ?? 0);
    this.nextSlot.set(host, at + gap);
    await this.sleep(at - now, signal);
  }

  /** "blocked": the host itself failed the address gate, so the page would too (url_blocked, no connection). */
  private async robotsFor(host: string, signal: AbortSignal, resolved: Map<string, ResolvedAddress[]>): Promise<RobotsAnswer | "blocked"> {
    const now = this.now();
    const known = this.robots.get(host);
    if (known !== undefined && known.until > now) return known.rules;
    const rules = await this.fetchRobots(host, signal, resolved);
    if (rules === "blocked") return rules;
    this.robots.set(host, { rules, until: now + (rules === "unreachable" ? ROBOTS_UNREACHABLE_MS : ROBOTS_CACHE_MS) });
    return rules;
  }

  /** RFC 9309 status handling (design.md §3.4); robots requests are not counted against the daily limit. */
  private async fetchRobots(host: string, signal: AbortSignal, resolved: Map<string, ResolvedAddress[]>): Promise<RobotsAnswer | "blocked"> {
    let current = new URL(`https://${host}/robots.txt`);
    for (let hops = 0; ; hops++) {
      const options: FetchOptions = { signal, maxBytes: ROBOTS_MAX_BYTES, timeoutMs: ROBOTS_TIMEOUT_MS, cutOversize: true, resolved };
      const result = await this.fetcher.fetch(current, options);
      if (result.kind === "failure") return hops === 0 && result.code === "url_blocked" ? "blocked" : "unreachable";
      if (isRedirect(result.status)) {
        const hop = nextHop(current, result.location, hops, ROBOTS_REDIRECTS);
        if (!hop.ok) return "unreachable";
        current = hop.url;
        continue;
      }
      const verdict = robotsStatusVerdict(result.status);
      if (verdict !== "parse") return verdict;
      return parseRobots(new TextDecoder("utf-8").decode(result.body));
    }
  }
}
