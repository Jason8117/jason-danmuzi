import type { EvidenceRef, RunFailureCode, RunStep, ToolActionId } from "../types.js";
import type { RunProvenance } from "../web/provenance.js";

// SPEC-AGENT-001 design.md §2.8: one interface for fake and real tools, so later SPECs swap adapters, not the runner.

export interface EvidenceWriter {
  /** Leaves the fixed placeholder screenshot in the run folder (REQ-013). */
  placeholder(): Promise<EvidenceRef>;
  /** Saves a masked text copy of what a web step read (SPEC-WEB-001 REQ-014). */
  text(content: string, meta: TextEvidenceMeta): Promise<EvidenceRef>;
}

/** Header of a text evidence file: host and path only (no query), time and response status. */
export interface TextEvidenceMeta {
  where: string;
  fetchedAt: string;
  status?: number;
}

/** The number the server settled for a phone.call step (request, contact or place; never the model, never tool output). */
export interface ResolvedNumber {
  number: string;
  source: "request" | "contact" | "place";
}

export interface ToolContext {
  /** SPEC-AUTH-001 REQ-011: the run's user; call tasks are made and looked up as theirs. */
  userId: string;
  runId: string;
  language: "ko" | "en";
  /** Aborted when the run is canceled, deleted or the step times out. */
  signal: AbortSignal;
  evidence: EvidenceWriter;
  requesterName: string;
  phone?: ResolvedNumber;
  /** phone.call: told the call task id as soon as it exists, so a cancel can reach it. */
  onCallTask?: (callTaskId: string) => void;
  /** web.search / web.read: the run's source set (SPEC-WEB-001 REQ-008). Without it a step reads the URL as written. */
  provenance?: RunProvenance;
}

/** `text` is untrusted tool output: the runner masks it before storing and passes it to models only as data. */
export interface ToolOutput {
  ok: boolean;
  text: string;
  evidence: EvidenceRef[];
  failure?: RunFailureCode;
  callTaskId?: string;
  /** Text for step summaries and records when it must differ from the model text (URLs as host and path, REQ-015). */
  recordText?: string;
  /**
   * SPEC-WEB-001 design.md §2.3: pages this step used, host and path only (no query), with their titles. `key` is the
   * page's source key (query included) for telling pages apart in server memory; it is never shown or stored.
   */
  sources?: { where: string; title?: string; key?: string }[];
}

export interface ToolAdapter {
  readonly action: ToolActionId;
  readonly kind: "real" | "fake";
  run(step: RunStep, ctx: ToolContext): Promise<ToolOutput>;
}
