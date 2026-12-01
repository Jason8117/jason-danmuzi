import '../chat/chat_entities.dart';

/// The server's entity spans (SPEC-SRV-001 REQ-018) as chips. Anything malformed is skipped; never throws.
List<ChatEntity> entitiesFromJson(Object? json) {
  if (json is! List) return const [];
  final out = <ChatEntity>[];
  for (final item in json) {
    if (item is! Map) continue;
    final kind = switch (item['kind']) {
      'phone' => ChatEntityKind.phone,
      'time' => ChatEntityKind.time,
      'amount' => ChatEntityKind.amount,
      _ => null,
    };
    final start = item['start'];
    final end = item['end'];
    final value = item['value'];
    if (kind == null || start is! int || end is! int || value is! String)
      continue;
    out.add(ChatEntity(kind: kind, start: start, end: end, value: value));
  }
  return List.unmodifiable(out);
}
