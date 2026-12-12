// SPEC-WEB-001 M6 (REQ-019, REQ-020, REQ-025; AC-019a/b/c/e, AC-020a): the web parts of the run card and the
// record sheet.
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

Map<String, Object?> step(
  String id,
  int index,
  String tool,
  Map<String, Object?> args, {
  String purpose = '가격 읽기',
  String status = 'done',
  bool loginLikely = false,
}) => {
  'id': id,
  'index': index,
  'tool': tool,
  'args': args,
  'purpose': purpose,
  'risk': 'R0',
  'status': status,
  'loginLikely': ?(loginLikely ? true : null),
  'evidence': <Object>[],
};

AgentRun webRun({
  String status = 'running',
  Map<String, Object?>? result,
  List<Map<String, Object?>> records = const [],
  bool loginLikely = false,
}) => AgentRun.fromJson({
  'id': 'r-1',
  'version': 2,
  'planVersion': 1,
  'status': status,
  'request': '텀블러 가격 두 곳 비교해 줘',
  'steps': [
    step('a', 0, 'web.search', {'query': '스테인리스 텀블러 가격'}),
    step(
      'b',
      1,
      'web.read',
      {'url': 'https://shop.example.com/item/tumbler'},
      purpose: 'A몰 가격 읽기',
      status: status == 'running' ? 'running' : 'done',
      loginLikely: loginLikely,
    ),
    step(
      'c',
      2,
      'web.read',
      {'url': 'https://mall.example.com/t'},
      purpose: 'B몰 가격 읽기',
      status: status == 'running' ? 'pending' : 'failed',
    ),
  ],
  'records': records,
  'result': ?result,
  'createdAt': '2026-12-06T05:00:00Z',
  'updatedAt': '2026-12-06T05:00:00Z',
});

Map<String, Object?> compareResult({int sources = 2}) => {
  'outcome': 'partial',
  'summary': 'B몰이 16,500원으로 더 싸요. 직접 읽기를 막아서 검색 결과로 확인했어요',
  'doneSteps': ['a', 'b'],
  'followUps': <Object>[],
  'comparison': {
    'title': '텀블러 가격 비교',
    'columns': ['가격', '배송'],
    'rows': [
      {
        'label': 'A몰',
        'cells': [
          {'text': '18,000원', 'check': 'verified', 'won': 18000},
          {'text': '3,000원', 'check': 'unverified'},
        ],
        'sourceStep': 1,
        'url': 'shop.example.com/item/tumbler',
      },
      {
        'label': 'B몰',
        'cells': [
          {
            'text': '16,500원',
            'check': 'verified',
            'won': 16500,
            'basis': 'search_result',
          },
          {'text': '무료', 'check': 'none'},
        ],
        'sourceStep': 0,
        'url': 'mall.example.com/t',
      },
    ],
    'bestLine': {'column': 0, 'row': 1, 'text': '가장 싼 곳은 B몰(16,500원)이에요'},
  },
  'sources': [
    for (var i = 0; i < sources; i++)
      {
        'where': i == 0
            ? 'shop.example.com/item/tumbler'
            : 'site$i.example.com/p',
        'kind': i == 0 ? 'direct_read' : 'search_result',
      },
  ],
  'sourceKinds': ['direct_read', 'search_result'],
};

Future<void> pump(WidgetTester tester, Widget child, {double scale = 1}) async {
  tester.view.physicalSize = const Size(360, 1600) * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(360, 1600),
          textScaler: TextScaler.linear(scale),
        ),
        child: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
}

void main() {
  group('step lines (AC-019a, AC-019e)', () {
    testWidgets('search and read lines, R0 chips, no [시작], progress words', (
      tester,
    ) async {
      await pump(
        tester,
        RunCard(run: webRun(), onStart: () {}, onCancel: () {}),
      );
      expect(find.text('검색: 스테인리스 텀블러 가격'), findsOneWidget);
      expect(find.text('shop.example.com 읽기 · A몰 가격 읽기'), findsOneWidget);
      expect(find.text('mall.example.com 읽기 · B몰 가격 읽기'), findsOneWidget);
      expect(find.byType(RiskChip), findsNWidgets(3));
      expect(find.text('시작'), findsNothing);
      expect(find.text('찾음'), findsOneWidget);
      expect(find.text('읽는 중'), findsOneWidget);
      expect(find.text('대기'), findsOneWidget);
    });

    testWidgets(
      'screen check 1 (finding 7): two searches for the same words show their sites',
      (tester) async {
        final run = AgentRun.fromJson({
          'id': 'r-2',
          'version': 2,
          'planVersion': 1,
          'status': 'running',
          'request': 'shop.example.test랑 mall.example.test에서 무선 이어폰 가격 비교해 줘',
          'steps': [
            step('a', 0, 'web.search', {
              'query': '무선 이어폰 가격',
              'site': 'shop.example.test',
            }),
            step('b', 1, 'web.search', {
              'query': '무선 이어폰 가격',
              'site': 'mall.example.test',
            }, status: 'running'),
          ],
          'records': const <Object>[],
        });
        await pump(tester, RunCard(run: run, onCancel: () {}));
        expect(find.text('검색: 무선 이어폰 가격 · shop.example.test'), findsOneWidget);
        expect(find.text('검색: 무선 이어폰 가격 · mall.example.test'), findsOneWidget);
        expect(find.text('검색: 무선 이어폰 가격'), findsNothing);
      },
    );

    testWidgets('a tap on a read line shows its full address', (tester) async {
      await pump(tester, RunCard(run: webRun()));
      expect(find.text('https://shop.example.com/item/tumbler'), findsNothing);
      await tester.tap(find.text('shop.example.com 읽기 · A몰 가격 읽기'));
      await tester.pump();
      expect(
        find.text('https://shop.example.com/item/tumbler'),
        findsOneWidget,
      );
    });

    testWidgets('loginLikely says so; a failed read says why', (tester) async {
      await pump(
        tester,
        RunCard(
          run: webRun(
            status: 'completed',
            loginLikely: true,
            result: compareResult(),
            records: [
              {
                'id': 'x',
                'at': '2026-12-06T05:00:03Z',
                'actor': 'ai',
                'type': 'tool_result',
                'stepId': 'c',
                'text': 'mall.example.com/t: robots_disallowed',
              },
            ],
          ),
        ),
      );
      expect(find.text('로그인이 필요해 보여요'), findsOneWidget);
      expect(find.text('못 읽음 · 사이트가 자동 읽기를 막았어요'), findsOneWidget);
    });
  });

  group('result (AC-019b, AC-025)', () {
    for (final scale in [1.0, 1.5]) {
      testWidgets('table, unverified cell, best line, sources at $scale', (
        tester,
      ) async {
        await pump(
          tester,
          RunCard(
            run: webRun(status: 'completed', result: compareResult()),
            onOpenLink: (_) {},
          ),
          scale: scale,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('텀블러 가격 비교'), findsOneWidget);
        expect(find.text('A몰'), findsOneWidget);
        expect(find.text('B몰'), findsOneWidget);
        expect(find.text('shop.example.com'), findsWidgets);
        expect(find.textContaining('18,000원'), findsOneWidget);
        expect(find.text('확인 못 함'), findsOneWidget);
        expect(find.byIcon(Icons.help_outline), findsOneWidget);
        expect(find.text('검색 결과 기준'), findsOneWidget);
        expect(find.text('가장 싼 곳은 B몰(16,500원)이에요'), findsOneWidget);
        expect(find.text('요약 속 숫자는 확인하지 않았어요'), findsOneWidget);
        expect(find.text('검색 결과로 확인한 내용은 최신이 아닐 수 있어요'), findsOneWidget);
        expect(find.text('출처'), findsOneWidget);
        expect(
          find.text('shop.example.com/item/tumbler · 직접 읽음'),
          findsOneWidget,
        );
        expect(find.text('site1.example.com/p · 검색 결과'), findsOneWidget);
      });
    }

    testWidgets('five sources open, the rest fold', (tester) async {
      await pump(
        tester,
        RunCard(
          run: webRun(status: 'completed', result: compareResult(sources: 8)),
          onOpenLink: (_) {},
        ),
      );
      expect(find.text('site5.example.com/p · 검색 결과'), findsNothing);
      expect(find.text('출처 3곳 더 보기'), findsOneWidget);
      await tester.tap(find.text('출처 3곳 더 보기'));
      await tester.pump();
      expect(find.text('site7.example.com/p · 검색 결과'), findsOneWidget);
    });

    testWidgets('a card without web parts shows none of them', (tester) async {
      await pump(
        tester,
        RunCard(
          run: AgentRun.fromJson({
            'id': 'r',
            'status': 'completed',
            'request': '일정 보기',
            'steps': <Object>[],
            'records': <Object>[],
            'result': {
              'outcome': 'success',
              'summary': '3시에 회의가 있어요',
              'doneSteps': <Object>[],
              'followUps': <Object>[],
            },
          }),
        ),
      );
      expect(find.text('요약 속 숫자는 확인하지 않았어요'), findsNothing);
      expect(find.text('출처'), findsNothing);
    });
  });

  group('links (AC-020a)', () {
    testWidgets('nothing opens before a tap; a tap gives the https address', (
      tester,
    ) async {
      final opened = <String>[];
      await pump(
        tester,
        RunCard(
          run: webRun(status: 'completed', result: compareResult()),
          onOpenLink: opened.add,
        ),
      );
      expect(opened, isEmpty);
      await tester.tap(find.text('shop.example.com/item/tumbler · 직접 읽음'));
      expect(opened, ['https://shop.example.com/item/tumbler']);
    });

    testWidgets('a source that is not https is plain text', (tester) async {
      final opened = <String>[];
      final result = compareResult()
        ..['sources'] = [
          {'where': 'javascript:alert(1)', 'kind': 'direct_read'},
          {'where': 'http://a.example.com/x', 'kind': 'direct_read'},
        ];
      await pump(
        tester,
        RunCard(
          run: webRun(status: 'completed', result: result),
          onOpenLink: opened.add,
        ),
      );
      await tester.tap(find.text('javascript:alert(1) · 직접 읽음'));
      await tester.tap(find.text('http://a.example.com/x · 직접 읽음'));
      expect(opened, isEmpty);
    });
  });

  group('text evidence (AC-019c)', () {
    // Screen check 1 (finding 2): the server puts each source back for [주소n] / [링크n] (publicRun); the card and
    // the sheet show what it sends, so no placeholder reaches the request line, steps, summary, table or record.
    testWidgets('a published run shows sources, never [주소n] or [링크n]', (
      tester,
    ) async {
      final placeholder = RegExp(r'\[(주소|링크)\d+\]');
      final run = AgentRun.fromJson({
        'id': 'r-3',
        'version': 2,
        'planVersion': 1,
        'status': 'completed',
        'request':
            'shop.example.com/item/tumbler 랑 mall.example.com 에서 가격 비교해 줘',
        'steps': [
          step('a', 0, 'web.read', {
            'url': 'https://shop.example.com/item/tumbler',
          }, purpose: 'shop.example.com/item/tumbler 가격 읽기'),
        ],
        'records': [
          {
            'id': 'x1',
            'at': '2026-12-06T05:00:03Z',
            'actor': 'ai',
            'type': 'tool_result',
            'text': 'shop.example.com/item/tumbler 읽었어요',
          },
        ],
        'result': {
          ...compareResult(),
          'summary': 'shop.example.com/item/tumbler은 18,000원, mall.example.com/t는 16,500원이에요',
        },
        'createdAt': '2026-12-06T05:00:00Z',
        'updatedAt': '2026-12-06T05:00:00Z',
      });
      await pump(tester, RunCard(run: run, onOpenLink: (_) {}));
      expect(find.textContaining(placeholder), findsNothing);
      expect(
        find.textContaining('shop.example.com/item/tumbler은'),
        findsOneWidget,
      );
      await pump(tester, RunRecordSheet(records: run.records));
      expect(find.textContaining(placeholder), findsNothing);
      expect(find.text('shop.example.com/item/tumbler 읽었어요'), findsOneWidget);
    });

    testWidgets('the sheet names text evidence "읽은 글 보기"', (tester) async {
      final records = [
        RunRecord.fromJson({
          'id': 'r1',
          'at': '2026-12-06T05:00:03Z',
          'actor': 'ai',
          'type': 'tool_result',
          'text': '읽었어요',
          'evidenceId': 'ev-text',
        }),
        RunRecord.fromJson({
          'id': 'r2',
          'at': '2026-12-06T05:00:04Z',
          'actor': 'ai',
          'type': 'tool_result',
          'text': '화면',
          'evidenceId': 'ev-png',
        }),
      ];
      await pump(
        tester,
        RunRecordSheet(
          records: records,
          textEvidence: const {'ev-text'},
          onEvidence: (_) {},
        ),
      );
      expect(find.text('읽은 글 보기'), findsOneWidget);
      expect(find.text('증거 보기'), findsOneWidget);
    });

    for (final scale in [1.0, 1.5]) {
      testWidgets('the text view shows the address and time on top at $scale', (
        tester,
      ) async {
        await pump(
          tester,
          RunTextEvidenceView(
            evidence: parseRunTextEvidence(
              'url: shop.example.com/item\nfetched: 2026-12-06T05:00:03.000Z\nstatus: 200\n\n'
              '${'본문 글 ' * 400}',
            ),
          ),
          scale: scale,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('shop.example.com/item'), findsOneWidget);
        expect(find.textContaining('읽은 시각'), findsOneWidget);
        expect(find.textContaining('본문 글'), findsOneWidget);
      });
    }
  });
}
