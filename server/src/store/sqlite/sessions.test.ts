import { mkdtempSync, readdirSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { Clock, DAY, openAccounts } from "./__fixtures__/accountsHarness.js";

// SPEC-AUTH-001 REQ-005~007, design.md §3.2 (AC-005, AC-006, AC-007 a): Kolbi's own tokens on the real database.

type Server = Awaited<ReturnType<typeof openAccounts>>;
let dir: string;
let clock: Clock;
let s: Server;
beforeEach(async () => {
  dir = mkdtempSync(join(tmpdir(), "sessions-"));
  clock = new Clock();
  s = await openAccounts(join(dir, "kolbi.db"), clock);
});
afterEach(() => {
  vi.useRealTimers();
  s.close();
  rmSync(dir, { recursive: true, force: true });
});

const REVOKED = { statusCode: 401, code: "session_revoked" };
const EXPIRED = { statusCode: 401, code: "session_expired" };
const TOKEN_EXPIRED = { statusCode: 401, code: "token_expired" };
const refused = (work: Promise<unknown>, with_: object) => expect(work).rejects.toMatchObject(with_);

describe("lifetimes (AC-005)", () => {
  it("an access token works for 30 minutes, then says token_expired", async () => {
    const { accessToken, accessExpiresAt } = await s.login();
    expect(Date.parse(accessExpiresAt)).toBe(clock.ms + 30 * 60_000);
    clock.forward(30 * 60_000 - 1);
    expect(await s.use(accessToken)).toMatchObject({ tenantId: "first-party", appId: "kolbi-app", via: "user-session" });
    clock.forward(1);
    await refused(s.use(accessToken), TOKEN_EXPIRED);
  });

  it("a login lasts 90 days after its last refresh, and each refresh starts the days again", async () => {
    const first = await s.login();
    clock.forward(89 * DAY);
    const second = await s.sessions.refresh(first.refreshToken);
    clock.forward(89 * DAY);
    const third = await s.sessions.refresh(second.refreshToken);
    clock.forward(91 * DAY);
    await refused(s.sessions.refresh(third.refreshToken), EXPIRED);
    // Being late is no theft: the login is not marked as ended.
    expect(s.db.prepare("SELECT revoked_at FROM sessions").get()).toEqual({ revoked_at: null });
  });

  it("an unknown refresh token is session_expired, an unknown access token and other headers are nobody", async () => {
    const { accessToken } = await s.login();
    await refused(s.sessions.refresh("made-up"), EXPIRED);
    expect(await s.use("made-up")).toBeNull();
    const ask = (headers: Record<string, string>, url = "/v1/stream") => s.sessions.authenticate({ headers, url });
    expect(await ask({})).toBeNull();
    expect(await ask({ authorization: accessToken })).toBeNull();
    // A token in the address is never read.
    expect(await ask({}, `/v1/stream?token=${accessToken}`)).toBeNull();
  });

  it("no file of the database holds a token, only hashes (b)", async () => {
    const first = await s.login();
    await s.use(first.accessToken);
    const second = await s.sessions.refresh(first.refreshToken);
    const bytes = readdirSync(dir).map((file) => readFileSync(join(dir, file), "latin1")).join();
    expect(bytes).toContain("person-1"); // the search finds what is there
    for (const token of [first.accessToken, first.refreshToken, second.accessToken, second.refreshToken]) {
      expect(token).toMatch(/^[A-Za-z0-9_-]{43}$/);
      expect(bytes).not.toContain(token);
    }
  });

  it("records of an ended login go 90 days after it ended; a living login keeps its old pairs", async () => {
    const ended = await s.login({ sub: "ended" });
    await s.sessions.end((await s.use(ended.accessToken))!.session!.id);
    await s.login({ sub: "idle" });
    let living = await s.login({ sub: "living" });
    const oldest = living.refreshToken;
    for (let day = 0; day < 85; day += 1) {
      clock.forward(DAY);
      living = { ...living, ...(await s.sessions.refresh(living.refreshToken)) };
    }
    await s.accounts.challenge("kakao");
    expect(s.count("sessions")).toBe(3);
    clock.forward(6 * DAY);
    await s.accounts.challenge("kakao");
    expect(s.count("sessions")).toBe(2);
    await s.sessions.refresh(living.refreshToken);
    clock.forward(90 * DAY);
    await s.accounts.challenge("kakao");
    expect(s.count("sessions")).toBe(1);
    expect(s.count("token_pairs")).toBe(87);
    await refused(s.sessions.refresh(oldest), REVOKED);
  });
});

describe("refresh (AC-006)", () => {
  it("gives a new pair and refuses the previous access token (a)", async () => {
    const first = await s.login();
    const second = await s.sessions.refresh(first.refreshToken);
    expect(new Set([first.accessToken, first.refreshToken, second.accessToken, second.refreshToken]).size).toBe(4);
    await refused(s.use(first.accessToken), TOKEN_EXPIRED);
    expect(await s.use(second.accessToken)).not.toBeNull();
  });

  it.each([30_000, 61_000, DAY])("a lost answer: the old token gets another pair %i ms later (b)", async (wait) => {
    const first = await s.login();
    await s.use(first.accessToken);
    const lost = await s.sessions.refresh(first.refreshToken);
    clock.forward(wait);
    const again = await s.sessions.refresh(first.refreshToken);
    await refused(s.use(lost.accessToken), TOKEN_EXPIRED);
    expect(await s.use(again.accessToken)).not.toBeNull();
    expect(s.logs).toEqual([{ data: { count: 1 }, message: "New tokens were given for a replaced refresh token" }]);
  });

  it("a discarded refresh token also gets another pair while no later one was used, and then the first one ends the login (b)", async () => {
    const p1 = await s.login();
    const p2 = await s.sessions.refresh(p1.refreshToken);
    await s.sessions.refresh(p1.refreshToken); // p3, never used; p2 is discarded
    await refused(s.use(p2.accessToken), TOKEN_EXPIRED);
    const p4 = await s.sessions.refresh(p2.refreshToken);
    expect(await s.use(p4.accessToken)).not.toBeNull();
    await refused(s.sessions.refresh(p1.refreshToken), REVOKED);
    await refused(s.use(p4.accessToken), REVOKED);
    await refused(s.sessions.refresh(p4.refreshToken), REVOKED);
  });

  it.each([
    ["a request or a connection with the new access token", (pair: { accessToken: string }) => s.use(pair.accessToken)],
    ["a refresh with the new refresh token", (pair: { refreshToken: string }) => s.sessions.refresh(pair.refreshToken)],
  ])("after %s the old token ends that login only (c)", async (_name, useIt) => {
    const first = await s.login();
    const otherPhone = await s.login();
    const second = await s.sessions.refresh(first.refreshToken);
    await useIt(second as never);
    await refused(s.sessions.refresh(first.refreshToken), REVOKED);
    for (const { accessToken } of [first, second]) await refused(s.use(accessToken), REVOKED);
    for (const { refreshToken } of [first, second]) await refused(s.sessions.refresh(refreshToken), REVOKED);
    expect(await s.use(otherPhone.accessToken)).not.toBeNull();
    await s.sessions.refresh(otherPhone.refreshToken);
  });

  it("a use is found however many pairs ago it was", async () => {
    const first = await s.login();
    const second = await s.sessions.refresh(first.refreshToken);
    await s.use(second.accessToken);
    const third = await s.sessions.refresh(second.refreshToken);
    await s.sessions.refresh(second.refreshToken); // the third pair was lost, unused
    await refused(s.sessions.refresh(first.refreshToken), REVOKED);
    await refused(s.sessions.refresh(third.refreshToken), REVOKED);
  });

  it("the same token twice at once leaves one working pair (d)", async () => {
    const first = await s.login();
    const pairs = await Promise.all([s.sessions.refresh(first.refreshToken), s.sessions.refresh(first.refreshToken)]);
    const answers = await Promise.allSettled(pairs.map((pair) => s.use(pair.accessToken)));
    expect(answers.map((answer) => answer.status).sort()).toEqual(["fulfilled", "rejected"]);
  });

  it("a thief who refreshed first is thrown out when the owner comes with the old token (e)", async () => {
    const owner = await s.login();
    const thief = await s.sessions.refresh(owner.refreshToken);
    await s.use(thief.accessToken);
    await refused(s.sessions.refresh(owner.refreshToken), REVOKED);
    await refused(s.use(thief.accessToken), REVOKED);
    await refused(s.sessions.refresh(thief.refreshToken), REVOKED);
  });

  it("whether a pair was used survives a restart (f)", async () => {
    const restart = async () => {
      s.close();
      s = await openAccounts(join(dir, "kolbi.db"), clock);
    };
    const first = await s.login();
    await s.sessions.refresh(first.refreshToken);
    await restart();
    const again = await s.sessions.refresh(first.refreshToken);
    await s.use(again.accessToken);
    await restart();
    await refused(s.sessions.refresh(first.refreshToken), REVOKED);
  });

  it("reuse is seen before expiry: the owner's token of day 91 ends the thief's living login (g)", async () => {
    const owner = await s.login();
    let thief = await s.sessions.refresh(owner.refreshToken);
    for (const days of [30, 30, 31]) {
      clock.forward(days * DAY);
      thief = await s.sessions.refresh(thief.refreshToken);
    }
    await refused(s.sessions.refresh(owner.refreshToken), REVOKED);
    await refused(s.use(thief.accessToken), REVOKED);
    await refused(s.sessions.refresh(thief.refreshToken), REVOKED);
  });

  it("reuse is seen before expiry also when the whole login has expired (g)", async () => {
    const owner = await s.login();
    const thief = await s.sessions.refresh(owner.refreshToken);
    await s.use(thief.accessToken);
    clock.forward(91 * DAY);
    await refused(s.sessions.refresh(owner.refreshToken), REVOKED);
  });

  it("a login with the old token of this phone ends the old login, whatever state the token is in (h)", async () => {
    const otherPhone = await s.login();
    const current = await s.login();
    const replaced = await s.login();
    const replacedNext = await s.sessions.refresh(replaced.refreshToken);
    for (const [old, living] of [
      [current.refreshToken, current],
      [replaced.refreshToken, replacedNext],
    ] as const) {
      expect((await s.login({ previous: old })).accessToken).toBeTruthy();
      await refused(s.use(living.accessToken), REVOKED);
      await refused(s.sessions.refresh(living.refreshToken), REVOKED);
    }
    expect(await s.use(otherPhone.accessToken)).not.toBeNull();
    clock.forward(91 * DAY);
    await s.login({ previous: otherPhone.refreshToken });
    await refused(s.sessions.refresh(otherPhone.refreshToken), REVOKED);
    expect((await s.login({ previous: "made-up" })).accessToken).toBeTruthy();
  });

  it("a failed login leaves the old login as it was (h)", async () => {
    const old = await s.login();
    await refused(s.login({ previous: old.refreshToken, nonce: "another" }), { code: "invalid_login" });
    expect(await s.use(old.accessToken)).not.toBeNull();
  });

  it("at most ten refreshes a minute for one login; another login is not affected (AC-025 b)", async () => {
    let pair = await s.login();
    const other = await s.login();
    for (let n = 0; n < 10; n += 1) pair = { ...pair, ...(await s.sessions.refresh(pair.refreshToken)) };
    clock.forward(20_000);
    await refused(s.sessions.refresh(pair.refreshToken), { statusCode: 429, retryAfterSec: 40 });
    await s.sessions.refresh(other.refreshToken);
    // A refusal costs nothing: the token still works a minute later.
    clock.forward(40_000);
    await s.sessions.refresh(pair.refreshToken);
  });
});

describe("live connections (AC-007 a, AC-009 d)", () => {
  const connect = async (accessToken: string) => {
    const end = vi.fn();
    const detach = s.streams.attach((await s.use(accessToken))!.session!, end);
    return { end, detach };
  };

  it("close with their login, however it ends, and not with another phone's", async () => {
    const other = await connect((await s.login()).accessToken);
    const loggedOut = await s.login();
    const one = await connect(loggedOut.accessToken);
    const two = await connect(loggedOut.accessToken);
    await s.sessions.end((await s.use(loggedOut.accessToken))!.session!.id);
    expect(one.end.mock.calls).toEqual([["session_revoked"]]);
    expect(two.end.mock.calls).toEqual([["session_revoked"]]);

    const stolen = await s.login();
    const next = await s.sessions.refresh(stolen.refreshToken);
    const thief = await connect(next.accessToken);
    await refused(s.sessions.refresh(stolen.refreshToken), REVOKED);
    expect(thief.end.mock.calls).toEqual([["session_revoked"]]);

    const old = await s.login();
    const oldPhone = await connect(old.accessToken);
    await s.login({ previous: old.refreshToken });
    expect(oldPhone.end.mock.calls).toEqual([["session_revoked"]]);
    expect(other.end).not.toHaveBeenCalled();
    other.detach();
  });

  it("a refresh keeps them; they close when the token they came with would have expired", async () => {
    vi.useFakeTimers();
    const first = await s.login();
    clock.forward(10 * 60_000);
    const { end } = await connect(first.accessToken);
    await s.sessions.refresh(first.refreshToken);
    vi.advanceTimersByTime(20 * 60_000 - 1);
    expect(end).not.toHaveBeenCalled();
    vi.advanceTimersByTime(1);
    expect(end.mock.calls).toEqual([["token_expired"]]);
    expect(vi.getTimerCount()).toBe(0);
  });

  it("one that arrives after its login ended, or after its token expired, is closed at once", async () => {
    const session = (await s.use((await s.login()).accessToken))!.session!;
    await s.sessions.end(session.id);
    const late = vi.fn();
    s.streams.attach(session, late);
    expect(late.mock.calls).toEqual([["session_revoked"]]);
    const expired = vi.fn();
    s.streams.attach({ id: "other", accessExpiresAt: clock.ms }, expired);
    expect(expired.mock.calls).toEqual([["token_expired"]]);
  });

  it("one that closed on its own is forgotten", async () => {
    vi.useFakeTimers();
    const { accessToken } = await s.login();
    const { end, detach } = await connect(accessToken);
    detach();
    await s.sessions.end((await s.use(accessToken))!.session!.id);
    vi.advanceTimersByTime(DAY);
    expect(end).not.toHaveBeenCalled();
    expect(s.streams.size).toBe(0);
  });
});
