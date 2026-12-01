// SPEC-SRV-001 AC-020: chips come only from the server's spans, for the exact text they were made for.
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

const time = ChatEntity(
  kind: ChatEntityKind.time,
  start: 0,
  end: 6,
  value: '2026-12-04T19:00:00+09:00',
);
const phone = ChatEntity(
  kind: ChatEntityKind.phone,
  start: 0,
  end: 11,
  value: '+8221110000',
);

CallTask task() => CallTask.fromJson({
  'id': 't-1',
  'version': 1,
  'targetName': '라 파스타',
  'phoneNumber': '+8221110000',
  'goal': '예약',
  'language': 'ko',
  'status': 'completed',
  'outcome': {
    'result': 'success',
    'summary': '금요일 7시 예약했어요.',
    'entities': [
      {
        'kind': 'time',
        'start': 0,
        'end': 6,
        'value': '2026-12-04T19:00:00+09:00',
      },
    ],
  },
  'transcript': [
    {
      'id': 'l1',
      'speaker': 'callee',
      'text': '02-111-0000으로 주세요',
      'at': '2026-12-01T05:00:00Z',
      'entities': [
        {'kind': 'phone', 'start': 0, 'end': 11, 'value': '+8221110000'},
      ],
    },
  ],
  'approvals': <Object>[],
  'createdAt': '2026-12-01T05:00:00Z',
  'updatedAt': '2026-12-01T05:00:00Z',
});

void main() {
  test(
    'returns the spans of the exact summary, transcript line or intake text',
    () {
      final tasks = [task()];
      expect(entitiesForText('금요일 7시 예약했어요.', tasks: tasks), [time]);
      expect(entitiesForText('02-111-0000으로 주세요', tasks: tasks), [phone]);
      expect(
        entitiesForText(
          '내일 오전 10시 엄마',
          tasks: tasks,
          intake: {
            '내일 오전 10시 엄마': const [
              ChatEntity(
                kind: ChatEntityKind.time,
                start: 0,
                end: 9,
                value: '2026-12-02T10:00:00+09:00',
              ),
            ],
          },
        ),
        hasLength(1),
      );
    },
  );

  test(
    'a changed text (masked or edited) or a text without spans gets none',
    () {
      final tasks = [task()];
      expect(entitiesForText('금요일 7시 예약했어요', tasks: tasks), isEmpty);
      expect(entitiesForText('아무 글', tasks: tasks), isEmpty);
      expect(entitiesForText('금요일 7시 예약했어요.', tasks: const []), isEmpty);
    },
  );
}
