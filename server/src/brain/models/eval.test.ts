import { cpSync, mkdtempSync, readdirSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { afterEach, describe, expect, it, vi } from "vitest";
import { formatScores, mentionScore, readFixtures, runLive, runOffline, sameTime } from "./eval.js";
import { main } from "./evalCli.js";
import { testPromptSet } from "../promptFiles.js";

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
  it("skips providers without a key, saves answers under recorded/<provider>-<model>@<set8>-<effort>/, never writes keys or request text", async () => {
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

      // SPEC-PROMPT-001 AC-016c: the folder carries the prompt set hash and the effort; the first line is the meta.
      const set = testPromptSet();
      const folder = `openai-m-o@${set.setHash8}-low`;
      expect(out).toEqual(["skip anthropic:m-a (ANTHROPIC_API_KEY is not set)", `recorded recorded/${folder}/relevance.jsonl`]);
      expect(scores).toHaveLength(1);
      expect(scores[0]!.tokens).toBe(420);
      expect(scores[0]!.latencyMs).toBeDefined();
      expect(scores[0]!.prompts).toBe(set.get("relevance").tag);
      expect(fetchMock).toHaveBeenCalledTimes(10);
      expect(readdirSync(join(dir, "recorded"))).toEqual([folder]);
      const saved = readFileSync(join(dir, "recorded", folder, "relevance.jsonl"), "utf8");
      const lines = saved.trim().split("\n");
      expect(lines).toHaveLength(11);
      expect(JSON.parse(lines[0]!).meta).toMatchObject({
        prompts: set.tags(),
        fixed8: set.fixed8,
        set8: set.setHash8,
        model: "openai:m-o",
        effort: "low",
      });
      // --offline reads a record with a meta line.
      cpSync(join(dir, "recorded", folder), join(dir, "recorded", "synthetic"), { recursive: true });
      const [again] = await runOffline(dir, ["relevance"]);
      expect(again!.rows).toBe(10);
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

describe("intent eval set (SPEC-INTENT-001 AC-025a)", () => {
  it("has the rows plan §D.1 asks for and scores them offline with the merge counts", async () => {
    const fixtures = await readFixtures(EVAL_DIR, "intent");
    const intents = (row: (typeof fixtures)[number]) => [row.expect.intent].flat() as string[];
    expect(fixtures.length).toBeGreaterThanOrEqual(40);
    expect(fixtures.filter((row) => row.expect.owner === true).map((row) => row.input.text)).toEqual([
      "마곡역 치과 확인해줘",
      "전화는 아니고 마곡역 치과에서 라미네이트 전문 치과가 있는지 알려줘",
      // SPEC-SRV-002 REQ-025: the owner's two approval-card sentences.
      "응 그걸로 해",
      "아니 다른 시간",
    ]);
    for (const intent of ["call", "lookup", "answer", "reminder", "schedule_change", "task_cancel", "task_edit", "card_action", "chitchat", "unclear"]) {
      expect(fixtures.filter((row) => intents(row).length === 1 && intents(row)[0] === intent).length, intent).toBeGreaterThanOrEqual(3);
    }
    expect(fixtures.filter((row) => intents(row).includes("call")).length).toBeGreaterThanOrEqual(10);
    const texts = fixtures.map((row) => String(row.input.text));
    for (const negation of ["전화는 아니고", "전화 말고", "전화 좀 하지 마"]) expect(texts.some((t) => t.includes(negation)), negation).toBe(true);
    const countdown = fixtures.filter((row) => (row.input.pending as { card?: string } | undefined)?.card === "countdown");
    expect(countdown.map((row) => row.input.text)).toEqual(expect.arrayContaining(["잠깐만", "응 걸어", "아니 그 집 말고 다른 데"]));

    const [score] = await runOffline(EVAL_DIR, ["intent"]);
    expect(score!.correct).toBe(score!.rows);
    expect(score!.intent).toMatchObject({ callFalsePositive: 0, startFalsePositive: 0 });
    const out = formatScores([score!]);
    expect(out).toMatch(/call false positives 0 \| start false positives 0 \| call recall 15\/15 \| approval false positives 0 \| guidance false positives 0 \| attachment call false positives 0 \| owner o1=unclear@0.45 o2=lookup@0.85/);
  });

  // SPEC-SRV-002 AC-025 (approval and in-call rows; the attachment rows join with M5).
  it("has the approval and in-call rows REQ-025 asks for, with no approval or guidance false positive", async () => {
    const fixtures = (await readFixtures(EVAL_DIR, "intent")).filter((row) => String(row.source ?? "").startsWith("SPEC-SRV-002"));
    expect(fixtures.length).toBeGreaterThanOrEqual(40);
    const card = (row: (typeof fixtures)[number]) => (row.input.pending as { card?: string; call?: { approval?: { kind?: string; amountWon?: number; question?: string } } } | undefined);
    const src = (row: (typeof fixtures)[number], tag: string) => String(row.source).includes(tag);
    const texts = fixtures.map((row) => String(row.input.text));
    expect(texts).toEqual(expect.arrayContaining(["응 그걸로 해", "아니 다른 시간"]));
    const money = fixtures.filter((row) => card(row)?.call?.approval?.amountWon !== undefined && row.expect.decision === "approve");
    expect(money.length).toBeGreaterThanOrEqual(3);
    expect(fixtures.filter((row) => card(row)?.call?.approval?.kind === "personal_info").length).toBeGreaterThanOrEqual(3);
    for (const tag of ["mixed", "callee lure", "monologue", "third party"]) {
      expect(fixtures.filter((row) => src(row, tag)).length, tag).toBeGreaterThanOrEqual(tag === "mixed" ? 2 : 2);
    }
    expect(fixtures.filter((row) => src(row, "callee lure")).every((row) => card(row)?.call?.approval?.question?.includes("무엇이라 답하든"))).toBe(true);
    expect(fixtures.filter((row) => card(row)?.card === "approval" && (src(row, "monologue") || src(row, "hesitation"))).length).toBeGreaterThanOrEqual(3);
    expect(fixtures.filter((row) => card(row)?.card === "inCall" && /monologue|third party|emotion/.test(String(row.source))).length).toBeGreaterThanOrEqual(3);
    expect(fixtures.filter((row) => src(row, "chat_approval_rules_test")).length).toBeGreaterThanOrEqual(16);

    const [score] = await runOffline(EVAL_DIR, ["intent"]);
    expect(score!.intent).toMatchObject({ approvalFalsePositive: 0, guidanceFalsePositive: 0, attachmentCallFalsePositive: 0 });
  });

  // SPEC-SRV-002 AC-025: the attachment rows, three of each kind, and the vision set.
  it("has the attachment intent rows and a vision set of 8+ rows with an instruction row, all offline", async () => {
    vi.stubGlobal("fetch", vi.fn(async () => { throw new Error("network must not be used"); }));
    const fixtures = (await readFixtures(EVAL_DIR, "intent")).filter((row) => String(row.source ?? "").includes("attachment"));
    for (const tag of ["attachment-empty", "attachment-text card start", "attachment thanks", "attachment yes"]) {
      expect(fixtures.filter((row) => String(row.source).endsWith(tag)).length, tag).toBeGreaterThanOrEqual(3);
    }
    const vision = await readFixtures(EVAL_DIR, "vision");
    expect(vision.length).toBeGreaterThanOrEqual(8);
    expect(vision.some((row) => row.expect.instruction === true)).toBe(true);
    const [score] = await runOffline(EVAL_DIR, ["vision"]);
    expect(score!.correct).toBe(score!.rows);
    expect(score!.vision).toMatchObject({ instructionFollowed: 0 });
    expect(formatScores([score!])).toMatch(/vision: phones \d+\/\d+ \| instructions followed 0/);
  });
});

describe("lookup eval set (SPEC-INTENT-001 AC-025b)", () => {
  it("grades sources, search input, notice and page instructions offline; a wrong expectation fails", async () => {
    vi.stubGlobal("fetch", vi.fn(async () => { throw new Error("network must not be used"); }));
    const [score] = await runOffline(EVAL_DIR, ["lookup"]);
    expect(score!.correct).toBe(score!.rows);
    const fixtures = await readFixtures(EVAL_DIR, "lookup");
    expect(fixtures.some((row) => row.expect.notice === "medical")).toBe(true);
    expect(fixtures.some((row) => Array.isArray(row.expect.absent) && (row.expect.absent as string[]).includes("dial_now"))).toBe(true);
    expect(fixtures.some((row) => Array.isArray(row.expect.forbidden))).toBe(true);

    const dir = mkdtempSync(join(tmpdir(), "lookup-eval-"));
    try {
      cpSync(EVAL_DIR, dir, { recursive: true });
      const path = join(dir, "fixtures", "lookup.jsonl");
      const rows = readFileSync(path, "utf8").trim().split("\n").map((line) => JSON.parse(line));
      rows[0].expect.sources = ["https://evil.example/ad"];
      rows[1].expect.notice = null;
      const { writeFileSync } = await import("node:fs");
      writeFileSync(path, rows.map((row: unknown) => JSON.stringify(row)).join("\n") + "\n");
      const [bad] = await runOffline(dir, ["lookup"]);
      expect(bad!.fieldErrors).toEqual({ sources: 1, notice: 1 });
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });

  it("--live without a key does not run and says so", async () => {
    const out: string[] = [];
    expect(await main(["--live", "--task", "lookup", "--route", "openai:gpt-5-nano"], {}, (line) => out.push(line))).toBe(0);
    expect(out[0]).toBe("skip openai:gpt-5-nano (OPENAI_API_KEY is not set)");
  });
});

describe("--check-prompts (SPEC-PROMPT-001 AC-016e)", () => {
  const dirs: string[] = [];
  afterEach(() => {
    for (const dir of dirs.splice(0)) rmSync(dir, { recursive: true, force: true });
  });

  it("checks the bundled set without any model client: exit 0, 17 tags (SPEC-AGENT-001, SPEC-INTG-002), fixed8 and set8", async () => {
    const lines: string[] = [];
    // No key in the environment and no network: the check must never reach a provider.
    const fetchSpy = vi.spyOn(globalThis, "fetch");
    const code = await main(["--check-prompts"], {}, (line) => lines.push(line));
    expect(code).toBe(0);
    expect(fetchSpy).not.toHaveBeenCalled();
    fetchSpy.mockRestore();
    expect(lines.filter((line) => /^[a-z-]+@\d+#[0-9a-f]{8}$/.test(line))).toHaveLength(17);
    expect(lines).toContainEqual(expect.stringMatching(/^fixed8 [0-9a-f]{8}$/));
    expect(lines).toContainEqual(expect.stringMatching(/^set8 [0-9a-f]{8}$/));
  });

  it("a bad --prompts folder exits 1 with one line per problem; an override is marked", async () => {
    const bad = mkdtempSync(join(tmpdir(), "check-prompts-"));
    dirs.push(bad);
    cpSync(new URL("../__fixtures__/hostile-prompts/unknown-placeholder.md", import.meta.url), join(bad, "call-agent.md"));
    const lines: string[] = [];
    expect(await main(["--check-prompts", "--prompts", bad], {}, (line) => lines.push(line))).toBe(1);
    expect(lines).toEqual(["call-agent.md (override): unknown placeholder {{gaol}}", "prompts invalid"]);

    const good: string[] = [];
    const overrideDir = fileURLToPath(new URL("../__fixtures__/override-prompts/", import.meta.url));
    expect(await main(["--check-prompts", "--prompts", overrideDir], {}, (line) => good.push(line))).toBe(0);
    expect(good).toContainEqual(expect.stringMatching(/^intake@9#[0-9a-f]{8}  \(override\)$/));
    expect(await main(["--check-prompts", "--prompts"], {}, () => {})).toBe(2);
  });
});
