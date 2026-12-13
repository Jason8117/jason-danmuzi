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
  /** SPEC-WEB-001 REQ-025: the cell was checked against a search result's text only ("검색 결과 기준"). */
  basis?: "search_result";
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
  /** Where the step's facts came from (REQ-025); a search step's cells carry the "search result" basis. */
  kind?: "direct_read" | "search_result";
  /** The site the step looked at (a read's host, a search's site), named in the cheapest line (screen check 1). */
  where?: string;
}

const isRecord = (value: unknown): value is Record<string, unknown> => typeof value === "object" && value !== null && !Array.isArray(value);
const shortText = (value: unknown, max: number): string | undefined =>
  typeof value === "string" && value.trim() !== "" ? Array.from(value.trim()).slice(0, max).join("") : undefined;

/**
 * The model's comparison as the server reads it (design.md §2.3): a title, 1-4 columns and 1-10 rows with a source step
 * number each; anything else is no comparison. Cells are kept as written (cut to 60 characters) for checkCell.
 */
export function parseComparisonInput(value: unknown): ComparisonInput | undefined {
  if (!isRecord(value)) return undefined;
  const title = shortText(value.title, 80);
  const columns = Array.isArray(value.columns) ? value.columns.map((c) => shortText(c, 30)).filter((c): c is string => c !== undefined).slice(0, MAX_COLUMNS) : [];
  if (title === undefined || columns.length === 0 || !Array.isArray(value.rows)) return undefined;
  const rows: ComparisonInput["rows"] = [];
  for (const raw of value.rows) {
    if (!isRecord(raw)) continue;
    const label = shortText(raw.label, 60);
    const sourceStep = raw.sourceStep;
    if (label === undefined || typeof sourceStep !== "number" || !Number.isInteger(sourceStep) || sourceStep < 0) continue;
    const cells = Array.isArray(raw.cells) ? raw.cells.slice(0, columns.length).map((cell) => (typeof cell === "string" ? Array.from(cell).slice(0, 60).join("") : "")) : [];
    const url = shortText(raw.url, 2048);
    rows.push({ label, cells, sourceStep, ...(url !== undefined && { url }) });
    if (rows.length === MAX_ROWS) break;
  }
  // Screen check 1 (finding 6): a table whose cells are all empty shows nothing worth a table.
  const hasValue = rows.some((row) => row.cells.some((cell) => cell.trim() !== ""));
  return rows.length > 0 && hasValue ? { title, columns, rows } : undefined;
}

const THOUSANDS = /(?<=\d),(?=\d{3}(?!\d))/g;
const INNER_SPACE = /(?<=\d)[ \t ]+(?=\d)/g;
const NUMBER = /\d+(?:\.\d+)?/g;
// Screen check 1 (finding 6): placeholders, URLs and host names hold digits that are not values ("[주소1]", "shop1.com").
// A host's first label must hold a letter or hyphen, so "15000.won" and "18000.kr" stay numbers (audit F8).
const ADDRESS = /\[(?:주소|링크)\d+\]|https?:\/\/\S+|[a-z0-9-]*[a-z-][a-z0-9-]*\.(?:[a-z0-9-]+\.)*[a-z]{2,}(?:\/\S*)?/gi;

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
  const chunks = numberChunks(cell.replace(ADDRESS, " "));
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

/**
 * Grounds a model comparison against the run's step texts and adds the server's cheapest line. `shown` reads a label as
 * the user will see it (placeholders back to their sources, screen check 2 finding B); by default labels are shown as is.
 */
export function groundComparison(
  input: ComparisonInput,
  steps: readonly StepText[],
  language: "ko" | "en",
  shown: (text: string) => string = (text) => text,
): RunComparison {
  const columns = input.columns.slice(0, MAX_COLUMNS);
  const rows = input.rows.slice(0, MAX_ROWS).map((row) => {
    const step = steps.find((s) => s.index === row.sourceStep);
    const source = step?.ok ? step.text : undefined;
    // REQ-025: a row grounded on a search step is checked against that search text only and says so.
    const searched = step?.ok === true && step.kind === "search_result";
    const cells = columns.map((_column, i): GroundedCell => {
      const text = row.cells[i] ?? "";
      const check = checkCell(text, source);
      const won = check === "verified" ? parseWon(text) : undefined;
      return { text, check, ...(won !== undefined && { won }), ...(searched && check !== "none" && { basis: "search_result" as const }) };
    });
    // The store of the row: its URL's host when it has one, else the site its source step looked at.
    const where = row.url?.split("/")[0] || step?.where;
    return { label: row.label, cells, sourceStep: row.sourceStep, ...(row.url !== undefined && { url: row.url }), where };
  });
  let bestLine: RunComparison["bestLine"];
  for (let column = 0; column < columns.length && bestLine === undefined; column++) {
    const priced = rows.map((row, index) => ({ index, cell: row.cells[column] })).filter((entry) => entry.cell?.won !== undefined);
    if (priced.length < 2) continue;
    const best = priced.reduce((low, entry) => ((entry.cell?.won ?? 0) < (low.cell?.won ?? 0) ? entry : low));
    const written = rows[best.index]?.label ?? "";
    const text = best.cell?.text ?? "";
    // Screen check 1 (finding 5): a label naming only the product ("무선 이어폰 A" on both rows) does not say where.
    // Screen check 2 (finding B): the check reads the label as shown, so "[주소2]" shown as "mall.example.test/" names
    // the store already; a label that is only the store's front page is written as the host.
    const where = rows[best.index]?.where;
    const seen = shown(written).trim();
    const frontPage = where !== undefined && seen.replace(/\/+$/, "").toLowerCase() === where.toLowerCase();
    const label = frontPage ? where : written;
    // "www.mall.example.test" is named by a label saying "mall.example.test" too.
    const named = where?.toLowerCase().replace(/^www\./, "");
    const store = where !== undefined && named !== undefined && !seen.toLowerCase().includes(named) ? where : undefined;
    const ko = `${store !== undefined ? `${store}의 ` : ""}${label}(${text})${hasFinalConsonant(frontPage ? label : seen) ? "이에요" : "예요"}`;
    bestLine = {
      column,
      row: best.index,
      text: language === "ko" ? `가장 싼 곳은 ${ko}` : `The cheapest is ${label}${store !== undefined ? ` at ${store}` : ""} (${text}).`,
    };
  }
  return { title: input.title, columns, rows: rows.map(({ where: _where, ...row }) => row), ...(bestLine !== undefined && { bestLine }) };
}
