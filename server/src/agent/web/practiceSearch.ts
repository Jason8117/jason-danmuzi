import type { SearchModel, SearchRequest, SearchResult } from "../../brain/models/search.js";
import { extractPage } from "./extract.js";
import { PRACTICE_PAGES } from "./fakeFetcher.js";
import { isPracticeHost } from "./practiceRoute.js";

// SPEC-WEB-001 screen check 1 (finding 4): the web.search model of a practice server (LOOKUP_PRACTICE_FAKE). It answers
// from the practice pages the fake fetcher serves, so a search result can be read on to the end. It never reaches the
// network. The lookup practice answer (services/practiceLookup.ts) is a separate model and stays as it was.

const NOTE = "연습 서버의 가짜 검색 결과예요. 실제 검색 결과가 아니에요(합성 자료).";
const SITE = /\bsite:(\S+)/i;

interface PracticeHit {
  url: string;
  title: string;
  line: string;
}

/** One hit per practice product page (a page with Product data); the injection and form pages are not search hits. */
function practiceHits(): PracticeHit[] {
  const hits: PracticeHit[] = [];
  for (const [url, page] of Object.entries(PRACTICE_PAGES)) {
    if (typeof page.body !== "string" || !(page.contentType ?? "").startsWith("text/html")) continue;
    const extracted = extractPage(page.body, new URL(url), "text/html");
    if (extracted.structured.length === 0) continue;
    const price = /가격:\s*[\d,]+원/.exec(extracted.text)?.[0];
    hits.push({ url, title: extracted.title, line: `${extracted.title}${price ? ` · ${price}` : ""}` });
  }
  return hits;
}

function onSite(url: string, site: string): boolean {
  const host = new URL(url).hostname;
  return host === site || host.endsWith(`.${site}`);
}

export class PracticeWebSearch implements SearchModel {
  readonly provider = "openai" as const;
  readonly model = "practice-web-fake";

  async search(req: SearchRequest): Promise<SearchResult> {
    const site = SITE.exec(req.query)?.[1]?.toLowerCase().replace(/\.+$/, "");
    const all = practiceHits();
    // A site outside the practice hosts finds nothing; no site searches every practice page.
    const hits = site === undefined ? all : isPracticeHost(site) ? all.filter((hit) => onSite(hit.url, site)) : [];
    const text = [NOTE, ...hits.map((hit) => `- ${hit.line}`)].join("\n");
    return { ok: true, text, citations: hits.map(({ url, title }) => ({ url, title })), searchCount: 1 };
  }
}
