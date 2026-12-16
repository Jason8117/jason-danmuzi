import { mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { FakePlanner, plan, quietLog } from "./agent/__fixtures__/harness.js";
import type { PublicRun } from "./agent/runView.js";
import { type AppConfig, loadConfig } from "./config.js";
import { appDeps, type Container, createContainer } from "./container.js";
import { buildApp } from "./http/app.js";
import { recoverAfterRestart } from "./startup.js";
import { InMemoryTaskStore } from "./store/taskStore.js";
import { type AccountsStorage, openAccountsStorage } from "./store/sqlite/storage.js";

// SPEC-AUTH-001 plan §F.2 (AC-012 a~g through createContainer, AC-013 a, c, e, AC-014 b): the server as it is wired for
// accounts mode. AUTH_MODE=accounts itself still refuses to start (PR②b), so the storage is handed to the container
// here, and the fake authenticator takes the user from a header.

const CALL = { targetName: "라 파스타", phoneNumber: "010-1234-5678", goal: "영업시간 문의", requesterName: "김민수" };
const PNG = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==";
const MAIL = {
  request: "예약 시간이 언제야?",
  language: "ko",
  messages: [{ account: "gmail", from: "가게", subject: "예약", received: "2026-12-01T01:00:00Z", body: "7시 예약입니다." }],
};
const ENV = { CALL_PROVIDER: "simulated", SIMULATION_SPEED: "1000", LOOKUP_PRACTICE_FAKE: "true", ATTACHMENT_PRACTICE_FAKE: "true", WEB_FETCH_FAKE: "true" };

let dir: string;
let now: Date;
const servers: { close(): Promise<void> }[] = [];
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), "accounts-container-"));
  now = new Date("2026-12-02T03:00:00.000Z");
});
afterEach(async () => {
  for (const server of servers.splice(0)) await server.close();
  vi.useRealTimers();
  rmSync(dir, { recursive: true, force: true });
});

const configOf = (env: Record<string, string> = {}): AppConfig => loadConfig({ ...ENV, DATA_FILE: join(dir, "tasks.json"), ...env });

/** Opens the database and wires the server on it, as index.ts will in PR②b. */
async function serve(env: Record<string, string> = {}) {
  const config = configOf(env);
  const storage: AccountsStorage = await openAccountsStorage(config, { logger: quietLog, nodeVersion: "24.24.0", clock: () => now });
  const planner = new FakePlanner([]);
  const container: Container = createContainer(config, storage.tasks, quietLog, storage.routines, undefined, { runStore: storage.runs, planner }, storage);
  await recoverAfterRestart(container);
  const app = await buildApp({
    ...appDeps(config, container),
    logger: false,
    authenticator: {
      authenticate: async ({ headers }) => ({ tenantId: "first-party", appId: "kolbi-app", userId: String(headers["x-user"]), scopes: [], via: "user-session" }),
    },
  });
  let open = true;
  const close = async () => {
    if (!open) return;
    open = false;
    for (const run of storage.runs.listAll()) await container.runs!.settled(run.id);
    container.runs!.stop();
    container.calls.beginShutdown();
    await container.calls.terminateActiveCalls({ deadlineMs: 100 });
    await app.close();
    expect(await storage.finalFlush()).toEqual({ ok: true });
    storage.close();
  };
  servers.push({ close });
  const post = async (user: string, url: string, payload: object = {}) => {
    const res = await app.inject({ method: "POST", url, headers: { "x-user": user }, payload });
    return { status: res.statusCode, error: res.json<{ error?: string }>().error, body: res.json<Record<string, unknown>>() };
  };
  const get = async (user: string, url: string) => (await app.inject({ method: "GET", url, headers: { "x-user": user } })).json<unknown>();
  const { calls } = container;
  const ready = async (user: string) => {
    const made = await post(user, "/v1/tasks", CALL);
    expect(made.status, JSON.stringify(made.body)).toBe(201);
    const id = String(made.body.id);
    await vi.waitFor(() => expect(calls.get(user, id).status).toBe("awaiting_approval"));
    return id;
  };
  const start = async (user: string) => {
    const id = await ready(user);
    return { id, ...(await post(user, `/v1/tasks/${id}/approve-plan`)) };
  };
  const runOnce = async (user: string, text: string, step: object) => {
    planner.push({ steps: [step] });
    const made = await post(user, "/v1/runs", { text });
    expect(made.status, JSON.stringify(made.body)).toBe(201);
    const id = (made.body as unknown as PublicRun).id;
    await container.runs!.settled(id);
    if (container.runs!.get(user, id).status === "awaiting_plan_approval") container.runs!.approvePlan(user, id, 1);
    await container.runs!.settled(id);
    const run = container.runs!.get(user, id);
    return { ...run.steps[0]!, failureCode: run.failureCode };
  };
  return { config, storage, container, calls, planner, post, get, ready, start, runOnce, close };
}

const limited = (code: string) => ({ status: 429, error: code });

describe("every path of one user's limits, on a server made by createContainer (plan §F.2)", () => {
  it("CallService: the day's calls, seats, schedules, tasks and intakes", async () => {
    const s = await serve({ USER_CALLS_PER_DAY: "1", USER_CONCURRENT_CALLS: "9", USER_PENDING_SCHEDULED: "1", USER_TASK_CREATE_PER_DAY: "4", USER_INTAKE_PER_DAY: "1" });
    expect((await s.start("A")).status).toBe(200);
    expect(await s.start("A")).toMatchObject(limited("daily_limit"));
    const later = { ...CALL, callAt: new Date(Date.now() + 3_600_000).toISOString() };
    expect((await s.post("A", "/v1/tasks", later)).status).toBe(201);
    expect(await s.post("A", "/v1/tasks", later)).toMatchObject(limited("too_many_scheduled"));
    await s.ready("A");
    expect(await s.post("A", "/v1/tasks", CALL)).toMatchObject(limited("daily_limit"));
    expect((await s.post("A", "/v1/intake", { text: "전화해 줘" })).status).toBe(200);
    expect(await s.post("A", "/v1/intake", { text: "전화해 줘" })).toMatchObject(limited("daily_limit"));
    expect((await s.start("B")).status).toBe(200);
  });

  it("CallService: a second call during a call", async () => {
    const s = await serve({ SIMULATION_SPEED: "0.01" });
    const ids = [await s.ready("A"), await s.ready("A"), await s.ready("B")] as const;
    const [first, second, other] = await Promise.all([
      s.post("A", `/v1/tasks/${ids[0]}/approve-plan`),
      s.post("A", `/v1/tasks/${ids[1]}/approve-plan`),
      s.post("B", `/v1/tasks/${ids[2]}/approve-plan`),
    ]);
    expect([first!.error, second!.error].sort()).toEqual(["too_many_active_calls", undefined]);
    expect(other!.status).toBe(200);
  });

  it("RunService: the day's runs and the place searches inside them", async () => {
    const s = await serve({ USER_RUN_CREATE_PER_DAY: "2", USER_PLACE_SEARCH_PER_DAY: "1" });
    const phone = plan.phone({ target: "치과", goal: "예약 문의", numberSource: "place", placeQuery: "치과" });
    expect((await s.post("A", "/v1/places/search", { query: "치과" })).status).toBe(200);
    const step = await s.runOnce("A", "치과에 전화해 줘", phone);
    expect(step.output?.summary ?? "").toMatch(/모두 썼어요/);
    const mine = await s.runOnce("B", "치과에 전화해 줘", phone);
    expect(mine.output?.summary ?? "").not.toMatch(/모두 썼어요/);
    await s.runOnce("A", "치과에 전화해 줘", phone);
    expect(await s.post("A", "/v1/runs", { text: "치과에 전화해 줘" })).toMatchObject(limited("daily_limit"));
  });

  it("WebReadTool: pages read inside a run", async () => {
    const s = await serve({ USER_WEB_PER_DAY: "1" });
    const text = "https://shop.example.test/ 가격 알려 줘";
    expect(await s.runOnce("A", text, plan.read())).toMatchObject({ status: "done" });
    expect(await s.runOnce("A", text, plan.read())).toMatchObject({ status: "failed", failureCode: "web_daily_limit" });
    expect(await s.runOnce("B", text, plan.read())).toMatchObject({ status: "done" });
  });

  it("WebSearchTool: searches inside a run", async () => {
    const s = await serve({ USER_WEB_PER_DAY: "3" });
    // One read first, so fewer units are left than a search reserves.
    await s.runOnce("A", "https://shop.example.test/ 가격 알려 줘", plan.read());
    expect(await s.runOnce("A", "무선 이어폰 가격 알려 줘", plan.search())).toMatchObject({ status: "failed", failureCode: "web_daily_limit" });
    expect(await s.runOnce("B", "무선 이어폰 가격 알려 줘", plan.search())).toMatchObject({ status: "done" });
  });

  it("buildApp: lookups, attachments and place searches", async () => {
    const s = await serve({ USER_LOOKUP_PER_DAY: "1", USER_ATTACHMENT_PER_DAY: "1", USER_PLACE_SEARCH_PER_DAY: "1" });
    for (const [url, body] of [
      ["/v1/lookup", { query: "근처 치과", kind: "lookup" }],
      ["/v1/attachments/read", { items: [{ kind: "image", mime: "image/png", data: PNG }] }],
    ] as const) {
      expect((await s.post("A", url, body)).body, url).toMatchObject({ limitReached: false });
      const second = await s.post("A", url, body);
      expect(second, url).toMatchObject({ status: 200, body: { limitReached: true } });
      expect(second.body).not.toHaveProperty("limitScope");
      expect((await s.post("B", url, body)).body, url).toMatchObject({ limitReached: false });
    }
    expect((await s.post("A", "/v1/places/search", { query: "치과" })).status).toBe(200);
    expect(await s.post("A", "/v1/places/search", { query: "치과" })).toMatchObject(limited("daily_limit"));
  });

  it("buildApp: mail (a limit used up before, so no model is called)", async () => {
    const s = await serve({ OPENAI_API_KEY: "sk-test", USER_MAIL_READ_PER_DAY: "1" });
    s.storage.quota.take("A", "mail");
    const answer = await s.post("A", "/v1/mail/read", MAIL);
    expect(answer).toMatchObject({ status: 200, body: { limitReached: true } });
    expect(answer.body).not.toHaveProperty("limitScope");
  });
});

describe("the server-wide limits of accounts mode (AC-012 b)", () => {
  it("calls and lookups say it is the service, and web work fails its step", async () => {
    const s = await serve({ MAX_CALLS_PER_DAY: "1", LOOKUP_DAILY_LIMIT: "1", WEB_DAILY_LIMIT: "20", USER_CONCURRENT_CALLS: "9" });
    const b = await s.start("B");
    expect(b.status).toBe(200);
    expect(await s.start("A")).toMatchObject(limited("service_busy"));
    const query = { query: "근처 치과", kind: "lookup" };
    await s.post("B", "/v1/lookup", query);
    expect((await s.post("A", "/v1/lookup", query)).body).toMatchObject({ limitReached: true, limitScope: "service" });
    expect(await s.runOnce("A", "무선 이어폰 가격 알려 줘", plan.search())).toMatchObject({ status: "done" });
    // As a day of other users' web work before a restart would leave it.
    s.storage.usage.today().add("server", "web", 20);
    expect(await s.runOnce("A", "무선 이어폰 가격 알려 줘", plan.search())).toMatchObject({ status: "failed", failureCode: "web_daily_limit" });
  });

  it("attachments and mail say it is the service, at once and after a restart", async () => {
    const env = { OPENAI_API_KEY: "sk-test", ATTACHMENT_DAILY_LIMIT: "1", MAIL_READ_DAILY_LIMIT: "1" };
    const image = { items: [{ kind: "image", mime: "image/png", data: PNG }] };
    const service = { status: 200, body: { limitReached: true, limitScope: "service" } };
    const first = await serve(env);
    expect((await first.post("B", "/v1/attachments/read", image)).body).toMatchObject({ limitReached: false });
    first.storage.quota.take("B", "mail"); // as B's mail reading would, without calling a model
    for (const s of [first, undefined]) {
      if (!s) await first.close();
      const server = s ?? (await serve(env));
      expect(await server.post("A", "/v1/attachments/read", image)).toMatchObject(service);
      expect(await server.post("A", "/v1/mail/read", MAIL)).toMatchObject(service);
    }
  });

  it("they hold after a restart", async () => {
    const env = { MAX_CALLS_PER_DAY: "1", LOOKUP_DAILY_LIMIT: "1" };
    const first = await serve(env);
    await first.start("B");
    await first.post("B", "/v1/lookup", { query: "근처 치과", kind: "lookup" });
    await first.close();
    const second = await serve(env);
    expect(await second.start("A")).toMatchObject(limited("service_busy"));
    expect((await second.post("A", "/v1/lookup", { query: "근처 치과", kind: "lookup" })).body).toMatchObject({ limitReached: true, limitScope: "service" });
  });
});

describe("a user's limit outlives the records and the process (AC-012 c)", () => {
  it("deleting the call or restarting gives nothing back; Seoul midnight does", async () => {
    const first = await serve({ USER_CALLS_PER_DAY: "1" });
    const call = await first.start("A");
    expect(call.status).toBe(200);
    await vi.waitFor(() => expect(["completed", "failed"]).toContain(first.calls.get("A", call.id).status), 5000);
    first.calls.delete("A", call.id);
    expect(await first.start("A")).toMatchObject(limited("daily_limit"));
    await first.close();

    const second = await serve({ USER_CALLS_PER_DAY: "1" });
    expect(await second.start("A")).toMatchObject(limited("daily_limit"));
    now = new Date("2026-12-02T15:00:01.000Z");
    expect((await second.start("A")).status).toBe(200);
  });
});

describe("the records after a restart (AC-013 a, e)", () => {
  it("each user sees their own tasks, runs and routines again, exactly as before", async () => {
    const first = await serve();
    const seen = async (s: Awaited<ReturnType<typeof serve>>) =>
      Promise.all(["A", "B"].flatMap((user) => ["/v1/tasks", "/v1/runs", "/v1/routines"].map((url) => s.get(user, url))));
    for (const user of ["A", "B"]) {
      const call = await first.start(user);
      await vi.waitFor(() => expect(["completed", "failed"]).toContain(first.calls.get(user, call.id).status), 5000);
      await first.runOnce(user, "https://shop.example.test/ 가격 알려 줘", plan.read());
      for (const run of first.container.runs!.list(user)) await first.container.runs!.settled(run.id);
      expect((await first.post(user, "/v1/routines", { title: `${user}의 출석`, schedule: { freq: "daily", time: "21:00", tz: "Asia/Seoul" }, openUrl: null })).status).toBe(201);
    }
    const before = await seen(first);
    await first.close();
    const second = await serve();
    expect(await seen(second)).toEqual(before);
    expect(JSON.stringify(before[0])).not.toBe(JSON.stringify(before[3]));
  });

  it("a second server on the same database does not start, so a schedule is called once", async () => {
    vi.useFakeTimers({ toFake: ["Date"], now });
    const first = await serve();
    const task = first.calls.create("A", { ...CALL, language: "ko" }, { callAt: "2026-12-02T13:00:00+09:00" });
    await first.storage.tasks.flush();
    await expect(serve()).rejects.toThrow(/in use/);
    vi.setSystemTime(new Date("2026-12-02T04:00:01.000Z"));
    expect(first.calls.fireScheduled(task.id)).toMatchObject({ event: "fire" });
    await vi.waitFor(() => expect(first.calls.get("A", task.id).startedAt).toBeDefined());
    await first.close();
    const second = await serve();
    expect(second.calls.fireScheduled(task.id)).toBeUndefined();
    expect(second.storage.quota.usedByServer("calls")).toBe(1);
  });

  it("a database that cannot be opened stops the start, with no empty store in its place (c)", async () => {
    mkdirSync(join(dir, "kolbi.db"));
    await expect(serve()).rejects.toThrow(/DATABASE_FILE/);
  });
});

describe("a folder with the static server's files (AC-014 b, REQ-014)", () => {
  it("shows them to no user and leaves them byte for byte as they were", async () => {
    const old = { id: "old", version: 1, status: "completed", targetName: "옛 가게", createdAt: "2026-11-01T00:00:00.000Z", updatedAt: "2026-11-01T00:00:00.000Z", transcript: [], approvals: [], steps: [], records: [] };
    const files = ["tasks.json", "runs.json", "routines.json"];
    for (const name of files) writeFileSync(join(dir, name), JSON.stringify([old]));
    const s = await serve();
    for (const user of ["A", "owner"]) {
      for (const url of ["/v1/tasks", "/v1/runs", "/v1/routines"]) expect(JSON.stringify(await s.get(user, url)), url).not.toContain("old");
    }
    expect((await s.start("A")).status).toBe(200);
    await s.close();
    for (const name of files) expect(readFileSync(join(dir, name), "utf8")).toBe(JSON.stringify([old]));
    expect(readdirSync(dir).filter((name) => !name.startsWith("run-evidence")).sort()).toEqual([...files, "kolbi.db"].sort());
  });
});

describe("the static container", () => {
  it("has no quota for any service or for buildApp", () => {
    const config = configOf();
    const container = createContainer(config, new InMemoryTaskStore(), quietLog);
    container.runs!.stop();
    expect(container.quota).toBeUndefined();
    expect(appDeps(config, container).quota).toBeUndefined();
  });
});

describe("the last write at shutdown", () => {
  it.each(["tasks", "runs"] as const)("reports a failure of %s though the other stores are written", async (name) => {
    const storage = await openAccountsStorage(configOf(), { logger: quietLog, nodeVersion: "24.24.0", clock: () => now });
    try {
      storage.quota.take("A", "calls");
      storage[name].save({ id: "x", userId: "A" } as never); // no updatedAt, which the table refuses
      expect(await storage.finalFlush()).toMatchObject({ ok: false, reason: "error" });
    } finally {
      storage.close();
    }
  });
});

describe("the Node version (AC-002 f)", () => {
  it("is checked before the database is made", async () => {
    await expect(openAccountsStorage(configOf(), { logger: quietLog, nodeVersion: "22.12.0" })).rejects.toThrow(/Node/);
    expect(readdirSync(dir)).toEqual([]);
  });
});
