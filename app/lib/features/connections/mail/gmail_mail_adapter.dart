import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:kolbi_core/kolbi_core.dart';

import '../calendar/calendar_port.dart';
import 'mail_port.dart';

const _api = 'https://gmail.googleapis.com/gmail/v1/users/me';

/// Google's usage-limit reasons (a 403 that is not a permission problem), compared without case or `_`.
const _usageLimitReasons = {
  'ratelimitexceeded',
  'userratelimitexceeded',
  'quotaexceeded',
  'dailylimitexceeded',
  'concurrentlimitexceeded',
  'resourceexhausted',
};

/// Whether a Gmail error body is a usage limit (`error.errors[].reason`, `error.details[].reason` or
/// `error.status`), which passes by itself, rather than a missing permission.
bool gmailUsageLimited(String body) {
  Object? json;
  try {
    json = jsonDecode(body);
  } catch (_) {
    return false;
  }
  if (json is! Map || json['error'] is! Map) return false;
  final error = json['error'] as Map;
  bool limited(Object? reason) =>
      reason is String &&
      _usageLimitReasons.contains(reason.replaceAll('_', '').toLowerCase());
  if (limited(error['status'])) return true;
  for (final key in ['errors', 'details']) {
    final list = error[key];
    if (list is! List) continue;
    for (final e in list) {
      if (e is Map && limited(e['reason'])) return true;
    }
  }
  return false;
}

/// One Gmail request waits at most this long (the same budget as the calendar, SPEC-INTG-001 REQ-015).
const gmailRequestLimit = Duration(seconds: 10);

// @MX:WARN: [AUTO] Holds a Google access token in a local variable for one search; never stored, logged or sent
// anywhere but the Authorization header to gmail.googleapis.com (REQ-002).
// @MX:REASON: the token reads the whole mailbox; a print or a stored copy would leak far more than the 5 messages.
// @MX:SPEC: SPEC-INTG-002 REQ-006
/// Gmail over `http` (design.md §3.2): `messages.list` with the clamped query, then `messages.get?format=full` for
/// at most 5 ids. Only `From`, `Subject` and the date are read; attachment parts are never fetched.
/// [onCheck] records ok, or failed for a permission problem (the Gmail row then reads "다시 연결해 주세요").
class GmailMailAdapter implements MailPort {
  GmailMailAdapter({
    required this._auth,
    required this._client,
    required this._onCheck,
  }) {
    forbidRealAdapterInTests('GmailMailAdapter');
  }

  /// For tests with a fake HTTP client and a fake sign-in only (never a real token).
  GmailMailAdapter.forTest({
    required this._auth,
    required this._client,
    void Function(GoogleCheck)? onCheck,
  }) : _onCheck = onCheck ?? ((_) {});

  final GoogleAuth _auth;
  final http.Client _client;
  final void Function(GoogleCheck) _onCheck;

  @override
  MailAccountKind get kind => MailAccountKind.gmail;

  Future<String> _token() async {
    String? token;
    try {
      token = await _auth.silentToken(const [gmailReadonlyScope]);
    } on GoogleNetworkException {
      throw const MailFailure(MailFailureKind.network);
    }
    if (token != null) return token;
    try {
      await _client.get(Uri.parse('$_api/profile')).timeout(gmailRequestLimit);
    } catch (_) {
      throw const MailFailure(MailFailureKind.network);
    }
    _onCheck(GoogleCheck.failed);
    throw const MailFailure(MailFailureKind.permission);
  }

  Future<Map<String, Object?>> _get(Uri uri, String token) async {
    http.Response response;
    try {
      response = await _client
          .get(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(gmailRequestLimit);
    } catch (_) {
      throw const MailFailure(MailFailureKind.network);
    }
    if (response.statusCode == 403 && gmailUsageLimited(response.body)) {
      // A usage limit passes; the permission is still there, so the row keeps its state.
      throw const MailFailure(MailFailureKind.server);
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      _onCheck(GoogleCheck.failed);
      throw const MailFailure(MailFailureKind.permission);
    }
    if (response.statusCode >= 300) {
      throw const MailFailure(MailFailureKind.server);
    }
    try {
      return (jsonDecode(response.body) as Map).cast<String, Object?>();
    } catch (_) {
      throw const MailFailure(MailFailureKind.server);
    }
  }

  /// REQ-014-style silent check when the Gmail detail opens: records ok or failed; offline records nothing.
  Future<void> check() async {
    try {
      final token = await _token();
      await _get(Uri.parse('$_api/profile'), token);
      _onCheck(GoogleCheck.ok);
    } on MailFailure {
      // Already recorded (or deliberately not, when offline).
    }
  }

  @override
  Future<List<MailMessage>> search(MailQuery query) async {
    if (query.keywords.isEmpty) return const [];
    final token = await _token();
    final list = await _get(
      Uri.parse('$_api/messages').replace(
        queryParameters: {
          'q': gmailQ(query),
          'maxResults': '$mailBatchSize',
          'includeSpamTrash': 'false',
        },
      ),
      token,
    );
    final ids = [
      for (final m in (list['messages'] as List?) ?? const [])
        if (m is Map && m['id'] is String) m['id'] as String,
    ].take(mailBatchSize);
    final found = <MailMessage>[];
    for (final id in ids) {
      final json = await _get(
        Uri.parse('$_api/messages/${Uri.encodeComponent(id)}')
            .replace(queryParameters: {'format': 'full'}),
        token,
      );
      if (gmailMessageOf(json) case final message?) found.add(message);
    }
    _onCheck(GoogleCheck.ok);
    return found;
  }
}

String _decode(String data) {
  try {
    return utf8.decode(
      base64Url.decode(
        base64Url.normalize(
          data.split('').where((c) => c.trim().isNotEmpty).join(),
        ),
      ),
      allowMalformed: true,
    );
  } catch (_) {
    return '';
  }
}

/// The first inline part of [mime] in the tree, never an attachment (a file name or an `attachmentId`).
String? _partText(Map<Object?, Object?> part, String mime) {
  final filename = part['filename'];
  if (filename is String && filename.isNotEmpty) return null;
  final body = part['body'];
  if (part['mimeType'] == mime && body is Map) {
    if (body['attachmentId'] != null) return null;
    final data = body['data'];
    if (data is String && data.isNotEmpty) return _decode(data);
  }
  for (final child in (part['parts'] as List?) ?? const []) {
    if (child is Map) {
      if (_partText(child, mime) case final text?) return text;
    }
  }
  return null;
}

/// One `messages.get?format=full` answer as a [MailMessage]: plain text first, else the HTML as text.
MailMessage? gmailMessageOf(Map<String, Object?> json) {
  final id = json['id'];
  final payload = json['payload'];
  if (id is! String || payload is! Map) return null;
  String header(String name) {
    for (final h in (payload['headers'] as List?) ?? const []) {
      if (h is Map &&
          (h['name'] as String?)?.toLowerCase() == name.toLowerCase()) {
        return (h['value'] as String?) ?? '';
      }
    }
    return '';
  }

  final internal = int.tryParse('${json['internalDate']}');
  final received = internal != null
      ? DateTime.fromMillisecondsSinceEpoch(internal, isUtc: true)
      : DateTime.now().toUtc();
  final plain = _partText(payload, 'text/plain');
  final body = plain ?? htmlToText(_partText(payload, 'text/html') ?? '');
  return MailMessage(
    account: MailAccountKind.gmail,
    id: id,
    from: header('From'),
    subject: header('Subject'),
    received: received,
    body: body.trim(),
  );
}
