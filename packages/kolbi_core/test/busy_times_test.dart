// SPEC-INTG-001 AC-017 (overlap, dedupe), AC-018 (busy ranges, request body): pure time arithmetic, Seoul fixed.
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

/// "now" = 2026-12-02 10:00 Seoul (Wednesday).
final now = seoulToUtc(2026, 12, 2, 10, 0);

CalendarEventView ev(
  int day,
  int h1,
  int m1,
  int h2,
  int m2, [
  String title = 'x',
]) => CalendarEventView(
  start: seoulToUtc(2026, 12, day, h1, m1),
  end: seoulToUtc(2026, 12, day, h2, m2),
  title: title,
);

void main() {
  group('CalendarEventView.allDay (REQ-017 N1: Seoul date 00:00~24:00)', () {
    test('one day, whatever the source zone', () {
      final e = CalendarEventView.allDay(
        year: 2026,
        month: 12,
        day: 5,
        title: '휴가',
      );
      expect(e.start, seoulToUtc(2026, 12, 5, 0, 0));
      expect(e.end, seoulToUtc(2026, 12, 6, 0, 0));
      expect(e.allDay, isTrue);
    });
    test('several days', () {
      final e = CalendarEventView.allDay(
        year: 2026,
        month: 12,
        day: 30,
        days: 3,
        title: '여행',
      );
      expect(e.end, seoulToUtc(2027, 1, 2, 0, 0));
    });
  });

  group('busyRangesFor (REQ-018)', () {
    test('merges overlapping and touching events, sorted, start/end only', () {
      final ranges = busyRangesFor([
        ev(5, 14, 0, 15, 0),
        ev(5, 13, 0, 14, 0), // touches
        ev(5, 14, 30, 16, 0), // overlaps
        ev(6, 9, 0, 10, 0),
      ], callTime: now);
      expect(ranges, [
        TimeRange(
          start: seoulToUtc(2026, 12, 5, 13, 0),
          end: seoulToUtc(2026, 12, 5, 16, 0),
        ),
        TimeRange(
          start: seoulToUtc(2026, 12, 6, 9, 0),
          end: seoulToUtc(2026, 12, 6, 10, 0),
        ),
      ]);
    });

    test(
      'an event in progress is cut to the call time; ended ones are dropped',
      () {
        final ranges = busyRangesFor([
          ev(2, 9, 0, 11, 0),
          ev(2, 8, 0, 9, 0),
        ], callTime: now);
        expect(ranges, [
          TimeRange(start: now, end: seoulToUtc(2026, 12, 2, 11, 0)),
        ]);
      },
    );

    test('window is callTime + 14 days (events starting at or after the end are left out)', () {
      final ranges = busyRangesFor([
        ev(16, 9, 0, 10, 0), // 2026-12-16 09:00 < 12-16 10:00 → in
        ev(16, 10, 0, 11, 0), // starts exactly at the end → out
        ev(20, 9, 0, 10, 0),
      ], callTime: now);
      expect(ranges, hasLength(1));
    });

    test('a scheduled call uses callAt as the window start', () {
      final callAt = now.add(const Duration(days: 20));
      final ranges = busyRangesFor([
        CalendarEventView(
          start: now.add(const Duration(days: 3)),
          end: now.add(const Duration(days: 3, hours: 1)),
          title: 'a',
        ),
        CalendarEventView(
          start: callAt.add(const Duration(days: 2)),
          end: callAt.add(const Duration(days: 2, hours: 1)),
          title: 'b',
        ),
      ], callTime: callAt);
      expect(ranges.single.start, callAt.add(const Duration(days: 2)));
    });

    test('at most 30, from the front', () {
      final events = [
        for (var i = 0; i < 40; i++)
          CalendarEventView(
            start: now.add(Duration(hours: 2 * i + 1)),
            end: now.add(Duration(hours: 2 * i + 2)),
            title: '$i',
          ),
      ];
      final ranges = busyRangesFor(events, callTime: now);
      expect(ranges, hasLength(30));
      expect(ranges.first.start, now.add(const Duration(hours: 1)));
    });

    test('ranges longer than 24 hours are split (server limit, REQ-019)', () {
      final ranges = busyRangesFor([
        CalendarEventView.allDay(
          year: 2026,
          month: 12,
          day: 5,
          days: 3,
          title: '여행',
        ),
      ], callTime: now);
      expect(ranges, [
        TimeRange(
          start: seoulToUtc(2026, 12, 5, 0, 0),
          end: seoulToUtc(2026, 12, 6, 0, 0),
        ),
        TimeRange(
          start: seoulToUtc(2026, 12, 6, 0, 0),
          end: seoulToUtc(2026, 12, 7, 0, 0),
        ),
        TimeRange(
          start: seoulToUtc(2026, 12, 7, 0, 0),
          end: seoulToUtc(2026, 12, 8, 0, 0),
        ),
      ]);
      for (final r in ranges) {
        expect(
          r.end.difference(r.start),
          lessThanOrEqualTo(const Duration(hours: 24)),
        );
      }
    });

    test('empty events or zero-length events give nothing', () {
      expect(busyRangesFor(const [], callTime: now), isEmpty);
      expect(busyRangesFor([ev(5, 9, 0, 9, 0)], callTime: now), isEmpty);
    });

    test('toJson is UTC ISO with no milliseconds and only start/end', () {
      final r = TimeRange(
        start: seoulToUtc(2026, 12, 5, 14, 0),
        end: seoulToUtc(2026, 12, 5, 15, 0),
      );
      expect(r.toJson(), {
        'start': '2026-12-05T05:00:00Z',
        'end': '2026-12-05T06:00:00Z',
      });
    });
  });

  group('dedupeEvents / overlapping (REQ-017)', () {
    final appointment = TimeRange(
      start: seoulToUtc(2026, 12, 5, 14, 0),
      end: seoulToUtc(2026, 12, 5, 15, 0),
    );

    test(
      'AC-017 table: only the overlapping ones, touching is not overlap',
      () {
        final hits = overlapping([
          ev(5, 13, 30, 14, 30, '팀 회의'),
          ev(5, 12, 0, 13, 0, '점심'),
          CalendarEventView.allDay(year: 2026, month: 12, day: 5, title: '휴가'),
          ev(5, 15, 0, 16, 0, '저녁'),
        ], appointment);
        expect(hits.map((e) => e.title), ['휴가', '팀 회의']);
      },
    );

    test('at most three', () {
      final five = [
        for (var i = 0; i < 5; i++) ev(5, 14, i, 14, i + 30, 'e$i'),
      ];
      expect(overlapping(five, appointment), hasLength(3));
    });

    test('same start/end minute and trimmed title are one; device UTC-midnight all-day and Google date match', () {
      final device = [
        ev(5, 13, 30, 14, 30, '팀 회의'),
        CalendarEventView.allDay(year: 2026, month: 12, day: 5, title: '휴가'),
      ];
      final google = [
        CalendarEventView(
          start: seoulToUtc(
            2026,
            12,
            5,
            13,
            30,
          ).add(const Duration(seconds: 20)),
          end: seoulToUtc(2026, 12, 5, 14, 30),
          title: ' 팀 회의 ',
        ),
        CalendarEventView.allDay(year: 2026, month: 12, day: 5, title: '휴가'),
      ];
      expect(dedupeEvents([...device, ...google]), hasLength(2));
      expect(overlapping([...device, ...google], appointment), hasLength(2));
    });

    test('different titles at the same time stay apart', () {
      expect(
        dedupeEvents([ev(5, 9, 0, 10, 0, 'a'), ev(5, 9, 0, 10, 0, 'b')]),
        hasLength(2),
      );
    });
  });

  group('NewCallRequest.busyTimes (REQ-018 S1)', () {
    const base = NewCallRequest(
      targetName: '강남 미용실',
      phoneNumber: '+8221234567',
      goal: '커트 예약',
      language: CallLanguage.ko,
      requesterName: '김민수',
    );
    final ranges = [
      TimeRange(
        start: seoulToUtc(2026, 12, 5, 14, 0),
        end: seoulToUtc(2026, 12, 5, 15, 0),
      ),
    ];

    test('null or empty: no key', () {
      expect(base.toJson().containsKey('busyTimes'), isFalse);
      expect(
        base.withBusyTimes(const []).toJson().containsKey('busyTimes'),
        isFalse,
      );
    });

    test('withBusyTimes puts start/end pairs in the body; withIdempotencyKey copies them', () {
      final keyed = base.withBusyTimes(ranges).withIdempotencyKey('k1');
      expect(keyed.idempotencyKey, 'k1');
      expect(keyed.busyTimes, ranges);
      expect(keyed.toJson()['busyTimes'], [
        {'start': '2026-12-05T05:00:00Z', 'end': '2026-12-05T06:00:00Z'},
      ]);
      expect(
        keyed.withBusyTimes(null).toJson().containsKey('busyTimes'),
        isFalse,
      );
      expect(keyed.withBusyTimes(null).idempotencyKey, 'k1');
    });
  });

  // Sync audit 1 N3: a range shorter than a second after the seconds are cut would read start == end on the server.
  test(
    'a range that collapses when cut to seconds is not sent (audit 1 N3)',
    () {
      final at = DateTime.utc(2026, 12, 2, 1, 0, 0, 200);
      expect(
        busyRangesFor([
          CalendarEventView(
            start: at.subtract(const Duration(hours: 1)),
            end: at.add(const Duration(milliseconds: 500)),
            title: 'x',
          ),
        ], callTime: at),
        isEmpty,
      );
    },
  );

  // Sync audit 1 S1: [다시 걸기] keeps who the callee is.
  test('PlanDraft.fromTask keeps targetKind (audit 1 S1)', () {
    final person = CallTask.fromJson({
      'id': 't',
      'version': 1,
      'targetName': '엄마',
      'phoneNumber': '+821033334444',
      'goal': '모닝콜',
      'language': 'ko',
      'requesterName': '김민수',
      'status': 'completed',
      'targetKind': 'person',
      'transcript': <Object>[],
      'approvals': <Object>[],
      'createdAt': '2026-12-02T01:00:00Z',
      'updatedAt': '2026-12-02T01:00:00Z',
    });
    expect(PlanDraft.fromTask(person).targetKind, TargetKind.person);
  });

  // Sync audit 1 N1: each consent sheet has its own sentence version.
  test('consent versions per connection (audit 1 N1)', () {
    expect(
      consentVersionFor(ConnectionId.deviceCalendar),
      calendarConsentVersion,
    );
    expect(
      consentVersionFor(ConnectionId.googleCalendar),
      calendarConsentVersion,
    );
    expect(
      consentVersionFor(ConnectionId.deviceContacts),
      contactsConsentVersion,
    );
    expect(consentVersionFor(ConnectionId.location), locationConsentVersion);
  });
}
