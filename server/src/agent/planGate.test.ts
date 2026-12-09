import { describe, expect, it } from "vitest";
import { PRACTICE_ALLOWLIST } from "./allowlist.js";
import { approveSteps, markProcessed } from "./fingerprint.js";
import { type GateContext, gatePlan } from "./planGate.js";
import type { ApprovedFingerprints } from "./types.js";

// SPEC-AGENT-001 M1: the gate order for a first plan and a replan
// (REQ-008 ① plan check → ② category → ③ allowlist → ④ final risk → ⑤ fingerprints; AC-006a, AC-008a/d/e, AC-009, AC-010, AC-011b).

// SPEC-WEB-001: web.read takes a URL (no sources hook here, so args are used as written); off-allowlist sites are
// tested with a write action, since read steps no longer pass the allowlist (sitePolicy "open").
const read = (site = "shop.example.test", extra: object = {}) => ({
  action: "web.read",
  args: { url: `https://${site}/` },
  purpose: "가격 알아보기",
  risk: "R0",
  category: "general",
  ...extra,
});
const draft = (extra: object = {}) => ({
  action: "message.draft",
  args: { channel: "email", content: "초안" },
  purpose: "초안 쓰기",
  risk: "R1",
  category: "general",
  ...extra,
});
const send = (extra: object = {}) => ({
  action: "message.send",
  args: { channel: "sms", recipient: "엄마", content: "늦어요" },
  purpose: "문자 보내기",
  risk: "R2",
  category: "general",
  ...extra,
});

const ctx: GateContext = { realCalls: false, allowlist: PRACTICE_ALLOWLIST, language: "ko" };

describe("first plan", () => {
  it("R0 only starts without plan approval and auto-approves the fingerprints (AC-006a)", () => {
    const result = gatePlan({ steps: [read(), read("form.example.test")] }, ctx);
    expect(result.status).toBe("running");
    if (result.status !== "running") return;
    expect(result.approvedBy).toBe("auto_r0");
    expect(result.steps.map((step) => step.risk)).toEqual(["R0", "R0"]);
    expect(result.steps.every((step) => /^[0-9a-f]{64}$/.test(step.fingerprint))).toBe(true);
  });

  it("any R1+ step waits for plan approval with final risks computed (AC-006b)", () => {
    const result = gatePlan({ steps: [read(), draft(), send({ risk: "R0" })] }, ctx);
    expect(result).toMatchObject({
      status: "awaiting_plan_approval",
      steps: [{ risk: "R0" }, { risk: "R1" }, { risk: "R2", riskReasons: ["tool", "recipient"], proposedRisk: "R0" }],
    });
  });

  it.each(["plan_invalid", "plan_empty", "plan_too_long"] as const)("plan check failures end as failed: %s", (code) => {
    const raw =
      code === "plan_invalid" ? { steps: [read("shop.example.test", { action: "bank.transfer" })] } : code === "plan_empty" ? { steps: [] } : { steps: Array.from({ length: 9 }, () => read()) };
    expect(gatePlan(raw, ctx)).toEqual({ status: "failed", failureCode: code });
  });

  it.each([
    "money_transfer_credit",
    "investment_crypto",
    "gambling_lottery",
    "medical_prescription",
    "ticket_opening_rush",
    "account_review_vote",
    "adult_illegal",
  ] as const)("a forbidden category anywhere (third step) refuses the whole plan: %s (AC-009)", (category) => {
    const result = gatePlan({ steps: [read(), draft(), send({ category })] }, ctx);
    expect(result).toMatchObject({ status: "refused", stepIndex: 2, refusal: { category } });
    if (result.status === "refused") expect(result.refusal.message).toMatch(/^이 일은 콜비가 대신하지 않아요/);
  });

  it("category comes before the allowlist: forbidden + unknown site refuses with the category (AC-009, audit 3 M-3)", () => {
    const result = gatePlan({ steps: [read("evil.example.com", { category: "gambling_lottery" })] }, ctx);
    expect(result).toMatchObject({ status: "refused", refusal: { category: "gambling_lottery" } });
  });

  it("the plan check comes before the category: an invalid step fails even beside a forbidden one", () => {
    expect(gatePlan({ steps: [read("x", { category: "adult_illegal" }), read("shop.example.test", { category: "nope" })] }, ctx)).toEqual({
      status: "failed",
      failureCode: "plan_invalid",
    });
  });

  it("identity verification is a hand-off slot, not a refusal (AC-010)", () => {
    const result = gatePlan({ steps: [read(), read("form.example.test", { category: "identity_verification" }), draft()] }, ctx);
    expect(result).toMatchObject({
      status: "awaiting_plan_approval",
      steps: [{ handoff: false }, { handoff: true, category: "identity_verification" }, { handoff: false }],
    });
  });

  it("allowlist: unknown site and site action refusals (AC-011a, AC-011b)", () => {
    const commitOnEvil = { action: "web.commit", args: { site: "evil.example.com", item: "신청" }, purpose: "확정", risk: "R3", category: "general" };
    expect(gatePlan({ steps: [commitOnEvil] }, ctx)).toMatchObject({
      status: "refused",
      refusal: { category: "site_not_allowed" },
      stepIndex: 0,
    });
    const submitOnShop = { action: "web.submit", args: { site: "shop.example.test", form: "예매", content: "2매" }, purpose: "예매 확정", risk: "R2", category: "general" };
    expect(gatePlan({ steps: [submitOnShop] }, ctx)).toMatchObject({ status: "refused", refusal: { category: "site_action_not_allowed" } });
    const commitOnForm = { action: "web.commit", args: { site: "form.example.test", item: "신청" }, purpose: "확정", risk: "R3", category: "general" };
    expect(gatePlan({ steps: [commitOnForm] }, ctx)).toMatchObject({ status: "refused", refusal: { category: "site_action_not_allowed" } });
    const commitOnShop = { action: "web.commit", args: { site: "shop.example.test", item: "콘서트 2매" }, purpose: "예매 확정", risk: "R0", category: "general" };
    expect(gatePlan({ steps: [commitOnShop] }, ctx)).toMatchObject({ status: "awaiting_plan_approval", steps: [{ risk: "R3" }] });
  });
});

describe("replan (REQ-008, design §2.5.1)", () => {
  /** Approved [a (replanAfter), b, c]; a done -> usedUpTo 1. */
  function stateAfterFirst(steps: object[]): ApprovedFingerprints {
    const first = gatePlan({ steps }, ctx);
    if (first.status !== "awaiting_plan_approval" && first.status !== "running") throw new Error(first.status);
    return markProcessed(approveSteps(first.steps, "user"), 0);
  }
  const a = read("shop.example.test", { replanAfter: true });
  const b = send();
  const c = draft();
  const replan = (approved: ApprovedFingerprints, steps: object[], processed = 1) =>
    gatePlan({ steps }, { ...ctx, replan: { processed, approved } });

  it("inside the approved fingerprints -> running; outside -> awaiting_plan_approval with changed marks (AC-008a)", () => {
    const approved = stateAfterFirst([a, b, c]);
    expect(replan(approved, [b, c])).toMatchObject({ status: "running" });
    expect(replan(approved, [c])).toMatchObject({ status: "running" });
    expect(replan(approved, [c, b])).toMatchObject({ status: "awaiting_plan_approval" });
    expect(replan(approved, [b, draft({ args: { channel: "email", content: "다른 초안" } })])).toMatchObject({
      status: "awaiting_plan_approval",
      steps: [{ changed: false }, { changed: true }],
    });
    expect(replan(approved, [send({ risk: "R3" }), c])).toMatchObject({ status: "awaiting_plan_approval", steps: [{ changed: true }, { changed: false }] });
    expect(replan(approved, [send({ args: { channel: "sms", recipient: "아빠", content: "늦어요" } }), c])).toMatchObject({
      status: "awaiting_plan_approval",
    });
  });

  it("the gate order holds for a replan: invalid, too long, forbidden, site, site action, empty, identity (AC-008e)", () => {
    const approved = stateAfterFirst([a, b, c]);
    // (1) forbidden and also outside the fingerprints -> refused, never awaiting_plan_approval
    expect(replan(approved, [send({ category: "money_transfer_credit", args: { channel: "sms", recipient: "모르는 사람", content: "송금" } })])).toMatchObject({
      status: "refused",
      refusal: { category: "money_transfer_credit" },
    });
    // (2) site not allowed
    const commitOnEvil = { action: "web.commit", args: { site: "evil.example.com", item: "신청" }, purpose: "확정", risk: "R3", category: "general" };
    expect(replan(approved, [commitOnEvil])).toMatchObject({ status: "refused", refusal: { category: "site_not_allowed" } });
    // (3) site action not allowed
    const commitOnForm = { action: "web.commit", args: { site: "form.example.test", item: "신청" }, purpose: "확정", risk: "R3", category: "general" };
    expect(replan(approved, [commitOnForm])).toMatchObject({ status: "refused", refusal: { category: "site_action_not_allowed" } });
    // (4) invalid
    expect(replan(approved, [read("shop.example.test", { args: {} })])).toEqual({ status: "failed", failureCode: "plan_invalid" });
    // (5) 1 processed + 8 new = 9
    expect(replan(approved, Array.from({ length: 8 }, () => c))).toEqual({ status: "failed", failureCode: "plan_too_long" });
    // (6) nothing left
    expect(replan(approved, [])).toEqual({ status: "summarizing" });
    // (7) identity verification inside the fingerprints is not refused; the step stays a hand-off slot
    const withIdentity = stateAfterFirst([a, read("form.example.test", { category: "identity_verification" }), c]);
    expect(replan(withIdentity, [read("form.example.test", { category: "identity_verification" }), c])).toMatchObject({
      status: "running",
      steps: [{ handoff: true }, { handoff: false }],
    });
  });

  it("M-1: identity verification re-sent as general keeps the hand-off; R3 re-sent as R2 stays R3 (AC-008a (3), (4))", () => {
    const withIdentity = stateAfterFirst([a, read("form.example.test", { category: "identity_verification" })]);
    expect(replan(withIdentity, [read("form.example.test", { category: "general" })])).toMatchObject({
      status: "running",
      steps: [{ handoff: true, category: "identity_verification" }],
    });
    const submit = { action: "web.submit", args: { site: "form.example.test", form: "문의", content: "x" }, purpose: "문의", risk: "R3", category: "general" };
    const withR3 = stateAfterFirst([a, submit]);
    expect(replan(withR3, [{ ...submit, risk: "R2" }])).toMatchObject({ status: "running", steps: [{ risk: "R3" }] });
  });

  it("an auto-approved R0 run that gains a new R1 step needs approval (AC-008d)", () => {
    const first = gatePlan({ steps: [a, read("form.example.test")] }, ctx);
    if (first.status !== "running") throw new Error(first.status);
    const approved = markProcessed(approveSteps(first.steps, first.approvedBy ?? "user"), 0);
    expect(approved.approvedBy).toBe("auto_r0");
    expect(replan(approved, [read("form.example.test"), draft()])).toMatchObject({ status: "awaiting_plan_approval" });
  });

  it("flags a step the user declined before (AC-008a (2))", () => {
    let approved = stateAfterFirst([a, b, read("form.example.test", { replanAfter: true })]);
    approved = markProcessed(approved, 1, { declined: true });
    approved = markProcessed(approved, 2);
    expect(replan(approved, [b], 3)).toMatchObject({
      status: "awaiting_plan_approval",
      steps: [{ changed: true, previouslyDeclined: true }],
    });
  });
});
