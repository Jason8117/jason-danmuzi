// SPEC-CHAT-005 M1: the display items of the conversation (design.md §3.4, AC-005, AC-006) and the task card
// model (design.md §4.1, AC-011, AC-014, AC-016).
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

/// [hms] is a Seoul time on 2026-11-30 ("14:23:40"); [day] moves it to another Seoul day.
DateTime seoul(String hms, {int day = 30}) {
  final p = hms.split(':').map(int.parse).toList();
  return DateTime.utc(
    2026,
    11,
    day,
    p[0],
    p[1],
    p.length > 2 ? p[2] : 0,
  ).subtract(const Duration(hours: 9));
}

var _n = 0;
UserSaid user(DateTime at) =>
    UserSaid(id: 'u${_n++}', createdAt: at, text: '말', spoken: false);
AssistantSaid bot(DateTime at) =>
    AssistantSaid(id: 'a${_n++}', createdAt: at, text: '답');
ChatTaskStatus card(DateTime at, String name) => ChatTaskStatus(
  id: 'k${_n++}',
  createdAt: at,
  taskId: 'task-$_n',
  targetName: name,
);
Summary started(DateTime at, String name) =>
    Summary.started(id: 's${_n++}', createdAt: at, targetName: name);

/// A compact form of the items: `user:first+time`, `day:30`, `time:오전 11:30`, `card`.
List<String> shape(List<ChatThreadItem> items) => [
  for (final item in items)
    switch (item) {
      ChatDayItem(:final day) => 'day:${day.day}',
      ChatTimeDivider(:final label) => 'time:$label',
      ChatEntryItem(:final entry, :final group, :final showTime) =>
        '${switch (entry) {
          UserSaid() => 'user',
          AssistantSaid() => 'bot',
          Summary(template: SummaryKind.started) => 'started',
          Summary() => 'summary',
          ChatTaskStatus() => 'card',
          UserAttachment() => 'attachment',
          ChatRoutine() => 'routine',
          LookupAnswer() => 'answer',
          AttachmentReading() => 'reading',
          // SPEC-AGENT-001: the stored run line (sealed class grew).
          ChatRun() => 'run',
          // SPEC-INTG-002: the stored mail result card (sealed class grew).
          MailLookupResult() => 'mail',
          // SPEC-MEM-001: the stored memory line (sealed class grew).
          MemoryNote() => 'memory',
        }}:${group.name}${showTime ? '+time' : ''}',
    },
];

CallTask callTask({
  String status = 'in_progress',
  String? connectedAt,
  String? endedAt,
  Map<String, dynamic>? outcome,
}) => CallTask.fromJson({
  'id': 'task-1',
  'version': 1,
  'targetName': '라 파스타',
  'phoneNumber': '+8221234567',
  'goal': '금요일 저녁 7시 2명 예약',
  'language': 'ko',
  'requesterName': '김민수',
  'status': status,
  'transcript': <Object>[],
  'approvals': <Object>[],
  'outcome': ?outcome,
  'connectedAt': ?connectedAt,
  'endedAt': ?endedAt,
  'createdAt': '2026-11-30T05:00:00Z',
  'updatedAt': '2026-11-30T05:00:00Z',
});

Map<String, dynamic> outcome(String result, [String summary = '']) => {
  'result': result,
  'summary': summary,
  'keyFacts': <String>[],
  'followUps': <String>[],
};

void main() {
  group('chatThreadItems (design.md §3.4 table, AC-005, AC-006)', () {
    test(
      '1: two user lines 40 seconds apart are one group, time on the second',
      () {
        expect(
          shape(
            chatThreadItems([user(seoul('14:23:00')), user(seoul('14:23:40'))]),
          ),
          ['day:30', 'user:first', 'user:last+time'],
        );
      },
    );
    test('2: 61 seconds apart are two groups', () {
      expect(
        shape(
          chatThreadItems([user(seoul('14:23:00')), user(seoul('14:24:01'))]),
        ),
        ['day:30', 'user:alone+time', 'user:alone+time'],
      );
    });
    test('3: different sides are both alone', () {
      expect(
        shape(chatThreadItems([user(seoul('14:23')), bot(seoul('14:23'))])),
        ['day:30', 'user:alone+time', 'bot:alone+time'],
      );
    });
    test('4: a centre summary breaks the group', () {
      final items = chatThreadItems([
        bot(seoul('14:23')),
        Summary(
          id: 'x',
          createdAt: seoul('14:23'),
          kind: SummaryKind.cancelled,
        ),
        bot(seoul('14:23')),
      ]);
      expect(shape(items), [
        'day:30',
        'bot:alone+time',
        'summary:alone',
        'bot:alone+time',
      ]);
      expect((items[2] as ChatEntryItem).side, ChatSide.center);
    });
    test('5: the started summary moves above its card', () {
      expect(
        shape(
          chatThreadItems([
            card(seoul('14:23:00'), '라 파스타'),
            started(seoul('14:23:00'), '라 파스타'),
          ]),
        ),
        ['day:30', 'started:alone+time', 'card:alone'],
      );
    });
    test('6: a started summary of another place keeps its order', () {
      expect(
        shape(
          chatThreadItems([
            card(seoul('14:23'), '라 파스타'),
            started(seoul('14:23'), '파스타 하우스'),
          ]),
        ),
        ['day:30', 'card:alone', 'started:alone+time'],
      );
    });
    test('7: an hour apart on one day puts a time divider between', () {
      expect(
        shape(chatThreadItems([bot(seoul('10:00')), bot(seoul('11:30'))])),
        ['day:30', 'bot:alone+time', 'time:오전 11:30', 'bot:alone+time'],
      );
    });
    test('8: across midnight only the day header', () {
      expect(
        shape(
          chatThreadItems([bot(seoul('23:59', day: 29)), bot(seoul('00:01'))]),
        ),
        ['day:29', 'bot:alone+time', 'day:30', 'bot:alone+time'],
      );
    });
    test('9: no entries, no items', () {
      expect(chatThreadItems(const []), isEmpty);
    });
    test('the started summary still comes after its card once the gap passes 10 seconds', () {
      expect(
        shape(
          chatThreadItems([
            card(seoul('14:23:00'), '라 파스타'),
            started(seoul('14:23:11'), '라 파스타'),
          ]),
        ),
        ['day:30', 'card:alone', 'started:alone+time'],
      );
    });
    test('three lines in a row: first, middle, last', () {
      expect(
        shape(
          chatThreadItems([
            bot(seoul('14:23:00')),
            bot(seoul('14:23:10')),
            bot(seoul('14:23:20')),
          ]),
        ),
        ['day:30', 'bot:first', 'bot:middle', 'bot:last+time'],
      );
    });
  });

  group('chatClockLabel', () {
    test('Seoul time, 오전/오후 h:mm', () {
      expect(chatClockLabel(seoul('14:23')), '오후 2:23');
      expect(chatClockLabel(seoul('00:05')), '오전 12:05');
      expect(chatClockLabel(seoul('12:00')), '오후 12:00');
      expect(chatClockLabel(seoul('09:07')), '오전 9:07');
    });
  });

  group('chatTaskCardOf (design.md §4.1, AC-011, AC-014, AC-016)', () {
    final now = DateTime.utc(2026, 11, 30, 5, 10);
    String ago(int seconds) =>
        now.subtract(Duration(seconds: seconds)).toIso8601String();

    test('phases', () {
      for (final (status, phase) in [
        ('planning', ChatTaskPhase.preparing),
        ('awaiting_approval', ChatTaskPhase.preparing),
        ('dialing', ChatTaskPhase.live),
        ('ringing', ChatTaskPhase.live),
        ('in_progress', ChatTaskPhase.live),
        ('summarizing', ChatTaskPhase.wrapping),
        ('completed', ChatTaskPhase.ended),
        ('failed', ChatTaskPhase.ended),
        ('canceled', ChatTaskPhase.ended),
      ]) {
        final model = chatTaskCardOf(callTask(status: status), now);
        expect(model.phase, phase, reason: status);
        expect(model.canRedial, phase == ChatTaskPhase.ended, reason: status);
      }
    });
    test('title and the shown number', () {
      final model = chatTaskCardOf(callTask(), now);
      expect(model.title, '라 파스타 통화');
      expect(model.subtitle, '02-123-4567');
    });
    test('elapsed while live: m:ss, 0 when the clock is early, none without connectedAt', () {
      expect(
        chatTaskCardOf(callTask(connectedAt: ago(106)), now).elapsed,
        '1:46',
      );
      expect(
        chatTaskCardOf(callTask(connectedAt: ago(-30)), now).elapsed,
        '0:00',
      );
      expect(
        chatTaskCardOf(callTask(connectedAt: ago(3725)), now).elapsed,
        '62:05',
      );
      expect(chatTaskCardOf(callTask(), now).elapsed, isNull);
      expect(
        chatTaskCardOf(
          callTask(status: 'completed', connectedAt: ago(106)),
          now,
        ).elapsed,
        isNull,
      );
    });
    test('call duration once wrapping or ended', () {
      String? duration(String status, int seconds, {bool ended = true}) =>
          chatTaskCardOf(
            callTask(
              status: status,
              connectedAt: ago(seconds + 10),
              endedAt: ended ? ago(10) : null,
            ),
            now,
          ).duration;
      expect(duration('completed', 106), '통화 1분 46초');
      expect(duration('summarizing', 42), '통화 42초');
      expect(duration('completed', 106, ended: false), isNull);
      expect(duration('in_progress', 106), isNull);
    });
    test('result label, tone and sentence', () {
      final cases = [
        ('success', '목표 달성', ChatResultTone.positive),
        ('partial', '일부 달성', ChatResultTone.neutral),
        ('failed', '달성 못 함', ChatResultTone.critical),
        ('unverified', '결과 미확인', ChatResultTone.neutral),
      ];
      for (final (result, label, tone) in cases) {
        final model = chatTaskCardOf(
          callTask(status: 'completed', outcome: outcome(result, '예약했어요')),
          now,
        );
        expect(model.resultLabel, label);
        expect(model.resultTone, tone);
        expect(model.resultText, '예약했어요');
      }
      final failed = chatTaskCardOf(callTask(status: 'failed'), now);
      expect(failed.resultLabel, isNull);
      expect(failed.resultText, '라 파스타 통화를 마치지 못했어요. [다시 걸기]로 다시 해 볼 수 있어요');
      expect(
        chatTaskCardOf(callTask(status: 'canceled'), now).resultText,
        isNull,
      );
      expect(
        chatTaskCardOf(
          callTask(status: 'completed', outcome: outcome('success')),
          now,
        ).resultText,
        isNull,
      );
    });
  });

  // SPEC-SRV-001 AC-023: the reason line under a failed task's result label.
  group('failure reason line (SRV-001 AC-023)', () {
    CallTask failed(String status, Object? code) => CallTask.fromJson({
      'id': 'task-2',
      'version': 1,
      'targetName': '라 파스타',
      'phoneNumber': '+8221234567',
      'goal': '예약',
      'language': 'ko',
      'status': status,
      'transcript': <Object>[],
      'approvals': <Object>[],
      'failureCode': ?code,
      'outcome': {'result': 'failed', 'summary': '상대방과 연결되지 않았습니다.'},
      'createdAt': '2026-11-30T05:00:00Z',
      'updatedAt': '2026-11-30T05:00:00Z',
    });

    test('each known code has its sentence; unknown codes read as one', () {
      final now = DateTime.utc(2026, 11, 30, 6);
      const cases = {
        'busy': '상대가 통화 중이었어요',
        'no_answer': '상대가 전화를 받지 않았어요',
        'rejected': '상대가 전화를 거절했어요',
        'dial_failed': '전화를 걸지 못했어요',
        'media_failed': '통화 음성이 연결되지 않았어요',
        'ai_failed': '음성 AI 문제로 통화를 마쳤어요',
        'no_conversation': '상대가 받았지만 대화가 이어지지 않았어요',
        'interrupted': '서버가 다시 시작되어 통화가 멈췄어요',
        'weird': '전화를 마치지 못했어요',
      };
      for (final MapEntry(:key, :value) in cases.entries) {
        final card = chatTaskCardOf(failed('failed', key), now);
        expect(card.reasonText, value, reason: key);
        expect(card.resultText, '상대방과 연결되지 않았습니다.');
      }
      expect(chatTaskCardOf(failed('failed', null), now).reasonText, isNull);
      expect(failureReasonText(null), isNull);
      // The line belongs to failed tasks only.
      expect(
        chatTaskCardOf(failed('completed', 'busy'), now).reasonText,
        isNull,
      );
    });
  });
}
