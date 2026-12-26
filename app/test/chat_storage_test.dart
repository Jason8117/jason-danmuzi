// SPEC-CHAT-004: the conversation history on the device. Only fakes and SharedPreferences mock values: no real
// calls, no real external API (epic D-6). "Restarting the app" is a new ProviderScope over the same
// SharedPreferences values; "starting the app" is calling startChatHistory (widget tests never run main()).
import 'dart:async';
import 'dart:convert';

import 'package:callmate/app.dart';
import 'package:callmate/core/chat/chat_delete_dialog.dart';
import 'package:callmate/core/chat/conversation_store.dart';
import 'package:callmate/core/chat/device_conversation_store.dart';
import 'package:callmate/core/clock.dart';
import 'package:callmate/core/config/app_settings.dart';
import 'package:callmate/features/assistant/conversation.dart';
import 'package:callmate/features/assistant/speech/speech_recognizer.dart';
import 'package:callmate/features/calls/application/calls_controller.dart';
import 'package:callmate/features/calls/data/calls_repository.dart';
import 'package:callmate/features/settings/settings_screen.dart';
import 'package:callmate/shell/chat_cards.dart';
import 'package:callmate/shell/navigation.dart';
import 'package:callmate/shell/place_search.dart';
import 'package:callmate/shell/routine_feed.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../packages/kolbi_core/test/support/conversation_store_contract.dart';
import 'support/fake_location_reader.dart';
import 'support/fake_places_repository.dart';
import 'support/fake_routines_repository.dart';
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

// SPEC-CHAT-005 AC-023: no ⋮; the row is moved to the middle of the history (the top bar takes long presses
// over it) and long-pressed.
Future<void> deleteEntry(WidgetTester tester, String id) async {
  final row = find.byKey(ValueKey('chat-entry-$id'));
  await tester.ensureVisible(row);
  await Scrollable.ensureVisible(tester.element(row), alignment: 0.5);
  await tester.pump();
  await tester.longPress(row);
  await settle(tester);
  await tapAndSettle(tester, find.byKey(const Key('chat-entry-delete')));
}

Future<void> openDayDelete(WidgetTester tester, String day) async {
  final header = find.byKey(Key('chat-day-$day'));
  await tester.ensureVisible(header);
  await Scrollable.ensureVisible(tester.element(header), alignment: 0.5);
  await tester.pump();
  await tester.longPress(header);
  await settle(tester);
  await tapAndSettle(tester, find.byKey(const Key('chat-day-delete')));
}

Future<void> clearFromSettings(
  WidgetTester tester, {
  bool confirm = true,
}) async {
  await tapAndSettle(tester, find.byKey(const Key('chat-history-clear')));
  expect(find.text(chatClearAllTitle), findsOneWidget);
  await tapAndSettle(
    tester,
    find.byKey(Key(confirm ? 'chat-delete-confirm' : 'chat-delete-cancel')),
  );
}

Iterable<String> chatKeys(SharedPreferences prefs) =>
    prefs.getKeys().where((k) => k.startsWith(chatHistoryKeyPrefix));

List<String> storedIds(SharedPreferences prefs) => [
  for (final e in recordEntries(prefs)) e['id']! as String,
];

/// Everything stored apart from the conversation records.
Map<String, Object?> otherValues(SharedPreferences prefs) => {
  for (final key in prefs.getKeys())
    if (!key.startsWith(chatHistoryKeyPrefix)) key: prefs.get(key),
};

Future<void> startCountdown(WidgetTester tester) async {
  await sendText(tester, '라 파스타 금요일 7시 예약해 줘');
  await tester.pump();
  expect(countdown, findsOneWidget);
}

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
        await tester.tap(find.byKey(tabTasks).hitTestable());
        await settle(tester);
        app.clock.now = shellNow.add(const Duration(days: 31));
        await reopen(tester);
        expect(find.text('오늘 말'), findsNothing);
        expect(recordEntries(app.preferences), isEmpty);
      },
    );

    // SPEC-AUTH-001 design.md §9.4 (AC-022 c, f) replaces SPEC-CHAT-004 AC-009's purge: other profiles' records
    // are kept hidden at start, never shown.
    testWidgets('AC-009: app start keeps other profiles\' records hidden', (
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
      expect(app.preferences.containsKey('chatHistory.other'), isTrue);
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
      expect(app.preferences.containsKey('chatHistory.old'), isTrue);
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

  group('deleting (M4)', () {
    // SPEC-AUTH-001 design.md §9.4 (AC-022 f): "모두 지우기" clears this profile's record only; another
    // profile's kept record (and a newer one of another profile) stays.
    testWidgets(
      'AC-010: settings clears this profile\'s record after the confirmation',
      (tester) async {
        final newer = jsonEncode({
          'schemaVersion': 2,
          'profileId': 'x',
          'entries': [],
        });
        var app = await pumpStorage(
          tester,
          prefs: deviceWith(
            [said('a', shellNow, '지울 말')],
            extra: {
              'chatHistory.other': recordOf('other', [said('o', shellNow)]),
              'chatHistory.x2': newer,
            },
          ),
          open: false,
        );
        await openSettingsScreen(tester);
        await clearFromSettings(tester, confirm: false);
        expect(chatKeys(app.preferences).length, 3);
        await clearFromSettings(tester);
        expect(chatKeys(app.preferences).toSet(), {
          'chatHistory.other',
          'chatHistory.x2',
        });
        expect(app.preferences.getString(localProfileIdKey), 'mine');
        await back(tester);
        await reopen(tester);
        expect(find.text('지울 말'), findsNothing);
        expect(find.text('이런 부탁도 할 수 있어요'), findsOneWidget);

        // The newer-record notice goes with the clear, and new messages are stored again.
        app = await pumpStorage(
          tester,
          prefs: {
            ...confirmMode,
            localProfileIdKey: 'mine',
            'chatHistory.mine': jsonEncode({'schemaVersion': 2, 'entries': []}),
          },
          open: false,
        );
        await openSettingsScreen(tester);
        expect(find.text(chatNewerRecordNotice), findsOneWidget);
        await clearFromSettings(tester);
        expect(find.text(chatNewerRecordNotice), findsNothing);
        await back(tester);
        await reopen(tester);
        conversation(tester).said('다시 저장되는 말', spoken: false);
        await settle(tester);
        await restart(tester, app);
        expect(find.text('다시 저장되는 말'), findsOneWidget);
      },
    );

    testWidgets(
      'AC-010: cleared under an open assistant: empty, nothing pending',
      (tester) async {
        final app = await pumpStorage(tester, intake: readyResult());
        await sendText(tester, '라 파스타 예약해 줘');
        await settle(tester);
        expect(confirmCard, findsOneWidget);
        openAssistantSettings(appRouter(tester));
        await settle(tester);
        await clearFromSettings(tester);
        await back(tester);
        expect(find.text('라 파스타 예약해 줘'), findsNothing);
        expect(pendingSlot, findsNothing);
        expect(find.text('이런 부탁도 할 수 있어요'), findsOneWidget);
        await sendText(tester, '다른 부탁 하나 할게요');
        await settle(tester);
        expect(recordEntries(app.preferences), hasLength(1));
        expect(app.calls.createRequests, isEmpty);
      },
    );

    testWidgets(
      'AC-010: cleared while sending, the late answer adds the status and summary only',
      (tester) async {
        final app = await pumpStorage(
          tester,
          prefs: autoMode,
          intake: readyResult(),
        );
        final hold = Completer<void>();
        app.calls.hold = hold;
        await startCountdown(tester);
        await tapNow(tester, dialNow);
        expect(app.calls.createRequests, hasLength(1));
        openAssistantSettings(appRouter(tester));
        await settle(tester);
        await clearFromSettings(tester);
        hold.complete();
        await settle(tester);
        await back(tester);
        expect(app.calls.createRequests, hasLength(1));
        expect(
          [for (final e in recordEntries(app.preferences)) e['kind']],
          ['taskStatus', 'summary'],
        );
        expect(pendingSlot, findsNothing);
      },
    );

    testWidgets(
      'AC-010: the conversation menu stops the countdown; nothing is created',
      (tester) async {
        final app = await pumpStorage(
          tester,
          prefs: autoMode,
          intake: readyResult(),
        );
        await startCountdown(tester);
        await tapAndSettle(tester, find.byKey(const Key('chat-menu')));
        await tapAndSettle(tester, find.byKey(const Key('chat-clear-all')));
        expect(find.text(chatClearAllTitle), findsOneWidget);
        await wait(tester, 6);
        expect(
          app.calls.createRequests,
          isEmpty,
          reason: 'paused under the dialog',
        );
        await tapAndSettle(
          tester,
          find.byKey(const Key('chat-delete-confirm')),
        );
        expect(pendingSlot, findsNothing);
        await wait(tester, 10);
        expect(app.calls.createRequests, isEmpty);
        expect(chatKeys(app.preferences), isEmpty);
      },
    );

    testWidgets(
      'AC-011: one message goes, by ⋮ or by long press, and stays gone',
      (tester) async {
        final app = await pumpStorage(
          tester,
          prefs: deviceWith([
            said('a', shellNow, '첫째 말'),
            said('b', shellNow, '둘째 말'),
            said('c', shellNow, '셋째 말'),
          ]),
        );
        await deleteEntry(tester, 'b');
        expect(find.text('둘째 말'), findsNothing);
        expect(storedIds(app.preferences), ['a', 'c']);
        await restart(tester, app);
        expect(find.text('첫째 말'), findsOneWidget);
        expect(find.text('둘째 말'), findsNothing);
        await tester.longPress(find.text('첫째 말'));
        await settle(tester);
        await tapAndSettle(tester, find.byKey(const Key('chat-entry-delete')));
        expect(storedIds(app.preferences), ['c']);
      },
    );

    testWidgets(
      'AC-011: deleting a message keeps a paused countdown and a sending mark',
      (tester) async {
        // (1) A paused countdown stays.
        var app = await pumpStorage(
          tester,
          prefs: autoMode,
          intake: readyResult(),
        );
        await startCountdown(tester);
        final first = storedIds(app.preferences).first;
        await deleteEntry(tester, first);
        expect(countdown, findsOneWidget);
        expect(app.calls.createRequests, isEmpty);

        // (2) A sending countdown keeps "전화를 걸고 있어요" and its disabled button; the answer lands once.
        app = await pumpStorage(tester, prefs: autoMode, intake: readyResult());
        final hold = Completer<void>();
        app.calls.hold = hold;
        await startCountdown(tester);
        await tapNow(tester, dialNow);
        await deleteEntry(tester, storedIds(app.preferences).first);
        expect(find.text('라 파스타에 전화를 걸고 있어요'), findsOneWidget);
        expect(
          tester.widget<ButtonStyleButton>(find.byKey(dialNow)).onPressed,
          isNull,
        );
        hold.complete();
        await settle(tester);
        expect(app.calls.createRequests, hasLength(1));
        expect(
          recordEntries(app.preferences)
              .where((e) => e['kind'] == 'taskStatus'),
          hasLength(1),
        );
      },
    );

    testWidgets(
      'AC-011: a status card goes, its task stays, and the notice is not stored',
      (tester) async {
        final app = await pumpStorage(tester, intake: readyResult());
        await startTask(tester, '라 파스타 금요일 7시 예약해 줘');
        final status =
            recordEntries(app.preferences)
                    .firstWhere((e) => e['kind'] == 'taskStatus')['id']!
                as String;
        await deleteEntry(tester, status);
        expect(find.byKey(const Key('chat-task-task-9')), findsNothing);
        expect(find.text('업무는 업무 탭에 그대로 있어요'), findsOneWidget);
        expect(app.calls.callLog.contains('delete'), isFalse);
        expect(
          containerOf(tester).read(callsControllerProvider).value!.keys,
          contains('task-9'),
        );
        expect(chatValues(app.preferences).contains('업무 탭'), isFalse);
      },
    );

    testWidgets(
      'AC-011 / AC-012: the screen reader has both delete actions; four guidelines',
      (tester) async {
        final handle = tester.ensureSemantics();
        await pumpStorage(
          tester,
          prefs: deviceWith([said('a', shellNow, '첫째 말')]),
        );
        expect(
          tester.getSemantics(find.byKey(const ValueKey('chat-entry-a'))),
          isSemantics(
            customActions: [const CustomSemanticsAction(label: '이 메시지 지우기')],
          ),
        );
        expect(
          tester.getSemantics(find.byKey(const Key('chat-day-2026-11-26'))),
          isSemantics(
            customActions: [const CustomSemanticsAction(label: '이 날짜 지우기')],
          ),
        );
        for (final guideline in [
          androidTapTargetGuideline,
          iOSTapTargetGuideline,
          labeledTapTargetGuideline,
          textContrastGuideline,
        ]) {
          await expectLater(
            tester,
            meetsGuideline(guideline),
            reason: guideline.description,
          );
        }
        handle.dispose();
      },
    );

    testWidgets(
      'AC-012: Seoul day headers, also with a UTC clock and in another year',
      (tester) async {
        final e2359 = DateTime.utc(2026, 11, 28, 14, 59);
        final e0000 = DateTime.utc(2026, 11, 28, 15);
        final e1500 = DateTime.utc(2026, 11, 29, 6);
        final app = await pumpStorage(
          tester,
          prefs: deviceWith([
            said('a', e2359, '28일 밤 말'),
            said('b', e0000, '29일 자정 말'),
            said('c', e1500, '29일 오후 말'),
          ]),
          open: false,
        );
        app.clock.now = DateTime.utc(2026, 11, 29, 7);
        await reopen(tester);
        double y(String text) => tester.getTopLeft(find.text(text)).dy;
        expect(find.text('11월 28일 토요일'), findsOneWidget);
        expect(find.text('11월 29일 일요일'), findsOneWidget);
        expect(y('11월 28일 토요일') < y('28일 밤 말'), isTrue);
        expect(y('28일 밤 말') < y('11월 29일 일요일'), isTrue);
        expect(y('11월 29일 일요일') < y('29일 자정 말'), isTrue);

        await openDayDelete(tester, '2026-11-29');
        expect(find.text('11월 29일 대화 2개를 지울까요?'), findsOneWidget);
        await tapAndSettle(tester, find.byKey(const Key('chat-delete-cancel')));
        expect(storedIds(app.preferences), ['a', 'b', 'c']);
        await openDayDelete(tester, '2026-11-29');
        await tapAndSettle(
          tester,
          find.byKey(const Key('chat-delete-confirm')),
        );
        expect(storedIds(app.preferences), ['a']);
        await restart(tester, app);
        expect(find.text('28일 밤 말'), findsOneWidget);
        expect(find.text('29일 자정 말'), findsNothing);

        final other = await pumpStorage(
          tester,
          prefs: deviceWith(
            [said('y', DateTime.utc(2025, 12, 31, 3), '작년 말')],
            extra: {'chatRetention': 'forever'},
          ),
          open: false,
        );
        other.clock.now = DateTime.utc(2026, 11, 29, 7);
        await reopen(tester);
        expect(find.text('2025년 12월 31일 수요일'), findsOneWidget);
      },
    );

    testWidgets(
      'AC-012: a day delete pauses the countdown for good; the card and the task stay',
      (tester) async {
        var app = await pumpStorage(
          tester,
          prefs: autoMode,
          intake: readyResult(),
        );
        await startCountdown(tester);
        await openDayDelete(tester, '2026-11-26');
        await tapAndSettle(
          tester,
          find.byKey(const Key('chat-delete-confirm')),
        );
        expect(chatValues(app.preferences).contains('예약해 줘'), isFalse);
        await wait(tester, 10);
        expect(app.calls.createRequests, isEmpty);
        expect(countdown, findsOneWidget);
        await tapNow(tester, dialNow);
        await settle(tester);
        expect(app.calls.createRequests, hasLength(1));

        // Sending meanwhile: the mark stays and the answer lands once.
        app = await pumpStorage(tester, prefs: autoMode, intake: readyResult());
        final hold = Completer<void>();
        app.calls.hold = hold;
        await startCountdown(tester);
        await tapNow(tester, dialNow);
        await openDayDelete(tester, '2026-11-26');
        await tapAndSettle(
          tester,
          find.byKey(const Key('chat-delete-confirm')),
        );
        expect(find.text('라 파스타에 전화를 걸고 있어요'), findsOneWidget);
        hold.complete();
        await settle(tester);
        expect(app.calls.createRequests, hasLength(1));
        expect(
          recordEntries(app.preferences)
              .where((e) => e['kind'] == 'taskStatus'),
          hasLength(1),
        );

        // A status card deleted with its day: the task stays.
        await openDayDelete(tester, '2026-11-26');
        await tapAndSettle(
          tester,
          find.byKey(const Key('chat-delete-confirm')),
        );
        expect(find.byKey(const Key('chat-task-task-9')), findsNothing);
        expect(app.calls.callLog.contains('delete'), isFalse);
        expect(
          containerOf(tester).read(callsControllerProvider).value!.keys,
          contains('task-9'),
        );
      },
    );

    testWidgets(
      'AC-013: no delete touches settings, the profile, tasks or reminders',
      (tester) async {
        final routines = FakeRoutinesRepository();
        final prefs = deviceWith(
          [said('a', daysAgo(10), '열흘 전 말'), said('b', shellNow, '오늘 말')],
          extra: {
            'callbackNumber': '010-1111-2222',
            'serverUrl': 'http://127.0.0.1:8797',
            'chatRetention': '30d',
          },
          base: autoMode,
        );
        final app = await pumpStorage(
          tester,
          prefs: prefs,
          overrides: [routinesRepositoryProvider.overrideWithValue(routines)],
        );
        final before = otherValues(app.preferences);
        void same(String step, {Set<String> except = const {}}) {
          final now = otherValues(app.preferences);
          for (final key in before.keys) {
            if (except.contains(key)) continue;
            expect(now[key], before[key], reason: '$step: $key');
          }
          expect(app.calls.callLog.contains('delete'), isFalse, reason: step);
          expect(routines.count('delete'), 0, reason: step);
        }

        await deleteEntry(tester, 'b');
        same('one');
        await openDayDelete(tester, '2026-11-16');
        await tapAndSettle(
          tester,
          find.byKey(const Key('chat-delete-confirm')),
        );
        same('day');
        startChatHistory(containerOf(tester));
        await settle(tester);
        same('start');
        openAssistantSettings(appRouter(tester));
        await settle(tester);
        await chooseRetention(tester, '7d');
        same('retention', except: {'chatRetention'});
        await clearFromSettings(tester);
        same('clear', except: {'chatRetention'});

        // [저장] never touches the history or the retention.
        await back(tester);
        conversation(tester).said('남을 말', spoken: false);
        await settle(tester);
        openAssistantSettings(appRouter(tester));
        await settle(tester);
        final record = app.preferences.getString('chatHistory.mine');
        await tester.enterText(find.byType(TextFormField).first, '');
        await tapAndSettle(tester, find.text('저장'));
        await tester.enterText(find.byType(TextFormField).first, '박지은');
        await tapAndSettle(tester, find.text('저장'));
        expect(app.preferences.getString('requesterName'), '박지은');
        expect(app.preferences.getString('chatHistory.mine'), record);
        expect(app.preferences.getString('chatRetention'), '7d');
      },
    );

    testWidgets(
      'AC-007: "대화 기록" meets the four guidelines and fits 360x640 at x2',
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final (size, scale) in [
          (const Size(800, 2400), 1.0),
          (const Size(360, 640), 2.0),
        ]) {
          await pumpStorage(
            tester,
            prefs: deviceWith([said('a', shellNow, '첫째 말')]),
            size: size,
            textScale: scale,
          );
          await tester.pump();
          expect(tester.takeException(), isNull, reason: 'assistant $size');
          openAssistantSettings(appRouter(tester));
          await settle(tester);
          await tester.scrollUntilVisible(
            find.byKey(const Key('chat-history-clear')),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await settle(tester);
          expect(tester.takeException(), isNull, reason: 'settings $size');
          if (scale == 1.0) {
            for (final guideline in [
              androidTapTargetGuideline,
              iOSTapTargetGuideline,
              labeledTapTargetGuideline,
              textContrastGuideline,
            ]) {
              await expectLater(
                tester,
                meetsGuideline(guideline),
                reason: guideline.description,
              );
            }
          }
        }
        handle.dispose();
      },
    );
  });
}
