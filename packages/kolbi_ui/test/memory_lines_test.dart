// SPEC-MEM-001 M4 (REQ-010, OD-10; AC-010a, AC-015e): one "기억" line per saved fact a card used, read as one
// line each by a screen reader, and none at all when nothing was used.
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'run_widgets_test.dart' show run;

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  testWidgets('one line per fact, labelled for a screen reader', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _wrap(const KolbiMemoryLines(['집 근처는 정자동', '창가 자리를 좋아함'])),
    );
    expect(find.text('기억: 집 근처는 정자동'), findsOneWidget);
    expect(find.text('기억: 창가 자리를 좋아함'), findsOneWidget);
    expect(find.bySemanticsLabel('기억: 집 근처는 정자동'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('no lines draw nothing', (tester) async {
    await tester.pumpWidget(_wrap(const KolbiMemoryLines([])));
    expect(find.textContaining('기억:'), findsNothing);
  });

  testWidgets('AC-010a: the run card shows them under the request', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(RunCard(run: run(), memoryLines: const ['집 근처는 정자동', '채식을 함'])),
    );
    expect(find.textContaining('기억:'), findsNWidgets(2));
    final request = tester.getTopLeft(find.text('노트북 가격 알아보고 주문 직전까지'));
    final line = tester.getTopLeft(find.text('기억: 집 근처는 정자동'));
    expect(line.dy, greaterThan(request.dy));
  });

  testWidgets('a run card without memory is as before', (tester) async {
    await tester.pumpWidget(_wrap(RunCard(run: run())));
    expect(find.textContaining('기억:'), findsNothing);
    expect(find.byType(KolbiMemoryLines), findsNothing);
  });
}
