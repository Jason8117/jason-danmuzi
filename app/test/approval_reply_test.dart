// SPEC-SRV-002 M4: sentences on the approval card read by the server AI (AC-007 .. AC-011). Only fakes: the
// server answer is a fixed IntakeResult and no call is real (epic D-6).
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';

import 'support/shell_support.dart' show shellTask;

import 'chat_approval_test.dart'
    show
        answeredNo,
        answeredYes,
        approveButton,
        askBack,
        assistantSaid,
        chatValues,
        conditionField,
        conditionText,
        field,
        pumpWithApproval,
        pumpApprovals,
        rejectButton,
        sendText,
        tapNow,
        userSaid,
        emit,
        taskWith,
        approval;

const bookingQuestion = '내일 오후 3시로 확정할까요?';
const features = {'intent', 'approval_reply', 'call_guidance'};
const noteLine = Key('chat-call-note-line');

IntakeResult reply(
  ApprovalReplyDecision decision, {
  double confidence = 0.9,
  ChatIntent intent = ChatIntent.approvalReply,
  IntentSource source = IntentSource.llm,
  String? text,
}) => IntakeResult(
  draft: PlanDraft.blank('x'),
  hasIntent: true,
  intent: intent,
  intentConfidence: confidence,
  intentSource: source,
  approvalDecision: intent == ChatIntent.approvalReply ? decision : null,
  reply: text,
);

String? noteText(WidgetTester tester) {
  final finder = find.descendant(
    of: find.byKey(noteLine),
    matching: find.byKey(const Key('chat-intent-line')),
  );
  return finder.evaluate().isEmpty ? null : tester.widget<Text>(finder).data;
}

Future<void> frames(WidgetTester tester, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump();
  }
}

void main() {
  group('approval card sentences on a new server (AC-007, AC-008)', () {
    testWidgets(
      'owner example "응 그걸로 해" on booking_confirm approves once, via ai, nothing stored',
      (tester) async {
        final app = await pumpWithApproval(
          tester,
          text: bookingQuestion,
          kind: 'booking_confirm',
          features: features,
        );
        app.calls.intakeResult = reply(ApprovalReplyDecision.approve);
        await sendText(tester, '응 그걸로 해');
        await frames(tester);
        expect(app.calls.intakeCalls, ['응 그걸로 해']);
        final pending = app.calls.intakeContexts.single['pending'] as Map;
        expect(pending['card'], 'approval');
        expect(
          (pending['call'] as Map)['approval'],
          containsPair('kind', 'booking_confirm'),
        );
        expect(app.calls.decisions.single.approve, isTrue);
        expect(app.calls.decisions.single.comment, isNull);
        expect(app.calls.decisionVias.single, ApprovalVia.ai);
        expect(find.text(answeredYes), findsOneWidget);
        // AC-011a: the sentence and the read-back are never stored; the summary is.
        expect(userSaid(tester, '응 그걸로 해'), isFalse);
        expect(chatValues(app.preferences), isNot(contains('응 그걸로 해')));
        expect(chatValues(app.preferences), isNot(contains(bookingQuestion)));
      },
    );

    testWidgets(
      'owner example "아니 다른 시간" goes to the condition field; no decision',
      (tester) async {
        final app = await pumpWithApproval(
          tester,
          text: bookingQuestion,
          kind: 'booking_confirm',
          features: features,
        );
        app.calls.intakeResult = reply(ApprovalReplyDecision.condition);
        await sendText(tester, '아니 다른 시간');
        await frames(tester);
        expect(conditionText(tester), '아니 다른 시간');
        expect(app.calls.decisions, isEmpty);
        expect(chatValues(app.preferences), isNot(contains('아니 다른 시간')));
        // AC-008e: after an AI condition, an AI approval sends nothing.
        app.calls.intakeResult = reply(ApprovalReplyDecision.approve);
        await sendText(tester, '응 그걸로 해');
        await frames(tester);
        expect(app.calls.decisions, isEmpty);
        expect(noteText(tester), ApprovalReplyText.condition);
        // The button still sends the field (via none).
        await tapNow(tester, approveButton);
        await frames(tester);
        expect(app.calls.decisions.single.comment, '아니 다른 시간');
        expect(app.calls.decisionVias.single, isNull);
      },
    );

    testWidgets('money, an amount and personal_info never approve by AI', (
      tester,
    ) async {
      for (final (kind, amount, line) in [
        ('payment', 30000, ApprovalReplyText.money),
        ('other', 50000, ApprovalReplyText.money),
        ('personal_info', null, ApprovalReplyText.personalInfo),
      ]) {
        final app = await pumpWithApproval(
          tester,
          text: bookingQuestion,
          kind: kind,
          amountWon: amount,
          features: features,
        );
        app.calls.intakeResult = reply(
          ApprovalReplyDecision.approve,
          confidence: 0.95,
        );
        await sendText(tester, '응 해줘');
        await frames(tester);
        expect(app.calls.decisions, isEmpty, reason: kind);
        expect(noteText(tester), line, reason: kind);
      }
    });

    testWidgets('AC-008c: reject 0.85 rejects via ai; 0.7 asks back', (
      tester,
    ) async {
      var app = await pumpWithApproval(
        tester,
        text: bookingQuestion,
        kind: 'booking_confirm',
        features: features,
      );
      app.calls.intakeResult = reply(
        ApprovalReplyDecision.reject,
        confidence: 0.85,
      );
      await tester.enterText(conditionField, '');
      await sendText(tester, '아니 안 할래');
      await frames(tester);
      expect(app.calls.decisions.single.approve, isFalse);
      expect(app.calls.decisionVias.single, ApprovalVia.ai);
      expect(find.text(answeredNo), findsOneWidget);

      app = await pumpWithApproval(
        tester,
        text: bookingQuestion,
        kind: 'booking_confirm',
        features: features,
      );
      app.calls.intakeResult = reply(
        ApprovalReplyDecision.reject,
        confidence: 0.7,
      );
      await sendText(tester, '아니 안 할래');
      await frames(tester);
      expect(app.calls.decisions, isEmpty);
      expect(noteText(tester), ApprovalReplyText.askBack);
    });

    testWidgets(
      'AC-008h: a condition written while waiting blocks the AI approval',
      (tester) async {
        final app = await pumpWithApproval(
          tester,
          text: bookingQuestion,
          kind: 'booking_confirm',
          features: features,
        );
        final hold = Completer<void>();
        app.calls.intakeHold = hold;
        app.calls.intakeResult = reply(ApprovalReplyDecision.approve);
        await sendText(tester, '응 그걸로 해');
        expect(noteText(tester), ApprovalReplyText.checking);
        // AC-007b: the buttons stay usable while waiting; the user writes a condition instead.
        await tester.enterText(conditionField, '4시 이후로');
        await tester.pump();
        hold.complete();
        await frames(tester);
        expect(app.calls.decisions, isEmpty);
        expect(noteText(tester), ApprovalReplyText.condition);
      },
    );

    testWidgets('AC-007a: device commands never reach the server', (
      tester,
    ) async {
      final app = await pumpWithApproval(
        tester,
        text: bookingQuestion,
        kind: 'booking_confirm',
        features: features,
      );
      await sendText(tester, '취소');
      await sendText(tester, '끊어');
      expect(app.calls.intakeCalls, isEmpty);
      expect(assistantSaid(tester, askBack), 1);
      expect(assistantSaid(tester, '통화를 끊으려면 [통화 끊기]를 눌러 주세요'), 1);
    });

    testWidgets(
      'AC-007c: a second sentence while waiting is not sent and goes back to the input',
      (tester) async {
        final app = await pumpWithApproval(
          tester,
          text: bookingQuestion,
          kind: 'booking_confirm',
          features: features,
        );
        final hold = Completer<void>();
        app.calls.intakeHold = hold;
        app.calls.intakeResult = reply(ApprovalReplyDecision.other);
        await sendText(tester, '음 글쎄');
        await sendText(tester, '두 번째 문장');
        expect(app.calls.intakeCalls, ['음 글쎄']);
        expect(noteText(tester), ApprovalReplyText.stillChecking);
        expect(
          tester.widget<TextField>(find.byKey(field)).controller!.text,
          '두 번째 문장',
        );
        hold.complete();
        await frames(tester);
      },
    );

    testWidgets(
      'AC-009: question reply is masked; other puts the sentence back',
      (tester) async {
        final app = await pumpWithApproval(
          tester,
          text: bookingQuestion,
          kind: 'booking_confirm',
          features: features,
        );
        app.calls.intakeResult = reply(
          ApprovalReplyDecision.question,
          text: '카드 1234-5678-9012-3456로 3만 원이에요',
        );
        await sendText(tester, '얼마였지?');
        await frames(tester);
        expect(noteText(tester), '카드 ••••로 3만 원이에요');
        app.calls.intakeResult = reply(ApprovalReplyDecision.other);
        await sendText(tester, '이 사람 왜 이래');
        await frames(tester);
        expect(noteText(tester), ApprovalReplyText.answerFirst);
        expect(
          tester.widget<TextField>(find.byKey(field)).controller!.text,
          '이 사람 왜 이래',
        );
        expect(app.calls.decisions, isEmpty);
      },
    );

    testWidgets(
      'AC-009c: a new head while waiting drops the answer; a pressed button drops it too',
      (tester) async {
        var app = await pumpWithApproval(
          tester,
          text: bookingQuestion,
          kind: 'booking_confirm',
          features: features,
        );
        var hold = Completer<void>();
        app.calls.intakeHold = hold;
        app.calls.intakeResult = reply(ApprovalReplyDecision.approve);
        await sendText(tester, '응 그걸로 해');
        await emit(
          app,
          tester,
          taskWith(
            'task-1',
            approvals: [
              {
                ...approval(
                  'approval-1',
                  text: bookingQuestion,
                  status: 'expired',
                ),
                'kind': 'booking_confirm',
              },
              {
                ...approval('approval-2', text: bookingQuestion),
                'kind': 'booking_confirm',
              },
            ],
          ),
        );
        hold.complete();
        await frames(tester);
        expect(app.calls.decisions, isEmpty);
        expect(noteText(tester), ApprovalReplyText.headChanged);

        app = await pumpWithApproval(
          tester,
          text: bookingQuestion,
          kind: 'booking_confirm',
          features: features,
        );
        hold = Completer<void>();
        app.calls.intakeHold = hold;
        app.calls.intakeResult = reply(ApprovalReplyDecision.approve);
        await sendText(tester, '응 그걸로 해');
        await tapNow(tester, rejectButton);
        hold.complete();
        await frames(tester);
        expect(app.calls.decisions.map((d) => d.approve), [false]);
      },
    );

    testWidgets(
      'AC-010b: a network error or the rules path puts the sentence in the condition field',
      (tester) async {
        var app = await pumpWithApproval(
          tester,
          text: bookingQuestion,
          kind: 'booking_confirm',
          features: features,
        );
        app.calls.intakeError = const ApiException('network', 'x');
        await sendText(tester, '응 그걸로 해');
        await frames(tester);
        expect(conditionText(tester), '응 그걸로 해');
        expect(app.calls.decisions, isEmpty);

        app = await pumpWithApproval(
          tester,
          text: bookingQuestion,
          kind: 'booking_confirm',
          features: features,
        );
        app.calls.intakeResult = reply(
          ApprovalReplyDecision.approve,
          source: IntentSource.fallback,
        );
        await sendText(tester, '응 그걸로 해');
        await frames(tester);
        expect(conditionText(tester), '응 그걸로 해');
        expect(app.calls.decisions, isEmpty);
      },
    );

    testWidgets('AC-010a: without approval_reply nothing goes to the server', (
      tester,
    ) async {
      final app = await pumpWithApproval(
        tester,
        text: bookingQuestion,
        kind: 'booking_confirm',
      );
      await sendText(tester, '응 그걸로 해');
      expect(app.calls.intakeCalls, isEmpty);
      expect(conditionText(tester), '응 그걸로 해');
    });

    testWidgets(
      'AC-011d: memory-only lines never reach the next intake history',
      (tester) async {
        final app = await pumpWithApproval(
          tester,
          text: bookingQuestion,
          kind: 'booking_confirm',
          features: features,
        );
        app.calls.intakeResult = reply(
          ApprovalReplyDecision.question,
          text: '오후 3시 확정을 묻고 있어요',
        );
        await sendText(tester, '뭐라고 했지?');
        await frames(tester);
        app.calls.intakeResult = reply(ApprovalReplyDecision.other);
        await sendText(tester, '음');
        await frames(tester);
        final history = app.calls.intakeContexts.last['history'];
        final text = '$history';
        for (final line in [
          '뭐라고 했지?',
          '오후 3시 확정을 묻고 있어요',
          ApprovalReplyText.checking,
        ]) {
          expect(text, isNot(contains(line)), reason: line);
        }
      },
    );

    testWidgets(
      'AC-012b: "승인해" with no approval card asks the new server and shows its reply',
      (tester) async {
        final app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타', status: 'completed')],
          features: features,
        );
        app.calls.intakeResult = IntakeResult(
          draft: PlanDraft.blank('승인해'),
          hasIntent: true,
          intent: ChatIntent.chitchat,
          intentConfidence: 0.9,
          intentSource: IntentSource.llm,
          reply: '지금 기다리는 승인 요청이 없어요.',
        );
        await sendText(tester, '승인해');
        await frames(tester);
        expect(app.calls.intakeCalls, ['승인해']);
        expect(assistantSaid(tester, '지금 기다리는 승인 요청이 없어요.'), 1);
      },
    );
  });
}
