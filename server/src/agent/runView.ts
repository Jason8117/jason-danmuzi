import type { AgentRun } from "./types.js";

// SPEC-AGENT-001 REQ-020 (used by the HTTP layer in M4): every run that leaves the server goes through publicRun.

// @MX:ANCHOR: [AUTO] The public shape of a run for HTTP responses, run.updated events and the stream snapshot.
// @MX:REASON: Internal fingerprints, request numbers and prompt tags must never leave; candidates only while pending.
// @MX:SPEC: SPEC-AGENT-001 REQ-020
export function publicRun(run: AgentRun): AgentRun {
  const { approvedFingerprints: _fp, startApproved: _start, requestNumbers: _numbers, promptTags: _tags, ...rest } = run;
  return {
    ...rest,
    steps: run.steps.map((step) => {
      const call = step.confirm?.call;
      if (!call?.candidates || step.confirm!.status === "pending") return step;
      const { candidates: _closed, ...open } = call;
      return { ...step, confirm: { ...step.confirm!, call: open } };
    }),
  };
}
