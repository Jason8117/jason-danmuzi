// SPEC-AGENT-001 M6 (REQ-022, REQ-023; AC-022b..e, AC-023a/b): the run cards and the level chip.
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

AgentRun run({
  String status = 'awaiting_plan_approval',
  List<Map<String, Object?>>? steps,
  Map<String, Object?>? result,
  Map<String, Object?>? refusal,
}) => AgentRun.fromJson({
  'id': 'r-1',
  'version': 2,
  'planVersion': 1,
  'status': status,
  'request': '노트북 가격 알아보고 주문 직전까지',
  'steps':
      steps ??
      [
        {
          'id': 'a',
          'index': 0,
          'tool': 'web.read',
          'purpose': '가격 읽기',
          'risk': 'R0',
          'status': 'pending',
          'replanAfter': true,
        },
        {
          'id': 'b',
          'index': 1,
          'tool': 'calendar.read',
          'purpose': '일정 보기',
          'risk': 'R1',
          'status': 'pending',
        },
        {
          'id': 'c',
          'index': 2,
          'tool': 'message.send',
          'purpose': '문자 보내기',
          'risk': 'R2',
          'status': 'pending',
        },
        {
          'id': 'd',
          'index': 3,
          'tool': 'web.pay',
          'purpose': '결제 직전',
          'risk': 'R3',
          'status': 'pending',
        },
      ],
  'records': <Object>[],
  'result': ?result,
  'refusal': ?refusal,
  'createdAt': '2026-12-06T05:00:00Z',
  'updatedAt': '2026-12-06T05:00:00Z',
});

StepConfirm confirm({
  String risk = 'R2',
  int? amountWon,
  String question = '엄마에게 보낼까요?',
}) => StepConfirm.fromJson({
  'id': 'cf-1',
  'risk': risk,
  'question': question,
  'preview': '조금 늦어요',
  'amountWon': ?amountWon,
  'status': 'pending',
});

RunStep step(String risk, {String tool = 'message.send'}) => RunStep.fromJson({
  'id': 's',
  'index': 0,
  'tool': tool,
  'purpose': '보내기',
  'risk': risk,
  'status': 'awaiting_confirm',
});

Future<void> pump(WidgetTester tester, Widget child, {double scale = 1}) async {
  tester.view.physicalSize = const Size(360, 640) * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(360, 640),
          textScaler: TextScaler.linear(scale),
        ),
        child: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
}

void main() {
  group('RiskChip (AC-022b)', () {
    testWidgets('four chips, each with its own icon, word and color', (
      tester,
    ) async {
      final icons = <IconData>{};
      final colors = <Color>{};
      for (final risk in RiskLevel.values) {
        await pump(tester, RiskChip(risk));
        expect(find.text(risk.label), findsOneWidget);
        expect(find.bySemanticsLabel('등급: ${risk.label}'), findsOneWidget);
        icons.add(tester.widget<Icon>(find.byType(Icon)).icon!);
        final box = tester.widget<Container>(
          find
              .descendant(
                of: find.byType(RiskChip),
                matching: find.byType(Container),
              )
              .first,
        );
        colors.add((box.decoration! as BoxDecoration).color!);
      }
      expect(icons, hasLength(4));
      expect(colors, hasLength(4));
      expect(
        [for (final r in RiskLevel.values) r.label],
        ['공개 정보', '내 정보', '보내기', '돈·약속'],
      );
    });

    testWidgets('no overflow at text scale 2.0', (tester) async {
      for (final risk in RiskLevel.values) {
        await pump(
          tester,
          Row(
            children: [
              RiskChip(risk),
              const Expanded(child: Text('목적')),
            ],
          ),
          scale: 2,
        );
        expect(tester.takeException(), isNull, reason: risk.name);
      }
    });
  });

  group('RunCard (AC-022a, AC-022d, AC-023d)', () {
    testWidgets('steps with level chips, purposes and notes; [시작] and [취소]', (
      tester,
    ) async {
      var started = 0;
      var canceled = 0;
      await pump(
        tester,
        RunCard(
          run: run(),
          onStart: () => started++,
          onCancel: () => canceled++,
        ),
      );
      for (final p in ['가격 읽기', '일정 보기', '문자 보내기', '결제 직전']) {
        expect(find.text(p), findsOneWidget);
      }
      expect(find.byType(RiskChip), findsNWidgets(4));
      expect(find.text('알아본 뒤 다음 단계를 정해요'), findsOneWidget);
      expect(find.text('실행 전에 다시 물어요'), findsNWidgets(2));
      await tester.tap(find.widgetWithText(FilledButton, '시작'));
      await tester.tap(find.widgetWithText(TextButton, '취소'));
      expect((started, canceled), (1, 1));
    });

    testWidgets('a changed plan says so above the steps', (tester) async {
      await pump(
        tester,
        RunCard(run: run(), planChanged: true, onStart: () {}),
      );
      expect(find.text('계획이 바뀌었어요'), findsOneWidget);
    });

    testWidgets(
      'a finished run shows its summary, the done count and [기록 보기]',
      (tester) async {
        var opened = 0;
        await pump(
          tester,
          RunCard(
            run: run(
              status: 'completed',
              result: {
                'outcome': 'success',
                'summary': '가장 싼 곳은 A몰이에요',
                'doneSteps': ['a', 'b'],
                'followUps': <Object>[],
              },
            ),
            onRecords: () => opened++,
            onCancel: () {},
          ),
        );
        expect(find.text('가장 싼 곳은 A몰이에요'), findsOneWidget);
        expect(find.text('끝난 단계 2개'), findsOneWidget);
        expect(find.text('시작'), findsNothing);
        expect(find.text('취소'), findsNothing);
        await tester.tap(find.text('기록 보기'));
        expect(opened, 1);
      },
    );

    testWidgets('a refused run shows the server sentence', (tester) async {
      await pump(
        tester,
        RunCard(
          run: run(
            status: 'refused',
            refusal: {
              'category': 'investment_crypto',
              'message': '투자 거래는 콜비가 대신하지 않아요.',
            },
          ),
        ),
      );
      expect(find.text('투자 거래는 콜비가 대신하지 않아요.'), findsOneWidget);
    });

    testWidgets('fits 360x640 at text scale 2.0', (tester) async {
      await pump(
        tester,
        RunCard(run: run(), onStart: () {}, onCancel: () {}),
        scale: 2,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('RunConfirmCard (AC-022e, AC-023a/b)', () {
    testWidgets('R2: [보내기] and [하지 않기], with the preview', (tester) async {
      var approved = 0;
      var rejected = 0;
      await pump(
        tester,
        RunConfirmCard(
          step: step('R2'),
          confirm: confirm(),
          onApprove: () => approved++,
          onReject: () => rejected++,
        ),
      );
      expect(find.text('엄마에게 보낼까요?'), findsOneWidget);
      expect(find.text('조금 늦어요'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('^단계 확인: 엄마에게 보낼까요?')),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, '보내기'));
      await tester.tap(find.widgetWithText(TextButton, '하지 않기'));
      expect((approved, rejected), (1, 1));
    });

    testWidgets('R3: the amount from the step, [확인], and button-only words', (
      tester,
    ) async {
      await pump(
        tester,
        RunConfirmCard(
          step: step('R3', tool: 'web.pay'),
          confirm: confirm(risk: 'R3', amountWon: 30000, question: '결제할까요?'),
          onApprove: () {},
          onReject: () {},
        ),
      );
      expect(find.text('3만 원'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, '확인'), findsOneWidget);
      expect(find.text('돈이 걸린 단계는 버튼으로만 확정해요'), findsOneWidget);
      expect(find.text('돈·약속'), findsOneWidget);
    });

    testWidgets('an unknown level reads as R3 (button-only)', (tester) async {
      await pump(
        tester,
        RunConfirmCard(
          step: step('R9'),
          confirm: confirm(risk: 'R9'),
          onApprove: () {},
          onReject: () {},
        ),
      );
      expect(find.text('돈·약속'), findsOneWidget);
      expect(find.text('돈이 걸린 단계는 버튼으로만 확정해요'), findsOneWidget);
    });

    testWidgets('a phone call shows the full number and its source', (
      tester,
    ) async {
      await pump(
        tester,
        RunConfirmCard(
          step: step('R2', tool: 'phone.call'),
          confirm: confirm(question: '엄마에게 전화할까요?'),
          phone: const RunPhoneView(
            number: '010-1234-5678',
            sourceLabel: '요청에서',
          ),
          onApprove: () {},
          onReject: () {},
        ),
      );
      expect(find.text('010-1234-5678'), findsOneWidget);
      expect(find.text('요청에서'), findsOneWidget);
    });

    testWidgets('several numbers: [보내기] stays off until one is picked', (
      tester,
    ) async {
      int? picked;
      Future<void> draw() => pump(
        tester,
        RunConfirmCard(
          step: step('R2', tool: 'phone.call'),
          confirm: confirm(question: '라 파스타에 전화할까요?'),
          phone: const RunPhoneView(
            sourceLabel: '장소 검색: 라 파스타',
            choices: [
              PhoneChoice(label: '라 파스타 강남', number: '02-555-0001'),
              PhoneChoice(label: '라 파스타 역삼', number: '02-555-0002'),
            ],
          ),
          selected: picked,
          onSelect: (i) => picked = i,
          onApprove: () {},
          onReject: () {},
        ),
      );
      await draw();
      expect(find.text('02-555-0001'), findsOneWidget);
      expect(find.text('02-555-0002'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '보내기'))
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('라 파스타 역삼'));
      expect(picked, 1);
      await draw();
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '보내기'))
            .onPressed,
        isNotNull,
      );
    });

    testWidgets(
      'a contact not found: the sentence and [직접 걸게요] instead of [보내기]',
      (tester) async {
        var handed = 0;
        await pump(
          tester,
          RunConfirmCard(
            step: step('R2', tool: 'phone.call'),
            confirm: confirm(question: '엄마에게 전화할까요?'),
            phone: const RunPhoneView(
              sourceLabel: "연락처에서 '엄마'",
              notFound: true,
            ),
            onApprove: () {},
            onReject: () {},
            onHandoff: () => handed++,
          ),
        );
        expect(find.text('연락처에서 번호를 찾지 못했어요'), findsOneWidget);
        // The R2 chip also reads "보내기"; no send button.
        expect(find.widgetWithText(FilledButton, '보내기'), findsNothing);
        await tester.tap(find.text('직접 걸게요'));
        expect(handed, 1);
      },
    );

    testWidgets('fits 360x640 at text scale 2.0, buttons at least 48 tall', (
      tester,
    ) async {
      await pump(
        tester,
        RunConfirmCard(
          step: step('R3', tool: 'web.pay'),
          confirm: confirm(risk: 'R3', amountWon: 30000, question: '결제할까요?'),
          onApprove: () {},
          onReject: () {},
        ),
        scale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.widgetWithText(FilledButton, '확인')).height,
        greaterThanOrEqualTo(48),
      );
    });
  });

  group('one run, one card (owner review 1, AC-022g)', () {
    testWidgets(
      'a shown R2 step lists who, the whole text and "시작하면 이대로 보내요"',
      (tester) async {
        await pump(
          tester,
          RunCard(
            run: run(
              steps: [
                {
                  'id': 'c',
                  'index': 0,
                  'tool': 'message.send',
                  'purpose': '문자 보내기',
                  'risk': 'R2',
                  'status': 'pending',
                  'startPreview': {'to': '동생에게', 'preview': '오늘 모임 갈게'},
                },
              ],
            ),
            onStart: () {},
          ),
        );
        expect(find.text('동생에게'), findsOneWidget);
        expect(find.text('오늘 모임 갈게'), findsOneWidget);
        expect(find.text('시작하면 이대로 보내요'), findsOneWidget);
        expect(find.text('실행 전에 다시 물어요'), findsNothing);
      },
    );

    testWidgets(
      'a waiting confirm is drawn inside the run card with its own buttons',
      (tester) async {
        var approved = 0;
        await pump(
          tester,
          RunCard(
            run: run(status: 'awaiting_confirm'),
            onCancel: () {},
            confirm: RunConfirmCard(
              key: const Key('in-card-confirm'),
              step: step('R2'),
              confirm: confirm(),
              onApprove: () => approved++,
              onReject: () {},
            ),
          ),
        );
        expect(find.byType(KolbiChatCard), findsOneWidget);
        expect(find.byKey(const Key('in-card-confirm')), findsOneWidget);
        expect(find.text('엄마에게 보낼까요?'), findsOneWidget);
        expect(find.text('조금 늦어요'), findsOneWidget);
        expect(find.widgetWithText(TextButton, '취소'), findsNothing);
        await tester.tap(find.widgetWithText(FilledButton, '보내기'));
        expect(approved, 1);
      },
    );

    testWidgets('a hand-off is drawn inside the run card', (tester) async {
      var done = 0;
      await pump(
        tester,
        RunCard(
          run: run(status: 'waiting_user'),
          handoff: HandoffCard(
            message: '본인 인증은 직접 해 주세요.',
            onDone: () => done++,
            onCancel: () {},
          ),
        ),
      );
      expect(find.byType(KolbiChatCard), findsOneWidget);
      expect(find.text('본인 인증은 직접 해 주세요.'), findsOneWidget);
      await tester.tap(find.text('다 했어요'));
      expect(done, 1);
    });
  });

  group('HandoffCard (AC-022d)', () {
    testWidgets('"이 단계는 직접 해 주세요" with [다 했어요] and [취소]', (tester) async {
      var done = 0;
      var canceled = 0;
      await pump(
        tester,
        HandoffCard(
          message: '본인 인증은 직접 해 주세요.',
          onDone: () => done++,
          onCancel: () => canceled++,
        ),
      );
      expect(find.text('이 단계는 직접 해 주세요'), findsOneWidget);
      expect(find.text('본인 인증은 직접 해 주세요.'), findsOneWidget);
      await tester.tap(find.text('다 했어요'));
      await tester.tap(find.text('취소'));
      expect((done, canceled), (1, 1));
    });
  });

  group('RunRecordSheet (AC-022c)', () {
    RunRecord rec(
      String at,
      String actor,
      String text, {
      String? evidenceId,
      String? risk,
    }) => RunRecord.fromJson({
      'at': at,
      'actor': actor,
      'type': 'tool_result',
      'text': text,
      'evidenceId': ?evidenceId,
      'risk': ?risk,
    });

    testWidgets(
      'time order, "AI가 함" on AI lines, [증거 보기] where there is evidence',
      (tester) async {
        String? opened;
        await pump(
          tester,
          RunRecordSheet(
            records: [
              rec('2026-12-06T05:00:03Z', 'user', '계획 확인'),
              rec(
                '2026-12-06T05:00:01Z',
                'ai',
                '가격 읽음',
                evidenceId: 'ev-1',
                risk: 'R0',
              ),
              rec('2026-12-06T05:00:05Z', 'system', '끝'),
            ],
            onEvidence: (id) => opened = id,
          ),
        );
        final ys = [
          for (final t in ['가격 읽음', '계획 확인', '끝'])
            tester.getTopLeft(find.text(t)).dy,
        ];
        expect(ys, orderedEquals([...ys]..sort()));
        expect(find.text('AI가 함'), findsOneWidget);
        expect(find.text('내가 함'), findsOneWidget);
        expect(find.text('콜비 서버'), findsOneWidget);
        expect(find.text('증거 보기'), findsOneWidget);
        await tester.tap(find.text('증거 보기'));
        expect(opened, 'ev-1');
      },
    );

    testWidgets(
      'screen check 1 (finding 8): a server line the AI line repeats shows once; English status reads in Korean',
      (tester) async {
        await pump(
          tester,
          RunRecordSheet(
            records: [
              rec('2026-12-06T05:00:01Z', 'system', '가격 알아보기'),
              rec('2026-12-06T05:00:02Z', 'ai', '가격 알아보기'),
              rec('2026-12-06T05:00:03Z', 'system', 'completed'),
            ],
          ),
        );
        expect(find.text('가격 알아보기'), findsOneWidget);
        expect(find.text('completed'), findsNothing);
        expect(find.text('다 마쳤어요.'), findsOneWidget);
      },
    );

    testWidgets('evidence that was removed says so', (tester) async {
      await pump(
        tester,
        RunRecordSheet(
          records: [
            rec('2026-12-06T05:00:01Z', 'ai', '가격 읽음', evidenceId: 'ev-1'),
          ],
          missingEvidence: const {'ev-1'},
          onEvidence: (_) {},
        ),
      );
      expect(find.text('증거가 지워졌어요'), findsOneWidget);
      expect(find.text('증거 보기'), findsNothing);
    });
  });
}
