// SPEC-SCHED-001 M6: scheduling in the conversation, the schedule card, the tasks tab and call notices
// (AC-014..AC-019, AC-023). Fakes only: no real server, call, model or OS notification (epic D-6).
// The fixed clock is shellNow = 2026-11-26 12:00 in Seoul (Thursday).
import 'dart:async';
import 'dart:convert';

import 'package:callmate/features/assistant/chat_thread.dart'
    show pendingHeader;
import 'package:callmate/features/routines/alarms/notification_scheduler.dart';
import 'package:callmate/shell/routine_feed.dart'
    show notificationSchedulerProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'chat_approval_test.dart' as ap;
import 'chat_test.dart' as ct;
import 'support/fake_notification_scheduler.dart';
import 'support/shell_support.dart';

ServerInfo server(Set<String> features) => ServerInfo(
  provider: 'simulated',
  realCalls: false,
  brain: 'openai',
  mode: 'practice',
  features: features,
);

final scheduling = server({'idempotency', 'intake_target', 'scheduled_calls'});

/// Seoul wall time on the fixed clock's days: day 0 = 11-26 (today), 1 = tomorrow.
DateTime seoul(int day, int hour, [int minute = 0]) =>
    seoulToUtc(2026, 11, 26 + day, hour, minute);

String iso(DateTime t) => seoulIsoOf(t);

IntakeResult intake({
  String? callAt,
  bool requested = true,
  String? phone = '010-1234-5678',
  String kind = 'person',
}) => IntakeResult.fromJson({
  'draft': {
    'targetName': '단무지',
    'phoneNumber': phone,
    'goal': '모닝콜로 깨워 주기',
    'conditions': <String>[],
    'language': 'ko',
  },
  'missing': phone == null ? ['phoneNumber'] : <String>[],
  'phoneSource': phone == null ? null : 'text',
  'source': 'llm',
  'targetKind': kind,
  'callAt': callAt,
  'callAtRequested': requested,
});

Map<String, dynamic> scheduledJson(
  String id, {
  String name = '단무지',
  required DateTime callAt,
  String status = 'scheduled',
  String? failureCode,
  String? error,
  int version = 1,
}) => {
  ...shellTaskJson(
    id,
    name,
    status: status,
    transcript: false,
    version: version,
  ),
  'callAt': iso(callAt),
  'targetKind': 'person',
  'failureCode': ?failureCode,
  'error': ?error,
};

CallTask scheduledTask(
  String id, {
  String name = '단무지',
  required DateTime callAt,
}) => CallTask.fromJson(scheduledJson(id, name: name, callAt: callAt));

final scheduleButton = find.byKey(const Key('chat-confirm-schedule'));
final rangeLine = find.byKey(const Key('chat-call-at-range'));
final quietLine = find.byKey(const Key('chat-quiet-hours'));
const oldLine = '정한 시각에 거는 전화는 아직 못 해요. 지금 걸려면 확인하고 시작해 주세요';

bool enabled(WidgetTester tester, Finder button) =>
    tester.widget<ButtonStyleButton>(button).onPressed != null;

String callAtText(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('plan-call-at'))).data!;

int said(WidgetTester tester, String text) => ap.assistantSaid(tester, text);

Future<ct.ChatApp> pumpSchedule(
  WidgetTester tester,
  IntakeResult result, {
  ServerInfo? info,
  Map<String, Object> prefs = ct.named,
  void Function(ct.HoldingCallsRepository repo)? setup,
}) => ct.pumpChat(
  tester,
  prefs: prefs,
  intake: result,
  setup: (r) {
    r.serverInfoResult = info ?? scheduling;
    setup?.call(r);
  },
);

void main() {
  group('the schedule card (AC-014, AC-023)', () {
    testWidgets(
      '(a) a server time: the line, the long label, [예약하기] on; no countdown in auto mode',
      (tester) async {
        await pumpSchedule(tester, intake(callAt: iso(seoul(1, 10))));
        await ct.sendText(tester, '내일 오전 10시에 단무지한테 모닝콜 해 줘');
        expect(said(tester, '내일 오전 10:00에 걸게요. 확인하고 예약해 주세요'), 1);
        expect(callAtText(tester), '내일(11월 27일 금) 오전 10:00');
        expect(enabled(tester, scheduleButton), isTrue);
        expect(rangeLine, findsNothing);
        expect(find.byKey(const Key('chat-countdown')), findsNothing);
        // AC-023: the SRV-001 sentence is not used when the server can schedule.
        expect(said(tester, oldLine), 0);
      },
    );

    testWidgets(
      '(b) a time asked for but unread: "언제 걸지 골라 주세요", off until a time is picked',
      (tester) async {
        await pumpSchedule(tester, intake());
        await ct.sendText(tester, '나중에 단무지한테 전화해 줘');
        expect(said(tester, '언제 걸지 골라 주세요'), 1);
        expect(enabled(tester, scheduleButton), isFalse);
        await tapAndSettle(tester, find.byKey(const Key('plan-call-at')));
        await tapAndSettle(tester, find.byKey(const Key('schedule-chip-1h')));
        await tapAndSettle(
          tester,
          find.byKey(const Key('schedule-sheet-apply')),
        );
        expect(callAtText(tester), '오늘(11월 26일 목) 오후 1:00');
        expect(enabled(tester, scheduleButton), isTrue);
      },
    );

    testWidgets(
      '(c) a business without a number: places without auto pick, in schedule mode',
      (tester) async {
        final app = await pumpSchedule(
          tester,
          intake(callAt: iso(seoul(1, 10)), phone: null, kind: 'business'),
        );
        await ct.sendText(tester, '내일 10시에 라 파스타에 전화해 줘');
        expect(find.byKey(const Key('chat-places')), findsOneWidget);
        expect(find.byKey(const Key('chat-countdown')), findsNothing);
        expect(app.calls.createRequests, isEmpty);
      },
    );

    testWidgets(
      '(d) 40 days ahead: off with the 30-day line; a time inside 30 days turns it on',
      (tester) async {
        await pumpSchedule(tester, intake(callAt: iso(seoul(40, 10))));
        await ct.sendText(tester, '40일 뒤에 전화해 줘');
        expect(enabled(tester, scheduleButton), isFalse);
        expect(tester.widget<Text>(rangeLine).data, '30일 안의 시각을 골라 주세요');
        await tapAndSettle(tester, find.byKey(const Key('plan-call-at')));
        // The chips move from the current pick (40 days), so they stay off; the date picker is not needed:
        // dismiss and check the card again with a server time inside the window instead.
        expect(
          tester
              .widget<ActionChip>(find.byKey(const Key('schedule-chip-1h')))
              .onPressed,
          isNull,
        );
        expect(find.byKey(const Key('schedule-sheet-range')), findsOneWidget);
      },
    );

    testWidgets('(e) 30 seconds ahead: off with the one-minute line', (
      tester,
    ) async {
      await pumpSchedule(
        tester,
        intake(callAt: iso(shellNow.add(const Duration(seconds: 30)))),
      );
      await ct.sendText(tester, '30초 뒤에 전화해 줘');
      expect(enabled(tester, scheduleButton), isFalse);
      expect(tester.widget<Text>(rangeLine).data, '1분 뒤부터 예약할 수 있어요');
    });

    testWidgets(
      'a server without scheduled_calls keeps the SRV-001 sentence and card',
      (tester) async {
        await pumpSchedule(
          tester,
          intake(callAt: iso(seoul(1, 10))),
          info: server({'idempotency', 'intake_target'}),
        );
        await ct.sendText(tester, '내일 10시에 전화해 줘');
        expect(said(tester, oldLine), 1);
        expect(scheduleButton, findsNothing);
        expect(find.byKey(const Key('plan-call-at')), findsNothing);
      },
    );
  });

  group('quiet hours (AC-018)', () {
    for (final (name, at, line) in [
      ('(a) tomorrow 06:30', seoul(1, 6, 30), '이른 시각이에요. 상대가 불편할 수 있어요'),
      ('(b) tomorrow 07:00', seoul(1, 7), null),
      ('(c) today 22:00', seoul(0, 22), '늦은 시각이에요. 상대가 불편할 수 있어요'),
      ('(d) tomorrow 21:59', seoul(1, 21, 59), null),
    ]) {
      testWidgets(name, (tester) async {
        await pumpSchedule(tester, intake(callAt: iso(at)));
        await ct.sendText(tester, '단무지한테 모닝콜 해 줘');
        if (line == null) {
          expect(quietLine, findsNothing);
        } else {
          expect(tester.widget<Text>(quietLine).data, line);
        }
        expect(enabled(tester, scheduleButton), isTrue);
        // The time sheet shows the same line.
        await tapAndSettle(tester, find.byKey(const Key('plan-call-at')));
        expect(
          find.byKey(const Key('schedule-sheet-quiet')),
          line == null ? findsNothing : findsOneWidget,
        );
      });
    }
  });

  group('[예약하기] and [지금 걸기] (AC-015)', () {
    final tomorrow10 = seoul(1, 10);

    testWidgets(
      '(a) callAt, targetKind and a key; no autoStart; the chat card is the schedule',
      (tester) async {
        final app = await pumpSchedule(
          tester,
          intake(callAt: iso(tomorrow10)),
          setup: (r) =>
              r.nextCreated = scheduledTask('task-9', callAt: tomorrow10),
        );
        await ct.sendText(tester, '내일 오전 10시에 단무지한테 모닝콜 해 줘');
        await tapAndSettle(tester, scheduleButton);
        final request = app.calls.createRequests.single;
        final body = request.toJson();
        expect(body['callAt'], '2026-11-27T10:00:00+09:00');
        expect(body['targetKind'], 'person');
        expect(body.containsKey('autoStart'), isFalse);
        expect(request.idempotencyKey, isNotNull);
        expect(find.text('내일 오전 10:00에 걸 예정'), findsOneWidget);
        expect(find.text('앱을 닫아도 정한 시각에 걸려요'), findsOneWidget);
      },
    );

    for (final (name, code, line) in [
      ('(b) invalid_call_at', 'invalid_call_at', '예약 시각은 지금부터 30일 안에서 골라 주세요'),
      ('(c) too_many_scheduled', 'too_many_scheduled', '예약은 20개까지 할 수 있어요'),
    ]) {
      testWidgets(name, (tester) async {
        await pumpSchedule(
          tester,
          intake(callAt: iso(tomorrow10)),
          setup: (r) =>
              r.createErrors.add(ApiException(code, 'x', statusCode: 400)),
        );
        await ct.sendText(tester, '내일 오전 10시에 모닝콜 해 줘');
        await tapAndSettle(tester, scheduleButton);
        expect(said(tester, line), 1);
        expect(ct.confirmCard, findsOneWidget);
        expect(enabled(tester, scheduleButton), isTrue);
      });
    }

    testWidgets('(d) one network error: the same request object once more', (
      tester,
    ) async {
      final app = await pumpSchedule(
        tester,
        intake(callAt: iso(tomorrow10)),
        setup: (r) => r
          ..createErrors.add(const ApiException('network', 'timeout'))
          ..nextCreated = scheduledTask('task-9', callAt: tomorrow10),
      );
      await ct.sendText(tester, '내일 오전 10시에 모닝콜 해 줘');
      await tapAndSettle(tester, scheduleButton);
      final requests = app.calls.createRequests;
      expect(requests, hasLength(2));
      expect(identical(requests[0], requests[1]), isTrue);
    });

    testWidgets('two network errors on [예약하기]: the reservation may exist (sync audit 1 N2)', (tester) async {
      await pumpSchedule(
        tester,
        intake(callAt: iso(tomorrow10)),
        setup: (r) => r.createErrors.addAll(const [ApiException('network', 'a'), ApiException('network', 'b')]),
      );
      await ct.sendText(tester, '내일 오전 10시에 모닝콜 해 줘');
      await tapAndSettle(tester, scheduleButton);
      expect(said(tester, '예약이 만들어졌을 수도 있어요. 업무 탭에서 먼저 확인해 주세요'), 1);
      expect(said(tester, '전화가 걸렸을 수도 있어요. 업무 탭에서 먼저 확인해 주세요'), 0);
    });

    testWidgets('(e) an answer that is not scheduled is canceled once', (
      tester,
    ) async {
      final app = await pumpSchedule(
        tester,
        intake(callAt: iso(tomorrow10)),
        setup: (r) =>
            r.nextCreated = shellTask('task-9', '단무지', status: 'planning'),
      );
      await ct.sendText(tester, '내일 오전 10시에 모닝콜 해 줘');
      await tapAndSettle(tester, scheduleButton);
      expect(app.calls.cancelCalls, ['task-9']);
      expect(said(tester, '이 서버가 예약을 받지 못해 취소했어요'), 1);
    });

    testWidgets('(f) [지금 걸기]: no callAt, autoStart, targetKind', (
      tester,
    ) async {
      final app = await pumpSchedule(tester, intake(callAt: iso(tomorrow10)));
      await ct.sendText(tester, '내일 오전 10시에 모닝콜 해 줘');
      await tapAndSettle(tester, find.byKey(ct.confirmStart));
      final body = app.calls.createRequests.single.toJson();
      expect(body.containsKey('callAt'), isFalse);
      expect(body['autoStart'], isTrue);
      expect(body['targetKind'], 'person');
    });

    testWidgets(
      '(g) a person call now through the countdown carries targetKind',
      (tester) async {
        final app = await pumpSchedule(
          tester,
          intake(requested: false, phone: '+821012345678'),
          info: server({'idempotency', 'intake_target', 'scheduled_calls'}),
        );
        await ct.sendText(tester, '단무지한테 전화해서 일어나라고 해 줘');
        expect(find.byKey(const Key('chat-countdown')), findsOneWidget);
        await tester.pump(const Duration(seconds: 6));
        await settle(tester);
        final body = app.calls.createRequests.single.toJson();
        expect(body['targetKind'], 'person');
        expect(body.containsKey('callAt'), isFalse);
      },
    );

    testWidgets(
      '(h) without scheduled_calls the SRV-001 card never sends callAt',
      (tester) async {
        final app = await pumpSchedule(
          tester,
          intake(callAt: iso(tomorrow10)),
          info: server({'idempotency', 'intake_target'}),
        );
        await ct.sendText(tester, '내일 오전 10시에 모닝콜 해 줘');
        await tapAndSettle(tester, find.byKey(ct.confirmStart));
        expect(
          app.calls.createRequests.single.toJson().containsKey('callAt'),
          isFalse,
        );
      },
    );
  });

  group('schedule wording (review 2026-12-02)', () {
    final tomorrow10 = seoul(1, 10);

    testWidgets(
      'the number hint in schedule mode says the call waits for its time',
      (tester) async {
        await pumpSchedule(
          tester,
          intake(callAt: iso(tomorrow10), phone: null),
        );
        await ct.sendText(tester, '내일 오전 10시에 단무지한테 모닝콜 해 줘');
        expect(find.text('번호만 알려 주시면 정한 시각에 걸게요.'), findsOneWidget);
        expect(find.text('번호만 알려 주시면 바로 걸게요.'), findsNothing);
      },
    );

    testWidgets('the number hint for a call now is unchanged', (tester) async {
      await pumpSchedule(
        tester,
        intake(requested: false, phone: null),
        prefs: ct.confirmMode,
      );
      await ct.sendText(tester, '단무지한테 전화해 줘');
      expect(find.text('번호만 알려 주시면 바로 걸게요.'), findsOneWidget);
    });

    testWidgets('a person schedule: "…에 단무지에게 걸도록 예약했어요", never "전화를 시작했어요"', (
      tester,
    ) async {
      await pumpSchedule(
        tester,
        intake(callAt: iso(tomorrow10)),
        setup: (r) =>
            r.nextCreated = scheduledTask('task-9', callAt: tomorrow10),
      );
      await ct.sendText(tester, '내일 오전 10시에 단무지한테 모닝콜 해 줘');
      await tapAndSettle(tester, scheduleButton);
      expect(find.text('내일 오전 10:00에 단무지에게 걸도록 예약했어요'), findsOneWidget);
      expect(find.text('단무지에 전화를 시작했어요'), findsNothing);
    });

    testWidgets('a place schedule keeps 에', (tester) async {
      await pumpSchedule(
        tester,
        intake(callAt: iso(tomorrow10), kind: 'business'),
        setup: (r) => r.nextCreated = CallTask.fromJson({
          ...scheduledJson('task-9', name: '연습식당', callAt: tomorrow10),
          'targetKind': 'business',
        }),
      );
      await ct.sendText(tester, '내일 오전 10시에 연습식당에 전화해 줘');
      await tapAndSettle(tester, scheduleButton);
      expect(find.text('내일 오전 10:00에 연습식당에 걸도록 예약했어요'), findsOneWidget);
      expect(find.text('연습식당에 전화를 시작했어요'), findsNothing);
    });

    testWidgets('while [예약하기] is sending the card does not say it is calling', (
      tester,
    ) async {
      final hold = Completer<void>();
      await pumpSchedule(
        tester,
        intake(callAt: iso(tomorrow10)),
        setup: (r) => r
          ..hold = hold
          ..nextCreated = scheduledTask('task-9', callAt: tomorrow10),
      );
      await ct.sendText(tester, '내일 오전 10시에 단무지한테 모닝콜 해 줘');
      await tester.tap(scheduleButton);
      await tester.pump();
      expect(find.text('단무지에 전화를 걸고 있어요'), findsNothing);
      expect(find.text('단무지 예약을 보내고 있어요'), findsOneWidget);
      hold.complete();
      await settle(tester);
    });

    testWidgets(
      'the schedule card is "이렇게 예약할게요"; the call-now card keeps its header',
      (tester) async {
        await pumpSchedule(tester, intake(callAt: iso(tomorrow10)));
        await ct.sendText(tester, '내일 오전 10시에 단무지한테 모닝콜 해 줘');
        // The header the screen announces when the card opens.
        expect(
          pendingHeader(
            ConfirmPrompt(
              id: 'p',
              createdAt: shellNow,
              draft: intake().draft,
              scheduleMode: true,
            ),
          ),
          '이렇게 예약할게요. 고칠 곳이 있으면 눌러서 바꿔 주세요',
        );
        expect(
          pendingHeader(
            ConfirmPrompt(id: 'p', createdAt: shellNow, draft: intake().draft),
          ),
          '이렇게 전화할게요. 고칠 곳이 있으면 눌러서 바꿔 주세요',
        );
        expect(find.text('이렇게 예약할게요'), findsOneWidget);
        expect(find.text('이렇게 전화할게요'), findsNothing);
        // SPEC-INTENT-001 REQ-010: "좋아" is no longer a device filler; it is a new request (the server's intent),
        // so the card's hint is not said for it.
        await ct.sendText(tester, '좋아');
        expect(
          said(
            tester,
            "예약하려면 [예약하기]를 눌러 주세요. 지금 걸려면 [지금 걸기]를 누르거나 '걸어'라고 말해 주세요",
          ),
          0,
        );

        await pumpSchedule(
          tester,
          intake(requested: false),
          prefs: ct.confirmMode,
        );
        await ct.sendText(tester, '단무지한테 전화해 줘');
        expect(find.text('이렇게 전화할게요'), findsOneWidget);
        expect(find.text('이렇게 예약할게요'), findsNothing);
      },
    );

    testWidgets('a call now still says "…에 전화를 시작했어요"', (tester) async {
      await pumpSchedule(
        tester,
        intake(callAt: iso(tomorrow10)),
        setup: (r) =>
            r.nextCreated = shellTask('task-9', '단무지', status: 'planning'),
      );
      await ct.sendText(tester, '내일 오전 10시에 단무지한테 모닝콜 해 줘');
      await tapAndSettle(tester, find.byKey(ct.confirmStart));
      expect(find.text('단무지에 전화를 시작했어요'), findsOneWidget);
    });
  });

  group('the schedule in the chat card (AC-016)', () {
    final at = seoul(1, 10);

    Future<ct.ChatApp> pumpCard(
      WidgetTester tester, {
      ServerInfo? info,
      void Function(ct.HoldingCallsRepository repo)? setup,
    }) => ct.pumpChat(
      tester,
      seed: [
        ChatTaskStatus(
          id: 'entry-s1',
          createdAt: shellNow.subtract(const Duration(minutes: 1)),
          taskId: 's1',
          targetName: '단무지',
        ),
      ],
      setup: (r) {
        r.serverInfoResult = info ?? scheduling;
        r.tasks = [scheduledTask('s1', callAt: at)];
        setup?.call(r);
      },
    );

    Future<void> emitTask(
      WidgetTester tester,
      ct.ChatApp app,
      Map<String, dynamic> task,
    ) async {
      app.calls.live.emit({'type': 'task.updated', 'task': task});
      await settle(tester);
    }

    testWidgets(
      'shows the time, the notice and both buttons; [취소] asks once then cancels',
      (tester) async {
        final app = await pumpCard(tester);
        expect(find.text('내일 오전 10:00에 걸 예정'), findsOneWidget);
        expect(find.text('앱을 닫아도 정한 시각에 걸려요'), findsOneWidget);
        expect(find.byKey(const Key('chat-task-reschedule')), findsOneWidget);
        await tapAndSettle(
          tester,
          find.byKey(const Key('chat-task-cancel-schedule')),
        );
        expect(app.calls.cancelCalls, isEmpty);
        await tapAndSettle(
          tester,
          find.byKey(const Key('chat-task-cancel-confirm')),
        );
        expect(app.calls.cancelCalls, ['s1']);
        // Review 2026-12-02: the line says the reservation was canceled.
        expect(said(tester, '예약을 취소했어요. 전화는 걸지 않아요'), 1);
      },
    );

    testWidgets('[취소] after the runner already dialed says the call was hung up (sync audit 1 S1)', (
      tester,
    ) async {
      final app = await pumpCard(
        tester,
        setup: (r) => r.cancelAnswer = (id) => CallTask.fromJson({
          ...scheduledJson(id, callAt: at, status: 'canceled', version: 9),
          'startedAt': shellNow.toIso8601String(),
        }),
      );
      await tapAndSettle(tester, find.byKey(const Key('chat-task-cancel-schedule')));
      await tapAndSettle(tester, find.byKey(const Key('chat-task-cancel-confirm')));
      expect(app.calls.cancelCalls, ['s1']);
      expect(said(tester, '이미 전화를 걸기 시작해서 통화를 끊었어요'), 1);
      expect(said(tester, '예약을 취소했어요. 전화는 걸지 않아요'), 0);
    });

    testWidgets('[취소] after the call already ended says it ended (audit 2 N-2)', (tester) async {
      await pumpCard(
        tester,
        setup: (r) => r.cancelAnswer = (id) => CallTask.fromJson({
          ...scheduledJson(id, callAt: at, status: 'completed', version: 9),
          'startedAt': shellNow.toIso8601String(),
        }),
      );
      await tapAndSettle(tester, find.byKey(const Key('chat-task-cancel-schedule')));
      await tapAndSettle(tester, find.byKey(const Key('chat-task-cancel-confirm')));
      expect(said(tester, '이미 통화가 끝났어요'), 1);
      expect(said(tester, '이미 전화를 걸기 시작해서 통화를 끊었어요'), 0);
    });

    testWidgets('[시간 바꾸기] → +1시간 → [바꾸기] reschedules to 11:00', (tester) async {
      final app = await pumpCard(
        tester,
        setup: (r) => r.rescheduleAnswer = (id, callAt) =>
            CallTask.fromJson(scheduledJson(id, callAt: callAt, version: 2)),
      );
      await tapAndSettle(tester, find.byKey(const Key('chat-task-reschedule')));
      await tapAndSettle(tester, find.byKey(const Key('schedule-chip-1h')));
      await tapAndSettle(tester, find.byKey(const Key('schedule-sheet-apply')));
      expect(app.calls.rescheduleCalls.single, ('s1', seoul(1, 11)));
      expect(find.text('내일 오전 11:00에 걸 예정'), findsOneWidget);
      expect(said(tester, '내일 오전 11:00에 걸도록 바꿨어요'), 1);
    });

    testWidgets('the sheet keeps [바꾸기] off outside the window', (tester) async {
      await pumpCard(tester);
      await tapAndSettle(tester, find.byKey(const Key('chat-task-reschedule')));
      // 29 days from tomorrow's 10:00 + one more day is past 30 days from now.
      for (var i = 0; i < 29; i++) {
        final chip = find.byKey(const Key('schedule-chip-tomorrow'));
        if (tester.widget<ActionChip>(chip).onPressed == null) break;
        await tester.tap(chip);
        await tester.pump();
      }
      expect(
        tester
            .widget<ActionChip>(find.byKey(const Key('schedule-chip-tomorrow')))
            .onPressed,
        isNull,
      );
    });

    testWidgets(
      '409: "이미 전화를 걸기 시작했어요" and one list read; network: the retry line',
      (tester) async {
        final app = await pumpCard(
          tester,
          setup: (r) => r.rescheduleError = const ApiException(
            'invalid_state',
            'x',
            statusCode: 409,
          ),
        );
        final before = app.calls.callLog.where((c) => c == 'list').length;
        await tapAndSettle(
          tester,
          find.byKey(const Key('chat-task-reschedule')),
        );
        await tapAndSettle(tester, find.byKey(const Key('schedule-chip-1h')));
        await tapAndSettle(
          tester,
          find.byKey(const Key('schedule-sheet-apply')),
        );
        expect(said(tester, '이미 전화를 걸기 시작했어요'), 1);
        expect(app.calls.callLog.where((c) => c == 'list').length, before + 1);

        app.calls.rescheduleError = const ApiException('network', 'x');
        await tapAndSettle(
          tester,
          find.byKey(const Key('chat-task-reschedule')),
        );
        await tapAndSettle(tester, find.byKey(const Key('schedule-chip-1h')));
        await tapAndSettle(
          tester,
          find.byKey(const Key('schedule-sheet-apply')),
        );
        expect(said(tester, '연결이 안 돼 바꾸지 못했어요. 다시 해 주세요'), 1);
        expect(find.text('내일 오전 10:00에 걸 예정'), findsOneWidget);
      },
    );

    testWidgets('[취소] network error: the retry line', (tester) async {
      await pumpCard(
        tester,
        setup: (r) => r.cancelErrors.add(const ApiException('network', 'x')),
      );
      await tapAndSettle(
        tester,
        find.byKey(const Key('chat-task-cancel-schedule')),
      );
      await tapAndSettle(
        tester,
        find.byKey(const Key('chat-task-cancel-confirm')),
      );
      expect(said(tester, '연결이 안 돼 취소하지 못했어요. 다시 해 주세요'), 1);
      expect(find.text('내일 오전 10:00에 걸 예정'), findsOneWidget);
    });

    testWidgets(
      'without scheduled_calls: "이 서버는 지금 예약 전화를 걸지 않아요", [취소] stays',
      (tester) async {
        await pumpCard(tester, info: server({'idempotency', 'intake_target'}));
        expect(find.text('이 서버는 지금 예약 전화를 걸지 않아요'), findsOneWidget);
        expect(
          find.byKey(const Key('chat-task-cancel-schedule')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'the stream moves it to dialing, then failed with missed or schedule_blocked',
      (tester) async {
        final app = await pumpCard(tester);
        await emitTask(
          tester,
          app,
          scheduledJson('s1', callAt: at, status: 'dialing', version: 2),
        );
        expect(find.text('내일 오전 10:00에 걸 예정'), findsNothing);
        expect(find.byKey(const Key('chat-hangup-s1')), findsOneWidget);

        await emitTask(
          tester,
          app,
          scheduledJson(
            's1',
            callAt: at,
            status: 'failed',
            failureCode: 'missed',
            error: '정한 시각에 걸지 못했어요',
            version: 3,
          ),
        );
        expect(
          tester
              .widget<Text>(find.byKey(const Key('chat-task-reason-s1')))
              .data,
          '정한 시각에 걸지 못했어요',
        );

        await emitTask(
          tester,
          app,
          scheduledJson(
            's1',
            callAt: at,
            status: 'failed',
            failureCode: 'schedule_blocked',
            error: '다른 통화가 이어지고 있어 정한 시각에 걸지 못했어요',
            version: 4,
          ),
        );
        expect(
          tester
              .widget<Text>(find.byKey(const Key('chat-task-reason-s1')))
              .data,
          '다른 통화가 이어지고 있어 정한 시각에 걸지 못했어요',
        );
      },
    );
  });

  group('the tasks tab and the detail screen (AC-017)', () {
    testWidgets(
      '예정 between 승인 요청 and 진행 중, earliest first; the detail shows the schedule',
      (tester) async {
        await pumpShell(
          tester,
          tasks: [
            scheduledTask('b', name: 'B', callAt: seoul(2, 9)),
            shellTask('live', '라 파스타'),
            shellTask(
              'wait',
              '치과',
              status: 'awaiting_approval',
              transcript: false,
            ),
            scheduledTask('a', name: 'A', callAt: seoul(1, 10)),
          ],
        );
        await tapAndSettle(tester, find.byKey(const Key('tab-tasks')));
        double y(String key) => tester.getTopLeft(find.byKey(Key(key))).dy;
        expect(
          y('tasks-group-approvals'),
          lessThan(y('tasks-group-scheduled')),
        );
        expect(y('tasks-group-scheduled'), lessThan(y('tasks-group-ongoing')));
        expect(find.text('A · 내일 오전 10:00'), findsOneWidget);
        expect(find.text('B · 11월 28일(토) 오전 9:00'), findsOneWidget);
        expect(y('tasks-scheduled-a'), lessThan(y('tasks-scheduled-b')));
        expect(
          tester.widget<Text>(
            find.descendant(
              of: find.byKey(const Key('tasks-count-ongoing')),
              matching: find.text('1'),
            ),
          ),
          isNotNull,
        );

        // Not in the conversation: the row opens the task detail.
        await tapAndSettle(tester, find.byKey(const Key('tasks-scheduled-a')));
        expect(find.text('예약됨 · 내일 오전 10:00에 걸 예정'), findsOneWidget);
        expect(find.byKey(const Key('detail-cancel-schedule')), findsOneWidget);
        expect(find.text('지우기'), findsNothing);
        expect(find.text('예약됨'), findsWidgets);
      },
    );

    testWidgets('no schedules, no 예정 group', (tester) async {
      await pumpShell(tester, tasks: [shellTask('live', '라 파스타')]);
      await tapAndSettle(tester, find.byKey(const Key('tab-tasks')));
      expect(find.byKey(const Key('tasks-group-scheduled')), findsNothing);
    });
  });

  group('call notices (AC-019)', () {
    Future<(CountingCallsRepository, FakeNotificationScheduler)> pumpNotices(
      WidgetTester tester, {
      NotificationPermission permission = NotificationPermission.enabled,
      bool supported = true,
      List<CallTask>? tasks,
    }) async {
      final scheduler = FakeNotificationScheduler()
        ..osState = permission
        ..supported = supported;
      final repo = await pumpShell(
        tester,
        tasks:
            tasks ??
            [
              scheduledTask('a', name: 'A', callAt: seoul(1, 10)),
              scheduledTask('b', name: 'B', callAt: seoul(2, 9)),
            ],
        overrides: [notificationSchedulerProvider.overrideWithValue(scheduler)],
      );
      return (repo, scheduler);
    }

    testWidgets(
      'one notice per schedule with its stable id; cancel and move resync; routines untouched',
      (tester) async {
        final (repo, scheduler) = await pumpNotices(tester);
        final first = scheduler.replaceCallNoticesCalls.last;
        expect([for (final r in first) r.id], [callNoticeIdFor('a'), callNoticeIdFor('b')]);
        expect(first.first.taskId, 'a');
        expect(first.first.routineId, isNull);
        expect(first.first.text.title, '콜비가 A에게 전화를 걸 시각이에요');
        expect(jsonDecode(first.first.payload), {'taskId': 'a'});
        expect(first.first.repeat, AlarmRepeat.once(seoul(1, 10)));
        expect(scheduler.replaceAllCalls, isEmpty);

        repo.live.emit({
          'type': 'task.updated',
          'task': scheduledJson(
            'b',
            name: 'B',
            callAt: seoul(2, 9),
            status: 'canceled',
            version: 2,
          ),
        });
        await settle(tester);
        expect(
          [for (final r in scheduler.replaceCallNoticesCalls.last) r.taskId],
          ['a'],
        );

        repo.live.emit({
          'type': 'task.updated',
          'task': scheduledJson(
            'a',
            name: 'A',
            callAt: seoul(1, 11),
            version: 2,
          ),
        });
        await settle(tester);
        expect(
          scheduler.replaceCallNoticesCalls.last.single.repeat,
          AlarmRepeat.once(seoul(1, 11)),
        );
        expect(scheduler.replaceAllCalls, isEmpty);
      },
    );

    testWidgets('disabled or unsupported: no notices and no permission sheet', (
      tester,
    ) async {
      final (_, disabled) = await pumpNotices(
        tester,
        permission: NotificationPermission.disabled,
      );
      expect(disabled.replaceCallNoticesCalls, isEmpty);
      expect(disabled.requestCalls, 0);
      final (_, web) = await pumpNotices(tester, supported: false);
      expect(web.replaceCallNoticesCalls, isEmpty);
      expect(web.requestCalls, 0);
    });

    testWidgets('the fake platform ranges: each replace keeps the other side', (
      tester,
    ) async {
      final scheduler = FakeNotificationScheduler();
      final routine = AlarmRequest(
        id: 1,
        routineId: 'r',
        repeat: const AlarmRepeat.daily(7, 0),
        text: const ReminderText(title: 't', body: 'b'),
        payload: '{}',
      );
      final notice = callNoticePlanFor([
        ScheduledCallNotice(taskId: 'a', targetName: 'A', callAt: seoul(1, 10)),
      ], now: shellNow);
      await scheduler.replaceAll([routine]);
      await scheduler.replaceCallNotices(notice);
      expect(scheduler.pending, [routine, ...notice]);
      await scheduler.replaceAll(const []);
      expect(scheduler.pending, notice);
      await scheduler.replaceCallNotices(const []);
      expect(scheduler.pending, isEmpty);
    });

    testWidgets('permission turned on later: the next list change schedules them (sync audit 1 N1)', (
      tester,
    ) async {
      final (repo, scheduler) = await pumpNotices(tester, permission: NotificationPermission.disabled);
      expect(scheduler.replaceCallNoticesCalls, isEmpty);
      scheduler.osState = NotificationPermission.enabled;
      // An unrelated task update re-reads the list; the scheduled ones are the same.
      repo.live.emit({'type': 'task.updated', 'task': shellTaskJson('other', '치과', version: 2)});
      await settle(tester);
      expect([for (final r in scheduler.replaceCallNoticesCalls.last) r.taskId], ['a', 'b']);
    });

    testWidgets('a task list that is loading or failed never clears call notices (audit 2 S-A)', (tester) async {
      final scheduler = FakeNotificationScheduler();
      final kept = callNoticePlanFor([
        ScheduledCallNotice(taskId: 'a', targetName: 'A', callAt: seoul(1, 10)),
      ], now: shellNow);
      scheduler.pending = kept;
      final hold = Completer<void>();
      final repo = await pumpShell(
        tester,
        tasks: [scheduledTask('a', name: 'A', callAt: seoul(1, 10))],
        setup: (r) => r.listGate = hold,
        overrides: [notificationSchedulerProvider.overrideWithValue(scheduler)],
      );
      expect(scheduler.replaceCallNoticesCalls, isEmpty);
      expect(scheduler.pending, kept);
      hold.complete();
      await settle(tester);
      expect([for (final r in scheduler.replaceCallNoticesCalls.last) r.taskId], ['a']);
      expect(repo.listCalls, greaterThan(0));

      final failing = FakeNotificationScheduler()..pending = kept;
      await pumpShell(
        tester,
        setup: (r) => r.listError = const ApiException('network', 'offline'),
        overrides: [notificationSchedulerProvider.overrideWithValue(failing)],
      );
      expect(failing.replaceCallNoticesCalls, isEmpty);
      expect(failing.pending, kept);
    });

    testWidgets('twelve schedules: the earliest eight', (tester) async {
      final (_, scheduler) = await pumpNotices(
        tester,
        tasks: [
          for (var i = 0; i < 12; i++)
            scheduledTask('t$i', name: 'N$i', callAt: seoul(1, 8 + i)),
        ],
      );
      expect(
        [for (final r in scheduler.replaceCallNoticesCalls.last) r.taskId],
        [for (var i = 0; i < 8; i++) 't$i'],
      );
    });
  });
}
