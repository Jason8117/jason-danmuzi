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
    this.routineId,
    this.taskId,
    required this.repeat,
    required this.text,
    required this.payload,
  }) : assert(
         (routineId == null) != (taskId == null),
         'exactly one of routineId and taskId',
       );

  /// Routines: 1, 2, 3, … in plan order (below [callNoticeFirstId]); scheduled calls: from [callNoticeFirstId].
  /// Each plan replaces only its own range, so ids need not be stable.
  final int id;

  /// Set for routine reminders.
  final String? routineId;

  /// Set for scheduled-call notices (SPEC-SCHED-001 REQ-019).
  final String? taskId;
  final AlarmRepeat repeat;
  final ReminderText text;

  /// `{"routineId": …, "openUrl": …}`. The tap handler uses only the id (design.md D9.5).
  final String payload;

  @override
  bool operator ==(Object other) =>
      other is AlarmRequest &&
      other.id == id &&
      other.routineId == routineId &&
      other.taskId == taskId &&
      other.repeat == repeat &&
      other.text == text &&
      other.payload == payload;

  @override
  int get hashCode => Object.hash(id, routineId, taskId, repeat, text, payload);

  @override
  String toString() => 'AlarmRequest($id, ${routineId ?? taskId}, $repeat)';
}

/// The platform keeps at most 64 pending notifications on iOS: 56 for routines plus [maxCallNotices] for
/// scheduled calls (SPEC-SCHED-001 REQ-019 changes ROUTINE-001 D5's 60).
const maxAlarmRequests = 56;

// Notification id ranges on one device (SPEC-SCHED-001 REQ-019, sync audit 2 S-B):
//   routine reminders      1 .. maxAlarmRequests (56), always below callNoticeFirstId
//   scheduled-call notices callNoticeFirstId .. callNoticeLastId - 1, one stable id per task
/// SPEC-SCHED-001 REQ-019: scheduled-call notices use ids from here up, routines stay below.
const callNoticeFirstId = 10000;

/// End (exclusive) of the scheduled-call notice range.
const callNoticeLastId = callNoticeFirstId + 1000000;

// @MX:NOTE: [AUTO] Sync audit 2 S-B: the id comes from the task id, not the plan order, so a notice already shown
// for one task is never cancelled because another task took its slot. Plain integer arithmetic below 2^53 so
// the web build gives the same id.
// @MX:SPEC: SPEC-SCHED-001
/// The stable notification id of [taskId]'s call notice, inside the call-notice range.
int callNoticeIdFor(String taskId) {
  const span = callNoticeLastId - callNoticeFirstId;
  var h = 0;
  for (final unit in taskId.codeUnits) {
    h = (h * 31 + unit) % span;
  }
  return callNoticeFirstId + h;
}

/// The earliest scheduled calls that get a notice.
const maxCallNotices = 8;

/// A scheduled task as the notice plan needs it; the shell builds these from the task list.
@immutable
class ScheduledCallNotice {
  const ScheduledCallNotice({
    required this.taskId,
    required this.targetName,
    required this.callAt,
  });

  final String taskId;
  final String targetName;
  final DateTime callAt;

  @override
  bool operator ==(Object other) =>
      other is ScheduledCallNotice &&
      other.taskId == taskId &&
      other.targetName == targetName &&
      other.callAt == callAt;

  @override
  int get hashCode => Object.hash(taskId, targetName, callAt);
}

const callNoticeBody = '통화 결과는 비서 대화에서 볼 수 있어요.';

/// SPEC-SCHED-001 REQ-019 (OD-3 (A)): an information notice at each call time, earliest [maxCallNotices], from
/// [callNoticeFirstId]. The sentence stays true if the call is late or missed. Past times are left out.
List<AlarmRequest> callNoticePlanFor(
  Iterable<ScheduledCallNotice> calls, {
  required DateTime now,
  int Function(String taskId) idFor = callNoticeIdFor,
}) {
  final upcoming =
      [
        for (final c in calls)
          if (c.callAt.toUtc().isAfter(now.toUtc())) c,
      ]..sort((a, b) {
        final at = a.callAt.compareTo(b.callAt);
        return at != 0 ? at : a.taskId.compareTo(b.taskId);
      });
  final used = <int>{};
  int idOf(String taskId) {
    // A collision inside one plan takes the next free id, wrapping inside the range.
    var id = idFor(taskId);
    while (!used.add(id)) {
      id = id + 1 >= callNoticeLastId ? callNoticeFirstId : id + 1;
    }
    return id;
  }

  return [
    for (final c in upcoming.take(maxCallNotices))
      AlarmRequest(
        id: idOf(c.taskId),
        taskId: c.taskId,
        repeat: AlarmRepeat.once(c.callAt.toUtc()),
        text: ReminderText(
          title: '콜비가 ${_noticeName(c.targetName)}에게 전화를 걸 시각이에요',
          body: callNoticeBody,
        ),
        payload: jsonEncode({'taskId': c.taskId}),
      ),
  ];
}

/// The lock screen never shows digits from a name (OD-8 of ROUTINE-001).
String _noticeName(String name) {
  final masked = maskedForLockScreen(name).trim();
  return masked.isEmpty ? '상대' : masked;
}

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
