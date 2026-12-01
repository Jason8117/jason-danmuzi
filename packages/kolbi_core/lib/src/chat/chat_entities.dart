import 'package:meta/meta.dart';

// SPEC-CHAT-005 REQ-018 (owner principle 2026-12-01): chips come from structured entity spans, never from an
// on-device guess over free text. Today the app passes spans only for values it already holds as fields (the
// task card's number); free-text spans will come from the server's AI extraction (SPEC-SRV-001).

enum ChatEntityKind { phone, time, amount }

/// One chip: [start, end) of the text it belongs to, and the [value] the chip acts on (a phone number to
/// call or copy, a time or an amount to copy).
@immutable
class ChatEntity {
  const ChatEntity({
    required this.kind,
    required this.start,
    required this.end,
    required this.value,
  });

  final ChatEntityKind kind;
  final int start;
  final int end;
  final String value;

  @override
  bool operator ==(Object other) =>
      other is ChatEntity &&
      other.kind == kind &&
      other.start == start &&
      other.end == end &&
      other.value == value;

  @override
  int get hashCode => Object.hash(kind, start, end, value);

  @override
  String toString() => 'ChatEntity(${kind.name}, $start, $end, $value)';
}

/// The spans of [entities] that can be drawn on [text]: inside it, not empty, not overlapping an earlier
/// one, and not covering a masked card number (`••••`); sorted by start.
List<ChatEntity> chatEntitiesFor(String text, Iterable<ChatEntity> entities) {
  final sorted = [
    for (final e in entities)
      if (e.start >= 0 && e.end <= text.length && e.start < e.end) e,
  ]..sort((a, b) => a.start.compareTo(b.start));
  final out = <ChatEntity>[];
  for (final e in sorted) {
    if (out.isNotEmpty && e.start < out.last.end) continue;
    if (text.substring(e.start, e.end).contains('•')) continue;
    out.add(e);
  }
  return out;
}
