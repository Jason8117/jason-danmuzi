import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart' show AppSpace;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/clock.dart';
import '../core/config/app_settings.dart';
import '../features/assistant/contacts/contacts_consent_sheet.dart';
import '../features/assistant/contacts/contacts_port.dart';
import '../features/connections/calendar_add_sheet.dart';
import '../features/connections/calendar_consent_sheet.dart';
import '../features/connections/calendar/calendar_port.dart';
import '../features/connections/calendar/device_calendar_adapter.dart';
import '../features/connections/calendar/fake_calendar.dart';
import '../features/connections/calendar/google_calendar_adapter.dart';
import '../features/connections/calendar/outlook_calendar_adapter.dart';
import '../features/connections/mail/fake_mail.dart';
import '../features/connections/mail/gmail_mail_adapter.dart';
import '../features/connections/mail/graph_mail_adapter.dart';
import '../features/connections/mail/mail_port.dart';
import '../features/connections/mail_consent_sheet.dart';
import '../features/connections/microsoft_auth.dart';
import '../features/places/location/location_reader.dart';
import '../features/places/location_consent_sheet.dart';
import 'place_search.dart' show locationReaderProvider;
import 'routine_feed.dart' show urlOpenerProvider;

// SPEC-INTG-001 design §2: the shell gathers the connections from the features (contacts, location, calendars),
// keeps the device-only records and is the one gate every use passes (REQ-005).

// ---------------------------------------------------------------------------------------------------------------
// Review mode (REQ-024, OD-10)

/// True only for a debug/profile build started with `--dart-define=KOLBI_FAKE_CONNECTIONS=true`.
bool useFakeConnections({required bool flag, required bool release}) =>
    flag && !release;

// @MX:ANCHOR: [AUTO] The only place the review-mode flag is read (AC-024 grep: the string lives in this file only).
// @MX:REASON: the fake calendars, the banner and the "never send busy times" rule all key off this one provider.
final fakeConnectionsEnabledProvider = Provider<bool>(
  (ref) => useFakeConnections(
    flag: const bool.fromEnvironment('KOLBI_FAKE_CONNECTIONS'),
    release: kReleaseMode,
  ),
);

/// Which platform the links and the web rules are for; tests override it.
final connectionPlatformProvider = Provider<MapPlatform>((ref) {
  if (kIsWeb) return MapPlatform.web;
  return defaultTargetPlatform == TargetPlatform.iOS
      ? MapPlatform.ios
      : MapPlatform.android;
});

// ---------------------------------------------------------------------------------------------------------------
// Device-only records (design §3.5, REQ-006): switches, consent versions, last use, chosen calendar and map app.
// Never events, contacts, positions, tokens or account addresses.

const _prefix = 'connections.';
const calendarTargetKey = '${_prefix}calendar.target';
const busyTimesSwitchKey = '${_prefix}calendar.busyTimes';
const mapAppKey = '${_prefix}maps.app';
const addedTaskIdsKey = '${_prefix}calendar.addedTaskIds';
const googleLinkedKey = '${_prefix}google.linked';
const googleLastCheckKey = '${_prefix}google.lastCheck';
const gmailLinkedKey = '${_prefix}gmail.linked';
const gmailLastCheckKey = '${_prefix}gmail.lastCheck';
const outlookMailLinkedKey = '${_prefix}outlookMail.linked';
const outlookMailLastCheckKey = '${_prefix}outlookMail.lastCheck';
const outlookCalendarLinkedKey = '${_prefix}outlookCalendar.linked';
const outlookCalendarLastCheckKey = '${_prefix}outlookCalendar.lastCheck';

/// Sync audit 1 M1 (REQ-009): the device calendars that are read ("쓸 캘린더"); unset until first connected.
const readCalendarIdsKey = '${_prefix}deviceCalendar.readIds';

/// SPEC-AUTH-001 REQ-024: the Google account the calendar and Gmail were connected with (an opaque Google ID).
const googleAccountIdKey = '${_prefix}google.accountId';
const _maxAddedTaskIds = 50;

/// Contacts and location worked before this SPEC, so their switch starts on; the calendars start off until the
/// user connects them.
bool _enabledByDefault(ConnectionId id) =>
    id == ConnectionId.deviceContacts || id == ConnectionId.location;

class ConnectionPrefs {
  ConnectionPrefs(this._prefs, this._changed);

  final SharedPreferences _prefs;
  final void Function() _changed;

  Future<void> _done(Future<bool> write) async {
    await write;
    _changed();
  }

  bool enabled(ConnectionId id) =>
      _prefs.getBool('$_prefix${id.name}.enabled') ?? _enabledByDefault(id);

  Future<void> setEnabled(ConnectionId id, bool on) =>
      _done(_prefs.setBool('$_prefix${id.name}.enabled', on));

  int? consentVersion(ConnectionId id) =>
      _prefs.getInt('$_prefix${id.name}.consentVersion');

  Future<void> setConsent(ConnectionId id, int version) =>
      _done(_prefs.setInt('$_prefix${id.name}.consentVersion', version));

  DateTime? lastUsedAt(ConnectionId id) => DateTime.tryParse(
    _prefs.getString('$_prefix${id.name}.lastUsedAt') ?? '',
  );

  /// REQ-006: only after a read or write that worked.
  Future<void> markUsed(ConnectionId id, DateTime at) => _done(
    _prefs.setString(
      '$_prefix${id.name}.lastUsedAt',
      at.toUtc().toIso8601String(),
    ),
  );

  /// `device:<id>` or `google:primary`; null for the device default.
  String? get calendarTarget => _prefs.getString(calendarTargetKey);

  Future<void> setCalendarTarget(String value) =>
      _done(_prefs.setString(calendarTargetKey, value));

  /// "통화할 때 바쁜 시간 알려 주기", on by default (REQ-018).
  bool get busyTimesOn => _prefs.getBool(busyTimesSwitchKey) ?? true;

  Future<void> setBusyTimesOn(bool on) =>
      _done(_prefs.setBool(busyTimesSwitchKey, on));

  MapApp get mapApp => MapApp.parse(_prefs.getString(mapAppKey));

  Future<void> setMapApp(MapApp app) =>
      _done(_prefs.setString(mapAppKey, app.name));

  List<String> get addedTaskIds =>
      _prefs.getStringList(addedTaskIdsKey) ?? const [];

  Future<void> addTaskId(String id) {
    final ids = [...addedTaskIds.where((t) => t != id), id];
    return _done(
      _prefs.setStringList(
        addedTaskIdsKey,
        ids.length > _maxAddedTaskIds
            ? ids.sublist(ids.length - _maxAddedTaskIds)
            : ids,
      ),
    );
  }

  /// The chosen device calendars to read, or null when never chosen (then the default choice applies).
  List<String>? get readCalendarIds => _prefs.getStringList(readCalendarIdsKey);

  Future<void> setReadCalendarIds(List<String> ids) =>
      _done(_prefs.setStringList(readCalendarIdsKey, ids));

  bool get googleLinked => _prefs.getBool(googleLinkedKey) ?? false;

  GoogleCheck get googleLastCheck =>
      GoogleCheck.parse(_prefs.getString(googleLastCheckKey));

  Future<void> setGoogleLinked(bool linked) =>
      _done(_prefs.setBool(googleLinkedKey, linked));

  Future<void> setGoogleCheck(GoogleCheck check) => _done(
    check == GoogleCheck.none
        ? _prefs.remove(googleLastCheckKey)
        : _prefs.setString(googleLastCheckKey, check.name),
  );

  /// SPEC-INTG-002: Gmail's own link and last check (the Google grant is shared, the items are not).
  bool get gmailLinked => _prefs.getBool(gmailLinkedKey) ?? false;

  GoogleCheck get gmailLastCheck =>
      GoogleCheck.parse(_prefs.getString(gmailLastCheckKey));

  Future<void> setGmailLinked(bool linked) =>
      _done(_prefs.setBool(gmailLinkedKey, linked));

  Future<void> setGmailCheck(GoogleCheck check) => _done(
    check == GoogleCheck.none
        ? _prefs.remove(gmailLastCheckKey)
        : _prefs.setString(gmailLastCheckKey, check.name),
  );

  /// SPEC-INTG-002 REQ-003: each Outlook item is switched on and checked on its own (one Microsoft sign-in).
  bool microsoftLinked(ConnectionId id) =>
      _prefs.getBool(_microsoftLinkedKey(id)) ?? false;

  GoogleCheck microsoftLastCheck(ConnectionId id) =>
      GoogleCheck.parse(_prefs.getString(_microsoftCheckKey(id)));

  Future<void> setMicrosoftLinked(ConnectionId id, bool linked) =>
      _done(_prefs.setBool(_microsoftLinkedKey(id), linked));

  Future<void> setMicrosoftCheck(ConnectionId id, GoogleCheck check) => _done(
    check == GoogleCheck.none
        ? _prefs.remove(_microsoftCheckKey(id))
        : _prefs.setString(_microsoftCheckKey(id), check.name),
  );
}

String _microsoftLinkedKey(ConnectionId id) => id == ConnectionId.outlookMail
    ? outlookMailLinkedKey
    : outlookCalendarLinkedKey;

String _microsoftCheckKey(ConnectionId id) => id == ConnectionId.outlookMail
    ? outlookMailLastCheckKey
    : outlookCalendarLastCheckKey;

class _PrefsRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final _prefsRevisionProvider = NotifierProvider<_PrefsRevision, int>(
  _PrefsRevision.new,
);

/// Rebuilt after every write, so the list and the gate read fresh values.
final connectionPrefsProvider = Provider<ConnectionPrefs>((ref) {
  ref.watch(_prefsRevisionProvider);
  return ConnectionPrefs(
    ref.watch(sharedPreferencesProvider),
    () => ref.read(_prefsRevisionProvider.notifier).bump(),
  );
});

// ---------------------------------------------------------------------------------------------------------------
// Adapters (REQ-024: tests and the review mode swap them here)

final deviceCalendarPortProvider = Provider<DeviceCalendarPort>(
  (ref) => ref.watch(fakeConnectionsEnabledProvider)
      ? FakeDeviceCalendar(now: ref.read(clockProvider)())
      : DeviceCalendarAdapter(),
);

final googleAuthProvider = Provider<GoogleAuth>(
  (ref) => ref.watch(fakeConnectionsEnabledProvider)
      ? FakeGoogleAuth()
      : PlatformGoogleAuth(),
);

/// SPEC-AUTH-001 REQ-024 (design.md §9.6): the connections use only the Google account they were connected
/// with. A Google login may switch the device's signed-in account; then the silent token is not used and the
/// item asks to be connected again (AC-024 b).
class AccountBoundGoogleAuth implements GoogleAuth {
  AccountBoundGoogleAuth(this._inner, this._prefs);

  final GoogleAuth _inner;
  final SharedPreferences _prefs;

  String? get _bound => _prefs.getString(googleAccountIdKey);

  Future<void> _bind() async {
    final id = _inner.accountId;
    if (id != null) await _prefs.setString(googleAccountIdKey, id);
  }

  @override
  bool get configured => _inner.configured;

  @override
  String? get accountId => _inner.accountId;

  @override
  Future<void> authenticate({List<String> scopeHint = const []}) async {
    await _inner.authenticate(scopeHint: scopeHint);
    await _bind();
  }

  @override
  Future<bool> authorize(List<String> scopes) async {
    final granted = await _inner.authorize(scopes);
    if (granted) await _bind();
    return granted;
  }

  @override
  Future<String?> silentToken(List<String> scopes) async {
    final token = await _inner.silentToken(scopes);
    final bound = _bound;
    if (bound != null && _inner.accountId != bound) return null;
    return token;
  }

  @override
  Future<void> disconnect() async {
    try {
      await _inner.disconnect();
    } finally {
      await _prefs.remove(googleAccountIdKey);
    }
  }
}

final boundGoogleAuthProvider = Provider<GoogleAuth>(
  (ref) => AccountBoundGoogleAuth(
    ref.watch(googleAuthProvider),
    ref.watch(sharedPreferencesProvider),
  ),
);

final googleHttpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

final googleCalendarPortProvider = Provider<CalendarPort>((ref) {
  if (ref.watch(fakeConnectionsEnabledProvider)) {
    return FakeDeviceCalendar(events: const []);
  }
  return GoogleCalendarAdapter(
    auth: ref.watch(boundGoogleAuthProvider),
    client: ref.watch(googleHttpClientProvider),
    onCheck: (check) =>
        unawaited(ref.read(connectionPrefsProvider).setGoogleCheck(check)),
  );
});

/// SPEC-INTG-002 OD-4: a release build shows Gmail only with `--dart-define=KOLBI_GMAIL_ENABLED=true` (the Google
/// app review); other builds always do.
final gmailEnabledProvider = Provider<bool>(
  (ref) => !kReleaseMode || const bool.fromEnvironment('KOLBI_GMAIL_ENABLED'),
);

/// SPEC-INTG-002 REQ-006: the Gmail mailbox — the sample mailbox in review mode.
final gmailMailPortProvider = Provider<MailPort>((ref) {
  if (ref.watch(fakeConnectionsEnabledProvider)) {
    return FakeMailPort(now: ref.read(clockProvider)());
  }
  return GmailMailAdapter(
    auth: ref.watch(boundGoogleAuthProvider),
    client: ref.watch(googleHttpClientProvider),
    onCheck: (check) =>
        unawaited(ref.read(connectionPrefsProvider).setGmailCheck(check)),
  );
});

/// SPEC-INTG-002 OD-5 (A): the Microsoft sign-in. A build without `KOLBI_MS_CLIENT_ID` (and every test) gets the
/// unconfigured one, so no real adapter is ever created there.
final microsoftAuthProvider = Provider<MicrosoftAuth>((ref) {
  if (ref.watch(fakeConnectionsEnabledProvider)) return FakeMicrosoftAuth();
  final configured = microsoftConfiguredFor(defaultTargetPlatform, web: kIsWeb);
  return configured
      ? PlatformMicrosoftAuth()
      : const UnconfiguredMicrosoftAuth();
});

/// SPEC-INTG-002 OD-4: a release build shows Outlook only with `--dart-define=KOLBI_OUTLOOK_ENABLED=true` (the
/// Microsoft publisher verification); other builds always do.
final outlookEnabledProvider = Provider<bool>(
  (ref) => !kReleaseMode || const bool.fromEnvironment('KOLBI_OUTLOOK_ENABLED'),
);

/// SPEC-INTG-002 REQ-007: the Outlook mailbox — the sample mailbox in review mode.
final outlookMailPortProvider = Provider<MailPort>((ref) {
  if (ref.watch(fakeConnectionsEnabledProvider)) {
    return FakeMailPort(
      kind: MailAccountKind.outlook,
      now: ref.read(clockProvider)(),
    );
  }
  return GraphMailAdapter(
    auth: ref.watch(microsoftAuthProvider),
    client: ref.watch(googleHttpClientProvider),
    onCheck: (check) => unawaited(
      ref
          .read(connectionPrefsProvider)
          .setMicrosoftCheck(ConnectionId.outlookMail, check),
    ),
  );
});

/// SPEC-INTG-002 REQ-009 (OD-8 (A)): the Outlook default calendar — an in-memory one in review mode.
final outlookCalendarPortProvider = Provider<CalendarPort>((ref) {
  if (ref.watch(fakeConnectionsEnabledProvider)) {
    return FakeOutlookCalendar(now: ref.read(clockProvider)());
  }
  return OutlookCalendarAdapter(
    auth: ref.watch(microsoftAuthProvider),
    client: ref.watch(googleHttpClientProvider),
    onCheck: (check) => unawaited(
      ref
          .read(connectionPrefsProvider)
          .setMicrosoftCheck(ConnectionId.outlookCalendar, check),
    ),
  );
});

// ---------------------------------------------------------------------------------------------------------------
// States (REQ-001, REQ-002, REQ-022)

const webDeviceLine = '휴대폰 앱에서만 쓸 수 있어요';
const webGoogleLine = '휴대폰 앱에서 연결해 주세요';
const noGoogleSetupLine = '이 빌드에는 Google 연결 설정이 없어요';

/// SPEC-INTG-002 AC-001 e: a build without `KOLBI_MS_CLIENT_ID`.
const noMicrosoftSetupLine = '이 빌드에는 Microsoft 연결 설정이 없어요';

/// One row of the connections list.
class ConnectionRow {
  const ConnectionRow({
    required this.info,
    required this.status,
    required this.line,
  });

  final ConnectionInfo info;
  final ConnectionStatus status;

  /// What the row shows under the name: the status word, the last use, or a web/setup sentence.
  final String line;

  ConnectionId get id => info.id;
}

PermissionView _contactsView(ContactsPermission p) => switch (p) {
  ContactsPermission.granted => PermissionView.granted,
  ContactsPermission.denied => PermissionView.denied,
  ContactsPermission.permanentlyDenied => PermissionView.permanentlyDenied,
  ContactsPermission.notAsked => PermissionView.notAsked,
  ContactsPermission.unsupported => PermissionView.unsupported,
};

PermissionView _locationView(LocationAccess a) => switch (a) {
  LocationAccess.granted => PermissionView.granted,
  LocationAccess.notDetermined => PermissionView.notAsked,
  LocationAccess.denied => PermissionView.denied,
  LocationAccess.deniedForever => PermissionView.permanentlyDenied,
  LocationAccess.unavailable => PermissionView.unsupported,
};

/// A missing plugin or a platform error reads as unsupported; programming errors (an [Error], such as a real
/// adapter created in a test) are not hidden.
Future<PermissionView> _safe(Future<PermissionView> Function() read) async {
  try {
    return await read();
  } on Error {
    rethrow;
  } catch (_) {
    return PermissionView.unsupported;
  }
}

/// The state of one connection without any network use (REQ-014: Google reads its stored check).
Future<ConnectionStatus> connectionStatusOf(Ref ref, ConnectionId id) async {
  final info = connectionInfoOf(id);
  if (info.fixedState case final fixed?) {
    if (id == ConnectionId.deviceMail &&
        ref.read(connectionPlatformProvider) == MapPlatform.web) {
      return ConnectionStatus.unsupported;
    }
    return fixed;
  }
  final prefs = ref.read(connectionPrefsProvider);
  final web = ref.read(connectionPlatformProvider) == MapPlatform.web;
  final fake = ref.read(fakeConnectionsEnabledProvider);
  switch (id) {
    case ConnectionId.deviceContacts:
      if (web) return ConnectionStatus.unsupported;
      final view = await _safe(
        () async =>
            _contactsView(await ref.read(contactsPortProvider).permission()),
      );
      return connectionStateFor(permission: view, enabled: prefs.enabled(id));
    case ConnectionId.deviceCalendar:
      if (web && !fake) return ConnectionStatus.unsupported;
      final view = await _safe(
        () => ref.read(deviceCalendarPortProvider).permission(),
      );
      return connectionStateFor(permission: view, enabled: prefs.enabled(id));
    case ConnectionId.location:
      final view = await _safe(
        () async =>
            _locationView(await ref.read(locationReaderProvider).access()),
      );
      return connectionStateFor(permission: view, enabled: prefs.enabled(id));
    case ConnectionId.maps:
      return ConnectionStatus.connected;
    case ConnectionId.googleCalendar:
      return googleCalendarStateFor(
        supported: fake || (!web && ref.read(googleAuthProvider).configured),
        linked: prefs.googleLinked,
        lastCheck: prefs.googleLastCheck,
      );
    case ConnectionId.gmail:
      return mailStateFor(
        supported: fake || (!web && ref.read(googleAuthProvider).configured),
        enabled: fake || ref.read(gmailEnabledProvider),
        linked: prefs.gmailLinked,
        lastCheck: prefs.gmailLastCheck,
      );
    case ConnectionId.outlookMail || ConnectionId.outlookCalendar:
      return mailStateFor(
        supported: fake || (!web && ref.read(microsoftAuthProvider).configured),
        enabled: fake || ref.read(outlookEnabledProvider),
        linked: prefs.microsoftLinked(id),
        lastCheck: prefs.microsoftLastCheck(id),
      );
    case ConnectionId.deviceMail:
      return ConnectionStatus.soon;
  }
}

String _lineFor(Ref ref, ConnectionId id, ConnectionStatus status) {
  final web = ref.read(connectionPlatformProvider) == MapPlatform.web;
  final prefs = ref.read(connectionPrefsProvider);
  if (status == ConnectionStatus.unsupported) {
    if (id == ConnectionId.googleCalendar || id == ConnectionId.gmail) {
      return web ? webGoogleLine : noGoogleSetupLine;
    }
    if (microsoftItems.contains(id)) {
      return web ? webGoogleLine : noMicrosoftSetupLine;
    }
    if (web) return webDeviceLine;
  }
  if (id == ConnectionId.maps) return '${prefs.mapApp.label}으로 열어요';
  final used = prefs.lastUsedAt(id);
  if (status == ConnectionStatus.connected && used != null) {
    return '${status.label} · ${lastUsedLabel(used, now: ref.read(clockProvider)())}';
  }
  return status.label;
}

/// The list both the "내 정보" screen and the [+] sheet show (REQ-002). Opening it never asks for a permission
/// and never uses the network.
final connectionsProvider = FutureProvider<List<ConnectionRow>>((ref) async {
  ref.watch(connectionPrefsProvider);
  return [
    for (final id in ConnectionId.values)
      await () async {
        final status = await connectionStatusOf(ref, id);
        return ConnectionRow(
          info: connectionInfoOf(id),
          status: status,
          line: _lineFor(ref, id, status),
        );
      }(),
  ];
});

// ---------------------------------------------------------------------------------------------------------------
// The gate (REQ-005): nothing is read or written unless the connection is `connected`.

/// A calendar the user connected, with the record name and the port.
class ConnectedCalendar {
  const ConnectedCalendar(
    this.id,
    this.port, {
    this.readIds,
    this.listFailed = false,
  });

  final ConnectionId id;
  final CalendarPort port;

  /// The device calendars that may be read (sync audit 1 M1, REQ-009); null for Google (its primary only).
  final List<String>? readIds;

  /// The device calendar list could not be read (sync audit 2 R1); with nothing stored, nothing is read.
  final bool listFailed;

  /// True when no calendar was chosen to read: nothing is read (adding still works).
  bool get readsNothing => readIds != null && readIds!.isEmpty;

  // @MX:NOTE: [AUTO] Sync audit 1 M1: never `calendarIds: null` for the device (the package reads every
  // calendar, hidden and subscribed ones too); only the chosen ids, or nothing.
  /// The events in `[from, to)` from the chosen calendars only.
  Future<List<CalendarEventView>> read(DateTime from, DateTime to) async =>
      readsNothing ? const [] : port.events(from, to, calendarIds: readIds);

  /// `device`, `google` or `outlook`, the prefix of `connections.calendar.target`.
  String get source => switch (id) {
    ConnectionId.googleCalendar => 'google',
    ConnectionId.outlookCalendar => 'outlook',
    _ => 'device',
  };
}

// @MX:ANCHOR: [AUTO] REQ-005 gate for the calendars: the add button, the overlap lines and the busy ranges read it.
// @MX:REASON: the stored switches are checked first, so an unconnected calendar never touches its adapter.
/// The calendars that are `connected` now (device first). Cheap when none is: no adapter is created.
Future<List<ConnectedCalendar>> connectedCalendars(Ref ref) async {
  final prefs = ref.read(connectionPrefsProvider);
  final deviceOn =
      prefs.enabled(ConnectionId.deviceCalendar) &&
      await connectionStatusOf(ref, ConnectionId.deviceCalendar) ==
          ConnectionStatus.connected;
  final device = deviceOn ? await _deviceReadIds(ref) : null;
  return [
    if (device != null)
      ConnectedCalendar(
        ConnectionId.deviceCalendar,
        ref.read(deviceCalendarPortProvider),
        readIds: device.ids,
        listFailed: device.listFailed,
      ),
    if (prefs.googleLinked &&
        await connectionStatusOf(ref, ConnectionId.googleCalendar) ==
            ConnectionStatus.connected)
      ConnectedCalendar(
        ConnectionId.googleCalendar,
        ref.read(googleCalendarPortProvider),
      ),
    // SPEC-INTG-002 REQ-010: the Outlook default calendar joins on the same terms (OD-8 (A)).
    if (prefs.microsoftLinked(ConnectionId.outlookCalendar) &&
        await connectionStatusOf(ref, ConnectionId.outlookCalendar) ==
            ConnectionStatus.connected)
      ConnectedCalendar(
        ConnectionId.outlookCalendar,
        ref.read(outlookCalendarPortProvider),
      ),
  ];
}

/// The device calendars to read: the stored choice without ids the device no longer has (sync audit 2 R2), or the
/// default (writable, not hidden) when none was stored. When the list cannot be read, the stored choice is used as
/// it is (never cleared) and, with nothing stored, nothing is read ([listFailed], audit 2 R1).
Future<({List<String> ids, bool listFailed})> _deviceReadIds(Ref ref) async {
  final stored = ref.read(connectionPrefsProvider).readCalendarIds;
  List<ReadableCalendar> list;
  try {
    list = await ref.read(deviceCalendarPortProvider).readableCalendars();
  } on Error {
    rethrow;
  } catch (_) {
    return (ids: stored ?? const <String>[], listFailed: true);
  }
  if (stored == null) {
    return (ids: defaultReadCalendarIds(list), listFailed: false);
  }
  final present = {for (final c in list) c.id};
  return (
    ids: [
      for (final id in stored)
        if (present.contains(id)) id,
    ],
    listFailed: false,
  );
}

final connectedCalendarsProvider = FutureProvider<List<ConnectedCalendar>>((
  ref,
) {
  ref.watch(connectionPrefsProvider);
  return connectedCalendars(ref);
});

/// "Is any calendar connected?" for the follow-up buttons (REQ-016).
final hasConnectedCalendarProvider = FutureProvider<bool>(
  (ref) async =>
      (await ref.watch(connectedCalendarsProvider.future)).isNotEmpty,
);

/// REQ-005/008: the place search reads the position through this; with location `off` it reads as unavailable,
/// so the search goes on without coordinates. The OS permission itself is untouched.
class GatedLocationReader implements LocationReader {
  const GatedLocationReader(this._reader, this._enabled);

  final LocationReader _reader;
  final bool Function() _enabled;

  @override
  Future<LocationAccess> access() async =>
      _enabled() ? _reader.access() : LocationAccess.unavailable;

  @override
  Future<LocationAccess> request() async =>
      _enabled() ? _reader.request() : LocationAccess.unavailable;

  @override
  Future<({double lat, double lng})?> readOnce({
    Duration timeLimit = const Duration(seconds: 10),
  }) async => _enabled() ? _reader.readOnce(timeLimit: timeLimit) : null;

  @override
  Future<void> openSettings() => _reader.openSettings();
}

final gatedLocationReaderProvider = Provider<LocationReader>(
  (ref) => GatedLocationReader(
    ref.watch(locationReaderProvider),
    () => ref.read(connectionPrefsProvider).enabled(ConnectionId.location),
  ),
);

/// REQ-005: with contacts `off` the person flow asks for the number instead of reading the address book.
bool contactsEnabled(WidgetRef ref) =>
    ref.read(connectionPrefsProvider).enabled(ConnectionId.deviceContacts);

// ---------------------------------------------------------------------------------------------------------------
// Busy ranges for a new task (REQ-018)

/// The calendar read for busy ranges gives up after this.
const busyReadLimit = Duration(seconds: 2);

// @MX:ANCHOR: [AUTO] REQ-018/024: the one function that decides whether a new task carries busy ranges.
// @MX:REASON: the review mode, a person call, an old server, the switch and an unconnected calendar all give null
// here, before any calendar is read; the ranges are start/end only.
/// The busy ranges for [request], or null when none should be sent. Computed once, before the key is attached.
Future<List<TimeRange>?> busyTimesFor(
  Ref ref,
  NewCallRequest request,
  ServerInfo? server,
) async {
  if (ref.read(fakeConnectionsEnabledProvider)) return null;
  if (request.targetKind == TargetKind.person) return null;
  if (server?.has('busy_times') != true) return null;
  if (!ref.read(connectionPrefsProvider).busyTimesOn) return null;
  try {
    // Sync audit 1 N2: the permission check and the calendar list count against the same 2-second limit.
    return await () async {
      final calendars = [
        for (final c in await connectedCalendars(ref))
          if (!c.readsNothing) c,
      ];
      if (calendars.isEmpty) return null;
      final callTime = request.callAt ?? ref.read(clockProvider)();
      final until = callTime.add(busyWindow);
      final events = await Future.wait([
        for (final c in calendars) c.read(callTime, until),
      ]);
      final ranges = busyRangesFor([
        for (final list in events) ...list,
      ], callTime: callTime);
      return ranges.isEmpty ? null : ranges;
    }().timeout(busyReadLimit);
  } catch (_) {
    return null;
  }
}

/// [busyTimesFor] as a function the calls feature can hold (it may not import the shell's Ref helpers' callers).
final busyTimesSourceProvider =
    Provider<
      Future<List<TimeRange>?> Function(
        NewCallRequest request,
        ServerInfo? server,
      )
    >(
      (ref) =>
          (request, server) => busyTimesFor(ref, request, server),
    );

// ---------------------------------------------------------------------------------------------------------------
// Maps (REQ-011, REQ-012)

/// Opens [place] in the chosen map app; falls back to the Google Maps web link when the app link does not open.
/// Uses the routines' url opener, the one file allowed to import url_launcher.
Future<Uri> openPlaceInMap(
  WidgetRef ref,
  Place place,
  PlaceSearchSource source,
) async {
  final prefs = ref.read(connectionPrefsProvider);
  final link = mapLinkFor(
    prefs.mapApp,
    name: place.name,
    address: place.address,
    kakaoPlaceId: kakaoPlaceIdFor(place, source),
    platform: ref.read(connectionPlatformProvider),
  );
  final opener = ref.read(urlOpenerProvider);
  var opened = await opener.open(link.toString());
  if (!opened) {
    final web = webMapLinkFor(name: place.name, address: place.address);
    if (web != link) opened = await opener.open(web.toString());
  }
  if (opened) {
    await prefs.markUsed(ConnectionId.maps, ref.read(clockProvider)());
  }
  return link;
}

// ---------------------------------------------------------------------------------------------------------------
// Connect and disconnect (REQ-003, REQ-004, REQ-007, REQ-008, REQ-013)

const googleRefusedLine = '권한을 주지 않아 연결하지 않았어요';
const googleFailedLine = 'Google 연결을 마치지 못했어요';
const permissionInSettingsLine = '휴대폰 설정에서 허용해 주세요';
const googleRevokeHintLine = 'Google 계정 설정에서도 콜비 권한을 지울 수 있어요';

/// SPEC-INTG-002 AC-003 c: the Microsoft screen was closed, or a permission / the organisation refused.
const microsoftCancelledLine = 'Microsoft 로그인을 마치지 않아 연결하지 않았어요';
const microsoftRefusedLine = '권한을 받지 못해 연결하지 않았어요. 회사·학교 계정은 조직 정책으로 막힐 수 있어요';
const microsoftFailedLine = 'Microsoft 연결을 마치지 못했어요';

Future<bool> _showLocationConsent(BuildContext context) async {
  final allowed = await showModalBottomSheet<bool>(
    useRootNavigator: true,
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: LocationConsentSheet(
        onContinue: () => Navigator.of(context).pop(true),
      ),
    ),
  );
  return allowed ?? false;
}

/// The consent sheet when the stored sentence version is not the current one (REQ-003).
Future<bool> _consented(
  BuildContext context,
  ConnectionPrefs prefs,
  ConnectionId id,
) async {
  if (prefs.consentVersion(id) == consentVersionFor(id)) return true;
  final info = connectionInfoOf(id);
  final Future<bool> sheet = switch (id) {
    ConnectionId.deviceContacts => showContactsConsentSheet(context),
    ConnectionId.location => _showLocationConsent(context),
    ConnectionId.gmail => showMailConsentSheet(context, info),
    ConnectionId.outlookMail => showMailConsentSheet(
      context,
      info,
      provider: MailConsentProvider.microsoft,
      otherOutlookLinked: prefs.microsoftLinked(ConnectionId.outlookCalendar),
    ),
    ConnectionId.outlookCalendar => showCalendarConsentSheet(
      context,
      info,
      extra: outlookCalendarConsentLines(
        otherOutlookLinked: prefs.microsoftLinked(ConnectionId.outlookMail),
      ),
    ),
    _ => showCalendarConsentSheet(context, info),
  };
  final allowed = await sheet;
  if (allowed) await prefs.setConsent(id, consentVersionFor(id));
  return allowed;
}

PermissionView _fromContacts(ContactsPermission p) => _contactsView(p);

// @MX:NOTE: [AUTO] REQ-003: the app's consent sheet always comes before the OS dialog or the Google screen; the
// permission is asked only after [연결하기]. Returns a sentence to show, or null when it simply connected.
/// [연결] on a connection's detail.
Future<String?> connectConnection(
  BuildContext context,
  WidgetRef ref,
  ConnectionId id,
) async {
  final prefs = ref.read(connectionPrefsProvider);
  if (!await _consented(context, prefs, id)) return null;
  try {
    if (googleItems.contains(id)) {
      // SPEC-INTG-002 REQ-002: each Google item asks only for its own scope; a second item reuses the account.
      final gmail = id == ConnectionId.gmail;
      final scope = gmail ? gmailReadonlyScope : googleCalendarScope;
      Future<void> link(bool on) =>
          gmail ? prefs.setGmailLinked(on) : prefs.setGoogleLinked(on);
      final auth = ref.read(boundGoogleAuthProvider);
      final other = otherGoogleItem(id)!;
      final signedIn = other == ConnectionId.gmail
          ? prefs.gmailLinked
          : prefs.googleLinked;
      if (!signedIn) {
        try {
          await auth.authenticate(scopeHint: [scope]);
        } catch (_) {
          await link(false);
          return googleFailedLine;
        }
      }
      if (!await auth.authorize([scope])) {
        await link(false);
        return googleRefusedLine;
      }
      await link(true);
      await (gmail ? prefs.setGmailCheck : prefs.setGoogleCheck)(
        GoogleCheck.ok,
      );
      return null;
    }
    if (microsoftItems.contains(id)) {
      return await _connectMicrosoft(ref, prefs, id);
    }
    final PermissionView view;
    switch (id) {
      case ConnectionId.deviceContacts:
        final port = ref.read(contactsPortProvider);
        view = _fromContacts(await port.request());
      case ConnectionId.deviceCalendar:
        final port = ref.read(deviceCalendarPortProvider);
        view = await port.request();
      case ConnectionId.location:
        final reader = ref.read(locationReaderProvider);
        view = _locationView(await reader.request());
      default:
        return null;
    }
    if (view == PermissionView.granted) {
      await prefs.setEnabled(id, true);
      // Sync audit 1 M1: the first connection chooses the writable calendars that are not hidden.
      if (id == ConnectionId.deviceCalendar && prefs.readCalendarIds == null) {
        try {
          await prefs.setReadCalendarIds(
            defaultReadCalendarIds(
              await ref.read(deviceCalendarPortProvider).readableCalendars(),
            ),
          );
        } catch (_) {}
      }
      return null;
    }
    return view == PermissionView.permanentlyDenied
        ? permissionInSettingsLine
        : null;
  } finally {
    ref.invalidate(connectionsProvider);
  }
}

// @MX:NOTE: [AUTO] SPEC-INTG-002 OD-7 (A): the first Outlook item signs in with its own permission; the second asks
// the same account for its one permission only (incremental consent). The two switches stay apart.
Future<String?> _connectMicrosoft(
  WidgetRef ref,
  ConnectionPrefs prefs,
  ConnectionId id,
) async {
  final mail = id == ConnectionId.outlookMail;
  final auth = ref.read(microsoftAuthProvider);
  final other = otherMicrosoftItem(id)!;
  try {
    if (prefs.microsoftLinked(other)) {
      await auth.addScopes([mail ? outlookMailScope : outlookCalendarScope]);
    } else {
      await auth.signIn(mail ? outlookMailScopes : outlookCalendarScopes);
    }
  } on MicrosoftSignInException catch (e) {
    await prefs.setMicrosoftLinked(id, false);
    return switch (e.kind) {
      MicrosoftSignInFailure.cancelled => microsoftCancelledLine,
      MicrosoftSignInFailure.refused => microsoftRefusedLine,
      MicrosoftSignInFailure.failed => microsoftFailedLine,
    };
  } catch (_) {
    await prefs.setMicrosoftLinked(id, false);
    return microsoftFailedLine;
  }
  await prefs.setMicrosoftLinked(id, true);
  await prefs.setMicrosoftCheck(id, GoogleCheck.ok);
  return null;
}

/// SPEC-INTG-002 OD-14 (A): the Google items share one grant.
const googleItems = {ConnectionId.googleCalendar, ConnectionId.gmail};

/// SPEC-INTG-002 OD-14 (A): the Outlook items share one Microsoft sign-in but switch off apart.
const microsoftItems = {ConnectionId.outlookMail, ConnectionId.outlookCalendar};

/// The other Outlook item, or null outside Microsoft.
ConnectionId? otherMicrosoftItem(ConnectionId id) => switch (id) {
  ConnectionId.outlookMail => ConnectionId.outlookCalendar,
  ConnectionId.outlookCalendar => ConnectionId.outlookMail,
  _ => null,
};

/// SPEC-INTG-002 REQ-004 / AC-004 c: the consent stays on the Microsoft account until the user removes it there.
const microsoftAccountLine = 'Microsoft 계정의 앱 권한 화면에서 콜비를 지워야 완전히 끊어져요';

/// "그러면 Outlook 캘린더도 함께 끊겨요" / "그러면 Outlook 메일도 함께 끊겨요": removing Kolbi on the account page is
/// per app, so the other Outlook item ends there too (OD-14 (A) (6)).
String microsoftTogetherLine(ConnectionId other) =>
    '그러면 ${connectionInfoOf(other).title}도 함께 끊겨요';

/// The other Google item, or null for a connection outside Google.
ConnectionId? otherGoogleItem(ConnectionId id) => switch (id) {
  ConnectionId.googleCalendar => ConnectionId.gmail,
  ConnectionId.gmail => ConnectionId.googleCalendar,
  _ => null,
};

/// SPEC-INTG-002 AC-004 a: "Google 캘린더도 함께 끊겨요" / "Gmail도 함께 끊겨요".
String googleTogetherLine(ConnectionId other) =>
    '${other == ConnectionId.gmail ? 'Gmail' : 'Google 캘린더'}도 함께 끊겨요';

// @MX:ANCHOR: [AUTO] The one disconnect path; Google revokes the whole grant, so both Google items end together.
// @MX:REASON: OD-14 (A) — Google's revoke drops every scope; leaving the other item "connected" would show a link
// that no longer works.
// @MX:SPEC: SPEC-INTG-002 REQ-004
/// [연결 끊기] after the confirmation (REQ-004, OD-9). Device connections only switch off (the OS permission
/// stays, [설정 열기] is shown); Google tries to revoke and forgets the link whatever happens. Consent is kept.
/// Returns a hint to show, or null.
Future<String?> disconnectConnection(WidgetRef ref, ConnectionId id) async {
  final prefs = ref.read(connectionPrefsProvider);
  String? hint;
  if (googleItems.contains(id)) {
    try {
      await ref.read(boundGoogleAuthProvider).disconnect();
    } catch (_) {
      hint = googleRevokeHintLine;
    }
    await prefs.setGoogleLinked(false);
    await prefs.setGoogleCheck(GoogleCheck.none);
    await prefs.setGmailLinked(false);
    await prefs.setGmailCheck(GoogleCheck.none);
  } else if (microsoftItems.contains(id)) {
    // OD-14 (A): one item only forgets its own switch; the device sign-in is cleared when both are off.
    await prefs.setMicrosoftLinked(id, false);
    await prefs.setMicrosoftCheck(id, GoogleCheck.none);
    if (!prefs.microsoftLinked(otherMicrosoftItem(id)!)) {
      try {
        await ref.read(microsoftAuthProvider).signOut();
      } catch (_) {
        // Best effort: the switches are already off, so nothing reads the mailbox or the calendar again.
      }
    }
    ref.invalidate(connectedCalendarsProvider);
  } else {
    await prefs.setEnabled(id, false);
  }
  ref.invalidate(connectionsProvider);
  return hint;
}

/// [설정 열기] for a device connection.
Future<void> openConnectionSettings(WidgetRef ref, ConnectionId id) async {
  try {
    switch (id) {
      case ConnectionId.deviceContacts:
        await ref.read(contactsPortProvider).openSettings();
      case ConnectionId.deviceCalendar:
        await ref.read(deviceCalendarPortProvider).openSettings();
      case ConnectionId.location:
        await ref.read(locationReaderProvider).openSettings();
      default:
        break;
    }
  } catch (_) {}
}

/// REQ-014: the Google detail checks once when it opens (the list never does).
Future<void> checkGoogleOnce(WidgetRef ref) async {
  final prefs = ref.read(connectionPrefsProvider);
  if (!prefs.googleLinked) return;
  final port = ref.read(googleCalendarPortProvider);
  if (port is GoogleCalendarAdapter) await port.check();
  ref.invalidate(connectionsProvider);
}

/// SPEC-INTG-002: the Gmail detail checks once when it opens, the same way.
Future<void> checkGmailOnce(WidgetRef ref) async {
  final prefs = ref.read(connectionPrefsProvider);
  if (!prefs.gmailLinked) return;
  final port = ref.read(gmailMailPortProvider);
  if (port is GmailMailAdapter) await port.check();
  ref.invalidate(connectionsProvider);
}

/// SPEC-INTG-002: the Outlook detail checks once when it opens (mail or calendar).
Future<void> checkOutlookOnce(WidgetRef ref, ConnectionId id) async {
  final prefs = ref.read(connectionPrefsProvider);
  if (!prefs.microsoftLinked(id)) return;
  if (id == ConnectionId.outlookMail) {
    final port = ref.read(outlookMailPortProvider);
    if (port is GraphMailAdapter) await port.check();
  } else {
    final port = ref.read(outlookCalendarPortProvider);
    if (port is OutlookCalendarAdapter) await port.check();
  }
  ref.invalidate(connectionsProvider);
}

/// SPEC-INTG-002 OD-14: whether the other Outlook item is linked now (the sheets then add the "함께" line).
bool otherMicrosoftLinked(WidgetRef ref, ConnectionId id) =>
    switch (otherMicrosoftItem(id)) {
      final other? => ref.read(connectionPrefsProvider).microsoftLinked(other),
      null => false,
    };

/// OD-14 (A): opens a Microsoft account page where Kolbi's consent is removed (the routines' url opener).
Future<void> openMicrosoftConsentPage(WidgetRef ref, {required bool work}) =>
    ref
        .read(urlOpenerProvider)
        .open(work ? microsoftWorkAppsUrl : microsoftPersonalConsentUrl);

/// SPEC-INTG-002 OD-14: whether the other Google item is linked now (the confirm sheet then says it ends too).
bool otherGoogleLinked(WidgetRef ref, ConnectionId id) {
  final prefs = ref.read(connectionPrefsProvider);
  return switch (otherGoogleItem(id)) {
    ConnectionId.gmail => prefs.gmailLinked,
    ConnectionId.googleCalendar => prefs.googleLinked,
    _ => false,
  };
}

/// The calendars an event can go to: the device ones, then Google's primary, then Outlook's default (REQ-009,
/// REQ-015, SPEC-INTG-002 REQ-010).
Future<List<({String target, String name})>> calendarTargets(
  WidgetRef ref,
) async {
  final calendars = await ref.read(connectedCalendarsProvider.future);
  return [
    for (final c in calendars)
      for (final w in await c.port.calendars().catchError(
        (Object _) => const <WritableCalendar>[],
      ))
        (target: '${c.source}:${w.id}', name: w.name),
  ];
}

// ---------------------------------------------------------------------------------------------------------------
// Adding an event (REQ-016): the calls feature reaches the connections feature's sheet through the shell.

/// Opens the preview of [task]'s appointment; [onIcs] shares the `.ics` file when adding fails.
Future<void> openCalendarAddSheet(
  BuildContext context,
  CallTask task, {
  required Future<void> Function() onIcs,
  VoidCallback? onAdded,
}) => openCalendarAddSheetFor(
  context,
  calendarEventDraftFor(task),
  onIcs: onIcs,
  onAdded: onAdded,
);

/// SPEC-INTG-002 REQ-018: the one entry to the add sheet, for any draft (a call's appointment or a mail item).
Future<void> openCalendarAddSheetFor(
  BuildContext context,
  CalendarEventDraft? draft, {
  required Future<void> Function() onIcs,
  VoidCallback? onAdded,
}) => showModalBottomSheet<void>(
  useRootNavigator: true,
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) =>
      CalendarAddSheet(draft: draft, onIcs: onIcs, onAdded: onAdded),
);

/// SPEC-CHAT-003 REQ-014: whether [taskId]'s appointment was already put into a calendar on this device.
bool calendarAddedFor(WidgetRef ref, String taskId) =>
    ref.read(connectionPrefsProvider).addedTaskIds.contains(taskId);

/// SPEC-CHAT-003 REQ-014: no calendar connected — connect one, or get the `.ics` file. Never blocks.
Future<void> showNoCalendarSheet(
  BuildContext context, {
  required VoidCallback onConnect,
  required Future<void> Function() onIcs,
}) => showModalBottomSheet<void>(
  useRootNavigator: true,
  context: context,
  showDragHandle: true,
  builder: (sheet) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.lg,
        0,
        AppSpace.lg,
        AppSpace.lg,
      ),
      child: Column(
        key: const Key('chat-no-calendar-sheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('연결된 캘린더가 없어요', style: Theme.of(sheet).textTheme.titleMedium),
          const SizedBox(height: AppSpace.md),
          FilledButton(
            key: const Key('chat-no-calendar-connect'),
            onPressed: () {
              Navigator.of(sheet).pop();
              onConnect();
            },
            child: const Text('캘린더 연결하기'),
          ),
          const SizedBox(height: AppSpace.sm),
          OutlinedButton(
            key: const Key('chat-no-calendar-ics'),
            onPressed: () async {
              Navigator.of(sheet).pop();
              await onIcs();
            },
            child: const Text('일정 파일 받기'),
          ),
        ],
      ),
    ),
  ),
);

/// SPEC-CHAT-003 REQ-017 (R0): the callee in the chosen map app by name — no place ID, so a search link.
Future<Uri> openTargetInMap(WidgetRef ref, String name) =>
    openPlaceInMap(ref, Place(id: '', name: name), PlaceSearchSource.unknown);

/// Sync audit 1 N1: the chat's contacts consent sheet counts as the connection's consent too, so the connections
/// screen does not show the same sheet again.
Future<void> recordContactsConsent(WidgetRef ref) => ref
    .read(connectionPrefsProvider)
    .setConsent(ConnectionId.deviceContacts, contactsConsentVersion);

/// Every device calendar for the "쓸 캘린더" choice; empty when it cannot be read.
/// Null when the list cannot be read (sync audit 2 R1).
Future<List<ReadableCalendar>?> deviceReadableCalendars(WidgetRef ref) async {
  try {
    return await ref.read(deviceCalendarPortProvider).readableCalendars();
  } on Error {
    rethrow;
  } catch (_) {
    return null;
  }
}
