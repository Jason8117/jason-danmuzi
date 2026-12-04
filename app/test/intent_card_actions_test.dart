// SPEC-INTENT-001 M4: card actions and the gates (AC-006, AC-009b, AC-011). Only fakes; the clock is never moved
// past a countdown.
import 'dart:async';

import 'package:callmate/app.dart';
import 'package:callmate/features/assistant/conversation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';

import 'chat_test.dart' show pumpChat, sendText, HoldingCallsRepository;
import 'support/shell_support.dart' show settle;

const intentServer = ServerInfo(
  realCalls: false,
  brain: 'openai',
  features: {'intent', 'intake_target', 'lookup'},
);

const callDraft = {
  'goal': '금요일 7시 예약',
  'targetName': 'OO치과',
  'phoneNumber': '+8221234567',
};

IntakeResult answer(
  String intent, {
  Map<String, Object?> extra = const {},
  double confidence = 0.9,
}) => IntakeResult.fromJson({
  'draft': callDraft,
  'missing': <String>[],
  'source': 'llm',
  'intent': intent,
  'intentConfidence': confidence,
  'intentSource': 'llm',
  ...extra,
});

ConversationState chatOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(CallMateApp)))
        .read(conversationProvider);

/// Opens the app and, for [card], puts that card in the slot through the server's own answers.
Future<HoldingCallsRepository> withCard(
  WidgetTester tester,
  String card, {
  ServerInfo server = intentServer,
}) async {
  final app = await pumpChat(
    tester,
    intake: card == 'places' ? placeAnswer : answer('call'),
    setup: (repo) => repo.serverInfoValue = server,
    prefs: {
      if (card != 'nameForm') 'requesterName': '김민수',
      'trustNoticeAcknowledged': true,
      'androidSpeechServiceNoticeAcknowledged': true,
      // The confirm card first; a countdown only when the AI asks for it (start). The place card runs in auto
      // mode so a pick goes on to a countdown, the longest way a card action can go (sync audit 1 S2).
      'callStartMode': card == 'places' ? 'auto' : 'confirm',
    },
  );
  final calls = app.calls;
  if (card == 'none') return calls;
  if (card == 'places') {
    await sendText(tester, '강남역 파스타집 금요일 7시 2명 예약해 줘');
    expect(chatOf(tester).pending, isA<PlacesPrompt>());
    return calls;
  }
  if (card == 'nameForm') {
    await sendText(tester, 'OO치과에 전화해서 예약해 줘');
    expect(chatOf(tester).pending, isA<ProfilePrompt>());
    return calls;
  }
  await sendText(tester, 'OO치과에 전화해서 예약해 줘');
  expect(chatOf(tester).pending, isA<ConfirmPrompt>());
  if (card == 'countdown') {
    calls.intakeResult = answer(
      'card_action',
      extra: {
        'cardAction': {'kind': 'start'},
      },
    );
    await sendText(tester, '그래 그걸로 해');
    expect(chatOf(tester).pending, isA<CountdownPrompt>());
  }
  return calls;
}

/// Sync audit 1 S2: a call request without a number opens the place card.
final placeAnswer = IntakeResult.fromJson({
  'draft': {
    'goal': '강남역 파스타집 금요일 7시 2명 예약해 줘',
    'targetName': null,
    'phoneNumber': null,
  },
  'missing': ['targetName', 'phoneNumber'],
  'source': 'llm',
  'placeQuery': '강남역 파스타집',
  'placeQuerySource': 'llm',
  'intent': 'call',
  'intentConfidence': 0.9,
  'intentSource': 'llm',
});

int sideEffects(HoldingCallsRepository calls) => calls.callLog
    .where((c) => c == 'create' || c == 'approvePlan' || c == 'decide')
    .length;

void main() {
  testWidgets(
    'a: exact commands need no server: "취소해 주세요." cancels the confirm card',
    (tester) async {
      final calls = await withCard(tester, 'confirm');
      final intakes = calls.intakeCalls.length;
      await sendText(tester, '취소해 주세요.');
      expect(chatOf(tester).pending, isNull);
      expect(calls.intakeCalls.length, intakes);
    },
  );

  testWidgets(
    'b: a countdown stops at once for another sentence; the server\'s edit opens the fields',
    (tester) async {
      final calls = await withCard(tester, 'countdown');
      calls.intakeResult = answer(
        'card_action',
        extra: {
          'cardAction': {'kind': 'edit'},
        },
      );
      final hold = Completer<void>();
      calls.intakeHold = hold;
      await sendText(tester, '아 잠깐 그 집 말고 다른 데');
      // Before the server answers: the countdown is stopped, still on screen.
      expect(find.textContaining('잠시 멈췄어요'), findsWidgets);
      expect(chatOf(tester).pending, isA<CountdownPrompt>());
      hold.complete();
      await settle(tester);
      expect(chatOf(tester).pending, isA<ConfirmPrompt>());
      expect(sideEffects(calls), 0);
    },
  );

  testWidgets(
    'c: the server\'s start opens a countdown from 5 s and creates nothing',
    (tester) async {
      final calls = await withCard(tester, 'countdown');
      expect(find.textContaining('5초 뒤'), findsWidgets);
      expect(sideEffects(calls), 0);
    },
  );

  testWidgets('d: a pick on the confirm card changes nothing', (tester) async {
    final calls = await withCard(tester, 'confirm');
    final before = chatOf(tester).pending;
    calls.intakeResult = answer(
      'card_action',
      extra: {
        'cardAction': {'kind': 'pick', 'index': 1},
      },
    );
    await sendText(tester, '두 번째 거');
    expect(chatOf(tester).pending, same(before));
  });

  testWidgets(
    'older server: "응 걸어" on a countdown stops it and nothing dials (AC-009b)',
    (tester) async {
      final calls = await withCard(
        tester,
        'confirm',
        server: const ServerInfo(
          realCalls: false,
          brain: 'heuristic',
          features: {'intake_target'},
        ),
      );
      // An old server never answers card actions: open the countdown by the card's own start command ("걸어").
      await sendText(tester, '걸어');
      expect(chatOf(tester).pending, isA<CountdownPrompt>());
      calls.intakeResult = IntakeResult.fromJson({
        'draft': callDraft,
        'missing': <String>[],
      });
      await sendText(tester, '응 걸어');
      expect(sideEffects(calls), 0);
      expect(chatOf(tester).pending, isNot(isA<CountdownPrompt>()));
    },
  );

  group(
    'AC-011: no intent answer creates, approves or rejects anything by itself',
    () {
      const intents = [
        'call',
        'lookup',
        'answer',
        'reminder',
        'schedule_change',
        'task_cancel',
        'task_edit',
        'card_action',
        'chitchat',
        'unclear',
      ];
      const actions = ['cancel', 'edit', 'start', 'save', 'pick'];
      for (final card in [
        'none',
        'confirm',
        'countdown',
        'places',
        'nameForm',
      ]) {
        for (final (i, intent) in intents.indexed) {
          final action = actions[i % actions.length];
          testWidgets('$card × $intent × $action', (tester) async {
            final calls = await withCard(tester, card);
            calls.intakeResult = answer(
              intent,
              extra: {
                'cardAction': {'kind': action, 'index': 0},
                'lookupQuery': 'q',
                'taskId': 'x',
              },
            );
            await sendText(tester, '아무 말');
            expect(sideEffects(calls), 0);
          });
        }
        for (final action in actions) {
          testWidgets('$card × card_action × $action', (tester) async {
            final calls = await withCard(tester, card);
            calls.intakeResult = answer(
              'card_action',
              extra: {
                'cardAction': {'kind': action, 'index': 0},
              },
            );
            await sendText(tester, '아무 말');
            expect(sideEffects(calls), 0);
          });
        }
      }
    },
  );

  testWidgets(
    'sync audit 1 S2: an AI pick on the place card goes no further than a countdown; nothing is created',
    (tester) async {
      final calls = await withCard(tester, 'places');
      calls.intakeResult = answer(
        'card_action',
        extra: {
          'cardAction': {'kind': 'pick', 'index': 1},
        },
      );
      await sendText(tester, '두 번째 거');
      final pending = chatOf(tester).pending;
      expect(
        pending is CountdownPrompt || pending is ConfirmPrompt,
        isTrue,
        reason: '$pending',
      );
      expect(sideEffects(calls), 0);
    },
  );
}
