// SPEC-CHAT-005 M4: the task card in the conversation — header, elapsed time, the in-card transcript, the link
// with approvals, the ended card, redial, the result bubble and the end-of-call announcement (AC-011 .. AC-017,
// AC-020 in part). Only fakes; time moves with `tester.pump(Duration)`, never `pumpAndSettle`.
import 'package:callmate/app.dart';
import 'package:callmate/shell/chat_approvals.dart';
import 'package:callmate/shell/chat_cards.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'chat_design_test.dart'
    show
        DesignApp,
        botLine,
        confirmCard,
        longHistory,
        mockClipboard,
        pumpDesign,
        sendText;
import 'support/shell_support.dart';

var _version = 10;

/// task-[n] "라 파스타" (or [name]) as the server would send it.
Map<String, dynamic> taskJson(
  String id, {
  String name = '라 파스타',
  String status = 'in_progress',
  int lines = 0,
  DateTime? connectedAt,
  DateTime? endedAt,
  Map<String, dynamic>? outcome,
  List<Map<String, dynamic>> approvals = const [],
  bool keepConnected = false,
}) {
  final base = shellTaskJson(
    id,
    name,
    status: status,
    approvals: approvals,
    outcome: outcome,
    version: _version++,
  );
  return {
    ...base,
    'transcript': [
      for (var i = 0; i < lines; i++)
        {
          'id': 'l$i',
          'speaker': i.isEven ? 'callee' : 'agent',
          'text': '줄 $i',
          'at': shellNow.toIso8601String(),
        },
    ],
    'connectedAt': connectedAt?.toIso8601String(),
    'endedAt': endedAt?.toIso8601String(),
  };
}

ChatTaskStatus statusEntry(
  String taskId, {
  String name = '라 파스타',
  double minutesAgo = 1,
}) => ChatTaskStatus(
  id: 'entry-$taskId',
  createdAt: shellNow.subtract(Duration(seconds: (minutesAgo * 60).round())),
  taskId: taskId,
  targetName: name,
);

Future<void> emit(
  WidgetTester tester,
  DesignApp app,
  Map<String, dynamic> task,
) async {
  app.calls.live.emit({'type': 'task.updated', 'task': task});
  await tester.pump();
  await tester.pump();
}

Map<String, dynamic> outcome(String result, [String summary = '']) => {
  'result': result,
  'source': 'llm',
  'summary': summary,
  'keyFacts': <String>[],
  'followUps': <String>[],
};

Finder inCard(String taskId, Finder finder) =>
    find.descendant(of: find.byKey(Key('chat-task-$taskId')), matching: finder);

/// A clock that moves with the test's fake time, starting at [shellNow].
DateTime Function() flowingClock(WidgetTester tester) {
  final start = tester.binding.clock.now();
  return () => shellNow.add(tester.binding.clock.now().difference(start));
}

void main() {
  group('the card header and elapsed time (AC-011)', () {
    testWidgets(
      'title, number and status once; wave and m:ss that moves each second',
      (tester) async {
        final handle = tester.ensureSemantics();
        final clock = flowingClock(tester);
        final app = await pumpDesign(
          tester,
          clock: clock,
          seed: [statusEntry('task-1')],
          tasks: [CallTask.fromJson(taskJson('task-1', status: 'planning'))],
        );
        expect(inCard('task-1', find.text('라 파스타 통화')), findsOneWidget);
        expect(inCard('task-1', find.text('02-123-4567')), findsOneWidget);
        expect(
          inCard('task-1', find.text(TaskStatus.planning.label)),
          findsOneWidget,
        );
        expect(inCard('task-1', find.byType(KolbiCallWave)), findsNothing);

        await emit(
          tester,
          app,
          taskJson(
            'task-1',
            connectedAt: clock().subtract(const Duration(seconds: 106)),
          ),
        );
        expect(
          inCard('task-1', find.text(TaskStatus.inProgress.label)),
          findsOneWidget,
        );
        expect(inCard('task-1', find.byType(KolbiCallWave)), findsOneWidget);
        expect(inCard('task-1', find.text('1:46')), findsOneWidget);
        tester.takeAnnouncements();
        await tester.pump(const Duration(seconds: 1));
        expect(inCard('task-1', find.text('1:47')), findsOneWidget);
        expect(tester.takeAnnouncements(), isEmpty);
        final elapsed = tester.getSemantics(
          inCard('task-1', find.text('1:47')),
        );
        expect(elapsed.flagsCollection.isLiveRegion, isFalse);
        handle.dispose();
      },
    );

    testWidgets('without connectedAt only the wave', (tester) async {
      await pumpDesign(
        tester,
        seed: [statusEntry('task-1')],
        tasks: [CallTask.fromJson(taskJson('task-1'))],
      );
      expect(inCard('task-1', find.byType(KolbiCallWave)), findsOneWidget);
      expect(inCard('task-1', find.textContaining(':')), findsNothing);
    });

    testWidgets('a task gone from the list reads as deleted', (tester) async {
      await pumpDesign(tester, seed: [statusEntry('task-1')]);
      expect(find.text('라 파스타 — 지워진 업무예요'), findsOneWidget);
    });
  });

  group('the transcript inside the card (AC-012)', () {
    testWidgets(
      'inside the card, last three lines, a fade, hang-up in the card',
      (tester) async {
        await pumpDesign(
          tester,
          size: const Size(800, 2400),
          seed: [statusEntry('task-1')],
          tasks: [CallTask.fromJson(taskJson('task-1', lines: 6))],
        );
        final live = find.byKey(const Key('chat-live-task-1'));
        expect(inCard('task-1', live), findsOneWidget);
        expect(find.text('줄 2'), findsNothing);
        expect(find.text('줄 5'), findsOneWidget);
        expect(
          find.descendant(of: live, matching: find.byType(ShaderMask)),
          findsOneWidget,
        );
        expect(
          inCard('task-1', find.byKey(const Key('chat-hangup-task-1'))),
          findsOneWidget,
        );
        await tapAndSettle(
          tester,
          find.byKey(const Key('chat-live-toggle-task-1')),
        );
        expect(find.text('줄 0'), findsOneWidget);
      },
    );

    testWidgets('three lines or fewer: no fade', (tester) async {
      await pumpDesign(
        tester,
        seed: [statusEntry('task-1')],
        tasks: [CallTask.fromJson(taskJson('task-1', lines: 3))],
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('chat-live-task-1')),
          matching: find.byType(ShaderMask),
        ),
        findsNothing,
      );
    });
  });

  group('the ended card, redial and the result bubble (AC-014 .. AC-016)', () {
    Map<String, dynamic> ended({
      String status = 'completed',
      String? result = 'success',
      String summary = '',
      bool endedAt = true,
      int lines = 14,
    }) => taskJson(
      'task-1',
      status: status,
      lines: lines,
      connectedAt: shellNow.subtract(const Duration(minutes: 5)),
      endedAt: endedAt
          ? shellNow
                .subtract(const Duration(minutes: 5))
                .add(const Duration(seconds: 106))
          : null,
      outcome: result == null ? null : outcome(result, summary),
    );

    testWidgets('result mark, duration, folded transcript, redial and detail', (
      tester,
    ) async {
      await pumpDesign(
        tester,
        seed: [statusEntry('task-1')],
        tasks: [CallTask.fromJson(ended())],
      );
      expect(inCard('task-1', find.text('목표 달성')), findsOneWidget);
      expect(inCard('task-1', find.text('통화 1분 46초')), findsOneWidget);
      expect(inCard('task-1', find.text('통화 글 보기 (14줄)')), findsOneWidget);
      expect(find.byKey(const Key('chat-task-redial-task-1')), findsOneWidget);
      await tapAndSettle(
        tester,
        find.byKey(const Key('chat-task-detail-task-1')),
      );
      expect(appRouter(tester).state.uri.path, '/calls/task-1');
    });

    testWidgets('other results and no end time', (tester) async {
      for (final (result, label) in [
        ('failed', '달성 못 함'),
        ('partial', '일부 달성'),
        ('unverified', '결과 미확인'),
      ]) {
        await pumpDesign(
          tester,
          seed: [statusEntry('task-1')],
          tasks: [CallTask.fromJson(ended(result: result, endedAt: false))],
        );
        expect(
          inCard('task-1', find.text(label)),
          findsOneWidget,
          reason: result,
        );
        expect(inCard('task-1', find.textContaining('통화 1분')), findsNothing);
      }
    });

    testWidgets('no redial while live or preparing', (tester) async {
      for (final status in ['in_progress', 'planning']) {
        await pumpDesign(
          tester,
          seed: [statusEntry('task-1')],
          tasks: [CallTask.fromJson(taskJson('task-1', status: status))],
        );
        expect(
          find.byKey(const Key('chat-task-redial-task-1')),
          findsNothing,
          reason: status,
        );
      }
    });

    testWidgets(
      'redial opens the confirm card of the task, even in auto mode',
      (tester) async {
        final app = await pumpDesign(
          tester,
          prefs: const {
            'requesterName': '김민수',
            'trustNoticeAcknowledged': true,
            'androidSpeechServiceNoticeAcknowledged': true,
            'callStartMode': 'auto',
          },
          size: const Size(390, 1400),
          seed: [statusEntry('task-1')],
          tasks: [CallTask.fromJson(ended())],
        );
        await tapAndSettle(
          tester,
          find.byKey(const Key('chat-task-redial-task-1')),
        );
        expect(confirmCard, findsOneWidget);
        expect(find.byKey(const Key('chat-countdown')), findsNothing);
        expect(
          find.descendant(
            of: confirmCard,
            matching: find.text('금요일 저녁 7시 2명 예약'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: confirmCard,
            matching: find.textContaining('라 파스타'),
          ),
          findsWidgets,
        );
        expect(app.calls.createRequests, isEmpty);
        expect(appRouter(tester).state.uri.path, '/');
        expect(app.store.entries.whereType<UserSaid>(), isEmpty);
        await tester.tap(find.byKey(const Key('chat-confirm-start')));
        await settle(tester);
        expect(app.calls.createRequests, hasLength(1));
      },
    );

    testWidgets(
      'the result bubble: summary, failure sentence, none for cancel; masked; no menu',
      (tester) async {
        await pumpDesign(
          tester,
          seed: [statusEntry('task-1')],
          tasks: [
            CallTask.fromJson(
              ended(summary: '금요일 7시 2명으로 예약했어요. 카드 4111111111111111로 예약금 결제'),
            ),
          ],
        );
        final result = find.byKey(const Key('chat-task-result-task-1'));
        expect(result, findsOneWidget);
        expect(find.textContaining('••••'), findsOneWidget);
        expect(find.textContaining('4111111111111111'), findsNothing);
        expect(
          tester.getRect(result).top,
          greaterThanOrEqualTo(
            tester.getRect(find.byKey(const Key('chat-task-task-1'))).bottom,
          ),
        );
        await tester.longPress(result);
        await settle(tester);
        expect(find.byKey(const Key('chat-entry-delete')), findsNothing);

        await pumpDesign(
          tester,
          seed: [statusEntry('task-1')],
          tasks: [CallTask.fromJson(ended(status: 'failed', result: null))],
        );
        expect(
          find.text('라 파스타 통화를 마치지 못했어요. [다시 걸기]로 다시 해 볼 수 있어요'),
          findsOneWidget,
        );

        await pumpDesign(
          tester,
          seed: [statusEntry('task-1')],
          tasks: [CallTask.fromJson(ended(status: 'canceled', result: null))],
        );
        expect(find.byKey(const Key('chat-task-result-task-1')), findsNothing);
      },
    );

    testWidgets(
      'deleting the card takes the result bubble with it; nothing of it is stored',
      (tester) async {
        final app = await pumpDesign(
          tester,
          seed: [botLine('앞의 말', 3), statusEntry('task-1')],
          tasks: [CallTask.fromJson(ended(summary: '예약했어요'))],
        );
        final stored = app.store.entries
            .map((e) => e.toJson().toString())
            .join();
        for (final text in ['예약했어요', '목표 달성', '통화 1분 46초', '줄 1']) {
          expect(stored.contains(text), isFalse, reason: text);
        }
        final card = find.byKey(const Key('chat-task-task-1'));
        await tester.ensureVisible(card);
        await Scrollable.ensureVisible(tester.element(card), alignment: 0.5);
        await tester.pump();
        await tester.longPress(find.text('라 파스타 통화'));
        await settle(tester);
        await tester.tap(find.byKey(const Key('chat-entry-delete')));
        await settle(tester);
        expect(find.byKey(const Key('chat-task-result-task-1')), findsNothing);
      },
    );
  });

  group(
    'chips from given spans (AC-018, AC-019, owner principle 2026-12-01)',
    () {
      testWidgets(
        'a span on the result becomes a chip; its sheet copies or calls',
        (tester) async {
          final handle = tester.ensureSemantics();
          final written = mockClipboard(tester);
          const summary = '070-4413-9566으로 다시 연락 주세요';
          final app = await pumpDesign(
            tester,
            seed: [statusEntry('task-1')],
            tasks: [
              CallTask.fromJson(
                taskJson(
                  'task-1',
                  status: 'completed',
                  outcome: outcome('success', summary),
                ),
              ),
            ],
            overrides: [
              // What SPEC-SRV-001 will provide; injected here, nothing is found on the device.
              chatEntitySourceProvider.overrideWithValue(
                (text) => [
                  if (text.startsWith('070-4413-9566'))
                    const ChatEntity(
                      kind: ChatEntityKind.phone,
                      start: 0,
                      end: 13,
                      value: '070-4413-9566',
                    ),
                ],
              ),
            ],
          );
          final chip = find.bySemanticsLabel('전화번호 070-4413-9566, 누르면 메뉴');
          expect(chip, findsOneWidget);
          await tester.tap(
            find.descendant(
              of: find.byKey(const Key('chat-task-result-task-1')),
              matching: find.byKey(const Key('chat-token-0')),
            ),
          );
          await settle(tester);
          expect(find.byKey(const Key('chat-token-sheet')), findsOneWidget);
          await tester.tap(find.byKey(const Key('chat-token-copy')));
          await settle(tester);
          expect(written, ['070-4413-9566']);
          await tester.tap(
            find.descendant(
              of: find.byKey(const Key('chat-task-result-task-1')),
              matching: find.byKey(const Key('chat-token-0')),
            ),
          );
          await settle(tester);
          await tester.tap(find.byKey(const Key('chat-token-call')));
          await settle(tester);
          expect(confirmCard, findsOneWidget);
          // The number row shows the chip's number; place and goal are empty fields.
          expect(
            find.descendant(
              of: confirmCard,
              matching: find.text('070-4413-9566'),
            ),
            findsOneWidget,
          );
          expect(
            tester
                .widget<TextField>(find.byKey(const Key('plan-goal-field')))
                .controller!
                .text,
            isEmpty,
          );
          expect(app.calls.createRequests, isEmpty);
          handle.dispose();
        },
      );

      testWidgets('time and amount chips only copy; no spans, no chips', (
        tester,
      ) async {
        await pumpDesign(
          tester,
          seed: [statusEntry('task-1')],
          tasks: [
            CallTask.fromJson(
              taskJson(
                'task-1',
                status: 'completed',
                outcome: outcome('success', '오후 7시 반 예약'),
              ),
            ),
          ],
          overrides: [
            chatEntitySourceProvider.overrideWithValue(
              (text) => [
                if (text.startsWith('오후 7시 반'))
                  const ChatEntity(
                    kind: ChatEntityKind.time,
                    start: 0,
                    end: 7,
                    value: '오후 7시 반',
                  ),
              ],
            ),
          ],
        );
        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('chat-task-result-task-1')),
            matching: find.byKey(const Key('chat-token-0')),
          ),
        );
        await settle(tester);
        expect(find.byKey(const Key('chat-token-copy')), findsOneWidget);
        expect(find.byKey(const Key('chat-token-call')), findsNothing);
      });

      testWidgets('without a source nothing in free text is a chip', (
        tester,
      ) async {
        await pumpDesign(
          tester,
          seed: [statusEntry('task-1')],
          tasks: [
            CallTask.fromJson(
              taskJson(
                'task-1',
                status: 'completed',
                outcome: outcome('success', '070-4413-9566으로 연락'),
              ),
            ),
          ],
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('chat-task-result-task-1')),
            matching: find.byKey(const Key('chat-token-0')),
          ),
          findsNothing,
        );
      });
    },
  );

  group('approvals and cards (AC-013)', () {
    Map<String, dynamic> approval(String id) => {
      ...pendingApproval(id: id, seconds: 120),
      // SPEC-AGENT-001 D-D: no kind is button-only now; a kind voice may approve keeps this voice test.
      'kind': 'booking_confirm',
    };

    /// Two chat tasks on a call; their approvals arrive while the conversation is open, task-1's first.
    Future<DesignApp> twoApprovals(
      WidgetTester tester, {
      List<StoredChatEntry> before = const [],
    }) async {
      final app = await pumpDesign(
        tester,
        // SPEC-CHAT-003: taller by the floating tab pill, so both cards stay in the list's built area.
        size: const Size(390, 920),
        seed: [
          ...before,
          statusEntry('task-1', minutesAgo: 2),
          statusEntry('task-2', name: '파스타 하우스'),
        ],
        tasks: [
          CallTask.fromJson(taskJson('task-1')),
          CallTask.fromJson(taskJson('task-2', name: '파스타 하우스')),
        ],
      );
      await emit(
        tester,
        app,
        taskJson('task-1', approvals: [approval('approval-1')]),
      );
      await emit(
        tester,
        app,
        taskJson(
          'task-2',
          name: '파스타 하우스',
          approvals: [approval('approval-2')],
        ),
      );
      await settle(tester);
      return app;
    }

    testWidgets(
      'both cards are marked; [승인하러 가기] brings the other approval up with focus and one alert',
      (tester) async {
        final handle = tester.ensureSemantics();
        await twoApprovals(tester);
        expect(
          find.byKey(const Key('chat-approval-approval-1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('chat-task-approval-task-1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('chat-task-approval-task-2')),
          findsOneWidget,
        );
        tester.takeAnnouncements();
        await tapAndSettle(
          tester,
          find.byKey(const Key('chat-task-approval-task-2')),
        );
        expect(
          find.byKey(const Key('chat-approval-approval-2')),
          findsOneWidget,
        );
        expect(find.text('다른 승인 요청 1개가 기다려요'), findsOneWidget);
        final focus = FocusManager.instance.primaryFocus;
        expect(focus?.context?.widget.key, const Key('chat-approval-focus'));
        final alerts = tester.takeAnnouncements().where(
          (a) => a.message.startsWith('승인 요청: 파스타 하우스'),
        );
        expect(alerts, hasLength(1));
        expect(alerts.single.assertiveness, Assertiveness.assertive);
        await tapAndSettle(
          tester,
          find.byKey(const Key('chat-task-approval-task-2')),
        );
        expect(
          tester.takeAnnouncements().where(
            (a) => a.message.startsWith('승인 요청'),
          ),
          isEmpty,
        );
        handle.dispose();
      },
    );

    // Sync audit 1 S2 (REQ-013): [승인하러 가기] highlights the slot card once; the highlight clears.
    BoxBorder? highlight(WidgetTester tester) =>
        (tester
                    .widget<AnimatedContainer>(
                      find.byKey(const Key('chat-approval-highlight')),
                    )
                    .foregroundDecoration
                as BoxDecoration?)
            ?.border;

    for (final reduce in [false, true]) {
      testWidgets(
        '[승인하러 가기] highlights the slot card once (reduce motion: $reduce)',
        (tester) async {
          await twoApprovals(tester);
          if (reduce) {
            tester.platformDispatcher.accessibilityFeaturesTestValue =
                const FakeAccessibilityFeatures(disableAnimations: true);
            await tester.pump();
          }
          expect(highlight(tester), isNull);
          await tapAndSettle(
            tester,
            find.byKey(const Key('chat-task-approval-task-2')),
          );
          expect(highlight(tester), isNotNull);
          final frame = tester.widget<AnimatedContainer>(
            find.byKey(const Key('chat-approval-highlight')),
          );
          expect(frame.duration, reduce ? Duration.zero : isNot(Duration.zero));
          await tester.pump(const Duration(seconds: 2));
          await tester.pump(const Duration(milliseconds: 400));
          expect(highlight(tester), isNull);
        },
      );
    }

    testWidgets(
      'the header of the slot card brings an off-screen card into view',
      (tester) async {
        await twoApprovals(tester, before: longHistory(60));
        final position = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        await tapAndSettle(
          tester,
          find.byKey(const Key('chat-task-approval-task-2')),
        );
        position.jumpTo(0);
        await tester.pump();
        await tester.pump();
        expect(
          find.byKey(const Key('chat-task-task-2')).hitTestable(),
          findsNothing,
        );
        await tester.tap(find.byKey(const Key('chat-approval-task')));
        await settle(tester);
        await tester.pump();
        expect(
          find.byKey(const Key('chat-task-task-2')).hitTestable(),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'an approval of a task outside the conversation: the header does nothing',
      (tester) async {
        await pumpDesign(
          tester,
          seed: [botLine('다른 말', 1)],
          tasks: [
            CallTask.fromJson(
              taskJson('task-3', approvals: [approval('approval-3')]),
            ),
          ],
        );
        ProviderScope.containerOf(tester.element(find.byType(CallMateApp)))
            .read(chatApprovalFocusProvider.notifier)
            .set((taskId: 'task-3', approvalId: 'approval-3'));
        await settle(tester);
        expect(
          find.byKey(const Key('chat-approval-approval-3')),
          findsOneWidget,
        );
        final before = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position
            .pixels;
        await tester.tap(find.byKey(const Key('chat-approval-task')));
        await settle(tester);
        expect(
          tester
              .state<ScrollableState>(find.byType(Scrollable).first)
              .position
              .pixels,
          before,
        );
      },
    );

    testWidgets('spoken approval: two approvals stay tooMany whenever', (
      tester,
    ) async {
      final app = await twoApprovals(tester);
      await tapAndSettle(
        tester,
        find.byKey(const Key('chat-task-approval-task-2')),
      );
      final start = tester.binding.clock.now();
      Future<void> at(int ms) async {
        final passed = tester.binding.clock
            .now()
            .difference(start)
            .inMilliseconds;
        if (ms > passed) {
          await tester.pump(Duration(milliseconds: ms - passed));
        }
      }

      await at(1000);
      await sendText(tester, '승인');
      await at(2100);
      await sendText(tester, '승인');
      expect(app.calls.decisions, isEmpty);
      expect(find.text('승인 요청이 여러 개예요. 카드의 [승인]을 눌러 주세요'), findsNWidgets(2));
    });

    testWidgets(
      'spoken approval: one left — 2 seconds from the press, not restarted',
      (tester) async {
        final app = await twoApprovals(tester);
        await tester.pump(const Duration(seconds: 3));
        await tapAndSettle(
          tester,
          find.byKey(const Key('chat-task-approval-task-2')),
        );
        final pressed = tester.binding.clock.now().subtract(
          const Duration(milliseconds: 800),
        );
        await emit(
          tester,
          app,
          taskJson(
            'task-1',
            approvals: [
              {...approval('approval-1'), 'status': 'expired'},
            ],
          ),
        );
        Future<void> at(int ms) async {
          final passed = tester.binding.clock
              .now()
              .difference(pressed)
              .inMilliseconds;
          if (ms > passed) {
            await tester.pump(Duration(milliseconds: ms - passed));
          }
        }

        expect(
          find.byKey(const Key('chat-approval-approval-2')),
          findsOneWidget,
        );
        await at(1000);
        await tester.enterText(
          find.byKey(const Key('home-intake-field')),
          '승인',
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('home-intake-send')));
        await tester.pump();
        expect(app.calls.decisions, isEmpty);
        // The refusal is added to the conversation (the list may not have built that far yet).
        expect(
          app.store.entries.whereType<AssistantSaid>().last.text,
          '방금 온 승인 요청이에요. 카드를 확인하고 다시 말해 주세요',
        );
        await at(2100);
        await tester.enterText(
          find.byKey(const Key('home-intake-field')),
          '승인',
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('home-intake-send')));
        await settle(tester);
        expect(app.calls.decisions, hasLength(1));
        expect(app.calls.decisions.single.approvalId, 'approval-2');
      },
    );

    testWidgets('once answered the mark and the button go', (tester) async {
      final app = await pumpDesign(
        tester,
        seed: [statusEntry('task-1')],
        tasks: [
          CallTask.fromJson(
            taskJson('task-1', approvals: [approval('approval-1')]),
          ),
        ],
      );
      expect(
        find.byKey(const Key('chat-task-approval-task-1')),
        findsOneWidget,
      );
      await emit(
        tester,
        app,
        taskJson(
          'task-1',
          approvals: [
            {...approval('approval-1'), 'status': 'approved'},
          ],
        ),
      );
      expect(find.byKey(const Key('chat-task-approval-task-1')), findsNothing);
    });
  });

  group('the end-of-call announcement (AC-017)', () {
    testWidgets(
      'once, with the result; none without a result mark; none for tasks ended before',
      (tester) async {
        final handle = tester.ensureSemantics();
        final app = await pumpDesign(
          tester,
          seed: [
            statusEntry('task-1'),
            statusEntry('task-2', name: '파스타 하우스'),
          ],
          tasks: [
            CallTask.fromJson(taskJson('task-1')),
            CallTask.fromJson(
              taskJson('task-2', name: '파스타 하우스', status: 'completed'),
            ),
          ],
        );
        tester.takeAnnouncements();
        await emit(tester, app, taskJson('task-1', lines: 2));
        expect(
          tester.takeAnnouncements().where(
            (a) => a.message.contains('통화가 끝났어요'),
          ),
          isEmpty,
        );
        final done = taskJson(
          'task-1',
          status: 'completed',
          outcome: outcome('success'),
        );
        await emit(tester, app, done);
        await emit(tester, app, {...done, 'version': _version++});
        final ends = tester
            .takeAnnouncements()
            .where((a) => a.message.contains('통화가 끝났어요'))
            .toList();
        expect(ends.map((a) => a.message), ['라 파스타 통화가 끝났어요. 목표 달성']);
        expect(ends.single.assertiveness, Assertiveness.polite);
        handle.dispose();
      },
    );

    testWidgets('without a result the sentence ends at the name', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final app = await pumpDesign(
        tester,
        seed: [statusEntry('task-1')],
        tasks: [CallTask.fromJson(taskJson('task-1'))],
      );
      tester.takeAnnouncements();
      await emit(tester, app, taskJson('task-1', status: 'canceled'));
      expect(
        tester
            .takeAnnouncements()
            .where((a) => a.message.contains('통화가 끝났어요'))
            .map((a) => a.message),
        ['라 파스타 통화가 끝났어요'],
      );
      handle.dispose();
    });
  });
}
