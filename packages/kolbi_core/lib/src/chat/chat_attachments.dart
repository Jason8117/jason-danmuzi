import 'package:meta/meta.dart';

import 'chat_entries.dart' show UserAttachment;

// SPEC-CHAT-005 design.md §11 (OD-3, OD-11): attachments stay on this device. These rules decide what a pick
// may add, how files are named and which files a sweep removes. Pure functions only.

enum AttachmentKind { image, video, file }

/// 1MB as the rules count it.
const attachmentMegabyte = 1048576;

/// At most this many attachments in one send.
const attachmentMaxCount = 10;

/// At most this many bytes in one send (200MB).
const attachmentSendCap = 200 * attachmentMegabyte;

/// The folder keeps at most this many bytes (500MB); the oldest files go first.
const attachmentFolderCap = 500 * attachmentMegabyte;

/// One attachment of a stored [UserAttachment]. [file] is the relative file name on this device.
@immutable
class ChatAttachment {
  const ChatAttachment({
    required this.kind,
    required this.name,
    required this.size,
    required this.mime,
    required this.file,
  });

  final AttachmentKind kind;

  /// The name as picked (masked and cut when stored).
  final String name;
  final int size;
  final String mime;
  final String file;

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'name': name,
    'size': size,
    'mime': mime,
    'file': file,
  };

  /// Null unless every field is well formed (design.md §11.3, audit S11).
  static ChatAttachment? fromJson(Object? json) {
    if (json is! Map) return null;
    final kind = AttachmentKind.values
        .where((k) => k.name == json['kind'])
        .firstOrNull;
    final name = json['name'];
    final size = json['size'];
    final mime = json['mime'];
    final file = json['file'];
    if (kind == null ||
        name is! String ||
        size is! int ||
        size < 0 ||
        mime is! String ||
        file is! String ||
        !isAttachmentFileName(file)) {
      return null;
    }
    return ChatAttachment(
      kind: kind,
      name: name,
      size: size,
      mime: mime,
      file: file,
    );
  }

  ChatAttachment copyWith({String? name}) => ChatAttachment(
    kind: kind,
    name: name ?? this.name,
    size: size,
    mime: mime,
    file: file,
  );

  @override
  bool operator ==(Object other) =>
      other is ChatAttachment &&
      other.kind == kind &&
      other.name == name &&
      other.size == size &&
      other.mime == mime &&
      other.file == file;

  @override
  int get hashCode => Object.hash(kind, name, size, mime, file);
}

final _fileName = RegExp(r'^[A-Za-z0-9_-]{1,80}\.[A-Za-z0-9]{1,8}$');
final _extension = RegExp(r'^[a-z0-9]{1,8}$');

/// A relative file name with no path parts (`{entry ID}-{n}.{ext}`).
bool isAttachmentFileName(String name) => _fileName.hasMatch(name);

const _imageExtensions = {
  'jpg',
  'jpeg',
  'png',
  'gif',
  'webp',
  'heic',
  'heif',
  'bmp',
};
const _videoExtensions = {'mp4', 'mov', 'm4v', 'webm', '3gp', 'mkv', 'avi'};

String _rawExtension(String name) {
  final dot = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
}

/// design.md §11.4 rows 1-4: by MIME first, then by the extension.
AttachmentKind attachmentKindOf({String? mime, required String name}) {
  if (mime != null && mime.startsWith('image/')) return AttachmentKind.image;
  if (mime != null && mime.startsWith('video/')) return AttachmentKind.video;
  if (mime != null && mime.isNotEmpty && mime != 'application/octet-stream') {
    return AttachmentKind.file;
  }
  final ext = _rawExtension(name);
  if (_imageExtensions.contains(ext)) return AttachmentKind.image;
  if (_videoExtensions.contains(ext)) return AttachmentKind.video;
  return AttachmentKind.file;
}

/// "980B", "15KB", "3.4MB" (decimal units, one decimal for MB).
String attachmentSizeLabel(int bytes) {
  if (bytes < 1000) return '${bytes}B';
  if (bytes < 1000000) return '${(bytes / 1000).round()}KB';
  final mb = bytes / 1000000;
  final text = mb >= 100 ? mb.round().toString() : mb.toStringAsFixed(1);
  return '${text.endsWith('.0') ? text.substring(0, text.length - 2) : text}MB';
}

/// The cap in MB that [size] goes over for [kind] (video 100, file 20, image 20 after downscaling), or
/// null when it fits.
int? attachmentCapFor(AttachmentKind kind, int size) {
  final cap = switch (kind) {
    AttachmentKind.video => 100,
    AttachmentKind.file || AttachmentKind.image => 20,
  };
  return size > cap * attachmentMegabyte ? cap : null;
}

/// Why one more attachment cannot join the preview.
enum AttachmentRefusal {
  tooMany('한 번에 10개까지 붙일 수 있어요'),
  tooMuch('한 번에 200MB까지 붙일 수 있어요');

  const AttachmentRefusal(this.text);

  final String text;
}

/// Whether an item of [adding] bytes may join [count] items of [total] bytes.
AttachmentRefusal? attachmentRefusal({
  required int count,
  required int total,
  required int adding,
}) {
  if (count >= attachmentMaxCount) return AttachmentRefusal.tooMany;
  if (total + adding > attachmentSendCap) return AttachmentRefusal.tooMuch;
  return null;
}

/// design.md §11.3 (audit 2 S4): `{entry ID}-{index}.{ext}`, the extension lower-cased when it is 1-8 letters
/// or digits, `bin` otherwise.
String attachmentFileName(String entryId, int index, String pickedName) {
  final ext = _rawExtension(pickedName);
  return '$entryId-$index.${_extension.hasMatch(ext) ? ext : 'bin'}';
}

// @MX:ANCHOR: [AUTO] The one rule for which attachment files a sweep deletes.
// @MX:REASON: OD-11: every delete path (one message, a day, retention, other profiles, the 500MB cap) calls the
// file store's sweep, and the sweep asks only this; protected and newest entries must never lose their files.
// @MX:SPEC: SPEC-CHAT-005 REQ-020, REQ-024
/// The files in [folder] (name → bytes) to delete: those no entry points at, then — while the rest is over
/// [cap] — the oldest by entry time and index. Files of [protectedEntryIds] (`{ID}-` prefix) and of the newest
/// attachment entry never go. A [hiddenNewerRecord] means the references are unknown: nothing goes.
Set<String> attachmentFilesToSweep({
  required List<UserAttachment> entries,
  required Map<String, int> folder,
  Set<String> protectedEntryIds = const {},
  int cap = attachmentFolderCap,
  bool hiddenNewerRecord = false,
}) {
  if (hiddenNewerRecord) return const {};
  bool protectedFile(String name) =>
      protectedEntryIds.any((id) => name.startsWith('$id-'));
  final referenced = <String>{
    for (final e in entries)
      for (final i in e.items) i.file,
  };
  final delete = <String>{
    for (final name in folder.keys)
      if (!referenced.contains(name) && !protectedFile(name)) name,
  };
  var total = 0;
  for (final MapEntry(key: name, value: size) in folder.entries) {
    if (!delete.contains(name)) total += size;
  }
  if (total <= cap) return delete;
  final ordered = [...entries]
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  final newest = ordered.isEmpty ? null : ordered.last.id;
  for (final e in ordered) {
    if (e.id == newest || protectedEntryIds.contains(e.id)) continue;
    for (final i in e.items) {
      if (total <= cap) return delete;
      final size = folder[i.file];
      if (size == null || delete.contains(i.file)) continue;
      delete.add(i.file);
      total -= size;
    }
  }
  return delete;
}
