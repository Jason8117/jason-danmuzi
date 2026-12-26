// SPEC-AUTH-001 AC-019, AC-020 a, AC-022 i/k/l/m: the app's login tokens, headless (design.md §9.1, §9.2, §9.4).
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

const base = 'http://server.test';

Map<String, dynamic> pair(
  String access,
  String refresh, {
  int minutes = 30,
}) => {
  'accessToken': access,
  'accessExpiresAt': DateTime.utc(2026, 12, 20, 9, minutes).toIso8601String(),
  'refreshToken': refresh,
};

http.Response json(Object body, int status) => http.Response(
  jsonEncode(body),
  status,
  headers: {
    'content-type': 'application/json',
    'date': 'Sun, 20 Dec 2026 09:00:00 GMT',
  },
);

http.Response error(String code, int status) =>
    json({'error': code, 'message': code}, status);

/// A scripted server: `/v1/auth/refresh` answers with [refresh], every other route with [route].
class Server {
  final requests = <http.Request>[];
  http.Response Function(http.Request) route = (_) => json({'ok': true}, 200);
  Future<http.Response> Function(http.Request) refresh = (_) async =>
      json(pair('a2', 'r2'), 200);

  int get refreshes =>
      requests.where((r) => r.url.path == '/v1/auth/refresh').length;
  List<http.Request> get calls =>
      requests.where((r) => r.url.path != '/v1/auth/refresh').toList();

  late final client = MockClient((request) async {
    requests.add(request);
    if (request.url.path == '/v1/auth/refresh') return refresh(request);
    return route(request);
  });
}

class Harness {
  Harness({StoredLogin? login, StoredLogin? previous}) {
    if (login != null)
      store.values[SessionTokenProvider.loginKey] = jsonEncode(login.toJson());
    if (previous != null)
      store.values[SessionTokenProvider.previousKey] = jsonEncode(
        previous.toJson(),
      );
  }

  final server = Server();
  final store = MemorySecretStore();
  final ended = <LoginEnd>[];
  var now = DateTime.utc(2026, 12, 20, 9);

  late final tokens = SessionTokenProvider(
    baseUri: Uri.parse(base),
    store: store,
    client: server.client,
    clock: () => now,
    onEnded: (end) async => ended.add(end),
  );

  late final api = ApiClient(
    baseUrl: base,
    tokens: tokens,
    client: server.client,
  );

  /// Logged in with access token `a1` in memory, as right after a login.
  Future<void> signIn() => tokens.begin(
    loginA,
    LoginPair(
      accessToken: 'a1',
      accessExpiresAt: now.add(const Duration(minutes: 30)),
      serverDate: now,
    ),
  );
}

const loginA = StoredLogin(
  accountId: 'acct-a',
  provider: 'kakao',
  refreshToken: 'r1',
);
const loginB = StoredLogin(
  accountId: 'acct-b',
  provider: 'google',
  refreshToken: 'rb',
);

String? bearer(http.Request r) => r.headers['Authorization'];

void main() {
  group('AC-019 a: one refresh, one resend', () {
    test(
      '401 → refresh once → the same request once with the new token',
      () async {
        final h = Harness();
        await h.signIn();
        var first = true;
        h.server.route = (r) {
          if (first) {
            first = false;
            return error('token_expired', 401);
          }
          return json({'ok': true}, 200);
        };
        expect(await h.api.get('/v1/tasks'), {'ok': true});
        expect(h.server.refreshes, 1);
        expect(h.server.calls.length, 2);
        expect(bearer(h.server.calls.last), 'Bearer a2');
      },
    );

    test('a second 401 is not sent again', () async {
      final h = Harness();
      await h.signIn();
      h.server.route = (_) => error('token_expired', 401);
      await expectLater(
        h.api.get('/v1/tasks'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 401)),
      );
      expect(h.server.refreshes, 1);
      expect(h.server.calls.length, 2);
    });
  });

  group('AC-019 b: concurrent 401s share one refresh', () {
    test('five at once → one refresh; a sixth 401 that lands after it → no refresh, resent with the new token', () async {
      final h = Harness(login: loginA);
      await h.tokens.load();
      // The first token: refresh happens once on the first call (nothing in memory yet).
      h.server.refresh = (_) async => json(pair('a1', 'r1b'), 200);
      await h.api.get('/v1/warm');
      final release = Completer<void>();
      final lateAnswer = Completer<void>();
      h.server.refresh = (_) async {
        await release.future;
        return json(pair('a2', 'r2'), 200);
      };
      final client = MockClient((request) async {
        h.server.requests.add(request);
        if (request.url.path == '/v1/auth/refresh')
          return h.server.refresh(request);
        if (request.url.path == '/v1/late' &&
            request.headers['Authorization'] == 'Bearer a1') {
          await lateAnswer.future;
          return error('token_expired', 401);
        }
        return request.headers['Authorization'] == 'Bearer a1'
            ? error('token_expired', 401)
            : json({'ok': true}, 200);
      });
      final api = ApiClient(baseUrl: base, tokens: h.tokens, client: client);
      final sixth = api.get('/v1/late');
      final five = [for (var i = 0; i < 5; i++) api.get('/v1/tasks/$i')];
      await Future<void>.delayed(const Duration(milliseconds: 10));
      release.complete();
      await Future.wait(five);
      expect(h.server.refreshes, 2, reason: 'one to start, one for the five');
      // The sixth was sent with the old token and is answered only now.
      lateAnswer.complete();
      expect(await sixth, {'ok': true});
      expect(h.server.refreshes, 2);
      expect(h.server.requests.last.headers['Authorization'], 'Bearer a2');
    });
  });

  group('AC-019 c: where the refresh token lives', () {
    test('only in the secret store, never in a URL', () async {
      final h = Harness(login: loginA);
      await h.tokens.load();
      await h.api.get('/v1/tasks');
      expect(
        jsonDecode(
          h.store.values[SessionTokenProvider.loginKey]!,
        )['refreshToken'],
        'r2',
      );
      for (final r in h.server.requests) {
        expect(r.url.toString(), isNot(contains('r1')));
        expect(r.url.toString(), isNot(contains('r2')));
        expect(r.url.toString(), isNot(contains('a2')));
      }
      final target = await h.api.liveTarget('/v1/stream');
      expect(target.uri.queryParameters, isEmpty);
      expect(target.headers['Authorization'], 'Bearer a2');
    });

    test('the new pair is stored before it is used', () async {
      final h = Harness(login: loginA);
      await h.tokens.load();
      String? storedWhenUsed;
      h.server.route = (r) {
        storedWhenUsed =
            jsonDecode(
                  h.store.values[SessionTokenProvider.loginKey]!,
                )['refreshToken']
                as String;
        return json({'ok': true}, 200);
      };
      await h.api.get('/v1/tasks');
      expect(storedWhenUsed, 'r2');
    });
  });

  group('AC-019 d: the static token is unchanged', () {
    test('header and live address as before; a 401 is not resent', () async {
      final requests = <http.Request>[];
      final api = ApiClient(
        baseUrl: base,
        token: 'dev',
        client: MockClient((r) async {
          requests.add(r);
          return error('unauthorized', 401);
        }),
      );
      await expectLater(api.get('/v1/tasks'), throwsA(isA<ApiException>()));
      expect(requests.length, 1);
      expect(requests.single.headers['Authorization'], 'Bearer dev');
      expect(
        api.webSocketUri('/v1/stream').toString(),
        'ws://server.test/v1/stream?token=dev',
      );
      final target = await api.liveTarget('/v1/stream');
      expect(target.uri.toString(), 'ws://server.test/v1/stream?token=dev');
      expect(target.headers, isEmpty);
    });
  });

  group('AC-019 f: a new pair is used at once', () {
    test('the resend does not reach the server → GET /v1/account once with the new token', () async {
      final h = Harness(login: loginA);
      await h.tokens.load();
      h.server.route = (r) {
        if (r.url.path == '/v1/account') return json({'id': 'acct-a'}, 200);
        throw http.ClientException('offline');
      };
      await expectLater(
        h.api.get('/v1/tasks'),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'network')),
      );
      await h.tokens.whenIdle();
      final accounts = h.server.calls
          .where((r) => r.url.path == '/v1/account')
          .toList();
      expect(accounts.length, 1);
      expect(bearer(accounts.single), 'Bearer a2');
    });

    test('that check fails too → nothing more, still logged in', () async {
      final h = Harness(login: loginA);
      await h.tokens.load();
      h.server.route = (r) => throw http.ClientException('offline');
      await expectLater(h.api.get('/v1/tasks'), throwsA(isA<ApiException>()));
      await h.tokens.whenIdle();
      expect(
        h.server.calls.where((r) => r.url.path == '/v1/account').length,
        1,
      );
      expect(h.tokens.login, isNotNull);
      expect(h.ended, isEmpty);
    });

    test('the request succeeds with the new token → no extra call', () async {
      final h = Harness(login: loginA);
      await h.tokens.load();
      await h.api.get('/v1/tasks');
      await h.tokens.whenIdle();
      expect(h.server.calls.map((r) => r.url.path), ['/v1/tasks']);
    });
  });

  group('AC-020 a: a failed refresh keeps the login', () {
    for (final (name, answer) in [
      ('offline', () async => throw http.ClientException('offline')),
      ('500', () async => error('internal', 500)),
    ]) {
      test(name, () async {
        final h = Harness(login: loginA);
        await h.tokens.load();
        h.server.refresh = (_) => answer();
        await expectLater(
          h.api.get('/v1/tasks'),
          throwsA(isA<ApiException>().having((e) => e.code, 'code', 'network')),
        );
        expect(h.tokens.login, loginA);
        expect(
          jsonDecode(
            h.store.values[SessionTokenProvider.loginKey]!,
          )['refreshToken'],
          'r1',
        );
        expect(h.ended, isEmpty);
      });
    }
  });

  group('AC-019 g: the old refresh token on the next login', () {
    test('session_expired keeps the old token apart; the next login sends it and removes it on success', () async {
      final h = Harness(login: loginA);
      await h.tokens.load();
      h.server.refresh = (_) async => error('session_expired', 401);
      await expectLater(h.api.get('/v1/tasks'), throwsA(isA<ApiException>()));
      expect(h.ended.single.kind, LoginEndKind.expired);
      expect(h.tokens.login, isNull);
      expect(h.store.values[SessionTokenProvider.loginKey], isNull);
      expect(h.tokens.previousRefreshToken, 'r1');

      h.server.route = (r) => json({
        ...pair('a9', 'r9'),
        'account': {
          'id': 'acct-a',
          'provider': 'kakao',
          'phoneVerification': false,
          'consent': {'termsVersion': 't', 'privacyVersion': 'p'},
        },
        'next': ['name'],
      }, 200);
      final auth = AuthClient(
        baseUri: Uri.parse(base),
        tokens: h.tokens,
        client: h.server.client,
      );
      await auth.login(provider: 'kakao', challengeId: 'c', idToken: 'id');
      final sent = jsonDecode(h.server.calls.last.body) as Map<String, dynamic>;
      expect(sent['previousRefreshToken'], 'r1');
      expect(h.tokens.previousRefreshToken, isNull);
      expect(h.store.values[SessionTokenProvider.previousKey], isNull);
      expect(h.tokens.login?.refreshToken, 'r9');
    });

    test('a failed login keeps the old token', () async {
      final h = Harness(previous: loginA);
      await h.tokens.load();
      h.server.route = (_) => error('invalid_login', 401);
      final auth = AuthClient(
        baseUri: Uri.parse(base),
        tokens: h.tokens,
        client: h.server.client,
      );
      await expectLater(
        auth.login(provider: 'kakao', challengeId: 'c', idToken: 'id'),
        throwsA(isA<ApiException>()),
      );
      expect(h.tokens.previousRefreshToken, 'r1');
    });

    test('after a logout the next login sends no old token', () async {
      final h = Harness(login: loginA);
      await h.tokens.load();
      h.server.route = (r) => r.url.path == '/v1/auth/logout'
          ? http.Response('', 204)
          : json({
              ...pair('a9', 'r9'),
              'account': {
                'id': 'acct-a',
                'provider': 'kakao',
                'phoneVerification': false,
                'consent': {'termsVersion': 't', 'privacyVersion': 'p'},
              },
              'next': <String>[],
            }, 200);
      await h.tokens.logout();
      expect(h.store.values, isEmpty);
      final auth = AuthClient(
        baseUri: Uri.parse(base),
        tokens: h.tokens,
        client: h.server.client,
      );
      await auth.login(provider: 'kakao', challengeId: 'c', idToken: 'id');
      expect(
        (jsonDecode(h.server.calls.last.body) as Map).containsKey(
          'previousRefreshToken',
        ),
        isFalse,
      );
    });

    test('a start on the login screen refreshes once with the old token; a withdrawn account is wiped', () async {
      final h = Harness(previous: loginA);
      await h.tokens.load();
      h.server.refresh = (_) async => error('account_withdrawn', 401);
      await h.tokens.checkPrevious();
      expect(h.server.refreshes, 1);
      expect(h.ended.single.kind, LoginEndKind.withdrawn);
      expect(h.ended.single.accountId, 'acct-a');
      expect(h.tokens.previousRefreshToken, isNull);
    });
  });

  group('AC-022: account_withdrawn wipes the account the token belongs to', () {
    test('i: a refresh answers account_withdrawn → that account ends, its tokens go after the wipe', () async {
      final h = Harness(login: loginA);
      await h.tokens.load();
      h.server.refresh = (_) async => error('account_withdrawn', 401);
      String? tokenDuringWipe;
      final tokens = SessionTokenProvider(
        baseUri: Uri.parse(base),
        store: h.store,
        client: h.server.client,
        clock: () => h.now,
        onEnded: (end) async {
          h.ended.add(end);
          tokenDuringWipe = h.store.values[SessionTokenProvider.loginKey];
        },
      );
      await tokens.load();
      await expectLater(
        ApiClient(
          baseUrl: base,
          tokens: tokens,
          client: h.server.client,
        ).get('/v1/tasks'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'account_withdrawn',
          ),
        ),
      );
      expect(h.ended.single.accountId, 'acct-a');
      expect(tokenDuringWipe, isNotNull, reason: 'data first, tokens last (m)');
      expect(h.store.values[SessionTokenProvider.loginKey], isNull);
      expect(tokens.login, isNull);
    });

    test('l: a late answer for A after B logged in → only A ends; B stays logged in', () async {
      final h = Harness(login: loginA);
      await h.tokens.load();
      final release = Completer<void>();
      h.server.refresh = (_) async {
        await release.future;
        return error('account_withdrawn', 401);
      };
      final pending = h.api.get('/v1/tasks');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      // B logs in on this phone meanwhile.
      await h.tokens.begin(
        loginB,
        LoginPair(
          accessToken: 'ab',
          accessExpiresAt: DateTime.utc(2026, 12, 20, 9, 30),
          serverDate: h.now,
        ),
      );
      release.complete();
      await expectLater(pending, throwsA(isA<ApiException>()));
      expect(h.ended.map((e) => (e.kind, e.accountId)), [
        (LoginEndKind.withdrawn, 'acct-a'),
      ]);
      expect(h.tokens.login, loginB);
      expect(
        jsonDecode(h.store.values[SessionTokenProvider.loginKey]!)['accountId'],
        'acct-b',
      );
    });

    test('l: B logs in with previousLogin "withdrawn" → A (the old token\'s account) is wiped, not B', () async {
      final h = Harness(previous: loginA);
      await h.tokens.load();
      h.server.route = (r) => json({
        ...pair('ab', 'rb2'),
        'account': {
          'id': 'acct-b',
          'provider': 'google',
          'phoneVerification': false,
          'consent': {'termsVersion': 't', 'privacyVersion': 'p'},
        },
        'next': <String>[],
        'previousLogin': 'withdrawn',
      }, 200);
      final auth = AuthClient(
        baseUri: Uri.parse(base),
        tokens: h.tokens,
        client: h.server.client,
      );
      final result = await auth.login(
        provider: 'google',
        challengeId: 'c',
        idToken: 'id',
      );
      expect(result.account.id, 'acct-b');
      expect(h.ended.map((e) => (e.kind, e.accountId)), [
        (LoginEndKind.withdrawn, 'acct-a'),
      ]);
      expect(h.tokens.login?.accountId, 'acct-b');
    });

    test('l: a token with no account ID wipes nothing', () async {
      final h = Harness();
      h.store.values[SessionTokenProvider.loginKey] = jsonEncode({
        'refreshToken': 'r1',
        'provider': 'kakao',
      });
      await h.tokens.load();
      h.server.refresh = (_) async => error('account_withdrawn', 401);
      await expectLater(h.api.get('/v1/tasks'), throwsA(isA<ApiException>()));
      expect(h.ended.where((e) => e.accountId != null), isEmpty);
      expect(h.ended.single.kind, LoginEndKind.withdrawn);
    });

    test('m: the app stops during the wipe → the next start asks again and finishes', () async {
      final h = Harness(login: loginA);
      final crashing = SessionTokenProvider(
        baseUri: Uri.parse(base),
        store: h.store,
        client: h.server.client,
        clock: () => h.now,
        onEnded: (_) async => throw StateError('app stopped'),
      );
      await crashing.load();
      h.server.refresh = (_) async => error('account_withdrawn', 401);
      await expectLater(crashing.token(), throwsA(anything));
      expect(
        h.store.values[SessionTokenProvider.loginKey],
        isNotNull,
        reason: 'kept for the next start',
      );
      await h.tokens.load();
      await expectLater(h.tokens.token(), throwsA(isA<ApiException>()));
      expect(h.ended.single.accountId, 'acct-a');
      expect(h.store.values[SessionTokenProvider.loginKey], isNull);
    });
  });

  group('PR④: the phone number routes', () {
    test('start sends the number and reads when the code stops; verify reads the masked number', () async {
      final h = Harness(login: loginA);
      await h.tokens.load();
      h.server.route = (r) => switch (r.url.path) {
        '/v1/account/phone/start' => json({
          'expiresAt': '2026-12-26T00:03:00.000Z',
        }, 200),
        _ => json({
          'id': 'acct-a',
          'provider': 'kakao',
          'phoneVerification': true,
          'phone': '010-****-5678',
          'next': ['name'],
        }, 200),
      };
      final auth = AuthClient(
        baseUri: Uri.parse(base),
        tokens: h.tokens,
        client: h.server.client,
      );
      expect(
        await auth.startPhone('010-1234-5678'),
        DateTime.utc(2026, 12, 26, 0, 3),
      );
      final start = h.server.calls.last;
      expect(start.url.path, '/v1/account/phone/start');
      expect(jsonDecode(start.body), {'phoneNumber': '010-1234-5678'});
      final result = await auth.verifyPhone('123456');
      expect(jsonDecode(h.server.calls.last.body), {'code': '123456'});
      expect(result.account.phone, '010-****-5678');
      expect(result.account.phoneVerification, isTrue);
      expect(result.next, ['name']);
    });

    test('an account without a number has none', () {
      expect(
        AccountView.fromJson({
          'id': 'a',
          'provider': 'kakao',
          'phoneVerification': true,
        }).phone,
        isNull,
      );
    });
  });

  group('the secret store', () {
    test(
      'a store that cannot be read → no login, nothing kept (backup restore)',
      () async {
        final h = Harness(login: loginA);
        h.store.failReads = true;
        await h.tokens.load();
        expect(h.tokens.login, isNull);
        expect(h.store.values, isEmpty);
      },
    );

    test('the access token is never stored', () async {
      final h = Harness(login: loginA);
      await h.tokens.load();
      await h.api.get('/v1/tasks');
      expect(h.store.values.values.join(), isNot(contains('a2')));
    });
  });

  group('PR③a review', () {
    test(
      'S1: the login pair counts from the server\'s Date, not the phone clock',
      () async {
        final h = Harness();
        h.now = DateTime.utc(
          2026,
          12,
          20,
          11,
        ); // the phone clock is two hours ahead
        h.server.route = (r) => r.url.path == '/v1/auth/login'
            ? json({
                ...pair('a1', 'r1'),
                'account': {'id': 'acct-a', 'provider': 'kakao'},
                'next': <String>[],
              }, 200)
            : json({'ok': true}, 200);
        final auth = AuthClient(
          baseUri: Uri.parse(base),
          tokens: h.tokens,
          client: h.server.client,
        );
        await auth.login(provider: 'kakao', challengeId: 'c1', idToken: 'x');
        expect(await h.tokens.token(), 'a1');
        expect(h.server.refreshes, 0);
      },
    );

    test(
      'S2: a 200 that is not JSON (a Wi-Fi login page) is a network failure',
      () async {
        final h = Harness();
        await h.signIn();
        h.server.route = (_) => http.Response('<html>login</html>', 200);
        await expectLater(
          h.api.get('/v1/tasks'),
          throwsA(isA<ApiException>().having((e) => e.code, 'code', 'network')),
        );
      },
    );

    test('S2: a refresh answered with a page is a network failure; the login stays', () async {
      final h = Harness(login: loginA);
      await h.tokens.load();
      h.server.refresh = (_) async => http.Response('<html>login</html>', 200);
      await expectLater(
        h.tokens.token(),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'network')),
      );
      expect(h.tokens.login, loginA);
    });

    test(
      'S3: an unreachable server is told apart from one that says "static"',
      () async {
        final h = Harness();
        final auth = AuthClient(
          baseUri: Uri.parse(base),
          tokens: h.tokens,
          client: MockClient(
            (r) async => throw http.ClientException('offline'),
          ),
        );
        expect((await auth.config()).reachable, isFalse);
        final answered = AuthClient(
          baseUri: Uri.parse(base),
          tokens: h.tokens,
          client: MockClient((r) async => json({'mode': 'static'}, 200)),
        );
        final config = await answered.config();
        expect(config.reachable, isTrue);
        expect(config.accounts, isFalse);
      },
    );

    test(
      'N8: a 401 is not sent again when the next token is another account\'s',
      () async {
        final tokens = _SwitchingTokens();
        final server = Server();
        server.route = (r) => bearer(r) == 'Bearer a1'
            ? error('token_expired', 401)
            : json({'ok': true}, 200);
        final api = ApiClient(
          baseUrl: base,
          tokens: tokens,
          client: server.client,
        );
        await expectLater(
          api.get('/v1/tasks'),
          throwsA(
            isA<ApiException>().having((e) => e.statusCode, 'status', 401),
          ),
        );
        expect(server.calls.map(bearer), ['Bearer a1']);
      },
    );

    test('N8: a refresh that ends after another account logged in is not resent with that account\'s token', () async {
      final h = Harness();
      await h.signIn();
      final hold = Completer<void>();
      h.server.refresh = (_) async {
        await hold.future;
        return json(pair('a2', 'r2'), 200);
      };
      h.server.route = (r) => bearer(r) == 'Bearer a1'
          ? error('token_expired', 401)
          : json({'ok': true}, 200);
      final request = h.api.get('/v1/tasks');
      await pumpEventQueue();
      await h.tokens.begin(
        loginB,
        LoginPair(
          accessToken: 'b1',
          accessExpiresAt: h.now.add(const Duration(minutes: 30)),
          serverDate: h.now,
        ),
      );
      hold.complete();
      await expectLater(request, throwsA(isA<ApiException>()));
      expect(h.server.calls.map(bearer), isNot(contains('Bearer b1')));
      expect(h.tokens.login, loginB);
    });
  });

  group('PR③a second review', () {
    test('N-2: a request ended by another login has no text to show', () {
      const changed = ApiException(ApiException.loginChangedCode, 'changed');
      expect(changed.userMessage, isEmpty);
      expect(const ApiException('network', 'x').userMessage, isNotEmpty);
    });
  });
}

/// A's token, then (after the refusal) B's: another account logged in between the two.
class _SwitchingTokens implements SessionTokens {
  var _switched = false;

  @override
  Future<String?> token() async => _switched ? 'b1' : 'a1';

  @override
  Future<void> invalidate() async => _switched = true;

  @override
  String? get accountId => _switched ? 'acct-b' : 'acct-a';

  @override
  void reached(String token) {}

  @override
  void unreached(String token) {}
}
