import { Readable } from "node:stream";
import cors from "@fastify/cors";
import formbody from "@fastify/formbody";
import websocket from "@fastify/websocket";
import Fastify, { type FastifyInstance, type FastifyRequest } from "fastify";
import { ZodError } from "zod";
import type { AccountsAuth } from "../accountsAuth.js";
import type { WithdrawalService } from "../auth/withdrawal.js";
import type { Authenticator } from "../auth/authenticator.js";
import type { Principal } from "../auth/principal.js";
import { AuthError } from "../auth/errors.js";
import { StaticTokenAuthenticator } from "../auth/staticToken.js";
import type { AppConfig } from "../config.js";
import { isValidIdempotencyKey, requestFingerprint } from "../domain/idempotency.js";
import { LIMIT_REACHED } from "../domain/lookup.js";
import { parseIntakeContext, withAgentRuns, withConversationContext, withMailConnected } from "../domain/intent.js";
import { InvalidTransitionError } from "../domain/stateMachine.js";
import type { CallTask, PlaceJudgeInput, PlaceRelevance } from "../domain/types.js";
import type { UserQuota } from "../domain/userQuota.js";
import type { EventBus, ServerEvent } from "../events/eventBus.js";
import type { PlaceSearch } from "../places/placeSearch.js";
import { PlaceSearchError } from "../places/types.js";
import type { ProviderRoutes } from "../providers/types.js";
import type { RoutineService } from "../routines/routineService.js";
import { publicRoutine, RoutineError } from "../routines/types.js";
import { type CallService, ServiceError } from "../services/callService.js";
import { LookupFailed, type LookupService } from "../brain/models/lookupService.js";
import { VisionFailed, type VisionService } from "../brain/models/visionService.js";
import { ATTACHMENT_LIMIT_REACHED, ATTACHMENT_LIMITS, checkAttachments } from "../domain/attachments.js";
import { MailReadFailed, type MailReadService } from "../brain/models/mailReadService.js";
import { checkMailRead, MAIL_READ_LIMIT_REACHED, MAIL_READ_LIMITS } from "../domain/mailRead.js";
import { type RunService, RunServiceError } from "../agent/runService.js";
import { publicRun } from "../agent/runView.js";
import { registerAuthRoutes, registerStaticAuthConfig } from "./authRoutes.js";
import { registerNoticeRoutes } from "./noticeRoutes.js";
import {
  ApprovalDecisionBody,
  ApprovalParams,
  ApprovePlanBody,
  AttachmentReadBody,
  CreateRunBody,
  CreateTaskBody,
  GuidanceBody,
  IntakeBody,
  LookupBody,
  RescheduleBody,
  PlaceSearchBody,
  RoutineInputBody,
  RoutineParams,
  RoutinePatchBody,
  RunEvidenceParams,
  RunParams,
  RunStepParams,
  TaskParams,
} from "./schemas.js";

declare module "fastify" {
  interface FastifyRequest {
    /** Set by the auth hook on every /v1 route; null elsewhere. Read it through userOf(). */
    principal: Principal | null;
  }
}

export interface AppDeps {
  config: Pick<AppConfig, "API_TOKEN" | "AUTH_MODE" | "CORS_ORIGINS" | "provider" | "llm">;
  /** SPEC-AUTH-001 REQ-002: the login service; AUTH_MODE=accounts does not start without it. */
  auth?: AccountsAuth;
  /** SPEC-AUTH-001 REQ-017: POST /v1/account/withdraw; absent means the route is not there (404). */
  withdrawals?: WithdrawalService;
  /** Decides who a request acts for in the static mode; absent means the API_TOKEN check. */
  authenticator?: Authenticator;
  calls: CallService;
  bus: EventBus;
  /** Routes the active provider declares; registered exactly as declared. */
  providerRoutes?: ProviderRoutes;
  /** Whether the active provider dials real phones. Decided by the wiring (container.ts); default false. */
  realCalls?: boolean;
  /** Place search wired by container.ts (SPEC-PLACE-001); absent means the route answers 503. */
  places?: PlaceSearch | null;
  /** Reminder routines (SPEC-ROUTINE-001); absent means the /v1/routines routes are not registered (404, like an older server). */
  routines?: RoutineService;
  /** The intake route as `provider:model` names (SPEC-SRV-001 REQ-003); absent means none. */
  intakeRoute?: string[];
  /** Judges the first callable place (SPEC-SRV-001 REQ-013); absent when no relevance route exists. */
  placeJudge?: (input: PlaceJudgeInput) => Promise<PlaceRelevance>;
  /** True when an entities route exists, so tasks get transcript spans (SPEC-SRV-001 REQ-019). */
  entitiesEnabled?: boolean;
  /** SPEC-SCHED-001 REQ-010: SCHEDULER_ENABLED; only then does /v1/config list scheduled_calls. */
  schedulerEnabled?: boolean;
  /** SPEC-INTENT-001: the lookup service; absent means /v1/config has no "lookup" and the route answers 503. */
  lookup?: LookupService;
  /** SPEC-SRV-002: the attachment reader; absent means no "attachment_read" and the route answers 503. */
  vision?: VisionService;
  /** SPEC-INTG-002 REQ-015: the mail reader; absent means no "mail_read", the route answers 503 and intake has no mail_lookup. */
  mailReader?: MailReadService;
  /**
   * SPEC-AGENT-001 REQ-020: agent runs, wired by container.ts only when AGENT_RUNS_ENABLED (default !realCalls) is on.
   * Absent: no /v1/runs routes (404), no "agent_runs" feature and no "runs" snapshot key, exactly as before.
   */
  runs?: RunService;
  /**
   * SPEC-MEM-001 design.md §3.1: conversation_context and memory (the AI brain is wired, CONTEXT_MEMORY not "off").
   * False or absent: neither name is announced and the new request fields are dropped before anything reads them.
   */
  contextMemory?: boolean;
  /**
   * SPEC-AUTH-001 REQ-012: one user's daily limits for lookups, attachments, mail and place searches (the services
   * take the same quota for the rest). Absent in the static mode: only the server-wide limits count, as before.
   */
  quota?: UserQuota;
  /** `{ stream }` keeps the production log settings and only redirects the output (tests capture it). */
  logger?: boolean | { stream: NodeJS.WritableStream };
}

type RequestWithRawBody = FastifyRequest & { rawBody?: string };

// @MX:ANCHOR: [AUTO] Every task that leaves the server (eight exits, design.md §2.2) goes through publicTask.
// @MX:REASON: The owner, Idempotency-Key, request fingerprint and busy ranges are internal (SPEC-SRV-001 REQ-004, SPEC-INTG-001 REQ-019).
export type PublicTask = Omit<CallTask, "userId">;

/** The task as clients see it: without its owner, the internal idempotency fields, busy ranges and prompt records (SPEC-PROMPT-001). */
export function publicTask(task: CallTask): PublicTask {
  const {
    userId: _owner,
    idempotencyKey: _key,
    requestFingerprint: _fingerprint,
    busyTimes: _busy,
    promptTags: _tags,
    openingLineReplaced: _replaced,
    ...rest
  } = task;
  return rest;
}

// @MX:ANCHOR: [AUTO] Whether a request needs the API token, judged by the route that will run.
// @MX:REASON: The router decodes the path ("/%761/tasks" runs "/v1/tasks"), so the raw URL alone must never open a route.
/** An unmatched path has no route; the raw URL still decides there, so unknown /v1/ paths stay 401. */
function needsToken(request: FastifyRequest): boolean {
  if (request.routeOptions.config?.public) return false;
  return (request.routeOptions.url ?? "").startsWith("/v1/") || request.url.startsWith("/v1/");
}

// @MX:ANCHOR: [AUTO] The user a handler acts for: the only way a route gets a userId.
// @MX:REASON: A route the auth hook did not cover has no principal and must fail, never fall back to some user.
// @MX:SPEC: SPEC-AUTH-001 REQ-002, REQ-008
function userOf(request: FastifyRequest): string {
  if (!request.principal) throw new Error("No principal on an authenticated route");
  return request.principal.userId;
}

/**
 * SPEC-AUTH-001 design.md §5: a reading or lookup under the user's daily limit. Past it the answer is the one the
 * server-wide limit always gave; a server-wide limit says so in `limitScope` and costs the user nothing.
 */
async function withDailyLimit<T extends { limitReached: boolean }>(
  quota: UserQuota | undefined,
  userId: string,
  kind: "lookup" | "attachment" | "mail",
  serverLimit: number,
  limitReached: T,
  work: () => Promise<T>,
): Promise<T & { limitScope?: "service" }> {
  if (!quota) return work();
  if (!quota.hasRoom(userId, kind)) return limitReached;
  // The service counts the day in memory only; the stored count also holds what was used before a restart.
  if (quota.usedByServer(kind) >= serverLimit) return { ...limitReached, limitScope: "service" };
  const hold = quota.take(userId, kind);
  if (!hold) return limitReached;
  const answer = await work();
  if (!answer.limitReached) return answer;
  hold.settle(0);
  return { ...answer, limitScope: "service" };
}

// @MX:ANCHOR: [AUTO] Every event that leaves the server: to its owner only, without the owner's id.
// @MX:REASON: Skipping the comparison would stream one user's calls to everyone who is connected (REQ-009).
// @MX:SPEC: SPEC-AUTH-001 REQ-009
export function publicEvent(event: ServerEvent, userId: string): object | undefined {
  if (event.userId !== userId) return undefined;
  switch (event.type) {
    case "task.updated":
      return { type: event.type, task: publicTask(event.task) };
    case "task.deleted":
      return { type: event.type, taskId: event.taskId };
    case "run.updated":
      return { type: event.type, run: publicRun(event.run) };
    case "run.deleted":
      return { type: event.type, runId: event.runId };
    case "routine.updated":
      return { type: event.type, routine: publicRoutine(event.routine) };
    case "routine.deleted":
      return { type: event.type, routineId: event.routineId };
  }
}

/** Close code of a stream whose access token expired or whose login ended; the reason says which. */
const STREAM_ENDED = 4401;

/** Path without the query string, so "/hook?x=1" matches a route declared as "/hook". */
function pathOf(url: string): string {
  const query = url.indexOf("?");
  return query === -1 ? url : url.slice(0, query);
}

// @MX:ANCHOR: [AUTO] The only place provider-declared routes become HTTP routes; every provider's webhooks pass through here.
// @MX:REASON: Providers must stay framework-neutral (SPEC-ARCH-001 REQ-001/002); raw-body capture and the /v1/ auth boundary are enforced here.
// @MX:SPEC: SPEC-ARCH-001
function registerProviderRoutes(app: FastifyInstance, routes: ProviderRoutes): void {
  for (const route of [...routes.http, ...routes.sockets]) {
    if (route.path.startsWith("/v1/")) {
      throw new Error(`Provider route ${route.path} must not live under /v1/ (the token-protected API)`);
    }
  }

  // Signatures are computed over the exact raw body bytes, so declared routes get them captured.
  const rawBodyPaths = new Set(routes.http.filter((route) => route.rawBody).map((route) => route.path));
  if (rawBodyPaths.size > 0) {
    app.addHook("preParsing", async (request, _reply, payload) => {
      if (!rawBodyPaths.has(pathOf(request.url))) return payload;
      const chunks: Buffer[] = [];
      for await (const chunk of payload) {
        chunks.push(Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk));
      }
      const raw = Buffer.concat(chunks);
      (request as RequestWithRawBody).rawBody = raw.toString("utf8");
      return Readable.from(raw);
    });
  }

  for (const route of routes.http) {
    app.route({
      method: route.method,
      url: route.path,
      handler: async (request, reply) => {
        const response = await route.handle({
          headers: request.headers,
          rawBody: route.rawBody ? ((request as RequestWithRawBody).rawBody ?? "") : undefined,
          body: request.body,
        });
        reply.status(response.status);
        return response.body === undefined ? reply.send() : reply.send(response.body);
      },
    });
  }

  for (const route of routes.sockets) {
    app.get(route.path, { websocket: true }, (socket, request) => route.attach(socket, request.raw));
  }
}

export async function buildApp(deps: AppDeps): Promise<FastifyInstance> {
  const { config, calls, bus, providerRoutes, auth } = deps;
  // @MX:NOTE: [AUTO] Never fall back to the static token check here: without API_TOKEN it lets everyone in.
  if (config.AUTH_MODE === "accounts" && !auth) throw new Error("AUTH_MODE=accounts needs its login service; the server does not start without it");
  const app = Fastify({
    logger:
      deps.logger === false
        ? false
        : {
            serializers: {
              // The stream URL can carry ?token=; keep it out of request logs.
              req: (req: { method: string; url: string }) => ({
                method: req.method,
                // accounts: no query at all, since an app may put a token in one by mistake and spell it in other ways.
                url: auth ? pathOf(req.url) : req.url.replace(/token=[^&]*/g, "token=***"),
              }),
            },
            ...(typeof deps.logger === "object" ? { stream: deps.logger.stream } : {}),
          },
    bodyLimit: 64 * 1024,
    ...(auth?.trustProxy && { trustProxy: auth.trustProxy }),
  });

  await app.register(formbody);
  await app.register(websocket, { options: { maxPayload: 1024 * 1024 } });
  if (config.CORS_ORIGINS) {
    await app.register(cors, {
      origin: config.CORS_ORIGINS.split(",").map((o) => o.trim()),
      methods: ["GET", "POST", "DELETE"],
    });
  }

  app.setErrorHandler((error, request, reply) => {
    // Before request.log.error below: only the kind and status are logged, never the search or its results.
    if (error instanceof PlaceSearchError) {
      request.log.warn({ kind: error.kind, status: error.status }, "Place search failed");
      return reply
        .status(502)
        .header("cache-control", "no-store")
        .send({ error: "place_search_failed", message: "Place search failed" });
    }
    if (error instanceof ZodError) {
      return reply.status(400).send({ error: "invalid_request", message: error.issues.map((i) => `${i.path.join(".")}: ${i.message}`).join("; ") });
    }
    if (error instanceof ServiceError) {
      return reply.status(error.statusCode).send({ error: error.code, message: error.message });
    }
    // Before request.log.error: routine failures carry fixed messages and are never logged with their input.
    if (error instanceof RoutineError) {
      return reply.status(error.statusCode).send({ error: error.code, message: error.message });
    }
    if (error instanceof AuthError) {
      if (error.retryAfterSec !== undefined) reply.header("retry-after", error.retryAfterSec);
      return reply.status(error.statusCode).send({ error: error.code, message: error.message });
    }
    // SPEC-AGENT-001: fixed messages; 409 plan_changed carries the current run (public shape).
    if (error instanceof RunServiceError) {
      return reply
        .status(error.statusCode)
        .send({ error: error.code, message: error.message, ...(error.run && { run: publicRun(error.run) }) });
    }
    if (error instanceof InvalidTransitionError) {
      return reply.status(409).send({ error: "invalid_state", message: error.message });
    }
    const status = (error as { statusCode?: number }).statusCode;
    // SPEC-SRV-002 REQ-013: a body over the attachment route's own limit is "too large", like the item checks.
    if (status === 413 && pathOf(request.url) === "/v1/attachments/read") {
      return reply.status(413).send({ error: "attachment_too_large", message: "The attachments are too large" });
    }
    // SPEC-INTG-002 REQ-012: the mail route's own 96 KB limit.
    if (status === 413 && pathOf(request.url) === "/v1/mail/read") {
      return reply.status(413).send({ error: "mail_read_too_large", message: "The mail is too large" });
    }
    if (status && status < 500) {
      return reply.status(status).send({ error: "bad_request", message: (error as Error).message });
    }
    request.log.error(error);
    return reply.status(500).send({ error: "internal", message: "Unexpected server error" });
  });

  const authenticator = auth?.sessions ?? deps.authenticator ?? new StaticTokenAuthenticator(config.API_TOKEN);
  app.decorateRequest("principal", null);
  app.addHook("onRequest", async (request, reply) => {
    if (!needsToken(request)) return;
    // Only the stream may carry its token in the query, judged by the route that will run like needsToken.
    const url = request.routeOptions.url === "/v1/stream" ? request.url : pathOf(request.url);
    request.principal = await authenticator.authenticate({ headers: request.headers, url });
    if (!request.principal) {
      return reply.status(401).send({ error: "unauthorized", message: "Missing or invalid API token" });
    }
    // Unknown paths run nothing, so they stay a plain 404.
    if (auth && !request.is404 && !request.routeOptions.config?.beforeConsent) await auth.accounts.requireConsent(request.principal.userId);
  });
  if (auth) {
    // The default answer and its log line repeat the address with its query.
    app.setNotFoundHandler((_request, reply) => reply.status(404).send({ error: "not_found", message: "Not found" }));
    registerAuthRoutes(app, auth, userOf, deps.withdrawals);
    // REQ-018: outside /v1, so the login hook leaves them alone; their own signature is their check.
    if (deps.withdrawals) registerNoticeRoutes(app, deps.withdrawals);
  } else {
    registerStaticAuthConfig(app);
  }

  app.get("/health", async () => ({ ok: true }));

  app.get("/v1/config", async () => ({
    provider: config.provider,
    brain: config.llm,
    realCalls: deps.realCalls ?? false,
    intakeRoute: deps.intakeRoute ?? [],
    // SPEC-SRV-001 REQ-021: the app turns new behaviour on only for what this list names.
    mode: deps.realCalls ? "live" : "practice",
    features: [
      "idempotency",
      "task_conditions",
      "intake_target",
      "approval_details",
      ...(deps.entitiesEnabled ? ["entities"] : []),
      "failure_code",
      // SPEC-INTG-001 REQ-021: POST /v1/tasks takes busyTimes.
      "busy_times",
      // SPEC-CHAT-003 REQ-020: summaries may carry outcome.nextActions.
      "next_actions",
      // SPEC-INTENT-001 REQ-023: /v1/intake answers intent, and takes history, pending and tasks.
      "intent",
      // SPEC-SRV-002 REQ-023: POST /v1/tasks/:id/guidance, and /v1/intake's inCall card and call_guidance/call_hangup.
      "call_guidance",
      // SPEC-SRV-002 REQ-023: /v1/intake's approval card (approval_reply), and approval decisions take via.
      "approval_reply",
      ...(deps.lookup ? ["lookup"] : []),
      // SPEC-SRV-002 REQ-023: only with a vision route or the practice fake.
      ...(deps.vision ? ["attachment_read"] : []),
      // SPEC-INTG-002 REQ-015: POST /v1/mail/read and /v1/intake's mailConnected / mail_lookup.
      ...(deps.mailReader ? ["mail_read"] : []),
      ...(deps.placeJudge ? ["place_relevance"] : []),
      ...(deps.schedulerEnabled ? ["scheduled_calls"] : []),
      // SPEC-AGENT-001 REQ-020: /v1/runs, run.* events and the snapshot's runs key.
      ...(deps.runs ? ["agent_runs"] : []),
      // SPEC-WEB-001 REQ-017: runs are on and web.read has its real adapter.
      ...(deps.runs?.realTools().includes("web.read") ? ["web_read"] : []),
      // SPEC-MEM-001 design.md §3.1: /v1/intake's conversation / carry / memory and /v1/runs' said / context / memory.
      ...(deps.contextMemory ? ["conversation_context", "memory"] : []),
    ],
  }));

  app.get("/v1/tasks", async (request) => ({ tasks: calls.list(userOf(request)).map(publicTask) }));

  app.get("/v1/tasks/:id", async (request) => publicTask(calls.get(userOf(request), TaskParams.parse(request.params).id)));

  app.post("/v1/tasks", async (request, reply) => {
    // SPEC-SRV-001 REQ-004 check order: 503 shutting down -> 400 key shape -> 400 body -> same key (200/422) -> 201.
    calls.ensureAcceptingWork();
    const rawKey = request.headers["idempotency-key"];
    if (rawKey !== undefined && !isValidIdempotencyKey(rawKey)) {
      return reply
        .status(400)
        .send({ error: "invalid_idempotency_key", message: "Idempotency-Key must be 1-128 visible ASCII characters" });
    }
    const body = CreateTaskBody.parse(request.body);
    const { autoStart, callAt, busyTimes, ...input } = body;
    // Number normalization, the emergency-number block and the callAt rules live in CallService
    // (SPEC-POLICY-001 REQ-008, SPEC-SCHED-001 REQ-002).
    if (rawKey === undefined) {
      const task = calls.create(userOf(request), input, { autoStart, callAt, busyTimes });
      // SPEC-SCHED-001 spec §4: a schedule is on disk before the app hears about it.
      if (task.status === "scheduled") await calls.flushStore();
      return reply.status(201).send(publicTask(task));
    }

    // No await from here to the creation: the lookup and create share one synchronous step.
    const { task, replayed } = calls.createOnce(userOf(request), input, {
      autoStart,
      callAt,
      busyTimes,
      idempotency: { key: rawKey, fingerprint: requestFingerprint(body) },
    });
    if (replayed) return reply.status(200).header("idempotent-replayed", "true").send(publicTask(task));
    if (task.status === "scheduled") await calls.flushStore();
    return reply.status(201).send(publicTask(task));
  });

  // Interpretation, masking and number rules live in CallService; this route only validates and delegates.
  app.post("/v1/intake", async (request) => {
    const { text, language } = IntakeBody.parse(request.body);
    // SPEC-INTENT-001 REQ-001: optional context; a field with the wrong shape is left out, never a 400.
    // SPEC-AGENT-001 REQ-021: context.agentRuns := the app's value && this server's agent_runs feature.
    // SPEC-INTG-002 design.md §4.1: mailConnected is dropped (read as absent) when this server has no mail_read.
    // SPEC-MEM-001 design.md §3.1: conversation / carry / memory are read as absent when the features are off.
    const body = withConversationContext(request.body, deps.contextMemory === true);
    const context = withMailConnected(withAgentRuns(parseIntakeContext(body), deps.runs !== undefined), deps.mailReader !== undefined);
    return calls.draftIntake(userOf(request), text, language, context);
  });

  // SPEC-INTENT-001 REQ-012..021: nothing about the query or the answer is stored or logged here.
  app.post("/v1/lookup", async (request, reply) => {
    reply.header("cache-control", "no-store");
    const { lookup } = deps;
    if (!lookup) {
      return reply.status(503).send({ error: "lookup_unavailable", message: "Lookup is not available" });
    }
    const body = LookupBody.parse(request.body);
    // design.md §3.2-2b: the response side's close before it finished writing means the client went away
    // (app timeout or [그만 찾기]); the request side's close fires after the body is read and cannot tell.
    const gone = new AbortController();
    const onClose = () => {
      if (!reply.raw.writableFinished) gone.abort();
    };
    reply.raw.once("close", onClose);
    try {
      return await withDailyLimit(deps.quota, userOf(request), "lookup", lookup.dailyLimit, LIMIT_REACHED, () => lookup.lookup(body, gone.signal));
    } catch (error) {
      if (error instanceof LookupFailed) {
        return reply.status(503).send({ error: "lookup_failed", message: "Lookup failed" });
      }
      throw error;
    }
  });

  // SPEC-SRV-002 REQ-013, REQ-014: only this route takes a large body; the bytes and the reading are never stored,
  // cached, logged or published, and the provider call stops when the client goes away.
  app.post("/v1/attachments/read", { bodyLimit: ATTACHMENT_LIMITS.bodyBytes }, async (request, reply) => {
    reply.header("cache-control", "no-store");
    const { vision } = deps;
    if (!vision) {
      return reply.status(503).send({ error: "attachment_read_unavailable", message: "Attachment reading is not available" });
    }
    const body = AttachmentReadBody.parse(request.body);
    const checked = checkAttachments(body.items);
    if (!checked.ok) {
      return reply.status(checked.status).send({ error: checked.error, message: "The attachments cannot be read" });
    }
    const gone = new AbortController();
    reply.raw.once("close", () => {
      if (!reply.raw.writableFinished) gone.abort();
    });
    try {
      return await withDailyLimit(deps.quota, userOf(request), "attachment", vision.dailyLimit, ATTACHMENT_LIMIT_REACHED, () =>
        vision.read({ text: body.text, items: checked.items }, gone.signal),
      );
    } catch (error) {
      if (error instanceof VisionFailed) {
        return reply.status(503).send({ error: "attachment_read_failed", message: "Attachment reading failed" });
      }
      throw error;
    }
  });

  // SPEC-INTG-002 REQ-012..014: the mail text is checked, read once and dropped; never stored, cached or logged.
  app.post("/v1/mail/read", { bodyLimit: MAIL_READ_LIMITS.bodyBytes }, async (request, reply) => {
    reply.header("cache-control", "no-store");
    const { mailReader } = deps;
    if (!mailReader) {
      return reply.status(503).send({ error: "mail_read_unavailable", message: "Mail reading is not available" });
    }
    const checked = checkMailRead(request.body);
    if (!checked.ok) {
      return reply.status(checked.status).send({ error: checked.error, message: "The mail cannot be read" });
    }
    const gone = new AbortController();
    reply.raw.once("close", () => {
      if (!reply.raw.writableFinished) gone.abort();
    });
    try {
      return await withDailyLimit(deps.quota, userOf(request), "mail", mailReader.dailyLimit, MAIL_READ_LIMIT_REACHED, () => mailReader.read(checked.input, gone.signal));
    } catch (error) {
      if (error instanceof MailReadFailed) {
        return reply.status(503).send({ error: "mail_read_failed", message: "Mail reading failed" });
      }
      throw error;
    }
  });

  // Results are passed through and never kept: no store, cache, event or log (SPEC-PLACE-001 REQ-004).
  app.post("/v1/places/search", async (request, reply) => {
    reply.header("cache-control", "no-store");
    // Switched off by the wiring (OD-2): answered without calling any provider.
    if (!deps.places) {
      return reply.status(503).send({ error: "place_search_unavailable", message: "Place search is not available" });
    }
    const { judgeFirst, ...search } = PlaceSearchBody.parse(request.body);
    if (deps.quota && !deps.quota.take(userOf(request), "place_search")) {
      return reply.status(429).send({ error: "daily_limit", message: "Daily limit reached" });
    }
    const result = await deps.places.search(search);
    if (!judgeFirst || !deps.placeJudge) return result;
    // SPEC-SRV-001 REQ-013: the first callable place in the provider's order; only its name, category and address go out.
    const first = result.places.find((place) => place.phoneCheck === "ok");
    const firstRelevance: PlaceRelevance = first
      ? await deps.placeJudge({
          query: search.query,
          usedNear: search.near !== undefined,
          first: { name: first.name, category: first.category, address: first.address },
        }).catch((): PlaceRelevance => "unknown")
      : "unknown";
    return { ...result, firstRelevance };
  });

  // SPEC-ROUTINE-001 design.md D1: validate and delegate; GET, POST and DELETE only (the CORS list and ApiClient).
  const routines = deps.routines;
  if (routines) {
    app.get("/v1/routines", async (request) => ({ routines: routines.list(userOf(request)).map(publicRoutine) }));

    app.post("/v1/routines", async (request, reply) => {
      const routine = await routines.create(userOf(request), RoutineInputBody.parse(request.body));
      return reply.status(201).send(publicRoutine(routine));
    });

    app.post("/v1/routines/:id", async (request) => {
      const { id } = RoutineParams.parse(request.params);
      return publicRoutine(await routines.update(userOf(request), id, RoutinePatchBody.parse(request.body ?? {})));
    });

    app.post("/v1/routines/:id/pause", async (request) => publicRoutine(await routines.pause(userOf(request), RoutineParams.parse(request.params).id)));

    app.post("/v1/routines/:id/resume", async (request) => publicRoutine(await routines.resume(userOf(request), RoutineParams.parse(request.params).id)));

    app.delete("/v1/routines/:id", async (request, reply) => {
      await routines.delete(userOf(request), RoutineParams.parse(request.params).id);
      return reply.status(204).send();
    });
  }

  app.post("/v1/tasks/:id/approve-plan", async (request) => {
    const { id } = TaskParams.parse(request.params);
    const { plan } = ApprovePlanBody.parse(request.body ?? {});
    return publicTask(await calls.approvePlan(userOf(request), id, plan));
  });

  app.post("/v1/tasks/:id/cancel", async (request) => {
    const { id } = TaskParams.parse(request.params);
    const wasScheduled = calls.get(userOf(request), id).status === "scheduled";
    const task = await calls.cancel(userOf(request), id);
    if (wasScheduled) await calls.flushStore();
    return publicTask(task);
  });

  // SPEC-SCHED-001 REQ-009: POST like the other task actions; same value twice gives the same result.
  app.post("/v1/tasks/:id/reschedule", async (request) => {
    const { id } = TaskParams.parse(request.params);
    const { callAt } = RescheduleBody.parse(request.body ?? {});
    const task = calls.reschedule(userOf(request), id, callAt);
    await calls.flushStore();
    return publicTask(task);
  });

  app.post("/v1/tasks/:id/approvals/:approvalId", async (request) => {
    const { id, approvalId } = ApprovalParams.parse(request.params);
    const { decision, comment } = ApprovalDecisionBody.parse(request.body ?? {});
    return publicTask(
      calls.respondToApproval(userOf(request), id, approvalId, {
        approve: decision === "approve",
        comment,
      }),
    );
  });

  // SPEC-SRV-002 REQ-001: the note goes to the live call only; this handler never approves, creates or hangs up.
  app.post("/v1/tasks/:id/guidance", async (request) => {
    const { id } = TaskParams.parse(request.params);
    const { text } = GuidanceBody.parse(request.body ?? {});
    const { task, guidance } = calls.addGuidance(userOf(request), id, text);
    return { ...publicTask(task), guidance };
  });

  app.delete("/v1/tasks/:id", async (request, reply) => {
    calls.delete(userOf(request), TaskParams.parse(request.params).id);
    return reply.status(204).send();
  });

  // SPEC-AGENT-001 design.md §4: validate and delegate; every run that leaves goes through publicRun.
  const runs = deps.runs;
  if (runs) {
    app.post("/v1/runs", async (request, reply) => {
      // Same check order as POST /v1/tasks: 503 shutting down -> 400 key shape -> 400 body -> same key -> 201.
      runs.ensureAcceptingWork();
      const rawKey = request.headers["idempotency-key"];
      if (rawKey !== undefined && !isValidIdempotencyKey(rawKey)) {
        return reply
          .status(400)
          .send({ error: "invalid_idempotency_key", message: "Idempotency-Key must be 1-128 visible ASCII characters" });
      }
      // SPEC-MEM-001 design.md §3.1: the switch drops the new fields first, so the fingerprint is of the gated body.
      const body = CreateRunBody.parse(withConversationContext(request.body, deps.contextMemory === true));
      if (rawKey === undefined) return reply.status(201).send(publicRun(await runs.create(userOf(request), body)));
      const { run, replayed } = await runs.createOnce(userOf(request), body, { key: rawKey, fingerprint: requestFingerprint(body) });
      if (replayed) return reply.status(200).header("idempotent-replayed", "true").send(publicRun(run));
      return reply.status(201).send(publicRun(run));
    });

    app.get("/v1/runs", async (request) => ({ runs: runs.list(userOf(request)).map(publicRun) }));

    app.get("/v1/runs/:id", async (request) => publicRun(runs.get(userOf(request), RunParams.parse(request.params).id)));

    app.post("/v1/runs/:id/approve-plan", async (request) => {
      const { id } = RunParams.parse(request.params);
      const body = (request.body ?? {}) as { version?: unknown };
      return publicRun(runs.approvePlan(userOf(request), id, body.version));
    });

    app.post("/v1/runs/:id/steps/:stepId/confirm", async (request) => {
      const { id, stepId } = RunStepParams.parse(request.params);
      const body = (request.body ?? {}) as Record<string, unknown>;
      return publicRun(
        runs.confirmStep(userOf(request), id, stepId, {
          confirmId: body.confirmId,
          decision: body.decision,
          via: body.via,
          contactNumber: body.contactNumber,
          numberChoice: body.numberChoice,
          reason: body.reason,
        }),
      );
    });

    app.post("/v1/runs/:id/handoff-done", async (request) => publicRun(runs.handoffDone(userOf(request), RunParams.parse(request.params).id)));

    app.post("/v1/runs/:id/cancel", async (request) => publicRun(await runs.cancel(userOf(request), RunParams.parse(request.params).id)));

    app.delete("/v1/runs/:id", async (request, reply) => {
      await runs.delete(userOf(request), RunParams.parse(request.params).id);
      return reply.status(204).send();
    });

    // REQ-013: the bytes as stored, with the recorded type; any id the run does not list is 404.
    app.get("/v1/runs/:id/evidence/:evidenceId", async (request, reply) => {
      const { id, evidenceId } = RunEvidenceParams.parse(request.params);
      const found = await runs.readEvidence(userOf(request), id, evidenceId);
      if (!found) return reply.status(404).send({ error: "not_found", message: "Evidence not found" });
      // SPEC-WEB-001 REQ-014: text evidence is page text, so no client may sniff it into HTML.
      const type = found.mime === "text/plain" ? "text/plain; charset=utf-8" : found.mime;
      return reply.header("cache-control", "no-store").header("x-content-type-options", "nosniff").type(type).send(found.bytes);
    });
  }

  app.get("/v1/stream", { websocket: true }, (socket, request) => {
    const userId = userOf(request);
    const session = request.principal?.session;
    // Before the snapshot: a login that ended during the handshake gets nothing.
    if (auth && session) {
      const detach = auth.streams.attach(session, (reason) => socket.close(STREAM_ENDED, reason));
      socket.on("close", detach);
      if (socket.readyState !== socket.OPEN) return;
    }
    const send = (payload: object) => {
      if (socket.readyState === socket.OPEN) socket.send(JSON.stringify(payload));
    };
    send({ type: "snapshot", tasks: calls.list(userId).map(publicTask), ...(runs && { runs: runs.list(userId).map(publicRun) }) });
    const unsubscribe = bus.subscribe((event) => {
      const payload = publicEvent(event, userId);
      if (payload) send(payload);
    });
    const ping = setInterval(() => socket.ping(), 25_000);
    const stop = () => {
      unsubscribe();
      clearInterval(ping);
    };
    socket.on("close", stop);
  });

  if (providerRoutes) registerProviderRoutes(app, providerRoutes);

  return app;
}
