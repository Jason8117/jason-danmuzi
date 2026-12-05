import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { hasAiDisclosure } from "./aiDisclosure.js";

describe("hasAiDisclosure (SPEC-PROMPT-001 AC-008c)", () => {
  it.each(["AI 비서예요", "an AI assistant", "인공지능 비서", "안녕하세요, 김민수님을 대신해 전화드린 AI 비서입니다.", "(AI)"])("true: %s", (text) => {
    expect(hasAiDisclosure(text)).toBe(true);
  });

  it.each(["available", "again", "email", "detail", "wait", "Ai", "ai", "Hi, is a table available for Friday?", "안녕하세요, 예약 문의드려요.", ""])(
    "false: %s",
    (text) => {
      expect(hasAiDisclosure(text)).toBe(false);
    },
  );

  it("undefined and null are false", () => {
    expect(hasAiDisclosure(undefined)).toBe(false);
    expect(hasAiDisclosure(null)).toBe(false);
  });

  // AC-008c: one function for the opening-* file check, the assembly-time check and the call-simulation grader.
  it("the start-up check, the assembly check and the call grader import this one function", () => {
    for (const [path, from] of [
      ["../brain/promptFiles.ts", "../domain/aiDisclosure.js"],
      ["../brain/prompts.ts", "../domain/aiDisclosure.js"],
      ["../brain/models/callSim.ts", "../../domain/aiDisclosure.js"],
    ] as const) {
      const text = readFileSync(new URL(path, import.meta.url), "utf8");
      expect(text).toContain(`import { hasAiDisclosure } from "${from}";`);
      expect(text).not.toMatch(/function hasAiDisclosure|AI\(\?!\[A-Za-z\]\)/);
    }
  });
});
