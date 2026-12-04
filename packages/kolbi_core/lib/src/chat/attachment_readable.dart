import 'dart:typed_data';

// SPEC-SRV-002 REQ-018 (design.md §5.5): what the device checks before an attachment is sent to be read — the same
// rules as the server's (REQ-013), so a file that would be refused never leaves the device. Pure.

const _mb = 1024 * 1024;

/// REQ-013 limits (OD-7, OD-9 (A)).
const attachmentReadImageCount = 4;
const attachmentReadPdfCount = 1;
const attachmentReadImageBytes = 4 * _mb;
const attachmentReadPdfBytes = 10 * _mb;
const attachmentReadTotalBytes = 12 * _mb;

/// Why an attachment is not sent to be read.
enum AttachmentSkip {
  /// HEIC, video, another file or an animated GIF: "이 형식은 아직 읽지 못해요".
  type,

  /// Over the size, count or total limit: "첨부가 너무 커요".
  tooLarge,
}

/// The type to read [bytes] as (`image/jpeg`, `image/png`, `image/webp`, `image/gif`, `application/pdf`), or null.
String? sniffAttachmentMime(Uint8List bytes) {
  bool at(List<int> sig, [int offset = 0]) {
    if (bytes.length < offset + sig.length) return false;
    for (var i = 0; i < sig.length; i++) {
      if (bytes[offset + i] != sig[i]) return false;
    }
    return true;
  }

  if (at([0xff, 0xd8, 0xff])) return 'image/jpeg';
  if (at([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) return 'image/png';
  if (at([0x52, 0x49, 0x46, 0x46]) && at([0x57, 0x45, 0x42, 0x50], 8)) {
    return 'image/webp';
  }
  if (at([0x47, 0x49, 0x46, 0x38, 0x37, 0x61]) ||
      at([0x47, 0x49, 0x46, 0x38, 0x39, 0x61])) {
    return 'image/gif';
  }
  if (at([0x25, 0x50, 0x44, 0x46, 0x2d])) return 'application/pdf';
  return null;
}

/// The image descriptors of a GIF, block by block (never a byte search); null when the blocks do not parse.
int? gifFrameCountOf(Uint8List b) {
  var p = 6;
  if (b.length < p + 7) return null;
  final screen = b[p + 4];
  p += 7;
  if (screen & 0x80 != 0) p += 3 * (1 << ((screen & 0x07) + 1));
  bool skipSubBlocks() {
    while (true) {
      if (p >= b.length) return false;
      final size = b[p];
      p += 1;
      if (size == 0) return true;
      p += size;
    }
  }

  var frames = 0;
  while (p < b.length) {
    final block = b[p];
    p += 1;
    if (block == 0x3b) return frames;
    if (block == 0x21) {
      p += 1;
      if (!skipSubBlocks()) return null;
    } else if (block == 0x2c) {
      if (p + 9 > b.length) return null;
      final packed = b[p + 8];
      p += 9;
      if (packed & 0x80 != 0) p += 3 * (1 << ((packed & 0x07) + 1));
      p += 1;
      if (!skipSubBlocks()) return null;
      frames += 1;
    } else {
      return null;
    }
  }
  return null;
}

/// One attachment that may be read: its kind (`image` or `pdf`) and real type.
typedef ReadableAttachment = ({String kind, String mime});

/// REQ-018: [bytes] as a readable attachment, or why not (one item; counts and totals are [attachmentReadPlan]'s).
Object attachmentReadable(Uint8List bytes) {
  final mime = sniffAttachmentMime(bytes);
  if (mime == null) return AttachmentSkip.type;
  if (mime == 'image/gif' && gifFrameCountOf(bytes) != 1) {
    return AttachmentSkip.type;
  }
  final pdf = mime == 'application/pdf';
  if (bytes.length >
      (pdf ? attachmentReadPdfBytes : attachmentReadImageBytes)) {
    return AttachmentSkip.tooLarge;
  }
  return (kind: pdf ? 'pdf' : 'image', mime: mime);
}

/// REQ-018: which of [files] go to be read (in order) and why each other one does not: four images and one PDF at
/// most, 12 MB in all.
({List<int> send, Map<int, AttachmentSkip> skipped}) attachmentReadPlan(
  List<Uint8List> files,
) {
  final send = <int>[];
  final skipped = <int, AttachmentSkip>{};
  var images = 0;
  var pdfs = 0;
  var total = 0;
  for (final (i, bytes) in files.indexed) {
    final check = attachmentReadable(bytes);
    if (check is AttachmentSkip) {
      skipped[i] = check;
      continue;
    }
    final kind = (check as ReadableAttachment).kind;
    final over =
        (kind == 'pdf'
            ? pdfs >= attachmentReadPdfCount
            : images >= attachmentReadImageCount) ||
        total + bytes.length > attachmentReadTotalBytes;
    if (over) {
      skipped[i] = AttachmentSkip.tooLarge;
      continue;
    }
    if (kind == 'pdf') {
      pdfs++;
    } else {
      images++;
    }
    total += bytes.length;
    send.add(i);
  }
  return (send: send, skipped: skipped);
}

final _phoneLike = RegExp(
  r'(?<![0-9])(?:\+?82[\s\-.]?)?0?\d{1,2}[\s\-.)]?\d{3,4}[\s\-.]?\d{4}(?![0-9])|(?<![0-9])1\d{3}[\s\-.]?\d{4}(?![0-9])',
);

// @MX:NOTE: [AUTO] REQ-019 / OD-11 (A): the storage mask keeps phone numbers (CHAT-004), but a stored attachment
// reading must not, so its numbers become [전화번호]; the chips with the numbers stay in screen memory.
/// [text] with every phone-number-like run replaced by `[전화번호]`.
String maskPhonesForStorage(String text) =>
    text.replaceAll(_phoneLike, '[전화번호]');
