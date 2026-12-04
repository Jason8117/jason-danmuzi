// SPEC-SRV-002 M4: sentences during a live chat call (AC-005 screen side, AC-006, AC-010b, AC-011c, AC-011d).
// Only fakes: the server answer is a fixed IntakeResult and [통화에 전하기] reaches a fake repository.
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'chat_approval_test.dart'
    show
        assistantSaid,
        chatValues,
        countdownCard,
        pumpApprovals,
        readyIntake,
        sendText,
        tapNow,
        userSaid,
        wait,
        autoMode;
import 'support/shell_support.dart' show shellTask;

const features = {'intent', 'approval_reply', 'call_guidance'};
const noteLine = Key('chat-call-note-line');
const sentence = '주차 되는지도 물어봐 줘';

IntakeResult answer(
  ChatIntent intent, {
  double confidence = 0.95,
  IntentSource source = IntentSource.llm,
}) => IntakeResult(
  draft: PlanDraft.blank('x'),
  hasIntent: true,
  intent: intent,
  intentConfidence: confidence,
  intentSource: source,
);

String? noteText(WidgetTester tester) {
  final finder = find.descendant(
    of: find.byKey(noteLine),
    matching: find.byKey(const Key('chat-intent-line')),
  );
  return finder.evaluate().isEmpty ? null : tester.widget<Text>(finder).data;
}

Finder chip(String label) =>
    find.descendant(of: find.byKey(noteLine), matching: find.text(label));

Future<void> frames(WidgetTester tester, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump();
  }
}

void main() {
  group('in-call guidance (AC-006)', () {
    testWidgets(
      'a. call_guidance asks first; [통화에 전하기] sends the sentence once and stores only the fixed line',
      (tester) async {
        final app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타')],
          features: features,
        );
        app.calls.intakeResult = answer(ChatIntent.callGuidance);
        await sendText(tester, sentence);
        await frames(tester);
        // AC-005: no card + a live chat call is inCall with pending.call.
        final pending = app.calls.intakeContexts.single['pending'] as Map;
        expect(pending['card'], 'inCall');
        expect((pending['call'] as Map)['taskId'], 'task-1');
        expect(noteText(tester), '통화에 이렇게 전할까요? “$sentence”');
        expect(app.calls.guidanceCalls, isEmpty);
        await tapNow(tester, chip('통화에 전하기'));
        await frames(tester);
        expect(app.calls.guidanceCalls, [('task-1', sentence)]);
        expect(assistantSaid(tester, '통화에 전했어요'), 1);
        // AC-011c: the sentence is one stored user line; the ask line is never stored.
        expect(userSaid(tester, sentence), isTrue);
        expect(chatValues(app.preferences), isNot(contains('통화에 이렇게 전할까요')));
        expect(app.calls.createRequests, isEmpty);
      },
    );

    testWidgets('a. queued says it will be passed on when the call connects', (
      tester,
    ) async {
      final app = await pumpApprovals(
        tester,
        tasks: [shellTask('task-1', '라 파스타')],
        features: features,
      );
      app.calls
        ..intakeResult = answer(ChatIntent.callGuidance)
        ..guidanceDelivery = GuidanceDelivery.queued;
      await sendText(tester, sentence);
      await frames(tester);
      await tapNow(tester, chip('통화에 전하기'));
      await frames(tester);
      expect(noteText(tester), '통화가 연결되면 전할게요');
      expect(assistantSaid(tester, '통화에 전했어요'), 0);
    });

    testWidgets(
      'b. [새 부탁으로] interprets again without pending.call; unclear shows the same chips; hang-up only points',
      (tester) async {
        final app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타')],
          features: features,
        );
        app.calls.intakeResult = answer(ChatIntent.unclear, confidence: 0.3);
        await sendText(tester, '음 그거');
        await frames(tester);
        expect(noteText(tester), '통화에 전할까요, 새 부탁으로 할까요?');
        app.calls.intakeResult = answer(ChatIntent.chitchat);
        await tapNow(tester, chip('새 부탁으로'));
        await frames(tester);
        expect(app.calls.intakeCalls, ['음 그거', '음 그거']);
        expect(
          (app.calls.intakeContexts.last['pending'] as Map).containsKey('call'),
          isFalse,
        );
        expect(app.calls.guidanceCalls, isEmpty);

        app.calls.intakeResult = answer(ChatIntent.callHangup);
        await sendText(tester, '이제 그만 끊자');
        await frames(tester);
        expect(assistantSaid(tester, '통화를 끊으려면 [통화 끊기]를 눌러 주세요'), 1);
        expect(app.calls.createRequests, isEmpty);
      },
    );

    testWidgets('c. failures say why and never move on by themselves', (
      tester,
    ) async {
      for (final (error, line) in [
        (
          const ApiException('not_in_call', 'x', statusCode: 409),
          '통화가 이미 끝났어요',
        ),
        (
          const ApiException('not_deliverable', 'x', statusCode: 409),
          '지금은 통화에 전할 수 없어요',
        ),
        (
          const ApiException('guidance_limit', 'x', statusCode: 429),
          '이번 통화에는 지시를 더 보낼 수 없어요',
        ),
        (const ApiException('network', 'x'), '통화에 전하지 못했어요. 다시 눌러 주세요'),
      ]) {
        final app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타')],
          features: features,
        );
        app.calls
          ..intakeResult = answer(ChatIntent.callGuidance)
          ..guidanceError = error;
        await sendText(tester, sentence);
        await frames(tester);
        await tapNow(tester, chip('통화에 전하기'));
        await frames(tester);
        expect(noteText(tester), line);
        expect(app.calls.intakeCalls, hasLength(1));
        expect(app.calls.createRequests, isEmpty);
      }
    });

    testWidgets('d. "끊어" is answered on the device', (tester) async {
      final app = await pumpApprovals(
        tester,
        tasks: [shellTask('task-1', '라 파스타')],
        features: features,
      );
      await sendText(tester, '끊어');
      expect(app.calls.intakeCalls, isEmpty);
    });

    testWidgets(
      'e. the confirm card stays (and a countdown stays paused) after call-side answers',
      (tester) async {
        final app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타')],
          features: features,
          base: autoMode,
          intake: readyIntake(),
        );
        await sendText(tester, '라 파스타 금요일 7시 예약해 줘');
        await wait(tester, 1);
        expect(countdownCard, findsOneWidget);
        app.calls.intakeResult = answer(ChatIntent.callGuidance);
        await sendText(tester, sentence);
        await frames(tester);
        final pending = app.calls.intakeContexts.last['pending'] as Map;
        expect(pending['card'], 'countdown');
        expect((pending['call'] as Map)['taskId'], 'task-1');
        expect(noteText(tester), '통화에 이렇게 전할까요? “$sentence”');
        expect(countdownCard, findsOneWidget);
        final created = app.calls.createRequests.length;
        await wait(tester, 7);
        expect(app.calls.createRequests.length, created);
      },
    );
  });

  group('fallbacks (AC-010b)', () {
    testWidgets(
      'the rules path during a call shows the two chips; an old server keeps INTENT-001',
      (tester) async {
        var app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타')],
          features: features,
        );
        app.calls.intakeResult = answer(
          ChatIntent.call,
          confidence: 0.7,
          source: IntentSource.heuristic,
        );
        await sendText(tester, sentence);
        await frames(tester);
        expect(noteText(tester), '통화에 전할까요, 새 부탁으로 할까요?');

        app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타')],
          features: const {'intent'},
        );
        app.calls.intakeResult = answer(ChatIntent.chitchat);
        await sendText(tester, sentence);
        await frames(tester);
        expect(
          (app.calls.intakeContexts.single['pending'] as Map)['card'],
          'none',
        );
        expect(noteText(tester), isNull);
        expect(app.calls.guidanceCalls, isEmpty);
      },
    );
  });
}
