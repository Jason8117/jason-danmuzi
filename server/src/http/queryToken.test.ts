import type { FastifyInstance } from "fastify";
import { afterEach, describe, expect, it } from "vitest";
import { quietLog } from "../agent/__fixtures__/harness.js";
import { HeuristicBrain } from "../brain/heuristicBrain.js";
import { EventBus } from "../events/eventBus.js";
import { SimulatedCallProvider } from "../providers/simulatedProvider.js";
import { CallService } from "../services/callService.js";
import { InMemoryTaskStore } from "../store/taskStore.js";
import { buildApp } from "./app.js";

// SPEC-AUTH-001 REQ-002: a token in the query opens the stream only; URLs end up in logs and histories.

const TOKEN = "fake-test-token";
let app: FastifyInstance | undefined;
afterEach(async () => {
  await app?.close();
  app = undefined;
});

describe("?token= on a server with API_TOKEN", () => {
  it("is 401 on every route but the stream, however the path is written", async () => {
    const bus = new EventBus();
    const calls = new CallService(new InMemoryTaskStore(), bus, new HeuristicBrain(), new SimulatedCallProvider(1000), {
      maxConcurrentCalls: 2,
      maxCallsPerDay: 20,
      approvalTimeoutMs: 60_000,
      maxCallDurationMs: 600_000,
      logger: quietLog,
    });
    app = await buildApp({ config: { API_TOKEN: TOKEN, CORS_ORIGINS: undefined, provider: "simulated", llm: "heuristic" }, calls, bus, logger: false });
    await app.ready();
    for (const path of ["/v1/tasks", "/%761/tasks", "/v1/config", "/v1/none"]) {
      expect((await app.inject({ method: "GET", url: `${path}?token=${TOKEN}` })).statusCode, path).toBe(401);
    }
    // The same token is good in the header, and in the query of the stream.
    expect((await app.inject({ method: "GET", url: "/v1/tasks", headers: { authorization: `Bearer ${TOKEN}` } })).statusCode).toBe(200);
    const socket = await app.injectWS(`/v1/stream?token=${TOKEN}`);
    socket.terminate();
  });
});
