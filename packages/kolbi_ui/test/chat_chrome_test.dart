// SPEC-CHAT-005 M2: the conversation's new parts — the top bar, the typing dots, the call wave, the jump button,
// linked text, grouped bubbles and the transcript line builder (AC-001, AC-005, AC-007, AC-018, AC-021).
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

Future<void> pumpFrame(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(390, 844),
  double textScale = 1,
  bool dark = true,
  bool highContrast = false,
  bool reduceMotion = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(
        highContrast: highContrast,
        disableAnimations: reduceMotion,
      );
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? KolbiTheme.immersive() : AppTheme.light(),
      home: Scaffold(body: SafeArea(child: child)),
    ),
  );
}

Widget topBar({bool compact = false, String title = '콜비', Key? pillKey}) =>
    Stack(
      children: [
        KolbiCoveredListView(
          key: const Key('list'),
          covered: KolbiChatTopBar.height,
          children: [for (var i = 0; i < 40; i++) Text('줄 $i')],
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: KolbiChatTopBar(
            leading: CloseButton(key: const Key('close'), onPressed: () {}),
            trailing: IconButton(
              key: const Key('menu'),
              tooltip: '대화 메뉴',
              onPressed: () {},
              icon: const Icon(Icons.more_horiz),
            ),
            orb: const SizedBox(key: Key('orb'), width: 32, height: 32),
            title: title,
            titleKey: pillKey ?? const Key('pill'),
            compact: compact,
          ),
        ),
      ],
    );

Future<void> meetsAll(WidgetTester tester, {String reason = ''}) async {
  for (final guideline in [
    androidTapTargetGuideline,
    iOSTapTargetGuideline,
    labeledTapTargetGuideline,
    textContrastGuideline,
  ]) {
    await expectLater(
      tester,
      meetsGuideline(guideline),
      reason: '$reason ${guideline.description}',
    );
  }
}

void main() {
  group('KolbiChatTopBar (AC-001)', () {
    testWidgets('one row of 56, pill 32, text clamped to 1.3, guidelines', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      for (final scale in [1.0, 2.0]) {
        await pumpFrame(tester, topBar(), textScale: scale);
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byType(KolbiChatTopBar)).height, 56);
        expect(tester.getSize(find.byKey(const Key('pill'))).height, 32);
        final orb = tester.getCenter(find.byKey(const Key('orb'))).dy;
        final pill = tester.getCenter(find.byKey(const Key('pill'))).dy;
        expect((orb - pill).abs(), lessThan(4));
        final text = find.descendant(
          of: find.byKey(const Key('pill')),
          matching: find.text('콜비'),
        );
        final scaler = MediaQuery.textScalerOf(tester.element(text));
        expect(scaler.scale(15) / 15, lessThanOrEqualTo(1.3));
        await meetsAll(tester, reason: 'x$scale');
      }
      handle.dispose();
    });

    testWidgets('blur only without high contrast', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpFrame(tester, topBar());
      expect(
        find.descendant(
          of: find.byType(KolbiChatTopBar),
          matching: find.byType(BackdropFilter),
        ),
        findsOneWidget,
      );
      await pumpFrame(tester, topBar(), highContrast: true);
      expect(
        find.descendant(
          of: find.byType(KolbiChatTopBar),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
      await meetsAll(tester, reason: 'high contrast');
      handle.dispose();
    });

    testWidgets(
      'a tap in the middle goes through to the list; the buttons still take theirs',
      (tester) async {
        await pumpFrame(tester, topBar());
        final middle = tester.getCenter(find.byType(KolbiChatTopBar));
        final path = tester.hitTestOnBinding(middle);
        final targets = path.path.map((e) => e.target).toSet();
        final list = tester.renderObject(find.byKey(const Key('list')));
        expect(targets, contains(list));
        expect(
          targets,
          isNot(contains(tester.renderObject(find.byKey(const Key('orb'))))),
        );
        expect(
          targets,
          isNot(contains(tester.renderObject(find.byKey(const Key('pill'))))),
        );
        final close = tester.hitTestOnBinding(
          tester.getCenter(find.byKey(const Key('close'))),
        );
        expect(
          close.path.map((e) => e.target),
          contains(tester.renderObject(find.byKey(const Key('close')))),
        );
      },
    );

    testWidgets('dragging on the bar scrolls the list', (tester) async {
      await pumpFrame(tester, topBar());
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position;
      expect(position.pixels, 0);
      await tester.dragFrom(
        tester.getCenter(find.byType(KolbiChatTopBar)),
        const Offset(0, -200),
      );
      await tester.pump();
      expect(position.pixels, greaterThan(0));
    });

    testWidgets('compact hides the orb', (tester) async {
      await pumpFrame(tester, topBar(compact: true));
      expect(find.byKey(const Key('orb')), findsNothing);
      expect(find.text('콜비'), findsOneWidget);
    });
  });

  group('KolbiTypingDots (AC-007)', () {
    testWidgets('named, no spinner, still under reduced motion', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpFrame(
        tester,
        const KolbiChatBubble.working('부탁을 살펴보고 있어요'),
        reduceMotion: true,
      );
      expect(find.bySemanticsLabel('부탁을 살펴보고 있어요'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(KolbiTypingDots), findsOneWidget);
      Offset dot() => tester.getTopLeft(
        find
            .descendant(
              of: find.byType(KolbiTypingDots),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final before = dot();
      await tester.pump(const Duration(milliseconds: 200));
      expect(dot(), before);
      handle.dispose();
    });

    testWidgets('moves otherwise', (tester) async {
      await pumpFrame(tester, const KolbiTypingDots(label: '부탁을 살펴보고 있어요'));
      Offset dot() => tester.getTopLeft(
        find
            .descendant(
              of: find.byType(KolbiTypingDots),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final before = dot();
      await tester.pump(const Duration(milliseconds: 500));
      expect(dot(), isNot(before));
    });
  });

  group('KolbiCallWave', () {
    testWidgets('five bars, still under reduced motion, no semantics', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpFrame(
        tester,
        const Center(child: KolbiCallWave()),
        reduceMotion: true,
      );
      final bars = find.descendant(
        of: find.byType(KolbiCallWave),
        matching: find.byType(DecoratedBox),
      );
      expect(bars, findsNWidgets(5));
      final before = tester.getSize(bars.first);
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.getSize(bars.first), before);
      expect(tester.getSemantics(find.byType(KolbiCallWave)).label, isEmpty);
      handle.dispose();
    });
  });

  group('KolbiJumpButton (AC-010)', () {
    testWidgets('new messages or a chevron, named, 48', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await pumpFrame(
        tester,
        Center(child: KolbiJumpButton(count: 2, onPressed: () => taps++)),
      );
      expect(find.text('새 메시지 2'), findsOneWidget);
      expect(find.bySemanticsLabel('새 메시지 2개 보기'), findsOneWidget);
      await tester.tap(find.byType(KolbiJumpButton));
      expect(taps, 1);
      await meetsAll(tester, reason: 'count');
      await pumpFrame(
        tester,
        Center(child: KolbiJumpButton(count: 0, onPressed: () {})),
      );
      expect(find.bySemanticsLabel('맨 아래로'), findsOneWidget);
      expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsOneWidget);
      await meetsAll(tester, reason: 'chevron');
      handle.dispose();
    });
  });

  group('KolbiLinkedText (AC-018)', () {
    testWidgets('chips are named, 48 tall and tapped; the rest is plain', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      const text = '070-4413-9566으로 오후 7시 반에 전화할게요';
      final tapped = <ChatEntity>[];
      await pumpFrame(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: KolbiChatBubble.assistant(
            text,
            // Injected spans: no extraction on the device (owner principle 2026-12-01).
            entities: const [
              ChatEntity(
                kind: ChatEntityKind.phone,
                start: 0,
                end: 13,
                value: '070-4413-9566',
              ),
              ChatEntity(
                kind: ChatEntityKind.time,
                start: 16,
                end: 23,
                value: '오후 7시 반',
              ),
            ],
            onEntity: tapped.add,
          ),
        ),
      );
      final phone = find.bySemanticsLabel('전화번호 070-4413-9566, 누르면 메뉴');
      expect(phone, findsOneWidget);
      expect(find.bySemanticsLabel('시각 오후 7시 반, 누르면 메뉴'), findsOneWidget);
      final chip = find.byKey(const Key('chat-token-0'));
      expect(tester.getSize(chip).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(chip).width, greaterThanOrEqualTo(48));
      await tester.tap(chip);
      expect(tapped.single.value, '070-4413-9566');
      await meetsAll(tester);
      handle.dispose();
    });

    testWidgets('the chip colour reaches 4.5:1 on the assistant bubble', (
      tester,
    ) async {
      await pumpFrame(tester, const SizedBox());
      final scheme = KolbiTheme.immersive().colorScheme;
      expect(
        contrastRatio(scheme.primary, scheme.surfaceContainerHigh),
        greaterThanOrEqualTo(4.5),
      );
    });
  });

  group('KolbiChatBubble groups and colours (AC-005)', () {
    testWidgets(
      'dark user bubble is periwinkle with midnight text; light keeps primaryContainer',
      (tester) async {
        final handle = tester.ensureSemantics();
        Color fill() {
          final box = tester.widget<DecoratedBox>(
            find
                .descendant(
                  of: find.byType(KolbiChatBubble),
                  matching: find.byType(DecoratedBox),
                )
                .first,
          );
          return (box.decoration as BoxDecoration).color!;
        }

        await pumpFrame(tester, const KolbiChatBubble.user('안녕'));
        expect(fill(), const Color(0xFFA6ACFF));
        expect(
          tester.widget<Text>(find.text('안녕')).style?.color,
          const Color(0xFF171B2E),
        );
        await meetsAll(tester);
        await pumpFrame(tester, const KolbiChatBubble.user('안녕'), dark: false);
        expect(fill(), AppTheme.light().colorScheme.primaryContainer);
        handle.dispose();
      },
    );

    testWidgets('the time shows under a bubble only when given', (
      tester,
    ) async {
      await pumpFrame(
        tester,
        const Column(
          children: [
            KolbiChatBubble.user('첫째', group: ChatGroupPosition.first),
            KolbiChatBubble.user(
              '둘째',
              group: ChatGroupPosition.last,
              time: '오후 2:23',
            ),
          ],
        ),
      );
      expect(find.text('오후 2:23'), findsOneWidget);
      final gap =
          tester.getTopLeft(find.text('둘째')).dy -
          tester.getBottomLeft(find.text('첫째')).dy;
      expect(
        gap,
        lessThan(AppSpace.md * 2 + 4),
        reason: 'grouped bubbles sit close',
      );
    });

    testWidgets('at 1456 wide a long bubble stays within 560', (tester) async {
      await pumpFrame(
        tester,
        KolbiChatBubble.assistant('아주 긴 말 ' * 60),
        size: const Size(1456, 839),
      );
      final box = find
          .descendant(
            of: find.byType(KolbiChatBubble),
            matching: find.byType(DecoratedBox),
          )
          .first;
      expect(tester.getSize(box).width, lessThanOrEqualTo(560));
    });
  });

  group('TranscriptView lineBuilder', () {
    testWidgets(
      'draws each line with the builder; without it nothing changes',
      (tester) async {
        final entries = [
          TranscriptEntry.fromJson({
            'id': 'l1',
            'speaker': 'callee',
            'text': '오후 7시 반 가능해요',
            'at': '2026-11-30T05:00:00Z',
          }),
        ];
        await pumpFrame(
          tester,
          TranscriptView(
            entries: entries,
            calleeName: '라 파스타',
            lineBuilder: (context, entry, style) =>
                Text('[${entry.text}]', style: style),
          ),
        );
        expect(find.text('[오후 7시 반 가능해요]'), findsOneWidget);
        await pumpFrame(
          tester,
          TranscriptView(entries: entries, calleeName: '라 파스타'),
        );
        expect(find.text('오후 7시 반 가능해요'), findsOneWidget);
      },
    );
  });

  group('attachment tiles and the preview strip (AC-021, AC-024)', () {
    const views = [
      KolbiAttachmentView(
        kind: AttachmentKind.image,
        name: 'IMG_1.jpg',
        size: '1.2MB',
      ),
      KolbiAttachmentView(
        kind: AttachmentKind.video,
        name: 'v.mp4',
        size: '5MB',
      ),
      KolbiAttachmentView(
        kind: AttachmentKind.file,
        name: '견적서.pdf',
        size: '3.4MB',
      ),
    ];

    testWidgets('the strip: one row, named remove buttons of 48, guidelines', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final removed = <int>[];
      for (final (size, scale) in [
        (const Size(390, 844), 1.0),
        (const Size(360, 640), 2.0),
      ]) {
        await pumpFrame(
          tester,
          Align(
            alignment: Alignment.bottomCenter,
            child: KolbiAttachmentStrip(
              items: [...views, for (var i = 0; i < 7; i++) views.first],
              onRemove: removed.add,
            ),
          ),
          size: size,
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('견적서.pdf · 3.4MB'), findsOneWidget);
        expect(find.text('AI는 아직 첨부를 읽지 못해요'), findsOneWidget);
        expect(find.bySemanticsLabel('v.mp4 빼기'), findsOneWidget);
        final remove = find.byKey(const Key('chat-attach-remove-1'));
        expect(tester.getSize(remove).height, greaterThanOrEqualTo(48));
        await meetsAll(tester, reason: '$size');
      }
      await tester.tap(find.byKey(const Key('chat-attach-remove-1')));
      expect(removed, [1]);
      handle.dispose();
    });

    testWidgets(
      'the bubble: images, a file row, the missing state and the notice',
      (tester) async {
        final handle = tester.ensureSemantics();
        await pumpFrame(
          tester,
          const KolbiAttachmentBubble(
            items: [
              KolbiAttachmentView(
                kind: AttachmentKind.image,
                name: 'a.jpg',
                size: '1.2MB',
                missing: true,
              ),
              KolbiAttachmentView(
                kind: AttachmentKind.file,
                name: '견적서.pdf',
                size: '3.4MB',
              ),
            ],
          ),
        );
        expect(find.text('견적서.pdf · 3.4MB'), findsOneWidget);
        expect(find.text('파일이 이 기기에 없어요'), findsOneWidget);
        expect(find.text('AI는 아직 첨부를 읽지 못해요'), findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp('^첨부 2개: 사진 1개, 견적서.pdf 3.4MB')),
          findsOneWidget,
        );
        await meetsAll(tester);
        handle.dispose();
      },
    );

    testWidgets('the bubble without a notice once the AI read it', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpFrame(
        tester,
        const KolbiAttachmentBubble(
          notice: null,
          items: [
            KolbiAttachmentView(
              kind: AttachmentKind.file,
              name: '견적서.pdf',
              size: '3.4MB',
            ),
          ],
        ),
      );
      expect(find.text(kAttachmentNotice), findsNothing);
      expect(
        find.bySemanticsLabel(RegExp(r'^첨부 1개: 견적서.pdf 3.4MB$')),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  // SPEC-SRV-001 review (owner web check 2026-12-02): on the periwinkle user bubble the number was drawn in the
  // link colour (periwinkle on periwinkle) and the line opened a gap. The user's chip reads like the line.
  group('KolbiChatBubble.user chips (review fix)', () {
    const sentence = '라파스타 02-1234-5678에 내일 저녁 7시 2명 예약해 줘';
    const phone = ChatEntity(
      kind: ChatEntityKind.phone,
      start: 5,
      end: 17,
      value: '+82212345678',
    );
    Widget bubble({bool chips = true}) => Align(
      alignment: Alignment.topRight,
      child: KolbiChatBubble.user(
        sentence,
        entities: chips ? const [phone] : const [],
        onEntity: (_) {},
      ),
    );
    Finder fill() => find
        .descendant(
          of: find.byType(KolbiChatBubble),
          matching: find.byType(DecoratedBox),
        )
        .first;

    testWidgets('the chip is drawn in the bubble text colour, underlined', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpFrame(tester, bubble(), size: const Size(1456, 839));
      final chipText = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const Key('chat-token-0')),
          matching: find.byType(Text),
        ),
      );
      final background =
          (tester.widget<DecoratedBox>(fill()).decoration as BoxDecoration)
              .color!;
      // Periwinkle fill, Midnight text: the bubble's own colours (AC-005).
      expect(background, const Color(0xFFA6ACFF));
      expect(chipText.style!.color, const Color(0xFF171B2E));
      expect(chipText.style!.decoration, TextDecoration.underline);
      expect(
        contrastRatio(chipText.style!.color!, background),
        greaterThanOrEqualTo(4.5),
      );
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });

    testWidgets('the line still reads as the whole sentence', (tester) async {
      await pumpFrame(tester, bubble(), size: const Size(1456, 839));
      expect(find.text('02-1234-5678'), findsOneWidget);
      final line = tester.widget<RichText>(
        find
            .descendant(
              of: find.byType(KolbiChatBubble),
              matching: find.byType(RichText),
            )
            .first,
      );
      expect(
        line.text.toPlainText().replaceAll('\uFFFC', '02-1234-5678'),
        sentence,
      );
      // On the same line as the words around it, inside the bubble.
      final chip = tester.getRect(find.byKey(const Key('chat-token-0')));
      expect(tester.getRect(fill()).contains(chip.center), isTrue);
    });

    testWidgets('no gap: the bubble is the size of the plain sentence', (
      tester,
    ) async {
      await pumpFrame(
        tester,
        bubble(chips: false),
        size: const Size(1456, 839),
      );
      final plain = tester.getSize(fill());
      await pumpFrame(tester, bubble(), size: const Size(1456, 839));
      final linked = tester.getSize(fill());
      expect((linked.width - plain.width).abs(), lessThanOrEqualTo(1));
      expect((linked.height - plain.height).abs(), lessThanOrEqualTo(1));
    });
  });
}
