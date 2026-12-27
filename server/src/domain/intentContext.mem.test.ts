import { describe, expect, it } from "vitest";
import { parseIntakeContext, withConversationContext } from "./intent.js";

// SPEC-MEM-001 design.md §3.1-3.2, AC-001c, AC-006a, AC-019c, AC-020a: the new intake input fields.

const history = (n: number, role = "user") => Array.from({ length: n }, (_, i) => ({ role, text: `줄 ${i + 1}` }));

describe("parseIntakeContext with the conversation marker", () => {
  it("keeps today's rule without the marker: six items, four roles, run/lookup lines dropped", () => {
    const body = { text: "응", history: [...history(5), { role: "run", text: "[할 일] 비교 → A몰" }, { role: "lookup", text: "[찾기] 치과" }, { role: "user", text: "그거" }] };
    const context = parseIntakeContext(body);
    expect(context.history?.map((item) => item.text)).toEqual(["줄 3", "줄 4", "줄 5", "그거"]);
    expect(context.conversation).toBeUndefined();
    expect(context.carry).toBeUndefined();
  });

  it("with conversation: true keeps the newest ten items and the run / lookup roles", () => {
    const body = { text: "그중 싼 거", conversation: true, history: [...history(9), { role: "run", text: "[할 일] 젠틀몬스터 선글라스 가격 비교 → A몰 · 129,000원 · a-shop.example.com" }, { role: "lookup", text: "[찾기] 정자동 치과 010-2345-6789" }] };
    const context = parseIntakeContext(body);
    expect(context.conversation).toBe(true);
    expect(context.history).toHaveLength(10);
    expect(context.history!.at(-2)).toEqual({ role: "run", text: "[할 일] 젠틀몬스터 선글라스 가격 비교 → A몰 · 129,000원 · …" });
    expect(context.history!.at(-1)!.text).not.toMatch(/\d{4}/);
  });

  it("cuts every line to 300 characters and masks it (AC-006a)", () => {
    const context = parseIntakeContext({ text: "응", conversation: true, history: [{ role: "run", text: "가".repeat(400) }] });
    expect([...context.history![0]!.text]).toHaveLength(300);
  });

  it("reads carry (200 characters, masked) only with the marker", () => {
    expect(parseIntakeContext({ text: "응", carry: "선글라스 비교 중" }).carry).toBeUndefined();
    const context = parseIntakeContext({ text: "응", conversation: true, carry: `${"나".repeat(250)} 010-2345-6789` });
    expect([...context.carry!]).toHaveLength(200);
    expect(parseIntakeContext({ text: "응", conversation: true, carry: "010-2345-6789 문의 중" }).carry).toBe("[전화번호] 문의 중");
  });

  it("reads memory item by item: 50 at most, bad items and sensitive items dropped, an empty array kept (AC-020a)", () => {
    const items = [
      { id: "m1", category: "places", text: "집 근처는 정자동" },
      { id: "m2", category: "numbers", text: "틀린 범주" },
      { id: "m3", category: "about_me", text: "가".repeat(101) },
      { id: "m4", category: "about_me", text: "카드번호 1234-5678-9012-3456" },
      { id: 5, category: "places", text: "id가 숫자" },
      ...Array.from({ length: 60 }, (_, i) => ({ id: `x${i}`, category: "preferences", text: `선호 ${i}` })),
    ];
    const context = parseIntakeContext({ text: "응", memory: items });
    expect(context.memory![0]).toEqual({ id: "m1", category: "places", text: "집 근처는 정자동" });
    expect(context.memory!.some((item) => ["m2", "m3", "m4"].includes(item.id))).toBe(false);
    expect(context.memory).toHaveLength(50);
    expect(parseIntakeContext({ text: "응", memory: [] }).memory).toEqual([]);
    expect(parseIntakeContext({ text: "응", memory: "x" }).memory).toBeUndefined();
  });
});

describe("withConversationContext (design.md §3.1)", () => {
  const body = { text: "응", conversation: true, carry: "비교 중", memory: [{ id: "m1", category: "places", text: "정자동" }], said: "응", context: { carry: "x" }, history: history(8) };

  it("leaves the body as it is when the feature is on", () => {
    expect(withConversationContext(body, true)).toBe(body);
  });

  it("drops the new fields when the feature is off, so the context is today's one (AC-019c)", () => {
    const off = withConversationContext(body, false);
    expect(off).toEqual({ text: "응", history: history(8) });
    expect(parseIntakeContext(off)).toEqual(parseIntakeContext({ text: "응", history: history(8) }));
  });

  it("passes anything that is not an object through", () => {
    expect(withConversationContext(null, false)).toBeNull();
  });
});
