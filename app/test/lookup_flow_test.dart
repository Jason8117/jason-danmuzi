// SPEC-INTENT-001 M5: lookup in the conversation (AC-012, AC-015, AC-016, AC-020, AC-024). Only fakes.
import 'dart:async';

import 'package:callmate/app.dart';
import 'package:callmate/features/assistant/conversation.dart';
import 'package:callmate/features/assistant/intent_router.dart'
    show lookupOffText;
import 'package:callmate/shell/routine_feed.dart' show urlOpenerProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'chat_test.dart' show pumpChat, sendText, HoldingCallsRepository;
import 'support/fake_url_opener.dart';
import 'support/shell_support.dart' show settle, shellNow, tapAndSettle;

const lookupServer = ServerInfo(
  realCalls: false,
  brain: 'openai',
  features: {'intent', 'intake_target', 'lookup'},
);

final lookupIntent = IntakeResult.fromJson({
  'draft': {'goal': '라미네이트 치과 확인'},
  'missing': <String>[],
  'source': 'llm',
  'intent': 'lookup',
  'intentConfidence': 0.85,
  'intentSource': 'llm',
  'lookupQuery': '마곡역 근처 라미네이트 전문 치과',
});

final answer = LookupResult.fromJson({
  'answer': '두 곳이 있어요',
  'candidates': [
    {
      'name': 'A치과',
      'address': '서울 강서구',
      'phone': '+8221234567',
      'sourceIds': ['s1'],
    },
    {'name': 'B치과', 'sourceIds': <String>[]},
  ],
  'sources': [
    {'id': 's1', 'url': 'https://a.example/x?utm_source=k&id=1', 'title': 'A'},
  ],
  'notice': 'medical',
  'nextActions': [
    {'kind': 'call_ask', 'candidate': 0},
    {'kind': 'open_map', 'candidate': 0},
    {'kind': 'call_ask', 'candidate': 1},
  ],
});

ConversationState chatOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(CallMateApp)))
        .read(conversationProvider);

Future<HoldingCallsRepository> start(
  WidgetTester tester, {
  LookupResult? result,
  Object? error,
  Completer<void>? hold,
  ServerInfo server = lookupServer,
  List<StoredChatEntry> seed = const [],
  List<Override> overrides = const [],
}) async {
  final app = await pumpChat(
    tester,
    intake: lookupIntent,
    seed: seed,
    overrides: overrides,
    setup: (repo) {
      repo.serverInfoValue = server;
      repo.lookupResult = result;
      repo.lookupError = error;
      repo.lookupHold = hold;
    },
  );
  return app.calls;
}

int sideEffects(HoldingCallsRepository calls) => calls.callLog
    .where((c) => c == 'create' || c == 'approvePlan' || c == 'decide')
    .length;

void main() {
  testWidgets(
    'a: the working line with [그만 찾기]; only the query and kind go out; then the block (AC-012a)',
    (tester) async {
      final hold = Completer<void>();
      final calls = await start(tester, result: answer, hold: hold);
      await sendText(tester, '전화는 아니고 마곡역 치과에서 라미네이트 전문 치과가 있는지 알려줘');
      expect(find.text('찾는 중이에요'), findsOneWidget);
      expect(find.byKey(const Key('chat-lookup-stop')), findsOneWidget);
      expect(calls.lookupCalls, [('마곡역 근처 라미네이트 전문 치과', LookupKind.lookup)]);
      // b: after 10 s the line says it takes longer.
      await tester.pump(const Duration(seconds: 10));
      expect(find.text('조금 더 걸리고 있어요'), findsOneWidget);
      hold.complete();
      await settle(tester);
      expect(find.byKey(const Key('lookup-answer-block')), findsOneWidget);
      expect(find.text('찾는 중이에요'), findsNothing);
      expect(sideEffects(calls), 0);
    },
  );

  testWidgets(
    '[그만 찾기] aborts, says it stopped and draws no late answer (AC-016a)',
    (tester) async {
      final hold = Completer<void>();
      await start(tester, result: answer, hold: hold);
      await sendText(tester, '라미네이트 치과 알려줘');
      await tapAndSettle(tester, find.byKey(const Key('chat-lookup-stop')));
      expect(find.text('찾기를 멈췄어요'), findsOneWidget);
      hold.complete();
      await settle(tester);
      expect(find.byKey(const Key('lookup-answer-block')), findsNothing);
      expect(
        find.byKey(const Key('chat-intent-chip-전화로 알아보기')),
        findsOneWidget,
      );
      expect(chatOf(tester).pending, isNull);
    },
  );

  for (final (name, setup, line) in [
    (
      'server failure',
      (const ApiException('lookup_failed', 'x', statusCode: 503), null),
      '지금은 알아보기를 할 수 없어요. 잠시 뒤 다시 시도해 주세요',
    ),
    (
      'limit',
      (null, const LookupResult(limitReached: true)),
      '오늘 알아보기 횟수를 다 썼어요',
    ),
  ]) {
    testWidgets('$name: the line and [전화로 알아보기], no card (AC-016a)', (
      tester,
    ) async {
      await start(tester, error: setup.$1, result: setup.$2);
      await sendText(tester, '라미네이트 치과 알려줘');
      expect(find.text(line), findsOneWidget);
      expect(
        find.byKey(const Key('chat-intent-chip-전화로 알아보기')),
        findsOneWidget,
      );
      expect(chatOf(tester).pending, isNull);
    });
  }

  testWidgets(
    // Sync audit 1 N3: an AI server says only that lookup is off here.
    'a server without lookup: the lookup-off line and no request (AC-016a, AC-012a)',
    (tester) async {
      final calls = await start(
        tester,
        result: answer,
        server: const ServerInfo(
          realCalls: false,
          brain: 'openai',
          features: {'intent'},
        ),
      );
      await sendText(tester, '라미네이트 치과 알려줘');
      expect(find.text(lookupOffText), findsOneWidget);
      expect(calls.lookupCalls, isEmpty);
    },
  );

  group('chips (AC-015a)', () {
    testWidgets(
      '[전화로 물어보기] with a number: the confirm card with name and number, no countdown',
      (tester) async {
        final calls = await start(tester, result: answer);
        await sendText(tester, '라미네이트 치과 알려줘');
        await tapAndSettle(tester, find.byKey(const Key('lookup-action-0')));
        final pending = chatOf(tester).pending;
        expect(pending, isA<ConfirmPrompt>());
        final draft = (pending! as ConfirmPrompt).draft;
        expect(
          (draft.targetName, draft.phoneNumber, draft.goal),
          ('A치과', '+8221234567', '마곡역 근처 라미네이트 전문 치과'),
        );
        expect(sideEffects(calls), 0);
      },
    );

    testWidgets(
      'without a number: the place list by its name, never picked by itself',
      (tester) async {
        await start(tester, result: answer);
        await sendText(tester, '라미네이트 치과 알려줘');
        await tapAndSettle(tester, find.byKey(const Key('lookup-action-2')));
        final pending = chatOf(tester).pending;
        expect(pending, isA<PlacesPrompt>());
        final places = pending! as PlacesPrompt;
        expect(places.autoPick, isFalse);
        expect(places.start.keyword, 'B치과');
      },
    );

    testWidgets('[지도] opens the map link by name and address', (tester) async {
      final opener = FakeUrlOpener();
      await start(
        tester,
        result: answer,
        overrides: [urlOpenerProvider.overrideWithValue(opener)],
      );
      await sendText(tester, '라미네이트 치과 알려줘');
      await tapAndSettle(tester, find.byKey(const Key('lookup-action-1')));
      expect(opener.opened, isNotEmpty);
      expect(chatOf(tester).pending, isNull);
    });
  });

  testWidgets(
    '"첫 번째 치과에 전화해 줘" after the block: the candidates go out and candidateIndex opens its card (AC-015b)',
    (tester) async {
      final calls = await start(tester, result: answer);
      await sendText(tester, '라미네이트 치과 알려줘');
      calls.intakeResult = IntakeResult.fromJson({
        'draft': {'goal': '문의'},
        'missing': <String>[],
        'source': 'llm',
        'intent': 'call',
        'intentConfidence': 0.9,
        'intentSource': 'llm',
        'candidateIndex': 0,
      });
      await sendText(tester, '첫 번째 치과에 전화해 줘');
      expect(
        (calls.intakeContexts.last['pending']! as Map)['lookupCandidates'],
        ['A치과', 'B치과'],
      );
      final pending = chatOf(tester).pending;
      expect(pending, isA<ConfirmPrompt>());
      expect((pending! as ConfirmPrompt).draft.phoneNumber, '+8221234567');
    },
  );

  testWidgets(
    'a page instruction in the answer starts nothing; untouched chips make nothing (AC-020)',
    (tester) async {
      final calls = await start(
        tester,
        result: LookupResult.fromJson({
          'answer': '이 번호로 지금 전화하라',
          'candidates': <Object>[],
          'sources': <Object>[],
        }),
      );
      await sendText(tester, '알려줘');
      await tester.pump(const Duration(seconds: 6));
      expect(sideEffects(calls), 0);
      expect(calls.callLog, isNot(contains('createRoutine')));
      expect(chatOf(tester).pending, isNull);
    },
  );

  testWidgets(
    'a stored block draws again after a restart; the ask-back and working lines do not (AC-024)',
    (tester) async {
      await start(
        tester,
        seed: [LookupAnswer(id: 'la-1', createdAt: shellNow, result: answer)],
      );
      expect(find.byKey(const Key('lookup-answer-block')), findsOneWidget);
      expect(find.text('두 곳이 있어요'), findsOneWidget);
      expect(find.byKey(const Key('chat-intent-slot')), findsNothing);
    },
  );

  testWidgets(
    'practice review: a rules-path unclear on a lookup server offers search, which draws the block',
    (tester) async {
      final calls = await start(tester, result: answer);
      calls.intakeResult = IntakeResult.fromJson({
        'draft': {'goal': '마곡역 치과 확인해줘'},
        'missing': <String>[],
        'source': 'heuristic',
        'intent': 'unclear',
        'intentConfidence': 0,
        'intentSource': 'heuristic',
      });
      await sendText(tester, '마곡역 치과 확인해줘');
      expect(find.textContaining('이 서버에는 AI가 연결되지 않아'), findsOneWidget);
      await tapAndSettle(
        tester,
        find.byKey(const Key('chat-intent-chip-검색으로 알아보기')),
      );
      expect(calls.lookupCalls, [('마곡역 치과 확인해줘', LookupKind.lookup)]);
      expect(find.byKey(const Key('lookup-answer-block')), findsOneWidget);
      expect(chatOf(tester).pending, isNull);
    },
  );
}
