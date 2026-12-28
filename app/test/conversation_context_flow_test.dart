// SPEC-MEM-001 M2 (PR②): the conversation context in the app — the reproduction case (design.md §8 pre-check 1),
// the run made from the stand-alone request (AC-002a/b), the carry line and its deletion (AC-007a/b), and the bodies
// of before toward a server without conversation_context (AC-019a). Only fakes: no server.
import 'dart:convert';

import 'package:callmate/core/chat/chat_carry_store.dart';
import 'package:callmate/core/chat/chat_delete_dialog.dart';
import 'package:callmate/core/chat/device_conversation_store.dart';
import 'package:callmate/features/assistant/runs/chat_runs.dart';
import 'package:callmate/shell/navigation.dart';
import 'package:callmate/shell/run_feed.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart' show Key;

import '../../packages/kolbi_core/test/conversation_fixture.dart';
import 'chat_storage_test.dart' show back;
import 'chat_test.dart' show ChatApp, named, pumpChat, sendText;
import 'intent_flow_test.dart' show intent;
import 'run_flow_test.dart' show FakeRunsRepository, run, runsServer;
import 'support/shell_support.dart';

const memoryServer = ServerInfo(
  realCalls: false,
  brain: 'openai',
  features: {
    'intent',
    'intake_target',
    'lookup',
    'agent_runs',
    'conversation_context',
    'memory',
  },
);

const _owner = 'mine';
const _carryKey = '$chatCarryKeyPrefix$_owner';
const _said = '최저가 세일로 찾아줘';
const _request = '젠틀몬스터 선글라스 최저가 세일 찾아 줘';
const _topic = '젠틀몬스터 선글라스 가격 비교 중';

/// The intake answer for [_said] from a server with the feature: a task, the stand-alone request, the carry.
IntakeResult _taskAnswer({Map<String, Object?> extra = const {}}) => intent(
  'task',
  confidence: 0.88,
  extra: {'request': _request, 'carry': _topic, ...extra},
);

String _storedCarry(String source) => jsonEncode(
  ConversationCarry.of(
    _topic,
    sourceEntryId: source,
    updatedAt: shellNow,
  )!.toJson(),
);

Future<(ChatApp, FakeRunsRepository)> _start(
  WidgetTester tester, {
  ServerInfo server = memoryServer,
  IntakeResult? intake,
  List<StoredChatEntry> seed = const [],
  Map<String, Object> prefs = const {},
}) async {
  final runs = FakeRunsRepository()..created = run();
  final app = await pumpChat(
    tester,
    prefs: {...named, localProfileIdKey: _owner, ...prefs},
    intake: intake ?? _taskAnswer(),
    seed: seed,
    setup: (repo) => repo.serverInfoResult = server,
    overrides: [runsRepositoryProvider.overrideWithValue(runs)],
  );
  return (app, runs);
}

List<String> _texts(Map<String, Object?> context) => [
  for (final item in (context['history'] as List?) ?? const [])
    '${(item as Map)['text']}',
];

void main() {
  group('the reproduction case (design.md §8 pre-check 1)', () {
    testWidgets(
      'inside the window: the comparison line reaches intake, the run is made from the request',
      (tester) async {
        final (app, runs) = await _start(
          tester,
          seed: sunglassesConversation(),
        );
        await sendText(tester, _said);
        final context = app.calls.intakeContexts.single;
        expect(context['conversation'], isTrue);
        expect(
          _texts(context),
          contains(
            '[할 일] 젠틀몬스터 선글라스 가격 비교해 줘 → A몰 · 129,000원 · a-shop; B몰 · 135,000원 …) · b-mall',
          ),
        );
        expect(_texts(context).last, '[찾기] 정자동 치과 → 가나치과, 다라치과');
        // AC-002a: the run is made from the request; the sentence and the context go along.
        final body = runs.bodies.single.toJson();
        expect(body['text'], _request);
        expect(body['said'], _said);
        final runContext = body['context']! as Map;
        expect(runContext['carry'], _topic);
        expect(runContext['history'], context['history']);
        expect(runs.log, ['create:$_request']);
        // design.md §2.3: the carry line is kept for the next sentence, tied to this one.
        final stored = ConversationCarry.fromJson(
          jsonDecode(app.preferences.getString(_carryKey)!),
        );
        expect(stored!.text, _topic);
        final last = app.store.entries.whereType<UserSaid>().last;
        expect(last.text, _said);
        expect(stored.sourceEntryId, last.id);
      },
    );

    testWidgets('out of the window: the carry line still carries the topic', (
      tester,
    ) async {
      final (app, runs) = await _start(
        tester,
        seed: sunglassesThenChat(8),
        prefs: {_carryKey: _storedCarry('e-ask')},
      );
      await sendText(tester, _said);
      final context = app.calls.intakeContexts.single;
      expect(_texts(context).any((t) => t.contains('젠틀몬스터')), isFalse);
      expect(context['carry'], _topic);
      expect(runs.bodies.single.toJson()['text'], _request);
      expect((runs.bodies.single.toJson()['context']! as Map)['carry'], _topic);
    });
  });

  testWidgets(
    'an answer without a carry key: the run takes the line that was sent',
    (tester) async {
      final (_, runs) = await _start(
        tester,
        seed: sunglassesConversation(),
        prefs: {_carryKey: _storedCarry('e-ask')},
        intake: intent('task', confidence: 0.88, extra: {'request': _request}),
      );
      await sendText(tester, _said);
      expect((runs.bodies.single.toJson()['context']! as Map)['carry'], _topic);
    },
  );

  group('AC-002b: no request, the sentence alone (as before)', () {
    testWidgets(
      'empty or missing request: text is the sentence, nothing else',
      (tester) async {
        for (final extra in [
          <String, Object?>{'request': ''},
          <String, Object?>{'request': null},
        ]) {
          final (_, runs) = await _start(
            tester,
            intake: intent('task', confidence: 0.88, extra: extra),
            seed: sunglassesConversation(),
          );
          await sendText(tester, _said);
          expect(
            jsonEncode(runs.bodies.single.toJson()),
            '{"text":"$_said","language":"ko"}',
          );
        }
      },
    );

    testWidgets('a lookup keeps lookupQuery, never the request (N1)', (
      tester,
    ) async {
      final (app, _) = await _start(
        tester,
        intake: intent(
          'lookup',
          confidence: 0.85,
          extra: {'lookupQuery': '선글라스 세일', 'request': _request},
        ),
      );
      await sendText(tester, _said);
      expect(app.calls.lookupCalls.single.$1, '선글라스 세일');
    });
  });

  group('AC-007: the carry goes with its sentence', () {
    testWidgets('a carry whose sentence is gone is deleted, not sent', (
      tester,
    ) async {
      final (app, _) = await _start(
        tester,
        seed: sunglassesConversation(),
        prefs: {_carryKey: _storedCarry('gone')},
        intake: intent('answer', extra: {'lookupQuery': 'q'}),
      );
      await sendText(tester, _said);
      expect(app.calls.intakeContexts.single.containsKey('carry'), isFalse);
      expect(app.preferences.containsKey(_carryKey), isFalse);
    });

    testWidgets('a null carry clears it; an answer without the key leaves it', (
      tester,
    ) async {
      final (app, _) = await _start(
        tester,
        seed: sunglassesConversation(),
        prefs: {_carryKey: _storedCarry('e-ask')},
        intake: intent('answer', extra: {'lookupQuery': 'q'}),
      );
      await sendText(tester, _said);
      expect(app.preferences.getString(_carryKey), _storedCarry('e-ask'));
      app.calls.intakeResult = intent(
        'answer',
        extra: {'lookupQuery': 'q', 'carry': null},
      );
      await sendText(tester, '다른 거');
      expect(app.preferences.containsKey(_carryKey), isFalse);
    });

    testWidgets(
      'a: clearing the conversation clears the carry; b: the dialog says what stays',
      (tester) async {
        final (app, _) = await _start(
          tester,
          seed: sunglassesConversation(),
          prefs: {_carryKey: _storedCarry('e-ask')},
        );
        openAssistantSettings(appRouter(tester));
        await settle(tester);
        await tapAndSettle(tester, find.byKey(const Key('chat-history-clear')));
        expect(find.textContaining(chatClearMemoryStays), findsOneWidget);
        expect(find.textContaining(chatClearRunContextStays), findsOneWidget);
        await tapAndSettle(
          tester,
          find.byKey(const Key('chat-delete-confirm')),
        );
        await back(tester);
        expect(app.preferences.containsKey(_carryKey), isFalse);
      },
    );

    testWidgets('without the feature the dialog says what it said before', (
      tester,
    ) async {
      await _start(tester, server: runsServer);
      openAssistantSettings(appRouter(tester));
      await settle(tester);
      await tapAndSettle(tester, find.byKey(const Key('chat-history-clear')));
      expect(
        find.text('이 기기에 남은 AI 비서와의 대화가 모두 지워져요. 업무와 설정은 그대로예요.'),
        findsOneWidget,
      );
      expect(find.textContaining(chatClearMemoryStays), findsNothing);
    });
  });

  group('AC-019a: a server without conversation_context gets the bodies of before', () {
    testWidgets(
      'intake: 6 bubbles, no results, no marker, no carry; runs: the sentence',
      (tester) async {
        final (app, runs) = await _start(
          tester,
          server: runsServer,
          seed: sunglassesConversation(),
          prefs: {_carryKey: _storedCarry('e-ask')},
        );
        await sendText(tester, _said);
        final context = app.calls.intakeContexts.single;
        expect(
          jsonEncode(context['history']),
          jsonEncode([
            {'role': 'user', 'text': '젠틀몬스터 선글라스 가격 비교해 줘'},
            {'role': 'assistant', 'text': '비교했어요'},
          ]),
        );
        expect(context.keys, isNot(contains('conversation')));
        expect(context.keys, isNot(contains('carry')));
        // The server's request field is ignored (it never comes from an older server; here it is forced).
        expect(
          jsonEncode(runs.bodies.single.toJson()),
          '{"text":"$_said","language":"ko"}',
        );
        // Nothing written either.
        expect(app.preferences.getString(_carryKey), _storedCarry('e-ask'));
      },
    );

    test('runBodyFor without a request is the body of before', () {
      expect(
        jsonEncode(runBodyFor('노트북 가격').toJson()),
        '{"text":"노트북 가격","language":"ko"}',
      );
    });
  });
}
