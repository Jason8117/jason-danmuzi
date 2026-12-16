import 'package:device_calendar_plus/device_calendar_plus.dart';
import 'package:kolbi_core/kolbi_core.dart';

import 'calendar_port.dart';

// @MX:NOTE: [AUTO] SPEC-INTG-001 REQ-009/023: the only file that imports device_calendar_plus (0.12.0, research R9).
// listEvents expands recurring events into occurrences; all-day dates are floating, so only their date fields are
// used and turned into Seoul days. Device checks (permission texts, real events) happen on the owner's phone.
/// The iOS/Android calendar.
class DeviceCalendarAdapter implements DeviceCalendarPort {
  DeviceCalendarAdapter() {
    forbidRealAdapterInTests('DeviceCalendarAdapter');
  }

  DeviceCalendar get _plugin => DeviceCalendar.instance;

  static PermissionView _view(CalendarPermissionStatus status) =>
      switch (status) {
        CalendarPermissionStatus.granted => PermissionView.granted,
        // Write-only cannot read events for the overlap and busy ranges, so it is not "connected".
        CalendarPermissionStatus.writeOnly ||
        CalendarPermissionStatus.notDetermined => PermissionView.notAsked,
        CalendarPermissionStatus.denied => PermissionView.permanentlyDenied,
        CalendarPermissionStatus.restricted => PermissionView.unsupported,
      };

  @override
  Future<PermissionView> permission() async =>
      _view(await _plugin.hasPermissions());

  @override
  Future<PermissionView> request() async =>
      _view(await _plugin.requestPermissions());

  @override
  Future<void> openSettings() => _plugin.openAppSettings();

  @override
  Future<List<WritableCalendar>> calendars() async => [
    for (final c in await _guard(_plugin.listCalendars))
      if (!c.readOnly && !c.hidden)
        WritableCalendar(id: c.id, name: c.name, isDefault: c.isPrimary),
  ];

  @override
  Future<List<ReadableCalendar>> readableCalendars() async => [
    for (final c in await _guard(_plugin.listCalendars))
      ReadableCalendar(
        id: c.id,
        name: c.name,
        readOnly: c.readOnly,
        hidden: c.hidden,
      ),
  ];

  @override
  Future<List<CalendarEventView>> events(
    DateTime from,
    DateTime to, {
    List<String>? calendarIds,
  }) async {
    final list = await _guard(
      () => _plugin.listEvents(from, to, calendarIds: calendarIds),
    );
    return [
      for (final e in list)
        if (e.isAllDay)
          CalendarEventView.allDay(
            year: e.startDate.year,
            month: e.startDate.month,
            day: e.startDate.day,
            days: _days(e.startDate, e.endDate),
            title: e.title,
          )
        else
          CalendarEventView(
            start: e.startDate.toUtc(),
            end: e.endDate.toUtc(),
            title: e.title,
          ),
    ];
  }

  /// Whole days of a floating all-day span (end exclusive), at least one.
  static int _days(DateTime start, DateTime end) {
    final days = DateTime.utc(
      end.year,
      end.month,
      end.day,
    ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
    return days < 1 ? 1 : days;
  }

  @override
  Future<void> insert(CalendarEventDraft draft, {String? calendarId}) => _guard(
    () => _plugin.createEvent(
      calendarId: calendarId,
      title: draft.title,
      startDate: draft.start.toLocal(),
      endDate: draft.end.toLocal(),
      description: draft.note,
      location: draft.place,
    ),
  );

  static Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DeviceCalendarException catch (e) {
      throw CalendarFailure(
        e.errorCode == DeviceCalendarError.permissionDenied
            ? CalendarFailureKind.permission
            : CalendarFailureKind.server,
      );
    }
  }
}
