import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:kolbi_core/kolbi_core.dart';

import '../calendar/calendar_port.dart' show forbidRealAdapterInTests;
import '../microsoft_auth.dart';
import 'mail_port.dart';

const graphApi = 'https://graph.microsoft.com/v1.0';

/// One Graph request waits at most this long (the same budget as Gmail and the calendars).
const graphRequestLimit = Duration(seconds: 10);

/// When `$search` is refused, this many recent messages are read by date and filtered on the device (AC-007 b).
const graphFallbackTop = 25;

const _select = 'subject,from,receivedDateTime,body';

// @MX:WARN: [AUTO] Holds a Microsoft access token in a local variable for one search; never stored, logged or sent
// anywhere but the Authorization header to graph.microsoft.com (REQ-003).
// @MX:REASON: the token also carries the calendar permission when both Outlook items are on (OD-7); a print or a
// stored copy would leak far more than the 5 messages.
// @MX:SPEC: SPEC-INTG-002 REQ-007
/// Outlook mail over Graph (design.md §3.3): `GET /me/messages` with `$search`, `$top=5`, `$select` and the plain
/// text body (`Prefer: outlook.body-content-type="text"`). The received-date limit is applied on the device. If
/// `$search` is refused (400), one date `$filter` request reads the newest [graphFallbackTop] and the device keeps
/// those that contain every word. Attachments are never read. [onCheck] records ok, or failed for a permission
/// problem (the row then reads "다시 연결해 주세요").
class GraphMailAdapter implements MailPort {
  GraphMailAdapter({
    required this._auth,
    required this._client,
    required this._onCheck,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    forbidRealAdapterInTests('GraphMailAdapter');
  }

  /// For tests with a fake HTTP client and a fake sign-in only (never a real token).
  GraphMailAdapter.forTest({
    required this._auth,
    required this._client,
    void Function(GoogleCheck)? onCheck,
    DateTime Function()? now,
  }) : _onCheck = onCheck ?? ((_) {}),
       _now = now ?? DateTime.now;

  final MicrosoftAuth _auth;
  final http.Client _client;
  final void Function(GoogleCheck) _onCheck;
  final DateTime Function() _now;

  @override
  MailAccountKind get kind => MailAccountKind.outlook;

  Future<String> _token() async {
    String? token;
    try {
      token = await _auth.silentToken(const [outlookMailScope]);
    } on MicrosoftNetworkException {
      throw const MailFailure(MailFailureKind.network);
    }
    if (token != null) return token;
    _onCheck(GoogleCheck.failed);
    throw const MailFailure(MailFailureKind.permission);
  }

  Future<http.Response> _send(Uri uri, String token) async {
    try {
      return await _client
          .get(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Prefer': 'outlook.body-content-type="text"',
            },
          )
          .timeout(graphRequestLimit);
    } catch (_) {
      throw const MailFailure(MailFailureKind.network);
    }
  }

  Map<String, Object?> _json(http.Response response) {
    final status = response.statusCode;
    if (status == 401 || status == 403) {
      _onCheck(GoogleCheck.failed);
      throw const MailFailure(MailFailureKind.permission);
    }
    if (status >= 300) throw const MailFailure(MailFailureKind.server);
    try {
      return (jsonDecode(utf8.decode(response.bodyBytes)) as Map)
          .cast<String, Object?>();
    } catch (_) {
      throw const MailFailure(MailFailureKind.server);
    }
  }

  List<MailMessage> _messages(Map<String, Object?> json) => [
    for (final m in (json['value'] as List?) ?? const [])
      if (m is Map) ?graphMessageOf(m.cast<String, Object?>()),
  ];

  /// The silent check when the Outlook mail detail opens: records ok or failed; offline records nothing.
  Future<void> check() async {
    try {
      final token = await _token();
      _json(
        await _send(
          Uri.parse('$graphApi/me/messages')
              .replace(queryParameters: {r'$top': '1', r'$select': 'id'}),
          token,
        ),
      );
      _onCheck(GoogleCheck.ok);
    } on MailFailure {
      // Already recorded (or deliberately not, when offline).
    }
  }

  @override
  Future<List<MailMessage>> search(MailQuery query) async {
    if (query.keywords.isEmpty) return const [];
    final token = await _token();
    final since = _now().toUtc().subtract(Duration(days: query.sinceDays));
    final searched = await _send(
      Uri.parse('$graphApi/me/messages').replace(
        queryParameters: {
          r'$search': graphSearch(query),
          r'$top': '$mailBatchSize',
          r'$select': _select,
        },
      ),
      token,
    );
    List<MailMessage> found;
    if (searched.statusCode == 400) {
      // `$search` refused: the newest messages in the window, kept only when they contain every word.
      final listed = _json(
        await _send(
          Uri.parse('$graphApi/me/messages').replace(
            queryParameters: {
              r'$filter': 'receivedDateTime ge ${_utcIso(since)}',
              r'$orderby': 'receivedDateTime desc',
              r'$top': '$graphFallbackTop',
              r'$select': _select,
            },
          ),
          token,
        ),
      );
      found = [
        for (final m in _messages(listed))
          if (mailMatchesQuery(m, query)) m,
      ];
    } else {
      found = _messages(_json(searched));
    }
    _onCheck(GoogleCheck.ok);
    return [
      for (final m in found)
        if (!m.received.isBefore(since)) m,
    ].take(mailBatchSize).toList();
  }
}

String _utcIso(DateTime time) {
  final t = time.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.year.toString().padLeft(4, '0')}-${two(t.month)}-${two(t.day)}T${two(t.hour)}:${two(t.minute)}:${two(t.second)}Z';
}

/// One Graph message as a [MailMessage]: `"이름 <주소>"` as the sender, the plain-text body (HTML turned into text
/// when the server still sent HTML).
MailMessage? graphMessageOf(Map<String, Object?> json) {
  final id = json['id'];
  if (id is! String) return null;
  final received = DateTime.tryParse('${json['receivedDateTime']}');
  if (received == null) return null;
  var from = '';
  final sender = json['from'];
  if (sender is Map && sender['emailAddress'] is Map) {
    final address = sender['emailAddress'] as Map;
    final name = (address['name'] as String?)?.trim() ?? '';
    final mail = (address['address'] as String?)?.trim() ?? '';
    from = name.isEmpty
        ? mail
        : mail.isEmpty
        ? name
        : '$name <$mail>';
  }
  var body = '';
  final content = json['body'];
  if (content is Map && content['content'] is String) {
    final text = content['content'] as String;
    body = '${content['contentType']}'.toLowerCase() == 'html'
        ? htmlToText(text)
        : text;
  }
  return MailMessage(
    account: MailAccountKind.outlook,
    id: id,
    from: from,
    subject: json['subject'] is String ? json['subject'] as String : '',
    received: received.toUtc(),
    body: body.trim(),
  );
}
