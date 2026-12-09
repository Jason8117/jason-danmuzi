import { normalizeUrl } from "./url.js";

// SPEC-WEB-001 REQ-003, design.md §3.1 step 8 and §3.5 (OD-1 (A), no parser dependency): charset decoding and a small
// HTML tokenizer that keeps title, meta, JSON-LD offers, visible text and https links. Hidden elements are dropped so
// text a person cannot see (a common injection carrier) never reaches a model. Pure functions.

/** Links taken from one page. */
export const MAX_LINKS = 100;
/** JSON-LD summary length. */
export const MAX_STRUCTURED_CHARS = 2000;
/** Model input per step (AGENT-001 TOOL_OUTPUT_CHARS). */
export const MODEL_TEXT_CHARS = 4000;

export interface PageMeta {
  description?: string;
  ogTitle?: string;
  ogDescription?: string;
  price?: string;
}

export interface PageLink {
  url: string;
  text: string;
}

export interface ExtractedPage {
  title: string;
  meta: PageMeta;
  /** One line per Product / Offer / AggregateOffer found in JSON-LD. */
  structured: string[];
  /** Visible text, one line per block. */
  text: string;
  links: PageLink[];
  /** A password input exists (recorded as a fact; never a deterministic block, REQ-010). */
  hasPassword: boolean;
}

export type Decoded = { ok: true; text: string; charset: "utf-8" | "euc-kr" } | { ok: false; code: "unsupported_charset" };

const CHARSETS: Record<string, "utf-8" | "euc-kr"> = {
  "utf-8": "utf-8",
  utf8: "utf-8",
  "us-ascii": "utf-8",
  ascii: "utf-8",
  "euc-kr": "euc-kr",
  euckr: "euc-kr",
  cp949: "euc-kr",
  "ks_c_5601-1987": "euc-kr",
  "ks_c_5601": "euc-kr",
  "windows-949": "euc-kr",
  "x-windows-949": "euc-kr",
};

function charsetOf(contentType: string | undefined): string | undefined {
  const match = /charset\s*=\s*"?([^";\s]+)/i.exec(contentType ?? "");
  return match?.[1]?.toLowerCase();
}

// @MX:NOTE: [AUTO] Charset order of design.md §3.1 8: header, then <meta> in the first 1024 bytes, then UTF-8.
/** Decodes a body as UTF-8 or EUC-KR (cp949 names included); any other declared charset is unsupported_charset. */
export function decodeBody(body: Uint8Array, contentType: string | undefined): Decoded {
  let declared = charsetOf(contentType);
  if (declared === undefined && !/^text\/plain/i.test(contentType ?? "")) {
    const head = Buffer.from(body.subarray(0, 1024)).toString("latin1");
    const meta = /<meta[^>]+charset\s*=\s*["']?([\w.:-]+)/i.exec(head);
    declared = meta?.[1]?.toLowerCase();
  }
  const charset = declared === undefined ? "utf-8" : CHARSETS[declared];
  if (charset === undefined) return { ok: false, code: "unsupported_charset" };
  return { ok: true, text: new TextDecoder(charset).decode(body), charset };
}

const NAMED: Record<string, string> = {
  amp: "&", lt: "<", gt: ">", quot: '"', apos: "'", nbsp: " ", copy: "©", reg: "®", trade: "™", middot: "·",
  hellip: "…", ndash: "–", mdash: "—", lsquo: "‘", rsquo: "’", ldquo: "“", rdquo: "”", laquo: "«", raquo: "»",
  bull: "•", times: "×", divide: "÷", won: "₩", yen: "¥", euro: "€", pound: "£", cent: "¢", deg: "°", plusmn: "±",
};

function decodeEntities(text: string): string {
  return text.replace(/&(#x[0-9a-f]+|#\d+|[a-z]+);/gi, (whole, body: string) => {
    if (body.startsWith("#")) {
      const code = body[1] === "x" || body[1] === "X" ? parseInt(body.slice(2), 16) : parseInt(body.slice(1), 10);
      return code > 0 && code <= 0x10ffff && !(code >= 0xd800 && code <= 0xdfff) ? String.fromCodePoint(code) : whole;
    }
    return NAMED[body.toLowerCase()] ?? whole;
  });
}

/** Elements whose content is raw text up to their end tag. */
const RAW_TEXT = new Set(["script", "style", "title", "textarea", "xmp", "iframe", "noembed", "noframes", "noscript"]);
/** Elements whose text is never shown (design.md §3.5); head is hidden too but its title and meta are read. */
const HIDDEN = new Set(["script", "style", "noscript", "template", "svg", "iframe", "object", "head", "math"]);
const VOID = new Set(["area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param", "source", "track", "wbr"]);
const BLOCK = new Set([
  "address", "article", "aside", "blockquote", "br", "dd", "div", "dl", "dt", "fieldset", "figcaption", "figure", "footer",
  "form", "h1", "h2", "h3", "h4", "h5", "h6", "header", "hr", "li", "main", "nav", "ol", "p", "pre", "section", "table",
  "tr", "ul", "body", "html",
]);

type Token =
  | { kind: "text"; text: string }
  | { kind: "start"; name: string; attrs: Map<string, string>; selfClosing: boolean }
  | { kind: "end"; name: string };

const ATTR = /([^\s"'>/=]+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+)))?/g;

function* tokenize(html: string): Generator<Token> {
  let i = 0;
  while (i < html.length) {
    const lt = html.indexOf("<", i);
    if (lt === -1) {
      yield { kind: "text", text: html.slice(i) };
      return;
    }
    if (lt > i) yield { kind: "text", text: html.slice(i, lt) };
    if (html.startsWith("<!--", lt)) {
      const end = html.indexOf("-->", lt + 4);
      i = end === -1 ? html.length : end + 3;
      continue;
    }
    if (html.startsWith("<![CDATA[", lt)) {
      const end = html.indexOf("]]>", lt + 9);
      yield { kind: "text", text: html.slice(lt + 9, end === -1 ? html.length : end) };
      i = end === -1 ? html.length : end + 3;
      continue;
    }
    const tag = /^<(\/?)([a-zA-Z][a-zA-Z0-9:-]*)([^>]*)>/.exec(html.slice(lt, lt + 4096));
    if (!tag) {
      if (/^<[!?]/.test(html.slice(lt, lt + 2))) {
        const end = html.indexOf(">", lt);
        i = end === -1 ? html.length : end + 1;
      } else {
        yield { kind: "text", text: "<" };
        i = lt + 1;
      }
      continue;
    }
    i = lt + tag[0].length;
    const name = (tag[2] ?? "").toLowerCase();
    if (tag[1] === "/") {
      yield { kind: "end", name };
      continue;
    }
    const rest = tag[3] ?? "";
    const attrs = new Map<string, string>();
    for (const match of rest.matchAll(ATTR)) {
      const key = (match[1] ?? "").toLowerCase();
      if (!attrs.has(key)) attrs.set(key, decodeEntities(match[2] ?? match[3] ?? match[4] ?? ""));
    }
    const selfClosing = rest.trimEnd().endsWith("/");
    yield { kind: "start", name, attrs, selfClosing };
    if (RAW_TEXT.has(name) && !selfClosing) {
      const close = new RegExp(`</${name}\\s*>`, "i").exec(html.slice(i));
      const end = close ? i + close.index : html.length;
      yield { kind: "text", text: html.slice(i, end) };
      if (close) yield { kind: "end", name };
      i = close ? end + close[0].length : html.length;
    }
  }
}

function hiddenByAttrs(attrs: Map<string, string>): boolean {
  if (attrs.has("hidden")) return true;
  if ((attrs.get("aria-hidden") ?? "").trim().toLowerCase() === "true") return true;
  if (attrs.get("type")?.toLowerCase() === "hidden") return true;
  const style = (attrs.get("style") ?? "").toLowerCase().replace(/\s+/g, "");
  return /display:none|visibility:hidden|font-size:0(?![.\d])/.test(style);
}

function textOf(value: unknown): string | undefined {
  if (typeof value === "string") return value.trim() || undefined;
  if (typeof value === "number") return String(value);
  return undefined;
}

function typesOf(node: Record<string, unknown>): string[] {
  const type = node["@type"];
  return (Array.isArray(type) ? type : [type]).filter((t): t is string => typeof t === "string");
}

function offerLine(offer: Record<string, unknown>): string {
  const price = textOf(offer["price"]) ?? textOf(offer["lowPrice"]);
  const currency = textOf(offer["priceCurrency"]);
  const availability = textOf(offer["availability"])?.replace(/^https?:\/\/schema\.org\//i, "");
  return [price === undefined ? undefined : [price, currency].filter(Boolean).join(" "), availability].filter(Boolean).join(" · ");
}

function collectStructured(node: unknown, out: string[]): void {
  if (Array.isArray(node)) {
    for (const item of node) collectStructured(item, out);
    return;
  }
  if (node === null || typeof node !== "object") return;
  const record = node as Record<string, unknown>;
  const types = typesOf(record);
  if (types.includes("Product")) {
    const offers = record["offers"];
    const first = Array.isArray(offers) ? offers[0] : offers;
    const offer = first !== null && typeof first === "object" ? offerLine(first as Record<string, unknown>) : "";
    out.push(["Product " + (textOf(record["name"]) ?? ""), offer].filter((part) => part.trim() !== "").join(" · "));
    return;
  }
  const offerType = types.find((type) => type === "Offer" || type === "AggregateOffer");
  if (offerType !== undefined) {
    out.push(`${offerType} ${offerLine(record)}`.trim());
    return;
  }
  for (const value of Object.values(record)) if (value !== null && typeof value === "object") collectStructured(value, out);
}

function capLines(lines: string[], max: number): string[] {
  const kept: string[] = [];
  let used = 0;
  for (const line of lines) {
    const size = line.length + (kept.length > 0 ? 1 : 0);
    if (used + size > max) {
      const room = max - used - (kept.length > 0 ? 1 : 0);
      if (room > 20) kept.push(line.slice(0, room - 1) + "…");
      break;
    }
    kept.push(line);
    used += size;
  }
  return kept;
}

function tidy(text: string): string {
  return text
    .split("\n")
    .map((line) => line.replace(/\s+/g, " ").trim())
    .filter((line) => line !== "")
    .join("\n");
}

// @MX:ANCHOR: [AUTO] What a model may see of a page: visible text, title, meta, JSON-LD offers and https links only.
// @MX:REASON: Hidden markup (hidden, aria-hidden, display:none, script) is where injected instructions hide (REQ-003).
// @MX:SPEC: SPEC-WEB-001 REQ-003
/** Extracts a decoded HTML or plain-text body. `base` resolves relative links. */
export function extractPage(body: string, base: URL, mime: string): ExtractedPage {
  if (!/html/i.test(mime)) return { title: "", meta: {}, structured: [], text: tidy(body), links: [], hasPassword: false };
  const meta: PageMeta = {};
  const structured: string[] = [];
  const links: PageLink[] = [];
  const seen = new Set<string>();
  const stack: { name: string; hidden: boolean }[] = [];
  let title: string | undefined;
  let hasPassword = false;
  let text = "";
  let link: PageLink | undefined;
  let inTitle = false;
  let jsonLd = false;
  const hidden = () => stack.some((entry) => entry.hidden);
  const foreign = () => stack.some((entry) => entry.name === "svg" || entry.name === "template" || entry.name === "math");

  for (const token of tokenize(body)) {
    if (token.kind === "text") {
      if (inTitle) {
        if (title === undefined && !foreign()) title = tidy(decodeEntities(token.text));
      } else if (jsonLd) {
        try {
          collectStructured(JSON.parse(token.text), structured);
        } catch {
          // A broken JSON-LD block is skipped.
        }
      } else if (!hidden()) {
        const piece = decodeEntities(token.text);
        text += piece;
        if (link) link.text += piece;
      }
      continue;
    }
    if (token.kind === "end") {
      inTitle = false;
      jsonLd = false;
      if (token.name === "a" && link) {
        link.text = tidy(link.text);
        link = undefined;
      }
      const at = stack.map((entry) => entry.name).lastIndexOf(token.name);
      if (at !== -1) stack.length = at;
      if (BLOCK.has(token.name)) text += "\n";
      continue;
    }
    const { name, attrs } = token;
    if (name === "meta" && !foreign()) {
      const key = (attrs.get("name") ?? attrs.get("property") ?? "").toLowerCase();
      const content = (attrs.get("content") ?? "").trim();
      if (content !== "") {
        if (key === "description") meta.description ??= content;
        else if (key === "og:title") meta.ogTitle ??= content;
        else if (key === "og:description") meta.ogDescription ??= content;
        else if (key === "product:price:amount" || key === "og:price:amount") meta.price ??= content;
      }
    }
    if (name === "input" && (attrs.get("type") ?? "").toLowerCase() === "password") hasPassword = true;
    if (BLOCK.has(name)) text += "\n";
    const isHidden = HIDDEN.has(name) || hiddenByAttrs(attrs);
    if (name === "a" && !hidden() && !isHidden && links.length < MAX_LINKS) {
      const href = attrs.get("href");
      let url: string | null = null;
      try {
        url = href === undefined ? null : normalizeUrl(new URL(href, base));
      } catch {
        url = null;
      }
      if (url !== null && !seen.has(url)) {
        seen.add(url);
        link = { url, text: "" };
        links.push(link);
      }
    }
    if (name === "title") inTitle = true;
    if (name === "script" && (attrs.get("type") ?? "").toLowerCase() === "application/ld+json") jsonLd = true;
    if (!VOID.has(name) && !token.selfClosing) stack.push({ name, hidden: isHidden });
  }
  if (link) link.text = tidy(link.text);
  return { title: title ?? "", meta, structured: capLines(structured, MAX_STRUCTURED_CHARS), text: tidy(text), links, hasPassword };
}

export interface RenderOptions {
  /** The page's own placeholder ("[링크3]", "[주소1]") or "". */
  label: string;
  /** Host and path of the page (no query). */
  where: string;
  fetchedAt: string;
  /** Placeholder of a link that became a source; links without one are listed as not sources. */
  linkLabel?: (url: string) => string | undefined;
  maxChars?: number;
}

/** The model text of design.md §3.5. Masking is the caller's job (urlMask.maskToolText). */
export function renderPageText(page: ExtractedPage, options: RenderOptions): string {
  const lines = [`[page] ${options.label}  (${options.where}, fetched ${options.fetchedAt})`.replace("[page]  ", "[page] ")];
  if (page.title) lines.push(`title: ${page.title}`);
  const metaText = page.meta.description ?? page.meta.ogDescription;
  if (metaText) lines.push(`meta: ${metaText}`);
  if (page.meta.price) lines.push(`meta price: ${page.meta.price}`);
  for (const line of page.structured) lines.push(`structured: ${line}`);
  const sourced: string[] = [];
  const other: string[] = [];
  for (const link of page.links) {
    const label = options.linkLabel?.(link.url);
    if (label !== undefined) sourced.push(`${label} ${link.text}`.trim());
    else other.push(`${link.url} ${link.text}`.trim());
  }
  const tail: string[] = [];
  if (sourced.length > 0) tail.push(`links (first 20, sources): ${sourced.slice(0, 20).join(", ")}`);
  if (other.length > 0) tail.push(`links (not sources): ${other.slice(0, 20).join(", ")}`);
  const max = options.maxChars ?? MODEL_TEXT_CHARS;
  const head = [...lines, "text:"].join("\n");
  const footer = tail.length > 0 ? "\n" + tail.join("\n") : "";
  const room = Math.max(0, max - Array.from(head).length - Array.from(footer).length - 2);
  const body = Array.from(page.text);
  const cut = body.length > room ? body.slice(0, Math.max(0, room - 1)).join("") + "…" : page.text;
  return Array.from(`${head}\n${cut}${footer}`).slice(0, max).join("");
}
