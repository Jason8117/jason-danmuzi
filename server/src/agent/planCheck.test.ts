import { describe, expect, it } from "vitest";
import { MAX_STEPS, checkPlan } from "./planCheck.js";
import { finalRisk } from "./risk.js";

// SPEC-AGENT-001 M1: plan check (AC-002b/c, AC-003c, AC-004 plan_too_long, REQ-002, REQ-004).

const read = (extra: object = {}) => ({
  action: "web.read",
  args: { url: "https://shop.example.com/item" },
  purpose: "가격 알아보기",
  risk: "R0",
  category: "general",
  ...extra,
});
const call = (extra: object = {}) => ({
  action: "phone.call",
  args: { target: "라 파스타", goal: "예약 문의", numberSource: "place", placeQuery: "라 파스타 강남" },
  purpose: "예약 문의 전화",
  risk: "R2",
  category: "general",
  ...extra,
});

describe("checkPlan (REQ-002, REQ-003, REQ-004)", () => {
  it("accepts a valid plan and normalizes defaults", () => {
    const result = checkPlan({ steps: [read({ replanAfter: true }), call({ dependsOn: [0] })] }, { realCalls: false });
    expect(result).toMatchObject({
      ok: true,
      steps: [
        { action: "web.read", category: "general", dependsOn: [], replanAfter: true, proposedRisk: "R0" },
        { action: "phone.call", category: "general", dependsOn: [0], replanAfter: false, proposedRisk: "R2" },
      ],
    });
  });

  it("an empty plan is plan_empty (AC-003c), unless the caller allows it (replan with nothing left)", () => {
    expect(checkPlan({ steps: [] }, { realCalls: false })).toMatchObject({ ok: false, code: "plan_empty" });
    expect(checkPlan({ steps: [] }, { realCalls: false, allowEmpty: true })).toEqual({ ok: true, steps: [] });
  });

  it("more than eight steps is plan_too_long, counting already processed steps (AC-004, AC-008e (5))", () => {
    expect(MAX_STEPS).toBe(8);
    expect(checkPlan({ steps: Array.from({ length: 8 }, () => read()) }, { realCalls: false }).ok).toBe(true);
    expect(checkPlan({ steps: Array.from({ length: 9 }, () => read()) }, { realCalls: false })).toMatchObject({
      ok: false,
      code: "plan_too_long",
    });
    expect(checkPlan({ steps: Array.from({ length: 8 }, () => read()) }, { realCalls: false, processed: 1 })).toMatchObject({
      ok: false,
      code: "plan_too_long",
    });
  });

  it.each([
    ["not an object", "steps"],
    ["steps not a list", { steps: "web.read" }],
    ["unknown action", { steps: [read({ action: "bank.transfer" })] }],
    ["bad args", { steps: [read({ args: { query: "x" } })] }],
    ["phone number in goal", { steps: [call({ args: { target: "가게", goal: "010-1234-5678로 예약", numberSource: "found" } })] }],
    ["unknown category", { steps: [read({ category: "shopping" })] }],
    ["missing category", { steps: [read({ category: undefined })] }],
    ["dependsOn itself", { steps: [read(), read({ dependsOn: [1] })] }],
    ["dependsOn a later step", { steps: [read({ dependsOn: [1] }), read()] }],
    ["dependsOn a missing step", { steps: [read(), read({ dependsOn: [7] })] }],
    ["dependsOn not integers", { steps: [read(), read({ dependsOn: ["0"] })] }],
    ["dependsOn negative", { steps: [read(), read({ dependsOn: [-1] })] }],
    ["replanAfter not boolean", { steps: [read({ replanAfter: "yes" })] }],
    ["purpose missing", { steps: [read({ purpose: "" })] }],
    ["step not an object", { steps: [null] }],
  ])("rejects %s as plan_invalid (AC-002c)", (_name, raw) => {
    expect(checkPlan(raw, { realCalls: false })).toMatchObject({ ok: false, code: "plan_invalid" });
  });

  it("a real-call server rejects actions without a real adapter (AC-002b)", () => {
    // SPEC-WEB-001: web.read is a real adapter now, so a fake action stands for "not offered on a real-call server".
    expect(checkPlan({ steps: [read({ action: "calendar.read", args: { range: "이번 주" } })] }, { realCalls: true })).toMatchObject({ ok: false, code: "plan_invalid" });
    expect(checkPlan({ steps: [call()] }, { realCalls: true }).ok).toBe(true);
  });

  it("a replan numbers its steps after the processed ones, so dependsOn may point at a processed step", () => {
    const result = checkPlan({ steps: [read({ dependsOn: [0] }), read({ dependsOn: [0, 1, 1] })] }, { realCalls: false, processed: 1 });
    expect(result).toMatchObject({ ok: true, steps: [{ dependsOn: [0] }, { dependsOn: [0, 1] }] });
    expect(checkPlan({ steps: [read({ dependsOn: [1] })] }, { realCalls: false, processed: 1 })).toMatchObject({
      ok: false,
      code: "plan_invalid",
    });
  });

  it("purpose is masked and capped at 120 characters", () => {
    const result = checkPlan({ steps: [read({ purpose: `카드 1234 5678 9012 3456 ${"가".repeat(200)}` })] }, { realCalls: false });
    expect(result.ok).toBe(true);
    if (!result.ok) return;
    expect(result.steps[0]!.purpose).toContain("[민감정보 삭제]");
    expect(Array.from(result.steps[0]!.purpose).length).toBeLessThanOrEqual(120);
  });

  it("an amount written in words reads as unknown money: the plan stays, the step is R3 (WEB-001 follow-up)", () => {
    const site = "shop.example.test";
    const common = { purpose: "주문", risk: "R2", category: "general", dependsOn: [0] };
    const result = checkPlan(
      {
        steps: [
          read({ replanAfter: true }),
          { action: "web.commit", args: { site, item: "고른 텀블러", amountWon: "읽은 가격" }, ...common },
          { action: "web.pay", args: { site, item: "고른 텀블러", amountWon: "아직 모름" }, ...common },
          { action: "web.submit", args: { site, form: "예약", content: "커트", amountWon: "읽은 예약금", commitment: false }, ...common },
        ],
      },
      { realCalls: false },
    );
    if (!result.ok) throw new Error(result.reason);
    for (const step of result.steps.slice(1)) {
      expect(step.args).not.toHaveProperty("amountWon");
      expect(step.args.commitment).toBe(true);
      expect(finalRisk({ action: step.action, args: step.args, proposedRisk: step.proposedRisk }).risk).toBe("R3");
    }
  });

  it("a known amount stays as written, and only money actions take the unknown-amount reading", () => {
    const pay = { action: "web.pay", args: { site: "shop.example.test", item: "공연표", amountWon: 30000 }, purpose: "결제", risk: "R3", category: "general" };
    expect(checkPlan({ steps: [pay] }, { realCalls: false })).toMatchObject({ ok: true, steps: [{ args: { amountWon: 30000 } }] });
    expect(checkPlan({ steps: [read({ args: { url: "https://shop.example.com/item", amountWon: "읽은 가격" } })] }, { realCalls: false }).ok).toBe(false);
  });

  it("keeps an unknown proposed risk as null for finalRisk to read as R2", () => {
    const result = checkPlan({ steps: [read({ risk: "R7" }), read({ risk: undefined })] }, { realCalls: false });
    expect(result).toMatchObject({ ok: true, steps: [{ proposedRisk: null }, { proposedRisk: null }] });
  });
});
