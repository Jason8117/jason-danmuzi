// SPEC-INTG-001 AC-005 (gate), AC-006 (device records), AC-018 (busy ranges conditions), AC-022 (web), AC-024
// (review mode selection): the shell's connection rules, without widgets.
import 'package:callmate/core/clock.dart';
import 'package:callmate/core/config/app_settings.dart';
import 'package:callmate/features/assistant/contacts/contacts_port.dart';
import 'package:callmate/features/connections/calendar/calendar_port.dart';
import 'package:callmate/features/connections/calendar/outlook_calendar_adapter.dart';
import 'package:callmate/features/connections/mail/graph_mail_adapter.dart';
import 'package:callmate/features/connections/microsoft_auth.dart';
import 'package:callmate/features/places/location/location_reader.dart';
import 'package:callmate/shell/connections.dart';
import 'package:callmate/shell/place_search.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:kolbi_core/kolbi_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_connections.dart';
import 'support/fake_contacts.dart';
import 'support/fake_location_reader.dart';

/// 2026-12-02 10:00 Seoul.
final now = seoulToUtc(2026, 12, 2, 10, 0);

const business = NewCallRequest(
  targetName: '강남 미용실',
  phoneNumber: '+8225551234',
  goal: '커트 예약',
  language: CallLanguage.ko,
  requesterName: '김민수',
  targetKind: TargetKind.business,
);

const withBusy = ServerInfo(
  realCalls: false,
  brain: 'heuristic',
  features: {'idempotency', 'busy_times'},
);

class Harness {
  Harness(this.container, this.device, this.google, this.prefs);
  final ProviderContainer container;
  final ScriptedCalendar device;
  final ScriptedCalendar google;
  final SharedPreferences prefs;

  Future<List<TimeRange>?> busy(NewCallRequest r, [ServerInfo? s = withBusy]) =>
      container.read(busyTimesSourceProvider)(r, s);

  ConnectionPrefs get records => container.read(connectionPrefsProvider);
}

Future<Harness> harness({
  Map<String, Object> prefs = const {},
  PermissionView devicePermission = PermissionView.granted,
  bool fake = false,
  MapPlatform platform = MapPlatform.android,
  List<CalendarEventView>? events,
  ScriptedGoogleAuth? auth,
  LocationReader? location,
  List<Override> overrides = const [],
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final shared = await SharedPreferences.getInstance();
  final device = ScriptedCalendar(status: devicePermission, items: events);
  final google = ScriptedCalendar();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(shared),
      clockProvider.overrideWithValue(() => now),
      contactsPortProvider.overrideWithValue(FakeContacts()),
      locationReaderProvider.overrideWithValue(
        location ?? FakeLocationReader(),
      ),
      deviceCalendarPortProvider.overrideWithValue(device),
      googleAuthProvider.overrideWithValue(auth ?? ScriptedGoogleAuth()),
      googleCalendarPortProvider.overrideWithValue(google),
      fakeConnectionsEnabledProvider.overrideWithValue(fake),
      connectionPlatformProvider.overrideWithValue(platform),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);
  return Harness(container, device, google, shared);
}

CalendarEventView ev(int day, int h1, int h2, [String title = '팀 회의']) =>
    CalendarEventView(
      start: seoulToUtc(2026, 12, day, h1, 0),
      end: seoulToUtc(2026, 12, day, h2, 0),
      title: title,
    );

void main() {
  test('useFakeConnections: (true,false) on, (true,true) and (false,false) off (AC-024)', () {
    expect(useFakeConnections(flag: true, release: false), isTrue);
    expect(useFakeConnections(flag: true, release: true), isFalse);
    expect(useFakeConnections(flag: false, release: false), isFalse);
  });

  group('busy ranges for a new task (AC-018 conditions)', () {
    test('connected device calendar: start/end only, no title anywhere in the body', () async {
      final h = await harness(
        prefs: {'connections.deviceCalendar.enabled': true},
        events: [ev(5, 14, 15), ev(5, 14, 16, '치과'), ev(2, 9, 11, '진행 중')],
      );
      final ranges = await h.busy(business);
      expect(ranges, [
        TimeRange(start: now, end: seoulToUtc(2026, 12, 2, 11, 0)),
        TimeRange(
          start: seoulToUtc(2026, 12, 5, 14, 0),
          end: seoulToUtc(2026, 12, 5, 16, 0),
        ),
      ]);
      final body = business.withBusyTimes(ranges).toJson().toString();
      expect(body, isNot(contains('팀 회의')));
      expect(body, isNot(contains('치과')));
      expect(h.device.reads, 1);
    });

    // AC-009 contract: a port returns each occurrence of a weekly event in the range; both become busy ranges.
    test(
      'a weekly event expanded by the port gives one range per occurrence',
      () async {
        final h = await harness(
          prefs: {'connections.deviceCalendar.enabled': true},
          events: [ev(4, 9, 10, '주간 회의'), ev(11, 9, 10, '주간 회의')],
        );
        expect(await h.busy(business), [
          TimeRange(
            start: seoulToUtc(2026, 12, 4, 9, 0),
            end: seoulToUtc(2026, 12, 4, 10, 0),
          ),
          TimeRange(
            start: seoulToUtc(2026, 12, 11, 9, 0),
            end: seoulToUtc(2026, 12, 11, 10, 0),
          ),
        ]);
      },
    );

    test('a request without targetKind counts as a business', () async {
      final h = await harness(
        prefs: {'connections.deviceCalendar.enabled': true},
        events: [ev(5, 14, 15)],
      );
      const unknown = NewCallRequest(
        targetName: 'x',
        phoneNumber: '+8225551234',
        goal: 'g',
        language: CallLanguage.ko,
        requesterName: '김민수',
      );
      expect(await h.busy(unknown), isNotNull);
    });

    test('a scheduled call reads from callAt', () async {
      final callAt = now.add(const Duration(days: 20));
      final h = await harness(
        prefs: {'connections.deviceCalendar.enabled': true},
        events: [
          CalendarEventView(
            start: now.add(const Duration(days: 3)),
            end: now.add(const Duration(days: 3, hours: 1)),
            title: 'a',
          ),
          CalendarEventView(
            start: callAt.add(const Duration(days: 2)),
            end: callAt.add(const Duration(days: 2, hours: 1)),
            title: 'b',
          ),
        ],
      );
      final scheduled = NewCallRequest(
        targetName: 'x',
        phoneNumber: '+8225551234',
        goal: 'g',
        language: CallLanguage.ko,
        requesterName: '김민수',
        callAt: callAt,
      );
      expect(
        (await h.busy(scheduled))!.single.start,
        callAt.add(const Duration(days: 2)),
      );
    });

    final none = <String, Future<List<TimeRange>?> Function()>{
      'a person call': () async {
        final h = await harness(
          prefs: {'connections.deviceCalendar.enabled': true},
          events: [ev(5, 14, 15)],
        );
        const person = NewCallRequest(
          targetName: '엄마',
          phoneNumber: '+821012345678',
          goal: 'g',
          language: CallLanguage.ko,
          requesterName: '김민수',
          targetKind: TargetKind.person,
        );
        final r = await h.busy(person);
        expect(h.device.reads, 0);
        return r;
      },
      'a server without busy_times': () async {
        final h = await harness(
          prefs: {'connections.deviceCalendar.enabled': true},
          events: [ev(5, 14, 15)],
        );
        final r = await h.busy(
          business,
          const ServerInfo(
            realCalls: false,
            brain: 'heuristic',
            features: {'idempotency'},
          ),
        );
        expect(h.device.reads, 0);
        return r;
      },
      'the switch off': () async {
        final h = await harness(
          prefs: {
            'connections.deviceCalendar.enabled': true,
            'connections.calendar.busyTimes': false,
          },
          events: [ev(5, 14, 15)],
        );
        final r = await h.busy(business);
        expect(h.device.reads, 0);
        return r;
      },
      'the calendar off (AC-005 b)': () async {
        final h = await harness(
          prefs: {'connections.deviceCalendar.enabled': false},
          events: [ev(5, 14, 15)],
        );
        final r = await h.busy(business);
        expect(h.device.reads, 0);
        expect(h.device.permissionCalls, 0);
        return r;
      },
      'a read failure': () async {
        final h = await harness(
          prefs: {'connections.deviceCalendar.enabled': true},
          events: [ev(5, 14, 15)],
        );
        h.device.failWith = const CalendarFailure(
          CalendarFailureKind.permission,
        );
        return h.busy(business);
      },
      'the review mode, even on a live server (AC-024)': () async {
        final h = await harness(
          prefs: {'connections.deviceCalendar.enabled': true},
          fake: true,
          events: [ev(5, 14, 15)],
        );
        final live = const ServerInfo(
          realCalls: true,
          brain: 'llm',
          mode: 'live',
          features: {'busy_times'},
        );
        final r = await h.busy(business, live);
        expect(h.device.reads, 0);
        return r;
      },
    };
    for (final entry in none.entries) {
      test('no busy ranges for ${entry.key}', () async {
        expect(await entry.value(), isNull);
      });
    }

    testWidgets('a read longer than 2 seconds gives up (fake time)', (
      tester,
    ) async {
      final h = await tester.runAsync(
        () => harness(
          prefs: {'connections.deviceCalendar.enabled': true},
          events: [ev(5, 14, 15)],
        ),
      );
      h!.device.readDelay = const Duration(seconds: 3);
      List<TimeRange>? result = [];
      var done = false;
      h.busy(business).then((r) {
        result = r;
        done = true;
      });
      await tester.pump(const Duration(milliseconds: 1900));
      expect(done, isFalse);
      await tester.pump(const Duration(milliseconds: 200));
      expect(done, isTrue);
      expect(result, isNull);
      await tester.pump(const Duration(seconds: 2));
    });
  });

  // SPEC-INTG-001 sync audit 1 M1: the device calendar is read only from the chosen calendars (REQ-009).
  group('chosen device calendars (audit 1 M1)', () {
    const readable = [
      ReadableCalendar(id: 'personal', name: '개인'),
      ReadableCalendar(id: 'holidays', name: '대한민국 공휴일', readOnly: true),
      ReadableCalendar(id: 'hidden', name: '숨긴 캘린더', hidden: true),
      ReadableCalendar(id: 'work', name: '회사'),
    ];

    test('default choice: writable calendars that are not hidden', () {
      expect(defaultReadCalendarIds(readable), ['personal', 'work']);
    });

    test('busy ranges read only the stored ids', () async {
      final h = await harness(
        prefs: {
          'connections.deviceCalendar.enabled': true,
          'connections.deviceCalendar.readIds': ['work'],
        },
        events: [ev(5, 14, 15)],
      );
      h.device.readableList = readable;
      await h.busy(business);
      expect(h.device.readIds, [
        ['work'],
      ]);
    });

    test(
      'nothing stored yet: the default choice, never null (all calendars)',
      () async {
        final h = await harness(
          prefs: {'connections.deviceCalendar.enabled': true},
          events: [ev(5, 14, 15)],
        );
        h.device.readableList = readable;
        await h.busy(business);
        expect(h.device.readIds, [
          ['personal', 'work'],
        ]);
      },
    );

    test('an empty choice reads nothing and sends no busy ranges', () async {
      final h = await harness(
        prefs: {
          'connections.deviceCalendar.enabled': true,
          'connections.deviceCalendar.readIds': <String>[],
        },
        events: [ev(5, 14, 15)],
      );
      expect(await h.busy(business), isNull);
      expect(h.device.reads, 0);
    });
  });

  // Sync audit 2 R2: stored ids that are no longer on the device are left out when reading; when the list cannot be
  // read, the stored choice is used as it is and never cleared.
  group('stale calendar ids (audit 2 R2)', () {
    test('ids missing from the device list are not read', () async {
      final h = await harness(
        prefs: {
          'connections.deviceCalendar.enabled': true,
          'connections.deviceCalendar.readIds': ['work', 'gone'],
        },
        events: [ev(5, 14, 15)],
      );
      h.device.readableList = const [ReadableCalendar(id: 'work', name: '회사')];
      await h.busy(business);
      expect(h.device.readIds, [
        ['work'],
      ]);
      expect(h.prefs.getStringList('connections.deviceCalendar.readIds'), [
        'work',
        'gone',
      ]);
    });

    test(
      'a list that cannot be read keeps the stored ids as they are',
      () async {
        final h = await harness(
          prefs: {
            'connections.deviceCalendar.enabled': true,
            'connections.deviceCalendar.readIds': ['work', 'gone'],
          },
          events: [ev(5, 14, 15)],
        );
        h.device.readableFailWith = const CalendarFailure(
          CalendarFailureKind.server,
        );
        await h.busy(business);
        expect(h.device.readIds, [
          ['work', 'gone'],
        ]);
        expect(h.prefs.getStringList('connections.deviceCalendar.readIds'), [
          'work',
          'gone',
        ]);
      },
    );
  });

  // Audit 1 N2: the permission check counts against the same 2-second limit as the read.
  testWidgets('a slow permission check also gives up within 2 seconds', (
    tester,
  ) async {
    final h = await tester.runAsync(
      () => harness(
        prefs: {'connections.deviceCalendar.enabled': true},
        events: [ev(5, 14, 15)],
      ),
    );
    h!.device.permissionDelay = const Duration(seconds: 3);
    List<TimeRange>? result = [];
    var done = false;
    h.busy(business).then((r) {
      result = r;
      done = true;
    });
    await tester.pump(const Duration(milliseconds: 2100));
    expect(done, isTrue);
    expect(result, isNull);
    await tester.pump(const Duration(seconds: 2));
  });

  group('states (REQ-001, REQ-022)', () {
    Future<Map<ConnectionId, ConnectionRow>> rows(Harness h) async => {
      for (final row in await h.container.read(connectionsProvider.future))
        row.id: row,
    };

    test('on the web the device rows and Google read as phone-only, location as today', () async {
      final h = await harness(platform: MapPlatform.web);
      final r = await rows(h);
      for (final id in [
        ConnectionId.deviceContacts,
        ConnectionId.deviceCalendar,
        ConnectionId.deviceMail,
      ]) {
        expect(r[id]!.status, ConnectionStatus.unsupported);
        expect(r[id]!.line, '휴대폰 앱에서만 쓸 수 있어요');
      }
      expect(r[ConnectionId.googleCalendar]!.line, '휴대폰 앱에서 연결해 주세요');
      expect(r[ConnectionId.location]!.status, ConnectionStatus.notConnected);
      expect(h.device.permissionCalls, 0);
    });

    test('a build without the Google client id reads as unsupported with a setup line', () async {
      final h = await harness(auth: ScriptedGoogleAuth()..configured = false);
      final row = (await rows(h))[ConnectionId.googleCalendar]!;
      expect(row.status, ConnectionStatus.unsupported);
      expect(row.line, '이 빌드에는 Google 연결 설정이 없어요');
    });

    test('Google needsReauth comes from the stored check only, without any network', () async {
      final auth = ScriptedGoogleAuth();
      final h = await harness(
        prefs: {
          'connections.google.linked': true,
          'connections.google.lastCheck': 'failed',
        },
        auth: auth,
      );
      expect(
        (await rows(h))[ConnectionId.googleCalendar]!.status,
        ConnectionStatus.needsReauth,
      );
      expect(auth.silentCalls, 0);
    });

    test('a connected row shows the last use (REQ-002)', () async {
      final h = await harness(
        prefs: {
          'connections.deviceCalendar.enabled': true,
          'connections.deviceCalendar.lastUsedAt': seoulToUtc(
            2026,
            12,
            2,
            9,
            5,
          ).toIso8601String(),
        },
      );
      expect(
        (await rows(h))[ConnectionId.deviceCalendar]!.line,
        '연결됨 · 오늘 오전 9:05에 씀',
      );
    });
  });

  group('location gate (REQ-005, REQ-008)', () {
    test(
      'with location off the place search reads nothing and asks nothing',
      () async {
        final reader = FakeLocationReader(state: LocationAccess.granted);
        final h = await harness(
          prefs: {'connections.location.enabled': false},
          location: reader,
        );
        final gated = h.container.read(gatedLocationReaderProvider);
        expect(await gated.access(), LocationAccess.unavailable);
        expect(await gated.readOnce(), isNull);
        expect(await gated.request(), LocationAccess.unavailable);
        expect(reader.readCalls + reader.requestCalls + reader.accessCalls, 0);
      },
    );
  });

  test('device records use the connections. prefix and hold no titles or tokens (AC-006)', () async {
    final h = await harness();
    final records = h.records;
    await records.setEnabled(ConnectionId.deviceCalendar, true);
    await records.setConsent(
      ConnectionId.deviceCalendar,
      calendarConsentVersion,
    );
    await records.markUsed(ConnectionId.deviceCalendar, now);
    await records.setCalendarTarget('device:personal');
    await records.setMapApp(MapApp.google);
    await records.addTaskId('task-1');
    await records.setGoogleLinked(true);
    await records.setGoogleCheck(GoogleCheck.ok);
    final keys = h.prefs.getKeys();
    expect(
      keys.every((k) => k.startsWith('connections.')),
      isTrue,
      reason: '$keys',
    );
    final values = [for (final k in keys) h.prefs.get(k).toString()].join(' ');
    expect(values, isNot(contains('팀 회의')));
    expect(values, isNot(contains('Bearer')));
    expect(values, isNot(contains('@')));
  });

  // SPEC-INTG-002 AC-001 e, AC-010 a/b, OD-4: the Outlook rows and the Outlook default calendar in the shell.
  // Nit 2: a silent Microsoft token failure is "reconnect" when only an interactive sign-in can fix it; only the
  // ones that pass by themselves read as "not reached".
  group('silent Microsoft token failures (msal_auth 3.5.3 kinds)', () {
    test('interaction or a missing permission → reauth', () {
      for (final kind in [
        MsalFailureKind.uiRequired,
        MsalFailureKind.noCurrentAccount,
        MsalFailureKind.declinedScope,
        MsalFailureKind.userCancel,
        MsalFailureKind.protectionPolicyRequired,
        MsalFailureKind.workplaceJoinRequired,
        MsalFailureKind.insufficientDeviceStrength,
      ]) {
        expect(
          silentMsalFailure(kind),
          MicrosoftSilentFailure.reauth,
          reason: kind.name,
        );
      }
      for (final code in [
        'access_denied',
        'unauthorized_client',
        'invalid_scope',
        'invalid_grant',
        'interaction_required',
        'consent_required',
      ]) {
        expect(
          silentMsalFailure(
            MsalFailureKind.service,
            errorCode: code,
            httpStatus: 400,
          ),
          MicrosoftSilentFailure.reauth,
          reason: code,
        );
      }
      expect(
        silentMsalFailure(
          MsalFailureKind.service,
          errorCode: 'unknown_error',
          httpStatus: 401,
        ),
        MicrosoftSilentFailure.reauth,
      );
      expect(
        silentMsalFailure(MsalFailureKind.client, errorCode: 'user_mismatch'),
        MicrosoftSilentFailure.reauth,
      );
    });

    test('the service or the network not answering → network', () {
      for (final (code, status) in [
        ('service_not_available', 503),
        ('request_timeout', 0),
        ('unknown_error', 500),
      ]) {
        expect(
          silentMsalFailure(
            MsalFailureKind.service,
            errorCode: code,
            httpStatus: status,
          ),
          MicrosoftSilentFailure.network,
          reason: code,
        );
      }
      for (final code in ['device_network_not_available', 'io_error']) {
        expect(
          silentMsalFailure(MsalFailureKind.client, errorCode: code),
          MicrosoftSilentFailure.network,
          reason: code,
        );
      }
      for (final kind in [
        MsalFailureKind.server,
        MsalFailureKind.internal,
        MsalFailureKind.other,
      ]) {
        expect(
          silentMsalFailure(kind),
          MicrosoftSilentFailure.network,
          reason: kind.name,
        );
      }
    });
  });

  group('Outlook (SPEC-INTG-002)', () {
    const outlookOn = <String, Object>{
      'connections.outlookCalendar.linked': true,
      'connections.outlookCalendar.lastCheck': 'ok',
    };

    Future<Map<ConnectionId, ConnectionRow>> rows(Harness h) async => {
      for (final row in await h.container.read(connectionsProvider.future))
        row.id: row,
    };

    test('AC-001 e: no Microsoft client id → unsupported with the setup line; the web says phone only', () async {
      final h = await harness(prefs: outlookOn);
      final r = await rows(h);
      for (final id in [
        ConnectionId.outlookMail,
        ConnectionId.outlookCalendar,
      ]) {
        expect(r[id]!.status, ConnectionStatus.unsupported);
        expect(r[id]!.line, noMicrosoftSetupLine);
      }
      final web = await harness(
        platform: MapPlatform.web,
        overrides: [
          microsoftAuthProvider.overrideWithValue(ScriptedMicrosoftAuth()),
        ],
      );
      expect(
        (await rows(web))[ConnectionId.outlookMail]!.line,
        '휴대폰 앱에서 연결해 주세요',
      );
      // Unsupported: the calendar never joins the busy ranges, even when linked.
      expect(
        await h.container.read(connectedCalendarsProvider.future),
        isEmpty,
      );
    });

    test('OD-4: a release build without KOLBI_OUTLOOK_ENABLED reads Outlook as soon', () async {
      final h = await harness(
        overrides: [
          microsoftAuthProvider.overrideWithValue(ScriptedMicrosoftAuth()),
          outlookEnabledProvider.overrideWithValue(false),
        ],
      );
      final r = await rows(h);
      expect(r[ConnectionId.outlookMail]!.status, ConnectionStatus.soon);
      expect(r[ConnectionId.outlookCalendar]!.status, ConnectionStatus.soon);
    });

    test('AC-010 b: the Outlook default calendar feeds busy ranges (start/end only) next to the device', () async {
      final outlook = ScriptedCalendar(items: [ev(3, 13, 14, 'Outlook 회의')]);
      final h = await harness(
        prefs: {'connections.deviceCalendar.enabled': true, ...outlookOn},
        events: [ev(5, 14, 15)],
        overrides: [
          microsoftAuthProvider.overrideWithValue(ScriptedMicrosoftAuth()),
          outlookCalendarPortProvider.overrideWithValue(outlook),
        ],
      );
      final calendars = await h.container.read(
        connectedCalendarsProvider.future,
      );
      expect(calendars.map((c) => c.source), ['device', 'outlook']);
      final ranges = await h.busy(business);
      expect(ranges, [
        TimeRange(
          start: seoulToUtc(2026, 12, 3, 13, 0),
          end: seoulToUtc(2026, 12, 3, 14, 0),
        ),
        TimeRange(
          start: seoulToUtc(2026, 12, 5, 14, 0),
          end: seoulToUtc(2026, 12, 5, 15, 0),
        ),
      ]);
      expect(
        business.withBusyTimes(ranges).toJson().toString(),
        isNot(contains('Outlook 회의')),
      );
      expect(outlook.reads, 1);
    });

    test('AC-010 b: an Outlook calendar that is off or needs a new sign-in is never read', () async {
      final outlook = ScriptedCalendar(items: [ev(3, 13, 14)]);
      for (final prefs in [
        <String, Object>{'connections.outlookCalendar.linked': false},
        {
          'connections.outlookCalendar.linked': true,
          'connections.outlookCalendar.lastCheck': 'failed',
        },
      ]) {
        final h = await harness(
          prefs: prefs,
          overrides: [
            microsoftAuthProvider.overrideWithValue(ScriptedMicrosoftAuth()),
            outlookCalendarPortProvider.overrideWithValue(outlook),
          ],
        );
        expect(await h.busy(business), isNull);
      }
      expect(outlook.reads, 0);
    });

    test('AC-010 a: the same event in three calendars is shown once', () {
      final same = ev(4, 10, 11, '치과');
      expect(dedupeEvents([same, same, same, ev(4, 12, 13)]), hasLength(2));
    });

    test('review mode: the Outlook items use the sample mailbox and the in-memory calendar', () async {
      final h = await harness(fake: true, prefs: outlookOn);
      expect(
        (await rows(h))[ConnectionId.outlookCalendar]!.status,
        ConnectionStatus.connected,
      );
      expect(
        h.container.read(outlookMailPortProvider).kind,
        MailAccountKind.outlook,
      );
      expect(await h.busy(business), isNull);
    });

    test('AC-023 c: the real Graph adapters refuse to run in tests', () {
      expect(
        () => GraphMailAdapter(
          auth: ScriptedMicrosoftAuth(),
          client: http.Client(),
          onCheck: (_) {},
        ),
        throwsA(anything),
      );
      expect(
        () => OutlookCalendarAdapter(
          auth: ScriptedMicrosoftAuth(),
          client: http.Client(),
          onCheck: (_) {},
        ),
        throwsA(anything),
      );
      expect(PlatformMicrosoftAuth.new, throwsA(anything));
    });

    test('Outlook records hold no token', () async {
      final h = await harness(prefs: outlookOn);
      await h.records.setMicrosoftCheck(
        ConnectionId.outlookMail,
        GoogleCheck.failed,
      );
      for (final key in h.prefs.getKeys()) {
        expect('${h.prefs.get(key)}', isNot(contains('token')), reason: key);
      }
      expect(h.prefs.getString('connections.outlookMail.lastCheck'), 'failed');
    });
  });
}
