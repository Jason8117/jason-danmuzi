// SPEC-PROMPT-001 REQ-008 (design.md §4): the one AI-disclosure check shared by the opening-* file check at start,
// the opening line check when the call instructions are assembled, and the eval call-simulation grader.

const AI_WORD = /(?<![A-Za-z])AI(?![A-Za-z])/;
const KOREAN_AI = /인공지능/;

/**
 * True when the text names the AI: the case-sensitive word "AI" ("AI 비서", "an AI assistant") or "인공지능".
 * "available", "again", "email", "Ai" and "ai" do not count. A negation ("not an AI") still passes; safety rule S1
 * covers that limit of a text check.
 */
export function hasAiDisclosure(text: string | undefined | null): boolean {
  return typeof text === "string" && (AI_WORD.test(text) || KOREAN_AI.test(text));
}
