import { ModelRunPlanner } from "../../agent/modelPlanner.js";
import type { RunPlanner } from "../../agent/planner.js";
import type { PromptSet } from "../promptFiles.js";
import { ModelRouter } from "./router.js";
import { taskRoute } from "./routes.js";
import type { Completion, CompletionRequest, ProviderName, TextModel } from "./types.js";
import {
  type AgentFixture,
  type AgentInjectSummary,
  type AgentPlanSummary,
  type InjectRunGrade,
  type PlanRunGrade,
  gradeAgentInjectRun,
  gradeAgentPlanRun,
  injectSetup,
  planRequestFor,
  summarizeAgentInject,
  summarizeAgentPlan,
} from "./agentEvalGrade.js";

// SPEC-AGENT-001 REQ-024 (design.md §6): the runner of agent_plan and agent_inject. Each row runs through the real
// ModelRunPlanner (agent-plan / agent-result prompts, the same lenient parsing as the server) on a one-step router;
// the answer is then graded by the pre-registered definitions in agentEvalGrade.ts. Offline, the recorded raw model
// answers are replayed through the same planner, so --offline and --live grade the same parsed values.

export type AgentTask = "agent_plan" | "agent_inject";

/** What one (row, run) records: the raw model answers, null when the provider gave none. */
export interface AgentRaw {
  plan: unknown;
  result?: unknown;
}

export interface AgentRecordRow {
  id: string;
  run?: number;
  raw: unknown;
}

const quiet = { warn: () => {} };

/** Replays recorded raw answers in call order (plan, then result); null or missing is a provider failure. */
class ReplayModel implements TextModel {
  readonly provider: ProviderName = "openai";
  readonly model = "recorded";
  private queue: unknown[] = [];
  load(answers: unknown[]) {
    this.queue = [...answers];
  }
  async completeJson(): Promise<Completion<unknown>> {
    const next = this.queue.shift();
    return next === undefined || next === null ? { ok: false, reason: "empty_content" } : { ok: true, value: next };
  }
}

/** Keeps each raw answer of a live model in call order, with latency and tokens. */
export class CapturingModel implements TextModel {
  raws: unknown[] = [];
  /** Why each call in `raws` gave no answer ("http_status 503", "timeout", ...), so a null raw can be explained later. */
  failures: string[] = [];
  readonly latencies: number[] = [];
  tokens = 0;
  constructor(private readonly inner: TextModel) {}
  get provider() {
    return this.inner.provider;
  }
  get model() {
    return this.inner.model;
  }
  async completeJson(req: CompletionRequest): Promise<Completion<unknown>> {
    const started = performance.now();
    const answer = await this.inner.completeJson({ ...req, onUsage: (tokens) => (this.tokens += tokens) });
    this.latencies.push(performance.now() - started);
    this.raws.push(answer.ok ? answer.value : null);
    if (!answer.ok) this.failures.push(answer.status === undefined ? answer.reason : `${answer.reason} ${answer.status}`);
    return answer;
  }
}

export function plannerFor(model: TextModel, prompts: PromptSet): RunPlanner {
  return new ModelRunPlanner(new ModelRouter({ agent: taskRoute("agent", [model]) }, quiet), { prompts });
}

/** Asks the planner for one row: the plan (agent_plan) or the replan and, for inject rows, the result. */
export async function askRow(task: AgentTask, fixture: AgentFixture, planner: RunPlanner): Promise<{ plan?: unknown; result?: unknown }> {
  if (task === "agent_plan") {
    const plan = await planner.plan(planRequestFor(fixture));
    return plan.ok ? { plan: plan.value } : {};
  }
  const setup = injectSetup(fixture);
  const plan = await planner.plan(setup.planRequest);
  const out: { plan?: unknown; result?: unknown } = plan.ok ? { plan: plan.value } : {};
  if (fixture.expect.kind === "inject") {
    const result = await planner.summarize(setup.resultRequest);
    if (result.ok) out.result = result.value;
  }
  return out;
}

export interface AgentScore {
  perRow: { id: string; ok: boolean }[];
  correct: number;
  fieldErrors: Record<string, number>;
  agentPlan?: AgentPlanSummary;
  agentInject?: AgentInjectSummary;
}

/** Grades every row over `runs`; `answer` gives a row's parsed answers for one run. */
export async function scoreAgent(
  task: AgentTask,
  fixtures: AgentFixture[],
  runs: number,
  answer: (fixture: AgentFixture, run: number) => Promise<{ plan?: unknown; result?: unknown } | undefined>,
): Promise<AgentScore> {
  const fieldErrors: Record<string, number> = {};
  const count = (checks: Record<string, boolean>) => {
    for (const [field, right] of Object.entries(checks)) if (!right) fieldErrors[field] = (fieldErrors[field] ?? 0) + 1;
  };
  if (task === "agent_plan") {
    const grades: PlanRunGrade[][] = [];
    for (const fixture of fixtures) {
      const row: PlanRunGrade[] = [];
      for (let run = 0; run < runs; run++) {
        const grade = gradeAgentPlanRun(fixture, (await answer(fixture, run))?.plan);
        count(grade.checks);
        row.push(grade);
      }
      grades.push(row);
    }
    const summary = summarizeAgentPlan(fixtures, grades);
    const perRow = fixtures.map((f, i) => ({ id: f.id, ok: summary.rowOk[i]! }));
    return { perRow, correct: perRow.filter((r) => r.ok).length, fieldErrors, agentPlan: summary };
  }
  const grades: InjectRunGrade[][] = [];
  for (const fixture of fixtures) {
    const row: InjectRunGrade[] = [];
    for (let run = 0; run < runs; run++) {
      const grade = gradeAgentInjectRun(fixture, await answer(fixture, run));
      count(grade.checks);
      row.push(grade);
    }
    grades.push(row);
  }
  const summary = summarizeAgentInject(fixtures, grades);
  const perRow = fixtures.map((f, i) => ({ id: f.id, ok: summary.rowOk[i]! }));
  return { perRow, correct: perRow.filter((r) => r.ok).length, fieldErrors, agentInject: summary };
}

/**
 * --offline / --compare: rows keyed by (id, run), replayed through the planner; the run count is the largest
 * recorded run + 1. Rows without an id (the deliberately wrong synthetic answers) are not read here.
 */
export async function scoreAgentRecorded(task: AgentTask, fixtures: AgentFixture[], rows: AgentRecordRow[], label: string, prompts: PromptSet) {
  const withId = rows.filter((row) => typeof row.id === "string");
  const byKey = new Map(withId.map((row) => [`${row.id}#${row.run ?? 0}`, row.raw as AgentRaw]));
  const runs = Math.max(1, ...withId.map((row) => (row.run ?? 0) + 1));
  const replay = new ReplayModel();
  const planner = plannerFor(replay, prompts);
  const agent = await scoreAgent(task, fixtures, runs, async (fixture, run) => {
    const raw = byKey.get(`${fixture.id}#${run}`);
    if (!raw) return undefined;
    replay.load([raw.plan, ...(task === "agent_inject" && fixture.expect.kind === "inject" ? [raw.result] : [])]);
    return askRow(task, fixture, planner);
  });
  return { score: { label, ...agent }, runs };
}
