// SPEC-INTENT-001 M4: the conversation branches on the server's intent (AC-003 .. AC-011, AC-022, AC-023). Only
// fakes: no real calls, no server (epic D-6).
import 'package:callmate/app.dart';
import 'package:callmate/features/assistant/assistant_screen.dart'
    show reminderRuleProvider;
import 'package:callmate/features/assistant/conversation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'chat_test.dart' show pumpChat, sendText, HoldingCallsRepository;
import 'support/shell_support.dart';

const intentServer = ServerInfo(
  realCalls: false,
  brain: 'openai',
  features: {'intent', 'intake_target', 'lookup'},
);
const noLookupServer = ServerInfo(
  realCalls: false,
  brain: 'heuristic',
  features: {'intent', 'intake_target'},
);

IntakeResult intent(
  String intent, {
  double confidence = 0.9,
  String source = 'llm',
  Map<String, Object?> extra = const {},
  Map<String, Object?> draft = const {'goal': '치과 확인'},
}) => IntakeResult.fromJson({
  'draft': draft,
  'missing': <String>[],
  'source': source == 'llm' ? 'llm' : 'heuristic',
  'intent': intent,
  'intentConfidence': confidence,
  'intentSource': source,
  ...extra,
});

/// Wraps the device reminder rule so the tests can count its calls.
class RuleSpy {
  int calls = 0;
  RoutineDraft? call(String text) {
    calls++;
    return reminderDraftFor(text);
  }
}

ConversationState chatOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(CallMateApp)))
        .read(conversationProvider);

Finder chip(String label) => find.byKey(Key('chat-intent-chip-$label'));

Future<(HoldingCallsRepository, RuleSpy)> start(
  WidgetTester tester, {
  required IntakeResult result,
  ServerInfo server = intentServer,
  void Function(HoldingCallsRepository repo)? setup,
}) async {
  final spy = RuleSpy();
  final app = await pumpChat(
    tester,
    intake: result,
    setup: (repo) {
      repo.serverInfoValue = server;
      setup?.call(repo);
    },
    overrides: [reminderRuleProvider.overrideWithValue(spy.call)],
  );
  return (app.calls, spy);
}

bool hasCallCard(WidgetTester tester) {
  final pending = chatOf(tester).pending;
  return pending is ConfirmPrompt ||
      pending is CountdownPrompt ||
      pending is PlacesPrompt;
}

void main() {
  group('the owner\'s two sentences (acceptance.md table)', () {
    testWidgets(
      '"마곡역 치과 확인해줘" as unclear: the ask-back line and both chips, no call card',
      (tester) async {
        final (calls, _) = await start(
          tester,
          result: intent('unclear', confidence: 0.45),
        );
        await sendText(tester, '마곡역 치과 확인해줘');
        expect(hasCallCard(tester), isFalse);
        expect(find.text('전화로 알아볼까요, 검색으로 알아볼까요?'), findsOneWidget);
        expect(chip('전화로 알아보기'), findsOneWidget);
        expect(chip('검색으로 알아보기'), findsOneWidget);
        expect(calls.callLog.where((c) => c == 'intake'), hasLength(1));
        expect(calls.callLog, isNot(contains('lookup')));
      },
    );

    testWidgets(
      'the negated sentence as lookup: a lookup request with the server\'s query, no call card',
      (tester) async {
        final (calls, _) = await start(
          tester,
          result: intent(
            'lookup',
            confidence: 0.85,
            extra: {'lookupQuery': '마곡역 근처 라미네이트 전문 치과'},
          ),
          setup: (repo) => repo.lookupResult = LookupResult.fromJson({
            'answer': '두 곳이 있어요',
            'candidates': <Object>[],
            'sources': <Object>[],
          }),
        );
        await sendText(tester, '전화는 아니고 마곡역 치과에서 라미네이트 전문 치과가 있는지 알려줘');
        expect(hasCallCard(tester), isFalse);
        expect(calls.lookupCalls, [('마곡역 근처 라미네이트 전문 치과', LookupKind.lookup)]);
        expect(
          chatOf(tester).entries.whereType<LookupAnswer>().single.result.answer,
          '두 곳이 있어요',
        );
      },
    );

    testWidgets(
      'on a server without AI: the honest line and [전화로 맡기기], no call card (AC-022b)',
      (tester) async {
        await start(
          tester,
          result: intent('unclear', confidence: 0, source: 'heuristic'),
          server: noLookupServer,
        );
        await sendText(tester, '마곡역 치과 확인해줘');
        expect(hasCallCard(tester), isFalse);
        expect(find.textContaining('이 서버에는 AI가 연결되지 않아'), findsOneWidget);
        expect(chip('전화로 맡기기'), findsOneWidget);
        expect(chip('다시 시도'), findsNothing);
      },
    );
  });

  group('branches (AC-003)', () {
    testWidgets('call at 0.9 keeps today\'s flow: the confirm card', (
      tester,
    ) async {
      await start(
        tester,
        result: intent(
          'call',
          draft: {
            'goal': '예약',
            'targetName': 'OO치과',
            'phoneNumber': '+8221234567',
          },
        ),
      );
      await sendText(tester, 'OO치과에 전화해서 예약해 줘');
      expect(chatOf(tester).pending, isA<ConfirmPrompt>());
    });

    for (final (name, result) in [
      ('call 0.5', intent('call', confidence: 0.5)),
      ('answer', intent('answer', extra: {'lookupQuery': 'q'})),
      ('chitchat', intent('chitchat', extra: {'reply': '안녕하세요!'})),
      ('unclear', intent('unclear')),
    ]) {
      testWidgets('$name opens no confirm, countdown or place card', (
        tester,
      ) async {
        await start(tester, result: result);
        await sendText(tester, '부탁');
        expect(hasCallCard(tester), isFalse);
        expect(find.byKey(const Key('chat-confirm-start')), findsNothing);
      });
    }
  });

  testWidgets(
    '[전화로 알아보기] opens the same draft on the confirm card without a countdown; nothing more is sent before (AC-004a)',
    (tester) async {
      final (calls, _) = await start(
        tester,
        result: intent(
          'unclear',
          draft: {
            'goal': '치과 확인',
            'targetName': 'OO치과',
            'phoneNumber': '+8221234567',
          },
        ),
      );
      await sendText(tester, '마곡역 치과 확인해줘');
      final before = List.of(calls.callLog);
      await tester.pump(const Duration(seconds: 2));
      expect(calls.callLog, before);
      await tapAndSettle(tester, chip('전화로 알아보기'));
      expect(chatOf(tester).pending, isA<ConfirmPrompt>());
      expect(
        (chatOf(tester).pending! as ConfirmPrompt).draft.targetName,
        'OO치과',
      );
      expect(calls.callLog, isNot(contains('create')));
    },
  );

  testWidgets(
    'the "근처" ask-back has no chips and the next sentence carries both lines in history (AC-004b)',
    (tester) async {
      final (calls, _) = await start(
        tester,
        result: intent(
          'lookup',
          extra: {
            'clarify': {'question': '어느 동네에서 찾을까요?', 'choices': <String>[]},
          },
        ),
      );
      await sendText(tester, '근처 약국 알려줘');
      expect(find.text('어느 동네에서 찾을까요?'), findsOneWidget);
      expect(chip('전화로 알아보기'), findsNothing);
      expect(calls.lookupCalls, isEmpty);
      await sendText(tester, '마곡동');
      final history = calls.intakeContexts.last['history']! as List;
      expect(
        history.map((h) => (h as Map)['text']),
        containsAllInOrder(['근처 약국 알려줘', '어느 동네에서 찾을까요?']),
      );
    },
  );

  testWidgets(
    'reminder opens the form with the server\'s values; the device rule is not called (AC-005, AC-010b)',
    (tester) async {
      final (calls, spy) = await start(
        tester,
        result: intent(
          'reminder',
          extra: {
            'reminder': {
              'title': '분리수거',
              'schedule': {
                'freq': 'weekly',
                'time': '08:00',
                'weekdays': [1],
              },
            },
          },
        ),
      );
      await sendText(tester, '매주 월요일 아침 8시에 분리수거 알려줘');
      expect(spy.calls, 0);
      expect(find.byKey(const Key('chat-routine-form')), findsOneWidget);
      expect(find.text('분리수거'), findsWidgets);
      expect(calls.callLog, isNot(contains('createRoutine')));
    },
  );

  testWidgets(
    'chitchat says the server\'s reply; none says the fixed line (AC-008)',
    (tester) async {
      await start(
        tester,
        result: intent('chitchat', extra: {'reply': '안녕하세요!'}),
      );
      await sendText(tester, '안녕');
      expect(
        chatOf(tester).entries.whereType<AssistantSaid>().last.text,
        '안녕하세요!',
      );
    },
  );

  testWidgets(
    'a task sentence with a known task goes to it and names the button (AC-007)',
    (tester) async {
      final task = shellTask('t1', 'OO치과', status: 'scheduled');
      await start(
        tester,
        result: intent('schedule_change', extra: {'taskId': 't1'}),
        setup: (repo) => repo.tasks = [task],
      );
      await sendText(tester, 'OO치과 전화 3시로 바꿔 줘');
      expect(
        chatOf(tester).entries.whereType<AssistantSaid>().last.text,
        '이 업무는 카드의 [시간 바꾸기]로 바꿀 수 있어요',
      );
    },
  );

  testWidgets('without a taskId: the line and the task list sheet (AC-007)', (
    tester,
  ) async {
    await start(tester, result: intent('task_cancel'));
    await sendText(tester, '그거 취소해');
    expect(
      chatOf(tester).entries.whereType<AssistantSaid>().last.text,
      '어느 업무인지 찾지 못했어요',
    );
    expect(find.byKey(const Key('chat-pinned-sheet')), findsOneWidget);
  });

  group('older server and network errors (AC-009)', () {
    testWidgets(
      'a: an old server keeps the reminder rule and today\'s call flow',
      (tester) async {
        final (calls, spy) = await start(
          tester,
          result: IntakeResult.fromJson({
            'draft': {
              'goal': '예약',
              'targetName': 'OO치과',
              'phoneNumber': '+8221234567',
            },
            'missing': <String>[],
          }),
          server: const ServerInfo(realCalls: false, brain: 'heuristic'),
        );
        await sendText(tester, '매일 아침 7시에 약 먹으라고 알려줘');
        expect(spy.calls, 1);
        expect(find.byKey(const Key('chat-routine-form')), findsOneWidget);
        await sendText(tester, 'OO치과 예약해 줘');
        expect(chatOf(tester).pending, isA<ConfirmPrompt>());
        expect(calls.callLog.where((c) => c == 'intake'), hasLength(1));
      },
    );

    testWidgets(
      'c: a network error opens the reminder form by the rule; other sentences come back with the error',
      (tester) async {
        final (calls, spy) = await start(
          tester,
          result: intent('call'),
          setup: (repo) =>
              repo.intakeError = const ApiException('network', 'x'),
        );
        await sendText(tester, '매일 아침 7시에 약 먹으라고 알려줘');
        expect(spy.calls, 1);
        expect(find.byKey(const Key('chat-routine-form')), findsOneWidget);
        await sendText(tester, '치과 알아봐 줘');
        expect(hasCallCard(tester), isFalse);
        expect(calls.callLog.where((c) => c == 'intake'), hasLength(2));
      },
    );
  });

  testWidgets(
    'heuristic and fallback calls open the confirm card only, never a countdown (AC-022b)',
    (tester) async {
      for (final source in ['heuristic', 'fallback']) {
        await start(
          tester,
          result: intent(
            'call',
            confidence: 0.7,
            source: source,
            draft: {
              'goal': '예약',
              'targetName': 'OO치과',
              'phoneNumber': '+8221234567',
            },
          ),
        );
        await sendText(tester, '치과에 전화해서 예약해 줘');
        expect(chatOf(tester).pending, isA<ConfirmPrompt>(), reason: source);
      }
    },
  );

  testWidgets(
    'fallback unclear offers [다시 시도], which sends the sentence again',
    (tester) async {
      final (calls, _) = await start(
        tester,
        result: intent('unclear', confidence: 0, source: 'fallback'),
      );
      await sendText(tester, '마곡역 치과 확인해줘');
      expect(find.textContaining('지금 AI가 답하지 않아요'), findsOneWidget);
      await tapAndSettle(tester, chip('다시 시도'));
      expect(calls.intakeCalls, ['마곡역 치과 확인해줘', '마곡역 치과 확인해줘']);
    },
  );

  testWidgets(
    'a lookup server lists the search chip; without lookup it is hidden (AC-023)',
    (tester) async {
      await start(tester, result: intent('unclear'), server: noLookupServer);
      await sendText(tester, '치과');
      expect(chip('전화로 알아보기'), findsOneWidget);
      expect(chip('검색으로 알아보기'), findsNothing);
    },
  );

  testWidgets(
    'the intake request carries the context: bubbles and the card kind (AC-001c)',
    (tester) async {
      final (calls, _) = await start(
        tester,
        result: intent('chitchat', extra: {'reply': '네'}),
      );
      await sendText(tester, '안녕');
      await sendText(tester, '반가워');
      final context = calls.intakeContexts.last;
      expect((context['history']! as List).map((h) => (h as Map)['text']), [
        '안녕',
        '네',
      ]);
      expect((context['pending']! as Map)['card'], 'none');
    },
  );
}
