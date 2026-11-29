// SPEC-CHAT-001 conversation flows (AC-001 .. AC-008, AC-014 .. AC-018, AC-020 .. AC-022). Only fakes: no
// real calls, no real external API (epic D-6).
import 'dart:async';

import 'package:callmate/app.dart';
import 'package:callmate/core/chat/conversation_store.dart';
import 'package:callmate/core/clock.dart';
import 'package:callmate/core/config/app_settings.dart';
import 'package:callmate/features/assistant/speech/speech_recognizer.dart';
import 'package:callmate/features/calls/data/calls_repository.dart';
import 'package:callmate/features/calls/presentation/plan_card_screen.dart';
import 'package:callmate/features/settings/settings_screen.dart';
import 'package:callmate/shell/navigation.dart';
import 'package:callmate/shell/place_search.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart' show describeError;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

class ChatApp {
  ChatApp(
    this.calls,
    this.places,
    this.preferences,
    this.speech,
    this.store,
    this.location,
  );
  final CountingCallsRepository calls;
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
  void Function(CountingCallsRepository repo)? setup,
  FakeSpeechRecognizer? speech,
  FakePlacesRepository? places,
  FakeLocationReader? location,
  Size size = const Size(800, 2400),
  double textScale = 1,
  bool open = true,
}) async {
  await tester.pumpWidget(const SizedBox());
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  SharedPreferences.setMockInitialValues(prefs);
  final preferences = await SharedPreferences.getInstance();
  final calls = CountingCallsRepository(const [])
    ..intakeResult = intake
    ..nextCreated = shellTask('task-9', '라 파스타', status: 'planning');
  setup?.call(calls);
  final recognizer = speech ?? FakeSpeechRecognizer();
  final placesRepo = places ?? FakePlacesRepository();
  final reader = location ?? FakeLocationReader();
  final store = RecordingStore();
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
  await tester.tap(find.byKey(send));
  await settle(tester);
}

String currentPath(WidgetTester tester) => appRouter(tester).state.uri.path;

TextEditingController input(WidgetTester tester) =>
    tester.widget<TextField>(find.byKey(field)).controller!;

Future<void> closeAssistant(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('assistant-close')));
  await settle(tester);
}

Future<void> reopen(WidgetTester tester) async {
  openAssistant(appRouter(tester), text: true);
  await settle(tester);
}

Finder get confirmCard => find.byKey(const Key('chat-confirm'));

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
        final before = app.preferences.getKeys().toSet();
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
        expect(currentPath(tester), '/assistant');
        expect(find.byKey(const Key('chat-task-task-9')), findsOneWidget);
        expect(find.text('라 파스타에 전화를 시작했어요'), findsOneWidget);
        expect(app.store.calls.toSet(), {'add'});
        expect(app.store.added, everyElement(isA<StoredChatEntry>()));
        expect(
          app.preferences.getKeys().toSet(),
          before,
          reason: 'nothing stored on the device',
        );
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
      expect(find.text('부탁을 살펴보고 있어요'), findsOneWidget);
      expect(
        find.text('이런 부탁도 할 수 있어요'),
        findsNothing,
        reason: 'conversation layout',
      );
      expect(find.byKey(const Key('assistant-intake-send')), findsOneWidget);
      hold.complete();
      await settle(tester);
      expect(find.text('부탁을 살펴보고 있어요'), findsNothing);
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

    testWidgets('reminders first, then the name form, then intake', (
      tester,
    ) async {
      var app = await pumpChat(tester, intake: readyResult());
      await sendText(tester, '매일 아침 9시 출석 알림');
      expect(find.byKey(const Key('routine-sheet')), findsOneWidget);
      expect(app.calls.intakeCalls, isEmpty);
      await tester.tapAt(const Offset(10, 10));
      await settle(tester);
      expect(input(tester).text, '매일 아침 9시 출석 알림');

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
      expect(app.calls.intakeCalls, isEmpty);
      expect(input(tester).text, isEmpty);
      // "저장" with an empty name asks back and stores nothing.
      await sendText(tester, '저장');
      expect(find.text('이름을 먼저 적어 주세요'), findsOneWidget);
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
      expect(currentPath(tester), '/assistant/plan');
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
        await sendText(tester, '좋아');
        expect(find.text("시작하려면 [이대로 시작]을 누르거나 '걸어'라고 말해 주세요"), findsOneWidget);
        await sendText(tester, '승인');
        expect(find.text('승인 요청은 업무 화면에서 답할 수 있어요'), findsOneWidget);
        await sendText(tester, '확인했어요');
        expect(find.text('안내 창의 [확인했어요]를 눌러 주세요'), findsOneWidget);
        expect(app.calls.intakeCalls, ['라 파스타 예약해 줘']);
        expect(app.calls.decisions, isEmpty);
        expect(confirmCard, findsOneWidget);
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
}
