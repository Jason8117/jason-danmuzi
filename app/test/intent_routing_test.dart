// SPEC-INTENT-001 M4: the pure intent branch table (AC-003, AC-004, AC-006d, AC-008, AC-022b, AC-023).
import 'package:callmate/features/assistant/intent_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';

IntakeResult result(
  String intent, {
  double confidence = 0.9,
  String source = 'llm',
  Map<String, Object?> extra = const {},
}) => IntakeResult.fromJson({
  'draft': {'goal': 'g'},
  'intent': intent,
  'intentConfidence': confidence,
  'intentSource': source,
  ...extra,
});

void main() {
  test('call at or above 0.7 keeps today\'s call flow; below it asks back', () {
    expect(
      routeFor(result('call'), lookupEnabled: true),
      isA<CallRoute>().having((r) => r.allowAuto, 'auto', isTrue),
    );
    expect(
      routeFor(result('call', confidence: 0.5), lookupEnabled: true),
      isA<AskRoute>(),
    );
  });

  test('lookup and answer at or above 0.6 look up; a clarify or a low confidence asks back', () {
    expect(
      routeFor(
        result('lookup', confidence: 0.6, extra: {'lookupQuery': 'q'}),
        lookupEnabled: true,
      ),
      isA<LookupRoute>()
          .having((r) => r.query, 'query', 'q')
          .having((r) => r.kind, 'kind', LookupKind.lookup),
    );
    expect(
      routeFor(result('answer'), lookupEnabled: true),
      isA<LookupRoute>().having((r) => r.kind, 'kind', LookupKind.answer),
    );
    expect(
      routeFor(result('lookup', confidence: 0.5), lookupEnabled: true),
      isA<AskRoute>(),
    );
    final near = routeFor(
      result(
        'lookup',
        extra: {
          'clarify': {'question': '어느 동네에서 찾을까요?', 'choices': <String>[]},
        },
      ),
      lookupEnabled: true,
    ) as AskRoute;
    expect(near.question, '어느 동네에서 찾을까요?');
    expect(near.chips, isEmpty);
  });

  test('unclear: the default question and both chips; server choices first; no search chip without lookup', () {
    final plain = routeFor(
      result('unclear', confidence: 0.3),
      lookupEnabled: true,
    ) as AskRoute;
    expect(plain.question, '전화로 알아볼까요, 검색으로 알아볼까요?');
    expect(plain.chips, [const AskChip.call(), const AskChip.search()]);
    final served = routeFor(
      result(
        'unclear',
        extra: {
          'clarify': {
            'question': '어떤 걸 할까요?',
            'choices': ['a', 'b', 'c'],
          },
        },
      ),
      lookupEnabled: false,
    ) as AskRoute;
    expect(served.chips, [
      const AskChip.text('a'),
      const AskChip.text('b'),
      const AskChip.text('c'),
      const AskChip.call(),
    ]);
  });

  test('reminder, tasks, chitchat and card actions', () {
    expect(
      routeFor(result('reminder'), lookupEnabled: true),
      isA<ReminderRoute>(),
    );
    expect(
      routeFor(
        result('task_cancel', extra: {'taskId': 't1'}),
        lookupEnabled: true,
      ),
      isA<TaskRoute>()
          .having((r) => r.taskId, 'id', 't1')
          .having((r) => r.button, 'button', '취소'),
    );
    expect(
      routeFor(result('schedule_change'), lookupEnabled: true),
      isA<TaskRoute>().having((r) => r.button, 'b', '시간 바꾸기'),
    );
    expect(
      routeFor(result('task_edit'), lookupEnabled: true),
      isA<TaskRoute>().having((r) => r.button, 'b', '다시 걸기'),
    );
    expect(
      routeFor(
        result('chitchat', extra: {'reply': '안녕하세요!'}),
        lookupEnabled: true,
      ),
      isA<ChitchatRoute>().having((r) => r.reply, 'r', '안녕하세요!'),
    );
    expect(
      (routeFor(
        result('chitchat'),
        lookupEnabled: true,
      ) as ChitchatRoute).reply,
      '무엇을 도와드릴까요? 전화 걸기, 알아보기, 반복 알림을 맡길 수 있어요',
    );
    expect(
      routeFor(
        result(
          'card_action',
          extra: {
            'cardAction': {'kind': 'start'},
          },
        ),
        lookupEnabled: true,
      ),
      isA<CardActionRoute>(),
    );
    expect(
      routeFor(result('card_action'), lookupEnabled: true),
      isA<AskRoute>(),
    );
  });

  test('without the AI: a call opens the card only; unclear explains, a fallback offers a retry', () {
    expect(
      routeFor(
        result('call', confidence: 0.7, source: 'heuristic'),
        lookupEnabled: false,
      ),
      isA<CallRoute>().having((r) => r.allowAuto, 'auto', isFalse),
    );
    expect(
      routeFor(
        result('call', confidence: 0.7, source: 'fallback'),
        lookupEnabled: true,
      ),
      isA<CallRoute>().having((r) => r.allowAuto, 'auto', isFalse),
    );
    final none = routeFor(
      result('unclear', confidence: 0, source: 'heuristic'),
      lookupEnabled: false,
    ) as NoAiRoute;
    expect(
      none.text,
      "이 서버에는 AI가 연결되지 않아 알아보기나 질문에 답할 수 없어요. 전화를 맡기려면 '○○에 전화해 줘'처럼 말씀해 주세요",
    );
    expect(none.retry, isFalse);
    final failed = routeFor(
      result('unclear', confidence: 0, source: 'fallback'),
      lookupEnabled: true,
    ) as NoAiRoute;
    expect(
      failed.text,
      aiDownWithLookupText,
    ); // lookup listed: the line names the search chip too
    expect(failed.retry, isTrue);
    expect(failed.chips, [
      const AskChip.retry(),
      const AskChip.entrust(),
      const AskChip.search(),
    ]);
    expect(none.chips, [const AskChip.entrust()]);
  });

  test('a card action reaches only the card it belongs to (AC-006d)', () {
    const pick = CardAction(CardActionKind.pick, index: 1);
    const save = CardAction(CardActionKind.save);
    expect(
      commandForCard(pick, ChatPromptKind.places),
      isA<ChatPick>().having((c) => c.index, 'i', 1),
    );
    expect(commandForCard(pick, ChatPromptKind.confirm), isNull);
    expect(commandForCard(save, ChatPromptKind.profile), isA<ChatSave>());
    expect(commandForCard(save, ChatPromptKind.places), isNull);
    expect(
      commandForCard(
        const CardAction(CardActionKind.start),
        ChatPromptKind.confirm,
      ),
      isA<ChatStart>(),
    );
    expect(
      commandForCard(
        const CardAction(CardActionKind.start),
        ChatPromptKind.places,
      ),
      isNull,
    );
    expect(
      commandForCard(
        const CardAction(CardActionKind.edit),
        ChatPromptKind.countdown,
      ),
      isA<ChatEdit>(),
    );
    expect(
      commandForCard(
        const CardAction(CardActionKind.cancel),
        ChatPromptKind.places,
      ),
      isA<ChatCancel>(),
    );
    expect(
      commandForCard(const CardAction(CardActionKind.cancel), null),
      isNull,
    );
  });
}
