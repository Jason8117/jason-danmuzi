import 'package:kolbi_core/kolbi_core.dart';

import 'calendar_port.dart';

/// SPEC-INTG-001 REQ-024 (OD-10): the in-memory calendar of the review mode. Adds go to [added] only; nothing
/// reaches a real calendar. It never feeds busy ranges (the shell checks the review mode first).
class FakeDeviceCalendar implements DeviceCalendarPort {
  FakeDeviceCalendar({DateTime? now, List<CalendarEventView>? events})
    : _events = events ?? _sample(now ?? DateTime.now());

  final List<CalendarEventView> _events;
  final List<CalendarEventDraft> added = [];
  PermissionView _permission = PermissionView.notAsked;

  /// Three events over the next three days (design §9).
  static List<CalendarEventView> _sample(DateTime now) {
    final wall = now.toUtc().add(const Duration(hours: 9));
    DateTime at(int days, int hour) =>
        seoulToUtc(wall.year, wall.month, wall.day + days, hour, 0);
    return [
      CalendarEventView(start: at(0, 14), end: at(0, 15), title: '팀 회의'),
      CalendarEventView(start: at(1, 10), end: at(1, 11), title: '치과'),
      CalendarEventView(start: at(2, 12), end: at(2, 13), title: '점심'),
    ];
  }

  @override
  Future<PermissionView> permission() async => _permission;

  @override
  Future<PermissionView> request() async =>
      _permission = PermissionView.granted;

  @override
  Future<void> openSettings() async {}

  @override
  Future<List<WritableCalendar>> calendars() async => const [
    WritableCalendar(id: 'review', name: '검토용 캘린더', isDefault: true),
  ];

  @override
  Future<List<ReadableCalendar>> readableCalendars() async => const [
    ReadableCalendar(id: 'review', name: '검토용 캘린더'),
  ];

  @override
  Future<List<CalendarEventView>> events(
    DateTime from,
    DateTime to, {
    List<String>? calendarIds,
  }) async => [
    for (final e in [..._events, for (final d in added) _view(d)])
      if (e.end.isAfter(from) && e.start.isBefore(to)) e,
  ];

  static CalendarEventView _view(CalendarEventDraft d) =>
      CalendarEventView(start: d.start, end: d.end, title: d.title);

  @override
  Future<void> insert(CalendarEventDraft draft, {String? calendarId}) async =>
      added.add(draft);
}

/// The review mode's Google sign-in: always succeeds, never reaches Google.
class FakeGoogleAuth implements GoogleAuth {
  @override
  bool get configured => true;

  @override
  String? get accountId => 'review';

  @override
  Future<void> authenticate({List<String> scopeHint = const []}) async {}

  @override
  Future<bool> authorize(List<String> scopes) async => true;

  @override
  Future<String?> silentToken(List<String> scopes) async => 'review-token';

  @override
  Future<void> disconnect() async {}
}

/// SPEC-INTG-002 REQ-023: the review mode's Outlook calendar — one sample event the day after tomorrow, adds kept in
/// [added] only. Like every review calendar it never feeds busy ranges (the shell checks the review mode first).
class FakeOutlookCalendar implements CalendarPort {
  FakeOutlookCalendar({DateTime? now})
    : _events = [
        () {
          final wall = (now ?? DateTime.now()).toUtc().add(seoulOffset);
          return CalendarEventView(
            start: seoulToUtc(wall.year, wall.month, wall.day + 2, 16, 0),
            end: seoulToUtc(wall.year, wall.month, wall.day + 2, 17, 0),
            title: '검토용 Outlook 회의',
          );
        }(),
      ];

  final List<CalendarEventView> _events;
  final List<CalendarEventDraft> added = [];

  @override
  Future<List<WritableCalendar>> calendars() async => const [
    WritableCalendar(id: 'default', name: '검토용 Outlook 캘린더', isDefault: true),
  ];

  @override
  Future<List<CalendarEventView>> events(
    DateTime from,
    DateTime to, {
    List<String>? calendarIds,
  }) async => [
    for (final e in [
      ..._events,
      for (final d in added)
        CalendarEventView(start: d.start, end: d.end, title: d.title),
    ])
      if (e.end.isAfter(from) && e.start.isBefore(to)) e,
  ];

  @override
  Future<void> insert(CalendarEventDraft draft, {String? calendarId}) async =>
      added.add(draft);
}
