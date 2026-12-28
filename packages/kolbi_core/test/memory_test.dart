// SPEC-MEM-001 M3: long-term memory on the phone — the item model (AC-008a), the store port and its limits
// (AC-008b, REQ-013 re-check), the sensitive check on the shared fixture (AC-013a/c/d) and the bodies (AC-009).
import 'dart:convert';
import 'dart:io';

import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

final _at = DateTime.utc(2026, 12, 27, 9);

/// The server's verdicts on the four `observe` rows (server/src/domain/sensitiveMemory.ts, measured with the same
/// fixture): the app must report the same list (design.md §2.5, AC-013d). M3 measured 3 of 4 refused; since the
/// owner's 2026-12-27 decision a run that is exactly a date (YYYY-MM-DD, YYYY.MM.DD, YYYY/MM/DD) is not a number run.
const _serverObserved = {
  '생일은 1990-05-03': null,
  '보통 120,000원까지 씀': null,
  '2026.12.27부터': null,
  '기념일 2020/03/15': null,
};

List<({String text, String? expect})> _rows() => [
  for (final row in jsonDecode(
    File('test/fixtures/sensitive_memory.json').readAsStringSync(),
  ) as List)
    (text: (row as Map)['text'] as String, expect: row['expect'] as String?),
];

void main() {
  group('sensitiveMemoryReason on the shared fixture (AC-013)', () {
    final rows = _rows();

    test(
      'the registered counts: 30+ refusals, 25+ normal rows, observe rows',
      () {
        expect(
          rows.where((r) => r.expect != null && r.expect != 'observe').length,
          greaterThanOrEqualTo(30),
        );
        expect(
          rows.where((r) => r.expect == null).length,
          greaterThanOrEqualTo(25),
        );
        expect(rows.where((r) => r.expect == 'observe'), isNotEmpty);
      },
    );

    for (final row in rows.where((r) => r.expect != 'observe')) {
      test('${jsonEncode(row.text)} -> ${row.expect}', () {
        expect(sensitiveMemoryReason(row.text)?.wire, row.expect);
      });
    }

    test('observe rows: the same values as the server checker (AC-013d)', () {
      final observed = {
        for (final row in rows.where((r) => r.expect == 'observe'))
          row.text: sensitiveMemoryReason(row.text)?.wire,
      };
      expect(observed, _serverObserved);
      // progress.md records this count: 0 of 4 refused, as on the server (3 of 4 before the date rule).
      expect(observed.values.where((v) => v != null).length, 0);
    });
  });

  group('MemoryItem (AC-008a)', () {
    test(
      'category, text, source, created, updated and last used survive JSON',
      () {
        final item = MemoryItem(
          id: 'a1',
          category: MemoryCategory.places,
          text: '집 근처는 정자동',
          source: MemorySource.told,
          createdAt: _at,
          updatedAt: _at,
          lastUsedAt: _at.add(const Duration(days: 1)),
        );
        final back = MemoryItem.fromJson(jsonDecode(jsonEncode(item.toJson())));
        expect(back, item);
        expect(back!.lastUsedAt, _at.add(const Duration(days: 1)));
      },
    );

    test('a broken item reads as null', () {
      expect(MemoryItem.fromJson({'id': 'a'}), isNull);
      expect(
        MemoryItem.fromJson({
          'id': 'a',
          'category': 'numbers',
          'text': 'x',
          'source': 'told',
          'createdAt': _at.toIso8601String(),
          'updatedAt': _at.toIso8601String(),
        }),
        isNull,
      );
    });

    test(
      'the four categories and their wire names (OD-4: no number category)',
      () {
        expect(MemoryCategory.values.map((c) => c.wire), [
          'about_me',
          'places',
          'people',
          'preferences',
        ]);
        expect(MemoryCategory.parse('people'), MemoryCategory.people);
        expect(MemoryCategory.parse('phone'), isNull);
        // OD-10 (A): only places and preferences may reach a search.
        expect(MemoryCategory.values.where((c) => c.usedInSearch), [
          MemoryCategory.places,
          MemoryCategory.preferences,
        ]);
      },
    );
  });

  group('MemoryStore (design.md §2.4)', () {
    late InMemoryMemoryStore store;
    setUp(() => store = InMemoryMemoryStore());

    MemoryChange add(
      String text, {
      MemoryCategory c = MemoryCategory.about_me,
    }) =>
        store.add(category: c, text: text, source: MemorySource.typed, at: _at);

    test('add keeps a fact, trimmed, with a 32-hex id', () {
      final saved = add('  매운 음식을 못 먹음 ') as MemorySaved;
      expect(saved.item.text, '매운 음식을 못 먹음');
      expect(saved.item.id, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(store.state.items.single, saved.item);
    });

    test('sensitive, empty and too long are refused, nothing stored', () {
      expect(
        (add('내 카드번호 기억해 줘') as MemoryRejected).reason,
        MemoryRejection.sensitive,
      );
      expect((add('   ') as MemoryRejected).reason, MemoryRejection.empty);
      expect(
        (add('가' * (memoryTextChars + 1)) as MemoryRejected).reason,
        MemoryRejection.tooLong,
      );
      expect(add('가' * memoryTextChars), isA<MemorySaved>());
      expect(store.state.items, hasLength(1));
    });

    test('AC-008b: the 51st is refused as full and the 50 stay', () {
      for (var i = 0; i < memoryItemLimit; i++) {
        expect(add('사실 $i번째'), isA<MemorySaved>());
      }
      final before = store.state.items;
      expect((add('하나 더') as MemoryRejected).reason, MemoryRejection.full);
      expect(store.state.items, before);
    });

    test('update re-checks, keeps the id and moves updatedAt', () {
      final item = (add('집은 분당') as MemorySaved).item;
      final later = _at.add(const Duration(hours: 1));
      final changed = store.update(
        item.id,
        text: '집은 정자동',
        category: MemoryCategory.places,
        at: later,
      ) as MemorySaved;
      expect(changed.item.id, item.id);
      expect(changed.item.category, MemoryCategory.places);
      expect(changed.item.updatedAt, later);
      expect(changed.item.createdAt, _at);
      expect(
        (store.update(
          item.id,
          text: '비밀번호는 sunny',
          at: later,
        ) as MemoryRejected).reason,
        MemoryRejection.sensitive,
      );
      expect(store.state.items.single.text, '집은 정자동');
    });

    test('remove, clear, setEnabled and markUsed', () {
      final a = (add('하나') as MemorySaved).item;
      final b = (add('둘') as MemorySaved).item;
      store.markUsed([b.id, 'gone'], _at.add(const Duration(days: 2)));
      expect(
        store.state.byId(b.id)!.lastUsedAt,
        _at.add(const Duration(days: 2)),
      );
      expect(store.state.byId(a.id)!.lastUsedAt, isNull);
      expect(store.remove(a.id), isTrue);
      expect(store.remove(a.id), isFalse);
      store.setEnabled(false);
      // OD-5 (A): off keeps the items.
      expect(store.state.enabled, isFalse);
      expect(store.state.items, hasLength(1));
      store.clear();
      expect(store.state.items, isEmpty);
      expect(store.state.enabled, isFalse);
    });

    test('in a category, the newest update first', () {
      add('먼저', c: MemoryCategory.places);
      add('나중', c: MemoryCategory.places);
      final first = store.state.items.first;
      store.update(
        first.id,
        text: '먼저(고침)',
        at: _at.add(const Duration(minutes: 5)),
      );
      expect(store.state.inCategory(MemoryCategory.places).map((i) => i.text), [
        '먼저(고침)',
        '나중',
      ]);
    });

    test(
      'the state survives JSON; a broken item or version reads as empty',
      () {
        add('하나');
        store.setEnabled(false);
        final back = MemoryState.fromJson(
          jsonDecode(jsonEncode(store.state.toJson())),
        );
        expect(back.enabled, isFalse);
        expect(back.items, store.state.items);
        expect(
          MemoryState.fromJson({'version': 2, 'items': []}).items,
          isEmpty,
        );
        expect(MemoryState.fromJson('x').enabled, isTrue);
        // A stored item that turned sensitive (or too long) under a newer rule is not read back.
        final json = store.state.toJson();
        (json['items']! as List).add({
          ...store.state.items.single.toJson(),
          'id': 'b2',
          'text': '계좌 110-123-456789',
        });
        expect(MemoryState.fromJson(json).items, hasLength(1));
      },
    );
  });

  group('the bodies (AC-009, design.md §3.2 / §3.4)', () {
    final store = InMemoryMemoryStore();
    final a = (store.add(
      category: MemoryCategory.places,
      text: '집 근처는 정자동',
      source: MemorySource.told,
      at: _at,
    ) as MemorySaved).item;
    final b = (store.add(
      category: MemoryCategory.about_me,
      text: '채식을 함',
      source: MemorySource.told,
      at: _at,
    ) as MemorySaved).item;

    test('intake: every item as {id, category, text}; off sends nothing', () {
      expect(memoryForIntake(store.state), [
        {'id': a.id, 'category': 'places', 'text': '집 근처는 정자동'},
        {'id': b.id, 'category': 'about_me', 'text': '채식을 함'},
      ]);
      expect(
        memoryForIntake(MemoryState(enabled: false, items: store.state.items)),
        isNull,
      );
    });

    test('runs: only the used ones (10 at most), in store order', () {
      expect(memoryUsedItems(store.state, [b.id, 'unknown']).map((i) => i.id), [
        b.id,
      ]);
      expect(memoryForRun(memoryUsedItems(store.state, [b.id, a.id])), [
        {'id': a.id, 'category': 'places', 'text': '집 근처는 정자동'},
        {'id': b.id, 'category': 'about_me', 'text': '채식을 함'},
      ]);
      expect(
        memoryUsedItems(MemoryState(enabled: false, items: store.state.items), [
          a.id,
        ]),
        isEmpty,
      );
    });

    test('intakeContextFor puts the list in only when given', () {
      Map<String, Object?> body({List<Map<String, Object?>>? memory}) =>
          intakeContextFor(
            entries: const [],
            pendingCard: PendingCardKind.none,
            tasks: const [],
            conversation: true,
            memory: memory,
          );
      expect(body().containsKey('memory'), isFalse);
      expect(
        jsonEncode(body()),
        jsonEncode(
          intakeContextFor(
            entries: const [],
            pendingCard: PendingCardKind.none,
            tasks: const [],
            conversation: true,
          ),
        ),
      );
      expect(body(memory: const [])['memory'], isEmpty);
      expect(
        body(memory: memoryForIntake(store.state))['memory'],
        hasLength(2),
      );
    });
  });

  group('MemoryNote and the stored entries (design.md §5.2)', () {
    test('a note survives the store and is never a history line', () {
      final note = MemoryNote(
        id: 'n1',
        createdAt: _at,
        note: MemoryNoteKind.saved,
        text: '집 근처는 정자동',
        memoryId: 'a1',
        category: MemoryCategory.places,
      );
      final back = StoredChatEntry.fromJson(
        jsonDecode(jsonEncode(note.toJson())),
      );
      expect(back, note);
      final body = intakeContextFor(
        entries: [note],
        pendingCard: PendingCardKind.none,
        tasks: const [],
        conversation: true,
      );
      expect(body.containsKey('history'), isFalse);
    });

    test('memory lines on a run, a lookup answer and a draft', () {
      final run = ChatRun(
        id: 'r',
        createdAt: _at,
        runId: 'run1',
        request: '비교',
        status: RunStatus.completed,
        memoryLines: const ['집 근처는 정자동'],
      );
      expect(
        (StoredChatEntry.fromJson(
          jsonDecode(jsonEncode(run.toJson())),
        ) as ChatRun).memoryLines,
        ['집 근처는 정자동'],
      );
      // Without lines the payload is what it was before.
      expect(
        ChatRun(
          id: 'r',
          createdAt: _at,
          runId: 'run1',
          request: '비교',
          status: RunStatus.completed,
        ).payload.containsKey('memoryLines'),
        isFalse,
      );
      final answer = LookupAnswer(
        id: 'l',
        createdAt: _at,
        result: const LookupResult(answer: '찾았어요'),
        memoryLines: const ['집 근처는 정자동'],
      );
      expect(
        (StoredChatEntry.fromJson(
          jsonDecode(jsonEncode(answer.toJson())),
        ) as LookupAnswer).memoryLines,
        ['집 근처는 정자동'],
      );
      final draft = const PlanDraft(goal: '예약')
          .withMemory(lines: const ['채식을 함'], placeSearchHeld: true);
      expect(draft.memoryLines, ['채식을 함']);
      expect(draft.placeSearchHeld, isTrue);
      expect(draft.asFromAttachment().memoryLines, ['채식을 함']);
      final result = IntakeResult.fromJson({
        'draft': {'goal': '예약'},
        'intent': 'call',
        'memoryUsed': ['a'],
      });
      final withDraft = result.withDraft(draft);
      expect(withDraft.draft.memoryLines, ['채식을 함']);
      expect(withDraft.intent, ChatIntent.call);
      expect(withDraft.memoryUsed, ['a']);
    });
  });
}
