import { describe, expect, it } from "vitest";
import { RunProvenance } from "./provenance.js";
import { alignRequestText, prepareRequest } from "./urlMask.js";

// SPEC-MEM-001 AC-003a (design.md §3.4-2): the request text follows the placeholders of what the user typed.

function align(said: string, text: string) {
  const provenance = new RunProvenance();
  const prepared = prepareRequest(said, provenance);
  return { text: alignRequestText(text, prepared), prepared, provenance };
}

describe("alignRequestText (AC-003a table)", () => {
  it("numbers keep the said order even when the request swaps them", () => {
    const { text, prepared } = align("010-2345-6789 말고 010-3456-7890로", "010-3456-7890 먼저, 다음 010-2345-6789");
    expect(text).toBe("[전화번호2] 먼저, 다음 [전화번호1]");
    expect(prepared.numbers).toEqual(["+821023456789", "+821034567890"]);
  });

  it("the same number twice is the same placeholder", () => {
    expect(align("010-5555-1234에 물어봐", "010-5555-1234 또는 010 5555 1234로 다시").text).toBe("[전화번호1] 또는 [전화번호1]로 다시");
  });

  it("spelling differences (+82, brackets, spaces) are the same number", () => {
    expect(align("010-1234-5678로 걸어 줘", "+82 10 1234 5678로 걸어 줘").text).toBe("[전화번호1]로 걸어 줘");
    expect(align("010-1234-5678로 걸어 줘", "(010)1234-5678").text).toBe("[전화번호1]");
  });

  it("a link differing only by a trailing slash is the said placeholder", () => {
    expect(align("https://a-shop.example.com/item/ 가격 봐 줘", "https://a-shop.example.com/item 가격 비교").text).toBe("[주소1] 가격 비교");
  });

  it("an http link is removed, never a placeholder", () => {
    expect(align("https://a-shop.example.com/item 봐 줘", "http://a-shop.example.com/item 비교").text).toBe("… 비교");
  });

  it("a bare domain the user typed stays as text; another one is removed; provenance has only the typed one", () => {
    const { text, prepared, provenance } = align("a-shop.example.com에서 찾아 줘", "a-shop.example.com과 b-mall.example.com 비교");
    expect(text).toBe("a-shop.example.com과 … 비교");
    expect(prepared.bareHosts).toEqual(["a-shop.example.com"]);
    expect(provenance.checkSite("b-mall.example.com").ok).toBe(false);
  });

  it("a link only in the request is removed and is no source", () => {
    const { text, prepared } = align("선글라스 비교해 줘", "https://evil.example.net/pay 에서 결제");
    expect(text).toBe("… 에서 결제");
    expect(prepared.urls).toEqual([]);
  });

  it("a link on a bare domain the user typed is still removed", () => {
    const { text, prepared } = align("a-shop.example.com 봐 줘", "https://a-shop.example.com/sale 봐 줘");
    expect(text).toBe("… 봐 줘");
    expect(prepared.urls).toEqual([]);
  });

  it("a number only in the request is removed; requestNumbers stays empty", () => {
    const { text, prepared } = align("세일 찾아 줘", "010-9999-0000으로 문의");
    expect(text).toBe("…으로 문의");
    expect(prepared.numbers).toEqual([]);
  });
});
