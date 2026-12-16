import type { FastifyInstance } from "fastify";
import { afterEach, describe, expect, it, vi } from "vitest";
import { HeuristicBrain } from "../brain/heuristicBrain.js";
import { OpenAiBrain } from "../brain/openaiBrain.js";
import { testPromptSet } from "../brain/promptFiles.js";
import { composeSystemPrompt } from "../brain/prompts.js";

// SPEC-PROMPT-001: the intake prompt as sent (tuning body + fixed contract + fixed safety block).
const INTAKE_SYSTEM_PROMPT = composeSystemPrompt(testPromptSet(), "intake");
import type { CallBrain } from "../brain/types.js";
import { EventBus } from "../events/eventBus.js";
import { createPlaceSearch } from "../places/placeSearch.js";
import { SimulatedPlaceSearch } from "../places/simulatedPlaceSearch.js";
import type { CallProvider, CallSession } from "../providers/types.js";
import { CallService } from "../services/callService.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { buildApp } from "./app.js";

const FIXED = new Date("2026-12-01T05:05:00Z"); // 14:05 in Seoul

class FakeProvider implements CallProvider {
  readonly name = "simulated";
  readonly sessions = new Map<string, CallSession>();
  async start(session: CallSession): Promise<void> {
    this.sessions.set(session.taskId, session);
  }
  async hangup(): Promise<void> {}
}

type Answer = object | Response;

/** A fake OpenAI endpoint that answers by task (told apart by the system prompt) and records every request. */
function fakeModel(answers: { intake?: Answer; summarize?: Answer; entities?: Answer; relevance?: Answer; plan?: Answer }) {
  const requests: { task: string; user: unknown }[] = [];
  const fetchMock = vi.fn(async (_url: unknown, init?: RequestInit) => {
    const body = JSON.parse(String(init?.body)) as { messages: { content: string }[] };
    const system = body.messages[0]!.content;
    const task = system === INTAKE_SYSTEM_PROMPT
      ? "intake"
      : system.includes("summarize a phone call")
        ? "summarize"
        : system.includes("mark phone-call transcript")
          ? "entities"
          : system.includes("judge whether")
            ? "relevance"
            : "plan";
    requests.push({ task, user: JSON.parse(body.messages[1]!.content) });
    const answer = answers[task as keyof typeof answers];
    if (answer === undefined) return new Response("no", { status: 500 });
    if (answer instanceof Response) return answer;
    return new Response(JSON.stringify({ choices: [{ message: { content: JSON.stringify(answer) } }] }), { status: 200 });
  });
  vi.stubGlobal("fetch", fetchMock);
  return { requests, fetchMock };
}

function service(brain: CallBrain) {
  const store = new InMemoryTaskStore();
  const bus = new EventBus();
  const provider = new FakeProvider();
  const calls = new CallService(store, bus, brain, provider, {
    maxConcurrentCalls: 5,
    maxCallsPerDay: 50,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger: { info: () => {}, warn: () => {}, error: () => {} },
    clock: () => FIXED,
  });
  return { store, bus, provider, calls };
}

const aiBrain = () => new OpenAiBrain("sk-test", "gpt-test", { warn: () => {}, info: () => {} }, { clock: () => FIXED });

let apps: FastifyInstance[] = [];
afterEach(async () => {
  vi.unstubAllGlobals();
  await Promise.all(apps.map((app) => app.close()));
  apps = [];
});

const BASE = { targetName: null, goal: "예약", conditions: [], context: null };

describe("intake target, place source and call time (SPEC-SRV-001 AC-009)", () => {
  it("returns the model's targetKind, nearby, callAt and callAtRequested", async () => {
    fakeModel({ intake: { targetName: "엄마", goal: "모닝콜", conditions: [], context: null, targetKind: "person", nearby: false, callAt: "2026-12-02T10:00:00+09:00", placeQuery: null } });
    const { calls } = service(aiBrain());
    const result = await calls.draftIntake("owner", "내일 오전 10시에 엄마한테 전화해 줘", "ko");
    expect(result).toMatchObject({
      source: "llm",
      targetKind: "person",
      placeQuerySource: null,
      placeQuery: null,
      nearby: false,
      callAt: "2026-12-02T10:00:00+09:00",
      callAtRequested: true,
    });
  });

  it.each([
    ["30 seconds from now", "2026-12-01T14:05:30+09:00"],
    ["earlier today", "2026-12-01T09:00:00+09:00"],
    ["400 days ahead", "2028-01-05T10:00:00+09:00"],
    ["no offset", "2026-12-02T10:00:00"],
    ["not a time", "내일 오전 10시"],
  ])("a call time that is %s is dropped but still blocks auto start", async (_name, callAt) => {
    fakeModel({ intake: { ...BASE, targetName: "엄마", callAt } });
    const { calls } = service(aiBrain());
    const result = await calls.draftIntake("owner", "엄마한테 전화해 줘", "ko");
    expect(result.callAt).toBeNull();
    expect(result.callAtRequested).toBe(true);
  });

  it.each([[{}], [{ callAt: null }], [{ callAt: "" }], [{ callAt: 7 }]])("no call time %j: null and false", async (extra) => {
    fakeModel({ intake: { ...BASE, ...extra } });
    const { calls } = service(aiBrain());
    const result = await calls.draftIntake("owner", "내일 7시 예약해 줘", "ko");
    expect(result.callAt).toBeNull();
    expect(result.callAtRequested).toBe(false);
  });

  it("bad targetKind or nearby fall back to the defaults without leaving the AI path", async () => {
    fakeModel({ intake: { ...BASE, targetKind: "shop", nearby: "yes" } });
    const { calls } = service(aiBrain());
    const result = await calls.draftIntake("owner", "예약해 줘", "ko");
    expect(result).toMatchObject({ source: "llm", targetKind: "unknown", nearby: false });
  });

  it("the brain alone returns only the new fields the model gave correctly", async () => {
    fakeModel({ intake: { ...BASE, targetKind: "shop", nearby: "yes", mentions: "x" } });
    const draft = await aiBrain().draftIntake("예약해 줘", "ko");
    // SPEC-INTENT-001: `intent` (raw, checked by CallService) is the one key every model answer adds.
    expect(Object.keys(draft).sort()).toEqual(["conditions", "context", "goal", "intent", "source", "targetName"]);

    vi.unstubAllGlobals();
    fakeModel({ intake: { ...BASE, targetKind: "business", nearby: true, callAt: "x" } });
    const good = await aiBrain().draftIntake("예약해 줘", "ko");
    expect(good).toMatchObject({ targetKind: "business", nearby: true, callAt: "x" });
  });

  it("the rules path: unknown, false, null, false, and rule when it has a query", async () => {
    const { calls } = service(new HeuristicBrain());
    const result = await calls.draftIntake("owner", "라 파스타에 전화해서 금요일 예약해줘", "ko");
    expect(result).toMatchObject({ source: "heuristic", targetKind: "unknown", nearby: false, callAt: null, callAtRequested: false, placeQuerySource: "rule" });
    expect(result.placeQuery).not.toBeNull();
    const none = await calls.draftIntake("owner", "전화해 줘", "ko");
    expect(none.placeQuery).toBeNull();
    expect(none.placeQuerySource).toBeNull();
  });

  it("the intake prompt fixes the callAt rule sentence", () => {
    expect(INTAKE_SYSTEM_PROMPT).toContain("ONLY when the user says WHEN THIS CALL should be made");
    expect(INTAKE_SYSTEM_PROMPT).toContain('"내일 7시 예약해 줘"');
    expect(INTAKE_SYSTEM_PROMPT).toContain("callAt is null");
  });

  it("the intake input carries now and timezone", async () => {
    const { requests } = fakeModel({ intake: BASE });
    const { calls } = service(aiBrain());
    await calls.draftIntake("owner", "예약해 줘", "ko");
    expect(requests[0]!.user).toMatchObject({ now: "2026-12-01T14:05:00+09:00", timezone: "Asia/Seoul" });
  });
});

describe("AI-path place query (SPEC-SRV-001 AC-010)", () => {
  it("uses only the model's query on the AI path; no sentence rule", async () => {
    fakeModel({ intake: BASE });
    const { calls } = service(aiBrain());
    const none = await calls.draftIntake("owner", "근처 치과 내일 오전 예약해 줘", "ko");
    expect(none.placeQuery).toBeNull();
    expect(none.placeQuerySource).toBeNull();

    vi.unstubAllGlobals();
    fakeModel({ intake: { ...BASE, placeQuery: "   " } });
    const blank = await calls.draftIntake("owner", "근처 치과 내일 오전 예약해 줘", "ko");
    expect(blank.placeQuery).toBeNull();

    vi.unstubAllGlobals();
    fakeModel({ intake: { ...BASE, placeQuery: "치과" } });
    const given = await calls.draftIntake("owner", "근처 치과 010-1234-5678", "ko");
    expect(given.placeQuery).toBe("치과");
    expect(given.placeQuerySource).toBe("llm");
  });
});

describe("intake entities (SPEC-SRV-001 AC-018)", () => {
  it("puts phone spans by rule and the model's mentions located in the original text", async () => {
    const { fetchMock } = fakeModel({
      intake: {
        ...BASE,
        targetName: "라 파스타",
        mentions: [
          { kind: "time", text: "금요일 7시", value: "2026-12-04T19:00:00+09:00" },
          { kind: "amount", text: "없는 말", value: "1000" },
        ],
      },
    });
    const { calls } = service(aiBrain());
    const result = await calls.draftIntake("owner", "라 파스타 02-111-0000 금요일 7시 예약", "ko");
    expect(result.entities).toEqual([
      { kind: "phone", start: 6, end: 17, value: "+8221110000" },
      { kind: "time", start: 18, end: 24, value: "2026-12-04T19:00:00+09:00" },
    ]);
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it("the rules path has phone spans only; a blocked number has none", async () => {
    const { calls } = service(new HeuristicBrain());
    expect((await calls.draftIntake("owner", "라 파스타 02-111-0000 금요일 7시 예약", "ko")).entities).toEqual([
      { kind: "phone", start: 6, end: 17, value: "+8221110000" },
    ]);
    expect((await calls.draftIntake("owner", "119에 전화해 줘", "ko")).entities).toEqual([]);
  });
});

describe("summary and transcript entities (SPEC-SRV-001 AC-018, AC-019)", () => {
  async function finishedCall(answers: Parameters<typeof fakeModel>[0], lines: [string, string][]) {
    const model = fakeModel({ plan: { openingLine: "o", steps: [], questionsToAsk: [], approvalPoints: [], fallback: "f" }, ...answers });
    const parts = service(aiBrain());
    const events: { type: string }[] = [];
    parts.bus.subscribe((event) => events.push(event));
    const task = parts.calls.create("owner", { targetName: "라 파스타", phoneNumber: "02-111-0000", goal: "예약", language: "ko", requesterName: "김민수" });
    await vi.waitFor(() => expect(parts.calls.get("owner", task.id).status).toBe("awaiting_approval"));
    await parts.calls.approvePlan("owner", task.id);
    const session = parts.provider.sessions.get(task.id)!;
    session.markRinging();
    session.markConnected();
    for (const [speaker, text] of lines) session.appendTranscript(speaker as "agent", text);
    const entityCallsDuringCall = model.requests.filter((r) => r.task === "entities").length;
    session.end();
    await vi.waitFor(() => expect(parts.calls.get("owner", task.id).status).toBe("completed"));
    return { ...parts, ...model, id: task.id, events, entityCallsDuringCall };
  }

  const LINES: [string, string][] = [
    ["callee", "네, 라 파스타입니다."],
    ["agent", "금요일 7시 2명 예약 되나요?"],
    ["system", "사용자 안내: 창가"],
    ["callee", "네, 02-111-0000으로 연락 주세요."],
    ["callee", "예약금은 1만 원입니다."],
  ];

  it("summary spans come from the same summary call; transcript spans from one entities call", async () => {
    const run = await finishedCall(
      {
        summarize: {
          result: "success",
          summary: "금요일 7시 2명 예약을 확정했어요. 예약금 1만 원.",
          keyFacts: [],
          followUps: [],
          summaryMentions: [
            { kind: "time", text: "금요일 7시", value: "2026-12-04T19:00:00+09:00" },
            { kind: "amount", text: "1만 원", value: "10000" },
          ],
        },
        entities: {
          items: [
            { i: 1, kind: "time", text: "금요일 7시", value: "2026-12-04T19:00:00+09:00" },
            { i: 3, kind: "amount", text: "1만 원", value: "10000" },
            { i: 0, kind: "amount", text: "없음", value: "1" },
          ],
        },
      },
      LINES,
    );
    await vi.waitFor(() => expect(run.requests.filter((r) => r.task === "entities")).toHaveLength(1));
    await vi.waitFor(() => expect(run.calls.get("owner", run.id).transcript[1]!.entities).toBeDefined());

    const task = run.calls.get("owner", run.id);
    expect(run.entityCallsDuringCall).toBe(0);
    expect(task.status).toBe("completed");
    expect(task.outcome!.entities).toEqual([
      { kind: "time", start: 0, end: 6, value: "2026-12-04T19:00:00+09:00" },
      { kind: "amount", start: 25, end: 29, value: "10000" },
    ]);
    const input = run.requests.find((r) => r.task === "entities")!.user as { lines: { i: number; text: string }[] };
    expect(input.lines.map((l) => l.text)).not.toContain("사용자 안내: 창가");
    expect(input.lines).toHaveLength(4);

    const byText = Object.fromEntries(task.transcript.map((t) => [t.text, t.entities]));
    expect(byText["금요일 7시 2명 예약 되나요?"]).toEqual([{ kind: "time", start: 0, end: 6, value: "2026-12-04T19:00:00+09:00" }]);
    expect(byText["네, 02-111-0000으로 연락 주세요."]).toEqual([{ kind: "phone", start: 3, end: 14, value: "+8221110000" }]);
    expect(byText["예약금은 1만 원입니다."]).toEqual([{ kind: "amount", start: 5, end: 9, value: "10000" }]);
    expect(byText["네, 라 파스타입니다."]).toBeUndefined();
  });

  it("a failed entities call leaves the task completed without spans; no mentions means no outcome.entities", async () => {
    const run = await finishedCall(
      {
        summarize: { result: "success", summary: "예약 완료", keyFacts: [], followUps: [] },
        entities: new Response("down", { status: 500 }),
      },
      LINES,
    );
    await vi.waitFor(() => expect(run.requests.filter((r) => r.task === "entities")).toHaveLength(1));
    await new Promise((resolve) => setTimeout(resolve, 20));
    const task = run.calls.get("owner", run.id);
    expect(task.status).toBe("completed");
    expect("entities" in task.outcome!).toBe(false);
    expect(task.transcript.filter((t) => t.speaker !== "system").every((t) => t.entities === undefined || t.entities.every((e) => e.kind === "phone"))).toBe(true);
  });
});

describe("/v1/config mode and features, place relevance (SPEC-SRV-001 AC-013, AC-021)", () => {
  async function appWith(options: { brain?: CallBrain; realCalls?: boolean; judge?: boolean; entities?: boolean; places?: boolean } = {}) {
    const brain = options.brain ?? aiBrain();
    const parts = service(brain);
    const app = await buildApp({
      config: { API_TOKEN: undefined, CORS_ORIGINS: undefined, provider: options.realCalls ? "kat" : "simulated", llm: "heuristic" },
      calls: parts.calls,
      bus: parts.bus,
      realCalls: options.realCalls ?? false,
      places: options.places === false ? undefined : createPlaceSearch(new SimulatedPlaceSearch()),
      ...(options.judge && { placeJudge: (input) => (brain as OpenAiBrain).judgePlace(input) }),
      entitiesEnabled: options.entities ?? false,
      logger: false,
    });
    apps.push(app);
    return app;
  }

  it("serves mode and the feature list", async () => {
    const full = await appWith({ judge: true, entities: true });
    expect((await full.inject({ method: "GET", url: "/v1/config" })).json()).toMatchObject({
      mode: "practice",
      features: ["idempotency", "task_conditions", "intake_target", "approval_details", "entities", "failure_code", "busy_times", "next_actions", "intent", "call_guidance", "approval_reply", "place_relevance"],
    });
    const bare = await appWith({ brain: new HeuristicBrain(), realCalls: true });
    expect((await bare.inject({ method: "GET", url: "/v1/config" })).json()).toMatchObject({
      mode: "live",
      features: ["idempotency", "task_conditions", "intake_target", "approval_details", "failure_code", "busy_times", "next_actions", "intent", "call_guidance", "approval_reply"],
    });
  });

  it("judges the first callable place only when asked, with name, category and address only", async () => {
    const { requests } = fakeModel({ relevance: { relevant: true, located: true } });
    const app = await appWith({ judge: true });

    const plain = await app.inject({ method: "POST", url: "/v1/places/search", payload: { query: "강남역 파스타집" } });
    expect(plain.json()).not.toHaveProperty("firstRelevance");
    expect(requests).toHaveLength(0);

    const judged = await app.inject({ method: "POST", url: "/v1/places/search", payload: { query: "강남역 파스타집", judgeFirst: true } });
    expect(judged.headers["cache-control"]).toBe("no-store");
    expect(judged.json().firstRelevance).toBe("relevant");
    expect(requests).toHaveLength(1);
    const input = requests[0]!.user as Record<string, unknown>;
    expect(Object.keys(input).sort()).toEqual(["first", "query", "usedNear"]);
    expect(input.usedNear).toBe(false);
    expect(Object.keys(input.first as object).sort()).toEqual(["address", "category", "name"]);
    const first = judged.json().places.find((p: { phoneCheck: string }) => p.phoneCheck === "ok");
    expect(input.first).toEqual({ name: first.name, category: first.category, address: first.address });
  });

  it.each([
    ["relevant but not located", { relevant: true, located: false }, "not_relevant"],
    ["not relevant", { relevant: false, located: true }, "not_relevant"],
    ["a broken answer", { relevant: "yes" }, "unknown"],
  ])("%s", async (_name, answer, expected) => {
    fakeModel({ relevance: answer });
    const app = await appWith({ judge: true });
    const res = await app.inject({ method: "POST", url: "/v1/places/search", payload: { query: "치과", judgeFirst: true, near: { lat: 37.5, lng: 127 } } });
    expect(res.json().firstRelevance).toBe(expected);
  });

  it("is unknown when the model is slower than its budget", async () => {
    vi.stubGlobal(
      "fetch",
      vi.fn(
        (_url: unknown, init?: RequestInit) =>
          new Promise<Response>((_resolve, reject) => init!.signal!.addEventListener("abort", () => reject(init!.signal!.reason))),
      ),
    );
    const app = await appWith({ judge: true });
    const started = Date.now();
    const res = await app.inject({ method: "POST", url: "/v1/places/search", payload: { query: "치과", judgeFirst: true } });
    expect(res.json().firstRelevance).toBe("unknown");
    expect(Date.now() - started).toBeLessThan(4000);
  }, 8000);

  it("without a relevance route there is no field and no call", async () => {
    const { requests } = fakeModel({ relevance: { relevant: true, located: true } });
    const app = await appWith({ judge: false });
    const res = await app.inject({ method: "POST", url: "/v1/places/search", payload: { query: "치과", judgeFirst: true } });
    expect(res.statusCode).toBe(200);
    expect(res.json()).not.toHaveProperty("firstRelevance");
    expect(requests).toHaveLength(0);
  });
});

describe("contactQueries (SPEC-SCHED-001 AC-011, OD-6 (A))", () => {
  const TEXT = "엄마한테 내일 7시에 모닝콜 해 줘";
  const person = { targetName: "엄마", goal: "모닝콜", conditions: [], context: null, targetKind: "person" };
  it.each([
    ["(a) the model's names", { ...person, contactQueries: ["엄마", "어머니"] }, ["엄마", "어머니"]],
    [
      "(b) drops values with three digits or the number mark",
      { ...person, contactQueries: ["엄마", "010-1234-5678", "[전화번호]", "엄마123"] },
      ["엄마"],
    ],
    ["(c) a string is no model value: [targetName]", { ...person, contactQueries: "엄마" }, ["엄마"]],
    ["(d) none and no targetName: []", { ...person, targetName: null }, []],
    ["(e) business: always []", { ...person, targetKind: "business", contactQueries: ["치과"] }, []],
    ["(f) at most four", { ...person, contactQueries: ["엄마", "어머니", "모친", "어머님", "엄니"] }, ["엄마", "어머니", "모친", "어머님"]],
    ["too long values are dropped", { ...person, contactQueries: ["가".repeat(21), " "] }, ["엄마"]],
  ])("%s", async (_name, answer, expected) => {
    const { requests } = fakeModel({ intake: answer });
    const { calls } = service(aiBrain());
    const result = await calls.draftIntake("owner", TEXT, "ko");
    expect(result.contactQueries).toEqual(expected);
    // The server never receives or sends contacts: the request carries only these keys.
    expect(Object.keys(requests[0]!.user as object).sort()).toEqual(["language", "now", "request", "timezone"]);
  });

  it("(g) every provider failing: the rules path says unknown and []", async () => {
    fakeModel({});
    const { calls } = service(aiBrain());
    const result = await calls.draftIntake("owner", "단무지에게 전화해서 모닝콜 해 줘", "ko");
    expect(result).toMatchObject({ source: "heuristic", targetKind: "unknown", contactQueries: [] });
    expect(result.draft.targetName).toBe("단무지");
  });

  it("the intake prompt asks for contactQueries for persons only, never numbers", () => {
    expect(INTAKE_SYSTEM_PROMPT).toContain("contactQueries (0-4 strings)");
    expect(INTAKE_SYSTEM_PROMPT).toContain("never phone numbers");
  });

  it("the rules brain alone (no model) also returns []", async () => {
    const { calls } = service(new HeuristicBrain());
    expect((await calls.draftIntake("owner", "엄마한테 전화해 줘", "ko")).contactQueries).toEqual([]);
  });
});
