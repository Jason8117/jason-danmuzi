import 'package:meta/meta.dart';

import '../follow_up.dart'
    show appointmentEndOf, appointmentTitleOf, offersCalendarDraft, seoulOffset;
import '../models/call_models.dart' show CallTask;
import '../models/mail_models.dart' show MailItem, MailSource;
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
    this.taskId,
    this.place,
  });

  final String title;
  final DateTime start;
  final DateTime end;

  /// The event description: the call summary, then [calendarDraftNote].
  final String note;

  /// The call task it came from; null for a draft from mail (SPEC-INTG-002 REQ-018: not kept in `addedTaskIds`).
  final String? taskId;

  /// SPEC-INTG-002 REQ-018: the place a mail item named; null for call drafts.
  final String? place;
}

/// SPEC-INTG-002 REQ-018: the draft for one mail item — the title, times and place the AI read, and
/// `메일: {from} · {subject}` as the note. An item without an end lasts an hour (a whole day when all-day). An
/// all-day item's date-only end is its last day, included, as mail writes it ("12/26 ~ 12/27" is two days).
CalendarEventDraft mailEventDraftFor(MailItem item, MailSource? source) {
  final start = item.startAt;
  final shortest = item.allDay
      ? const Duration(days: 1)
      : const Duration(hours: 1);
  var end = item.endAt ?? start.add(shortest);
  if (item.allDay && item.endIsDateOnly) end = end.add(const Duration(days: 1));
  return CalendarEventDraft(
    title: item.title,
    start: start,
    end: end.isAfter(start) ? end : start.add(shortest),
    note: source == null ? '메일' : '메일: ${source.from} · ${source.subject}',
    place: item.place,
  );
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

/// "12월 5일 (토) 오후 2:00 ~ 오후 3:00" in Seoul time (REQ-016). An event that ends on another day names that day
/// too: "12월 20일 (일) 오후 3:00 ~ 12월 22일 (화) 오전 11:00". Whole Seoul days read "12월 26일 (토) ~ 12월 27일 (일) 종일".
String calendarDraftTimeLabel(CalendarEventDraft draft) {
  final s = draft.start.toUtc().add(seoulOffset);
  final e = draft.end.toUtc().add(seoulOffset);
  String day(DateTime d) =>
      '${d.month}월 ${d.day}일 (${koreanWeekdayNames[d.weekday - 1]})';
  bool midnight(DateTime d) => d.hour == 0 && d.minute == 0;
  if (midnight(s) && midnight(e) && e.isAfter(s)) {
    final last = e.subtract(const Duration(days: 1));
    return last == s ? '${day(s)} 종일' : '${day(s)} ~ ${day(last)} 종일';
  }
  final sameDay = s.year == e.year && s.month == e.month && s.day == e.day;
  final end = clockLabel(e.hour, e.minute);
  return '${day(s)} ${clockLabel(s.hour, s.minute)} ~ ${sameDay ? end : '${day(e)} $end'}';
}
