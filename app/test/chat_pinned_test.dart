// SPEC-CHAT-003 M4: the pinned status line (AC-006, AC-007), tasks made elsewhere (AC-008), where the app lands
// (AC-009) and the new-result dot (AC-010).
import 'dart:async';

import 'package:callmate/core/chat/conversation_store.dart';
import 'package:callmate/features/calls/application/calls_controller.dart';
import 'package:callmate/features/calls/presentation/new_call_screen.dart';
import 'package:callmate/shell/chat_tab.dart';
import 'package:callmate/shell/routine_feed.dart';
import 'package:flutter/semantics.dart' show Assertiveness, SemanticsNode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'chat_design_test.dart' show DesignApp, pumpDesign, longHistory;
import 'support/fakes.dart' show approvalJson;
import 'support/shell_support.dart';

const bar = Key('chat-pinned-bar');

ChatTaskStatus statusOf(String taskId, String name) => ChatTaskStatus(
  id: 'entry-$taskId',
  createdAt: shellNow.subtract(const Duration(minutes: 1)),
  taskId: taskId,
  targetName: name,
);

CallTask scheduled(String id, String name, String callAt) => CallTask.fromJson({
  ...shellTaskJson(id, name, status: 'scheduled', transcript: false),
  'callAt': callAt,
});

Future<void> emit(WidgetTester tester, DesignApp app, CallTask task) async {
  app.calls.live.emit({
    'type': 'task.updated',
    'task': {
      ...shellTaskJson(
        task.id,
        task.targetName,
        status: switch (task.status) {
          TaskStatus.completed => 'completed',
          TaskStatus.inProgress => 'in_progress',
          _ => 'in_progress',
        },
        version: 50,
        outcome: task.outcome == null
            ? null
            : {
                'result': 'success',
                'source': 'llm',
                'summary': '끝났어요',
                'keyFacts': <String>[],
                'followUps': <String>[],
              },
      ),
    },
  });
  await tester.pump();
  await tester.pump();
}

String barText(WidgetTester tester) => tester
    .widgetList<Text>(
      find.descendant(of: find.byKey(bar), matching: find.byType(Text)),
    )
    .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
    .join();

void main() {
  group('AC-006 the pinned line', () {
    // Sync audit 1 S1: top bar, then the line, the conversation, the input bar and the tab bar.
    testWidgets('screen reader order: top bar, line, list, input, tabs', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpDesign(
        tester,
        tasks: [shellTask('x', '라 파스타')],
        seed: [...longHistory(3), statusOf('x', '라 파스타')],
      );
      final nodes = tester.semantics.simulatedAccessibilityTraversal().toList();
      int at(bool Function(SemanticsNode n) test) => nodes.indexWhere(test);
      final order = [
        at((n) => n.tooltip == '대화 메뉴'),
        at((n) => n.label.startsWith('진행 중 1')),
        at((n) => n.label.startsWith('예전 말 3번째')),
        at((n) => n.label == '콜비에게 부탁하기'),
        at((n) => n.label == '대화'),
      ];
      expect(order, everyElement(greaterThanOrEqualTo(0)), reason: '$order');
      expect(order, orderedEquals([...order]..sort()), reason: '$order');
      handle.dispose();
    });

    testWidgets('nothing to do: no line', (tester) async {
      await pumpDesign(tester);
      expect(find.byKey(bar), findsNothing);
    });

    testWidgets('ongoing and scheduled, in order, no approvals', (
      tester,
    ) async {
      await pumpDesign(
        tester,
        tasks: [
          shellTask('o', '라 파스타'),
          scheduled('s', '엄마', '2026-11-27T10:00:00+09:00'),
        ],
      );
      expect(barText(tester), '진행 중 1 · 예정 1 · 내일 오전 10:00 예정');
      expect(barText(tester), isNot(contains('승인 대기')));
    });

    testWidgets('approvals first, highlighted', (tester) async {
      await pumpDesign(
        tester,
        tasks: [
          shellTask('a', '라 파스타', approvals: [approvalJson()]),
          shellTask('o1', '헤어살롱'),
          shellTask('o2', '치과'),
          scheduled('s', '엄마', '2026-11-26T16:30:00+09:00'),
        ],
      );
      expect(barText(tester), '승인 대기 1 · 진행 중 2 · 예정 1 · 오늘 오후 4:30 예정');
      final spans = <TextSpan>[];
      tester
          .widget<Text>(
            find.descendant(of: find.byKey(bar), matching: find.byType(Text)),
          )
          .textSpan!
          .visitChildren((span) {
            if (span is TextSpan) spans.add(span);
            return true;
          });
      final approvals = spans.firstWhere((s) => s.text == '승인 대기 1');
      expect(approvals.style?.fontWeight, FontWeight.w700);
    });

    // Owner web review 2026-12-03: on a wide screen the line keeps the conversation's column width.
    testWidgets('on a wide screen the line keeps the conversation width', (
      tester,
    ) async {
      await pumpDesign(
        tester,
        size: const Size(1456, 839),
        tasks: [shellTask('o', '라 파스타')],
        seed: longHistory(),
      );
      final line = tester.getRect(find.byKey(bar));
      expect(line.width, lessThanOrEqualTo(720));
      expect(line.center.dx, closeTo(1456 / 2, 1));
    });

    testWidgets('stays put while the history scrolls', (tester) async {
      await pumpDesign(
        tester,
        tasks: [shellTask('o', '라 파스타')],
        seed: longHistory(),
      );
      final before = tester.getRect(find.byKey(bar));
      await tester.drag(
        find.byKey(const Key('chat-thread')),
        const Offset(0, 600),
      );
      await settle(tester);
      expect(tester.getRect(find.byKey(bar)), before);
    });

    testWidgets('a change is announced politely once', (tester) async {
      final handle = tester.ensureSemantics();
      final app = await pumpDesign(tester, tasks: [shellTask('o', '라 파스타')]);
      tester.takeAnnouncements();
      app.calls.live.emit({
        'type': 'task.updated',
        'task': shellTaskJson('o2', '치과', version: 9),
      });
      await settle(tester);
      final said = tester.takeAnnouncements().where(
        (a) => a.message.contains('진행 중 2'),
      );
      expect(said, hasLength(1));
      expect(said.single.assertiveness, Assertiveness.polite);
      handle.dispose();
    });
  });

  group('AC-007 tapping the line', () {
    testWidgets('one task with a card: the card comes into view, marked', (
      tester,
    ) async {
      await pumpDesign(
        tester,
        tasks: [shellTask('o', '라 파스타')],
        seed: [...longHistory(), statusOf('o', '라 파스타')],
      );
      await tapAndSettle(tester, find.byKey(bar));
      expect(find.byKey(const Key('chat-task-highlight-o')), findsOneWidget);
    });

    testWidgets('one task without a card: its detail', (tester) async {
      await pumpDesign(tester, tasks: [shellTask('o', '라 파스타')]);
      await tapAndSettle(tester, find.byKey(bar));
      expect(detailOf('o'), findsOneWidget);
    });

    testWidgets('one approval: its card takes the slot', (tester) async {
      await pumpDesign(
        tester,
        tasks: [
          shellTask('a', '라 파스타', approvals: [approvalJson()]),
        ],
      );
      await tapAndSettle(tester, find.byKey(bar));
      expect(find.byKey(const Key('chat-approval')), findsOneWidget);
    });

    testWidgets('three tasks: a sheet by group; a row goes to its task', (
      tester,
    ) async {
      await pumpDesign(
        tester,
        tasks: [
          shellTask('o1', '헤어살롱'),
          shellTask('o2', '치과'),
          scheduled('s', '엄마', '2026-11-27T10:00:00+09:00'),
        ],
      );
      await tapAndSettle(tester, find.byKey(bar));
      final sheet = find.byKey(const Key('chat-pinned-sheet'));
      expect(sheet, findsOneWidget);
      for (final title in ['진행 중', '예정']) {
        expect(
          find.descendant(of: sheet, matching: find.text(title)),
          findsOneWidget,
        );
      }
      expect(
        find.descendant(
          of: sheet,
          matching: find.byKey(const Key('chat-pinned-row-o1')),
        ),
        findsOneWidget,
      );
      await tapAndSettle(tester, find.byKey(const Key('chat-pinned-row-o2')));
      expect(detailOf('o2'), findsOneWidget);
    });
  });

  group('AC-008 tasks made elsewhere', () {
    testWidgets('the manual form adds one status line and the summary', (
      tester,
    ) async {
      final app = await pumpDesign(tester);
      app.calls.nextCreated = shellTask('task-9', '라 파스타', status: 'planning');
      await pushLocation(tester, '/calls/new');
      expect(find.byType(NewCallScreen), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, '어디에 전화할까요?'),
        '라 파스타',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, '전화번호'),
        '02-123-4567',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, '무엇을 해결할까요?'),
        '금요일 7시 2명 예약',
      );
      await tapAndSettle(tester, find.text('통화 계획 만들기'));
      final entries = app.chat.state.entries;
      expect(entries.whereType<ChatTaskStatus>().map((e) => e.taskId), [
        'task-9',
      ]);
      expect(
        entries.whereType<Summary>().map((e) => e.text),
        contains('라 파스타에 전화를 시작했어요'),
      );
      // Recording the same task again adds nothing.
      app.chat.recordTask(taskId: 'task-9', targetName: '라 파스타');
      expect(app.chat.state.entries.whereType<ChatTaskStatus>(), hasLength(1));
    });

    testWidgets('a task only on the server stays out of the history', (
      tester,
    ) async {
      final app = await pumpDesign(tester, tasks: [shellTask('o', '라 파스타')]);
      expect(app.chat.state.entries, isEmpty);
      expect(barText(tester), startsWith('진행 중 1'));
    });
  });

  group('AC-009 where the app lands', () {
    testWidgets('a call notice with a card: the chat tab on that card', (
      tester,
    ) async {
      final app = await pumpDesign(
        tester,
        tasks: [scheduled('x', '엄마', '2026-11-27T10:00:00+09:00')],
        seed: [...longHistory(), statusOf('x', '엄마')],
      );
      await tapAndSettle(tester, find.byKey(tabHistory));
      await handleReminderTap(app.container, '{"taskId":"x"}');
      await settle(tester);
      expect(isSelected(tester, tabChat), isTrue);
      expect(find.byKey(const Key('chat-task-highlight-x')), findsOneWidget);
    });

    testWidgets('a call notice without a card: the task screen', (
      tester,
    ) async {
      final app = await pumpDesign(
        tester,
        tasks: [scheduled('x', '엄마', '2026-11-27T10:00:00+09:00')],
      );
      await handleReminderTap(app.container, '{"taskId":"x"}');
      await settle(tester);
      expect(detailOf('x'), findsOneWidget);
    });

    testWidgets(
      'cold start: the card in the history does not wait for the list',
      (tester) async {
        final gate = Completer<void>();
        final app = await pumpDesign(
          tester,
          tasks: [scheduled('x', '엄마', '2026-11-27T10:00:00+09:00')],
          seed: [...longHistory(), statusOf('x', '엄마')],
          setup: (calls) => calls.listGate = gate,
        );
        unawaited(handleReminderTap(app.container, '{"taskId":"x"}'));
        await settle(tester);
        expect(find.byKey(const Key('chat-task-highlight-x')), findsOneWidget);
        gate.complete();
        await tester.pump(const Duration(seconds: 3));
        await settle(tester);
      },
    );

    testWidgets('cold start without a card: the task screen after 2 s', (
      tester,
    ) async {
      final gate = Completer<void>();
      final app = await pumpDesign(
        tester,
        tasks: [scheduled('x', '엄마', '2026-11-27T10:00:00+09:00')],
        setup: (calls) => calls.listGate = gate,
      );
      unawaited(handleReminderTap(app.container, '{"taskId":"x"}'));
      await tester.pump(const Duration(milliseconds: 1500));
      expect(detailOf('x'), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(detailOf('x'), findsOneWidget);
      gate.complete();
      await settle(tester);
    });
  });

  group('AC-010 the new-result dot', () {
    testWidgets('a chat task that ends on another tab marks the chat tab', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final app = await pumpDesign(
        tester,
        tasks: [shellTask('x', '라 파스타')],
        seed: [...longHistory(), statusOf('x', '라 파스타')],
      );
      // Scrolled up, so the card is off screen when the user comes back.
      await tester.drag(
        find.byKey(const Key('chat-thread')),
        const Offset(0, 20000),
      );
      await settle(tester);
      await tapAndSettle(tester, find.byKey(tabHistory));
      await emit(
        tester,
        app,
        CallTask.fromJson(
          shellTaskJson(
            'x',
            '라 파스타',
            status: 'completed',
            outcome: {
              'result': 'success',
              'source': 'llm',
              'summary': '끝',
              'keyFacts': <String>[],
              'followUps': <String>[],
            },
          ),
        ),
      );
      await settle(tester);
      expect(tester.getSemantics(find.byKey(tabChat)).label, '대화, 새 결과 있음');
      expect(find.byKey(const Key('tab-chat-dot')), findsOneWidget);
      // Back on the chat tab: the dot goes; the card is off screen, so "새 결과 1" brings it.
      expect(app.container.read(chatUnseenResultsProvider), {'x'});
      await tapAndSettle(tester, find.byKey(tabChat));
      expect(find.byKey(const Key('tab-chat-dot')), findsNothing);
      // The existing "새 메시지 N" count is apart: no entry was added.
      expect(find.text('새 결과 1'), findsOneWidget);
      await tapAndSettle(tester, find.byKey(const Key('chat-new-results')));
      await settle(tester);
      expect(app.container.read(chatUnseenResultsProvider), isEmpty);
      expect(find.byKey(const Key('chat-new-results')), findsNothing);
      handle.dispose();
    });

    // Sync audit 1 S1: the rows the sync left to code reading.
    Future<void> endX(WidgetTester tester, DesignApp app) => emit(
      tester,
      app,
      CallTask.fromJson(
        shellTaskJson(
          'x',
          '라 파스타',
          status: 'completed',
          outcome: {
            'result': 'success',
            'source': 'llm',
            'summary': '끝',
            'keyFacts': <String>[],
            'followUps': <String>[],
          },
        ),
      ),
    );

    testWidgets('ended under a plan card: the dot, gone when the card closes', (
      tester,
    ) async {
      final app = await pumpDesign(
        tester,
        tasks: [shellTask('x', '라 파스타')],
        seed: [statusOf('x', '라 파스타')],
      );
      await pushLocation(
        tester,
        '/plan',
        extra: PlanDraft.fromTask(shellTask('x', '라 파스타')),
      );
      await endX(tester, app);
      await settle(tester);
      expect(find.byKey(const Key('tab-chat-dot')), findsOneWidget);
      appRouter(tester).pop();
      await settle(tester);
      expect(appRouter(tester).state.uri.path, '/');
      expect(find.byKey(const Key('tab-chat-dot')), findsNothing);
    });

    for (final how in ['delete', 'clear all']) {
      testWidgets('$how: the dot goes', (tester) async {
        final app = await pumpDesign(
          tester,
          tasks: [shellTask('x', '라 파스타')],
          seed: [statusOf('x', '라 파스타')],
        );
        await tapAndSettle(tester, find.byKey(tabHistory));
        await endX(tester, app);
        await settle(tester);
        expect(find.byKey(const Key('tab-chat-dot')), findsOneWidget);
        if (how == 'delete') {
          await app.container
              .read(callsControllerProvider.notifier)
              .delete('x');
        } else {
          app.container.read(chatHistoryProvider).clearAll();
        }
        await settle(tester);
        expect(find.byKey(const Key('tab-chat-dot')), findsNothing);
        expect(app.container.read(chatUnseenResultsProvider), isEmpty);
      });
    }

    testWidgets('no dot for a task outside the history or while on top', (
      tester,
    ) async {
      final app = await pumpDesign(
        tester,
        tasks: [shellTask('x', '라 파스타'), shellTask('y', '치과')],
        seed: [statusOf('x', '라 파스타')],
      );
      final done = {
        'result': 'success',
        'source': 'llm',
        'summary': '끝',
        'keyFacts': <String>[],
        'followUps': <String>[],
      };
      await emit(
        tester,
        app,
        CallTask.fromJson(
          shellTaskJson('x', '라 파스타', status: 'completed', outcome: done),
        ),
      );
      await tapAndSettle(tester, find.byKey(tabHistory));
      await emit(
        tester,
        app,
        CallTask.fromJson(
          shellTaskJson('y', '치과', status: 'completed', outcome: done),
        ),
      );
      await settle(tester);
      expect(find.byKey(const Key('tab-chat-dot')), findsNothing);
      expect(
        ProviderScope.containerOf(tester.element(find.byKey(tabChat)))
            .read(chatUnseenResultsProvider),
        isEmpty,
      );
    });
  });

  // SPEC-CHAT-003 AC-002 alert rows (CHAT-002 REQ-011 with isChatOnTop).
  group('AC-002 the approval alert follows isChatOnTop', () {
    Map<String, dynamic> withApproval() =>
        shellTaskJson('x', '라 파스타', approvals: [approvalJson()], version: 20);

    testWidgets('a menu sheet over the chat: no alert', (tester) async {
      final app = await pumpDesign(
        tester,
        tasks: [shellTask('x', '라 파스타')],
        seed: [statusOf('x', '라 파스타')],
      );
      await tapAndSettle(tester, find.byKey(const Key('chat-menu')));
      app.calls.live.emit({'type': 'task.updated', 'task': withApproval()});
      await settle(tester);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a plan card over the chat: the alert; [답하기] closes it', (
      tester,
    ) async {
      final app = await pumpDesign(
        tester,
        tasks: [shellTask('x', '라 파스타')],
        seed: [statusOf('x', '라 파스타')],
      );
      await pushLocation(
        tester,
        '/plan',
        extra: PlanDraft.fromTask(shellTask('x', '라 파스타')),
      );
      app.calls.live.emit({'type': 'task.updated', 'task': withApproval()});
      await settle(tester);
      expect(find.byType(SnackBar), findsOneWidget);
      await tapAndSettle(tester, find.text('답하기'));
      expect(appRouter(tester).state.uri.path, '/');
      expect(find.byKey(const Key('chat-approval')), findsOneWidget);
    });

    testWidgets('on another tab: the alert once', (tester) async {
      final app = await pumpDesign(
        tester,
        tasks: [shellTask('x', '라 파스타')],
        seed: [statusOf('x', '라 파스타')],
      );
      await tapAndSettle(tester, find.byKey(tabTasks));
      app.calls.live.emit({'type': 'task.updated', 'task': withApproval()});
      await settle(tester);
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });
}
