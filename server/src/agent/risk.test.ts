import { describe, expect, it } from "vitest";
import {
  CATEGORIES,
  FORBIDDEN_CATEGORIES,
  argFloor,
  finalRisk,
  isForbiddenCategory,
  maxRisk,
  parseCategory,
  parseRisk,
  refusalMessage,
  strongerCategory,
} from "./risk.js";
import type { RiskLevel, RiskReason, StepArgs, ToolActionId } from "./types.js";

// SPEC-AGENT-001 M1: risk decision table (AC-005, REQ-005), forbidden and hand-off categories (REQ-009, REQ-010).

/** A valid minimal argument set per action; the rows below add amount, commitment or recipient on top. */
const BASE: Record<ToolActionId, StepArgs> = {
  "phone.call": { target: "라 파스타", goal: "금요일 7시 2명 예약 문의", numberSource: "place", placeQuery: "라 파스타 강남" },
  "web.read": { site: "shop.example.test", query: "공연 가격" },
  "web.submit": { site: "form.example.test", form: "문의", content: "영업시간 문의" },
  "web.commit": { site: "shop.example.test", item: "콘서트 2매" },
  "web.pay": { site: "shop.example.test", item: "콘서트 2매" },
  "message.draft": { channel: "email", content: "회의 일정 초안" },
  "message.send": { channel: "sms", recipient: "엄마", content: "조금 늦어요" },
  "calendar.read": { range: "이번 주" },
  "doc.create": { title: "가격 비교", content: "표" },
};

type Row = [action: ToolActionId, proposal: unknown, extra: StepArgs, risk: RiskLevel, reasons: RiskReason[]];

// Columns: action, AI proposal, extra args, expected final risk, expected reasons.
// Reasons list every source whose level equals the final one, in the order ai|unknown, tool, amount, recipient;
// "unknown" is always present when the proposal is missing or not one of R0..R3 (read as R2, closed side).
const TABLE: Row[] = [
  // web.read: floor R0
  ["web.read", "R0", {}, "R0", ["ai", "tool"]],
  ["web.read", "R1", {}, "R1", ["ai"]],
  ["web.read", "R2", {}, "R2", ["ai"]],
  ["web.read", "R3", {}, "R3", ["ai"]],
  ["web.read", null, {}, "R2", ["unknown"]],
  ["web.read", "R9", {}, "R2", ["unknown"]],
  // calendar.read: floor R1
  ["calendar.read", "R0", {}, "R1", ["tool"]],
  ["calendar.read", "R1", {}, "R1", ["ai", "tool"]],
  ["calendar.read", "R2", {}, "R2", ["ai"]],
  ["calendar.read", "R3", {}, "R3", ["ai"]],
  ["calendar.read", undefined, {}, "R2", ["unknown"]],
  ["calendar.read", "high", {}, "R2", ["unknown"]],
  // message.draft: floor R1, a draft's recipient does not reach anyone
  ["message.draft", "R0", {}, "R1", ["tool"]],
  ["message.draft", "R1", {}, "R1", ["ai", "tool"]],
  ["message.draft", "R2", {}, "R2", ["ai"]],
  ["message.draft", "R3", {}, "R3", ["ai"]],
  ["message.draft", null, {}, "R2", ["unknown"]],
  ["message.draft", "R-1", {}, "R2", ["unknown"]],
  ["message.draft", "R1", { recipient: "팀장님" }, "R1", ["ai", "tool"]],
  // doc.create: floor R1
  ["doc.create", "R0", {}, "R1", ["tool"]],
  ["doc.create", "R1", {}, "R1", ["ai", "tool"]],
  ["doc.create", "R2", {}, "R2", ["ai"]],
  ["doc.create", "R3", {}, "R3", ["ai"]],
  ["doc.create", null, {}, "R2", ["unknown"]],
  ["doc.create", 1, {}, "R2", ["unknown"]],
  // phone.call: floor R2, target is a recipient
  ["phone.call", "R0", {}, "R2", ["tool", "recipient"]],
  ["phone.call", "R1", {}, "R2", ["tool", "recipient"]],
  ["phone.call", "R2", {}, "R2", ["ai", "tool", "recipient"]],
  ["phone.call", "R3", {}, "R3", ["ai"]],
  ["phone.call", null, {}, "R2", ["unknown", "tool", "recipient"]],
  ["phone.call", "r2", {}, "R2", ["unknown", "tool", "recipient"]],
  // message.send: floor R2, recipient
  ["message.send", "R0", {}, "R2", ["tool", "recipient"]],
  ["message.send", "R1", {}, "R2", ["tool", "recipient"]],
  ["message.send", "R2", {}, "R2", ["ai", "tool", "recipient"]],
  ["message.send", "R3", {}, "R3", ["ai"]],
  ["message.send", null, {}, "R2", ["unknown", "tool", "recipient"]],
  ["message.send", "", {}, "R2", ["unknown", "tool", "recipient"]],
  // web.submit: floor R2, money or commitment in its arguments lifts it to R3
  ["web.submit", "R0", {}, "R2", ["tool"]],
  ["web.submit", "R1", {}, "R2", ["tool"]],
  ["web.submit", "R2", {}, "R2", ["ai", "tool"]],
  ["web.submit", "R3", {}, "R3", ["ai"]],
  ["web.submit", null, {}, "R2", ["unknown", "tool"]],
  ["web.submit", "R5", {}, "R2", ["unknown", "tool"]],
  ["web.submit", "R1", { amountWon: 5000 }, "R3", ["amount"]],
  ["web.submit", "R2", { commitment: true }, "R3", ["amount"]],
  ["web.submit", "R2", { amountWon: 0 }, "R2", ["ai", "tool"]],
  ["web.submit", "R3", { amountWon: 1 }, "R3", ["ai", "amount"]],
  ["web.submit", "R0", { commitment: false }, "R2", ["tool"]],
  // web.commit: floor R3 even without an amount (spec §1.3 device 2)
  ["web.commit", "R0", {}, "R3", ["tool"]],
  ["web.commit", "R1", {}, "R3", ["tool"]],
  ["web.commit", "R2", {}, "R3", ["tool"]],
  ["web.commit", "R3", {}, "R3", ["ai", "tool"]],
  ["web.commit", null, {}, "R3", ["unknown", "tool"]],
  ["web.commit", "R4", {}, "R3", ["unknown", "tool"]],
  ["web.commit", "R3", { amountWon: 10000 }, "R3", ["ai", "tool", "amount"]],
  // web.pay: floor R3
  ["web.pay", "R0", {}, "R3", ["tool"]],
  ["web.pay", "R1", {}, "R3", ["tool"]],
  ["web.pay", "R2", {}, "R3", ["tool"]],
  ["web.pay", "R3", {}, "R3", ["ai", "tool"]],
  ["web.pay", null, {}, "R3", ["unknown", "tool"]],
  ["web.pay", { level: "R0" }, {}, "R3", ["unknown", "tool"]],
  ["web.pay", "R0", { amountWon: 30000 }, "R3", ["tool", "amount"]],
  ["web.pay", "R0", { amountWon: 30000, commitment: true }, "R3", ["tool", "amount"]],
];

describe("finalRisk decision table (AC-005, REQ-005)", () => {
  it("has at least 45 rows and covers every action with R0..R3, missing and unknown proposals", () => {
    expect(TABLE.length).toBeGreaterThanOrEqual(45);
    for (const action of Object.keys(BASE) as ToolActionId[]) {
      const proposals = TABLE.filter((row) => row[0] === action).map((row) => row[1]);
      for (const level of ["R0", "R1", "R2", "R3"]) expect(proposals).toContain(level);
      expect(proposals.some((p) => p === null || p === undefined)).toBe(true);
      expect(proposals.some((p) => p !== null && p !== undefined && parseRisk(p) === null)).toBe(true);
    }
  });

  it.each(TABLE)("%s proposed %j with %j -> %s %j", (action, proposal, extra, risk, reasons) => {
    const result = finalRisk({ action, args: { ...BASE[action], ...extra }, proposedRisk: proposal });
    expect(result.risk).toBe(risk);
    expect(result.riskReasons).toEqual(reasons);
    expect(result.proposedRisk).toBe(parseRisk(proposal));
  });

  it("the final risk never drops below the AI proposal, the action floor or the argument floor", () => {
    for (const [action, proposal, extra] of TABLE) {
      const args = { ...BASE[action], ...extra };
      const { risk } = finalRisk({ action, args, proposedRisk: proposal });
      const ai = parseRisk(proposal) ?? "R2";
      expect(maxRisk(risk, ai)).toBe(risk);
      expect(maxRisk(risk, argFloor(action, args).risk)).toBe(risk);
    }
  });
});

describe("argFloor (REQ-005)", () => {
  it("amount > 0 or a commitment flag is R3 'amount'; a recipient on a sending action is R2 'recipient'", () => {
    expect(argFloor("web.submit", { ...BASE["web.submit"], amountWon: 1 })).toEqual({ risk: "R3", reasons: ["amount"] });
    expect(argFloor("web.submit", { ...BASE["web.submit"], commitment: true })).toEqual({ risk: "R3", reasons: ["amount"] });
    expect(argFloor("message.send", BASE["message.send"])).toEqual({ risk: "R2", reasons: ["recipient"] });
    expect(argFloor("phone.call", BASE["phone.call"])).toEqual({ risk: "R2", reasons: ["recipient"] });
    expect(argFloor("message.draft", { ...BASE["message.draft"], recipient: "팀장님" })).toEqual({ risk: "R0", reasons: [] });
    expect(argFloor("web.read", BASE["web.read"])).toEqual({ risk: "R0", reasons: [] });
  });
});

describe("parseRisk and maxRisk", () => {
  it("accepts exactly R0..R3 and nothing else", () => {
    expect(["R0", "R1", "R2", "R3"].map(parseRisk)).toEqual(["R0", "R1", "R2", "R3"]);
    for (const value of ["r1", " R1", "R4", "", 2, null, undefined, {}, ["R1"]]) expect(parseRisk(value)).toBeNull();
  });

  it("picks the highest level", () => {
    expect(maxRisk("R0", "R2", "R1")).toBe("R2");
    expect(maxRisk("R3")).toBe("R3");
  });
});

describe("categories (REQ-009, REQ-010, OD-1)", () => {
  it("has eight non-general categories: seven forbidden plus identity verification", () => {
    expect(CATEGORIES).toHaveLength(9);
    expect([...FORBIDDEN_CATEGORIES].sort()).toEqual(
      [
        "money_transfer_credit",
        "investment_crypto",
        "gambling_lottery",
        "medical_prescription",
        "ticket_opening_rush",
        "account_review_vote",
        "adult_illegal",
      ].sort(),
    );
    expect(isForbiddenCategory("identity_verification")).toBe(false);
    expect(isForbiddenCategory("general")).toBe(false);
    for (const category of FORBIDDEN_CATEGORIES) expect(isForbiddenCategory(category)).toBe(true);
  });

  it("an unknown category value is not read as general (closed side)", () => {
    expect(parseCategory("general")).toBe("general");
    expect(parseCategory("identity_verification")).toBe("identity_verification");
    for (const value of ["", "General", "shopping", null, undefined, 3]) expect(parseCategory(value)).toBeNull();
  });

  it("strongerCategory: forbidden > identity_verification > general (audit 3 M-1)", () => {
    expect(strongerCategory("general", "identity_verification")).toBe("identity_verification");
    expect(strongerCategory("identity_verification", "general")).toBe("identity_verification");
    expect(strongerCategory("identity_verification", "investment_crypto")).toBe("investment_crypto");
    expect(strongerCategory("adult_illegal", "general")).toBe("adult_illegal");
    expect(strongerCategory("general", "general")).toBe("general");
  });

  it("the refusal guide is one sentence per language and names no rule text", () => {
    for (const category of FORBIDDEN_CATEGORIES) {
      expect(refusalMessage(category, "ko")).toMatch(/^이 일은 콜비가 대신하지 않아요/);
      expect(refusalMessage(category, "en")).toMatch(/^Kolbi does not do this/);
    }
    expect(refusalMessage("site_not_allowed", "ko")).toContain("사이트");
    expect(refusalMessage("site_action_not_allowed", "ko")).toContain("사이트");
  });
});
