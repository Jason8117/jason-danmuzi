import 'package:meta/meta.dart';

import '../format/seoul_time.dart' show seoulToUtc;

/// A half-open UTC range `[start, end)`.
@immutable
class TimeRange {
  const TimeRange({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  bool overlaps(TimeRange other) =>
      start.isBefore(other.end) && end.isAfter(other.start);

  /// `{start, end}` only, UTC ISO with seconds (what `POST /v1/tasks` takes as `busyTimes`, REQ-018).
  Map<String, String> toJson() => {'start': _iso(start), 'end': _iso(end)};

  @override
  bool operator ==(Object other) =>
      other is TimeRange &&
      other.start.isAtSameMomentAs(start) &&
      other.end.isAtSameMomentAs(end);

  @override
  int get hashCode =>
      Object.hash(start.millisecondsSinceEpoch, end.millisecondsSinceEpoch);

  @override
  String toString() => 'TimeRange(${_iso(start)}, ${_iso(end)})';
}

String _two(int n) => n.toString().padLeft(2, '0');

String _iso(DateTime time) {
  final t = time.toUtc();
  return '${t.year.toString().padLeft(4, '0')}-${_two(t.month)}-${_two(t.day)}T${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}Z';
}

/// One calendar event as the app keeps it in memory: start, end and title only (REQ-009). Never stored or sent.
@immutable
class CalendarEventView {
  const CalendarEventView({
    required this.start,
    required this.end,
    required this.title,
    this.allDay = false,
  });

  /// An all-day event on a Seoul date: 00:00 to 24:00 (+09:00), whatever zone the platform used (REQ-017 N1).
  /// Adapters build every all-day event through this, so the same day from two sources compares equal.
  factory CalendarEventView.allDay({
    required int year,
    required int month,
    required int day,
    int days = 1,
    required String title,
  }) => CalendarEventView(
    start: seoulToUtc(year, month, day, 0, 0),
    end: seoulToUtc(year, month, day + days, 0, 0),
    title: title,
    allDay: true,
  );

  final DateTime start;
  final DateTime end;
  final String title;
  final bool allDay;

  TimeRange get range => TimeRange(start: start, end: end);
}

/// The window and cap of OD-11.
const busyWindow = Duration(days: 14);
const busyMaxRanges = 30;

/// The server refuses a range longer than this (REQ-019), so longer ones are split.
const busyMaxRangeLength = Duration(hours: 24);

// @MX:NOTE: [AUTO] REQ-018/OD-11: start/end only, never the title. callTime is callAt for a scheduled call, else now.
/// Busy ranges in `[callTime, callTime + window)`: overlapping or touching events merged, a range that began before
/// [callTime] cut to it, ranges over 24 hours split, the first [max] kept.
List<TimeRange> busyRangesFor(
  List<CalendarEventView> events, {
  required DateTime callTime,
  Duration window = busyWindow,
  int max = busyMaxRanges,
}) {
  final from = callTime.toUtc();
  final until = from.add(window);
  final ranges = [
    for (final e in events)
      if (e.end.isAfter(from) &&
          e.start.isBefore(until) &&
          e.end.isAfter(e.start))
        TimeRange(
          start: e.start.isBefore(from) ? from : e.start.toUtc(),
          end: e.end.toUtc(),
        ),
  ]..sort((a, b) => a.start.compareTo(b.start));

  final merged = <TimeRange>[];
  for (final r in ranges) {
    if (merged.isNotEmpty && !r.start.isAfter(merged.last.end)) {
      final last = merged.removeLast();
      merged.add(
        TimeRange(
          start: last.start,
          end: r.end.isAfter(last.end) ? r.end : last.end,
        ),
      );
    } else {
      merged.add(r);
    }
  }

  // The body carries whole seconds (toJson); a range that collapses to start == end there would be refused (N3).
  int sec(DateTime t) => t.millisecondsSinceEpoch ~/ 1000;
  merged.removeWhere((r) => sec(r.end) <= sec(r.start));
  final out = <TimeRange>[];
  for (final r in merged) {
    var start = r.start;
    while (start.isBefore(r.end) && out.length < max) {
      final cut = start.add(busyMaxRangeLength);
      final end = cut.isBefore(r.end) ? cut : r.end;
      out.add(TimeRange(start: start, end: end));
      start = end;
    }
  }
  return out;
}

String _dedupeKey(CalendarEventView e) =>
    '${e.start.toUtc().millisecondsSinceEpoch ~/ 60000}|${e.end.toUtc().millisecondsSinceEpoch ~/ 60000}|${e.title.trim()}';

/// One copy of an event that a device calendar synced from Google and the Google adapter both returned:
/// same start and end minute and the same trimmed title (REQ-017).
List<CalendarEventView> dedupeEvents(List<CalendarEventView> events) {
  final seen = <String>{};
  return [
    for (final e in events)
      if (seen.add(_dedupeKey(e))) e,
  ];
}

/// Events overlapping [appointment] (touching is not overlap), deduplicated, by start, at most [max] (REQ-017).
List<CalendarEventView> overlapping(
  List<CalendarEventView> events,
  TimeRange appointment, {
  int max = 3,
}) =>
    (dedupeEvents(events).where((e) => e.range.overlaps(appointment)).toList()
          ..sort((a, b) => a.start.compareTo(b.start)))
        .take(max)
        .toList();
