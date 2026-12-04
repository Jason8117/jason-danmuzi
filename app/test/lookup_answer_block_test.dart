// SPEC-INTENT-001 M5: the answer block (AC-018, AC-019, AC-024). No text rules; everything comes from the result.
import 'package:callmate/features/assistant/lookup_answer_block.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

LookupResult result({
  int sources = 5,
  String? notice = 'medical',
  bool cited = true,
}) => LookupResult.fromJson({
  'answer': '마곡역 근처에서 라미네이트를 내세우는 치과는 두 곳이에요.',
  'candidates': [
    {
      'name': 'A치과',
      'address': '서울 강서구',
      'phone': '+8221234567',
      'sourceIds': cited ? ['s2'] : <String>[],
    },
    {'name': 'B치과', 'sourceIds': <String>[]},
  ],
  'sources': [
    if (cited)
      for (var i = 1; i <= sources; i++)
        {'id': 's$i', 'url': 'https://site$i.example/page', 'title': '출처 $i'},
  ],
  'notice': notice,
  'nextActions': [
    {'kind': 'call_ask', 'candidate': 0},
    {'kind': 'open_map', 'candidate': 0},
    {'kind': 'booking_call', 'candidate': 1},
  ],
});

Future<List<String>> pumpBlock(WidgetTester tester, LookupResult r) async {
  final events = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: LookupAnswerBlock(
            result: r,
            onAction: (kind, candidate) =>
                events.add('${kind.wire}:${candidate.name}'),
            onPhone: (candidate) => events.add('phone:${candidate.name}'),
            onOpenLink: (url) => events.add('open:$url'),
          ),
        ),
      ),
    ),
  );
  return events;
}

void main() {
  testWidgets(
    'answer, candidate rows with their first source, three unfolded links and [출처 N곳 더] (AC-018)',
    (tester) async {
      final events = await pumpBlock(tester, result());
      expect(find.text('마곡역 근처에서 라미네이트를 내세우는 치과는 두 곳이에요.'), findsOneWidget);
      expect(find.text('A치과'), findsWidgets);
      expect(find.text('서울 강서구'), findsOneWidget);
      for (final host in ['site1.example', 'site2.example', 'site3.example']) {
        expect(
          find.byKey(Key('lookup-source-$host')),
          findsOneWidget,
          reason: host,
        );
      }
      expect(
        find.byKey(const Key('lookup-source-site4.example')),
        findsNothing,
      );
      expect(find.text('출처 2곳 더'), findsOneWidget);
      // A's row carries its first source (s2).
      expect(
        find.byKey(const Key('lookup-candidate-source-0')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('lookup-source-site1.example')));
      expect(events, ['open:https://site1.example/page']);
      await tester.tap(find.text('출처 2곳 더'));
      await tester.pump();
      expect(
        find.byKey(const Key('lookup-source-site5.example')),
        findsOneWidget,
      );
    },
  );

  testWidgets('the notice line and the no-source mark (AC-018, AC-019)', (
    tester,
  ) async {
    await pumpBlock(tester, result());
    expect(find.text('진단이나 처방이 아니에요. 정확한 판단은 의료진에게 확인해 주세요'), findsOneWidget);
    await pumpBlock(tester, result(cited: false, notice: null));
    expect(find.text('출처를 찾지 못한 답이에요'), findsOneWidget);
    expect(find.textContaining('진단이나'), findsNothing);
  });

  testWidgets(
    'chips: at most three, 48 high, named for the screen reader; they report the action (AC-024)',
    (tester) async {
      final events = await pumpBlock(tester, result());
      final ask = find.bySemanticsLabel('A치과 전화로 물어보기');
      expect(ask, findsOneWidget);
      expect(find.bySemanticsLabel('A치과 지도에서 보기'), findsOneWidget);
      expect(find.bySemanticsLabel('B치과 예약 전화'), findsOneWidget);
      for (final key in [
        'lookup-action-0',
        'lookup-action-1',
        'lookup-action-2',
      ]) {
        expect(
          tester.getSize(find.byKey(Key(key))).height,
          greaterThanOrEqualTo(48),
          reason: key,
        );
      }
      await tester.tap(find.byKey(const Key('lookup-action-0')));
      await tester.tap(find.byKey(const Key('lookup-action-2')));
      await tester.tap(find.byKey(const Key('lookup-candidate-phone-0')));
      expect(events, ['call_ask:A치과', 'booking_call:B치과', 'phone:A치과']);
    },
  );
}
