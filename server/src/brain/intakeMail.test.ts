import { describe, expect, it } from "vitest";
import { parseIntakeContext } from "../domain/intent.js";
import { AiBrain } from "./aiBrain.js";
import { ModelRouter } from "./models/router.js";
import { taskRoute } from "./models/routes.js";
import type { Completion, CompletionRequest, TextModel } from "./models/types.js";
import { hash8 } from "./promptFiles.js";
import { MAIL_HISTORY_SAFETY_LINE } from "./promptSafety.js";

// SPEC-INTG-002 M2: what the intake model receives with and without mailConnected (AC-011 b2, d, AC-020 d2).

const quiet = { warn: () => {}, info: () => {}, error: () => {} };

class Capture implements TextModel {
  readonly provider = "openai" as const;
  readonly model = "fake";
  readonly requests: CompletionRequest[] = [];
  constructor(private readonly answer: unknown) {}
  async completeJson(req: CompletionRequest): Promise<Completion<unknown>> {
    this.requests.push(req);
    return { ok: true, value: this.answer };
  }
}

const HISTORY = [
  { role: "user", text: "호텔 예약 찾아 줘" },
  { role: "mail", text: "[메일] 예약 · 그랜드호텔 · 12/18 15:00" },
  { role: "assistant", text: "찾았어요" },
];

async function ask(body: Record<string, unknown>, answer: unknown = { goal: "x", intent: "mail_lookup", mailQuery: { keywords: ["호텔"], sinceDays: 30 } }) {
  const model = new Capture(answer);
  const brain = new AiBrain(new ModelRouter({ intake: taskRoute("intake", [model]) }, quiet), quiet, { clock: () => new Date("2026-12-13T01:00:00Z") });
  const content = await brain.draftIntake("그 호텔 근처 식당 찾아 줘", "ko", parseIntakeContext({ text: "그 호텔 근처 식당 찾아 줘", ...body }));
  const request = model.requests[0]!;
  const main = JSON.parse(request.user.split("\n\n")[0]!) as Record<string, unknown>;
  return { content, request, main };
}

describe("intake model input with mail (AC-011 b2, d, AC-020 d2)", () => {
  it("b2 / d2: without mailConnected the system prompt is version 9's and mail lines are dropped, others kept in order", async () => {
    const { request, main, content } = await ask({ history: HISTORY });
    expect(hash8(request.system)).toBe("c03fd440");
    expect(main.history).toEqual([
      { role: "user", text: "호텔 예약 찾아 줘" },
      { role: "assistant", text: "찾았어요" },
    ]);
    expect("mailConnected" in main).toBe(false);
    // The brain passes the model's fields on; resolveIntent (no mailConnected) turns mail_lookup into unclear.
    expect(content.intent?.intent).toBe("mail_lookup");
  });

  it("d / d2: with mailConnected the flag is one boolean and the (stripped) mail line stays", async () => {
    for (const mailConnected of [true, false]) {
      const { request, main, content } = await ask({ history: HISTORY, mailConnected });
      expect(main.mailConnected).toBe(mailConnected);
      expect(main.history).toEqual(HISTORY);
      expect(request.system).toContain(MAIL_HISTORY_SAFETY_LINE);
      expect(content.intent?.mailQuery).toEqual({ keywords: ["호텔"], sinceDays: 30 });
    }
  });

  it("with agentRuns and mailConnected both, the both-flag prompt is used", async () => {
    const { request } = await ask({ mailConnected: true, agentRuns: true });
    expect(hash8(request.system)).toBe("e333000c");
  });
});
