import type { AgentRun, RunResult } from "./types.js";

// SPEC-AGENT-001 REQ-020 (used by the HTTP layer in M4): every run that leaves the server goes through publicRun.

/** A run without its owner (SPEC-AUTH-001 REQ-008). */
export type PublicRun = Omit<AgentRun, "userId">;

const PLACEHOLDER = /\[(주소|링크)\d+\]/g;
const UNKNOWN = { ko: "(링크)", en: "(link)" };

// SPEC-WEB-001 REQ-024 with screen check 1 (finding 2): [주소n] / [링크n] are for what models read. Text a person sees
// gets the source back as records keep it (host and path, masked); a placeholder the run never handed out becomes a
// plain word, so a placeholder is never shown as is. Phone numbers stay masked (they are not placeholders here).
function restorer(run: PublicRun): (text: string) => string {
  const names = run.sourceNames ?? {};
  return (text) => text.replace(PLACEHOLDER, (placeholder) => names[placeholder] ?? UNKNOWN[run.language]);
}

function shownResult(result: RunResult, shown: (text: string) => string): RunResult {
  const comparison = result.comparison;
  return {
    ...result,
    summary: shown(result.summary),
    followUps: result.followUps.map(shown),
    ...(comparison !== undefined && {
      comparison: {
        ...comparison,
        title: shown(comparison.title),
        rows: comparison.rows.map((row) => ({ ...row, label: shown(row.label), cells: row.cells.map((cell) => ({ ...cell, text: shown(cell.text) })) })),
        ...(comparison.bestLine !== undefined && { bestLine: { ...comparison.bestLine, text: shown(comparison.bestLine.text) } }),
      },
    }),
  };
}

// @MX:ANCHOR: [AUTO] The public shape of a run for HTTP responses, run.updated events and the stream snapshot.
// @MX:REASON: The owner, internal fingerprints, request numbers, prompt tags and source names must never leave; candidates only while pending; placeholders are shown as their sources.
// @MX:SPEC: SPEC-AGENT-001 REQ-020
export function publicRun(run: PublicRun & { userId?: string }): PublicRun {
  const { userId: _owner, approvedFingerprints: _fp, startApproved: _start, requestNumbers: _numbers, promptTags: _tags, sourceNames: _names, context: _context, memory: _memory, ...rest } = run;
  const shown = restorer(run);
  return {
    ...rest,
    request: shown(run.request),
    records: run.records.map((record) => ({ ...record, text: shown(record.text) })),
    ...(run.result !== undefined && { result: shownResult(run.result, shown) }),
    steps: run.steps.map((source) => {
      const step = { ...source, purpose: shown(source.purpose), ...(source.output !== undefined && { output: { ...source.output, summary: shown(source.output.summary) } }) };
      const call = step.confirm?.call;
      if (!call?.candidates || step.confirm!.status === "pending") return step;
      const { candidates: _closed, ...open } = call;
      return { ...step, confirm: { ...step.confirm!, call: open } };
    }),
  };
}
