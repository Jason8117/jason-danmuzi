import { postForJson } from "./openaiText.js";
import type { Completion, CompletionRequest, TextModel } from "./types.js";

const DEFAULT_MAX_TOKENS = 2048;

/**
 * Gemini generateContent (POST /v1beta/models/{model}:generateContent), checked against
 * aistudio.google.com/api-reference/generate-content during run M1. The key goes in the `x-goog-api-key`
 * header, never in the `?key=` query, so it cannot reach URL logs. A blocked prompt (`promptFeedback.blockReason`)
 * or a candidate without text is empty content.
 */
export class GeminiTextModel implements TextModel {
  readonly provider = "gemini" as const;

  constructor(
    private readonly apiKey: string,
    readonly model: string,
  ) {}

  completeJson(req: CompletionRequest): Promise<Completion<unknown>> {
    return postForJson(
      `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(this.model)}:generateContent`,
      { "x-goog-api-key": this.apiKey, "Content-Type": "application/json" },
      {
        contents: [{ role: "user", parts: [{ text: req.user }] }],
        systemInstruction: { parts: [{ text: req.system }] },
        generationConfig: { responseMimeType: "application/json", maxOutputTokens: req.maxTokens ?? DEFAULT_MAX_TOKENS },
      },
      req.signal,
      (body) => {
        const parts = (body as { candidates?: { content?: { parts?: { text?: unknown }[] } }[] }).candidates?.[0]?.content?.parts;
        if (!Array.isArray(parts)) return undefined;
        const texts = parts.map((part) => part?.text).filter((text): text is string => typeof text === "string");
        return texts.length ? texts.join("") : undefined;
      },
      { of: (body) => (body as { usageMetadata?: { totalTokenCount?: unknown } }).usageMetadata?.totalTokenCount, report: req.onUsage },
    );
  }
}
