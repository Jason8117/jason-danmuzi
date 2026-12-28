// SPEC-CHAT-001 countdown card (AC-009 .. AC-013) and the SCR-A02 assertions moved from autopilot_test.dart
// (acceptance.md AC-023 table 2). Only fakes: no real calls, no real external API (epic D-6). Countdown
// blocks move time with `tester.pump(Duration)` only, never `pumpAndSettle`.
import 'dart:async';

import 'package:callmate/app.dart';
import 'package:callmate/features/assistant/speech/speech_recognizer.dart';
import 'package:callmate/features/places/location/location_reader.dart';
import 'package:callmate/features/places/place_search_screen.dart';
import 'package:callmate/shell/navigation.dart';
import 'package:callmate/shell/place_search.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:callmate/core/clock.dart';
import 'package:callmate/core/config/app_settings.dart';
import 'package:callmate/features/assistant/conversation.dart';
import 'package:callmate/features/calls/application/calls_controller.dart';
import 'package:callmate/features/calls/data/calls_repository.dart';
import 'package:callmate/shell/chat_cards.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_location_reader.dart';
import 'support/fake_places_repository.dart';
import 'support/fake_speech_recognizer.dart';
import 'support/shell_support.dart';

const dialNow = Key('chat-dial-now');
const dialEdit = Key('chat-dial-edit');
const dialCancel = Key('chat-dial-cancel');
const countdownCard = Key('chat-countdown');
const paused = '잠시 멈췄어요. 걸려면 [지금 걸기]를 눌러 주세요.';

const acknowledged = <String, Object>{
  'requesterName': '김민수',
  'trustNoticeAcknowledged': true,
};

/// acceptance.md "정해진 초안": the AI's interpretation, a name, an E.164 number from an earlier call.
final readyDraft = IntakeResult.fromJson({
  'draft': {
    'targetName': '라 파스타',
    'phoneNumber': '+8221234567',
    'goal': '금요일 7시 2명 예약',
    'conditions': ['8시도 괜찮아요'],
    'language': 'ko',
  },
  'missing': <String>[],
  'phoneSource': 'history',
  'source': 'llm',
}).draft;

/// [seconds] of countdown in steps of 100 ms (no settle).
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

// ---------------------------------------------------------------------------------------------------------
// Card-level host (M2): the registry's card for the controller's pending entry, without the assistant.

class CardHost {
  CardHost(this.container, this.calls, this.visible, this.busy);
  final ProviderContainer container;
  final CountingCallsRepository calls;
  final ValueNotifier<bool> visible;
  final ValueNotifier<bool> busy;

  ConversationController get conversation =>
      container.read(conversationProvider.notifier);
  ConversationState get state => container.read(conversationProvider);
}

class _HostBody extends ConsumerStatefulWidget {
  const _HostBody(this.visible, this.busy);
  final ValueNotifier<bool> visible;
  final ValueNotifier<bool> busy;

  @override
  ConsumerState<_HostBody> createState() => _HostBodyState();
}

class _HostBodyState extends ConsumerState<_HostBody> {
  ChatCardHandle? handle;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(conversationProvider);
    final view = state.pendingView;
    return ValueListenableBuilder<bool>(
      valueListenable: widget.visible,
      builder: (context, visible, _) => Column(
        children: [
          Expanded(
            child: ListView(
              children: [
                for (final entry in state.entries)
                  Text(switch (entry) {
                    UserSaid(:final text) => text,
                    AssistantSaid(:final text) => text,
                    Summary(:final text) => text,
                    ChatTaskStatus(:final targetName) => 'status:$targetName',
                    UserAttachment() => 'attachment',
                    ChatRoutine(:final title) => 'routine:$title',
                    LookupAnswer(:final result) => 'answer:${result.answer}',
                    AttachmentReading(:final combined) => 'reading:$combined',
                    // SPEC-AGENT-001: the stored run line (sealed class grew).
                    ChatRun(:final request) => 'run:$request',
                    // SPEC-INTG-002: the stored mail card (sealed class grew).
                    MailLookupResult(:final reading) =>
                      'mail:${reading.answer}',
                    // SPEC-MEM-001: the stored memory line (sealed class grew).
                    MemoryNote(:final text) => 'memory:$text',
                  }),
              ],
            ),
          ),
          if (visible && view != null)
            Flexible(
              flex: 3,
              child: ref
                  .read(chatCardRegistryProvider)
                  .pending(
                    context,
                    view,
                    ref
                        .read(conversationProvider.notifier)
                        .callbacksFor(
                          view.entry.id,
                          inputBusy: () => widget.busy.value,
                          attach: (h) => handle = h,
                          detach: (h) {
                            if (identical(handle, h)) handle = null;
                          },
                        ),
                  ),
            ),
        ],
      ),
    );
  }
}

Future<CardHost> pumpCard(
  WidgetTester tester, {
  Map<String, Object> prefs = acknowledged,
  AutoDialStart? start,
  void Function(CountingCallsRepository repo)? setup,
  bool busy = false,
}) async {
  await tester.pumpWidget(const SizedBox());
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  SharedPreferences.setMockInitialValues(prefs);
  final preferences = await SharedPreferences.getInstance();
  final calls = CountingCallsRepository(const [])
    ..nextCreated = shellTask('task-9', '라 파스타', status: 'planning');
  setup?.call(calls);
  final container = ProviderContainer(
    retry: (retryCount, error) => null,
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      callsRepositoryProvider.overrideWithValue(calls),
      clockProvider.overrideWithValue(() => shellNow),
    ],
  );
  addTearDown(container.dispose);
  final visible = ValueNotifier(true);
  final inputBusy = ValueNotifier(busy);
  container
      .read(conversationProvider.notifier)
      .show(
        (id, at) => CountdownPrompt(
          id: id,
          createdAt: at,
          start:
              start ??
              AutoDialStart(draft: readyDraft, origin: AutoDialOrigin.intake),
        ),
      );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: _HostBody(visible, inputBusy)),
      ),
    ),
  );
  await tester.pump();
  return CardHost(container, calls, visible, inputBusy);
}

String statusText(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('chat-countdown-status'))).data!;

// ---------------------------------------------------------------------------------------------------------
// Flow support, copied from autopilot_test.dart :30-267 (plan.md B.7, N5) with the SCR-A02 keys replaced by
// the countdown card's keys.

const field = Key('home-intake-field');
const send = Key('home-intake-send');
const mic = Key('chat-mic');
const confirmCard = Key('chat-confirm');
const placesCard = Key('chat-places');

const defaultProfile = <String, Object>{
  'requesterName': '김민수',
  'trustNoticeAcknowledged': true,
  'androidSpeechServiceNoticeAcknowledged': true,
};
const autoProfile = <String, Object>{
  ...defaultProfile,
  'callStartMode': 'auto',
};
const confirmProfile = <String, Object>{
  ...defaultProfile,
  'callStartMode': 'confirm',
};

const realServer = ServerInfo(
  provider: 'kat',
  realCalls: true,
  brain: 'openai',
  // SPEC-SRV-001 REQ-014: the auto-pick now needs the server's judgement of the first place.
  features: {'place_relevance'},
);
const practiceServer = ServerInfo(
  provider: 'simulated',
  realCalls: false,
  brain: 'heuristic',
);
const unknownServer = ServerInfo(realCalls: false, brain: 'heuristic');

/// The calls fake with a settable `/v1/config` answer: a value, an error, or held until completed.
class AutopilotCallsRepository extends CountingCallsRepository {
  AutopilotCallsRepository() : super(const []);

  ServerInfo server = realServer;
  Object? serverError;
  Completer<void>? serverHold;

  @override
  Future<ServerInfo> serverInfo() async {
    await serverHold?.future;
    if (serverError case final error?) throw error;
    return server;
  }
}

class FlowApp {
  FlowApp(
    this.calls,
    this.places,
    this.preferences,
    this.location,
    this.speech,
  );
  final AutopilotCallsRepository calls;
  final FakePlacesRepository places;
  final SharedPreferences preferences;
  final FakeLocationReader location;
  final FakeSpeechRecognizer speech;
}

/// The whole app with fakes, opened on the assistant in text mode.
Future<FlowApp> pumpFlow(
  WidgetTester tester, {
  Map<String, Object> prefs = autoProfile,
  IntakeResult? intake,
  void Function(AutopilotCallsRepository repo)? setup,
  FakePlacesRepository? places,
  FakeLocationReader? location,
  FakeSpeechRecognizer? speech,
  Size size = const Size(800, 2400),
  double textScale = 1,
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
  final calls = AutopilotCallsRepository()
    ..intakeResult = intake
    ..nextCreated = shellTask('task-9', '라 파스타', status: 'planning');
  setup?.call(calls);
  final placesRepo = places ?? FakePlacesRepository();
  final reader = location ?? FakeLocationReader();
  final recognizer = speech ?? FakeSpeechRecognizer();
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
        ...overrides,
      ],
      child: const CallMateApp(),
    ),
  );
  await settle(tester);
  openAssistant(appRouter(tester), text: true);
  await settle(tester);
  return FlowApp(calls, placesRepo, preferences, reader, recognizer);
}

String currentPath(WidgetTester tester) => appRouter(tester).state.uri.path;

AppSettings settingsValue(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(CallMateApp)))
        .read(settingsProvider);

ConversationState chatState(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(CallMateApp)))
        .read(conversationProvider);

Map<String, dynamic> readyJson({
  Map<String, dynamic> draft = const {},
  List<String> missing = const [],
  String? phoneSource = 'history',
  String source = 'llm',
  String? numberIssue,
}) => {
  'draft': {
    'targetName': '라 파스타',
    'phoneNumber': '+8221234567',
    'goal': '금요일 7시 2명 예약',
    'conditions': ['8시도 괜찮아요'],
    'language': 'ko',
    ...draft,
  },
  'missing': missing,
  'phoneSource': ?phoneSource,
  'source': source,
  'numberIssue': ?numberIssue,
};

final ready = IntakeResult.fromJson(readyJson());

final practiceReady = IntakeResult.fromJson(
  readyJson(
    draft: {'goal': '라 파스타 02-123-4567 금요일 7시 2명 예약', 'conditions': <String>[]},
    phoneSource: 'text',
    source: 'heuristic',
  ),
);

const needsPlace = IntakeResult(
  draft: PlanDraft(goal: '금요일 7시 2명 예약', source: IntakeSource.llm),
  missing: ['phoneNumber'],
  placeQuery: '강남역 파스타집',
);

const request = '라 파스타 금요일 7시 2명 예약해 줘';
const placeRequest = '강남역 근처 파스타집, 금요일 7시 2명 예약해 줘';
const nearRequest = '근처 치과 내일 오전 예약해 줘';

/// Sends [text] and lets intake answer and the next card build, without moving time.
Future<void> sendText(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(field), text);
  await tester.pump();
  await tester.tap(find.byKey(send));
  for (var i = 0; i < 6; i++) {
    await tester.pump();
  }
}

TextEditingController input(WidgetTester tester) =>
    tester.widget<TextField>(find.byKey(field)).controller!;

Finder get countdown => find.byKey(countdownCard);

Future<void> closeAssistant(WidgetTester tester) async {
  await tester.tap(find.byKey(tabTasks).hitTestable());
  await settle(tester);
}

Future<void> reopen(WidgetTester tester) async {
  openAssistant(appRouter(tester), text: true);
  await settle(tester);
}

IntakeResult needs({
  String? placeQuery,
  String? targetName,
  IntakeSource source = IntakeSource.llm,
}) => IntakeResult(
  draft: PlanDraft(
    goal: '금요일 7시 2명 예약',
    targetName: targetName,
    source: source,
  ),
  missing: const ['phoneNumber'],
  placeQuery: placeQuery,
);

PlaceSearchResult kakao(List<Place> places) =>
    PlaceSearchResult(source: PlaceSearchSource.kakao, places: places);

Place place(String id, String name, String category, String number) => Place(
  id: id,
  name: name,
  category: category,
  address: '서울 마포구 망원로 $id',
  phone: number,
  phoneNumber: '+82${number.replaceAll('-', '').substring(1)}',
  phoneCheck: PlacePhoneCheck.ok,
);

final misoDental = kakao([place('m1', '미소치과', '치과', '02-333-0000')]);

/// The keys stored before and after a place flow differ only by what the test chose (D-8). The conversation
/// keys (SPEC-CHAT-004: `localProfileId`, `chatHistory.*`) are left out; [chatValues] checks what they hold.
Set<String> storedKeys(SharedPreferences prefs) => {
  for (final key in prefs.getKeys())
    if (!isChatKey(key)) key,
};

bool isChatKey(String key) =>
    key == 'localProfileId' || key.startsWith('chatHistory.');

/// Every conversation record on the device, joined (SPEC-CHAT-004 acceptance.md "저장된 문자열").
String chatValues(SharedPreferences prefs) => [
  for (final key in prefs.getKeys())
    if (key.startsWith('chatHistory.')) '${prefs.get(key)}',
].join('\n');

/// SPEC-CHAT-004 AC-016: no candidate, number or address in the conversation records ([called] is the one
/// place a task was created for, if any).
void expectNoPlacesInChat(SharedPreferences prefs, {String? called}) {
  final stored = chatValues(prefs);
  for (final marker in [
    '라 파스타',
    '파스타 하우스',
    '봉골레 키친',
    '응급 파스타',
    '02-111-0000',
    '+8221110000',
    '테헤란로',
    '망원로',
  ]) {
    if (marker == called) continue;
    expect(stored.contains(marker), isFalse, reason: marker);
  }
}

void main() {
  group('countdown card (M2)', () {
    testWidgets(
      'counts five seconds and starts the same call as the plan card',
      (tester) async {
        final host = await pumpCard(tester);
        expect(find.text('곧 전화할게요'), findsOneWidget);
        expect(statusText(tester), '라 파스타에 5초 뒤 전화할게요');
        for (final text in [
          '라 파스타',
          '02-123-4567',
          '지난번 통화한 번호',
          '금요일 7시 2명 예약',
          '조건: 8시도 괜찮아요',
          '통화 첫마디에 AI 비서라고 밝혀요 · 돈이 드는 일은 먼저 물어요',
        ]) {
          expect(find.text(text), findsOneWidget, reason: text);
        }
        for (var i = 0; i < 49; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          expect(
            host.calls.createRequests,
            isEmpty,
            reason: '${(i + 1) * 100} ms',
          );
        }
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump();
        expect(host.calls.createRequests, hasLength(1));
        expect(
          host.calls.createRequests.single.toJson(),
          newCallRequestFor(
            readyDraft,
            requesterName: '김민수',
            callbackNumber: '',
          ).toJson(),
        );
        expect(host.state.pending, isNull);
        expect(
          host.state.entries.whereType<ChatTaskStatus>().single.taskId,
          'task-9',
        );
        expect(find.text('라 파스타에 전화를 시작했어요'), findsOneWidget);
        await wait(tester, 10);
        expect(host.calls.createRequests, hasLength(1));
      },
    );

    testWidgets('[지금 걸기] sends once; sending disables every button', (
      tester,
    ) async {
      final hold = Completer<void>();
      final host = await pumpCard(tester, setup: (r) => r.hold = hold);
      await wait(tester, 2);
      await tapNow(tester, dialNow);
      expect(host.calls.createRequests, hasLength(1));
      expect(statusText(tester), '라 파스타에 전화를 걸고 있어요');
      for (final key in [dialNow, dialEdit, dialCancel]) {
        expect(
          tester.widget<ButtonStyleButton>(find.byKey(key)).onPressed,
          isNull,
          reason: '$key',
        );
      }
      expect(
        find.descendant(
          of: find.byKey(countdownCard),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(dialNow), warnIfMissed: false);
      await wait(tester, 10);
      expect(host.calls.createRequests, hasLength(1));
      hold.complete();
      await tester.pump();
      await tester.pump();
      expect(host.calls.createRequests, hasLength(1));
      expect(host.state.entries.whereType<ChatTaskStatus>(), hasLength(1));
    });

    testWidgets('a result after the card is gone still lands, once', (
      tester,
    ) async {
      for (final viaZero in [false, true]) {
        final hold = Completer<void>();
        final host = await pumpCard(tester, setup: (r) => r.hold = hold);
        if (viaZero) {
          await wait(tester, 5);
        } else {
          await wait(tester, 1);
          await tapNow(tester, dialNow);
        }
        expect(
          host.calls.createRequests,
          hasLength(1),
          reason: 'zero=$viaZero',
        );
        // The card leaves the screen while the request is out.
        host.visible.value = false;
        await tester.pump();
        expect(find.byKey(countdownCard), findsNothing);
        hold.complete();
        await tester.pump();
        await tester.pump();
        expect(host.state.pending, isNull, reason: 'zero=$viaZero');
        expect(host.state.entries.whereType<ChatTaskStatus>(), hasLength(1));
        host.visible.value = true;
        await tester.pump();
        expect(find.byKey(dialNow), findsNothing);
        expect(host.calls.createRequests, hasLength(1));
      }
    });

    testWidgets('drawn again before sending, the card starts paused', (
      tester,
    ) async {
      final host = await pumpCard(tester);
      await wait(tester, 2);
      host.visible.value = false;
      await tester.pump();
      host.visible.value = true;
      await tester.pump();
      await tester.pump();
      expect(statusText(tester), paused);
      await wait(tester, 10);
      expect(host.calls.createRequests, isEmpty);
      // While sending, the card drawn again shows the sending state and sends nothing more.
      final hold = Completer<void>();
      host.calls.hold = hold;
      await tapNow(tester, dialNow);
      host.visible.value = false;
      await tester.pump();
      host.visible.value = true;
      await tester.pump();
      expect(statusText(tester), '라 파스타에 전화를 걸고 있어요');
      await tester.tap(find.byKey(dialNow), warnIfMissed: false);
      await tester.pump();
      expect(host.calls.createRequests, hasLength(1));
      hold.complete();
      await tester.pump();
    });

    testWidgets('the sending mark lets one request through per card', (
      tester,
    ) async {
      final host = await pumpCard(tester, busy: true);
      final id = host.state.pending!.id;
      expect(host.conversation.beginStart('other'), isFalse);
      expect(host.conversation.beginStart(id), isTrue);
      expect(
        host.conversation.beginStart(id),
        isFalse,
        reason: 'already sending',
      );
      expect(host.state.sending, isTrue);
      // A move-on while sending keeps the card.
      host.conversation.moveOn();
      expect(host.state.pending?.id, id);
      host.conversation.finishStart(id, const ChatStartFailed('x'));
      expect(host.conversation.beginStart(host.state.pending!.id), isTrue);
    });

    testWidgets('a busy input opens the card paused', (tester) async {
      final host = await pumpCard(tester, busy: true);
      expect(statusText(tester), paused);
      await wait(tester, 10);
      expect(host.calls.createRequests, isEmpty);
    });

    testWidgets('cancel and edit create nothing and leave no counting text', (
      tester,
    ) async {
      var host = await pumpCard(tester);
      await wait(tester, 2);
      await tapNow(tester, dialCancel);
      await wait(tester, 10);
      expect(host.calls.createRequests, isEmpty);
      expect(host.state.pending, isNull);
      expect(find.text('취소했어요. 전화는 걸지 않았어요'), findsOneWidget);
      expect(find.textContaining('초 뒤 전화할게요'), findsNothing);

      host = await pumpCard(tester);
      await wait(tester, 2);
      await tapNow(tester, dialEdit);
      await wait(tester, 10);
      expect(host.calls.createRequests, isEmpty);
      expect(host.state.pending, isA<ConfirmPrompt>());
      expect((host.state.pending! as ConfirmPrompt).draft, same(readyDraft));

      // From a place: the same search again, without auto-pick.
      final placeStart = PlaceSearchStart(
        draft: readyDraft,
        requestText: '강남역 파스타집',
        keyword: '강남역 파스타집',
        nearby: false,
        keywordFrom: PlaceKeywordFrom.served,
      );
      host = await pumpCard(tester);
      host.conversation.show(
        (id, at) => CountdownPrompt(
          id: id,
          createdAt: at,
          start: AutoDialStart(
            draft: readyDraft,
            origin: AutoDialOrigin.place,
            placeAddress: '서울 강남구 테헤란로 12',
          ),
          placeStart: placeStart,
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('서울 강남구 테헤란로 12'), findsOneWidget);
      await tapNow(tester, dialEdit);
      final next = host.state.pending! as PlacesPrompt;
      expect(next.start, same(placeStart));
      expect(next.autoPick, isFalse);
    });

    testWidgets('a sheet or dialog over the card pauses it for good', (
      tester,
    ) async {
      for (final sheet in [false, true]) {
        final host = await pumpCard(tester);
        await wait(tester, 2);
        final context = tester.element(find.byKey(countdownCard));
        if (sheet) {
          showModalBottomSheet<void>(
            context: context,
            builder: (_) => const Text('시트'),
          );
        } else {
          showDialog<void>(context: context, builder: (_) => const Text('창'));
        }
        await wait(tester, 10);
        expect(host.calls.createRequests, isEmpty, reason: 'sheet=$sheet');
        Navigator.of(tester.element(find.text(sheet ? '시트' : '창'))).pop();
        await wait(tester, 10);
        expect(statusText(tester), paused, reason: 'sheet=$sheet');
        expect(host.calls.createRequests, isEmpty, reason: 'sheet=$sheet');
      }
    });

    testWidgets('leaving the app stops the countdown for good', (tester) async {
      for (final state in [
        AppLifecycleState.paused,
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
      ]) {
        final host = await pumpCard(tester);
        await wait(tester, 2);
        tester.binding.handleAppLifecycleStateChanged(state);
        await wait(tester, 10);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await wait(tester, 10);
        expect(statusText(tester), paused, reason: '$state');
        expect(host.calls.createRequests, isEmpty, reason: '$state');
        await tapNow(tester, dialNow);
        expect(host.calls.createRequests, hasLength(1), reason: '$state');
      }
    });

    testWidgets('screen readers wait for a tap; reduced motion still counts', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      tester.takeAnnouncements();
      var host = await pumpCard(tester);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      await tester.pump();
      expect(statusText(tester), '라 파스타에 전화할 준비가 됐어요');
      expect(find.textContaining('초 뒤 전화할게요'), findsNothing);
      await wait(tester, 10);
      expect(host.calls.createRequests, isEmpty);
      final said = tester
          .takeAnnouncements()
          .where((a) => a.message.contains('라 파스타'))
          .map((a) => a.message);
      expect(said, ['라 파스타에 전화할 준비가 됐어요']);
      await tapNow(tester, dialNow);
      expect(host.calls.createRequests, hasLength(1));

      // Turned on while counting (off → on): ready, the time left is dropped.
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      host = await pumpCard(tester);
      await wait(tester, 2);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      await tester.pump();
      await tester.pump();
      expect(statusText(tester), '라 파스타에 전화할 준비가 됐어요');
      await wait(tester, 10);
      expect(host.calls.createRequests, isEmpty);

      // A spoken "걸어" counts even with the reader on, and other changes do not turn it back.
      final handle =
          (tester.state(find.byType(_HostBody)) as _HostBodyState).handle!;
      handle.apply(const ChatStart());
      await tester.pump();
      expect(statusText(tester), '라 파스타에 5초 뒤 전화할게요');
      // Another MediaQuery dependency changes (reduced motion), the reader stays on.
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(
            accessibleNavigation: true,
            disableAnimations: true,
          );
      await tester.pump();
      await tester.pump();
      await wait(tester, 4.9);
      expect(host.calls.createRequests, isEmpty);
      expect(statusText(tester), contains('초 뒤 전화할게요'));
      await wait(tester, 0.2);
      await tester.pump();
      expect(host.calls.createRequests, hasLength(1));
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();

      // Reduced motion: no moving ring, it still counts.
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      host = await pumpCard(tester);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      await tester.pump();
      for (var s = 0; s < 4; s++) {
        expect(
          find.descendant(
            of: find.byKey(countdownCard),
            matching: find.byType(CircularProgressIndicator),
          ),
          findsNothing,
        );
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(host.calls.createRequests, hasLength(1));
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
    });

    testWidgets(
      'one polite announcement when the card opens, none per second',
      (tester) async {
        tester.takeAnnouncements();
        await pumpCard(tester);
        await wait(tester, 4);
        final said = tester
            .takeAnnouncements()
            .where((a) => a.message.contains('라 파스타'))
            .toList();
        expect(said.map((a) => a.message), ['라 파스타에 5초 뒤 전화할게요']);
        expect(said.single.assertiveness, Assertiveness.polite);
        await wait(tester, 2);
      },
    );

    testWidgets('the first call waits for the trust notice', (tester) async {
      const firstCall = {'requesterName': '김민수'};
      var host = await pumpCard(tester, prefs: firstCall);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('전화하기 전에 알려 드려요'), findsOneWidget);
      await wait(tester, 10);
      expect(host.calls.createRequests, isEmpty);
      await tester.tap(find.text('확인했어요'));
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      expect(statusText(tester), '라 파스타에 5초 뒤 전화할게요');
      await wait(tester, 5);
      await tester.pump();
      expect(host.calls.createRequests, hasLength(1));

      // Closed without [확인했어요]: paused; [지금 걸기] shows the notice again, sends only after it.
      host = await pumpCard(tester, prefs: firstCall);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 400));
      await wait(tester, 10);
      expect(statusText(tester), paused);
      expect(host.calls.createRequests, isEmpty);
      await tapNow(tester, dialNow);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('전화하기 전에 알려 드려요'), findsOneWidget);
      expect(host.calls.createRequests, isEmpty);
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 400));
      expect(host.calls.createRequests, isEmpty);
      await tapNow(tester, dialNow);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('확인했어요'));
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      expect(host.calls.createRequests, hasLength(1));
      expect(
        host.container.read(settingsProvider).trustNoticeAcknowledged,
        isTrue,
      );
    });

    testWidgets('a failed start falls back to the confirm card, never resent', (
      tester,
    ) async {
      final errors = <Object>[
        const ApiException(
          'blocked_number',
          '긴급·특수번호에는 걸 수 없어요.',
          statusCode: 400,
        ),
        const ApiException(
          'shutting_down',
          '서버가 종료 중입니다. 잠시 후 다시 시도해 주세요.',
          statusCode: 503,
        ),
        Exception('connection refused'),
      ];
      for (final error in errors) {
        final host = await pumpCard(
          tester,
          setup: (r) => r.createError = error,
        );
        await wait(tester, 5);
        await tester.pump();
        expect(host.calls.createRequests, hasLength(1), reason: '$error');
        expect(
          host.state.entries.whereType<AssistantSaid>().single.text,
          describeError(error),
          reason: '$error',
        );
        final pending = host.state.pending;
        expect(pending, isA<ConfirmPrompt>(), reason: '$error');
        expect((pending! as ConfirmPrompt).draft, same(readyDraft));
        expect(
          host.state.phoneError,
          error is ApiException && error.code == 'blocked_number'
              ? describeError(error)
              : isNull,
        );
        await wait(tester, 10);
        expect(host.calls.createRequests, hasLength(1), reason: '$error');
      }
    });

    testWidgets('no answer: "may have called", one list refresh, no retry', (
      tester,
    ) async {
      final host = await pumpCard(
        tester,
        setup: (r) =>
            r.createError = const ApiException('network', 'Request timed out'),
      );
      // Let the first list load settle before counting refreshes.
      host.container.read(callsControllerProvider);
      await tester.pump();
      await tester.pump();
      final before = host.calls.listCalls;
      await wait(tester, 5);
      await tester.pump();
      await tester.pump();
      expect(host.calls.createRequests, hasLength(1));
      expect(find.text('전화가 걸렸을 수도 있어요. 업무 탭에서 먼저 확인해 주세요'), findsOneWidget);
      expect(host.calls.listCalls, before + 1);
      await wait(tester, 30);
      expect(host.calls.createRequests, hasLength(1));
    });
  });

  group('intake path (M3, moved from autopilot_test.dart)', () {
    testWidgets('everyone starts in auto mode until they choose', (
      tester,
    ) async {
      const newUser = {
        'requesterName': '김민수',
        'androidSpeechServiceNoticeAcknowledged': true,
      };
      final cases = <(Map<String, Object>, bool)>[
        (newUser, true),
        ({...newUser, 'trustNoticeAcknowledged': true}, true),
        (
          {
            ...newUser,
            'trustNoticeAcknowledged': true,
            'callStartMode': 'confirm',
          },
          false,
        ),
        (
          {...newUser, 'trustNoticeAcknowledged': true, 'callStartMode': 'xyz'},
          false,
        ),
      ];
      for (final (i, (prefs, auto)) in cases.indexed) {
        final app = await pumpFlow(tester, prefs: prefs, intake: ready);
        await sendText(tester, request);
        await settle(tester);
        expect(
          countdown,
          auto ? findsOneWidget : findsNothing,
          reason: 'case ${i + 1}',
        );
        expect(
          find.byKey(confirmCard),
          auto ? findsNothing : findsOneWidget,
          reason: 'case ${i + 1}',
        );
        if (i == 0) {
          expect(
            find.text('전화하기 전에 알려 드려요'),
            findsOneWidget,
            reason: 'notice first',
          );
        }
        if (auto) expect(app.preferences.containsKey('callStartMode'), isFalse);
        expect(app.calls.intakeCalls, [request]);
        expect(currentPath(tester), '/');
      }
    });

    testWidgets('confirm mode keeps the confirm card and the place card', (
      tester,
    ) async {
      var app = await pumpFlow(tester, prefs: confirmProfile, intake: ready);
      await sendText(tester, request);
      await settle(tester);
      expect(find.byKey(confirmCard), findsOneWidget);
      await wait(tester, 10);
      expect(app.calls.createRequests, isEmpty);
      await tester.tap(find.byKey(const Key('chat-confirm-start')));
      await settle(tester);
      expect(app.calls.createRequests.single.autoStart, isTrue);
      expect(countdown, findsNothing);

      app = await pumpFlow(tester, prefs: confirmProfile, intake: needsPlace);
      await sendText(tester, placeRequest);
      await settle(tester);
      await wait(tester, 10);
      expect(find.byKey(placesCard), findsOneWidget);
      expect(countdown, findsNothing, reason: 'no auto-pick in confirm mode');
      await tester.tap(find.text('여기로 전화').first);
      await settle(tester);
      expect(find.byKey(confirmCard), findsOneWidget);
      expect(countdown, findsNothing);
      expect(app.calls.createRequests, isEmpty);
    });

    testWidgets(
      'a settled request counts down instead of opening the confirm card',
      (tester) async {
        for (final (name, server, result)
            in <(String, ServerInfo, IntakeResult)>[
              ('real, AI', realServer, ready),
              ('practice, heuristic', practiceServer, practiceReady),
              ('practice, AI', practiceServer, ready),
            ]) {
          final app = await pumpFlow(
            tester,
            intake: result,
            setup: (r) => r.server = server,
          );
          await sendText(tester, request);
          expect(countdown, findsOneWidget, reason: name);
          expect(find.byKey(confirmCard), findsNothing, reason: name);
          expect(app.calls.createRequests, isEmpty, reason: name);
        }
        // The AI interpretation does not wait for /v1/config.
        final held = Completer<void>();
        await pumpFlow(
          tester,
          intake: ready,
          setup: (r) => r.serverHold = held,
        );
        await sendText(tester, request);
        expect(countdown, findsOneWidget, reason: 'opened at once');
        // A heuristic one waits up to 2 s, then reads the server as unknown.
        final held2 = Completer<void>();
        final app = await pumpFlow(
          tester,
          intake: practiceReady,
          setup: (r) => r
            ..server = practiceServer
            ..serverHold = held2,
        );
        await sendText(tester, request);
        await tester.pump(const Duration(milliseconds: 1900));
        expect(countdown, findsNothing);
        expect(find.byKey(confirmCard), findsNothing);
        await tester.pump(const Duration(milliseconds: 200));
        await settle(tester);
        expect(find.byKey(confirmCard), findsOneWidget);
        expect(countdown, findsNothing);
        expect(app.calls.createRequests, isEmpty);
        held.complete();
        held2.complete();
      },
    );

    testWidgets('unsettled requests open the confirm card or the place card', (
      tester,
    ) async {
      final cases =
          <(String, IntakeResult?, void Function(AutopilotCallsRepository))>[
            ('real server, heuristic', practiceReady, (r) {}),
            ('unknown server', practiceReady, (r) => r.server = unknownServer),
            (
              'failing server',
              practiceReady,
              (r) => r.serverError = Exception('down'),
            ),
            (
              'older server 404',
              null,
              (r) => r
                ..server = practiceServer
                ..intakeError = const ApiException(
                  'not_found',
                  'x',
                  statusCode: 404,
                ),
            ),
            (
              'no name',
              IntakeResult.fromJson(
                readyJson(draft: {'targetName': null}, missing: ['targetName']),
              ),
              (r) {},
            ),
            (
              'blocked number',
              IntakeResult.fromJson(
                readyJson(
                  draft: {'phoneNumber': null},
                  missing: ['phoneNumber'],
                  numberIssue: 'blocked',
                ),
              ),
              (r) {},
            ),
            (
              'short request',
              IntakeResult.fromJson(
                readyJson(draft: {'goal': '예약', 'conditions': <String>[]}),
              ),
              (r) {},
            ),
            (
              'practice, number source unknown',
              IntakeResult.fromJson(
                readyJson(
                  draft: {
                    'goal': '라 파스타 02-123-4567 금요일 7시 2명 예약',
                    'conditions': <String>[],
                  },
                  phoneSource: null,
                  source: 'heuristic',
                ),
              ),
              (r) => r.server = practiceServer,
            ),
          ];
      for (final (name, result, setup) in cases) {
        final app = await pumpFlow(tester, intake: result, setup: setup);
        await sendText(tester, request);
        await tester.pump(const Duration(seconds: 3));
        await settle(tester);
        expect(find.byKey(confirmCard), findsOneWidget, reason: name);
        await wait(tester, 10);
        expect(app.calls.createRequests, isEmpty, reason: name);
        expect(countdown, findsNothing, reason: name);
      }
      // No number: the place card, never the countdown itself (the search is held).
      final app = await pumpFlow(
        tester,
        intake: needsPlace,
        places: FakePlacesRepository()..hold = Completer<void>(),
      );
      await sendText(tester, request);
      await settle(tester);
      await wait(tester, 10);
      expect(find.byKey(placesCard), findsOneWidget);
      expect(countdown, findsNothing);
      expect(app.calls.createRequests, isEmpty);
    });

    testWidgets(
      'the countdown starts the same call as the plan card, in the conversation',
      (tester) async {
        var app = await pumpFlow(tester, intake: ready);
        await sendText(tester, request);
        expect(find.text('라 파스타에 5초 뒤 전화할게요'), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('라 파스타에 4초 뒤 전화할게요'), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
        expect(app.calls.createRequests, isEmpty);
        await tester.pump(const Duration(seconds: 1));
        await settle(tester);
        expect(app.calls.createRequests, hasLength(1));
        // REQ-015: no navigation; the task status card instead of the task screen.
        expect(currentPath(tester), '/');
        expect(detailOf('task-9'), findsNothing);
        expect(find.byKey(const Key('chat-task-task-9')), findsOneWidget);
        final fromCountdown = app.calls.createRequests.single.toJson();
        expect(fromCountdown['goal'], '금요일 7시 2명 예약\n조건: 8시도 괜찮아요');

        app = await pumpFlow(
          tester,
          prefs: confirmProfile,
          intake: ready,
          overrides: const [],
        );
        await pushLocation(tester, '/plan', extra: ready.draft);
        await tester.tap(find.byKey(const Key('plan-start')));
        await settle(tester);
        expect(app.calls.createRequests.single.toJson(), fromCountdown);
      },
    );

    testWidgets(
      'nothing is created before 0 s, whatever ends the countdown (AC-010)',
      (tester) async {
        Future<void> afterTwoSeconds(
          String name,
          Future<void> Function(FlowApp app) act,
        ) async {
          final app = await pumpFlow(tester, intake: ready);
          await sendText(tester, request);
          await wait(tester, 2);
          await act(app);
          await wait(tester, 10);
          await settle(tester);
          expect(app.calls.createRequests, isEmpty, reason: name);
          expect(find.textContaining('초 뒤 전화할게요'), findsNothing, reason: name);
        }

        await afterTwoSeconds('cancel', (_) async {
          await tester.tap(find.byKey(dialCancel));
          await tester.pump();
        });
        await afterTwoSeconds('edit', (_) async {
          await tester.tap(find.byKey(dialEdit));
          await tester.pump();
        });
        await afterTwoSeconds('new request', (app) async {
          app.calls.intakeResult = IntakeResult.fromJson(
            readyJson(draft: {'phoneNumber': null}, missing: ['targetName']),
          );
          await sendText(tester, '다른 데 알아봐 줘');
          expect(find.text('앞의 부탁은 걸지 않고 새 부탁으로 넘어갔어요'), findsOneWidget);
        });
        await afterTwoSeconds(
          'closing the assistant',
          (_) => closeAssistant(tester),
        );
        // SPEC-CHAT-003: the chat tab is a branch root, so system back there leaves the app (Android sends it to
        // the background) instead of closing a screen; the countdown stops with the app going away.
        await afterTwoSeconds('system back', (_) async {
          await tester.binding.handlePopRoute();
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.hidden,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.paused,
          );
          await tester.pump();
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.hidden,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
          await tester.pump();
        });
        for (final sheet in [false, true]) {
          await afterTwoSeconds('sheet=$sheet over the assistant', (_) async {
            final context = tester.element(countdown);
            if (sheet) {
              showModalBottomSheet<void>(
                context: context,
                builder: (_) => const Text('시트'),
              );
            } else {
              showDialog<void>(
                context: context,
                builder: (_) => const Text('창'),
              );
            }
            await wait(tester, 10);
            Navigator.of(tester.element(find.text(sheet ? '시트' : '창'))).pop();
            await tester.pump();
          });
        }

        // Closed while counting, then opened again: paused, still nothing 10 s later.
        final app = await pumpFlow(tester, intake: ready);
        await sendText(tester, request);
        await wait(tester, 2);
        await closeAssistant(tester);
        await reopen(tester);
        expect(find.text(paused), findsOneWidget);
        await wait(tester, 10);
        expect(app.calls.createRequests, isEmpty);
      },
    );

    testWidgets('a late answer after closing lands once, with no [지금 걸기]', (
      tester,
    ) async {
      for (final viaZero in [false, true]) {
        final hold = Completer<void>();
        final app = await pumpFlow(
          tester,
          intake: ready,
          setup: (r) => r.hold = hold,
        );
        await sendText(tester, request);
        if (viaZero) {
          await wait(tester, 5);
        } else {
          await wait(tester, 1);
          await tapNow(tester, dialNow);
        }
        // Opened again before the answer: the sending state, the disabled button does nothing.
        await closeAssistant(tester);
        await reopen(tester);
        expect(find.text('라 파스타에 전화를 걸고 있어요'), findsOneWidget);
        await tester.tap(find.byKey(dialNow), warnIfMissed: false);
        await tester.pump();
        await closeAssistant(tester);
        hold.complete();
        await settle(tester);
        await reopen(tester);
        expect(
          find.byKey(const Key('chat-task-task-9')),
          findsOneWidget,
          reason: 'zero=$viaZero',
        );
        expect(find.byKey(dialNow), findsNothing);
        expect(app.calls.createRequests, hasLength(1));
        expect(currentPath(tester), '/');
      }
    });

    testWidgets('a sentence sent while placing the call changes nothing', (
      tester,
    ) async {
      final hold = Completer<void>();
      final app = await pumpFlow(
        tester,
        intake: ready,
        setup: (r) => r.hold = hold,
      );
      await sendText(tester, request);
      await wait(tester, 1);
      await tapNow(tester, dialNow);
      await sendText(tester, '다른 데도 알아봐 줘');
      expect(find.text('전화를 거는 중이에요. 끝나면 다시 말씀해 주세요'), findsOneWidget);
      expect(input(tester).text, '다른 데도 알아봐 줘');
      expect(app.calls.intakeCalls, [request]);
      hold.complete();
      await settle(tester);
      expect(app.calls.createRequests, hasLength(1));
      expect(find.byKey(const Key('chat-task-task-9')), findsOneWidget);
      expect(find.text('앞의 부탁은 걸지 않고 새 부탁으로 넘어갔어요'), findsNothing);
    });

    testWidgets('typing, the microphone, and a busy input pause it (AC-011)', (
      tester,
    ) async {
      // One letter while counting.
      var app = await pumpFlow(tester, intake: ready);
      await sendText(tester, request);
      await wait(tester, 2);
      await tester.enterText(find.byKey(field), '아');
      await tester.pump();
      expect(find.text(paused), findsOneWidget);
      await wait(tester, 10);
      expect(app.calls.createRequests, isEmpty);

      // Typed while intake answers: the countdown opens paused; one more letter keeps it paused.
      final hold = Completer<void>();
      app = await pumpFlow(
        tester,
        intake: ready,
        setup: (r) => r.intakeHold = hold,
      );
      await sendText(tester, request);
      await tester.enterText(find.byKey(field), '아니');
      await tester.pump();
      hold.complete();
      await settle(tester);
      expect(find.text(paused), findsOneWidget);
      await tester.enterText(find.byKey(field), '아니요');
      await tester.pump();
      await wait(tester, 10);
      expect(app.calls.createRequests, isEmpty);

      // The microphone while counting.
      app = await pumpFlow(tester, intake: ready);
      await sendText(tester, request);
      await wait(tester, 2);
      await tester.tap(find.byKey(mic));
      await tester.pump();
      await tester.pump();
      expect(app.speech.listenCalls, hasLength(1));
      expect(find.text(paused), findsOneWidget);
      await wait(tester, 10);
      expect(app.calls.createRequests, isEmpty);
    });

    testWidgets(
      'listening while the auto-pick waits: the countdown opens paused (AC-011)',
      (tester) async {
        final hold = Completer<void>();
        final app = await pumpFlow(
          tester,
          intake: needsPlace,
          setup: (r) => r.serverHold = hold,
        );
        await sendText(tester, placeRequest);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(find.byKey(mic));
        await tester.pump();
        await tester.pump();
        expect(app.speech.listenCalls, hasLength(1));
        hold.complete();
        await settle(tester);
        expect(countdown, findsOneWidget);
        expect(statusText(tester), paused);
        await wait(tester, 10);
        expect(app.calls.createRequests, isEmpty);
      },
    );

    testWidgets(
      'spoken "걸어" on a first-call device waits for the notice (AC-013)',
      (tester) async {
        final speech = FakeSpeechRecognizer(
          sessions: [
            [const SpeechFinal('걸어')],
          ],
        );
        final app = await pumpFlow(
          tester,
          prefs: const {
            'requesterName': '김민수',
            'androidSpeechServiceNoticeAcknowledged': true,
            'callStartMode': 'confirm',
          },
          intake: ready,
          speech: speech,
        );
        await sendText(tester, request);
        await tester.tap(find.byKey(mic));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await settle(tester);
        expect(find.text('전화하기 전에 알려 드려요'), findsOneWidget);
        await wait(tester, 10);
        expect(app.calls.createRequests, isEmpty);
        await tester.tap(find.text('확인했어요').last);
        for (var i = 0; i < 4; i++) {
          await tester.pump();
        }
        await wait(tester, 5);
        await tester.pump();
        expect(app.calls.createRequests, hasLength(1));
      },
    );

    testWidgets(
      'spoken "걸어" on the confirm card counts; spoken "취소" cancels (AC-011, AC-016)',
      (tester) async {
        final speech = FakeSpeechRecognizer(
          sessions: [
            [const SpeechFinal('걸어')],
            [const SpeechFinal('취소')],
          ],
        );
        var app = await pumpFlow(
          tester,
          prefs: confirmProfile,
          intake: ready,
          speech: speech,
        );
        await sendText(tester, request);
        expect(find.byKey(confirmCard), findsOneWidget);
        await tester.tap(find.byKey(mic));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump();
        await tester.pump();
        expect(countdown, findsOneWidget);
        expect(input(tester).text, isEmpty);
        for (var i = 0; i < 48; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(app.calls.createRequests, isEmpty);
        await wait(tester, 0.3);
        await tester.pump();
        expect(app.calls.createRequests, hasLength(1));

        // Spoken "취소" while counting: the microphone stops it at once, then cancels.
        final speech2 = FakeSpeechRecognizer(
          sessions: [
            [const SpeechFinal('취소')],
          ],
        );
        app = await pumpFlow(tester, intake: ready, speech: speech2);
        await sendText(tester, request);
        await wait(tester, 1);
        await tester.tap(find.byKey(mic));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump();
        expect(find.text('취소했어요. 전화는 걸지 않았어요'), findsOneWidget);
        await wait(tester, 10);
        expect(app.calls.createRequests, isEmpty);
      },
    );

    testWidgets(
      'typed "걸어 줘" counts down again; "지금 걸어" while counting sends nothing then (AC-017)',
      (tester) async {
        var app = await pumpFlow(tester, prefs: confirmProfile, intake: ready);
        await sendText(tester, request);
        await sendText(tester, '걸어 줘');
        expect(countdown, findsOneWidget);
        for (var i = 0; i < 49; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(app.calls.createRequests, isEmpty);
        await wait(tester, 0.1);
        await tester.pump();
        expect(app.calls.createRequests, hasLength(1));
        expect(app.calls.createRequests.single.phoneNumber, '+8221234567');

        app = await pumpFlow(tester, intake: ready);
        await sendText(tester, request);
        await wait(tester, 2);
        await sendText(tester, '지금 걸어');
        expect(find.textContaining('초 뒤 전화할게요'), findsOneWidget);
        expect(app.calls.createRequests, isEmpty);
        await wait(tester, 5);
        await tester.pump();
        expect(app.calls.createRequests, hasLength(1));
      },
    );

    testWidgets(
      'every start waits for the trust notice; words never acknowledge it (AC-013, AC-014)',
      (tester) async {
        const firstCall = {
          'requesterName': '김민수',
          'androidSpeechServiceNoticeAcknowledged': true,
          'callStartMode': 'confirm',
        };
        Future<void> confirmNotice(FlowApp app) async {
          expect(find.text('전화하기 전에 알려 드려요'), findsOneWidget);
          expect(app.calls.createRequests, isEmpty);
          await tester.tap(find.text('확인했어요').last);
          await settle(tester);
        }

        // Confirm card [이대로 시작].
        var app = await pumpFlow(tester, prefs: firstCall, intake: ready);
        await sendText(tester, request);
        await tester.tap(find.byKey(const Key('chat-confirm-start')));
        await settle(tester);
        await confirmNotice(app);
        expect(app.calls.createRequests, hasLength(1));

        // Typed "걸어" on the confirm card, then 0 s.
        app = await pumpFlow(tester, prefs: firstCall, intake: ready);
        await sendText(tester, request);
        await sendText(tester, '걸어');
        await settle(tester);
        await confirmNotice(app);
        expect(
          app.calls.createRequests,
          isEmpty,
          reason: 'the countdown runs first',
        );
        await wait(tester, 5);
        await tester.pump();
        expect(app.calls.createRequests, hasLength(1));

        // "확인했어요" typed and spoken: an answer only; [지금 걸기] still shows the notice.
        final speech = FakeSpeechRecognizer(
          sessions: [
            [const SpeechFinal('확인했어요')],
          ],
        );
        app = await pumpFlow(
          tester,
          prefs: {...firstCall, 'callStartMode': 'auto'},
          intake: ready,
          speech: speech,
        );
        await sendText(tester, request);
        await settle(tester);
        await tester.binding.handlePopRoute(); // closes the notice: paused
        await settle(tester);
        await sendText(tester, '확인했어요');
        await tester.tap(find.byKey(mic));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump();
        // SPEC-INTENT-001 REQ-010: "확인했어요" is no longer a device word; typed and spoken it is a request, and it
        // still never acknowledges the notice.
        expect(app.calls.intakeCalls.where((t) => t == '확인했어요'), isNotEmpty);
        expect(settingsValue(tester).trustNoticeAcknowledged, isFalse);
        await tapNow(tester, dialNow);
        await settle(tester);
        await confirmNotice(app);
        expect(app.calls.createRequests, hasLength(1));
      },
    );

    testWidgets(
      'a failed start goes to the confirm card; only a new tap sends again (AC-009)',
      (tester) async {
        final app = await pumpFlow(
          tester,
          intake: ready,
          setup: (r) => r.createError = const ApiException(
            'shutting_down',
            '서버가 종료 중입니다. 잠시 후 다시 시도해 주세요.',
            statusCode: 503,
          ),
        );
        await sendText(tester, request);
        await wait(tester, 5);
        await settle(tester);
        expect(find.byKey(confirmCard), findsOneWidget);
        await wait(tester, 10);
        expect(app.calls.createRequests, hasLength(1));
        app.calls.createError = null;
        await tester.tap(find.byKey(const Key('chat-confirm-start')));
        await settle(tester);
        expect(app.calls.createRequests, hasLength(2));
      },
    );

    testWidgets(
      'reminders come first; a call without a name opens the name form, no countdown',
      (tester) async {
        var app = await pumpFlow(tester, intake: ready);
        await sendText(tester, '매일 밤 9시에 ○○앱 출석 알려 줘');
        await settle(tester);
        // SPEC-CHAT-003 REQ-021: the form card in the slot instead of the sheet.
        expect(find.byKey(const Key('chat-routine-form')), findsOneWidget);
        expect(app.calls.intakeCalls, isEmpty);
        expect(countdown, findsNothing);

        final noName = {...autoProfile}..remove('requesterName');
        app = await pumpFlow(tester, prefs: noName, intake: ready);
        await sendText(tester, request);
        await settle(tester);
        expect(find.byKey(const Key('chat-profile')), findsOneWidget);
        expect(currentPath(tester), '/');
        // SPEC-WEB-001 screen check 1 (finding 1): read first, the name form before the call card.
        expect(app.calls.intakeCalls, [request]);
        expect(countdown, findsNothing);
      },
    );
  });

  group('place path (M4, moved from autopilot_test.dart)', () {
    String countdownText(WidgetTester tester) => statusText(tester);

    testWidgets(
      'the first search result is picked once, only from the automatic search',
      (tester) async {
        // (1) The first callable place of the first search.
        var app = await pumpFlow(tester, intake: needsPlace);
        final before = storedKeys(app.preferences);
        await sendText(tester, placeRequest);
        await settle(tester);
        expect(countdown, findsOneWidget);
        expect(countdownText(tester), '라 파스타에 5초 뒤 전화할게요');
        expect(find.text('02-111-0000'), findsOneWidget);
        expect(find.text(PhoneSource.search.label), findsOneWidget);
        expect(find.text('서울 강남구 테헤란로 12'), findsOneWidget);
        expect(find.text('장소를 골랐어요'), findsOneWidget);
        expect(app.places.queries, ['강남역 파스타집']);
        expect(app.calls.createRequests, isEmpty);

        // (2) [수정]: the same search again, no second auto-pick.
        await tapNow(tester, dialEdit);
        await settle(tester);
        await wait(tester, 10);
        expect(find.byKey(placesCard), findsOneWidget);
        expect(app.places.queries, ['강남역 파스타집', '강남역 파스타집']);
        for (final name in ['라 파스타', '파스타 하우스', '봉골레 키친', '응급 파스타']) {
          expect(find.text(name), findsOneWidget, reason: name);
        }
        expect(countdown, findsNothing);
        expect(app.calls.createRequests, isEmpty);
        expect(storedKeys(app.preferences), before, reason: 'no place stored');
        expectNoPlacesInChat(app.preferences);

        // (3) The search term edited before the first result: the edited search never auto-picks.
        final hold = Completer<void>();
        app = await pumpFlow(
          tester,
          intake: needsPlace,
          places: FakePlacesRepository()..hold = hold,
        );
        await sendText(tester, placeRequest);
        await settle(tester);
        await tester.enterText(
          find.byKey(const Key('place-search-field')),
          '망원동 파스타',
        );
        await tester.tap(find.byKey(const Key('place-search-again')));
        await tester.pump();
        hold.complete();
        await settle(tester);
        await wait(tester, 10);
        expect(app.places.queries, ['강남역 파스타집', '망원동 파스타']);
        expect(countdown, findsNothing);

        // (4) A "근처" request: the notice in the card, no reading before [계속], then the first search picks.
        app = await pumpFlow(
          tester,
          intake: needs(placeQuery: '치과'),
          places: FakePlacesRepository(result: misoDental),
        );
        await sendText(tester, nearRequest);
        await settle(tester);
        expect(
          find.descendant(
            of: find.byKey(placesCard),
            matching: find.byKey(const Key('location-consent-continue')),
          ),
          findsOneWidget,
        );
        expect(app.location.readCalls, 0);
        await tester.tap(find.byKey(const Key('location-consent-continue')));
        await settle(tester);
        expect(countdown, findsOneWidget);
        expect(countdownText(tester), '미소치과에 5초 뒤 전화할게요');
        expect(app.places.searchCalls.single.near, isNotNull);
        await tapNow(tester, dialCancel);

        // (5) Denied: the neighbourhood search never auto-picks.
        app = await pumpFlow(
          tester,
          intake: needs(placeQuery: '치과'),
          places: FakePlacesRepository(result: misoDental),
          location: FakeLocationReader(answer: LocationAccess.denied),
        );
        await sendText(tester, nearRequest);
        await settle(tester);
        await tester.tap(find.byKey(const Key('location-consent-continue')));
        await settle(tester);
        await tester.enterText(
          find.byKey(const Key('place-area-field')),
          '망원동',
        );
        await tester.tap(find.byKey(const Key('place-area-search')));
        await settle(tester);
        await wait(tester, 10);
        expect(app.places.queries, ['망원동 치과']);
        expect(countdown, findsNothing);

        // (6) Practice or unknown server; (7)(8) the server judged the first place not relevant: the list only.
        for (final (name, result, server, judged)
            in <(String, IntakeResult, ServerInfo, PlaceRelevance)>[
              ('practice', needsPlace, practiceServer, PlaceRelevance.relevant),
              ('unknown', needsPlace, unknownServer, PlaceRelevance.relevant),
              (
                '파스타집',
                needs(placeQuery: '파스타집'),
                realServer,
                PlaceRelevance.notRelevant,
              ),
              (
                'name',
                needs(targetName: '라 파스타'),
                realServer,
                PlaceRelevance.notRelevant,
              ),
            ]) {
          app = await pumpFlow(
            tester,
            intake: result,
            places: FakePlacesRepository()..judged = judged,
            setup: (r) => r.server = server,
          );
          await sendText(tester, placeRequest);
          await settle(tester);
          await wait(tester, 10);
          expect(find.byKey(placesCard), findsOneWidget, reason: name);
          expect(countdown, findsNothing, reason: name);
          expect(app.calls.createRequests, isEmpty, reason: name);
          expect(storedKeys(app.preferences), before, reason: name);
          expectNoPlacesInChat(app.preferences);
        }
      },
    );

    testWidgets('a late server answer is waited for, at most 2 s and once', (
      tester,
    ) async {
      var hold = Completer<void>();
      var app = await pumpFlow(
        tester,
        intake: needsPlace,
        setup: (r) => r.serverHold = hold,
      );
      await sendText(tester, placeRequest);
      await settle(tester);
      expect(find.byKey(placesCard), findsOneWidget);
      expect(countdown, findsNothing);
      await tester.pump(const Duration(milliseconds: 200));
      hold.complete();
      await settle(tester);
      expect(countdown, findsOneWidget);
      expect(
        find.descendant(of: countdown, matching: find.text('서울 강남구 테헤란로 12')),
        findsOneWidget,
      );
      await tapNow(tester, dialCancel);

      hold = Completer<void>();
      app = await pumpFlow(
        tester,
        intake: needsPlace,
        setup: (r) => r.serverHold = hold,
      );
      await sendText(tester, placeRequest);
      await settle(tester);
      await wait(tester, 2.5);
      hold.complete();
      await settle(tester);
      await wait(tester, 10);
      expect(find.byKey(placesCard), findsOneWidget);
      expect(countdown, findsNothing);
      expect(app.calls.createRequests, isEmpty);
      expect(app.places.queries, ['강남역 파스타집']);
    });

    testWidgets(
      'acting during the wait keeps the list (card, input, command)',
      (tester) async {
        final acts = <(String, Future<void> Function())>[
          (
            'detail sheet',
            () async {
              await tester.tap(find.text('상세').first);
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 400));
              await tester.binding.handlePopRoute();
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 400));
            },
          ),
          (
            'one letter in the input',
            () async {
              await tester.enterText(find.byKey(field), '아');
              await tester.pump();
            },
          ),
        ];
        for (final (name, act) in acts) {
          final hold = Completer<void>();
          final app = await pumpFlow(
            tester,
            intake: needsPlace,
            setup: (r) => r.serverHold = hold,
          );
          await sendText(tester, placeRequest);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          expect(find.byKey(placesCard), findsOneWidget, reason: name);
          await act();
          hold.complete();
          await settle(tester);
          await wait(tester, 10);
          expect(find.byKey(placesCard), findsOneWidget, reason: name);
          expect(countdown, findsNothing, reason: name);
          expect(app.calls.createRequests, isEmpty, reason: name);
        }
        // The second place picked during the wait: the user's choice, never the auto-pick of the first.
        // SPEC-INTENT-001 REQ-010: "2번" is no longer a device word, so the pick is a tap.
        final hold = Completer<void>();
        final app = await pumpFlow(
          tester,
          intake: needsPlace,
          setup: (r) => r.serverHold = hold,
        );
        await sendText(tester, placeRequest);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(find.byKey(const Key('place-call-k2')));
        await tester.pump();
        hold.complete();
        await settle(tester);
        expect(countdownText(tester), '파스타 하우스에 5초 뒤 전화할게요');
        await tapNow(tester, dialCancel);
        await wait(tester, 10);
        expect(app.calls.createRequests, isEmpty);
      },
    );

    testWidgets('guarded results keep the place list', (tester) async {
      final cases =
          <(String, IntakeResult, PlaceSearchResult, String, LocationAccess)>[
            (
              'nearby, unrelated first place',
              needs(placeQuery: '치과'),
              kakao([
                place('b1', '바른의원', '의원', '02-444-0000'),
                place('m1', '미소치과', '치과', '02-333-0000'),
              ]),
              nearRequest,
              LocationAccess.granted,
            ),
            (
              'region word does not count',
              needs(placeQuery: '강남역 치과'),
              kakao([place('p1', 'OO약국 강남역점', '약국', '02-555-0000')]),
              '강남역 치과 예약해 줘',
              LocationAccess.notDetermined,
            ),
            (
              'heuristic',
              needs(placeQuery: '강남역 파스타집', source: IntakeSource.heuristic),
              kakaoFour,
              placeRequest,
              LocationAccess.notDetermined,
            ),
            (
              'sentence rule',
              needs(),
              kakaoFour,
              placeRequest,
              LocationAccess.notDetermined,
            ),
          ];
      for (final (name, result, places, text, access) in cases) {
        // SPEC-SRV-001 REQ-014: the first two rows were lists by app rules; now the server judges them not relevant.
        final app = await pumpFlow(
          tester,
          intake: result,
          places: FakePlacesRepository(result: places)
            ..judged = PlaceRelevance.notRelevant,
          location: FakeLocationReader(state: access),
        );
        await sendText(tester, text);
        await settle(tester);
        await wait(tester, 10);
        expect(app.places.queries, hasLength(1), reason: name);
        expect(find.byKey(placesCard), findsOneWidget, reason: name);
        expect(countdown, findsNothing, reason: name);
        expect(app.calls.createRequests, isEmpty, reason: name);
      }
    });

    testWidgets('cancel and back from an auto-picked place', (tester) async {
      var app = await pumpFlow(tester, intake: needsPlace);
      await sendText(tester, placeRequest);
      await settle(tester);
      await tapNow(tester, dialCancel);
      await settle(tester);
      await wait(tester, 10);
      expect(find.text('취소했어요. 전화는 걸지 않았어요'), findsOneWidget);
      expect(currentPath(tester), '/');
      expect(app.calls.createRequests, isEmpty);
      // AC-003: no place name in what is stored after a cancel.
      final stored = chatState(tester).entries
          .map((e) => e.toJson().toString())
          .join();
      expect(stored, isNot(contains('라 파스타')));

      app = await pumpFlow(tester, intake: needsPlace);
      await sendText(tester, placeRequest);
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));
      // SPEC-CHAT-003: back on the chat tab's root leaves the app; the card stops with it.
      await tester.binding.handlePopRoute();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await settle(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await wait(tester, 10);
      expect(app.calls.createRequests, isEmpty);
      expect(app.places.queries, ['강남역 파스타집']);
    });

    testWidgets(
      'edit from an auto-picked place, then a hand pick counts down (OD-11)',
      (tester) async {
        final app = await pumpFlow(tester, intake: needsPlace);
        await sendText(tester, placeRequest);
        await settle(tester);
        await tapNow(tester, dialEdit);
        await settle(tester);
        await wait(tester, 10);
        expect(find.byKey(placesCard), findsOneWidget);
        expect(countdown, findsNothing);
        await tester.tap(find.byKey(const Key('place-call-k2')));
        await settle(tester);
        expect(countdownText(tester), '파스타 하우스에 5초 뒤 전화할게요');
        await wait(tester, 5);
        await tester.pump();
        expect(app.calls.createRequests.single.targetName, '파스타 하우스');
        expect(
          find.text('라 파스타에 전화를 시작했어요'),
          findsOneWidget,
          reason: "the created task's name",
        );
        expect(
          chatState(tester).entries
              .whereType<ChatTaskStatus>()
              .single
              .targetName,
          '라 파스타',
        );
      },
    );

    testWidgets('place selection opened directly never auto-picks', (
      tester,
    ) async {
      final app = await pumpFlow(tester, intake: needsPlace);
      await pushLocation(
        tester,
        '/places',
        extra: placeSearchStartFor(placeRequest, needsPlace),
      );
      await wait(tester, 10);
      await settle(tester);
      expect(currentPath(tester), '/places');
      expect(find.byType(PlaceSearchScreen), findsOneWidget);
      expect(app.calls.createRequests, isEmpty);
      expect(find.textContaining('초 뒤 전화할게요'), findsNothing);
    });
  });

  group('place card (M4, AC-018)', () {
    testWidgets(
      'numbered candidates, commands, uncallable ones, the full list',
      (tester) async {
        var app = await pumpFlow(
          tester,
          prefs: confirmProfile,
          intake: needsPlace,
        );
        await sendText(tester, placeRequest);
        await settle(tester);
        for (final n in [1, 2, 3, 4]) {
          expect(
            find.byKey(Key('chat-place-number-$n')),
            findsOneWidget,
            reason: '$n',
          );
        }
        expect(
          tester
              .widget<ButtonStyleButton>(find.byKey(const Key('place-call-k3')))
              .onPressed,
          isNull,
        );
        // SPEC-INTENT-001 REQ-010: ordinal words are no longer device commands (the server's card action picks on a
        // new server); here the second place is picked by its button.
        expect(find.byKey(placesCard), findsOneWidget);
        await tester.tap(find.byKey(const Key('place-call-k2')));
        await settle(tester);
        expect(
          find.byKey(confirmCard),
          findsOneWidget,
          reason: 'confirm mode opens the confirm card',
        );
        expect(
          find.descendant(
            of: find.byKey(confirmCard),
            matching: find.text('파스타 하우스'),
          ),
          findsOneWidget,
        );
        expect(app.calls.intakeCalls, [placeRequest]);

        // SPEC-CHAT-003: the conversation is a tab, so another tab and back keeps the card as it was (the old
        // "closed and drawn again: no results" case had the screen gone); still no second search.
        app = await pumpFlow(tester, prefs: confirmProfile, intake: needsPlace);
        await sendText(tester, placeRequest);
        await settle(tester);
        await closeAssistant(tester);
        await reopen(tester);
        expect(find.byKey(placesCard), findsOneWidget);
        expect(find.byKey(const Key('place-card-k1')), findsOneWidget);
        expect(app.places.queries, ['강남역 파스타집']);

        // [목록 크게 보기]: the card closes, SCR-H02 opens over the assistant.
        await tester.tap(find.byKey(const Key('chat-places-full')));
        await settle(tester);
        expect(currentPath(tester), '/places');
        expect(find.byType(PlaceSearchScreen), findsOneWidget);
        await tester.binding.handlePopRoute();
        await settle(tester);
        expect(find.byKey(placesCard), findsNothing);
        expect(find.text('장소 목록 화면에서 이어 가요'), findsOneWidget);
      },
    );
  });

  // Sync audit 1 (SPEC-CHAT-001-audit-1.md M1, F1, F2). Only fakes.
  group('sync audit 1 follow-ups', () {
    testWidgets(
      'a spoken sentence while a request is interpreted sends nothing; one create only (M1)',
      (tester) async {
        final speech = FakeSpeechRecognizer(
          sessions: [
            [const SpeechFinal('다른 곳 예약해 줘')],
          ],
        );
        final hold1 = Completer<void>();
        final hold2 = Completer<void>();
        final createHold = Completer<void>();
        final app = await pumpFlow(
          tester,
          intake: ready,
          speech: speech,
          setup: (repo) => repo.intakeHold = hold1,
        );
        await sendText(tester, request);
        // Intake 1 is waiting; a second intake would wait on hold2.
        app.calls.intakeHold = hold2;
        final micButton = tester.widget<IconButton>(find.byKey(mic));
        expect(micButton.onPressed, isNull, reason: 'mic off while waiting');
        await tester.tap(find.byKey(mic), warnIfMissed: false);
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(app.calls.intakeCalls, [request]);
        hold1.complete();
        for (var i = 0; i < 6; i++) {
          await tester.pump();
        }
        expect(countdown, findsOneWidget);
        app.calls.hold = createHold;
        await wait(tester, 5.2);
        expect(app.calls.createRequests, hasLength(1));
        expect(chatState(tester).sending, isTrue);
        hold2.complete();
        for (var i = 0; i < 6; i++) {
          await tester.pump();
        }
        expect(chatState(tester).sending, isTrue);
        createHold.complete();
        await wait(tester, 6);
        expect(app.calls.createRequests, hasLength(1));
        expect(app.calls.intakeCalls, [request]);
      },
    );

    testWidgets(
      'a sentence that finishes while a request is interpreted is refused and put back (M1)',
      (tester) async {
        // Dictation already running when a typed request goes out; its last words land mid-intake.
        final speech = FakeSpeechRecognizer(
          sessions: [
            [const SpeechFinal('다른 곳 예약해 줘')],
          ],
          gap: const Duration(seconds: 1),
        );
        final hold = Completer<void>();
        final app = await pumpFlow(
          tester,
          intake: ready,
          speech: speech,
          setup: (repo) => repo.intakeHold = hold,
        );
        // An earlier line, so the screen is the conversation with its input row.
        ProviderScope.containerOf(tester.element(find.byType(CallMateApp)))
            .read(conversationProvider.notifier)
            .say('무엇을 도와 드릴까요');
        await tester.pump();
        await tester.tap(find.byKey(mic));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(speech.isListening, isTrue);
        await tester.enterText(find.byKey(field), request);
        await tester.pump();
        await tester.tap(find.byKey(send));
        for (var i = 0; i < 6; i++) {
          await tester.pump();
        }
        expect(app.calls.intakeCalls, [request]);
        await tester.pump(const Duration(seconds: 1));
        for (var i = 0; i < 6; i++) {
          await tester.pump();
        }
        expect(app.calls.intakeCalls, [request], reason: 'no second intake');
        expect(find.text('부탁을 살펴보고 있어요. 끝나면 다시 말씀해 주세요'), findsOneWidget);
        hold.complete();
        for (var i = 0; i < 6; i++) {
          await tester.pump();
        }
        expect(input(tester).text, '다른 곳 예약해 줘');
        expect(countdown, findsOneWidget);
        await wait(tester, 10);
        expect(app.calls.createRequests, isEmpty, reason: 'input is busy');
      },
    );

    testWidgets(
      'a refused sentence does not overwrite what the user typed meanwhile (audit 2 N1)',
      (tester) async {
        final speech = FakeSpeechRecognizer(
          sessions: [
            [const SpeechFinal('다른 곳 예약해 줘')],
          ],
          gap: const Duration(seconds: 1),
        );
        final hold = Completer<void>();
        final app = await pumpFlow(
          tester,
          intake: ready,
          speech: speech,
          setup: (repo) => repo.intakeHold = hold,
        );
        ProviderScope.containerOf(tester.element(find.byType(CallMateApp)))
            .read(conversationProvider.notifier)
            .say('무엇을 도와 드릴까요');
        await tester.pump();
        await tester.tap(find.byKey(mic));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.enterText(find.byKey(field), request);
        await tester.pump();
        await tester.tap(find.byKey(send));
        for (var i = 0; i < 6; i++) {
          await tester.pump();
        }
        expect(app.calls.intakeCalls, [request]);
        // The user starts typing the next thing while the first request is interpreted.
        await tester.enterText(find.byKey(field), '내일 2시');
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        for (var i = 0; i < 6; i++) {
          await tester.pump();
        }
        expect(find.text('부탁을 살펴보고 있어요. 끝나면 다시 말씀해 주세요'), findsOneWidget);
        expect(input(tester).text, '내일 2시');
        hold.complete();
        await wait(tester, 10);
      },
    );

    testWidgets('show() refuses while a card is sending (M1)', (tester) async {
      final host = await pumpCard(tester);
      final createHold = Completer<void>();
      host.calls.hold = createHold;
      await tapNow(tester, dialNow);
      expect(host.state.sending, isTrue);
      final before = host.state.pending!.id;
      final id = host.conversation.show(
        (id, at) => ConfirmPrompt(id: id, createdAt: at, draft: readyDraft),
      );
      expect(id, isNull);
      expect(host.state.pending!.id, before);
      expect(host.state.sending, isTrue);
      createHold.complete();
      await wait(tester, 6);
      expect(host.calls.createRequests, hasLength(1));
    });

    testWidgets('show() over a waiting card records that it moved on (F2)', (
      tester,
    ) async {
      final host = await pumpCard(tester);
      await wait(tester, 1);
      final id = host.conversation.show(
        (id, at) => ConfirmPrompt(id: id, createdAt: at, draft: readyDraft),
      );
      await tester.pump();
      expect(id, isNotNull);
      expect(host.state.pending, isA<ConfirmPrompt>());
      expect(host.state.entries.whereType<Summary>().map((s) => s.template), [
        SummaryKind.movedOn,
      ]);
      await wait(tester, 10);
      expect(host.calls.createRequests, isEmpty);
    });

    testWidgets(
      'leaving the app while a "걸어" notice is up starts the card paused (F1)',
      (tester) async {
        final app = await pumpFlow(
          tester,
          prefs: const {
            'requesterName': '김민수',
            'androidSpeechServiceNoticeAcknowledged': true,
            'callStartMode': 'auto',
          },
          intake: ready,
        );
        await sendText(tester, request);
        await settle(tester);
        expect(find.text('전화하기 전에 알려 드려요'), findsOneWidget);
        await tester.binding.handlePopRoute(); // closes the notice: paused
        await settle(tester);
        expect(statusText(tester), paused);
        await sendText(tester, '걸어');
        await settle(tester);
        expect(find.text('전화하기 전에 알려 드려요'), findsOneWidget);
        // Through hidden and inactive both ways: earlier tests leave a known lifecycle state behind.
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pump();
        for (final state in [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pump();
        await tester.tap(find.text('확인했어요').last);
        for (var i = 0; i < 4; i++) {
          await tester.pump();
        }
        await wait(tester, 10);
        expect(app.calls.createRequests, isEmpty);
        expect(statusText(tester), paused);
        expect(settingsValue(tester).trustNoticeAcknowledged, isTrue);
        await tapNow(tester, dialNow);
        expect(app.calls.createRequests, hasLength(1));
      },
    );
  });
}
