// SPEC-SCHED-001 M5: finding a person in the device contacts (AC-020, AC-021, AC-022). Fake contacts only:
// no real address book, plugin, model or call (epic D-6).
import 'dart:convert';

import 'package:callmate/features/assistant/contacts/contacts_port.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'chat_approval_test.dart' as ap;
import 'chat_test.dart' as ct;
import 'support/fake_connections.dart';
import 'support/fake_contacts.dart';
import 'support/shell_support.dart';

ServerInfo server(Set<String> features) => ServerInfo(
  provider: 'simulated',
  realCalls: false,
  brain: 'openai',
  mode: 'practice',
  features: features,
);

IntakeResult personIntake({
  bool withQueries = true,
  Map<String, dynamic> extra = const {},
}) => IntakeResult.fromJson({
  'draft': {
    'targetName': '엄마',
    'phoneNumber': null,
    'goal': '모닝콜로 깨워 주기',
    'conditions': <String>[],
    'language': 'ko',
  },
  'missing': ['phoneNumber'],
  'phoneSource': null,
  'source': 'llm',
  'targetKind': 'person',
  if (withQueries) 'contactQueries': ['엄마', '어머니'],
  ...extra,
});

DeviceContact contact(String name, String phone) =>
    DeviceContact(displayName: name, phones: [phone]);

final allow = find.byKey(const Key('contacts-consent-allow'));
final manual = find.byKey(const Key('contacts-consent-manual'));
final pickCard = find.byKey(const Key('chat-contact-pick'));
const askLine = '엄마의 전화번호를 알려 주세요';

Future<ct.ChatApp> pump(
  WidgetTester tester,
  FakeContacts contacts, {
  IntakeResult? intake,
  Map<String, Object> prefs = const {},
  Set<String> features = const {'intake_target'},
  List<Override> overrides = const [],
}) => ct.pumpChat(
  tester,
  prefs: {...ct.confirmMode, ...prefs},
  intake: intake ?? personIntake(),
  contacts: contacts,
  overrides: overrides,
  setup: (r) => r.serverInfoResult = server(features),
);

int said(WidgetTester tester, String text) => ap.assistantSaid(tester, text);

bool phoneFocused(WidgetTester tester) => tester
    .widget<TextField>(find.byKey(const Key('plan-phone-field')))
    .autofocus;

void main() {
  group('found in the contacts (AC-020)', () {
    testWidgets('(a) one match fills the number; the name stays "엄마"', (
      tester,
    ) async {
      final contacts = FakeContacts(
        contacts: [contact('어머니', '010-1111-2222')],
      );
      final app = await pump(tester, contacts);
      await ct.sendText(tester, '엄마한테 내일 7시에 모닝콜 해 줘');
      expect(find.textContaining('연락처는 이 기기 안에서만 찾아요'), findsOneWidget);
      await tester.tap(allow);
      await settle(tester);
      expect(contacts.requests, 1);
      expect(said(tester, '연락처에서 어머니를 찾았어요'), 1);
      expect(ct.confirmCard, findsOneWidget);
      expect(find.text('010-1111-2222'), findsOneWidget);
      await tester.tap(find.byKey(ct.confirmStart));
      await settle(tester);
      final request = app.calls.createRequests.single;
      expect(request.phoneNumber, '010-1111-2222');
      expect(request.targetName, '엄마');

      // Granted now: the next person request opens no consent sheet.
      await ct.sendText(tester, '엄마한테 전화해 줘');
      expect(find.textContaining('연락처는 이 기기 안에서만 찾아요'), findsNothing);
      expect(contacts.requests, 1);
    });

    testWidgets(
      '(b) several matches: the pick card, equal name first, masked numbers',
      (tester) async {
        final contacts = FakeContacts(
          status: ContactsPermission.granted,
          contacts: [
            contact('어머니', '010-1111-2222'),
            contact('엄마(회사)', '02-555-6666'),
            contact('엄마', '010-3333-4444'),
          ],
        );
        final app = await pump(tester, contacts);
        await ct.sendText(tester, '엄마한테 전화해 줘');
        expect(pickCard, findsOneWidget);
        final rows = find.byKey(const Key('chat-contact-pick-0'));
        expect(
          find.descendant(of: rows, matching: find.text('엄마')),
          findsOneWidget,
        );
        expect(find.text('010-••••-4444'), findsOneWidget);
        expect(find.text('02-••••-6666'), findsOneWidget);
        expect(find.text('010-••••-2222'), findsOneWidget);
        expect(find.text('010-3333-4444'), findsNothing);
        await tester.tap(find.byKey(const Key('chat-contact-pick-1')));
        await settle(tester);
        expect(ct.confirmCard, findsOneWidget);
        await tester.tap(find.byKey(ct.confirmStart));
        await settle(tester);

        // AC-022: the request carries the picked number only; nothing about the other contacts is sent or stored.
        final body = jsonEncode(app.calls.createRequests.single.toJson());
        expect(app.calls.createRequests.single.phoneNumber, '010-1111-2222');
        for (final other in ['엄마(회사)', '02-555-6666', '010-3333-4444', '어머니']) {
          expect(body, isNot(contains(other)));
        }
        final stored =
            encodeChatRecord(
              'p',
              app.store.added.whereType<StoredChatEntry>().toList(),
            ) +
            app.preferences
                .getKeys()
                .map((k) => '${app.preferences.get(k)}')
                .join('|');
        for (final other in [
          '엄마(회사)',
          '02-555-6666',
          '010-3333-4444',
          '010-1111-2222',
          '어머니',
        ]) {
          expect(stored, isNot(contains(other)));
        }
      },
    );

    testWidgets(
      '(c) no match: the SRV-001 question with the number field focused',
      (tester) async {
        final contacts = FakeContacts(
          status: ContactsPermission.granted,
          contacts: [contact('단무지', '010-9999-0000')],
        );
        await pump(tester, contacts);
        await ct.sendText(tester, '엄마한테 전화해 줘');
        expect(said(tester, askLine), 1);
        expect(phoneFocused(tester), isTrue);
      },
    );

    testWidgets(
      '(d) an older server without contactQueries searches the target name',
      (tester) async {
        final contacts = FakeContacts(
          status: ContactsPermission.granted,
          contacts: [contact('엄마', '010-3333-4444')],
        );
        await pump(tester, contacts, intake: personIntake(withQueries: false));
        await ct.sendText(tester, '엄마한테 전화해 줘');
        expect(said(tester, '연락처에서 엄마를 찾았어요'), 1);
        expect(find.text('010-3333-4444'), findsOneWidget);
      },
    );

    testWidgets('[번호 직접 입력] on the pick card asks for the number', (
      tester,
    ) async {
      final contacts = FakeContacts(
        status: ContactsPermission.granted,
        contacts: [
          contact('엄마', '010-3333-4444'),
          contact('어머니', '010-1111-2222'),
        ],
      );
      await pump(tester, contacts);
      await ct.sendText(tester, '엄마한테 전화해 줘');
      await tester.tap(find.byKey(const Key('chat-contact-manual')));
      await settle(tester);
      expect(said(tester, askLine), 1);
      expect(phoneFocused(tester), isTrue);
    });
  });

  group('falls back to asking for the number (AC-021)', () {
    Future<void> expectAsked(WidgetTester tester) async {
      expect(said(tester, askLine), 1);
      expect(ct.confirmCard, findsOneWidget);
      expect(phoneFocused(tester), isTrue);
      expect(tester.takeException(), isNull);
    }

    testWidgets('(a) web: unsupported', (tester) async {
      final contacts = FakeContacts(status: ContactsPermission.unsupported);
      await pump(tester, contacts);
      await ct.sendText(tester, '엄마한테 전화해 줘');
      await expectAsked(tester);
      expect(contacts.searches, 0);
      expect(find.byKey(const Key('chat-contacts-settings')), findsNothing);
    });

    testWidgets('(b) a missing plugin', (tester) async {
      final contacts = FakeContacts(missingPlugin: true);
      await pump(tester, contacts);
      await ct.sendText(tester, '엄마한테 전화해 줘');
      await expectAsked(tester);
    });

    testWidgets(
      '(c) [번호 직접 입력] on the consent sheet; not asked again this run',
      (tester) async {
        final contacts = FakeContacts();
        await pump(tester, contacts);
        await ct.sendText(tester, '엄마한테 전화해 줘');
        await tester.tap(manual);
        await settle(tester);
        await expectAsked(tester);
        expect(contacts.requests, 0);
        await ct.sendText(tester, '엄마한테 다시 전화해 줘');
        expect(find.textContaining('연락처는 이 기기 안에서만 찾아요'), findsNothing);
        expect(contacts.requests, 0);
      },
    );

    testWidgets('(d) the OS refuses', (tester) async {
      final contacts = FakeContacts(onRequest: ContactsPermission.denied);
      await pump(tester, contacts);
      await ct.sendText(tester, '엄마한테 전화해 줘');
      await tester.tap(allow);
      await settle(tester);
      await expectAsked(tester);
      expect(contacts.searches, 0);
      expect(find.byKey(const Key('chat-contacts-settings')), findsNothing);
    });

    // SPEC-INTG-001 sync audit 1 S1: [자세히 보기] keeps "person", so the plan card's call carries targetKind and
    // never busy ranges, even with a connected calendar (and the person instructions stay on the server side).
    testWidgets(
      '(g) [자세히 보기] → plan card keeps targetKind person: no busy ranges',
      (tester) async {
        final contacts = FakeContacts(
          status: ContactsPermission.granted,
          contacts: [contact('엄마', '010-3333-4444')],
        );
        final device = ScriptedCalendar(
          status: PermissionView.granted,
          items: [
            CalendarEventView(
              start: DateTime.utc(2026, 11, 27, 5),
              end: DateTime.utc(2026, 11, 27, 6),
              title: '팀 회의',
            ),
          ],
        );
        final app = await pump(
          tester,
          contacts,
          prefs: const {'connections.deviceCalendar.enabled': true},
          features: const {'intake_target', 'idempotency', 'busy_times'},
          overrides: connectionFakes(device: device, withContacts: false),
        );
        await ct.sendText(tester, '엄마한테 전화해 줘');
        await tester.tap(find.byKey(const Key('chat-confirm-detail')));
        await settle(tester);
        await tester.ensureVisible(find.byKey(const Key('plan-start')));
        await tester.tap(find.byKey(const Key('plan-start')));
        await settle(tester);
        final request = app.calls.createRequests.single;
        expect(request.targetKind, TargetKind.person);
        expect(request.toJson()['targetKind'], 'person');
        expect(request.busyTimes, isNull);
        expect(device.reads, 0);
      },
    );

    // SPEC-INTG-001 AC-005 (c): contacts turned off on the connections screen are not read at all.
    testWidgets(
      '(f) contacts off in the connections: no read, the number is asked',
      (tester) async {
        final contacts = FakeContacts(
          status: ContactsPermission.granted,
          contacts: [contact('엄마', '010-3333-4444')],
        );
        await pump(
          tester,
          contacts,
          prefs: const {'connections.deviceContacts.enabled': false},
        );
        await ct.sendText(tester, '엄마한테 전화해 줘');
        await expectAsked(tester);
        expect(contacts.searches, 0);
        expect(contacts.requests, 0);
        expect(find.textContaining('연락처는 이 기기 안에서만 찾아요'), findsNothing);
      },
    );

    testWidgets('(e) refused for good: [설정 열기] under the question', (
      tester,
    ) async {
      final contacts = FakeContacts(
        status: ContactsPermission.permanentlyDenied,
      );
      await pump(tester, contacts);
      await ct.sendText(tester, '엄마한테 전화해 줘');
      await expectAsked(tester);
      await tester.tap(find.byKey(const Key('chat-contacts-settings')));
      await settle(tester);
      expect(contacts.settingsOpened, 1);
    });

    testWidgets('without intake_target nothing is searched (today\'s flow)', (
      tester,
    ) async {
      final contacts = FakeContacts(
        status: ContactsPermission.granted,
        contacts: [contact('엄마', '010-3333-4444')],
      );
      await ct.pumpChat(
        tester,
        prefs: ct.confirmMode,
        intake: personIntake(),
        contacts: contacts,
      );
      await ct.sendText(tester, '엄마한테 전화해 줘');
      expect(contacts.searches, 0);
    });
  });
}
