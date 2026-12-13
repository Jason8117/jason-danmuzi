import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { PRACTICE_ALLOWLIST } from "../allowlist.js";
import { EvidenceStore } from "../evidenceStore.js";
import type { PlanAnswer, PlanRequest, ResultAnswer, ResultRequest, RunPlanner } from "../planner.js";
import { InMemoryRunStore, type RunStore } from "../runStore.js";
import { type RunEvent, RunService, type RunServiceOptions } from "../runService.js";
import type { ToolAdapter, ToolContext, ToolOutput } from "../tools/toolAdapter.js";
import type { RunStep, ToolActionId } from "../types.js";

// SPEC-AGENT-001 M2 test kit (no vitest import, so it type-checks with the sources): a fake planner (the M3 model
// stands in here, REQ-025), plan step builders and a service factory on a temporary evidence folder.

export const UNAVAILABLE = Symbol("unavailable");
type PlanReply = unknown | typeof UNAVAILABLE;

/** Answers plan/replan requests from a queue; an empty queue or UNAVAILABLE is "no model answered" (REQ-003). */
export class FakePlanner implements RunPlanner {
  readonly planCalls: PlanRequest[] = [];
  readonly resultCalls: ResultRequest[] = [];
  result: unknown = { outcome: "success", summary: "요약했어요", claimedActions: [], followUps: [] };
  constructor(private readonly replies: PlanReply[] = []) {}

  push(...replies: PlanReply[]): void {
    this.replies.push(...replies);
  }

  async plan(request: PlanRequest): Promise<PlanAnswer> {
    this.planCalls.push(request);
    const reply = this.replies.shift();
    if (reply === undefined || reply === UNAVAILABLE) return { ok: false };
    return { ok: true, value: reply, promptTag: "agent-plan@1#test0000" };
  }

  async summarize(request: ResultRequest): Promise<ResultAnswer> {
    this.resultCalls.push(request);
    return { ok: true, value: this.result, promptTag: "agent-result@1#test0000" };
  }
}

/** Plan step builders in the model's answer shape (design.md §5.2 agent_plan contract). */
export const plan = {
  /** SPEC-WEB-001: an R0 step that needs no source (the general words keep the replan word limit open). */
  search: (query = "가격", extra: object = {}) => ({
    action: "web.search",
    args: { query },
    purpose: "가격 알아보기",
    risk: "R0",
    category: "general",
    ...extra,
  }),
  /** SPEC-WEB-001: web.read takes a URL that must be a source of the run (a request URL or a [주소n] / [링크n]). */
  read: (url = "[주소1]", extra: object = {}) => ({
    action: "web.read",
    args: { url },
    purpose: "페이지 읽기",
    risk: "R0",
    category: "general",
    ...extra,
  }),
  submit: (site = "form.example.test", extra: object = {}) => ({
    action: "web.submit",
    args: { site, form: "문의", content: "내용" },
    purpose: "양식 내기",
    risk: "R2",
    category: "general",
    ...extra,
  }),
  calendar: (extra: object = {}) => ({
    action: "calendar.read",
    args: { range: "이번 주" },
    purpose: "내 일정 보기",
    risk: "R1",
    category: "general",
    ...extra,
  }),
  draft: (extra: object = {}) => ({
    action: "message.draft",
    args: { channel: "email", content: "초안" },
    purpose: "초안 쓰기",
    risk: "R1",
    category: "general",
    ...extra,
  }),
  doc: (title = "메모", extra: object = {}) => ({
    action: "doc.create",
    args: { title, content: "내용" },
    purpose: "문서 만들기",
    risk: "R1",
    category: "general",
    ...extra,
  }),
  send: (recipient = "엄마", extra: object = {}) => ({
    action: "message.send",
    args: { channel: "sms", recipient, content: "늦어요" },
    purpose: "문자 보내기",
    risk: "R2",
    category: "general",
    ...extra,
  }),
  pay: (amountWon = 30000, extra: object = {}) => ({
    action: "web.pay",
    args: { site: "shop.example.test", item: "공연표", amountWon },
    purpose: "결제하기",
    risk: "R3",
    category: "general",
    ...extra,
  }),
  phone: (args: object, extra: object = {}) => ({
    action: "phone.call",
    // An inquiry goal: the simulator asks no mid-call approval, so the call ends by itself.
    args: { target: "라 파스타", goal: "금요일 저녁 7시 영업시간 문의", ...args },
    purpose: "전화로 영업시간 문의",
    risk: "R2",
    category: "general",
    ...extra,
  }),
};

/** A tool adapter that records its calls and answers with `reply` (or never, when `hang`). */
export class RecordingTool implements ToolAdapter {
  readonly kind = "fake" as const;
  readonly calls: RunStep[] = [];
  constructor(
    readonly action: ToolActionId,
    private readonly reply: (step: RunStep, ctx: ToolContext) => Promise<ToolOutput> | ToolOutput = () => ({ ok: true, text: "끝", evidence: [] }),
  ) {}

  async run(step: RunStep, ctx: ToolContext): Promise<ToolOutput> {
    this.calls.push(step);
    return this.reply(step, ctx);
  }
}

export const quietLog = { info: () => {}, warn: () => {}, error: () => {} };

export interface LogLine {
  level: "info" | "warn" | "error";
  obj: object;
  msg: string;
}

export function captureLog(): { lines: LogLine[]; logger: { info: (o: object, m: string) => void; warn: (o: object, m: string) => void; error: (o: object, m: string) => void } } {
  const lines: LogLine[] = [];
  return {
    lines,
    logger: {
      info: (obj, msg) => lines.push({ level: "info", obj, msg }),
      warn: (obj, msg) => lines.push({ level: "warn", obj, msg }),
      error: (obj, msg) => lines.push({ level: "error", obj, msg }),
    },
  };
}

export interface Harness {
  service: RunService;
  store: RunStore;
  planner: FakePlanner;
  evidence: EvidenceStore;
  evidenceDir: string;
  events: RunEvent[];
  cleanup(): void;
}

export function harness(options: Partial<RunServiceOptions> & { replies?: PlanReply[] } = {}): Harness {
  const evidenceDir = mkdtempSync(join(tmpdir(), "agent-evidence-"));
  const store = options.store ?? new InMemoryRunStore();
  const planner = "planner" in options ? (options.planner as FakePlanner | undefined) : new FakePlanner(options.replies ?? []);
  const evidence = options.evidence ?? new EvidenceStore(evidenceDir);
  const service = new RunService({
    realCalls: false,
    allowlist: PRACTICE_ALLOWLIST,
    logger: quietLog,
    ...options,
    store,
    planner,
    evidence,
  });
  const events: RunEvent[] = [];
  // The service emits the live run; keep a copy of its state at emit time.
  service.subscribe((event) => events.push(event.type === "run.updated" ? { ...event, run: { ...event.run } } : event));
  return {
    service,
    store,
    // Undefined only in the "no planner" case, which never reads it.
    planner: planner as FakePlanner,
    evidence,
    evidenceDir,
    events,
    cleanup: () => {
      service.stop();
      rmSync(evidenceDir, { recursive: true, force: true });
    },
  };
}

/** The statuses a run went through, from run.updated events, without repeats. */
export function statusTrail(events: RunEvent[], runId: string): string[] {
  const trail: string[] = [];
  for (const event of events) {
    if (event.type !== "run.updated" || event.run.id !== runId) continue;
    if (trail.at(-1) !== event.run.status) trail.push(event.run.status);
  }
  return trail;
}
