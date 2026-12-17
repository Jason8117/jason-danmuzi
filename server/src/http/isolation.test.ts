import { randomUUID } from "node:crypto";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { FastifyInstance } from "fastify";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { FakePlanner, plan, quietLog } from "../agent/__fixtures__/harness.js";
import { PRACTICE_ALLOWLIST } from "../agent/allowlist.js";
import { EvidenceStore } from "../agent/evidenceStore.js";
import { RunService } from "../agent/runService.js";
import { InMemoryRunStore } from "../agent/runStore.js";
import type { PublicRun } from "../agent/runView.js";
import type { Authenticator } from "../auth/authenticator.js";
import type { CallBrain } from "../brain/types.js";
import type { CallPlan } from "../domain/types.js";
import { EventBus } from "../events/eventBus.js";
import type { CallProvider, CallSession } from "../providers/types.js";
import { RoutineService } from "../routines/routineService.js";
import { InMemoryRoutineStore } from "../routines/routineStore.js";
import type { PublicRoutine } from "../routines/types.js";
import { CallService } from "../services/callService.js";
import { callStarterFor } from "../services/runCallStarter.js";
import { bridgeRunEvents } from "../services/runEvents.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { buildApp, type PublicTask } from "./app.js";

// SPEC-AUTH-001 AC-008, AC-009, AC-010, AC-011: two users on one server, through every /v1 route and the stream.

// Every route buildApp registers, as it registers it, so a new route cannot be left out of the table below (AC-008 c).
const registered = vi.hoisted(() => new Set<string>());
vi.mock("fastify", async (original) => {
  const actual = await original<typeof import("fastify")>();
  const create = (options?: object) => {
    const instance = actual.default(options);
    instance.addHook("onRoute", (route) => {
      for (const method of [route.method].flat()) if (method !== "HEAD" && method !== "OPTIONS") registered.add(`${method} ${route.url}`);
    });
    return instance;
  };
  return { ...actual, default: create, fastify: create };
});

type User = "A" | "B";
type Method = "GET" | "POST" | "DELETE";
const TOKENS: Record<string, User> = { "Bearer token-a": "A", "Bearer token-b": "B" };
const authenticator: Authenticator = {
  authenticate: async ({ headers }) => {
    const userId = TOKENS[String(headers.authorization)];
    return userId ? { tenantId: "first-party", appId: "kolbi-app", userId, scopes: [], via: "user-session" } : null;
  },
};
const headersOf = (user: User) => ({ authorization: user === "A" ? "Bearer token-a" : "Bearer token-b" });

const PLAN: CallPlan = { openingLine: "안녕하세요", steps: [], questionsToAsk: [], approvalPoints: [], fallback: "" };
const CALL = { targetName: "라 파스타", phoneNumber: "010-1234-5678", goal: "영업시간 문의", requesterName: "김민수" };
const ROUTINE = { title: "출석", schedule: { freq: "daily", time: "21:00" } };

class HeldProvider implements CallProvider {
  readonly name = "simulated" as const;
  readonly sessions = new Map<string, CallSession>();
  async start(session: CallSession): Promise<void> {
    this.sessions.set(session.taskId, session);
  }
  async hangup(): Promise<void> {}
}

let dir: string;
let app: FastifyInstance;
let calls: CallService;
let runs: RunService;
let evidence: EvidenceStore;
let provider: HeldProvider;
let planner: FakePlanner;
let toModel: string[];
/** Every JSON body and stream message that left the server in the test. */
let sent: string[];

beforeEach(async () => {
  registered.clear();
  dir = mkdtempSync(join(tmpdir(), "isolation-"));
  const bus = new EventBus();
  provider = new HeldProvider();
  toModel = [];
  sent = [];
  const brain: CallBrain = {
    name: "heuristic",
    createPlan: async () => PLAN,
    summarize: async () => ({ result: "success", summary: "요약", keyFacts: [], followUps: [] }),
    draftIntake: async (...args) => {
      toModel.push(JSON.stringify(args));
      return { targetName: "라 파스타", goal: "예약", conditions: [], context: null, source: "llm" };
    },
  };
  calls = new CallService(new InMemoryTaskStore(), bus, brain, provider, {
    maxConcurrentCalls: 10,
    maxCallsPerDay: 50,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 600_000,
    logger: quietLog,
  });
  planner = new FakePlanner([]);
  evidence = new EvidenceStore(dir);
  runs = new RunService({
    store: new InMemoryRunStore(),
    evidence,
    planner,
    calls: callStarterFor(calls, bus),
    realCalls: false,
    allowlist: PRACTICE_ALLOWLIST,
    requesterName: "김민수",
    logger: quietLog,
  });
  // The same bridge container.ts makes between run events and the bus.
  bridgeRunEvents(runs, bus);
  app = await buildApp({
    config: { API_TOKEN: undefined, CORS_ORIGINS: undefined, provider: "simulated", llm: "heuristic" },
    authenticator,
    calls,
    bus,
    runs,
    routines: new RoutineService(new InMemoryRoutineStore(), bus),
    logger: false,
  });
  await app.ready();
});
afterEach(async () => {
  // A run that is still working would write evidence into the folder while it is being removed.
  for (const user of ["A", "B"]) for (const run of runs.list(user)) await runs.settled(run.id);
  runs.stop();
  await app.close();
  rmSync(dir, { recursive: true, force: true });
});

async function as(user: User, method: Method, url: string, payload?: object, headers: Record<string, string> = {}) {
  const res = await app.inject({ method, url, headers: { ...headersOf(user), ...headers }, ...(payload && { payload }) });
  if (String(res.headers["content-type"]).includes("json")) sent.push(res.body);
  return res;
}

async function makeTask(user: User, extra: object = {}): Promise<PublicTask> {
  const res = await as(user, "POST", "/v1/tasks", { ...CALL, ...extra });
  expect(res.statusCode, res.body).toBe(201);
  const { id } = res.json<PublicTask>();
  await vi.waitFor(() => expect(calls.get(user, id).status).not.toBe("planning"));
  return (await as(user, "GET", `/v1/tasks/${id}`)).json<PublicTask>();
}

async function makeRun(user: User, steps: object[]): Promise<PublicRun> {
  planner.push({ steps });
  const res = await as(user, "POST", "/v1/runs", { text: "02-111-0000 라 파스타에 문의해 줘" });
  expect(res.statusCode, res.body).toBe(201);
  const { id } = res.json<PublicRun>();
  await runs.settled(id);
  return (await as(user, "GET", `/v1/runs/${id}`)).json<PublicRun>();
}

const makeRoutine = async (user: User) => (await as(user, "POST", "/v1/routines", ROUTINE)).json<PublicRoutine>();

async function connect(user: User): Promise<{ type: string; [key: string]: unknown }[]> {
  const messages: { type: string }[] = [];
  await app.injectWS("/v1/stream", { headers: headersOf(user) }, {
    onInit: (socket) =>
      socket.on("message", (data) => {
        sent.push(data.toString());
        messages.push(JSON.parse(data.toString()) as { type: string });
      }),
  });
  await vi.waitFor(() => expect(messages[0]?.type).toBe("snapshot"));
  return messages;
}

interface Target {
  /** The record's id in the path, so the same request can name a missing one. */
  id: string;
  url: string;
  body?: object;
}
const future = () => new Date(Date.now() + 3_600_000).toISOString();
const taskAt = (path = "", body?: object) => async (): Promise<Target> => {
  const { id } = await makeTask("A");
  return { id, url: `/v1/tasks/${id}${path}`, ...(body && { body }) };
};
const runAt = (path = "", body?: object) => async (): Promise<Target> => {
  const { id } = await makeRun("A", [plan.calendar(), plan.doc()]);
  return { id, url: `/v1/runs/${id}${path}`, ...(body && { body }) };
};
const routineAt = (path = "", body?: object) => async (): Promise<Target> => {
  const { id } = await makeRoutine("A");
  return { id, url: `/v1/routines/${id}${path}`, ...(body && { body }) };
};

/** design.md §4: a function makes A's record for a route with an id; a string says why the route has none. */
const TABLE: Record<string, (() => Promise<Target>) | string> = {
  "GET /v1/config": "server settings, no records",
  "GET /v1/auth/config": "the login mode, no records",
  "GET /v1/tasks": "list",
  "POST /v1/tasks": "makes the caller's record",
  "GET /v1/tasks/:id": taskAt(),
  "DELETE /v1/tasks/:id": async () => {
    const target = await taskAt()();
    await calls.cancel("A", target.id);
    return target;
  },
  "POST /v1/tasks/:id/approve-plan": taskAt("/approve-plan"),
  "POST /v1/tasks/:id/cancel": taskAt("/cancel"),
  "POST /v1/tasks/:id/reschedule": async () => {
    const { id } = await makeTask("A", { callAt: future() });
    return { id, url: `/v1/tasks/${id}/reschedule`, body: { callAt: future() } };
  },
  "POST /v1/tasks/:id/approvals/:approvalId": taskAt(`/approvals/${randomUUID()}`, { decision: "approve" }),
  "POST /v1/tasks/:id/guidance": taskAt("/guidance", { text: "주차도 물어봐" }),
  "POST /v1/intake": "reads the caller's history (AC-010 c below)",
  "POST /v1/lookup": "no records; limits only",
  "POST /v1/attachments/read": "no records; limits only",
  "POST /v1/mail/read": "no records; limits only",
  "POST /v1/places/search": "no records; limits only",
  "GET /v1/routines": "list",
  "POST /v1/routines": "makes the caller's record",
  "POST /v1/routines/:id": routineAt("", { title: "바꿈" }),
  "POST /v1/routines/:id/pause": routineAt("/pause"),
  "POST /v1/routines/:id/resume": routineAt("/resume"),
  "DELETE /v1/routines/:id": routineAt(),
  "GET /v1/runs": "list",
  "POST /v1/runs": "makes the caller's record",
  "GET /v1/runs/:id": runAt(),
  "DELETE /v1/runs/:id": runAt(),
  "POST /v1/runs/:id/approve-plan": runAt("/approve-plan", { version: 1 }),
  "POST /v1/runs/:id/cancel": runAt("/cancel"),
  "POST /v1/runs/:id/handoff-done": runAt("/handoff-done"),
  "POST /v1/runs/:id/steps/:stepId/confirm": async () => {
    const { id, steps } = await makeRun("A", [plan.calendar(), plan.doc()]);
    return { id, url: `/v1/runs/${id}/steps/${steps[0]!.id}/confirm`, body: { confirmId: randomUUID(), decision: "approve", via: "button" } };
  },
  "GET /v1/runs/:id/evidence/:evidenceId": async () => {
    const { id, steps } = await makeRun("A", [plan.search()]);
    return { id, url: `/v1/runs/${id}/evidence/${steps[0]!.evidence[0]!.id}` };
  },
  "GET /v1/stream": "snapshot and events (AC-009 below)",
};
const withId = Object.entries(TABLE).flatMap(([route, make]) => (typeof make === "string" ? [] : [[route, make] as const]));

const everythingOf = async (user: User) =>
  Promise.all(["/v1/tasks", "/v1/runs", "/v1/routines"].map(async (url) => (await as(user, "GET", url)).json<unknown>()));

describe("every /v1 route is in the isolation table (AC-008 c)", () => {
  it("the table and the registered routes are the same", () => {
    expect([...registered].filter((route) => route.includes("/v1/")).sort()).toEqual(Object.keys(TABLE).sort());
    for (const [route, entry] of Object.entries(TABLE)) expect(typeof entry === "function", route).toBe(route.includes(":id"));
  });
});

describe("another user's record is a missing record (AC-008 a)", () => {
  it.each(withId)("%s", async (route, make) => {
    const method = route.split(" ")[0] as Method;
    const { id, url, body } = await make();
    const before = await everythingOf("A");
    const read = vi.spyOn(evidence, "read");

    const theirs = await as("B", method, url, body);
    const missing = await as("B", method, url.replace(id, randomUUID()), body);
    expect(theirs.statusCode).toBe(404);
    expect(theirs.body).toBe(missing.body);
    expect(missing.statusCode).toBe(404);
    expect(read).not.toHaveBeenCalled();
    expect(await everythingOf("A")).toEqual(before);

    // The same request is not a 404 for its owner, so the refusal above came from the owner check.
    expect((await as("A", method, url, body)).statusCode).not.toBe(404);
    for (const text of sent) expect(text).not.toContain("userId");
  });
});

describe("lists, snapshots and events", () => {
  it("lists hold the caller's records only, however many others have (AC-008 b)", async () => {
    const mine = await makeRun("B", [plan.calendar(), plan.doc()]);
    for (let i = 0; i < 60; i++) await runs.create("A", { text: "정리해 줘" });
    const task = await makeTask("B");
    await makeTask("A");
    const routine = await makeRoutine("B");
    await makeRoutine("A");
    const [tasks, runList, routines] = (await everythingOf("B")) as [{ tasks: PublicTask[] }, { runs: PublicRun[] }, { routines: PublicRoutine[] }];
    expect(tasks.tasks.map((t) => t.id)).toEqual([task.id]);
    expect(runList.runs.map((r) => r.id)).toEqual([mine.id]);
    expect(routines.routines.map((r) => r.id)).toEqual([routine.id]);
  });

  it("the snapshot and every later event are the caller's (AC-009 a, b, c)", async () => {
    const old = await makeTask("A");
    const oldRun = await makeRun("A", [plan.calendar(), plan.doc()]);
    const a = await connect("A");
    const b = await connect("B");
    expect(a[0]).toMatchObject({ tasks: [{ id: old.id }], runs: [{ id: oldRun.id }] });
    expect(b).toEqual([{ type: "snapshot", tasks: [], runs: [] }]);

    const task = await makeTask("A");
    await as("A", "POST", `/v1/tasks/${task.id}/approve-plan`);
    const session = provider.sessions.get(task.id)!;
    session.markRinging();
    session.markConnected();
    session.appendTranscript("callee", "여보세요");
    session.end();
    await vi.waitFor(() => expect(calls.get("A", task.id).status).toBe("completed"));
    await as("A", "DELETE", `/v1/tasks/${task.id}`);
    const run = await makeRun("A", [plan.calendar(), plan.doc()]);
    await as("A", "DELETE", `/v1/runs/${run.id}`);
    const routine = await makeRoutine("A");
    for (const [path, body] of [["", { title: "바꿈" }], ["/pause"], ["/resume"]] as const) {
      expect((await as("A", "POST", `/v1/routines/${routine.id}${path}`, body)).statusCode).toBe(200);
    }
    await as("A", "DELETE", `/v1/routines/${routine.id}`);

    await vi.waitFor(() => expect(a.at(-1)).toEqual({ type: "routine.deleted", routineId: routine.id }));
    const types = new Set(a.map((message) => message.type));
    expect(types).toEqual(new Set(["snapshot", "task.updated", "task.deleted", "run.updated", "run.deleted", "routine.updated", "routine.deleted"]));
    expect(a.some((m) => m.type === "task.updated" && (m.task as PublicTask).status === "in_progress")).toBe(true);

    // B's own event arrives, so the silence above was the filter and not a dead connection.
    const own = await makeRoutine("B");
    await vi.waitFor(() => expect(b.at(-1)).toMatchObject({ type: "routine.updated", routine: { id: own.id } }));
    expect(b).toHaveLength(2);
    for (const text of sent) expect(text).not.toContain("userId");
  });

  it("routine responses and routine.updated never carry the owner (AC-008 d)", async () => {
    const stream = await connect("A");
    const made = await makeRoutine("A");
    const answers: [string, object][] = [["make", made]];
    answers.push(["list", (await as("A", "GET", "/v1/routines")).json<{ routines: object[] }>().routines[0]!]);
    for (const [name, path, body] of [["change", "", { title: "바꿈" }], ["pause", "/pause"], ["resume", "/resume"]] as const) {
      answers.push([name, (await as("A", "POST", `/v1/routines/${made.id}${path}`, body)).json<object>()]);
    }
    await vi.waitFor(() => expect(stream.filter((m) => m.type === "routine.updated")).toHaveLength(4));
    for (const message of stream.slice(1)) answers.push(["routine.updated", message.routine as object]);
    for (const [name, routine] of answers) {
      expect(Object.keys(routine), name).toContain("title");
      expect(Object.keys(routine), name).not.toContain("userId");
    }
  });
});

describe("idempotency and history (AC-010)", () => {
  it("the same key and body make one task and one run for each user; a replay stays with its user (a, b)", async () => {
    planner.push({ steps: [plan.calendar(), plan.doc()] }, { steps: [plan.calendar(), plan.doc()] });
    for (const [url, body, reused] of [
      ["/v1/tasks", CALL, 422],
      ["/v1/runs", { text: "정리해 줘" }, 409],
    ] as const) {
      const key = { "idempotency-key": "same-key" };
      const a = await as("A", "POST", url, body, key);
      const b = await as("B", "POST", url, body, key);
      expect([a.statusCode, b.statusCode]).toEqual([201, 201]);
      expect(b.json<{ id: string }>().id).not.toBe(a.json<{ id: string }>().id);
      const again = await as("A", "POST", url, body, key);
      expect([again.statusCode, again.headers["idempotent-replayed"]]).toEqual([200, "true"]);
      expect(again.json<{ id: string }>().id).toBe(a.json<{ id: string }>().id);
      const other = await as("A", "POST", url, url === "/v1/tasks" ? { ...CALL, goal: "다른 일" } : { text: "다른 일" }, key);
      expect([other.statusCode, other.json<{ error: string }>().error]).toEqual([reused, "idempotency_key_reused"]);
    }
  });

  it("a shop only A called gives B neither number nor name, in the draft or the model's input (c)", async () => {
    const task = await makeTask("A");
    await as("A", "POST", `/v1/tasks/${task.id}/approve-plan`);
    const session = provider.sessions.get(task.id)!;
    session.markConnected();
    session.appendTranscript("callee", "네, 라 파스타입니다.");
    session.end();
    await vi.waitFor(() => expect(calls.get("A", task.id).status).toBe("completed"));

    const text = { text: "라 파스타에 전화해 줘" };
    const mine = (await as("A", "POST", "/v1/intake", text)).json<{ draft: { phoneNumber: string | null }; phoneSource: string | null }>();
    expect([mine.draft.phoneNumber, mine.phoneSource]).toEqual(["+821012345678", "history"]);
    toModel.length = 0;
    const theirs = await as("B", "POST", "/v1/intake", text);
    expect(theirs.json<{ phoneSource: string | null }>().phoneSource).toBeNull();
    expect(theirs.body).not.toContain("12345678");
    // The model sees what B typed and nothing of A's: the number and what was said on the call are absent.
    expect(toModel).toHaveLength(1);
    expect(toModel[0]).toContain("라 파스타에 전화해 줘");
    expect(toModel[0]).not.toMatch(/1234|5678|입니다/);

    // A name that only A's calls know is not offered either.
    const vague = await as("B", "POST", "/v1/intake", { text: "010-1234-5678로 전화해 줘" });
    expect(vague.json<{ phoneSource: string | null }>().phoneSource).toBe("text");
    expect(toModel.at(-1)).not.toContain("라 파스타");
  });
});

describe("a call made by a run (AC-008 f, AC-011 b)", () => {
  it("is the run's user's task, and another user's calls do not move the run", async () => {
    const run = await makeRun("A", [plan.phone({ numberSource: "request", numberRef: "request:1" })]);
    expect((await as("A", "POST", `/v1/runs/${run.id}/approve-plan`, { version: run.planVersion })).statusCode).toBe(200);
    await vi.waitFor(() => expect(provider.sessions.size).toBe(1));
    const [made] = calls.list("A");
    expect(made).toMatchObject({ userId: "A", status: "dialing" });
    expect(calls.list("B")).toEqual([]);

    const version = runs.get("A", run.id).version;
    const other = await makeTask("B");
    await as("B", "POST", `/v1/tasks/${other.id}/cancel`);
    await as("B", "DELETE", `/v1/tasks/${other.id}`);
    expect(runs.get("A", run.id)).toMatchObject({ version, status: "running" });

    const session = provider.sessions.get(made!.id)!;
    session.markConnected();
    session.appendTranscript("callee", "10시까지 해요");
    session.end();
    await vi.waitFor(() => expect(runs.get("A", run.id).status).toBe("completed"));
  });
});

describe("a request without a principal", () => {
  it("is 401 on every /v1 route before anything is read", async () => {
    for (const route of Object.keys(TABLE)) {
      const [method, path] = route.split(" ") as [Method, string];
      const res = await app.inject({ method, url: path.replace(/:\w+/g, randomUUID()), headers: { authorization: "Bearer nobody" } });
      // The one public route of a static server (REQ-001). Written out, so a route made public by mistake fails here.
      if (route === "GET /v1/auth/config") expect([res.statusCode, res.body]).toEqual([200, '{"mode":"static"}']);
      else expect(res.statusCode, route).toBe(401);
    }
  });
});
