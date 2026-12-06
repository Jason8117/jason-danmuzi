import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { InMemoryRunStore, JsonFileRunStore, retentionDecision, serializeRun } from "./runStore.js";
import { publicRun } from "./runView.js";
import type { AgentRun, RunStep } from "./types.js";

// SPEC-AGENT-001 M2: the run file store, its one serialization point (no place candidates, AC-018g), the public
// view (AC-020a/c field rules, used by M4) and the retention decision (AC-014a/c).

const DAY = 24 * 60 * 60 * 1000;
const T0 = Date.parse("2026-12-06T00:00:00.000Z");
const iso = (ms: number) => new Date(ms).toISOString();

function step(extra: Partial<RunStep> = {}): RunStep {
  return {
    id: "s1",
    index: 0,
    tool: "phone.call",
    args: { target: "라 파스타", goal: "예약 문의", numberSource: "place", placeQuery: "라 파스타 강남" },
    purpose: "전화",
    proposedRisk: "R2",
    risk: "R2",
    riskReasons: ["ai", "tool", "recipient"],
    category: "general",
    status: "awaiting_confirm",
    evidence: [],
    confirm: {
      id: "c1",
      risk: "R2",
      question: "전화할까요?",
      preview: "예약 문의",
      call: {
        source: "place",
        sourceLabel: "장소 검색: 라 파스타 강남",
        candidates: [
          { label: "라 파스타 강남점", number: "+82211110001" },
          { label: "라 파스타 역삼점", number: "+82211110002" },
          { label: "라 파스타 선릉점", number: "+82211110003" },
        ],
      },
      status: "pending",
      requestedAt: iso(T0),
      expiresAt: iso(T0 + 600_000),
    },
    ...extra,
  };
}

function run(extra: Partial<AgentRun> = {}): AgentRun {
  return {
    id: "11111111-1111-4111-8111-111111111111",
    version: 3,
    planVersion: 1,
    status: "awaiting_confirm",
    request: "라 파스타에 예약 문의 전화해 줘",
    language: "ko",
    steps: [step()],
    records: [],
    replans: 0,
    createdAt: iso(T0),
    updatedAt: iso(T0),
    approvedFingerprints: { list: ["f"], levels: [{ risk: "R2", category: "general" }], usedUpTo: 0, approvedBy: "user", declined: [] },
    requestNumbers: ["+82299990000"],
    promptTags: { plan: "agent-plan@1#00000000" },
    ...extra,
  };
}

describe("serializeRun (the one place runs.json is shaped)", () => {
  it("drops place candidates and keeps everything else, without touching the live run (AC-018g)", () => {
    const live = run();
    const saved = serializeRun(live);
    expect(saved.steps[0]!.confirm!.call).toEqual({ source: "place", sourceLabel: "장소 검색: 라 파스타 강남" });
    expect(JSON.stringify(saved)).not.toContain("+8221111000");
    expect(saved.requestNumbers).toEqual(["+82299990000"]);
    expect(saved.approvedFingerprints).toEqual(live.approvedFingerprints);
    expect(live.steps[0]!.confirm!.call!.candidates).toHaveLength(3);
  });

  it("keeps the chosen number once confirmed", () => {
    const chosen = run({
      steps: [
        step({
          status: "done",
          confirm: { ...step().confirm!, status: "approved", call: { source: "place", sourceLabel: "장소 검색: 라 파스타 강남", number: "+82211110002" } },
        }),
      ],
    });
    expect(serializeRun(chosen).steps[0]!.confirm!.call!.number).toBe("+82211110002");
  });
});

describe("publicRun", () => {
  it("removes internal fields and shows candidates only while the confirmation is pending (AC-018g, AC-020a)", () => {
    const view = publicRun(run());
    expect(view).not.toHaveProperty("approvedFingerprints");
    expect(view).not.toHaveProperty("requestNumbers");
    expect(view).not.toHaveProperty("promptTags");
    expect(view.steps[0]!.confirm!.call!.candidates).toHaveLength(3);

    const closed = run();
    closed.steps[0]!.confirm!.status = "expired";
    expect(publicRun(closed).steps[0]!.confirm!.call).not.toHaveProperty("candidates");
  });
});

describe("InMemoryRunStore", () => {
  it("lists newest first, gets, deletes", () => {
    const store = new InMemoryRunStore();
    store.save(run({ id: "a", createdAt: iso(T0) }));
    store.save(run({ id: "b", createdAt: iso(T0 + 1000) }));
    expect(store.list().map((r) => r.id)).toEqual(["b", "a"]);
    expect(store.get("a")?.id).toBe("a");
    expect(store.delete("a")).toBe(true);
    expect(store.delete("a")).toBe(false);
    expect(store.get("a")).toBeUndefined();
  });
});

describe("JsonFileRunStore", () => {
  let dir: string;
  afterEach(() => rmSync(dir, { recursive: true, force: true }));

  it("writes through serializeRun atomically and reads back (REQ-001, AC-018g)", async () => {
    dir = mkdtempSync(join(tmpdir(), "runs-"));
    const path = join(dir, "nested", "runs.json");
    const store = await JsonFileRunStore.open(path, { debounceMs: 1 });
    expect(store.list()).toEqual([]);
    store.save(run());
    await store.flush();
    const text = readFileSync(path, "utf8");
    expect(text).not.toContain("+8221111000");
    expect(text).not.toContain("candidates");

    const reopened = await JsonFileRunStore.open(path);
    expect(reopened.get(run().id)?.steps[0]!.confirm!.call).toEqual({ source: "place", sourceLabel: "장소 검색: 라 파스타 강남" });
  });

  it("logs a failed write with the path and error code only, and retries", async () => {
    dir = mkdtempSync(join(tmpdir(), "runs-"));
    const path = join(dir, "runs.json");
    const lines: object[] = [];
    let fail = true;
    const fs = {
      readFile: async () => {
        throw Object.assign(new Error("missing"), { code: "ENOENT" });
      },
      writeFile: async (p: string, data: string) => {
        if (fail) throw Object.assign(new Error("secret body"), { code: "ENOSPC" });
        writeFileSync(p, data);
      },
      rename: async (from: string, to: string) => writeFileSync(to, readFileSync(from)),
      mkdir: async () => undefined,
    };
    const log = { info: () => {}, warn: () => {}, error: (obj: object) => lines.push(obj) };
    const store = await JsonFileRunStore.open(path, { fs, logger: log, debounceMs: 1, retryMs: 5 });
    store.save(run());
    await expect(store.flush()).rejects.toThrow();
    expect(lines).toEqual([{ path, code: "ENOSPC" }]);
    fail = false;
    await store.flush();
    expect(readFileSync(path, "utf8")).toContain(run().id);
  });
});

describe("retentionDecision (AC-014a, AC-014c)", () => {
  const limits = { recordDays: 30, idleDays: 7 };
  it.each([
    ["completed 31 days ago", run({ status: "completed", endedAt: iso(T0 - 31 * DAY) }), "delete"],
    ["completed 29 days ago", run({ status: "completed", endedAt: iso(T0 - 29 * DAY) }), "keep"],
    ["refused 31 days ago", run({ status: "refused", endedAt: iso(T0 - 31 * DAY) }), "delete"],
    ["awaiting plan approval, 8 idle days", run({ status: "awaiting_plan_approval", updatedAt: iso(T0 - 8 * DAY) }), "idle"],
    ["waiting for the user, 8 idle days", run({ status: "waiting_user", updatedAt: iso(T0 - 8 * DAY) }), "idle"],
    ["awaiting plan approval, 6 idle days", run({ status: "awaiting_plan_approval", updatedAt: iso(T0 - 6 * DAY) }), "keep"],
    ["running for 8 days (a call, not idle)", run({ status: "running", updatedAt: iso(T0 - 8 * DAY) }), "keep"],
  ] as const)("%s → %s", (_name, value, expected) => {
    expect(retentionDecision(value, new Date(T0), limits)).toBe(expected);
  });
});
