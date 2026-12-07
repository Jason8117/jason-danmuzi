import { describe, expect, it } from "vitest";
import {
  acceptReplan,
  approveSteps,
  markProcessed,
  matchReplan,
  normalizeArgs,
  rewriteSteps,
  stepFingerprint,
  type FingerprintedStep,
} from "./fingerprint.js";
import type { ApprovedFingerprints, CategoryId, RiskLevel, StepArgs, ToolActionId } from "./types.js";

// SPEC-AGENT-001 M1: step fingerprints and ordered-subsequence matching (AC-008a~d, REQ-008, design §2.4),
// with the audit 3 fixes M-1 (matched steps never weaken) and M-2 (steps rewrite, list position = index).

const fp = (tool: ToolActionId, args: StepArgs, replanAfter = false) => stepFingerprint({ tool, args, replanAfter });

describe("stepFingerprint normalization (AC-008b)", () => {
  const pairs: [ToolActionId, StepArgs, StepArgs][] = [
    ["web.read", { site: "shop.example.test", query: "공연 가격" }, { site: "SHOP.example.test.", query: "공연 가격" }],
    ["web.read", { site: "shop.example.test", query: "공연 가격" }, { site: "shop.example.test", query: "  공연   가격 " }],
    ["web.read", { site: "shop.example.test", query: "Concert Price" }, { site: "shop.example.test", query: "concert price" }],
    ["message.send", { channel: "sms", recipient: "010-1234-5678", content: "늦어요" }, { channel: "sms", recipient: "01012345678", content: "늦어요" }],
    ["message.send", { channel: "sms", recipient: "+82 10 1234 5678", content: "늦어요" }, { channel: "sms", recipient: "010.1234.5678", content: "늦어요" }],
    ["message.send", { channel: "sms", recipient: "엄마", content: "7시 도착" }, { channel: "SMS", recipient: "엄마", content: "7시  도착" }],
    ["web.pay", { site: "shop.example.test", item: "콘서트 2매", amountWon: 30000 }, { item: "콘서트 2매", amountWon: 30000.0, site: "shop.example.test" }],
    ["phone.call", { target: "라 파스타", goal: "예약 문의", numberSource: "place", placeQuery: "라 파스타 강남" }, { target: "라  파스타", goal: "예약 문의 ", numberSource: "place", placeQuery: "라 파스타 강남" }],
    ["phone.call", { target: "가게", goal: "문의", numberSource: "request", numberRef: "request:1", conditions: ["7시 이후"] }, { target: "가게", goal: "문의", numberSource: "request", numberRef: "request:1", conditions: [" 7시 이후 "] }],
    ["doc.create", { title: "Price Table", content: "A\tB" }, { title: "price table", content: "a b" }],
  ];

  it.each(pairs)("%s: %j == %j", (tool, a, b) => {
    expect(fp(tool, a)).toBe(fp(tool, b));
    expect(fp(tool, a)).toMatch(/^[0-9a-f]{64}$/);
  });

  it("replanAfter, the tool, any argument value and the number source change the fingerprint", () => {
    const args = { site: "shop.example.test", query: "가격" };
    expect(fp("web.read", args, true)).not.toBe(fp("web.read", args, false));
    expect(fp("web.read", args)).not.toBe(fp("web.submit", args));
    expect(fp("web.read", args)).not.toBe(fp("web.read", { ...args, query: "가격 비교" }));
    const call = { target: "가게", goal: "문의" };
    expect(fp("phone.call", { ...call, numberSource: "place", placeQuery: "가게" })).not.toBe(
      fp("phone.call", { ...call, numberSource: "contact", contactQuery: "가게" }),
    );
    expect(fp("message.send", { channel: "sms", recipient: "010-1234-5678", content: "x" })).not.toBe(
      fp("message.send", { channel: "sms", recipient: "010-1234-5679", content: "x" }),
    );
  });

  it("normalizeArgs sorts keys and keeps numbers as integers", () => {
    expect(JSON.stringify(normalizeArgs({ b: " X ", a: 2.0 }))).toBe('{"a":2,"b":"x"}');
  });
});

// Short readable fingerprints for the matching rules; levels default to R2 general.
const s = (fingerprint: string, risk: RiskLevel = "R2", category: CategoryId = "general"): FingerprintedStep => ({
  fingerprint,
  risk,
  category,
});
const approved = (items: FingerprintedStep[], usedUpTo = 0, declined: string[] = []): ApprovedFingerprints => ({
  ...approveSteps(items, "user"),
  usedUpTo,
  declined,
});

describe("approveSteps and markProcessed (AC-006a, AC-008c)", () => {
  it("stores the ordered list with duplicates, usedUpTo 0 and the approver", () => {
    expect(approveSteps([s("a", "R0"), s("b", "R0"), s("a", "R0")], "auto_r0")).toEqual({
      list: ["a", "b", "a"],
      levels: [
        { risk: "R0", category: "general" },
        { risk: "R0", category: "general" },
        { risk: "R0", category: "general" },
      ],
      usedUpTo: 0,
      approvedBy: "auto_r0",
      declined: [],
    });
  });

  it("usedUpTo moves to the position after each processed item, only forward; declined keeps rejected fingerprints", () => {
    let state = approveSteps([s("a"), s("b"), s("c"), s("d")], "user");
    state = markProcessed(state, 0); // done
    expect(state.usedUpTo).toBe(1);
    state = markProcessed(state, 1, { declined: true }); // rejected or expired
    expect(state).toMatchObject({ usedUpTo: 2, declined: ["b"] });
    state = markProcessed(state, 2); // handed off counts as processed too
    expect(state.usedUpTo).toBe(3);
    state = markProcessed(state, 1); // never moves back
    expect(state.usedUpTo).toBe(3);
  });
});

describe("matchReplan: ordered subsequence of the unprocessed part (AC-008a)", () => {
  const base = () => markProcessed(approved([s("a"), s("b"), s("c")]), 0); // a done, A = [b, c]

  it.each([
    ["[b, c]", [s("b"), s("c")], true],
    ["[c]", [s("c")], true],
    ["[] (all dropped)", [], true],
    ["[c, b] order changed", [s("c"), s("b")], false],
    ["[b, b, c] repeated", [s("b"), s("b"), s("c")], false],
    ["[b, d] new step", [s("b"), s("d")], false],
    ["[b (risk up), c]", [s("b", "R3"), s("c")], false],
    ["[a, b, c] re-runs a processed step", [s("a"), s("b"), s("c")], false],
  ])("%s -> within %s", (_name, next, within) => {
    expect(matchReplan(base(), next).within).toBe(within);
  });

  it("marks the changed positions and the previously declined ones", () => {
    const state = markProcessed(markProcessed(approved([s("a"), s("b"), s("c")]), 0), 1, { declined: true });
    const result = matchReplan(markProcessed(state, 2), [s("b"), s("e")]);
    expect(result).toEqual({ within: false, changed: [0, 1], previouslyDeclined: [0] });
  });

  it("reproduction 1: drop, run, then the dropped-and-run step again is outside (AC-008a (1))", () => {
    let state = markProcessed(approved([s("a"), s("b"), s("c"), s("d")]), 0);
    expect(matchReplan(state, [s("c"), s("d")]).within).toBe(true);
    state = acceptReplan(state, [s("c"), s("d")]);
    expect(state.list).toEqual(["a", "c", "d"]);
    state = markProcessed(state, 1); // c done
    expect(matchReplan(state, [s("c"), s("d")]).within).toBe(false);
  });

  it("reproduction 2: a declined step coming back is outside and flagged (AC-008a (2))", () => {
    let state = markProcessed(approved([s("a"), s("b"), s("c")]), 0);
    state = markProcessed(state, 1, { declined: true });
    state = markProcessed(state, 2);
    expect(matchReplan(state, [s("b")])).toEqual({ within: false, changed: [0], previouslyDeclined: [0] });
  });

  it("M-1: a matched step keeps the stronger category and risk from approval (AC-008a (3), (4))", () => {
    const state = markProcessed(
      approved([s("a", "R0"), s("b", "R0", "identity_verification"), s("c", "R3")]),
      0,
    );
    const result = matchReplan(state, [s("b", "R0", "general"), s("c", "R2", "general")]);
    expect(result).toEqual({
      within: true,
      levels: [
        { risk: "R0", category: "identity_verification" },
        { risk: "R3", category: "general" },
      ],
    });
  });

  it("M-1: a matched step may become stronger without leaving the approved plan", () => {
    const state = markProcessed(approved([s("a", "R0"), s("b", "R2")]), 0);
    expect(matchReplan(state, [s("b", "R2", "identity_verification")])).toEqual({
      within: true,
      levels: [{ risk: "R2", category: "identity_verification" }],
    });
  });
});

describe("acceptReplan and rewriteSteps (AC-008c, audit 3 M-2)", () => {
  it("rewrites the list as processed prefix + new steps, keeps usedUpTo, records a user re-approval", () => {
    const state = markProcessed(approved([s("a"), s("b"), s("c"), s("d")]), 0);
    const accepted = acceptReplan(state, [s("c"), s("d", "R3")], "user");
    expect(accepted).toMatchObject({ list: ["a", "c", "d"], usedUpTo: 1, approvedBy: "user" });
    expect(accepted.levels.map((l) => l.risk)).toEqual(["R2", "R2", "R3"]);
    expect(markProcessed(accepted, 1).usedUpTo).toBe(2);
    // auto_r0 stays when the gate let the replan through without the user.
    const auto = acceptReplan({ ...state, approvedBy: "auto_r0" }, [s("c")]);
    expect(auto.approvedBy).toBe("auto_r0");
  });

  it("rewriteSteps keeps processed steps in order, drops the rest and renumbers from 0", () => {
    const processed = [{ id: "a", index: 0 }];
    const next = [
      { id: "c", index: 99 },
      { id: "d", index: 5 },
    ];
    expect(rewriteSteps(processed, next)).toEqual([
      { id: "a", index: 0 },
      { id: "c", index: 1 },
      { id: "d", index: 2 },
    ]);
  });
});
