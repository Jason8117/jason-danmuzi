// SPEC-INTG-002 AC-006: Gmail over a MockClient; no real Google, no token kept, attachments never fetched.
import 'dart:convert';

import 'package:callmate/features/connections/mail/fake_mail.dart';
import 'package:callmate/features/connections/mail/gmail_mail_adapter.dart';
import 'package:callmate/features/connections/mail/mail_port.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kolbi_core/kolbi_core.dart';

import 'support/fake_connections.dart';

String b64(String text) => base64Url.encode(utf8.encode(text));

Map<String, Object?> message(String id, {Map<String, Object?>? payload}) => {
  'id': id,
  'internalDate': '1765584000000',
  'payload':
      payload ??
      {
        'mimeType': 'multipart/mixed',
        'headers': [
          {'name': 'From', 'value': 'Hotel <a@hotel.example>'},
          {'name': 'Subject', 'value': '예약 확인 $id'},
        ],
        'parts': [
          {
            'mimeType': 'multipart/alternative',
            'parts': [
              {
                'mimeType': 'text/html',
                'body': {'data': b64('<p>체크인&nbsp;12/20</p>')},
              },
            ],
          },
          {
            'mimeType': 'application/pdf',
            'filename': 'voucher.pdf',
            'body': {'attachmentId': 'att-1', 'size': 1000},
          },
        ],
      },
};

void main() {
  late ScriptedGoogleAuth auth;
  late List<http.Request> requests;
  late List<GoogleCheck> checks;

  GmailMailAdapter adapter(
    Future<http.Response> Function(http.Request) answer,
  ) => GmailMailAdapter.forTest(
    auth: auth,
    client: MockClient((request) {
      requests.add(request);
      return answer(request);
    }),
    onCheck: checks.add,
  );

  setUp(() {
    auth = ScriptedGoogleAuth();
    requests = [];
    checks = [];
  });

  const query = MailQuery(keywords: ['호텔', '예약'], sinceDays: 30);

  http.Response json(Object body, [int status = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status);

  test('a: list then get format=full for at most 5 ids, gmail.readonly only, Bearer header', () async {
    final a = adapter((r) async {
      if (r.url.path.endsWith('/messages')) {
        return json({
          'messages': [
            for (var i = 0; i < 8; i++) {'id': 'm$i'},
          ],
        });
      }
      return json(message(r.url.pathSegments.last));
    });
    final found = await a.search(query);
    expect(found, hasLength(5));
    final list = requests.first.url;
    expect(list.host, 'gmail.googleapis.com');
    expect(list.queryParameters['maxResults'], '5');
    expect(list.queryParameters['includeSpamTrash'], 'false');
    expect(list.queryParameters['q'], gmailQ(query));
    expect(requests, hasLength(6));
    for (final r in requests.skip(1)) {
      expect(r.url.queryParameters['format'], 'full');
      expect(r.url.path, isNot(contains('attachments')));
    }
    expect(
      requests.every(
        (r) => r.headers['Authorization'] == 'Bearer fake-token-123',
      ),
      isTrue,
    );
    expect(auth.scopesAsked, isEmpty);
    expect(checks, [GoogleCheck.ok]);
  });

  test('b: From, Subject and date; HTML read as text; the attachment part is skipped', () async {
    final m = gmailMessageOf(message('x'))!;
    expect(m.from, 'Hotel <a@hotel.example>');
    expect(m.subject, '예약 확인 x');
    expect(
      m.received,
      DateTime.fromMillisecondsSinceEpoch(1765584000000, isUtc: true),
    );
    expect(m.body, '체크인 12/20');
    expect(m.body, isNot(contains('voucher')));
  });

  test('b: text/plain wins over html', () {
    final m = gmailMessageOf(
      message(
        'y',
        payload: {
          'headers': <Object>[],
          'parts': [
            {
              'mimeType': 'text/html',
              'body': {'data': b64('<b>HTML</b>')},
            },
            {
              'mimeType': 'text/plain',
              'body': {'data': b64('plain 본문')},
            },
          ],
        },
      ),
    )!;
    expect(m.body, 'plain 본문');
  });

  test('c: no keywords sends nothing', () async {
    final a = adapter((_) async => json({}));
    expect(
      await a.search(const MailQuery(keywords: [], sinceDays: 7)),
      isEmpty,
    );
    expect(requests, isEmpty);
  });

  for (final status in [401, 403]) {
    test('d: $status is a permission failure and records failed', () async {
      final a = adapter((_) async => json({}, status));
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
    });
  }

  // Nit 3: Google answers a usage limit with 403, too; only a permission 403 asks for a new sign-in.
  for (final reason in [
    'rateLimitExceeded',
    'userRateLimitExceeded',
    'quotaExceeded',
    'dailyLimitExceeded',
  ]) {
    test(
      'd: 403 $reason is a passing (server) failure; nothing recorded',
      () async {
        final a = adapter(
          (_) async => json({
            'error': {
              'code': 403,
              'errors': [
                {'domain': 'usageLimits', 'reason': reason},
              ],
            },
          }, 403),
        );
        await expectLater(
          a.search(query),
          throwsA(
            isA<MailFailure>().having(
              (f) => f.kind,
              'kind',
              MailFailureKind.server,
            ),
          ),
        );
        expect(checks, isEmpty);
      },
    );
  }

  test('d: 403 RATE_LIMIT_EXCEEDED in details is a passing failure', () async {
    final a = adapter(
      (_) async => json({
        'error': {
          'code': 403,
          'status': 'PERMISSION_DENIED',
          'details': [
            {'reason': 'RATE_LIMIT_EXCEEDED'},
          ],
        },
      }, 403),
    );
    await expectLater(
      a.search(query),
      throwsA(
        isA<MailFailure>().having(
          (f) => f.kind,
          'kind',
          MailFailureKind.server,
        ),
      ),
    );
    expect(checks, isEmpty);
  });

  test('d: 403 insufficientPermissions stays a permission failure', () async {
    final a = adapter(
      (_) async => json({
        'error': {
          'code': 403,
          'errors': [
            {'reason': 'insufficientPermissions'},
          ],
        },
      }, 403),
    );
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
  });

  test('d: 500 is a server failure; nothing recorded', () async {
    final a = adapter((_) async => json({}, 500));
    await expectLater(
      a.search(query),
      throwsA(
        isA<MailFailure>().having(
          (f) => f.kind,
          'kind',
          MailFailureKind.server,
        ),
      ),
    );
    expect(checks, isEmpty);
  });

  test('d: a thrown request is a network failure; nothing recorded', () async {
    final a = adapter((_) async => throw http.ClientException('offline'));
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
  });

  test('d: no silent token (permission gone) records failed', () async {
    auth.token = null;
    final a = adapter((_) async => json({}, 401));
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
  });

  test('d: offline sign-in is a network failure', () async {
    auth.offline = true;
    final a = adapter((_) async => json({}));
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
    expect(requests, isEmpty);
  });

  test('AC-023 c: the real constructor refuses to run in a test', () {
    expect(
      () => GmailMailAdapter(
        auth: ScriptedGoogleAuth(),
        client: MockClient((_) async => http.Response('{}', 200)),
        onCheck: (_) {},
      ),
      throwsStateError,
    );
  });

  test(
    'AC-023 a: the sample mailbox has 6+ mails with one instruction mail',
    () {
      final mails = fakeMailMessages(
        MailAccountKind.gmail,
        DateTime.utc(2026, 12, 13),
      );
      expect(mails.length, greaterThanOrEqualTo(6));
      expect(prepareMailBatch(mails), hasLength(5));
    },
  );
}
