import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  const ApiException(this.code, this.message, {this.statusCode, this.body});

  final String code;
  final String message;
  final int? statusCode;

  /// SPEC-AGENT-001: the error body as the server sent it (409 `plan_changed` carries the current run).
  final Map<String, dynamic>? body;

  bool get isNetwork => code == 'network';

  /// Korean, user-facing text for the error codes the server defines.
  String get userMessage => switch (code) {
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
    _ => message,
  };

  @override
  String toString() => 'ApiException($code, $statusCode): $message';
}

class ApiClient {
  ApiClient({
    required String baseUrl,
    required this.token,
    http.Client? client,
    this.timeout = defaultTimeout,
  }) : baseUri = Uri.parse(baseUrl),
       _client = client ?? http.Client();

  final Uri baseUri;
  final String token;
  final http.Client _client;

  /// Every request's limit unless a call names its own (SPEC-INTENT-001 REQ-012: only /v1/lookup does).
  static const defaultTimeout = Duration(seconds: 20);
  final Duration timeout;

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    if (token.isNotEmpty) 'Authorization': 'Bearer $token',
  };

  Uri _uri(String path) => baseUri.replace(path: '${baseUri.path}$path');

  Future<dynamic> get(String path) =>
      _send(() => _client.get(_uri(path), headers: _headers));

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
    final allHeaders = headers.isEmpty ? _headers : {..._headers, ...headers};
    if (abortTrigger == null) {
      return _send(
        () => _client.post(
          _uri(path),
          headers: allHeaders,
          body: jsonEncode(body ?? const {}),
        ),
        timeout: timeout,
      );
    }
    final request =
        http.AbortableRequest('POST', _uri(path), abortTrigger: abortTrigger)
          ..headers.addAll(allHeaders)
          ..body = jsonEncode(body ?? const {});
    final aborted = abortTrigger.then<http.Response>(
      (_) => throw http.RequestAbortedException(request.url),
    );
    return _send(
      () => Future.any([
        _client.send(request).then(http.Response.fromStream),
        aborted,
      ]),
      timeout: timeout,
    );
  }

  /// SPEC-AGENT-001 REQ-013: raw bytes (evidence images); errors read like any other request.
  Future<Uint8List> getBytes(String path) async {
    final http.Response response;
    try {
      response = await _client
          .get(_uri(path), headers: _headers)
          .timeout(timeout);
    } on TimeoutException {
      throw const ApiException('network', 'Request timed out');
    } on http.ClientException catch (e) {
      throw ApiException('network', e.message);
    }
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
      _send(() => _client.delete(_uri(path), headers: _headers));

  /// Browsers cannot set WebSocket headers, so the token goes in the query on every platform.
  Uri webSocketUri(String path) {
    final scheme = baseUri.scheme == 'https' ? 'wss' : 'ws';
    return baseUri.replace(
      scheme: scheme,
      path: '${baseUri.path}$path',
      queryParameters: token.isEmpty ? null : {'token': token},
    );
  }

  Future<dynamic> _send(
    Future<http.Response> Function() request, {
    Duration? timeout,
  }) async {
    final http.Response response;
    try {
      response = await request().timeout(timeout ?? this.timeout);
    } on TimeoutException {
      throw const ApiException('network', 'Request timed out');
    } on http.RequestAbortedException {
      throw const ApiException('aborted', 'Request aborted');
    } on http.ClientException catch (e) {
      throw ApiException('network', e.message);
    }

    final body = response.body.isEmpty
        ? null
        : jsonDecode(utf8.decode(response.bodyBytes));
    if (response.statusCode >= 200 && response.statusCode < 300) return body;

    final map = body is Map<String, dynamic> ? body : const <String, dynamic>{};
    throw ApiException(
      map['error'] as String? ?? 'http_${response.statusCode}',
      map['message'] as String? ?? '요청을 처리하지 못했어요.',
      statusCode: response.statusCode,
      body: body is Map<String, dynamic> ? body : null,
    );
  }

  void close() => _client.close();
}
