// SPEC-WEB-001 REQ-013, design.md §2.3: the comparison table is the model's; the server marks each number cell as
// found (or not) in the text the model was given from that row's source step, and writes the cheapest line itself
// from verified whole-won cells. The summary text is never checked. Pure functions.

/** Source text compared per step: the model-input part (AGENT-001 TOOL_OUTPUT_CHARS). */
export const SOURCE_CHARS = 4000;
export const MAX_COLUMNS = 4;
export const MAX_ROWS = 10;

export type CellCheck = "verified" | "unverified" | "none";

export interface ComparisonInput {
  title: string;
  columns: string[];
  rows: { label: string; cells: string[]; sourceStep: number; url?: string }[];
}

export interface GroundedCell {
  text: string;
  check: CellCheck;
  won?: number;
}

export interface RunComparison {
  title: string;
  columns: string[];
  rows: { label: string; cells: GroundedCell[]; sourceStep: number; url?: string }[];
  bestLine?: { column: number; row: number; text: string };
}

export interface StepText {
  index: number;
  ok: boolean;
  /** The masked, placeholder-substituted text the model was given for that step. */
  text: string;
}

const THOUSANDS = /(?<=\d),(?=\d{3}(?!\d))/g;
const INNER_SPACE = /(?<=\d)[ \t ]+(?=\d)/g;
const NUMBER = /\d+(?:\.\d+)?/g;

/** Number chunks of a text: thousand commas and spaces between digits removed, decimals kept ("1.5" ≠ "15"). */
export function numberChunks(text: string): string[] {
  return [...text.replace(THOUSANDS, "").replace(INNER_SPACE, "").matchAll(NUMBER)].map((match) => match[0]);
}

function sourceChunks(text: string): Set<string> {
  const cut = Array.from(text).slice(0, SOURCE_CHARS).join("");
  // Both readings count: digits split by spaces ("1 8 0 0 0") and separate numbers ("18000 3").
  const plain = [...cut.replace(THOUSANDS, "").matchAll(NUMBER)].map((match) => match[0]);
  return new Set([...numberChunks(cut), ...plain]);
}

// @MX:ANCHOR: [AUTO] The number check behind "확인됨": every number of the cell must appear in the source step text.
// @MX:REASON: A model-made price shown as checked would turn a hallucination into a trusted value (REQ-013, W-8).
// @MX:SPEC: SPEC-WEB-001 REQ-013
/** verified when every number of the cell is in the source text; none when the cell has no number. */
export function checkCell(cell: string, source: string | undefined): CellCheck {
  const chunks = numberChunks(cell);
  if (chunks.length === 0) return "none";
  if (source === undefined) return "unverified";
  const found = sourceChunks(source);
  return chunks.every((chunk) => found.has(chunk)) ? "verified" : "unverified";
}

/** Whole won of a cell like "18,000원" or "22000 원"; anything else (만 원, ranges, 무료) is undefined. */
export function parseWon(text: string): number | undefined {
  const match = /^\s*([\d,]+)\s*원\s*$/.exec(text);
  if (!match) return undefined;
  const value = Number((match[1] ?? "").replace(/,/g, ""));
  return Number.isSafeInteger(value) ? value : undefined;
}

function hasFinalConsonant(word: string): boolean {
  const code = word.charCodeAt(word.length - 1);
  return code >= 0xac00 && code <= 0xd7a3 && (code - 0xac00) % 28 !== 0;
}

/** Grounds a model comparison against the run's step texts and adds the server's cheapest line. */
export function groundComparison(input: ComparisonInput, steps: readonly StepText[], language: "ko" | "en"): RunComparison {
  const columns = input.columns.slice(0, MAX_COLUMNS);
  const rows = input.rows.slice(0, MAX_ROWS).map((row) => {
    const step = steps.find((s) => s.index === row.sourceStep);
    const source = step?.ok ? step.text : undefined;
    const cells = columns.map((_column, i): GroundedCell => {
      const text = row.cells[i] ?? "";
      const check = checkCell(text, source);
      const won = check === "verified" ? parseWon(text) : undefined;
      return { text, check, ...(won !== undefined && { won }) };
    });
    return { label: row.label, cells, sourceStep: row.sourceStep, ...(row.url !== undefined && { url: row.url }) };
  });
  let bestLine: RunComparison["bestLine"];
  for (let column = 0; column < columns.length && bestLine === undefined; column++) {
    const priced = rows.map((row, index) => ({ index, cell: row.cells[column] })).filter((entry) => entry.cell?.won !== undefined);
    if (priced.length < 2) continue;
    const best = priced.reduce((low, entry) => ((entry.cell?.won ?? 0) < (low.cell?.won ?? 0) ? entry : low));
    const label = rows[best.index]?.label ?? "";
    const text = best.cell?.text ?? "";
    bestLine = {
      column,
      row: best.index,
      text: language === "ko" ? `가장 싼 곳은 ${label}(${text})${hasFinalConsonant(label) ? "이에요" : "예요"}` : `The cheapest is ${label} (${text}).`,
    };
  }
  return { title: input.title, columns, rows, ...(bestLine !== undefined && { bestLine }) };
}
