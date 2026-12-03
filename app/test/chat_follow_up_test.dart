// SPEC-CHAT-003 M5: the result block (AC-011, AC-012), the chip row (AC-013) and what each chip does
// (AC-014 calendar, AC-015 call again, AC-016 share, AC-017 map).
import 'dart:convert';

import 'package:callmate/features/calls/presentation/widgets/follow_up_actions.dart';
import 'package:callmate/core/chat/conversation_store.dart';
import 'package:callmate/shell/routine_feed.dart' show urlOpenerProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'chat_design_test.dart' show DesignApp, pumpDesign;
import 'follow_up_test.dart' show FakeFollowUpService;
import 'support/fake_connections.dart';
import 'support/fake_url_opener.dart';
import 'support/shell_support.dart';

Map<String, dynamic> resultOutcome({
  String result = 'success',
  List<String>? keyFacts,
  List<String> followUps = const ['서류 챙기기', '예약 하루 전 확인 전화'],
  List<Map<String, Object?>>? nextActions = const [
    {'kind': 'call_again_changed', 'label': '확인 전화 다시 걸기', 'followUp': 1},
  ],
  bool appointment = true,
}) => {
  'result': result,
  'source': result == 'unverified' ? 'heuristic' : 'llm',
  'summary': '12월 5일 오후 3시로 예약했어요.',
  'keyFacts':
      keyFacts ?? ['진료비 약 3만 원', '주차 2시간 무료', '담당 김 선생님', '신분증 필요', '30분 전 도착'],
  'followUps': followUps,
  if (appointment)
    'appointment': {
      'title': '강남치과 진료',
      'startsAt': '2026-12-05T15:00:00+09:00',
    },
  'nextActions': ?nextActions,
};

CallTask done(
  Map<String, dynamic> outcome, {
  String id = 'x',
  String? targetKind = 'business',
}) => CallTask.fromJson({
  ...shellTaskJson(id, '강남치과', status: 'completed', outcome: outcome),
  'targetKind': ?targetKind,
  'phoneNumber': '+8225551234',
  'endedAt': shellNow.toIso8601String(),
});

ChatTaskStatus statusOf(String taskId) => ChatTaskStatus(
  id: 'entry-$taskId',
  createdAt: shellNow.subtract(const Duration(minutes: 1)),
  taskId: taskId,
  targetName: '강남치과',
);

Finder inBlock(String id, Finder f) => find.descendant(
  of: find.byKey(Key('chat-task-result-block-$id')),
  matching: f,
);

Key chip(String wire) => Key('chat-chip-$wire');

class Fakes {
  final service = FakeFollowUpService();
  final opener = FakeUrlOpener();
  // One busy hour tomorrow, so a business call carries busy ranges (sync audit 1 M1).
  final device = ScriptedCalendar(
    status: PermissionView.granted,
    items: [
      CalendarEventView(
        start: shellNow.add(const Duration(days: 1)),
        end: shellNow.add(const Duration(days: 1, hours: 1)),
        title: '팀 회의',
      ),
    ],
  );
}

/// A practice server that takes busy ranges (`busy_times`).
const busyServer = ServerInfo(
  realCalls: false,
  brain: 'heuristic',
  features: {'idempotency', 'busy_times'},
);

Future<(DesignApp, Fakes)> pumpResult(
  WidgetTester tester,
  CallTask task, {
  bool calendar = true,
  Map<String, Object> prefs = const {},
  ServerInfo? server,
  Size size = const Size(420, 1600),
  double textScale = 1,
}) async {
  final fakes = Fakes();
  final app = await pumpDesign(
    tester,
    textScale: textScale,
    setup: server == null ? null : (calls) => calls.serverInfoValue = server,
    size: size,
    tasks: [task],
    seed: [statusOf(task.id)],
    prefs: {
      'requesterName': '김민수',
      'trustNoticeAcknowledged': true,
      if (calendar) 'connections.deviceCalendar.enabled': true,
      ...prefs,
    },
    overrides: [
      followUpServiceProvider.overrideWithValue(fakes.service),
      urlOpenerProvider.overrideWithValue(fakes.opener),
    ],
    device: fakes.device,
  );
  return (app, fakes);
}

void main() {
  setUpAll(() => initializeDateFormatting('ko'));

  group('AC-011 the result block', () {
    testWidgets('appointment, three facts and more, the unpaired to-do', (
      tester,
    ) async {
      await pumpResult(tester, done(resultOutcome()));
      expect(
        inBlock('x', find.text('약속 · 12월 5일 (토) 오후 3:00')),
        findsOneWidget,
      );
      for (final fact in ['진료비 약 3만 원', '주차 2시간 무료', '담당 김 선생님']) {
        expect(inBlock('x', find.text('• $fact')), findsOneWidget);
      }
      expect(inBlock('x', find.text('• 신분증 필요')), findsNothing);
      expect(inBlock('x', find.text('+2개 더')), findsOneWidget);
      expect(inBlock('x', find.text('• 서류 챙기기')), findsOneWidget);
      expect(inBlock('x', find.text('• 예약 하루 전 확인 전화')), findsNothing);
    });

    testWidgets('without a pairing both to-dos stay (no text compare)', (
      tester,
    ) async {
      await pumpResult(
        tester,
        done(
          resultOutcome(
            nextActions: const [
              {'kind': 'call_again_changed', 'label': '확인 전화 다시 걸기'},
            ],
          ),
        ),
      );
      expect(inBlock('x', find.text('• 서류 챙기기')), findsOneWidget);
      expect(inBlock('x', find.text('• 예약 하루 전 확인 전화')), findsOneWidget);
    });

    testWidgets('unverified line, masked card numbers', (tester) async {
      await pumpResult(
        tester,
        done(
          resultOutcome(
            result: 'unverified',
            keyFacts: ['카드 1234 5678 9012 3456로 결제'],
            appointment: false,
            nextActions: null,
          ),
        ),
      );
      expect(
        inBlock('x', find.text('자동 요약이라 목표를 이뤘는지 확인하지 못했어요')),
        findsOneWidget,
      );
      expect(find.textContaining('1234 5678 9012 3456'), findsNothing);
    });

    testWidgets('a failure without an outcome draws no block', (tester) async {
      await pumpResult(
        tester,
        CallTask.fromJson(
          shellTaskJson('x', '강남치과', status: 'failed', transcript: false),
        ),
      );
      expect(find.byKey(const Key('chat-task-result-block-x')), findsNothing);
    });
  });

  group('AC-012 nothing of the result is stored', () {
    testWidgets('the stored entry keeps only the id and the name', (
      tester,
    ) async {
      final (app, _) = await pumpResult(tester, done(resultOutcome()));
      final stored = jsonEncode([
        for (final e in app.store.entries) e.toJson(),
      ]);
      expect(stored, contains('"taskId":"x"'));
      for (final secret in ['진료비', '확인 전화 다시 걸기', '예약했어요']) {
        expect(stored, isNot(contains(secret)), reason: secret);
      }
    });
  });

  group('AC-013 the chip row', () {
    testWidgets('the server chip, then the fixed row-end buttons', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpResult(tester, done(resultOutcome()));
      expect(find.byKey(chip('call_again_changed')), findsOneWidget);
      expect(find.text('확인 전화 다시 걸기'), findsOneWidget);
      expect(find.bySemanticsLabel('확인 전화 다시 걸기, 단추'), findsOneWidget);
      expect(find.byKey(const Key('chat-task-redial-x')), findsOneWidget);
      expect(find.byKey(const Key('chat-task-detail-x')), findsOneWidget);
      handle.dispose();
    });

    // Sync audit 1 N1: the chip text goes through the same card-number mask as the block lines.
    testWidgets('a card number in a server label is masked on the chip', (
      tester,
    ) async {
      await pumpResult(
        tester,
        done(
          resultOutcome(
            nextActions: const [
              {'kind': 'share_result', 'label': '카드 1234 5678 9012 3456'},
            ],
          ),
        ),
      );
      expect(find.textContaining('1234 5678 9012 3456'), findsNothing);
      expect(
        find.text(maskCardNumbersForDisplay('카드 1234 5678 9012 3456')),
        findsOneWidget,
      );
    });

    testWidgets('no server list: the structural chips', (tester) async {
      await pumpResult(tester, done(resultOutcome(nextActions: null)));
      expect(find.byKey(chip('add_calendar')), findsOneWidget);
      expect(find.byKey(chip('share_result')), findsOneWidget);
    });
  });

  group('AC-014 calendar', () {
    testWidgets('connected: preview first; [추가] adds once and leaves a line', (
      tester,
    ) async {
      final (app, fakes) = await pumpResult(
        tester,
        done(resultOutcome(nextActions: null)),
      );
      await tapAndSettle(tester, find.byKey(chip('add_calendar')));
      expect(find.byKey(const Key('calendar-add-sheet')), findsOneWidget);
      expect(fakes.device.inserted, isEmpty);
      await tapAndSettle(tester, find.byKey(const Key('calendar-add')));
      expect(fakes.device.inserted, hasLength(1));
      Navigator.of(tester.element(find.byKey(const Key('calendar-add-sheet'))))
          .pop();
      await settle(tester);
      expect(
        app.chat.state.entries.whereType<Summary>().map((s) => s.text),
        contains('캘린더에 일정을 넣었어요'),
      );
      expect(find.text('캘린더에 넣음'), findsOneWidget);
    });

    testWidgets('not connected: connect or get the file', (tester) async {
      final (_, fakes) = await pumpResult(
        tester,
        done(resultOutcome(nextActions: null)),
        calendar: false,
      );
      await tapAndSettle(tester, find.byKey(chip('add_calendar')));
      expect(find.byKey(const Key('chat-no-calendar-connect')), findsOneWidget);
      await tapAndSettle(tester, find.byKey(const Key('chat-no-calendar-ics')));
      expect(fakes.service.sharedFiles.single.mimeType, 'text/calendar');
    });
  });

  group('AC-015 call again', () {
    // Sync audit 1 M1: the request that leaves keeps the callee kind on both chat paths; a person call never
    // carries busy ranges, a business call still does.
    for (final path in ['redial', 'changed']) {
      for (final kind in [TargetKind.person, TargetKind.business]) {
        testWidgets('$path, ${kind.name}: the request keeps the kind', (
          tester,
        ) async {
          final (app, _) = await pumpResult(
            tester,
            done(resultOutcome(), targetKind: kind.name),
            prefs: const {'callStartMode': 'confirm'},
            server: busyServer,
          );
          await tapAndSettle(
            tester,
            find.byKey(
              path == 'redial'
                  ? const Key('chat-task-redial-x')
                  : chip('call_again_changed'),
            ),
          );
          await tapAndSettle(
            tester,
            find.byKey(const Key('chat-confirm-start')),
          );
          final sent = app.calls.createRequests.single;
          expect(sent.targetKind, kind);
          if (kind == TargetKind.person) {
            expect(sent.busyTimes, isNull);
          } else {
            expect(sent.busyTimes, isNotEmpty);
          }
        });
      }
    }

    testWidgets('[자세히 보기] to the plan card keeps a person a person', (
      tester,
    ) async {
      final (app, _) = await pumpResult(
        tester,
        done(resultOutcome(), targetKind: 'person'),
        prefs: const {'callStartMode': 'confirm'},
        server: busyServer,
      );
      await tapAndSettle(tester, find.byKey(const Key('chat-task-redial-x')));
      await tapAndSettle(tester, find.byKey(const Key('chat-confirm-detail')));
      expect(appRouter(tester).state.uri.path, '/plan');
      await tapAndSettle(tester, find.byKey(const Key('plan-start')));
      final sent = app.calls.createRequests.single;
      expect(sent.targetKind, TargetKind.person);
      expect(sent.busyTimes, isNull);
    });

    testWidgets('[다시 걸기]: a confirm card, nothing created', (tester) async {
      final (app, _) = await pumpResult(tester, done(resultOutcome()));
      await tapAndSettle(tester, find.byKey(const Key('chat-task-redial-x')));
      expect(find.byKey(const Key('chat-confirm')), findsOneWidget);
      expect(app.calls.createRequests, isEmpty);
    });

    testWidgets('[조건 바꿔 다시]: the goal field open, the cursor at its end', (
      tester,
    ) async {
      final (app, _) = await pumpResult(tester, done(resultOutcome()));
      await tapAndSettle(tester, find.byKey(chip('call_again_changed')));
      final field = tester.widget<TextField>(
        find.byKey(const Key('plan-goal-field')),
      );
      final text = field.controller!.text;
      expect(field.controller!.selection.baseOffset, text.length);
      expect(app.calls.createRequests, isEmpty);
    });

    testWidgets('a person stays a person in the new draft', (tester) async {
      final (app, _) = await pumpResult(
        tester,
        done(resultOutcome(), targetKind: 'person'),
      );
      await tapAndSettle(tester, find.byKey(const Key('chat-task-redial-x')));
      final pending = app.chat.state.pending;
      expect(pending, isA<ConfirmPrompt>());
      // Sync audit 1 S1: the kind sits on the prompt too, and the request that leaves carries it.
      expect((pending! as ConfirmPrompt).targetKind, TargetKind.person);
      await tapAndSettle(tester, find.byKey(const Key('chat-confirm-start')));
      expect(app.calls.createRequests.single.targetKind, TargetKind.person);
    });
  });

  group('AC-016 share', () {
    testWidgets('the notice once, the masked text, again after clear all', (
      tester,
    ) async {
      final (app, fakes) = await pumpResult(
        tester,
        done(
          resultOutcome(
            keyFacts: ['카드 1234 5678 9012 3456로 결제'],
            nextActions: null,
          ),
        ),
      );
      await tapAndSettle(tester, find.byKey(chip('share_result')));
      expect(find.byKey(const Key('chat-share-notice')), findsOneWidget);
      expect(fakes.service.sharedTexts, hasLength(1));
      expect(
        fakes.service.sharedTexts.single,
        isNot(contains('1234 5678 9012 3456')),
      );
      expect(fakes.service.sharedTexts.single, contains('전화 02-555-1234'));
      await tapAndSettle(tester, find.byKey(chip('share_result')));
      expect(fakes.service.sharedTexts, hasLength(2));
      expect(app.preferences.getBool('chat.shareNoticeSeen'), isTrue);
      app.container.read(chatHistoryProvider).clearAll();
      await settle(tester);
      expect(app.preferences.getBool('chat.shareNoticeSeen'), isNull);
    });
  });

  group('AC-017 map', () {
    testWidgets('a business opens the map search by name', (tester) async {
      final (_, fakes) = await pumpResult(
        tester,
        done(
          resultOutcome(
            nextActions: const [
              {'kind': 'open_map', 'label': '지도에서 보기'},
            ],
          ),
        ),
      );
      await tapAndSettle(tester, find.byKey(chip('open_map')));
      expect(
        fakes.opener.opened.single,
        contains('map.kakao.com/link/search/'),
      );
      expect(Uri.decodeFull(fakes.opener.opened.single), contains('강남치과'));
    });

    testWidgets('a person: no map chip even when the server sent one', (
      tester,
    ) async {
      await pumpResult(
        tester,
        done(
          resultOutcome(
            nextActions: const [
              {'kind': 'open_map', 'label': '지도에서 보기'},
            ],
          ),
          targetKind: 'person',
        ),
      );
      expect(find.byKey(chip('open_map')), findsNothing);
    });
  });

  // AC-025: the guidelines with the pill, the pinned line and the chips on the dark chat theme.
  group('AC-025 accessibility', () {
    testWidgets('tap targets and contrast with the pill, line and chips', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpDesign(
        tester,
        tasks: [done(resultOutcome(nextActions: null)), shellTask('o', '헤어살롱')],
        seed: [statusOf('x')],
      );
      expect(find.byKey(const Key('chat-pinned-bar')), findsOneWidget);
      expect(find.byKey(chip('share_result')), findsOneWidget);
      for (final guideline in [
        androidTapTargetGuideline,
        iOSTapTargetGuideline,
        textContrastGuideline,
      ]) {
        await expectLater(tester, meetsGuideline(guideline));
      }
      handle.dispose();
    });

    testWidgets('360 wide at 1.5x: the chip row wraps, nothing overflows', (
      tester,
    ) async {
      await pumpDesign(
        tester,
        size: const Size(360, 640),
        textScale: 1.5,
        tasks: [
          done(
            resultOutcome(
              nextActions: const [
                {'kind': 'add_calendar', 'label': '12월 5일 캘린더에 넣기'},
                {'kind': 'share_result', 'label': '결과 공유'},
                {'kind': 'open_map', 'label': '지도에서 보기'},
              ],
            ),
          ),
        ],
        seed: [statusOf('x')],
      );
      expect(tester.takeException(), isNull);
      final chips = [
        for (final wire in ['add_calendar', 'share_result', 'open_map'])
          tester.getRect(find.byKey(chip(wire))),
      ];
      expect(chips.map((r) => r.top).toSet().length, greaterThan(1));
      for (final r in chips) {
        expect(r.right, lessThanOrEqualTo(360));
      }
    });
  });
}
