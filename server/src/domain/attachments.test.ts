import { describe, expect, it } from "vitest";
import { ATTACHMENT_LIMITS, checkAttachments, gifFrameCount, shapeAttachmentRead, sniffMime } from "./attachments.js";

// SPEC-SRV-002 AC-013 (a, b) and AC-016: the pure checks and the clean-up.

const MB = 1024 * 1024;

function jpeg(bytes = 1024): Buffer {
  const buf = Buffer.alloc(bytes, 0x11);
  buf.set([0xff, 0xd8, 0xff, 0xe0], 0);
  return buf;
}
function png(bytes = 1024): Buffer {
  const buf = Buffer.alloc(bytes, 0x22);
  buf.set([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a], 0);
  return buf;
}
function pdf(bytes = 1024): Buffer {
  const buf = Buffer.alloc(bytes, 0x20);
  buf.write("%PDF-1.7\n", 0, "latin1");
  return buf;
}

/** A GIF with [frames] image descriptors; each image's data sub-block holds a 0x2C byte. */
function gif(frames: number): Buffer {
  const parts: number[] = [0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 1, 0, 1, 0, 0x80, 0, 0];
  parts.push(0, 0, 0, 255, 255, 255); // global colour table, 2 entries
  parts.push(0x21, 0xf9, 4, 0, 0, 0, 0, 0); // graphic control extension
  for (let i = 0; i < frames; i++) {
    parts.push(0x2c, 0, 0, 0, 0, 1, 0, 1, 0, 0); // image descriptor
    parts.push(2, 3, 0x2c, 0x2c, 0x01, 0); // LZW min size, one sub-block of 3 bytes with 0x2C inside, terminator
  }
  parts.push(0x3b);
  return Buffer.from(parts);
}

const item = (kind: "image" | "pdf", mime: string, buf: Buffer) => ({ kind, mime, data: buf.toString("base64") });

describe("checkAttachments (AC-013 a)", () => {
  it.each([
    ["one 1 MB JPEG", [item("image", "image/jpeg", jpeg(MB))], true],
    ["PDF 5 MB + two 2 MB images", [item("pdf", "application/pdf", pdf(5 * MB)), item("image", "image/jpeg", jpeg(2 * MB)), item("image", "image/png", png(2 * MB))], true],
    ["a 4 MB image exactly", [item("image", "image/jpeg", jpeg(4 * MB))], true],
  ])("%s is accepted", (_name, items, ok) => {
    expect(checkAttachments(items).ok).toBe(ok);
  });

  it.each([
    ["five images", Array.from({ length: 5 }, () => item("image", "image/jpeg", jpeg())), 400],
    ["two PDFs", [item("pdf", "application/pdf", pdf()), item("pdf", "application/pdf", pdf())], 400],
    ["no items", [], 400],
    ["not base64", [{ kind: "image" as const, mime: "image/jpeg", data: "@@@@" }], 400],
    ["a 4.5 MB image", [item("image", "image/jpeg", jpeg(4.5 * MB))], 413],
    ["an 11 MB PDF", [item("pdf", "application/pdf", pdf(11 * MB))], 413],
    ["four images of 3.25 MB (13 MB)", Array.from({ length: 4 }, () => item("image", "image/jpeg", jpeg(3.25 * MB))), 413],
    ["PDF 9 MB + image 4 MB (total)", [item("pdf", "application/pdf", pdf(9 * MB)), item("image", "image/jpeg", jpeg(4 * MB))], 413],
  ])("%s -> %i", (_name, items, status) => {
    const result = checkAttachments(items);
    expect(result.ok).toBe(false);
    if (!result.ok) expect(result.status).toBe(status);
  });
});

describe("types (AC-013 b)", () => {
  it.each([
    ["JPEG bytes declared PNG", item("image", "image/png", jpeg())],
    ["HEIC", item("image", "image/heic", Buffer.from([0, 0, 0, 0x18, 0x66, 0x74, 0x79, 0x70, 0x68, 0x65, 0x69, 0x63]))],
    ["an animated GIF", item("image", "image/gif", gif(2))],
    ["a text file", item("image", "image/jpeg", Buffer.from("hello there, not an image"))],
    ["a JPEG declared as PDF", item("pdf", "application/pdf", jpeg())],
    ["a PDF declared as an image", item("image", "application/pdf", pdf())],
  ])("%s -> 415", (_name, input) => {
    const result = checkAttachments([input]);
    expect(result).toMatchObject({ ok: false, status: 415, error: "attachment_type" });
  });

  it("a still GIF with 0x2C inside its image data is accepted (block walk, not a byte search)", () => {
    expect(gif(1).includes(0x2c, 30)).toBe(true);
    expect(gifFrameCount(gif(1))).toBe(1);
    expect(gifFrameCount(gif(3))).toBe(3);
    expect(checkAttachments([item("image", "image/gif", gif(1))]).ok).toBe(true);
  });

  it("sniffs the five types", () => {
    expect(sniffMime(jpeg())).toBe("image/jpeg");
    expect(sniffMime(png())).toBe("image/png");
    expect(sniffMime(Buffer.from("RIFF\0\0\0\0WEBPVP8 "))).toBe("image/webp");
    expect(sniffMime(gif(1))).toBe("image/gif");
    expect(sniffMime(pdf())).toBe("application/pdf");
    expect(sniffMime(Buffer.from("nope"))).toBeNull();
  });

  it("limits match OD-9 (A)", () => {
    expect(ATTACHMENT_LIMITS).toMatchObject({ images: 4, pdfs: 1, imageBytes: 4 * MB, pdfBytes: 10 * MB, totalBytes: 12 * MB });
  });
});

describe("shapeAttachmentRead (AC-016)", () => {
  it("masks card numbers, keeps checked phones only, drops out-of-range items and takes kinds from the request", () => {
    const result = shapeAttachmentRead(
      {
        items: [
          { index: 0, kind: "pdf", summary: "OO치과 전단지. 카드 1234-5678-9012-3456 결제 가능", phones: ["112", "02-123-4567", "abc"], dates: ["12월 5일"], amounts: ["3만 원"] },
          { index: 9, summary: "없는 항목" },
          { index: 0, summary: "중복" },
          "bad",
        ],
        combined: "OO치과 예약 전단지",
        notice: null,
      },
      ["image"],
    );
    expect(result.items).toHaveLength(1);
    expect(result.items[0]).toEqual({
      index: 0,
      kind: "image",
      summary: "OO치과 전단지. 카드 [민감정보 삭제] 결제 가능",
      phones: ["02-123-4567"],
      dates: ["12월 5일"],
      amounts: ["3만 원"],
    });
    expect(result.combined).toBe("OO치과 예약 전단지");
    expect(result.limitReached).toBe(false);
  });

  it("cuts summary to 300 and combined to 600, and builds combined when missing", () => {
    const long = shapeAttachmentRead({ items: [{ index: 0, summary: "가".repeat(400) }], combined: "나".repeat(700) }, ["image"]);
    expect(Array.from(long.items[0]!.summary)).toHaveLength(300);
    expect(Array.from(long.combined)).toHaveLength(600);
    const built = shapeAttachmentRead({ items: [{ index: 0, summary: "요약" }] }, ["pdf"]);
    expect(built.combined).toBe("요약");
    expect(shapeAttachmentRead(null, ["image"])).toEqual({ items: [], combined: "", notice: null, limitReached: false });
  });
});
