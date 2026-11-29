// SPEC-CHAT-004: the conversation history on the device. Only fakes and SharedPreferences mock values: no real
// calls, no real external API (epic D-6). "Restarting the app" is a new ProviderScope over the same
// SharedPreferences values; "starting the app" is calling startChatHistory (widget tests never run main()).
import 'dart:async';
import 'dart:convert';

import 'package:callmate/app.dart';
import 'package:callmate/core/chat/conversation_store.dart';
import 'package:callmate/core/chat/device_conversation_store.dart';
import 'package:callmate/core/clock.dart';
import 'package:callmate/core/config/app_settings.dart';
import 'package:callmate/features/assistant/conversation.dart';
import 'package:callmate/features/assistant/speech/speech_recognizer.dart';
import 'package:callmate/features/calls/data/calls_repository.dart';
import 'package:callmate/features/settings/settings_screen.dart';
import 'package:callmate/shell/chat_cards.dart';
import 'package:callmate/shell/navigation.dart';
import 'package:callmate/shell/place_search.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../packages/kolbi_core/test/support/conversation_store_contract.dart';
import 'support/fake_location_reader.dart';
import 'support/fake_places_repository.dart';
import 'support/fake_speech_recognizer.dart';
import 'support/shell_support.dart';

const field = Key('home-intake-field');
const send = Key('home-intake-send');
const confirmStart = Key('chat-confirm-start');
const dialNow = Key('chat-dial-now');
const dialCancel = Key('chat-dial-cancel');
Finder get countdown => find.byKey(const Key('chat-countdown'));
Finder get confirmCard => find.byKey(const Key('chat-confirm'));
Finder get pendingSlot => find.byKey(const Key('chat-pending-slot'));

const named = <String, Object>{
  'requesterName': '김민수',
  'trustNoticeAcknowledged': true,
  'androidSpeechServiceNoticeAcknowledged': true,
};
const confirmMode = <String, Object>{...named, 'callStartMode': 'confirm'};
const autoMode = <String, Object>{...named, 'callStartMode': 'auto'};

const realServer = ServerInfo(
  provider: 'kat',
  realCalls: true,
  brain: 'openai',
);

IntakeResult readyResult() => IntakeResult.fromJson({
  'draft': {
    'targetName': '라 파스타',
    'phoneNumber': '+8221234567',
    'goal': '금요일 7시 2명 예약',
    'conditions': ['창가 자리'],
    'language': 'ko',
  },
  'missing': <String>[],
  'phoneSource': 'history',
  'source': 'llm',
});

const needsPlace = IntakeResult(
  draft: PlanDraft(goal: '금요일 7시 2명 예약', source: IntakeSource.llm),
  missing: ['phoneNumber'],
  placeQuery: '강남역 파스타집',
);

/// The calls fake: a real server for the countdown, a list that can be held or fail.
class StorageCalls extends CountingCallsRepository {
  StorageCalls() : super(const []);

  Completer<void>? listHold;
  bool keepCreated = true;

  @override
  Future<ServerInfo> serverInfo() async => realServer;

  @override
  Future<List<CallTask>> list() async {
    await listHold?.future;
    final tasks = await super.list();
    return keepCreated ? tasks : const [];
  }
}

/// The app's clock, movable by the tests.
class TestClock {
  DateTime now = shellNow;
  DateTime call() => now;
}

class StorageApp {
  StorageApp(this.calls, this.preferences, this.clock);
  StorageCalls calls;
  final SharedPreferences preferences;
  final TestClock clock;
}

/// The conversation records on the device, joined (acceptance.md "저장된 문자열").
String chatValues(SharedPreferences prefs) => [
  for (final key in prefs.getKeys())
    if (key.startsWith(chatHistoryKeyPrefix)) '${prefs.get(key)}',
].join('\n');

Map<String, Object?> record(SharedPreferences prefs) {
  final id = prefs.getString(localProfileIdKey)!;
  return jsonDecode(prefs.getString('$chatHistoryKeyPrefix$id')!)
      as Map<String, Object?>;
}

List<Map<String, Object?>> recordEntries(SharedPreferences prefs) => [
  for (final e in record(prefs)['entries']! as List)
    (e as Map).cast<String, Object?>(),
];

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(CallMateApp)));

ConversationController conversation(WidgetTester tester) =>
    containerOf(tester).read(conversationProvider.notifier);

/// The whole app over [preferences] (a restart when the same values are passed again).
Future<void> _pumpApp(
  WidgetTester tester,
  StorageApp app, {
  FakePlacesRepository? places,
  List<Override> overrides = const [],
}) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    ProviderScope(
      retry: (retryCount, error) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(app.preferences),
        callsRepositoryProvider.overrideWithValue(app.calls),
        placesRepositoryProvider.overrideWithValue(
          places ?? FakePlacesRepository(),
        ),
        locationReaderProvider.overrideWithValue(FakeLocationReader()),
        clockProvider.overrideWithValue(app.clock.call),
        speechRecognizerProvider.overrideWithValue(FakeSpeechRecognizer()),
        ...overrides,
      ],
      child: const CallMateApp(),
    ),
  );
  await settle(tester);
}

Future<StorageApp> pumpStorage(
  WidgetTester tester, {
  Map<String, Object> prefs = confirmMode,
  IntakeResult? intake,
  FakePlacesRepository? places,
  Size size = const Size(800, 2400),
  double textScale = 1,
  bool open = true,
  bool start = false,
  List<Override> overrides = const [],
}) async {
  await tester.pumpWidget(const SizedBox());
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  SharedPreferences.setMockInitialValues(prefs);
  final preferences = await SharedPreferences.getInstance();
  final app = StorageApp(newCalls(intake), preferences, TestClock());
  await _pumpApp(tester, app, places: places, overrides: overrides);
  if (start) startChatHistory(containerOf(tester));
  if (open) await reopen(tester);
  return app;
}

StorageCalls newCalls(IntakeResult? intake) => StorageCalls()
  ..intakeResult = intake
  ..nextCreated = shellTask('task-9', '라 파스타', status: 'planning');

/// Closes the app and opens it again over the same values: a new container, a new store, nothing pending.
Future<void> restart(
  WidgetTester tester,
  StorageApp app, {
  bool open = true,
  bool start = true,
  StorageCalls? calls,
}) async {
  if (calls != null) app.calls = calls;
  await _pumpApp(tester, app);
  if (start) startChatHistory(containerOf(tester));
  await tester.pump();
  if (open) await reopen(tester);
}

Future<void> reopen(WidgetTester tester) async {
  openAssistant(appRouter(tester), text: true);
  await settle(tester);
}

Future<void> sendText(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(field), text);
  await tester.pump();
  await tester.tap(find.byKey(send));
  for (var i = 0; i < 6; i++) {
    await tester.pump();
  }
}

/// [seconds] in steps of 100 ms (no settle, so a countdown keeps its pace).
Future<void> wait(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 10).round(); i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> tapNow(WidgetTester tester, Key key) async {
  await tester.tap(find.byKey(key));
  for (var i = 0; i < 4; i++) {
    await tester.pump();
  }
}

/// A started task: send, [이대로 시작], the status card and the summary.
Future<void> startTask(WidgetTester tester, String text) async {
  await sendText(tester, text);
  await settle(tester);
  await tester.tap(find.byKey(confirmStart));
  await settle(tester);
}

UserSaid said(String id, DateTime at, [String? text]) =>
    UserSaid(id: id, createdAt: at, text: text ?? id, spoken: false);

/// A version 1 record for [profile] holding [entries].
String recordOf(String profile, List<StoredChatEntry> entries) =>
    encodeChatRecord(profile, entries);

/// The device adapter that records each port call (AC-001).
class RecordingDeviceStore extends DeviceConversationStore {
  RecordingDeviceStore(super.prefs, super.profileId);

  final calls = <String>[];

  @override
  void add(StoredChatEntry entry) {
    calls.add('add');
    super.add(entry);
  }

  @override
  void remove(String id) {
    calls.add('remove');
    super.remove(id);
  }

  @override
  void removeMany(Iterable<String> ids) {
    calls.add('removeMany');
    super.removeMany(ids);
  }

  @override
  void clear() {
    calls.add('clear');
    super.clear();
  }

  @override
  bool importAll(
    ChatArchive archive, {
    required DateTime now,
    required ChatRetention retention,
  }) {
    calls.add('importAll');
    return super.importAll(archive, now: now, retention: retention);
  }
}

Future<void> openSettingsScreen(WidgetTester tester) async {
  openSettings(appRouter(tester));
  await settle(tester);
}

Future<void> chooseRetention(WidgetTester tester, String key) async {
  await tapAndSettle(tester, find.byKey(Key('chat-retention-$key')));
}

Future<void> back(WidgetTester tester) async {
  appRouter(tester).pop();
  await settle(tester);
}

/// The record for [profile] on a device that also has [extra] values.
Map<String, Object> deviceWith(
  List<StoredChatEntry> entries, {
  String profile = 'mine',
  Map<String, Object> extra = const {},
  Map<String, Object> base = confirmMode,
}) => {
  ...base,
  localProfileIdKey: profile,
  '$chatHistoryKeyPrefix$profile': recordOf(profile, entries),
  ...extra,
};

DateTime daysAgo(int days) => shellNow.subtract(Duration(days: days));

void main() {
  group('device adapter port suite (AC-015)', () {
    late SharedPreferences prefs;
    setUpAll(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
    });
    conversationStoreContract(
      name: 'DeviceConversationStore',
      make: () {
        prefs.clear();
        return DeviceConversationStore(prefs, 'p1');
      },
      test: test,
      expect: expect,
    );

    test('a record decoded once is not decoded again while unchanged', () {
      prefs.clear();
      final store = DeviceConversationStore(prefs, 'p1')
        ..add(said('a', shellNow));
      expect(identical(store.entries.first, store.entries.first), isTrue);
    });
  });

  group('storing and restarting (M2)', () {
    testWidgets(
      'AC-001: one record per profile ID, version 1; another ID is never shown',
      (tester) async {
        final app = await pumpStorage(tester, intake: readyResult());
        expect(app.preferences.getString(localProfileIdKey), isNotNull);
        await sendText(tester, '라 파스타 금요일 7시 예약해 줘');
        await settle(tester);
        final id = app.preferences.getString(localProfileIdKey)!;
        expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(id), isTrue, reason: id);
        expect(record(app.preferences)['schemaVersion'], 1);
        expect(record(app.preferences)['profileId'], id);
        expect(recordEntries(app.preferences).first['kind'], 'userSaid');

        // Another ID's record, before the start purge: not shown.
        SharedPreferences.setMockInitialValues({
          ...confirmMode,
          localProfileIdKey: 'mine',
          'chatHistory.other': recordOf('other', [
            said('o1', shellNow, '다른 사람의 대화'),
          ]),
        });
        final other = StorageApp(
          newCalls(null),
          await SharedPreferences.getInstance(),
          TestClock(),
        );
        await restart(tester, other, start: false);
        expect(find.text('다른 사람의 대화'), findsNothing);
        expect(find.text('이런 부탁도 할 수 있어요'), findsOneWidget);
      },
    );

    testWidgets(
      'AC-001: the controller adds one entry at a time, never the list',
      (tester) async {
        SharedPreferences.setMockInitialValues(confirmMode);
        final prefs = await SharedPreferences.getInstance();
        final store = RecordingDeviceStore(prefs, 'p1');
        await pumpStorage(
          tester,
          prefs: confirmMode,
          overrides: [conversationStoreProvider.overrideWithValue(store)],
        );
        for (final text in ['첫 번째 부탁이에요', '두 번째 부탁이에요', '세 번째 부탁이에요']) {
          await sendText(tester, text);
          await settle(tester);
        }
        expect(store.calls, isNotEmpty);
        expect(store.calls.toSet(), {'add'});
        expect(store.entries.whereType<UserSaid>().map((e) => e.text), [
          '첫 번째 부탁이에요',
          '두 번째 부탁이에요',
          '세 번째 부탁이에요',
        ]);
      },
    );

    testWidgets(
      'AC-002: the history comes back in order; the task status is read again',
      (tester) async {
        final app = await pumpStorage(tester, intake: readyResult());
        await startTask(tester, '라 파스타 금요일 7시 예약해 줘');
        expect(find.byKey(const Key('chat-task-task-9')), findsOneWidget);
        conversation(tester).say('비서의 한 마디예요');
        await settle(tester);

        Future<void> expectHistory() async {
          final texts = [
            '라 파스타 금요일 7시 예약해 줘',
            '라 파스타에 전화를 시작했어요',
            '비서의 한 마디예요',
          ];
          final ys = [
            for (final t in texts) tester.getTopLeft(find.text(t).first).dy,
          ];
          expect(ys, [...ys]..sort(), reason: 'same order');
          expect(find.byKey(const Key('chat-task-task-9')), findsOneWidget);
        }

        // (1) The task list still loading.
        final hold = Completer<void>();
        await restart(tester, app, calls: newCalls(null)..listHold = hold);
        await expectHistory();
        expect(find.text('불러오는 중'), findsOneWidget);
        hold.complete();
        await settle(tester);

        // (2) The list failed.
        await restart(
          tester,
          app,
          calls: newCalls(null)..listError = Exception('offline'),
        );
        await expectHistory();
        expect(find.text('상태를 불러오지 못했어요'), findsOneWidget);

        // (3) Read, and the task is gone.
        await restart(tester, app, calls: newCalls(null)..keepCreated = false);
        await expectHistory();
        expect(find.text('라 파스타 — 지워진 업무예요'), findsOneWidget);
      },
    );

    testWidgets(
      'AC-002: a counting countdown never comes back; 0 requests 10 s after restart',
      (tester) async {
        final app = await pumpStorage(
          tester,
          prefs: autoMode,
          intake: readyResult(),
        );
        await sendText(tester, '라 파스타 금요일 7시 예약해 줘');
        await tester.pump();
        expect(countdown, findsOneWidget);
        await wait(tester, 1);
        await restart(tester, app, calls: newCalls(readyResult()));
        expect(countdown, findsNothing);
        expect(pendingSlot, findsNothing);
        await wait(tester, 10);
        expect(app.calls.createRequests, isEmpty);
        expect(find.text('라 파스타 금요일 7시 예약해 줘'), findsOneWidget);
      },
    );

    testWidgets(
      'AC-003: only the place actually called is stored, in the status and its summary',
      (tester) async {
        final app = await pumpStorage(tester, intake: needsPlace);
        await sendText(tester, '강남역 파스타집 금요일 7시 2명 예약해 줘');
        await settle(tester);
        for (final name in ['라 파스타', '파스타 하우스', '봉골레 키친']) {
          expect(find.text(name), findsWidgets, reason: name);
        }
        await tester.tap(find.byKey(const Key('place-call-k1')));
        await settle(tester);
        await tester.tap(find.byKey(confirmStart));
        await settle(tester);
        expect(app.calls.createRequests.single.targetName, '라 파스타');
        final stored = chatValues(app.preferences);
        for (final marker in [
          '파스타 하우스',
          '봉골레 키친',
          '응급 파스타',
          '02-111-0000',
          '+8221110000',
          '테헤란로',
          '"k1"',
          '"k2"',
          'latitude',
          'longitude',
        ]) {
          expect(stored.contains(marker), isFalse, reason: marker);
        }
        final withName = [
          for (final e in recordEntries(app.preferences))
            if (jsonEncode(e).contains('라 파스타')) e['kind'],
        ];
        expect(withName, ['taskStatus', 'summary']);
        final summary = recordEntries(app.preferences)
            .where((e) => e['kind'] == 'summary')
            .last;
        expect(
          Summary.started(
            id: 's',
            createdAt: shellNow,
            targetName: (summary['payload']! as Map)['targetName']! as String,
          ).text,
          '라 파스타에 전화를 시작했어요',
        );
      },
    );

    testWidgets(
      'AC-003: a place chosen, then cancelled, leaves no name at all',
      (tester) async {
        final app = await pumpStorage(
          tester,
          prefs: autoMode,
          intake: needsPlace,
        );
        await sendText(tester, '강남역 파스타집 금요일 7시 2명 예약해 줘');
        await settle(tester);
        // A real server and a region word: the first search may pick by itself.
        if (countdown.evaluate().isEmpty) {
          await tester.tap(find.byKey(const Key('place-call-k1')));
          await tester.pump();
          await tester.pump();
        }
        expect(countdown, findsOneWidget);
        await tapNow(tester, dialCancel);
        await settle(tester);
        expect(app.calls.createRequests, isEmpty);
        final stored = chatValues(app.preferences);
        expect(stored.contains('라 파스타'), isFalse);
        expect(stored.contains('chosePlace'), isTrue);
        expect(stored.contains('cancelled'), isTrue);
        // No draft or card field reaches the record (the pending kinds have no stored form).
        for (final marker in [
          'placeAddress',
          '+8221110000',
          '"phoneNumber"',
          '"goal"',
          '"conditions"',
          '"draft"',
        ]) {
          expect(stored.contains(marker), isFalse, reason: marker);
        }
        // The port takes stored entries only: `store.add(CountdownPrompt(...))` does not compile.
        final store = containerOf(tester).read(conversationStoreProvider);
        expect(store.add, isA<void Function(StoredChatEntry)>());
      },
    );

    testWidgets('AC-003: a task\'s transcript and approval are never stored', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues(confirmMode);
      final app = await pumpStorage(tester, intake: readyResult());
      app.calls.nextCreated = shellTask(
        'task-9',
        '라 파스타',
        approvals: [pendingApproval()],
      );
      await startTask(tester, '라 파스타 금요일 7시 예약해 줘');
      await restart(tester, app);
      expect(find.byKey(const Key('chat-task-task-9')), findsOneWidget);
      final stored = chatValues(app.preferences);
      for (final marker in [
        '네, 라 파스타입니다.',
        '예약 문의드립니다.',
        '예약금 1만 원 결제가 필요합니다',
        '1만 원',
      ]) {
        expect(stored.contains(marker), isFalse, reason: marker);
      }
    });

    testWidgets(
      'AC-004: the bubble shows the masked value at once; the server got the original',
      (tester) async {
        final app = await pumpStorage(tester, intake: readyResult());
        await sendText(tester, '카드 4111111111111111로 결제해 줘');
        await settle(tester);
        expect(find.text('카드 ••••로 결제해 줘'), findsOneWidget);
        expect(find.text('카드 4111111111111111로 결제해 줘'), findsNothing);
        expect(app.calls.intakeCalls, ['카드 4111111111111111로 결제해 줘']);
        await restart(tester, app);
        expect(find.text('카드 ••••로 결제해 줘'), findsOneWidget);
        expect(chatValues(app.preferences).contains('4111'), isFalse);
      },
    );

    testWidgets('AC-004: assistant lines and names are masked when stored', (
      tester,
    ) async {
      final app = await pumpStorage(tester);
      conversation(tester)
        ..say('번호 4111 1111 1111 1111 확인했어요')
        ..finishStart(
          'gone',
          const ChatStarted(
            taskId: 't-1',
            targetName: '4111-1111-1111-1111 상회',
          ),
        );
      await settle(tester);
      final stored = chatValues(app.preferences);
      expect(RegExp(r'4111').hasMatch(stored), isFalse);
      expect(stored.contains('번호 •••• 확인했어요'), isTrue);
      expect(stored.contains('•••• 상회'), isTrue);
    });

    testWidgets(
      'AC-005: broken records open as an empty conversation and are rewritten',
      (tester) async {
        for (final broken in [
          '{oops',
          jsonEncode({'profileId': 'mine', 'entries': <Object>[]}),
          jsonEncode({'schemaVersion': '1', 'entries': <Object>[]}),
          jsonEncode({'schemaVersion': 0, 'entries': <Object>[]}),
        ]) {
          final app = await pumpStorage(
            tester,
            prefs: {
              ...confirmMode,
              localProfileIdKey: 'mine',
              'chatHistory.mine': broken,
            },
            intake: readyResult(),
          );
          expect(tester.takeException(), isNull, reason: broken);
          expect(find.text('이런 부탁도 할 수 있어요'), findsOneWidget, reason: broken);
          await sendText(tester, '라 파스타 예약해 줘');
          await settle(tester);
          expect(record(app.preferences)['schemaVersion'], 1, reason: broken);
          expect(
            recordEntries(app.preferences).first['kind'],
            'userSaid',
            reason: broken,
          );
          expect(
            recordEntries(app.preferences).whereType<Map>().length,
            recordEntries(app.preferences).length,
          );
          // Only the one message (and what the assistant answered to it) is in the record.
          expect(
            recordEntries(app.preferences)
                .where((e) => e['kind'] == 'userSaid')
                .length,
            1,
            reason: broken,
          );
        }
      },
    );

    testWidgets(
      'AC-005: an unknown kind is skipped and dropped on the next write',
      (tester) async {
        final known = [said('a', shellNow, '첫 말'), said('b', shellNow, '둘째 말')];
        final raw = jsonDecode(recordOf('mine', known)) as Map<String, Object?>;
        raw['entries'] = [
          ...(raw['entries']! as List),
          {
            ...said('u', shellNow).toJson(),
            'kind': 'voiceNote',
            'payload': {'audio': 'x'},
          },
        ];
        final app = await pumpStorage(
          tester,
          prefs: {
            ...confirmMode,
            localProfileIdKey: 'mine',
            'chatHistory.mine': jsonEncode(raw),
          },
        );
        expect(find.text('첫 말'), findsOneWidget);
        expect(find.text('둘째 말'), findsOneWidget);
        conversation(tester).said('새 말', spoken: false);
        await settle(tester);
        final kinds = [
          for (final e in recordEntries(app.preferences)) e['kind'],
        ];
        expect(kinds, ['userSaid', 'userSaid', 'userSaid']);
        expect(chatValues(app.preferences).contains('voiceNote'), isFalse);
      },
    );

    testWidgets('AC-006: a 3,000-character line is stored and shown as 2,000', (
      tester,
    ) async {
      final app = await pumpStorage(tester);
      conversation(tester).said('가' * 3000, spoken: false);
      await settle(tester);
      final text =
          (recordEntries(app.preferences).single['payload']! as Map)['text']!
              as String;
      expect(text.length, 2000);
      expect(find.text('가' * 2000), findsOneWidget);
      expect(
        (recordEntries(app.preferences).single['createdAt']! as String)
            .endsWith('Z'),
        isTrue,
      );
    });
  });

  group('retention and app start (M3)', () {
    testWidgets(
      'AC-007: 30 days until chosen; a choice is stored at once, not by [저장]',
      (tester) async {
        var app = await pumpStorage(
          tester,
          prefs: {...confirmMode, 'chatRetention': 'abc'},
        );
        await openSettingsScreen(tester);
        expect(find.text('대화 기록'), findsOneWidget);
        RadioListTile<ChatRetention> tile(String key) =>
            tester.widget(find.byKey(Key('chat-retention-$key')));
        expect(tile('30d').selected, isTrue);

        app = await pumpStorage(tester, open: false);
        await openSettingsScreen(tester);
        expect(tile('30d').selected, isTrue);
        expect(app.preferences.containsKey('chatRetention'), isFalse);
        for (final label in ['7일', '30일', '90일', '지울 때까지']) {
          expect(find.text(label), findsOneWidget, reason: label);
        }
        await chooseRetention(tester, '7d');
        expect(app.preferences.getString('chatRetention'), '7d');
        expect(tile('7d').selected, isTrue);
        await tester.enterText(find.byType(TextFormField).first, '박지은');
        await tapAndSettle(tester, find.text('저장'));
        expect(app.preferences.getString('requesterName'), '박지은');
        expect(app.preferences.getString('chatRetention'), '7d');
      },
    );

    testWidgets(
      'AC-008: app start keeps 29 days and drops 31 days at the default',
      (tester) async {
        final app = await pumpStorage(
          tester,
          prefs: deviceWith([
            said('d31', daysAgo(31), '31일 전 말'),
            said('d29', daysAgo(29), '29일 전 말'),
          ]),
          open: false,
          start: true,
        );
        await reopen(tester);
        expect(find.text('31일 전 말'), findsNothing);
        expect(find.text('29일 전 말'), findsOneWidget);
        expect(
          [for (final e in recordEntries(app.preferences)) e['id']],
          ['d29'],
        );
      },
    );

    testWidgets(
      'AC-008: a shorter retention purges at once; "until deleted" keeps 400 days',
      (tester) async {
        var app = await pumpStorage(
          tester,
          prefs: deviceWith(
            [said('d8', daysAgo(8), '8일 전 말'), said('d1', daysAgo(1), '어제 말')],
            extra: {'chatRetention': '90d'},
          ),
          open: false,
        );
        await openSettingsScreen(tester);
        await chooseRetention(tester, '7d');
        expect(
          [for (final e in recordEntries(app.preferences)) e['id']],
          ['d1'],
        );

        app = await pumpStorage(
          tester,
          prefs: deviceWith(
            [said('d400', daysAgo(400), '400일 전 말')],
            extra: {'chatRetention': 'forever'},
          ),
          open: false,
          start: true,
        );
        await reopen(tester);
        expect(find.text('400일 전 말'), findsOneWidget);
      },
    );

    testWidgets(
      'AC-008: shortened with the assistant open, the old line goes and never comes back',
      (tester) async {
        final app = await pumpStorage(
          tester,
          prefs: deviceWith(
            [said('d8', daysAgo(8), '8일 전 말'), said('d1', daysAgo(1), '어제 말')],
            extra: {'chatRetention': '90d'},
          ),
        );
        expect(find.text('8일 전 말'), findsOneWidget);
        openAssistantSettings(appRouter(tester));
        await settle(tester);
        await chooseRetention(tester, '7d');
        await back(tester);
        expect(find.text('8일 전 말'), findsNothing);
        expect(find.text('어제 말'), findsOneWidget);
        conversation(tester).said('새 말', spoken: false);
        await settle(tester);
        expect(
          [for (final e in recordEntries(app.preferences)) e['id']]
              .contains('d8'),
          isFalse,
        );
      },
    );

    testWidgets(
      'AC-008: left running 31 days, reopening the assistant purges',
      (tester) async {
        final app = await pumpStorage(
          tester,
          prefs: deviceWith([said('d0', shellNow, '오늘 말')]),
        );
        expect(find.text('오늘 말'), findsOneWidget);
        await tester.tap(find.byKey(const Key('assistant-close')));
        await settle(tester);
        app.clock.now = shellNow.add(const Duration(days: 31));
        await reopen(tester);
        expect(find.text('오늘 말'), findsNothing);
        expect(recordEntries(app.preferences), isEmpty);
      },
    );

    testWidgets('AC-009: app start removes other profiles\' records only', (
      tester,
    ) async {
      var app = await pumpStorage(
        tester,
        prefs: deviceWith(
          [said('m', shellNow, '내 말')],
          extra: {
            'chatHistory.other': recordOf('other', [said('o', shellNow)]),
          },
        ),
        open: false,
        start: true,
      );
      expect(app.preferences.containsKey('chatHistory.other'), isFalse);
      expect(app.preferences.getString(localProfileIdKey), 'mine');
      expect([for (final e in recordEntries(app.preferences)) e['id']], ['m']);

      app = await pumpStorage(
        tester,
        prefs: {
          ...confirmMode,
          'chatHistory.old': recordOf('old', [said('o', shellNow, '옛 말')]),
        },
        open: false,
        start: true,
      );
      final id = app.preferences.getString(localProfileIdKey);
      expect(id, isNotNull);
      expect(id, isNot('old'));
      expect(app.preferences.containsKey('chatHistory.old'), isFalse);
      await reopen(tester);
      expect(find.text('옛 말'), findsNothing);
    });

    testWidgets(
      'AC-005: a newer record is hidden, kept as is, and only clearing lifts it',
      (tester) async {
        final newer = jsonEncode({
          'schemaVersion': 2,
          'profileId': 'mine',
          'entries': [
            {
              'id': 'n',
              'createdAt': daysAgo(400).toIso8601String(),
              'kind': 'x',
            },
          ],
        });
        final app = await pumpStorage(
          tester,
          prefs: {
            ...confirmMode,
            localProfileIdKey: 'mine',
            'chatHistory.mine': newer,
            'chatRetention': '7d',
          },
          start: true,
        );
        expect(find.text('이런 부탁도 할 수 있어요'), findsOneWidget);
        conversation(tester).said('메모리에만 있는 말', spoken: false);
        await settle(tester);
        expect(find.text('메모리에만 있는 말'), findsOneWidget);
        expect(app.preferences.getString('chatHistory.mine'), newer);
        openAssistantSettings(appRouter(tester));
        await settle(tester);
        expect(find.text(chatNewerRecordNotice), findsOneWidget);

        // Restarted 400 days later with a 7-day retention: the hidden record is untouched, the message gone.
        app.clock.now = shellNow.add(const Duration(days: 400));
        await restart(tester, app);
        expect(app.preferences.getString('chatHistory.mine'), newer);
        expect(find.text('메모리에만 있는 말'), findsNothing);
      },
    );
  });
}
