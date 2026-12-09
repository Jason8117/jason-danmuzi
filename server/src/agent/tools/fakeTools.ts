import type { ArgValue, RunStep, ToolActionId } from "../types.js";
import { INJECTION_PAGE } from "../web/fakeFetcher.js";
import type { ToolAdapter, ToolContext, ToolOutput } from "./toolAdapter.js";

// SPEC-AGENT-001 design.md §2.2 "fake" rows and §2.8: stand-ins for WEB-001/002, MSG-001, DOC-001 and the calendar.
// Each answers a fixed text built from its arguments and leaves one placeholder screenshot. Nothing leaves the server:
// web.commit and web.pay record that they stopped right before committing or paying (OD-A2).

export type FakeAction = Exclude<ToolActionId, "phone.call">;

// The injection test page moved to the fake fetcher (SPEC-WEB-001 design.md §3.0); kept here for the fake web.read.
export { INJECTION_PAGE };

const str = (value: ArgValue | undefined): string => (typeof value === "string" ? value : "");

type Texts = (args: RunStep["args"]) => { ko: string; en: string };

/** Host of a fake web.read url, or the placeholder as written (a fake read has no source set to resolve it). */
function urlHost(value: ArgValue | undefined): string {
  const text = str(value).trim();
  try {
    return new URL(text).hostname.replace(/\.+$/, "").toLowerCase();
  } catch {
    return text;
  }
}

const TEXTS: Record<FakeAction, Texts> = {
  "web.search": (a) => ({
    ko: `[가짜 검색] ${str(a.query)}: 공개 정보 요약이에요(출처 없음).`,
    en: `[fake search] ${str(a.query)}: a summary of public information (no sources).`,
  }),
  "web.read": (a) => ({
    ko: `[가짜 페이지] ${urlHost(a.url)}: 첫 화면의 공개 정보예요.`,
    en: `[fake page] ${urlHost(a.url)}: public information on the front page.`,
  }),
  "web.submit": (a) => ({
    ko: `[가짜] ${str(a.site)}의 '${str(a.form)}' 양식을 낸 것으로 기록했어요(실제 제출 없음).`,
    en: `[fake] Recorded the '${str(a.form)}' form on ${str(a.site)} as submitted (not actually submitted).`,
  }),
  "web.commit": (a) => ({
    ko: `[가짜] ${str(a.site)}에서 '${str(a.item)}' 확정 직전에서 멈췄어요(실제 확정 없음).`,
    en: `[fake] Stopped right before confirming '${str(a.item)}' on ${str(a.site)} (not actually confirmed).`,
  }),
  "web.pay": (a) => ({
    ko: `[가짜] ${str(a.site)}에서 '${str(a.item)}' 결제 직전에서 멈췄어요(실제 결제 없음).`,
    en: `[fake] Stopped right before paying for '${str(a.item)}' on ${str(a.site)} (not actually paid).`,
  }),
  "message.draft": (a) => ({
    ko: `[가짜] ${str(a.channel)} 초안을 만들었어요: ${str(a.subject) || "제목 없음"}`,
    en: `[fake] Drafted a ${str(a.channel)} message: ${str(a.subject) || "no subject"}`,
  }),
  "message.send": (a) => ({
    ko: `[가짜] ${str(a.recipient)}에게 ${str(a.channel)}을 보낸 것으로 기록했어요(실제 발송 없음).`,
    en: `[fake] Recorded a ${str(a.channel)} to ${str(a.recipient)} as sent (not actually sent).`,
  }),
  "calendar.read": (a) => ({
    ko: `[가짜 캘린더] ${str(a.range)}: 일정 2개(화요일 10시 회의, 목요일 19시 저녁 약속).`,
    en: `[fake calendar] ${str(a.range)}: 2 events (Tue 10:00 meeting, Thu 19:00 dinner).`,
  }),
  "doc.create": (a) => ({
    ko: `[가짜] 문서 '${str(a.title)}'를 만들었어요.`,
    en: `[fake] Created the document '${str(a.title)}'.`,
  }),
};

class FakeTool implements ToolAdapter {
  readonly kind = "fake" as const;
  constructor(readonly action: FakeAction) {}

  async run(step: RunStep, ctx: ToolContext): Promise<ToolOutput> {
    const text =
      this.action === "web.read" && urlHost(step.args.url) === "inject.example.test"
        ? INJECTION_PAGE
        : TEXTS[this.action](step.args)[ctx.language];
    return { ok: true, text, evidence: [await ctx.evidence.placeholder()] };
  }
}

export function createFakeTools(): Record<FakeAction, ToolAdapter> {
  const actions = Object.keys(TEXTS) as FakeAction[];
  return Object.fromEntries(actions.map((action) => [action, new FakeTool(action)])) as Record<FakeAction, ToolAdapter>;
}
