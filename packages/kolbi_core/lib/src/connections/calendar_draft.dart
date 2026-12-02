import 'package:meta/meta.dart';

import '../follow_up.dart'
    show appointmentEndOf, appointmentTitleOf, offersCalendarDraft, seoulOffset;
import '../models/call_models.dart' show CallTask;
import '../routines/reminder_text.dart' show clockLabel, koreanWeekdayNames;

/// The sentence the preview shows and the event's description ends with (REQ-016).
const calendarDraftNote = 'AI 비서가 통화에서 확인한 내용으로 만든 일정이에요';

/// One event to add to a connected calendar, built from the server AI's appointment only (REQ-016, REQ-025).
@immutable
class CalendarEventDraft {
  const CalendarEventDraft({
    required this.title,
    required this.start,
    required this.end,
    required this.note,
    required this.taskId,
  });

  final String title;
  final DateTime start;
  final DateTime end;

  /// The event description: the call summary, then [calendarDraftNote].
  final String note;
  final String taskId;
}

/// Null unless the follow-up offers a calendar draft (an LLM-checked success with an appointment).
/// Same title and end rules as the `.ics` draft (`buildCalendarDraft`).
CalendarEventDraft? calendarEventDraftFor(CallTask task) {
  final outcome = task.outcome;
  if (!offersCalendarDraft(outcome)) return null;
  final appointment = outcome!.appointment!;
  return CalendarEventDraft(
    title: appointmentTitleOf(task),
    start: appointment.startsAt,
    end: appointmentEndOf(appointment),
    note: '${outcome.summary}\n\n$calendarDraftNote',
    taskId: task.id,
  );
}

/// "12월 5일 (토) 오후 2:00 ~ 오후 3:00" in Seoul time (REQ-016).
String calendarDraftTimeLabel(CalendarEventDraft draft) {
  final s = draft.start.toUtc().add(seoulOffset);
  final e = draft.end.toUtc().add(seoulOffset);
  return '${s.month}월 ${s.day}일 (${koreanWeekdayNames[s.weekday - 1]}) ${clockLabel(s.hour, s.minute)} ~ ${clockLabel(e.hour, e.minute)}';
}
