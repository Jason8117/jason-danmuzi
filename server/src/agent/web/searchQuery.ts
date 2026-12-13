import { domainToASCII } from "node:url";
import { GENERAL_WORDS, PARTICLES } from "./generalWords.js";
import { isPracticeHost } from "./practiceRoute.js";
import { TECH_NAME_EXCEPTIONS, TLDS } from "./tlds.js";

// SPEC-WEB-001 REQ-023, design.md §4.5: the web.search query gate. Pure functions. It stops only URLs written out
// literally; spelled-out addresses ("evil 점 com") pass here and are narrowed by the replan word limit (OD-11 (A′)).

/** The server reason line a replan receives when a step's query held a URL (REQ-023). */
export const URL_QUERY_REASON = "검색어에 주소가 있어 실행하지 않았어요. 사이트를 좁히려면 site를 쓰세요";
/** The server reason line when a replanned query used a word only seen in tool output (OD-11 (A′)). */
export const REPLAN_WORD_REASON = "읽은 글의 낱말로는 새로 검색하지 않아요";

export interface QueryGateOptions {
  /** Practice setting (WEB_FETCH_FAKE, evals): practice host names count as URL shapes too. */
  practice?: boolean;
}

export type QueryCheck = { ok: true } | { ok: false; code: "query_has_url"; reason: string };

const DOT_VARIANTS = /[。．｡]/g;
const DOTTED_WORD = /[\p{L}\p{N}-]+(?:\.[\p{L}\p{N}-]+)+/gu;
const IPV4 = /(?<![\d.])\d{1,3}(?:\.\d{1,3}){3}(?![\d.]?\d)/;
const IPV6 = /\[[0-9a-f.]*:[0-9a-f:.]*\]/i;

/** NFKC plus the ideographic and full-width dots folded to "." (audit 3 m-1). */
function normalize(query: string): string {
  return query.normalize("NFKC").replace(DOT_VARIANTS, ".");
}

function stripParticle(word: string): string {
  for (const particle of PARTICLES) {
    if (word.length > particle.length && word.endsWith(particle)) return word.slice(0, -particle.length);
  }
  return word;
}

function isTld(label: string): boolean {
  const ascii = domainToASCII(label).toLowerCase();
  return ascii !== "" && TLDS.has(ascii);
}

function dottedWordIsUrl(word: string, practice: boolean): boolean {
  const lower = word.toLowerCase();
  if (TECH_NAME_EXCEPTIONS.has(lower)) return false;
  if (practice && isPracticeHost(lower)) return true;
  const last = lower.slice(lower.lastIndexOf(".") + 1);
  // A Korean particle glued to the TLD ("coupang.com에서") must not hide it: try the label, the label without one
  // particle and its leading ASCII run.
  const ascii = /^[a-z0-9-]+/.exec(last)?.[0];
  return [last, stripParticle(last), ascii].some((label) => label !== undefined && isTld(label));
}

// @MX:ANCHOR: [AUTO] The web.search query gate: a step whose query holds a literal URL never reaches the provider.
// @MX:REASON: A query is the one string sent off the server for every search; a URL in it is the exfiltration channel of audit C-1.
// @MX:SPEC: SPEC-WEB-001 REQ-023
/** True when the query holds a literal address: a scheme, www., xn--, an IP, or a dotted word ending in a real TLD. */
export function hasUrlShape(query: string, options: QueryGateOptions = {}): boolean {
  const text = normalize(query);
  const lower = text.toLowerCase();
  if (lower.includes("://") || lower.includes("www.") || lower.includes("xn--")) return true;
  if (IPV4.test(text) || IPV6.test(text)) return true;
  for (const match of text.matchAll(DOTTED_WORD)) {
    if (dottedWordIsUrl(match[0], options.practice ?? false)) return true;
  }
  return false;
}

/** Query words as design.md §4.5 compares them: NFKC, lowercase, edge punctuation off, one particle off. */
export function queryWords(text: string): string[] {
  return normalize(text)
    .toLowerCase()
    .split(/\s+/)
    .map((word) => word.replace(/^[\p{P}\p{S}]+|[\p{P}\p{S}]+$/gu, ""))
    .filter((word) => word !== "")
    .map(stripParticle);
}

/** Every form a word may be matched by: as written (normalized) and without one particle. */
function forms(text: string): Set<string> {
  const out = new Set<string>();
  for (const word of normalize(text).toLowerCase().split(/\s+/)) {
    const bare = word.replace(/^[\p{P}\p{S}]+|[\p{P}\p{S}]+$/gu, "");
    if (bare === "") continue;
    out.add(bare);
    out.add(stripParticle(bare));
  }
  return out;
}

const GENERAL_FORMS: ReadonlySet<string> = new Set([...GENERAL_WORDS].flatMap((word) => [word, stripParticle(word)]));

export interface ReplanQueryContext {
  /** The masked request text of the run. */
  request: string;
  /** Queries of this run's earlier web.search steps. */
  previousQueries: readonly string[];
}

// @MX:WARN: [AUTO] OD-11 (A′) word limit: a replanned query may only reuse request words, earlier query words and GENERAL_WORDS.
// @MX:REASON: Words seen only in tool output (spelled-out addresses, page fragments) would otherwise leave through the provider.
// @MX:SPEC: SPEC-WEB-001 REQ-023
/** The gate for a web.search step a replan added: the URL-shape gate, then the OD-11 (A′) word limit. */
export function checkReplanQuery(query: string, context: ReplanQueryContext, options: QueryGateOptions = {}): QueryCheck {
  if (hasUrlShape(query, options)) return { ok: false, code: "query_has_url", reason: URL_QUERY_REASON };
  const allowed = new Set([...forms(context.request), ...context.previousQueries.flatMap((q) => [...forms(q)])]);
  const words = normalize(query)
    .toLowerCase()
    .split(/\s+/)
    .map((word) => word.replace(/^[\p{P}\p{S}]+|[\p{P}\p{S}]+$/gu, ""))
    .filter((word) => word !== "");
  const ok = words.length > 0 && words.every((word) => [word, stripParticle(word)].some((form) => allowed.has(form) || GENERAL_FORMS.has(form)));
  return ok ? { ok: true } : { ok: false, code: "query_has_url", reason: REPLAN_WORD_REASON };
}

/** The gate for a first-plan web.search step: the URL-shape gate only. */
export function checkFirstQuery(query: string, options: QueryGateOptions = {}): QueryCheck {
  return hasUrlShape(query, options) ? { ok: false, code: "query_has_url", reason: URL_QUERY_REASON } : { ok: true };
}
