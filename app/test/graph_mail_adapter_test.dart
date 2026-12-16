// SPEC-INTG-002 AC-007: Outlook mail over Graph with a MockClient; no real Microsoft, no token kept.
import 'dart:convert';

import 'package:callmate/features/connections/mail/graph_mail_adapter.dart';
import 'package:callmate/features/connections/mail/mail_port.dart';
import 'package:callmate/features/connections/microsoft_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kolbi_core/kolbi_core.dart';

import 'support/fake_connections.dart';

Map<String, Object?> graphMessage(
  String id, {
  String subject = '제주 호텔 예약 확인',
  String body = '체크인 12월 20일',
  String received = '2026-12-12T03:00:00Z',
  String contentType = 'text',
}) => {
  'id': id,
  'subject': subject,
  'receivedDateTime': received,
  'from': {
    'emailAddress': {'name': '호텔', 'address': 'stay@hotel.example'},
  },
  'body': {'contentType': contentType, 'content': body},
};

void main() {
  late ScriptedMicrosoftAuth auth;
  late List<http.Request> requests;
  late List<GoogleCheck> checks;
  final now = DateTime.utc(2026, 12, 13, 3);

  GraphMailAdapter adapter(
    Future<http.Response> Function(http.Request) answer,
  ) => GraphMailAdapter.forTest(
    auth: auth,
    client: MockClient((request) {
      requests.add(request);
      return answer(request);
    }),
    onCheck: checks.add,
    now: () => now,
  );

  setUp(() {
    auth = ScriptedMicrosoftAuth();
    requests = [];
    checks = [];
  });

  const query = MailQuery(keywords: ['제주', '호텔', '예약'], sinceDays: 30);

  http.Response json(Object body, [int status = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status);

  test(r'a: one $search request, $top=5, $select, Mail.Read only, Bearer and text-body headers', () async {
    final a = adapter(
      (r) async => json({
        'value': [
          graphMessage('m1'),
          graphMessage(
            'm2',
            received: '2026-10-01T00:00:00Z',
          ), // outside 30 days
          graphMessage('m3', contentType: 'html', body: '<p>조식&nbsp;포함</p>'),
        ],
      }),
    );
    final found = await a.search(query);
    expect(requests, hasLength(1));
    final r = requests.single;
    expect(r.method, 'GET');
    expect(r.url.host, 'graph.microsoft.com');
    expect(r.url.path, '/v1.0/me/messages');
    expect(r.url.queryParameters[r'$search'], '"제주 AND 호텔 AND 예약"');
    expect(r.url.queryParameters[r'$top'], '5');
    expect(
      r.url.queryParameters[r'$select'],
      'subject,from,receivedDateTime,body',
    );
    expect(r.url.queryParameters.containsKey(r'$filter'), isFalse);
    expect(r.headers['Authorization'], 'Bearer ms-fake-token-456');
    expect(r.headers['Prefer'], 'outlook.body-content-type="text"');
    expect(auth.silentScopes.single, [outlookMailScope]);
    expect(found.map((m) => m.id), ['m1', 'm3']);
    expect(found.first.account, MailAccountKind.outlook);
    expect(found.first.from, '호텔 <stay@hotel.example>');
    expect(found.last.body, isNot(contains('<p>')));
    expect(checks, [GoogleCheck.ok]);
    // No attachment endpoint, ever.
    expect(requests.any((q) => q.url.path.contains('attachments')), isFalse);
  });

  test(r'b: $search refused (400) → one date $filter request, device keyword filter, at most 5', () async {
    final a = adapter((r) async {
      if (r.url.queryParameters.containsKey(r'$search')) {
        return json({
          'error': {'code': 'BadRequest'},
        }, 400);
      }
      return json({
        'value': [
          for (var i = 0; i < 8; i++)
            graphMessage('f$i', subject: i.isEven ? '제주 호텔 예약 $i' : '광고 $i'),
        ],
      });
    });
    final found = await a.search(query);
    expect(requests, hasLength(2));
    final fallback = requests.last.url.queryParameters;
    expect(fallback[r'$filter'], 'receivedDateTime ge 2026-11-13T03:00:00Z');
    expect(fallback[r'$top'], '$graphFallbackTop');
    expect(fallback.containsKey(r'$search'), isFalse);
    expect(found.map((m) => m.id), ['f0', 'f2', 'f4', 'f6']);
    expect(checks, [GoogleCheck.ok]);
  });

  test('401/403 → permission failure and a failed check; no token → permission without a request', () async {
    final a = adapter((r) async => json({}, 401));
    await expectLater(
      a.search(query),
      throwsA(
        isA<MailFailure>().having(
          (f) => f.kind,
          'kind',
          MailFailureKind.permission,
        ),
      ),
    );
    expect(checks, [GoogleCheck.failed]);

    auth.token = null;
    requests.clear();
    checks.clear();
    await expectLater(a.search(query), throwsA(isA<MailFailure>()));
    expect(requests, isEmpty);
    expect(checks, [GoogleCheck.failed]);
  });

  test(
    'offline sign-in or a dropped request → network, nothing recorded',
    () async {
      auth.offline = true;
      final a = adapter((r) async => throw http.ClientException('down'));
      await expectLater(
        a.search(query),
        throwsA(
          isA<MailFailure>().having(
            (f) => f.kind,
            'kind',
            MailFailureKind.network,
          ),
        ),
      );
      auth.offline = false;
      await expectLater(
        a.search(query),
        throwsA(
          isA<MailFailure>().having(
            (f) => f.kind,
            'kind',
            MailFailureKind.network,
          ),
        ),
      );
      expect(checks, isEmpty);
    },
  );

  test('no keywords → no request', () async {
    final a = adapter((r) async => json({'value': []}));
    expect(
      await a.search(const MailQuery(keywords: [], sinceDays: 30)),
      isEmpty,
    );
    expect(requests, isEmpty);
  });
}
