// SPEC-CHAT-001 conversation flows (AC-001 .. AC-008, AC-014 .. AC-018, AC-020 .. AC-022). Only fakes: no
// real calls, no real external API (epic D-6).
import 'dart:async';
import 'dart:io';

import 'package:callmate/app.dart';
import 'package:callmate/core/chat/conversation_store.dart';
import 'package:callmate/core/clock.dart';
import 'package:callmate/core/config/app_settings.dart';
import 'package:callmate/features/assistant/contacts/contacts_port.dart';
import 'package:callmate/features/assistant/speech/speech_recognizer.dart';
import 'package:callmate/features/calls/data/calls_repository.dart';
import 'package:callmate/features/calls/presentation/plan_card_screen.dart';
import 'package:callmate/features/settings/settings_screen.dart';
import 'package:callmate/shell/navigation.dart';
import 'package:callmate/shell/place_search.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart' show describeError;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_contacts.dart';
import 'support/fake_location_reader.dart';
import 'support/fake_places_repository.dart';
import 'support/fake_speech_recognizer.dart';
import 'support/shell_support.dart';

const field = Key('home-intake-field');
const send = Key('home-intake-send');
const mic = Key('chat-mic');
const confirmStart = Key('chat-confirm-start');
const confirmDetail = Key('chat-confirm-detail');
const confirmCancel = Key('chat-confirm-cancel');
const confirmHeader = '이렇게 전화할게요';

const named = <String, Object>{
  'requesterName': '김민수',
  'trustNoticeAcknowledged': true,
  'androidSpeechServiceNoticeAcknowledged': true,
};
const confirmMode = <String, Object>{...named, 'callStartMode': 'confirm'};

/// The store that records every call, so the tests see one add/remove at a time and only stored kinds.
class RecordingStore extends MemoryConversationStore {
  final calls = <String>[];
  final added = <Object>[];

  @override
  void add(StoredChatEntry entry) {
    calls.add('add');
    added.add(entry);
    super.add(entry);
  }

  @override
  void remove(String id) {
    calls.add('remove');
    super.remove(id);
  }
}

/// The calls fake whose list can be held (the "불러오는 중" state).
class HoldingCallsRepository extends CountingCallsRepository {
  HoldingCallsRepository() : super(const []);

  Completer<void>? listHold;

  /// What `/v1/config` answers; the existing fake's default (no provider) when null.
  ServerInfo? serverInfoResult;

  /// When set, `/v1/config` fails with it, so the server info stays unknown (SPEC-SRV-001 sync audit 1 S1).
  Object? serverInfoError;

  @override
  Future<ServerInfo> serverInfo() async {
    if (serverInfoError case final error?) throw error;
    return serverInfoResult ?? await super.serverInfo();
  }

  @override
  Future<List<CallTask>> list() async {
    await listHold?.future;
    return super.list();
  }
}

class ChatApp {
  ChatApp(
    this.calls,
    this.places,
    this.preferences,
    this.speech,
    this.store,
    this.location,
  );
  final HoldingCallsRepository calls;
  final FakePlacesRepository places;
  final SharedPreferences preferences;
  final FakeSpeechRecognizer speech;
  final RecordingStore store;
  final FakeLocationReader location;
}

IntakeResult readyResult({
  String goal = '금요일 7시 2명 예약',
  List<String> conditions = const [],
}) => IntakeResult.fromJson({
  'draft': {
    'targetName': '라 파스타',
    'phoneNumber': '+8221234567',
    'goal': goal,
    'conditions': conditions,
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

/// The whole app with fakes, opened on the assistant in text mode.
Future<ChatApp> pumpChat(
  WidgetTester tester, {
  Map<String, Object> prefs = named,
  IntakeResult? intake,
  void Function(HoldingCallsRepository repo)? setup,
  FakeSpeechRecognizer? speech,
  FakePlacesRepository? places,
  FakeLocationReader? location,
  FakeContacts? contacts,
  Size size = const Size(800, 2400),
  double textScale = 1,
  bool open = true,
  List<StoredChatEntry> seed = const [],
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
  final calls = HoldingCallsRepository()
    ..intakeResult = intake
    ..nextCreated = shellTask('task-9', '라 파스타', status: 'planning');
  setup?.call(calls);
  final recognizer = speech ?? FakeSpeechRecognizer();
  final placesRepo = places ?? FakePlacesRepository();
  final reader = location ?? FakeLocationReader();
  final store = RecordingStore();
  for (final entry in seed) {
    store.add(entry);
  }
  await tester.pumpWidget(
    ProviderScope(
      retry: (retryCount, error) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        callsRepositoryProvider.overrideWithValue(calls),
        placesRepositoryProvider.overrideWithValue(placesRepo),
        locationReaderProvider.overrideWithValue(reader),
        clockProvider.overrideWithValue(() => shellNow),
        speechRecognizerProvider.overrideWithValue(recognizer),
        conversationStoreProvider.overrideWithValue(store),
        // SPEC-SCHED-001: only tests that pass one; others keep the platform adapter (unsupported on the host).
        if (contacts != null) contactsPortProvider.overrideWithValue(contacts),
        ...overrides,
      ],
      child: const CallMateApp(),
    ),
  );
  await settle(tester);
  if (open) {
    openAssistant(appRouter(tester), text: true);
    await settle(tester);
  }
  return ChatApp(calls, placesRepo, preferences, recognizer, store, reader);
}

Future<void> sendText(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(field), text);
  await tester.pump();
  // SPEC-CHAT-003: the empty conversation's date and greeting sit above the box, so a long line at x2 can push
  // the send button below the fold.
  await tester.ensureVisible(find.byKey(send));
  await tester.pump();
  await tester.tap(find.byKey(send));
  await settle(tester);
}

String currentPath(WidgetTester tester) => appRouter(tester).state.uri.path;

TextEditingController input(WidgetTester tester) =>
    tester.widget<TextField>(find.byKey(field)).controller!;

Future<void> closeAssistant(WidgetTester tester) async {
  await tester.tap(find.byKey(tabTasks).hitTestable());
  await settle(tester);
}

Future<void> reopen(WidgetTester tester) async {
  openAssistant(appRouter(tester), text: true);
  await settle(tester);
}

Finder get confirmCard => find.byKey(const Key('chat-confirm'));

/// SPEC-CHAT-004 AC-016: the stored keys apart from the conversation keys (`localProfileId`, `chatHistory.*`).
Set<String> nonChatKeys(SharedPreferences prefs) => {
  for (final key in prefs.getKeys())
    if (key != 'localProfileId' && !key.startsWith('chatHistory.')) key,
};

void main() {
  group('the conversation (M3)', () {
    testWidgets(
      'history and the pending card survive closing the assistant, not the app',
      (tester) async {
        var app = await pumpChat(
          tester,
          prefs: confirmMode,
          intake: readyResult(),
        );
        final before = nonChatKeys(app.preferences);
        await sendText(tester, '라 파스타 금요일 7시 예약해 줘');
        expect(find.text('라 파스타 금요일 7시 예약해 줘'), findsOneWidget);
        expect(confirmCard, findsOneWidget);
        await closeAssistant(tester);
        await reopen(tester);
        expect(find.text('라 파스타 금요일 7시 예약해 줘'), findsOneWidget);
        expect(confirmCard, findsOneWidget);
        // Reopened on the conversation: no automatic listening.
        expect(app.speech.listenCalls, isEmpty);
        await tester.tap(find.byKey(confirmStart));
        await settle(tester);
        expect(app.calls.createRequests, hasLength(1));
        expect(currentPath(tester), '/');
        expect(find.byKey(const Key('chat-task-task-9')), findsOneWidget);
        expect(find.text('라 파스타에 전화를 시작했어요'), findsOneWidget);
        expect(app.store.calls.toSet(), {'add'});
        expect(app.store.added, everyElement(isA<StoredChatEntry>()));
        expect(
          nonChatKeys(app.preferences),
          before,
          reason: 'nothing stored on the device outside the conversation keys',
        );
        // SPEC-CHAT-004 AC-016: the conversation keys hold no address, number or coordinate.
        final chat = [
          for (final key in app.preferences.getKeys())
            if (key.startsWith('chatHistory.')) '${app.preferences.get(key)}',
        ].join('\n');
        for (final marker in ['+8221234567', '02-123-4567', '테헤란로', '37.5']) {
          expect(chat.contains(marker), isFalse, reason: marker);
        }
        expect(
          app.calls.callLog.toSet().difference({'intake', 'list', 'create'}),
          isEmpty,
        );

        // A new app: the memory store starts empty, so the first screen shows.
        app = await pumpChat(tester);
        expect(find.text('이렇게 부탁해 보세요'), findsNothing);
        expect(find.text('이런 부탁도 할 수 있어요'), findsOneWidget);
        expect(confirmCard, findsNothing);
      },
    );

    testWidgets('sending clears the input; working line while intake answers', (
      tester,
    ) async {
      final hold = Completer<void>();
      final app = await pumpChat(
        tester,
        prefs: confirmMode,
        intake: readyResult(),
        setup: (r) => r.intakeHold = hold,
      );
      await tester.enterText(find.byKey(field), '라 파스타 예약해 줘');
      await tester.pump();
      await tester.tap(find.byKey(send));
      await tester.pump();
      expect(input(tester).text, isEmpty);
      expect(find.byKey(const Key('chat-typing')), findsOneWidget);
      expect(
        find.text('이런 부탁도 할 수 있어요'),
        findsNothing,
        reason: 'conversation layout',
      );
      expect(find.byKey(const Key('assistant-intake-send')), findsOneWidget);
      hold.complete();
      await settle(tester);
      expect(find.byKey(const Key('chat-typing')), findsNothing);
      expect(confirmCard, findsOneWidget);
      expect(app.calls.intakeCalls, ['라 파스타 예약해 줘']);
    });

    testWidgets(
      'a new request closes the waiting card; a command-like part is not a command',
      (tester) async {
        final app = await pumpChat(
          tester,
          prefs: confirmMode,
          intake: readyResult(),
        );
        await sendText(tester, '라 파스타 예약해 줘');
        expect(confirmCard, findsOneWidget);
        await sendText(tester, '취소하고 다른 데 예약해 줘');
        expect(app.calls.intakeCalls, ['라 파스타 예약해 줘', '취소하고 다른 데 예약해 줘']);
        expect(find.text('앞의 부탁은 걸지 않고 새 부탁으로 넘어갔어요'), findsOneWidget);
        expect(confirmCard, findsOneWidget);
        await tester.tap(find.byKey(confirmCancel));
        await settle(tester);
        expect(confirmCard, findsNothing);
        expect(find.text('취소했어요. 전화는 걸지 않았어요'), findsOneWidget);
        expect(app.calls.createRequests, isEmpty);
      },
    );

    testWidgets('reminders first, then intake, then the name form for a call', (
      tester,
    ) async {
      var app = await pumpChat(tester, intake: readyResult());
      await sendText(tester, '매일 아침 9시 출석 알림');
      // SPEC-CHAT-003 REQ-021 (OD-6 (A)): the form card in the slot instead of the sheet; [취소] closes it with
      // the cancel line (the sheet used to put the sentence back in the input).
      expect(find.byKey(const Key('routine-sheet')), findsNothing);
      expect(find.byKey(const Key('chat-routine-form')), findsOneWidget);
      expect(app.calls.intakeCalls, isEmpty);
      await tester.ensureVisible(find.byKey(const Key('chat-routine-cancel')));
      await tapAndSettle(tester, find.byKey(const Key('chat-routine-cancel')));
      expect(find.byKey(const Key('chat-routine-form')), findsNothing);
      expect(find.text('취소했어요. 전화는 걸지 않았어요'), findsOneWidget);

      app = await pumpChat(
        tester,
        prefs: const {
          'trustNoticeAcknowledged': true,
          'callStartMode': 'confirm',
        },
        intake: readyResult(),
      );
      await sendText(tester, '내일 치과 예약');
      expect(find.byKey(const Key('chat-profile')), findsOneWidget);
      expect(find.byType(SettingsScreen), findsNothing);
      // SPEC-WEB-001 screen check 1 (finding 1): the sentence is read first; the name form opens because it
      // is a call, and [저장하고 계속] goes on with that reading.
      expect(app.calls.intakeCalls, ['내일 치과 예약']);
      expect(input(tester).text, isEmpty);
      // SPEC-INTENT-001 REQ-010: "저장" is no longer a device word; with an empty name the button stays off.
      expect(
        tester
            .widget<ButtonStyleButton>(
              find.byKey(const Key('chat-profile-save')),
            )
            .onPressed,
        isNull,
      );
      expect(app.preferences.getString('requesterName'), isNull);
      await tester.enterText(find.byKey(const Key('chat-profile-name')), '김민수');
      await tester.pump();
      await tester.tap(find.byKey(const Key('chat-profile-save')));
      await settle(tester);
      expect(app.preferences.getString('requesterName'), '김민수');
      expect(app.preferences.getBool('trustNoticeAcknowledged'), isTrue);
      expect(app.preferences.getString('callStartMode'), 'confirm');
      expect(app.calls.intakeCalls, ['내일 치과 예약']);
      expect(find.text('이름을 저장했어요'), findsOneWidget);
      expect(confirmCard, findsOneWidget);
    });

    testWidgets('branches: countdown, confirm, places, blank, errors', (
      tester,
    ) async {
      await pumpChat(tester, intake: readyResult());
      await sendText(tester, '라 파스타 예약해 줘');
      expect(find.byKey(const Key('chat-countdown')), findsOneWidget);
      await tester.tap(find.byKey(const Key('chat-dial-cancel')));
      await settle(tester);

      await pumpChat(tester, prefs: confirmMode, intake: readyResult());
      await sendText(tester, '라 파스타 예약해 줘');
      expect(confirmCard, findsOneWidget);

      await pumpChat(
        tester,
        setup: (r) => r.intakeError = const ApiException(
          'not_found',
          'x',
          statusCode: 404,
        ),
      );
      await sendText(tester, '라 파스타 7시 예약');
      expect(confirmCard, findsOneWidget);
      expect(find.byKey(const Key('plan-target-field')), findsOneWidget);
      expect(find.byKey(const Key('plan-phone-field')), findsOneWidget);

      const error = ApiException(
        'shutting_down',
        '서버가 종료 중입니다. 잠시 후 다시 시도해 주세요.',
        statusCode: 503,
      );
      await pumpChat(tester, setup: (r) => r.intakeError = error);
      await sendText(tester, '라 파스타 7시 예약');
      expect(find.text(describeError(error)), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(input(tester).text, '라 파스타 7시 예약');
    });
  });

  group('the confirm card (M3)', () {
    testWidgets(
      'fields, the start rule, and the same request as the plan card',
      (tester) async {
        var app = await pumpChat(
          tester,
          prefs: confirmMode,
          intake: readyResult(conditions: ['창가 자리']),
        );
        await sendText(tester, '라 파스타 예약해 줘');
        for (final text in [
          '전화할 곳',
          '라 파스타',
          '02-123-4567',
          '지난번 통화한 번호',
          '금요일 7시 2명 예약',
          '창가 자리',
        ]) {
          expect(
            find.descendant(of: confirmCard, matching: find.text(text)),
            findsWidgets,
            reason: text,
          );
        }
        expect(
          find.descendant(of: confirmCard, matching: find.byType(FilledButton)),
          findsOneWidget,
        );
        expect(find.byKey(confirmDetail), findsOneWidget);
        // Goal under 5 characters: disabled.
        await tester.tap(
          find.descendant(of: confirmCard, matching: find.text('금요일 7시 2명 예약')),
        );
        await tester.pump();
        await tester.enterText(
          find.byKey(const Key('plan-goal-field')),
          '예약해줘',
        );
        await tester.pump();
        expect(
          tester.widget<FilledButton>(find.byKey(confirmStart)).onPressed,
          isNull,
        );
        await tester.enterText(
          find.byKey(const Key('plan-goal-field')),
          '금요일 7시 2명 예약',
        );
        await tester.pump();
        await tester.tap(find.byKey(confirmStart));
        await settle(tester);
        final fromChat = app.calls.createRequests.single.toJson();
        expect(fromChat['autoStart'], isTrue);

        // The plan card with the same draft sends the same request.
        app = await pumpChat(tester, open: false);
        await pushLocation(
          tester,
          '/plan',
          extra: readyResult(conditions: ['창가 자리']).draft,
        );
        await tester.tap(find.byKey(const Key('plan-start')));
        await settle(tester);
        expect(app.calls.createRequests.single.toJson(), fromChat);
      },
    );

    testWidgets('a late answer after closing lands as one task line', (
      tester,
    ) async {
      final hold = Completer<void>();
      final app = await pumpChat(
        tester,
        prefs: confirmMode,
        intake: readyResult(),
        setup: (r) => r.hold = hold,
      );
      await sendText(tester, '라 파스타 예약해 줘');
      await tester.tap(find.byKey(confirmStart));
      await tester.pump();
      await closeAssistant(tester);
      await reopen(tester);
      expect(find.text('라 파스타에 전화를 걸고 있어요'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byKey(confirmStart)).onPressed,
        isNull,
      );
      await closeAssistant(tester);
      hold.complete();
      await settle(tester);
      await reopen(tester);
      expect(find.byKey(const Key('chat-task-task-9')), findsOneWidget);
      expect(confirmCard, findsNothing);
      expect(app.calls.createRequests, hasLength(1));
    });

    testWidgets('number errors stay on the card; other errors are said', (
      tester,
    ) async {
      await pumpChat(
        tester,
        prefs: confirmMode,
        intake: readyResult(),
        setup: (r) => r.createError = const ApiException(
          'invalid_phone',
          '전화번호를 확인해 주세요.',
          statusCode: 400,
        ),
      );
      await sendText(tester, '라 파스타 예약해 줘');
      await tester.tap(find.byKey(confirmStart));
      await settle(tester);
      expect(confirmCard, findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('plan-phone-field')),
          matching: find.text('전화번호를 확인해 주세요.'),
        ),
        findsOneWidget,
      );

      const error = ApiException(
        'shutting_down',
        '서버가 종료 중입니다. 잠시 후 다시 시도해 주세요.',
        statusCode: 503,
      );
      final app = await pumpChat(
        tester,
        prefs: confirmMode,
        intake: readyResult(),
        setup: (r) => r.createError = error,
      );
      await sendText(tester, '라 파스타 예약해 줘');
      await tester.tap(find.byKey(confirmStart));
      await settle(tester);
      expect(find.text(describeError(error)), findsOneWidget);
      expect(confirmCard, findsOneWidget);
      // Only a new tap sends again.
      await tester.pump(const Duration(seconds: 10));
      expect(app.calls.createRequests, hasLength(1));
      app.calls.createError = null;
      await tester.tap(find.byKey(confirmStart));
      await settle(tester);
      expect(app.calls.createRequests, hasLength(2));
    });

    testWidgets('[자세히 보기] hands over to the plan card; [취소] creates nothing', (
      tester,
    ) async {
      final app = await pumpChat(
        tester,
        prefs: confirmMode,
        intake: readyResult(),
      );
      await sendText(tester, '라 파스타 예약해 줘');
      await tester.tap(find.byKey(confirmDetail));
      await settle(tester);
      expect(currentPath(tester), '/plan');
      expect(find.byType(PlanCardScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(confirmCard, findsNothing);
      expect(find.text('계획 카드에서 이어 가요'), findsOneWidget);
      expect(app.calls.createRequests, isEmpty);
    });

    testWidgets('"걸어" counts down with the edited number', (tester) async {
      final app = await pumpChat(
        tester,
        prefs: confirmMode,
        intake: readyResult(),
      );
      await sendText(tester, '라 파스타 예약해 줘');
      await tester.tap(
        find.descendant(of: confirmCard, matching: find.text('02-123-4567')),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const Key('plan-phone-field')),
        '02-555-1234',
      );
      await tester.pump();
      await tester.enterText(find.byKey(field), '걸어');
      await tester.pump();
      await tester.tap(find.byKey(send));
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      expect(find.byKey(const Key('chat-countdown')), findsOneWidget);
      for (var i = 0; i < 49; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(app.calls.createRequests, isEmpty);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(app.calls.createRequests.single.phoneNumber, '02-555-1234');
    });
  });

  group('commands (M3)', () {
    testWidgets(
      'fillers and approvals are asked back; nothing goes to intake or decide',
      (tester) async {
        final app = await pumpChat(
          tester,
          prefs: confirmMode,
          intake: readyResult(),
        );
        await sendText(tester, '라 파스타 예약해 줘');
        // OD-1 (A): the approval notice stays on the device.
        await sendText(tester, '승인');
        expect(find.text('지금 기다리는 승인 요청이 없어요'), findsOneWidget);
        expect(app.calls.intakeCalls, ['라 파스타 예약해 줘']);
        expect(confirmCard, findsOneWidget);
        // SPEC-INTENT-001 REQ-010: fillers and "확인했어요" are no longer device words; they are requests.
        await sendText(tester, '좋아');
        await sendText(tester, '확인했어요');
        expect(app.calls.intakeCalls, ['라 파스타 예약해 줘', '좋아', '확인했어요']);
        expect(app.calls.decisions, isEmpty);
      },
    );

    testWidgets('a spoken request leaves the input empty', (tester) async {
      final speech = FakeSpeechRecognizer(
        sessions: [
          [const SpeechFinal('라 파스타 예약해 줘')],
        ],
      );
      await pumpChat(
        tester,
        prefs: confirmMode,
        intake: readyResult(),
        speech: speech,
        open: false,
      );
      openAssistant(appRouter(tester));
      await settle(tester);
      await settle(tester);
      expect(confirmCard, findsOneWidget);
      expect(input(tester).text, isEmpty);
    });

    testWidgets('the trust notice is never acknowledged by words', (
      tester,
    ) async {
      final app = await pumpChat(
        tester,
        prefs: const {
          'requesterName': '김민수',
          'callStartMode': 'confirm',
          'androidSpeechServiceNoticeAcknowledged': true,
        },
        intake: readyResult(),
      );
      await sendText(tester, '라 파스타 예약해 줘');
      await sendText(tester, '확인했어요');
      expect(app.preferences.getBool('trustNoticeAcknowledged'), isNull);
      await tester.tap(find.byKey(confirmStart));
      await settle(tester);
      expect(find.text('전화하기 전에 알려 드려요'), findsOneWidget);
      expect(app.calls.createRequests, isEmpty);
      await tester.tap(find.text('확인했어요').last);
      await settle(tester);
      expect(app.calls.createRequests, hasLength(1));
    });
  });

  group('task status card (M3)', () {
    testWidgets(
      'follows its own task over the live channel and opens the detail',
      (tester) async {
        final app = await pumpChat(
          tester,
          prefs: confirmMode,
          intake: readyResult(),
        );
        await sendText(tester, '라 파스타 예약해 줘');
        await tester.tap(find.byKey(confirmStart));
        await settle(tester);
        final card = find.byKey(const Key('chat-task-task-9'));
        expect(card, findsOneWidget);
        app.calls.live.emit({
          'type': 'task.updated',
          'task': shellTaskJson(
            'task-9',
            '라 파스타',
            status: 'dialing',
            version: 3,
          ),
        });
        await settle(tester);
        expect(
          find.descendant(
            of: card,
            matching: find.text(TaskStatus.dialing.label),
          ),
          findsOneWidget,
        );
        app.calls.live.emit({
          'type': 'task.updated',
          'task': shellTaskJson(
            'task-9',
            '라 파스타',
            status: 'in_progress',
            version: 4,
          ),
        });
        await settle(tester);
        expect(
          find.descendant(
            of: card,
            matching: find.text(TaskStatus.inProgress.label),
          ),
          findsOneWidget,
        );
        app.calls.live.emit({'type': 'task.deleted', 'taskId': 'task-9'});
        await settle(tester);
        expect(find.text('라 파스타 — 지워진 업무예요'), findsOneWidget);
      },
    );

    testWidgets('[자세히 보기] opens the task on the tasks tab', (tester) async {
      await pumpChat(tester, prefs: confirmMode, intake: readyResult());
      await sendText(tester, '라 파스타 예약해 줘');
      await tester.tap(find.byKey(confirmStart));
      await settle(tester);
      await tester.tap(find.byKey(const Key('chat-task-detail-task-9')));
      await settle(tester);
      expect(detailOf('task-9'), findsOneWidget);
    });
  });

  group('accessibility (M3)', () {
    testWidgets(
      'assistant lines and summaries are announced once, user lines never',
      (tester) async {
        await pumpChat(tester, prefs: confirmMode, intake: readyResult());
        tester.takeAnnouncements();
        await sendText(tester, '라 파스타 예약해 줘');
        await tester.tap(find.byKey(confirmCancel));
        await settle(tester);
        final said = tester.takeAnnouncements().map((a) => a.message).toList();
        expect(said, ['이렇게 전화할게요. 고칠 곳이 있으면 눌러서 바꿔 주세요', '취소했어요. 전화는 걸지 않았어요']);
      },
    );

    testWidgets('reduced motion: a new line is at the bottom one frame later', (
      tester,
    ) async {
      await pumpChat(
        tester,
        prefs: confirmMode,
        intake: readyResult(),
        size: const Size(400, 700),
      );
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      for (var i = 0; i < 6; i++) {
        await sendText(tester, '좋아 $i번째 문장이에요 정말로 길게 써 봐요 길게 길게');
      }
      await sendText(tester, '좋아');
      await tester.pump();
      final list = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byKey(const Key('chat-thread')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(list.position.pixels, list.position.maxScrollExtent);
      expect(list.position.maxScrollExtent, greaterThan(0));
    });

    testWidgets('the conversation meets the guidelines', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpChat(tester, prefs: confirmMode, intake: readyResult());
      await sendText(tester, '라 파스타 예약해 줘');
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
      expect(Assertiveness.polite, isNotNull);
    });
  });

  group('SCR-A02 removal and accessibility (M5)', () {
    testWidgets('SCR-A02 is gone; the old link goes to the assistant', (
      tester,
    ) async {
      expect(
        File('lib/features/calls/presentation/auto_dial_screen.dart')
            .existsSync(),
        isFalse,
      );
      final names = RegExp(
        r'AutoDialScreen|openAssistantDial|editAutoDial|cancelAutoDial|replaceAutoDialWithPlan',
      );
      final found = [
        for (final file in Directory(
          'lib',
        ).listSync(recursive: true).whereType<File>())
          if (file.path.endsWith('.dart') &&
              names.hasMatch(file.readAsStringSync()))
            file.path,
      ];
      expect(found, isEmpty);
      // AC-013 / AC-015: one create call and one openTask in the chat cards.
      final chat = Directory('lib/features/calls/presentation/chat')
          .listSync()
          .whereType<File>();
      expect(
        [
          for (final f in chat)
            if (f.readAsStringSync().contains('.create('))
              f.path.split('/').last,
        ],
        ['chat_call_start.dart'],
      );
      expect(
        [
          for (final f in chat)
            if (f.readAsStringSync().contains('openTask'))
              f.path.split('/').last,
        ],
        ['task_status_card.dart'],
      );
      await pumpChat(tester, open: false);
      await pushLocation(
        tester,
        '/assistant/dial',
        extra: AutoDialStart(
          draft: readyResult().draft,
          origin: AutoDialOrigin.intake,
        ),
      );
      expect(currentPath(tester), '/');
      expect(find.byKey(const Key('chat-countdown')), findsNothing);
    });

    testWidgets(
      'every chat card meets the guidelines and keeps [취소] in view at 360x640 x2',
      (tester) async {
        final handle = tester.ensureSemantics();
        // AC-022: the four guidelines on the regular size; 360x640 with text x2 must not overflow and keeps
        // [취소] tappable (the same split as assistant_test.dart's immersive check). At x2 a card's body is a
        // short scroll, and the contrast guideline samples clipped text together with the button row below.
        var small = false;
        Future<void> check(String name, Key cancel) async {
          for (final guideline in [
            if (!small) ...[
              androidTapTargetGuideline,
              iOSTapTargetGuideline,
              labeledTapTargetGuideline,
              textContrastGuideline,
            ],
          ]) {
            await expectLater(
              tester,
              meetsGuideline(guideline),
              reason: '$name ${guideline.description}',
            );
          }
          expect(tester.takeException(), isNull, reason: '$name: no overflow');
          expect(
            find.byKey(cancel).hitTestable(),
            findsOneWidget,
            reason: '$name [취소]',
          );
        }

        for (final (size, scale) in [
          (const Size(800, 2400), 1.0),
          (const Size(360, 640), 2.0),
        ]) {
          final label = '${size.width.toInt()}x${size.height.toInt()} @$scale';
          small = scale > 1;
          // Name form.
          await pumpChat(
            tester,
            prefs: const {
              'trustNoticeAcknowledged': true,
              'androidSpeechServiceNoticeAcknowledged': true,
            },
            size: size,
            textScale: scale,
          );
          await sendText(tester, '라 파스타 예약해 줘');
          await check('profile $label', const Key('chat-profile-cancel'));
          // Confirm card, then the task status card.
          await pumpChat(
            tester,
            prefs: confirmMode,
            intake: readyResult(),
            size: size,
            textScale: scale,
          );
          await sendText(tester, '라 파스타 예약해 줘');
          await check('confirm $label', confirmCancel);
          expect(
            find.descendant(
              of: confirmCard,
              matching: find.byType(FilledButton),
            ),
            findsOneWidget,
          );
          await tester.tap(find.byKey(confirmStart));
          await settle(tester);
          expect(find.byKey(const Key('chat-task-task-9')), findsOneWidget);
          for (final guideline in [
            if (!small) ...[
              androidTapTargetGuideline,
              iOSTapTargetGuideline,
              labeledTapTargetGuideline,
              textContrastGuideline,
            ],
          ]) {
            await expectLater(
              tester,
              meetsGuideline(guideline),
              reason: 'status $label ${guideline.description}',
            );
          }
          expect(tester.takeException(), isNull);
          // Countdown: counting, then paused, then ready (screen reader).
          await pumpChat(
            tester,
            intake: readyResult(),
            size: size,
            textScale: scale,
          );
          await sendText(tester, '라 파스타 예약해 줘');
          expect(
            find.textContaining('초 뒤 전화할게요'),
            findsOneWidget,
            reason: label,
          );
          await check('counting $label', const Key('chat-dial-cancel'));
          expect(
            find.descendant(
              of: find.byKey(const Key('chat-countdown')),
              matching: find.byType(FilledButton),
            ),
            findsOneWidget,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
          await tester.pump();
          await check('paused $label', const Key('chat-dial-cancel'));
          await tester.tap(find.byKey(const Key('chat-dial-cancel')));
          await settle(tester);
          await pumpChat(
            tester,
            intake: readyResult(),
            size: size,
            textScale: scale,
          );
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(accessibleNavigation: true);
          await sendText(tester, '라 파스타 예약해 줘');
          expect(
            find.text('라 파스타에 전화할 준비가 됐어요'),
            findsOneWidget,
            reason: label,
          );
          await check('ready $label', const Key('chat-dial-cancel'));
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
          // Place candidates.
          await pumpChat(
            tester,
            prefs: confirmMode,
            intake: needsPlace,
            size: size,
            textScale: scale,
          );
          await sendText(tester, '강남역 파스타집 예약해 줘');
          await check('places $label', const Key('chat-places-cancel'));
        }
        handle.dispose();
      },
    );

    testWidgets('a place flow announces in order, never the user lines', (
      tester,
    ) async {
      await pumpChat(tester, intake: needsPlace, setup: (r) {});
      tester.takeAnnouncements();
      await sendText(tester, '강남역 근처 파스타집, 금요일 7시 2명 예약해 줘');
      await tester.tap(find.byKey(const Key('place-call-k1')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('chat-dial-cancel')));
      await settle(tester);
      final said = tester
          .takeAnnouncements()
          .map((a) => a.message)
          .where((m) => !m.contains('곳을 찾았어요'))
          .toList();
      expect(said, [
        '이 중에서 골라 주세요. 번호로 말해도 돼요',
        '장소를 골랐어요',
        '라 파스타에 5초 뒤 전화할게요',
        '취소했어요. 전화는 걸지 않았어요',
      ]);
    });
  });

  group('remaining criteria (M5)', () {
    testWidgets(
      'AC-007: a 7-digit number or a 1,001-character goal keeps [이대로 시작] off',
      (tester) async {
        await pumpChat(tester, prefs: confirmMode, intake: readyResult());
        await sendText(tester, '라 파스타 예약해 줘');
        await tester.tap(
          find.descendant(of: confirmCard, matching: find.text('02-123-4567')),
        );
        await tester.pump();
        await tester.enterText(
          find.byKey(const Key('plan-phone-field')),
          '123-4567',
        );
        await tester.pump();
        expect(
          tester.widget<FilledButton>(find.byKey(confirmStart)).onPressed,
          isNull,
        );
        await tester.enterText(
          find.byKey(const Key('plan-phone-field')),
          '02-123-4567',
        );
        await tester.pump();
        expect(
          tester.widget<FilledButton>(find.byKey(confirmStart)).onPressed,
          isNotNull,
        );
        await tester.tap(
          find.descendant(of: confirmCard, matching: find.text('금요일 7시 2명 예약')),
        );
        await tester.pump();
        await tester.enterText(
          find.byKey(const Key('plan-goal-field')),
          '가' * 1001,
        );
        await tester.pump();
        expect(
          tester.widget<FilledButton>(find.byKey(confirmStart)).onPressed,
          isNull,
        );
      },
    );

    testWidgets(
      'AC-009: no answer from the confirm card says "may have called" and refreshes once',
      (tester) async {
        final app = await pumpChat(
          tester,
          prefs: confirmMode,
          intake: readyResult(),
          setup: (r) => r.createError = const ApiException(
            'network',
            'Request timed out',
          ),
        );
        await sendText(tester, '라 파스타 예약해 줘');
        final before = app.calls.listCalls;
        await tester.tap(find.byKey(confirmStart));
        await settle(tester);
        expect(find.text('전화가 걸렸을 수도 있어요. 업무 탭에서 먼저 확인해 주세요'), findsOneWidget);
        expect(app.calls.listCalls, before + 1);
        await tester.pump(const Duration(seconds: 30));
        expect(app.calls.createRequests, hasLength(1));
      },
    );

    testWidgets(
      'AC-020: each status card follows its own task; loading and failure read differently',
      (tester) async {
        final app = await pumpChat(
          tester,
          prefs: confirmMode,
          intake: readyResult(),
        );
        await sendText(tester, '라 파스타 예약해 줘');
        await tester.tap(find.byKey(confirmStart));
        await settle(tester);
        app.calls.nextCreated = shellTask(
          'task-10',
          '파스타 하우스',
          status: 'planning',
        );
        await sendText(tester, '파스타 하우스 예약해 줘');
        await tester.tap(find.byKey(confirmStart));
        await settle(tester);
        Finder chipIn(String id, TaskStatus status) => find.descendant(
          of: find.byKey(Key('chat-task-$id')),
          matching: find.text(status.label),
        );
        expect(chipIn('task-9', TaskStatus.planning), findsOneWidget);
        expect(chipIn('task-10', TaskStatus.planning), findsOneWidget);
        app.calls.live.emit({
          'type': 'task.updated',
          'task': shellTaskJson(
            'task-10',
            '파스타 하우스',
            status: 'dialing',
            version: 5,
          ),
        });
        await settle(tester);
        expect(chipIn('task-10', TaskStatus.dialing), findsOneWidget);
        expect(chipIn('task-9', TaskStatus.planning), findsOneWidget);

        // Failed to load, and still loading: a stored status line for a task the list cannot show.
        for (final (name, failing) in [('failed', true), ('loading', false)]) {
          final hold = Completer<void>();
          final app = await pumpChat(
            tester,
            open: false,
            setup: (r) {
              if (failing) {
                r.listError = Exception('down');
              } else {
                r.listHold = hold;
              }
            },
            seed: [
              ChatTaskStatus(
                id: 's1',
                createdAt: shellNow,
                taskId: 'task-1',
                targetName: '라 파스타',
              ),
            ],
          );
          openAssistant(appRouter(tester), text: true);
          await settle(tester);
          expect(
            find.text(failing ? '상태를 불러오지 못했어요' : '불러오는 중'),
            findsOneWidget,
            reason: name,
          );
          expect(app.calls.createRequests, isEmpty);
          hold.complete();
          await settle(tester);
        }
      },
    );
  });

  // The owner's web-review script: the intake and place answers are the simulated server's, recorded with
  // `env -i … CALL_PROVIDER=simulated … npx tsx src/index.ts` (.moai/state/verify/SPEC-CHAT-001/final/demo_server_probe.txt).
  group('practice-server demo script', () {
    const practice = ServerInfo(
      provider: 'simulated',
      realCalls: false,
      brain: 'heuristic',
    );
    final pasta = IntakeResult.fromJson({
      'draft': {
        'targetName': '라파스타',
        'phoneNumber': '+8221234567',
        'goal': '라파스타에 전화해서 금요일 7시 2명 예약해 줘',
        'conditions': <String>[],
        'context': null,
        'language': 'ko',
      },
      'missing': <String>[],
      'phoneSource': 'text',
      'numberIssue': null,
      'source': 'heuristic',
      'placeQuery': '라파스타',
    });
    final gangnam = IntakeResult.fromJson({
      'draft': {
        'targetName': null,
        'phoneNumber': null,
        'goal': '강남역 파스타집 금요일 7시 2명 예약해 줘',
        'conditions': <String>[],
        'context': null,
        'language': 'ko',
      },
      'missing': ['targetName', 'phoneNumber'],
      'phoneSource': null,
      'numberIssue': null,
      'source': 'heuristic',
      'placeQuery': '강남역 파스타집',
    });
    Place sim(String id, String name, String phone, String e164) => Place(
      id: id,
      name: name,
      category: '연습용',
      address: '연습시 연습구 연습로 $id',
      phone: phone,
      phoneNumber: e164,
      phoneCheck: PlacePhoneCheck.ok,
    );
    final simulatedPlaces = PlaceSearchResult(
      source: PlaceSearchSource.simulated,
      places: [
        sim('1', '연습용 강남역 파스타집 가', '02-310-5983', '+8223105983'),
        sim('2', '연습용 강남역 파스타집 나', '031-555-5983', '+82315555983'),
        sim('3', '연습용 강남역 파스타집 다', '02-777-5983', '+8227775983'),
      ],
    );

    testWidgets('1. a sentence with a number counts down; "취소" stops it', (
      tester,
    ) async {
      final app = await pumpChat(
        tester,
        intake: pasta,
        setup: (r) => r.serverInfoResult = practice,
      );
      await sendText(tester, '라파스타에 전화해서 금요일 7시 2명 예약해 줘 02-123-4567');
      expect(find.byKey(const Key('chat-countdown')), findsOneWidget);
      expect(find.textContaining('라파스타에 '), findsWidgets);
      await sendText(tester, '취소');
      expect(find.text('취소했어요. 전화는 걸지 않았어요'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      expect(app.calls.createRequests, isEmpty);
    });

    testWidgets(
      '2. the same sentence, then "걸어" after a pause starts once at 0 s',
      (tester) async {
        final app = await pumpChat(
          tester,
          intake: pasta,
          setup: (r) => r.serverInfoResult = practice,
        );
        await sendText(tester, '라파스타에 전화해서 금요일 7시 2명 예약해 줘 02-123-4567');
        await tester.enterText(find.byKey(field), '잠깐');
        await tester.pump();
        expect(find.text('잠시 멈췄어요. 걸려면 [지금 걸기]를 눌러 주세요.'), findsOneWidget);
        await sendText(tester, '걸어');
        for (var i = 0; i < 52; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await settle(tester);
        expect(app.calls.createRequests, hasLength(1));
        expect(find.byKey(const Key('chat-task-task-9')), findsOneWidget);
      },
    );

    testWidgets(
      '3. a place request lists practice places; "두 번째 거" picks one',
      (tester) async {
        final app = await pumpChat(
          tester,
          intake: gangnam,
          setup: (r) => r.serverInfoResult = practice,
          places: FakePlacesRepository(result: simulatedPlaces),
        );
        await sendText(tester, '강남역 파스타집 금요일 7시 2명 예약해 줘');
        expect(find.byKey(const Key('chat-places')), findsOneWidget);
        expect(find.text('연습용 장소예요. 실제 가게가 아니에요'), findsOneWidget);
        expect(
          find.byKey(const Key('chat-countdown')),
          findsNothing,
          reason: 'never auto-picked on a practice server',
        );
        // SPEC-INTENT-001 REQ-010: the second place by its button, the edit by [수정] (no device words).
        await tester.tap(
          find
              .byWidgetPredicate(
                (w) =>
                    w.key is ValueKey<String> &&
                    (w.key! as ValueKey<String>).value.startsWith(
                      'place-call-',
                    ),
              )
              .at(1),
        );
        await settle(tester);
        expect(find.text('장소를 골랐어요'), findsOneWidget);
        expect(find.text('연습용 강남역 파스타집 나에 5초 뒤 전화할게요'), findsOneWidget);
        await tester.tap(find.byKey(const Key('chat-dial-edit')));
        await settle(tester);
        expect(find.byKey(const Key('chat-places')), findsOneWidget);
        await settle(tester);
        await sendText(tester, '그만');
        expect(app.calls.createRequests, isEmpty);
      },
    );
  });
}
