import { describe, expect, it } from "vitest";
import { startCovers, startPreview } from "./startCover.js";
import type { RunStep } from "./types.js";

// SPEC-AGENT-001 REQ-006 (owner review 1, OD-2 revision): which R2 steps [시작] approves with their content shown.

const step = (over: Partial<RunStep> = {}): RunStep => ({
  id: "s",
  index: 1,
  tool: "message.send",
  args: { channel: "sms", recipient: "동생", content: "모임 갈게" },
  purpose: "문자 보내기",
  proposedRisk: "R2",
  risk: "R2",
  riskReasons: ["ai"],
  category: "general",
  status: "pending",
  evidence: [],
  ...over,
});
const read = (replanAfter: boolean) => step({ index: 0, tool: "web.read", args: { url: "https://form.example.test" }, risk: "R0", ...(replanAfter && { replanAfter }) });

describe("startCovers (AC-006b, AC-006h)", () => {
  it.each([
    ["an R2 send with its content", step(), true],
    ["an R2 send that relies on a plain read", step({ dependsOn: [0] }), true],
    ["R3", step({ risk: "R3" }), false],
    ["R1", step({ risk: "R1" }), false],
    ["identity verification", step({ category: "identity_verification" }), false],
    ["changed in a replan", step({ changed: true }), false],
    ["declined before", step({ previouslyDeclined: true }), false],
    ["already processed", step({ status: "done" }), false],
    ["a request-number call", step({ tool: "phone.call", args: { target: "식당", goal: "문의", numberSource: "request", numberRef: "request:1" } }), true],
    ["a contact call", step({ tool: "phone.call", args: { target: "엄마", goal: "안부", numberSource: "contact", contactQuery: "엄마" } }), false],
    ["a place call", step({ tool: "phone.call", args: { target: "식당", goal: "문의", numberSource: "place", placeQuery: "식당" } }), false],
  ])("%s → %s", (_name, s, expected) => {
    expect(startCovers(s, [read(false), s])).toBe(expected);
  });

  it("content decided after a replanAfter read is never covered", () => {
    const s = step({ dependsOn: [0] });
    expect(startCovers(s, [read(true), s])).toBe(false);
  });

  it("a call preview carries the full request number; a number that is not there gives no preview", () => {
    const call = step({ tool: "phone.call", args: { target: "식당", goal: "문의", numberSource: "request", numberRef: "request:1" } });
    expect(startPreview(call, "문의", ["+8221110000"], "ko")).toEqual({ to: "식당에 전화", preview: "문의", number: "+8221110000", sourceLabel: "요청에서" });
    expect(startPreview(call, "문의", [], "ko")).toBeUndefined();
    expect(startPreview(step(), "모임 갈게", [], "ko")).toEqual({ to: "동생에게", preview: "모임 갈게" });
    expect(startPreview(step({ tool: "web.submit", args: { site: "form.example.test", form: "참가 신청", content: "김민수 1명" } }), "김민수 1명", [], "en")).toEqual({
      to: "'참가 신청' on form.example.test",
      preview: "김민수 1명",
    });
  });
});
