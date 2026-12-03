// SPEC-CHAT-003 M3: the conversation as the first tab — the floating pill tab bar (AC-001), the paths that open
// the assistant (AC-002), the empty conversation's first look (AC-003) and the practice/reconnecting lines
// (AC-004).
import 'package:callmate/app.dart';
import 'package:callmate/features/calls/application/calls_controller.dart';
import 'package:callmate/features/calls/domain/call_models.dart';
import 'package:callmate/shell/chat_tab.dart';
import 'package:callmate/shell/navigation.dart';
import 'package:callmate/shell/tab_scaffold.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kolbi_core/kolbi_core.dart'
    show IntakeResult, LiveStatus, PlanDraft, ServerInfo;
import 'package:material_ui/material_ui.dart';

import 'chat_design_test.dart' show pumpDesign, longHistory;
import 'support/shell_support.dart';

const pill = Key('tab-pill');
const field = Key('assistant-intake-field');

Rect rectOf(WidgetTester tester, Finder finder) => tester.getRect(finder);

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(CallMateApp)));

/// [count] ongoing calls, so the tasks tab has a long list.
List<CallTask> manyTasks(int count) => [
  for (var i = 0; i < count; i++)
    shellTask(
      't$i',
      '가게 $i',
      updatedAt: DateTime.utc(2026, 11, 26, 2, i).toIso8601String(),
    ),
];

PlanDraft planDraft() => IntakeResult.fromJson({
  'draft': {
    'targetName': '라 파스타',
    'phoneNumber': '+8221234567',
    'goal': '금요일 7시 2명 예약',
    'conditions': <String>[],
    'language': 'ko',
  },
  'missing': <String>[],
  'phoneSource': 'history',
  'source': 'llm',
}).draft;

void main() {
  setUpAll(() => initializeDateFormatting('ko'));

  group('AC-001 the floating pill', () {
    testWidgets('four tabs, the conversation first, no centre button', (
      tester,
    ) async {
      await pumpShell(tester, tasks: mixedTasks());
      expect(find.byKey(chatScreen), findsOneWidget);
      expect(find.byKey(const Key('assistant-button')), findsNothing);
      final xs = [
        for (final key in [tabChat, tabTasks, tabHistory, tabMe])
          tester.getCenter(find.byKey(key)).dx,
      ];
      expect(xs, orderedEquals([...xs]..sort()));
      expect(isSelected(tester, tabChat), isTrue);
    });

    testWidgets('(a) the tasks badge reads its approvals', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpShell(tester, tasks: mixedTasks());
      expect(tester.getSemantics(find.byKey(tabTasks)).label, '업무, 승인 대기 2개');
      handle.dispose();
    });

    testWidgets('(c) the last row of every tab ends above the pill', (
      tester,
    ) async {
      await pumpShell(tester, tasks: manyTasks(20), size: const Size(360, 640));
      final pillTop = rectOf(tester, find.byKey(pill)).top;
      await tapAndSettle(tester, find.byKey(tabTasks));
      final list = find.descendant(
        of: find.byKey(tasksScreen),
        matching: find.byType(Scrollable),
      );
      await tester.drag(list.first, const Offset(0, -20000));
      await settle(tester);
      final last = find.text('가게 0');
      expect(rectOf(tester, last).bottom, lessThanOrEqualTo(pillTop));
      await tapAndSettle(tester, find.byKey(tabMe));
      final me = find.descendant(
        of: find.byKey(meScreen),
        matching: find.byType(Scrollable),
      );
      await tester.drag(me.first, const Offset(0, -20000));
      await settle(tester);
      expect(
        rectOf(tester, find.text('계정')).bottom,
        lessThanOrEqualTo(pillTop),
      );
    });

    testWidgets('(c) the approval alert floats above the pill', (tester) async {
      await pumpShell(tester, tasks: mixedTasks(), size: const Size(360, 640));
      await tapAndSettle(tester, find.byKey(tabTasks));
      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        rectOf(tester, find.byType(SnackBar)).bottom,
        lessThanOrEqualTo(rectOf(tester, find.byKey(pill)).top),
      );
    });

    testWidgets('(d) a keyboard hides the pill and keeps the device padding', (
      tester,
    ) async {
      await pumpShell(tester, size: const Size(360, 640));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await settle(tester);
      expect(find.byKey(pill), findsNothing);
      expect(find.byKey(tabChat), findsNothing);
      final chat = tester.element(find.byKey(const Key('assistant-screen')));
      expect(MediaQuery.paddingOf(chat).bottom, 0);
      tester.view.resetViewInsets();
      await settle(tester);
      expect(find.byKey(pill), findsOneWidget);

      // Every tab: the settings name field under "내 정보".
      await tapAndSettle(tester, find.byKey(tabMe));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await settle(tester);
      expect(find.byKey(pill), findsNothing);
      tester.view.resetViewInsets();
      await settle(tester);
    });

    testWidgets('(d) with a keyboard the input sits on it', (tester) async {
      await pumpShell(tester, tasks: mixedTasks(), size: const Size(360, 640));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await settle(tester);
      final input = rectOf(tester, find.byKey(field));
      // The request box is a list; its field is above the keyboard's top (640 - 300).
      expect(input.bottom, lessThanOrEqualTo(340));
      tester.view.resetViewInsets();
    });

    testWidgets('(e) tapping the selected chat tab goes to the newest line', (
      tester,
    ) async {
      await pumpShell(tester, size: const Size(390, 844));
      final container = containerOf(tester);
      expect(container.read(chatTabReselectProvider), 0);
      await tapAndSettle(tester, find.byKey(tabChat));
      expect(container.read(chatTabReselectProvider), 1);
      // Another tab's re-tap does not reach the conversation.
      await tapAndSettle(tester, find.byKey(tabHistory));
      await tapAndSettle(tester, find.byKey(tabHistory));
      expect(container.read(chatTabReselectProvider), 1);
    });

    // Sync audit 1 S1: the list itself goes to the newest line, not only the signal.
    testWidgets(
      '(e) scrolled up, a tap on the chat tab brings the newest line',
      (tester) async {
        await pumpDesign(tester, seed: longHistory());
        final newest = find.text('예전 말 1번째 줄입니다');
        bool onScreen() =>
            newest.evaluate().isNotEmpty &&
            tester.getRect(newest).bottom <= 844 &&
            tester.getRect(newest).top >= 0;
        expect(onScreen(), isTrue);
        await tester.drag(
          find.byKey(const Key('chat-thread')),
          const Offset(0, 20000),
        );
        await settle(tester);
        expect(onScreen(), isFalse);
        await tapAndSettle(tester, find.byKey(tabChat));
        await settle(tester);
        expect(onScreen(), isTrue);
      },
    );

    testWidgets('(b) 360 wide at 1.5x: one-line labels, no overflow', (
      tester,
    ) async {
      await pumpShell(
        tester,
        tasks: mixedTasks(),
        size: const Size(360, 640),
        textScale: 1.5,
      );
      expect(tester.takeException(), isNull);
      for (final (key, label) in [
        (tabChat, '대화'),
        (tabTasks, '업무'),
        (tabHistory, '기록'),
        (tabMe, '내 정보'),
      ]) {
        final text = find.descendant(
          of: find.byKey(key),
          matching: find.text(label),
        );
        expect(tester.widget<Text>(text).maxLines, 1, reason: label);
        expect(
          rectOf(tester, text).height,
          lessThan(40),
          reason: '$label stays on one line',
        );
      }
    });

    testWidgets('(f) wide screens centre a pill of at most 480', (
      tester,
    ) async {
      await pumpShell(tester, size: const Size(1456, 839));
      final rect = rectOf(tester, find.byKey(pill));
      expect(rect.width, lessThanOrEqualTo(tabPillMaxWidth));
      expect(rect.center.dx, closeTo(1456 / 2, 1));
    });

    testWidgets('(g) a sheet covers the pill; tapping there keeps the tab', (
      tester,
    ) async {
      await pumpShell(
        tester,
        tasks: mixedTasks(),
        size: const Size(360, 640),
        textScale: 1.5,
      );
      final tasksAt = tester.getCenter(find.byKey(tabTasks));
      await tapAndSettle(tester, find.byKey(const Key('chat-menu')));
      final clear = find.byKey(const Key('chat-clear-all'));
      expect(clear, findsOneWidget);
      final rect = rectOf(tester, clear);
      expect(rect.bottom, lessThanOrEqualTo(640));
      await tester.tapAt(tasksAt);
      await settle(tester);
      expect(isSelected(tester, tabChat), isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('AC-002 every path to the assistant lands on the chat tab', () {
    testWidgets('the tasks tab keeps its detail (OD-12 (A))', (tester) async {
      await pumpShell(tester, tasks: mixedTasks());
      openTask(appRouter(tester), 'c');
      await settle(tester);
      openAssistant(appRouter(tester));
      await settle(tester);
      expect(isSelected(tester, tabChat), isTrue);
      await tapAndSettle(tester, find.byKey(tabTasks));
      expect(detailOf('c'), findsOneWidget);
    });

    testWidgets('a plan card over the chat closes; a fill reaches the input', (
      tester,
    ) async {
      await pumpShell(tester, tasks: mixedTasks());
      openAssistantPlan(appRouter(tester), planDraft());
      await settle(tester);
      expect(appRouter(tester).state.uri.path, '/plan');
      await tapAndSettle(tester, find.byKey(tabHistory));
      openAssistant(appRouter(tester), fill: '○○에 전화해서');
      await settle(tester);
      expect(appRouter(tester).state.uri.path, '/');
      final text = tester
          .widget<TextField>(find.byKey(const Key('home-intake-field')))
          .controller!
          .text;
      expect(text, '○○에 전화해서');
    });

    testWidgets('the old addresses land on the chat tab without errors', (
      tester,
    ) async {
      for (final location in [
        '/assistant',
        '/assistant/dial',
        '/assistant/plan',
        '/assistant/places',
      ]) {
        await pumpShell(tester, tasks: mixedTasks());
        await tapAndSettle(tester, find.byKey(tabHistory));
        appRouter(tester).go(location);
        await settle(tester);
        expect(appRouter(tester).state.uri.path, '/', reason: location);
        expect(find.byKey(chatScreen), findsOneWidget, reason: location);
        expect(isSelected(tester, tabChat), isTrue, reason: location);
        expect(tester.takeException(), isNull, reason: location);
      }
      await pumpShell(tester, tasks: mixedTasks());
      appRouter(tester).go('/assistant/settings');
      await settle(tester);
      expect(appRouter(tester).state.uri.path, '/chat/settings');
      expect(find.byKey(const Key('assistant-close')), findsNothing);
    });

    testWidgets('no close button; the menu stays', (tester) async {
      await pumpShell(tester, tasks: mixedTasks());
      expect(find.byKey(const Key('assistant-close')), findsNothing);
      expect(find.byKey(const Key('chat-menu')), findsOneWidget);
    });

    testWidgets('isChatOnTop: chat root only; sheets do not count', (
      tester,
    ) async {
      await pumpShell(tester, tasks: mixedTasks());
      final router = appRouter(tester);
      expect(isChatOnTop(router), isTrue);
      await tapAndSettle(tester, find.byKey(const Key('chat-menu')));
      expect(isChatOnTop(router), isTrue, reason: 'a root sheet');
      Navigator.of(tester.element(find.byKey(const Key('chat-clear-all'))))
          .pop();
      await settle(tester);
      openAssistantPlan(router, planDraft());
      await settle(tester);
      expect(isChatOnTop(router), isFalse, reason: '/plan over the chat');
      await tapAndSettle(tester, find.byKey(tabTasks));
      expect(isChatOnTop(router), isFalse, reason: '/inbox');
    });
  });

  group('AC-003 the empty conversation', () {
    testWidgets('date, greeting, no briefing or shortcuts', (tester) async {
      await pumpShell(
        tester,
        prefs: const {'requesterName': '지은', 'trustNoticeAcknowledged': true},
        now: DateTime.utc(2026, 12, 2, 23, 30),
      );
      expect(find.text('12월 3일 목요일'), findsOneWidget);
      expect(find.text('좋은 아침이에요, 지은 님.'), findsOneWidget);
      for (final key in [
        'today-briefing',
        'shortcut-calendar',
        'shortcut-mail',
      ]) {
        expect(find.byKey(Key(key)), findsNothing, reason: key);
      }
    });

    testWidgets('without a name: the name prompt', (tester) async {
      await pumpShell(tester, prefs: const {'trustNoticeAcknowledged': true});
      expect(find.byKey(const Key('chat-profile-prompt')), findsOneWidget);
    });
  });

  group('AC-004 practice server and reconnecting', () {
    testWidgets('the practice pill and its line', (tester) async {
      await pumpShell(tester, tasks: mixedTasks());
      await tapAndSettle(tester, find.byKey(const Key('chat-practice-pill')));
      expect(find.text('실제 전화는 걸리지 않고 가상의 상대와 통화해요'), findsOneWidget);
    });

    testWidgets('a live server shows no pill', (tester) async {
      await pumpShell(
        tester,
        setup: (repo) => repo.serverInfoValue = const ServerInfo(
          realCalls: true,
          brain: 'heuristic',
        ),
      );
      expect(find.byKey(const Key('chat-practice-pill')), findsNothing);
    });

    testWidgets('the reconnecting line comes and goes', (tester) async {
      await pumpShell(tester, tasks: mixedTasks());
      final live = containerOf(tester).read(liveStatusProvider.notifier);
      expect(find.byKey(const Key('chat-reconnecting')), findsNothing);
      live.set(LiveStatus.disconnected);
      await settle(tester);
      expect(find.text('연결이 끊겨 다시 잇는 중이에요'), findsOneWidget);
      live.set(LiveStatus.connected);
      await settle(tester);
      expect(find.byKey(const Key('chat-reconnecting')), findsNothing);
      live.set(LiveStatus.connecting);
      await settle(tester);
      expect(find.byKey(const Key('chat-reconnecting')), findsNothing);
    });
  });
}
