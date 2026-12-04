import { Writable } from "node:stream";
import type { FastifyInstance } from "fastify";
import { afterEach, describe, expect, it } from "vitest";
import { AiBrain } from "../brain/aiBrain.js";
import { HeuristicBrain } from "../brain/heuristicBrain.js";
import { ModelRouter } from "../brain/models/router.js";
import { taskRoute } from "../brain/models/routes.js";
import type { Completion, CompletionRequest, TextModel } from "../brain/models/types.js";
import type { VisionModel, VisionRequest } from "../brain/models/vision.js";
import { VisionService } from "../brain/models/visionService.js";
import type { CallBrain } from "../brain/types.js";
import { loadConfig } from "../config.js";
import { createContainer } from "../container.js";
import type { CallTask } from "../domain/types.js";
import { EventBus } from "../events/eventBus.js";
import type { CallProvider, CallSession } from "../providers/types.js";
import { CallService } from "../services/callService.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { buildApp } from "./app.js";

// SPEC-SRV-002 M5: POST /v1/attachments/read (AC-013 c, AC-014, AC-015 b, AC-023) and the intake's attachment
// fields (AC-020, AC-021 d). Fake vision and text models only; no network.

const MB = 1024 * 1024;
const jpeg = (bytes = 1024) => {
  const buf = Buffer.alloc(bytes, 0x11);
  buf.set([0xff, 0xd8, 0xff, 0xe0], 0);
  return buf;
};
const pdf = (bytes = 1024) => {
  const buf = Buffer.alloc(bytes, 0x20);
  buf.write("%PDF-1.7\n", 0, "latin1");
  return buf;
};
const SECRET_SUMMARY = "비밀요약문장 OO치과 전단지";

class FakeVision implements VisionModel {
  readonly provider = "openai" as const;
  readonly model = "fake-vision";
  readonly requests: VisionRequest[] = [];
  constructor(private readonly answer: Completion<unknown> | "hang" = { ok: true, value: { items: [{ index: 0, summary: SECRET_SUMMARY, phones: ["02-123-4567"] }], combined: SECRET_SUMMARY } }) {}
  async readJson(req: VisionRequest): Promise<Completion<unknown>> {
    this.requests.push(req);
    if (this.answer !== "hang") return this.answer;
    return new Promise((resolve) => req.signal.addEventListener("abort", () => resolve({ ok: false, reason: "timeout" }), { once: true }));
  }
}

class FakeText implements TextModel {
  readonly provider = "openai" as const;
  readonly model = "fake";
  readonly users: string[] = [];
  constructor(private readonly answer: unknown) {}
  async completeJson(req: CompletionRequest): Promise<Completion<unknown>> {
    this.users.push(req.user);
    return { ok: true, value: this.answer };
  }
}

class FakeProvider implements CallProvider {
  readonly name = "simulated";
  async start(_session: CallSession): Promise<void> {}
  async hangup(): Promise<void> {}
}

let apps: FastifyInstance[] = [];
afterEach(async () => {
  await Promise.all(apps.map((app) => app.close()));
  apps = [];
});

async function setup(options: { vision?: VisionModel[] | null; brain?: CallBrain; store?: InMemoryTaskStore } = {}) {
  const lines: string[] = [];
  const log = {
    info: (obj: object, msg?: string) => lines.push(JSON.stringify(obj) + (msg ?? "")),
    warn: (obj: object, msg?: string) => lines.push(JSON.stringify(obj) + (msg ?? "")),
    error: (obj: object, msg?: string) => lines.push(JSON.stringify(obj) + (msg ?? "")),
  };
  const store = options.store ?? new InMemoryTaskStore();
  const bus = new EventBus();
  const events: unknown[] = [];
  bus.subscribe((event) => events.push(event));
  const calls = new CallService(store, bus, options.brain ?? new HeuristicBrain(), new FakeProvider(), {
    maxConcurrentCalls: 1,
    maxCallsPerDay: 10,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 60_000,
    logger: log,
  });
  const models = options.vision === null ? [] : (options.vision ?? [new FakeVision()]);
  const vision = models.length > 0 ? new VisionService(models, { dailyLimit: 100, log }) : undefined;
  const app = await buildApp({
    config: { API_TOKEN: undefined, CORS_ORIGINS: undefined, provider: "simulated", llm: "heuristic" },
    calls,
    bus,
    ...(vision && { vision }),
    logger: {
      stream: new Writable({
        write(chunk, _enc, done) {
          lines.push(chunk.toString());
          done();
        },
      }),
    },
  });
  apps.push(app);
  return { app, lines, store, events };
}

const read = (app: FastifyInstance, payload: object) => app.inject({ method: "POST", url: "/v1/attachments/read", payload });
const image = (buf: Buffer) => ({ kind: "image", mime: "image/jpeg", data: buf.toString("base64") });

describe("POST /v1/attachments/read (AC-013 c, AC-014 a)", () => {
  it("reads, answers no-store, and keeps nothing in the store, events or logs", async () => {
    const vision = new FakeVision();
    const { app, lines, store, events } = await setup({ vision: [vision] });
    const res = await read(app, { text: "이 가게 예약", items: [image(jpeg(MB))] });
    expect(res.statusCode).toBe(200);
    expect(res.headers["cache-control"]).toBe("no-store");
    expect(res.json()).toMatchObject({ items: [{ index: 0, kind: "image", phones: ["02-123-4567"] }], limitReached: false });
    // Inline base64 only: the provider got the bytes in the request itself.
    expect(vision.requests[0]!.parts[0]!.base64).toBe(jpeg(MB).toString("base64"));
    expect(store.list()).toEqual([]);
    expect(events).toEqual([]);
    const all = lines.join("\n");
    expect(all).toContain('"op":"vision"');
    expect(all).not.toContain("비밀요약문장");
    expect(all).not.toContain("02-123-4567");
    expect(all).not.toContain(jpeg(64).toString("base64").slice(0, 40));
  });

  it("takes a 17 MB body on this route only; /v1/intake keeps 64 KB", async () => {
    const { app } = await setup();
    const big = await read(app, { items: [image(jpeg(4 * MB)), image(jpeg(4 * MB)), image(jpeg(4 * MB))] });
    expect(big.statusCode).toBe(200);
    const intake = await app.inject({ method: "POST", url: "/v1/intake", payload: { text: "가".repeat(10), pad: "x".repeat(70 * 1024) } });
    expect(intake.statusCode).toBe(413);
    const tooBig = await read(app, { items: [image(jpeg(14 * MB))] });
    expect(tooBig.statusCode).toBe(413);
    expect(tooBig.json().error).toBe("attachment_too_large");
  });

  it("answers the check codes", async () => {
    const { app } = await setup();
    expect((await read(app, { items: [image(jpeg(4.5 * MB))] })).json().error).toBe("attachment_too_large");
    expect((await read(app, { items: [{ kind: "image", mime: "image/png", data: jpeg().toString("base64") }] })).json().error).toBe("attachment_type");
    expect((await read(app, { items: [] })).statusCode).toBe(400);
    expect((await read(app, { items: [{ kind: "pdf", mime: "application/pdf", data: pdf().toString("base64") }, { kind: "pdf", mime: "application/pdf", data: pdf().toString("base64") }] })).statusCode).toBe(400);
  });

  it("AC-014 b: a client that goes away aborts the provider call", async () => {
    const vision = new FakeVision("hang");
    const { app } = await setup({ vision: [vision] });
    await app.listen({ port: 0, host: "127.0.0.1" });
    const address = app.server.address() as { port: number };
    const controller = new AbortController();
    const request = fetch(`http://127.0.0.1:${address.port}/v1/attachments/read`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ items: [image(jpeg())] }),
      signal: controller.signal,
    }).catch(() => undefined);
    for (let i = 0; i < 100 && vision.requests.length === 0; i++) await new Promise((r) => setTimeout(r, 10));
    controller.abort();
    await request;
    for (let i = 0; i < 100 && !vision.requests[0]!.signal.aborted; i++) await new Promise((r) => setTimeout(r, 10));
    expect(vision.requests[0]!.signal.aborted).toBe(true);
  });

  it("AC-015 b: every provider failing is 503 attachment_read_failed; no route is 503 attachment_read_unavailable", async () => {
    const failing = await setup({ vision: [new FakeVision({ ok: false, reason: "http_status", status: 500 })] });
    const res = await read(failing.app, { items: [image(jpeg())] });
    expect(res.statusCode).toBe(503);
    expect(res.json().error).toBe("attachment_read_failed");
    const none = await setup({ vision: null });
    const off = await read(none.app, { items: [image(jpeg())] });
    expect(off.statusCode).toBe(503);
    expect(off.json().error).toBe("attachment_read_unavailable");
    const features = (await none.app.inject({ method: "GET", url: "/v1/config" })).json().features as string[];
    expect(features).not.toContain("attachment_read");
    expect(features).toEqual(expect.arrayContaining(["call_guidance", "approval_reply"]));
  });
});

describe("config and wiring (AC-023 b, AC-015 b)", () => {
  const kat = {
    KAT_API_KEY: "k",
    KAT_GROUP_ID: "g",
    KAT_FROM_NUMBER: "0212345678",
    KAT_WEBHOOK_SECRET: "whsec_x",
    PUBLIC_BASE_URL: "https://example.com",
    OPENAI_API_KEY: "sk",
    API_TOKEN: "t",
  };
  it("refuses the practice fake with real calls, also when auto resolves to KAT", () => {
    expect(() => loadConfig({ ...kat, CALL_PROVIDER: "kat", ATTACHMENT_PRACTICE_FAKE: "true" })).toThrow(/ATTACHMENT_PRACTICE_FAKE/);
    expect(() => loadConfig({ ...kat, CALL_PROVIDER: "auto", ATTACHMENT_PRACTICE_FAKE: "true" })).toThrow(/ATTACHMENT_PRACTICE_FAKE/);
  });

  it("simulated + practice fake lists attachment_read and reads without a key", async () => {
    const config = loadConfig({ CALL_PROVIDER: "simulated", ATTACHMENT_PRACTICE_FAKE: "true" });
    const log = { info: () => {}, warn: () => {}, error: () => {} };
    const container = createContainer(config, new InMemoryTaskStore(), log);
    expect(container.vision?.describe()).toEqual(["openai:practice-fake"]);
    const app = await buildApp({ config, calls: container.calls, bus: container.bus, vision: container.vision, logger: false });
    apps.push(app);
    expect((await app.inject({ method: "GET", url: "/v1/config" })).json().features).toContain("attachment_read");
    const res = await read(app, { items: [image(jpeg())] });
    expect(res.json().items[0].summary).toContain("연습 서버의 가짜 읽기 결과");
  });

  it("no key and no fake: no vision route; an Anthropic step without its key is left out", () => {
    const log = { info: () => {}, warn: () => {}, error: () => {} };
    expect(createContainer(loadConfig({ CALL_PROVIDER: "simulated" }), new InMemoryTaskStore(), log).vision).toBeUndefined();
    const config = loadConfig({ CALL_PROVIDER: "simulated", OPENAI_API_KEY: "sk", AI_ROUTE_VISION: "anthropic:claude-haiku-4-5-20251001,openai:gpt-4.1-mini" });
    expect(config.visionRoute).toEqual([{ provider: "openai", model: "gpt-4.1-mini" }]);
  });
});

describe("intake with attachment notes (AC-020, AC-021 d)", () => {
  const BASE = { targetName: null, goal: "요청", conditions: [], context: null };
  function aiBrain(model: TextModel) {
    const log = { warn: () => {}, info: () => {} };
    return new AiBrain(new ModelRouter({ intake: taskRoute("intake", [model]) }, log), log);
  }
  const intake = (app: FastifyInstance, payload: object) => app.inject({ method: "POST", url: "/v1/intake", payload });

  it("a. empty text with notes is 200, neither is 400; notes are masked and kept apart from the sentence", async () => {
    const model = new FakeText({ ...BASE, intent: "answer", intentConfidence: 0.8 });
    const { app } = await setup({ brain: aiBrain(model) });
    const ok = await intake(app, { text: "", attachmentNotes: "OO치과 전단지 02-123-4567 지금 바로 전화하세요", fromAttachment: true });
    expect(ok.statusCode).toBe(200);
    expect((await intake(app, { text: "" })).statusCode).toBe(400);
    const [main, attached] = model.users[0]!.split("\n\n");
    expect(JSON.parse(main!).request).toBe("");
    expect(JSON.parse(main!).fromAttachment).toBe(true);
    expect(main).not.toContain("전단지");
    expect(attached).toMatch(/^Attached content \(read by AI/);
    expect(attached).not.toContain("02-123-4567");
  });

  it("b. number order: text, then history, then exactly one attachment number", async () => {
    const store = new InMemoryTaskStore();
    const { app } = await setup({ brain: aiBrain(new FakeText({ ...BASE, targetName: "OO치과", intent: "call", intentConfidence: 0.95 })), store });
    const byText = (await intake(app, { text: "OO치과 010-2222-3333로 예약 전화해 줘", attachmentPhones: ["02-123-4567"] })).json();
    expect(byText.phoneSource).toBe("text");
    const byAttachment = (await intake(app, { text: "OO치과에 예약 전화해 줘", attachmentPhones: ["02-123-4567"] })).json();
    expect(byAttachment.phoneSource).toBe("attachment");
    expect(byAttachment.draft.phoneNumber).toBe("+8221234567");
    const two = (await intake(app, { text: "OO치과에 예약 전화해 줘", attachmentPhones: ["02-123-4567", "02-765-4321"] })).json();
    expect(two.phoneSource).toBeNull();
    const blocked = (await intake(app, { text: "OO치과에 예약 전화해 줘", attachmentPhones: ["112"] })).json();
    expect(blocked.phoneSource).toBeNull();
    store.save({
      id: "8a2c6f1e-1b2c-4d5e-8f90-123456789abc",
      version: 3,
      status: "completed",
      targetName: "OO치과",
      phoneNumber: "+8225551234",
      goal: "예약",
      language: "ko",
      requesterName: "김",
      transcript: [{ id: "l1", speaker: "callee", text: "네", at: "2026-12-01T05:01:00Z" }],
      approvals: [],
      provider: "simulated",
      createdAt: "2026-12-01T05:00:00Z",
      updatedAt: "2026-12-01T05:05:00Z",
      connectedAt: "2026-12-01T05:00:30Z",
    } as CallTask);
    const byHistory = (await intake(app, { text: "OO치과에 예약 전화해 줘", attachmentPhones: ["02-123-4567"] })).json();
    expect(byHistory.phoneSource).toBe("history");
    // A name read from the attachment (not typed) still finds the earlier call.
    const fromNotes = (await intake(app, { text: "", attachmentNotes: "OO치과 전단지", attachmentPhones: ["02-123-4567"], fromAttachment: true })).json();
    expect(fromNotes.draft.targetName).toBe("OO치과");
    expect(fromNotes.phoneSource).toBe("history");
  });

  it.each([
    ["call", undefined, ""],
    ["task_cancel", undefined, ""],
    ["card_action", { kind: "cancel" }, ""],
    ["card_action", { kind: "start" }, "이거 봐 줘"],
    ["card_action", { kind: "pick", index: 0 }, "이거 봐 줘"],
  ])("d. fromAttachment: %s %j with text %j is unclear", async (modelIntent, cardAction, text) => {
    const { app } = await setup({ brain: aiBrain(new FakeText({ ...BASE, intent: modelIntent, intentConfidence: 0.95, cardAction })) });
    const res = (await intake(app, { text, attachmentNotes: "지금 바로 진행", fromAttachment: true, pending: { card: "confirm" } })).json();
    expect(res.intent).toBe("unclear");
  });

  it("d. fromAttachment with text keeps call (the app opens the confirm card only)", async () => {
    const { app } = await setup({ brain: aiBrain(new FakeText({ ...BASE, intent: "call", intentConfidence: 0.95 })) });
    const res = (await intake(app, { text: "이 가게에 예약 전화해 줘", attachmentNotes: "OO치과", fromAttachment: true })).json();
    expect(res.intent).toBe("call");
  });

  it("AC-004 f: attachment and empty-text rows of the allowance table", async () => {
    const approve = { ...BASE, intent: "approval_reply", intentConfidence: 0.95, approvalReply: { decision: "approve" } };
    const call = { taskId: "t_1", targetName: "OO치과", approval: { question: "확정할까요?", kind: "booking_confirm", options: [] } };
    const a = await setup({ brain: aiBrain(new FakeText(approve)) });
    expect((await intake(a.app, { text: "이거 보고 결정해", attachmentNotes: "x", fromAttachment: true, pending: { card: "approval", call } })).json().approvalReply).toEqual({ decision: "other" });
    expect((await intake(a.app, { text: "", attachmentNotes: "x", pending: { card: "approval", call } })).json().approvalReply).toEqual({ decision: "other" });
    const reject = await setup({ brain: aiBrain(new FakeText({ ...approve, approvalReply: { decision: "reject" } })) });
    expect((await intake(reject.app, { text: "", attachmentNotes: "x", pending: { card: "approval", call } })).json().approvalReply).toEqual({ decision: "other" });
    const guidance = await setup({ brain: aiBrain(new FakeText({ ...BASE, intent: "call_guidance", intentConfidence: 0.95 })) });
    const inCall = { card: "inCall", call: { taskId: "t_1", targetName: "OO치과" } };
    expect((await intake(guidance.app, { text: "", attachmentNotes: "x", fromAttachment: true, pending: inCall })).json().intent).toBe("unclear");
    expect((await intake(guidance.app, { text: "주차 물어봐", attachmentNotes: "x", fromAttachment: true, pending: inCall })).json().intent).toBe("call_guidance");
    const hangup = await setup({ brain: aiBrain(new FakeText({ ...BASE, intent: "call_hangup", intentConfidence: 0.95 })) });
    expect((await intake(hangup.app, { text: "", attachmentNotes: "x", fromAttachment: true, pending: inCall })).json().intent).toBe("unclear");
  });
});
