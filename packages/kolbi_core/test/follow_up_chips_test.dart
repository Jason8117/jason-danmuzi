// SPEC-CHAT-003 AC-013 (REQ-013): which follow-up chips a finished chat task card shows. The meaning comes
// from the server AI (`nextActions`); the app only checks run conditions (REQ-023).
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

import 'support/tasks.dart';

Map<String, dynamic> llmOutcome({
  String result = 'success',
  bool appointment = true,
  List<Map<String, Object?>>? nextActions,
  List<String> followUps = const [],
}) => {
  'result': result,
  'source': 'llm',
  'summary': '12월 5일 오후 3시로 예약했어요.',
  'keyFacts': <String>[],
  'followUps': followUps,
  if (appointment)
    'appointment': {
      'title': '강남치과 진료',
      'startsAt': '2026-12-05T15:00:00+09:00',
    },
  'nextActions': ?nextActions,
};

CallTask done(Map<String, dynamic> outcome, {String? targetKind}) => task(
  id: 'x',
  name: '강남치과',
  status: 'completed',
  outcome: outcome,
  targetKind: targetKind,
);

List<FollowUpKind> kinds(CallTask t) => [
  for (final c in followUpChipsFor(t)) c.kind,
];

void main() {
  group('reading nextActions', () {
    test('known kinds with labels, followUp and reminder', () {
      final o = CallOutcome.fromJson(
        llmOutcome(
          followUps: ['서류 챙기기', '확인 전화'],
          nextActions: [
            {
              'kind': 'call_again_changed',
              'label': '확인 전화 다시 걸기',
              'followUp': 1,
            },
            {
              'kind': 'set_reminder',
              'label': '매달 갱신 알림',
              'reminder': {
                'title': '보험 갱신 확인',
                'schedule': {
                  'freq': 'monthly',
                  'dayOfMonth': 25,
                  'time': '09:00',
                },
              },
            },
          ],
        ),
      );
      expect(o.nextActions, hasLength(2));
      final first = o.nextActions!.first;
      expect(first.kind, FollowUpKind.callAgainChanged);
      expect(first.label, '확인 전화 다시 걸기');
      expect(first.followUp, 1);
      final reminder = o.nextActions![1];
      expect(reminder.reminderTitle, '보험 갱신 확인');
      expect(reminder.reminderSchedule?.dayOfMonth, 25);
      expect(reminder.reminderSchedule?.freq, RoutineFreq.monthly);
    });

    test('an unknown kind such as send_sms is dropped', () {
      final o = CallOutcome.fromJson(
        llmOutcome(
          nextActions: [
            {'kind': 'send_sms', 'label': '문자 보내기'},
            {'kind': 'share_result', 'label': '결과 공유'},
          ],
        ),
      );
      expect(
        [for (final a in o.nextActions!) a.kind],
        [FollowUpKind.shareResult],
      );
    });

    test('no field: null (older servers, the rule interpreter)', () {
      expect(CallOutcome.fromJson(llmOutcome()).nextActions, isNull);
      expect(
        CallOutcome.fromJson(llmOutcome()..['nextActions'] = 'x').nextActions,
        isNull,
      );
    });

    test(
      'a broken schedule keeps the title only; a bad followUp is dropped',
      () {
        final o = CallOutcome.fromJson(
          llmOutcome(
            nextActions: [
              {
                'kind': 'set_reminder',
                'label': '알림',
                'followUp': 'one',
                'reminder': {
                  'title': '확인',
                  'schedule': {'freq': 'hourly', 'time': '09:00'},
                },
              },
            ],
          ),
        );
        final a = o.nextActions!.single;
        expect(a.reminderTitle, '확인');
        expect(a.reminderSchedule, isNull);
        expect(a.followUp, isNull);
      },
    );
  });

  group('followUpChipsFor', () {
    test('server order, first three that pass the conditions', () {
      final t = done(
        llmOutcome(
          nextActions: [
            {'kind': 'add_calendar', 'label': '12월 5일 캘린더에 넣기'},
            {'kind': 'share_result', 'label': '결과 공유'},
            {
              'kind': 'set_reminder',
              'label': '하루 전 알림',
              'reminder': {'title': '강남치과 예약 확인'},
            },
            {'kind': 'open_map', 'label': '지도'},
          ],
        ),
        targetKind: 'business',
      );
      expect(kinds(t), [
        FollowUpKind.addCalendar,
        FollowUpKind.shareResult,
        FollowUpKind.setReminder,
      ]);
      final chips = followUpChipsFor(t);
      expect(chips.first.label, '12월 5일 캘린더에 넣기');
      expect(chips[2].reminder?.title, '강남치과 예약 확인');
    });

    test('add_calendar without an appointment: none', () {
      final t = done(
        llmOutcome(
          appointment: false,
          nextActions: [
            {'kind': 'add_calendar', 'label': '캘린더'},
          ],
        ),
      );
      expect(kinds(t), isEmpty);
    });

    test('open_map for a person: none', () {
      final t = done(
        llmOutcome(
          nextActions: [
            {'kind': 'open_map', 'label': '지도'},
          ],
        ),
        targetKind: 'person',
      );
      expect(kinds(t), isEmpty);
    });

    test('open_map for an unknown or business callee: shown', () {
      final actions = [
        {'kind': 'open_map', 'label': '지도에서 보기'},
      ];
      expect(kinds(done(llmOutcome(nextActions: actions))), [
        FollowUpKind.openMap,
      ]);
      expect(
        kinds(done(llmOutcome(nextActions: actions), targetKind: 'business')),
        [FollowUpKind.openMap],
      );
    });

    test('no nextActions: structural fallback', () {
      expect(kinds(done(llmOutcome())), [
        FollowUpKind.addCalendar,
        FollowUpKind.shareResult,
      ]);
      expect(kinds(done(llmOutcome(appointment: false))), [
        FollowUpKind.shareResult,
      ]);
      expect(
        kinds(task(id: 'n', status: 'completed', transcript: false)),
        isEmpty,
      );
    });

    test('a failed result: no share and no calendar on either path', () {
      expect(
        kinds(
          done(
            llmOutcome(
              result: 'failed',
              nextActions: [
                {'kind': 'share_result', 'label': '공유'},
              ],
            ),
          ),
        ),
        isEmpty,
      );
      expect(kinds(done(llmOutcome(result: 'failed'))), isEmpty);
    });

    // Sync audit 1 N2: a newer server sending only kinds this app does not know falls back to the structure.
    test('only unknown kinds from the server: the structural fallback', () {
      final t = done(
        llmOutcome(
          nextActions: [
            {'kind': 'send_sms', 'label': '문자 보내기'},
          ],
        ),
      );
      expect(kinds(t), [FollowUpKind.addCalendar, FollowUpKind.shareResult]);
    });

    test('call_again never becomes a chip (the row-end [다시 걸기])', () {
      final t = done(
        llmOutcome(
          nextActions: [
            {'kind': 'call_again', 'label': '다시 걸기'},
            {'kind': 'call_again_changed', 'label': '조건 바꿔 다시'},
          ],
        ),
      );
      expect(kinds(t), [FollowUpKind.callAgainChanged]);
    });

    test('set_reminder without a title: none', () {
      final t = done(
        llmOutcome(
          nextActions: [
            {'kind': 'set_reminder', 'label': '알림'},
          ],
        ),
      );
      expect(kinds(t), isEmpty);
    });

    test('not finished: none', () {
      expect(kinds(task(id: 'live', outcome: llmOutcome())), isEmpty);
    });

    test('the fixed label when the server sent none', () {
      final chips = followUpChipsFor(done(llmOutcome()));
      expect(chips.map((c) => c.label), ['캘린더에 넣기', '결과 공유']);
    });

    test('the followUp index of each chip stays with it', () {
      final t = done(
        llmOutcome(
          followUps: ['서류 챙기기', '예약 하루 전 확인 전화'],
          nextActions: [
            {
              'kind': 'call_again_changed',
              'label': '확인 전화 다시 걸기',
              'followUp': 1,
            },
          ],
        ),
      );
      expect(followUpChipsFor(t).single.followUp, 1);
    });
  });
}
