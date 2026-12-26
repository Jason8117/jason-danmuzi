import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:kolbi_core/kolbi_core.dart';

import '../../../core/auth/login_port.dart';
import 'calendar_port.dart';

const _api = 'https://www.googleapis.com/calendar/v3';

/// REQ-015: one Google Calendar request waits at most this long.
const googleRequestLimit = Duration(seconds: 10);

/// Only the primary calendar: `calendar.events.owned` cannot list calendars (research R9.1, REQ-015 fallback).
const googlePrimaryCalendar = WritableCalendar(
  id: 'primary',
  name: '구글 캘린더 · 기본',
  isDefault: true,
);

String _rfc3339(DateTime time) {
  final t = time.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.year.toString().padLeft(4, '0')}-${two(t.month)}-${two(t.day)}T${two(t.hour)}:${two(t.minute)}:${two(t.second)}Z';
}

// @MX:WARN: [AUTO] Holds a Google access token in a local variable for one request; it is never stored, logged,
// printed or sent anywhere but the Authorization header to googleapis.com (REQ-014).
// @MX:REASON: GoogleSignInClientAuthorization.toString() prints the token, so nothing here may print or log it.
/// Google Calendar over `http` with a token fetched silently for each use (REQ-014, REQ-015).
/// [onCheck] records the result on the device: ok, or failed for a permission problem; a network, timeout or
/// server error records nothing, so being offline never reads as "다시 연결해 주세요".
class GoogleCalendarAdapter implements CalendarPort {
  GoogleCalendarAdapter({
    required this._auth,
    required this._client,
    required this._onCheck,
  });

  final GoogleAuth _auth;
  final http.Client _client;
  final void Function(GoogleCheck) _onCheck;

  @override
  Future<List<WritableCalendar>> calendars() async => const [
    googlePrimaryCalendar,
  ];

  /// The silent token, or a [CalendarFailure]. A null token is a permission problem only when Google answers a
  /// plain request (the device is online); otherwise it is a network problem.
  Future<String> _token() async {
    String? token;
    try {
      token = await _auth.silentToken(const [googleCalendarScope]);
    } on GoogleNetworkException {
      throw const CalendarFailure(CalendarFailureKind.network);
    }
    if (token != null) return token;
    try {
      await _client
          .get(Uri.parse('$_api/calendars/primary/events?maxResults=1'))
          .timeout(googleRequestLimit);
    } catch (_) {
      throw const CalendarFailure(CalendarFailureKind.network);
    }
    _onCheck(GoogleCheck.failed);
    throw const CalendarFailure(CalendarFailureKind.permission);
  }

  Future<http.Response> _send(
    Future<http.Response> Function(Map<String, String> headers) request,
  ) async {
    final token = await _token();
    http.Response response;
    try {
      response = await request({'Authorization': 'Bearer $token'})
          .timeout(googleRequestLimit);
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

  /// One silent check (the detail sheet opens it once): records ok/failed, nothing when offline.
  Future<void> check() async {
    try {
      await _send(
        (headers) => _client.get(
          Uri.parse('$_api/calendars/primary/events?maxResults=1'),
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
    final uri = Uri.parse('$_api/calendars/primary/events').replace(
      queryParameters: {
        'timeMin': _rfc3339(from),
        'timeMax': _rfc3339(to),
        'singleEvents': 'true',
        'orderBy': 'startTime',
        'maxResults': '250',
      },
    );
    final response = await _send(
      (headers) => _client.get(uri, headers: headers),
    );
    final items =
        (jsonDecode(utf8.decode(response.bodyBytes))
                as Map<String, dynamic>)['items']
            as List<dynamic>? ??
        const [];
    return [
      for (final item in items)
        if (item is Map<String, dynamic>) ?parseGoogleEvent(item),
    ];
  }

  @override
  Future<void> insert(CalendarEventDraft draft, {String? calendarId}) => _send(
    (headers) => _client.post(
      Uri.parse('$_api/calendars/primary/events'),
      headers: {...headers, 'Content-Type': 'application/json'},
      body: jsonEncode({
        'summary': draft.title,
        'description': draft.note,
        'location': ?draft.place,
        'start': {'dateTime': seoulIsoOf(draft.start)},
        'end': {'dateTime': seoulIsoOf(draft.end)},
      }),
    ),
  );
}

/// One Google event as start, end and title; `date`-only events are Seoul all-day dates (REQ-017 N1).
@visibleForTesting
CalendarEventView? parseGoogleEvent(Map<String, dynamic> item) {
  final start = item['start'];
  final end = item['end'];
  if (start is! Map || end is! Map) return null;
  final title = item['summary'] is String ? item['summary'] as String : '';
  final startDate = start['date'];
  final endDate = end['date'];
  if (startDate is String && endDate is String) {
    final s = DateTime.tryParse(startDate);
    final e = DateTime.tryParse(endDate);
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
  final s = start['dateTime'] is String
      ? DateTime.tryParse(start['dateTime'] as String)
      : null;
  final e = end['dateTime'] is String
      ? DateTime.tryParse(end['dateTime'] as String)
      : null;
  if (s == null || e == null) return null;
  return CalendarEventView(start: s.toUtc(), end: e.toUtc(), title: title);
}

/// Build values (`--dart-define`), never in the repository (plan §A.4). iOS takes the iOS client id; Android needs
/// the web client id as `serverClientId` (google_sign_in_android).
const _iosClientId = String.fromEnvironment('KOLBI_GOOGLE_IOS_CLIENT_ID');
const _serverClientId = String.fromEnvironment('KOLBI_GOOGLE_SERVER_CLIENT_ID');

// @MX:ANCHOR: [AUTO] The app's only holder of GoogleSignIn.instance: login and the Google connections both go
// through it, so `initialize` runs once and both see the same signed-in account.
// @MX:REASON: SPEC-AUTH-001 design.md §9.6 — google_sign_in 7 allows one initialize per app run.
// @MX:SPEC: SPEC-AUTH-001 REQ-024
/// One gate for google_sign_in 7.2.0: the single `initialize`, and the account the last sign-in or silent
/// restore gave.
class GoogleSignInGate {
  GoogleSignInGate._();

  static final instance = GoogleSignInGate._();

  GoogleSignIn get _signIn => GoogleSignIn.instance;
  Future<void>? _ready;
  GoogleSignInAccount? account;

  bool get configured {
    if (kIsWeb) return false;
    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS => _iosClientId.isNotEmpty,
      TargetPlatform.android => _serverClientId.isNotEmpty,
      _ => false,
    };
  }

  Future<void> ready() => _ready ??= _signIn.initialize(
    clientId: _iosClientId.isEmpty ? null : _iosClientId,
    serverClientId: _serverClientId.isEmpty ? null : _serverClientId,
  );

  Future<GoogleSignInAccount> authenticate({
    List<String> scopeHint = const [],
  }) async {
    await ready();
    return account = await _signIn.authenticate(scopeHint: scopeHint);
  }

  Future<GoogleSignInAccount?> restore() async {
    await ready();
    return account ??= await _signIn.attemptLightweightAuthentication();
  }

  Future<void> disconnect() async {
    await ready();
    account = null;
    await _signIn.disconnect();
  }
}

/// SPEC-AUTH-001 REQ-024: Google as a Kolbi login. Only the ID token of `authenticate()` is used; no mail or
/// calendar scope is asked for (AC-024 a).
class PlatformGoogleSignIn implements ProviderSignIn {
  PlatformGoogleSignIn() : _idToken = _gateIdToken {
    forbidRealAdapterInTests('PlatformGoogleSignIn');
  }

  /// Tests: [idToken] stands in for google_sign_in and records the scope hint it was given.
  @visibleForTesting
  PlatformGoogleSignIn.withSignIn(this._idToken);

  final Future<String?> Function(List<String> scopeHint) _idToken;

  /// The login asks for no scope at all; mail and calendar ask on their own (AC-024 a).
  static const loginScopes = <String>[];

  @override
  bool get configured => GoogleSignInGate.instance.configured;

  /// google_sign_in takes a nonce only once per run, so the server does not require one for Google
  /// (design.md §3.1).
  @override
  Future<ProviderLogin> signIn(String nonce) async {
    final idToken = await _idToken(loginScopes);
    if (idToken == null) throw StateError('Google returned no ID token');
    return ProviderLogin(idToken);
  }

  static Future<String?> _gateIdToken(List<String> scopeHint) async {
    final GoogleSignInAccount account;
    try {
      account = await GoogleSignInGate.instance.authenticate(
        scopeHint: scopeHint,
      );
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw const LoginCancelled();
      }
      rethrow;
    }
    return account.authentication.idToken;
  }
}

/// The real Google sign-in for the connections (google_sign_in 7.2.0), through [GoogleSignInGate].
class PlatformGoogleAuth implements GoogleAuth {
  PlatformGoogleAuth() {
    forbidRealAdapterInTests('PlatformGoogleAuth');
  }

  final _gate = GoogleSignInGate.instance;

  @override
  bool get configured => _gate.configured;

  @override
  String? get accountId => _gate.account?.id;

  @override
  Future<void> authenticate({List<String> scopeHint = const []}) async {
    await _gate.authenticate(scopeHint: scopeHint);
  }

  /// SPEC-INTG-002 REQ-002: a second Google item reuses the signed-in account (a silent restore when needed), so
  /// only the new scope is asked for.
  @override
  Future<bool> authorize(List<String> scopes) async {
    final GoogleSignInAccount? account;
    try {
      account = await _gate.restore();
    } on GoogleSignInException {
      return false;
    }
    if (account == null) return false;
    try {
      await account.authorizationClient.authorizeScopes(scopes);
      return true;
    } on GoogleSignInException {
      return false;
    }
  }

  /// The account first (iOS turns an offline restore into an exception here, not a null, research R9.1), then
  /// that account's silent authorization (null only when the permission is missing).
  @override
  Future<String?> silentToken(List<String> scopes) async {
    try {
      final account = await _gate.restore();
      if (account == null) return null;
      final authorization = await account.authorizationClient
          .authorizationForScopes(scopes);
      return authorization?.accessToken;
    } on GoogleSignInException {
      throw const GoogleNetworkException();
    }
  }

  /// Android revokes only accounts seen in this run, so the account and its grant are looked up first.
  /// SPEC-INTG-002 OD-14 (A): this revokes every scope the app holds (calendar and Gmail together).
  /// SPEC-AUTH-001 AC-024 c: the Kolbi login goes on with Kolbi's own tokens.
  @override
  Future<void> disconnect() async {
    try {
      await silentToken(const [googleCalendarScope]);
    } catch (_) {
      // Best effort: disconnect still signs out.
    }
    await _gate.disconnect();
  }
}
