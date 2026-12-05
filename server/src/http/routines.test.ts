import { Writable } from "node:stream";
import type { FastifyInstance } from "fastify";
import { afterEach, describe, expect, it, vi } from "vitest";
import { HeuristicBrain } from "../brain/heuristicBrain.js";
import type { CallTask } from "../domain/types.js";
import { EventBus } from "../events/eventBus.js";
import { SimulatedCallProvider } from "../providers/simulatedProvider.js";
import { InMemoryRoutineStore, type RoutineStore } from "../routines/routineStore.js";
import { RoutineService } from "../routines/routineService.js";
import type { Routine } from "../routines/types.js";
import { CallService } from "../services/callService.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { type AppDeps, buildApp } from "./app.js";

const TOKEN = "test-token";
const auth = { authorization: `Bearer ${TOKEN}` };
const MISSING = "11111111-1111-4111-8111-111111111111";

const apps: FastifyInstance[] = [];
afterEach(async () => {
  await Promise.all(apps.splice(0).map((app) => app.close()));
});

/** A store whose next write can be made to fail. */
class FlakyRoutineStore implements RoutineStore {
  failNext = false;
  private saved: Routine[] = [];
  initial(): Routine[] {
    return [...this.saved];
  }
  async save(routines: readonly Routine[]): Promise<void> {
    if (this.failNext) {
      this.failNext = false;
      throw Object.assign(new Error("disk full"), { code: "ENOSPC" });
    }
    this.saved = [...routines];
  }
}

function logSink() {
  const lines: string[] = [];
  const stream = new Writable({
    write(chunk, _encoding, done) {
      lines.push(chunk.toString());
      done();
    },
  });
  return { lines, stream };
}

async function makeApp(options: { routines?: boolean; store?: RoutineStore; logger?: AppDeps["logger"] } = {}) {
  const bus = new EventBus();
  const calls = new CallService(new InMemoryTaskStore(), bus, new HeuristicBrain(), new SimulatedCallProvider(200), {
    maxConcurrentCalls: 1,
    maxCallsPerDay: 10,
    approvalTimeoutMs: 2000,
    maxCallDurationMs: 60_000,
  });
  const routines = options.routines === false ? undefined : new RoutineService(options.store ?? new InMemoryRoutineStore(), bus);
  const app = await buildApp({
    config: { API_TOKEN: TOKEN, CORS_ORIGINS: undefined, provider: "simulated", llm: "heuristic" },
    calls,
    bus,
    routines,
    logger: options.logger ?? false,
  });
  apps.push(app);
  return { app, bus, routines };
}

const input = { title: "  ○○앱 출석 ", schedule: { freq: "daily", time: "21:00" } };
const post = (app: FastifyInstance, url: string, payload?: object, headers: Record<string, string> = auth) =>
  app.inject({ method: "POST", url, headers, ...(payload ? { payload } : {}) });

async function connect(app: FastifyInstance) {
  // Loosely typed on purpose: the test reads whatever the server sends.
  const messages: Record<string, unknown>[] = [];
  const ws = await app.injectWS("/v1/stream", { headers: auth }, {
    onInit: (socket) => socket.on("message", (data) => messages.push(JSON.parse(data.toString()) as Record<string, unknown>)),
  });
  return { ws, messages };
}

describe("/v1/routines (SPEC-ROUTINE-001 design.md D1)", () => {
  // AC-002 / REQ-002
  it("routine routes follow the documented contract", async () => {
    const { app } = await makeApp();
    const id = MISSING;
    const routes: Array<[string, string]> = [
      ["GET", "/v1/routines"],
      ["POST", "/v1/routines"],
      ["POST", `/v1/routines/${id}`],
      ["POST", `/v1/routines/${id}/pause`],
      ["POST", `/v1/routines/${id}/resume`],
      ["DELETE", `/v1/routines/${id}`],
    ];
    for (const [method, url] of routes) {
      const res = await app.inject({ method: method as "GET", url, payload: method === "POST" ? input : undefined });
      expect(res.statusCode, `${method} ${url}`).toBe(401);
      expect(res.json().error).toBe("unauthorized");
    }

    const created = await post(app, "/v1/routines", input);
    expect(created.statusCode).toBe(201);
    const routine = created.json<Routine>();
    expect(Object.keys(routine).sort()).toEqual(
      ["createdAt", "enabled", "id", "kind", "openUrl", "schedule", "title", "updatedAt", "version"].sort(),
    );
    expect(routine).toMatchObject({ title: "○○앱 출석", openUrl: null, version: 1 });
    const blank = await post(app, "/v1/routines", { ...input, openUrl: "   " });
    expect(blank.statusCode).toBe(201);
    expect(blank.json().openUrl).toBeNull();
    await app.inject({ method: "DELETE", url: `/v1/routines/${blank.json().id}`, headers: auth });

    const listed = await app.inject({ method: "GET", url: "/v1/routines", headers: auth });
    expect(listed.statusCode).toBe(200);
    expect(Object.keys(listed.json())).toEqual(["routines"]);
    expect(listed.json().routines).toHaveLength(1);

    const renamed = await post(app, `/v1/routines/${routine.id}`, { title: "출석체크" });
    expect(renamed.statusCode).toBe(200);
    expect(renamed.json()).toMatchObject({ title: "출석체크", version: 2 });
    const cleared = await post(app, `/v1/routines/${routine.id}`, { openUrl: null });
    expect(cleared.json()).toMatchObject({ openUrl: null, version: 3 });
    const clearedBlank = await post(app, `/v1/routines/${routine.id}`, { openUrl: "" });
    expect(clearedBlank.json()).toMatchObject({ openUrl: null, version: 4 });

    const empty = await post(app, `/v1/routines/${routine.id}`, {});
    expect(empty.statusCode).toBe(400);
    expect(empty.json().error).toBe("invalid_request");

    for (const [method, url] of routes.slice(2)) {
      const res = await app.inject({ method: method as "GET", url, headers: auth, payload: method === "POST" ? { title: "x" } : undefined });
      expect(res.statusCode, `${method} ${url}`).toBe(404);
      expect(res.json().error).toBe("routine_not_found");
    }
    for (const url of ["/v1/routines/abc", "/v1/routines/abc/pause", "/v1/routines/abc/resume"]) {
      expect((await post(app, url, { title: "x" })).statusCode, url).toBe(400);
    }
    expect((await app.inject({ method: "DELETE", url: "/v1/routines/abc", headers: auth })).statusCode).toBe(400);

    const deleted = await app.inject({ method: "DELETE", url: `/v1/routines/${routine.id}`, headers: auth });
    expect(deleted.statusCode).toBe(204);
    expect((await app.inject({ method: "GET", url: "/v1/routines", headers: auth })).json().routines).toEqual([]);

    const printed = app.printRoutes({ commonPrefix: false, includeHooks: false });
    expect(printed).toContain("routines");
    expect(printed).not.toMatch(/PATCH|PUT/);
  });

  // AC-004 / REQ-004
  it("routine changes reach the stream without touching the snapshot", async () => {
    const store = new FlakyRoutineStore();
    const { app } = await makeApp({ store });
    await post(app, "/v1/tasks", { targetName: "라 파스타", phoneNumber: "010-1234-5678", goal: "영업시간 문의", requesterName: "김민수" });
    const { ws, messages } = await connect(app);
    await vi.waitFor(() => expect(messages.length).toBeGreaterThan(0));
    const routineMessages = () => messages.filter((m) => String(m.type).startsWith("routine."));

    const id = (await post(app, "/v1/routines", input)).json<Routine>().id;
    await post(app, `/v1/routines/${id}`, { title: "출석체크" });
    await post(app, `/v1/routines/${id}/pause`);
    await post(app, `/v1/routines/${id}/pause`);
    await app.inject({ method: "DELETE", url: `/v1/routines/${id}`, headers: auth });
    store.failNext = true;
    expect((await post(app, "/v1/routines", input)).statusCode).toBe(500);
    await vi.waitFor(() => expect(routineMessages()).toHaveLength(4));
    await new Promise((resolve) => setTimeout(resolve, 50));

    expect(Object.keys(messages[0]!).sort()).toEqual(["tasks", "type"]);
    expect(messages[0]!.type).toBe("snapshot");
    const routineEvents = routineMessages();
    expect(routineEvents).toHaveLength(4);
    expect(routineEvents.map((m) => m.type)).toEqual(["routine.updated", "routine.updated", "routine.updated", "routine.deleted"]);
    expect(routineEvents.slice(0, 3).map((m) => Object.keys(m).sort())).toEqual(Array(3).fill(["routine", "type"]));
    expect(routineEvents.slice(0, 3).map((m) => (m.routine as Routine).version)).toEqual([1, 2, 3]);
    expect(Object.keys(routineEvents[3]!).sort()).toEqual(["routineId", "type"]);
    expect(messages.filter((m) => String(m.type).startsWith("task."))).toEqual([]);
    ws.terminate();

    // A client connecting after routines exist still gets the plain snapshot.
    await post(app, "/v1/routines", input);
    const late = await connect(app);
    await vi.waitFor(() => expect(late.messages.length).toBeGreaterThan(0));
    expect(Object.keys(late.messages[0]!).sort()).toEqual(["tasks", "type"]);
    late.ws.terminate();
  });

  // AC-005 (3) / REQ-005
  it("a failed write leaves memory unchanged", async () => {
    const store = new FlakyRoutineStore();
    const { app, bus } = await makeApp({ store });
    const events: unknown[] = [];
    bus.subscribe((e) => events.push(e));
    store.failNext = true;
    const res = await post(app, "/v1/routines", input);
    expect(res.statusCode).toBe(500);
    expect(res.json()).toEqual({ error: "routine_save_failed", message: "Routine could not be saved" });
    expect((await app.inject({ method: "GET", url: "/v1/routines", headers: auth })).json().routines).toEqual([]);
    expect(events).toEqual([]);
  });

  // AC-006 / REQ-006
  it("disallowed open urls are rejected without echo", async () => {
    const sink = logSink();
    const { app } = await makeApp({ logger: { stream: sink.stream } });
    const rejected = [
      "http://example.com",
      "javascript:alert(1)",
      "JavaScript:alert(1)",
      "data:text/html,x",
      "file:///etc/passwd",
      "intent://scan/#Intent;scheme=zxing;end",
      "tel:01012345678",
      "https://user:pw@example.com",
      "https://exa mple.com",
      "example.com",
      "https://",
      `https://${"a".repeat(2041)}`,
      "https:example.com",
      "https:///example.com",
      "telprompt:112",
      "TelPrompt:119",
      "telprompt://01012345678",
      "facetime://x",
      "facetime-prompt://01012345678",
      "sip://user@example.com",
      "itms-services://?action=download-manifest",
      "shortcuts://run-shortcut?name=x",
      "kakaotalk:open",
      "https://[::1",
    ];
    const id = (await post(app, "/v1/routines", input)).json<Routine>().id;
    for (const openUrl of rejected) {
      for (const res of [
        await post(app, "/v1/routines", { ...input, openUrl }),
        await post(app, `/v1/routines/${id}`, { openUrl }),
      ]) {
        expect(res.statusCode, openUrl).toBe(400);
        expect(res.json().error).toBe("invalid_request");
        expect(res.body, openUrl).not.toContain(openUrl.slice(0, 40));
      }
    }
    const logs = sink.lines.join("\n");
    for (const marker of ["javascript:alert(1)", "file:///etc/passwd", "telprompt:112", "exa mple", "user:pw"]) {
      expect(logs, marker).not.toContain(marker);
    }
  });

  // AC-008 / REQ-008
  it("routine titles and urls never reach the logs", async () => {
    const sink = logSink();
    const store = new FlakyRoutineStore();
    const { app } = await makeApp({ store, logger: { stream: sink.stream } });
    const marker = { title: "표식출석-7c7c", schedule: { freq: "weekly", time: "07:30", weekdays: [1, 3] }, openUrl: "https://marker-7c7c.example.com/a" };
    const id = (await post(app, "/v1/routines", marker)).json<Routine>().id;
    await post(app, `/v1/routines/${id}`, { title: "표식출석-7c7c 둘", openUrl: "https://marker-7c7c.example.com/b" });
    await post(app, `/v1/routines/${id}/pause`);
    await post(app, `/v1/routines/${id}/resume`);
    store.failNext = true;
    expect((await post(app, `/v1/routines/${id}`, { title: "표식출석-7c7c 셋" })).statusCode).toBe(500);
    store.failNext = true;
    expect((await post(app, "/v1/routines", marker)).statusCode).toBe(500);
    await app.inject({ method: "DELETE", url: `/v1/routines/${id}`, headers: auth });

    expect(sink.lines.length).toBeGreaterThan(0);
    const logs = sink.lines.join("\n");
    expect(logs).not.toContain("표식출석-7c7c");
    expect(logs).not.toContain("marker-7c7c");
    expect(logs).not.toContain("07:30");
  });

  // AC-007 (2) / REQ-007, over HTTP
  it("concurrent creates over http cannot pass the limit", async () => {
    const { app, bus } = await makeApp();
    for (let i = 0; i < 9; i++) expect((await post(app, "/v1/routines", { ...input, title: `반복 ${i}` })).statusCode).toBe(201);
    const events: unknown[] = [];
    bus.subscribe((e) => events.push(e));
    const results = await Promise.all([post(app, "/v1/routines", input), post(app, "/v1/routines", input)]);
    expect(results.map((r) => r.statusCode).sort()).toEqual([201, 409]);
    expect(results.find((r) => r.statusCode === 409)!.json().error).toBe("routine_limit");
    expect((await app.inject({ method: "GET", url: "/v1/routines", headers: auth })).json().routines).toHaveLength(10);
    expect(events).toHaveLength(1);
  });

  // AC-009 / REQ-009
  it("existing /v1 answers are unchanged by routines", async () => {
    const withRoutines = await makeApp();
    const without = await makeApp({ routines: false });
    await post(withRoutines.app, "/v1/routines", input);
    await post(withRoutines.app, "/v1/routines", { ...input, title: "운동" });

    const taskBody = { targetName: "라 파스타", phoneNumber: "010-1234-5678", goal: "영업시간 문의", requesterName: "김민수" };
    const answers = async (app: FastifyInstance) => {
      const created = await post(app, "/v1/tasks", taskBody);
      await post(app, "/v1/tasks", { ...taskBody, targetName: "우리동네 치과" });
      const task = created.json<CallTask>();
      const list = await app.inject({ method: "GET", url: "/v1/tasks", headers: auth });
      const one = await app.inject({ method: "GET", url: `/v1/tasks/${task.id}`, headers: auth });
      const intake = await post(app, "/v1/intake", { text: "라 파스타에 내일 7시 2명 예약해 줘" });
      const config = await app.inject({ method: "GET", url: "/v1/config", headers: auth });
      const { ws, messages } = await connect(app);
      await vi.waitFor(() => expect(messages.length).toBeGreaterThan(0));
      ws.terminate();
      return {
        created: Object.keys(task).sort(),
        list: Object.keys(list.json()).sort(),
        listTask: Object.keys(list.json().tasks[0]).sort(),
        one: Object.keys(one.json()).sort(),
        intake: Object.keys(intake.json()).sort(),
        config: config.json(),
        snapshot: Object.keys(messages[0]!).sort(),
        hasKind: [task, ...list.json().tasks].some((t: object) => "kind" in t),
      };
    };
    const a = await answers(withRoutines.app);
    const b = await answers(without.app);
    expect(a).toEqual(b);
    expect(a.hasKind).toBe(false);
    expect(a.config).toEqual({
      provider: "simulated",
      brain: "heuristic",
      realCalls: false,
      intakeRoute: [],
      mode: "practice",
      features: ["idempotency", "task_conditions", "intake_target", "approval_details", "failure_code", "busy_times", "next_actions", "intent", "call_guidance", "approval_reply"],
    });
    expect(a.snapshot).toEqual(["tasks", "type"]);

    expect((await without.app.inject({ method: "GET", url: "/v1/routines", headers: auth })).statusCode).toBe(404);
    expect((await post(without.app, "/v1/routines", input)).statusCode).toBe(404);
  });
});
