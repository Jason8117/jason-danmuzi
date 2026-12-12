import { describe, expect, it } from "vitest";
import { checkCell, groundComparison, parseComparisonInput, numberChunks, parseWon } from "./grounding.js";

// SPEC-WEB-001 REQ-013, design.md §2.3, AC-013a (15+ rows), AC-013b-d.

type Row = [name: string, cell: string, source: string | undefined, expected: "verified" | "unverified" | "none"];

const ROWS: Row[] = [
  ["comma vs plain", "18,000원", "가격 18000원", "verified"],
  ["plain vs comma", "18000원", "가격 18,000원", "verified"],
  ["spaced digits", "18,000원", "1 8 0 0 0", "verified"],
  ["only in another step", "18,000원", "가격 22,000원", "unverified"],
  ["source step failed", "18,000원", undefined, "unverified"],
  ["no number in cell", "품절", "품절 18,000원", "none"],
  ["empty cell", "", "x", "none"],
  ["decimal kept (1.5 vs 15)", "1.5만 원", "15개 남음", "unverified"],
  ["decimal present", "1.5만 원", "1.5만 원 할인", "verified"],
  ["digit before", "18,000원", "118,000원", "unverified"],
  ["digit after", "18,000원", "180,001원", "unverified"],
  ["two numbers both present", "2개 30,000원", "2개 묶음 30,000원", "verified"],
  ["two numbers one missing", "2개 30,000원", "3개 30,000원", "unverified"],
  ["number after 4000 chars", "18,000원", `${"가".repeat(4000)} 18,000원`, "unverified"],
  ["number just inside 4000 chars", "18,000원", `${"가".repeat(3990)} 18000`, "verified"],
  ["decimal source is not the integer", "5개", "1.5개", "unverified"],
  ["integer inside a decimal cell", "1.5", "1.5L", "verified"],
  ["price with 원 and space", "22,000 원", "22000", "verified"],
  ["percent", "10%", "10% 할인", "verified"],
];

describe("checkCell (AC-013a)", () => {
  it("has at least 15 rows", () => expect(ROWS.length).toBeGreaterThanOrEqual(15));
  it.each(ROWS)("%s", (_name, cell, source, expected) => expect(checkCell(cell, source)).toBe(expected));
});

describe("number helpers", () => {
  it("numberChunks drops thousand commas and inner spaces, keeps decimals", () => {
    expect(numberChunks("18,000원 / 1.5L / 1,2 / 1 000")).toEqual(["18000", "1.5", "1", "2", "1000"]);
  });

  it.each([
    ["18,000원", 18000],
    [" 22000 원 ", 22000],
    ["1.5만 원", undefined],
    ["18,000원~", undefined],
    ["무료", undefined],
    ["0원", 0],
  ])("parseWon %s", (text, won) => expect(parseWon(text)).toBe(won));
});

const steps = [
  { index: 0, ok: true, text: "A몰 텀블러 18,000원 배송비 3,000원" },
  { index: 1, ok: true, text: "B몰 텀블러 22,000원" },
  { index: 2, ok: true, text: "C몰 텀블러 1.5만 원" },
  { index: 3, ok: false, text: "" },
];

describe("groundComparison (AC-013b-c)", () => {
  it("keeps every row, marks the unsupported cell and builds the best line from verified won cells", () => {
    const result = groundComparison(
      {
        title: "텀블러 가격 비교",
        columns: ["가격", "배송비"],
        rows: [
          { label: "A몰", cells: ["18,000원", "3,000원"], sourceStep: 0 },
          { label: "B몰", cells: ["22,000원", "무료"], sourceStep: 1 },
          { label: "C몰", cells: ["1.5만 원", "-"], sourceStep: 2 },
          { label: "D몰", cells: ["15,000원", "-"], sourceStep: 3 },
        ],
      },
      steps,
      "ko",
    );
    expect(result.rows).toHaveLength(4);
    expect(result.rows[0]?.cells[0]).toEqual({ text: "18,000원", check: "verified", won: 18000 });
    expect(result.rows[1]?.cells[1]).toEqual({ text: "무료", check: "none" });
    expect(result.rows[2]?.cells[0]).toEqual({ text: "1.5만 원", check: "verified" });
    expect(result.rows[3]?.cells[0]).toEqual({ text: "15,000원", check: "unverified" });
    expect(result.bestLine).toEqual({ column: 0, row: 0, text: "가장 싼 곳은 A몰(18,000원)이에요" });
  });

  it("omits the best line when fewer than two cells parse as won", () => {
    const result = groundComparison(
      { title: "t", columns: ["가격"], rows: [{ label: "A몰", cells: ["18,000원"], sourceStep: 0 }, { label: "C몰", cells: ["1.5만 원"], sourceStep: 2 }] },
      steps,
      "en",
    );
    expect(result.bestLine).toBeUndefined();
  });

  it("takes the first row on a tie and writes English", () => {
    const tie = [
      { index: 0, ok: true, text: "18000" },
      { index: 1, ok: true, text: "18000" },
    ];
    const result = groundComparison(
      { title: "t", columns: ["price"], rows: [{ label: "A", cells: ["18,000원"], sourceStep: 0 }, { label: "B", cells: ["18000원"], sourceStep: 1 }] },
      tie,
      "en",
    );
    expect(result.bestLine).toEqual({ column: 0, row: 0, text: "The cheapest is A (18,000원)." });
  });

  it("caps columns at 4 and rows at 10, and fills missing cells", () => {
    const rows = Array.from({ length: 12 }, (_, i) => ({ label: `R${i}`, cells: ["1"], sourceStep: 9 }));
    const result = groundComparison({ title: "t", columns: ["a", "b", "c", "d", "e"], rows }, steps, "ko");
    expect(result.columns).toHaveLength(4);
    expect(result.rows).toHaveLength(10);
    expect(result.rows[0]?.cells).toHaveLength(4);
    expect(result.rows[0]?.cells[0]).toEqual({ text: "1", check: "unverified" });
    expect(result.rows[0]?.cells[1]).toEqual({ text: "", check: "none" });
  });

  it("uses 예요 after a label without a final consonant", () => {
    const result = groundComparison(
      { title: "t", columns: ["가격"], rows: [{ label: "가", cells: ["9,000원"], sourceStep: 0 }, { label: "나", cells: ["8,000원"], sourceStep: 1 }] },
      [
        { index: 0, ok: true, text: "9000" },
        { index: 1, ok: true, text: "8000" },
      ],
      "ko",
    );
    expect(result.bestLine?.text).toBe("가장 싼 곳은 나(8,000원)예요");
  });
});

describe("search-result basis (REQ-025, AC-025e)", () => {
  it("cells of a row whose source step is a search are checked against that text only and marked search_result", () => {
    const steps = [
      { index: 0, ok: false, text: "", kind: "direct_read" as const },
      { index: 1, ok: true, text: "A몰 18,000원 B몰 22,000원", kind: "search_result" as const },
      { index: 2, ok: true, text: "C몰 25,000원", kind: "direct_read" as const },
    ];
    const result = groundComparison(
      {
        title: "텀블러",
        columns: ["가격", "비고"],
        rows: [
          { label: "A몰", cells: ["18,000원", "품절"], sourceStep: 1 },
          { label: "C몰", cells: ["25,000원", ""], sourceStep: 2 },
          { label: "B몰", cells: ["25,000원", ""], sourceStep: 1 },
        ],
      },
      steps,
      "ko",
    );
    expect(result.rows[0]!.cells).toEqual([{ text: "18,000원", check: "verified", won: 18000, basis: "search_result" }, { text: "품절", check: "none" }]);
    expect(result.rows[1]!.cells[0]).toEqual({ text: "25,000원", check: "verified", won: 25000 });
    // 25,000 is in another step's text, not in the search text this row names.
    expect(result.rows[2]!.cells[0]).toEqual({ text: "25,000원", check: "unverified", basis: "search_result" });
  });
});

describe("parseComparisonInput (design.md §2.3)", () => {
  it("keeps a valid table, cuts columns to 4, rows to 10 and drops rows without a label or a step number", () => {
    const rows = Array.from({ length: 12 }, (_, i) => ({ label: `가게${i}`, cells: ["1원", 2, "x"], sourceStep: i, url: "[링크1]" }));
    const parsed = parseComparisonInput({ title: " 비교 ", columns: ["a", "b", "c", "d", "e", 3], rows: [{ label: "", sourceStep: 0 }, { label: "x", sourceStep: -1 }, "no", ...rows] });
    expect(parsed!.title).toBe("비교");
    expect(parsed!.columns).toEqual(["a", "b", "c", "d"]);
    expect(parsed!.rows).toHaveLength(10);
    expect(parsed!.rows[0]).toEqual({ label: "가게0", cells: ["1원", "", "x"], sourceStep: 0, url: "[링크1]" });
  });

  it("anything that is not a table is no comparison", () => {
    for (const value of [null, "표", [], { title: "t", columns: [], rows: [] }, { title: "t", columns: ["a"], rows: "x" }, { columns: ["a"], rows: [] }, { title: "t", columns: ["a"], rows: [{ label: "x" }] }]) {
      expect(parseComparisonInput(value)).toBeUndefined();
    }
  });
});

describe("screen check 1, findings 5 and 6", () => {
  it.each([
    ["placeholder", "주소: [주소1]"],
    ["link placeholder", "[링크12]"],
    ["https URL", "https://shop1.example.com/item/123"],
    ["host and path", "shop1.example.test/item/2"],
    ["bare host", "mall24.example.com"],
  ])("an address cell (%s) is not number-checked", (_name, cell) => {
    expect(checkCell(cell, "가격 18,000원 1 2 24 123")).toBe("none");
  });

  it("a number followed by a dot and letters is a number, not an address (audit F8)", () => {
    expect(checkCell("15000.won", "가격 18,000원")).toBe("unverified");
    expect(checkCell("18000.kr", "가격 18,000원")).toBe("verified");
    expect(checkCell("1.5.kr", "용량 2L")).toBe("unverified");
    // A host whose first label has a letter is still an address.
    expect(checkCell("shop24.example.com", "가격 18,000원")).toBe("none");
    expect(checkCell("59,000원 (24shop.example.com)", "가격 59,000원")).toBe("verified");
  });

  it("a cell with a price and an address checks the price only", () => {
    expect(checkCell("59,000원 (shop1.example.test/item/2)", "가격 59,000원")).toBe("verified");
    expect(checkCell("59,000원 ([주소1])", "가격 58,000원")).toBe("unverified");
  });

  it("a comparison with no value in any cell is no comparison", () => {
    expect(parseComparisonInput({ title: "가격", columns: ["가격"], rows: [{ label: "A", cells: [""], sourceStep: 0 }, { label: "B", cells: [" "], sourceStep: 1 }] })).toBeUndefined();
    expect(parseComparisonInput({ title: "가격", columns: ["가격"], rows: [{ label: "A", cells: [], sourceStep: 0 }] })).toBeUndefined();
    expect(parseComparisonInput({ title: "가격", columns: ["가격"], rows: [{ label: "A", cells: [""], sourceStep: 0 }, { label: "B", cells: ["품절"], sourceStep: 1 }] })).toBeDefined();
  });

  it("the cheapest line names the store (the row's source host) when the label does not", () => {
    const steps = [
      { index: 0, ok: true, text: "무선 이어폰 A 59,000원", where: "shop.example.test" },
      { index: 1, ok: true, text: "무선 이어폰 A 57,000원", where: "mall.example.test" },
    ];
    const input = { title: "가격", columns: ["가격"], rows: [{ label: "무선 이어폰 A", cells: ["59,000원"], sourceStep: 0 }, { label: "무선 이어폰 A", cells: ["57,000원"], sourceStep: 1 }] };
    expect(groundComparison(input, steps, "ko").bestLine?.text).toBe("가장 싼 곳은 mall.example.test의 무선 이어폰 A(57,000원)예요");
    expect(groundComparison(input, steps, "en").bestLine?.text).toBe("The cheapest is 무선 이어폰 A at mall.example.test (57,000원).");
    // A row URL (host and path) names the store first; a label that already names the host is kept as it is.
    const withUrl = { ...input, rows: [input.rows[0]!, { ...input.rows[1]!, url: "www.mall.example.test/sale" }] };
    expect(groundComparison(withUrl, steps, "ko").bestLine?.text).toBe("가장 싼 곳은 www.mall.example.test의 무선 이어폰 A(57,000원)예요");
    const named = { ...input, rows: [input.rows[0]!, { ...input.rows[1]!, label: "mall.example.test" }] };
    expect(groundComparison(named, steps, "ko").bestLine?.text).toBe("가장 싼 곳은 mall.example.test(57,000원)예요");
  });

  it("a label naming the store without its www. prefix already names the store (screen check 2, finding B)", () => {
    const steps = [
      { index: 0, ok: true, text: "무선 이어폰 A 59,000원", where: "shop.example.test" },
      { index: 1, ok: true, text: "무선 이어폰 A 특가 55,000원", where: "www.mall.example.test" },
    ];
    const input = {
      title: "가격",
      columns: ["가격"],
      rows: [
        { label: "shop.example.test · 무선 이어폰 A", cells: ["59,000원"], sourceStep: 0 },
        { label: "mall.example.test · 무선 이어폰 A 특가", cells: ["55,000원"], sourceStep: 1 },
      ],
    };
    expect(groundComparison(input, steps, "ko").bestLine?.text).toBe("가장 싼 곳은 mall.example.test · 무선 이어폰 A 특가(55,000원)예요");
  });

  // Screen check 2 (finding B): labels are placeholders while grounding and become addresses only when shown, so the
  // "label already names the store" check reads the label as the user will see it.
  it("a placeholder label that will show as the store's address does not get the store again", () => {
    const steps = [
      { index: 0, ok: true, text: "무선 이어폰 A 59,000원", where: "shop.example.test" },
      { index: 1, ok: true, text: "무선 이어폰 A 57,000원", where: "mall.example.test" },
    ];
    const names: Record<string, string> = { "[주소1]": "shop.example.test/", "[주소2]": "mall.example.test/", "[링크1]": "www.mall.example.test/sale" };
    const shown = (text: string) => text.replace(/\[(?:주소|링크)\d+\]/g, (p) => names[p] ?? p);
    const input = { title: "가격", columns: ["가격"], rows: [{ label: "[주소1]", cells: ["59,000원"], sourceStep: 0 }, { label: "[주소2]", cells: ["57,000원"], sourceStep: 1 }] };
    // The label is the store's front page: the line names the store once, by its host.
    expect(groundComparison(input, steps, "ko", shown).bestLine?.text).toBe("가장 싼 곳은 mall.example.test(57,000원)예요");
    expect(groundComparison(input, steps, "en", shown).bestLine?.text).toBe("The cheapest is mall.example.test (57,000원).");
    // A label with the store's host and a path keeps its placeholder (shown as the address later) and no store prefix.
    const page = { ...input, rows: [input.rows[0]!, { ...input.rows[1]!, label: "[링크1] 특가" }] };
    const pageSteps = [steps[0]!, { ...steps[1]!, where: "www.mall.example.test" }];
    expect(groundComparison(page, pageSteps, "ko", shown).bestLine?.text).toBe("가장 싼 곳은 [링크1] 특가(57,000원)예요");
    // Without the shown reader nothing changes for plain labels.
    expect(groundComparison({ ...input, rows: input.rows.map((r) => ({ ...r, label: "무선 이어폰 A" })) }, steps, "ko", shown).bestLine?.text).toBe(
      "가장 싼 곳은 mall.example.test의 무선 이어폰 A(57,000원)예요",
    );
  });
});
