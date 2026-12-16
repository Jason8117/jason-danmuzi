// SPEC-INTG-001 AC-002 (list), AC-003 (consent), AC-004 (disconnect), AC-007/008 (contacts, location reused),
// AC-009 (calendar choice), AC-010 (mail), AC-012 (map app), AC-013 (Google connect), AC-022 (web).
import 'package:callmate/features/assistant/contacts/contacts_port.dart';
import 'package:callmate/features/connections/calendar/calendar_port.dart';
import 'package:callmate/features/connections/mail/fake_mail.dart';
import 'package:callmate/features/connections/mail_consent_sheet.dart';
import 'package:callmate/features/connections/microsoft_auth.dart';
import 'package:callmate/features/places/location/location_reader.dart';
import 'package:callmate/shell/connections.dart';
import 'package:callmate/shell/place_search.dart';
import 'package:callmate/shell/routine_feed.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_connections.dart';
import 'support/fake_contacts.dart';
import 'support/fake_location_reader.dart';
import 'support/fake_url_opener.dart';
import 'support/shell_support.dart';

const profile = <String, Object>{
  'requesterName': '김민수',
  'trustNoticeAcknowledged': true,
};

class World {
  World({
    FakeContacts? contacts,
    FakeLocationReader? location,
    ScriptedCalendar? device,
    ScriptedGoogleAuth? auth,
    this.microsoft,
  }) : contacts = contacts ?? FakeContacts(),
       location = location ?? FakeLocationReader(),
       device = device ?? ScriptedCalendar(),
       auth = auth ?? ScriptedGoogleAuth();

  final FakeContacts contacts;
  final FakeLocationReader location;
  final ScriptedCalendar device;
  final ScriptedGoogleAuth auth;
  final google = ScriptedCalendar();
  final opener = FakeUrlOpener();

  /// SPEC-INTG-002: when set, a configured Microsoft sign-in with its Outlook fakes; unset, the build has no
  /// Microsoft client id (the tests' default).
  final ScriptedMicrosoftAuth? microsoft;
  final outlookCalendar = ScriptedCalendar();

  List<Override> overrides({MapPlatform platform = MapPlatform.android}) => [
    contactsPortProvider.overrideWithValue(contacts),
    locationReaderProvider.overrideWithValue(location),
    deviceCalendarPortProvider.overrideWithValue(device),
    googleAuthProvider.overrideWithValue(auth),
    googleCalendarPortProvider.overrideWithValue(google),
    // SPEC-INTG-002: the sample mailbox (the real adapter refuses to run in tests).
    gmailMailPortProvider.overrideWithValue(FakeMailPort()),
    connectionPlatformProvider.overrideWithValue(platform),
    fakeConnectionsEnabledProvider.overrideWithValue(false),
    urlOpenerProvider.overrideWithValue(opener),
    if (microsoft case final ms?) ...[
      microsoftAuthProvider.overrideWithValue(ms),
      outlookMailPortProvider.overrideWithValue(
        FakeMailPort(kind: MailAccountKind.outlook),
      ),
      outlookCalendarPortProvider.overrideWithValue(outlookCalendar),
    ],
  ];
}

Future<SharedPreferences> openConnections(
  WidgetTester tester,
  World world, {
  Map<String, Object> prefs = const {},
  MapPlatform platform = MapPlatform.android,
}) async {
  await pumpShell(
    tester,
    prefs: {...profile, ...prefs},
    overrides: world.overrides(platform: platform),
  );
  await tapAndSettle(tester, find.byKey(tabMe));
  await tapAndSettle(tester, find.byKey(const Key('me-item-연결 앱 · 스킬')));
  return SharedPreferences.getInstance();
}

Finder row(String id) => find.byKey(Key('connection-$id'));

Finder inRow(String id, String text) =>
    find.descendant(of: row(id), matching: find.text(text));

Future<void> openRow(WidgetTester tester, String id) =>
    tapAndSettle(tester, row(id));

final connect = find.byKey(const Key('connection-connect'));
final disconnect = find.byKey(const Key('connection-disconnect'));
final confirmDisconnect = find.byKey(
  const Key('connection-disconnect-confirm'),
);
final cancelDisconnect = find.byKey(const Key('connection-disconnect-cancel'));
final consentAllow = find.byKey(const Key('calendar-consent-allow'));
final consentLater = find.byKey(const Key('calendar-consent-later'));

void main() {
  testWidgets(
    'AC-002: groups, status words, last use, no empty soon fold, rows open the detail',
    (tester) async {
      final world = World(
        contacts: FakeContacts(status: ContactsPermission.granted),
        location: FakeLocationReader(state: LocationAccess.deniedForever),
      );
      await openConnections(
        tester,
        world,
        prefs: {
          'connections.deviceContacts.lastUsedAt': '2026-11-26T06:10:00.000Z',
          'connections.google.linked': true,
          'connections.google.lastCheck': 'failed',
        },
      );
      expect(find.byKey(const Key('connections-list')), findsOneWidget);
      expect(find.text('기기'), findsOneWidget);
      expect(find.text('Google'), findsOneWidget);
      // SPEC-INTG-002 AC-001 b: Gmail joined Google and Outlook has its own Microsoft group (a non-release
      // build offers both), so nothing is left to fold under "soon".
      expect(find.text('Microsoft'), findsOneWidget);
      expect(find.byKey(const Key('connections-soon')), findsNothing);
      expect(find.textContaining('곧 연결할 수 있어요'), findsNothing);
      expect(inRow('deviceContacts', '연결됨 · 오늘 오후 3:10에 씀'), findsOneWidget);
      expect(inRow('deviceCalendar', '연결 안 됨'), findsOneWidget);
      expect(inRow('location', '권한 거부'), findsOneWidget);
      expect(inRow('googleCalendar', '다시 연결해 주세요'), findsOneWidget);
      expect(inRow('deviceMail', '읽기 없음'), findsOneWidget);
      expect(inRow('maps', '카카오맵으로 열어요'), findsOneWidget);
      expect(inRow('gmail', '연결 안 됨'), findsOneWidget);
      // AC-001 e: this test build has no KOLBI_MS_CLIENT_ID.
      expect(inRow('outlookMail', noMicrosoftSetupLine), findsOneWidget);
      expect(inRow('outlookCalendar', noMicrosoftSetupLine), findsOneWidget);
      await openRow(tester, 'outlookMail');
      expect(
        find.descendant(
          of: find.byKey(const Key('connection-detail')),
          matching: find.text(noMicrosoftSetupLine),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('connection-connect')), findsNothing);
      await tester.tapAt(const Offset(10, 10));
      await settle(tester);
      expect(find.text('연결하지 않은 앱의 정보는 읽지 않아요'), findsOneWidget);
      await openRow(tester, 'deviceCalendar');
      expect(find.byKey(const Key('connection-detail')), findsOneWidget);
      // Opening the list asked nothing and read nothing.
      expect(world.location.requestCalls, 0);
      expect(world.device.requests + world.device.reads, 0);
      expect(world.auth.silentCalls, 0);
    },
  );

  group('calendar consent (AC-003)', () {
    testWidgets(
      'the consent sheet comes before the OS dialog; [나중에] changes nothing',
      (tester) async {
        final world = World();
        final prefs = await openConnections(tester, world);
        await openRow(tester, 'deviceCalendar');
        await tapAndSettle(tester, connect);
        expect(find.byKey(const Key('calendar-consent-sheet')), findsOneWidget);
        expect(world.device.requests, 0);
        final sheet = find.byKey(const Key('calendar-consent-sheet'));
        Finder inSheet(Finder f) => find.descendant(of: sheet, matching: f);
        for (final label in ['읽는 것', '쓰는 것', '밖으로 보내는 것', '보내지 않는 것']) {
          expect(inSheet(find.text(label)), findsOneWidget, reason: label);
        }
        expect(
          inSheet(find.textContaining('콜비 서버와 통화를 거는 AI(외부 AI 통화 모델 제공자)')),
          findsOneWidget,
        );
        expect(
          inSheet(find.textContaining('상대 업체에는 그 시간이 어렵다고만 말해요')),
          findsOneWidget,
        );
        await tapAndSettle(tester, consentLater);
        expect(world.device.requests, 0);
        expect(
          prefs.getInt('connections.deviceCalendar.consentVersion'),
          isNull,
        );
      },
    );

    testWidgets(
      '[연결하기]: one OS request, connected, version stored; reconnect skips the sheet; an older version asks again',
      (tester) async {
        final world = World();
        final prefs = await openConnections(tester, world);
        await openRow(tester, 'deviceCalendar');
        await tapAndSettle(tester, connect);
        await tapAndSettle(tester, consentAllow);
        expect(world.device.requests, 1);
        expect(
          prefs.getInt('connections.deviceCalendar.consentVersion'),
          calendarConsentVersion,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('connection-detail')),
            matching: find.text('연결됨'),
          ),
          findsOneWidget,
        );

        await tapAndSettle(tester, disconnect);
        await tapAndSettle(tester, confirmDisconnect);
        await tapAndSettle(tester, connect);
        expect(find.byKey(const Key('calendar-consent-sheet')), findsNothing);
        expect(world.device.requests, 2);

        await prefs.setInt(
          'connections.deviceCalendar.consentVersion',
          calendarConsentVersion - 1,
        );
        await tapAndSettle(tester, disconnect);
        await tapAndSettle(tester, confirmDisconnect);
        await tapAndSettle(tester, connect);
        expect(find.byKey(const Key('calendar-consent-sheet')), findsOneWidget);
      },
    );
  });

  group('disconnect (AC-004)', () {
    testWidgets(
      'device calendar: off with [설정 열기], OS permission untouched; [취소] changes nothing',
      (tester) async {
        final world = World(
          device: ScriptedCalendar(status: PermissionView.granted),
        );
        final prefs = await openConnections(
          tester,
          world,
          prefs: {
            'connections.deviceCalendar.enabled': true,
            'connections.deviceCalendar.consentVersion': calendarConsentVersion,
          },
        );
        await openRow(tester, 'deviceCalendar');
        await tapAndSettle(tester, disconnect);
        await tapAndSettle(tester, cancelDisconnect);
        expect(prefs.getBool('connections.deviceCalendar.enabled'), isTrue);
        await tapAndSettle(tester, disconnect);
        await tapAndSettle(tester, confirmDisconnect);
        expect(prefs.getBool('connections.deviceCalendar.enabled'), isFalse);
        expect(world.device.status, PermissionView.granted);
        final detail = find.byKey(const Key('connection-detail'));
        expect(
          find.descendant(of: detail, matching: find.text('쓰지 않음')),
          findsOneWidget,
        );
        await tapAndSettle(
          tester,
          find.byKey(const Key('connection-settings')),
        );
        expect(world.device.settingsOpened, 1);
      },
    );

    for (final throws in [false, true]) {
      testWidgets(
        'Google: disconnect tried once, link and check cleared, consent kept (throws: $throws)',
        (tester) async {
          final world = World(
            auth: ScriptedGoogleAuth()..disconnectThrows = throws,
          );
          final prefs = await openConnections(
            tester,
            world,
            prefs: {
              'connections.google.linked': true,
              'connections.google.lastCheck': 'ok',
              'connections.googleCalendar.consentVersion':
                  calendarConsentVersion,
            },
          );
          await openRow(tester, 'googleCalendar');
          await tapAndSettle(tester, disconnect);
          await tapAndSettle(tester, confirmDisconnect);
          expect(world.auth.disconnects, 1);
          expect(prefs.getBool('connections.google.linked'), isFalse);
          expect(prefs.containsKey('connections.google.lastCheck'), isFalse);
          expect(
            prefs.getInt('connections.googleCalendar.consentVersion'),
            calendarConsentVersion,
          );
          final detail = find.byKey(const Key('connection-detail'));
          expect(
            find.descendant(of: detail, matching: find.text('연결 안 됨')),
            findsOneWidget,
          );
        },
      );
    }
  });

  testWidgets('AC-007: contacts states and the existing consent sheet', (
    tester,
  ) async {
    for (final (permission, text) in [
      (ContactsPermission.granted, '연결됨'),
      (ContactsPermission.permanentlyDenied, '권한 거부'),
      (ContactsPermission.unsupported, '이 기기에서는 쓸 수 없어요'),
    ]) {
      await openConnections(
        tester,
        World(contacts: FakeContacts(status: permission)),
      );
      expect(
        inRow('deviceContacts', text),
        findsOneWidget,
        reason: '$permission',
      );
    }
    final world = World();
    await openConnections(tester, world);
    await openRow(tester, 'deviceContacts');
    await tapAndSettle(tester, connect);
    expect(find.textContaining('연락처는 이 기기 안에서만 찾아요'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('contacts-consent-allow')));
    expect(world.contacts.requests, 1);
  });

  testWidgets(
    'AC-008: opening the list never asks; [연결] → location notice → one OS request',
    (tester) async {
      final world = World();
      await openConnections(tester, world);
      expect(inRow('location', '연결 안 됨'), findsOneWidget);
      expect(world.location.requestCalls, 0);
      await openRow(tester, 'location');
      await tapAndSettle(tester, connect);
      expect(world.location.requestCalls, 0);
      expect(
        find.byKey(const Key('location-consent-continue')),
        findsOneWidget,
      );
      await tapAndSettle(
        tester,
        find.byKey(const Key('location-consent-continue')),
      );
      expect(world.location.requestCalls, 1);
    },
  );

  testWidgets('AC-009: the chosen calendar is stored as device:<id>', (
    tester,
  ) async {
    final world = World(
      device: ScriptedCalendar(
        status: PermissionView.granted,
        calendarList: const [
          WritableCalendar(id: 'personal', name: '개인', isDefault: true),
          WritableCalendar(id: 'work', name: '회사'),
        ],
      ),
    );
    final prefs = await openConnections(
      tester,
      world,
      prefs: {
        'connections.deviceCalendar.enabled': true,
        'connections.deviceCalendar.consentVersion': calendarConsentVersion,
      },
    );
    await openRow(tester, 'deviceCalendar');
    await tapAndSettle(
      tester,
      find.byKey(const Key('calendar-target-device:work')),
    );
    expect(prefs.getString('connections.calendar.target'), 'device:work');
  });

  // SPEC-INTG-001 sync audit 1 M1: "쓸 캘린더" (which calendars are read), defaulting on connect to the writable
  // calendars that are not hidden.
  testWidgets(
    'audit 1 M1: connecting stores the default calendars to read; the detail changes them',
    (tester) async {
      final world = World(
        device: ScriptedCalendar(
          readableList: const [
            ReadableCalendar(id: 'personal', name: '개인'),
            ReadableCalendar(id: 'holidays', name: '대한민국 공휴일', readOnly: true),
            ReadableCalendar(id: 'hidden', name: '숨긴 캘린더', hidden: true),
          ],
        ),
      );
      final prefs = await openConnections(tester, world);
      await openRow(tester, 'deviceCalendar');
      await tapAndSettle(tester, connect);
      await tapAndSettle(tester, consentAllow);
      expect(prefs.getStringList('connections.deviceCalendar.readIds'), [
        'personal',
      ]);
      expect(find.text('쓸 캘린더'), findsOneWidget);
      await tapAndSettle(
        tester,
        find.byKey(const Key('calendar-read-holidays')),
      );
      expect(prefs.getStringList('connections.deviceCalendar.readIds'), [
        'personal',
        'holidays',
      ]);
      await tapAndSettle(
        tester,
        find.byKey(const Key('calendar-read-personal')),
      );
      await tapAndSettle(
        tester,
        find.byKey(const Key('calendar-read-holidays')),
      );
      expect(
        prefs.getStringList('connections.deviceCalendar.readIds'),
        isEmpty,
      );
      expect(find.text('읽을 캘린더를 고르지 않아 일정을 읽지 않아요'), findsOneWidget);
    },
  );

  // Sync audit 2 R1/R2: a list that cannot be read says so (not "none chosen"); stale ids are not shown or cleared.
  testWidgets(
    'audit 2 R1: the calendar list cannot be read and nothing is stored',
    (tester) async {
      final world =
          World(device: ScriptedCalendar(status: PermissionView.granted))
            ..device.readableFailWith = const CalendarFailure(
              CalendarFailureKind.server,
            );
      await openConnections(
        tester,
        world,
        prefs: {
          'connections.deviceCalendar.enabled': true,
          'connections.deviceCalendar.consentVersion': calendarConsentVersion,
        },
      );
      await openRow(tester, 'deviceCalendar');
      expect(find.text('캘린더 목록을 읽지 못했어요'), findsOneWidget);
      expect(find.text('읽을 캘린더를 고르지 않아 일정을 읽지 않아요'), findsNothing);
    },
  );

  testWidgets(
    'audit 2 R2: a stored id no longer on the device is not shown and not cleared',
    (tester) async {
      final world = World(
        device: ScriptedCalendar(status: PermissionView.granted),
      );
      final prefs = await openConnections(
        tester,
        world,
        prefs: {
          'connections.deviceCalendar.enabled': true,
          'connections.deviceCalendar.consentVersion': calendarConsentVersion,
          'connections.deviceCalendar.readIds': ['personal', 'gone'],
        },
      );
      await openRow(tester, 'deviceCalendar');
      expect(find.byKey(const Key('calendar-read-gone')), findsNothing);
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const Key('calendar-read-personal')),
            )
            .value,
        isTrue,
      );
      expect(prefs.getStringList('connections.deviceCalendar.readIds'), [
        'personal',
        'gone',
      ]);
    },
  );

  // Audit 1 N1: contacts and location keep their own consent version.
  testWidgets('audit 1 N1: contacts consent is stored under its own version', (
    tester,
  ) async {
    final world = World();
    final prefs = await openConnections(tester, world);
    await openRow(tester, 'deviceContacts');
    await tapAndSettle(tester, connect);
    await tapAndSettle(tester, find.byKey(const Key('contacts-consent-allow')));
    expect(
      prefs.getInt('connections.deviceContacts.consentVersion'),
      contactsConsentVersion,
    );
  });

  testWidgets('AC-010: device mail is information only', (tester) async {
    await openConnections(tester, World());
    await openRow(tester, 'deviceMail');
    expect(connect, findsNothing);
    expect(
      find.text(
        '휴대폰 메일 앱의 메일은 다른 앱이 읽을 수 없어요. 메일 보내기가 생기면 메일 앱의 작성 화면을 열어 드려요',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'AC-012: Kakao Map by default; picking Google stores it; the Google row opens the same picker',
    (tester) async {
      final world = World();
      final prefs = await openConnections(tester, world);
      await openRow(tester, 'maps');
      expect(
        find.byWidgetPredicate(
          (w) => w is RadioGroup<MapApp> && w.groupValue == MapApp.kakao,
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('maps-app-kakao')), findsOneWidget);
      await tapAndSettle(tester, find.byKey(const Key('maps-app-google')));
      expect(prefs.getString('connections.maps.app'), 'google');
      await tester.tapAt(const Offset(10, 10));
      await settle(tester);
      await openRow(tester, 'googleMaps');
      expect(find.text('Google 지도는 계정 연결 없이 링크로 열어요'), findsOneWidget);
      expect(find.byKey(const Key('maps-app-google')), findsOneWidget);
    },
  );

  group('Google connect (AC-013)', () {
    testWidgets(
      'consent, then authenticate and authorize exactly the one scope',
      (tester) async {
        final world = World();
        final prefs = await openConnections(tester, world);
        await openRow(tester, 'googleCalendar');
        await tapAndSettle(tester, connect);
        expect(world.auth.authentications, 0);
        await tapAndSettle(tester, consentAllow);
        expect(world.auth.authentications, 1);
        expect(world.auth.authorizations, 1);
        expect(world.auth.scopesAsked.single, [
          'https://www.googleapis.com/auth/calendar.events.owned',
        ]);
        expect(prefs.getBool('connections.google.linked'), isTrue);
      },
    );

    testWidgets('a refusal stays not connected with the sentence', (
      tester,
    ) async {
      final world = World(auth: ScriptedGoogleAuth()..refuse = true);
      final prefs = await openConnections(tester, world);
      await openRow(tester, 'googleCalendar');
      await tapAndSettle(tester, connect);
      await tapAndSettle(tester, consentAllow);
      expect(find.text('권한을 주지 않아 연결하지 않았어요'), findsOneWidget);
      expect(prefs.getBool('connections.google.linked') ?? false, isFalse);
    });

    testWidgets('needsReauth detail says so and asks again only on [연결]', (
      tester,
    ) async {
      final world = World(auth: ScriptedGoogleAuth(token: null));
      await openConnections(
        tester,
        world,
        prefs: {
          'connections.google.linked': true,
          'connections.google.lastCheck': 'failed',
          'connections.googleCalendar.consentVersion': calendarConsentVersion,
        },
      );
      await openRow(tester, 'googleCalendar');
      expect(find.text('Google 캘린더를 다시 연결해 주세요'), findsOneWidget);
      expect(world.auth.authentications + world.auth.authorizations, 0);
    });
  });

  testWidgets(
    'AC-022: on the web the device rows and Google are phone-only, without [연결]',
    (tester) async {
      await openConnections(tester, World(), platform: MapPlatform.web);
      for (final id in ['deviceContacts', 'deviceCalendar', 'deviceMail']) {
        expect(inRow(id, '휴대폰 앱에서만 쓸 수 있어요'), findsOneWidget, reason: id);
      }
      expect(inRow('googleCalendar', '휴대폰 앱에서 연결해 주세요'), findsOneWidget);
      await openRow(tester, 'googleCalendar');
      expect(connect, findsNothing);
    },
  );

  group('Gmail (SPEC-INTG-002 AC-002a, AC-004, AC-005a)', () {
    const both = <String, Object>{
      'connections.google.linked': true,
      'connections.google.lastCheck': 'ok',
      'connections.gmail.linked': true,
      'connections.gmail.lastCheck': 'ok',
    };

    testWidgets(
      'AC-005a + AC-002a: our consent sheet first, then only gmail.readonly; the calendar link is untouched',
      (tester) async {
        final world = World();
        final prefs = await openConnections(tester, world);
        await openRow(tester, 'gmail');
        await tapAndSettle(tester, connect);
        expect(find.byKey(const Key('mail-consent-sheet')), findsOneWidget);
        expect(find.textContaining(mailConsentReads), findsOneWidget);
        expect(find.textContaining(mailConsentProviderLog), findsOneWidget);
        expect(find.textContaining(mailConsentNotDone), findsOneWidget);
        expect(world.auth.authentications + world.auth.authorizations, 0);
        await tapAndSettle(tester, find.byKey(const Key('mail-consent-allow')));
        expect(world.auth.scopesAsked.single, [
          'https://www.googleapis.com/auth/gmail.readonly',
        ]);
        expect(world.auth.scopeHints.single, [
          'https://www.googleapis.com/auth/gmail.readonly',
        ]);
        expect(prefs.getBool('connections.gmail.linked'), isTrue);
        expect(prefs.getBool('connections.google.linked') ?? false, isFalse);
        // AC-002c: the consent version is kept; no token anywhere in the settings.
        expect(
          prefs.getInt('connections.gmail.consentVersion'),
          mailConsentVersion,
        );
        for (final key in prefs.getKeys()) {
          expect(
            '${prefs.get(key)}',
            isNot(contains('fake-token')),
            reason: key,
          );
        }
      },
    );

    testWidgets('[나중에] on the mail consent asks Google nothing', (
      tester,
    ) async {
      final world = World();
      final prefs = await openConnections(tester, world);
      await openRow(tester, 'gmail');
      await tapAndSettle(tester, connect);
      await tapAndSettle(tester, find.byKey(const Key('mail-consent-later')));
      expect(world.auth.authentications + world.auth.authorizations, 0);
      expect(prefs.getBool('connections.gmail.linked') ?? false, isFalse);
    });

    testWidgets(
      'AC-002a: with the calendar already linked, Gmail is authorized without a second sign-in',
      (tester) async {
        final world = World();
        final prefs = await openConnections(
          tester,
          world,
          prefs: {
            'connections.google.linked': true,
            'connections.google.lastCheck': 'ok',
            'connections.gmail.consentVersion': mailConsentVersion,
          },
        );
        await openRow(tester, 'gmail');
        await tapAndSettle(tester, connect);
        expect(world.auth.authentications, 0);
        expect(world.auth.scopesAsked.single, [
          'https://www.googleapis.com/auth/gmail.readonly',
        ]);
        expect(prefs.getBool('connections.gmail.linked'), isTrue);
      },
    );

    for (final (from, other, line) in [
      ('gmail', 'googleCalendar', 'Google 캘린더도 함께 끊겨요'),
      ('googleCalendar', 'gmail', 'Gmail도 함께 끊겨요'),
    ]) {
      testWidgets(
        'AC-004 OD-14 (A): disconnecting $from says "$line" first, revokes once, ends both, offers $other again',
        (tester) async {
          final world = World();
          final prefs = await openConnections(tester, world, prefs: both);
          await openRow(tester, from);
          await tapAndSettle(tester, disconnect);
          final together = find.byKey(
            const Key('connection-disconnect-together'),
          );
          expect(together, findsOneWidget);
          expect(tester.widget<Text>(together).data, line);
          await tapAndSettle(tester, confirmDisconnect);
          expect(world.auth.disconnects, 1);
          for (final key in [
            'connections.google.linked',
            'connections.gmail.linked',
          ]) {
            expect(prefs.getBool(key) ?? false, isFalse, reason: key);
          }
          expect(prefs.containsKey('connections.gmail.lastCheck'), isFalse);
          expect(prefs.containsKey('connections.google.lastCheck'), isFalse);
          final again = find.byKey(const Key('connection-reconnect-other'));
          expect(again, findsOneWidget);
          await tapAndSettle(tester, again);
          // The other item asks only its own scope (its consent sheet first when not yet given).
          if (find
              .byKey(const Key('mail-consent-allow'))
              .evaluate()
              .isNotEmpty) {
            await tapAndSettle(
              tester,
              find.byKey(const Key('mail-consent-allow')),
            );
          }
          if (consentAllow.evaluate().isNotEmpty) {
            await tapAndSettle(tester, consentAllow);
          }
          expect(world.auth.scopesAsked.single, [
            other == 'gmail'
                ? 'https://www.googleapis.com/auth/gmail.readonly'
                : 'https://www.googleapis.com/auth/calendar.events.owned',
          ]);
        },
      );
    }

    testWidgets(
      'AC-004: with only Gmail linked the confirm sheet has no "together" line',
      (tester) async {
        final world = World();
        await openConnections(
          tester,
          world,
          prefs: {
            'connections.gmail.linked': true,
            'connections.gmail.lastCheck': 'ok',
          },
        );
        await openRow(tester, 'gmail');
        await tapAndSettle(tester, disconnect);
        expect(
          find.byKey(const Key('connection-disconnect-together')),
          findsNothing,
        );
        expect(find.textContaining('콜비가 Gmail을 더 검색하지 않아요'), findsOneWidget);
      },
    );
  });

  group('Outlook (SPEC-INTG-002 AC-001, AC-003, AC-004 c/c2, AC-005 b/c)', () {
    const mailLinked = 'connections.outlookMail.linked';
    const calendarLinked = 'connections.outlookCalendar.linked';
    const both = <String, Object>{
      mailLinked: true,
      'connections.outlookMail.lastCheck': 'ok',
      calendarLinked: true,
      'connections.outlookCalendar.lastCheck': 'ok',
    };

    testWidgets(
      'AC-001 b + AC-003 a: Microsoft group; mail consent names Mail.Read only, then one sign-in for its own scopes',
      (tester) async {
        final world = World(microsoft: ScriptedMicrosoftAuth());
        final prefs = await openConnections(tester, world);
        expect(find.text('Microsoft'), findsOneWidget);
        expect(inRow('outlookMail', '연결 안 됨'), findsOneWidget);
        expect(inRow('outlookCalendar', '연결 안 됨'), findsOneWidget);
        await openRow(tester, 'outlookMail');
        await tapAndSettle(tester, connect);
        expect(find.byKey(const Key('mail-consent-sheet')), findsOneWidget);
        expect(find.text(outlookMailConsentIntro), findsOneWidget);
        final permission = find.byKey(const Key('mail-consent-permission'));
        expect(
          tester.widget<Text>(permission).data,
          outlookMailConsentPermission,
        );
        expect(find.textContaining('Calendars'), findsNothing);
        expect(
          find.descendant(
            of: find.byKey(const Key('mail-consent-sheet')),
            matching: find.textContaining('Microsoft 계정의 앱 권한 화면'),
          ),
          findsOneWidget,
        );
        expect(find.byKey(const Key('mail-consent-together')), findsNothing);
        expect(world.microsoft!.signIns, isEmpty);
        await tapAndSettle(tester, find.byKey(const Key('mail-consent-allow')));
        expect(world.microsoft!.signIns.single, outlookMailScopes);
        expect(world.microsoft!.added, isEmpty);
        expect(prefs.getBool(mailLinked), isTrue);
        expect(prefs.getBool(calendarLinked) ?? false, isFalse);
        expect(
          prefs.getInt('connections.outlookMail.consentVersion'),
          mailConsentVersion,
        );
        for (final key in prefs.getKeys()) {
          expect(
            '${prefs.get(key)}',
            isNot(contains('ms-fake-token')),
            reason: key,
          );
        }
      },
    );

    testWidgets(
      'AC-003 b (OD-7 incremental): with Outlook mail on, the calendar asks the same account for Calendars.ReadWrite only',
      (tester) async {
        final world = World(microsoft: ScriptedMicrosoftAuth());
        final prefs = await openConnections(
          tester,
          world,
          prefs: {mailLinked: true, 'connections.outlookMail.lastCheck': 'ok'},
        );
        await openRow(tester, 'outlookCalendar');
        await tapAndSettle(tester, connect);
        expect(find.byKey(const Key('calendar-consent-sheet')), findsOneWidget);
        // AC-005 b: the same four parts as Google, plus its own permission and the "함께" line.
        expect(find.textContaining('Calendars.ReadWrite'), findsOneWidget);
        expect(find.textContaining('Mail.Read'), findsNothing);
        expect(find.text('그러면 Outlook 메일도 함께 끊겨요.'), findsOneWidget);
        await tapAndSettle(tester, consentAllow);
        expect(world.microsoft!.signIns, isEmpty);
        expect(world.microsoft!.added.single, [outlookCalendarScope]);
        expect(prefs.getBool(calendarLinked), isTrue);
        expect(prefs.getBool(mailLinked), isTrue);
        expect(
          prefs.getInt('connections.outlookCalendar.consentVersion'),
          outlookCalendarConsentVersion,
        );
      },
    );

    for (final (kind, line) in [
      (MicrosoftSignInFailure.cancelled, microsoftCancelledLine),
      (MicrosoftSignInFailure.refused, microsoftRefusedLine),
      (MicrosoftSignInFailure.failed, microsoftFailedLine),
    ]) {
      testWidgets(
        'AC-003 c: a ${kind.name} sign-in leaves Outlook off and says so',
        (tester) async {
          final world = World(
            microsoft: ScriptedMicrosoftAuth()..failWith = kind,
          );
          final prefs = await openConnections(
            tester,
            world,
            prefs: {
              'connections.outlookCalendar.consentVersion':
                  outlookCalendarConsentVersion,
            },
          );
          await openRow(tester, 'outlookCalendar');
          await tapAndSettle(tester, connect);
          expect(world.microsoft!.signIns.single, outlookCalendarScopes);
          expect(find.text(line), findsOneWidget);
          expect(prefs.getBool(calendarLinked) ?? false, isFalse);
        },
      );
    }

    for (final (from, other, line) in [
      ('outlookMail', 'outlookCalendar', '그러면 Outlook 캘린더도 함께 끊겨요'),
      ('outlookCalendar', 'outlookMail', '그러면 Outlook 메일도 함께 끊겨요'),
    ]) {
      testWidgets(
        'AC-004 c (OD-14 A): $from off keeps $other and the sign-in; the account page line and "$line" show',
        (tester) async {
          final world = World(microsoft: ScriptedMicrosoftAuth());
          final prefs = await openConnections(tester, world, prefs: both);
          await openRow(tester, from);
          expect(
            find.byKey(const Key('connection-detail-account')),
            findsOneWidget,
          );
          await tapAndSettle(tester, disconnect);
          expect(
            find.byKey(const Key('connection-disconnect-account')),
            findsOneWidget,
          );
          final together = find.byKey(
            const Key('connection-disconnect-microsoft-together'),
          );
          expect(tester.widget<Text>(together).data, line);
          expect(
            find.byKey(const Key('connection-disconnect-together')),
            findsNothing,
          );
          await tapAndSettle(tester, confirmDisconnect);
          expect(prefs.getBool('connections.$from.linked') ?? false, isFalse);
          expect(prefs.containsKey('connections.$from.lastCheck'), isFalse);
          expect(prefs.getBool('connections.$other.linked'), isTrue);
          expect(world.microsoft!.signOuts, 0);
          expect(
            find.byKey(const Key('connection-reconnect-other')),
            findsNothing,
          );
        },
      );
    }

    testWidgets(
      'AC-004 c: the last Outlook item off clears the device sign-in (no "함께" line); a failing sign-out still ends it',
      (tester) async {
        final world = World(
          microsoft: ScriptedMicrosoftAuth()..signOutThrows = true,
        );
        final prefs = await openConnections(
          tester,
          world,
          prefs: {
            calendarLinked: true,
            'connections.outlookCalendar.lastCheck': 'ok',
          },
        );
        await openRow(tester, 'outlookCalendar');
        await tapAndSettle(tester, disconnect);
        expect(
          find.byKey(const Key('connection-disconnect-microsoft-together')),
          findsNothing,
        );
        expect(
          find.textContaining('Outlook 캘린더를 더 읽거나 쓰지 않아요'),
          findsOneWidget,
        );
        await tapAndSettle(tester, confirmDisconnect);
        expect(world.microsoft!.signOuts, 1);
        expect(prefs.getBool(calendarLinked) ?? false, isFalse);
      },
    );

    testWidgets(
      'AC-004 c2: the account page buttons open the Microsoft pages',
      (tester) async {
        final world = World(microsoft: ScriptedMicrosoftAuth());
        await openConnections(tester, world, prefs: both);
        await openRow(tester, 'outlookCalendar');
        await tapAndSettle(
          tester,
          find.byKey(const Key('connection-microsoft-personal-page')),
        );
        await tapAndSettle(
          tester,
          find.byKey(const Key('connection-microsoft-work-page')),
        );
        expect(world.opener.opened, [
          microsoftPersonalConsentUrl,
          microsoftWorkAppsUrl,
        ]);
      },
    );

    testWidgets(
      'AC-005 c: a failed check reads "다시 연결해 주세요" for that item only',
      (tester) async {
        final world = World(microsoft: ScriptedMicrosoftAuth());
        await openConnections(
          tester,
          world,
          prefs: {...both, 'connections.outlookMail.lastCheck': 'failed'},
        );
        expect(inRow('outlookMail', '다시 연결해 주세요'), findsOneWidget);
        expect(inRow('outlookCalendar', '다시 연결해 주세요'), findsNothing);
      },
    );
  });
}
