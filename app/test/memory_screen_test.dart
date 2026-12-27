// SPEC-MEM-001 M4 (REQ-014, REQ-015, REQ-019; AC-013b, AC-014, AC-019a): the memory screen under "내 정보 > 기억" —
// the category cards, the search note, direct add (and its refusal), edit, delete, delete-all, the switch, a server
// without memory, and text scale 2x. Only fakes: no server.
import 'dart:convert';

import 'package:callmate/core/chat/device_conversation_store.dart';
import 'package:callmate/core/memory/memory_copy.dart';
import 'package:callmate/core/memory/memory_store.dart';
import 'package:callmate/shell/routes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'chat_test.dart' show ChatApp, named, pumpChat;
import 'memory_flow_test.dart' show contextServer, memoryServer;
import 'support/shell_support.dart';

const _owner = 'mine';
const _key = '$memoryKeyPrefix$_owner';

MemoryItem _item(
  String id,
  MemoryCategory category,
  String text,
  MemorySource source,
  DateTime at,
) => MemoryItem(
  id: id,
  category: category,
  text: text,
  source: source,
  createdAt: at,
  updatedAt: at,
);

final _home = _item(
  'a' * 32,
  MemoryCategory.places,
  '우리 집은 정자동',
  MemorySource.told,
  shellNow,
);
final _office = _item(
  'b' * 32,
  MemoryCategory.places,
  '회사는 판교',
  MemorySource.typed,
  shellNow.add(const Duration(minutes: 1)),
);
final _mom = _item(
  'c' * 32,
  MemoryCategory.people,
  '엄마는 김영희',
  MemorySource.noticed,
  shellNow,
);

MemoryState _state(ChatApp app) =>
    MemoryState.fromJson(jsonDecode(app.preferences.getString(_key) ?? '{}'));

Future<ChatApp> _open(
  WidgetTester tester, {
  ServerInfo server = memoryServer,
  List<MemoryItem> items = const [],
  double textScale = 1,
  Size size = const Size(800, 2400),
}) async {
  final app = await pumpChat(
    tester,
    prefs: {
      ...named,
      localProfileIdKey: _owner,
      if (items.isNotEmpty)
        _key: jsonEncode(MemoryState(items: items).toJson()),
    },
    setup: (repo) => repo.serverInfoResult = server,
    textScale: textScale,
    size: size,
  );
  appRouter(tester).pushNamed(RouteNames.memory);
  await settle(tester);
  expect(find.byKey(const Key('memory-screen')), findsOneWidget);
  return app;
}

Finder _in(String category, Finder finder) => find.descendant(
  of: find.byKey(Key('memory-category-$category')),
  matching: finder,
);

void main() {
  testWidgets(
    'AC-014a: the facts by category, the newest first, with the search note',
    (tester) async {
      await _open(tester, items: [_home, _mom, _office]);
      expect(find.text('자주 가는 곳'), findsOneWidget);
      expect(find.text('사람 호칭'), findsOneWidget);
      expect(
        find.text('나에 대해'),
        findsNothing,
        reason: 'an empty category hides',
      );
      expect(find.text(memorySearchNote), findsOneWidget);
      expect(find.text(memoryStaysLine), findsOneWidget);
      expect(
        tester.getTopLeft(_in('places', find.text('회사는 판교'))).dy,
        lessThan(tester.getTopLeft(_in('places', find.text('우리 집은 정자동'))).dy),
      );
      expect(_in('people', find.textContaining('대화에서 알아챔')), findsOneWidget);
      expect(_in('places', find.textContaining('직접 입력')), findsOneWidget);
      expect(_in('places', find.textContaining('말로 기억함')), findsOneWidget);
      // Category cards follow the fixed order.
      expect(
        tester.getTopLeft(find.byKey(const Key('memory-category-places'))).dy,
        lessThan(
          tester.getTopLeft(find.byKey(const Key('memory-category-people'))).dy,
        ),
      );
    },
  );

  testWidgets('the empty screen says how facts get here', (tester) async {
    await _open(tester);
    expect(find.text(memoryEmptyLine), findsOneWidget);
    expect(find.byKey(const Key('memory-clear-all')), findsNothing);
  });

  testWidgets(
    'AC-014b: direct add saves; AC-013b: a sensitive one is refused',
    (tester) async {
      final app = await _open(tester);
      await tapAndSettle(tester, find.byKey(const Key('memory-add')));
      await tester.enterText(
        find.byKey(const Key('memory-edit-text')),
        '내 카드번호 1234-5678-9012-3456',
      );
      await tapAndSettle(tester, find.byKey(const Key('memory-edit-save')));
      expect(find.text(memoryRefusedLine), findsOneWidget);
      expect(_state(app).items, isEmpty);

      await tapAndSettle(tester, find.byKey(const Key('memory-add')));
      await tester.enterText(
        find.byKey(const Key('memory-edit-text')),
        '창가 자리를 좋아함',
      );
      await tapAndSettle(
        tester,
        find.byKey(const Key('memory-edit-category-preferences')),
      );
      await tapAndSettle(tester, find.byKey(const Key('memory-edit-save')));
      final saved = _state(app).items.single;
      expect(saved.text, '창가 자리를 좋아함');
      expect(saved.category, MemoryCategory.preferences);
      expect(saved.source, MemorySource.typed);
      expect(_in('preferences', find.text('창가 자리를 좋아함')), findsOneWidget);
    },
  );

  testWidgets('edit keeps the id; delete removes one; delete-all asks again', (
    tester,
  ) async {
    final app = await _open(tester, items: [_home, _mom]);
    await tapAndSettle(tester, find.byKey(Key('memory-edit-${_home.id}')));
    await tester.enterText(
      find.byKey(const Key('memory-edit-text')),
      '우리 집은 수내동',
    );
    await tapAndSettle(tester, find.byKey(const Key('memory-edit-save')));
    expect(_state(app).byId(_home.id)!.text, '우리 집은 수내동');

    await tapAndSettle(tester, find.byKey(Key('memory-delete-${_mom.id}')));
    expect(_state(app).byId(_mom.id), isNull);
    expect(find.text('엄마는 김영희'), findsNothing);

    await tapAndSettle(tester, find.byKey(const Key('memory-clear-all')));
    expect(find.text(memoryClearAllTitle), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('memory-clear-cancel')));
    expect(_state(app).items.length, 1);
    await tapAndSettle(tester, find.byKey(const Key('memory-clear-all')));
    await tapAndSettle(tester, find.byKey(const Key('memory-clear-confirm')));
    expect(_state(app).items, isEmpty);
    expect(_state(app).enabled, isTrue, reason: 'the switch stays');
    expect(find.text(memoryEmptyLine), findsOneWidget);
  });

  testWidgets('OD-5: the switch turns memory off and keeps the facts', (
    tester,
  ) async {
    final app = await _open(tester, items: [_home]);
    await tapAndSettle(tester, find.byKey(const Key('memory-enabled')));
    expect(_state(app).enabled, isFalse);
    expect(_state(app).items, [_home]);
  });

  testWidgets('AC-019a: without the feature the list only shows', (
    tester,
  ) async {
    await _open(tester, server: contextServer, items: [_home]);
    expect(find.text(memoryUnavailableLine), findsOneWidget);
    expect(find.text('우리 집은 정자동'), findsOneWidget);
    expect(find.byKey(const Key('memory-add')), findsNothing);
    expect(find.byKey(Key('memory-delete-${_home.id}')), findsNothing);
    expect(find.byKey(const Key('memory-clear-all')), findsNothing);
    final toggle = tester.widget<SwitchListTile>(
      find.byKey(const Key('memory-enabled')),
    );
    expect(toggle.onChanged, isNull);
  });

  testWidgets(
    'text 2x on a small phone: no overflow; buttons read with their fact',
    (tester) async {
      final handle = tester.ensureSemantics();
      await _open(
        tester,
        items: [_home, _office, _mom],
        textScale: 2,
        size: const Size(360, 640),
      );
      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel('우리 집은 정자동 지우기'), findsOneWidget);
      expect(find.bySemanticsLabel('우리 집은 정자동 고치기'), findsOneWidget);
      // Reading order: the switch, the note, then the cards.
      final switchY = tester
          .getTopLeft(find.byKey(const Key('memory-enabled')))
          .dy;
      final noteY = tester
          .getTopLeft(find.byKey(const Key('memory-search-note')))
          .dy;
      expect(switchY, lessThan(noteY));
      handle.dispose();
    },
  );
}
