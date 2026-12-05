import { DEFAULT_REASONING_EFFORT, reasoningEffortFor, type ReasoningEffort } from "./reasoning.js";
import type { Completion, CompletionRequest, TextModel } from "./types.js";

function isTimeout(error: unknown): boolean {
  return typeof error === "object" && error !== null && "name" in error && error.name === "TimeoutError";
}

/** Strips a ```json … ``` fence some models wrap around a JSON answer. */
function unfenced(text: string): string {
  const match = /^\s*```(?:json)?\s*([\s\S]*?)\s*```\s*$/i.exec(text);
  return match ? match[1]! : text;
}

// @MX:WARN: [AUTO] Every failure path must map to a FailureReason without carrying the thrown error's message.
// @MX:REASON: JSON.parse and fetch messages can echo response or request text, which must stay out of logs (SPEC-INTAKE-001 REQ-009).
// @MX:ANCHOR: [AUTO] Shared by the three providers; the fetch + parse + failure-category contract lives only here.
// @MX:REASON: The router and every provider rely on "never throws, never carries text" (SPEC-SRV-001 REQ-002).
/** Posts one JSON request and turns the provider body into a parsed JSON value via `textOf`. Never throws. */
export async function postForJson(
  url: string,
  headers: Record<string, string>,
  body: unknown,
  signal: AbortSignal,
  textOf: (body: unknown) => unknown,
  usage?: { of: (body: unknown) => unknown; report?: (tokens: number) => void },
): Promise<Completion<unknown>> {
  let res: Response;
  try {
    res = await fetch(url, { method: "POST", headers, body: JSON.stringify(body), signal });
  } catch (error) {
    return { ok: false, reason: isTimeout(error) ? "timeout" : "network" };
  }
  if (!res.ok) return { ok: false, reason: "http_status", status: res.status };

  // JSON `null` is a valid body too; it must reach empty_content instead of throwing.
  let parsedBody: unknown;
  try {
    parsedBody = await res.json();
  } catch (error) {
    // The timeout signal also covers reading the body.
    return { ok: false, reason: isTimeout(error) ? "timeout" : "invalid_json" };
  }
  if (usage?.report && parsedBody !== null && typeof parsedBody === "object") {
    const tokens = usage.of(parsedBody);
    if (typeof tokens === "number" && Number.isFinite(tokens)) usage.report(tokens);
  }
  let content: unknown;
  try {
    content = parsedBody === null || typeof parsedBody !== "object" ? undefined : textOf(parsedBody);
  } catch {
    content = undefined;
  }
  if (typeof content !== "string" || !content) return { ok: false, reason: "empty_content" };

  try {
    return { ok: true, value: JSON.parse(unfenced(content)) as unknown };
  } catch {
    return { ok: false, reason: "invalid_json" };
  }
}

/**
 * OpenAI chat/completions with `response_format: json_object` (the request the server has always sent). Reasoning
 * models also get `reasoning_effort` (reasoning.ts); other models get the same body as before.
 */
export class OpenAiTextModel implements TextModel {
  readonly provider = "openai" as const;

  constructor(
    private readonly apiKey: string,
    readonly model: string,
    private readonly reasoningEffort: ReasoningEffort = DEFAULT_REASONING_EFFORT,
  ) {}

  completeJson(req: CompletionRequest): Promise<Completion<unknown>> {
    const effort = reasoningEffortFor(this.model, this.reasoningEffort);
    return postForJson(
      "https://api.openai.com/v1/chat/completions",
      { Authorization: `Bearer ${this.apiKey}`, "Content-Type": "application/json" },
      {
        model: this.model,
        response_format: { type: "json_object" },
        ...(effort && { reasoning_effort: effort }),
        messages: [
          { role: "system", content: req.system },
          { role: "user", content: req.user },
        ],
      },
      req.signal,
      (body) => (body as { choices?: { message?: { content?: unknown } }[] }).choices?.[0]?.message?.content,
      { of: (body) => (body as { usage?: { total_tokens?: unknown } }).usage?.total_tokens, report: req.onUsage },
    );
  }
}
