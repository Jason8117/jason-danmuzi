import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:kolbi_core/kolbi_core.dart';

/// SPEC-INTG-001 REQ-015: why a calendar call failed; the caller picks the sentence.
enum CalendarFailureKind { permission, network, server }

class CalendarFailure implements Exception {
  const CalendarFailure(this.kind);

  final CalendarFailureKind kind;

  @override
  String toString() => 'CalendarFailure($kind)';
}

/// A calendar an event can be added to.
class WritableCalendar {
  const WritableCalendar({
    required this.id,
    required this.name,
    this.isDefault = false,
  });

  final String id;
  final String name;
  final bool isDefault;
}

// @MX:ANCHOR: [AUTO] Every calendar use (add, overlap, busy ranges) goes through this port (REQ-005, REQ-024).
// @MX:REASON: tests and the review mode swap the adapters here; the device and Google packages stay in their adapter files.
/// One calendar source (device or Google). [events] expands recurring events into the occurrences in the range
/// (REQ-009 contract) and turns all-day events into Seoul dates (`CalendarEventView.allDay`). What it returns stays
/// in memory for one use and is never stored, logged or sent.
abstract interface class CalendarPort {
  Future<List<WritableCalendar>> calendars();

  Future<List<CalendarEventView>> events(
    DateTime from,
    DateTime to, {
    List<String>? calendarIds,
  });

  /// Adds one event; throws [CalendarFailure].
  Future<void> insert(CalendarEventDraft draft, {String? calendarId});
}

/// One device calendar as the "쓸 캘린더" choice needs it (sync audit 1 M1). [readOnly] is the package's flag for
/// calendars that cannot be edited (subscribed, shared, server feeds); [hidden] is Android's hidden flag (iOS reports
/// false). The package has no separate "subscribed" flag, so read-only stands in for it.
class ReadableCalendar {
  const ReadableCalendar({
    required this.id,
    required this.name,
    this.readOnly = false,
    this.hidden = false,
  });

  final String id;
  final String name;
  final bool readOnly;
  final bool hidden;
}

/// The calendars read when nothing has been chosen yet: writable ones that are not hidden.
List<String> defaultReadCalendarIds(List<ReadableCalendar> calendars) => [
  for (final c in calendars)
    if (!c.readOnly && !c.hidden) c.id,
];

/// The device calendar adds the OS permission (REQ-009).
abstract interface class DeviceCalendarPort implements CalendarPort {
  /// Every calendar on the device (for the "쓸 캘린더" choice); events are read only from the chosen ids.
  Future<List<ReadableCalendar>> readableCalendars();

  /// The current permission, without asking.
  Future<PermissionView> permission();

  /// Shows the OS dialog (only after the app's consent sheet).
  Future<PermissionView> request();

  Future<void> openSettings();
}

/// REQ-013: the one Google scope this SPEC asks for (OD-4 (A)).
const googleCalendarScope =
    'https://www.googleapis.com/auth/calendar.events.owned';

/// Raised by [GoogleAuth.silentToken] when the device could not reach Google (not a permission problem).
class GoogleNetworkException implements Exception {
  const GoogleNetworkException();
}

/// The Google sign-in as the connections need it (design §9). Tokens are never stored (REQ-014).
abstract interface class GoogleAuth {
  /// False on the web and in a build without the client ids (the row then reads "unsupported").
  bool get configured;

  /// SPEC-AUTH-001 REQ-024: the Google account the last sign-in or silent restore gave, or null.
  String? get accountId;

  /// The interactive sign-in; throws when the user cancels or it fails. [scopeHint] is the one scope the
  /// connection being made asks for (SPEC-INTG-002 REQ-002: Gmail never asks for the calendar, and back).
  Future<void> authenticate({List<String> scopeHint = const []});

  /// Asks the user for [scopes]; false when they refuse.
  Future<bool> authorize(List<String> scopes);

  /// An access token without any screen, or null when the permission is gone. Throws [GoogleNetworkException]
  /// when Google could not be reached.
  Future<String?> silentToken(List<String> scopes);

  /// Tries to revoke the app's access on Google's side; may throw (REQ-004: an attempt only).
  Future<void> disconnect();
}

/// AC-024: a real adapter created inside `flutter test` is a bug (tests use fakes only, epic D-6).
void forbidRealAdapterInTests(String name) {
  if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
    throw StateError(
      '$name must not be created in a test; override its provider with a fake',
    );
  }
}
