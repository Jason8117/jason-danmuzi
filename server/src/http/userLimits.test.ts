import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, describe, expect, it, vi } from "vitest";
import type { FastifyInstance } from "fastify";
import { FakePlanner, plan, quietLog } from "../agent/__fixtures__/harness.js";
import { PRACTICE_ALLOWLIST } from "../agent/allowlist.js";
import { EvidenceStore } from "../agent/evidenceStore.js";
import { RunService } from "../agent/runService.js";
import { InMemoryRunStore } from "../agent/runStore.js";
import type { PublicRun } from "../agent/runView.js";
import { LookupService } from "../brain/models/lookupService.js";
import { MailReadService } from "../brain/models/mailReadService.js";
import { VisionService } from "../brain/models/visionService.js";
import type { CallBrain } from "../brain/types.js";
import type { CallPlan } from "../domain/types.js";
import { DEFAULT_USER_LIMITS, MemoryUserQuota, type UserLimits } from "../domain/userQuota.js";
import { EventBus } from "../events/eventBus.js";
import type { PlaceSearch } from "../places/placeSearch.js";
import type { CallProvider, CallSession } from "../providers/types.js";
import { CallService } from "../services/callService.js";
import { callStarterFor } from "../services/runCallStarter.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { buildApp, type PublicTask } from "./app.js";

// SPEC-AUTH-001 REQ-012, design.md §5 (AC-012 a, b, d, e, f, g): limits of one user beside the server-wide ones.

const PLAN: CallPlan = { openingLine: "안녕하세요", steps: [], questionsToAsk: [], approvalPoints: [], fallback: "" };
const CALL = { targetName: "라 파스타", phoneNumber: "010-1234-5678", goal: "영업시간 문의", requesterName: "김민수" };
const LOOKUP = { query: "근처 치과", kind: "lookup" };
const PNG = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==";
const ATTACHMENT = { items: [{ kind: "image", mime: "image/png", data: PNG }] };
const MAIL = {
  request: "예약 시간이 언제야?",
  language: "ko",
  messages: [{ account: "gmail", from: "가게", subject: "예약", received: "2026-12-01T01:00:00Z", body: "7시 예약입니다." }],
};

class HeldProvider implements CallProvider {
  readonly name = "simulated" as const;
  readonly sessions = new Map<string, CallSession>();
  async start(session: CallSession): Promise<void> {
    this.sessions.set(session.taskId, session);
  }
  async hangup(): Promise<void> {}
}

const cleanups: (() => Promise<void>)[] = [];
afterEach(async () => {
  for (const cleanup of cleanups.splice(0)) await cleanup();
});

interface Options {
  /** Absent: the static server of today. */
  limits?: Partial<Omit<UserLimits, "perDay">> & { perDay?: Partial<UserLimits["perDay"]> };
  total?: { calls?: number; concurrent?: number; daily?: number };
}

async function setup({ limits, total = {} }: Options) {
  const clock = { now: new Date("2026-12-02T03:00:00.000Z") };
  const quota = limits && new MemoryUserQuota({ ...DEFAULT_USER_LIMITS, ...limits, perDay: { ...DEFAULT_USER_LIMITS.perDay, ...limits.perDay } }, () => clock.now);
  const bus = new EventBus();
  const provider = new HeldProvider();
  const used = { plan: 0, intake: 0, search: 0, vision: 0, mail: 0, places: 0 };
  const brain: CallBrain = {
    name: "heuristic",
    createPlan: async () => {
      used.plan++;
      return PLAN;
    },
    summarize: async () => ({ result: "success", summary: "요약", keyFacts: [], followUps: [] }),
    draftIntake: async () => {
      used.intake++;
      return { targetName: "라 파스타", goal: "예약", conditions: [], context: null, source: "llm" };
    },
  };
  const calls = new CallService(new InMemoryTaskStore(), bus, brain, provider, {
    maxConcurrentCalls: total.concurrent ?? 10,
    maxCallsPerDay: total.calls ?? 100,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger: quietLog,
    clock: () => clock.now,
    quota,
  });
  const places: PlaceSearch = {
    source: "simulated",
    search: async () => {
      used.places++;
      return { source: "simulated", places: [] };
    },
  };
  const planner = new FakePlanner([]);
  const dir = mkdtempSync(join(tmpdir(), "user-limits-"));
  const runs = new RunService({
    store: new InMemoryRunStore(),
    evidence: new EvidenceStore(dir),
    planner,
    calls: callStarterFor(calls, bus),
    places,
    realCalls: false,
    allowlist: PRACTICE_ALLOWLIST,
    requesterName: "김민수",
    logger: quietLog,
    quota,
  });
  const dailyLimit = total.daily ?? 100;
  const log = quietLog as never;
  const lookup = new LookupService(
    [
      {
        search: {
          provider: "openai",
          model: "fake",
          search: async () => {
            used.search++;
            return { ok: true, text: "치과", citations: [], searchCount: 1 };
          },
        },
        organize: { provider: "openai", model: "fake", completeJson: async () => ({ ok: false, reason: "timeout" }) },
      },
    ] as never,
    { dailyLimit, log },
  );
  const vision = new VisionService([{ provider: "openai", model: "fake", readJson: async () => (used.vision++, { ok: true, value: { items: [], combined: "전단지", notice: null } }) }] as never, { dailyLimit, log });
  const mailReader = new MailReadService(
    [{ provider: "openai", model: "fake", completeJson: async () => (used.mail++, { ok: true, value: { answer: "7시", items: [], notice: null } }) }] as never,
    { dailyLimit, log },
  );
  const app: FastifyInstance = await buildApp({
    config: { API_TOKEN: undefined, CORS_ORIGINS: undefined, provider: "simulated", llm: "heuristic" },
    authenticator: {
      authenticate: async ({ headers }) => ({ tenantId: "first-party", appId: "kolbi-app", userId: String(headers["x-user"]), scopes: [], via: "user-session" }),
    },
    calls,
    bus,
    runs,
    places,
    lookup,
    vision,
    mailReader,
    quota,
    logger: false,
  });
  cleanups.push(async () => {
    for (const user of ["A", "B"]) for (const run of runs.list(user)) await runs.settled(run.id);
    runs.stop();
    await app.close();
    rmSync(dir, { recursive: true, force: true });
  });
  const post = async (user: string, url: string, payload: object = {}, headers: Record<string, string> = {}) => {
    const res = await app.inject({ method: "POST", url, headers: { "x-user": user, ...headers }, payload });
    return { status: res.statusCode, error: res.json<{ error?: string }>().error, body: res.json<Record<string, unknown>>() };
  };
  const ready = async (user: string) => {
    const made = await post(user, "/v1/tasks", CALL);
    expect(made.status, JSON.stringify(made.body)).toBe(201);
    const id = (made.body as unknown as PublicTask).id;
    await vi.waitFor(() => expect(calls.get(user, id).status).toBe("awaiting_approval"));
    return id;
  };
  const start = async (user: string) => {
    const id = await ready(user);
    return { id, ...(await post(user, `/v1/tasks/${id}/approve-plan`)) };
  };
  const hangUp = async (user: string, id: string) => {
    provider.sessions.get(id)!.end();
    await vi.waitFor(() => expect(["failed", "completed"]).toContain(calls.get(user, id).status));
  };
  return { post, ready, start, hangUp, calls, runs, planner, provider, used, clock };
}

const limited = (code: string) => ({ status: 429, error: code });

describe("calls of one user", () => {
  it("a day's calls of A stop A, not B, until Seoul midnight; deleting the calls gives nothing back (a)", async () => {
    const s = await setup({ limits: { perDay: { calls: 2 } } });
    for (let i = 0; i < 2; i++) {
      const call = await s.start("A");
      expect(call.status).toBe(200);
      await s.hangUp("A", call.id);
      s.calls.delete("A", call.id);
    }
    expect(await s.start("A")).toMatchObject(limited("daily_limit"));
    expect((await s.start("B")).status).toBe(200);
    s.clock.now = new Date("2026-12-02T15:00:01.000Z");
    expect((await s.start("A")).status).toBe(200);
  });

  it("a second call during a call is 429 for A only (f)", async () => {
    const s = await setup({ limits: {} });
    const first = await s.start("A");
    expect(first.status).toBe(200);
    expect(await s.start("A")).toMatchObject(limited("too_many_active_calls"));
    expect((await s.start("B")).status).toBe(200);
    await s.hangUp("A", first.id);
    expect((await s.start("A")).status).toBe(200);
  });

  it("two approvals at once share no seat and no last call (e)", async () => {
    const s = await setup({ limits: { concurrentCalls: 5, perDay: { calls: 1 } } });
    const ids = [await s.ready("A"), await s.ready("A")];
    const answers = await Promise.all(ids.map((id) => s.post("A", `/v1/tasks/${id}/approve-plan`)));
    expect(answers.map((a) => a.status).sort()).toEqual([200, 429]);
  });

  it("the sixth schedule is 429 for A only (f)", async () => {
    const s = await setup({ limits: {} });
    const body = { ...CALL, callAt: "2026-12-02T14:00:00+09:00" };
    for (let i = 0; i < 5; i++) expect((await s.post("A", "/v1/tasks", body)).status).toBe(201);
    expect(await s.post("A", "/v1/tasks", body)).toMatchObject(limited("too_many_scheduled"));
    expect((await s.post("B", "/v1/tasks", body)).status).toBe(201);
  });

  it("a due schedule waits for A's own call, and fails on A's daily limit (design §5)", async () => {
    const s = await setup({ limits: { perDay: { calls: 1 } } });
    const at = { callAt: "2026-12-02T13:00:00+09:00" };
    const a = s.calls.create("A", { ...CALL, language: "ko" }, at);
    const b = s.calls.create("B", { ...CALL, language: "ko" }, at);
    const live = await s.start("A");
    s.clock.now = new Date("2026-12-02T04:00:01.000Z");
    expect(s.calls.fireScheduled(a.id)).toMatchObject({ event: "deferred_concurrency" });
    expect(s.calls.fireScheduled(b.id)).toMatchObject({ event: "fire" });
    await s.hangUp("A", live.id);
    expect(s.calls.fireScheduled(a.id)).toMatchObject({ event: "blocked", code: "daily_limit" });
    expect(s.calls.get("A", a.id)).toMatchObject({ status: "failed", failureCode: "schedule_blocked" });
  });

  it("a fired schedule holds its user's seat until it dials", async () => {
    const s = await setup({ limits: {} });
    const waiting = await s.ready("A");
    const other = await s.ready("B");
    const a = s.calls.create("A", { ...CALL, language: "ko" }, { callAt: "2026-12-02T13:00:00+09:00" });
    s.clock.now = new Date("2026-12-02T04:00:01.000Z");
    expect(s.calls.fireScheduled(a.id)).toMatchObject({ event: "fire" });
    // Both in the same tick as the fire: after any await A's schedule has dialed and no longer holds a waiting seat.
    const [mine, theirs] = await Promise.allSettled([s.calls.approvePlan("A", waiting), s.calls.approvePlan("B", other)]);
    expect(mine).toMatchObject({ status: "rejected", reason: { statusCode: 429, code: "too_many_active_calls" } });
    expect(theirs).toMatchObject({ status: "fulfilled", value: { status: "dialing" } });
    await vi.waitFor(() => expect(s.calls.get("A", a.id).status).toBe("dialing"));
  });
});

describe("the server-wide limits (b)", () => {
  it("with user limits they answer service_busy, and cost the user nothing", async () => {
    const s = await setup({ limits: { perDay: { calls: 1 } }, total: { concurrent: 1 } });
    const b = await s.start("B");
    expect(b.status).toBe(200);
    const a = await s.start("A");
    expect(a).toMatchObject(limited("service_busy"));
    await s.hangUp("B", b.id);
    expect((await s.post("A", `/v1/tasks/${a.id}/approve-plan`)).status).toBe(200);

    const daily = await setup({ limits: {}, total: { calls: 1 } });
    expect((await daily.start("B")).status).toBe(200);
    expect(await daily.start("A")).toMatchObject(limited("service_busy"));
  });

  it("a due schedule fails with service_busy on the server's daily limit and waits on its concurrency", async () => {
    const s = await setup({ limits: {}, total: { calls: 1, concurrent: 1 } });
    const a = s.calls.create("A", { ...CALL, language: "ko" }, { callAt: "2026-12-02T13:00:00+09:00" });
    const b = await s.start("B");
    s.clock.now = new Date("2026-12-02T04:00:01.000Z");
    expect(s.calls.fireScheduled(a.id)).toMatchObject({ event: "deferred_concurrency" });
    await s.hangUp("B", b.id);
    expect(s.calls.fireScheduled(a.id)).toMatchObject({ event: "blocked", code: "service_busy" });
    expect(s.calls.get("A", a.id).error).toBe("지금 전화가 몰려 정한 시각에 걸지 못했어요");
  });

  it("the server's daily calls are counted as they start, so deleting them frees nothing (plan §F.2)", async () => {
    const s = await setup({ limits: {}, total: { calls: 1 } });
    const b = await s.start("B");
    await s.hangUp("B", b.id);
    s.calls.delete("B", b.id);
    expect(await s.start("A")).toMatchObject(limited("service_busy"));
  });

  it("the server's pending schedules answer service_busy", async () => {
    const s = await setup({ limits: { pendingScheduled: 50 } });
    const body = { ...CALL, callAt: "2026-12-02T14:00:00+09:00" };
    for (let i = 0; i < 20; i++) expect((await s.post("B", "/v1/tasks", body)).status).toBe(201);
    expect(await s.post("A", "/v1/tasks", body)).toMatchObject(limited("service_busy"));
  });

  it.each([
    ["/v1/lookup", LOOKUP, "search"],
    ["/v1/attachments/read", ATTACHMENT, "vision"],
    ["/v1/mail/read", MAIL, "mail"],
  ] as const)("%s says the limit is the service's", async (url, body, model) => {
    const s = await setup({ limits: {}, total: { daily: 1 } });
    const first = await s.post("B", url, body);
    expect(first.body).toMatchObject({ limitReached: false });
    expect(first.body).not.toHaveProperty("limitScope");
    expect(await s.post("A", url, body)).toMatchObject({ status: 200, body: { limitReached: true, limitScope: "service" } });
    expect(s.used[model]).toBe(1);
  });

  it("a static server answers as before: daily_limit, and no limitScope", async () => {
    const s = await setup({ total: { calls: 1, daily: 1 } });
    expect((await s.start("owner")).status).toBe(200);
    expect(await s.start("owner")).toMatchObject(limited("daily_limit"));
    await s.post("owner", "/v1/lookup", LOOKUP);
    const second = await s.post("owner", "/v1/lookup", LOOKUP);
    expect(second.body).toMatchObject({ limitReached: true });
    expect(second.body).not.toHaveProperty("limitScope");
  });
});

describe("each daily limit of one user stops the work before any model or search (d, e)", () => {
  it.each([
    ["task_create", "/v1/tasks", CALL, "plan"],
    ["intake", "/v1/intake", { text: "라 파스타에 전화해 줘" }, "intake"],
    ["place_search", "/v1/places/search", { query: "치과" }, "places"],
  ] as const)("%s is 429 daily_limit", async (kind, url, body, work) => {
    const s = await setup({ limits: { perDay: { [kind]: 1 } } });
    const answers = await Promise.all([s.post("A", url, body), s.post("A", url, body)]);
    expect(answers.map((a) => a.error).sort()).toEqual(["daily_limit", undefined]);
    expect(answers.find((a) => a.error)?.status).toBe(429);
    expect(s.used[work]).toBe(1);
    expect((await s.post("B", url, body)).error).toBeUndefined();
  });

  it("run_create is 429 daily_limit and plans nothing", async () => {
    const s = await setup({ limits: { perDay: { run_create: 1 } } });
    s.planner.push({ steps: [plan.calendar(), plan.doc()] }, { steps: [plan.calendar(), plan.doc()] });
    const answers = await Promise.all([s.post("A", "/v1/runs", { text: "정리해 줘" }), s.post("A", "/v1/runs", { text: "정리해 줘" })]);
    expect(answers.map((a) => a.error).sort()).toEqual(["daily_limit", undefined]);
    expect(s.planner.planCalls).toHaveLength(1);
    expect(s.runs.list("A")).toHaveLength(1);
    expect((await s.post("B", "/v1/runs", { text: "정리해 줘" })).status).toBe(201);
  });

  it.each([
    ["lookup", "/v1/lookup", LOOKUP, "search"],
    ["attachment", "/v1/attachments/read", ATTACHMENT, "vision"],
    ["mail", "/v1/mail/read", MAIL, "mail"],
  ] as const)("%s is 200 limitReached, as today", async (kind, url, body, work) => {
    const s = await setup({ limits: { perDay: { [kind]: 1 } } });
    const answers = await Promise.all([s.post("A", url, body), s.post("A", url, body)]);
    expect(answers.map((a) => [a.status, a.body.limitReached])).toEqual([
      [200, false],
      [200, true],
    ]);
    expect(answers[1]!.body).not.toHaveProperty("limitScope");
    expect(s.used[work]).toBe(1);
    expect((await s.post("B", url, body)).body.limitReached).toBe(false);
  });

  it("a server that is shutting down says so before it counts or limits an intake", async () => {
    const s = await setup({ limits: { perDay: { intake: 1 } } });
    const body = { text: "라 파스타에 전화해 줘" };
    expect((await s.post("A", "/v1/intake", body)).status).toBe(200);
    s.calls.beginShutdown();
    expect(await s.post("A", "/v1/intake", body)).toMatchObject({ status: 503, error: "shutting_down" });
  });

  it("a replay and a refused request cost nothing", async () => {
    const s = await setup({ limits: { perDay: { task_create: 2, run_create: 2, lookup: 1 } } });
    const key = { "idempotency-key": "k" };
    expect((await s.post("A", "/v1/tasks", { ...CALL, phoneNumber: "112" })).status).toBe(400);
    for (const status of [201, 200, 200]) expect((await s.post("A", "/v1/tasks", CALL, key)).status).toBe(status);
    expect((await s.post("A", "/v1/tasks", CALL)).status).toBe(201);
    for (const status of [201, 200, 200]) expect((await s.post("A", "/v1/runs", { text: "x" }, key)).status).toBe(status);
    expect((await s.post("A", "/v1/runs", { text: "x" })).status).toBe(201);
    expect((await s.post("A", "/v1/lookup", {})).status).toBe(400);
    expect((await s.post("A", "/v1/lookup", LOOKUP)).body.limitReached).toBe(false);
  });
});

describe("a place search inside a run (g)", () => {
  it("counts on the run's user; past the limit nothing is searched and the step says why", async () => {
    const s = await setup({ limits: { perDay: { place_search: 1 } } });
    expect((await s.post("A", "/v1/places/search", { query: "치과" })).status).toBe(200);
    const attempt = async (user: string) => {
      s.planner.push({ steps: [plan.phone({ numberSource: "place", placeQuery: "강남 라 파스타" })] });
      const made = (await s.post(user, "/v1/runs", { text: "강남 라 파스타에 문의해 줘" })).body as unknown as PublicRun;
      await s.runs.settled(made.id);
      if (s.runs.get(user, made.id).status === "awaiting_plan_approval") s.runs.approvePlan(user, made.id, 1);
      await s.runs.settled(made.id);
      return s.runs.get(user, made.id);
    };
    const stopped = await attempt("A");
    expect(stopped).toMatchObject({ status: "failed", failureCode: "no_number" });
    expect(stopped.steps[0]!.output?.summary).toBe("오늘 쓸 수 있는 장소 검색 횟수를 모두 썼어요.");
    expect(stopped.records.some((r) => r.text.includes("장소 검색 횟수"))).toBe(true);
    expect(s.used.places).toBe(1);
    expect((await attempt("B")).steps[0]!.output).toBeUndefined();
    expect(s.used.places).toBe(2);
  });
});
