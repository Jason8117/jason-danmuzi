import 'dart:convert';

import 'package:meta/meta.dart';

import '../models/routine_models.dart';
import 'next_occurrence.dart';
import 'reminder_text.dart';

enum AlarmRepeatKind { daily, weekly, monthly, once }

/// How one OS notification repeats (SPEC-ROUTINE-001 design.md D5). Times are the Seoul wall clock.
@immutable
class AlarmRepeat {
  const AlarmRepeat.daily(this.hour, this.minute)
    : kind = AlarmRepeatKind.daily,
      weekday = null,
      day = null,
      atUtc = null;
  const AlarmRepeat.weekly(int this.weekday, this.hour, this.minute)
    : kind = AlarmRepeatKind.weekly,
      day = null,
      atUtc = null;
  const AlarmRepeat.monthly(int this.day, this.hour, this.minute)
    : kind = AlarmRepeatKind.monthly,
      weekday = null,
      atUtc = null;

  /// A single notification at [atUtc] (days 29 to 31, so a short month never depends on the platform).
  AlarmRepeat.once(DateTime this.atUtc)
    : kind = AlarmRepeatKind.once,
      weekday = null,
      day = null,
      hour = atUtc.toUtc().hour,
      minute = atUtc.toUtc().minute;

  final AlarmRepeatKind kind;

  /// ISO weekday for [AlarmRepeatKind.weekly].
  final int? weekday;

  /// Day of the month for [AlarmRepeatKind.monthly] (1 to 28).
  final int? day;
  final int hour;
  final int minute;
  final DateTime? atUtc;

  @override
  bool operator ==(Object other) =>
      other is AlarmRepeat &&
      other.kind == kind &&
      other.weekday == weekday &&
      other.day == day &&
      other.hour == hour &&
      other.minute == minute &&
      other.atUtc == atUtc;

  @override
  int get hashCode => Object.hash(kind, weekday, day, hour, minute, atUtc);

  @override
  String toString() => switch (kind) {
    AlarmRepeatKind.once => 'once($atUtc)',
    _ => '${kind.name}(${weekday ?? day ?? ''} $hour:$minute)',
  };
}

/// One OS notification to schedule.
@immutable
class AlarmRequest {
  const AlarmRequest({
    required this.id,
    required this.routineId,
    required this.repeat,
    required this.text,
    required this.payload,
  });

  /// 1, 2, 3, … in plan order; the whole plan is replaced each time, so ids need not be stable.
  final int id;
  final String routineId;
  final AlarmRepeat repeat;
  final ReminderText text;

  /// `{"routineId": …, "openUrl": …}`. The tap handler uses only the id (design.md D9.5).
  final String payload;

  @override
  bool operator ==(Object other) =>
      other is AlarmRequest &&
      other.id == id &&
      other.routineId == routineId &&
      other.repeat == repeat &&
      other.text == text &&
      other.payload == payload;

  @override
  int get hashCode => Object.hash(id, routineId, repeat, text, payload);

  @override
  String toString() => 'AlarmRequest($id, $routineId, $repeat)';
}

/// The platform keeps at most 64 pending notifications on iOS; ten routines of six requests fit in 60.
const maxAlarmRequests = 60;

int _byCreation(Routine a, Routine b) {
  final created = a.createdAt.compareTo(b.createdAt);
  return created != 0 ? created : a.id.compareTo(b.id);
}

typedef _Entry = ({
  Routine routine,
  int order,
  AlarmRepeat repeat,
  DateTime first,
});

List<_Entry> _entriesFor(Routine routine, DateTime now) {
  final s = routine.schedule;
  final (h, m) = (s.hour, s.minute);
  final repeats = switch (s.freq) {
    RoutineFreq.daily => [AlarmRepeat.daily(h, m)],
    RoutineFreq.weekly when s.weekdays.length == 7 => [AlarmRepeat.daily(h, m)],
    RoutineFreq.weekly => [
      for (final d in s.weekdays) AlarmRepeat.weekly(d, h, m),
    ],
    RoutineFreq.monthly when (s.dayOfMonth ?? 1) <= 28 => [
      AlarmRepeat.monthly(s.dayOfMonth ?? 1, h, m),
    ],
    RoutineFreq.monthly => [
      for (final at in nextOccurrences(s, after: now, count: 2))
        AlarmRepeat.once(at),
    ],
  };
  DateTime first(AlarmRepeat r) => switch (r.kind) {
    AlarmRepeatKind.once => r.atUtc!,
    AlarmRepeatKind.weekly => nextOccurrence(
      RoutineSchedule(
        freq: RoutineFreq.weekly,
        time: s.time,
        weekdays: [r.weekday!],
      ),
      after: now,
    ),
    _ => nextOccurrence(s, after: now),
  };
  return [
    for (final (i, r) in repeats.indexed)
      (routine: routine, order: i, repeat: r, first: first(r)),
  ];
}

// @MX:ANCHOR: [AUTO] The whole device schedule: reconcile replaces every pending notification with this list.
// @MX:REASON: "paused or deleted leaves nothing scheduled" and the 64-request iOS limit are both decided here (D5).
/// The notifications for the enabled [routines], at most [maxAlarmRequests]. Same input, same output.
List<AlarmRequest> alarmPlanFor(
  Iterable<Routine> routines, {
  required DateTime now,
}) {
  var entries = [
    for (final r in routines.where((r) => r.enabled)) ..._entriesFor(r, now),
  ];
  if (entries.length > maxAlarmRequests) {
    // More than the limit only from an older server or a hand-edited file: keep the soonest.
    entries.sort((a, b) {
      final first = a.first.compareTo(b.first);
      if (first != 0) return first;
      final created = _byCreation(a.routine, b.routine);
      return created != 0 ? created : a.order.compareTo(b.order);
    });
    entries = entries.sublist(0, maxAlarmRequests);
  }
  entries.sort((a, b) {
    final created = _byCreation(a.routine, b.routine);
    return created != 0 ? created : a.order.compareTo(b.order);
  });
  return [
    for (final (i, e) in entries.indexed)
      AlarmRequest(
        id: i + 1,
        routineId: e.routine.id,
        repeat: e.repeat,
        text: reminderTextFor(e.routine.title),
        payload: jsonEncode({
          'routineId': e.routine.id,
          'openUrl': e.routine.openUrl,
        }),
      ),
  ];
}

/// The tasks tab order (design.md D9.1): enabled routines by next alarm, then paused ones in creation order.
List<Routine> routineGroupOrder(
  Iterable<Routine> routines, {
  required DateTime now,
}) {
  final enabled = routines.where((r) => r.enabled).toList()
    ..sort((a, b) {
      final next = nextOccurrence(
        a.schedule,
        after: now,
      ).compareTo(nextOccurrence(b.schedule, after: now));
      return next != 0 ? next : _byCreation(a, b);
    });
  final paused = routines.where((r) => !r.enabled).toList()..sort(_byCreation);
  return [...enabled, ...paused];
}
