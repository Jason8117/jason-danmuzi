import 'package:meta/meta.dart';

import '../models/routine_models.dart';

/// What the lock screen shows for a reminder (SPEC-ROUTINE-001 design.md D6, OD-8).
@immutable
class ReminderText {
  const ReminderText({required this.title, required this.body});

  final String title;
  final String body;

  @override
  bool operator ==(Object other) =>
      other is ReminderText && other.title == title && other.body == body;

  @override
  int get hashCode => Object.hash(title, body);

  @override
  String toString() => 'ReminderText($title / $body)';
}

const reminderBody = '눌러서 바로 열고, 처리는 직접 해 주세요.';
const _fallbackTitle = '반복 알림';

// A digit is ASCII or full-width (０-９); a chain may be split by "-", ".", ",", a space or a full-width hyphen
// (sync audit 1 S2).
const _digits = r'0-9\uFF10-\uFF19';
const _d = '[$_digits]';
final _amounts = [
  RegExp('$_d[$_digits,.]*\\s*(천|만|억)?\\s*원'),
  RegExp('₩\\s*$_d[$_digits,]*'),
  // "5만", "3천", "1억" without 원 are amounts too ("5만 3천원 결제").
  RegExp('$_d[$_digits,.]*\\s*(천|만|억)'),
];
final _digitChain = RegExp('\\+?$_d(?:[-.,\\uFF0D ]?$_d)*');
final _digit = RegExp(_d);
final _spaces = RegExp(r'\s+');

/// The routine title with amounts and digit chains of four or more digits removed (a leading "+" goes too).
/// Short numbers such as "9시" or "3일" stay. Repeats until stable, since a removal can join two neighbours.
String _masked(String title) {
  var text = title;
  while (true) {
    var next = text;
    for (final amount in _amounts) {
      next = next.replaceAll(amount, ' ');
    }
    next = next.replaceAllMapped(
      _digitChain,
      (m) => _digit.allMatches(m[0]!).length >= 4 ? ' ' : m[0]!,
    );
    next = next.replaceAll(_spaces, ' ').trim();
    if (next == text) return text;
    text = next;
  }
}

// @MX:NOTE: [AUTO] OD-8: the lock screen shows only the masked title and a fixed sentence — never the open url,
// a number, an amount or anything from a call (04 §13.3).
/// [text] with amounts and digit chains removed, for anything shown on the lock screen (OD-8; SPEC-SCHED-001).
String maskedForLockScreen(String text) => _masked(text);

/// The notification title and body for a routine titled [routineTitle].
ReminderText reminderTextFor(String routineTitle) {
  final masked = _masked(routineTitle);
  return ReminderText(
    title: '${masked.isEmpty ? _fallbackTitle : masked} 시간이에요',
    body: reminderBody,
  );
}

/// Monday first, indexed by `DateTime.weekday - 1`; shared with the schedule labels (SPEC-SCHED-001).
const koreanWeekdayNames = ['월', '화', '수', '목', '금', '토', '일'];

/// "오전 9:00", "오후 12:30", "오전 12:00" (design.md D6.1).
String clockLabel(int hour, int minute) {
  final mm = minute.toString().padLeft(2, '0');
  final half = hour < 12 ? '오전' : '오후';
  final h = hour % 12 == 0 ? 12 : hour % 12;
  return '$half $h:$mm';
}

/// The schedule as cards, the detail screen and their semantics labels read it (design.md D6.1).
String scheduleLabel(RoutineSchedule schedule) {
  final time = clockLabel(schedule.hour, schedule.minute);
  return switch (schedule.freq) {
    RoutineFreq.daily => '매일 $time',
    RoutineFreq.weekly when schedule.weekdays.length == 7 => '매일 $time',
    RoutineFreq.weekly =>
      '매주 ${schedule.weekdays.map((d) => koreanWeekdayNames[d - 1]).join('·')} $time',
    RoutineFreq.monthly => '매월 ${schedule.dayOfMonth}일 $time',
  };
}
