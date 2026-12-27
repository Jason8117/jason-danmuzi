import { maskSensitiveDigits } from "../../domain/approvalComment.js";
import { dialableNumberSpans, maskPhoneNumbers } from "../../domain/intake.js";
import { maskRecordText } from "../mask.js";
import { extractRequestNumbers } from "../numberSource.js";
import { isPracticeHost } from "./practiceRoute.js";
import type { RunProvenance } from "./provenance.js";
import { TECH_NAME_EXCEPTIONS, TLDS } from "./tlds.js";
import { hostAndPath, normalizeUrl, sourceKey } from "./url.js";

// SPEC-WEB-001 REQ-024, design.md §4.3: URLs are taken out of text before any masking, so masking never breaks a
// source URL (audit 1 M-2). Order for the request: URLs -> [주소n], bare domains noted -> phone numbers -> masking.

/** Request URLs taken as sources; more stay as text and are masked like any other text. */
export const MAX_REQUEST_URLS = 10;

// A URL ends at whitespace, Hangul, brackets, quotes and angle brackets (E-3); trailing sentence punctuation is cut.
const URL_IN_TEXT = /https:\/\/[^\s<>"'`()[\]{}「」『』ㄱ-ㆎ가-힣]+/giu;
const TRAILING = /[.,;:!?…]+$/u;
const BARE_HOST = /(?<![\w@./-])((?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+[a-z0-9-]+)(?![\w-]|\.[a-z0-9])/gi;

export interface RequestUrlOptions {
  /** Practice setting: practice host names are bare domains too (audit 3 m-2). */
  practice?: boolean;
}

export interface ExtractedRequest {
  text: string;
  urls: string[];
  bareHosts: string[];
}

function urlSpans(text: string): { start: number; end: number; raw: string }[] {
  const spans: { start: number; end: number; raw: string }[] = [];
  for (const match of text.matchAll(URL_IN_TEXT)) {
    const raw = match[0].replace(TRAILING, "");
    if (raw.length <= "https://".length) continue;
    spans.push({ start: match.index, end: match.index + raw.length, raw });
  }
  return spans;
}

function isBareHost(host: string, practice: boolean): boolean {
  if (TECH_NAME_EXCEPTIONS.has(host)) return false;
  if (practice && isPracticeHost(host)) return true;
  const last = host.slice(host.lastIndexOf(".") + 1);
  return !/^\d+$/.test(last) && TLDS.has(last);
}

/**
 * Replaces each https URL with a placeholder (the same URL gets the same one) and lists bare domains, whose text is
 * left as written. `assign` names the placeholder; by default [주소1], [주소2], ...
 */
export function extractRequestUrls(text: string, options: RequestUrlOptions = {}, assign?: (url: string) => string | undefined): ExtractedRequest {
  const urls: string[] = [];
  const names = new Map<string, string>();
  let out = "";
  let last = 0;
  for (const span of urlSpans(text)) {
    const url = normalizeUrl(span.raw);
    if (url === null) continue;
    let name = names.get(url);
    if (name === undefined && urls.length < MAX_REQUEST_URLS) {
      name = assign ? assign(url) : `[주소${urls.length + 1}]`;
      if (name === undefined) continue;
      urls.push(url);
      names.set(url, name);
    }
    if (name === undefined) continue;
    out += text.slice(last, span.start) + name;
    last = span.end;
  }
  out += text.slice(last);
  const bareHosts: string[] = [];
  for (const match of out.matchAll(BARE_HOST)) {
    const host = (match[1] ?? "").toLowerCase();
    if (isBareHost(host, options.practice ?? false) && !bareHosts.includes(host)) bareHosts.push(host);
  }
  return { text: out, urls, bareHosts };
}

export interface PreparedRequest {
  /** The request as stored and shown to models: URL placeholders, number placeholders, masking. */
  masked: string;
  /** Dialable request numbers (AGENT-001 numberRef), in order. */
  numbers: string[];
  urls: string[];
  bareHosts: string[];
}

// @MX:ANCHOR: [AUTO] The REQ-024 order for request text: URLs out first, then numbers, then masking.
// @MX:REASON: Masking before extraction would turn digits inside a source URL into placeholders and break reads (audit 1 M-2).
// @MX:SPEC: SPEC-WEB-001 REQ-024
/** Prepares request text for a run and fills the run's source set (request URLs and bare domains). */
export function prepareRequest(text: string, provenance: RunProvenance, options: RequestUrlOptions = {}): PreparedRequest {
  const extracted = extractRequestUrls(text, options, (url) => provenance.addRequest(url));
  for (const host of extracted.bareHosts) provenance.addBareDomain(host);
  const { masked, numbers } = extractRequestNumbers(extracted.text);
  return { masked, numbers, urls: extracted.urls, bareHosts: extracted.bareHosts };
}

const HTTP_URL_IN_TEXT = /http:\/\/[^\s<>"'`()[\]{}「」『』ㄱ-ㆎ가-힣]+/giu;

// @MX:NOTE: [AUTO] SPEC-MEM-001 design.md §3.4-2: the standalone request text gets only the placeholders of what the
// user typed (`said`, already through prepareRequest); same extractors and keys as prepareRequest, no new ones. A link,
// bare domain or number found only in the request text becomes "…", never a placeholder or a source.
/** The request text aligned to the user's sentence: [주소n] / [전화번호n] of `said`, everything else removed. */
export function alignRequestText(text: string, said: Pick<PreparedRequest, "urls" | "bareHosts" | "numbers">, options: RequestUrlOptions = {}): string {
  const keys = said.urls.map((url) => sourceKey(url));
  let linked = "";
  let last = 0;
  for (const span of urlSpans(text)) {
    const key = sourceKey(span.raw);
    const n = key === null ? 0 : keys.indexOf(key) + 1;
    linked += text.slice(last, span.start) + (n > 0 ? `[주소${n}]` : "…");
    last = span.end;
  }
  linked += text.slice(last);
  const hosted = linked
    .replace(HTTP_URL_IN_TEXT, "…")
    .replace(BARE_HOST, (match: string, host: string) => {
      const name = host.toLowerCase();
      return isBareHost(name, options.practice ?? false) && !said.bareHosts.includes(name) ? "…" : match;
    });
  let out = "";
  last = 0;
  for (const span of dialableNumberSpans(hosted)) {
    const n = said.numbers.indexOf(span.e164) + 1;
    out += hosted.slice(last, span.start) + (n > 0 ? `[전화번호${n}]` : "…");
    last = span.end;
  }
  out += hosted.slice(last);
  return maskRecordText(out, 500);
}

/** Tool output for models: sourced URLs become their placeholders, then the usual masking (no length cap here). */
export function maskToolText(text: string, provenance: RunProvenance): string {
  let out = "";
  let last = 0;
  for (const span of urlSpans(text)) {
    const placeholder = provenance.placeholderFor(span.raw);
    if (placeholder === undefined) continue;
    out += text.slice(last, span.start) + placeholder;
    last = span.end;
  }
  out += text.slice(last);
  return maskSensitiveDigits(maskPhoneNumbers(out));
}

/** A URL as records and logs keep it: host and masked path, never the query (REQ-015, AC-024d). */
export function recordUrl(url: string | URL): string {
  return maskRecordText(hostAndPath(url));
}
