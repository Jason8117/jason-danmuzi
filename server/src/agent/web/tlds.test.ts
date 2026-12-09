import { domainToASCII } from "node:url";
import { describe, expect, it } from "vitest";
import { GENERAL_WORDS, PARTICLES } from "./generalWords.js";
import { TECH_NAME_EXCEPTIONS, TLDS } from "./tlds.js";

// SPEC-WEB-001 design.md §4.5: the fixed TLD copy and the OD-11 (A') word lists.

describe("TLDS", () => {
  it("is a punycode, lowercase list of real top-level domains", () => {
    expect(TLDS.size).toBeGreaterThan(1400);
    for (const label of TLDS) expect(label).toMatch(/^[a-z0-9-]+$/);
    for (const label of ["com", "net", "kr", "io", "shop", "app", domainToASCII("한국"), domainToASCII("삼성")]) expect(TLDS.has(label), label).toBe(true);
  });

  it("does not hold special or non-TLD names", () => {
    for (const label of ["test", "example", "invalid", "localhost", "local", "internal", "js", "ts"]) expect(TLDS.has(label), label).toBe(false);
  });

  it("lists technology names with a real TLD ending", () => {
    for (const name of TECH_NAME_EXCEPTIONS) {
      expect(name).toBe(name.toLowerCase());
      expect(TLDS.has(name.split(".").pop() ?? "")).toBe(true);
    }
  });
});

describe("generalWords", () => {
  it("holds the design.md §4.5 words, normalized", () => {
    for (const word of ["최저가", "가격", "후기", "비교", "영업시간", "price", "review", "cheapest", "compare", "hours"]) expect(GENERAL_WORDS.has(word), word).toBe(true);
    for (const word of GENERAL_WORDS) expect(word).toBe(word.normalize("NFKC").toLowerCase());
  });

  it("orders particles longest first", () => {
    for (let i = 1; i < PARTICLES.length; i++) expect((PARTICLES[i - 1] ?? "").length).toBeGreaterThanOrEqual((PARTICLES[i] ?? "").length);
    expect(PARTICLES).toContain("에서");
    expect(PARTICLES).toContain("를");
  });
});
