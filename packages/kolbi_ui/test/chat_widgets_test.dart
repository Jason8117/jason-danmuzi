// SPEC-CHAT-001 REQ-022 (kolbi_ui part): the chat bubble and the chat card frame meet the guidelines and keep
// their buttons on screen at 360x640 with text scale 2.0.
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

Future<void> pumpFrame(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(800, 1200),
  double textScale = 1,
  bool dark = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? KolbiTheme.immersive() : AppTheme.light(),
      home: Scaffold(body: SafeArea(child: child)),
    ),
  );
}

Widget card() => Column(
  children: [
    const Spacer(),
    Flexible(
      flex: 4,
      child: KolbiChatCard(
        key: const Key('card'),
        title: '곧 전화할게요',
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < 12; i++) Text('본문 줄 $i: 라 파스타 금요일 7시 2명 예약'),
          ],
        ),
        actions: [
          FilledButton(onPressed: () {}, child: const Text('지금 걸기')),
          OutlinedButton(onPressed: () {}, child: const Text('수정')),
          TextButton(
            key: const Key('cancel'),
            onPressed: () {},
            child: const Text('취소'),
          ),
        ],
      ),
    ),
  ],
);

void main() {
  testWidgets('bubbles show who said what', (tester) async {
    final handle = tester.ensureSemantics();
    for (final dark in [false, true]) {
      await pumpFrame(
        tester,
        ListView(
          children: const [
            KolbiChatBubble.user('라 파스타 예약해 줘', spoken: true),
            KolbiChatBubble.assistant('이 중에서 골라 주세요'),
            KolbiChatBubble.working('부탁을 살펴보고 있어요'),
            KolbiChatNote('장소를 골랐어요'),
          ],
        ),
        dark: dark,
      );
      expect(find.text('라 파스타 예약해 줘'), findsOneWidget);
      expect(find.byIcon(Icons.mic_none_rounded), findsOneWidget);
      expect(find.text('이 중에서 골라 주세요'), findsOneWidget);
      expect(find.text('장소를 골랐어요'), findsOneWidget);
      final user = tester.getTopRight(find.text('라 파스타 예약해 줘')).dx;
      final assistant = tester.getTopLeft(find.text('이 중에서 골라 주세요')).dx;
      expect(user, greaterThan(400), reason: 'user on the right');
      expect(assistant, lessThan(400), reason: 'assistant on the left');
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    }
    handle.dispose();
  });

  testWidgets(
    'the card frame keeps its buttons in view and scrolls its body only',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final (size, scale) in [
        (const Size(800, 1200), 1.0),
        (const Size(360, 640), 2.0),
      ]) {
        await pumpFrame(tester, card(), size: size, textScale: scale);
        expect(tester.takeException(), isNull, reason: '$size');
        expect(find.text('곧 전화할게요'), findsOneWidget);
        expect(
          find.byKey(const Key('cancel')).hitTestable(),
          findsOneWidget,
          reason: '$size',
        );
        expect(find.byType(FilledButton), findsOneWidget);
        for (final guideline in [
          androidTapTargetGuideline,
          iOSTapTargetGuideline,
          labeledTapTargetGuideline,
          textContrastGuideline,
        ]) {
          await expectLater(
            tester,
            meetsGuideline(guideline),
            reason: '$size ${guideline.description}',
          );
        }
        expect(
          find.descendant(
            of: find.byKey(const Key('card')),
            matching: find.byType(Scrollable),
          ),
          findsOneWidget,
        );
      }
      handle.dispose();
    },
  );

  test('the barrel exposes the chat widgets', () {
    const types = [KolbiChatBubble, KolbiChatCard, KolbiChatNote];
    expect(types, hasLength(3));
  });
}
