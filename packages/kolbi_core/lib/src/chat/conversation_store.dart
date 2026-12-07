import 'dart:convert';

import 'package:meta/meta.dart';

import 'chat_entries.dart';
import 'chat_retention.dart';

// SPEC-CHAT-001 REQ-001: the conversation history's one source of truth. The port takes stored entries only,
// so a pending card cannot be written to a store by construction. SPEC-CHAT-004 widens the port (remove
// many, clear, purge, other profiles, export/import) and adds the device adapter in the app.

// @MX:ANCHOR: [AUTO] The conversation store port: every adapter (memory, device, a later account adapter)
// keeps the same masking, caps and retention rules.
// @MX:REASON: SPEC-CHAT-004 REQ-015 — the controller, settings and app start all go through this port; a
// later "reset this device" or sign-out must call [clear]. Records kept while moving to an account would be
// the one exception to [purgeOtherProfiles] (none today, REQ-009).
// @MX:SPEC: SPEC-CHAT-001 REQ-001, SPEC-CHAT-004 REQ-001, REQ-014, REQ-015
abstract interface class ConversationStore {
  /// Every stored entry, in the order added. Read synchronously; unmodifiable.
  List<StoredChatEntry> get entries;

  /// Appends one entry, masked and cut for storage ([sanitizeForStorage]); the oldest go beyond the caps.
  void add(StoredChatEntry entry);

  /// SPEC-AGENT-001 REQ-014: replaces the entry with [entry]'s ID in place (masked like [add]); nothing happens
  /// when there is none. A run's stored line follows the run without moving in the history.
  void update(StoredChatEntry entry);

  /// Removes the entry with [id]; nothing happens when there is none.
  void remove(String id);

  /// Removes every entry whose ID is in [ids].
  void removeMany(Iterable<String> ids);

  /// Removes the whole history on this device, other profiles and newer versions included (REQ-010).
  void clear();

  /// Removes what is older than [retention] at [now] (REQ-008); true when anything was removed.
  bool purge(DateTime now, ChatRetention retention);

  /// Removes the records of every other profile on this device (REQ-009).
  void purgeOtherProfiles();

  /// A record of a newer app version is on this device: it is hidden, never overwritten, and the
  /// conversation is kept in memory only until [clear] (OD-6).
  bool get hiddenNewerRecord;

  /// This profile's entries with the schema version (REQ-014).
  ChatArchive exportAll();

  /// Merges [archive] into this profile's record (REQ-014); false, and nothing taken, unless it is version 1.
  bool importAll(
    ChatArchive archive, {
    required DateTime now,
    required ChatRetention retention,
  });
}

/// REQ-014: what moves between adapters. [entries] are the stored JSON forms, unknown kinds included, so the
/// importing side decides what it can read.
@immutable
class ChatArchive {
  const ChatArchive({
    required this.schemaVersion,
    required this.profileId,
    required this.entries,
  });

  final int schemaVersion;
  final String profileId;
  final List<Map<String, Object?>> entries;

  Map<String, Object?> toJson() => {
    'schemaVersion': schemaVersion,
    'profileId': profileId,
    'entries': entries,
  };

  /// Null unless [json] has an integer version, a profile and a list of entries.
  static ChatArchive? fromJson(Map<String, Object?> json) {
    final version = json['schemaVersion'];
    final profile = json['profileId'];
    final entries = json['entries'];
    if (version is! int || profile is! String || entries is! List) return null;
    return ChatArchive(
      schemaVersion: version,
      profileId: profile,
      entries: [
        for (final e in entries)
          if (e is Map) e.cast<String, Object?>(),
      ],
    );
  }
}

/// How a stored record reads (REQ-005).
enum ChatRecordState {
  /// Nothing stored.
  none,

  /// Not JSON, or no integer version of at least 1: read as empty, rewritten as version 1 on the next write.
  broken,

  /// Version 1.
  current,

  /// A higher version: hidden, never overwritten (OD-6).
  newer,
}

@immutable
class ChatRecordRead {
  const ChatRecordRead(this.state, [this.entries = const []]);

  final ChatRecordState state;

  /// The entries this version can read; unknown kinds and broken entries are skipped.
  final List<StoredChatEntry> entries;
}

/// REQ-005: reads a record (`{schemaVersion, profileId, entries}`) without ever throwing.
ChatRecordRead decodeChatRecord(String? raw) {
  if (raw == null) return const ChatRecordRead(ChatRecordState.none);
  Object? json;
  try {
    json = jsonDecode(raw);
  } on FormatException {
    return const ChatRecordRead(ChatRecordState.broken);
  }
  if (json is! Map) return const ChatRecordRead(ChatRecordState.broken);
  final version = json['schemaVersion'];
  if (version is! int || version < 1) {
    return const ChatRecordRead(ChatRecordState.broken);
  }
  if (version > chatSchemaVersion) {
    return const ChatRecordRead(ChatRecordState.newer);
  }
  final entries = json['entries'];
  if (entries is! List) return const ChatRecordRead(ChatRecordState.broken);
  return ChatRecordRead(ChatRecordState.current, _readEntries(entries));
}

List<StoredChatEntry> _readEntries(List<Object?> raw) => [
  for (final e in raw)
    if (e is Map) ?StoredChatEntry.fromJson(e.cast<String, Object?>()),
];

/// The version 1 record for [profileId].
String encodeChatRecord(String profileId, List<StoredChatEntry> entries) =>
    jsonEncode({
      'schemaVersion': chatSchemaVersion,
      'profileId': profileId,
      'entries': [for (final e in entries) e.toJson()],
    });

/// REQ-006: [entries] without the oldest ones beyond [chatEntryLimit] entries and [chatRecordByteLimit] bytes
/// of the record for [profileId].
List<StoredChatEntry> limitForStorage(
  List<StoredChatEntry> entries, {
  required String profileId,
}) {
  var start = entries.length > chatEntryLimit
      ? entries.length - chatEntryLimit
      : 0;
  // The record is its empty form plus each entry's JSON and the commas between them.
  final sizes = [
    for (final e in entries) utf8.encode(jsonEncode(e.toJson())).length,
  ];
  var total = utf8.encode(encodeChatRecord(profileId, const [])).length;
  for (var i = start; i < entries.length; i++) {
    total += sizes[i] + (i > start ? 1 : 0);
  }
  while (total > chatRecordByteLimit && start < entries.length) {
    total -= sizes[start] + (start + 1 < entries.length ? 1 : 0);
    start++;
  }
  return entries.sublist(start);
}

/// SPEC-AGENT-001: the list with the entry of [entry]'s ID replaced in place, under the storage rules; null when
/// no entry has that ID.
List<StoredChatEntry>? replaceForStorage(
  List<StoredChatEntry> entries,
  StoredChatEntry entry, {
  required String profileId,
}) {
  final at = entries.indexWhere((e) => e.id == entry.id);
  if (at < 0) return null;
  return limitForStorage([
    ...entries.sublist(0, at),
    sanitizeForStorage(entry),
    ...entries.sublist(at + 1),
  ], profileId: profileId);
}

/// The list after adding [entry] under the storage rules.
List<StoredChatEntry> appendForStorage(
  List<StoredChatEntry> entries,
  StoredChatEntry entry, {
  required String profileId,
}) => limitForStorage([
  ...entries,
  sanitizeForStorage(entry),
], profileId: profileId);

/// REQ-014: [current] merged with [archive], or null when the archive is not version 1. Known IDs and unknown
/// kinds are skipped; the result is ordered by creation time (ties keep their order), masked, inside the
/// retention and the caps. The archive's profile does not matter: the entries join [profileId].
List<StoredChatEntry>? importForStorage(
  List<StoredChatEntry> current,
  ChatArchive archive, {
  required String profileId,
  required DateTime now,
  required ChatRetention retention,
}) {
  if (archive.schemaVersion != chatSchemaVersion) return null;
  final known = {for (final e in current) e.id};
  final incoming = [
    for (final e in _readEntries(archive.entries))
      if (known.add(e.id)) sanitizeForStorage(e),
  ];
  final indexed = [...current, ...incoming].indexed.toList()
    ..sort((a, b) {
      final byTime = a.$2.createdAt.compareTo(b.$2.createdAt);
      return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
    });
  final merged = [for (final (_, e) in indexed) e];
  return limitForStorage(
    entriesToKeep(merged, now, retention),
    profileId: profileId,
  );
}

/// App memory only: the conversation survives closing the assistant, not restarting the app. Follows the same
/// storage rules as the device adapter (REQ-015).
class MemoryConversationStore implements ConversationStore {
  MemoryConversationStore({this.profileId = 'memory'});

  final String profileId;
  var _entries = <StoredChatEntry>[];

  @override
  List<StoredChatEntry> get entries => List.unmodifiable(_entries);

  @override
  void add(StoredChatEntry entry) =>
      _entries = appendForStorage(_entries, entry, profileId: profileId);

  @override
  void update(StoredChatEntry entry) => _entries =
      replaceForStorage(_entries, entry, profileId: profileId) ?? _entries;

  @override
  void remove(String id) => _entries.removeWhere((e) => e.id == id);

  @override
  void removeMany(Iterable<String> ids) {
    final gone = ids.toSet();
    _entries.removeWhere((e) => gone.contains(e.id));
  }

  @override
  void clear() => _entries = [];

  @override
  bool purge(DateTime now, ChatRetention retention) {
    final kept = entriesToKeep(_entries, now, retention);
    if (kept.length == _entries.length) return false;
    _entries = kept;
    return true;
  }

  @override
  void purgeOtherProfiles() {}

  @override
  bool get hiddenNewerRecord => false;

  @override
  ChatArchive exportAll() => ChatArchive(
    schemaVersion: chatSchemaVersion,
    profileId: profileId,
    entries: [for (final e in _entries) e.toJson()],
  );

  @override
  bool importAll(
    ChatArchive archive, {
    required DateTime now,
    required ChatRetention retention,
  }) {
    final merged = importForStorage(
      _entries,
      archive,
      profileId: profileId,
      now: now,
      retention: retention,
    );
    if (merged == null) return false;
    _entries = merged;
    return true;
  }
}
