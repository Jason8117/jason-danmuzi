// SPEC-INTG-002 PR②a: the mail card in the conversation (AC-011 web, AC-017, AC-018, AC-019, AC-020b, AC-021b/c).
// Only fakes: the sample mailbox, the calls fake's `/v1/mail/read`, scripted calendars.
import 'dart:async';

import 'package:callmate/features/assistant/conversation.dart';
import 'package:callmate/features/connections/mail/fake_mail.dart';
import 'package:callmate/features/connections/mail/mail_port.dart';
import 'package:callmate/shell/connections.dart';
import 'package:callmate/features/assistant/mail/mail_lookup_card.dart';
import 'package:callmate/app.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat_test.dart' show pumpChat, sendText, named, ChatApp;
import 'support/fake_connections.dart';
import 'support/shell_support.dart' show settle, tapAndSettle, shellNow;

const mailServer = ServerInfo(
  realCalls: false,
  brain: 'openai',
  features: {'intent', 'intake_target', 'mail_read'},
);

IntakeResult mailIntent({bool notConnected = false}) => IntakeResult.fromJson({
  'draft': {'goal': '호텔 예약 확인'},
  'missing': <String>[],
  'source': 'llm',
  'intent': notConnected ? 'answer' : 'mail_lookup',
  'intentConfidence': 0.9,
  'intentSource': 'llm',
  if (notConnected) 'mailNotConnected': true,
  if (notConnected) 'reply': '메일이 연결되어 있지 않아요',
  if (!notConnected)
    'mailQuery': {
      'keywords': ['호텔', '예약'],
      'sinceDays': 30,
    },
});

final readJson = <String, Object?>{
  'answer': '12월 20일에 제주 호텔 체크인이 있어요',
  'items': [
    {
      'kind': 'booking',
      'title': '제주 호텔',
      'start': '2026-12-20T15:00:00+09:00',
      'end': '2026-12-22T11:00:00+09:00',
      'place': '제주시',
      'sourceIndex': 0,
    },
  ],
};

const linked = <String, Object>{
  ...named,
  'connections.gmail.linked': true,
  'connections.gmail.lastCheck': 'ok',
};

class EmptyMail implements MailPort {
  @override
  MailAccountKind get kind => MailAccountKind.gmail;
  int searches = 0;
  @override
  Future<List<MailMessage>> search(MailQuery query) async {
    searches++;
    return const [];
  }
}

Future<ChatApp> start(
  WidgetTester tester, {
  Map<String, Object> prefs = linked,
  bool notConnected = false,
  Map<String, Object?>? json,
  Object? error,
  MailPort? mail,
  MailPort? outlook,
  MapPlatform platform = MapPlatform.android,
  bool gmailEnabled = true,
  bool outlookEnabled = true,
  ScriptedCalendar? device,
  ServerInfo server = mailServer,
  Completer<void>? hold,
  List<StoredChatEntry> seed = const [],
}) => pumpChat(
  tester,
  prefs: prefs,
  intake: mailIntent(notConnected: notConnected),
  seed: seed,
  overrides: <Override>[
    ...connectionFakes(
      device: device ?? ScriptedCalendar(),
      withContacts: false,
    ),
    connectionPlatformProvider.overrideWithValue(platform),
    gmailEnabledProvider.overrideWithValue(gmailEnabled),
    outlookEnabledProvider.overrideWithValue(outlookEnabled),
    gmailMailPortProvider.overrideWithValue(
      mail ?? FakeMailPort(now: shellNow),
    ),
    // SPEC-INTG-002 PR②b: a configured Microsoft sign-in with the given Outlook mailbox.
    if (outlook != null) ...[
      microsoftAuthProvider.overrideWithValue(ScriptedMicrosoftAuth()),
      outlookMailPortProvider.overrideWithValue(outlook),
    ],
  ],
  setup: (repo) {
    repo.serverInfoValue = server;
    repo.mailReadJson = json ?? readJson;
    repo.mailReadError = error;
    repo.mailReadHold = hold;
  },
);

ConversationState chatOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(CallMateApp)))
        .read(conversationProvider);

final card = find.byKey(const Key('mail-lookup-card'));
final result = find.byKey(const Key('mail-lookup-result'));
String line(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('mail-lookup-line'))).data!;

int sideEffects(ChatApp app) => app.calls.callLog
    .where((c) => c == 'create' || c == 'approvePlan' || c == 'decide')
    .length;

void main() {
  setUpAll(() => initializeDateFormatting('ko'));
  outlookMailTests();

  testWidgets(
    'AC-017: one card; the newest ≤5 go out; items with source and [캘린더에 추가]; nothing else acts',
    (tester) async {
      final app = await start(tester);
      await sendText(tester, '제주 호텔 예약 언제였지?');
      expect(app.calls.intakeContexts.last['mailConnected'], isTrue);
      expect(app.calls.mailReadCalls, hasLength(1));
      final sent = app.calls.mailReadCalls.single;
      expect(sent.request, '제주 호텔 예약 언제였지?');
      expect(sent.messages.length, inInclusiveRange(1, 5));
      expect(result, findsOneWidget);
      expect(card, findsNothing);
      expect(find.byKey(const Key('mail-item-0')), findsOneWidget);
      expect(find.textContaining('제주 호텔'), findsWidgets);
      expect(find.textContaining('출처: '), findsOneWidget);
      expect(find.byKey(const Key('mail-item-calendar-0')), findsOneWidget);
      expect(find.byKey(const Key('mail-lookup-answer')), findsOneWidget);
      final stored = chatOf(tester).entries.whereType<MailLookupResult>();
      expect(stored, hasLength(1));
      // REQ-020: no mail body is stored.
      final json = stored.single.toJson().toString();
      for (final m in sent.messages) {
        if (m.body.length > 20) expect(json, isNot(contains(m.body)));
      }
      expect(sideEffects(app), 0);
    },
  );

  testWidgets(
    'REQ-011: an older server (no mail_read) never sees mailConnected',
    (tester) async {
      final app = await start(
        tester,
        server: const ServerInfo(
          realCalls: false,
          brain: 'openai',
          features: {'intent'},
        ),
      );
      await sendText(tester, '제주 호텔 예약 언제였지?');
      expect(
        app.calls.intakeContexts.last.containsKey('mailConnected'),
        isFalse,
      );
    },
  );

  testWidgets(
    'AC-019 not connected: [연결하기] opens the Gmail detail; no mail read',
    (tester) async {
      final app = await start(tester, prefs: named);
      await sendText(tester, '제주 호텔 예약 언제였지?');
      expect(app.calls.intakeContexts.last['mailConnected'], isFalse);
      expect(card, findsOneWidget);
      expect(find.byKey(const Key('mail-lookup-connect')), findsOneWidget);
      expect(app.calls.mailReadCalls, isEmpty);
      await tapAndSettle(tester, find.byKey(const Key('mail-lookup-connect')));
      expect(find.byKey(const Key('connection-detail')), findsOneWidget);
    },
  );

  testWidgets('AC-011: mailNotConnected from the server: its line and [연결하기]', (
    tester,
  ) async {
    final app = await start(tester, prefs: named, notConnected: true);
    await sendText(tester, '제주 호텔 예약 언제였지?');
    expect(line(tester), '메일이 연결되어 있지 않아요');
    expect(find.byKey(const Key('mail-lookup-connect')), findsOneWidget);
    expect(app.calls.mailReadCalls, isEmpty);
  });

  testWidgets('AC-011 web: the server line plus "휴대폰 앱에서 연결해 주세요", no button', (
    tester,
  ) async {
    final app = await start(
      tester,
      prefs: named,
      notConnected: true,
      platform: MapPlatform.web,
    );
    await sendText(tester, '제주 호텔 예약 언제였지?');
    expect(app.calls.intakeContexts.last['mailConnected'], isFalse);
    expect(line(tester), contains('이 기기에서는 쓸 수 없어요, 휴대폰 앱에서 연결해 주세요'));
    expect(
      find.descendant(of: card, matching: find.byType(OutlinedButton)),
      findsNothing,
    );
    expect(find.byKey(const Key('mail-lookup-connect')), findsNothing);
  });

  // OD-4: a release build without the KOLBI_*_ENABLED values offers no mailbox.
  for (final fromServer in [true, false]) {
    testWidgets(
      'OD-4 no mailbox offered (server says so: $fromServer): the preparing line, no [연결하기]',
      (tester) async {
        final app = await start(
          tester,
          prefs: named,
          notConnected: fromServer,
          gmailEnabled: false,
          outlook: EmptyMail(),
          outlookEnabled: false,
        );
        await sendText(tester, '제주 호텔 예약 언제였지?');
        expect(line(tester), '메일 연결은 아직 준비 중이에요');
        expect(
          find.descendant(of: card, matching: find.byType(OutlinedButton)),
          findsNothing,
        );
        expect(app.calls.mailReadCalls, isEmpty);
      },
    );
  }

  testWidgets('OD-4 only Outlook offered: [연결하기] opens the Outlook detail', (
    tester,
  ) async {
    await start(
      tester,
      prefs: named,
      gmailEnabled: false,
      outlook: EmptyMail(),
    );
    await sendText(tester, '제주 호텔 예약 언제였지?');
    await tapAndSettle(tester, find.byKey(const Key('mail-lookup-connect')));
    expect(find.text('Outlook 메일'), findsWidgets);
  });

  testWidgets('AC-019 needs reauth: [다시 연결]; nothing searched', (tester) async {
    final mail = EmptyMail();
    final app = await start(
      tester,
      prefs: {...linked, 'connections.gmail.lastCheck': 'failed'},
      mail: mail,
    );
    await sendText(tester, '제주 호텔 예약 언제였지?');
    expect(find.byKey(const Key('mail-lookup-reconnect')), findsOneWidget);
    expect(mail.searches, 0);
    expect(app.calls.mailReadCalls, isEmpty);
  });

  testWidgets(
    'AC-019 empty: no server call, [다른 말로 찾기] puts the sentence back',
    (tester) async {
      final mail = EmptyMail();
      final app = await start(tester, mail: mail);
      await sendText(tester, '제주 호텔 예약 언제였지?');
      expect(mail.searches, 1);
      expect(app.calls.mailReadCalls, isEmpty);
      expect(find.byKey(const Key('mail-lookup-rephrase')), findsOneWidget);
      await tapAndSettle(tester, find.byKey(const Key('mail-lookup-rephrase')));
      expect(card, findsNothing);
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(const Key('chat-input')),
                matching: find.byType(TextField),
              ),
            )
            .controller!
            .text,
        '제주 호텔 예약 언제였지?',
      );
    },
  );

  testWidgets('AC-019 503: [다시 시도] reads again, then the result', (
    tester,
  ) async {
    final app = await start(
      tester,
      error: const ApiException('mail_failed', 'x', statusCode: 503),
    );
    await sendText(tester, '제주 호텔 예약 언제였지?');
    expect(find.byKey(const Key('mail-lookup-retry')), findsOneWidget);
    expect(chatOf(tester).entries.whereType<MailLookupResult>(), isEmpty);
    app.calls.mailReadError = null;
    await tapAndSettle(tester, find.byKey(const Key('mail-lookup-retry')));
    expect(app.calls.mailReadCalls, hasLength(2));
    expect(result, findsOneWidget);
    expect(card, findsNothing);
  });

  testWidgets(
    'S-1: a 1,000-character sentence reaches /v1/mail/read as at most 500 characters',
    (tester) async {
      final app = await start(tester);
      final long = '제주 호텔 예약 언제였지? ${'아주 긴 설명 ' * 200}'.substring(0, 1000);
      expect(long.length, 1000);
      await sendText(tester, long);
      expect(app.calls.mailReadCalls, hasLength(1));
      final sent = app.calls.mailReadCalls.single.request;
      expect(sent.runes.length, lessThanOrEqualTo(500));
      expect(long, startsWith(sent));
      expect(result, findsOneWidget);
    },
  );

  testWidgets(
    'S-1: a 400 bad_request offers no [다시 시도]; the mail is not sent again',
    (tester) async {
      final app = await start(
        tester,
        error: const ApiException('bad_request', 'x', statusCode: 400),
      );
      await sendText(tester, '제주 호텔 예약 언제였지?');
      expect(card, findsOneWidget);
      expect(find.byKey(const Key('mail-lookup-retry')), findsNothing);
      expect(find.byKey(const Key('mail-lookup-rephrase')), findsOneWidget);
      expect(line(tester), mailRejectedLine);
      await settle(tester);
      expect(app.calls.mailReadCalls, hasLength(1));
      expect(chatOf(tester).entries.whereType<MailLookupResult>(), isEmpty);
    },
  );

  testWidgets(
    'Nit 8: the screen going away while the mailbox is searched uses no WidgetRef and sends nothing',
    (tester) async {
      final gate = Completer<void>();
      final app = await start(tester, mail: HeldMail(gate));
      await sendText(tester, '제주 호텔 예약 언제였지?');
      expect(card, findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      gate.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(app.calls.mailReadCalls, isEmpty);
    },
  );

  testWidgets('AC-020b limit: the line, no button, nothing stored', (
    tester,
  ) async {
    await start(tester, json: {'limitReached': true});
    await sendText(tester, '제주 호텔 예약 언제였지?');
    expect(line(tester), '오늘 메일 찾기 횟수를 다 썼어요. 내일 다시 해 주세요.');
    for (final k in ['connect', 'reconnect', 'rephrase', 'retry']) {
      expect(find.byKey(Key('mail-lookup-$k')), findsNothing);
    }
    expect(chatOf(tester).entries.whereType<MailLookupResult>(), isEmpty);
  });

  testWidgets(
    'AC-018: [캘린더에 추가] opens the add sheet with the mail draft; adding records no task id',
    (tester) async {
      final device = ScriptedCalendar(status: PermissionView.granted);
      final app = await start(
        tester,
        prefs: {...linked, 'connections.deviceCalendar.enabled': true},
        device: device,
      );
      await sendText(tester, '제주 호텔 예약 언제였지?');
      await tapAndSettle(tester, find.byKey(const Key('mail-item-calendar-0')));
      expect(find.byKey(const Key('calendar-add-sheet')), findsOneWidget);
      expect(find.byKey(const Key('calendar-add-place')), findsOneWidget);
      expect(device.inserted, isEmpty);
      await tapAndSettle(tester, find.byKey(const Key('calendar-add')));
      expect(device.inserted, hasLength(1));
      final draft = device.inserted.single.draft;
      expect(draft.taskId, isNull);
      expect(draft.title, '제주 호텔');
      expect(draft.place, '제주시');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(addedTaskIdsKey) ?? const <String>[], isEmpty);
      expect(sideEffects(app), 0);
    },
  );

  testWidgets(
    'AC-021c: a partial failure adds "Gmail 다시 연결이 필요해요" to the card',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MailLookupCard(
              onAddToCalendar: (_) {},
              onReconnect: (_) {},
              reading: MailReading.fromServer(
                readJson,
                [
                  MailSource(
                    account: 'Outlook',
                    from: 'a',
                    subject: 's',
                    received: DateTime.utc(2026, 12, 1),
                  ),
                ],
                reconnect: const ['Gmail'],
              ),
            ),
          ),
        ),
      );
      expect(find.text('Gmail 다시 연결이 필요해요'), findsOneWidget);
    },
  );

  testWidgets(
    'AC-017a: the one card says it is searching, then "메일 N통 읽는 중", then the result',
    (tester) async {
      final hold = Completer<void>();
      final app = await start(tester, hold: hold);
      await sendText(tester, '제주 호텔 예약 언제였지?');
      final n = app.calls.mailReadCalls.single.messages.length;
      expect(line(tester), '메일 $n통 읽는 중이에요');
      expect(card, findsOneWidget);
      hold.complete();
      await settle(tester);
      expect(card, findsNothing);
      expect(result, findsOneWidget);
    },
  );

  testWidgets('AC-004d: a search 401 makes the card offer [다시 연결]', (
    tester,
  ) async {
    final app = await start(tester, mail: RefusingMail());
    await sendText(tester, '제주 호텔 예약 언제였지?');
    expect(find.byKey(const Key('mail-lookup-reconnect')), findsOneWidget);
    expect(app.calls.mailReadCalls, isEmpty);
  });

  testWidgets(
    'AC-020c: the next intake sees the result as one [메일] line, never an assistant line',
    (tester) async {
      final app = await start(tester);
      await sendText(tester, '제주 호텔 예약 언제였지?');
      await sendText(tester, '고마워');
      final history =
          (app.calls.intakeContexts.last['history'] as List?) ?? const [];
      final mail = [
        for (final h in history)
          if (h is Map && h['role'] == 'mail') h['text'] as String,
      ];
      expect(mail, hasLength(1));
      expect(mail.single, startsWith('[메일] '));
      expect(mail.single.length, lessThanOrEqualTo(120));
      expect(mail.single, isNot(contains(readJson['answer']! as String)));
      for (final h in history) {
        if (h is Map && h['role'] == 'assistant') {
          expect(h['text'], isNot(contains('제주 호텔 체크인')));
        }
      }
    },
  );

  testWidgets(
    'AC-020b + AC-021c: a stored card comes back the same after a restart and starts nothing',
    (tester) async {
      final reading = MailReading.fromServer(readJson, [
        MailSource(
          account: 'Gmail',
          from: 'Hotel',
          subject: '예약 확인',
          received: DateTime.utc(2026, 12, 1),
        ),
      ]);
      final app = await start(
        tester,
        seed: [
          MailLookupResult(
            id: 'm1',
            createdAt: DateTime.utc(2026, 12, 1),
            reading: reading,
          ),
        ],
      );
      expect(result, findsOneWidget);
      expect(find.byKey(const Key('mail-item-0')), findsOneWidget);
      expect(app.calls.intakeCalls, isEmpty);
      expect(app.calls.mailReadCalls, isEmpty);
      expect(sideEffects(app), 0);
    },
  );
}

class RefusingMail implements MailPort {
  @override
  MailAccountKind get kind => MailAccountKind.gmail;
  @override
  Future<List<MailMessage>> search(MailQuery query) async =>
      throw const MailFailure(MailFailureKind.permission);
}

/// A mailbox of [kind] that fails with [failure] on every search.
class FailingMail implements MailPort {
  FailingMail(this.kind, this.failure);
  @override
  final MailAccountKind kind;
  final MailFailureKind failure;
  @override
  Future<List<MailMessage>> search(MailQuery query) async =>
      throw MailFailure(failure);
}

/// An empty mailbox of [kind].
class EmptyBox implements MailPort {
  EmptyBox(this.kind);
  @override
  final MailAccountKind kind;
  @override
  Future<List<MailMessage>> search(MailQuery query) async => const [];
}

/// A mailbox whose search waits for [gate] (the screen can go away meanwhile).
class HeldMail implements MailPort {
  HeldMail(this.gate);
  final Completer<void> gate;
  @override
  MailAccountKind get kind => MailAccountKind.gmail;
  @override
  Future<List<MailMessage>> search(MailQuery query) async {
    await gate.future;
    return OneMail(MailAccountKind.gmail).search(query);
  }
}

/// One message from [kind], received [hoursAgo] before the shell's now.
class OneMail implements MailPort {
  OneMail(this.kind, {this.hoursAgo = 2});
  @override
  final MailAccountKind kind;
  final int hoursAgo;
  int searches = 0;
  @override
  Future<List<MailMessage>> search(MailQuery query) async {
    searches++;
    return [
      MailMessage(
        account: kind,
        id: '${kind.name}-1',
        from: '${kind.label} 보낸이 <a@${kind.name}.example>',
        subject: '제주 호텔 예약 확인 (${kind.label})',
        received: shellNow.subtract(Duration(hours: hoursAgo)),
        body: '체크인 12월 20일 오후 3시',
      ),
    ];
  }
}

// SPEC-INTG-002 PR②b: Gmail and Outlook mail together (AC-017 b, AC-019 d, AC-023 b).
void outlookMailTests() {
  const both = <String, Object>{
    ...linked,
    'connections.outlookMail.linked': true,
    'connections.outlookMail.lastCheck': 'ok',
  };

  testWidgets(
    'AC-017 b: both mailboxes are searched together; one batch, both sources, both marked used',
    (tester) async {
      final gmail = OneMail(MailAccountKind.gmail);
      final outlook = OneMail(MailAccountKind.outlook, hoursAgo: 1);
      final app = await start(
        tester,
        prefs: both,
        mail: gmail,
        outlook: outlook,
      );
      await sendText(tester, '제주 호텔 예약 언제였지?');
      expect(app.calls.intakeContexts.last['mailConnected'], isTrue);
      expect(gmail.searches, 1);
      expect(outlook.searches, 1);
      final sent = app.calls.mailReadCalls.single;
      expect(sent.messages.map((m) => m.account).toSet(), {
        MailAccountKind.gmail,
        MailAccountKind.outlook,
      });
      expect(result, findsOneWidget);
      expect(
        find.byKey(const Key('mail-lookup-reconnect-Gmail')),
        findsNothing,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('connections.gmail.lastUsedAt'), isNotNull);
      expect(prefs.getString('connections.outlookMail.lastUsedAt'), isNotNull);
    },
  );

  testWidgets(
    'AC-019 d: Gmail 401 and Outlook found → the result, plus "Gmail 다시 연결이 필요해요"',
    (tester) async {
      final outlook = OneMail(MailAccountKind.outlook);
      final app = await start(
        tester,
        prefs: both,
        mail: RefusingMail(),
        outlook: outlook,
      );
      await sendText(tester, '제주 호텔 예약 언제였지?');
      final sent = app.calls.mailReadCalls.single;
      expect(sent.messages.map((m) => m.account).toSet(), {
        MailAccountKind.outlook,
      });
      expect(result, findsOneWidget);
      expect(card, findsNothing);
      expect(
        find.byKey(const Key('mail-lookup-reconnect-Gmail')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('mail-lookup-reconnect-Outlook')),
        findsNothing,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('connections.gmail.lastUsedAt'), isNull);
      expect(prefs.getString('connections.outlookMail.lastUsedAt'), isNotNull);
    },
  );

  testWidgets(
    'S-2 a: Gmail 401 and Outlook 0 messages → "없어요" plus "Gmail 다시 연결이 필요해요" and its [다시 연결]',
    (tester) async {
      final app = await start(
        tester,
        prefs: both,
        mail: RefusingMail(),
        outlook: EmptyBox(MailAccountKind.outlook),
      );
      await sendText(tester, '제주 호텔 예약 언제였지?');
      expect(app.calls.mailReadCalls, isEmpty);
      expect(card, findsOneWidget);
      expect(line(tester), mailEmptyLine);
      expect(find.byKey(const Key('mail-lookup-rephrase')), findsOneWidget);
      expect(find.text('Gmail 다시 연결이 필요해요'), findsOneWidget);
      final button = find.byKey(
        const Key('mail-lookup-reconnect-button-Gmail'),
      );
      expect(button, findsOneWidget);
      expect(
        find.byKey(const Key('mail-lookup-reconnect-Outlook')),
        findsNothing,
      );
      await tapAndSettle(tester, button);
      expect(find.byKey(const Key('connection-detail')), findsOneWidget);
    },
  );

  testWidgets(
    'S-2 b: Gmail 5xx and Outlook found → the result plus "Gmail에서는 찾지 못했어요"',
    (tester) async {
      final app = await start(
        tester,
        prefs: both,
        mail: FailingMail(MailAccountKind.gmail, MailFailureKind.server),
        outlook: OneMail(MailAccountKind.outlook),
      );
      await sendText(tester, '제주 호텔 예약 언제였지?');
      final sent = app.calls.mailReadCalls.single;
      expect(sent.messages.map((m) => m.account).toSet(), {
        MailAccountKind.outlook,
      });
      expect(result, findsOneWidget);
      expect(find.text('Gmail에서는 찾지 못했어요'), findsOneWidget);
      expect(
        find.byKey(const Key('mail-lookup-reconnect-Gmail')),
        findsNothing,
      );
      final stored = chatOf(tester).entries.whereType<MailLookupResult>();
      expect(stored.single.reading.missed, ['Gmail']);
    },
  );

  testWidgets(
    'S-2 c: Gmail offline and Outlook 0 messages → "없어요" plus "Gmail에서는 찾지 못했어요"',
    (tester) async {
      await start(
        tester,
        prefs: both,
        mail: FailingMail(MailAccountKind.gmail, MailFailureKind.network),
        outlook: EmptyBox(MailAccountKind.outlook),
      );
      await sendText(tester, '제주 호텔 예약 언제였지?');
      expect(line(tester), mailEmptyLine);
      expect(find.text('Gmail에서는 찾지 못했어요'), findsOneWidget);
    },
  );

  testWidgets(
    'S-2 d: the stored result\'s reconnect line carries its own [다시 연결]',
    (tester) async {
      await start(
        tester,
        prefs: both,
        mail: RefusingMail(),
        outlook: OneMail(MailAccountKind.outlook),
      );
      await sendText(tester, '제주 호텔 예약 언제였지?');
      expect(result, findsOneWidget);
      final button = find.byKey(
        const Key('mail-lookup-reconnect-button-Gmail'),
      );
      expect(button, findsOneWidget);
      await tapAndSettle(tester, button);
      expect(find.byKey(const Key('connection-detail')), findsOneWidget);
    },
  );

  testWidgets(
    'AC-023 b: Outlook mail alone needing a new sign-in → [다시 연결] opens the Outlook mail detail',
    (tester) async {
      final outlook = OneMail(MailAccountKind.outlook);
      final app = await start(
        tester,
        prefs: {
          ...named,
          'connections.outlookMail.linked': true,
          'connections.outlookMail.lastCheck': 'failed',
        },
        outlook: outlook,
      );
      await sendText(tester, '제주 호텔 예약 언제였지?');
      expect(app.calls.intakeContexts.last['mailConnected'], isTrue);
      expect(outlook.searches, 0);
      expect(app.calls.mailReadCalls, isEmpty);
      await tapAndSettle(
        tester,
        find.byKey(const Key('mail-lookup-reconnect')),
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('connection-detail')),
          matching: find.text('Outlook 메일'),
        ),
        findsWidgets,
      );
    },
  );
}
