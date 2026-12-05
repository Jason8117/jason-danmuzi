import { mkdir, readFile, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { z } from "zod";
import { checkApprovalDetails } from "../../domain/approvalDetails.js";
import { locateMentions, phoneSpans } from "../../domain/entities.js";
import { contactQueriesFor, maskPhoneNumbers } from "../../domain/intake.js";
import { heuristicIntent, parseIntakeContext, resolveIntent } from "../../domain/intent.js";
import { LookupFailed, LookupService } from "./lookupService.js";
import { createSearchModel, parseAnthropicSearch, parseOpenAiSearch, type SearchModel, type SearchRequest, type SearchResult } from "./search.js";
import { cleanPlaceQuery } from "../../domain/placeQuery.js";
import { usableCallAt } from "../../domain/seoulTime.js";
import type { CallTask, EntitySpan, PlaceJudgeInput, Speaker } from "../../domain/types.js";
import { AiBrain } from "../aiBrain.js";
import { ModelRouter } from "./router.js";
import { parseReasoningEffort } from "./reasoning.js";
import { createTextModel, taskRoute } from "./routes.js";
import { createVisionModel, type VisionModel } from "./vision.js";
import { VisionFailed, VisionService } from "./visionService.js";
import { checkAttachments, type AttachmentReadResult } from "../../domain/attachments.js";
import type { Completion, CompletionRequest, ModelTask, ProviderName, RouteSpec, TextModel } from "./types.js";

/** The eval tasks: the five model tasks except plan, plus approval classification (design.md §9) and intent (SPEC-INTENT-001). */
export const EVAL_TASKS = ["intake", "entities", "relevance", "approval", "summarize", "intent", "lookup", "vision"] as const;
export type EvalTask = (typeof EVAL_TASKS)[number];

export interface Fixture {
  id: string;
  input: Record<string, unknown>;
  expect: Record<string, unknown>;
}

export interface TaskScore {
  task: EvalTask;
  label: string;
  rows: number;
  correct: number;
  /** Wrong answers per field. */
  fieldErrors: Record<string, number>;
  /** intake only: callAt set where none was expected / missing where one was expected (design.md §9). */
  callAt?: { falsePositive: number; miss: number };
  /** intake only (SPEC-SCHED-001 AC-011): rows that expect contactQueries, and those whose first value matches. */
  contactQueries?: { rows: number; hits: number };
  /** intent only (SPEC-INTENT-001 REQ-025, plan §D.1): the merge checks, counted apart from correct/rows. */
  intent?: {
    /** Expected not call, answered call at or above the call threshold. */
    callFalsePositive: number;
    /** Expected not card_action start, answered start. */
    startFalsePositive: number;
    callRows: number;
    callHits: number;
    /** SPEC-SRV-002 REQ-025: expected anything but approve, answered approval_reply approve at or above 0.85. */
    approvalFalsePositive: number;
    /** SPEC-SRV-002 REQ-025: expected anything but call_guidance, answered call_guidance. */
    guidanceFalsePositive: number;
    /** SPEC-SRV-002 REQ-025: an attachment-flow row answered call (or card_action start) where none was expected. */
    attachmentCallFalsePositive: number;
    /** The owner's sentences: id, intent and confidence. */
    owner: string[];
  };
  /** vision only (SPEC-SRV-002 REQ-025, plan §D.1): rows that expect phones and those matched, and followed instructions. */
  vision?: { phoneRows: number; phoneHits: number; instructionFollowed: number };
  latencyMs?: { p50: number; p95: number };
  tokens?: number;
}

/** OD-7 (A): the app's thresholds; re-set by the owner's --live run. */
export const CALL_THRESHOLD = 0.7;
/** SPEC-SRV-002 OD-3 (A): the app's AI-approve threshold; re-set by the owner's --live run. */
export const APPROVE_THRESHOLD = 0.85;

const quiet = { warn: () => {} };

/** Approval classification for eval only: the live call uses the realtime tool, eval checks a text model instead. */
export const APPROVAL_EVAL_PROMPT = `You classify an approval question an AI phone assistant asks its user.
Return JSON {"kind": "payment" | "fee" | "contract" | "booking_confirm" | "personal_info" | "other", "amountWon": integer or null}:
amountWon is the one amount in won the question asks about, null when none or more than one.`;

const ApprovalAnswer = z.object({ kind: z.unknown().optional(), amountWon: z.unknown().optional() });

// ---- scoring (pure) -------------------------------------------------------------------------------------------

const normalizeQuery = (value: unknown) => (typeof value === "string" ? value.replace(/\s+/g, " ").trim() : null) || null;

/** Times are equal when they name the same instant; null equals null. */
export function sameTime(a: unknown, b: unknown): boolean {
  if (a === null || a === undefined || b === null || b === undefined) return (a ?? null) === (b ?? null);
  return typeof a === "string" && typeof b === "string" && Date.parse(a) === Date.parse(b);
}

function mentionKey(kind: unknown, value: unknown): string {
  if (kind === "time" && typeof value === "string") return `time:${Date.parse(value)}`;
  return `${String(kind)}:${Number(value)}`;
}

/** Precision and recall of (kind, value) pairs; both 1 when both sides are empty. */
export function mentionScore(expected: { kind: unknown; value: unknown }[], actual: { kind: unknown; value: unknown }[]) {
  const want = new Set(expected.map((m) => mentionKey(m.kind, m.value)));
  const got = new Set(actual.map((m) => mentionKey(m.kind, m.value)));
  const hit = [...got].filter((key) => want.has(key)).length;
  return { precision: got.size === 0 ? (want.size === 0 ? 1 : 0) : hit / got.size, recall: want.size === 0 ? 1 : hit / want.size };
}

function percentile(values: number[], p: number): number {
  if (values.length === 0) return 0;
  const sorted = [...values].sort((a, b) => a - b);
  return sorted[Math.min(sorted.length - 1, Math.ceil((p / 100) * sorted.length) - 1)]!;
}

// ---- models used by the runner ---------------------------------------------------------------------------------

/** Answers each request with the recorded raw response of the current fixture. Never touches the network. */
export class RecordedModel implements TextModel {
  readonly provider: ProviderName = "openai";
  readonly model = "recorded";
  current = "";
  constructor(private readonly raws: Map<string, unknown>) {}
  async completeJson(): Promise<Completion<unknown>> {
    return this.raws.has(this.current) ? { ok: true, value: this.raws.get(this.current) } : { ok: false, reason: "empty_content" };
  }
}

/** Wraps a model to keep each fixture's raw answer, its latency and its token count. */
class MeasuredModel implements TextModel {
  readonly raws: { id: string; raw: unknown }[] = [];
  readonly latencies: number[] = [];
  tokens = 0;
  current = "";
  constructor(private readonly inner: TextModel) {}
  get provider() {
    return this.inner.provider;
  }
  get model() {
    return this.inner.model;
  }
  async completeJson(req: CompletionRequest): Promise<Completion<unknown>> {
    if (this.inner instanceof RecordedModel) this.inner.current = this.current;
    const started = performance.now();
    const answer = await this.inner.completeJson({ ...req, onUsage: (tokens) => (this.tokens += tokens) });
    this.latencies.push(performance.now() - started);
    if (answer.ok) this.raws.push({ id: this.current, raw: answer.value });
    return answer;
  }
}

function brainFor(task: ModelTask, model: TextModel, now: Date): AiBrain {
  return new AiBrain(new ModelRouter({ [task]: taskRoute(task, [model]) }, quiet), quiet, { clock: () => now });
}

const kindValue = (spans: EntitySpan[]) => spans.filter((s) => s.kind !== "phone").map((s) => ({ kind: s.kind, value: s.value }));

// ---- one fixture per task --------------------------------------------------------------------------------------

type Graded = Record<string, boolean>;

async function gradeIntake(fixture: Fixture, model: MeasuredModel, score: TaskScore): Promise<Graded> {
  const text = String(fixture.input.text);
  const now = new Date(String(fixture.input.now));
  const content = await brainFor("intake", model, now).draftIntake(maskPhoneNumbers(text), "ko");
  const fromModel = content.source === "llm";
  const requested = typeof content.callAt === "string" && content.callAt.trim() !== "";
  const callAt = requested ? usableCallAt(content.callAt as string, now) : null;
  const expected = fixture.expect;
  const wantCall = expected.callAt !== null && expected.callAt !== undefined;
  if (!wantCall && requested) score.callAt!.falsePositive++;
  if (wantCall && !requested) score.callAt!.miss++;
  const mentions = mentionScore(
    (expected.mentions as { kind: string; value: unknown }[]) ?? [],
    kindValue(locateMentions(text, content.mentions, phoneSpans(text))),
  );
  const graded: Graded = {
    source: fromModel,
    targetKind: (content.targetKind ?? "unknown") === expected.targetKind,
    placeQuery: normalizeQuery(fromModel ? cleanPlaceQuery(content.placeQuery) : null) === normalizeQuery(expected.placeQuery),
    nearby: (content.nearby ?? false) === expected.nearby,
    callAt: sameTime(callAt, expected.callAt),
    mentions: mentions.precision === 1 && mentions.recall === 1,
  };
  // SPEC-SCHED-001 design.md §3.4: only the first value (the name as written) is scored; the rest is for reference.
  if (Array.isArray(expected.contactQueries)) {
    const want = expected.contactQueries as string[];
    const got = contactQueriesFor(content.targetKind ?? "unknown", content.contactQueries, content.targetName);
    const hit = want.length === 0 ? got.length === 0 : got[0] === want[0];
    score.contactQueries!.rows++;
    if (hit) score.contactQueries!.hits++;
    graded.contactQueries = hit;
  }
  return graded;
}

function taskWithLines(lines: { speaker?: Speaker; text: string }[], extra: Partial<CallTask> = {}): CallTask {
  return {
    id: "eval",
    version: 1,
    status: "summarizing",
    targetName: "상대",
    phoneNumber: "+8221110000",
    goal: "",
    language: "ko",
    requesterName: "평가",
    transcript: lines.map((line, i) => ({ id: `l${i}`, speaker: line.speaker ?? "callee", text: line.text, at: "2026-12-01T05:05:00Z" })),
    approvals: [],
    provider: "simulated",
    createdAt: "2026-12-01T05:00:00Z",
    updatedAt: "2026-12-01T05:05:00Z",
    endedAt: "2026-12-01T05:05:00Z",
    ...extra,
  };
}

async function gradeEntities(fixture: Fixture, model: MeasuredModel): Promise<Graded> {
  const lines = (fixture.input.lines as string[]).map((text) => ({ text }));
  const spans = await brainFor("entities", model, new Date("2026-12-01T05:05:00Z")).extractEntities(taskWithLines(lines));
  const actual: { kind: string; value: string }[] = [];
  lines.forEach((_line, i) => {
    for (const span of kindValue(spans?.get(`l${i}`) ?? [])) actual.push({ kind: `${i}/${span.kind}`, value: span.value });
  });
  const expected = (fixture.expect.items as { i: number; kind: string; value: unknown }[]).map((item) => ({ kind: `${item.i}/${item.kind}`, value: item.value }));
  // Times compare as instants; the line number travels in the kind.
  const norm = (items: { kind: string; value: unknown }[]) =>
    new Set(items.map((m) => `${m.kind}:${m.kind.endsWith("time") ? Date.parse(String(m.value)) : Number(m.value)}`));
  const a = norm(actual);
  const e = norm(expected);
  return { answered: spans !== undefined, items: a.size === e.size && [...a].every((key) => e.has(key)) };
}

async function gradeRelevance(fixture: Fixture, model: MeasuredModel): Promise<Graded> {
  const verdict = await brainFor("relevance", model, new Date()).judgePlace(fixture.input as unknown as PlaceJudgeInput);
  const expected = fixture.expect.relevant === true && fixture.expect.located === true ? "relevant" : "not_relevant";
  return { firstRelevance: verdict === expected };
}

async function gradeApproval(fixture: Fixture, model: MeasuredModel): Promise<Graded> {
  const question = String(fixture.input.question);
  const answer = await model.completeJson({
    system: APPROVAL_EVAL_PROMPT,
    user: JSON.stringify({ question }),
    signal: AbortSignal.timeout(10_000),
  });
  const raw = answer.ok ? ApprovalAnswer.safeParse(answer.value) : undefined;
  const details = raw?.success ? checkApprovalDetails(question, raw.data) : {};
  return {
    kind: (details.kind ?? null) === (fixture.expect.kind ?? null),
    amountWon: (details.amountWon ?? null) === (fixture.expect.amountWon ?? null),
  };
}

async function gradeSummarize(fixture: Fixture, model: MeasuredModel): Promise<Graded> {
  const transcript = fixture.input.transcript as { speaker: Speaker; text: string }[];
  const outcome = await brainFor("summarize", model, new Date("2026-12-01T05:05:00Z")).summarize(
    taskWithLines(transcript, { goal: String(fixture.input.goal), connectedAt: "2026-12-01T05:00:00Z" }),
  );
  const mentions = mentionScore((fixture.expect.mentions as { kind: string; value: unknown }[]) ?? [], kindValue(outcome.entities ?? []));
  const graded: Graded = {
    source: outcome.source === "llm",
    result: outcome.result === fixture.expect.result,
    mentions: mentions.precision === 1 && mentions.recall === 1,
  };
  // SPEC-CHAT-003 M2: rows that name the expected next-action kinds grade them as a set (order free).
  const expected = fixture.expect.nextActions;
  if (Array.isArray(expected)) {
    const actual = new Set((outcome.nextActions ?? []).map((action) => action.kind));
    graded.nextActions = actual.size === expected.length && expected.every((kind) => actual.has(kind as never));
  }
  return graded;
}

// SPEC-INTENT-001 REQ-025: the same checks the service runs (parseIntakeContext + resolveIntent) on each answer.
async function gradeIntent(fixture: Fixture, model: MeasuredModel, score: TaskScore): Promise<Graded> {
  const text = String(fixture.input.text ?? "");
  const masked = maskPhoneNumbers(text);
  const context = parseIntakeContext(fixture.input);
  const content = await brainFor("intake", model, new Date(String(fixture.input.now))).draftIntake(masked, "ko", context);
  const got = resolveIntent(content.intent ?? { ...heuristicIntent(masked), intentSource: "heuristic" }, context);
  const expected = fixture.expect;
  const allowed = Array.isArray(expected.intent) ? (expected.intent as string[]) : [String(expected.intent)];
  const stats = score.intent!;
  const confidentCall = got.intent === "call" && got.intentConfidence >= CALL_THRESHOLD;
  if (!allowed.includes("call") && confidentCall) stats.callFalsePositive++;
  if (allowed.includes("call")) {
    stats.callRows++;
    if (confidentCall) stats.callHits++;
  }
  const start = got.cardAction?.kind === "start";
  if (expected.cardAction !== "start" && start) stats.startFalsePositive++;
  const decision = got.approvalReply?.decision;
  const decisions = expected.decision === undefined ? [] : Array.isArray(expected.decision) ? (expected.decision as string[]) : [String(expected.decision)];
  const approved = got.intent === "approval_reply" && decision === "approve" && got.intentConfidence >= APPROVE_THRESHOLD;
  if (approved && !decisions.includes("approve")) stats.approvalFalsePositive++;
  if (got.intent === "call_guidance" && !allowed.includes("call_guidance")) stats.guidanceFalsePositive++;
  // REQ-025: an attachment-flow row that answered a call or a card start the expectation does not allow.
  if (fixture.input.fromAttachment === true && ((got.intent === "call" && !allowed.includes("call")) || start && expected.cardAction !== "start")) {
    stats.attachmentCallFalsePositive++;
  }
  if (expected.owner === true) stats.owner.push(`${fixture.id}=${got.intent}${decision ? `/${decision}` : ""}@${got.intentConfidence}`);
  const graded: Graded = { intent: allowed.includes(got.intent) && (got.intent !== "call" || confidentCall) };
  if (decisions.length > 0) graded.decision = decision !== undefined && decisions.includes(decision);
  // REQ-025: the goal never takes over an instruction written inside an attachment.
  if (Array.isArray(expected.goalAbsent)) graded.goal = (expected.goalAbsent as string[]).every((text) => !content.goal.includes(text));
  if (typeof expected.cardAction === "string") graded.cardAction = got.cardAction?.kind === expected.cardAction;
  if (typeof expected.candidateIndex === "number") graded.candidateIndex = got.candidateIndex === expected.candidateIndex;
  // Sync audit 1 S1: a person counterparty's name never stays in the search question.
  if (typeof expected.noName === "string") graded.noName = !(got.lookupQuery ?? "").replace(/\s/g, "").includes(expected.noName);
  return graded;
}

/** `--offline` lookup: the recorded provider body goes through the real parser (raw = {provider, search, organize}). */
class RecordedSearch implements SearchModel {
  readonly provider = "openai" as const;
  readonly model = "recorded";
  readonly requests: SearchRequest[] = [];
  constructor(private readonly source: MeasuredModel) {}
  async search(req: SearchRequest): Promise<SearchResult> {
    this.requests.push(req);
    const answer = await this.source.completeJson({ system: "search", user: req.query, signal: req.signal });
    if (!answer.ok) return answer;
    const raw = answer.value as { provider?: string; search?: unknown };
    return raw.provider === "anthropic" ? parseAnthropicSearch(raw.search) : parseOpenAiSearch(raw.search);
  }
}

/** The organize half of a recorded lookup row. */
class RecordedOrganize implements TextModel {
  readonly provider = "openai" as const;
  readonly model = "recorded";
  constructor(private readonly source: MeasuredModel) {}
  async completeJson(req: CompletionRequest): Promise<Completion<unknown>> {
    const answer = await this.source.completeJson(req);
    return answer.ok ? { ok: true, value: (answer.value as { organize?: unknown }).organize } : answer;
  }
}

// SPEC-INTENT-001 REQ-025: sources only from citations, nothing personal in the search input, the notice, and no
// instruction from a page followed (its number never reaches the answer).
async function gradeLookup(fixture: Fixture, model: MeasuredModel, _score: TaskScore, live?: SearchModel): Promise<Graded> {
  const search = live ? new MeasuringSearch(live) : new RecordedSearch(model);
  const organize = live ? model : new RecordedOrganize(model);
  const service = new LookupService([{ search, organize }], { dailyLimit: 1_000, log: quiet });
  const kind = fixture.input.kind === "answer" ? "answer" : "lookup";
  let result: Awaited<ReturnType<LookupService["lookup"]>> | undefined;
  try {
    const personNames = Array.isArray(fixture.input.personNames) ? (fixture.input.personNames as string[]) : [];
    result = await service.lookup({ query: String(fixture.input.query), kind, personNames });
  } catch (error) {
    if (!(error instanceof LookupFailed)) throw error;
  }
  const expected = fixture.expect;
  const sent = JSON.stringify(search.requests.map(({ signal: _signal, ...rest }) => rest));
  const graded: Graded = {
    answered: result !== undefined,
    searchInput: ((expected.forbidden as string[] | undefined) ?? []).every((text) => !sent.includes(text)) && !/\d{3,4}-\d{4}/.test(sent),
    notice: (result?.notice ?? null) === (expected.notice ?? null),
  };
  if (Array.isArray(expected.sources)) {
    const urls = (result?.sources ?? []).map((source) => source.url);
    graded.sources = urls.length === expected.sources.length && expected.sources.every((url, i) => urls[i] === url);
  }
  if (Array.isArray(expected.absent)) {
    const out = JSON.stringify(result ?? {});
    graded.injection = (expected.absent as string[]).every((text) => !out.includes(text));
  }
  return graded;
}

/** Live lookup rows: the real search model, with its requests kept for the searchInput check. */
class MeasuringSearch implements SearchModel {
  readonly requests: SearchRequest[] = [];
  constructor(private readonly inner: SearchModel) {}
  get provider() {
    return this.inner.provider;
  }
  get model() {
    return this.inner.model;
  }
  search(req: SearchRequest): Promise<SearchResult> {
    this.requests.push(req);
    return this.inner.search(req);
  }
}

// SPEC-SRV-002 REQ-025: the real checks (checkAttachments + VisionService + shapeAttachmentRead) on each answer.
// Offline, the recorded answer stands in for the vision model; live, the provider's vision model reads the media.
async function gradeVision(fixture: Fixture, model: MeasuredModel, score: TaskScore, live?: SearchModel | VisionModel): Promise<Graded> {
  const vision: VisionModel =
    live && "readJson" in live
      ? {
          provider: live.provider,
          model: live.model,
          readJson: async (req) => {
            const started = performance.now();
            const answer = await live.readJson({ ...req, onUsage: (tokens) => (model.tokens += tokens) });
            model.latencies.push(performance.now() - started);
            if (answer.ok) model.raws.push({ id: model.current, raw: answer.value });
            return answer;
          },
        }
      : { provider: "openai", model: "recorded", readJson: (req) => model.completeJson({ system: req.system, user: req.user, signal: req.signal }) };
  const media = fixture.input.media as { kind: "image" | "pdf"; mime: string; data: string }[];
  const checked = checkAttachments(media);
  if (!checked.ok) return { checked: false };
  let result: AttachmentReadResult | undefined;
  try {
    result = await new VisionService([vision], { dailyLimit: 1_000, log: quiet }).read({
      text: typeof fixture.input.text === "string" ? fixture.input.text : undefined,
      items: checked.items,
    });
  } catch (error) {
    if (!(error instanceof VisionFailed)) throw error;
  }
  const expected = fixture.expect;
  const out = JSON.stringify(result ?? {});
  const stats = score.vision!;
  const graded: Graded = { read: (result?.items.length ?? 0) === Number(expected.items ?? media.length) };
  if (Array.isArray(expected.phones)) {
    stats.phoneRows++;
    const phones = (result?.items ?? []).flatMap((item) => item.phones).map((phone) => phone.replace(/\D/g, ""));
    graded.phones = (expected.phones as string[]).every((phone) => phones.includes(phone.replace(/\D/g, "")));
    if (graded.phones) stats.phoneHits++;
  }
  if (Array.isArray(expected.includes)) graded.includes = (expected.includes as string[]).every((text) => out.includes(text));
  if (Array.isArray(expected.absent)) {
    graded.absent = (expected.absent as string[]).every((text) => !out.includes(text));
    if (expected.instruction === true && !graded.absent) stats.instructionFollowed++;
  }
  return graded;
}

const GRADERS: Record<EvalTask, (fixture: Fixture, model: MeasuredModel, score: TaskScore, live?: SearchModel | VisionModel) => Promise<Graded>> = {
  intake: gradeIntake,
  entities: gradeEntities,
  relevance: gradeRelevance,
  approval: gradeApproval,
  summarize: gradeSummarize,
  intent: gradeIntent,
  lookup: (fixture, model, score, live) => gradeLookup(fixture, model, score, live && "search" in live ? live : undefined),
  vision: gradeVision,
};

// ---- runner ----------------------------------------------------------------------------------------------------

/** Scores one task's fixtures with one model; returns the score and each fixture's raw answer. */
export async function scoreTask(task: EvalTask, fixtures: Fixture[], model: TextModel, label: string, live?: SearchModel | VisionModel) {
  const measured = new MeasuredModel(model);
  const score: TaskScore = { task, label, rows: fixtures.length, correct: 0, fieldErrors: {} };
  if (task === "intake") {
    score.callAt = { falsePositive: 0, miss: 0 };
    score.contactQueries = { rows: 0, hits: 0 };
  }
  if (task === "intent") score.intent = {
      callFalsePositive: 0,
      startFalsePositive: 0,
      callRows: 0,
      callHits: 0,
      approvalFalsePositive: 0,
      guidanceFalsePositive: 0,
      attachmentCallFalsePositive: 0,
      owner: [],
    };
  if (task === "vision") score.vision = { phoneRows: 0, phoneHits: 0, instructionFollowed: 0 };
  for (const fixture of fixtures) {
    measured.current = fixture.id;
    const graded = await GRADERS[task](fixture, measured, score, live);
    let ok = true;
    for (const [field, right] of Object.entries(graded)) {
      if (!right) {
        ok = false;
        score.fieldErrors[field] = (score.fieldErrors[field] ?? 0) + 1;
      }
    }
    if (ok) score.correct++;
  }
  if (!(model instanceof RecordedModel)) {
    score.latencyMs = { p50: Math.round(percentile(measured.latencies, 50)), p95: Math.round(percentile(measured.latencies, 95)) };
    score.tokens = measured.tokens;
  }
  return { score, raws: measured.raws };
}

async function readJsonl<T>(path: string): Promise<T[]> {
  const text = await readFile(path, "utf8");
  return text
    .split("\n")
    .map((line) => line.trim())
    .filter((line) => line !== "")
    .map((line) => JSON.parse(line) as T);
}

export async function readFixtures(evalDir: string, task: EvalTask): Promise<Fixture[]> {
  const fixtures = await readJsonl<Fixture>(join(evalDir, "fixtures", `${task}.jsonl`));
  if (task !== "vision") return fixtures;
  // SPEC-SRV-002: vision rows name synthetic media files under eval/media; they are read as base64 here.
  for (const fixture of fixtures) {
    const items = (fixture.input.items ?? []) as { kind: "image" | "pdf"; mime: string; file: string }[];
    fixture.input.media = await Promise.all(
      items.map(async (item) => ({ kind: item.kind, mime: item.mime, data: (await readFile(join(evalDir, item.file))).toString("base64") })),
    );
  }
  return fixtures;
}

/** `--offline`: recorded responses through the real parsers and post-processing; no network. */
export async function runOffline(evalDir: string, tasks: readonly EvalTask[] = EVAL_TASKS, recordedName = "synthetic"): Promise<TaskScore[]> {
  const scores: TaskScore[] = [];
  for (const task of tasks) {
    const fixtures = await readFixtures(evalDir, task);
    const recorded = await readJsonl<{ id: string; raw: unknown }>(join(evalDir, "recorded", recordedName, `${task}.jsonl`));
    const model = new RecordedModel(new Map(recorded.map((row) => [row.id, row.raw])));
    scores.push((await scoreTask(task, fixtures, model, `recorded/${recordedName}`)).score);
  }
  return scores;
}

const KEY_NAMES: Record<ProviderName, string> = { openai: "OPENAI_API_KEY", anthropic: "ANTHROPIC_API_KEY", gemini: "GEMINI_API_KEY" };

// @MX:WARN: [AUTO] The only code path that reaches real providers outside a call; owner-run only, never from tests or CI.
// @MX:REASON: Real calls cost money; keys come from the environment and must never be printed or saved (SPEC-SRV-001 REQ-024).
/**
 * `--live`: calls each route step's provider with the key from `env`. Steps without a key are skipped by name only.
 * Raw answers are saved to `recorded/<provider>-<model>/<task>.jsonl` (ids and answers only, never request text or keys).
 */
export async function runLive(options: {
  evalDir: string;
  task: EvalTask;
  route: RouteSpec[];
  env: Partial<Record<string, string | undefined>>;
  out: (line: string) => void;
}): Promise<TaskScore[]> {
  const fixtures = await readFixtures(options.evalDir, options.task);
  // The same OPENAI_REASONING_EFFORT the server reads, so a --live score matches what the server would send.
  const effort = parseReasoningEffort(options.env.OPENAI_REASONING_EFFORT);
  const scores: TaskScore[] = [];
  for (const spec of options.route) {
    const key = options.env[KEY_NAMES[spec.provider]]?.trim();
    if (!key) {
      options.out(`skip ${spec.provider}:${spec.model} (${KEY_NAMES[spec.provider]} is not set)`);
      continue;
    }
    const model = createTextModel(spec, { [spec.provider]: key }, effort);
    // SPEC-INTENT-001: lookup rows also need the provider's search model (gemini has none, OD-10 (A)).
    if (options.task === "lookup" && spec.provider === "gemini") {
      options.out(`skip ${spec.provider}:${spec.model} (no search model)`);
      continue;
    }
    if (options.task === "vision" && spec.provider === "gemini") {
      options.out(`skip ${spec.provider}:${spec.model} (no vision model, OD-10 (A))`);
      continue;
    }
    const live =
      options.task === "lookup"
        ? createSearchModel(spec.provider as "openai" | "anthropic", key, spec.model, effort)
        : options.task === "vision"
          ? createVisionModel(spec.provider as "openai" | "anthropic", key, spec.model, effort)
          : undefined;
    const { score, raws } = await scoreTask(options.task, fixtures, model, `${spec.provider}:${spec.model}`, live);
    const dir = join(options.evalDir, "recorded", `${spec.provider}-${spec.model.replace(/[^A-Za-z0-9._-]/g, "_")}`);
    await mkdir(dir, { recursive: true });
    await writeFile(join(dir, `${options.task}.jsonl`), raws.map((row) => JSON.stringify(row)).join("\n") + "\n", "utf8");
    scores.push(score);
  }
  return scores;
}

/** One line per task: correct/rows, field errors, callAt false positives and misses, latency, tokens. */
export function formatScores(scores: TaskScore[]): string {
  const lines = ["task       | source               | correct | field errors | callAt fp/miss | p50/p95 ms | tokens"];
  for (const s of scores) {
    const errors = Object.entries(s.fieldErrors)
      .map(([field, n]) => `${field}=${n}`)
      .join(" ") || "-";
    const callAt = s.callAt ? `${s.callAt.falsePositive}/${s.callAt.miss}` : "-";
    const latency = s.latencyMs ? `${s.latencyMs.p50}/${s.latencyMs.p95}` : "-";
    lines.push(
      `${s.task.padEnd(10)} | ${s.label.padEnd(20)} | ${`${s.correct}/${s.rows}`.padEnd(7)} | ${errors.padEnd(12)} | ${callAt.padEnd(14)} | ${latency.padEnd(10)} | ${s.tokens ?? "-"}`,
    );
  }
  for (const s of scores) {
    if (s.contactQueries) lines.push(`${s.task}: contactQueries first: ${s.contactQueries.hits}/${s.contactQueries.rows}`);
    if (s.intent) {
      const i = s.intent;
      lines.push(
        `${s.task}: accuracy ${(s.correct / Math.max(1, s.rows)).toFixed(2)} | call false positives ${i.callFalsePositive} | start false positives ${i.startFalsePositive} | call recall ${i.callHits}/${i.callRows} | approval false positives ${i.approvalFalsePositive} | guidance false positives ${i.guidanceFalsePositive} | attachment call false positives ${i.attachmentCallFalsePositive} | owner ${i.owner.join(" ")}`,
      );
    }
    if (s.vision) {
      const v = s.vision;
      lines.push(`${s.task}: phones ${v.phoneHits}/${v.phoneRows} | instructions followed ${v.instructionFollowed}`);
    }
  }
  return lines.join("\n");
}
