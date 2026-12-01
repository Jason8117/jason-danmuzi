import { describe, expect, it } from "vitest";
import { SENSITIVE_PLACEHOLDER } from "./approvalComment.js";
import { APPROVAL_KINDS, amountAppearsIn, checkApprovalDetails } from "./approvalDetails.js";

describe("amountAppearsIn (SPEC-SRV-001 AC-015, design.md §4.3)", () => {
  it.each([
    ["예약금 30,000원을 결제할까요?", 30000],
    ["예약금 30000원을 결제할까요?", 30000],
    ["예약금 3만 원을 결제할까요?", 30000],
    ["예약금 1만 5천 원을 결제할까요?", 15000],
    ["예약금 30만 원을 결제할까요?", 300000],
    ["예약금 1만 원을 결제할까요?", 10000],
    ["The deposit is 10,000 won. OK?", 10000],
    ["The deposit is 10,000 WON. OK?", 10000],
    ["할인 뒤 월 요금은 44,000원이고 12개월 약정이 붙습니다. 진행할까요?", 44000],
    ["수수료 5천 원이 붙어요", 5000],
    // Sync audit 1 N1: what may follow 원 directly (a particle or counter word) or after a space.
    ["예약금 1만 원 결제할까요?", 10000],
    ["10,000원어치", 10000],
    ["1만 원권", 10000],
    ["1인당 2만원씩 결제할까요?", 20000],
    ["예약금은 5천원입니다", 5000],
    ["총 3만원까지 괜찮아요?", 30000],
    ["예약금 1만원.", 10000],
  ])("finds %j as %d", (question, amount) => {
    expect(amountAppearsIn(question, amount)).toBe(true);
  });

  it.each([
    ["예약금 130000원", 30000],
    ["예약금 1만 5천 원", 5000],
    ["예약금 15,000원", 5000],
    ["예약금 30만 원을 결제할까요?", 30],
    ["예약금 3만 원", 3],
    ["1천만 원 계약", 1000],
    ["1.5만 원", 5],
    ["1.5만 원", 15000],
    ["1인당 예약금 1만 원을 결제할까요?", 1],
    ["예약금 30,000이 필요해요", 30000],
    ["1억5000만원", 5000],
    ["1천500원", 500],
    // Sync audit 1 N1: 원 opening a word such as 원하다 is not the unit.
    ["몇 개 원하시나요? 2 원하시면 결제할까요?", 2],
    ["주문 수량 2 원하시나요?", 2],
    ["3 원해요", 3],
    ["2원한다면 바로 진행할게요", 2],
    ["The deposit is 10 wonderful", 10],
  ])("does not find %j as %d", (question, amount) => {
    expect(amountAppearsIn(question, amount)).toBe(false);
  });
});

describe("checkApprovalDetails (SPEC-SRV-001 AC-015)", () => {
  const Q = "예약금 1만 원을 결제할까요?";

  it("(a) keeps three valid values", () => {
    expect(checkApprovalDetails(Q, { kind: "payment", amountWon: 10000, options: ["1만 원까지만"] })).toEqual({
      kind: "payment",
      amountWon: 10000,
      options: ["1만 원까지만"],
    });
  });

  it("(b)(c)(g) drops only the bad field", () => {
    expect(checkApprovalDetails(Q, { kind: "payment", amountWon: 20000 })).toEqual({ kind: "payment" });
    expect(checkApprovalDetails(Q, { kind: "tip", amountWon: 10000 })).toEqual({ amountWon: 10000 });
    for (const amountWon of [10000.5, -1, 100_000_000, "10000", null]) {
      expect(checkApprovalDetails(Q, { kind: "payment", amountWon }), String(amountWon)).toEqual({ kind: "payment" });
    }
  });

  it("(d) masks card numbers, drops long and extra options, keeps at most three", () => {
    const result = checkApprovalDetails(Q, {
      options: ["카드 1234 5678 9012 3456", "가".repeat(31), "창가", "카드로만", "8시도 괜찮음", "넷째"],
    });
    expect(result.options).toEqual([`카드 ${SENSITIVE_PLACEHOLDER}`, "창가", "카드로만"]);
  });

  it("(f) a string option list or string amount is dropped alone", () => {
    expect(checkApprovalDetails(Q, { kind: "payment", amountWon: "10000", options: "카드로만" })).toEqual({ kind: "payment" });
  });

  it("(e) nothing at all gives an empty object", () => {
    expect(checkApprovalDetails(Q, {})).toEqual({});
    expect(checkApprovalDetails(Q, { options: [] })).toEqual({});
  });

  it("knows the six kinds", () => {
    expect(APPROVAL_KINDS).toEqual(["payment", "fee", "contract", "booking_confirm", "personal_info", "other"]);
  });
});
