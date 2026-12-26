import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../auth/auth_token_provider.dart';

class ApiException implements Exception {
  const ApiException(this.code, this.message, {this.statusCode, this.body});

  final String code;
  final String message;
  final int? statusCode;

  /// SPEC-AGENT-001: the error body as the server sent it (409 `plan_changed` carries the current run).
  final Map<String, dynamic>? body;

  bool get isNetwork => code == 'network';

  /// The code of a token refresh that ended after another account logged in (SPEC-AUTH-001 design.md §9.4).
  static const loginChangedCode = 'login_changed';

  bool get isLoginChanged => code == loginChangedCode;

  /// SPEC-AUTH-001 REQ-023: a release build's texts name no address, token or code (design.md §9.5). On in a
  /// product (release) build; tests switch it.
  static bool releaseText = const bool.fromEnvironment('dart.vm.product');

  /// Korean, user-facing text for the error codes the server defines.
  String get userMessage => apiErrorText(code, message, release: releaseText);

  @override
  String toString() => 'ApiException($code, $statusCode): $message';
}

/// SPEC-AUTH-001 REQ-023 (design.md §9.5): the text for an error [code] the server sent with [message].
String apiErrorText(String code, String message, {required bool release}) =>
    release ? _releaseText(code, message) : _devText(code, message);

const _generalText = '문제가 생겼어요. 잠시 후 다시 시도해 주세요.';

/// Latin words our own Korean sentences use; any other Latin letter (a code, `API`) hides the sentence.
const _allowedLatin = ['AI'];

/// What a release build never shows from a server sentence: Latin letters, a dotted number address, a port,
/// a path, a phone number, and the words for the token or the server address.
final _notShown = RegExp(
  r'[A-Za-z]|\d+\.\d+\.\d+|:\d{2,5}|/|\+?\d[\d\s-]{6,}\d|서버\s*주소|토큰',
);

/// A server sentence a release build may show as it is: Korean, with nothing [_notShown] names.
bool _plainKorean(String text) {
  var rest = text;
  for (final word in _allowedLatin) {
    rest = rest.replaceAll(RegExp('\\b$word\\b'), '');
  }
  return RegExp(r'[가-힣]').hasMatch(text) && !_notShown.hasMatch(rest);
}

String _releaseText(String code, String message) => switch (code) {
  'network' => '잠시 연결이 안 돼요. 다시 시도해 주세요.',
  'unauthorized' => '다시 로그인해 주세요.',
  'daily_limit' => '오늘 쓸 수 있는 횟수를 다 썼어요. 내일 다시 해 주세요.',
  'service_busy' => '지금은 이용하는 분이 많아요. 잠시 뒤 다시 해 주세요.',
  'phone_verification_required' => '전화를 걸려면 휴대폰 번호를 먼저 확인해 주세요.',
  ApiException.loginChangedCode => '',
  _ => switch (_devText(code, message)) {
    final text when _plainKorean(text) => text,
    _ => _generalText,
  },
};

/// The development build's texts, unchanged (AC-023 d).
String _devText(String code, String message) => switch (code) {
  'network' => '서버에 연결할 수 없어요. 설정에서 서버 주소를 확인해 주세요.',
  'unauthorized' => 'API 토큰이 올바르지 않아요. 설정에서 확인해 주세요.',
  'too_many_active_calls' => '이미 진행 중인 통화가 있어요. 끝난 뒤 다시 시도해 주세요.',
  'daily_limit' => '오늘 걸 수 있는 통화 횟수를 모두 사용했어요.',
  'approval_closed' => '이미 처리되었거나 시간이 지난 요청이에요.',
  'invalid_state' => '지금 상태에서는 할 수 없는 작업이에요.',
  // SPEC-SRV-001 REQ-005: the same start already reached the server with another body.
  'idempotency_key_reused' => '같은 시작 요청이 이미 처리됐어요. 업무 탭에서 확인해 주세요',
  // SPEC-AGENT-001 design.md §4: the run errors the cards can meet.
  'plan_changed' => '계획이 바뀌었어요. 새 계획을 확인해 주세요',
  'confirm_closed' => '이미 처리되었거나 시간이 지난 확인이에요.',
  'button_required' => '돈이 걸린 단계는 버튼으로 확정해 주세요',
  // SPEC-AUTH-001 REQ-016 (design.md §9.5): the same line in both builds; the screens add [번호 확인하기].
  'phone_verification_required' => '전화를 걸려면 휴대폰 번호를 먼저 확인해 주세요.',
  'callback_not_verified' => '회신 번호는 확인한 휴대폰 번호만 쓸 수 있어요.',
  // SPEC-AUTH-001 N-2: the request belonged to a login that has since changed; the screens read the new
  // account again, so there is nothing to tell the person.
  ApiException.loginChangedCode => '',
  _ => message,
};

/// Where the live channel connects and the headers it sends (SPEC-AUTH-001 design.md §9.1): a login token goes
/// in the `Authorization` header (the server refuses `?token=` for it); the development token stays in the query.
class LiveTarget {
  const LiveTarget(this.uri, [this.headers = const {}]);

  final Uri uri;
  final Map<String, String> headers;
}

class ApiClient {
  /// [token] is the development server's shared token; [tokens], when given, replaces it (SPEC-AUTH-001 REQ-019).
  ApiClient({
    required String baseUrl,
    this.token = '',
    AuthTokenProvider? tokens,
    http.Client? client,
    this.timeout = defaultTimeout,
  }) : baseUri = Uri.parse(baseUrl),
       tokens = tokens ?? StaticTokenProvider(token),
       _client = client ?? http.Client();

  final Uri baseUri;
  final String token;
  final AuthTokenProvider tokens;
  final http.Client _client;

  /// Every request's limit unless a call names its own (SPEC-INTENT-001 REQ-012: only /v1/lookup does).
  static const defaultTimeout = Duration(seconds: 20);
  final Duration timeout;

  static Map<String, String> _headersFor(String? token) => {
    'Content-Type': 'application/json',
    if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
  };

  Uri _uri(String path) => baseUri.replace(path: '${baseUri.path}$path');

  Future<dynamic> get(String path) =>
      _send((headers) => _client.get(_uri(path), headers: headers));

  /// [headers] are added to the usual ones (SPEC-SRV-001: `Idempotency-Key`).
  ///
  /// SPEC-INTENT-001 REQ-012: [timeout] replaces the default for this request; [abortTrigger] ends it as
  /// `aborted` when it completes ([그만 찾기]). The request is aborted on the wire where the client supports it,
  /// and its answer is dropped either way.
  Future<dynamic> post(
    String path, [
    Object? body,
    Map<String, String> headers = const {},
  ]) => postWith(path, body, headers);

  Future<dynamic> postWith(
    String path,
    Object? body,
    Map<String, String> headers, {
    Duration? timeout,
    Future<void>? abortTrigger,
  }) {
    Map<String, String> all(Map<String, String> auth) =>
        headers.isEmpty ? auth : {...auth, ...headers};
    if (abortTrigger == null) {
      return _send(
        (auth) => _client.post(
          _uri(path),
          headers: all(auth),
          body: jsonEncode(body ?? const {}),
        ),
        timeout: timeout,
      );
    }
    return _send((auth) {
      final request =
          http.AbortableRequest('POST', _uri(path), abortTrigger: abortTrigger)
            ..headers.addAll(all(auth))
            ..body = jsonEncode(body ?? const {});
      final aborted = abortTrigger.then<http.Response>(
        (_) => throw http.RequestAbortedException(request.url),
      );
      return Future.any([
        _client.send(request).then(http.Response.fromStream),
        aborted,
      ]);
    }, timeout: timeout);
  }

  /// SPEC-AGENT-001 REQ-013: raw bytes (evidence images); errors read like any other request.
  Future<Uint8List> getBytes(String path) async {
    final response = await _exchange(
      (headers) => _client.get(_uri(path), headers: headers),
      timeout,
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.bodyBytes;
    }
    throw ApiException(
      'http_${response.statusCode}',
      '요청을 처리하지 못했어요.',
      statusCode: response.statusCode,
    );
  }

  Future<dynamic> delete(String path) =>
      _send((headers) => _client.delete(_uri(path), headers: headers));

  /// Browsers cannot set WebSocket headers, so the development token goes in the query on every platform.
  Uri webSocketUri(String path) {
    final scheme = baseUri.scheme == 'https' ? 'wss' : 'ws';
    return baseUri.replace(
      scheme: scheme,
      path: '${baseUri.path}$path',
      queryParameters: token.isEmpty ? null : {'token': token},
    );
  }

  /// The live channel's address for the next connection, with the token as it is now (design.md §9.1).
  Future<LiveTarget> liveTarget(String path) async {
    if (tokens is! SessionTokens) return LiveTarget(webSocketUri(path));
    final current = await tokens.token();
    final scheme = baseUri.scheme == 'https' ? 'wss' : 'ws';
    return LiveTarget(
      baseUri.replace(scheme: scheme, path: '${baseUri.path}$path'),
      {if (current != null) 'Authorization': 'Bearer $current'},
    );
  }

  /// One request; a 401 is sent once more only when the token has changed since (AC-019 a, b, d). A refused
  /// token that is still current is invalidated first, so a refresh that already finished is not repeated.
  Future<http.Response> _exchange(
    Future<http.Response> Function(Map<String, String> headers) request,
    Duration? timeout,
  ) async {
    final session = tokens is SessionTokens ? tokens as SessionTokens : null;
    final sent = await tokens.token();
    final owner = session?.accountId;
    var response = await _once(request, sent, timeout);
    if (response.statusCode != 401) return response;
    var next = await tokens.token();
    if (next == sent) {
      await tokens.invalidate();
      next = await tokens.token();
    }
    if (next == null || next == sent) return response;
    // Another account logged in meanwhile: this request was the old account's, so it is not sent again.
    if (session != null && session.accountId != owner) return response;
    response = await _once(request, next, timeout);
    return response;
  }

  Future<http.Response> _once(
    Future<http.Response> Function(Map<String, String> headers) request,
    String? token,
    Duration? timeout,
  ) async {
    final session = tokens is SessionTokens ? tokens as SessionTokens : null;
    try {
      final response = await request(_headersFor(token))
          .timeout(timeout ?? this.timeout);
      if (token != null) session?.reached(token);
      return response;
    } on TimeoutException {
      if (token != null) session?.unreached(token);
      throw const ApiException('network', 'Request timed out');
    } on http.RequestAbortedException {
      if (token != null) session?.unreached(token);
      throw const ApiException('aborted', 'Request aborted');
    } on http.ClientException catch (e) {
      if (token != null) session?.unreached(token);
      throw ApiException('network', e.message);
    }
  }

  Future<dynamic> _send(
    Future<http.Response> Function(Map<String, String> headers) request, {
    Duration? timeout,
  }) async => (await _sendWithResponse(request, timeout: timeout)).$1;

  /// SPEC-AUTH-001: the decoded body and the response it came in (the login reads the server's `Date`).
  Future<(dynamic, http.Response)> postWithResponse(
    String path, [
    Object? body,
  ]) => _sendWithResponse(
    (auth) => _client.post(
      _uri(path),
      headers: auth,
      body: jsonEncode(body ?? const {}),
    ),
  );

  Future<(dynamic, http.Response)> _sendWithResponse(
    Future<http.Response> Function(Map<String, String> headers) request, {
    Duration? timeout,
  }) async {
    final response = await _exchange(request, timeout);
    final ok = response.statusCode >= 200 && response.statusCode < 300;
    if (!ok) throw apiErrorOf(response);
    if (response.body.isEmpty) return (null, response);
    try {
      return (jsonDecode(utf8.decode(response.bodyBytes)), response);
    } on FormatException {
      // SPEC-AUTH-001: a page that is not the server's (a Wi-Fi login page) is "not reached".
      throw ApiException(
        'network',
        'The answer was not JSON',
        statusCode: response.statusCode,
      );
    }
  }

  void close() => _client.close();
}

/// The server's `{error, message}` body as an [ApiException].
ApiException apiErrorOf(http.Response response, [Object? decoded]) {
  Object? body = decoded;
  if (body == null && response.body.isNotEmpty) {
    try {
      body = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {}
  }
  final map = body is Map<String, dynamic> ? body : const <String, dynamic>{};
  return ApiException(
    map['error'] as String? ?? 'http_${response.statusCode}',
    map['message'] as String? ?? '요청을 처리하지 못했어요.',
    statusCode: response.statusCode,
    body: body is Map<String, dynamic> ? body : null,
  );
}
