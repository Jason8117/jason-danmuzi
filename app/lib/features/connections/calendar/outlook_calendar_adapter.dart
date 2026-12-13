import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:kolbi_core/kolbi_core.dart';

import '../microsoft_auth.dart';
import 'calendar_port.dart';

const _api = 'https://graph.microsoft.com/v1.0';

/// One Graph calendar request waits at most this long (REQ-015 budget).
const outlookRequestLimit = Duration(seconds: 10);

/// `calendarView` pages followed at most (`@odata.nextLink`), each of `$top=200`.
const outlookMaxPages = 3;

/// OD-8 (A): the default calendar only, like Google's `primary`.
const outlookDefaultCalendar = WritableCalendar(
  id: 'default',
  name: 'Outlook 기본 캘린더',
  isDefault: true,
);

const _seoulZone = 'Asia/Seoul';

String _two(int n) => n.toString().padLeft(2, '0');

/// Seoul wall time without an offset (`2026-12-14T15:00:00`), the `dateTime` Graph pairs with `timeZone`.
String seoulWallOf(DateTime time) {
  final w = time.toUtc().add(seoulOffset);
  return '${w.year.toString().padLeft(4, '0')}-${_two(w.month)}-${_two(w.day)}T${_two(w.hour)}:${_two(w.minute)}:${_two(w.second)}';
}

// @MX:WARN: [AUTO] Holds a Microsoft access token in a local variable for one request; never stored, logged or
// sent anywhere but the Authorization header to graph.microsoft.com (REQ-003).
// @MX:REASON: the token also carries the mail permission when both Outlook items are on (OD-7).
// @MX:SPEC: SPEC-INTG-002 REQ-009
/// The Outlook default calendar as a [CalendarPort] (design.md §3.4): `calendarView` with Seoul offsets and
/// `Prefer: outlook.timezone="Asia/Seoul"` (recurring events come back as occurrences), and `POST
/// /me/calendar/events` for one event. [onCheck] records ok, or failed for a permission problem; a network,
/// timeout or server error records nothing.
class OutlookCalendarAdapter implements CalendarPort {
  OutlookCalendarAdapter({
    required this._auth,
    required this._client,
    required this._onCheck,
  }) {
    forbidRealAdapterInTests('OutlookCalendarAdapter');
  }

  /// For tests with a fake HTTP client and a fake sign-in only (never a real token).
  OutlookCalendarAdapter.forTest({
    required this._auth,
    required this._client,
    void Function(GoogleCheck)? onCheck,
  }) : _onCheck = onCheck ?? ((_) {});

  final MicrosoftAuth _auth;
  final http.Client _client;
  final void Function(GoogleCheck) _onCheck;

  @override
  Future<List<WritableCalendar>> calendars() async => const [
    outlookDefaultCalendar,
  ];

  Future<String> _token() async {
    String? token;
    try {
      token = await _auth.silentToken(const [outlookCalendarScope]);
    } on MicrosoftNetworkException {
      throw const CalendarFailure(CalendarFailureKind.network);
    }
    if (token != null) return token;
    _onCheck(GoogleCheck.failed);
    throw const CalendarFailure(CalendarFailureKind.permission);
  }

  Future<http.Response> _send(
    Future<http.Response> Function(Map<String, String> headers) request,
  ) async {
    final token = await _token();
    http.Response response;
    try {
      response = await request({
        'Authorization': 'Bearer $token',
        'Prefer': 'outlook.timezone="$_seoulZone"',
      }).timeout(outlookRequestLimit);
    } catch (_) {
      throw const CalendarFailure(CalendarFailureKind.network);
    }
    final status = response.statusCode;
    if (status == 401 || status == 403) {
      _onCheck(GoogleCheck.failed);
      throw const CalendarFailure(CalendarFailureKind.permission);
    }
    if (status >= 300) {
      throw const CalendarFailure(CalendarFailureKind.server);
    }
    _onCheck(GoogleCheck.ok);
    return response;
  }

  /// One silent check (the detail sheet opens it once).
  Future<void> check() async {
    try {
      await _send(
        (headers) => _client.get(
          Uri.parse('$_api/me/calendar')
              .replace(queryParameters: {r'$select': 'id'}),
          headers: headers,
        ),
      );
    } on CalendarFailure {
      // Already recorded (or deliberately not, when offline).
    }
  }

  @override
  Future<List<CalendarEventView>> events(
    DateTime from,
    DateTime to, {
    List<String>? calendarIds,
  }) async {
    var uri = Uri.parse('$_api/me/calendar/calendarView').replace(
      queryParameters: {
        'startDateTime': seoulIsoOf(from),
        'endDateTime': seoulIsoOf(to),
        r'$top': '200',
        r'$select': 'subject,start,end,isAllDay,isCancelled',
      },
    );
    final views = <CalendarEventView>[];
    for (var page = 0; page < outlookMaxPages; page++) {
      final response = await _send(
        (headers) => _client.get(uri, headers: headers),
      );
      Map<String, dynamic> json;
      try {
        json =
            jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      } catch (_) {
        throw const CalendarFailure(CalendarFailureKind.server);
      }
      for (final item in (json['value'] as List?) ?? const []) {
        if (item is Map<String, dynamic>) {
          if (parseOutlookEvent(item) case final view?) views.add(view);
        }
      }
      final next = json['@odata.nextLink'];
      if (next is! String) break;
      final parsed = Uri.tryParse(next);
      // Only Graph's own next page over https (the Bearer header never goes in the clear); anything else stops.
      if (parsed == null ||
          parsed.scheme != 'https' ||
          parsed.host != 'graph.microsoft.com') {
        break;
      }
      uri = parsed;
    }
    return views;
  }

  @override
  Future<void> insert(CalendarEventDraft draft, {String? calendarId}) => _send(
    (headers) => _client.post(
      Uri.parse('$_api/me/calendar/events'),
      headers: {...headers, 'Content-Type': 'application/json'},
      body: jsonEncode(outlookEventBody(draft)),
    ),
  );
}

/// The `POST /me/calendar/events` body for one draft (Graph `event`: subject, text body, Seoul start/end, place).
Map<String, Object?> outlookEventBody(CalendarEventDraft draft) => {
  'subject': draft.title,
  'body': {'contentType': 'text', 'content': draft.note},
  'start': {'dateTime': seoulWallOf(draft.start), 'timeZone': _seoulZone},
  'end': {'dateTime': seoulWallOf(draft.end), 'timeZone': _seoulZone},
  if (draft.place case final place? when place.trim().isNotEmpty)
    'location': {'displayName': place},
  'isAllDay': false,
};

/// Graph sends seven fractional digits (`15:00:00.0000000`); Dart reads at most six.
String _trimFraction(String raw) {
  final dot = raw.indexOf('.', raw.indexOf('T') + 1);
  if (dot < 0) return raw;
  var end = dot + 1;
  while (end < raw.length && '0123456789'.contains(raw[end])) {
    end++;
  }
  final digits = raw.substring(dot + 1, end);
  return '${raw.substring(0, dot + 1)}${digits.length > 6 ? digits.substring(0, 6) : digits}${raw.substring(end)}';
}

/// A Graph `dateTimeTimeZone` as a UTC instant. With `Prefer: outlook.timezone="Asia/Seoul"` the wall time comes
/// without an offset; `UTC` (the default when the header is ignored) and an explicit offset are honoured too.
DateTime? _instantOf(Object? value) {
  if (value is! Map) return null;
  final raw = value['dateTime'];
  if (raw is! String) return null;
  final zone = '${value['timeZone'] ?? ''}'.trim().toLowerCase();
  final text = _trimFraction(raw);
  final hasOffset =
      text.endsWith('Z') || text.contains('+') || text.lastIndexOf('-') > 9;
  if (hasOffset) return DateTime.tryParse(text)?.toUtc();
  final wall = DateTime.tryParse('${text}Z');
  if (wall == null) return null;
  if (zone == 'utc' ||
      zone == 'etc/utc' ||
      zone == 'coordinated universal time') {
    return wall;
  }
  // Asia/Seoul, "Korea Standard Time", or a zone we asked for and did not get named: read as Seoul.
  return wall.subtract(seoulOffset);
}

/// One `calendarView` item as start, end and title; all-day events are Seoul dates; cancelled ones are skipped.
@visibleForTesting
CalendarEventView? parseOutlookEvent(Map<String, dynamic> item) {
  if (item['isCancelled'] == true) return null;
  final title = item['subject'] is String ? item['subject'] as String : '';
  final start = item['start'];
  final end = item['end'];
  if (item['isAllDay'] == true && start is Map && end is Map) {
    final s = DateTime.tryParse('${start['dateTime']}'.split('T').first);
    final e = DateTime.tryParse('${end['dateTime']}'.split('T').first);
    if (s == null || e == null) return null;
    final days = DateTime.utc(
      e.year,
      e.month,
      e.day,
    ).difference(DateTime.utc(s.year, s.month, s.day)).inDays;
    return CalendarEventView.allDay(
      year: s.year,
      month: s.month,
      day: s.day,
      days: days < 1 ? 1 : days,
      title: title,
    );
  }
  final s = _instantOf(start);
  final e = _instantOf(end);
  if (s == null || e == null) return null;
  return CalendarEventView(start: s, end: e, title: title);
}
