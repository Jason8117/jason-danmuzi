import type { RiskLevel, RunStep, ToolActionId } from "./types.js";

// SPEC-AGENT-001 REQ-003, REQ-007, REQ-016: the port the runner asks for plans and the result summary. M3 implements
// it with the agent-plan / agent-result prompts on the model router; M2 tests use a fake. Answers are raw JSON that the
// deterministic gates check (planGate); the runner never trusts their shape.

export interface PlanRequest {
  kind: "plan" | "replan";
  /** The masked request: phone numbers are [전화번호n] placeholders; the originals stay on the server. */
  request: string;
  language: "ko" | "en";
  /** Built by code from the registry (REQ-003). */
  tools: ToolActionId[];
  sites: { domain: string; actions: ToolActionId[] }[];
  /** Replan only: the plan the user (or the R0 auto start) confirmed, fixed by the server. */
  approvedPlan?: { index: number; action: ToolActionId; purpose: string; risk: RiskLevel; status: RunStep["status"]; replanAfter: boolean }[];
  /** Replan only: outputs of finished steps, untrusted data (masked, at most 4000 characters each). */
  toolOutputs?: { stepIndex: number; tool: ToolActionId; text: string }[];
}

export type PlanAnswer = { ok: true; value: unknown; promptTag?: string } | { ok: false };

export interface ResultRequest {
  request: string;
  language: "ko" | "en";
  steps: { index: number; action: ToolActionId; purpose: string; status: RunStep["status"]; output?: string }[];
}

export type ResultAnswer = { ok: true; value: unknown; promptTag?: string } | { ok: false };

export interface RunPlanner {
  plan(request: PlanRequest): Promise<PlanAnswer>;
  summarize(request: ResultRequest): Promise<ResultAnswer>;
}
