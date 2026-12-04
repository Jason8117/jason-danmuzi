import { maskSensitiveDigits } from "./approvalComment.js";
import { checkTargetNumber } from "./phone.js";

// SPEC-SRV-002 REQ-013, REQ-016 (design.md §4.1): the deterministic checks of POST /v1/attachments/read and the
// clean-up of what the vision model read. Pure: nothing here stores, logs or sends the bytes or the text.

const MB = 1024 * 1024;

/** OD-7 / OD-9 (A). */
export const ATTACHMENT_LIMITS = {
  images: 4,
  pdfs: 1,
  imageBytes: 4 * MB,
  pdfBytes: 10 * MB,
  totalBytes: 12 * MB,
  /** The route's own body limit: 12 MB as base64 (about 16 MB) plus the JSON around it. */
  bodyBytes: 18 * MB,
} as const;

export const IMAGE_MIMES = ["image/jpeg", "image/png", "image/webp", "image/gif"] as const;
export const PDF_MIME = "application/pdf";

export type AttachmentKind = "image" | "pdf";

/** One attachment after the checks: its declared (and sniffed) type and the base64 as sent. */
export interface CheckedAttachment {
  kind: AttachmentKind;
  mime: string;
  base64: string;
  bytes: number;
}

export type AttachmentCheck =
  | { ok: true; items: CheckedAttachment[]; bytes: number }
  | { ok: false; status: 400 | 413 | 415; error: "invalid_request" | "attachment_too_large" | "attachment_type" };

const BASE64 = /^[A-Za-z0-9+/]*={0,2}$/;

const fail = (status: 400 | 413 | 415): AttachmentCheck => ({
  ok: false,
  status,
  error: status === 400 ? "invalid_request" : status === 413 ? "attachment_too_large" : "attachment_type",
});

const startsWith = (buf: Buffer, bytes: number[], offset = 0) =>
  buf.length >= offset + bytes.length && bytes.every((b, i) => buf[offset + i] === b);

/** The type the leading bytes show (JPEG, PNG, WebP, GIF, PDF), or null. */
export function sniffMime(buf: Buffer): string | null {
  if (startsWith(buf, [0xff, 0xd8, 0xff])) return "image/jpeg";
  if (startsWith(buf, [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) return "image/png";
  if (startsWith(buf, [0x52, 0x49, 0x46, 0x46]) && startsWith(buf, [0x57, 0x45, 0x42, 0x50], 8)) return "image/webp";
  if (startsWith(buf, [0x47, 0x49, 0x46, 0x38, 0x37, 0x61]) || startsWith(buf, [0x47, 0x49, 0x46, 0x38, 0x39, 0x61])) {
    return "image/gif";
  }
  if (startsWith(buf, [0x25, 0x50, 0x44, 0x46, 0x2d])) return PDF_MIME;
  return null;
}

// @MX:NOTE: [AUTO] Block by block (never a byte search): an image's LZW data may hold 0x2C without being a frame.
/** How many image descriptors a GIF holds; null when the blocks do not parse. Two or more is an animation. */
export function gifFrameCount(buf: Buffer): number | null {
  let p = 6; // "GIF89a"
  if (buf.length < p + 7) return null;
  const screenPacked = buf[p + 4]!;
  p += 7;
  if (screenPacked & 0x80) p += 3 * 2 ** ((screenPacked & 0x07) + 1);
  const skipSubBlocks = (): boolean => {
    for (;;) {
      if (p >= buf.length) return false;
      const size = buf[p]!;
      p += 1;
      if (size === 0) return true;
      p += size;
    }
  };
  let frames = 0;
  while (p < buf.length) {
    const block = buf[p]!;
    p += 1;
    if (block === 0x3b) return frames;
    if (block === 0x21) {
      p += 1; // label
      if (!skipSubBlocks()) return null;
    } else if (block === 0x2c) {
      if (p + 9 > buf.length) return null;
      const packed = buf[p + 8]!;
      p += 9;
      if (packed & 0x80) p += 3 * 2 ** ((packed & 0x07) + 1);
      p += 1; // LZW minimum code size
      if (!skipSubBlocks()) return null;
      frames += 1;
    } else {
      return null;
    }
  }
  return null;
}

// @MX:ANCHOR: [AUTO] The only gate in front of the vision providers: count, size, real type and still GIFs.
// @MX:REASON: REQ-013 / OD-9 (A) limits and the declared type must match the bytes, so a renamed file never reaches
// a provider and the cost stays bounded; the route answers 400/413/415 from this result alone.
// @MX:SPEC: SPEC-SRV-002 REQ-013
/** REQ-013: decode → each size → real type → declared type → counts → total. */
export function checkAttachments(items: readonly { kind: AttachmentKind; mime: string; data: string }[]): AttachmentCheck {
  if (items.length === 0) return fail(400);
  const checked: CheckedAttachment[] = [];
  for (const item of items) {
    const base64 = item.data.replace(/\s/g, "");
    if (base64.length === 0 || base64.length % 4 !== 0 || !BASE64.test(base64)) return fail(400);
    const buf = Buffer.from(base64, "base64");
    const max = item.kind === "pdf" ? ATTACHMENT_LIMITS.pdfBytes : ATTACHMENT_LIMITS.imageBytes;
    if (buf.length > max) return fail(413);
    const sniffed = sniffMime(buf);
    const allowed = item.kind === "pdf" ? sniffed === PDF_MIME : (IMAGE_MIMES as readonly string[]).includes(sniffed ?? "");
    if (!sniffed || !allowed || sniffed !== item.mime.trim().toLowerCase()) return fail(415);
    if (sniffed === "image/gif") {
      const frames = gifFrameCount(buf);
      if (frames === null || frames !== 1) return fail(415);
    }
    checked.push({ kind: item.kind, mime: sniffed, base64, bytes: buf.length });
  }
  const images = checked.filter((item) => item.kind === "image").length;
  const pdfs = checked.length - images;
  if (images > ATTACHMENT_LIMITS.images || pdfs > ATTACHMENT_LIMITS.pdfs) return fail(400);
  const bytes = checked.reduce((sum, item) => sum + item.bytes, 0);
  if (bytes > ATTACHMENT_LIMITS.totalBytes) return fail(413);
  return { ok: true, items: checked, bytes };
}

/** REQ-015: what one attachment read answers. */
export interface AttachmentReadItem {
  index: number;
  kind: AttachmentKind;
  summary: string;
  phones: string[];
  dates: string[];
  amounts: string[];
}

export interface AttachmentReadResult {
  items: AttachmentReadItem[];
  combined: string;
  notice: string | null;
  limitReached: boolean;
}

const SUMMARY_CHARS = 300;
const COMBINED_CHARS = 600;
const NOTICE_CHARS = 200;
const LIST_ITEMS = 5;
const LIST_CHARS = 40;
const PHONES = 3;

const isObject = (value: unknown): value is Record<string, unknown> =>
  typeof value === "object" && value !== null && !Array.isArray(value);
const cut = (text: string, max: number) => Array.from(text).slice(0, max).join("");
const clean = (value: unknown, max: number): string =>
  typeof value === "string" ? cut(maskSensitiveDigits(value.trim()), max) : "";

function strings(value: unknown): string[] {
  if (!Array.isArray(value)) return [];
  return value
    .filter((item): item is string => typeof item === "string" && item.trim() !== "")
    .map((item) => clean(item, LIST_CHARS))
    .slice(0, LIST_ITEMS);
}

/** REQ-016: phone numbers that pass the target-number check (no emergency or special numbers), as written. */
function phonesOf(value: unknown): string[] {
  if (!Array.isArray(value)) return [];
  const out: string[] = [];
  for (const item of value) {
    if (typeof item !== "string" || out.length >= PHONES) continue;
    const raw = item.trim();
    if (raw.length > 20 || checkTargetNumber(raw).kind !== "ok" || out.includes(raw)) continue;
    out.push(raw);
  }
  return out;
}

// @MX:NOTE: [AUTO] REQ-016: the model's answer is data — out-of-range or malformed items are dropped one by one, the
// kind comes from the request (never the model), and 13+ digit runs are masked before anything leaves the server.
/** Shapes the vision model's JSON for [kinds] (the request's items, in order). */
export function shapeAttachmentRead(raw: unknown, kinds: readonly AttachmentKind[]): AttachmentReadResult {
  const body = isObject(raw) ? raw : {};
  const seen = new Set<number>();
  const items: AttachmentReadItem[] = [];
  for (const item of Array.isArray(body.items) ? body.items : []) {
    if (!isObject(item)) continue;
    const index = item.index;
    if (typeof index !== "number" || !Number.isInteger(index) || index < 0 || index >= kinds.length || seen.has(index)) continue;
    const summary = clean(item.summary, SUMMARY_CHARS);
    if (!summary) continue;
    seen.add(index);
    items.push({
      index,
      kind: kinds[index]!,
      summary,
      phones: phonesOf(item.phones),
      dates: strings(item.dates),
      amounts: strings(item.amounts),
    });
  }
  items.sort((a, b) => a.index - b.index);
  const combined = clean(body.combined, COMBINED_CHARS) || cut(items.map((item) => item.summary).join(" "), COMBINED_CHARS);
  const notice = clean(body.notice, NOTICE_CHARS);
  return { items, combined, notice: notice || null, limitReached: false };
}

/** REQ-014: the answer once the day's reads are used up; no provider is called. */
export const ATTACHMENT_LIMIT_REACHED: AttachmentReadResult = { items: [], combined: "", notice: null, limitReached: true };
