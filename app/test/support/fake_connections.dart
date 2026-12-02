// SPEC-INTG-001: scripted calendars and Google sign-in; nothing touches a real calendar, Google or a plugin (D-6).
import 'package:callmate/features/assistant/contacts/contacts_port.dart';
import 'package:callmate/features/connections/calendar/calendar_port.dart';
import 'package:callmate/shell/connections.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:kolbi_core/kolbi_core.dart';

import 'fake_contacts.dart';

/// A calendar port with counters. [failWith] makes every read/insert throw; [readDelay] slows reads.
class ScriptedCalendar implements DeviceCalendarPort {
  ScriptedCalendar({
    this.status = PermissionView.notAsked,
    this.onRequest = PermissionView.granted,
    List<CalendarEventView>? items,
    List<WritableCalendar>? calendarList,
  }) : items = items ?? [],
       calendarList =
           calendarList ??
           const [
             WritableCalendar(id: 'personal', name: '개인', isDefault: true),
           ];

  PermissionView status;
  PermissionView onRequest;
  List<CalendarEventView> items;
  List<WritableCalendar> calendarList;
  CalendarFailure? failWith;
  Duration? readDelay;

  int permissionCalls = 0;
  int requests = 0;
  int reads = 0;
  int settingsOpened = 0;
  final inserted = <({CalendarEventDraft draft, String? calendarId})>[];

  @override
  Future<PermissionView> permission() async {
    permissionCalls++;
    return status;
  }

  @override
  Future<PermissionView> request() async {
    requests++;
    return status = onRequest;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Future<List<WritableCalendar>> calendars() async => calendarList;

  @override
  Future<List<CalendarEventView>> events(
    DateTime from,
    DateTime to, {
    List<String>? calendarIds,
  }) async {
    reads++;
    if (readDelay case final wait?) await Future<void>.delayed(wait);
    if (failWith case final failure?) throw failure;
    return [
      for (final e in items)
        if (e.end.isAfter(from) && e.start.isBefore(to)) e,
    ];
  }

  @override
  Future<void> insert(CalendarEventDraft draft, {String? calendarId}) async {
    if (failWith case final failure?) throw failure;
    inserted.add((draft: draft, calendarId: calendarId));
  }
}

/// A Google sign-in with counters.
class ScriptedGoogleAuth implements GoogleAuth {
  ScriptedGoogleAuth({this.token = 'fake-token-123'});

  @override
  bool configured = true;

  /// What [silentToken] answers; null means the permission is gone.
  String? token;

  /// When set, [silentToken] throws [GoogleNetworkException].
  bool offline = false;
  bool refuse = false;
  bool disconnectThrows = false;

  int authentications = 0;
  int authorizations = 0;
  int silentCalls = 0;
  int disconnects = 0;
  final scopesAsked = <List<String>>[];

  @override
  Future<void> authenticate() async => authentications++;

  @override
  Future<bool> authorize(List<String> scopes) async {
    authorizations++;
    scopesAsked.add(scopes);
    return !refuse;
  }

  @override
  Future<String?> silentToken(List<String> scopes) async {
    silentCalls++;
    if (offline) throw const GoogleNetworkException();
    return token;
  }

  @override
  Future<void> disconnect() async {
    disconnects++;
    if (disconnectThrows) throw StateError('revoke failed');
  }
}

/// Fakes for every connection adapter, for app-level tests that open the connections list without caring
/// about it (the list reads each permission state).
List<Override> connectionFakes({
  ContactsPort? contacts,
  DeviceCalendarPort? device,
  GoogleAuth? auth,
  CalendarPort? google,
}) => [
  contactsPortProvider.overrideWithValue(contacts ?? FakeContacts()),
  deviceCalendarPortProvider.overrideWithValue(device ?? ScriptedCalendar()),
  googleAuthProvider.overrideWithValue(auth ?? ScriptedGoogleAuth()),
  googleCalendarPortProvider.overrideWithValue(google ?? ScriptedCalendar()),
  fakeConnectionsEnabledProvider.overrideWithValue(false),
];
