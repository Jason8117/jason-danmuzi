import { ANTHROPIC_VERSION } from "./anthropicText.js";
import { postForJson } from "./openaiText.js";
import { DEFAULT_REASONING_EFFORT, reasoningEffortFor, type ReasoningEffort } from "./reasoning.js";
import type { Completion, ProviderName } from "./types.js";

// SPEC-SRV-002 REQ-015 (design.md §4.2): one vision model per provider, outside ModelRouter (the LookupService
// precedent). Attachments go inline as base64 in the request body only — never through a provider's file API (REQ-014).

/** One attachment as the provider receives it. */
export interface MediaPart {
  kind: "image" | "pdf";
  mime: string;
  base64: string;
}

export interface VisionRequest {
  system: string;
  user: string;
  parts: readonly MediaPart[];
  signal: AbortSignal;
  maxTokens?: number;
  /** Told the provider's total token count when the response reports one (eval --live only; never logged). */
  onUsage?: (tokens: number) => void;
}

export interface VisionModel {
  readonly provider: ProviderName;
  readonly model: string;
  /** One JSON object about the parts. Never throws; never puts request bytes or response text in the result. */
  readJson(req: VisionRequest): Promise<Completion<unknown>>;
}

const DEFAULT_MAX_TOKENS = 2048;
const JSON_ONLY = "\n\nAnswer with exactly one JSON object and nothing else: no prose, no code fence.";

/**
 * OpenAI chat/completions (research R8 R7-2, 2026-12-04): an image is an `image_url` part with a data URL, a PDF a
 * `file` part with `file_data`. `detail: high` keeps small print on flyers readable. Reasoning models also get
 * `reasoning_effort`. gpt-6-luna's model page lists text and image input only: a PDF it refuses is a failed step,
 * and VisionService moves on to the next provider (research R8, model replacement).
 */
export class OpenAiVisionModel implements VisionModel {
  readonly provider = "openai" as const;

  constructor(
    private readonly apiKey: string,
    readonly model: string,
    private readonly reasoningEffort: ReasoningEffort = DEFAULT_REASONING_EFFORT,
  ) {}

  readJson(req: VisionRequest): Promise<Completion<unknown>> {
    const content: object[] = [{ type: "text", text: req.user }];
    req.parts.forEach((part, index) => {
      const data = `data:${part.mime};base64,${part.base64}`;
      content.push(
        part.kind === "image"
          ? { type: "image_url", image_url: { url: data, detail: "high" } }
          : { type: "file", file: { filename: `attachment-${index}.pdf`, file_data: data } },
      );
    });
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
          { role: "user", content },
        ],
      },
      req.signal,
      (body) => (body as { choices?: { message?: { content?: unknown } }[] }).choices?.[0]?.message?.content,
      { of: (body) => (body as { usage?: { total_tokens?: unknown } }).usage?.total_tokens, report: req.onUsage },
    );
  }
}

/** Anthropic Messages API: `image` and `document` blocks with base64 sources (research R2.4). */
export class AnthropicVisionModel implements VisionModel {
  readonly provider = "anthropic" as const;

  constructor(
    private readonly apiKey: string,
    readonly model: string,
  ) {}

  readJson(req: VisionRequest): Promise<Completion<unknown>> {
    const content: object[] = req.parts.map((part) =>
      part.kind === "image"
        ? { type: "image", source: { type: "base64", media_type: part.mime, data: part.base64 } }
        : { type: "document", source: { type: "base64", media_type: "application/pdf", data: part.base64 } },
    );
    content.push({ type: "text", text: req.user });
    return postForJson(
      "https://api.anthropic.com/v1/messages",
      { "x-api-key": this.apiKey, "anthropic-version": ANTHROPIC_VERSION, "content-type": "application/json" },
      {
        model: this.model,
        max_tokens: req.maxTokens ?? DEFAULT_MAX_TOKENS,
        system: req.system + JSON_ONLY,
        messages: [{ role: "user", content }],
      },
      req.signal,
      (body) => {
        const blocks = (body as { content?: unknown }).content;
        if (!Array.isArray(blocks)) return undefined;
        const text = blocks.find((block) => (block as { type?: unknown })?.type === "text") as { text?: unknown } | undefined;
        return text?.text;
      },
      {
        of: (body) => {
          const usage = (body as { usage?: { input_tokens?: unknown; output_tokens?: unknown } }).usage;
          return typeof usage?.input_tokens === "number" && typeof usage.output_tokens === "number"
            ? usage.input_tokens + usage.output_tokens
            : undefined;
        },
        report: req.onUsage,
      },
    );
  }
}

/** OD-10 (A): Gemini is dropped from the vision route (its generateContent inline form was not confirmed, R8). */
export function createVisionModel(
  provider: "openai" | "anthropic",
  apiKey: string,
  model: string,
  reasoningEffort?: ReasoningEffort,
): VisionModel {
  return provider === "openai" ? new OpenAiVisionModel(apiKey, model, reasoningEffort) : new AnthropicVisionModel(apiKey, model);
}
