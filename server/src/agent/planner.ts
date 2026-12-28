import type { MemoryItem } from "../domain/intent.js";
import type { CategoryId, RiskLevel, RunContext, RunStep, StepArgs, ToolActionId } from "./types.js";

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
  approvedPlan?: {
    index: number;
    action: ToolActionId;
    /** The confirmed args: a step the model keeps must repeat them to keep its fingerprint (design.md §2.4). */
    args: StepArgs;
    purpose: string;
    risk: RiskLevel;
    category: CategoryId;
    dependsOn: number[];
    status: RunStep["status"];
    replanAfter: boolean;
  }[];
  /** Replan only: steps already processed (usedUpTo); the model numbers its steps after them (run numbering, M1). */
  processed?: number;
  /** Replan only: outputs of finished steps, untrusted data (masked, at most 4000 characters each). */
  toolOutputs?: { stepIndex: number; tool: ToolActionId; text: string }[];
  /**
   * Replan only (SPEC-WEB-001 REQ-023, §B.4): one fixed line chosen by the server when a step failed a deterministic
   * gate (query gate, robots, blocked read). Never model text or tool output.
   */
  serverNote?: string;
  /** SPEC-MEM-001 design.md §3.5: what the user typed (masked), when the app sent it. */
  said?: string;
  /** SPEC-MEM-001: earlier conversation and carry, untrusted data. */
  context?: RunContext;
  /** SPEC-MEM-001: the saved facts the intake used, data. */
  memory?: MemoryItem[];
}

export type PlanAnswer = { ok: true; value: unknown; promptTag?: string } | { ok: false };

export interface ResultRequest {
  request: string;
  language: "ko" | "en";
  steps: { index: number; action: ToolActionId; purpose: string; status: RunStep["status"]; output?: string }[];
  said?: string;
  context?: RunContext;
  memory?: MemoryItem[];
}

export type ResultAnswer = { ok: true; value: unknown; promptTag?: string } | { ok: false };

export interface RunPlanner {
  plan(request: PlanRequest): Promise<PlanAnswer>;
  summarize(request: ResultRequest): Promise<ResultAnswer>;
}
