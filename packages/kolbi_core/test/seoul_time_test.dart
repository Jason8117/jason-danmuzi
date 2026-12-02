// SPEC-SCHED-001 AC-013 (labels), AC-018 (quiet hours), REQ-014 range: Seoul time whatever the device zone.
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

/// "now" = 2026-12-02 23:30 in Seoul (Wednesday).
final now = DateTime.utc(2026, 12, 2, 14, 30);

void main() {
  group('scheduledLabel / scheduledLongLabel (AC-013 table)', () {
    final rows = <(DateTime, DateTime, String, String, QuietHour?)>[
      (
        now,
        seoulToUtc(2026, 12, 2, 23, 45),
        '오늘 오후 11:45',
        '오늘(12월 2일 수) 오후 11:45',
        QuietHour.late,
      ),
      (
        now,
        seoulToUtc(2026, 12, 3, 0, 10),
        '내일 오전 12:10',
        '내일(12월 3일 목) 오전 12:10',
        QuietHour.early,
      ),
      (
        now,
        seoulToUtc(2026, 12, 3, 7, 0),
        '내일 오전 7:00',
        '내일(12월 3일 목) 오전 7:00',
        null,
      ),
      (
        now,
        seoulToUtc(2026, 12, 3, 6, 59),
        '내일 오전 6:59',
        '내일(12월 3일 목) 오전 6:59',
        QuietHour.early,
      ),
      (
        now,
        seoulToUtc(2026, 12, 3, 10, 0),
        '내일 오전 10:00',
        '내일(12월 3일 목) 오전 10:00',
        null,
      ),
      (
        now,
        seoulToUtc(2026, 12, 3, 21, 59),
        '내일 오후 9:59',
        '내일(12월 3일 목) 오후 9:59',
        null,
      ),
      (
        now,
        seoulToUtc(2026, 12, 5, 15, 30),
        '12월 5일(토) 오후 3:30',
        '12월 5일(토) 오후 3:30',
        null,
      ),
      (
        seoulToUtc(2026, 12, 31, 10, 0),
        seoulToUtc(2027, 1, 1, 9, 0),
        '내일 오전 9:00',
        '내일(1월 1일 금) 오전 9:00',
        null,
      ),
    ];
    for (final (at, callAt, short, long, quiet) in rows) {
      test('$callAt -> $short', () {
        expect(scheduledLabel(callAt, now: at), short);
        expect(scheduledLongLabel(callAt, now: at), long);
        expect(quietHourOf(callAt), quiet);
        // The same instant as a local DateTime gives the same text.
        expect(scheduledLabel(callAt.toLocal(), now: at.toLocal()), short);
        expect(scheduledLongLabel(callAt.toLocal(), now: at.toLocal()), long);
        expect(quietHourOf(callAt.toLocal()), quiet);
      });
    }

    test('22:00 is late, 07:00 is not; the lines read as designed', () {
      expect(quietHourOf(seoulToUtc(2026, 12, 2, 22, 0)), QuietHour.late);
      expect(quietHourOf(seoulToUtc(2026, 12, 2, 21, 59)), isNull);
      expect(QuietHour.late.line, '늦은 시각이에요. 상대가 불편할 수 있어요');
      expect(QuietHour.early.line, '이른 시각이에요. 상대가 불편할 수 있어요');
    });
  });

  group('seoulIsoOf and the schedule range (REQ-002, REQ-014)', () {
    test('writes the Seoul offset', () {
      expect(
        seoulIsoOf(seoulToUtc(2026, 12, 3, 10, 0)),
        '2026-12-03T10:00:00+09:00',
      );
      expect(
        seoulIsoOf(DateTime.utc(2026, 12, 31, 15, 30)),
        '2027-01-01T00:30:00+09:00',
      );
    });

    test('one minute to 30 days, both ends included', () {
      expect(
        scheduleRangeOf(now.add(const Duration(minutes: 1)), now: now),
        ScheduleRange.ok,
      );
      expect(
        scheduleRangeOf(now.add(const Duration(seconds: 30)), now: now),
        ScheduleRange.tooSoon,
      );
      expect(
        scheduleRangeOf(now.subtract(const Duration(hours: 1)), now: now),
        ScheduleRange.tooSoon,
      );
      expect(
        scheduleRangeOf(now.add(const Duration(days: 30)), now: now),
        ScheduleRange.ok,
      );
      expect(
        scheduleRangeOf(
          now.add(const Duration(days: 30, seconds: 1)),
          now: now,
        ),
        ScheduleRange.tooFar,
      );
      expect(ScheduleRange.tooSoon.line, '1분 뒤부터 예약할 수 있어요');
      expect(ScheduleRange.tooFar.line, '30일 안의 시각을 골라 주세요');
      expect(ScheduleRange.ok.line, isNull);
    });
  });
}
