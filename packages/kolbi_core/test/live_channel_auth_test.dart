// SPEC-AUTH-001 AC-019 e: the live channel with a login token, against a real loopback WebSocket server.
@TestOn('vm')
library;

import 'dart:async';
import 'dart:io';

import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

/// A loopback server that records each connection's Authorization header and query, and closes the first
/// [closeFirst] connections with 4401 and [reason].
class StreamServer {
  late HttpServer _server;
  final headers = <String?>[];
  final queries = <Map<String, String>>[];
  int closeFirst = 0;
  String reason = 'token_expired';

  /// The first connections answered with HTTP 401 instead of an upgrade.
  int rejectFirst = 0;

  Future<Uri> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((request) async {
      headers.add(request.headers.value('authorization'));
      queries.add(request.uri.queryParameters);
      if (headers.length <= rejectFirst) {
        request.response.statusCode = 401;
        await request.response.close();
        return;
      }
      final socket = await WebSocketTransformer.upgrade(request);
      if (headers.length <= closeFirst) {
        await socket.close(4401, reason);
      } else {
        socket.add('{"type":"snapshot","tasks":[]}');
      }
    });
    return Uri.parse('ws://127.0.0.1:${_server.port}/v1/stream');
  }

  Future<void> stop() => _server.close(force: true);
}

class CountingTokens implements SessionTokens {
  CountingTokens(this.values);

  final List<String> values;
  int index = 0;
  int invalidations = 0;
  Object? failWith;

  @override
  Future<String?> token() async {
    if (failWith != null) throw failWith!;
    return values[index];
  }

  @override
  Future<void> invalidate() async {
    invalidations++;
    if (index < values.length - 1) index++;
  }

  @override
  void reached(String token) {}

  @override
  void unreached(String token) {}

  @override
  String? get accountId => 'acct-a';
}

void main() {
  late StreamServer server;
  late Uri uri;

  setUp(() async {
    server = StreamServer();
    uri = await server.start();
  });
  tearDown(() => server.stop());

  ApiClient api(AuthTokenProvider tokens) =>
      ApiClient(baseUrl: 'http://127.0.0.1:${uri.port}', tokens: tokens);

  test('the login token goes in the header, never the address', () async {
    final channel = LiveChannel.withTarget(
      () => api(CountingTokens(['a1'])).liveTarget('/v1/stream'),
    );
    final first = channel.messages.first;
    channel.connect();
    await first.timeout(const Duration(seconds: 5));
    await channel.close();
    expect(server.headers, ['Bearer a1']);
    expect(server.queries.single, isEmpty);
  });

  test('4401 token_expired → a new token, reconnected at once, no disconnected status', () async {
    server.closeFirst = 1;
    final tokens = CountingTokens(['a1', 'a2']);
    final channel = LiveChannel.withTarget(
      () => api(tokens).liveTarget('/v1/stream'),
      invalidate: tokens.invalidate,
    );
    final statuses = <LiveStatus>[];
    channel.status.listen(statuses.add);
    final first = channel.messages.first;
    channel.connect();
    await first.timeout(
      const Duration(seconds: 2),
      onTimeout: () => fail('not reconnected at once'),
    );
    await channel.close();
    expect(server.headers, ['Bearer a1', 'Bearer a2']);
    expect(tokens.invalidations, 1);
    expect(statuses, isNot(contains(LiveStatus.disconnected)));
  });

  test('the login ended (refresh refused) → no more connections', () async {
    server.closeFirst = 1;
    server.reason = 'session_revoked';
    final tokens = CountingTokens(['a1', 'a2']);
    final channel = LiveChannel.withTarget(
      () => api(tokens).liveTarget('/v1/stream'),
      invalidate: () async {
        await tokens.invalidate();
        tokens.failWith = const ApiException(
          'session_revoked',
          'revoked',
          statusCode: 401,
        );
      },
    );
    final statuses = <LiveStatus>[];
    channel.status.listen(statuses.add);
    channel.connect();
    await Future<void>.delayed(const Duration(seconds: 2));
    await channel.close();
    expect(server.headers, ['Bearer a1']);
    expect(statuses.last, LiveStatus.disconnected);
  });

  test('the development token still travels in the query', () async {
    final channel = LiveChannel(
      ApiClient(
        baseUrl: 'http://127.0.0.1:${uri.port}',
        token: 'dev',
      ).webSocketUri('/v1/stream'),
    );
    final first = channel.messages.first;
    channel.connect();
    await first.timeout(const Duration(seconds: 5));
    await channel.close();
    expect(server.queries.single, {'token': 'dev'});
  });

  test('S1: an HTTP 401 on connect renews the token once, then connects with the new one', () async {
    server.rejectFirst = 1;
    final tokens = CountingTokens(['a1', 'a2']);
    final channel = LiveChannel.withTarget(
      () => api(tokens).liveTarget('/v1/stream'),
      invalidate: tokens.invalidate,
    );
    final first = channel.messages.first;
    channel.connect();
    await first.timeout(
      const Duration(seconds: 5),
      onTimeout: () => fail('not connected with the new token'),
    );
    await channel.close();
    expect(server.headers, ['Bearer a1', 'Bearer a2']);
    expect(tokens.invalidations, 1);
  });

  test(
    'S1: a server that keeps refusing is asked again only after a wait',
    () async {
      server.rejectFirst = 1000;
      final tokens = CountingTokens(['a1', 'a2', 'a3', 'a4', 'a5', 'a6']);
      final channel = LiveChannel.withTarget(
        () => api(tokens).liveTarget('/v1/stream'),
        invalidate: tokens.invalidate,
      );
      channel.connect();
      await Future<void>.delayed(const Duration(milliseconds: 3500));
      await channel.close();
      expect(server.headers.length, lessThanOrEqualTo(3));
      expect(tokens.invalidations, server.headers.length);
    },
  );

  test('N5: a server that keeps closing with 4401 is asked again only after a wait', () async {
    server.closeFirst = 1000;
    final tokens = CountingTokens(['a1', 'a2']);
    final channel = LiveChannel.withTarget(
      () => api(tokens).liveTarget('/v1/stream'),
      invalidate: tokens.invalidate,
    );
    channel.connect();
    await Future<void>.delayed(const Duration(milliseconds: 3500));
    await channel.close();
    expect(server.headers.length, lessThanOrEqualTo(5));
    expect(server.headers.length, greaterThanOrEqualTo(2));
  });
}
