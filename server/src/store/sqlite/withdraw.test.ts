import { existsSync, mkdtempSync, readdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { plan, RecordingTool } from "../../agent/__fixtures__/harness.js";
import { hashOf } from "../../auth/secrets.js";
import { SETTLE_MS } from "../../auth/withdrawal.js";
import { KatCallProvider } from "../../providers/kat/katProvider.js";
import { Clock, DAY } from "./__fixtures__/accountsHarness.js";
import { CALL, Gate, openServer, type Server, type ServerOptions } from "./__fixtures__/withdrawalHarness.js";

// SPEC-AUTH-001 REQ-004, 007, 011, 017, 018 and design.md §7.1 (AC-004 f, AC-007 b, AC-011 e, AC-017, AC-018 a b f g):
// the steps of a withdrawal on the real database, with the end of each piece of work held by the test.

let dir: string;
let clock: Clock;
const servers: Server[] = [];
const open = async (options: ServerOptions = {}) => {
  const s = await openServer(dir, clock, options);
  servers.push(s);
  return s;
};
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), "withdraw-"));
  clock = new Clock();
});
afterEach(async () => {
  for (const s of servers.splice(0)) await s.close();
  rmSync(dir, { recursive: true, force: true });
});

const IN_TWO_HOURS = () => new Date(clock.ms + 2 * 60 * 60_000).toISOString();
const until = async (check: () => boolean, ms = 2_000) => {
  for (const end = Date.now() + ms; !check(); ) {
    if (Date.now() > end) throw new Error("waited in vain");
    await new Promise((resolve) => setTimeout(resolve, 2));
  }
};
const refusal = async (work: Promise<unknown>) => work.then(() => "no refusal", (error: { statusCode?: number; code?: string }) => `${error.statusCode} ${error.code}`);

/** A live call of `userId`, connected and talking. */
async function liveCall(s: Server, userId: string) {
  const task = s.calls.create(userId, CALL);
  await until(() => s.calls.get(userId, task.id).status === "awaiting_approval");
  await s.calls.approvePlan(userId, task.id);
  const session = s.provider.sessions.get(task.id)!;
  session.markConnected();
  session.appendTranscript("callee", "네, 라 파스타입니다");
  return { task, session };
}

describe("erasing everything of A (AC-017 a)", () => {
  it("leaves no row, file byte or memory of A; B keeps all; usage stays under an anonymous subject", async () => {
    const tools = { "web.search": new RecordingTool("web.search", async (_step, ctx) => ({ ok: true, text: "결과", evidence: [await ctx.evidence.text("본문", { where: "a.test/", fetchedAt: new Date(clock.ms).toISOString() })] })) };
    const s = await open({ tools, replies: [{ steps: [plan.search()] }, { steps: [plan.search()] }] });
    const a = await s.enter({ sub: "person-a" });
    const b = await s.enter({ sub: "person-b" });
    const A = a.account.id;
    for (const user of [A, b.account.id]) {
      s.calls.create(user, CALL, { callAt: IN_TWO_HOURS() });
      const run = await s.runs.create(user, { text: "가격 알아봐 줘" });
      await s.runs.settled(run.id);
      await s.routines.create(user, { title: "출석", schedule: { freq: "daily", time: "21:00", tz: "Asia/Seoul" }, openUrl: null });
    }
    const runOfA = s.runs.list(A)[0]!;
    expect(readdirSync(join(dir, "accounts-run-evidence"))).toContain(runOfA.id);
    await s.storage.tasks.flush();
    await s.storage.runs.flush();
    await s.storage.usage.flush();

    expect(await s.withdrawals.withdraw(A, { hangUp: false })).toEqual({});
    await s.withdrawals.idle();
    await s.storage.tasks.flush();
    await s.storage.runs.flush();
    await s.storage.usage.flush();

    expect(s.findAnywhere(A)).toEqual([]);
    expect(s.findAnywhere("person-a")).toEqual([]);
    expect(existsSync(join(dir, "accounts-run-evidence", runOfA.id))).toBe(false);
    expect([s.calls.list(A), s.runs.list(A), s.routines.list(A)]).toEqual([[], [], []]);
    expect([s.calls.list(b.account.id).length, s.runs.list(b.account.id).length, s.routines.list(b.account.id).length]).toEqual([1, 1, 1]);
    expect(readdirSync(join(dir, "accounts-run-evidence"))).toEqual([s.runs.list(b.account.id)[0]!.id]);
    // Today's counts stay, under a subject that names nobody (design.md §7.1).
    const subjects = s.rows("SELECT DISTINCT subject FROM usage").map((row) => String(row.subject));
    expect(subjects).toContain(b.account.id);
    expect(subjects.filter((subject) => /^[0-9a-f]{64}$/.test(subject))).toHaveLength(1);
    expect(s.count("accounts")).toBe(1);
    // Kakao's unlink worked, so nothing of the withdrawal is left either.
    expect(s.count("withdrawals")).toBe(0);
  });

  it("the move markers stay: a second move must not bring the records back (design.md §7)", async () => {
    const s = await open();
    const a = await s.enter({ sub: "person-a" });
    s.db.prepare("INSERT INTO moved_records (kind, id) VALUES ('task', 'old-1')").run();
    await s.withdrawals.withdraw(a.account.id, { hangUp: false });
    await s.withdrawals.idle();
    expect(s.rows("SELECT kind, id FROM moved_records")).toEqual([{ kind: "task", id: "old-1" }]);
  });
});

describe("a live call (AC-017 b)", () => {
  it("hangUp false: 409 call_in_progress and nothing changed; the next request works", async () => {
    const s = await open();
    const a = await s.enter({ sub: "person-a" });
    const { task } = await liveCall(s, a.account.id);
    expect(await refusal(s.withdrawals.withdraw(a.account.id, { hangUp: false }))).toBe("409 call_in_progress");
    expect(s.auth.state.closing.has(a.account.id)).toBe(false);
    expect([s.count("withdrawals"), s.count("withdrawn_tokens")]).toEqual([0, 0]);
    expect(s.calls.get(a.account.id, task.id).status).toBe("in_progress");
    expect(s.provider.hangups).toEqual([]);
    const again = await s.auth.sessions.refresh(a.refreshToken);
    expect(await s.auth.sessions.authenticate({ headers: { authorization: `Bearer ${again.accessToken}` }, url: "/v1/tasks" })).toMatchObject({ userId: a.account.id });
  });

  it("a call that is only starting counts as live", async () => {
    const s = await open();
    const a = await s.enter({ sub: "person-a" });
    const task = s.calls.create(a.account.id, CALL, { callAt: new Date(clock.ms + 10 * 60_000).toISOString() });
    clock.forward(10 * 60_000);
    // Fired: the seat is held until it dials.
    expect(s.calls.fireScheduled(task.id)).toMatchObject({ event: "fire" });
    expect(await refusal(s.withdrawals.withdraw(a.account.id, { hangUp: false }))).toBe("409 call_in_progress");
    expect(s.count("withdrawals")).toBe(0);
  });

  it("hangUp true: hung up once, then erased, without a summary", async () => {
    const s = await open();
    const a = await s.enter({ sub: "person-a" });
    const { task } = await liveCall(s, a.account.id);
    await s.withdrawals.withdraw(a.account.id, { hangUp: true });
    await s.withdrawals.idle();
    expect(s.provider.hangups).toEqual([task.id]);
    expect(s.held.started).not.toContain("summary");
    expect(s.findAnywhere(a.account.id)).toEqual([]);
  });
});

describe("tokens of a withdrawn account (AC-017 i, j; AC-007 b)", () => {
  it("both logins and their earlier tokens say account_withdrawn, while erasing, after a restart and for 90 days", async () => {
    const gate = new Gate();
    let s = await open({ hooks: { beforeStep: (step) => (step === 3 ? gate.promise : Promise.resolve()) } });
    const one = await s.enter({ sub: "person-a" });
    const two = await s.login({ sub: "person-a" });
    const oneNext = await s.auth.sessions.refresh(one.refreshToken);
    const tokens = [one.refreshToken, oneNext.refreshToken, two.refreshToken];
    const closed: string[] = [];
    for (const tokensOf of [oneNext, two]) {
      const principal = await s.auth.sessions.authenticate({ headers: { authorization: `Bearer ${tokensOf.accessToken}` }, url: "/v1/stream" });
      s.auth.streams.attach(principal!.session!, (reason) => closed.push(reason));
    }
    await s.withdrawals.withdraw(one.account.id, { hangUp: false });
    // Between step 2 and step 3.
    expect(closed).toEqual(["account_withdrawn", "account_withdrawn"]);
    expect(s.auth.streams.size).toBe(0);
    for (const token of tokens) expect(await refusal(s.auth.sessions.refresh(token))).toBe("401 account_withdrawn");
    expect(await refusal(s.auth.sessions.authenticate({ headers: { authorization: `Bearer ${oneNext.accessToken}` }, url: "/v1/tasks" }))).toBe("401 account_withdrawn");
    expect(s.rows("PRAGMA table_info(withdrawn_tokens)").map((row) => row.name)).toEqual(["hash", "expires_at"]);
    expect(s.rows("SELECT hash FROM withdrawn_tokens ORDER BY hash").map((row) => row.hash)).toEqual(tokens.map(hashOf).sort());

    s.crash();
    s = await open();
    await s.withdrawals.resume();
    for (const token of tokens) expect(await refusal(s.auth.sessions.refresh(token))).toBe("401 account_withdrawn");
    expect(s.findAnywhere(one.account.id)).toEqual([]);

    clock.forward(90 * DAY);
    await s.withdrawals.tick();
    expect(s.count("withdrawn_tokens")).toBe(0);
    expect(await refusal(s.auth.sessions.refresh(two.refreshToken))).toBe("401 session_expired");
  });

  it("B logging in with A's old token gets in, and is told that it belonged to a withdrawn account", async () => {
    const s = await open();
    const a = await s.enter({ sub: "person-a" });
    await s.withdrawals.withdraw(a.account.id, { hangUp: false });
    await s.withdrawals.idle();
    const b = await s.login({ sub: "person-b", previous: a.refreshToken });
    expect(b).toMatchObject({ previousLogin: "withdrawn" });
    const c = await s.login({ sub: "person-c", previous: b.refreshToken });
    expect(c).not.toHaveProperty("previousLogin");
  });

  it("login challenges are gone 10 minutes after they were made (AC-017 k)", async () => {
    const s = await open();
    await s.auth.accounts.challenge("kakao");
    clock.forward(10 * 60_000);
    await s.auth.accounts.challenge("kakao");
    expect(s.count("challenges")).toBe(1);
  });
});

describe("stopping (AC-011 e, AC-017 c d)", () => {
  it("a schedule whose time comes while A is withdrawing is not placed", async () => {
    const gate = new Gate();
    const s = await open({ hooks: { beforeStep: (step) => (step === 3 ? gate.promise : Promise.resolve()) } });
    const a = await s.enter({ sub: "person-a" });
    const task = s.calls.create(a.account.id, CALL, { callAt: new Date(clock.ms + 10 * 60_000).toISOString() });
    await s.withdrawals.withdraw(a.account.id, { hangUp: false });
    clock.forward(10 * 60_000);
    expect(s.calls.fireScheduled(task.id)).toBeUndefined();
    gate.open();
    await s.withdrawals.idle();
    expect(s.provider.starts).toEqual([]);
    expect(s.calls.scheduledIds()).toEqual([]);
  });

  it.each([3, 4, 5, 6] as const)("a server stopped before step %i finishes the withdrawal when it starts again, before any schedule", async (step) => {
    const never = new Promise<void>(() => undefined);
    let s = await open({ hooks: { beforeStep: (at) => (at === step ? never : Promise.resolve()) } });
    const a = await s.enter({ sub: "person-a" });
    const b = await s.enter({ sub: "person-b" });
    s.calls.create(a.account.id, CALL, { callAt: IN_TWO_HOURS() });
    s.calls.create(b.account.id, CALL, { callAt: IN_TWO_HOURS() });
    await s.storage.tasks.flush();
    await s.withdrawals.withdraw(a.account.id, { hangUp: false });
    await until(() => s.withdrawals.reached(step));
    s.crash();
    s = await open();
    await s.withdrawals.resume();
    expect(s.findAnywhere(a.account.id)).toEqual([]);
    expect(s.calls.scheduledIds()).toHaveLength(1);
    expect(s.calls.list(b.account.id)).toHaveLength(1);
  });

  it("a server stopped in step 1 keeps the account as it was", async () => {
    const s0 = await open();
    const a = await s0.enter({ sub: "person-a" });
    // Step 1 is memory only.
    s0.auth.state.closing.add(a.account.id);
    s0.crash();
    const s = await open();
    await s.withdrawals.resume();
    expect(await s.auth.accounts.view(a.account.id)).toMatchObject({ id: a.account.id });
    expect((await s.auth.sessions.refresh(a.refreshToken)).refreshToken).toBeTruthy();
  });

  it("a provider callback after the erase brings nothing back", async () => {
    const s = await open();
    const a = await s.enter({ sub: "person-a" });
    const { session } = await liveCall(s, a.account.id);
    await s.withdrawals.withdraw(a.account.id, { hangUp: true });
    await s.withdrawals.idle();
    session.markConnected();
    session.appendTranscript("callee", "여보세요?");
    session.recordProviderCallId("pc-late");
    session.end({});
    await s.storage.tasks.flush();
    expect(s.findAnywhere(a.account.id)).toEqual([]);
  });
});

describe("work that ends late (AC-017 f, g)", () => {
  it("a summary, a transcript pass, a web read and an evidence file that end after step 5 leave no row, folder or event", async () => {
    const read = new Gate();
    let readStarted = false;
    const tools = {
      "web.search": new RecordingTool("web.search", async (_step, ctx) => {
        readStarted = true;
        await read.promise;
        const evidence = await ctx.evidence.text("본문", { where: "a.test/", fetchedAt: "2026-12-17T03:00:00.000Z" }).then((ref) => [ref], () => []);
        return { ok: true, text: "결과", evidence };
      }),
    };
    const s = await open({ tools, replies: [{ steps: [plan.search()] }], settleMs: 30 });
    const a = await s.enter({ sub: "person-a" });
    const A = a.account.id;
    const summary = new Gate();
    const entities = new Gate();
    // A call that ended by itself: its summary is running.
    s.held.summary = summary;
    const first = await liveCall(s, A);
    first.session.end({});
    await until(() => s.held.started.includes("summary"));
    // Another one whose summary is done: the transcript pass is running.
    s.held.entities = entities;
    const second = await liveCall(s, A);
    second.session.end({});
    await until(() => s.held.started.includes("entities"));
    const run = await s.runs.create(A, { text: "가격 알아봐 줘" });
    await until(() => readStarted);

    await s.withdrawals.withdraw(A, { hangUp: true });
    await s.withdrawals.idle();
    expect(s.findAnywhere(A)).toEqual([]);
    const after = s.events.length;

    summary.open();
    entities.open();
    read.open();
    await s.runs.settled(run.id);
    await new Promise((resolve) => setTimeout(resolve, 20));
    await s.storage.tasks.flush();
    await s.storage.runs.flush();
    expect(s.findAnywhere(A)).toEqual([]);
    expect(existsSync(join(dir, "accounts-run-evidence", run.id))).toBe(false);
    expect(s.events.slice(after)).toEqual([]);
  });

  it("work that ends within the wait is finished before the erase; work that does not is cut off at the end of it", async () => {
    expect(SETTLE_MS).toBe(15_000);
    const s = await open({ settleMs: 200 });
    const a = await s.enter({ sub: "person-a" });
    const summary = new Gate();
    s.held.summary = summary;
    const { session, task } = await liveCall(s, a.account.id);
    session.end({});
    await until(() => s.held.started.includes("summary"));
    let statusAtErase: string | undefined;
    s.withdrawals.hooks.beforeStep = async (step) => {
      if (step === 5) statusAtErase = s.storage.tasks.get(task.id)?.status;
    };
    const started = Date.now();
    await s.withdrawals.withdraw(a.account.id, { hangUp: true });
    setTimeout(() => summary.open(), 20);
    await s.withdrawals.idle();
    expect(statusAtErase).toBe("completed");
    expect(Date.now() - started).toBeLessThan(200);

    const s2 = await open({ settleMs: 50, env: { DATABASE_FILE: join(dir, "second.db") } });
    const b = await s2.enter({ sub: "person-b" });
    const never = new Gate();
    s2.held.summary = never;
    const call = await liveCall(s2, b.account.id);
    call.session.end({});
    await until(() => s2.held.started.includes("summary"));
    const begun = Date.now();
    await s2.withdrawals.withdraw(b.account.id, { hangUp: true });
    await s2.withdrawals.idle();
    expect(Date.now() - begun).toBeGreaterThanOrEqual(45);
    expect(s2.findAnywhere(b.account.id)).toEqual([]);
    never.open();
  });
});

describe("a hang-up that fails (AC-017 h)", () => {
  it("the records go; only the call id stays and is hung up again until it works, or for 15 minutes", async () => {
    const s = await open();
    s.provider.failHangup = true;
    s.provider.failTerminate = true;
    const a = await s.enter({ sub: "person-a" });
    const b = await s.enter({ sub: "person-b" });
    const first = await liveCall(s, a.account.id);
    await s.withdrawals.withdraw(a.account.id, { hangUp: true });
    await s.withdrawals.idle();
    expect(s.findAnywhere(a.account.id)).toEqual([]);
    expect(s.rows("SELECT calls FROM withdrawals").map((row) => JSON.parse(String(row.calls)).map((c: { id: string }) => c.id))).toEqual([[`pc-${first.task.id}`]]);
    await s.withdrawals.tick();
    expect(s.provider.terminated).toEqual([`pc-${first.task.id}`]);
    s.provider.failTerminate = false;
    await s.withdrawals.tick();
    expect(s.count("withdrawals")).toBe(0);

    const second = await liveCall(s, b.account.id);
    s.provider.failTerminate = true;
    await s.withdrawals.withdraw(b.account.id, { hangUp: true });
    await s.withdrawals.idle();
    clock.forward(15 * 60_000);
    s.provider.terminated.length = 0;
    await s.withdrawals.tick();
    expect(s.provider.terminated).toEqual([]);
    expect(s.rows("SELECT calls FROM withdrawals")).toEqual([]);
    expect(second.task.id).toBeTruthy();
  });
});

describe("a file that cannot be rewritten (plan §F.3)", () => {
  it("is not taken for finished: the rewrite is tried again, and only then the provider is told", async () => {
    let fail = true;
    const s = await open({
      rewrite: () => {
        if (fail) throw new Error("disk full");
      },
    });
    const a = await s.enter({ sub: "person-a" });
    await s.withdrawals.withdraw(a.account.id, { hangUp: false });
    await s.withdrawals.idle();
    expect(s.rows("SELECT stage FROM withdrawals")).toEqual([{ stage: "rewrite" }]);
    expect(s.net.revocations).toEqual([]);
    expect(s.rows("SELECT 1 FROM tasks WHERE user_id = ?", a.account.id)).toEqual([]);
    await s.withdrawals.tick();
    expect(s.rows("SELECT stage FROM withdrawals")).toEqual([{ stage: "rewrite" }]);
    fail = false;
    await s.withdrawals.tick();
    expect(s.net.revocations.map((call) => call.url)).toEqual(["https://kapi.kakao.com/v1/user/unlink"]);
  });
});

describe("re-joining (AC-017 e, AC-018 f g)", () => {
  it("right after the withdrawal: a new account without records, today's counts go on", async () => {
    const s = await open();
    const a = await s.enter({ sub: "person-a" });
    s.calls.create(a.account.id, CALL, { callAt: IN_TWO_HOURS() });
    expect(s.storage.usage.today().used(a.account.id, "task_create")).toBe(1);
    await s.withdrawals.withdraw(a.account.id, { hangUp: false });
    await s.withdrawals.idle();
    const again = await s.enter({ sub: "person-a" });
    expect(again.account.id).not.toBe(a.account.id);
    expect(s.calls.list(again.account.id)).toEqual([]);
    expect(s.storage.usage.today().used(again.account.id, "task_create")).toBe(1);
  });

  it("while erasing: 409 withdrawal_in_progress and no account made; afterwards a new account", async () => {
    const gate = new Gate();
    const s = await open({ hooks: { beforeStep: (step) => (step === 4 ? gate.promise : Promise.resolve()) } });
    const a = await s.enter({ sub: "person-a" });
    await s.withdrawals.withdraw(a.account.id, { hangUp: false });
    await until(() => s.withdrawals.reached(4));
    expect(await refusal(s.login({ sub: "person-a" }))).toBe("409 withdrawal_in_progress");
    expect(s.count("accounts")).toBe(1);
    gate.open();
    await s.withdrawals.idle();
    expect((await s.login({ sub: "person-a" })).account.id).not.toBe(a.account.id);
  });

  it("while a failed revocation waits: the rest is dropped, and the new login stays", async () => {
    const s = await open();
    s.net.unlink = () => new Response("{}", { status: 500 });
    const a = await s.enter({ sub: "person-a" });
    await s.withdrawals.withdraw(a.account.id, { hangUp: false });
    await s.withdrawals.idle();
    expect(s.net.revocations).toHaveLength(1);
    // Only Kakao's member number, for the unlink that is still to come.
    expect(s.findAnywhere("person-a").filter((name) => !name.startsWith("kolbi.db"))).toEqual(["withdrawals"]);
    const again = await s.enter({ sub: "person-a" });
    expect(s.count("withdrawals")).toBe(0);
    expect(s.findAnywhere("person-a").filter((name) => !name.startsWith("kolbi.db"))).toEqual(["identities"]);
    clock.forward(DAY);
    await s.withdrawals.tick();
    expect(s.net.revocations).toHaveLength(1);
    expect(await s.auth.accounts.view(again.account.id)).toMatchObject({ id: again.account.id });
  });
});

describe("telling the providers (AC-018 a b)", () => {
  it("Apple's token is revoked once, Kakao's link cut once with the admin key", async () => {
    const s = await open();
    s.net.token = () => Response.json({ refresh_token: "apple-refresh-1", id_token: "x.eyJzdWIiOiJhcHBsZS0xIn0.x" });
    const apple = await s.enter({ provider: "apple", sub: "apple-1", code: "code-1" });
    const kakao = await s.enter({ sub: "kakao-1" });
    expect(await s.withdrawals.withdraw(apple.account.id, { hangUp: false })).toEqual({});
    await s.withdrawals.withdraw(kakao.account.id, { hangUp: false });
    await s.withdrawals.idle();
    // The two run side by side; Apple signs its client secret first, so the order is not fixed.
    const toApple = s.net.revocations.find((call) => call.url.startsWith("https://appleid.apple.com/"));
    const toKakao = s.net.revocations.find((call) => call.url.startsWith("https://kapi.kakao.com/"));
    expect(toApple!.url).toBe("https://appleid.apple.com/auth/revoke");
    const form = new URLSearchParams(toApple!.body);
    expect([form.get("token"), form.get("token_type_hint"), form.get("client_id")]).toEqual(["apple-refresh-1", "refresh_token", "com.example.app"]);
    expect(form.get("client_secret")?.split(".")).toHaveLength(3);
    expect(toKakao).toMatchObject({ url: "https://kapi.kakao.com/v1/user/unlink", authorization: "KakaoAK kakao-admin" });
    expect(Object.fromEntries(new URLSearchParams(toKakao!.body))).toEqual({ target_id_type: "user_id", target_id: "kakao-1" });
    expect(s.net.revocations).toHaveLength(2);
    expect(s.findAnywhere("apple-refresh-1")).toEqual([]);
  });

  it("an Apple account without a token is erased all the same, and the answer says to cut it by hand", async () => {
    const s = await open();
    const apple = await s.enter({ provider: "apple", sub: "apple-1" });
    expect(await s.withdrawals.withdraw(apple.account.id, { hangUp: false })).toEqual({ manualRevoke: ["apple"] });
    await s.withdrawals.idle();
    expect(s.findAnywhere(apple.account.id)).toEqual([]);
    expect(s.net.revocations).toEqual([]);
  });

  it("a token that no longer opens (another AUTH_SECRET) is no token", async () => {
    const s = await open();
    const apple = await s.enter({ provider: "apple", sub: "apple-1" });
    s.db.prepare("UPDATE identities SET provider_token = 'v1.broken' WHERE sub = 'apple-1'").run();
    expect(await s.withdrawals.withdraw(apple.account.id, { hangUp: false })).toEqual({ manualRevoke: ["apple"] });
  });

  it("a failure is tried again later, each time later; after 7 days the provider values go anyway", async () => {
    const s = await open();
    s.net.unlink = () => new Response("{}", { status: 503 });
    const a = await s.enter({ sub: "person-a" });
    await s.withdrawals.withdraw(a.account.id, { hangUp: false });
    await s.withdrawals.idle();
    expect(s.net.revocations).toHaveLength(1);
    await s.withdrawals.tick();
    expect(s.net.revocations).toHaveLength(1);
    const gaps: number[] = [];
    for (let last = clock.ms, step = 0; step < 400 && s.count("withdrawals") > 0; step++) {
      clock.forward(60_000);
      const before = s.net.revocations.length;
      await s.withdrawals.tick();
      if (s.net.revocations.length > before) {
        gaps.push(clock.ms - last);
        last = clock.ms;
      }
    }
    clock.forward(7 * DAY);
    await s.withdrawals.tick();
    expect(gaps.length).toBeGreaterThan(2);
    expect(gaps[1]!).toBeGreaterThan(gaps[0]!);
    expect(s.count("withdrawals")).toBe(0);
    expect(s.findAnywhere("person-a")).toEqual([]);
  });
});

describe("accounts that never agreed (AC-004 f)", () => {
  it("go 24 hours after their last login with everything and Kakao's link; an agreement to any version keeps them", async () => {
    const s = await open();
    const never = await s.login({ sub: "never-agreed-1" });
    const old = await s.login({ sub: "old-version" });
    s.db.prepare("INSERT INTO consents VALUES (?, '0', '0', 1, 'then')").run(old.account.id);
    const late = await s.login({ sub: "agrees-later" });
    clock.forward(24 * 60 * 60_000 - 60_000);
    await s.withdrawals.sweepUnconsented();
    expect(s.count("accounts")).toBe(3);
    await s.auth.accounts.consent(late.account.id, { termsVersion: "1", privacyVersion: "1" });
    clock.forward(60_000);
    await s.withdrawals.sweepUnconsented();
    await s.withdrawals.idle();
    expect(s.findAnywhere(never.account.id)).toEqual([]);
    expect(s.findAnywhere("never-agreed-1")).toEqual([]);
    expect(s.count("accounts")).toBe(2);
    // No device holds records of it, so no hash is kept: the app gets session_expired.
    expect(s.count("withdrawn_tokens")).toBe(0);
    expect(await refusal(s.auth.sessions.refresh(never.refreshToken))).toBe("401 session_expired");
    expect(s.net.revocations.map((call) => new URLSearchParams(call.body).get("target_id"))).toEqual(["never-agreed-1"]);
  });

  it("a login within the 24 hours counts from then", async () => {
    const s = await open();
    await s.login({ sub: "never-agreed-1" });
    clock.forward(20 * 60 * 60_000);
    await s.login({ sub: "never-agreed-1" });
    clock.forward(20 * 60 * 60_000);
    await s.withdrawals.sweepUnconsented();
    expect(s.count("accounts")).toBe(1);
  });
});

// PR②c review follow-ups (S-1, N-1..N-5): a step that fails, two runs of one withdrawal, and the order of the clean-up.
describe("a step that fails with something else than a rewrite (S-1)", () => {
  const diskFull = () => Object.assign(new Error("database or disk is full"), { code: "ERR_SQLITE_ERROR", errcode: 13 });

  it("a full disk in step 5: the row stays at erase, the tick finishes it, and the person can join again", async () => {
    const s = await open();
    const a = await s.enter({ sub: "person-a" });
    const erase = vi.spyOn(s.storage, "eraseUser").mockImplementationOnce(() => {
      throw diskFull();
    });
    await s.withdrawals.withdraw(a.account.id, { hangUp: false });
    await s.withdrawals.idle();
    expect(s.rows("SELECT stage FROM withdrawals")).toEqual([{ stage: "erase" }]);
    expect(await refusal(s.login({ sub: "person-a" }))).toBe("409 withdrawal_in_progress");
    // Still closing: no new work of A starts on the records that wait to be erased.
    expect(s.auth.state.closing.has(a.account.id)).toBe(true);
    expect(() => s.calls.create(a.account.id, CALL)).toThrow();
    await s.withdrawals.tick();
    await s.withdrawals.idle();
    expect(erase).toHaveBeenCalledTimes(2);
    expect(s.findAnywhere(a.account.id)).toEqual([]);
    expect(s.count("withdrawals")).toBe(0);
    expect((await s.login({ sub: "person-a" })).account.id).not.toBe(a.account.id);
  });

  it("a failed stop in step 3 is tried again by the tick", async () => {
    const s = await open();
    const a = await s.enter({ sub: "person-a" });
    vi.spyOn(s.calls, "stopUser").mockRejectedValueOnce(diskFull());
    await s.withdrawals.withdraw(a.account.id, { hangUp: false });
    await s.withdrawals.idle();
    expect(s.rows("SELECT stage FROM withdrawals")).toEqual([{ stage: "erase" }]);
    await s.withdrawals.tick();
    await s.withdrawals.idle();
    expect(s.findAnywhere(a.account.id)).toEqual([]);
  });

  it("a withdrawal that is running is not started a second time by the tick", async () => {
    const gate = new Gate();
    const s = await open({ hooks: { beforeStep: (step) => (step === 4 ? gate.promise : Promise.resolve()) } });
    const a = await s.enter({ sub: "person-a" });
    const stop = vi.spyOn(s.calls, "stopUser");
    await s.withdrawals.withdraw(a.account.id, { hangUp: false });
    await until(() => s.withdrawals.reached(4));
    await s.withdrawals.tick();
    gate.open();
    await s.withdrawals.idle();
    expect(stop).toHaveBeenCalledTimes(1);
    expect(s.findAnywhere(a.account.id)).toEqual([]);
  });
});

describe("one try at a time to tell the provider (N-3)", () => {
  it("a tick while step 6 begins does not cut Kakao's link twice", async () => {
    const six = new Gate();
    const answer = new Gate();
    const s = await open({ hooks: { beforeStep: (step) => (step === 6 ? six.promise : Promise.resolve()) } });
    s.net.unlink = async () => {
      await answer.promise;
      return Response.json({ id: 1 });
    };
    const a = await s.enter({ sub: "person-a" });
    await s.withdrawals.withdraw(a.account.id, { hangUp: false });
    await until(() => s.withdrawals.reached(6));
    const ticked = s.withdrawals.tick();
    await new Promise((resolve) => setTimeout(resolve, 20));
    six.open();
    await new Promise((resolve) => setTimeout(resolve, 20));
    answer.open();
    await ticked;
    await s.withdrawals.idle();
    expect(s.net.revocations).toHaveLength(1);
    expect(s.count("withdrawals")).toBe(0);
  });
});

describe("a revocation is marked in the transaction that reads it (S-5)", () => {
  it("a login whose transaction comes right after the read already waits for the revocation", async () => {
    const s = await open();
    const a = await s.enter({ sub: "person-a" });
    const run = s.storage.accounts.run.bind(s.storage.accounts);
    const seen: boolean[] = [];
    vi.spyOn(s.storage.accounts, "run").mockImplementation((work) =>
      run((tx) => {
        let read = false;
        const result = work(new Proxy(tx, { get: (target, key) => (key === "withdrawal" && (read = true), Reflect.get(target, key, target)) }));
        // At the end of the transaction: what a login transaction queued right behind it will see.
        if (read && s.net.revocations.length === 0 && s.rows("SELECT stage FROM withdrawals WHERE stage = 'notify'").length > 0) {
          seen.push(s.auth.state.revoking.size > 0);
        }
        return result;
      }),
    );
    await s.withdrawals.withdraw(a.account.id, { hangUp: false });
    await s.withdrawals.idle();
    expect(s.net.revocations).toHaveLength(1);
    expect(seen).toEqual([true]);
  });
});

describe("the rewrite after the provider values go (N-2)", () => {
  it("fails: the row goes back to rewrite and the tick does it again, without telling the provider twice", async () => {
    let rewrites = 0;
    const s = await open({
      rewrite: () => {
        if (++rewrites === 2) throw new Error("disk full");
      },
    });
    const a = await s.enter({ sub: "person-a" });
    await s.withdrawals.withdraw(a.account.id, { hangUp: false });
    await s.withdrawals.idle();
    expect(s.rows("SELECT stage, revoke_sub FROM withdrawals")).toEqual([{ stage: "rewrite", revoke_sub: null }]);
    await s.withdrawals.tick();
    expect(rewrites).toBe(3);
    expect(s.count("withdrawals")).toBe(0);
    expect(s.net.revocations).toHaveLength(1);
  });
});

describe("the consent check right before the sweep erases (S-4)", () => {
  it("an agreement that lands between the search and the erase keeps the account", async () => {
    const s = await open();
    const late = await s.login({ sub: "agrees-just-now" });
    clock.forward(24 * 60 * 60_000);
    const run = s.storage.accounts.run.bind(s.storage.accounts);
    let calls = 0;
    vi.spyOn(s.storage.accounts, "run").mockImplementation(async (work) => {
      const result = await run(work);
      // Right after unconsentedBefore: the person agrees before the erase transaction.
      if (++calls === 1) s.db.prepare("INSERT INTO consents VALUES (?, '1', '1', 1, 'now')").run(late.account.id);
      return result;
    });
    await s.withdrawals.sweepUnconsented();
    await s.withdrawals.idle();
    expect(s.count("accounts")).toBe(1);
    expect(s.count("withdrawals")).toBe(0);
    expect(s.auth.state.closing.size).toBe(0);
  });
});

describe("withdrawals left by a stopped server run side by side (N-1)", () => {
  it("both reach step 4 before either ends; neither person gets in meanwhile", async () => {
    const never = new Promise<void>(() => undefined);
    const s0 = await open({ hooks: { beforeStep: (at) => (at === 3 ? never : Promise.resolve()) } });
    const a = await s0.enter({ sub: "person-a" });
    const b = await s0.enter({ sub: "person-b" });
    await s0.withdrawals.withdraw(a.account.id, { hangUp: false });
    await s0.withdrawals.withdraw(b.account.id, { hangUp: false });
    s0.crash();
    const gate = new Gate();
    let atFour = 0;
    const s = await open({ hooks: { beforeStep: (at) => (at === 4 ? (atFour++, gate.promise) : Promise.resolve()) } });
    const resumed = s.withdrawals.resume();
    await until(() => atFour === 2);
    expect(await refusal(s.login({ sub: "person-a" }))).toBe("409 withdrawal_in_progress");
    expect(await refusal(s.login({ sub: "person-b" }))).toBe("409 withdrawal_in_progress");
    gate.open();
    await resumed;
    expect(s.findAnywhere(a.account.id)).toEqual([]);
    expect(s.findAnywhere(b.account.id)).toEqual([]);
  });
});

describe("another user's routine change while A is erased (N-4)", () => {
  it("is saved", async () => {
    const gate = new Gate();
    const s = await open();
    const a = await s.enter({ sub: "person-a" });
    const b = await s.enter({ sub: "person-b" });
    const daily = { title: "출석", schedule: { freq: "daily", time: "21:00", tz: "Asia/Seoul" }, openUrl: null } as const;
    await s.routines.create(a.account.id, daily);
    const mine = await s.routines.create(b.account.id, daily);
    const forget = s.runs.forgetUser.bind(s.runs);
    let erasing = false;
    vi.spyOn(s.runs, "forgetUser").mockImplementation(async (...args) => {
      erasing = true;
      await gate.promise;
      return forget(...args);
    });
    await s.withdrawals.withdraw(a.account.id, { hangUp: false });
    await until(() => erasing);
    const changed = await s.routines.pause(b.account.id, mine.id);
    gate.open();
    await s.withdrawals.idle();
    expect(changed.enabled).toBe(false);
    expect(s.rows("SELECT user_id FROM routines").map((row) => row.user_id)).toEqual([b.account.id]);
    expect(JSON.parse(String(s.rows("SELECT json FROM routines")[0]!.json)).enabled).toBe(false);
  });
});

describe("the live connections of an account that never agreed (N-5)", () => {
  it("close as session_revoked: the app goes back to the login screen without the withdrawal message", async () => {
    const s = await open();
    await s.login({ sub: "never-agreed-1" });
    const ended = vi.spyOn(s.auth.streams, "endSession");
    clock.forward(24 * 60 * 60_000);
    await s.withdrawals.sweepUnconsented();
    await s.withdrawals.idle();
    expect(ended.mock.calls.map(([, reason]) => reason)).toEqual(["session_revoked"]);
  });
});

describe("a withdrawal while KAT has not yet answered the call's creation (S-2)", () => {
  it("the call is hung up once KAT answers; a failed hang-up leaves its call id to try again", async () => {
    let answer!: () => void;
    const created = new Promise<void>((resolve) => (answer = resolve));
    const urls: string[] = [];
    const fetch = (async (input: string | URL | Request) => {
      const url = String(input);
      urls.push(url);
      if (url.endsWith("/termination")) return Response.json({ message: "boom" }, { status: 500 });
      await created;
      return Response.json({ result: { callId: "c-late" } });
    }) as typeof globalThis.fetch;
    const kat = new KatCallProvider(
      {
        apiKey: "key",
        groupId: "g-1",
        fromNumber: "07012345678",
        webhookSecret: "secret",
        publicBaseUrl: "https://example.test",
        apiBaseUrl: "https://kat.test/v1",
        realtime: { apiKey: "sk", model: "m", voice: "v" },
        fetch,
        maxCallDurationSec: 600,
      } as ConstructorParameters<typeof KatCallProvider>[0],
      { info: () => undefined, warn: () => undefined } as never,
    );
    const s = await open({ provider: kat, settleMs: 50 });
    const a = await s.enter({ sub: "person-a" });
    const task = s.calls.create(a.account.id, CALL);
    await until(() => s.calls.get(a.account.id, task.id).status === "awaiting_approval");
    // approvePlan waits for the dial, which waits for KAT.
    const approved = s.calls.approvePlan(a.account.id, task.id).catch(() => undefined);
    await until(() => urls.length === 1);
    await s.withdrawals.withdraw(a.account.id, { hangUp: true });
    await new Promise((resolve) => setTimeout(resolve, 20));
    answer();
    await approved;
    await s.withdrawals.idle();
    expect(urls.filter((url) => url.endsWith("/termination"))).toEqual(["https://kat.test/v1/group/g-1/media-stream/calls/c-late/termination"]);
    expect(s.rows("SELECT calls FROM withdrawals").map((row) => JSON.parse(String(row.calls)).map((call: { id: string }) => call.id))).toEqual([["c-late"]]);
    expect(s.findAnywhere(a.account.id)).toEqual([]);
  });
});
