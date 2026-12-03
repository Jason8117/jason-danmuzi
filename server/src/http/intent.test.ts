import type { FastifyInstance } from "fastify";
import { afterEach, describe, expect, it, vi } from "vitest";
import { AiBrain } from "../brain/aiBrain.js";
import { HeuristicBrain } from "../brain/heuristicBrain.js";
import { ModelRouter } from "../brain/models/router.js";
import { taskRoute } from "../brain/models/routes.js";
import type { Completion, CompletionRequest, TextModel } from "../brain/models/types.js";
import type { CallBrain } from "../brain/types.js";
import { heuristicIntent } from "../domain/intent.js";
import { EventBus } from "../events/eventBus.js";
import type { CallProvider, CallSession } from "../providers/types.js";
import { CallService } from "../services/callService.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { buildApp } from "./app.js";

// SPEC-INTENT-001 M1: the intent fields of POST /v1/intake (REQ-001, 002, 017, 022, 023).

const FIXED = new Date("2026-12-03T05:05:00Z");

class FakeProvider implements CallProvider {
  readonly name = "simulated";
  async start(_session: CallSession): Promise<void> {}
  async hangup(): Promise<void> {}
}

/** A fake TextModel that answers every intake with `answer` and keeps each request's user text. */
class FakeModel implements TextModel {
  readonly provider = "openai" as const;
  readonly model = "fake";
  readonly users: string[] = [];
  constructor(private readonly answer: unknown | "fail") {}
  async completeJson(req: CompletionRequest): Promise<Completion<unknown>> {
    this.users.push(req.user);
    return this.answer === "fail" ? { ok: false, reason: "timeout" } : { ok: true, value: this.answer };
  }
}

const logs: unknown[] = [];
const logger = {
  info: (obj: unknown) => logs.push(obj),
  warn: (obj: unknown) => logs.push(obj),
  error: (obj: unknown) => logs.push(obj),
};

function aiBrain(model: TextModel) {
  const router = new ModelRouter({ intake: taskRoute("intake", [model]) }, logger);
  return new AiBrain(router, logger, { clock: () => FIXED });
}

let apps: FastifyInstance[] = [];
afterEach(async () => {
  vi.unstubAllGlobals();
  await Promise.all(apps.map((app) => app.close()));
  apps = [];
  logs.length = 0;
});

async function appWith(brain: CallBrain) {
  const store = new InMemoryTaskStore();
  const calls = new CallService(store, new EventBus(), brain, new FakeProvider(), {
    maxConcurrentCalls: 5,
    maxCallsPerDay: 50,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger,
    clock: () => FIXED,
  });
  const app = await buildApp({
    config: { API_TOKEN: undefined, CORS_ORIGINS: undefined, provider: "simulated", llm: "heuristic" },
    calls,
    bus: new EventBus(),
    logger: false,
  });
  apps.push(app);
  return { app, store };
}

const BASE = { targetName: null, goal: "치과 확인", conditions: [], context: null };

async function intake(app: FastifyInstance, payload: object) {
  const res = await app.inject({ method: "POST", url: "/v1/intake", payload });
  return { status: res.statusCode, body: res.json() as Record<string, unknown> };
}

describe("intake context (AC-001)", () => {
  it("a. keeps the newest 6 history items, cuts text at 300 and drops bad roles", async () => {
    const model = new FakeModel({ ...BASE, intent: "unclear", intentConfidence: 0.2 });
    const { app } = await appWith(aiBrain(model));
    const history = [
      { role: "user", text: "h0" },
      { role: "assistant", text: "h1" },
      { role: "system", text: "bad role" },
      { role: "user", text: "h3" },
      { role: "user", text: "x".repeat(400) },
      { role: "assistant", text: "h5" },
      { role: "user", text: "h6" },
    ];
    const { status } = await intake(app, { text: "치과 확인해줘", history });
    expect(status).toBe(200);
    const sent = JSON.parse(model.users[0]!) as { history: { role: string; text: string }[] };
    expect(sent.history.map((h) => h.text.slice(0, 3))).toEqual(["h1", "h3", "xxx", "h5", "h6"]);
    expect(sent.history.find((h) => h.text.startsWith("x"))!.text).toHaveLength(300);
    expect(sent.history.some((h) => h.role === "system")).toBe(false);
  });

  it("a. a history that is not a list is left out and the intake still answers", async () => {
    const model = new FakeModel({ ...BASE, intent: "unclear", intentConfidence: 0.2 });
    const { app } = await appWith(aiBrain(model));
    const { status, body } = await intake(app, { text: "치과 확인해줘", history: "oops", pending: 3, tasks: { a: 1 } });
    expect(status).toBe(200);
    expect(body.intent).toBe("unclear");
    const sent = JSON.parse(model.users[0]!) as Record<string, unknown>;
    expect(sent.history).toBeUndefined();
    expect(sent.pending).toBeUndefined();
    expect(sent.tasks).toBeUndefined();
  });

  it("b. numbers in history, pending and tasks never reach the model, and nothing is logged or stored", async () => {
    const model = new FakeModel({ ...BASE, intent: "unclear", intentConfidence: 0.2 });
    const { app, store } = await appWith(aiBrain(model));
    await intake(app, {
      text: "다시 해줘",
      history: [{ role: "user", text: "010-1234-5678로 걸어줘" }],
      pending: { card: "placeChoice", placeNames: ["OO치과 02-123-4567"], lookupCandidates: [] },
      tasks: [{ id: "t1", name: "엄마 010-2222-3333", kind: "person", status: "scheduled" }],
    });
    expect(model.users[0]).not.toMatch(/1234-5678|123-4567|2222-3333/);
    expect(model.users[0]).toContain("[전화번호]");
    expect(JSON.stringify(logs)).not.toMatch(/다시 해줘|걸어줘|OO치과|엄마/);
    expect(store.list()).toHaveLength(0);
  });
});

describe("intent fields (AC-002)", () => {
  it("a. returns the model's intent with intentSource llm, in one model call", async () => {
    const model = new FakeModel({ ...BASE, intent: "lookup", intentConfidence: 0.8, lookupQuery: "마곡역 라미네이트 치과" });
    const { app } = await appWith(aiBrain(model));
    const { body } = await intake(app, { text: "마곡역 치과에서 라미네이트 하는 데 알려줘" });
    expect(body).toMatchObject({ intent: "lookup", intentConfidence: 0.8, intentSource: "llm", lookupQuery: "마곡역 라미네이트 치과" });
    expect(model.users).toHaveLength(1);
    // the call draft fields stay, so [전화로 알아보기] needs no second intake
    expect(body.draft).toMatchObject({ goal: "치과 확인" });
  });

  it("a. an unknown intent or a bad confidence becomes unclear and 0", async () => {
    const { app } = await appWith(aiBrain(new FakeModel({ ...BASE, intent: "shopping", intentConfidence: 3 })));
    const { body } = await intake(app, { text: "아무거나" });
    expect(body).toMatchObject({ intent: "unclear", intentConfidence: 0, intentSource: "llm" });
  });

  it("a. a model without intent fields (old prompt) still answers, as unclear", async () => {
    const { app } = await appWith(aiBrain(new FakeModel(BASE)));
    const { body } = await intake(app, { text: "아무거나" });
    expect(body).toMatchObject({ intent: "unclear", intentConfidence: 0, clarify: null, lookupQuery: null, reminder: null });
  });

  it("b. drops a bad reminder schedule, an unknown taskId and an out-of-range candidateIndex", async () => {
    const reminderBad = new FakeModel({ ...BASE, intent: "reminder", intentConfidence: 0.9, reminder: { title: "분리수거", schedule: { freq: "weekly", time: "25:00" } } });
    let { app } = await appWith(aiBrain(reminderBad));
    expect((await intake(app, { text: "매주 분리수거 알려줘" })).body).toMatchObject({ intent: "reminder", reminder: null });

    const reminderOk = new FakeModel({
      ...BASE,
      intent: "reminder",
      intentConfidence: 0.9,
      reminder: { title: "분리수거", schedule: { freq: "weekly", time: "08:00", weekdays: [1] } },
    });
    ({ app } = await appWith(aiBrain(reminderOk)));
    expect((await intake(app, { text: "매주 월요일 8시 분리수거 알려줘" })).body.reminder).toMatchObject({
      title: "분리수거",
      schedule: { freq: "weekly", time: "08:00", weekdays: [1] },
    });

    const task = new FakeModel({ ...BASE, intent: "task_cancel", intentConfidence: 0.9, taskId: "nope" });
    ({ app } = await appWith(aiBrain(task)));
    const tasks = [{ id: "t1", name: "OO치과", kind: "business", status: "scheduled" }];
    expect((await intake(app, { text: "그 예약 취소해", tasks })).body).toMatchObject({ intent: "task_cancel", taskId: null });

    const taskOk = new FakeModel({ ...BASE, intent: "task_cancel", intentConfidence: 0.9, taskId: "t1" });
    ({ app } = await appWith(aiBrain(taskOk)));
    expect((await intake(app, { text: "그 예약 취소해", tasks })).body.taskId).toBe("t1");

    const pick = new FakeModel({ ...BASE, intent: "call", intentConfidence: 0.9, candidateIndex: 4 });
    ({ app } = await appWith(aiBrain(pick)));
    const pending = { card: "none", lookupCandidates: ["A치과", "B치과"] };
    expect((await intake(app, { text: "다섯 번째에 전화해", pending })).body.candidateIndex).toBeNull();

    const pickOk = new FakeModel({ ...BASE, intent: "call", intentConfidence: 0.9, candidateIndex: 0 });
    ({ app } = await appWith(aiBrain(pickOk)));
    expect((await intake(app, { text: "첫 번째 치과에 전화해 줘", pending })).body.candidateIndex).toBe(0);
  });

  it("b. keeps a card action only with a known kind; pick needs an index", async () => {
    let { app } = await appWith(aiBrain(new FakeModel({ ...BASE, intent: "card_action", intentConfidence: 0.9, cardAction: { kind: "start" } })));
    expect((await intake(app, { text: "그래 그걸로 해", pending: { card: "confirm" } })).body.cardAction).toEqual({ kind: "start" });
    ({ app } = await appWith(aiBrain(new FakeModel({ ...BASE, intent: "card_action", intentConfidence: 0.9, cardAction: { kind: "dial" } }))));
    expect((await intake(app, { text: "걸어버려", pending: { card: "confirm" } })).body.cardAction).toBeNull();
    ({ app } = await appWith(aiBrain(new FakeModel({ ...BASE, intent: "card_action", intentConfidence: 0.9, cardAction: { kind: "pick" } }))));
    expect((await intake(app, { text: "그거", pending: { card: "placeChoice" } })).body.cardAction).toBeNull();
    ({ app } = await appWith(aiBrain(new FakeModel({ ...BASE, intent: "card_action", intentConfidence: 0.9, cardAction: { kind: "pick", index: 1 } }))));
    expect((await intake(app, { text: "두 번째", pending: { card: "placeChoice" } })).body.cardAction).toEqual({ kind: "pick", index: 1 });
  });

  it("keeps a clarify question with at most 3 choices, and a short reply", async () => {
    const model = new FakeModel({
      ...BASE,
      intent: "unclear",
      intentConfidence: 0.4,
      clarify: { question: "전화로 알아볼까요?", choices: ["a", "b", "c", "d"] },
      reply: "무엇을 도와드릴까요?",
    });
    const { app } = await appWith(aiBrain(model));
    const { body } = await intake(app, { text: "치과" });
    expect(body.clarify).toEqual({ question: "전화로 알아볼까요?", choices: ["a", "b", "c"] });
    expect(body.reply).toBe("무엇을 도와드릴까요?");
  });
});

describe("person names never go to search (AC-017b)", () => {
  const tasks = [
    { id: "t1", name: "김민수", kind: "person", status: "scheduled" },
    { id: "t2", name: "OO치과", kind: "business", status: "scheduled" },
  ];
  // Sync audit 1 S1: the name is replaced by a placeholder (dropped with a reason only when nothing is left).
  it("replaces a person counterparty's name in the lookupQuery", async () => {
    const { app } = await appWith(aiBrain(new FakeModel({ ...BASE, intent: "lookup", intentConfidence: 0.9, lookupQuery: "김민수 생일 선물 추천" })));
    const { body } = await intake(app, { text: "그 사람 선물 알려줘", tasks });
    expect(body.lookupQuery).toBe("그분 생일 선물 추천");
    expect(body.lookupQueryDropped).toBeNull();
  });
  it("keeps a business name", async () => {
    const { app } = await appWith(aiBrain(new FakeModel({ ...BASE, intent: "lookup", intentConfidence: 0.9, lookupQuery: "OO치과 영업시간" })));
    expect((await intake(app, { text: "거기 몇 시까지 해?", tasks })).body.lookupQuery).toBe("OO치과 영업시간");
  });
  it("removes numbers from the lookupQuery and cuts it at 200", async () => {
    const { app } = await appWith(aiBrain(new FakeModel({ ...BASE, intent: "lookup", intentConfidence: 0.9, lookupQuery: `02-123-4567 ${"가".repeat(300)}` })));
    const query = (await intake(app, { text: "알려줘" })).body.lookupQuery as string;
    expect(query).not.toMatch(/123-4567/);
    expect(query.length).toBeLessThanOrEqual(200);
  });
});

describe("no AI key and AI failure (AC-022a)", () => {
  const rows: [string, "call" | "unclear"][] = [
    ["치과에 전화해서 예약해 줘", "call"],
    ["[전화번호]로 연락해 줘", "call"],
    ["엄마한테 전화 좀 걸어줘", "call"],
    ["마곡역 치과 확인해줘", "unclear"],
    ["전화는 아니고 마곡역 치과에서 라미네이트 전문 치과가 있는지 알려줘", "unclear"],
    ["치과 예약 좀", "unclear"],
    ["전화 좀 하지 마", "call"], // known limit: the card opens, nothing dials
  ];
  it.each(rows)("%s → %s", (text, intent) => {
    expect(heuristicIntent(text)).toEqual({ intent, intentConfidence: intent === "call" ? 0.7 : 0 });
  });

  it("the rules server answers with intentSource heuristic; the number path reads the original number", async () => {
    const { app } = await appWith(new HeuristicBrain());
    expect((await intake(app, { text: "010-1234-5678로 연락해 줘" })).body).toMatchObject({ intent: "call", intentConfidence: 0.7, intentSource: "heuristic" });
    expect((await intake(app, { text: "마곡역 치과 확인해줘" })).body).toMatchObject({ intent: "unclear", intentConfidence: 0, intentSource: "heuristic" });
  });

  it("a failing model falls back with intentSource fallback", async () => {
    const { app } = await appWith(aiBrain(new FakeModel("fail")));
    expect((await intake(app, { text: "마곡역 치과 확인해줘" })).body).toMatchObject({ intent: "unclear", intentSource: "fallback" });
  });
});

describe("/v1/config lists intent (AC-023)", () => {
  it("always on a new server", async () => {
    const { app } = await appWith(new HeuristicBrain());
    const config = (await app.inject({ method: "GET", url: "/v1/config" })).json() as { features: string[] };
    expect(config.features).toContain("intent");
    expect(config.features).not.toContain("lookup");
  });
});
