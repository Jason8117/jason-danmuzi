import { promises as dnsPromises } from "node:dns";
import type { LookupAddress } from "node:dns";
import https from "node:https";
import type { Duplex } from "node:stream";
import { PassThrough, type Transform } from "node:stream";
import zlib from "node:zlib";
import { type ResolvedAddress, checkResolvedAddresses } from "./ipRanges.js";
import { checkUrlShape } from "./url.js";

// SPEC-WEB-001 REQ-004, REQ-005, REQ-006, design.md §3.0-§3.1 steps 4-7: the PageFetcher port and the real HTTPS
// fetcher. One call is one GET exchange: redirects, robots, spacing and the daily count belong to hostGate.ts.

/** Largest page body, counted both as received (compressed) and as decoded (design.md §3.1 step 7). */
export const PAGE_MAX_BYTES = 2 * 1024 * 1024;
/** One page exchange (fetch_timeout). */
export const PAGE_TIMEOUT_MS = 15_000;
/** Page types the reader accepts; anything else, or no Content-Type, is unsupported_content. */
export const PAGE_TYPES: readonly string[] = ["text/html", "application/xhtml+xml", "text/plain"];

/** The only request headers ever sent (design.md §3.1): no cookie, authorization, referer or user details. */
export const FIXED_HEADERS: Readonly<Record<string, string>> = Object.freeze({
  "User-Agent": "KolbiReader/0.1",
  Accept: "text/html,application/xhtml+xml,text/plain;q=0.9",
  "Accept-Language": "ko-KR,ko;q=0.9,en;q=0.5",
  "Accept-Encoding": "gzip, deflate, br",
});

export interface FetchOptions {
  signal: AbortSignal;
  maxBytes?: number;
  timeoutMs?: number;
  /** Accepted media types for a 2xx body; omitted means any (robots.txt). */
  acceptTypes?: readonly string[];
  /** Cut an over-long body instead of refusing it by Content-Length (robots.txt reads its first 500 KiB). */
  cutOversize?: boolean;
  /** Addresses already checked during this read, by host: robots.txt and the page share one lookup (AC-005c). */
  resolved?: Map<string, ResolvedAddress[]>;
}

export interface FetchResponse {
  kind: "response";
  status: number;
  contentType?: string;
  location?: string;
  wwwAuthenticate: boolean;
  /** Decoded body of a 2xx response; empty for any other status (redirect bodies are never read). */
  body: Buffer;
  truncated: boolean;
  /** Bytes received on the wire. */
  received: number;
}

export type FetchFailureCode = "url_blocked" | "fetch_failed" | "fetch_timeout" | "too_large" | "unsupported_content" | "unsupported_encoding";

export interface FetchFailure {
  kind: "failure";
  code: FetchFailureCode;
}

export type FetchResult = FetchResponse | FetchFailure;

export interface PageFetcher {
  fetch(url: URL, options: FetchOptions): Promise<FetchResult>;
}

export type Resolver = (host: string) => Promise<ResolvedAddress[]>;

/** Opens the TLS connection for one exchange (an https.Agent createConnection). Tests only; see container.ts. */
export type ConnectFunction = (options: https.RequestOptions & { lookup?: PinnedLookup }, callback: (error: Error | null, socket: Duplex) => void) => Duplex;

type LookupCallback = (error: NodeJS.ErrnoException | null, address: string | LookupAddress[], family?: number) => void;
export type PinnedLookup = (hostname: string, options: { all?: boolean } | undefined, callback: LookupCallback) => void;

// @MX:ANCHOR: [AUTO] The DNS-rebinding stop: the connection may only learn the addresses that were already checked.
// @MX:REASON: A second lookup at connect time could answer 127.0.0.1 after the gate saw a public address (REQ-005).
// @MX:SPEC: SPEC-WEB-001 REQ-005
/** A lookup that never resolves again: `all: true` (autoSelectFamily) gets the checked list, otherwise the first. */
export function pinnedLookup(addresses: readonly ResolvedAddress[]): PinnedLookup {
  const list = addresses.map((a) => ({ address: a.address, family: a.family }));
  return (_hostname, options, callback) => {
    const first = list[0];
    if (first === undefined) {
      callback(Object.assign(new Error("no checked address"), { code: "ENOTFOUND" }), "", 0);
      return;
    }
    if (options?.all === true) callback(null, list);
    else callback(null, first.address, first.family);
  };
}

const defaultResolver: Resolver = async (host) =>
  (await dnsPromises.lookup(host, { all: true, verbatim: true })).map((a) => ({ address: a.address, family: a.family === 6 ? 6 : 4 }));

function decoderFor(encoding: string | undefined): Transform | null | "identity" {
  const value = (encoding ?? "").trim().toLowerCase();
  if (value === "" || value === "identity") return "identity";
  if (value.includes(",")) return null;
  if (value === "gzip" || value === "x-gzip") return zlib.createGunzip({ finishFlush: zlib.constants.Z_SYNC_FLUSH });
  if (value === "deflate") return zlib.createInflate({ finishFlush: zlib.constants.Z_SYNC_FLUSH });
  if (value === "br") return zlib.createBrotliDecompress({ finishFlush: zlib.constants.BROTLI_OPERATION_FLUSH });
  return null;
}

const header = (value: string | string[] | undefined): string | undefined => (Array.isArray(value) ? value[0] : value);

export interface HttpsPageFetcherOptions {
  resolve?: Resolver;
  /** Test seam only: the real assembly never passes it (AC-022e). */
  connect?: ConnectFunction;
}

// @MX:WARN: [AUTO] Raw socket and decompression handling: every exit path must settle once and destroy the request.
// @MX:REASON: A missed destroy leaks a socket to an outside host; a missed cap lets a compression bomb fill memory.
// @MX:SPEC: SPEC-WEB-001 REQ-004, REQ-005, REQ-006
/** The real fetcher: Node https, checked and pinned addresses, a fresh Agent per exchange, fixed headers. */
export class HttpsPageFetcher implements PageFetcher {
  private readonly resolve: Resolver;
  private readonly connect: ConnectFunction | undefined;

  constructor(options: HttpsPageFetcherOptions = {}) {
    this.resolve = options.resolve ?? defaultResolver;
    this.connect = options.connect;
  }

  async fetch(url: URL, options: FetchOptions): Promise<FetchResult> {
    const shape = checkUrlShape(url);
    if (!shape.ok) return { kind: "failure", code: "url_blocked" };
    if (options.signal.aborted) return { kind: "failure", code: "fetch_failed" };
    let addresses = options.resolved?.get(shape.host);
    if (addresses === undefined) {
      try {
        addresses = await this.resolve(shape.host);
      } catch {
        return { kind: "failure", code: "fetch_failed" };
      }
      options.resolved?.set(shape.host, addresses);
    }
    if (addresses.length === 0) return { kind: "failure", code: "fetch_failed" };
    if (!checkResolvedAddresses(addresses)) return { kind: "failure", code: "url_blocked" };
    return this.exchange(shape.url, shape.host, addresses, options);
  }

  private exchange(url: URL, host: string, addresses: ResolvedAddress[], options: FetchOptions): Promise<FetchResult> {
    const maxBytes = options.maxBytes ?? PAGE_MAX_BYTES;
    return new Promise<FetchResult>((settle) => {
      let done = false;
      // A fresh Agent per exchange: no keep-alive reuse, no global agent, so no proxy environment applies.
      const agent = new https.Agent({ keepAlive: false, maxSockets: 1 });
      if (this.connect) (agent as unknown as { createConnection: ConnectFunction }).createConnection = this.connect;
      const request = https.request({
        host,
        servername: host,
        port: 443,
        path: `${url.pathname}${url.search}`,
        method: "GET",
        headers: { ...FIXED_HEADERS },
        lookup: pinnedLookup(addresses) as never,
        agent,
      });
      const finish = (result: FetchResult) => {
        if (done) return;
        done = true;
        clearTimeout(timer);
        options.signal.removeEventListener("abort", onAbort);
        request.destroy();
        agent.destroy();
        settle(result);
      };
      const timer = setTimeout(() => finish({ kind: "failure", code: "fetch_timeout" }), options.timeoutMs ?? PAGE_TIMEOUT_MS);
      const onAbort = () => finish({ kind: "failure", code: "fetch_failed" });
      options.signal.addEventListener("abort", onAbort, { once: true });
      request.on("error", () => finish({ kind: "failure", code: "fetch_failed" }));
      request.on("response", (response) => {
        const status = response.statusCode ?? 0;
        const base = {
          kind: "response" as const,
          status,
          ...(header(response.headers["content-type"]) !== undefined && { contentType: header(response.headers["content-type"]) }),
          ...(header(response.headers.location) !== undefined && { location: header(response.headers.location) }),
          wwwAuthenticate: response.headers["www-authenticate"] !== undefined,
        };
        if (status < 200 || status >= 300) {
          finish({ ...base, body: Buffer.alloc(0), truncated: false, received: 0 });
          return;
        }
        if (options.acceptTypes !== undefined) {
          const mime = (base.contentType ?? "").split(";")[0]?.trim().toLowerCase() ?? "";
          if (!options.acceptTypes.includes(mime)) {
            finish({ kind: "failure", code: "unsupported_content" });
            return;
          }
        }
        const decoder = decoderFor(header(response.headers["content-encoding"]));
        if (decoder === null) {
          finish({ kind: "failure", code: "unsupported_encoding" });
          return;
        }
        const length = Number(header(response.headers["content-length"]));
        if (!options.cutOversize && Number.isFinite(length) && length > maxBytes) {
          finish({ kind: "failure", code: "too_large" });
          return;
        }
        const stream = decoder === "identity" ? new PassThrough() : decoder;
        const chunks: Buffer[] = [];
        let size = 0;
        let received = 0;
        let truncated = false;
        let inputClosed = false;
        const complete = () => finish({ ...base, body: Buffer.concat(chunks, size), truncated, received });
        const closeInput = () => {
          if (inputClosed) return;
          inputClosed = true;
          response.removeAllListeners("data");
          response.destroy();
          stream.end();
        };
        stream.on("data", (chunk: Buffer) => {
          if (done) return;
          const room = maxBytes - size;
          if (chunk.length > room) {
            truncated = true;
            chunks.push(chunk.subarray(0, room));
            size += room;
            stream.destroy();
            complete();
            return;
          }
          chunks.push(chunk);
          size += chunk.length;
        });
        stream.on("end", complete);
        stream.on("error", () => (truncated ? complete() : finish({ kind: "failure", code: "fetch_failed" })));
        response.on("data", (chunk: Buffer) => {
          if (inputClosed) return;
          const room = maxBytes - received;
          if (chunk.length > room) {
            truncated = true;
            received += room;
            stream.write(chunk.subarray(0, room));
            closeInput();
            return;
          }
          received += chunk.length;
          stream.write(chunk);
        });
        response.on("end", () => {
          if (!inputClosed) {
            inputClosed = true;
            stream.end();
          }
        });
        response.on("error", () => (truncated ? undefined : finish({ kind: "failure", code: "fetch_failed" })));
      });
      request.end();
    });
  }
}
