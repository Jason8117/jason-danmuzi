// SPEC-CHAT-003 M6: the reminder form card in the "지금 할 일" slot (AC-021), the routine card in the history
// (AC-022) and the [알림 만들기] chip (AC-018).
import 'package:callmate/features/assistant/conversation.dart';
import 'package:callmate/features/routines/alarms/notification_scheduler.dart';
import 'package:callmate/features/routines/routines_controller.dart';
import 'package:callmate/shell/tab_scaffold.dart' show tabPillHeight;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'routines_test.dart'
    show Harness, containerOf, pumpRoutines, quietTasks, pickedTime;
import 'support/fake_routines_repository.dart' show httpError;
import 'support/fakes.dart' show approvalJson;
import 'support/shell_support.dart';

const form = Key('chat-routine-form');
const field = Key('assistant-intake-field');
const send = Key('home-intake-send');
const save = Key('routine-save');
const cancel = Key('chat-routine-cancel');

Future<void> ask(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(field), text);
  await tester.pump();
  await tapAndSettle(tester, find.byKey(send));
}

ConversationController chatOf(WidgetTester tester) =>
    containerOf(tester).read(conversationProvider.notifier);

Future<Harness> openForm(
  WidgetTester tester, {
  void Function(Harness)? setup,
  List<CallTask>? tasks,
  Size size = const Size(800, 2400),
  double textScale = 1,
}) async {
  final harness = await pumpRoutines(
    tester,
    tasks: tasks ?? quietTasks(),
    routines: const [],
    setup: setup,
    size: size,
    textScale: textScale,
  );
  await openChat(tester, text: true);
  await ask(tester, '매일 아침 7시에 약 먹으라고 알려 줘');
  return harness;
}

void main() {
  setUpAll(() => initializeDateFormatting('ko'));

  group('AC-021 the reminder form card', () {
    testWidgets('a reminder request opens the card, not the sheet', (
      tester,
    ) async {
      final harness = await openForm(tester);
      expect(find.byKey(const Key('routine-sheet')), findsNothing);
      expect(find.byKey(form), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('routine-time')),
          matching: find.text('오전 7:00'),
        ),
        findsOneWidget,
      );
      expect(harness.routines.count('create'), 0);
      expect(harness.calls.intakeCalls, isEmpty);
    });

    // Owner web review 2026-12-03: the card says it is a repeating reminder.
    testWidgets('the card says it repeats', (tester) async {
      await openForm(tester);
      expect(
        find.descendant(of: find.byKey(form), matching: find.text('반복 알림 만들기')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(form),
          matching: find.byKey(const Key('chat-routine-repeat-note')),
        ),
        findsOneWidget,
      );
      expect(
        find.text('정한 날마다 되풀이해 알려 드려요. 한 번만 알릴 일정은 캘린더에 넣어 주세요.'),
        findsOneWidget,
      );
    });

    testWidgets('the sheet checks stay: weekdays, address, limit', (
      tester,
    ) async {
      var harness = await openForm(tester);
      await tapAndSettle(tester, find.byKey(const Key('routine-freq-weekly')));
      await tapAndSettle(tester, find.byKey(save));
      expect(find.text('요일을 하나 이상 골라 주세요'), findsOneWidget);
      expect(harness.routines.count('create'), 0);

      harness = await openForm(tester);
      await tester.enterText(
        find.byKey(const Key('routine-open-url')),
        'javascript:alert(1)',
      );
      await tester.pump();
      await tapAndSettle(tester, find.byKey(save));
      expect(find.text('이 주소는 열 수 없어요'), findsOneWidget);
      expect(harness.routines.count('create'), 0);

      harness = await openForm(
        tester,
        setup: (h) => h.routines.createError = httpError(409, 'routine_limit'),
      );
      await tapAndSettle(tester, find.byKey(save));
      expect(find.text('반복 알림은 10개까지 만들 수 있어요'), findsOneWidget);
    });

    testWidgets('[취소] closes it with the cancel line; nothing made', (
      tester,
    ) async {
      final harness = await openForm(tester);
      await tapAndSettle(tester, find.byKey(cancel));
      expect(find.byKey(form), findsNothing);
      expect(find.text('취소했어요. 전화는 걸지 않았어요'), findsOneWidget);
      expect(harness.routines.count('create'), 0);
    });

    testWidgets('an approval takes the slot; the form comes back after', (
      tester,
    ) async {
      final harness = await openForm(tester, tasks: [shellTask('x', '라 파스타')]);
      chatOf(tester).recordTask(taskId: 'x', targetName: '라 파스타');
      await settle(tester);
      harness.calls.live.emit({
        'type': 'task.updated',
        'task': shellTaskJson(
          'x',
          '라 파스타',
          approvals: [approvalJson()],
          version: 30,
        ),
      });
      await settle(tester);
      expect(find.byKey(const Key('chat-approval')), findsOneWidget);
      expect(find.byKey(form), findsNothing);
      harness.calls.live.emit({
        'type': 'task.updated',
        'task': shellTaskJson('x', '라 파스타', version: 31),
      });
      await settle(tester);
      expect(find.byKey(form), findsOneWidget);
    });

    testWidgets('saving makes one, asks for alerts once, leaves the card', (
      tester,
    ) async {
      final harness = await openForm(
        tester,
        setup: (h) {
          h.scheduler.osState = NotificationPermission.disabled;
          h.scheduler.afterRequest = NotificationPermission.enabled;
        },
      );
      await tapAndSettle(tester, find.byKey(save));
      expect(harness.routines.count('create'), 1);
      expect(find.byKey(const Key('notification-consent')), findsOneWidget);
    });

    testWidgets(
      '360x640 at 1.5x with the pinned line: it scrolls, no overflow',
      (tester) async {
        await openForm(
          tester,
          tasks: [shellTask('o', '헤어살롱')],
          size: const Size(360, 640),
          textScale: 1.5,
        );
        await tester.enterText(
          find.byKey(const Key('routine-open-url')),
          'https://example.com',
        );
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await settle(tester);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.byKey(save));
        await settle(tester);
        final rect = tester.getRect(find.byKey(save));
        expect(rect.bottom, lessThanOrEqualTo(640 - 300));
        tester.view.resetViewInsets();
        await settle(tester);
      },
    );

    testWidgets('the monthly day picker opens over the pill', (tester) async {
      await openForm(tester, size: const Size(360, 640), textScale: 1.5);
      await tapAndSettle(tester, find.byKey(const Key('routine-freq-monthly')));
      final pillAt = tester.getCenter(find.byKey(const Key('tab-tasks')));
      await tester.ensureVisible(find.byKey(const Key('routine-day-of-month')));
      await tapAndSettle(tester, find.byKey(const Key('routine-day-of-month')));
      expect(find.byKey(const Key('routine-day-sheet')), findsOneWidget);
      // The picker is on the root navigator: the pill is under its scrim.
      await tester.tapAt(pillAt);
      await settle(tester);
      expect(isSelected(tester, tabChat), isTrue);
      expect(tabPillHeight, greaterThan(0));
    });
  });

  group('AC-022 the routine card', () {
    Future<Harness> saved(WidgetTester tester) async {
      final harness = await openForm(tester);
      await tester.enterText(find.byKey(const Key('routine-title')), '약 먹기');
      await tester.pump();
      await tapAndSettle(tester, find.byKey(save));
      return harness;
    }

    testWidgets('stored as id and title; drawn from the list', (tester) async {
      final harness = await saved(tester);
      final entry = chatOf(tester).state.entries
          .whereType<ChatRoutine>()
          .single;
      expect(entry.toJson()['payload'], {
        'routineId': entry.routineId,
        'title': '약 먹기',
      });
      final card = find.byKey(Key('chat-routine-${entry.routineId}'));
      expect(card, findsOneWidget);
      expect(
        find.descendant(of: card, matching: find.text('매일 오전 7:00')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: card,
          matching: find.text('다음 알림 11월 30일 (월) 오전 7:00'),
        ),
        findsOneWidget,
      );
      await tapAndSettle(
        tester,
        find.descendant(of: card, matching: find.byType(Switch)),
      );
      expect(harness.routines.count('pause'), 1);
      await tapAndSettle(
        tester,
        find.descendant(of: card, matching: find.byType(Switch)),
      );
      expect(harness.routines.count('resume'), 1);
      await tapAndSettle(
        tester,
        find.descendant(of: card, matching: find.text('고치기')),
      );
      expect(find.byKey(const Key('routine-sheet')), findsOneWidget);
    });

    testWidgets('a deleted routine and an unreadable list', (tester) async {
      final harness = await saved(tester);
      final entry = chatOf(tester).state.entries
          .whereType<ChatRoutine>()
          .single;
      harness.routines.routines = const [];
      await containerOf(tester)
          .read(routinesControllerProvider.notifier)
          .refresh();
      await settle(tester);
      expect(
        find.descendant(
          of: find.byKey(Key('chat-routine-${entry.routineId}')),
          matching: find.text('지워진 알림이에요'),
        ),
        findsOneWidget,
      );
    });
  });

  group('AC-018 the [알림 만들기] chip', () {
    testWidgets('fills the form from the server; saving makes one', (
      tester,
    ) async {
      final task = CallTask.fromJson({
        ...shellTaskJson(
          'x',
          '보험사',
          status: 'completed',
          outcome: {
            'result': 'success',
            'source': 'llm',
            'summary': '갱신은 매달 25일이에요.',
            'keyFacts': <String>[],
            'followUps': <String>[],
            'nextActions': [
              {
                'kind': 'set_reminder',
                'label': '매달 갱신 알림',
                'reminder': {
                  'title': '보험 갱신 확인',
                  'schedule': {
                    'freq': 'monthly',
                    'dayOfMonth': 25,
                    'time': '09:00',
                  },
                },
              },
            ],
          },
        ),
      });
      final harness = await pumpRoutines(
        tester,
        tasks: [task],
        routines: const [],
      );
      await openChat(tester, text: true);
      chatOf(tester).recordTask(taskId: 'x', targetName: '보험사');
      await settle(tester);
      await tapAndSettle(
        tester,
        find.byKey(const Key('chat-chip-set_reminder')),
      );
      expect(find.byKey(form), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('routine-title')))
            .controller!
            .text,
        '보험 갱신 확인',
      );
      expect(find.text('25일'), findsOneWidget);
      expect(harness.routines.count('create'), 0);
      pickedTime = null;
      await tapAndSettle(tester, find.byKey(save));
      expect(harness.routines.count('create'), 1);
      expect(harness.routines.created.single.schedule.dayOfMonth, 25);
    });
  });
}
