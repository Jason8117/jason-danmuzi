import '../follow_up.dart' show seoulOffset;
import '../routines/reminder_text.dart' show clockLabel, koreanWeekdayNames;

/// SPEC-SCHED-001 REQ-013: schedule times as Seoul wall time, whatever the device's time zone (+09:00, no DST).

DateTime _wall(DateTime time) => time.toUtc().add(seoulOffset);

DateTime _day(DateTime wall) => DateTime.utc(wall.year, wall.month, wall.day);

String _date(DateTime wall) =>
    '${wall.month}월 ${wall.day}일(${koreanWeekdayNames[wall.weekday - 1]})';

String _clock(DateTime wall) => clockLabel(wall.hour, wall.minute);

/// 0 for the same Seoul day, 1 for the next, anything else otherwise.
int _dayOffset(DateTime callAt, DateTime now) =>
    _day(_wall(callAt)).difference(_day(_wall(now))).inDays;

/// Short form for chat lines, cards, the tasks tab and notices: "오늘 오후 11:45", "내일 오전 10:00",
/// "12월 5일(토) 오후 3:30".
String scheduledLabel(DateTime callAt, {required DateTime now}) {
  final wall = _wall(callAt);
  return switch (_dayOffset(callAt, now)) {
    0 => '오늘 ${_clock(wall)}',
    1 => '내일 ${_clock(wall)}',
    _ => '${_date(wall)} ${_clock(wall)}',
  };
}

/// Long form for the confirm card's time row and the time sheet: "내일(12월 3일 목) 오전 10:00"; other days read
/// like [scheduledLabel].
String scheduledLongLabel(DateTime callAt, {required DateTime now}) {
  final wall = _wall(callAt);
  final date =
      '${wall.month}월 ${wall.day}일 ${koreanWeekdayNames[wall.weekday - 1]}';
  return switch (_dayOffset(callAt, now)) {
    0 => '오늘($date) ${_clock(wall)}',
    1 => '내일($date) ${_clock(wall)}',
    _ => scheduledLabel(callAt, now: now),
  };
}

/// SPEC-SCHED-001 REQ-018 (OD-5 (A)): a notice line only; scheduling is never blocked.
enum QuietHour {
  late('늦은 시각이에요. 상대가 불편할 수 있어요'),
  early('이른 시각이에요. 상대가 불편할 수 있어요');

  const QuietHour(this.line);
  final String line;
}

/// 22:00-24:00 is late, 00:00-07:00 early (Seoul); 07:00 and 21:59 are neither.
QuietHour? quietHourOf(DateTime callAt) {
  final hour = _wall(callAt).hour;
  if (hour >= 22) return QuietHour.late;
  if (hour < 7) return QuietHour.early;
  return null;
}

/// The UTC instant of a Seoul wall time.
DateTime seoulToUtc(int year, int month, int day, int hour, int minute) =>
    DateTime.utc(year, month, day, hour, minute).subtract(seoulOffset);

String _two(int n) => n.toString().padLeft(2, '0');

/// "2026-12-03T10:00:00+09:00": what the app sends as `callAt` (REQ-015).
String seoulIsoOf(DateTime time) {
  final w = _wall(time);
  return '${w.year}-${_two(w.month)}-${_two(w.day)}T${_two(w.hour)}:${_two(w.minute)}:${_two(w.second)}+09:00';
}

/// SPEC-SCHED-001 OD-4: the same window the server checks (1 minute to 30 days ahead, both ends included).
const scheduleMinLead = Duration(minutes: 1);
const scheduleHorizon = Duration(days: 30);

enum ScheduleRange {
  ok(null),
  tooSoon('1분 뒤부터 예약할 수 있어요'),
  tooFar('30일 안의 시각을 골라 주세요');

  const ScheduleRange(this.line);

  /// The notice under the time row; null when the time can be scheduled.
  final String? line;
}

ScheduleRange scheduleRangeOf(DateTime callAt, {required DateTime now}) {
  final lead = callAt.toUtc().difference(now.toUtc());
  if (lead < scheduleMinLead) return ScheduleRange.tooSoon;
  if (lead > scheduleHorizon) return ScheduleRange.tooFar;
  return ScheduleRange.ok;
}
