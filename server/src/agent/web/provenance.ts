import { checkUrlShape, normalizeUrl, sourceKey } from "./url.js";

// SPEC-WEB-001 REQ-008, REQ-023 (site), REQ-024, design.md §2.2 and §4.1-§4.2: the per-run source set. A web.read URL
// must equal (after normalization) a request URL, a search source of this run, or a link of a depth-0 page read in
// this run. It lives in server memory only; a restarted server ends running runs as interrupted, so nothing is restored.

/** Reads of link-sourced URLs per run (REQ-008). */
export const LINK_READS_PER_RUN = 3;
/** Links taken as sources from one page. */
export const LINKS_PER_PAGE = 100;

export type SourceKind = "request" | "search" | "link";

export interface SourceEntry {
  /** The URL as it will be fetched (normalized, query as written). */
  url: string;
  kind: SourceKind;
  depth: 0 | 1;
  placeholder?: string;
}

export type Resolved = ({ ok: true } & SourceEntry) | { ok: false; code: "url_not_sourced" | "link_limit" };

export type SiteCheck = { ok: true; host: string } | { ok: false; code: "url_not_sourced" };

export interface ProvenanceOptions {
  /** Which search and link URLs may become sources; default: the address-shape gate (design.md §4.1). */
  acceptSource?: (url: URL) => boolean;
}

const PLACEHOLDER = /^\[(주소|링크)(\d+)\]$/;
const HOST = /^[a-z0-9-]+(\.[a-z0-9-]+)+$/;

function defaultAccept(url: URL): boolean {
  return checkUrlShape(url).ok;
}

export class RunProvenance {
  private readonly entries = new Map<string, SourceEntry>();
  private readonly byPlaceholder = new Map<string, string>();
  private readonly hostSet = new Set<string>();
  private readonly accept: (url: URL) => boolean;
  private requestCount = 0;
  private linkCount = 0;
  private reads = 0;

  constructor(options: ProvenanceOptions = {}) {
    this.accept = options.acceptSource ?? defaultAccept;
  }

  /** Link-sourced reads so far. */
  get linkReads(): number {
    return this.reads;
  }

  /** A https URL from the request text. Returns its [주소n] placeholder, or undefined for non-https text. */
  addRequest(url: string): string | undefined {
    return this.add(url, "request", 0, () => `[주소${++this.requestCount}]`);
  }

  /** A bare domain from the request ("coupang.com에서"): its host for site and its front page as a depth-0 source. */
  addBareDomain(host: string): void {
    const name = host.toLowerCase().replace(/\.+$/, "");
    if (!HOST.test(name)) return;
    this.hostSet.add(name);
    const key = sourceKey(`https://${name}/`);
    if (key !== null && !this.entries.has(key)) this.entries.set(key, { url: `https://${name}/`, kind: "request", depth: 0 });
  }

  /** Citations of a finished web.search step. Returns each one's [링크n], or undefined when not accepted. */
  addSearchSources(urls: readonly string[]): (string | undefined)[] {
    return urls.map((url) => (this.acceptable(url) ? this.add(url, "search", 0, () => `[링크${++this.linkCount}]`) : undefined));
  }

  /**
   * Links of a page read from `pageUrl`. Only a depth-0 page gives sources (depth 1, at most 100 per page); links of a
   * link-sourced page are never sources (design.md §4.4 2).
   */
  addPageLinks(pageUrl: string, links: readonly string[]): (string | undefined)[] {
    const key = sourceKey(pageUrl);
    const page = key === null ? undefined : this.entries.get(key);
    if (page === undefined || page.depth !== 0) return links.map(() => undefined);
    let taken = 0;
    return links.map((link) => {
      if (taken >= LINKS_PER_PAGE || !this.acceptable(link)) return undefined;
      taken++;
      return this.add(link, "link", 1, () => `[링크${++this.linkCount}]`);
    });
  }

  /**
   * The host of a page actually read (after redirects) may be used as a web.search site. It goes through the same
   * shape check as sources, so a practice host read on the practice route counts too.
   */
  addReadHost(url: string): void {
    const href = normalizeUrl(url);
    if (href !== null && this.accept(new URL(href))) this.hostSet.add(new URL(href).hostname);
  }

  /** Every placeholder handed out so far and the URL it stands for, in order. */
  placeholders(): [string, string][] {
    return [...this.byPlaceholder.entries()];
  }

  /** The placeholder of a sourced URL, for model text. */
  placeholderFor(url: string): string | undefined {
    const key = sourceKey(url);
    return key === null ? undefined : this.entries.get(key)?.placeholder;
  }

  // @MX:ANCHOR: [AUTO] The provenance gate: web.read runs only for a URL found here, and link reads stop at three.
  // @MX:REASON: A model-built URL is how an injected page would send request text to an attacker's address (REQ-008).
  // @MX:SPEC: SPEC-WEB-001 REQ-008
  /** A placeholder or URL written by the model, mapped back to its source entry, or the reason it may not be read. */
  resolve(written: string): Resolved {
    const text = written.trim();
    const key = this.keyOf(text);
    const entry = key === null ? undefined : this.entries.get(key);
    if (entry === undefined) return { ok: false, code: "url_not_sourced" };
    if (entry.kind === "link" && this.reads >= LINK_READS_PER_RUN) return { ok: false, code: "link_limit" };
    return { ok: true, ...entry };
  }

  /** Counts a read of a resolved entry against the link limit. */
  noteRead(entry: Pick<SourceEntry, "kind">): void {
    if (entry.kind === "link") this.reads++;
  }

  /**
   * The argument a step fingerprint is computed from (design.md §2.2, audit 2 m-4): a placeholder becomes its URL and
   * every URL its source key. A placeholder that points at nothing, or text that is not a https URL, gives null.
   */
  canonical(written: string): string | null {
    return this.keyOf(written.trim());
  }

  // @MX:NOTE: [AUTO] Site hosts are the request URLs, bare domains, depth-0 sources and pages actually read. The host
  // of an unread depth-1 link is not one (audit F2): an injected page's link may be read, never searched with site.
  /** A web.search site: a site host, or a placeholder whose URL is on a site host. */
  checkSite(site: string): SiteCheck {
    const text = site.trim();
    const placeholder = PLACEHOLDER.exec(text);
    if (placeholder) {
      const url = this.byPlaceholder.get(text);
      if (url === undefined) return { ok: false, code: "url_not_sourced" };
      const host = new URL(url).hostname;
      return this.hostSet.has(host) ? { ok: true, host } : { ok: false, code: "url_not_sourced" };
    }
    const host = text.toLowerCase().replace(/\.+$/, "");
    return HOST.test(host) && this.hostSet.has(host) ? { ok: true, host } : { ok: false, code: "url_not_sourced" };
  }

  private keyOf(text: string): string | null {
    if (PLACEHOLDER.test(text)) {
      const url = this.byPlaceholder.get(text);
      return url === undefined ? null : sourceKey(url);
    }
    return sourceKey(text);
  }

  private acceptable(url: string): boolean {
    const href = normalizeUrl(url);
    return href !== null && this.accept(new URL(href));
  }

  private add(url: string, kind: SourceKind, depth: 0 | 1, next: () => string): string | undefined {
    const href = normalizeUrl(url);
    const key = href === null ? null : sourceKey(href);
    if (href === null || key === null) return undefined;
    const existing = this.entries.get(key);
    if (existing !== undefined) {
      if (existing.placeholder === undefined) {
        existing.placeholder = next();
        this.byPlaceholder.set(existing.placeholder, existing.url);
      }
      return existing.placeholder;
    }
    const placeholder = next();
    this.entries.set(key, { url: href, kind, depth, placeholder });
    this.byPlaceholder.set(placeholder, href);
    // Only depth-0 entries make a site host; a depth-1 link's host waits for addReadHost (audit F2).
    if (depth === 0) this.hostSet.add(new URL(href).hostname);
    return placeholder;
  }
}

