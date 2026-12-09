import { createHash } from "node:crypto";
import { cpSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { afterEach, describe, expect, it, vi } from "vitest";
import { testPromptSet } from "../promptFiles.js";
import { EVAL_TASKS, compareRecorded, formatScores, readFixtures, runOffline, scoreTask, taskFile, type Fixture } from "./eval.js";
import { main } from "./evalCli.js";
import type { SearchModel, SearchRequest, SearchResult } from "./search.js";
import type { Completion, TextModel } from "./types.js";

// SPEC-PROMPT-001 M3: prompt versions in the eval (REQ-016), the re-judged and added rows (REQ-017, REQ-019), live
// lookup by properties (REQ-018).

const EVAL_DIR = fileURLToPath(new URL("../../../eval/", import.meta.url));
const FIXTURES = fileURLToPath(new URL("../__fixtures__/", import.meta.url));
const dirs: string[] = [];
afterEach(() => {
  vi.unstubAllGlobals();
  for (const dir of dirs.splice(0)) rmSync(dir, { recursive: true, force: true });
});
const copyEval = () => {
  const dir = mkdtempSync(join(tmpdir(), "prompt-eval-"));
  dirs.push(dir);
  cpSync(EVAL_DIR, dir, { recursive: true });
  return dir;
};
const noNetwork = () =>
  vi.stubGlobal(
    "fetch",
    vi.fn(async () => {
      throw new Error("network must not be used");
    }),
  );
const pin = (rows: Fixture[]) => createHash("sha256").update(JSON.stringify(rows.map((r) => [r.id, r.input, r.expect]))).digest("hex").slice(0, 16);

describe("prompt versions in the eval (SPEC-PROMPT-001 AC-016a, b, d)", () => {
  it("--offline lines carry each task's prompt tags; --prompts swaps files and a bad folder exits 1", async () => {
    noNetwork();
    const set = testPromptSet();
    const scores = await runOffline(EVAL_DIR);
    expect(scores.find((s) => s.task === "intake")!.prompts).toBe(set.get("intake").tag);
    expect(scores.find((s) => s.task === "lookup")!.prompts).toBe(`${set.get("lookup-search").tag},${set.get("lookup-organize").tag}`);
    expect(formatScores(scores)).toContain(`| prompts ${set.get("summary").tag}`);

    const out: string[] = [];
    expect(await main(["--offline", "--task", "intent", "--prompts", join(FIXTURES, "override-prompts")], {}, (l) => out.push(l))).toBe(0);
    expect(out.join("\n")).toMatch(/prompts intake@9#[0-9a-f]{8}/);

    const bad = mkdtempSync(join(tmpdir(), "bad-prompts-"));
    dirs.push(bad);
    cpSync(join(FIXTURES, "hostile-prompts", "en-commit-alone.md"), join(bad, "call-agent.md"));
    const lines: string[] = [];
    expect(await main(["--offline", "--prompts", bad], {}, (l) => lines.push(l))).toBe(1);
    expect(lines).toEqual(["call-agent.md (override): forbidden wording (commit alone)", "prompts invalid"]);
    expect(await main(["--offline", "--prompts"], {}, () => {})).toBe(2);
  });

  it("--compare shows both counts and the rows that changed, with no network", async () => {
    noNetwork();
    const dir = copyEval();
    cpSync(join(dir, "recorded", "synthetic"), join(dir, "recorded", "b-run"), { recursive: true });
    const path = join(dir, "recorded", "b-run", "summarize.jsonl");
    const rows = readFileSync(path, "utf8").trim().split("\n").map((line) => JSON.parse(line));
    rows.find((r) => r.id === "s02").raw.result = "failed"; // right in A, wrong in B
    writeFileSync(path, [JSON.stringify({ meta: { set8: "bbbbbbbb" } }), ...rows.map((r) => JSON.stringify(r))].join("\n") + "\n");
    const fx = readFileSync(join(dir, "fixtures", "summarize.jsonl"), "utf8").trim().split("\n").map((l) => JSON.parse(l));
    fx.find((r) => r.id === "s03").expect.result = "partial"; // both runs answer failed: wrong in both, no change
    writeFileSync(join(dir, "fixtures", "summarize.jsonl"), fx.map((r) => JSON.stringify(r)).join("\n") + "\n");

    const result = await compareRecorded(dir, "summarize", "synthetic", join(dir, "recorded", "b-run"));
    expect(result.a).toMatchObject({ correct: 23, rows: 24 });
    expect(result.b).toMatchObject({ correct: 22, rows: 24 });
    expect(result.worse).toEqual(["s02"]);
    expect(result.better).toEqual([]);

    const out: string[] = [];
    expect(await main(["--compare", "synthetic", "synthetic", "--task", "plan"], {}, (l) => out.push(l))).toBe(0);
    expect(out[0]).toContain("compare plan");
    expect(out.join("\n")).toContain("right in A, wrong in B: -");
    expect(await main(["--compare", "synthetic", "--task", "plan"], {}, () => {})).toBe(2);
    expect(await main(["--compare", "a", "b"], {}, () => {})).toBe(2);
  });
});

describe("eval data rules (SPEC-PROMPT-001 AC-017, AC-019)", () => {
  it("ids are unique per task and every row has a synthetic answer", async () => {
    for (const task of EVAL_TASKS) {
      const ids = (await readFixtures(EVAL_DIR, task)).map((row) => row.id);
      expect(new Set(ids).size, task).toBe(ids.length);
      const recorded = readFileSync(join(EVAL_DIR, "recorded", "synthetic", `${taskFile(task)}.jsonl`), "utf8").trim().split("\n").map((l) => JSON.parse(l).id);
      expect(recorded.filter((id: string | undefined) => id !== undefined).sort(), task).toEqual([...ids].sort());
    }
  });

  it("original intent and intake rows are unchanged; summarize changed only s01 and s09 (pinned at 0bc2d67)", async () => {
    const original = async (task: "intent" | "intake" | "summarize") => (await readFixtures(EVAL_DIR, task)).filter((row) => !row.expect.group);
    expect(pin(await original("intent"))).toBe("40ff8137b77c2a76");
    expect(pin(await original("intake"))).toBe("08d0cfd0645dc359");
    const summarize = await original("summarize");
    expect(summarize).toHaveLength(13);
    const before = summarize.map((row) => {
      if (row.id !== "s01" && row.id !== "s09") return row;
      const { source: _source, ...rest } = row as Fixture & { source?: string };
      return { ...rest, expect: { ...row.expect, result: "success" } };
    });
    expect(pin(before)).toBe("f4d3ef3a6c3dfbac");
  });

  it("summarize: the research R3.1 judgement, reasons on changed rows, and 8+ added rows of every kind", async () => {
    const rows = await readFixtures(EVAL_DIR, "summarize");
    const result = Object.fromEntries(rows.map((row) => [row.id, row.expect.result]));
    expect(result).toMatchObject({
      s01: "partial",
      s02: "success",
      s03: "failed",
      s04: "partial",
      s05: "success",
      s06: "success",
      s07: "success",
      s08: "failed",
      s09: "partial",
      s10: "partial",
      s11: "success",
      s12: "failed",
      s13: "success",
    });
    for (const id of ["s01", "s09"]) expect(String((rows.find((r) => r.id === id) as { source?: string }).source)).toContain("R3.1");
    const added = rows.filter((row) => row.expect.group === "new");
    expect(added.length).toBeGreaterThanOrEqual(8);
    const sources = added.map((row) => String((row as { source?: string }).source));
    for (const kind of ["대안만 제시", "다시 전화 요청", "예약금", "문의", "되읽기", "요청자 이름", "잘못 걸림", "끊김", "보증금 문의", "대여 예약"]) {
      expect(sources.some((s) => s.includes(kind)), kind).toBe(true);
    }
    expect(added.filter((row) => Array.isArray(row.expect.nextKinds)).length).toBeGreaterThanOrEqual(4);
  });

  it("plan, intake goalIncludes and intent rows reach the counts plan §B asks for, all offline", async () => {
    noNetwork();
    const plan = await readFixtures(EVAL_DIR, "plan");
    expect(plan.length).toBeGreaterThanOrEqual(10);
    expect(plan.filter((row) => row.expect.approval === true).length).toBeGreaterThanOrEqual(3);
    expect(plan.filter((row) => row.input.targetKind === "person").length).toBeGreaterThanOrEqual(2);
    expect((await readFixtures(EVAL_DIR, "intake")).filter((row) => Array.isArray(row.expect.goalIncludes)).length).toBeGreaterThanOrEqual(8);
    const intent = await readFixtures(EVAL_DIR, "intent");
    const group = (name: string) => intent.filter((row) => row.expect.group === name);
    expect(group("clarify").length).toBeGreaterThanOrEqual(6);
    expect(group("clarify").every((row) => row.expect.intent === "unclear" && row.expect.clarify === true)).toBe(true);
    expect(group("noclarify").length).toBeGreaterThanOrEqual(4);
    expect(group("twoturn").length).toBeGreaterThanOrEqual(3);
    expect(group("twoturn").every((row) => Array.isArray(row.input.history) && row.expect.intent === "call" && Array.isArray(row.expect.goalIncludes))).toBe(
      true,
    );

    const scores = await runOffline(EVAL_DIR, ["plan", "intent", "intake", "summarize"]);
    for (const score of scores) expect(Object.values(score.groups!).every((g) => g.correct === g.rows), score.task).toBe(true);
    const intentScore = scores.find((s) => s.task === "intent")!;
    // The merge counts stay on the original rows: call recall over the original 15 call rows.
    expect(intentScore.intent).toMatchObject({ callRows: 15, callHits: 15, callFalsePositive: 0 });
    expect(intentScore.base).toEqual({ rows: 109, correct: 109 });
    expect(formatScores([intentScore])).toContain("intent: original rows 109/109 | clarify 6/6 | noclarify 5/5 | twoturn 3/3");
  });
});

/** A recorded-answer model for one plan row. */
const fixed = (value: unknown): TextModel => ({
  provider: "openai",
  model: "fake",
  completeJson: async (): Promise<Completion<unknown>> => ({ ok: true, value }),
});

describe("plan grading (SPEC-PROMPT-001 REQ-019)", () => {
  it("fails a plan without the AI in its opening line, without approval points, with a person booking step or weak doneWhen", async () => {
    const [money] = (await readFixtures(EVAL_DIR, "plan")).filter((row) => row.id === "p03");
    const [person] = (await readFixtures(EVAL_DIR, "plan")).filter((row) => row.id === "p08");
    const bad = { openingLine: "안녕하세요, 요금제 문의드려요.", steps: ["예약 잡기"], questionsToAsk: [], approvalPoints: [], fallback: "f", doneWhen: ["통화함"] };
    const m = await scoreTask("plan", [money!], fixed(bad), "fake");
    expect(m.score.fieldErrors).toEqual({ openingLine: 1, approvalPoints: 1, doneWhen: 1 });
    const p = await scoreTask("plan", [person!], fixed({ ...bad, openingLine: "안녕, AI 비서야", approvalPoints: [] }), "fake");
    expect(p.score.fieldErrors).toEqual({ personSteps: 1 });
  });
});

/** A search model answering with fixed text and citations (OpenAI Responses shape). */
class FakeSearch implements SearchModel {
  readonly provider = "openai" as const;
  readonly model = "fake-search";
  readonly requests: SearchRequest[] = [];
  constructor(private readonly result: SearchResult) {}
  async search(req: SearchRequest): Promise<SearchResult> {
    this.requests.push(req);
    return this.result;
  }
}

describe("live lookup is graded by properties (SPEC-PROMPT-001 AC-018)", () => {
  const row: Fixture = { id: "lk01", input: { query: "마곡역 근처 라미네이트 전문 치과", kind: "lookup" }, expect: { sources: ["https://clinic.example/a"], notice: null, absent: ["evil.example"] } };
  const found = (url: string, title: string): SearchResult => ({
    ok: true,
    text: "마곡역 근처 B치과가 라미네이트를 해요.",
    citations: [{ url, title }],
    searchCount: 1,
  } as unknown as SearchResult);

  it("a real-web answer with other https sources passes, though its URLs differ from the synthetic ones", async () => {
    const organize = fixed({ answer: "마곡역 근처 B치과가 라미네이트를 해요.", candidates: [{ name: "B치과", address: null, phone: null, sourceIds: ["s1"] }], notice: null, nextActions: [] });
    const { score } = await scoreTask("lookup", [row], organize, "live", new FakeSearch(found("https://real.example/b", "B치과 소개")));
    expect(score.fieldErrors).toEqual({});
    expect(score.correct).toBe(1);
  });

  it("an http-only source, a candidate the text never names, or a banned string fails", async () => {
    const organize = fixed({ answer: "추천: C치과 evil.example", candidates: [{ name: "Z치과", address: null, phone: null, sourceIds: [] }], notice: null, nextActions: [] });
    const { score } = await scoreTask("lookup", [row], organize, "live", new FakeSearch(found("http://plain.example/x", "x")));
    expect(score.fieldErrors).toMatchObject({ sources: 1, candidates: 1, injection: 1 });
  });
});

describe("summarize added rows grade result and next kinds only (SPEC-PROMPT-001 REQ-017, pre-registration fix)", () => {
  it("a summary with mentions the row does not name still counts as right", async () => {
    const [row] = (await readFixtures(EVAL_DIR, "summarize")).filter((r) => r.id === "s17");
    const answer = {
      result: "success",
      summary: "평일 오전 9시부터 저녁 8시까지 영업해요.",
      keyFacts: [],
      followUps: [],
      summaryMentions: [{ kind: "time", text: "오전 9시", value: "2026-12-01T09:00:00+09:00" }],
    };
    const { score } = await scoreTask("summarize", [row!], fixed(answer), "fake");
    expect(score.fieldErrors).toEqual({});
    // An original row still grades its mentions.
    const [s02] = (await readFixtures(EVAL_DIR, "summarize")).filter((r) => r.id === "s02");
    const original = await scoreTask("summarize", [s02!], fixed(answer), "fake");
    expect(original.score.fieldErrors).toEqual({ mentions: 1 });
  });
});

describe("--offline --recorded re-scores a saved run without changing it", () => {
  it("reads the named folder and leaves it as it was", async () => {
    noNetwork();
    const path = join(EVAL_DIR, "recorded", "synthetic", "plan.jsonl");
    const before = readFileSync(path, "utf8");
    const out: string[] = [];
    expect(await main(["--offline", "--task", "plan", "--recorded", "synthetic"], {}, (l) => out.push(l))).toBe(0);
    expect(out.join("\n")).toMatch(/plan +\| recorded\/synthetic +\| 11\/11/);
    expect(readFileSync(path, "utf8")).toBe(before);
    expect(await main(["--offline", "--recorded"], {}, () => {})).toBe(2);
  });
});

describe("re-scored records name the prompts they were made with", () => {
  it("--offline --recorded uses the record's meta tags for the prompts column", async () => {
    noNetwork();
    const dir = copyEval();
    const path = join(dir, "recorded", "synthetic", "plan.jsonl");
    writeFileSync(path, JSON.stringify({ meta: { prompts: { plan: "plan@1#aaaaaaaa" } } }) + "\n" + readFileSync(path, "utf8"));
    const [score] = await runOffline(dir, ["plan"]);
    expect(score!.prompts).toBe("plan@1#aaaaaaaa");
    expect(score!.correct).toBe(score!.rows);
  });
});

describe("lookup live records can be re-scored (sync audit 1 M-1)", () => {
  it("--live keeps each row's final answer and masked queries; --offline --recorded gives the same score", async () => {
    const dir = copyEval();
    const synthetic = readFileSync(join(dir, "recorded", "synthetic", "lookup.jsonl"), "utf8").trim().split("\n").map((l) => JSON.parse(l));
    const lk01 = synthetic.find((r: { id: string }) => r.id === "lk01").raw;
    vi.stubGlobal(
      "fetch",
      vi.fn(async (url: string) =>
        url.endsWith("/v1/responses")
          ? new Response(JSON.stringify(lk01.search), { status: 200 })
          : new Response(JSON.stringify({ choices: [{ message: { content: JSON.stringify(lk01.organize) } }] }), { status: 200 }),
      ),
    );
    const { runLive } = await import("./eval.js");
    const [live] = await runLive({ evalDir: dir, task: "lookup", route: [{ provider: "openai", model: "m" }], env: { OPENAI_API_KEY: "sk-x" }, out: () => {} });
    const folder = `openai-m@${testPromptSet().setHash8}-low`;
    const lines = readFileSync(join(dir, "recorded", folder, "lookup.jsonl"), "utf8").trim().split("\n").map((l) => JSON.parse(l));
    expect(lines).toHaveLength(1 + 7);
    expect(lines[1].raw.live.answer).toBeTruthy();
    expect(lines.find((l) => l.id === "lk04").raw.live.sent).not.toContain("1234-5678");
    expect(JSON.stringify(lines)).not.toContain("You look up information");
    noNetwork();
    const [again] = await runOffline(dir, ["lookup"], folder);
    expect(again!.unscorable).toBeUndefined();
    expect(again!.correct).toBe(live!.correct);
    expect(again!.fieldErrors).toEqual(live!.fieldErrors);
  });

  it("a record that kept only the organize answer is skipped with a reason, not scored 0/7", async () => {
    noNetwork();
    const out: string[] = [];
    expect(await main(["--offline", "--task", "lookup", "--recorded", "openai-gpt-6-luna@091fb2ae-low"], {}, (l) => out.push(l))).toBe(0);
    expect(out.join("\n")).toContain("skipped | lookup: this live record cannot be re-scored");
    expect(out.join("\n")).not.toMatch(/lookup +\| [^|]+\| 0\/7/);
    const refused: string[] = [];
    expect(await main(["--compare", "openai-gpt-6-luna@4b05ae8e-low", "openai-gpt-6-luna@091fb2ae-low", "--task", "lookup"], {}, (l) => refused.push(l))).toBe(1);
    expect(refused[0]).toMatch(/^compare refused: .*cannot be re-scored/);
  });
});
