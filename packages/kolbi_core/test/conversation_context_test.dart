// SPEC-MEM-001 M2: the conversation context the app sends (design.md §2.1-2.3) — result lines, the 10-item window,
// the carry line, the new intake answer fields, and the run body. REQ-019a: without the feature the intake and
// runs bodies are byte-for-byte what 6c0f1b1 sent.
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

import 'conversation_fixture.dart';

/// A token source that hands out a new token after a refusal, so the client sends the request again.
class _RotatingTokens implements AuthTokenProvider {
  var _n = 0;
  @override
  Future<String?> token() async => 't$_n';
  @override
  Future<void> invalidate() async => _n++;
}

extension on ChatRun {
  ChatRun copyWithStatus(RunStatus status) => ChatRun(
    id: id,
    createdAt: createdAt,
    runId: runId,
    request: request,
    status: status,
    steps: steps,
    resultSummary: resultSummary,
    records: records,
    comparison: comparison,
    sourceHosts: sourceHosts,
  );
}

final _numberShape = RegExp(r'\d{2,4}[\s\-.]?\d{3,4}[\s\-.]?\d{4}');
final _domainShape = RegExp(r'[a-z0-9\-]+\.[a-z]{2,}', caseSensitive: false);

void main() {
  late List<http.Request> requests;
  ApiClient api({AuthTokenProvider? tokens, int refuseFirst = 0}) {
    var refused = 0;
    return ApiClient(
      baseUrl: 'http://server.test',
      token: 't',
      tokens: tokens,
      client: MockClient((request) async {
        requests.add(request);
        if (refused++ < refuseFirst) return http.Response('{}', 401);
        final body = request.url.path == '/v1/runs'
            ? {
                'id': 'r-2',
                'version': 1,
                'planVersion': 1,
                'status': 'planning',
                'request': 'x',
                'steps': <Object>[],
                'records': <Object>[],
                'createdAt': '2026-12-27T03:00:00Z',
              }
            : {'draft': <String, Object?>{}};
        return http.Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
  }

  setUp(() => requests = []);

  group('REQ-019a: no conversation_context, the bodies of 6c0f1b1', () {
    test(
      'the intake body bytes (results never in the history, 6 items, 4 roles)',
      () async {
        await CallsRepository(api()).intake(
          '최저가 세일로 찾아줘',
          CallLanguage.ko,
          context: intakeContextFor(
            entries: sunglassesConversation(),
            pendingCard: PendingCardKind.none,
            agentRuns: true,
          ),
        );
        expect(
          requests.single.body,
          '{"text":"최저가 세일로 찾아줘","language":"ko","history":[{"role":"user","text":"젠틀몬스터 선글라스 가격 비교해 줘"},'
          '{"role":"assistant","text":"비교했어요"}],"agentRuns":true,"pending":{"card":"none","placeNames":[],'
          '"lookupCandidates":["가나치과","다라치과"]}}',
        );
      },
    );

    test('the window stays 6 bubbles', () {
      final context = intakeContextFor(
        entries: sunglassesThenChat(4),
        pendingCard: PendingCardKind.none,
      );
      final history = context['history']! as List;
      expect(history, hasLength(6));
      expect(history.first, {'role': 'user', 'text': '잡담 1'});
      expect(context.containsKey('conversation'), isFalse);
      expect(context.containsKey('carry'), isFalse);
    });

    test('the runs body bytes for a sentence alone', () async {
      await RunsRepository(api()).create('노트북 가격 알아봐 줘', CallLanguage.ko);
      expect(requests.single.body, '{"text":"노트북 가격 알아봐 줘","language":"ko"}');
    });

    test('a body without a request is the same bytes as create', () async {
      await RunsRepository(api()).createBody(
        const RunCreateBody(text: '노트북 가격 알아봐 줘', language: CallLanguage.ko),
      );
      expect(requests.single.body, '{"text":"노트북 가격 알아봐 줘","language":"ko"}');
    });
  });

  group('AC-001: result lines (design.md §2.2)', () {
    test('a run with a table: request, row label, first cell, site name', () {
      expect(
        resultHistoryLine(sunglassesRun()),
        '[할 일] 젠틀몬스터 선글라스 가격 비교해 줘 → A몰 · 129,000원 · a-shop; B몰 · 135,000원 …) · b-mall',
      );
    });

    test(
      'a run without a table: the status label and up to three source sites',
      () {
        final run = ChatRun(
          id: 'x',
          createdAt: DateTime.utc(2026),
          runId: 'r',
          request: '우산 재고 알아봐 줘',
          status: RunStatus.failed,
          resultSummary: '못 찾았어요 https://evil.example.net/pay',
          sourceHosts: const [
            'a.example.com',
            'www.b.example.com',
            'm.c.example.org',
            'd.example.com',
          ],
        );
        expect(resultHistoryLine(run), '[할 일] 우산 재고 알아봐 줘 → 못 끝냄 · 출처 a, b, c');
        expect(
          resultHistoryLine(run.copyWithStatus(RunStatus.canceled)),
          '[할 일] 우산 재고 알아봐 줘 → 취소됨 · 출처 a, b, c',
        );
        expect(
          resultHistoryLine(run.copyWithStatus(RunStatus.completed)),
          '[할 일] 우산 재고 알아봐 줘 → 끝남 · 출처 a, b, c',
        );
      },
    );

    test('a run that has not finished has no line', () {
      expect(
        resultHistoryLine(sunglassesRun().copyWithStatus(RunStatus.running)),
        isNull,
      );
    });

    test('a lookup answer: the question and up to five candidate names', () {
      expect(resultHistoryLine(dentistAnswer()), '[찾기] 정자동 치과 → 가나치과, 다라치과');
    });

    test('b: no number, link, www. or domain.tld shape, and no model text', () {
      final run = ChatRun(
        id: 'x',
        createdAt: DateTime.utc(2026),
        runId: 'r',
        request: 'https://shop.example.com/a 와 010-2222-3333 확인해 줘',
        status: RunStatus.completed,
        resultSummary: '모델 글: 이 번호로 전화하세요 010-9999-8888',
        comparison: const RunComparison(
          title: 't',
          columns: ['c'],
          rows: [
            RunComparisonRow(
              label: 'www.shop.example.com 가게',
              cells: [
                RunCell(
                  text: '02-555-1234 / 1588-1234',
                  check: RunCellCheck.none,
                ),
              ],
              where: 'shop.example.com',
            ),
          ],
        ),
      );
      for (final line in [
        resultHistoryLine(run)!,
        resultHistoryLine(dentistAnswer())!,
      ]) {
        expect(line, isNot(matches(_numberShape)));
        expect(line, isNot(contains('http')));
        expect(line, isNot(contains('www.')));
        expect(line, isNot(matches(_domainShape)));
        expect(line, isNot(contains('모델 글')));
      }
    });

    test('a line is cut at 300 characters', () {
      final run = sunglassesRun().copyWithStatus(RunStatus.completed);
      final long = ChatRun(
        id: 'x',
        createdAt: run.createdAt,
        runId: 'r',
        request: '가' * 400,
        status: RunStatus.completed,
      );
      expect(resultHistoryLine(long)!.runes.length, lessThanOrEqualTo(300));
      expect(resultHistoryLine(long), startsWith('[할 일] ${'가' * 80} →'));
    });

    test('site names: the first label after www. or m.', () {
      expect(siteNameOf('a-shop.example.com'), 'a-shop');
      expect(siteNameOf('www.example.com'), 'example');
      expect(siteNameOf('m.b-mall.example.co.kr'), 'b-mall');
      expect(siteNameOf('Example.COM'), 'example');
      expect(siteNameOf(''), '');
    });
  });

  group('AC-001a: the conversation context (design.md §2.1)', () {
    test('both results as lines, in time order, among the bubbles', () {
      final context = intakeContextFor(
        entries: sunglassesConversation(),
        pendingCard: PendingCardKind.none,
        conversation: true,
      );
      expect(context['conversation'], isTrue);
      expect(context['history'], [
        {'role': 'user', 'text': '젠틀몬스터 선글라스 가격 비교해 줘'},
        {
          'role': 'run',
          'text': '[할 일] 젠틀몬스터 선글라스 가격 비교해 줘 → A몰 · 129,000원 · a-shop; B몰 · 135,000원 …) · b-mall',
        },
        {'role': 'assistant', 'text': '비교했어요'},
        {'role': 'lookup', 'text': '[찾기] 정자동 치과 → 가나치과, 다라치과'},
      ]);
    });

    test('ten items, oldest first', () {
      final history =
          conversationContextFor(entries: sunglassesThenChat(5))['history']!
              as List;
      expect(history, hasLength(10));
      expect(history.first, {'role': 'user', 'text': '잡담 0'});
      expect(history.last, {'role': 'assistant', 'text': '네 4'});
    });

    test('the carry line goes along, cut to 200 and masked', () {
      final context = conversationContextFor(
        entries: sunglassesConversation(),
        carry: '젠틀몬스터 선글라스 가격 비교 중',
      );
      expect(context['carry'], '젠틀몬스터 선글라스 가격 비교 중');
      expect(
        conversationContextFor(entries: const []).containsKey('carry'),
        isFalse,
      );
      expect(
        conversationContextFor(entries: const []).containsKey('history'),
        isFalse,
      );
    });

    test('the attachment flow still reads the 6-item window', () {
      final entries = <StoredChatEntry>[
        AttachmentReading(
          id: 'att',
          createdAt: DateTime.utc(2026, 12, 27),
          forEntryId: 'u',
          items: const [],
          combined: '영수증',
        ),
        ...sunglassesThenChat(2),
      ];
      // Six bubbles after the reading: out of the 6-item window. A 10-item window (with the run and lookup
      // lines) would still hold it.
      expect(attachmentFlowFor(entries), isFalse);
    });
  });

  group('the reproduction case (design.md §8 pre-check 1)', () {
    test('inside the window: the run line and the carry are both there', () {
      final context = conversationContextFor(
        entries: sunglassesThenChat(2),
        carry: '젠틀몬스터 선글라스 가격 비교 중',
      );
      final texts = [
        for (final h in context['history']! as List) (h as Map)['text'],
      ];
      expect(texts.any((t) => '$t'.contains('젠틀몬스터')), isTrue);
      expect(context['carry'], contains('젠틀몬스터'));
    });

    test('out of the window: the carry still carries the topic', () {
      final context = conversationContextFor(
        entries: sunglassesThenChat(8),
        carry: '젠틀몬스터 선글라스 가격 비교 중',
      );
      final texts = [
        for (final h in context['history']! as List) (h as Map)['text'],
      ];
      expect(texts.any((t) => '$t'.contains('젠틀몬스터')), isFalse);
      expect(context['carry'], contains('젠틀몬스터'));
    });
  });

  group('ConversationCarry (design.md §2.3)', () {
    final at = DateTime.utc(2026, 12, 27, 4);
    test('round trip, 200 characters, masked', () {
      final carry = ConversationCarry.of(
        '가' * 250 + ' 01012345678901',
        sourceEntryId: 'u1',
        updatedAt: at,
      );
      expect(carry!.text.runes.length, 200);
      final again = ConversationCarry.fromJson(
        jsonDecode(jsonEncode(carry.toJson())),
      );
      expect(again, isNotNull);
      expect(again!.text, carry.text);
      expect(again.sourceEntryId, 'u1');
      expect(again.updatedAt, at);
      expect(
        ConversationCarry.of('  ', sourceEntryId: 'u1', updatedAt: at),
        isNull,
      );
      expect(
        ConversationCarry.of(
          '카드 1234567890123456',
          sourceEntryId: 'u1',
          updatedAt: at,
        )!.text,
        isNot(contains('1234567890123456')),
      );
      expect(ConversationCarry.fromJson('broken'), isNull);
      expect(ConversationCarry.fromJson({'text': 'x'}), isNull);
    });

    test('AC-007: gone with its source sentence', () {
      final carry = ConversationCarry.of(
        '젠틀몬스터 선글라스',
        sourceEntryId: 'e-ask',
        updatedAt: at,
      );
      expect(carryToSend(carry, sunglassesConversation()), carry);
      expect(
        carryToSend(
          carry,
          sunglassesConversation().where((e) => e.id != 'e-ask').toList(),
        ),
        isNull,
      );
      expect(carryToSend(carry, const []), isNull);
      expect(carryToSend(null, sunglassesConversation()), isNull);
    });
  });

  group('the new intake answer fields (design.md §3.3)', () {
    test('parsed when present', () {
      final result = IntakeResult.fromJson({
        'draft': <String, Object?>{},
        'intent': 'task',
        'request': ' 젠틀몬스터 선글라스 최저가 세일 찾아 줘 ',
        'carry': '젠틀몬스터 선글라스 가격 비교 중',
        'memoryUsed': ['m1', 3, 'm2'],
        'memoryCandidate': {
          'kind': 'told',
          'category': 'places',
          'text': '집은 정자동',
        },
        'memoryRefused': 'sensitive',
        'placeSearchHold': true,
      });
      expect(result.request, '젠틀몬스터 선글라스 최저가 세일 찾아 줘');
      expect(result.carryServed, isTrue);
      expect(result.carry, '젠틀몬스터 선글라스 가격 비교 중');
      expect(result.memoryUsed, ['m1', 'm2']);
      expect(result.memoryCandidate!.kind, 'told');
      expect(result.memoryCandidate!.category, 'places');
      expect(result.memoryCandidate!.text, '집은 정자동');
      expect(result.memoryRefused, isTrue);
      expect(result.placeSearchHold, isTrue);
    });

    test('an older server: nothing, and the carry is not touched', () {
      final result = IntakeResult.fromJson({
        'draft': <String, Object?>{},
        'intent': 'task',
      });
      expect(result.request, isNull);
      expect(result.carryServed, isFalse);
      expect(result.carry, isNull);
      expect(result.memoryUsed, isEmpty);
      expect(result.memoryCandidate, isNull);
      expect(result.memoryRefused, isFalse);
      expect(result.placeSearchHold, isFalse);
    });

    test('a null carry clears; bad shapes read as absent', () {
      final result = IntakeResult.fromJson({
        'draft': <String, Object?>{},
        'request': '',
        'carry': null,
        'memoryUsed': 'm1',
        'memoryCandidate': {'kind': 'told'},
        'placeSearchHold': 'yes',
      });
      expect(result.request, isNull);
      expect(result.carryServed, isTrue);
      expect(result.carry, isNull);
      expect(result.memoryUsed, isEmpty);
      expect(result.memoryCandidate, isNull);
      expect(result.placeSearchHold, isFalse);
    });

    test(
      'placeSearchHold: no automatic place search, the confirm card opens',
      () {
        final result = IntakeResult.fromJson({
          'draft': {'targetName': '치과', 'goal': '예약'},
          'missing': ['phoneNumber'],
          'placeQuery': '치과',
          'placeQuerySource': 'llm',
          'placeSearchHold': true,
        });
        expect(placeSearchStartFor('치과 예약해 줘', result), isNull);
        final open = IntakeResult.fromJson({
          'draft': {'targetName': '치과', 'goal': '예약'},
          'missing': ['phoneNumber'],
          'placeQuery': '치과',
          'placeQuerySource': 'llm',
        });
        expect(placeSearchStartFor('치과 예약해 줘', open), isNotNull);
      },
    );
  });

  group('the run body (design.md §3.4)', () {
    test('request, the sentence and the context, in one object', () async {
      final body = RunCreateBody(
        text: '젠틀몬스터 선글라스 최저가 세일 찾아 줘',
        said: '최저가 세일로 찾아줘',
        context: conversationContextFor(
          entries: sunglassesConversation(),
          carry: '젠틀몬스터 선글라스 가격 비교 중',
        ),
        language: CallLanguage.ko,
      );
      await RunsRepository(api()).createBody(body);
      final sent = jsonDecode(requests.single.body) as Map;
      expect(sent['text'], '젠틀몬스터 선글라스 최저가 세일 찾아 줘');
      expect(sent['said'], '최저가 세일로 찾아줘');
      expect(sent['language'], 'ko');
      expect((sent['context'] as Map)['carry'], '젠틀몬스터 선글라스 가격 비교 중');
      expect(
        ((sent['context'] as Map)['history'] as List).map(
          (h) => (h as Map)['role'],
        ),
        ['user', 'run', 'assistant', 'lookup'],
      );
      expect(sent.containsKey('memory'), isFalse);
    });

    test('the sentence is cut to 500 characters', () {
      final body = RunCreateBody(
        text: '요청',
        said: '가' * 600,
        language: CallLanguage.ko,
      );
      expect((body.toJson()['said']! as String).runes.length, 500);
    });

    test('a resend after a refused token carries the very same bytes (same request)', () async {
      final body = RunCreateBody(
        text: '젠틀몬스터 선글라스 최저가 세일 찾아 줘',
        said: '최저가 세일로 찾아줘',
        context: conversationContextFor(entries: sunglassesConversation()),
        language: CallLanguage.ko,
      );
      await RunsRepository(api(tokens: _RotatingTokens(), refuseFirst: 1))
          .createBody(body);
      expect(requests, hasLength(2));
      expect(requests[1].body, requests[0].body);
    });
  });
}
