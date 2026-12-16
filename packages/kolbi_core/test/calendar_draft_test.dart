// SPEC-INTG-001 REQ-016·025: the calendar event comes only from the server AI's outcome.appointment.
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

CallTask taskWith(
  Map<String, dynamic>? appointment, {
  String source = 'llm',
  String result = 'success',
  String summary = '12월 9일 오후 4시로 바꿨어요',
}) => CallTask.fromJson({
  'id': 'task-7',
  'version': 1,
  'targetName': '강남 미용실',
  'phoneNumber': '+8221234567',
  'goal': '커트 예약',
  'language': 'ko',
  'requesterName': '김민수',
  'status': 'completed',
  'transcript': <Object>[],
  'approvals': <Object>[],
  'outcome': {
    'result': result,
    'source': source,
    'summary': summary,
    'keyFacts': <String>[],
    'followUps': <String>[],
    'appointment': ?appointment,
  },
  'createdAt': '2026-12-02T01:00:00Z',
  'updatedAt': '2026-12-02T01:00:00Z',
});

void main() {
  test('title, start and the 60-minute default end come from the appointment, never the summary (AC-025)', () {
    final draft = calendarEventDraftFor(
      taskWith({'title': '강남 미용실 커트', 'startsAt': '2026-12-05T14:00:00+09:00'}),
    )!;
    expect(draft.title, '강남 미용실 커트');
    expect(draft.start, seoulToUtc(2026, 12, 5, 14, 0));
    expect(draft.end, seoulToUtc(2026, 12, 5, 15, 0));
    expect(draft.taskId, 'task-7');
    expect(draft.note, contains('AI 비서가 통화에서 확인한 내용으로 만든 일정이에요'));
  });

  test('blank title falls back to "<name> 일정"; an end time is kept', () {
    final draft = calendarEventDraftFor(
      taskWith({
        'title': ' ',
        'startsAt': '2026-12-05T14:00:00+09:00',
        'endsAt': '2026-12-05T14:30:00+09:00',
      }),
    )!;
    expect(draft.title, '강남 미용실 일정');
    expect(draft.end, seoulToUtc(2026, 12, 5, 14, 30));
  });

  test('null when the follow-up does not offer a calendar draft', () {
    expect(calendarEventDraftFor(taskWith(null)), isNull);
    expect(
      calendarEventDraftFor(
        taskWith({
          'startsAt': '2026-12-05T14:00:00+09:00',
        }, source: 'heuristic'),
      ),
      isNull,
    );
    expect(
      calendarEventDraftFor(
        taskWith({'startsAt': '2026-12-05T14:00:00+09:00'}, result: 'failed'),
      ),
      isNull,
    );
  });

  test('the .ics draft and the event draft agree (shared helper)', () {
    final task = taskWith({
      'title': '',
      'startsAt': '2026-12-05T14:00:00+09:00',
    });
    final ics = buildCalendarDraft(task, now: DateTime.utc(2026, 12, 2));
    final draft = calendarEventDraftFor(task)!;
    expect(ics, contains('SUMMARY:${draft.title}'));
    expect(ics, contains('DTEND:20261205T060000Z'));
  });

  test('time label for the preview (Seoul)', () {
    final draft = calendarEventDraftFor(
      taskWith({'title': 'a', 'startsAt': '2026-12-05T14:00:00+09:00'}),
    )!;
    expect(calendarDraftTimeLabel(draft), '12월 5일 (토) 오후 2:00 ~ 오후 3:00');
  });

  test(
    'time label names the end date when the event ends on another Seoul day',
    () {
      final stay = CalendarEventDraft(
        title: '제주 바다호텔 숙박',
        start: DateTime.parse('2026-12-20T15:00:00+09:00'),
        end: DateTime.parse('2026-12-22T11:00:00+09:00'),
        note: '',
      );
      expect(
        calendarDraftTimeLabel(stay),
        '12월 20일 (일) 오후 3:00 ~ 12월 22일 (화) 오전 11:00',
      );
    },
  );
}
