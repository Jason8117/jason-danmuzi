import { describe, expect, it } from "vitest";
import { PRACTICE_ALLOWLIST } from "./allowlist.js";
import { approveSteps, markProcessed, stepFingerprint } from "./fingerprint.js";
import type { PlannedStep } from "./planCheck.js";
import { type GateContext, gatePlan } from "./planGate.js";
import type { ApprovedFingerprints, StepArgs } from "./types.js";

// SPEC-WEB-001 M3: the gate with web reading — sitePolicy (AC-001b, AC-007a/b), optional steps (AC-004f), the
// search step limit (AC-002c, AC-012d), sourced URLs before fingerprints (AC-008b, AC-012f) and the R0 read
// auto-proceed of a replan (AC-012a/b/c, design.md §5.2).

const search = (query = "텀블러 가격", extra: object = {}) => ({
  action: "web.search",
  args: { query },
  purpose: "검색하기",
  risk: "R0",
  category: "general",
  ...extra,
});
const read = (url = "https://a.example.com/p", extra: object = {}) => ({
  action: "web.read",
  args: { url },
  purpose: "페이지 읽기",
  risk: "R0",
  category: "general",
  ...extra,
});
const calendar = (extra: object = {}) => ({ action: "calendar.read", args: { range: "이번 주" }, purpose: "일정", risk: "R1", category: "general", ...extra });
const send = (extra: object = {}) => ({
  action: "message.send",
  args: { channel: "sms", recipient: "엄마", content: "늦어요" },
  purpose: "문자",
  risk: "R2",
  category: "general",
  ...extra,
});
const pay = (site = "evil.example.com") => ({ action: "web.pay", args: { site, item: "표", amountWon: 1000 }, purpose: "결제", risk: "R3", category: "general" });

/** A source table standing in for the run's RunProvenance: placeholders and URLs map to the URL as fetched. */
const SOURCES: Record<string, string> = {
  "[링크1]": "https://a.example.com/p",
  "[링크2]": "https://b.example.com/q",
  "https://a.example.com/p": "https://a.example.com/p",
  "https://b.example.com/q": "https://b.example.com/q",
  "[주소1]": "https://shop.example.com/item/16001234",
};
const HOSTS = new Set(["coupang.com", "a.example.com"]);
function sources(step: PlannedStep): StepArgs | null {
  if (step.action === "web.read") {
    const url = SOURCES[String(step.args.url)];
    return url === undefined ? null : { ...step.args, url };
  }
  if (step.action === "web.search" && typeof step.args.site === "string") {
    return HOSTS.has(step.args.site) ? step.args : null;
  }
  return step.args;
}

const kat: GateContext = { realCalls: true, allowlist: [], language: "ko", sources };
const practice: GateContext = { realCalls: false, allowlist: PRACTICE_ALLOWLIST, language: "ko", sources };

const fp = (raw: ReturnType<typeof read>) => stepFingerprint({ tool: raw.action as "web.read", args: raw.args, replanAfter: false });

/** The state after the first plan's steps were approved and `done` of them processed. */
function approved(steps: { fingerprint: string; risk: "R0" | "R1" | "R2" | "R3" }[], done: number): ApprovedFingerprints {
  let state = approveSteps(steps.map((s) => ({ ...s, category: "general" as const })), "user");
  for (let i = 0; i < done; i++) state = markProcessed(state, i);
  return state;
}
const sFp = stepFingerprint({ tool: "web.search", args: { query: "텀블러 가격" }, replanAfter: true });
const cFp = stepFingerprint({ tool: "calendar.read", args: { range: "이번 주" }, replanAfter: false });

describe("sitePolicy (AC-001b, AC-007a, AC-007b)", () => {
  it("web.search with a sourced site and a request-URL web.read run on an empty allowlist", () => {
    const result = gatePlan({ steps: [search("텀블러", { args: { query: "텀블러", site: "coupang.com" } }), read("[주소1]")] }, kat);
    expect(result).toMatchObject({ status: "running", approvedBy: "auto_r0" });
  });

  it("write actions still need the allowlist: web.pay on an empty list is refused (site_not_allowed)", () => {
    expect(gatePlan({ steps: [search(), pay("shop.example.test")] }, kat)).toMatchObject({ status: "failed", failureCode: "plan_invalid" });
    expect(gatePlan({ steps: [search(), pay()] }, { ...practice, allowlist: [] })).toMatchObject({
      status: "refused",
      refusal: { category: "site_not_allowed" },
    });
  });
});

describe("sources before fingerprints (AC-008b, AC-012f)", () => {
  it("a first-plan web.read whose URL is not in the request fails the run before any step (url_not_sourced)", () => {
    expect(gatePlan({ steps: [read("https://evil.example.com/?q=x")] }, kat)).toEqual({ status: "failed", failureCode: "url_not_sourced" });
    expect(gatePlan({ steps: [read("[링크9]")] }, kat)).toEqual({ status: "failed", failureCode: "url_not_sourced" });
    expect(gatePlan({ steps: [search("텀블러", { args: { query: "텀블러", site: "evil.example.com" } })] }, kat)).toEqual({ status: "failed", failureCode: "url_not_sourced" });
  });

  it("the placeholder becomes its URL in the step args, so [링크1] and the URL have one fingerprint", () => {
    const result = gatePlan({ steps: [read("[링크1]")] }, kat);
    expect(result.status).toBe("running");
    if (result.status !== "running") return;
    expect(result.steps[0]!.args).toEqual({ url: "https://a.example.com/p" });
    expect(result.steps[0]!.fingerprint).toBe(fp(read("https://a.example.com/p")));
    expect(fp(read("https://A.example.com/p/"))).toBe(fp(read("https://a.example.com/p")));
  });

  it("a replan naming an approved URL by its placeholder matches it (no new approval)", () => {
    const state = approved([{ fingerprint: sFp, risk: "R0" }, { fingerprint: fp(read()), risk: "R0" }], 1);
    const result = gatePlan({ steps: [read("[링크1]")] }, { ...practice, replan: { processed: 1, approved: state } });
    expect(result).toMatchObject({ status: "running" });
    expect(result).not.toHaveProperty("autoReadOnly");
  });

  it("an invented placeholder in a replan is url_not_sourced before the fingerprint gate", () => {
    const state = approved([{ fingerprint: sFp, risk: "R0" }], 1);
    expect(gatePlan({ steps: [read("[링크7]")] }, { ...practice, replan: { processed: 1, approved: state } })).toEqual({
      status: "failed",
      failureCode: "url_not_sourced",
    });
  });
});

describe("optional steps and the search limit (AC-004f, AC-002c, AC-012d)", () => {
  it("optional is allowed on web.search and web.read only, and is part of the fingerprint", () => {
    const ok = gatePlan({ steps: [search("텀블러", { optional: true }), read("[링크1]", { optional: true })] }, kat);
    expect(ok).toMatchObject({ status: "running", steps: [{ optional: true }, { optional: true }] });
    expect(gatePlan({ steps: [calendar({ optional: true })] }, practice)).toEqual({ status: "failed", failureCode: "plan_invalid" });
    expect(gatePlan({ steps: [search("텀블러", { optional: "yes" })] }, kat)).toEqual({ status: "failed", failureCode: "plan_invalid" });
    const plain = stepFingerprint({ tool: "web.search", args: { query: "a" } });
    expect(stepFingerprint({ tool: "web.search", args: { query: "a" }, optional: true })).not.toBe(plain);
    expect(stepFingerprint({ tool: "web.search", args: { query: "a" }, optional: false })).toBe(plain);
  });

  it("four web.search steps are plan_too_long; a replan counts the searches already processed", () => {
    expect(gatePlan({ steps: [search("a"), search("b"), search("c")] }, kat).status).toBe("running");
    expect(gatePlan({ steps: [search("a"), search("b"), search("c"), search("d")] }, kat)).toEqual({ status: "failed", failureCode: "plan_too_long" });
    const state = approved([{ fingerprint: sFp, risk: "R0" }, { fingerprint: sFp, risk: "R0" }], 2);
    expect(gatePlan({ steps: [search("텀블러 최저가"), search("텀블러 후기")] }, { ...practice, replan: { processed: 2, approved: state, processedSearches: 2 } })).toEqual({
      status: "failed",
      failureCode: "plan_too_long",
    });
  });
});

describe("replan R0 read auto-proceed (AC-012a/b/c, design.md §5.2)", () => {
  const afterSearch = (extra: { fingerprint: string; risk: "R0" | "R1" | "R2" | "R3" }[] = []) => ({
    ...practice,
    replan: { processed: 1, approved: approved([{ fingerprint: sFp, risk: "R0" }, ...extra], 1), processedSearches: 1 },
  });

  it("a: new R0 reads only run without approval and are marked autoReadOnly", () => {
    const result = gatePlan({ steps: [read("[링크1]"), read("[링크2]")] }, afterSearch());
    expect(result).toMatchObject({ status: "running", autoReadOnly: true, steps: [{ risk: "R0" }, { risk: "R0" }] });
  });

  it("b: a new write step, or a read whose final risk is R1+, goes back to plan approval", () => {
    expect(gatePlan({ steps: [read("[링크1]"), send()] }, afterSearch())).toMatchObject({ status: "awaiting_plan_approval" });
    expect(gatePlan({ steps: [read("[링크1]", { risk: "R1" })] }, afterSearch())).toMatchObject({ status: "awaiting_plan_approval" });
    expect(gatePlan({ steps: [read("[링크1]"), pay()] }, afterSearch())).toMatchObject({ status: "refused", refusal: { category: "site_not_allowed" } });
    expect(gatePlan({ steps: [read("[링크1]", { category: "gambling_lottery" })] }, afterSearch())).toMatchObject({ status: "refused" });
  });

  it("c: kept steps still match as a subsequence; a repeated kept step asks again", () => {
    const ctx = afterSearch([{ fingerprint: cFp, risk: "R1" }]);
    expect(gatePlan({ steps: [read("[링크1]"), calendar()] }, ctx)).toMatchObject({ status: "running", autoReadOnly: true });
    expect(gatePlan({ steps: [calendar(), read("[링크1]")] }, ctx)).toMatchObject({ status: "running", autoReadOnly: true });
    expect(gatePlan({ steps: [calendar(), calendar()] }, ctx)).toMatchObject({ status: "awaiting_plan_approval" });
  });

  it("a replan entirely inside the approved list is not marked autoReadOnly", () => {
    const ctx = afterSearch([{ fingerprint: cFp, risk: "R1" }]);
    const result = gatePlan({ steps: [calendar()] }, ctx);
    expect(result).toMatchObject({ status: "running" });
    expect(result).not.toHaveProperty("autoReadOnly");
  });
});
