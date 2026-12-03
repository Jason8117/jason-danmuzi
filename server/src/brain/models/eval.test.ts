import { cpSync, mkdtempSync, readdirSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { afterEach, describe, expect, it, vi } from "vitest";
import { formatScores, mentionScore, readFixtures, runLive, runOffline, sameTime } from "./eval.js";
import { main } from "./evalCli.js";

const EVAL_DIR = fileURLToPath(new URL("../../../eval/", import.meta.url));

afterEach(() => {
  vi.unstubAllGlobals();
});

describe("eval fixtures (SPEC-SRV-001 AC-024)", () => {
  it("has five files of at least 10 rows; intake has person rows and both callAt directions", async () => {
    for (const task of ["intake", "entities", "relevance", "approval", "summarize"] as const) {
      expect((await readFixtures(EVAL_DIR, task)).length, task).toBeGreaterThanOrEqual(10);
    }
    const intake = await readFixtures(EVAL_DIR, "intake");
    expect(intake.filter((f) => f.expect.targetKind === "person").length).toBeGreaterThanOrEqual(3);
    expect(intake.filter((f) => f.expect.callAt !== null).length).toBeGreaterThanOrEqual(5);
    const errandOnly = intake.filter((f) => f.expect.callAt === null && (f.expect.mentions as { kind: string }[]).some((m) => m.kind === "time"));
    expect(errandOnly.length).toBeGreaterThanOrEqual(5);
    const texts = intake.map((f) => f.input.text);
    expect(texts).toContain("내일 저녁 7시 예약해 줘");
    expect(texts).toContain("3시에 가능한지 물어봐 줘");
  });
});

describe("summary next actions in the eval set (SPEC-CHAT-003 M2)", () => {
  it("has rows that expect nextActions kinds, and the recorded answers carry them", async () => {
    const summarize = await readFixtures(EVAL_DIR, "summarize");
    const rows = summarize.filter((f) => Array.isArray(f.expect.nextActions));
    expect(rows.length).toBeGreaterThanOrEqual(3);
    // Owner web review 2026-12-03: a one-time reminder before an appointment is not set_reminder.
    const oneTime = summarize.find((f) => f.id === "s13");
    expect(oneTime?.expect.nextActions).toEqual(["add_calendar"]);
    const scores = await runOffline(EVAL_DIR, ["summarize"]);
    expect(scores[0]!.fieldErrors).toEqual({});
  });
});

describe("offline eval (SPEC-SRV-001 AC-024)", () => {
  it("scores the recorded answers with no network and counts callAt false positives and misses apart", async () => {
    const fetchMock = vi.fn(async () => {
      throw new Error("network must not be used");
    });
    vi.stubGlobal("fetch", fetchMock);

    const scores = await runOffline(EVAL_DIR);

    expect(fetchMock).not.toHaveBeenCalled();
    const intake = scores.find((s) => s.task === "intake")!;
    expect(intake.callAt).toEqual({ falsePositive: 1, miss: 1 });
    expect(intake.correct).toBe(intake.rows - 2);
    expect(intake.fieldErrors).toEqual({ callAt: 2 });
    for (const s of scores.filter((s) => s.task !== "intake")) expect(s.correct, s.task).toBe(s.rows);
    expect(formatScores(scores)).toContain("callAt fp/miss");
  });

  it("the CLI's --offline prints the table and exits 0; bad arguments exit 2", async () => {
    vi.stubGlobal("fetch", vi.fn());
    const out: string[] = [];
    expect(await main(["--offline"], {}, (line) => out.push(line))).toBe(0);
    expect(out.join("\n")).toContain("intake");
    expect(await main(["--offline", "--task", "nope"], {}, () => {})).toBe(2);
    expect(await main(["--live", "--task", "intake"], {}, () => {})).toBe(2);
    expect(await main([], {}, () => {})).toBe(2);
  });
});

describe("scoring rules (design.md §9)", () => {
  it("compares times as instants and mentions as (kind, value) sets", () => {
    expect(sameTime("2026-12-02T10:00:00+09:00", "2026-12-02T01:00:00Z")).toBe(true);
    expect(sameTime(null, null)).toBe(true);
    expect(sameTime(null, "2026-12-02T10:00:00+09:00")).toBe(false);
    expect(mentionScore([], [])).toEqual({ precision: 1, recall: 1 });
    expect(mentionScore([{ kind: "amount", value: 10000 }], [{ kind: "amount", value: "10000" }])).toEqual({ precision: 1, recall: 1 });
    expect(mentionScore([{ kind: "amount", value: 10000 }], [])).toEqual({ precision: 0, recall: 0 });
    expect(
      mentionScore(
        [{ kind: "time", value: "2026-12-02T10:00:00+09:00" }],
        [
          { kind: "time", value: "2026-12-02T01:00:00Z" },
          { kind: "amount", value: "5" },
        ],
      ),
    ).toEqual({ precision: 0.5, recall: 1 });
  });
});

describe("--live (owner only; here with a fake fetch)", () => {
  it("skips providers without a key, saves answers under recorded/<provider>-<model>/, never writes keys or request text", async () => {
    const dir = mkdtempSync(join(tmpdir(), "srv001-eval-"));
    const KEY = "sk-live-DO-NOT-LOG-9917";
    try {
      cpSync(join(EVAL_DIR, "fixtures"), join(dir, "fixtures"), { recursive: true });
      const fetchMock = vi.fn(async (url: string, init: RequestInit) => {
        expect(url).toBe("https://api.openai.com/v1/chat/completions");
        expect((init.headers as Record<string, string>).Authorization).toBe(`Bearer ${KEY}`);
        return new Response(
          JSON.stringify({ choices: [{ message: { content: JSON.stringify({ relevant: true, located: true }) } }], usage: { total_tokens: 42 } }),
          { status: 200 },
        );
      });
      vi.stubGlobal("fetch", fetchMock);
      const out: string[] = [];

      const scores = await runLive({
        evalDir: dir,
        task: "relevance",
        route: [
          { provider: "anthropic", model: "m-a" },
          { provider: "openai", model: "m-o" },
        ],
        env: { OPENAI_API_KEY: KEY },
        out: (line) => out.push(line),
      });

      expect(out).toEqual(["skip anthropic:m-a (ANTHROPIC_API_KEY is not set)"]);
      expect(scores).toHaveLength(1);
      expect(scores[0]!.tokens).toBe(420);
      expect(scores[0]!.latencyMs).toBeDefined();
      expect(fetchMock).toHaveBeenCalledTimes(10);
      expect(readdirSync(join(dir, "recorded"))).toEqual(["openai-m-o"]);
      const saved = readFileSync(join(dir, "recorded", "openai-m-o", "relevance.jsonl"), "utf8");
      expect(saved.trim().split("\n")).toHaveLength(10);
      const everything = saved + out.join("\n") + formatScores(scores);
      expect(everything).not.toContain(KEY);
      expect(everything).not.toContain("강남역 파스타집");
      expect(everything).not.toContain("판교서울정형외과");
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });
});

describe("contactQueries rows (SPEC-SCHED-001 AC-011)", () => {
  it("has person rows with titles and a name, plus a business row, and scores the first value", async () => {
    vi.stubGlobal("fetch", vi.fn());
    const intake = await readFixtures(EVAL_DIR, "intake");
    const rows = intake.filter((f) => Array.isArray(f.expect.contactQueries));
    expect(rows.length).toBeGreaterThanOrEqual(4);
    expect(rows.some((f) => f.expect.targetKind === "business")).toBe(true);
    const scores = await runOffline(EVAL_DIR, ["intake"]);
    expect(scores[0]!.contactQueries).toEqual({ rows: rows.length, hits: rows.length });
    expect(formatScores(scores)).toContain(`contactQueries first: ${rows.length}/${rows.length}`);
  });
});
