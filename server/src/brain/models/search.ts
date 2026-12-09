import { DEFAULT_REASONING_EFFORT, reasoningEffortFor, type ReasoningEffort } from "./reasoning.js";
import type { FailureReason, ProviderName } from "./types.js";

// SPEC-INTENT-001 REQ-014 (design.md §4, §6): one web-search call per provider, all with the same result shape
// (text + the provider's own citations + its search count). Like TextModel: never throws, never carries text in a
// failure, and nothing here logs.

/** Why a search failed; "incomplete" is an Anthropic turn still paused after one continuation. */
export type SearchFailure = FailureReason | "incomplete";

export interface Citation {
  url: string;
  title: string;
}

export interface SearchRequest {
  system: string;
  /** The masked query, one sentence (REQ-017). Nothing else from the user goes out. */
  query: string;
  maxSearches: number;
  location: { country: string; timezone: string };
  signal: AbortSignal;
}

/** A provider action that was not a search (opening a page and the like); `url` when the response names one. */
export interface NonSearchAction {
  type: string;
  url?: string;
}

export type SearchResult =
  | { ok: true; text: string; citations: Citation[]; searchCount: number; nonSearch?: NonSearchAction[] }
  | { ok: false; reason: SearchFailure; status?: number };

export interface SearchModel {
  readonly provider: ProviderName;
  readonly model: string;
  search(req: SearchRequest): Promise<SearchResult>;
}

function isTimeout(error: unknown): boolean {
  return typeof error === "object" && error !== null && "name" in error && error.name === "TimeoutError";
}

/** Posts one JSON request and returns the parsed body; failures are categories only. */
export async function postForBody(
  url: string,
  headers: Record<string, string>,
  body: unknown,
  signal: AbortSignal,
): Promise<{ ok: true; body: Record<string, unknown> } | { ok: false; reason: FailureReason; status?: number }> {
  let res: Response;
  try {
    res = await fetch(url, { method: "POST", headers, body: JSON.stringify(body), signal });
  } catch (error) {
    return { ok: false, reason: isTimeout(error) ? "timeout" : "network" };
  }
  if (!res.ok) return { ok: false, reason: "http_status", status: res.status };
  let parsed: unknown;
  try {
    parsed = await res.json();
  } catch (error) {
    return { ok: false, reason: isTimeout(error) ? "timeout" : "invalid_json" };
  }
  if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) return { ok: false, reason: "empty_content" };
  return { ok: true, body: parsed as Record<string, unknown> };
}

const asArray = (value: unknown): unknown[] => (Array.isArray(value) ? value : []);
const asRecord = (value: unknown): Record<string, unknown> =>
  value !== null && typeof value === "object" && !Array.isArray(value) ? (value as Record<string, unknown>) : {};

/** SPEC-WEB-001 REQ-023: a non-search provider action, with its URL when the response gives one. */
function nonSearchOf(type: unknown, url: unknown): NonSearchAction {
  const name = typeof type === "string" && type !== "" ? type : "unknown";
  return typeof url === "string" && url !== "" ? { type: name, url } : { type: name };
}

function citationOf(url: unknown, title: unknown): Citation | undefined {
  return typeof url === "string" && url !== "" ? { url, title: typeof title === "string" ? title : "" } : undefined;
}

/**
 * OpenAI Responses (research R8.2): text from `message` items' `output_text` parts, citations from their
 * `url_citation` annotations, searches = `web_search_call` items whose action is a search.
 */
export function parseOpenAiSearch(body: unknown): SearchResult {
  const texts: string[] = [];
  const citations: Citation[] = [];
  const nonSearch: NonSearchAction[] = [];
  let searchCount = 0;
  for (const raw of asArray(asRecord(body).output)) {
    const item = asRecord(raw);
    if (item.type === "web_search_call") {
      const action = asRecord(item.action);
      if (action.type === undefined || action.type === "search") searchCount++;
      else nonSearch.push(nonSearchOf(action.type, action.url));
      continue;
    }
    if (item.type !== "message") continue;
    for (const rawPart of asArray(item.content)) {
      const part = asRecord(rawPart);
      if (part.type !== "output_text" || typeof part.text !== "string") continue;
      texts.push(part.text);
      for (const rawNote of asArray(part.annotations)) {
        const note = asRecord(rawNote);
        if (note.type !== "url_citation") continue;
        const citation = citationOf(note.url, note.title);
        if (citation) citations.push(citation);
      }
    }
  }
  const text = texts.join("\n").trim();
  if (!text) return { ok: false, reason: "empty_content" };
  return nonSearch.length > 0 ? { ok: true, text, citations, searchCount, nonSearch } : { ok: true, text, citations, searchCount };
}

/**
 * Anthropic Messages with the web_search server tool (research R8.2): text blocks joined, citations from their
 * `web_search_result_location` entries, searches from `usage.server_tool_use.web_search_requests`.
 */
export function parseAnthropicSearch(body: unknown): SearchResult {
  const record = asRecord(body);
  const texts: string[] = [];
  const citations: Citation[] = [];
  const nonSearch: NonSearchAction[] = [];
  for (const raw of asArray(record.content)) {
    const block = asRecord(raw);
    if (block.type === "server_tool_use" && block.name !== "web_search") nonSearch.push(nonSearchOf(block.name, asRecord(block.input).url));
    if (block.type !== "text" || typeof block.text !== "string") continue;
    texts.push(block.text);
    for (const rawCite of asArray(block.citations)) {
      const cite = asRecord(rawCite);
      if (cite.type !== "web_search_result_location") continue;
      const citation = citationOf(cite.url, cite.title);
      if (citation) citations.push(citation);
    }
  }
  const requests = asRecord(asRecord(record.usage).server_tool_use).web_search_requests;
  const searchCount = typeof requests === "number" && Number.isFinite(requests) ? requests : 0;
  const text = texts.join("").trim();
  if (!text) return { ok: false, reason: "empty_content" };
  return nonSearch.length > 0 ? { ok: true, text, citations, searchCount, nonSearch } : { ok: true, text, citations, searchCount };
}

/**
 * OpenAI Responses API with the `web_search` tool (POST /v1/responses, not the chat/completions call). Reasoning models
 * get `reasoning: { effort }` (reasoning.ts); web search needs an effort above minimal (research R8.1).
 */
export class OpenAiSearchModel implements SearchModel {
  readonly provider = "openai" as const;
  constructor(
    private readonly apiKey: string,
    readonly model: string,
    private readonly reasoningEffort: ReasoningEffort = DEFAULT_REASONING_EFFORT,
  ) {}

  async search(req: SearchRequest): Promise<SearchResult> {
    const effort = reasoningEffortFor(this.model, this.reasoningEffort);
    const answer = await postForBody(
      "https://api.openai.com/v1/responses",
      { Authorization: `Bearer ${this.apiKey}`, "Content-Type": "application/json" },
      {
        model: this.model,
        instructions: req.system,
        input: req.query,
        tools: [{ type: "web_search", user_location: { type: "approximate", ...req.location } }],
        tool_choice: "auto",
        ...(effort && { reasoning: { effort } }),
      },
      req.signal,
    );
    return answer.ok ? parseOpenAiSearch(answer.body) : answer;
  }
}

export const ANTHROPIC_SEARCH_VERSION = "2026-10-21";

/** Anthropic Messages API with `web_search_20250305` (the basic tool, no dynamic filtering) and `max_uses`. */
export class AnthropicSearchModel implements SearchModel {
  readonly provider = "anthropic" as const;
  constructor(
    private readonly apiKey: string,
    readonly model: string,
  ) {}

  async search(req: SearchRequest): Promise<SearchResult> {
    const tool = {
      type: "web_search_20250305",
      name: "web_search",
      max_uses: req.maxSearches,
      user_location: { type: "approximate", ...req.location },
    };
    const messages: unknown[] = [{ role: "user", content: req.query }];
    const content: unknown[] = [];
    let searches = 0;
    // design.md §6: a pause_turn is continued once; a second one is "incomplete".
    for (let turn = 0; turn < 2; turn++) {
      const answer = await postForBody(
        "https://api.anthropic.com/v1/messages",
        { "x-api-key": this.apiKey, "anthropic-version": ANTHROPIC_SEARCH_VERSION, "content-type": "application/json" },
        { model: this.model, max_tokens: 2048, system: req.system, messages, tools: [tool] },
        req.signal,
      );
      if (!answer.ok) return answer;
      const blocks = asArray(answer.body.content);
      content.push(...blocks);
      const requests = asRecord(asRecord(answer.body.usage).server_tool_use).web_search_requests;
      if (typeof requests === "number") searches += requests;
      if (answer.body.stop_reason !== "pause_turn") {
        const parsed = parseAnthropicSearch({ content, usage: { server_tool_use: { web_search_requests: searches } } });
        return parsed;
      }
      messages.push({ role: "assistant", content: blocks });
    }
    return { ok: false, reason: "incomplete" };
  }
}

export function createSearchModel(
  provider: "openai" | "anthropic",
  apiKey: string,
  model: string,
  reasoningEffort?: ReasoningEffort,
): SearchModel {
  return provider === "openai" ? new OpenAiSearchModel(apiKey, model, reasoningEffort) : new AnthropicSearchModel(apiKey, model);
}
