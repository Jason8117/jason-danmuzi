// SPEC-SRV-001 AC-005 (S12): the Idempotency-Key travels as a header, never in the body.
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

Map<String, dynamic> taskJson() => {
  'id': 't-1',
  'version': 1,
  'targetName': 'a',
  'phoneNumber': '+8221110000',
  'goal': 'g',
  'language': 'ko',
  'status': 'planning',
  'transcript': <Object>[],
  'approvals': <Object>[],
  'createdAt': '2026-12-01T05:00:00Z',
  'updatedAt': '2026-12-01T05:00:00Z',
};

void main() {
  late List<http.Request> requests;
  late http.Response Function(http.Request) answer;

  ApiClient client() => ApiClient(
    baseUrl: 'http://server.test',
    token: 't',
    client: MockClient((request) async {
      requests.add(request);
      return answer(request);
    }),
  );

  setUp(() {
    requests = [];
    answer = (_) => http.Response(jsonEncode(taskJson()), 201);
  });

  const base = NewCallRequest(
    targetName: 'a',
    phoneNumber: '+8221110000',
    goal: 'g',
    language: CallLanguage.ko,
    requesterName: 'd',
  );

  test(
    'a request with a key sends Idempotency-Key; the body has no key',
    () async {
      final repo = CallsRepository(client());
      final request = NewCallRequest(
        targetName: 'a',
        phoneNumber: '+8221110000',
        goal: 'g',
        language: CallLanguage.ko,
        requesterName: 'd',
        idempotencyKey: '3f1c2b9e-1d2a-4c3b-9e8f-0a1b2c3d4e5f',
      );
      await repo.create(request);
      expect(requests.single.url.path, '/v1/tasks');
      expect(
        requests.single.headers['Idempotency-Key'],
        '3f1c2b9e-1d2a-4c3b-9e8f-0a1b2c3d4e5f',
      );
      expect(requests.single.headers['Authorization'], 'Bearer t');
      expect(requests.single.body, isNot(contains('3f1c2b9e')));
    },
  );

  test('a request without a key sends no header', () async {
    await CallsRepository(client()).create(base);
    expect(
      requests.single.headers.keys.map((k) => k.toLowerCase()),
      isNot(contains('idempotency-key')),
    );
  });

  test('422 idempotency_key_reused has its own sentence', () async {
    answer = (_) => http.Response(
      jsonEncode({'error': 'idempotency_key_reused', 'message': 'x'}),
      422,
    );
    await expectLater(
      CallsRepository(client()).create(base),
      throwsA(
        isA<ApiException>().having(
          (e) => e.userMessage,
          'userMessage',
          '같은 시작 요청이 이미 처리됐어요. 업무 탭에서 확인해 주세요',
        ),
      ),
    );
  });

  test('place search sends judgeFirst only when asked', () async {
    answer = (_) => http.Response(
      jsonEncode({
        'source': 'kakao',
        'places': <Object>[],
        'firstRelevance': 'relevant',
      }),
      200,
    );
    final places = PlacesRepository(client());
    final judged = await places.search('치과', judgeFirst: true);
    expect(judged.firstRelevance, PlaceRelevance.relevant);
    expect(jsonDecode(requests.last.body), {'query': '치과', 'judgeFirst': true});
    await places.search('치과');
    expect(jsonDecode(requests.last.body), {'query': '치과'});
  });
}
