import { afterEach, describe, expect, it, vi } from "vitest";
import { z } from "zod";
import { ModelRouter } from "./router.js";
import type { Completion, CompletionRequest, ModelTask, ProviderName, TaskRoute, TextModel } from "./types.js";

const SECRET_REQUEST = "라 파스타 비밀 요청 문장";
const SECRET_ANSWER = "응답 원문 비밀 문장";

function recordingLogger() {
  const warns: { obj: object; msg: string }[] = [];
  const infos: { obj: object; msg: string }[] = [];
  return {
    warns,
    infos,
    warn: (obj: object, msg: string) => warns.push({ obj, msg }),
    info: (obj: object, msg: string) => infos.push({ obj, msg }),
  };
}

/** A fake model that answers from a script and records what it was asked. */
function fakeModel(provider: ProviderName, model: string, answer: (req: CompletionRequest) => Promise<Completion<unknown>>) {
  const calls: CompletionRequest[] = [];
  const text: TextModel = {
    provider,
    model,
    async completeJson(req) {
      calls.push(req);
      return answer(req);
    },
  };
  return { text, calls };
}

const Schema = z.object({ value: z.string() });

function routeOf(task: ModelTask, models: TextModel[], attempt = 1000, budgetMs = 2000): TaskRoute {
  return { task, steps: models.map((model) => ({ model, attemptTimeoutMs: attempt })), budgetMs };
}

const TASKS: ModelTask[] = ["intake", "plan", "summarize", "entities", "relevance"];

const FAILURES: { name: string; answer: () => Promise<Completion<unknown>>; reason: string; status?: number }[] = [
  { name: "(a) timeout", answer: async () => ({ ok: false, reason: "timeout" }), reason: "timeout" },
  { name: "(b) 500", answer: async () => ({ ok: false, reason: "http_status", status: 500 }), reason: "http_status", status: 500 },
  { name: "(c) not JSON", answer: async () => ({ ok: false, reason: "invalid_json" }), reason: "invalid_json" },
  { name: "(d) schema mismatch", answer: async () => ({ ok: true, value: { value: 5, note: SECRET_ANSWER } }), reason: "schema_mismatch" },
];

describe("ModelRouter (SPEC-SRV-001 AC-002)", () => {
  afterEach(() => {
    vi.restoreAllMocks();
  });

  for (const task of TASKS) {
    it.each(FAILURES)(`${task}: moves to the next provider on $name`, async ({ answer, reason, status }) => {
      const log = recordingLogger();
      const first = fakeModel("anthropic", "m-a", answer);
      const second = fakeModel("openai", "m-o", async () => ({ ok: true, value: { value: "ok" } }));
      const router = new ModelRouter({ [task]: routeOf(task, [first.text, second.text]) }, log);

      const result = await router.run(task, { system: "s", user: SECRET_REQUEST }, Schema, { taskId: "t-1" });

      expect(result).toEqual({ ok: true, value: { value: "ok" }, provider: "openai", model: "m-o" });
      expect(first.calls).toHaveLength(1);
      expect(second.calls).toHaveLength(1);
      expect(log.warns).toEqual([
        {
          obj: { op: task, provider: "anthropic", model: "m-a", reason, ...(status !== undefined && { status }), taskId: "t-1" },
          msg: "Model call failed, trying next provider",
        },
      ]);
      expect(log.infos).toEqual([{ obj: { op: task, provider: "openai", model: "m-o", ms: expect.any(Number) }, msg: "Model call succeeded" }]);
      const logged = JSON.stringify([...log.warns, ...log.infos]);
      expect(logged).not.toContain(SECRET_REQUEST);
      expect(logged).not.toContain(SECRET_ANSWER);
    });

    it(`${task}: logs the last failure in the existing shape when every provider fails`, async () => {
      const log = recordingLogger();
      const first = fakeModel("gemini", "m-g", async () => ({ ok: false, reason: "network" }));
      const second = fakeModel("openai", "m-o", async () => ({ ok: false, reason: "http_status", status: 503 }));
      const router = new ModelRouter({ [task]: routeOf(task, [first.text, second.text]) }, log);

      const result = await router.run(task, { system: "s", user: SECRET_REQUEST }, Schema);

      expect(result).toEqual({ ok: false, reason: "http_status", status: 503 });
      expect(log.warns.at(-1)).toEqual({ obj: { op: task, reason: "http_status", status: 503 }, msg: "LLM call failed, using heuristic fallback" });
      expect(log.warns).toHaveLength(2);
    });
  }

  it("a single provider keeps the old single log line and no next-provider warning", async () => {
    const log = recordingLogger();
    const only = fakeModel("openai", "m-o", async () => ({ ok: false, reason: "empty_content" }));
    const router = new ModelRouter({ summarize: routeOf("summarize", [only.text]) }, log);

    const result = await router.run("summarize", { system: "s", user: "u" }, Schema, { taskId: "t-9" });

    expect(result).toEqual({ ok: false, reason: "empty_content" });
    expect(log.warns).toEqual([{ obj: { op: "summarize", reason: "empty_content", taskId: "t-9" }, msg: "LLM call failed, using heuristic fallback" }]);
  });

  it("keeps the whole task inside its budget and skips providers once it is spent", async () => {
    const log = recordingLogger();
    const hang = (req: CompletionRequest) =>
      new Promise<Completion<unknown>>((resolve) => {
        req.signal.addEventListener("abort", () => resolve({ ok: false, reason: "timeout" }));
      });
    const first = fakeModel("anthropic", "m-a", hang);
    const second = fakeModel("gemini", "m-g", hang);
    const third = fakeModel("openai", "m-o", hang);
    const router = new ModelRouter(
      { intake: { task: "intake", steps: [first.text, second.text, third.text].map((model) => ({ model, attemptTimeoutMs: 80 })), budgetMs: 120 } },
      log,
    );

    const started = Date.now();
    const result = await router.run("intake", { system: "s", user: "u" }, Schema);
    const elapsed = Date.now() - started;

    expect(result).toEqual({ ok: false, reason: "timeout" });
    expect(elapsed).toBeLessThan(400);
    expect(first.calls).toHaveLength(1);
    expect(second.calls).toHaveLength(1);
    expect(third.calls).toHaveLength(0);
    expect(log.warns.at(-1)).toEqual({ obj: { op: "intake", reason: "timeout" }, msg: "LLM call failed, using heuristic fallback" });
  });

  it("reports which tasks are configured and in what order", () => {
    const a = fakeModel("anthropic", "m-a", async () => ({ ok: false, reason: "network" }));
    const o = fakeModel("openai", "m-o", async () => ({ ok: false, reason: "network" }));
    const router = new ModelRouter({ intake: routeOf("intake", [a.text, o.text]), plan: routeOf("plan", []) }, recordingLogger());

    expect(router.has("intake")).toBe(true);
    expect(router.has("plan")).toBe(false);
    expect(router.has("entities")).toBe(false);
    expect(router.describe("intake")).toEqual(["anthropic:m-a", "openai:m-o"]);
    expect(router.describe("relevance")).toEqual([]);
  });

  it("works with a logger that has no info method (OpenAiBrain test logger)", async () => {
    const warns: object[] = [];
    const ok = fakeModel("openai", "m-o", async () => ({ ok: true, value: { value: "x" } }));
    const router = new ModelRouter({ plan: routeOf("plan", [ok.text]) }, { warn: (obj) => warns.push(obj) });

    expect((await router.run("plan", { system: "s", user: "u" }, Schema)).ok).toBe(true);
    expect(warns).toEqual([]);
  });
});
