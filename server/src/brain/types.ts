import type {
  CallOutcome,
  CallPlan,
  CallTask,
  CallTaskInput,
  EntitySpan,
  IntakeContent,
  Language,
  PlaceJudgeInput,
  PlaceRelevance,
} from "../domain/types.js";
import type { IntakeContext } from "../domain/intent.js";

/** Pre-call planning and post-call summarization. The live conversation itself is the provider's job. */
export interface CallBrain {
  /** "ai": the model layer (any provider); "openai": the OpenAI-only facade; "heuristic": the rules. */
  readonly name: "ai" | "openai" | "heuristic";
  createPlan(input: CallTaskInput): Promise<CallPlan>;
  summarize(task: CallTask): Promise<CallOutcome>;
  /**
   * Interprets a one-line request whose number-shaped text is already masked (SPEC-INTAKE-001 REQ-008). `context`
   * (SPEC-INTENT-001 REQ-001) is already masked too and goes only to this call.
   * Optional so brains that predate intake keep compiling; the service then uses the deterministic rules.
   */
  draftIntake?(maskedText: string, language: Language, context?: IntakeContext): Promise<IntakeContent>;
  /**
   * SPEC-SRV-001 REQ-019: spans for every non-system transcript line of a finished call, by entry id.
   * Absent (or answering undefined) when no entities route is configured.
   */
  extractEntities?(task: CallTask): Promise<Map<string, EntitySpan[]> | undefined>;
  /** SPEC-SRV-001 REQ-013: never throws; "unknown" on any failure. */
  judgePlace?(input: PlaceJudgeInput): Promise<PlaceRelevance>;
  /** SPEC-PROMPT-001 REQ-005: the tag of the prompt file this brain sends for a plan or a summary; absent for rules. */
  promptTag?(prompt: "plan" | "summary"): string | undefined;
}
