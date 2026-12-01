import { postForJson } from "./openaiText.js";
import type { Completion, CompletionRequest, TextModel } from "./types.js";

/**
 * The `anthropic-version` header value. Checked against the official docs during run M1 (2026-12-02):
 * platform.claude.com/docs/en/api/versioning lists 2026-10-21 as the latest version; that version rejects
 * temperature/top_p/top_k, which this request never sends.
 */
export const ANTHROPIC_VERSION = "2026-10-21";
const DEFAULT_MAX_TOKENS = 2048;
const JSON_ONLY = "\n\nAnswer with exactly one JSON object and nothing else: no prose, no code fence.";

/** Anthropic Messages API (POST /v1/messages); the answer is the first `text` block, found by type. */
export class AnthropicTextModel implements TextModel {
  readonly provider = "anthropic" as const;

  constructor(
    private readonly apiKey: string,
    readonly model: string,
  ) {}

  completeJson(req: CompletionRequest): Promise<Completion<unknown>> {
    return postForJson(
      "https://api.anthropic.com/v1/messages",
      { "x-api-key": this.apiKey, "anthropic-version": ANTHROPIC_VERSION, "content-type": "application/json" },
      {
        model: this.model,
        max_tokens: req.maxTokens ?? DEFAULT_MAX_TOKENS,
        system: req.system + JSON_ONLY,
        messages: [{ role: "user", content: req.user }],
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
