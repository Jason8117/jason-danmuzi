// SPEC-MEM-001 M3 + M4 (PR③): long-term memory in the conversation — the intake and run bodies (AC-009, AC-019a),
// the told / noticed / refused lines (AC-011, AC-012, AC-013), memory off and full (OD-4, OD-5), and the "기억" lines
// on a run, a confirm card and a lookup answer (AC-010, AC-015). Only fakes: no server.
import 'dart:convert';

import 'package:callmate/core/chat/device_conversation_store.dart';
import 'package:callmate/core/memory/memory_copy.dart';
import 'package:callmate/core/memory/memory_store.dart';
import 'package:callmate/features/assistant/runs/chat_runs.dart';
import 'package:callmate/shell/run_feed.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart' show Key;

import 'chat_test.dart' show ChatApp, named, pumpChat, sendText;
import 'intent_flow_test.dart' show chatOf, intent;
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

/// conversation_context without memory (the M2 server).
const contextServer = ServerInfo(
  realCalls: false,
  brain: 'openai',
  features: {
    'intent',
    'intake_target',
    'lookup',
    'agent_runs',
    'conversation_context',
  },
);

const _owner = 'mine';
const _key = '$memoryKeyPrefix$_owner';

MemoryItem _item(
  String id,
  MemoryCategory category,
  String text, {
  MemorySource source = MemorySource.told,
}) => MemoryItem(
  id: id,
  category: category,
  text: text,
  source: source,
  createdAt: shellNow,
  updatedAt: shellNow,
);

final _home = _item('a' * 32, MemoryCategory.places, '우리 집은 정자동');
final _window = _item('b' * 32, MemoryCategory.preferences, '창가 자리를 좋아함');
final _mom = _item('c' * 32, MemoryCategory.people, '엄마는 김영희');

String _stored(List<MemoryItem> items, {bool enabled = true}) =>
    jsonEncode(MemoryState(enabled: enabled, items: items).toJson());

MemoryState _state(ChatApp app) =>
    MemoryState.fromJson(jsonDecode(app.preferences.getString(_key) ?? '{}'));

Future<(ChatApp, FakeRunsRepository)> _start(
  WidgetTester tester, {
  ServerInfo server = memoryServer,
  required IntakeResult intake,
  List<MemoryItem> memory = const [],
  bool enabled = true,
  Map<String, Object> prefs = const {},
}) async {
  final runs = FakeRunsRepository()..created = run();
  final app = await pumpChat(
    tester,
    prefs: {
      ...named,
      localProfileIdKey: _owner,
      if (memory.isNotEmpty || !enabled)
        _key: _stored(memory, enabled: enabled),
      ...prefs,
    },
    intake: intake,
    setup: (repo) => repo.serverInfoResult = server,
    overrides: [runsRepositoryProvider.overrideWithValue(runs)],
  );
  return (app, runs);
}

IntakeResult _chat({Map<String, Object?> extra = const {}}) =>
    intent('chat', extra: {'reply': '네, 알겠어요', ...extra});

IntakeResult _told(String text, {String category = 'places'}) => _chat(
  extra: {
    'memoryCandidate': {'kind': 'told', 'category': category, 'text': text},
  },
);

void main() {
  group('the intake body (AC-009, design.md §3.1-3.2)', () {
    testWidgets('memory on: every fact as {id, category, text}', (
      tester,
    ) async {
      final (app, _) = await _start(
        tester,
        intake: _chat(),
        memory: [_home, _window],
      );
      await sendText(tester, '안녕');
      expect(
        jsonEncode(app.calls.intakeContexts.single['memory']),
        jsonEncode([
          {'id': _home.id, 'category': 'places', 'text': '우리 집은 정자동'},
          {'id': _window.id, 'category': 'preferences', 'text': '창가 자리를 좋아함'},
        ]),
      );
    });

    testWidgets('memory on and nothing saved: an empty list still says "on"', (
      tester,
    ) async {
      final (app, _) = await _start(tester, intake: _chat());
      await sendText(tester, '안녕');
      expect(app.calls.intakeContexts.single['memory'], isEmpty);
    });

    testWidgets('memory off (OD-5): no key at all', (tester) async {
      final (app, _) = await _start(
        tester,
        intake: _chat(),
        memory: [_home],
        enabled: false,
      );
      await sendText(tester, '안녕');
      expect(app.calls.intakeContexts.single.containsKey('memory'), isFalse);
    });
  });

  group('AC-019a: a server without memory gets the bodies of before', () {
    for (final (name, server) in [
      ('conversation_context only', contextServer),
      ('runs only', runsServer),
    ]) {
      testWidgets('$name: no memory key; the run body unchanged', (
        tester,
      ) async {
        final (app, runs) = await _start(
          tester,
          server: server,
          memory: [_home, _window],
          intake: intent(
            'task',
            extra: {
              'memoryUsed': [_home.id],
              'memoryCandidate': {
                'kind': 'told',
                'category': 'places',
                'text': '회사는 판교',
              },
            },
          ),
        );
        await sendText(tester, '노트북 가격 알아봐 줘');
        final context = app.calls.intakeContexts.single;
        expect(context.containsKey('memory'), isFalse);
        expect(
          jsonEncode(runs.bodies.single.toJson()),
          '{"text":"노트북 가격 알아봐 줘","language":"ko"}',
        );
        // The answer's memory fields are ignored: nothing saved, no line, no "기억" line.
        expect(_state(app).items, [_home, _window]);
        expect(app.store.entries.whereType<MemoryNote>(), isEmpty);
        expect(find.textContaining('기억:'), findsNothing);
      });
    }
  });

  group('told, noticed, refused (AC-011, AC-012, AC-013)', () {
    testWidgets(
      'AC-011a/b: told saves at once and reads back; [지우기] removes it',
      (tester) async {
        final (app, _) = await _start(tester, intake: _told('우리 집은 정자동'));
        await sendText(tester, '우리 집은 정자동이야, 기억해 줘');
        final saved = _state(app).items.single;
        expect(saved.text, '우리 집은 정자동');
        expect(saved.category, MemoryCategory.places);
        expect(saved.source, MemorySource.told);
        expect(find.text(memorySavedLine('우리 집은 정자동')), findsOneWidget);
        final note = app.store.entries.whereType<MemoryNote>().single;
        expect(note.memoryId, saved.id);
        // Never a history line toward the next intake.
        app.calls.intakeResult = _chat();
        await sendText(tester, '고마워');
        final history = app.calls.intakeContexts.last['history']! as List;
        expect(
          history.any((h) => '${(h as Map)['text']}'.contains('이렇게 기억했어요')),
          isFalse,
        );
        await tapAndSettle(
          tester,
          find.byKey(Key('memory-note-delete-${note.id}')),
        );
        expect(_state(app).items, isEmpty);
        expect(find.text(memoryDeletedLine), findsOneWidget);
      },
    );

    testWidgets('told twice: one fact, the read-back points at it', (
      tester,
    ) async {
      final (app, _) = await _start(
        tester,
        intake: _told('우리 집은 정자동'),
        memory: [_home],
      );
      await sendText(tester, '우리 집은 정자동이야, 기억해 줘');
      expect(_state(app).items, [_home]);
      expect(
        app.store.entries.whereType<MemoryNote>().single.memoryId,
        _home.id,
      );
    });

    testWidgets(
      'AC-012a: noticed → a suggestion; one tap saves; the errand goes on',
      (tester) async {
        final (app, _) = await _start(
          tester,
          intake: intent(
            'call',
            draft: {
              'goal': '예약',
              'targetName': 'OO치과',
              'phoneNumber': '+8221234567',
            },
            extra: {
              'memoryCandidate': {
                'kind': 'noticed',
                'category': 'preferences',
                'text': '오전 예약을 좋아함',
              },
            },
          ),
          prefs: {'callStartMode': 'confirm'},
        );
        await sendText(tester, 'OO치과 오전으로 예약해 줘, 난 늘 오전이 좋아');
        expect(chatOf(tester).pending, isA<ConfirmPrompt>());
        expect(_state(app).items, isEmpty, reason: 'nothing before the tap');
        expect(find.text(memorySuggestLine('오전 예약을 좋아함')), findsOneWidget);
        final note = app.store.entries.whereType<MemoryNote>().single;
        await tapAndSettle(
          tester,
          find.byKey(Key('memory-note-save-${note.id}')),
        );
        final saved = _state(app).items.single;
        expect(saved.source, MemorySource.noticed);
        expect(saved.category, MemoryCategory.preferences);
        expect(find.text(memorySavedLine('오전 예약을 좋아함')), findsOneWidget);
        expect(find.text(memorySuggestLine('오전 예약을 좋아함')), findsNothing);
        // The errand card is still there, unchanged by the tap.
        expect(chatOf(tester).pending, isA<ConfirmPrompt>());
      },
    );

    testWidgets(
      'AC-013b: the server refused → the refusal line, nothing saved',
      (tester) async {
        final (app, _) = await _start(
          tester,
          intake: _chat(extra: {'memoryRefused': 'sensitive'}),
        );
        await sendText(tester, '내 카드번호 기억해 줘');
        expect(find.text(memoryRefusedLine), findsOneWidget);
        expect(app.preferences.getString(_key), isNull);
      },
    );

    testWidgets(
      'AC-013: a told fact the app rule refuses is not saved either',
      (tester) async {
        final (app, _) = await _start(tester, intake: _told('생일은 1990-05-03'));
        await sendText(tester, '내 생일 기억해 줘');
        expect(find.text(memoryRefusedLine), findsOneWidget);
        expect(_state(app).items, isEmpty);
      },
    );

    testWidgets('OD-5: memory off → "기억이 꺼져 있어요", nothing saved or suggested', (
      tester,
    ) async {
      final (app, _) = await _start(
        tester,
        intake: _told('우리 집은 정자동'),
        enabled: false,
      );
      await sendText(tester, '우리 집은 정자동이야, 기억해 줘');
      expect(find.text(memoryOffLine), findsOneWidget);
      expect(_state(app).items, isEmpty);
      app.calls.intakeResult = _chat(
        extra: {
          'memoryCandidate': {
            'kind': 'noticed',
            'category': 'preferences',
            'text': '창가 자리를 좋아함',
          },
        },
      );
      await sendText(tester, '난 창가가 좋더라');
      expect(app.store.entries.whereType<MemoryNote>().length, 1);
    });

    testWidgets('OD-4: the 51st fact → "기억이 가득 찼어요"', (tester) async {
      final (app, _) = await _start(
        tester,
        intake: _told('회사는 판교'),
        memory: [
          for (var i = 0; i < memoryItemLimit; i++)
            _item(
              i.toRadixString(16).padLeft(32, '0'),
              MemoryCategory.about_me,
              '사실 $i',
            ),
        ],
      );
      await sendText(tester, '회사는 판교야, 기억해 줘');
      expect(find.text(memoryFullLine), findsOneWidget);
      expect(_state(app).items.length, memoryItemLimit);
    });
  });

  group('the "기억" lines (AC-010, AC-015)', () {
    testWidgets(
      'AC-010a: a run takes only the used facts and shows a line each',
      (tester) async {
        final (app, runs) = await _start(
          tester,
          memory: [_home, _window, _mom],
          intake: intent(
            'task',
            extra: {
              'memoryUsed': [_window.id, _home.id, 'gone'],
            },
          ),
        );
        await sendText(tester, '근처 맛집 예약까지 알아봐 줘');
        final body = runs.bodies.single.toJson();
        expect(
          jsonEncode(body['memory']),
          jsonEncode([
            {'id': _home.id, 'category': 'places', 'text': '우리 집은 정자동'},
            {'id': _window.id, 'category': 'preferences', 'text': '창가 자리를 좋아함'},
          ]),
        );
        expect(find.text('기억: 우리 집은 정자동'), findsOneWidget);
        expect(find.text('기억: 창가 자리를 좋아함'), findsOneWidget);
        expect(find.text('기억: 엄마는 김영희'), findsNothing);
        expect(app.store.entries.whereType<ChatRun>().single.memoryLines, [
          '우리 집은 정자동',
          '창가 자리를 좋아함',
        ]);
        // design.md §2.4: the used facts are marked.
        expect(_state(app).byId(_home.id)!.lastUsedAt, isNotNull);
        expect(_state(app).byId(_mom.id)!.lastUsedAt, isNull);
      },
    );

    testWidgets('a run without used facts sends no memory key', (tester) async {
      final (_, runs) = await _start(
        tester,
        memory: [_home],
        intake: intent('task'),
      );
      await sendText(tester, '노트북 가격 알아봐 줘');
      expect(runs.bodies.single.toJson().containsKey('memory'), isFalse);
    });

    testWidgets(
      'AC-015b (OD-8): the confirm card shows the lines, never counts down, and the info the user removed is not sent',
      (tester) async {
        final (app, _) = await _start(
          tester,
          memory: [_home],
          prefs: {'callStartMode': 'auto'},
          intake: intent(
            'call',
            draft: {
              'goal': '배달 되는지 물어보기',
              'targetName': '가나 치킨',
              'phoneNumber': '+8221234567',
              'context': '주소는 정자동이에요',
            },
            extra: {
              'memoryUsed': [_home.id],
            },
          ),
        );
        await sendText(tester, '가나 치킨에 배달 되는지 물어봐 줘');
        expect(chatOf(tester).pending, isA<ConfirmPrompt>());
        expect(find.text('기억: 우리 집은 정자동'), findsOneWidget);
        expect(find.byKey(const Key('chat-confirm-info')), findsOneWidget);
        await tapAndSettle(tester, find.byKey(const Key('chat-confirm-info')));
        await tester.enterText(
          find.byKey(const Key('chat-confirm-info-field')),
          '',
        );
        await tester.pump();
        await tapAndSettle(tester, find.byKey(const Key('chat-confirm-start')));
        final request = app.calls.createRequests.single;
        expect(request.context ?? '', isEmpty);
        expect(request.toJson().containsKey('context'), isFalse);
        expect(jsonEncode(request.toJson()), isNot(contains('정자동')));
      },
    );

    testWidgets('a confirm card without used facts has no info row', (
      tester,
    ) async {
      await _start(
        tester,
        memory: [_home],
        prefs: {'callStartMode': 'confirm'},
        intake: intent(
          'call',
          draft: {
            'goal': '예약',
            'targetName': 'OO치과',
            'phoneNumber': '+8221234567',
            'context': '처음 가요',
          },
        ),
      );
      await sendText(tester, 'OO치과 예약해 줘');
      expect(find.byKey(const Key('chat-confirm-info')), findsNothing);
      expect(find.textContaining('기억:'), findsNothing);
    });

    testWidgets(
      'AC-015f: placeSearchHold → no place search, the confirm card and its line',
      (tester) async {
        final (app, _) = await _start(
          tester,
          memory: [_home],
          intake: intent(
            'call',
            draft: {'goal': '예약 문의', 'targetName': '정자동 치과'},
            extra: {
              'placeQuery': '정자동 치과',
              'targetKind': 'business',
              'memoryUsed': [_home.id],
              'placeSearchHold': true,
            },
          ),
        );
        await sendText(tester, '우리 동네 치과에 예약 문의해 줘');
        expect(app.places.searchCalls, isEmpty);
        expect(chatOf(tester).pending, isA<ConfirmPrompt>());
        expect(find.text(placeSearchHeldLine), findsOneWidget);
      },
    );

    testWidgets('AC-015e: a lookup answer shows the facts its query used', (
      tester,
    ) async {
      final (app, _) = await _start(
        tester,
        memory: [_home],
        intake: intent(
          'answer',
          extra: {
            'lookupQuery': '정자동 맛집',
            'memoryUsed': [_home.id],
          },
        ),
      );
      app.calls.lookupResult = const LookupResult(answer: '가나식당이 가까워요');
      await sendText(tester, '우리 동네 맛집 알려 줘');
      expect(app.calls.lookupCalls.single.$1, '정자동 맛집');
      expect(find.text('기억: 우리 집은 정자동'), findsOneWidget);
      expect(app.store.entries.whereType<LookupAnswer>().single.memoryLines, [
        '우리 집은 정자동',
      ]);
    });
  });

  test('runBodyFor without memory or request is the body of before', () {
    expect(
      jsonEncode(runBodyFor('노트북 가격').toJson()),
      '{"text":"노트북 가격","language":"ko"}',
    );
    expect(
      jsonEncode(runBodyFor('노트북 가격', memory: [_home]).toJson()),
      '{"text":"노트북 가격","memory":[{"id":"${_home.id}","category":"places","text":"우리 집은 정자동"}],"language":"ko"}',
    );
  });
}
