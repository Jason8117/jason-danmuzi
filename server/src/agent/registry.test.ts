import { describe, expect, it } from "vitest";
import { REGISTRY, TOOL_ACTIONS, availableActions, isToolAction, parseStepArgs } from "./registry.js";

// SPEC-AGENT-001 M1: tool registry (AC-002a, REQ-002) and phone.call arguments without a number field (REQ-018).

describe("tool registry (AC-002a)", () => {
  it("has the ten actions with the design §2.2 floors; phone.call, web.search and web.read have real adapters (SPEC-WEB-001)", () => {
    expect([...TOOL_ACTIONS].sort()).toEqual(
      ["phone.call", "web.search", "web.read", "web.submit", "web.commit", "web.pay", "message.draft", "message.send", "calendar.read", "doc.create"].sort(),
    );
    const floors = Object.fromEntries(TOOL_ACTIONS.map((a) => [a, REGISTRY[a].minRisk]));
    expect(floors).toEqual({
      "web.search": "R0",
      "web.read": "R0",
      "calendar.read": "R1",
      "message.draft": "R1",
      "doc.create": "R1",
      "phone.call": "R2",
      "message.send": "R2",
      "web.submit": "R2",
      "web.commit": "R3",
      "web.pay": "R3",
    });
    expect(TOOL_ACTIONS.filter((a) => REGISTRY[a].adapter === "real").sort()).toEqual(["phone.call", "web.read", "web.search"]);
    expect(TOOL_ACTIONS.filter((a) => REGISTRY[a].web).sort()).toEqual(["web.commit", "web.pay", "web.read", "web.search", "web.submit"]);
  });

  it("has no money-transfer, loan, card or trading action (spec §1.3 device 1)", () => {
    for (const name of ["bank.transfer", "money.send", "loan.apply", "card.apply", "stock.buy", "crypto.trade"]) {
      expect(isToolAction(name)).toBe(false);
    }
  });

  it("a real-call server offers only actions with a real adapter (AC-002b input side)", () => {
    expect([...availableActions(true)].sort()).toEqual(["phone.call", "web.read", "web.search"]);
    expect(availableActions(false)).toEqual([...TOOL_ACTIONS]);
  });
});

describe("step argument shapes (REQ-002, design §2.6)", () => {
  const call = { target: "라 파스타", goal: "금요일 7시 2명 예약 문의", numberSource: "place", placeQuery: "라 파스타 강남" };

  it("accepts each number source with its own field", () => {
    expect(parseStepArgs("phone.call", call).ok).toBe(true);
    expect(parseStepArgs("phone.call", { target: "엄마", goal: "안부", numberSource: "contact", contactQuery: "엄마" }).ok).toBe(true);
    expect(parseStepArgs("phone.call", { target: "가게", goal: "문의", numberSource: "request", numberRef: "request:1" }).ok).toBe(true);
    expect(parseStepArgs("phone.call", { target: "가게", goal: "문의", numberSource: "found" }).ok).toBe(true);
  });

  it("phone.call has no field for a number and rejects a missing source field", () => {
    expect(parseStepArgs("phone.call", { ...call, phoneNumber: "01012345678" }).ok).toBe(false);
    expect(parseStepArgs("phone.call", { ...call, number: "01012345678" }).ok).toBe(false);
    expect(parseStepArgs("phone.call", { target: "가게", goal: "문의", numberSource: "request" }).ok).toBe(false);
    expect(parseStepArgs("phone.call", { target: "가게", goal: "문의", numberSource: "request", numberRef: "request:0" }).ok).toBe(false);
    expect(parseStepArgs("phone.call", { target: "가게", goal: "문의", numberSource: "contact" }).ok).toBe(false);
    expect(parseStepArgs("phone.call", { target: "가게", goal: "문의", numberSource: "place" }).ok).toBe(false);
    expect(parseStepArgs("phone.call", { target: "가게", goal: "문의", numberSource: "web" }).ok).toBe(false);
  });

  it.each([
    ["target", { ...call, target: "010-1234-5678 가게" }],
    ["goal", { ...call, goal: "02 123 4567로 전화해서 예약" }],
    ["goal +82", { ...call, goal: "+82 10 1234 5678 번호로 문의" }],
    ["goal 15xx", { ...call, goal: "1588-1234 고객센터 문의" }],
    ["conditions", { ...call, conditions: ["안 되면 010.9876.5432로"] }],
    ["placeQuery", { ...call, placeQuery: "031-123-4567 식당" }],
  ])("rejects a phone-number shape in %s (AC-002c)", (_field, args) => {
    expect(parseStepArgs("phone.call", args).ok).toBe(false);
  });

  it.each([
    "금요일 저녁 7시 2명 예약",
    "예산 30000원 이하, 12월 25일 19:30",
    "인원 12명, 2층 창가 자리",
    "2026년 1월 3일 오후 2시 30분",
  ])("other numbers in goal pass (AC-002c control row, plan §F 7): %s", (goal) => {
    expect(parseStepArgs("phone.call", { ...call, goal })).toMatchObject({ ok: true, args: { goal } });
  });

  it("enforces lengths and rejects unknown fields on every action", () => {
    expect(parseStepArgs("phone.call", { ...call, target: "가".repeat(81) }).ok).toBe(false);
    expect(parseStepArgs("phone.call", { ...call, conditions: ["a", "b", "c", "d", "e", "f"] }).ok).toBe(false);
    expect(parseStepArgs("web.read", { site: "shop.example.test", query: "x", extra: 1 }).ok).toBe(false);
    expect(parseStepArgs("web.read", { query: "x" }).ok).toBe(false);
    expect(parseStepArgs("web.pay", { site: "shop.example.test", item: "x", amountWon: -1 }).ok).toBe(false);
    expect(parseStepArgs("web.pay", { site: "shop.example.test", item: "x", amountWon: 1.5 }).ok).toBe(false);
    expect(parseStepArgs("message.send", { channel: "sms", content: "x" }).ok).toBe(false);
    expect(parseStepArgs("message.send", { channel: "fax", recipient: "a", content: "x" }).ok).toBe(false);
    expect(parseStepArgs("calendar.read", "이번 주").ok).toBe(false);
  });
});
