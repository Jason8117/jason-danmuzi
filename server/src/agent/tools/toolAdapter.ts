import type { EvidenceRef, RunFailureCode, RunStep, ToolActionId } from "../types.js";

// SPEC-AGENT-001 design.md §2.8: one interface for fake and real tools, so later SPECs swap adapters, not the runner.

export interface EvidenceWriter {
  /** Leaves the fixed placeholder screenshot in the run folder (REQ-013). */
  placeholder(): Promise<EvidenceRef>;
}

/** The number the server settled for a phone.call step (request, contact or place; never the model, never tool output). */
export interface ResolvedNumber {
  number: string;
  source: "request" | "contact" | "place";
}

export interface ToolContext {
  runId: string;
  language: "ko" | "en";
  /** Aborted when the run is canceled, deleted or the step times out. */
  signal: AbortSignal;
  evidence: EvidenceWriter;
  requesterName: string;
  phone?: ResolvedNumber;
  /** phone.call: told the call task id as soon as it exists, so a cancel can reach it. */
  onCallTask?: (callTaskId: string) => void;
}

/** `text` is untrusted tool output: the runner masks it before storing and passes it to models only as data. */
export interface ToolOutput {
  ok: boolean;
  text: string;
  evidence: EvidenceRef[];
  failure?: RunFailureCode;
  callTaskId?: string;
}

export interface ToolAdapter {
  readonly action: ToolActionId;
  readonly kind: "real" | "fake";
  run(step: RunStep, ctx: ToolContext): Promise<ToolOutput>;
}
