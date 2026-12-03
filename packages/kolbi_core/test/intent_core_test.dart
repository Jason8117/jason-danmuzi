// SPEC-INTENT-001 M3: intent fields, lookup models, the stored answer, the intake context and the exact
// commands (AC-001c, AC-002, AC-006a, AC-010a, AC-012b, AC-013, AC-024).
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

final at = DateTime.utc(2026, 12, 3, 5);

CallTask task(
  String id,
  String name,
  String status, {
  TargetKind? kind,
  DateTime? callAt,
}) => CallTask.fromJson({
  'id': id,
  'version': 1,
  'targetName': name,
  'phoneNumber': '+8221110000',
  'goal': 'g',
  'language': 'ko',
  'status': status,
  'transcript': <Object>[],
  'approvals': <Object>[],
  'createdAt': '2026-12-01T05:00:00Z',
  'updatedAt': '2026-12-01T05:00:00Z',
  if (kind != null) 'targetKind': kind.name,
  if (callAt != null) 'callAt': callAt.toIso8601String(),
});

void main() {
  group('IntakeResult intent fields (AC-002)', () {
    test('reads every field from a new server', () {
      final r = IntakeResult.fromJson({
        'draft': {'goal': 'g'},
        'intent': 'lookup',
        'intentConfidence': 0.82,
        'intentSource': 'llm',
        'clarify': {
          'question': '어느 동네에서 찾을까요?',
          'choices': ['a', 'b'],
        },
        'lookupQuery': '마곡역 라미네이트 치과',
        'candidateIndex': 1,
        'reminder': {
          'title': '분리수거',
          'schedule': {
            'freq': 'weekly',
            'time': '08:00',
            'weekdays': [1],
          },
        },
        'cardAction': {'kind': 'pick', 'index': 2},
        'taskId': 't1',
        'reply': '안녕하세요',
      });
      expect(r.hasIntent, isTrue);
      expect(r.intent, ChatIntent.lookup);
      expect(r.intentConfidence, 0.82);
      expect(r.intentSource, IntentSource.llm);
      expect(r.clarify!.question, '어느 동네에서 찾을까요?');
      expect(r.clarify!.choices, ['a', 'b']);
      expect(r.lookupQuery, '마곡역 라미네이트 치과');
      expect(r.candidateIndex, 1);
      expect(r.reminder!.title, '분리수거');
      expect(r.reminder!.schedule.weekdays, [1]);
      expect(r.cardAction!.kind, CardActionKind.pick);
      expect(r.cardAction!.index, 2);
      expect(r.taskId, 't1');
      expect(r.reply, '안녕하세요');
    });

    test(
      'an old server has no intent; unknown values read as the safe ones',
      () {
        final old = IntakeResult.fromJson({
          'draft': {'goal': 'g'},
        });
        expect(old.hasIntent, isFalse);
        final odd = IntakeResult.fromJson({
          'draft': {'goal': 'g'},
          'intent': 'shopping',
          'intentConfidence': '0.9',
          'intentSource': 'magic',
          'clarify': 'x',
          'reminder': {'title': 't', 'schedule': 'daily'},
          'cardAction': {'kind': 'dial'},
          'candidateIndex': -1,
        });
        expect(odd.hasIntent, isTrue);
        expect(odd.intent, ChatIntent.unclear);
        expect(odd.intentConfidence, 0);
        expect(odd.intentSource, IntentSource.heuristic);
        expect(odd.clarify, isNull);
        expect(odd.reminder, isNull);
        expect(odd.cardAction, isNull);
        expect(odd.candidateIndex, isNull);
      },
    );
  });

  group('LookupResult (AC-013)', () {
    test('reads a full answer and drops bad items one by one', () {
      final r = LookupResult.fromJson({
        'answer': '두 곳이에요',
        'candidates': [
          {
            'name': 'A치과',
            'address': '서울',
            'phone': '+82222223333',
            'sourceIds': ['s1'],
          },
          {'address': 'no name'},
          'x',
        ],
        'sources': [
          {'id': 's1', 'url': 'https://a.example/x', 'title': 'A'},
          {'id': 's2', 'url': 'http://b.example', 'title': 'B'},
        ],
        'notice': 'medical',
        'nextActions': [
          {'kind': 'call_ask', 'candidate': 0},
          {'kind': 'dial_now', 'candidate': 0},
        ],
        'noSource': false,
        'searched': true,
        'limitReached': false,
      });
      expect(r.answer, '두 곳이에요');
      expect(r.candidates.single.name, 'A치과');
      expect(r.candidates.single.phone, '+82222223333');
      expect(r.sources.single.url, 'https://a.example/x');
      expect(r.sources.single.domain, 'a.example');
      expect(r.notice, LookupNotice.medical);
      expect(r.nextActions.single.kind, LookupActionKind.callAsk);
      expect(r.limitReached, isFalse);
    });
  });

  group('stored lookup answer (AC-024)', () {
    LookupAnswer entry() => LookupAnswer(
      id: 'la1',
      createdAt: at,
      result: LookupResult.fromJson({
        'answer': '카드 1234-5678-9012-3456 로 결제하는 곳',
        'candidates': [
          {
            'name': 'A치과',
            'phone': '+82222223333',
            'sourceIds': ['s1'],
          },
        ],
        'sources': [
          {
            'id': 's1',
            'url':
                'https://a.example/x?utm_source=kolbi&id=7&utm_medium=web#top',
            'title': 'A',
          },
        ],
        'notice': 'legal',
        'nextActions': [
          {'kind': 'open_map', 'candidate': 0},
        ],
        'noSource': false,
      }).copyWith(question: '마곡역 치과 1234-5678-9012-3456'),
    );

    test('round-trips, masks card numbers and strips only utm_ values', () {
      final stored = sanitizeForStorage(entry()) as LookupAnswer;
      final json =
          jsonDecode(jsonEncode(stored.toJson())) as Map<String, Object?>;
      expect(json['kind'], 'lookupAnswer');
      final back = StoredChatEntry.fromJson(json)! as LookupAnswer;
      expect(back.result.answer, isNot(contains('9012')));
      expect(back.result.sources.single.url, 'https://a.example/x?id=7#top');
      expect(back.result.candidates.single.phone, '+82222223333');
      expect(back.result.notice, LookupNotice.legal);
      expect(back.result.nextActions.single.kind, LookupActionKind.openMap);
      expect(back, stored);
      expect(back.result.question, '마곡역 치과 ••••');
    });

    test('a broken lookup answer row is skipped', () {
      final json = entry().toJson();
      (json['payload'] as Map)['answer'] = 3;
      expect(StoredChatEntry.fromJson(json), isNull);
    });
  });

  group('intake context (AC-001c)', () {
    test('history holds only the bubbles, masked; candidates come from the last answer', () {
      final entries = <ChatEntry>[
        UserSaid(id: 'u1', createdAt: at, text: '첫 말', spoken: false),
        Summary(id: 's1', createdAt: at, kind: SummaryKind.values.last),
        ChatTaskStatus(id: 'ts', createdAt: at, taskId: 't', targetName: '엄마'),
        AssistantSaid(id: 'a1', createdAt: at, text: '도우미 말'),
        UserSaid(
          id: 'u2',
          createdAt: at,
          text: '카드 1234-5678-9012-3456',
          spoken: true,
        ),
        LookupAnswer(
          id: 'la',
          createdAt: at,
          result: LookupResult.fromJson({
            'answer': '답',
            'candidates': [
              {'name': 'A치과', 'phone': '+82222223333'},
              {'name': 'B치과'},
            ],
          }),
        ),
      ];
      final context = intakeContextFor(
        entries: entries,
        pendingCard: PendingCardKind.none,
        tasks: [
          task('t1', '엄마', 'scheduled', kind: TargetKind.person),
          task('t2', 'OO치과', 'in_progress'),
          task('t3', '끝난 곳', 'completed'),
        ],
      );
      final history = context['history']! as List;
      expect(history, [
        {'role': 'user', 'text': '첫 말'},
        {'role': 'assistant', 'text': '도우미 말'},
        {'role': 'user', 'text': '카드 ••••'},
      ]);
      expect((context['pending']! as Map)['card'], 'none');
      expect((context['pending']! as Map)['lookupCandidates'], ['A치과', 'B치과']);
      expect(jsonEncode(context), isNot(contains('2222')));
      final tasks = context['tasks']! as List;
      expect(tasks.map((t) => (t as Map)['id']), ['t1', 't2']);
      expect((tasks.first as Map)['kind'], 'person');
      expect((tasks.last as Map)['kind'], 'business');
    });

    test('at most six newest bubbles; no candidates once someone spoke after the answer', () {
      final entries = <ChatEntry>[
        LookupAnswer(
          id: 'la',
          createdAt: at,
          result: LookupResult.fromJson({
            'candidates': [
              {'name': 'A'},
            ],
          }),
        ),
        for (var i = 0; i < 8; i++)
          AssistantSaid(id: 'a$i', createdAt: at, text: 'm$i'),
      ];
      final context = intakeContextFor(
        entries: entries,
        pendingCard: PendingCardKind.countdown,
        placeNames: const ['X식당'],
      );
      expect((context['history']! as List).map((h) => (h as Map)['text']), [
        'm2',
        'm3',
        'm4',
        'm5',
        'm6',
        'm7',
      ]);
      expect(context['pending'], {
        'card': 'countdown',
        'placeNames': ['X식당'],
        'lookupCandidates': <String>[],
      });
      expect(context.containsKey('tasks'), isFalse);
    });
  });

  group('exact commands (AC-006a, AC-010a)', () {
    test(
      'cancel 9, call 2, hang up 3, after one end mark and one polite tail',
      () {
        for (final s in ['취소', '취소해 주세요.', '그만해', '됐어', '하지마요']) {
          expect(exactChatCommandFor(s), ExactCommand.cancel, reason: s);
        }
        for (final s in ['걸어', '지금 걸어', '지금 걸어 주세요!']) {
          expect(exactChatCommandFor(s), ExactCommand.call, reason: s);
        }
        for (final s in ['끊어', '통화 끊어', '전화 끊어요']) {
          expect(exactChatCommandFor(s), ExactCommand.hangUp, reason: s);
        }
        for (final s in [
          '응 걸어',
          '전화해',
          '이대로 해',
          '수정',
          '저장',
          '좋아',
          '두 번째 거',
          '확인했어요',
          '아 잠깐 그 집 말고',
          '취소하지 말고 걸어',
        ]) {
          expect(exactChatCommandFor(s), isNull, reason: s);
        }
      },
    );
  });

  group('ApiClient per-request timeout and abort (AC-012b)', () {
    test('defaults: 20 s for every request, 50 s for lookup', () {
      expect(ApiClient.defaultTimeout, const Duration(seconds: 20));
      expect(CallsRepository.lookupTimeout, const Duration(seconds: 50));
    });

    test(
      'a longer timeout outlives the default; the default fails as network',
      () async {
        final api = ApiClient(
          baseUrl: 'http://server.test',
          token: '',
          client: MockClient((request) async {
            await Future<void>.delayed(const Duration(milliseconds: 60));
            return http.Response('{"ok":true}', 200);
          }),
          timeout: const Duration(milliseconds: 20),
        );
        expect(
          await api.postWith(
            '/v1/lookup',
            {},
            const {},
            timeout: const Duration(milliseconds: 200),
          ),
          {'ok': true},
        );
        await expectLater(
          api.post('/v1/intake', {}),
          throwsA(isA<ApiException>().having((e) => e.code, 'code', 'network')),
        );
      },
    );

    test('an abort trigger ends the request as aborted', () async {
      final abort = Completer<void>();
      final api = ApiClient(
        baseUrl: 'http://server.test',
        token: '',
        client: MockClient((request) async {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          return http.Response('{}', 200);
        }),
      );
      final pending = api.postWith(
        '/v1/lookup',
        {},
        const {},
        abortTrigger: abort.future,
      );
      abort.complete();
      await expectLater(
        pending,
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'aborted')),
      );
    });

    test(
      'the repository sends query and kind to /v1/lookup with the 50 s timeout',
      () async {
        final requests = <http.Request>[];
        final repo = CallsRepository(
          ApiClient(
            baseUrl: 'http://server.test',
            token: '',
            client: MockClient((request) async {
              requests.add(request);
              return http.Response.bytes(
                utf8.encode(jsonEncode({'answer': '답'})),
                200,
              );
            }),
          ),
        );
        final result = await repo.lookup('마곡역 치과', LookupKind.lookup);
        expect(result.answer, '답');
        expect(requests.single.url.path, '/v1/lookup');
        expect(jsonDecode(requests.single.body), {
          'query': '마곡역 치과',
          'kind': 'lookup',
        });

        await repo.intake(
          '치과',
          CallLanguage.ko,
          context: {'history': <Object>[]},
        );
        expect(jsonDecode(requests.last.body), {
          'text': '치과',
          'language': 'ko',
          'history': <Object>[],
        });
      },
    );
  });

  group('sync audit 1 S1: person names', () {
    test('reads lookupQueryDropped; anything else is null', () {
      expect(
        IntakeResult.fromJson({
          'draft': {'goal': 'g'},
          'intent': 'lookup',
          'lookupQueryDropped': 'person_name',
        }).lookupQueryDropped,
        'person_name',
      );
      expect(
        IntakeResult.fromJson({
          'draft': {'goal': 'g'},
          'intent': 'lookup',
          'lookupQueryDropped': 3,
        }).lookupQueryDropped,
        isNull,
      );
    });

    test('personNamesFor lists the open person counterparties only', () {
      expect(
        personNamesFor([
          task('t1', '김민수', 'scheduled', kind: TargetKind.person),
          task('t2', 'OO치과', 'scheduled', kind: TargetKind.business),
          task('t3', '엄마', 'completed', kind: TargetKind.person),
        ]),
        ['김민수'],
      );
    });

    test('the repository sends personNames with the lookup only when there are some', () async {
      final requests = <http.Request>[];
      final repo = CallsRepository(
        ApiClient(
          baseUrl: 'http://server.test',
          token: '',
          client: MockClient((request) async {
            requests.add(request);
            return http.Response.bytes(
              utf8.encode(jsonEncode({'answer': '답'})),
              200,
            );
          }),
        ),
      );
      await repo.lookup('병원', LookupKind.lookup, personNames: const ['김민수']);
      expect(jsonDecode(requests.last.body), {
        'query': '병원',
        'kind': 'lookup',
        'personNames': ['김민수'],
      });
      await repo.lookup('병원', LookupKind.lookup);
      expect(jsonDecode(requests.last.body), {'query': '병원', 'kind': 'lookup'});
    });
  });
}
