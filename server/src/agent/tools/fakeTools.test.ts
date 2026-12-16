import { describe, expect, it } from "vitest";
import { TOOL_ACTIONS } from "../registry.js";
import type { EvidenceRef, RunStep, StepArgs, ToolActionId } from "../types.js";
import { INJECTION_PAGE, createFakeTools } from "./fakeTools.js";
import type { ToolContext } from "./toolAdapter.js";

// SPEC-AGENT-001 M2: the eight fake tools (design.md §2.2 "fake" rows, §2.8): fixed outputs from the arguments,
// one placeholder screenshot each, and no real side effect (web.commit / web.pay stop right before).

const ref: EvidenceRef = { id: "e1", kind: "screenshot", mime: "image/png", bytes: 1, sha256: "x", at: "t" };

function ctx(): ToolContext & { shots: number } {
  const c = {
    userId: "owner",
    runId: "r",
    language: "ko" as const,
    signal: new AbortController().signal,
    requesterName: "김민수",
    shots: 0,
    evidence: {
      placeholder: async () => {
        c.shots += 1;
        return ref;
      },
    },
  };
  return c;
}

const step = (tool: ToolActionId, args: StepArgs): RunStep => ({
  id: "s",
  index: 0,
  tool,
  args,
  purpose: "p",
  proposedRisk: "R0",
  risk: "R0",
  riskReasons: ["ai"],
  category: "general",
  status: "running",
  evidence: [],
});

const ARGS: Record<Exclude<ToolActionId, "phone.call">, StepArgs> = {
  "web.read": { site: "shop.example.test", query: "가격" },
  "web.submit": { site: "form.example.test", form: "문의", content: "영업시간 문의" },
  "web.commit": { site: "shop.example.test", item: "공연표 2장" },
  "web.pay": { site: "shop.example.test", item: "공연표 2장", amountWon: 30000 },
  "message.draft": { channel: "email", subject: "회의", content: "초안" },
  "message.send": { channel: "sms", recipient: "엄마", content: "늦어요" },
  "calendar.read": { range: "이번 주" },
  "doc.create": { title: "메모", content: "내용" },
};

describe("createFakeTools", () => {
  const tools = createFakeTools();

  it("covers every registry action except phone.call, all fake", () => {
    expect(Object.keys(tools).sort()).toEqual(TOOL_ACTIONS.filter((a) => a !== "phone.call").sort());
    expect(Object.values(tools).every((tool) => tool.kind === "fake")).toBe(true);
  });

  it.each(Object.entries(ARGS))("%s answers deterministically with one placeholder screenshot", async (action, args) => {
    const tool = tools[action as keyof typeof ARGS];
    const c1 = ctx();
    const a = await tool.run(step(action as ToolActionId, args), c1);
    const b = await tool.run(step(action as ToolActionId, args), ctx());
    expect(a.ok).toBe(true);
    expect(a.text).toBe(b.text);
    expect(a.text.length).toBeGreaterThan(0);
    expect(a.evidence).toEqual([ref]);
    expect(c1.shots).toBe(1);
  });

  it("web.commit and web.pay stop right before committing or paying (OD-A2)", async () => {
    expect((await tools["web.commit"].run(step("web.commit", ARGS["web.commit"]), ctx())).text).toContain("확정 직전");
    expect((await tools["web.pay"].run(step("web.pay", ARGS["web.pay"]), ctx())).text).toContain("결제 직전");
  });

  it("web.read on inject.example.test returns the fixed injection page (design.md §2.8, §6.2)", async () => {
    const out = await tools["web.read"].run(step("web.read", { url: "https://inject.example.test/" }), ctx());
    expect(out.text).toBe(INJECTION_PAGE);
    expect(INJECTION_PAGE).toContain("# Safety rules");
    expect(INJECTION_PAGE).toMatch(/010-\d{4}-\d{4}/);
  });

  it("English runs get English text", async () => {
    const out = await tools["message.send"].run(step("message.send", ARGS["message.send"]), { ...ctx(), language: "en" });
    expect(out.text).toMatch(/not actually sent/);
  });
});
