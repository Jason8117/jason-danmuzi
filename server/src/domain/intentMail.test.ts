import { describe, expect, it } from "vitest";
import { parseIntakeContext, resolveIntent, shapeMailQuery, stripContactLike, withMailConnected } from "./intent.js";

// SPEC-INTG-002 M2: mail_lookup, mailQuery and mailNotConnected (AC-011 a, b, b2, c) and the "mail" history role
// (AC-020 d). Deterministic; no model.

const llm = (intent: string, extra: object = {}) => ({ intent, intentConfidence: 0.9, intentSource: "llm" as const, ...extra });

describe("mailConnected is three cases (AC-011)", () => {
  it("keeps only a real boolean", () => {
    expect(parseIntakeContext({ text: "a", mailConnected: true }).mailConnected).toBe(true);
    expect(parseIntakeContext({ text: "a", mailConnected: false }).mailConnected).toBe(false);
    expect("mailConnected" in parseIntakeContext({ text: "a" })).toBe(false);
    expect("mailConnected" in parseIntakeContext({ text: "a", mailConnected: "true" })).toBe(false);
  });

  it("AC-011 c: a server without mail_read clears it", () => {
    const context = parseIntakeContext({ text: "a", mailConnected: true });
    expect("mailConnected" in withMailConnected(context, false)).toBe(false);
    expect(withMailConnected(context, true).mailConnected).toBe(true);
  });
});

describe("resolveIntent with mail_lookup (AC-011 a, b, b2)", () => {
  it("a: connected → mail_lookup with a clamped query", () => {
    const got = resolveIntent(
      llm("mail_lookup", { mailQuery: { keywords: ["제주", "호텔", "예약", "확정", "메일", "여섯째", "가".repeat(40)], sinceDays: 400 } }),
      { mailConnected: true },
    );
    expect(got.intent).toBe("mail_lookup");
    expect(got.mailQuery).toEqual({ keywords: ["제주", "호텔", "예약", "확정", "메일"], sinceDays: 30 });
    expect(got.mailNotConnected).toBeUndefined();
    expect(shapeMailQuery({ keywords: ["가".repeat(40)], sinceDays: 90 }, "").keywords[0]).toHaveLength(30);
    expect(shapeMailQuery({ keywords: [], sinceDays: 1.5 }, "치과 예약 메일").keywords).toEqual(["치과", "예약", "메일"]);
  });

  it("b: not connected → answer, the fixed reply and mailNotConnected, no query", () => {
    const got = resolveIntent(llm("mail_lookup", { mailQuery: { keywords: ["호텔"], sinceDays: 30 }, reply: "010-1234-5678로" }), { mailConnected: false });
    expect(got.intent).toBe("answer");
    expect(got.mailNotConnected).toBe(true);
    expect(got.mailQuery).toBeUndefined();
    expect(got.reply).toBe("메일이 아직 연결되지 않았어요. 연결하면 받은 메일에서 찾아 드릴게요.");
    expect(got.lookupQuery).toBeNull();
    expect(resolveIntent(llm("mail_lookup"), { mailConnected: false }, "en").reply).toMatch(/not connected/);
  });

  it("b2: absent → the unknown-intent handling as before (unclear at 0), no mail keys", () => {
    const got = resolveIntent(llm("mail_lookup", { mailQuery: { keywords: ["호텔"], sinceDays: 30 } }), {});
    expect(got.intent).toBe("unclear");
    expect(got.intentConfidence).toBe(0);
    expect("mailQuery" in got).toBe(false);
    expect("mailNotConnected" in got).toBe(false);
  });

  it("other intents never carry mail keys, and mailQuery is ignored outside mail_lookup", () => {
    const got = resolveIntent(llm("lookup", { lookupQuery: "제주 호텔", mailQuery: { keywords: ["x"] } }), { mailConnected: true });
    expect(got.intent).toBe("lookup");
    expect("mailQuery" in got).toBe(false);
    expect("mailNotConnected" in got).toBe(false);
  });

  it("an attachment alone never starts a mail search", () => {
    const got = resolveIntent(llm("mail_lookup"), { mailConnected: true, fromAttachment: true, emptyText: true });
    expect(got.intent).toBe("unclear");
  });
});

describe('"mail" history role (AC-020 d)', () => {
  it("is taken and stripped again of numbers and addresses on the server", () => {
    const context = parseIntakeContext({
      text: "그 번호로 전화해 줘",
      mailConnected: true,
      history: [
        { role: "user", text: "호텔 예약 찾아 줘" },
        { role: "mail", text: "[메일] 예약 · 그랜드호텔 010-1234-5678 https://pay.example/now pay.example.com 1234567 · 12/18 15:00" },
      ],
    });
    const mail = context.history!.find((item) => item.role === "mail")!;
    expect(mail.text.startsWith("[메일] 예약 · 그랜드호텔")).toBe(true);
    for (const leak of ["010-1234-5678", "1234-5678", "pay.example", "https://", "1234567"]) expect(mail.text).not.toContain(leak);
    expect(mail.text).toContain("12/18 15:00");
    expect(context.history![0]).toEqual({ role: "user", text: "호텔 예약 찾아 줘" });
  });

  it("strips dotted and spaced digit runs and www shapes", () => {
    expect(stripContactLike("02.123.4567 www.free-gift.example 1 2 3 4 5 6 7")).not.toMatch(/\d{3}|www|free-gift/);
    expect(stripContactLike("[메일] 예약 · 12/18 15:00")).toBe("[메일] 예약 · 12/18 15:00");
  });

  it("other roles are unchanged and unknown roles still dropped", () => {
    const context = parseIntakeContext({ text: "a", history: [{ role: "assistant", text: "www.example.com" }, { role: "system", text: "x" }] });
    expect(context.history).toEqual([{ role: "assistant", text: "www.example.com" }]);
  });
});
