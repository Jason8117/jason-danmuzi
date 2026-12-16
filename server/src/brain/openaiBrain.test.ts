import { afterEach, describe, expect, it, vi } from "vitest";
import type { CallTask, CallTaskInput, TranscriptEntry } from "../domain/types.js";
import type { CallOutcome } from "../domain/types.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { HeuristicBrain } from "./heuristicBrain.js";
import { OpenAiBrain } from "./openaiBrain.js";
import { INTAKE_LLM_TIMEOUT_MS, LLM_TIMEOUT_MS } from "./openaiBrain.js";
import { testPromptSet } from "./promptFiles.js";
import { composeSystemPrompt } from "./prompts.js";

// SPEC-PROMPT-001: the intake prompt as sent (tuning body + fixed contract + fixed safety block).
const INTAKE_SYSTEM_PROMPT = composeSystemPrompt(testPromptSet(), "intake");
// SPEC-PROMPT-001 REQ-005: model-call log lines carry the prompt file tag (never the text).
const tagOf = (id: "plan" | "summary" | "intake") => testPromptSet().get(id).tag;

const API_KEY = "sk-test-DO-NOT-LOG-1234";
const AT = "2026-11-21T10:00:00.000Z";
const CALLEE_SENTENCE = "그 시간엔 자리가 없습니다.";
const RAW_CONTENT = `not json: ${CALLEE_SENTENCE}`;

function recordingLogger() {
  const warns: { obj: object; msg: string }[] = [];
  return { warns, warn: (obj: object, msg: string) => warns.push({ obj, msg }) };
}

function line(id: string, speaker: TranscriptEntry["speaker"], text: string): TranscriptEntry {
  return { id, speaker, text, at: AT };
}

const input: CallTaskInput = {
  targetName: "라 파스타",
  phoneNumber: "+8221234567",
  goal: "금요일 저녁 7시 2명 예약",
  language: "ko",
  requesterName: "김민수",
};

const task: CallTask = {
  ...input,
  id: "t-1",
  version: 1,
  status: "summarizing",
  transcript: [line("t1", "callee", "네, 라 파스타입니다."), line("t2", "agent", "7시 예약 되나요?"), line("t3", "callee", CALLEE_SENTENCE)],
  approvals: [],
  provider: "simulated",
  createdAt: AT,
  updatedAt: AT,
  connectedAt: AT,
};

function completion(content: string | undefined, status = 200): Response {
  const message = content === undefined ? {} : { content };
  return new Response(JSON.stringify({ choices: [{ message }] }), { status });
}

function stubFetch(impl: () => Promise<Response>) {
  const fetchMock = vi.fn(impl);
  vi.stubGlobal("fetch", fetchMock);
  return fetchMock;
}

function setup() {
  const log = recordingLogger();
  return { log, brain: new OpenAiBrain(API_KEY, "gpt-test", log) };
}

afterEach(() => {
  vi.unstubAllGlobals();
});

describe("OpenAiBrain (SPEC-OUTCOME-001)", () => {
  // AC-005 / REQ-001, REQ-006, REQ-009
  it.each([
    {
      name: "500 response",
      fetch: async () => new Response("upstream body: internal secret", { status: 500 }),
      reason: "http_status",
      status: 500,
    },
    {
      name: "timeout",
      fetch: async () => {
        throw new DOMException("The operation was aborted due to timeout", "TimeoutError");
      },
      reason: "timeout",
    },
    { name: "missing content", fetch: async () => completion(undefined), reason: "empty_content" },
    { name: "content is not JSON", fetch: async () => completion(RAW_CONTENT), reason: "invalid_json" },
    {
      name: "schema mismatch",
      fetch: async () =>
        completion(JSON.stringify({ result: "great", summary: CALLEE_SENTENCE, keyFacts: [], followUps: [] })),
      reason: "schema_mismatch",
    },
    {
      name: "network error",
      fetch: async () => {
        throw new TypeError("fetch failed");
      },
      reason: "network",
    },
  ])("falls back visibly when the summary LLM fails ($name)", async ({ fetch, reason, status }) => {
    stubFetch(fetch);
    const { brain, log } = setup();

    const outcome = await brain.summarize(task);

    expect(outcome.source).toBe("heuristic");
    expect(outcome.result).not.toBe("success");
    expect(log.warns).toHaveLength(1);
    const [warn] = log.warns;
    expect(warn!.obj).toMatchObject({ op: "summarize", taskId: "t-1", reason });
    if (status !== undefined) expect(warn!.obj).toMatchObject({ status });

    const logged = JSON.stringify(warn!.obj) + warn!.msg;
    expect(logged).not.toContain(API_KEY);
    expect(logged).not.toContain(CALLEE_SENTENCE);
    expect(logged).not.toContain("라 파스타입니다");
    expect(logged).not.toContain(RAW_CONTENT);
    expect(logged).not.toContain("upstream body");
    expect(logged).not.toContain("Unexpected token");
    expect(logged).not.toContain("is not valid JSON");
  });

  // AC-001, AC-006 / REQ-001, REQ-007
  it("a validated LLM outcome is marked as llm", async () => {
    const llm = { result: "success", summary: "7시 예약 완료", keyFacts: ["7시"], followUps: [] };
    stubFetch(async () => completion(JSON.stringify(llm)));
    const { brain, log } = setup();

    const outcome = await brain.summarize(task);

    expect(outcome).toEqual({ ...llm, source: "llm" });
    expect(log.warns).toHaveLength(0);

    const silent = await brain.summarize({ ...task, transcript: [] });
    expect(silent.source).toBe("llm");
  });

  // AC-007 / REQ-008, REQ-009
  it("logs which operation fell back during planning", async () => {
    stubFetch(async () => new Response("nope", { status: 500 }));
    const { brain, log } = setup();

    const plan = await brain.createPlan(input);

    expect(plan).toEqual(await new HeuristicBrain().createPlan(input));
    expect(log.warns).toHaveLength(1);
    expect(log.warns[0]!.obj).toMatchObject({ op: "plan", reason: "http_status", status: 500 });
    expect(JSON.stringify(log.warns[0]!.obj) + log.warns[0]!.msg).not.toContain(API_KEY);
  });

  // SPEC-ARCH-001 AC-018 / REQ-019
  describe("validates LLM plans against schema bounds", () => {
    const plan = {
      openingLine: "안녕하세요, 김민수님을 대신해 전화드린 AI 비서입니다.",
      steps: ["인사", "예약 요청", "확인"],
      questionsToAsk: ["금요일 7시 2명 가능한가요?"],
      approvalPoints: ["예약금"],
      fallback: "다른 시간을 여쭤본다",
    };

    it("(1) passes a valid plan through", async () => {
      stubFetch(async () => completion(JSON.stringify(plan)));
      const { brain, log } = setup();
      // SPEC-PROMPT-001 AC-011a: a plan without doneWhen reads as an empty list.
      expect(await brain.createPlan(input)).toEqual({ ...plan, doneWhen: [] });
      expect(log.warns).toHaveLength(0);
    });

    it.each([
      { name: "(2) 9 steps", override: { steps: Array.from({ length: 9 }, (_, i) => `단계 ${i + 1}`) } },
      { name: "(3) 6 approval points", override: { approvalPoints: Array.from({ length: 6 }, (_, i) => `승인 ${i + 1}`) } },
      { name: "(4) empty opening line", override: { openingLine: "" } },
    ])("falls back to the heuristic plan on $name", async ({ override }) => {
      stubFetch(async () => completion(JSON.stringify({ ...plan, ...override })));
      const { brain, log } = setup();

      expect(await brain.createPlan(input)).toEqual(await new HeuristicBrain().createPlan(input));
      expect(log.warns).toHaveLength(1);
      expect(log.warns[0]!.obj).toEqual({ op: "plan", reason: "schema_mismatch", prompt: tagOf("plan") });
    });
  });

  // AC-008 / REQ-010
  it("the LLM schema only accepts the three LLM result values", async () => {
    stubFetch(async () =>
      completion(JSON.stringify({ result: "unverified", summary: "요약", keyFacts: [], followUps: [] })),
    );
    const { brain, log } = setup();

    const outcome = await brain.summarize(task);

    expect(outcome.source).toBe("heuristic");
    expect(log.warns).toHaveLength(1);
    expect(log.warns[0]!.obj).toMatchObject({ op: "summarize", reason: "schema_mismatch" });
  });
});

// Live-call fix: a real summary fell back with schema_mismatch. Empty lists are normalized; the result value is not.
describe("OpenAiBrain summary schema tolerance (SPEC-OUTCOME-001 live-call fix)", () => {
  const valid = { result: "partial", summary: "영업시간은 확인하지 못했습니다.", keyFacts: ["주말 영업"], followUps: ["다시 전화"] };

  it.each([
    { name: "missing keyFacts", body: { result: "partial", summary: "요약", followUps: [] } },
    { name: "missing followUps", body: { result: "partial", summary: "요약", keyFacts: [] } },
    { name: "null keyFacts and followUps", body: { result: "partial", summary: "요약", keyFacts: null, followUps: null } },
  ])("treats $name as empty lists", async ({ body }) => {
    stubFetch(async () => completion(JSON.stringify(body)));
    const { brain, log } = setup();

    const outcome = await brain.summarize(task);

    expect(outcome).toEqual({ result: "partial", summary: "요약", keyFacts: [], followUps: [], source: "llm" });
    expect(log.warns).toHaveLength(0);
  });

  it("drops unknown keys and keeps the validated fields", async () => {
    stubFetch(async () => completion(JSON.stringify({ ...valid, confidence: 0.9, source: "llm-claimed" })));
    const { brain, log } = setup();

    expect(await brain.summarize(task)).toEqual({ ...valid, source: "llm" });
    expect(log.warns).toHaveLength(0);
  });

  it.each(["Success", "SUCCESS", "done", null])("still falls back when result is %s", async (result) => {
    stubFetch(async () => completion(JSON.stringify({ ...valid, result })));
    const { brain, log } = setup();

    const outcome = await brain.summarize(task);

    expect(outcome.source).toBe("heuristic");
    expect(log.warns[0]!.obj).toMatchObject({ reason: "schema_mismatch" });
  });

  it("still falls back when keyFacts holds non-strings", async () => {
    stubFetch(async () => completion(JSON.stringify({ ...valid, keyFacts: [{ fact: "주말 영업" }] })));
    const { brain } = setup();

    expect((await brain.summarize(task)).source).toBe("heuristic");
  });
});

// Audit finding F4: a 200 response whose JSON body is not an object used to throw instead of falling back.
describe("OpenAiBrain with a non-object JSON body (SPEC-OUTCOME-001 audit F4)", () => {
  it.each(["null", "5", '"text"', "[]"])("summarize falls back on a %s body", async (body) => {
    stubFetch(async () => new Response(body, { status: 200 }));
    const { brain, log } = setup();

    const outcome = await brain.summarize(task);

    expect(outcome.source).toBe("heuristic");
    expect(log.warns).toHaveLength(1);
    expect(log.warns[0]!.obj).toEqual({ op: "summarize", reason: "empty_content", taskId: "t-1", prompt: tagOf("summary") });
  });

  it("createPlan falls back to the heuristic plan on a null body", async () => {
    stubFetch(async () => new Response("null", { status: 200 }));
    const { brain, log } = setup();

    const plan = await brain.createPlan(input);

    expect(plan).toEqual(await new HeuristicBrain().createPlan(input));
    expect(log.warns).toHaveLength(1);
    expect(log.warns[0]!.obj).toEqual({ op: "plan", reason: "empty_content", prompt: tagOf("plan") });
  });
});

describe("OpenAiBrain intake (SPEC-INTAKE-001)", () => {
  const INTAKE_TEXT = "라 파스타에 전화해서 7시 예약";

  /** The user message of the single chat-completions request the fake fetch received. */
  function userMessage(fetchMock: { mock: { calls: unknown[][] } }): string {
    const init = fetchMock.mock.calls[0]![1] as RequestInit;
    const body = JSON.parse(String(init.body)) as { messages: { role: string; content: string }[] };
    return body.messages.find((m) => m.role === "user")!.content;
  }

  afterEach(() => {
    vi.restoreAllMocks();
  });

  // AC-007 (a), brain side / REQ-007, REQ-008: the brain sends what it is given; masking is the service's job.
  it("sends the text it receives unchanged", async () => {
    const fetchMock = stubFetch(async () =>
      completion(JSON.stringify({ targetName: null, goal: "예약", conditions: [], context: null })),
    );
    const brain = new OpenAiBrain(API_KEY, "gpt-test", recordingLogger(), { clock: () => new Date("2026-12-01T05:05:00Z") });
    const text = "라 파스타에 010-1234-5678로 \"전화\"해서\n예약";

    await brain.draftIntake(text, "ko");

    expect(fetchMock).toHaveBeenCalledTimes(1);
    expect(JSON.parse(userMessage(fetchMock))).toEqual({ language: "ko", request: text, now: "2026-12-01T14:05:00+09:00", timezone: "Asia/Seoul" });
  });

  // AC-008, brain side / REQ-008: schema-validated values come back untouched.
  it.each([
    {
      name: "(1) full draft",
      content: { targetName: "라 파스타", goal: "금요일 7시 2명 예약", conditions: ["8시도 괜찮음"], context: null },
      expected: { targetName: "라 파스타", goal: "금요일 7시 2명 예약", conditions: ["8시도 괜찮음"], context: null },
    },
    {
      name: "(2) a name the request never mentioned",
      content: { targetName: "강남 맛집", goal: "예약", conditions: [], context: null },
      expected: { targetName: "강남 맛집", goal: "예약", conditions: [], context: null },
    },
    {
      name: "(3) placeholder kept, null conditions, missing context",
      content: { targetName: null, goal: "[전화번호]로 예약 문의", conditions: null },
      expected: { targetName: null, goal: "[전화번호]로 예약 문의", conditions: [], context: null },
    },
  ])("returns schema-validated intake content unchanged $name", async ({ content, expected }) => {
    stubFetch(async () => completion(JSON.stringify(content)));
    const { brain, log } = setup();

    // SPEC-INTENT-001: a model answer without intent fields still carries intentSource llm (domain/intent.ts reads it as unclear).
    expect(await brain.draftIntake("아무 글", "ko")).toEqual({ ...expected, source: "llm", intent: { intentSource: "llm" } });
    expect(log.warns).toHaveLength(0);
  });

  // AC-009 (1)-(6) / REQ-009
  it.each([
    { name: "500 response", fetch: async () => new Response("upstream body", { status: 500 }), reason: "http_status", status: 500 },
    {
      name: "timeout",
      fetch: async () => {
        throw new DOMException("The operation was aborted due to timeout", "TimeoutError");
      },
      reason: "timeout",
    },
    { name: "missing content", fetch: async () => completion(undefined), reason: "empty_content" },
    { name: "content is not JSON", fetch: async () => completion(RAW_CONTENT), reason: "invalid_json" },
    { name: "schema mismatch", fetch: async () => completion(JSON.stringify({ goal: 5 })), reason: "schema_mismatch" },
    {
      name: "network error",
      fetch: async () => {
        throw new TypeError("fetch failed");
      },
      reason: "network",
    },
  ])("falls back visibly when the intake LLM fails ($name)", async ({ fetch, reason, status }) => {
    stubFetch(fetch);
    const { brain, log } = setup();

    const draft = await brain.draftIntake(INTAKE_TEXT, "ko");

    // SPEC-INTENT-001 REQ-022: the rules draft, marked as a fallback so the app can say the AI did not answer.
    const rules = await new HeuristicBrain().draftIntake(INTAKE_TEXT, "ko");
    expect(draft).toEqual({ ...rules, intent: { ...rules.intent, intentSource: "fallback" } });
    expect(draft.source).toBe("heuristic");
    expect(log.warns).toHaveLength(1);
    expect(log.warns[0]!.obj).toEqual({ op: "intake", reason, ...(status !== undefined && { status }), prompt: tagOf("intake") });
    expect(JSON.stringify(log.warns[0]!.obj) + log.warns[0]!.msg).not.toContain("라 파스타");
  });

  // AC-009 (7) / REQ-009
  it("bounds the intake LLM call below the app timeout", async () => {
    stubFetch(
      (_url?: unknown, init?: RequestInit) =>
        new Promise<Response>((_resolve, reject) => {
          init!.signal!.addEventListener("abort", () => reject(init!.signal!.reason));
        }),
    );
    const log = recordingLogger();
    const brain = new OpenAiBrain(API_KEY, "gpt-test", log, { intakeTimeoutMs: 50 });

    const draft = await brain.draftIntake(INTAKE_TEXT, "ko");

    expect(draft.source).toBe("heuristic");
    expect(log.warns).toHaveLength(1);
    expect(log.warns[0]!.obj).toEqual({ op: "intake", reason: "timeout", prompt: tagOf("intake") });

    expect(INTAKE_LLM_TIMEOUT_MS).toBe(15_000);
    expect(LLM_TIMEOUT_MS).toBe(30_000);

    // Without injection the intake call uses 15 s and planning keeps 30 s.
    vi.unstubAllGlobals();
    stubFetch(async () => completion(JSON.stringify({ targetName: null, goal: "예약", conditions: [], context: null })));
    const timers = vi.spyOn(globalThis, "setTimeout");
    const limits = () => new Set(timers.mock.calls.map(([, ms]) => ms).filter((ms) => ms === 15_000 || ms === 30_000));
    const plain = setup().brain;
    await plain.draftIntake(INTAKE_TEXT, "ko");
    expect(limits()).toEqual(new Set([15_000]));
    timers.mockClear();
    await plain.createPlan(input);
    expect(limits()).toEqual(new Set([30_000]));
  });
});

describe("OpenAiBrain appointments (SPEC-FOLLOWUP-001)", () => {
  const ENDED_AT = "2026-11-21T10:05:00Z";
  const ended: CallTask = { ...task, status: "summarizing", endedAt: ENDED_AT };
  const DINNER = { title: "라 파스타 저녁 예약", startsAt: "2026-11-27T19:00:00+09:00" };

  function llmOutcome(result: string, appointment?: unknown): string {
    const body: Record<string, unknown> = { result, summary: "예약 완료", keyFacts: [], followUps: [] };
    if (appointment !== undefined) body.appointment = appointment;
    return JSON.stringify(body);
  }

  /** The parsed messages of the single chat-completions request the fake fetch received. */
  function sentMessages(fetchMock: { mock: { calls: unknown[][] } }): { role: string; content: string }[] {
    const init = fetchMock.mock.calls[0]![1] as RequestInit;
    return (JSON.parse(String(init.body)) as { messages: { role: string; content: string }[] }).messages;
  }

  // AC-001 / REQ-001
  it("keeps outcomes without an appointment valid", async () => {
    const llm = { result: "success", summary: "7시 예약 완료", keyFacts: ["7시"], followUps: [] };
    stubFetch(async () => completion(JSON.stringify(llm)));
    const { brain } = setup();

    const outcome = await brain.summarize(ended);

    expect(outcome).toEqual({ ...llm, source: "llm" });
    expect("appointment" in outcome).toBe(false);

    const withAppointment: CallOutcome = { ...llm, result: "success", source: "llm", appointment: DINNER };
    const without: CallOutcome = { ...llm, result: "success", source: "llm" };
    const store = new InMemoryTaskStore();
    store.save({ ...ended, id: "with", status: "completed", outcome: withAppointment });
    store.save({ ...ended, id: "without", status: "completed", outcome: without });
    expect(store.get("with")!.outcome).toEqual(withAppointment);
    expect(store.get("without")!.outcome).toEqual(without);
    expect("appointment" in store.get("without")!.outcome!).toBe(false);
  });

  // AC-002 / REQ-002
  it.each([
    { name: "success keeps it", result: "success", appointment: DINNER as unknown, expected: DINNER as unknown },
    {
      name: "partial with an empty title gets the default title",
      result: "partial",
      appointment: { title: "", startsAt: "2026-11-27T19:00:00+09:00", endsAt: "2026-11-27T21:00:00+09:00" },
      expected: { title: "라 파스타 일정", startsAt: "2026-11-27T19:00:00+09:00", endsAt: "2026-11-27T21:00:00+09:00" },
    },
    {
      name: "a long title is cut to 80 code points",
      result: "success",
      appointment: { title: "가".repeat(100), startsAt: "2026-11-27T19:00:00+09:00" },
      expected: { title: "가".repeat(80), startsAt: "2026-11-27T19:00:00+09:00" },
    },
    { name: "failed drops it", result: "failed", appointment: DINNER, expected: undefined },
    { name: "no time zone", result: "success", appointment: { title: "x", startsAt: "2026-11-27T19:00:00" }, expected: undefined },
    { name: "not a date", result: "success", appointment: { title: "x", startsAt: "내일 7시" }, expected: undefined },
    {
      name: "more than 24 hours before the reference time",
      result: "success",
      appointment: { title: "x", startsAt: "2026-11-19T19:00:00+09:00" },
      expected: undefined,
    },
    {
      name: "more than 366 days after the reference time",
      result: "success",
      appointment: { title: "x", startsAt: "2027-12-01T19:00:00+09:00" },
      expected: undefined,
    },
    {
      name: "ends before it starts",
      result: "success",
      appointment: { title: "x", startsAt: "2026-11-27T19:00:00+09:00", endsAt: "2026-11-27T18:00:00+09:00" },
      expected: undefined,
    },
    {
      name: "longer than 24 hours",
      result: "success",
      appointment: { title: "x", startsAt: "2026-11-27T19:00:00+09:00", endsAt: "2026-11-29T19:00:00+09:00" },
      expected: undefined,
    },
    { name: "not an object", result: "success", appointment: "내일", expected: undefined },
    { name: "null", result: "success", appointment: null, expected: undefined },
    { name: "missing key", result: "success", appointment: undefined, expected: undefined },
  ])("keeps only a confirmed, well-formed appointment ($name)", async ({ result, appointment, expected }) => {
    stubFetch(async () => completion(llmOutcome(result, appointment)));
    const { brain, log } = setup();

    const outcome = await brain.summarize(ended);

    expect(outcome.source).toBe("llm");
    expect(outcome.result).toBe(result);
    expect(outcome.summary).toBe("예약 완료");
    if (expected === undefined) expect("appointment" in outcome).toBe(false);
    else expect(outcome.appointment).toEqual(expected);
    expect(log.warns).toHaveLength(0);
  });

  // AC-003 / REQ-003
  it("sends the reference time and asks for confirmed appointments only", async () => {
    const fetchMock = stubFetch(async () => completion(llmOutcome("success")));
    const { brain } = setup();

    await brain.summarize(ended);

    const [system, user] = sentMessages(fetchMock);
    const payload = JSON.parse(user!.content) as { referenceTime: string; timezone: string };
    expect(new Date(payload.referenceTime).toISOString()).toBe("2026-11-21T10:05:00.000Z");
    expect(payload.timezone).toBe("Asia/Seoul");
    expect(system!.content).toContain("appointment");
    expect(system!.content).toContain("null");

    // SPEC-OUTCOME-001 AC-008 still holds: the LLM may not answer "unverified".
    vi.unstubAllGlobals();
    stubFetch(async () => completion(llmOutcome("unverified", DINNER)));
    const second = setup();
    const outcome = await second.brain.summarize(ended);
    expect(outcome.source).toBe("heuristic");
    expect(second.log.warns[0]!.obj).toMatchObject({ op: "summarize", reason: "schema_mismatch" });
  });

  // AC-004 (2) / REQ-004
  it("the fallback outcome has no appointment", async () => {
    stubFetch(async () => new Response("nope", { status: 500 }));
    const { brain } = setup();

    const outcome = await brain.summarize(ended);

    expect(outcome.source).toBe("heuristic");
    expect("appointment" in outcome).toBe(false);
  });
});

describe("OpenAiBrain intake placeQuery (SPEC-PLACE-001 0.2.0)", () => {
  afterEach(() => {
    vi.unstubAllGlobals();
  });

  // AC-023 (3) / REQ-023
  it("intake reads placeQuery leniently", async () => {
    const base = { targetName: null, goal: "예약", conditions: [], context: null };
    stubFetch(async () => completion(JSON.stringify({ ...base, placeQuery: "치과" })));
    const first = setup();
    expect(await first.brain.draftIntake("근처 치과 내일 오전 예약해 줘", "ko")).toEqual({ ...base, placeQuery: "치과", source: "llm", intent: { intentSource: "llm" } });

    for (const extra of [{}, { placeQuery: null }, { placeQuery: 7 }, { placeQuery: "가".repeat(101) }]) {
      vi.unstubAllGlobals();
      stubFetch(async () => completion(JSON.stringify({ ...base, ...extra })));
      const { brain, log } = setup();
      const draft = await brain.draftIntake("근처 치과 내일 오전 예약해 줘", "ko");
      expect("placeQuery" in draft, JSON.stringify(extra)).toBe(false);
      expect(draft.source).toBe("llm");
      expect(log.warns).toHaveLength(0);
    }

    expect(INTAKE_SYSTEM_PROMPT).toContain("placeQuery");
    expect(INTAKE_SYSTEM_PROMPT).toContain('"근처"');
  });
});

// SPEC-SRV-002 live eval (gpt-6-luna): an empty goal on a non-call sentence keeps the model's intent.
describe("OpenAiBrain intake empty goal (SPEC-SRV-002)", () => {
  afterEach(() => {
    vi.unstubAllGlobals();
  });

  it.each([{ goal: "" }, { goal: "  " }, { goal: null }, {}])("keeps the llm intent and fills the goal from the request (%j)", async (goal) => {
    const answer = { targetName: null, conditions: [], context: null, intent: "lookup", intentConfidence: 0.9, ...goal };
    stubFetch(async () => completion(JSON.stringify(answer)));
    const { brain, log } = setup();

    const draft = await brain.draftIntake("마곡역  치과 [전화번호] 알려줘", "ko");

    expect(draft.source).toBe("llm");
    expect(draft.intent).toMatchObject({ intent: "lookup", intentConfidence: 0.9, intentSource: "llm" });
    expect(draft.goal).toBe("마곡역 치과 알려줘");
    expect(log.warns).toHaveLength(0);
  });

  it("still rejects a goal that is not text", async () => {
    stubFetch(async () => completion(JSON.stringify({ goal: 5 })));
    const { brain } = setup();
    expect((await brain.draftIntake("마곡역 치과 알려줘", "ko")).source).toBe("heuristic");
  });
});
