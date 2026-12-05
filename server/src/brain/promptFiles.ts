import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { CALL_PERSON_SAFETY, CALL_SAFETY, CONTRACTS, SAFETY, fixedText, type JsonPromptId } from "./promptSafety.js";

// SPEC-PROMPT-001 REQ-001..005 (design.md §2, §4): the tunable prompt files under server/prompts/, read once at start.

/** The prompt files the server loads (OD-5 (A): 10 model prompts + 4 opening lines). */
export const PROMPT_IDS = [
  "call-agent",
  "call-person",
  "opening-business-ko",
  "opening-business-en",
  "opening-person-ko",
  "opening-person-en",
  "plan",
  "intake",
  "summary",
  "entities",
  "relevance",
  "lookup-search",
  "lookup-organize",
  "vision",
] as const;
export type PromptId = (typeof PROMPT_IDS)[number];

/** design.md §2.1: the placeholders each file must and may use. System prompts take none; values travel as user JSON. */
export const PROMPT_MANIFEST: Record<PromptId, { required: readonly string[]; optional: readonly string[] }> = {
  "call-agent": { required: ["requesterName", "languageName"], optional: [] },
  "call-person": { required: [], optional: ["requesterName"] },
  "opening-business-ko": { required: ["requesterName"], optional: [] },
  "opening-business-en": { required: ["requesterName"], optional: [] },
  "opening-person-ko": { required: ["requesterName"], optional: [] },
  "opening-person-en": { required: ["requesterName"], optional: [] },
  plan: { required: [], optional: [] },
  intake: { required: [], optional: [] },
  summary: { required: [], optional: [] },
  entities: { required: [], optional: [] },
  relevance: { required: [], optional: [] },
  "lookup-search": { required: [], optional: [] },
  "lookup-organize": { required: [], optional: [] },
  vision: { required: [], optional: [] },
};

export interface PromptFile {
  readonly id: PromptId;
  readonly version: number;
  /** The body with comments removed and blank lines tidied; this is what the hash covers. */
  readonly body: string;
  /** `<id>@<version>#<hash8>` (REQ-005). */
  readonly tag: string;
  readonly source: "bundled" | "override";
}

// @MX:ANCHOR: [AUTO] The loaded prompt set every model call and every call instruction is built from.
// @MX:REASON: SPEC-PROMPT-001 REQ-004 (OD-3 (A)): frozen after start, so one call or plan always uses one version.
// @MX:SPEC: SPEC-PROMPT-001
export interface PromptSet {
  get(id: PromptId): PromptFile;
  /** Tag per id, in PROMPT_IDS order. */
  tags(): Record<PromptId, string>;
  /** A JSON prompt as sent: tuning body, fixed contract, fixed safety block (design.md §3.1). */
  system(id: JsonPromptId): string;
  /** SHA-256 prefix of every fixed contract and safety block. */
  readonly fixed8: string;
  /** SHA-256 prefix of all tags plus fixed8: changes when any file or any fixed block changes. */
  readonly setHash8: string;
  /** Ids taken from the override folder (PROMPTS_DIR or eval --prompts). */
  readonly overrides: readonly PromptId[];
}

export class PromptLoadError extends Error {
  constructor(readonly lines: readonly string[]) {
    super(`Prompt files are invalid:\n${lines.join("\n")}`);
    this.name = "PromptLoadError";
  }
}

/** server/prompts/ from both src/brain/*.ts and dist/brain/*.js (research.md R4). */
export const BUNDLED_PROMPTS_DIR = fileURLToPath(new URL("../../prompts/", import.meta.url));

export const hash8 = (text: string) => createHash("sha256").update(text).digest("hex").slice(0, 8);

const COMMENT = /<!--[\s\S]*?-->/g;

/** Removes `<!-- … -->` comments, trims blank lines at both ends and folds runs of blank lines into one. */
export function stripComments(text: string): string {
  const lines = text.replace(COMMENT, "").split("\n");
  const out: string[] = [];
  for (const line of lines) {
    const blank = line.trim() === "";
    if (blank && (out.length === 0 || out[out.length - 1] === "")) continue;
    out.push(blank ? "" : line);
  }
  while (out.length > 0 && out[out.length - 1] === "") out.pop();
  return out.join("\n");
}

/** design.md §4: a placeholder value is one line of plain text that can never form another placeholder. */
export function normalizeValue(value: string): string {
  let text = value.replace(/\r\n|[\u0000-\u001f\u007f]/g, " ");
  let before: string;
  do {
    before = text;
    text = text.replaceAll("{{", "").replaceAll("}}", "");
  } while (text !== before);
  return text.trim();
}

const PLACEHOLDER = /\{\{(\w+)\}\}/g;

/** Single pass: inserted values are never scanned again, and this never throws at run time (REQ-001). */
export function fill(file: Pick<PromptFile, "body">, vars: Readonly<Record<string, string>>): string {
  return file.body.replace(PLACEHOLDER, (_whole, name: string) => normalizeValue(vars[name] ?? ""));
}

interface Parsed {
  header: Record<string, string>;
  body: string;
}

function parseFile(text: string): Parsed | string {
  const normalized = text.replace(/\r\n/g, "\n");
  if (!normalized.startsWith("---\n")) return "missing front matter";
  const end = normalized.indexOf("\n---\n", 3);
  if (end === -1) return "unterminated front matter";
  const header: Record<string, string> = {};
  for (const line of normalized.slice(4, end).split("\n")) {
    if (line.trim() === "") continue;
    const colon = line.indexOf(":");
    if (colon === -1) return `bad front matter line "${line.trim()}"`;
    header[line.slice(0, colon).trim()] = line.slice(colon + 1).trim();
  }
  return { header, body: normalized.slice(end + 5) };
}

/** Checks one file and returns its errors (empty when valid). */
function checkFile(id: PromptId, parsed: Parsed): string[] {
  const errors: string[] = [];
  if (parsed.header.id !== id) errors.push(`id "${parsed.header.id ?? ""}" does not match the file name`);
  if (!/^[1-9]\d*$/.test(parsed.header.version ?? "")) errors.push("version must be a positive integer");
  return errors;
}

export interface LoadOptions {
  bundledDir?: string;
  overrideDir?: string;
}

// @MX:ANCHOR: [AUTO] Start-up loader: index.ts, container.ts, eval --check-prompts and tests all go through it.
// @MX:REASON: SPEC-PROMPT-001 REQ-002: one validation for every path, so a file that loads in a test loads on the server.
// @MX:SPEC: SPEC-PROMPT-001
/** Reads and checks every prompt file once; throws PromptLoadError listing `<file>: <reason>` lines. */
export function loadPromptSet(options: LoadOptions = {}): PromptSet {
  const bundledDir = options.bundledDir ?? BUNDLED_PROMPTS_DIR;
  const errors: string[] = [];
  const files = new Map<PromptId, PromptFile>();
  const overrides: PromptId[] = [];

  for (const id of PROMPT_IDS) {
    const name = `${id}.md`;
    let text: string | undefined;
    let source: PromptFile["source"] = "bundled";
    if (options.overrideDir) {
      try {
        text = readFileSync(join(options.overrideDir, name), "utf8");
        source = "override";
      } catch {
        text = undefined;
      }
    }
    if (text === undefined) {
      try {
        text = readFileSync(join(bundledDir, name), "utf8");
      } catch {
        errors.push(`${name}: file not found`);
        continue;
      }
    }
    const parsed = parseFile(text);
    if (typeof parsed === "string") {
      errors.push(`${name}: ${parsed}`);
      continue;
    }
    const problems = checkFile(id, parsed);
    if (problems.length > 0) {
      for (const problem of problems) errors.push(`${name}: ${problem}`);
      continue;
    }
    const body = stripComments(parsed.body);
    const version = Number(parsed.header.version);
    files.set(id, Object.freeze({ id, version, body, tag: `${id}@${version}#${hash8(body)}`, source }));
    if (source === "override") overrides.push(id);
  }
  if (errors.length > 0) throw new PromptLoadError(errors);

  const tags = Object.fromEntries(PROMPT_IDS.map((id) => [id, files.get(id)!.tag])) as Record<PromptId, string>;
  const fixed8 = hash8(fixedText());
  const setHash8 = hash8([...PROMPT_IDS.map((id) => tags[id]), fixed8].join("\n"));
  const systems = new Map<JsonPromptId, string>();
  const set: PromptSet = {
    get: (id) => files.get(id)!,
    tags: () => ({ ...tags }),
    system: (id) => {
      let text = systems.get(id);
      if (text === undefined) {
        text = [fill(files.get(id)!, {}), CONTRACTS[id], SAFETY[id]].join("\n\n");
        systems.set(id, text);
      }
      return text;
    },
    fixed8,
    setHash8,
    overrides: Object.freeze([...overrides]),
  };
  return Object.freeze(set);
}

let bundled: PromptSet | undefined;

/** The repository set, loaded once on first use; the default for code built without an explicit set (tests, eval). */
export function bundledPromptSet(): PromptSet {
  bundled ??= loadPromptSet();
  return bundled;
}

/** design.md §7: the set tests pass where production passes the container's set. */
export const testPromptSet = bundledPromptSet;

/** The safety block a call instruction must end with (REQ-006). */
export function callSafetyBlock(person: boolean): string {
  return person ? CALL_PERSON_SAFETY : CALL_SAFETY;
}
