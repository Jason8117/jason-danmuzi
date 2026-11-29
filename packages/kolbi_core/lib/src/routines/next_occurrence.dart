import 'dart:math' as math;

import '../follow_up.dart' show seoulOffset;
import '../models/routine_models.dart';

// SPEC-ROUTINE-001 design.md D4. Calculated on the fixed +09:00 Seoul wall clock (no DST since 1988), so the
// result does not depend on the device time zone and kolbi_core needs no timezone package.

/// The Seoul wall-clock time [y]-[m]-[d] [hour]:[minute] as a UTC instant (day overflow is normalised).
DateTime _at(int y, int m, int d, int hour, int minute) =>
    DateTime.utc(y, m, d, hour, minute).subtract(seoulOffset);

int _lastDay(int y, int m) => DateTime.utc(y, m + 1, 0).day;

// @MX:ANCHOR: [AUTO] The one rule for "when does this routine fire next" — alarm plan, group order and T07 use it.
// @MX:REASON: design.md D4 pins it with a sixteen-row table; the alarm plan (D5) and the screens must agree.
/// The first occurrence strictly after [after], in UTC.
DateTime nextOccurrence(RoutineSchedule schedule, {required DateTime after}) {
  final afterUtc = after.toUtc();
  final wall = afterUtc.add(seoulOffset);
  final (h, min) = (schedule.hour, schedule.minute);
  switch (schedule.freq) {
    case RoutineFreq.daily:
      for (var i = 0; i <= 1; i++) {
        final at = _at(wall.year, wall.month, wall.day + i, h, min);
        if (at.isAfter(afterUtc)) return at;
      }
    case RoutineFreq.weekly:
      // Today through seven days ahead: a single weekday whose time has passed today lands a week later.
      for (var i = 0; i <= 7; i++) {
        final day = DateTime.utc(wall.year, wall.month, wall.day + i);
        if (!schedule.weekdays.contains(day.weekday)) continue;
        final at = _at(day.year, day.month, day.day, h, min);
        if (at.isAfter(afterUtc)) return at;
      }
    case RoutineFreq.monthly:
      // Days 29 to 31 move to the month's last day in a shorter month (OD-6).
      for (var k = 0; k <= 1; k++) {
        final month = DateTime.utc(wall.year, wall.month + k);
        final day = math.min(
          schedule.dayOfMonth ?? 1,
          _lastDay(month.year, month.month),
        );
        final at = _at(month.year, month.month, day, h, min);
        if (at.isAfter(afterUtc)) return at;
      }
  }
  throw StateError('a weekly schedule needs at least one weekday');
}

/// [count] occurrences in a row, each strictly after the previous one.
List<DateTime> nextOccurrences(
  RoutineSchedule schedule, {
  required DateTime after,
  required int count,
}) {
  final result = <DateTime>[];
  var from = after;
  for (var i = 0; i < count; i++) {
    from = nextOccurrence(schedule, after: from);
    result.add(from);
  }
  return result;
}
