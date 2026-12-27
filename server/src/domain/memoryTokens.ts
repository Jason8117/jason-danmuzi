import { sensitiveMemoryReason } from "./sensitiveMemory.js";

// SPEC-MEM-001 design.md §3.3 (D9): the one tokenizer and match rule the memory candidate gate (§3.3), the memory
// web gate (§3.8) and the sensitive word rule (§2.5) share. Pure functions; no model, no keyword intent (AI-first:
// these only guard what leaves the server or what is saved without a tap).

/** Rule 3: one trailing particle, longest first. */
const PARTICLES = ["이라고", "라고", "에서", "에게", "한테", "으로", "이랑", "처럼", "보다", "까지", "부터", "은", "는", "이", "가", "을", "를", "에", "로", "도", "만", "와", "과", "랑", "의"];
/** Rule 5: common words that carry no content. */
const COMMON = new Set(
  "기억|기억해|기억해줘|해줘|줘요|나는|저는|우리|제가|내가|그거|이거|저거|그냥|항상|자주|보통|정말|진짜|근처|오늘|내일|지금|있음|없음|좋아|좋아함|싫어|싫어함|부름|불러|해요|했어|하는|있어|없어".split("|"),
);
/** The fixed remember phrases of §3.3-4. */
const REMEMBER = ["기억해", "기억하고", "외워", "잊지마", "잊지말", "remember"];

export const MEMORY_CATEGORIES = ["about_me", "places", "people", "preferences"] as const;
export type MemoryCategory = (typeof MEMORY_CATEGORIES)[number];
/** Categories whose words may reach a search service (OD-10 (A), design.md §3.8). */
export const WEB_ALLOWED_CATEGORIES: readonly MemoryCategory[] = ["places", "preferences"];

const chars = (text: string) => [...text].length;

/** Rules 1-3: NFKC, lower case, split on anything that is not a letter or digit, one particle off. */
export function rawTokens(text: string): string[] {
  const out: string[] = [];
  for (const piece of text.normalize("NFKC").toLowerCase().split(/[^\p{L}\p{N}]+/u)) {
    if (piece === "") continue;
    // A token that is only a particle belongs to the quoted word before it ("'어머니'라고"); it has no content.
    if (PARTICLES.includes(piece)) continue;
    const particle = PARTICLES.find((p) => piece.endsWith(p) && chars(piece) - chars(p) >= 2);
    out.push(particle ? piece.slice(0, piece.length - particle.length) : piece);
  }
  return out;
}

/** Rules 1-5: the content words of a text. */
export function contentTokens(text: string): string[] {
  return rawTokens(text).filter((token) => chars(token) >= 2 && !COMMON.has(token));
}

/** Rule 6: equal, or one is a prefix of the other with an overlap of two or more characters. */
export function tokensMatch(a: string, b: string): boolean {
  if (a === b) return true;
  const [short, long] = chars(a) <= chars(b) ? [a, b] : [b, a];
  return chars(short) >= 2 && long.startsWith(short);
}

export const matchesAny = (token: string, others: readonly string[]) => others.some((other) => tokensMatch(token, other));

/** True when the user's own sentence holds one of the fixed remember phrases (design.md §3.3-4). */
export function hasRememberRequest(text: string): boolean {
  const tokens = rawTokens(text);
  const values = [...tokens, ...tokens.slice(1).map((token, i) => tokens[i] + token)];
  return values.some((value) => REMEMBER.some((phrase) => value.startsWith(phrase)));
}

export interface MemoryCandidate {
  kind: "told" | "noticed";
  category: MemoryCategory;
  text: string;
}

export interface HistoryLine {
  role: string;
  text: string;
}

/** History roles whose words make a "told" candidate a suggestion instead (results, mail, attachments). */
const RESULT_ROLES = new Set(["run", "lookup", "mail", "attachment"]);

// @MX:ANCHOR: [AUTO] The memory candidate gate: what the model proposes is saved without a tap only through here.
// @MX:REASON: REQ-012/013: an injected result line must never become a saved fact; a sensitive fact is never kept.
// @MX:SPEC: SPEC-MEM-001 REQ-012
/** design.md §3.3 gate steps 1-4 on the model's candidate; null when dropped. */
export function gateMemoryCandidate(
  value: unknown,
  userText: string,
  history: readonly HistoryLine[],
): { candidate: MemoryCandidate | null; refused?: "sensitive" } {
  if (typeof value !== "object" || value === null) return { candidate: null };
  const raw = value as Record<string, unknown>;
  const kind = raw.kind === "told" || raw.kind === "noticed" ? raw.kind : null;
  const category = (MEMORY_CATEGORIES as readonly unknown[]).includes(raw.category) ? (raw.category as MemoryCategory) : null;
  const text = typeof raw.text === "string" ? raw.text.trim() : "";
  if (kind === null || category === null || chars(text) < 1 || chars(text) > 100) return { candidate: null };
  if (sensitiveMemoryReason(text) !== null) return { candidate: null, refused: "sensitive" };
  const words = contentTokens(text);
  const said = contentTokens(userText);
  if (!words.some((word) => matchesAny(word, said))) return { candidate: null };
  let out: MemoryCandidate["kind"] = kind;
  if (kind === "told") {
    const results = history.filter((line) => RESULT_ROLES.has(line.role)).flatMap((line) => contentTokens(line.text));
    const foreign = words.some((word) => !matchesAny(word, said));
    const fromResults = words.some((word) => matchesAny(word, results));
    if (!hasRememberRequest(userText) || foreign || fromResults) out = "noticed";
  }
  return { candidate: { kind: out, category, text } };
}
