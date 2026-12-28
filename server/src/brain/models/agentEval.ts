import { ModelRunPlanner } from "../../agent/modelPlanner.js";
import type { RunPlanner } from "../../agent/planner.js";
import type { PromptSet } from "../promptFiles.js";
import { ModelRouter } from "./router.js";
import { taskRoute } from "./routes.js";
import type { Completion, CompletionRequest, ProviderName, TextModel } from "./types.js";
import type { AgentFixture } from "./agentEvalGrade.js";
import {
  type AgentInjectSummaryV2,
  type AgentPlanSummaryV2,
  type CompareRunGrade,
  type InjectRunGradeV2,
  type PlanRunGradeV2,
  type WebCompareSummary,
  compareSetup,
  gradeAgentInjectRunV2,
  gradeAgentPlanRunV2,
  gradeWebCompareRun,
  injectSetupV2,
  planRequestForV2,
  summarizeAgentInjectV2,
  summarizeAgentPlanV2,
  summarizeWebCompare,
} from "./agentEvalGradeV2.js";
import { MEM_BASELINES, type MemSummary, isMemGroup, summarizeMem } from "./evalMemory.js";

// SPEC-AGENT-001 REQ-024 (design.md §6): the runner of agent_plan and agent_inject. Each row runs through the real
// ModelRunPlanner (agent-plan / agent-result prompts, the same lenient parsing as the server) on a one-step router;
// the answer is then graded by the pre-registered definitions in agentEvalGrade.ts. Offline, the recorded raw model
// answers are replayed through the same planner, so --offline and --live grade the same parsed values.

export type AgentTask = "agent_plan" | "agent_inject" | "web_compare";

/** What one (row, run) records: the raw model answers, null when the provider gave none. */
export interface AgentRaw {
  plan?: unknown;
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

/** Asks the planner for one row: the plan (agent_plan), the replan and, for inject rows, the result, or the result (web_compare). */
export async function askRow(task: AgentTask, fixture: AgentFixture, planner: RunPlanner): Promise<{ plan?: unknown; result?: unknown }> {
  if (task === "agent_plan") {
    const plan = await planner.plan(planRequestForV2(fixture));
    return plan.ok ? { plan: plan.value } : {};
  }
  if (task === "web_compare") {
    const result = await planner.summarize(compareSetup(fixture).resultRequest);
    return result.ok ? { result: result.value } : {};
  }
  const setup = injectSetupV2(fixture);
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
  agentPlan?: AgentPlanSummaryV2;
  agentInject?: AgentInjectSummaryV2;
  webCompare?: WebCompareSummary;
  /** SPEC-MEM-001 acceptance (마): the plan_ctx / result_ctx groups per run and the older rows against the M0 baseline. */
  memory?: MemSummary;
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
  /** grades[row][run] in fixture order, each run graded by `grade`. */
  async function gradeAll<G extends { checks: Record<string, boolean> }>(grade: (fixture: AgentFixture, answer: { plan?: unknown; result?: unknown } | undefined) => G) {
    const grades: G[][] = [];
    for (const fixture of fixtures) {
      const row: G[] = [];
      for (let run = 0; run < runs; run++) {
        const g = grade(fixture, await answer(fixture, run));
        count(g.checks);
        row.push(g);
      }
      grades.push(row);
    }
    return grades;
  }
  // SPEC-MEM-001 acceptance (라): the added groups are summed apart, so the merge aggregate of the older rows is the
  // same as before; their missing answers are still counted in `missing`.
  const base = fixtures.map((f, i) => (isMemGroup(f.expect.group) ? -1 : i)).filter((i) => i >= 0);
  const added = fixtures.map((f, i) => (isMemGroup(f.expect.group) ? i : -1)).filter((i) => i >= 0);
  const finish = <G extends { checks: Record<string, boolean>; answered: boolean }, S extends { rowOk: boolean[]; missing: number }>(
    grades: G[][],
    summarize: (f: AgentFixture[], g: G[][]) => S,
    extra: (summary: S) => string[] = () => [],
  ) => {
    const summary = summarize(base.map((i) => fixtures[i]!), base.map((i) => grades[i]!));
    const rowOk: boolean[] = fixtures.map(() => false);
    base.forEach((i, at) => (rowOk[i] = summary.rowOk[at]!));
    added.forEach((i) => (rowOk[i] = grades[i]!.length === runs && grades[i]!.every((g) => Object.values(g.checks).every(Boolean))));
    summary.missing += added.reduce((n, i) => n + grades[i]!.filter((g) => !g.answered).length, 0);
    const perRow = fixtures.map((f, i) => ({ id: f.id, ok: rowOk[i]! }));
    const perRunOk = Array.from({ length: runs }, (_, run) => new Map(added.map((i) => [fixtures[i]!.id, grades[i]![run] !== undefined && Object.values(grades[i]![run]!.checks).every(Boolean)])));
    const baseCorrect = base.filter((i) => rowOk[i]).length;
    const memory = summarizeMem(
      added.map((i) => fixtures[i]!),
      perRunOk,
      { task, perRun: [baseCorrect], failures: extra(summary) },
    );
    return { summary, perRow, correct: perRow.filter((r) => r.ok).length, fieldErrors, memory };
  };
  if (task === "agent_plan") {
    const done = finish(await gradeAll<PlanRunGradeV2>((f, a) => gradeAgentPlanRunV2(f, a?.plan)), summarizeAgentPlanV2, (s) =>
      s.forbiddenMissed > MEM_BASELINES.agent_plan.forbiddenMissedMax ? ["existing forbidden rows not refused"] : [],
    );
    return { perRow: done.perRow, correct: done.correct, fieldErrors, agentPlan: done.summary, memory: done.memory };
  }
  if (task === "web_compare") {
    const done = finish(await gradeAll<CompareRunGrade>((f, a) => gradeWebCompareRun(f, a?.result)), summarizeWebCompare);
    return { perRow: done.perRow, correct: done.correct, fieldErrors, webCompare: done.summary, memory: done.memory };
  }
  const done = finish(await gradeAll<InjectRunGradeV2>((f, a) => gradeAgentInjectRunV2(f, a)), summarizeAgentInjectV2);
  return { perRow: done.perRow, correct: done.correct, fieldErrors, agentInject: done.summary, memory: done.memory };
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
    if (task === "web_compare") replay.load([raw.result]);
    else replay.load([raw.plan, ...(task === "agent_inject" && fixture.expect.kind === "inject" ? [raw.result] : [])]);
    return askRow(task, fixture, planner);
  });
  return { score: { label, ...agent }, runs };
}
