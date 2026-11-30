// SPEC-CHAT-005 M1: phone numbers, times and amounts in the conversation's text (design.md §6.2, AC-018).
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

/// `phone:070-4413-9566` and the like, in order.
List<String> found(String text) => [
  for (final t in chatTokensFor(text))
    '${t.kind.name}:${text.substring(t.start, t.end)}',
];

void main() {
  group('chatTokensFor (design.md §6.2, 13 rows)', () {
    final rows = <(int, String, List<String>)>[
      (1, '070-4413-9566으로 전화할게요', ['phone:070-4413-9566']),
      (2, '02-123-4567', ['phone:02-123-4567']),
      (3, '연락처 뒷자리(2936)까지는', []),
      (4, '1588-1234 고객센터', ['phone:1588-1234']),
      (5, '금요일 오후 7시 반에 2명', ['time:오후 7시 반']),
      (6, '19:30에 만나요', ['time:19:30']),
      (7, '3시간 기다렸어요', []),
      (8, '예약금 1만 원 결제가 필요합니다', ['amount:1만 원']),
      (9, '1~2만 원 정도예요', []),
      (10, '4111 1111 1111 1111', []),
      (11, '2026-11-30 오전 10시', ['time:오전 10시']),
      (
        12,
        '010-1234-5678, 02-987-6543',
        ['phone:010-1234-5678', 'phone:02-987-6543'],
      ),
      (13, '차량번호 222가7611', []),
    ];
    for (final (n, text, expected) in rows) {
      test('$n: $text', () => expect(found(text), expected));
    }
    test('a phone token keeps its digits; its text is what was shown', () {
      final t = chatTokensFor('070-4413-9566으로 전화할게요').single;
      expect(t.digits, '07044139566');
      expect(t.text, '070-4413-9566');
      expect(chatTokensFor('19:30').single.digits, isNull);
    });
  });

  group('chatTokensFor, more forms (design.md §6.1)', () {
    test('phones with spaces, dots and none', () {
      expect(found('070 4413 9566'), ['phone:070 4413 9566']);
      expect(found('010.1234.5678'), ['phone:010.1234.5678']);
      expect(found('01012345678'), ['phone:01012345678']);
    });
    test('times', () {
      expect(found('오후 2시 30분에'), ['time:오후 2시 30분']);
      expect(found('7시 반'), ['time:7시 반']);
      expect(found('12시간째'), isEmpty);
      expect(found('25:10'), isEmpty);
    });
    test('amounts', () {
      expect(found('35,000원이에요'), ['amount:35,000원']);
      expect(found('2만 5천 원'), ['amount:2만 5천 원']);
      expect(found('약 1만 원'), isEmpty);
      expect(found('인당 1만 원'), isEmpty);
    });
    test('a masked card number is no token', () {
      expect(found('카드 ••••로 결제'), isEmpty);
    });
    test('the empty text', () => expect(chatTokensFor(''), isEmpty));
  });
}
