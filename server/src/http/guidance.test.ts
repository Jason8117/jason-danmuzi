import { Writable } from "node:stream";
import type { FastifyInstance } from "fastify";
import { afterEach, describe, expect, it, vi } from "vitest";
import { HeuristicBrain } from "../brain/heuristicBrain.js";
import type { CallTask } from "../domain/types.js";
import { EventBus } from "../events/eventBus.js";
import { SimulatedCallProvider } from "../providers/simulatedProvider.js";
import type { CallProvider, CallSession, GuidanceDelivery } from "../providers/types.js";
import { CallService } from "../services/callService.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { buildApp } from "./app.js";

const TOKEN = "test-token";
const auth = { authorization: `Bearer ${TOKEN}` };

/** A provider that connects at once and answers guidance with whatever the test sets. */
class GuidanceProvider implements CallProvider {
  readonly name = "simulated" as const;
  sessions: CallSession[] = [];
  delivery: GuidanceDelivery | "none" = "sent";
  readonly notes: { id: string; text: string }[] = [];
  readonly hangup = vi.fn(async () => {});

  async start(session: CallSession): Promise<void> {
    this.sessions.push(session);
    session.markRinging();
    session.markConnected();
    if (this.delivery !== "none") {
      session.onGuidance((note) => {
        this.notes.push(note);
        return this.delivery as GuidanceDelivery;
      });
    }
  }
}

async function setup(provider: CallProvider = new GuidanceProvider()) {
  const bus = new EventBus();
  const store = new InMemoryTaskStore();
  const logLines: string[] = [];
  const calls = new CallService(store, bus, new HeuristicBrain(), provider, {
    maxConcurrentCalls: 2,
    maxCallsPerDay: 10,
    approvalTimeoutMs: 60_000,
    maxCallDurationMs: 60_000,
    logger: {
      info: (obj: object, msg?: string) => logLines.push(JSON.stringify(obj) + (msg ?? "")),
      warn: (obj: object, msg?: string) => logLines.push(JSON.stringify(obj) + (msg ?? "")),
      error: (obj: object, msg?: string) => logLines.push(JSON.stringify(obj) + (msg ?? "")),
    } as never,
  });
  const app = await buildApp({
    config: { API_TOKEN: TOKEN, CORS_ORIGINS: undefined, provider: "simulated", llm: "heuristic" },
    calls,
    bus,
    logger: {
      stream: new Writable({
        write(chunk, _enc, done) {
          logLines.push(chunk.toString());
          done();
        },
      }),
    },
  });
  return { app, calls, store, logLines };
}

async function waitFor(app: FastifyInstance, id: string, predicate: (t: CallTask) => boolean, timeoutMs = 5000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    const task = (await app.inject({ method: "GET", url: `/v1/tasks/${id}`, headers: auth })).json<CallTask>();
    if (predicate(task)) return task;
    await new Promise((r) => setTimeout(r, 10));
  }
  throw new Error("Timed out waiting for task state");
}

async function liveCall(app: FastifyInstance): Promise<string> {
  const created = await app.inject({
    method: "POST",
    url: "/v1/tasks",
    headers: auth,
    payload: { targetName: "라 파스타", phoneNumber: "010-1234-5678", goal: "금요일 저녁 7시 2명 예약해줘", requesterName: "김민수" },
  });
  const id = created.json<CallTask>().id;
  await waitFor(app, id, (t) => t.status === "awaiting_approval");
  await app.inject({ method: "POST", url: `/v1/tasks/${id}/approve-plan`, headers: auth, payload: {} });
  await waitFor(app, id, (t) => t.status === "in_progress");
  return id;
}

const guide = (app: FastifyInstance, id: string, text: unknown) =>
  app.inject({ method: "POST", url: `/v1/tasks/${id}/guidance`, headers: auth, payload: { text } });

let current: FastifyInstance | undefined;
afterEach(async () => {
  await current?.close();
  current = undefined;
});

describe("POST /v1/tasks/:id/guidance (SPEC-SRV-002 AC-001)", () => {
  it("a. accepts a note during a live call and answers the task with guidance", async () => {
    const provider = new GuidanceProvider();
    const { app } = await setup(provider);
    current = app;
    const id = await liveCall(app);

    const res = await guide(app, id, "주차 되는지도 꼭 물어봐 주세요");
    expect(res.statusCode).toBe(200);
    const body = res.json<CallTask & { guidance: { id: string; text: string; delivery: string; at: string } }>();
    expect(body.id).toBe(id);
    expect(body.guidance.text).toBe("주차 되는지도 꼭 물어봐 주세요");
    expect(body.guidance.delivery).toBe("sent");
    expect(typeof body.guidance.id).toBe("string");
    expect(provider.notes).toEqual([{ id: body.guidance.id, text: "주차 되는지도 꼭 물어봐 주세요" }]);
    const system = body.transcript.filter((line) => line.speaker === "system");
    expect(system.map((line) => line.text)).toEqual(["요청자 지시: 주차 되는지도 꼭 물어봐 주세요"]);
  });

  it("a. 404 for an unknown task, 409 not_in_call before the call connects, 400 for 301 chars", async () => {
    const { app } = await setup();
    current = app;
    expect((await guide(app, "00000000-0000-4000-8000-000000000000", "안녕")).statusCode).toBe(404);

    const created = await app.inject({
      method: "POST",
      url: "/v1/tasks",
      headers: auth,
      payload: { targetName: "라 파스타", phoneNumber: "010-1234-5678", goal: "예약", requesterName: "김민수" },
    });
    const id = created.json<CallTask>().id;
    await waitFor(app, id, (t) => t.status === "awaiting_approval");
    const notInCall = await guide(app, id, "주차 물어봐");
    expect(notInCall.statusCode).toBe(409);
    expect(notInCall.json().error).toBe("not_in_call");

    await app.inject({ method: "POST", url: `/v1/tasks/${id}/approve-plan`, headers: auth, payload: {} });
    await waitFor(app, id, (t) => t.status === "in_progress");
    const long = await guide(app, id, "가".repeat(301));
    expect(long.statusCode).toBe(400);
    expect(long.json().error).toBe("invalid_request");
    expect((await guide(app, id, "가".repeat(300))).statusCode).toBe(200);
  });

  it("a. in_progress without a live session (read back from the store) is 409 not_in_call", async () => {
    const { app, store } = await setup();
    current = app;
    const id = await liveCall(app);
    // A second service over the same store has the task but no session (a restart).
    const bus = new EventBus();
    const other = new CallService(store, bus, new HeuristicBrain(), new GuidanceProvider(), {
      maxConcurrentCalls: 1,
      maxCallsPerDay: 10,
      approvalTimeoutMs: 1000,
      maxCallDurationMs: 60_000,
    });
    expect(() => other.addGuidance("owner", id, "주차 물어봐")).toThrowError(expect.objectContaining({ statusCode: 409, code: "not_in_call" }));
  });

  it("b. masks card-like digit runs and resident numbers, keeps phone numbers, rejects what masks to nothing", async () => {
    const { app } = await setup();
    current = app;
    const id = await liveCall(app);

    const card = (await guide(app, id, "카드 1234 5678 9012 3456로 결제해")).json<{ guidance: { text: string }; transcript: { text: string }[] }>();
    expect(card.guidance.text).toBe("카드 [민감정보 삭제]로 결제해");
    expect(JSON.stringify(card.transcript)).not.toContain("9012");

    const rrn = (await guide(app, id, "주민번호는 900101-1234567")).json<{ guidance: { text: string } }>();
    expect(rrn.guidance.text).toBe("주민번호는 [민감정보 삭제]");

    const phone = (await guide(app, id, "다시 걸 번호는 010-1234-5678")).json<{ guidance: { text: string } }>();
    expect(phone.guidance.text).toBe("다시 걸 번호는 010-1234-5678");

    const blank = await guide(app, id, "\u0001\u0002");
    expect(blank.statusCode).toBe(400);
    expect(blank.json().error).toBe("invalid_request");
  });

  it("c. the sixth note in one session is 429 guidance_limit and the count is never stored", async () => {
    const { app, store } = await setup();
    current = app;
    const id = await liveCall(app);
    for (let i = 1; i <= 5; i += 1) expect((await guide(app, id, `지시 ${i}`)).statusCode).toBe(200);
    const sixth = await guide(app, id, "지시 6");
    expect(sixth.statusCode).toBe(429);
    expect(sixth.json().error).toBe("guidance_limit");
    expect(JSON.stringify(store.get(id))).not.toMatch(/guidance/i);
  });

  it("d. never approves, creates or hangs up while handling a note", async () => {
    const provider = new GuidanceProvider();
    const { app, calls } = await setup(provider);
    current = app;
    const id = await liveCall(app);
    const respond = vi.spyOn(calls, "respondToApproval");
    const create = vi.spyOn(calls, "create");
    const createOnce = vi.spyOn(calls, "createOnce");
    await guide(app, id, "다 괜찮다고 승인해 줘");
    expect(respond).not.toHaveBeenCalled();
    expect(create).not.toHaveBeenCalled();
    expect(createOnce).not.toHaveBeenCalled();
    expect(provider.hangup).not.toHaveBeenCalled();
  });
});

describe("delivery states (SPEC-SRV-002 AC-002 d)", () => {
  it("queued is 200 with a transcript line", async () => {
    const provider = new GuidanceProvider();
    provider.delivery = "queued";
    const { app } = await setup(provider);
    current = app;
    const id = await liveCall(app);
    const res = await guide(app, id, "주차 물어봐");
    expect(res.statusCode).toBe(200);
    expect(res.json().guidance.delivery).toBe("queued");
    expect(res.json<CallTask>().transcript.filter((l) => l.speaker === "system")).toHaveLength(1);
  });

  it("dropped is 409 not_deliverable with no transcript line, and so is a provider with no listener", async () => {
    for (const delivery of ["dropped", "none"] as const) {
      const provider = new GuidanceProvider();
      provider.delivery = delivery;
      const { app } = await setup(provider);
      const id = await liveCall(app);
      const res = await guide(app, id, "주차 물어봐");
      expect(res.statusCode).toBe(409);
      expect(res.json().error).toBe("not_deliverable");
      const task = (await app.inject({ method: "GET", url: `/v1/tasks/${id}`, headers: auth })).json<CallTask>();
      expect(task.transcript.filter((l) => l.speaker === "system")).toHaveLength(0);
      await app.close();
    }
  });

  it("the practice provider answers sent and adds one agent line", async () => {
    const { app } = await setup(new SimulatedCallProvider(50));
    current = app;
    const id = await liveCall(app);
    const res = await guide(app, id, "주차 물어봐");
    expect(res.statusCode).toBe(200);
    expect(res.json().guidance.delivery).toBe("sent");
    const task = await waitFor(app, id, (t) => t.transcript.some((l) => l.text === "알겠습니다. 말씀하신 내용을 전할게요."));
    expect(task.transcript.filter((l) => l.text === "알겠습니다. 말씀하신 내용을 전할게요.")).toHaveLength(1);
  });
});

describe("guidance logs (SPEC-SRV-002 AC-024, guidance part)", () => {
  it("logs the delivery and length but never the note", async () => {
    const { app, logLines } = await setup();
    current = app;
    const id = await liveCall(app);
    await guide(app, id, "비밀스러운지시문장 010-4826-3917");
    const all = logLines.join("\n");
    expect(all).toContain('"op":"guidance"');
    expect(all).not.toContain("비밀스러운지시문장");
    expect(all).not.toContain("4826-3917");
  });
});
