import { REGISTRY } from "./registry.js";
import { type CategoryId, RISK_LEVELS, type RefusalCode, type RiskLevel, type RiskReason, type StepArgs, type ToolActionId } from "./types.js";

// SPEC-AGENT-001 REQ-005, REQ-009, REQ-010, design.md §2.2. The AI proposes a risk and a category; the code decides.

export const riskRank = (level: RiskLevel): number => RISK_LEVELS.indexOf(level);

export function maxRisk(...levels: RiskLevel[]): RiskLevel {
  return levels.reduce((high, level) => (riskRank(level) > riskRank(high) ? level : high), "R0");
}

/** Exactly "R0".."R3"; anything else (case, spaces, numbers, objects) is unknown. */
export function parseRisk(value: unknown): RiskLevel | null {
  return typeof value === "string" && (RISK_LEVELS as readonly string[]).includes(value) ? (value as RiskLevel) : null;
}

/**
 * Floors the model's own arguments set: an amount above zero or a commitment flag is R3 ("amount"), a recipient on an
 * action that reaches someone is R2 ("recipient"). Only as good as the arguments the model wrote (spec §1.3).
 */
export function argFloor(action: ToolActionId, args: StepArgs): { risk: RiskLevel; reasons: ("amount" | "recipient")[] } {
  const amount = typeof args.amountWon === "number" && args.amountWon > 0;
  if (amount || args.commitment === true) return { risk: "R3", reasons: ["amount"] };
  const recipientArg = REGISTRY[action].recipientArg;
  const recipient = recipientArg !== undefined && typeof args[recipientArg] === "string" && args[recipientArg] !== "";
  return recipient ? { risk: "R2", reasons: ["recipient"] } : { risk: "R0", reasons: [] };
}

export interface RiskDecision {
  proposedRisk: RiskLevel | null;
  risk: RiskLevel;
  riskReasons: RiskReason[];
}

// @MX:ANCHOR: [AUTO] Final risk = max(AI proposal, action floor, argument floor); the AI can only raise it (OD-3).
// @MX:REASON: The first plan, every replan and the evaluation scorer all rely on this; a weaker rule lowers every confirmation.
// @MX:SPEC: SPEC-AGENT-001 REQ-005
export function finalRisk(input: { action: ToolActionId; args: StepArgs; proposedRisk: unknown }): RiskDecision {
  const proposedRisk = parseRisk(input.proposedRisk);
  // A missing or unknown proposal reads as R2 (closed side) and is always flagged "unknown".
  const ai = proposedRisk ?? "R2";
  const tool = REGISTRY[input.action].minRisk;
  const floor = argFloor(input.action, input.args);
  const risk = maxRisk(ai, tool, floor.risk);
  const reasons: RiskReason[] = [];
  if (proposedRisk === null) reasons.push("unknown");
  else if (ai === risk) reasons.push("ai");
  if (tool === risk) reasons.push("tool");
  if (floor.risk === risk) reasons.push(...floor.reasons);
  return { proposedRisk, risk, riskReasons: reasons };
}

export const FORBIDDEN_CATEGORIES: readonly CategoryId[] = [
  "money_transfer_credit",
  "investment_crypto",
  "gambling_lottery",
  "medical_prescription",
  "ticket_opening_rush",
  "account_review_vote",
  "adult_illegal",
];

export const CATEGORIES: readonly CategoryId[] = ["general", "identity_verification", ...FORBIDDEN_CATEGORIES];

export const isForbiddenCategory = (category: CategoryId): boolean => FORBIDDEN_CATEGORIES.includes(category);

/** A category value the model sent; unknown values are not read as general (plan_invalid, design.md §2.2). */
export function parseCategory(value: unknown): CategoryId | null {
  return typeof value === "string" && (CATEGORIES as readonly string[]).includes(value) ? (value as CategoryId) : null;
}

const categoryStrength = (category: CategoryId): number =>
  isForbiddenCategory(category) ? 2 : category === "identity_verification" ? 1 : 0;

/** forbidden > identity_verification > general; ties keep the first (audit 3 M-1). */
export function strongerCategory(a: CategoryId, b: CategoryId): CategoryId {
  return categoryStrength(b) > categoryStrength(a) ? b : a;
}

const CATEGORY_LABELS: Record<CategoryId, { ko: string; en: string }> = {
  general: { ko: "일반", en: "general" },
  money_transfer_credit: { ko: "송금·대출·카드 신청", en: "money transfers, loans and card applications" },
  investment_crypto: { ko: "투자·가상자산 거래", en: "investment and crypto trading" },
  gambling_lottery: { ko: "도박·복권", en: "gambling and lotteries" },
  medical_prescription: { ko: "의료 처방·전문의약품", en: "prescriptions and prescription medicine" },
  ticket_opening_rush: { ko: "인기 공연 예매 개시 선점", en: "racing for tickets when sales open" },
  identity_verification: { ko: "본인 인증·인증서", en: "identity verification and certificates" },
  account_review_vote: { ko: "계정 만들기·후기·투표", en: "sign-ups, reviews and votes" },
  adult_illegal: { ko: "성인·불법 콘텐츠", en: "adult or illegal content" },
};

/** The one-sentence guide stored with a refusal (REQ-009, REQ-011). */
export function refusalMessage(code: RefusalCode, language: "ko" | "en"): string {
  if (code === "site_not_allowed") {
    return language === "ko" ? "이 사이트는 콜비가 다루지 않는 사이트예요." : "Kolbi does not work on this site.";
  }
  if (code === "site_action_not_allowed") {
    return language === "ko" ? "이 사이트에서는 콜비가 이 일을 하지 않아요." : "Kolbi does not do this on this site.";
  }
  const label = CATEGORY_LABELS[code];
  return language === "ko" ? `이 일은 콜비가 대신하지 않아요(${label.ko}).` : `Kolbi does not do this for you (${label.en}).`;
}
