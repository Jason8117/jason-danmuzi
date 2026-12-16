import type { UserQuota } from "../../domain/userQuota.js";
import { logger as defaultLogger, type Logger } from "../../logger.js";
import { maskRecordText } from "../mask.js";
import type { RunFailureCode, RunStep } from "../types.js";
import type { ExtractedPage } from "../web/extract.js";
import { renderPageText } from "../web/extract.js";
import { PAGE_MAX_BYTES, PAGE_TIMEOUT_MS, PAGE_TYPES } from "../web/fetcher.js";
import { type PageReader, type ReadResult, pageFromResponse, statusFailure } from "../web/hostGate.js";
import { isRedirect } from "../web/redirect.js";
import type { PracticeRoute } from "../web/practiceRoute.js";
import type { SourceEntry } from "../web/provenance.js";
import { hostAndPath, sourceKey } from "../web/url.js";
import { maskToolText, recordUrl } from "../web/urlMask.js";
import type { ToolAdapter, ToolContext, ToolOutput } from "./toolAdapter.js";

// SPEC-WEB-001 REQ-003, REQ-010, REQ-014, REQ-015, design.md §3.0-§3.6: the real web.read adapter. It reads one
// sourced https URL through the host gate (or, with WEB_FETCH_FAKE, a practice host through the fake fetcher), keeps a
// masked text copy as evidence, and returns model text with URL placeholders and a separate host-and-path record text.

const LOGIN_NOTE = { ko: "로그인 요구 응답이라 글을 저장하지 않았어요.", en: "The page asked for a login, so its text was not kept." };

const READ = { ko: "읽음", en: "read" };

function evidenceBody(page: ExtractedPage, truncated: boolean): string {
  const lines: string[] = [];
  if (page.title) lines.push(`title: ${page.title}`);
  const meta = page.meta.description ?? page.meta.ogDescription;
  if (meta) lines.push(`meta: ${meta}`);
  for (const line of page.structured) lines.push(`structured: ${line}`);
  if (truncated) lines.push("(truncated at 2 MB)");
  lines.push("", page.text);
  return lines.join("\n");
}

export interface WebReadToolOptions {
  reader: PageReader;
  /** Only with WEB_FETCH_FAKE: practice hosts go to the fake fetcher ahead of the address gate (design.md §3.0). */
  practice?: PracticeRoute;
  /** SPEC-AUTH-001 REQ-012: the run's user's daily web count; absent in the static mode. */
  quota?: UserQuota;
  log?: Logger;
  now?: () => number;
}

export class WebReadTool implements ToolAdapter {
  readonly action = "web.read" as const;
  readonly kind = "real" as const;
  private readonly reader: PageReader;
  private readonly practice: PracticeRoute | undefined;
  private readonly quota: UserQuota | undefined;
  private readonly log: Logger;
  private readonly now: () => number;

  constructor(options: WebReadToolOptions) {
    this.reader = options.reader;
    this.practice = options.practice;
    this.quota = options.quota;
    this.log = options.log ?? defaultLogger;
    this.now = options.now ?? Date.now;
  }

  async run(step: RunStep, ctx: ToolContext): Promise<ToolOutput> {
    const written = typeof step.args.url === "string" ? step.args.url.trim() : "";
    let target = written;
    let entry: SourceEntry | undefined;
    if (ctx.provenance !== undefined) {
      const resolved = ctx.provenance.resolve(written);
      if (!resolved.ok) return this.failed(step, ctx, resolved.code, undefined, 0);
      entry = resolved;
      target = resolved.url;
      ctx.provenance.noteRead(resolved);
    }
    // A page from the shared cache counts too (design.md §4.3), so the count is taken before the reader is asked.
    const hold = this.quota?.take(ctx.userId, "web");
    if (this.quota && !hold) return this.failed(step, ctx, "web_daily_limit", undefined, 0, target);
    const started = this.now();
    const practiceUrl = this.practice?.match(target);
    const result = practiceUrl !== undefined ? await this.readPractice(practiceUrl, ctx.signal) : await this.reader.read(target, ctx.signal);
    const ms = this.now() - started;
    if (!result.ok) {
      // The server's own limit stopped it: nothing was read, so the user pays nothing.
      if (result.code === "web_daily_limit") hold?.settle(0);
      return this.failed(step, ctx, result.code, result, ms, target);
    }

    const where = hostAndPath(result.finalUrl);
    const finalKey = sourceKey(result.finalUrl);
    this.log.info(
      { op: "web_read", runId: ctx.runId, stepId: step.id, tool: "web.read", host: new URL(result.finalUrl).hostname, status: result.status, bytes: result.received, ms, cached: result.cached },
      "Web read",
    );
    const provenance = ctx.provenance;
    if (provenance !== undefined && entry !== undefined) {
      provenance.addPageLinks(entry.url, result.page.links.map((link) => link.url));
      provenance.addReadHost(result.finalUrl);
    }
    const rendered = renderPageText(result.page, {
      label: provenance?.placeholderFor(target) ?? "",
      where,
      fetchedAt: result.fetchedAt,
      ...(provenance !== undefined && { linkLabel: (url: string) => provenance.placeholderFor(url) }),
    });
    const evidence = await ctx.evidence.text(evidenceBody(result.page, result.truncated), { where, fetchedAt: result.fetchedAt, status: result.status });
    const title = result.page.title ? ` · ${result.page.title}` : "";
    return {
      ok: true,
      text: provenance !== undefined ? maskToolText(rendered, provenance) : rendered,
      recordText: `${READ[ctx.language]}: ${recordUrl(result.finalUrl)}${title}`,
      evidence: [evidence],
      sources: [
        {
          where: recordUrl(result.finalUrl),
          ...(result.page.title ? { title: maskRecordText(result.page.title, 120) } : {}),
          ...(finalKey !== null && { key: finalKey }),
        },
      ],
    };
  }

  private async readPractice(url: URL, signal: AbortSignal): Promise<ReadResult> {
    const fetchedAt = new Date(this.now()).toISOString();
    const response = await this.practice!.fetcher.fetch(url, { signal, maxBytes: PAGE_MAX_BYTES, timeoutMs: PAGE_TIMEOUT_MS, acceptTypes: PAGE_TYPES });
    if (response.kind === "failure") return { ok: false, code: response.code, host: url.hostname };
    if (isRedirect(response.status)) return { ok: false, code: "fetch_failed", host: url.hostname };
    return statusFailure(response, url.hostname) ?? pageFromResponse(response, url.href, url, fetchedAt);
  }

  /** A failed read: the code and host in logs, host and path in records, a note as evidence for login pages only. */
  private async failed(step: RunStep, ctx: ToolContext, code: RunFailureCode, result: ReadResult | undefined, ms: number, target?: string): Promise<ToolOutput> {
    const host = result !== undefined && !result.ok ? result.host : undefined;
    this.log.info({ op: "web_read", runId: ctx.runId, stepId: step.id, tool: "web.read", ...(host !== undefined && { host }), ms, code }, "Web read failed");
    const shown = target !== undefined ? recordUrl(target) : "";
    const evidence =
      code === "login_required" && target !== undefined
        ? [
            await ctx.evidence.text(LOGIN_NOTE[ctx.language], {
              where: hostAndPath(target),
              fetchedAt: new Date(this.now()).toISOString(),
              ...(result !== undefined && !result.ok && result.status !== undefined && { status: result.status }),
            }),
          ]
        : [];
    return { ok: false, text: "", recordText: shown ? `${shown}: ${code}` : code, evidence, failure: code };
  }
}
