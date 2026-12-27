import { createHash } from "node:crypto";
import { readFileSync, statSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { hasAiDisclosure } from "../domain/aiDisclosure.js";
import {
  CALL_PERSON_SAFETY,
  CALL_SAFETY,
  CONTRACTS,
  AGENT_CONTEXT_SAFETY,
  CONTRACTS_WITH_AGENT_RUNS,
  intakeContract,
  intakeSafety,
  SAFETY,
  fixedText,
  forbiddenPatterns,
  isReservedHeading,
  type JsonPromptId,
} from "./promptSafety.js";

// SPEC-PROMPT-001 REQ-001..005 (design.md §2, §4): the tunable prompt files under server/prompts/, read once at start.

/** The prompt files the server loads (OD-5 (A): 10 model prompts + 4 opening lines; SPEC-AGENT-001 adds the 2 agent prompts). */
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
  "agent-plan",
  "agent-result",
  "mail-read",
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
  "agent-plan": { required: [], optional: [] },
  "agent-result": { required: [], optional: [] },
  "mail-read": { required: [], optional: [] },
};

/**
 * SPEC-AGENT-001 M6 live 1 diagnosis: request flags a file may test with a `[flag]` line … `[/flag]` line. The lines in
 * between reach the model only when the request has the flag, so without it the prompt is what it was before the flag.
 */
export const PROMPT_FLAGS: Partial<Record<PromptId, readonly PromptFlag[]>> = {
  intake: ["agentRuns", "mail", "context", "memory"],
  // SPEC-MEM-001 design.md §3.5: the run carries said, context or memory.
  "agent-plan": ["context"],
  "agent-result": ["context"],
};
/**
 * SPEC-INTG-002 REQ-011: "mail" — the request carries mailConnected (true or false).
 * SPEC-MEM-001 design.md §3.1: "context" — intake with "conversation": true, or a run with said / context / memory;
 * "memory" — intake with a "memory" array.
 */
export type PromptFlag = "agentRuns" | "mail" | "context" | "memory";
export type PromptFlags = Partial<Record<PromptFlag, boolean>>;

const FLAG_LINE = /^\[(\/?)([A-Za-z]\w*)\]$/;

/** The body for one request: flagged lines kept or dropped, the marker lines always dropped. */
export function renderBody(body: string, flags: PromptFlags = {}): string {
  if (!body.split("\n").some((line) => FLAG_LINE.test(line))) return body;
  const out: string[] = [];
  let keep = true;
  for (const line of body.split("\n")) {
    const marker = FLAG_LINE.exec(line);
    if (marker) {
      keep = marker[1] === "/" ? true : flags[marker[2] as PromptFlag] === true;
      continue;
    }
    if (keep) out.push(line);
  }
  return stripComments(out.join("\n"));
}

/** Start-up check of the `[flag]` … `[/flag]` lines: known flag for this file, closed, not nested. */
function checkFlagLines(id: PromptId, body: string): string[] {
  const errors: string[] = [];
  const allowed = PROMPT_FLAGS[id] ?? [];
  let open: string | undefined;
  for (const line of body.split("\n")) {
    const marker = FLAG_LINE.exec(line);
    if (!marker) continue;
    const [, close, name] = marker as unknown as [string, string, string];
    if (!(allowed as readonly string[]).includes(name)) errors.push(`unknown flag line [${close}${name}]`);
    else if (close === "/" && open !== name) errors.push(`[/${name}] without [${name}]`);
    else if (close !== "/" && open !== undefined) errors.push(`[${name}] inside [${open}]`);
    open = close === "/" ? undefined : name;
  }
  if (open !== undefined) errors.push(`[${open}] is never closed`);
  return errors;
}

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
  /**
   * A JSON prompt as sent: tuning body, fixed contract, fixed safety block (design.md §3.1). `flags` selects the
   * `[flag]` lines and the flagged contract (SPEC-AGENT-001 M6: intake with "agentRuns": true).
   */
  system(id: JsonPromptId, flags?: PromptFlags): string;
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

const HEADER_KEYS = ["id", "version", "description"] as const;
/** REQ-002: a body above this many bytes (comments removed) is refused. */
export const MAX_BODY_BYTES = 16 * 1024;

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

// @MX:NOTE: [AUTO] REQ-002/007/008 start-up checks. Placeholder, heading and pattern checks run on the body with
// comments removed, so an owner's Korean note may name a forbidden word without failing the start.
/** Checks one file and returns its errors (empty when valid); `body` is the comment-free body when there were none. */
function checkFile(id: PromptId, parsed: Parsed): { errors: string[]; body: string } {
  const errors: string[] = [];
  for (const key of Object.keys(parsed.header)) {
    if (!(HEADER_KEYS as readonly string[]).includes(key)) errors.push(`unknown front matter key "${key}"`);
  }
  for (const key of HEADER_KEYS) if (parsed.header[key] === undefined) errors.push(`missing front matter key "${key}"`);
  if (parsed.header.id !== undefined && parsed.header.id !== id) errors.push(`id "${parsed.header.id}" does not match the file name`);
  if (parsed.header.version !== undefined && !/^[1-9]\d*$/.test(parsed.header.version)) errors.push("version must be a positive integer");

  const withoutComments = parsed.body.replace(COMMENT, "");
  if (withoutComments.includes("<!--")) errors.push("unclosed <!-- comment");
  const body = stripComments(parsed.body);
  if (body.trim() === "") errors.push("empty body");
  if (Buffer.byteLength(body, "utf8") > MAX_BODY_BYTES) errors.push(`body over ${MAX_BODY_BYTES / 1024}KB`);

  const spec = PROMPT_MANIFEST[id];
  const used = new Set<string>();
  for (const match of body.matchAll(PLACEHOLDER)) used.add(match[1]!);
  if (/\{\{|\}\}/.test(body.replace(PLACEHOLDER, ""))) errors.push("unmatched {{ or }}");
  for (const name of used) {
    if (!spec.required.includes(name) && !spec.optional.includes(name)) errors.push(`unknown placeholder {{${name}}}`);
  }
  for (const name of spec.required) if (!used.has(name)) errors.push(`missing required placeholder {{${name}}}`);

  for (const line of body.split("\n")) {
    if (isReservedHeading(line)) errors.push(`reserved section heading "${line.trim()}"`);
  }
  for (const name of forbiddenPatterns(body)) errors.push(`forbidden wording (${name})`);
  errors.push(...checkFlagLines(id, body));
  if (id.startsWith("opening-") && !hasAiDisclosure(body)) errors.push('opening line must disclose the AI ("AI" or "인공지능")');
  return { errors, body };
}

export interface LoadOptions {
  bundledDir?: string;
  /** PROMPTS_DIR or eval --prompts: files here replace the bundled file of the same name (OD-2 (A)). */
  overrideDir?: string;
  /** Tests only: a different fixed text, to show the set hash follows the fixed blocks (AC-005a). */
  fixedText?: string;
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
  if (options.overrideDir !== undefined) {
    try {
      if (!statSync(options.overrideDir).isDirectory()) errors.push(`${options.overrideDir}: override folder is not a directory`);
    } catch {
      errors.push(`${options.overrideDir}: override folder not found or unreadable`);
    }
    if (errors.length > 0) throw new PromptLoadError(errors);
  }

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
    const { errors: problems, body } = checkFile(id, parsed);
    if (problems.length > 0) {
      const where = source === "override" ? `${name} (override)` : name;
      for (const problem of problems) errors.push(`${where}: ${problem}`);
      continue;
    }
    const version = Number(parsed.header.version);
    files.set(id, Object.freeze({ id, version, body, tag: `${id}@${version}#${hash8(body)}`, source }));
    if (source === "override") overrides.push(id);
  }
  if (errors.length > 0) throw new PromptLoadError(errors);

  const tags = Object.fromEntries(PROMPT_IDS.map((id) => [id, files.get(id)!.tag])) as Record<PromptId, string>;
  const fixed8 = hash8(options.fixedText ?? fixedText());
  const setHash8 = hash8([...PROMPT_IDS.map((id) => tags[id]), fixed8].join("\n"));
  const systems = new Map<string, string>();
  const set: PromptSet = {
    get: (id) => files.get(id)!,
    tags: () => ({ ...tags }),
    system: (id, flags = {}) => {
      const known = PROMPT_FLAGS[id] ?? [];
      const on = (flag: PromptFlag) => flags[flag] === true && known.includes(flag);
      const agentRuns = on("agentRuns");
      const mail = on("mail");
      const context = on("context");
      const memory = on("memory");
      // SPEC-INTG-002 design.md §4.1: one cache entry per flag combination (intake, +agentRuns, +mail, +agentRuns+mail).
      // SPEC-MEM-001: +context / +memory join the key only when set, so the older keys (and texts) are unchanged.
      const key = [id, ...(agentRuns ? ["agentRuns"] : []), ...(mail ? ["mail"] : []), ...(context ? ["context"] : []), ...(memory ? ["memory"] : [])].join("+");
      let text = systems.get(key);
      if (text === undefined) {
        const body = renderBody(files.get(id)!.body, { agentRuns, mail, context, memory });
        const contract = id === "intake" ? intakeContract({ agentRuns, mail, context, memory }) : (agentRuns && CONTRACTS_WITH_AGENT_RUNS[id]) || CONTRACTS[id];
        const safety =
          id === "intake"
            ? intakeSafety({ mail, context, memory })
            : context && (id === "agent-plan" || id === "agent-result")
              ? AGENT_CONTEXT_SAFETY[id]
              : SAFETY[id];
        text = [fill({ body }, {}), contract, safety].join("\n\n");
        systems.set(key, text);
      }
      return text;
    },
    fixed8,
    setHash8,
    overrides: Object.freeze([...overrides]),
  };
  return Object.freeze(set);
}

export interface StartLogger {
  info(obj: object, msg: string): void;
  error(obj: object, msg: string): void;
}

/**
 * index.ts start step (REQ-002/003): loads the set, logs the tags and override ids (never text), or logs the
 * `<file>: <reason>` lines and exits non-zero so the server never starts on a bad prompt file.
 */
export function startPromptSet(options: LoadOptions & { log: StartLogger; exit: (code: number) => void }): PromptSet | undefined {
  try {
    const set = loadPromptSet(options);
    options.log.info(
      { prompts: set.tags(), override: [...set.overrides], fixed8: set.fixed8, set8: set.setHash8 },
      "Prompts loaded",
    );
    return set;
  } catch (error) {
    const errors = error instanceof PromptLoadError ? [...error.lines] : [(error as Error).message];
    options.log.error({ errors }, "Prompt files are invalid; the server did not start");
    options.exit(1);
    return undefined;
  }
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
