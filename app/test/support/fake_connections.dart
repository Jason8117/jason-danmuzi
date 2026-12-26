// SPEC-INTG-001: scripted calendars and Google sign-in; nothing touches a real calendar, Google or a plugin (D-6).
import 'package:callmate/features/assistant/contacts/contacts_port.dart';
import 'package:callmate/features/connections/calendar/calendar_port.dart';
import 'package:callmate/features/connections/microsoft_auth.dart';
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
    List<ReadableCalendar>? readableList,
    this.permissionDelay,
  }) : items = items ?? [],
       calendarList =
           calendarList ??
           const [
             WritableCalendar(id: 'personal', name: '개인', isDefault: true),
           ],
       readableList =
           readableList ?? const [ReadableCalendar(id: 'personal', name: '개인')];

  PermissionView status;
  PermissionView onRequest;
  List<CalendarEventView> items;
  List<WritableCalendar> calendarList;

  /// Every calendar on the fake device, with the flags the default choice reads (SPEC-INTG-001 audit 1 M1).
  List<ReadableCalendar> readableList;

  /// When set, `permission()` answers only after this much (fake) time (audit 1 N2).
  Duration? permissionDelay;

  /// The `calendarIds` of every `events` call, in order (null = all calendars).
  final readIds = <List<String>?>[];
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
    if (permissionDelay case final wait?) await Future<void>.delayed(wait);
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

  /// When set, `readableCalendars()` throws it (sync audit 2 R1/R2).
  CalendarFailure? readableFailWith;

  @override
  Future<List<ReadableCalendar>> readableCalendars() async {
    if (readableFailWith case final failure?) throw failure;
    return readableList;
  }

  @override
  Future<List<CalendarEventView>> events(
    DateTime from,
    DateTime to, {
    List<String>? calendarIds,
  }) async {
    reads++;
    readIds.add(calendarIds);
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

  /// SPEC-AUTH-001 REQ-024: the Google account signed in on the device.
  @override
  String? accountId = 'google-b';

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

  /// SPEC-INTG-002: the scope hint of every sign-in.
  final scopeHints = <List<String>>[];

  @override
  Future<void> authenticate({List<String> scopeHint = const []}) async {
    authentications++;
    scopeHints.add(scopeHint);
  }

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
  bool withContacts = true,
}) => [
  if (withContacts)
    contactsPortProvider.overrideWithValue(contacts ?? FakeContacts()),
  deviceCalendarPortProvider.overrideWithValue(device ?? ScriptedCalendar()),
  googleAuthProvider.overrideWithValue(auth ?? ScriptedGoogleAuth()),
  googleCalendarPortProvider.overrideWithValue(google ?? ScriptedCalendar()),
  fakeConnectionsEnabledProvider.overrideWithValue(false),
];

/// SPEC-INTG-002: a Microsoft sign-in with counters (never the real msal_auth).
class ScriptedMicrosoftAuth implements MicrosoftAuth {
  ScriptedMicrosoftAuth({this.token = 'ms-fake-token-456'});

  @override
  bool configured = true;

  /// What [silentToken] answers; null means the sign-in or the permission is gone.
  String? token;

  /// When set, [silentToken] throws [MicrosoftNetworkException].
  bool offline = false;

  /// When set, [signIn] / [addScopes] throw with this kind.
  MicrosoftSignInFailure? failWith;
  bool signOutThrows = false;

  final signIns = <List<String>>[];
  final added = <List<String>>[];
  final silentScopes = <List<String>>[];
  int signOuts = 0;

  @override
  Future<void> signIn(List<String> scopes) async {
    signIns.add(scopes);
    if (failWith case final kind?) throw MicrosoftSignInException(kind);
  }

  @override
  Future<void> addScopes(List<String> scopes) async {
    added.add(scopes);
    if (failWith case final kind?) throw MicrosoftSignInException(kind);
  }

  @override
  Future<String?> silentToken(List<String> scopes) async {
    silentScopes.add(scopes);
    if (offline) throw const MicrosoftNetworkException();
    return token;
  }

  @override
  Future<void> signOut() async {
    signOuts++;
    if (signOutThrows) throw StateError('sign-out failed');
  }
}
