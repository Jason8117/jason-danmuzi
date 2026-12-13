// SPEC-WEB-001 M6 (REQ-019, REQ-020, REQ-025; AC-019, AC-020): the web part of the run model and its pure helpers.
import 'dart:convert';

import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

import 'support/runs.dart';

Map<String, Object?> webStep({
  String id = 's1',
  int index = 0,
  String tool = 'web.read',
  Map<String, Object?> args = const {
    'url': 'https://shop.example.com/item/tumbler?ref=a',
  },
  String purpose = '텀블러 가격 읽기',
  String status = 'pending',
  bool? loginLikely,
  String? sourceKind,
  List<Map<String, Object?>> evidence = const [],
}) => {
  ...stepJson(
    id: id,
    index: index,
    tool: tool,
    purpose: purpose,
    status: status,
  ),
  'args': args,
  'loginLikely': ?loginLikely,
  'sourceKind': ?sourceKind,
  'evidence': evidence,
};

Map<String, Object?> comparisonJson() => {
  'title': '텀블러 가격 비교',
  'columns': ['가격', '배송'],
  'rows': [
    {
      'label': 'A몰',
      'cells': [
        {'text': '18,000원', 'check': 'verified', 'won': 18000},
        {'text': '무료', 'check': 'none'},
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
        {'text': '3,000원', 'check': 'unverified'},
      ],
      'sourceStep': 0,
    },
  ],
  'bestLine': {'column': 0, 'row': 1, 'text': '가장 싼 곳은 B몰(16,500원)이에요'},
};

AgentRun webRun({String status = 'completed', Map<String, Object?>? result}) =>
    AgentRun.fromJson(
      runJson(
        status: status,
        request: '텀블러 가격 두 곳 비교해 줘',
        steps: [
          webStep(
            tool: 'web.search',
            args: {'query': '스테인리스 텀블러 가격', 'site': 'mall.example.com'},
            purpose: '가격 검색',
            status: 'done',
            sourceKind: 'search_result',
          ),
          webStep(
            id: 's2',
            index: 1,
            status: 'done',
            loginLikely: true,
            sourceKind: 'direct_read',
            evidence: [
              {
                'id': 'ev-text',
                'kind': 'text',
                'mime': 'text/plain',
                'bytes': 10,
                'sha256': 'x',
                'at': '2026-12-06T05:00:03.000Z',
              },
            ],
          ),
          webStep(
            id: 's3',
            index: 2,
            args: {'url': 'https://blocked.example.com/p'},
            purpose: '다른 가게 읽기',
            status: 'failed',
          ),
        ],
        records: [
          {
            'id': 'rec-1',
            'at': '2026-12-06T05:00:04.000Z',
            'actor': 'ai',
            'type': 'tool_result',
            'stepId': 's3',
            'text': 'blocked.example.com/p: robots_disallowed',
          },
        ],
        result:
            result ??
            {
              'outcome': 'partial',
              'summary': '두 곳 가운데 B몰이 16,500원으로 더 싸요. 직접 읽기를 막아서 검색 결과로 확인했어요',
              'doneSteps': ['s1', 's2'],
              'followUps': <Object>[],
              'comparison': comparisonJson(),
              'sources': [
                {
                  'where': 'shop.example.com/item/tumbler',
                  'title': '텀블러',
                  'kind': 'direct_read',
                },
                {'where': 'mall.example.com/t', 'kind': 'search_result'},
              ],
              'sourceKinds': ['direct_read', 'search_result'],
            },
      ),
    );

void main() {
  group('AgentRun web fields (REQ-019)', () {
    test(
      'reads step args, loginLikely, sourceKind, evidence and record stepId',
      () {
        final run = webRun();
        final search = run.steps[0];
        expect(search.query, '스테인리스 텀블러 가격');
        expect(search.site, 'mall.example.com');
        expect(search.sourceKind, RunSourceKind.searchResult);
        final read = run.steps[1];
        expect(read.url, 'https://shop.example.com/item/tumbler?ref=a');
        expect(read.loginLikely, isTrue);
        expect(read.sourceKind, RunSourceKind.directRead);
        expect(read.evidence.single.id, 'ev-text');
        expect(read.evidence.single.isText, isTrue);
        expect(run.records.single.stepId, 's3');
      },
    );

    test(
      'reads the comparison, the server best line, sources and source kinds',
      () {
        final run = webRun();
        final table = run.comparison!;
        expect(table.title, '텀블러 가격 비교');
        expect(table.columns, ['가격', '배송']);
        expect(table.rows[0].cells[0].check, RunCellCheck.verified);
        expect(table.rows[0].cells[1].check, RunCellCheck.none);
        expect(table.rows[1].cells[1].check, RunCellCheck.unverified);
        expect(table.rows[1].cells[0].searchBasis, isTrue);
        expect(table.rows[0].cells[0].searchBasis, isFalse);
        expect(table.rows[0].host, 'shop.example.com');
        expect(table.bestLine, '가장 싼 곳은 B몰(16,500원)이에요');
        expect(run.sources.map((s) => s.where), [
          'shop.example.com/item/tumbler',
          'mall.example.com/t',
        ]);
        expect(run.sources[1].kind, RunSourceKind.searchResult);
        expect(run.sourceKinds, {
          RunSourceKind.directRead,
          RunSourceKind.searchResult,
        });
      },
    );

    test('an unknown cell check reads as unverified (closed side); a broken table is no table', () {
      final cell = RunCell.fromJson({'text': '1원', 'check': 'maybe'});
      expect(cell.check, RunCellCheck.unverified);
      expect(RunComparison.fromJson({'title': 'x'}), isNull);
      expect(RunComparison.fromJson('x'), isNull);
    });

    test('an old run without web fields reads as before', () {
      final run = AgentRun.fromJson(runJson());
      expect(run.comparison, isNull);
      expect(run.sources, isEmpty);
      expect(run.steps.single.url, isNull);
      expect(run.steps.single.query, isNull);
      expect(isWebStepLine(run.steps.single), isFalse);
    });
  });

  group('step lines (AC-019a, AC-019e)', () {
    test(
      'a search says "검색: <query>", a read says "<host> 읽기 · <purpose>"',
      () {
        final run = webRun();
        expect(
          runWebStepLine(run.steps[0]),
          '검색: 스테인리스 텀블러 가격 · mall.example.com',
        );
        expect(runWebStepLine(run.steps[1]), 'shop.example.com 읽기 · 텀블러 가격 읽기');
        expect(isWebStepLine(run.steps[0]), isTrue);
      },
    );

    test('screen check 1 (finding 7): two searches for the same words tell their sites apart', () {
      RunStep search(String? site) => RunStep.fromJson({
        'id': site ?? 'plain',
        'index': 0,
        'tool': 'web.search',
        'args': {'query': '무선 이어폰 가격', 'site': ?site},
        'purpose': '가격 찾기',
        'risk': 'R0',
        'status': 'pending',
      });
      expect(
        runWebStepLine(search('shop.example.test')),
        '검색: 무선 이어폰 가격 · shop.example.test',
      );
      expect(
        runWebStepLine(search('mall.example.test')),
        '검색: 무선 이어폰 가격 · mall.example.test',
      );
      expect(runWebStepLine(search(null)), '검색: 무선 이어폰 가격');
      expect(runWebStepLine(search('  ')), '검색: 무선 이어폰 가격');
    });

    test('progress words for reads and searches', () {
      final run = webRun();
      expect(runWebStepState(run, run.steps[0]), '찾음');
      expect(runWebStepState(run, run.steps[1]), '읽음');
      expect(runWebStepState(run, run.steps[2]), '못 읽음 · 사이트가 자동 읽기를 막았어요');
      final running = AgentRun.fromJson(
        runJson(
          status: 'running',
          steps: [
            webStep(status: 'running'),
            webStep(
              id: 's2',
              index: 1,
              tool: 'web.search',
              args: {'query': 'q'},
              status: 'running',
            ),
          ],
        ),
      );
      expect(runWebStepState(running, running.steps[0]), '읽는 중');
      expect(runWebStepState(running, running.steps[1]), '검색 중');
    });

    test('a failure the server stopped before the adapter (bare code) has its reason too', () {
      final run = AgentRun.fromJson(
        runJson(
          status: 'failed',
          steps: [
            webStep(
              tool: 'web.search',
              args: {'query': 'a.com 가격'},
              status: 'failed',
            ),
          ],
          records: [
            {
              'id': 'r',
              'at': '2026-12-06T05:00:04.000Z',
              'actor': 'ai',
              'type': 'tool_result',
              'stepId': 's1',
              'text': 'query_has_url',
            },
          ],
        ),
      );
      expect(
        runWebStepState(run, run.steps.single),
        '못 찾음 · 검색어에 주소가 있어 검색하지 않았어요',
      );
    });

    test('loginLikely says "로그인이 필요해 보여요"', () {
      expect(runLoginNote, '로그인이 필요해 보여요');
    });
  });

  group('links (AC-020a)', () {
    test('only https opens; host-and-path gets https; other schemes never', () {
      expect(
        runOpenableLink('shop.example.com/item/tumbler'),
        'https://shop.example.com/item/tumbler',
      );
      expect(
        runOpenableLink('https://shop.example.com/a'),
        'https://shop.example.com/a',
      );
      expect(runOpenableLink('http://shop.example.com/a'), isNull);
      expect(runOpenableLink('javascript:alert(1)'), isNull);
      expect(runOpenableLink('intent://x'), isNull);
      expect(runOpenableLink('myapp://open'), isNull);
      expect(runOpenableLink(''), isNull);
      expect(runOpenableLink('a b'), isNull);
    });
  });

  group('result notes', () {
    test(
      'numbers in the summary are not checked; search results may be old',
      () {
        expect(runSummaryHasNumbers('16,500원이에요'), isTrue);
        expect(runSummaryHasNumbers('찾았어요'), isFalse);
        expect(runSummaryNumbersNote, '요약 속 숫자는 확인하지 않았어요');
        expect(runSearchBasisNote(webRun()), isNotNull);
        final direct = webRun(
          result: {
            'outcome': 'success',
            'summary': 's',
            'doneSteps': <Object>[],
            'followUps': <Object>[],
            'sourceKinds': ['direct_read'],
          },
        );
        expect(runSearchBasisNote(direct), isNull);
        expect(RunSourceKind.directRead.label, '직접 읽음');
        expect(RunSourceKind.searchResult.label, '검색 결과');
      },
    );
  });

  group('text evidence (AC-019c)', () {
    test('reads the address and time header and the body', () {
      final text = parseRunTextEvidence(
        'url: shop.example.com/item\nfetched: 2026-12-06T05:00:03.000Z\nstatus: 200\n\n본문 글\n둘째 줄',
      );
      expect(text.where, 'shop.example.com/item');
      expect(text.fetchedAt, DateTime.utc(2026, 12, 6, 5, 0, 3));
      expect(text.body, '본문 글\n둘째 줄');
      final plain = parseRunTextEvidence('그냥 글');
      expect(plain.where, isNull);
      expect(plain.body, '그냥 글');
    });

    test('PNG bytes are a picture, the rest is text', () {
      expect(
        runEvidenceIsPicture([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A]),
        isTrue,
      );
      expect(runEvidenceIsPicture(utf8.encode('url: a')), isFalse);
    });
  });

  group('stored run (AC-020b)', () {
    final now = DateTime.utc(2026, 12, 6, 5);

    test('keeps the table, the summary and source hosts — no evidence, no paths, masked and cut', () {
      final entry = ChatRun.fromRun(webRun(), id: 'c-1', createdAt: now);
      final json = jsonEncode(sanitizeForStorage(entry).toJson());
      expect(json, isNot(contains('ev-text')));
      expect(json, isNot(contains('item/tumbler')));
      expect(json, contains('shop.example.com'));
      final back =
          StoredChatEntry.fromJson(
                (jsonDecode(json) as Map).cast<String, Object?>(),
              )!
              as ChatRun;
      expect(back.comparison!.rows[0].cells[0].text, '18,000원');
      expect(back.comparison!.rows[1].cells[0].searchBasis, isTrue);
      expect(back.comparison!.rows[0].host, 'shop.example.com');
      expect(back.comparison!.bestLine, '가장 싼 곳은 B몰(16,500원)이에요');
      expect(back.sourceHosts, ['shop.example.com', 'mall.example.com']);
      expect(back.resultSummary, contains('검색 결과로 확인했어요'));
    });

    test('long cells are masked and cut to 2000 characters', () {
      final long = '1234567890123 ${'가' * 3000}';
      final run = webRun(
        result: {
          'outcome': 'success',
          'summary': 's',
          'doneSteps': <Object>[],
          'followUps': <Object>[],
          'comparison': {
            'title': '표',
            'columns': ['값'],
            'rows': [
              {
                'label': long,
                'cells': [
                  {'text': long, 'check': 'unverified'},
                ],
                'sourceStep': 0,
              },
            ],
          },
        },
      );
      final kept = sanitizeForStorage(
        ChatRun.fromRun(run, id: 'c', createdAt: now),
      ) as ChatRun;
      final cell = kept.comparison!.rows.single.cells.single.text;
      expect(cell.runes.length, chatTextLimit);
      expect(cell, isNot(contains('1234567890123')));
      expect(kept.comparison!.rows.single.label.runes.length, chatTextLimit);
    });

    test('a run without web parts stores the same payload as before', () {
      final entry = ChatRun.fromRun(
        AgentRun.fromJson(runJson()),
        id: 'c',
        createdAt: now,
      );
      expect(entry.payload.containsKey('comparison'), isFalse);
      expect(entry.payload.containsKey('sourceHosts'), isFalse);
    });
  });
}
