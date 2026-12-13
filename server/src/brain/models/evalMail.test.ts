import { describe, expect, it, vi } from "vitest";
import { testPromptSet } from "../promptFiles.js";
import { liveRecordName, RecordedModel, scoreTask, TASK_PROMPTS, type Fixture } from "./eval.js";
import { main } from "./evalCli.js";

// SPEC-INTG-002 M2 (plan §D.2 (라), §B.4): --mail-connected for the intent rows and the mail_read live path's wiring.

const row = (id: string, input: Record<string, unknown>): Fixture => ({ id, input: { now: "2026-12-13T10:00:00+09:00", ...input }, expect: { intent: "answer" } }) as Fixture;

describe("--mail-connected (plan §D.2 (라))", () => {
  it("fills rows without their own mailConnected; a row's own value wins", async () => {
    // The recorded answer is mail_lookup; with mailConnected false it resolves to answer (+ mailNotConnected).
    const answer = { goal: "메일", intent: "mail_lookup", intentConfidence: 0.9, mailQuery: { keywords: ["호텔"], sinceDays: 30 } };
    const fixtures = [row("a", { text: "메일에서 호텔 찾아 줘" }), row("b", { text: "메일에서 호텔 찾아 줘", mailConnected: true })];
    const map = new Map<string, unknown>(fixtures.map((f) => [f.id, answer]));
    const off = (await scoreTask("intent", fixtures, new RecordedModel(map), "t", undefined, testPromptSet(), map, false)).score;
    expect(off.perRow).toEqual([
      { id: "a", ok: true },
      { id: "b", ok: false },
    ]);
    const none = (await scoreTask("intent", fixtures, new RecordedModel(map), "t", undefined, testPromptSet(), map)).score;
    // Without the flag row a has no mailConnected: mail_lookup is not allowed and does not become answer.
    expect(none.perRow![0]).toEqual({ id: "a", ok: false });
  });

  it("names the record folder by the flag and is refused outside intent or with a bad value", async () => {
    const spec = { provider: "openai" as const, model: "gpt-x" };
    const set = testPromptSet();
    expect(liveRecordName(spec, set, "low")).not.toMatch(/-mail/);
    expect(liveRecordName(spec, set, "low", true)).toMatch(/-low-mailtrue$/);
    expect(liveRecordName(spec, set, "low", false)).toMatch(/-low-mailfalse$/);
    const fetchSpy = vi.spyOn(globalThis, "fetch");
    const lines: string[] = [];
    expect(await main(["--live", "--task", "intake", "--route", "openai:gpt-x", "--mail-connected", "true"], {}, (l) => lines.push(l))).toBe(2);
    expect(await main(["--live", "--task", "intent", "--route", "openai:gpt-x", "--mail-connected", "yes"], {}, (l) => lines.push(l))).toBe(2);
    expect(fetchSpy).not.toHaveBeenCalled();
    fetchSpy.mockRestore();
  });

  it("mail_read names the mail-read prompt", () => {
    expect(TASK_PROMPTS.mail_read).toEqual(["mail-read"]);
  });
});
