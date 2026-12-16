// SPEC-CHAT-005: the conversation's new frame — the top bar, the pill input bar, the call button, the [+] sheet,
// groups and times, the typing dots, menus without ⋮, smart scrolling and the jump button (AC-001 .. AC-010),
// and the layout checks at three screen sizes (AC-021, AC-022). Only fakes.
import 'dart:async';

import 'package:callmate/features/connections/calendar/calendar_port.dart'
    show DeviceCalendarPort;
import 'package:callmate/shell/tab_scaffold.dart'
    show tabPillGap, tabPillHeight;
import 'package:callmate/app.dart';
import 'package:callmate/core/chat/attachment_files.dart';
import 'package:callmate/core/chat/conversation_store.dart';
import 'package:callmate/features/assistant/attachments/attachment_picker.dart';
import 'package:callmate/core/clock.dart';
import 'package:callmate/core/config/app_settings.dart';
import 'package:callmate/features/assistant/conversation.dart';
import 'package:callmate/features/assistant/speech/speech_recognizer.dart';
import 'package:callmate/features/calls/data/calls_repository.dart';
import 'package:callmate/shell/navigation.dart';
import 'package:callmate/shell/place_search.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat_attachment_test.dart' show FakeAttachmentPicker, picked;
import 'support/fake_connections.dart';
import 'support/fake_location_reader.dart';
import 'support/fake_speech_recognizer.dart';
import 'support/shell_support.dart';

const field = Key('home-intake-field');
const send = Key('home-intake-send');
const callButton = Key('chat-call');
const plus = Key('chat-plus');
// SPEC-CHAT-003: the bar's leading place holds the practice pill (no close button).
const close = Key('chat-topbar-leading');
const close_ = close;
const menu = Key('chat-menu');
const orbKey = Key('assistant-orb');
const nameKey = Key('chat-topbar-name');
const chipKey = Key('assistant-status-chip');

const named = <String, Object>{
  'requesterName': '김민수',
  'trustNoticeAcknowledged': true,
  'androidSpeechServiceNoticeAcknowledged': true,
  'callStartMode': 'confirm',
};

IntakeResult readyIntake({String goal = '금요일 7시 2명 예약'}) =>
    IntakeResult.fromJson({
      'draft': {
        'targetName': '라 파스타',
        'phoneNumber': '+8221234567',
        'goal': goal,
        'conditions': <String>[],
        'language': 'ko',
      },
      'missing': <String>[],
      'phoneSource': 'history',
      'source': 'llm',
    });

class DesignApp {
  DesignApp(this.calls, this.store, this.preferences, this.location);
  final CountingCallsRepository calls;
  final MemoryConversationStore store;
  final SharedPreferences preferences;
  final FakeLocationReader location;

  late WidgetTester _tester;
  ProviderContainer get container =>
      ProviderScope.containerOf(_tester.element(find.byType(CallMateApp)));
  ConversationController get chat =>
      container.read(conversationProvider.notifier);
}

var _ids = 0;

/// Seeded entries [minutesAgo] before [shellNow] (Seoul 12:00).
DateTime ago(double minutes) =>
    shellNow.subtract(Duration(seconds: (minutes * 60).round()));
UserSaid userLine(String text, double minutesAgo) => UserSaid(
  id: 's-${_ids++}',
  createdAt: ago(minutesAgo),
  text: text,
  spoken: false,
);
AssistantSaid botLine(String text, double minutesAgo) =>
    AssistantSaid(id: 's-${_ids++}', createdAt: ago(minutesAgo), text: text);

/// 30 assistant lines, one a minute apart (longer than any test screen).
List<StoredChatEntry> longHistory([int n = 30]) => [
  for (var i = n; i > 0; i--) botLine('예전 말 $i번째 줄입니다', i + 5.0),
];

// @MX:NOTE: [AUTO] The SPEC-CHAT-005 tests share this pump; chat_task_card_test and chat_attachment_test import it.
/// The whole app with fakes, opened on the assistant in text mode.
Future<DesignApp> pumpDesign(
  WidgetTester tester, {
  Map<String, Object> prefs = named,
  IntakeResult? intake,
  List<CallTask> tasks = const [],
  List<StoredChatEntry> seed = const [],
  Size size = const Size(390, 844),
  double textScale = 1,
  bool highContrast = false,
  bool reduceMotion = false,
  DateTime Function()? clock,
  void Function(CountingCallsRepository calls)? setup,
  MemoryConversationStore? store,
  List<Override> overrides = const [],
  bool open = true,
  // SPEC-CHAT-003: the follow-up chip tests bring their own device calendar.
  DeviceCalendarPort? device,
}) async {
  await tester.pumpWidget(const SizedBox());
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(
        highContrast: highContrast,
        disableAnimations: reduceMotion,
      );
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  SharedPreferences.setMockInitialValues(prefs);
  final preferences = await SharedPreferences.getInstance();
  final calls = CountingCallsRepository(tasks)
    ..intakeResult = intake
    ..nextCreated = shellTask('task-9', '라 파스타', status: 'planning');
  setup?.call(calls);
  final memory = store ?? MemoryConversationStore();
  for (final entry in seed) {
    memory.add(entry);
  }
  final location = FakeLocationReader();
  await tester.pumpWidget(
    ProviderScope(
      retry: (retryCount, error) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        callsRepositoryProvider.overrideWithValue(calls),
        locationReaderProvider.overrideWithValue(location),
        clockProvider.overrideWithValue(clock ?? () => shellNow),
        speechRecognizerProvider.overrideWithValue(FakeSpeechRecognizer()),
        conversationStoreProvider.overrideWithValue(memory),
        ...connectionFakes(device: device),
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
  return DesignApp(calls, memory, preferences, location).._tester = tester;
}

Future<void> sendText(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(field), text);
  await tester.pump();
  await tester.tap(find.byKey(send));
  await settle(tester);
}

ScrollPosition historyPosition(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable).first).position;

/// Moves [finder] to the middle of the history (out from under the top bar) before a long press.
Future<void> longPressInHistory(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pump();
  await tester.longPress(finder);
  await settle(tester);
}

/// What the app wrote to the clipboard (mocked platform channel).
List<String> mockClipboard(WidgetTester tester) {
  final written = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        written.add((call.arguments as Map)['text'] as String);
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return written;
}

Finder get confirmCard => find.byKey(const Key('chat-confirm'));

TextField goalField(WidgetTester tester) =>
    tester.widget<TextField>(find.byKey(const Key('plan-goal-field')));

void main() {
  group('the top bar (AC-001)', () {
    testWidgets('close, orb and menu live in one bar over the history', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpDesign(tester, seed: longHistory());
      for (final key in [close, orbKey, menu]) {
        expect(find.byKey(key), findsOneWidget, reason: '$key');
        expect(tester.getRect(find.byKey(key)).top, lessThan(120));
      }
      expect(find.text('AI 비서'), findsNothing);
      expect(find.byKey(nameKey), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(nameKey), matching: find.text('콜비')),
        findsOneWidget,
      );
      expect(find.byKey(chipKey), findsNothing);
      final bar = tester.getRect(find.byType(KolbiChatTopBar));
      expect(bar.top, 0);
      expect(bar.height, 56);
      expect(tester.getSize(find.byKey(nameKey)).height, 32);
      final orb = tester.getCenter(find.byKey(orbKey)).dy;
      expect(
        (orb - tester.getCenter(find.byKey(nameKey)).dy).abs(),
        lessThan(4),
      );
      expect(
        tester
            .widget<Icon>(
              find.descendant(
                of: find.byKey(menu),
                matching: find.byType(Icon),
              ),
            )
            .icon,
        Icons.more_horiz,
      );
      // (4) the bar floats over the list: lines can scroll under it.
      final list = tester.getRect(find.byType(Scrollable).first);
      expect(list.top, lessThan(bar.bottom));
      // (6) blur unless high contrast.
      expect(
        find.descendant(
          of: find.byType(KolbiChatTopBar),
          matching: find.byType(BackdropFilter),
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('the pill shows the status while intake works', (tester) async {
      final hold = Completer<void>();
      await pumpDesign(
        tester,
        seed: longHistory(3),
        intake: readyIntake(),
        setup: (c) => c.intakeHold = hold,
      );
      await tester.enterText(find.byKey(field), '라 파스타 예약해 줘');
      await tester.pump();
      await tester.tap(find.byKey(send));
      await tester.pump();
      expect(find.byKey(chipKey), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(chipKey),
          matching: find.text('처리하고 있어요'),
        ),
        findsOneWidget,
      );
      expect(tester.getSize(find.byKey(chipKey)).height, 32);
      expect(find.byKey(nameKey), findsNothing);
      hold.complete();
      await settle(tester);
      expect(find.byKey(chipKey), findsNothing);
      expect(find.byKey(nameKey), findsOneWidget);
    });

    testWidgets('the menu holds settings and clear-all; settings opens', (
      tester,
    ) async {
      await pumpDesign(tester, seed: longHistory(3));
      await tester.tap(find.byKey(menu));
      await settle(tester);
      expect(find.text('비서 설정'), findsOneWidget);
      expect(find.text('대화 모두 지우기'), findsOneWidget);
      await tester.tap(find.byKey(const Key('chat-open-settings')));
      await settle(tester);
      expect(appRouter(tester).state.uri.path, contains('settings'));
    });

    testWidgets('high contrast: no blur', (tester) async {
      await pumpDesign(tester, seed: longHistory(3), highContrast: true);
      expect(
        find.descendant(
          of: find.byType(KolbiChatTopBar),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
    });

    testWidgets('the first screen keeps its app bar', (tester) async {
      await pumpDesign(tester);
      // SPEC-CHAT-003: the chat tab's title is "콜비" (no close button).
      expect(find.text('콜비'), findsOneWidget);
      expect(find.byType(KolbiChatTopBar), findsNothing);
    });

    testWidgets('text x2: bar 56, pill 32, its text at most 1.3', (
      tester,
    ) async {
      await pumpDesign(
        tester,
        seed: longHistory(3),
        size: const Size(360, 640),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(KolbiChatTopBar)).height, 56);
      expect(tester.getSize(find.byKey(nameKey)).height, 32);
      final text = find.descendant(
        of: find.byKey(nameKey),
        matching: find.text('콜비'),
      );
      expect(
        MediaQuery.textScalerOf(tester.element(text)).scale(15) / 15,
        lessThanOrEqualTo(1.3),
      );
    });

    testWidgets(
      'taps and drags in the middle reach the history; a long press there opens nothing',
      (tester) async {
        await pumpDesign(tester, seed: longHistory());
        final position = historyPosition(tester);
        final start = position.pixels;
        expect(start, greaterThan(0));
        final middle = tester.getCenter(find.byType(KolbiChatTopBar));
        final path = tester.hitTestOnBinding(middle).path.map((e) => e.target);
        expect(
          path,
          contains(tester.renderObject(find.byType(Scrollable).first)),
        );
        expect(path, isNot(contains(tester.renderObject(find.byKey(orbKey)))));
        expect(path, isNot(contains(tester.renderObject(find.byKey(nameKey)))));
        await tester.dragFrom(middle, const Offset(0, 150));
        await tester.pump();
        expect(position.pixels, lessThan(start), reason: 'the drag scrolled');
        await tester.longPressAt(middle);
        await settle(tester);
        expect(find.byKey(const Key('chat-entry-delete')), findsNothing);
        await tester.tap(find.byKey(tabTasks).hitTestable());
        await settle(tester);
        expect(find.byType(KolbiChatTopBar), findsNothing);
      },
    );
  });

  group('the input bar and the call button (AC-002, AC-003)', () {
    testWidgets('plus, field, mic and call in one row; call turns to send', (
      tester,
    ) async {
      await pumpDesign(tester, seed: longHistory(3));
      for (final key in [
        plus,
        const Key('assistant-intake-field'),
        const Key('chat-mic'),
        callButton,
      ]) {
        expect(find.byKey(key), findsOneWidget, reason: '$key');
      }
      final row = tester.getCenter(find.byKey(callButton)).dy;
      expect((tester.getCenter(find.byKey(plus)).dy - row).abs(), lessThan(4));
      expect(find.byKey(send), findsNothing);
      expect(find.text('콜비에게 부탁하기'), findsOneWidget);
      expect(
        tester.widget<IconButton>(find.byKey(callButton)).tooltip,
        '전화 부탁하기',
      );
      await tester.enterText(find.byKey(field), '가');
      await tester.pump();
      expect(find.byKey(callButton), findsNothing);
      expect(tester.widget<IconButton>(find.byKey(send)).onPressed, isNull);
      await tester.enterText(find.byKey(field), '가나');
      await tester.pump();
      expect(tester.widget<IconButton>(find.byKey(send)).onPressed, isNotNull);
      expect(tester.widget<IconButton>(find.byKey(send)).tooltip, '보내기');
      // (5) no orb/chip row above the input.
      expect(
        find.descendant(
          of: find.byKey(const Key('chat-input')),
          matching: find.byKey(orbKey),
        ),
        findsNothing,
      );
    });

    testWidgets(
      'the call button opens an empty confirm card and nothing else',
      (tester) async {
        final app = await pumpDesign(tester, seed: longHistory(3));
        final before = app.store.entries.length;
        await tester.tap(find.byKey(callButton));
        await settle(tester);
        expect(confirmCard, findsOneWidget);
        expect(goalField(tester).controller!.text, isEmpty);
        expect(
          tester
              .widget<FilledButton>(find.byKey(const Key('chat-confirm-start')))
              .onPressed,
          isNull,
        );
        expect(app.calls.createRequests, isEmpty);
        expect(app.calls.intakeCalls, isEmpty);
        expect(app.store.entries.whereType<UserSaid>(), isEmpty);
        expect(app.store.entries.length, before);
      },
    );

    testWidgets('filling the three fields starts exactly one call', (
      tester,
    ) async {
      final app = await pumpDesign(
        tester,
        seed: longHistory(3),
        size: const Size(390, 1200),
      );
      await tester.tap(find.byKey(callButton));
      await settle(tester);
      for (final (key, text) in [
        ('plan-target-field', '라 파스타'),
        ('plan-phone-field', '02-123-4567'),
        ('plan-goal-field', '금요일 7시 2명 예약'),
      ]) {
        expect(find.byKey(Key(key)), findsOneWidget, reason: key);
        await tester.enterText(find.byKey(Key(key)), text);
        await tester.pump();
      }
      await tester.tap(find.byKey(const Key('chat-confirm-start')));
      await settle(tester);
      expect(app.calls.createRequests, hasLength(1));
    });

    testWidgets('while another card sends, the call button only says so', (
      tester,
    ) async {
      final hold = Completer<void>();
      final app = await pumpDesign(
        tester,
        intake: readyIntake(),
        setup: (c) => c.hold = hold,
      );
      await sendText(tester, '라 파스타 예약해 줘');
      await tester.tap(find.byKey(const Key('chat-confirm-start')));
      await tester.pump();
      await tester.tap(find.byKey(callButton));
      await settle(tester);
      expect(find.text('지금은 다른 전화를 거는 중이에요'), findsOneWidget);
      expect(app.calls.createRequests, hasLength(1));
      hold.complete();
      await settle(tester);
    });

    testWidgets(
      'a counting countdown moves on when the call button opens a card',
      (tester) async {
        final app = await pumpDesign(tester, seed: longHistory(3));
        app.chat.show(
          (id, at) => CountdownPrompt(
            id: id,
            createdAt: at,
            start: AutoDialStart(
              draft: readyIntake().draft,
              origin: AutoDialOrigin.intake,
            ),
          ),
        );
        await tester.pump();
        await tester.tap(find.byKey(callButton));
        await settle(tester);
        expect(find.text('앞의 부탁은 걸지 않고 새 부탁으로 넘어갔어요'), findsOneWidget);
        expect(confirmCard, findsOneWidget);
        expect(app.calls.createRequests, isEmpty);
      },
    );
  });

  group('the [+] sheet (AC-004)', () {
    testWidgets('four items, no examples or reminders', (tester) async {
      await pumpDesign(tester, seed: longHistory(3));
      await tester.tap(find.byKey(plus));
      await settle(tester);
      final sheet = find.byKey(const Key('chat-plus-sheet'));
      expect(sheet, findsOneWidget);
      // The camera row needs the picker port (M5, chat_attachment_test).
      final keys = [
        'chat-attach-media',
        'chat-attach-file',
        'chat-attach-connections',
      ];
      final tops = [
        for (final k in keys) tester.getRect(find.byKey(Key(k))).top,
      ];
      expect([...tops]..sort(), tops);
      expect(find.byKey(const Key('chat-plus-examples')), findsNothing);
      expect(find.byKey(const Key('chat-plus-routine')), findsNothing);
      expect(find.text('부탁 예시'), findsNothing);
      expect(find.text('반복 알림 만들기'), findsNothing);
    });

    testWidgets('opening it pauses a counting countdown', (tester) async {
      final app = await pumpDesign(tester, seed: longHistory(3));
      app.chat.show(
        (id, at) => CountdownPrompt(
          id: id,
          createdAt: at,
          start: AutoDialStart(
            draft: readyIntake().draft,
            origin: AutoDialOrigin.intake,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.byKey(plus));
      await settle(tester);
      expect(find.textContaining('잠시 멈췄어요'), findsOneWidget);
      expect(app.calls.createRequests, isEmpty);
    });

    testWidgets('the first screen keeps its example chips', (tester) async {
      final app = await pumpDesign(tester, open: false);
      openAssistant(appRouter(tester));
      await settle(tester);
      final chip = find.byType(ActionChip).first;
      expect(chip, findsOneWidget);
      await tester.tap(chip);
      await settle(tester);
      expect(app.calls.intakeCalls, isEmpty);
    });
  });

  group('bubbles, groups and times (AC-005, AC-006)', () {
    testWidgets(
      'one time under a 40-second pair, two for 61 seconds, a divider for an hour',
      (tester) async {
        await pumpDesign(
          tester,
          size: const Size(390, 1400),
          seed: [
            botLine('아침 인사', 120),
            userLine('첫째 말', 10),
            userLine('둘째 말', 10 - 40 / 60),
            userLine('셋째 말', 5),
            userLine('넷째 말', 5 - 61 / 60),
          ],
        );
        // The divider before 11:50 and the time under the 40-second pair.
        expect(find.text('오전 11:50'), findsNWidgets(2));
        expect(find.text('오전 11:55'), findsOneWidget);
        expect(find.text('오전 11:56'), findsOneWidget);
        // The divider before 11:50 (two hours after 10:00).
        expect(find.byKey(const Key('chat-time-오전 11:50')), findsOneWidget);
      },
    );

    testWidgets('dark user bubble: periwinkle and midnight, contrast passes', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpDesign(tester, seed: [userLine('라 파스타 예약해 줘', 1)]);
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(KolbiChatBubble),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      expect((box.decoration as BoxDecoration).color, const Color(0xFFA6ACFF));
      expect(
        tester.widget<Text>(find.text('라 파스타 예약해 줘')).style?.color,
        const Color(0xFF171B2E),
      );
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });

    testWidgets('a long assistant line stays within 560 at 1456 wide', (
      tester,
    ) async {
      await pumpDesign(
        tester,
        size: const Size(1456, 839),
        seed: [botLine('아주 긴 말 ' * 80, 1)],
      );
      final bubble = find
          .descendant(
            of: find.byType(KolbiChatBubble),
            matching: find.byType(DecoratedBox),
          )
          .first;
      expect(tester.getSize(bubble).width, lessThanOrEqualTo(560));
    });

    testWidgets('the started summary is an assistant bubble above its card', (
      tester,
    ) async {
      final app = await pumpDesign(
        tester,
        intake: readyIntake(),
        size: const Size(390, 1200),
      );
      await sendText(tester, '라 파스타 예약해 줘');
      await tester.tap(find.byKey(const Key('chat-confirm-start')));
      await settle(tester);
      final summary = find.text('라 파스타에 전화를 시작했어요');
      expect(summary, findsOneWidget);
      expect(
        find.ancestor(of: summary, matching: find.byType(KolbiChatBubble)),
        findsOneWidget,
      );
      expect(
        tester.getRect(summary).bottom,
        lessThan(tester.getRect(find.byKey(const Key('chat-task-task-9'))).top),
      );
      final kinds = [for (final e in app.store.entries) e.kind];
      expect(
        kinds.indexOf('taskStatus'),
        lessThan(kinds.lastIndexOf('summary')),
      );
    });
  });

  group('the typing dots (AC-007)', () {
    testWidgets('named dots, no spinner, gone after intake', (tester) async {
      final handle = tester.ensureSemantics();
      final hold = Completer<void>();
      await pumpDesign(
        tester,
        seed: longHistory(3),
        intake: readyIntake(),
        setup: (c) => c.intakeHold = hold,
        reduceMotion: true,
      );
      await tester.enterText(find.byKey(field), '라 파스타 예약해 줘');
      await tester.pump();
      await tester.tap(find.byKey(send));
      await tester.pump();
      final typing = find.byKey(const Key('chat-typing'));
      expect(typing, findsOneWidget);
      expect(find.bySemanticsLabel('부탁을 살펴보고 있어요'), findsOneWidget);
      expect(
        find.descendant(
          of: typing,
          matching: find.byType(CircularProgressIndicator),
        ),
        findsNothing,
      );
      Rect dot() => tester.getRect(
        find.descendant(of: typing, matching: find.byType(DecoratedBox)).last,
      );
      final before = dot();
      await tester.pump(const Duration(milliseconds: 600));
      expect(dot(), before);
      hold.complete();
      await settle(tester);
      expect(typing, findsNothing);
      handle.dispose();
    });
  });

  group('menus without ⋮ (AC-008)', () {
    List<StoredChatEntry> seed() => [
      botLine('라 파스타는 7시에 2명 가능해요', 3),
      Summary(id: 'sum-1', createdAt: ago(2), kind: SummaryKind.cancelled),
      ChatTaskStatus(
        id: 'card-1',
        createdAt: ago(1),
        taskId: 'task-1',
        targetName: '라 파스타',
      ),
      userLine('둘째 말', 0.5),
    ];

    testWidgets('no ⋮ or ⋯ in the history; the bar menu is ⋯', (tester) async {
      await pumpDesign(
        tester,
        seed: seed(),
        tasks: [shellTask('task-1', '라 파스타', status: 'completed')],
      );
      final history = find.byType(Scrollable).first;
      expect(
        find.descendant(of: history, matching: find.byIcon(Icons.more_vert)),
        findsNothing,
      );
      expect(
        find.descendant(of: history, matching: find.byIcon(Icons.more_horiz)),
        findsNothing,
      );
      expect(find.byKey(const Key('chat-entry-menu-s-0')), findsNothing);
      expect(find.byIcon(Icons.more_horiz), findsOneWidget);
    });

    testWidgets('long press: copy and delete; copy writes the clipboard', (
      tester,
    ) async {
      final written = mockClipboard(tester);
      final app = await pumpDesign(
        tester,
        seed: seed(),
        tasks: [shellTask('task-1', '라 파스타', status: 'completed')],
      );
      final line = find.text('라 파스타는 7시에 2명 가능해요');
      await longPressInHistory(tester, line);
      expect(find.byKey(const Key('chat-entry-copy')), findsOneWidget);
      expect(find.byKey(const Key('chat-entry-delete')), findsOneWidget);
      await tester.tap(find.byKey(const Key('chat-entry-copy')));
      await settle(tester);
      expect(written, ['라 파스타는 7시에 2명 가능해요']);
      expect(find.text('복사했어요'), findsOneWidget);
      await longPressInHistory(tester, line);
      await tester.tap(find.byKey(const Key('chat-entry-delete')));
      await settle(tester);
      expect(line, findsNothing);
      expect(app.store.entries.length, 3);
    });

    testWidgets(
      'the task card offers delete only; the day header its own menu',
      (tester) async {
        await pumpDesign(
          tester,
          seed: seed(),
          tasks: [shellTask('task-1', '라 파스타', status: 'completed')],
        );
        await longPressInHistory(
          tester,
          find.byKey(const Key('chat-task-task-1')),
        );
        expect(find.byKey(const Key('chat-entry-copy')), findsNothing);
        expect(find.byKey(const Key('chat-entry-delete')), findsOneWidget);
        await tester.tapAt(const Offset(10, 10));
        await settle(tester);
        await longPressInHistory(
          tester,
          find.byKey(const Key('chat-day-2026-11-26')),
        );
        expect(find.byKey(const Key('chat-day-delete')), findsOneWidget);
      },
    );

    testWidgets('the blank part of a short line\'s row opens the menu too', (
      tester,
    ) async {
      await pumpDesign(
        tester,
        seed: seed(),
        tasks: [shellTask('task-1', '라 파스타', status: 'completed')],
      );
      final user = find.ancestor(
        of: find.text('둘째 말'),
        matching: find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('chat-entry-'),
        ),
      );
      await tester.ensureVisible(user);
      await Scrollable.ensureVisible(tester.element(user), alignment: 0.5);
      await tester.pump();
      final rect = tester.getRect(user);
      await tester.longPressAt(Offset(rect.left + 24, rect.center.dy));
      await settle(tester);
      expect(find.byKey(const Key('chat-entry-delete')), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await settle(tester);
      await tester.longPressAt(rect.center);
      await settle(tester);
      expect(find.byKey(const Key('chat-entry-delete')), findsOneWidget);
    });

    testWidgets('a mouse over an entry shows its ⋯ button', (tester) async {
      await pumpDesign(tester, seed: [botLine('마우스로 볼 말', 1)]);
      final entry = find.ancestor(
        of: find.text('마우스로 볼 말'),
        matching: find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('chat-entry-'),
        ),
      );
      final id = ((tester.widget(entry).key! as ValueKey<String>).value)
          .substring('chat-entry-'.length);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(entry));
      await tester.pump();
      final button = find.byKey(Key('chat-entry-menu-$id'));
      expect(button, findsOneWidget);
      await tester.tap(button);
      await settle(tester);
      expect(find.byKey(const Key('chat-entry-delete')), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await settle(tester);
      await mouse.moveTo(const Offset(5, 400));
      await tester.pump();
      expect(button, findsNothing);
    });

    // Sync audit 1 S2 (REQ-008): keyboard users without a screen reader reach the same ⋯ button with Tab.
    testWidgets('Tab onto an entry or a day header shows its ⋯ button', (
      tester,
    ) async {
      await pumpDesign(tester, seed: [botLine('키보드로 볼 말', 1)]);
      final entry = find.ancestor(
        of: find.text('키보드로 볼 말'),
        matching: find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('chat-entry-'),
        ),
      );
      final id = ((tester.widget(entry).key! as ValueKey<String>).value)
          .substring('chat-entry-'.length);
      final button = find.byKey(Key('chat-entry-menu-$id'));
      final dayButton = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('chat-day-menu-'),
      );
      expect(button, findsNothing);
      expect(dayButton, findsNothing);
      var sawDay = false;
      for (var i = 0; i < 40 && button.evaluate().isEmpty; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        if (dayButton.evaluate().isNotEmpty) sawDay = true;
      }
      expect(sawDay, isTrue);
      expect(button, findsOneWidget);
      // The next Tab lands on the button itself; Enter opens the menu.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(button, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      expect(find.byKey(const Key('chat-entry-delete')), findsOneWidget);
    });

    testWidgets('screen reader actions: 복사, 이 메시지 지우기, 이 날짜 지우기', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpDesign(tester, seed: [botLine('읽어 줄 말', 1)]);
      final node = tester.getSemantics(find.text('읽어 줄 말'));
      SemanticsNode? withActions = node;
      final labels = <String>{};
      while (withActions != null) {
        final data = withActions.getSemanticsData();
        for (final action in data.customSemanticsActionIds ?? const <int>[]) {
          final custom = CustomSemanticsAction.getAction(action);
          if (custom?.label case final l?) labels.add(l);
        }
        withActions = withActions.parent;
      }
      expect(labels, containsAll(['복사', '이 메시지 지우기']));
      final day = tester.getSemantics(
        find.byKey(const Key('chat-day-2026-11-26')),
      );
      final dayLabels = {
        for (final id
            in day.getSemanticsData().customSemanticsActionIds ?? const <int>[])
          CustomSemanticsAction.getAction(id)?.label,
      };
      expect(dayLabels, contains('이 날짜 지우기'));
      handle.dispose();
    });
  });

  group('smart scroll and the jump button (AC-009, AC-010)', () {
    const size = Size(400, 700);

    testWidgets(
      'at the bottom new lines follow; scrolled up they wait with a count',
      (tester) async {
        final app = await pumpDesign(tester, seed: longHistory(), size: size);
        final position = historyPosition(tester);
        expect(position.pixels, position.maxScrollExtent);
        app.chat.say('새 답 하나');
        await settle(tester);
        expect(position.pixels, position.maxScrollExtent);
        expect(find.byKey(const Key('chat-jump')), findsNothing);

        position.jumpTo(0);
        await tester.pump();
        await tester.pump();
        app.chat.say('새 답 둘');
        app.chat.say('새 답 셋');
        await settle(tester);
        expect(position.pixels, 0);
        final jump = find.byKey(const Key('chat-jump'));
        expect(jump, findsOneWidget);
        expect(find.text('새 메시지 2'), findsOneWidget);
        expect(find.bySemanticsLabel('새 메시지 2개 보기'), findsOneWidget);
        final input = tester.getRect(find.byKey(const Key('chat-input')));
        expect(tester.getRect(jump).bottom, lessThanOrEqualTo(input.top));
        await tester.tap(jump);
        await settle(tester);
        expect(position.pixels, position.maxScrollExtent);
        expect(jump, findsNothing);
      },
    );

    testWidgets('sending from up the history goes to the bottom', (
      tester,
    ) async {
      await pumpDesign(
        tester,
        seed: longHistory(),
        size: size,
        intake: readyIntake(),
      );
      final position = historyPosition(tester);
      position.jumpTo(0);
      await tester.pump();
      await sendText(tester, '라 파스타 예약해 줘');
      await settle(tester);
      expect(position.pixels, position.maxScrollExtent);
    });

    testWidgets('half a screen up without new lines shows the chevron', (
      tester,
    ) async {
      await pumpDesign(tester, seed: longHistory(), size: size);
      final position = historyPosition(tester);
      position.jumpTo(position.maxScrollExtent - 600);
      await tester.pump();
      await tester.pump();
      expect(find.bySemanticsLabel('맨 아래로'), findsOneWidget);
      position.jumpTo(position.maxScrollExtent);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('chat-jump')), findsNothing);
    });
  });

  group('layout at three sizes (AC-021, AC-022)', () {
    /// design.md §2: a live chat task with an approval, an ended task with a long result, an attachment
    /// bubble (two pictures, one file) and three picked attachments in the preview.
    Future<DesignApp> full(
      WidgetTester tester, {
      required Size size,
      double textScale = 1,
      bool highContrast = false,
      bool preview = true,
    }) async {
      final files = MemoryAttachmentFileStore();
      final picker = FakeAttachmentPicker();
      final store = MemoryConversationStore();
      final app = await pumpDesign(
        tester,
        size: size,
        textScale: textScale,
        highContrast: highContrast,
        store: store,
        seed: [
          botLine('라 파스타에 예약 전화를 걸까요? 금요일 7시 2명으로 부탁할게요.', 8),
          ChatTaskStatus(
            id: 'e-done',
            createdAt: ago(7),
            taskId: 'task-2',
            targetName: '파스타 하우스',
          ),
          UserAttachment(
            id: 'att-1',
            createdAt: ago(6),
            items: const [
              ChatAttachment(
                kind: AttachmentKind.image,
                name: 'IMG_1.jpg',
                size: 1200000,
                mime: 'image/jpeg',
                file: 'att-1-0.jpg',
              ),
              ChatAttachment(
                kind: AttachmentKind.image,
                name: 'IMG_2.jpg',
                size: 1200000,
                mime: 'image/jpeg',
                file: 'att-1-1.jpg',
              ),
              ChatAttachment(
                kind: AttachmentKind.file,
                name: '견적서.pdf',
                size: 3400000,
                mime: 'application/pdf',
                file: 'att-1-2.pdf',
              ),
            ],
          ),
          ChatTaskStatus(
            id: 'e-live',
            createdAt: ago(5),
            taskId: 'task-1',
            targetName: '라 파스타',
          ),
        ],
        tasks: [
          CallTask.fromJson({
            ...shellTaskJson(
              'task-2',
              '파스타 하우스',
              status: 'completed',
              outcome: successOutcome('금요일 7시 2명으로 예약했어요. ' * 12),
            ),
          }),
          CallTask.fromJson({
            ...shellTaskJson(
              'task-1',
              '라 파스타',
              approvals: [pendingApproval(seconds: 300)],
            ),
          }),
        ],
        overrides: [
          attachmentPickerProvider.overrideWithValue(picker),
          attachmentFileStoreProvider.overrideWithValue(files),
        ],
      );
      if (preview) {
        picker.media = AttachmentPicked([
          picked('A.jpg', 1000),
          picked('B.jpg', 1000),
        ]);
        picker.files = AttachmentPicked([
          picked(
            '견적서.pdf',
            3400000,
            kind: AttachmentKind.file,
            mime: 'application/pdf',
          ),
        ]);
        for (final item in ['chat-attach-media', 'chat-attach-file']) {
          await tester.tap(find.byKey(plus));
          await settle(tester);
          await tester.tap(find.byKey(Key(item)));
          await settle(tester);
        }
      }
      return app;
    }

    Future<void> guidelines(WidgetTester tester, String reason) async {
      for (final g in [
        androidTapTargetGuideline,
        iOSTapTargetGuideline,
        labeledTapTargetGuideline,
        textContrastGuideline,
      ]) {
        await expectLater(
          tester,
          meetsGuideline(g),
          reason: '$reason ${g.description}',
        );
      }
    }

    for (final (size, scale) in [
      (const Size(1456, 839), 1.0),
      (const Size(390, 844), 1.0),
      (const Size(360, 640), 2.0),
    ]) {
      testWidgets(
        '$size x$scale: no overflow, guidelines, the slot sits on the input',
        (tester) async {
          final handle = tester.ensureSemantics();
          for (final contrast in [false, true]) {
            await full(
              tester,
              size: size,
              textScale: scale,
              highContrast: contrast,
            );
            expect(tester.takeException(), isNull);
            await guidelines(tester, '$size x$scale contrast=$contrast');
          }
          // SPEC-CHAT-003 REQ-001 (c): the input ends where the floating tab pill's space begins, and the 85%
          // share is measured against the height above it.
          final room = size.height - tabPillHeight - tabPillGap;
          final input = tester.getRect(find.byKey(const Key('chat-input')));
          expect(input.bottom, closeTo(room, 1));
          expect(
            input.bottom,
            lessThanOrEqualTo(
              tester.getRect(find.byKey(const Key('tab-pill'))).top,
            ),
          );
          final slot = tester.getRect(
            find.byKey(const Key('chat-pending-slot')),
          );
          expect((input.top - slot.bottom).abs(), lessThan(1));
          expect(input.bottom - slot.top, lessThanOrEqualTo(room * 0.85 + 0.5));
          expect(tester.getRect(find.byType(KolbiChatTopBar)).top, 0);
          handle.dispose();
        },
      );
    }

    testWidgets('the [+] and connections sheets fit and meet the guidelines', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      for (final (size, scale) in [
        (const Size(390, 844), 1.0),
        (const Size(360, 640), 2.0),
      ]) {
        await full(tester, size: size, textScale: scale, preview: false);
        await tester.tap(find.byKey(plus));
        await settle(tester);
        expect(tester.takeException(), isNull);
        await guidelines(tester, 'plus $size');
        await tester.tap(find.byKey(const Key('chat-attach-connections')));
        await settle(tester);
        // The sheet scrolls; on the root navigator it may open with the row below the fold (SPEC-CHAT-003 (g)).
        // SPEC-INTG-002: no soon fold is left; the last row (Outlook calendar) is scrolled to instead.
        await tester.ensureVisible(
          find.byKey(const Key('connection-outlookCalendar')),
        );
        await settle(tester);
        expect(tester.takeException(), isNull);
        await guidelines(tester, 'connections $size');
      }
      handle.dispose();
    });

    testWidgets(
      '1456 wide: the bar spans the screen, the column is centred, the jump button inside it',
      (tester) async {
        await full(tester, size: const Size(1456, 839), preview: false);
        expect(tester.getSize(find.byType(KolbiChatTopBar)).width, 1456);
        for (final key in [const Key('chat-input')]) {
          final r = tester.getRect(find.byKey(key));
          expect(r.width, lessThanOrEqualTo(720));
          expect((r.left - (1456 - r.right)).abs(), lessThan(1));
        }
        final list = tester.getRect(find.byType(Scrollable).first);
        expect(list.width, lessThanOrEqualTo(720));
        expect((list.left - (1456 - list.right)).abs(), lessThan(1));
        historyPosition(tester).jumpTo(0);
        await tester.pump();
        await tester.pump();
        final jump = find.byKey(const Key('chat-jump'));
        expect(jump, findsOneWidget);
        expect(
          tester.getRect(jump).right,
          closeTo(list.right - AppSpace.lg, 1),
        );
      },
    );

    testWidgets('reading order: close, history, jump, slot, input', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await full(tester, size: const Size(390, 844), preview: false);
      historyPosition(tester).jumpTo(0);
      await tester.pump();
      await tester.pump();
      final order = tester.semantics.simulatedAccessibilityTraversal().toList();
      int at(Finder f) {
        final node = tester.getSemantics(f.first);
        final i = order.indexWhere(
          (n) => identical(n, node) || n.id == node.id,
        );
        expect(i, greaterThanOrEqualTo(0), reason: '$f');
        return i;
      }

      final close = at(find.byKey(close_));
      final first = at(find.text('라 파스타에 예약 전화를 걸까요? 금요일 7시 2명으로 부탁할게요.'));
      final jump = at(find.byKey(const Key('chat-jump')));
      final slot = at(find.byKey(const Key('chat-approval-detail')));
      final input = at(find.byKey(field));
      expect(
        [close, first, jump, slot, input],
        orderedEquals(
          [
            ...[close, first, jump, slot, input],
          ]..sort(),
        ),
      );
      handle.dispose();
    });

    testWidgets(
      '360x640 x2 with an approval: compact bar; with a 280 keyboard the history keeps 96',
      (tester) async {
        await full(
          tester,
          size: const Size(360, 640),
          textScale: 2,
          preview: false,
        );
        final area = tester.getRect(
          find
              .ancestor(
                of: find.byType(KolbiChatTopBar),
                matching: find.byType(Stack),
              )
              .first,
        );
        final bar = tester.getRect(find.byType(KolbiChatTopBar));
        expect(find.byKey(close_).hitTestable(), findsOneWidget);
        expect(bar.height, lessThanOrEqualTo(56));
        expect(bar.top >= area.top && bar.bottom <= area.bottom, isTrue);
        expect(find.byKey(orbKey), findsNothing, reason: 'compact bar');
        expect(area.height - bar.height, greaterThanOrEqualTo(40));

        await tester.showKeyboard(find.byKey(field));
        tester.view.viewInsets = const FakeViewPadding(bottom: 280);
        addTearDown(tester.view.resetViewInsets);
        await settle(tester);
        expect(tester.takeException(), isNull);
        final history = tester.getRect(
          find
              .ancestor(
                of: find.byType(KolbiChatTopBar),
                matching: find.byType(Stack),
              )
              .first,
        );
        expect(history.height, greaterThanOrEqualTo(96));
        final bar2 = tester.getRect(find.byType(KolbiChatTopBar));
        expect(
          bar2.top >= history.top && bar2.bottom <= history.bottom,
          isTrue,
        );
        expect(find.byKey(close_).hitTestable(), findsOneWidget);
        // The pill's row (the input side scrolls within its share when tight, audit 3 S-A).
        expect(
          tester.getRect(find.byKey(plus)).bottom,
          lessThanOrEqualTo(360.5),
        );
        expect(
          tester.getRect(find.byKey(field)).bottom,
          lessThanOrEqualTo(360.5),
        );
        expect(tester.widget<TextField>(find.byKey(field)).maxLines, 2);
        final approve = find.widgetWithText(FilledButton, '승인');
        await tester.ensureVisible(approve);
        await tester.pump();
        expect(approve.hitTestable(), findsOneWidget);
      },
    );

    testWidgets('390x844: the orb is in the bar', (tester) async {
      await full(tester, size: const Size(390, 844), preview: false);
      expect(find.byKey(orbKey), findsOneWidget);
    });

    testWidgets('ten picked at 360x640 x2: one row, no overflow, within 85%', (
      tester,
    ) async {
      final app = await full(
        tester,
        size: const Size(360, 640),
        textScale: 2,
        preview: false,
      );
      expect(app, isNotNull);
      final picker = ProviderScope.containerOf(
        tester.element(find.byType(CallMateApp)),
      ).read(attachmentPickerProvider) as FakeAttachmentPicker;
      picker.media = AttachmentPicked([
        for (var i = 0; i < 10; i++) picked('P$i.jpg', 1000),
      ]);
      await tester.tap(find.byKey(plus));
      await settle(tester);
      await tester.tap(find.byKey(const Key('chat-attach-media')));
      await settle(tester);
      expect(tester.takeException(), isNull);
      final input = tester.getRect(find.byKey(const Key('chat-input')));
      final slot = tester.getRect(find.byKey(const Key('chat-pending-slot')));
      expect(input.bottom - slot.top, lessThanOrEqualTo(640 * 0.85 + 0.5));
    });
  });
}
