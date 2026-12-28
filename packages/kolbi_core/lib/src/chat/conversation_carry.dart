import 'package:meta/meta.dart';

import 'chat_entries.dart';
import 'chat_retention.dart' show maskForStorage;

// SPEC-MEM-001 design.md §2.3 (OD-2 (A)): the intake model's one-line note on the ongoing topic, kept on the phone
// under `chatCarry.<owner>` and sent with the next sentence. It lives only as long as the sentence that made it.

/// The carry line's limit (OD-2 (A)).
const carryChars = 200;

@immutable
class ConversationCarry {
  const ConversationCarry._(this.text, this.sourceEntryId, this.updatedAt);

  /// The stored copy of [text] (masked for storage, cut to [carryChars]); null for a blank line.
  static ConversationCarry? of(
    String text, {
    required String sourceEntryId,
    required DateTime updatedAt,
  }) {
    final line = clean(text);
    return line == null
        ? null
        : ConversationCarry._(line, sourceEntryId, updatedAt.toUtc());
  }

  /// [text] masked for storage and cut to [carryChars]; null when nothing is left.
  static String? clean(String text) {
    final runes = maskForStorage(text.trim()).runes.toList();
    final line = String.fromCharCodes(runes.take(carryChars)).trim();
    return line.isEmpty ? null : line;
  }

  /// Null for anything that is not a stored carry.
  static ConversationCarry? fromJson(Object? json) {
    if (json is! Map) return null;
    final text = json['text'];
    final source = json['sourceEntryId'];
    final at = json['updatedAt'] is String
        ? DateTime.tryParse(json['updatedAt'] as String)
        : null;
    if (text is! String || source is! String || at == null) return null;
    return of(text, sourceEntryId: source, updatedAt: at);
  }

  final String text;

  /// The [UserSaid] entry whose intake answer wrote this line.
  final String sourceEntryId;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => {
    'text': text,
    'sourceEntryId': sourceEntryId,
    'updatedAt': updatedAt.toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      other is ConversationCarry &&
      other.text == text &&
      other.sourceEntryId == sourceEntryId &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(text, sourceEntryId, updatedAt);
}

// @MX:NOTE: [AUTO] REQ-007: the carry is never wired to each delete path (all, some, retention, other profile);
// it is dropped here, right before sending, once its source sentence is gone from the record.
// @MX:SPEC: SPEC-MEM-001 REQ-007
/// [carry] when the sentence it came from is still in [entries]; null otherwise (the caller then deletes it).
ConversationCarry? carryToSend(
  ConversationCarry? carry,
  List<ChatEntry> entries,
) {
  if (carry == null) return null;
  for (final entry in entries) {
    if (entry.id == carry.sourceEntryId) return carry;
  }
  return null;
}
