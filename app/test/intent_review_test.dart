// SPEC-INTENT-001 owner web review fixes (2026-12-03): the history stays visible under an ask-back or no-AI line,
// and the no-AI wording matches the chips it shows.
import 'package:callmate/features/assistant/intent_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'chat_test.dart' show pumpChat, sendText;
import 'support/shell_support.dart' show shellNow;

const fakeLookupServer = ServerInfo(
  realCalls: false,
  brain: 'heuristic',
  features: {'intent', 'intake_target', 'lookup'},
);

final noAi = IntakeResult.fromJson({
  'draft': {'goal': '마곡역 치과 확인해줘'},
  'missing': <String>[],
  'source': 'heuristic',
  'intent': 'unclear',
  'intentConfidence': 0,
  'intentSource': 'heuristic',
});

final seed = <StoredChatEntry>[
  UserSaid(id: 'h1', createdAt: shellNow, text: '이전에 보낸 말', spoken: false),
  AssistantSaid(
    id: 'h2',
    createdAt: shellNow.add(const Duration(seconds: 1)),
    text: '이전 도우미 말',
  ),
  LookupAnswer(
    id: 'h3',
    createdAt: shellNow.add(const Duration(seconds: 2)),
    result: LookupResult.fromJson({
      'answer': '이전 답 블록',
      'candidates': <Object>[],
      'sources': <Object>[],
    }),
  ),
  Summary(
    id: 'h4',
    createdAt: shellNow.add(const Duration(seconds: 3)),
    kind: SummaryKind.cancelled,
  ),
];

void main() {
  testWidgets('every earlier entry stays in the list under the no-AI line', (
    tester,
  ) async {
    await pumpChat(
      tester,
      intake: noAi,
      seed: seed,
      size: const Size(390, 844),
      setup: (repo) => repo.serverInfoValue = fakeLookupServer,
    );
    expect(find.text('이전 답 블록'), findsOneWidget);
    await sendText(tester, '마곡역 치과 확인해줘');
    expect(find.byKey(const Key('chat-intent-slot')), findsOneWidget);
    // Scrolled to the top, each earlier entry is on screen (not just built).
    final list = find.byType(Scrollable).first;
    for (var i = 0; i < 10; i++) {
      await tester.drag(list, const Offset(0, 400));
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 400));
    for (final text in ['이전에 보낸 말', '이전 도우미 말', '이전 답 블록']) {
      expect(find.text(text).hitTestable(), findsWidgets, reason: text);
    }
    expect(find.textContaining('취소했어요').hitTestable(), findsWidgets);
  });

  testWidgets(
    'control: the same scroll shows the earlier entries without a slot',
    (tester) async {
      await pumpChat(
        tester,
        intake: noAi,
        seed: seed,
        size: const Size(390, 844),
        setup: (repo) => repo.serverInfoValue = fakeLookupServer,
      );
      final list = find.byType(Scrollable).first;
      for (var i = 0; i < 10; i++) {
        await tester.drag(list, const Offset(0, 400));
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('이전에 보낸 말').hitTestable(), findsWidgets);
    },
  );

  test('the no-AI line matches its chips', () {
    const withSearch = NoAiRoute(retry: false, lookup: true);
    expect(
      withSearch.text,
      '이 서버에는 AI가 연결되지 않아 부탁의 뜻을 판단하지 못했어요. 전화로 맡기거나 검색으로 알아볼 수 있어요.',
    );
    expect(withSearch.chips, contains(const AskChip.search()));
    const plain = NoAiRoute(retry: false);
    expect(plain.text, noAiText);
    expect(plain.chips, isNot(contains(const AskChip.search())));
  });

  test('the AI-failure line matches its chips too', () {
    const withSearch = NoAiRoute(retry: true, lookup: true);
    expect(
      withSearch.text,
      '지금 AI가 답하지 않아 부탁의 뜻을 판단하지 못했어요. 다시 시도하거나, 전화로 맡기거나 검색으로 알아볼 수 있어요.',
    );
    expect(withSearch.chips, [
      const AskChip.retry(),
      const AskChip.entrust(),
      const AskChip.search(),
    ]);
    const plain = NoAiRoute(retry: true);
    expect(plain.text, aiDownText);
    expect(plain.chips, isNot(contains(const AskChip.search())));
  });
}
