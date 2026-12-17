import type { IncomingHttpHeaders, IncomingMessage } from "node:http";
import type WebSocket from "ws";
import type { ApprovalDecision, CallTask, FailureCode, ProviderId, Speaker } from "../domain/types.js";

/** What a provider route handler sees of an HTTP request. Framework-neutral on purpose. */
export interface ProviderHttpRequest {
  headers: IncomingHttpHeaders;
  /** The exact request body bytes as UTF-8; set only on routes declared with `rawBody: true`. */
  rawBody?: string;
  /** The parsed request body. */
  body: unknown;
}

export interface ProviderHttpResponse {
  status: number;
  /** JSON body; omitted for empty responses (e.g. 204). */
  body?: object;
}

export interface ProviderHttpRoute {
  method: "POST" | "GET";
  /** Absolute path. Must not start with /v1/ (that prefix is the token-protected user API). */
  path: string;
  /** Capture the raw body, e.g. for signature checks over the exact bytes. */
  rawBody: boolean;
  handle(request: ProviderHttpRequest): ProviderHttpResponse | Promise<ProviderHttpResponse>;
}

export interface ProviderSocketRoute {
  path: string;
  attach(socket: WebSocket, request: IncomingMessage): void;
}

/** Webhook and WebSocket routes a provider needs; the HTTP layer registers them as declared. */
export interface ProviderRoutes {
  http: ProviderHttpRoute[];
  sockets: ProviderSocketRoute[];
}

/**
 * What the live model said about an approval, as given (SPEC-SRV-001 REQ-015). CallService checks every field;
 * providers pass it only when at least one field is there, so old one-argument calls stay unchanged.
 */
export interface ApprovalToolDetails {
  kind?: unknown;
  amountWon?: unknown;
  options?: unknown;
}

export interface EndOptions {
  /** Set when the call could not be completed (no answer, busy, provider error). */
  error?: string;
  /** Why, as a code the app can tell apart (SPEC-SRV-001 REQ-022). The first code decided is kept. */
  failureCode?: FailureCode;
}

/** SPEC-SRV-002 REQ-002: what a provider did with the requester's note. */
export type GuidanceDelivery = "sent" | "queued" | "dropped";

/** A requester's note during the call, already masked by the service layer. */
export interface GuidanceNote {
  id: string;
  text: string;
}

/**
 * What a provider can do to a running call. The provider owns audio and
 * dialing; CallService owns state, persistence, approvals and summaries.
 */
export interface CallSession {
  readonly taskId: string;
  /** Latest task snapshot. */
  task(): CallTask;
  /** The live agent's instructions for this task, built by the service layer from the current task. */
  agentInstructions(): string;
  /** SPEC-PROMPT-001 REQ-005: the prompt tags those instructions use, for the session-open log; never the text. */
  promptTag?(): string;
  /** Aborted when the user hangs up or the call ends for any reason. */
  readonly signal: AbortSignal;
  markRinging(): void;
  markConnected(): void;
  appendTranscript(speaker: Speaker, text: string): void;
  /**
   * Pauses for the user's decision. Resolves with approved=false on rejection,
   * timeout, or hang-up. Optional comment is user guidance for the agent.
   */
  requestApproval(question: string, details?: ApprovalToolDetails): Promise<ApprovalDecision>;
  /**
   * SPEC-SRV-002 REQ-002: the provider takes the requester's notes during the call and says what it did with each.
   * Returns an unsubscribe. A session with no listener answers "dropped".
   */
  onGuidance(listener: (note: GuidanceNote) => GuidanceDelivery): () => void;
  /** Reports the provider's external call id as soon as it is known, so it survives a restart. */
  recordProviderCallId(providerCallId: string): void;
  end(options?: EndOptions): void;
}

/** What a hang-up the server must know the result of gives back (SPEC-AUTH-001 design.md §7.1). */
export type HangupOutcome = { ok: true } | { ok: false; providerCallId?: string };

export interface CallProvider {
  readonly name: ProviderId;
  /** Starts dialing. Resolves once the call is initiated, not when it ends. */
  start(session: CallSession): Promise<void>;
  /** Hangs up an active call. Must be safe to call more than once. */
  hangup(taskId: string): Promise<void>;
  /**
   * Hangs up a call by its external id without any in-memory session (e.g. after a restart).
   * Optional: providers that never report a call id (simulated) do not implement it.
   */
  terminateByProviderCallId?(providerCallId: string): Promise<void>;
  /** A hang-up whose failure the withdrawal must know (SPEC-AUTH-001 design.md §7.1). Without it, hangup() counts as done. */
  tryHangup?(taskId: string): Promise<HangupOutcome>;
  /** The same by the provider's call id, for the hang-ups tried again. */
  tryTerminate?(providerCallId: string): Promise<boolean>;
  /** Routes this provider needs (webhooks, media streams). Optional: the simulated provider has none. */
  routes?(): ProviderRoutes;
}
