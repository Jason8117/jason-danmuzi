// SPEC-CHAT-005 M2 (owner principle 2026-12-01): chips are drawn from given entity spans only; no extraction.
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

ChatEntity span(
  int start,
  int end, [
  ChatEntityKind kind = ChatEntityKind.phone,
]) => ChatEntity(kind: kind, start: start, end: end, value: 'v$start');

void main() {
  group('chatEntitiesFor', () {
    const text = '070-4413-9566으로 오후 7시 반에';
    test('keeps valid spans in order', () {
      expect(
        chatEntitiesFor(text, [span(15, 22, ChatEntityKind.time), span(0, 13)]),
        [span(0, 13), span(15, 22, ChatEntityKind.time)],
      );
    });
    test('drops spans outside the text, empty ones and overlaps', () {
      expect(
        chatEntitiesFor(text, [
          span(0, 99),
          span(3, 3),
          span(0, 13),
          span(5, 15),
        ]),
        [span(0, 13)],
      );
    });
    test('never covers a masked card number', () {
      expect(chatEntitiesFor('카드 ••••로 결제', [span(3, 7)]), isEmpty);
    });
    test(
      'no spans, no chips',
      () => expect(chatEntitiesFor(text, const []), isEmpty),
    );
  });
}
