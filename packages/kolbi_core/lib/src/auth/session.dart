import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../network/api_client.dart';
import 'auth_token_provider.dart';
import 'secret_store.dart';

/// A login as this phone keeps it: the refresh token and the account it belongs to (design.md §9.1). The
/// account ID is what a later `account_withdrawn` wipes, whoever is logged in by then (§9.4).
class StoredLogin {
  const StoredLogin({
    required this.accountId,
    required this.provider,
    required this.refreshToken,
  });

  factory StoredLogin.fromJson(Map<String, dynamic> json) => StoredLogin(
    accountId: json['accountId'] is String ? json['accountId'] as String : null,
    provider: json['provider'] is String ? json['provider'] as String : '',
    refreshToken: json['refreshToken'] as String,
  );

  /// Null only for a login stored without one; such a token's withdrawal wipes nothing (AC-022 l).
  final String? accountId;
  final String provider;
  final String refreshToken;

  StoredLogin withRefreshToken(String token) => StoredLogin(
    accountId: accountId,
    provider: provider,
    refreshToken: token,
  );

  Map<String, dynamic> toJson() => {
    'accountId': ?accountId,
    'provider': provider,
    'refreshToken': refreshToken,
  };

  @override
  bool operator ==(Object other) =>
      other is StoredLogin &&
      other.accountId == accountId &&
      other.provider == provider &&
      other.refreshToken == refreshToken;

  @override
  int get hashCode => Object.hash(accountId, provider, refreshToken);
}

/// The access half of a new pair. [serverDate] is the server's clock when it answered, so the phone counts the
/// remaining time and a wrong phone clock does not matter (acceptance "기기 시계가 틀림").
class LoginPair {
  const LoginPair({
    required this.accessToken,
    required this.accessExpiresAt,
    this.serverDate,
  });

  final String accessToken;
  final DateTime accessExpiresAt;
  final DateTime? serverDate;
}

enum LoginEndKind {
  /// `session_expired` or `session_revoked`: log in again; the records stay (design.md §9.2).
  expired,

  /// `account_withdrawn`: the account is gone; its data on this phone is wiped.
  withdrawn,
}

/// Why a login ended, and whose: [accountId] is the account of the token that was sent, not whoever is
/// logged in when the answer comes (design.md §9.4).
class LoginEnd {
  const LoginEnd(this.kind, this.accountId);

  final LoginEndKind kind;
  final String? accountId;

  @override
  String toString() => 'LoginEnd($kind, $accountId)';
}

const _refreshPath = '/v1/auth/refresh';
const _accountPath = '/v1/account';

/// Renew this many seconds before the server's expiry (design.md §9.1).
const _renewEarly = Duration(minutes: 1);

// @MX:ANCHOR: [AUTO] The one owner of this phone's login tokens: every request, the live channel and the login
// screens read and change the login through it.
// @MX:REASON: SPEC-AUTH-001 design.md §9.1/§9.4 — one refresh at a time, the pair stored before it is used, and
// a withdrawal wiping the account the token belonged to. A second owner would break all three.
// @MX:SPEC: SPEC-AUTH-001 REQ-019, REQ-020, REQ-022
/// SPEC-AUTH-001 REQ-019, REQ-020: the login's tokens. The refresh token is in [SecretStore] only; the access
/// token in memory only. One refresh runs at a time and every caller waits for it.
class SessionTokenProvider implements SessionTokens {
  SessionTokenProvider({
    required Uri baseUri,
    required SecretStore store,
    required Future<void> Function(LoginEnd end) onEnded,
    http.Client? client,
    DateTime Function()? clock,
    this.timeout = ApiClient.defaultTimeout,
  }) : _baseUri = baseUri,
       _store = store,
       _onEnded = onEnded,
       _client = client ?? http.Client(),
       _clock = clock ?? DateTime.now;

  static const loginKey = 'kolbi.login';

  /// A login that ended without the user logging out: sent once as `previousRefreshToken` (design.md §3.1).
  static const previousKey = 'kolbi.previousLogin';

  final Uri _baseUri;
  final SecretStore _store;
  final Future<void> Function(LoginEnd end) _onEnded;
  final http.Client _client;
  final DateTime Function() _clock;
  final Duration timeout;

  StoredLogin? _login;
  StoredLogin? _previous;
  String? _access;
  DateTime? _deadline;
  Future<String?>? _refreshing;

  /// A new access token not yet used by a request that reached the server (design.md §9.1 "바로 한 번 쓴다").
  String? _unused;
  Future<void> _idle = Future.value();

  final _changes = StreamController<StoredLogin?>.broadcast(sync: true);

  /// The login now, or null (logged out, or not loaded yet).
  StoredLogin? get login => _login;

  @override
  String? get accountId => _login?.accountId;

  /// Emits the login after every change (login, refresh, end, logout).
  Stream<StoredLogin?> get changes => _changes.stream;

  /// The old refresh token the next login sends, if any (AC-019 g).
  String? get previousRefreshToken => _previous?.refreshToken;

  /// The account of [previousRefreshToken].
  String? get previousAccountId => _previous?.accountId;

  /// Resolves when the one-time check of a new pair (AC-019 f) has finished.
  Future<void> whenIdle() => _idle;

  Uri _uri(String path) => _baseUri.replace(path: '${_baseUri.path}$path');

  /// Reads the stored login. A store that cannot be read is emptied: the phone starts logged out and the
  /// conversation history stays (acceptance "보안 저장소 읽기 실패").
  Future<void> load() async {
    try {
      _login = _decode(await _store.read(loginKey));
      _previous = _decode(await _store.read(previousKey));
    } catch (_) {
      _login = null;
      _previous = null;
      try {
        await _store.deleteAll();
      } catch (_) {}
    }
    _access = null;
    _changes.add(_login);
  }

  static StoredLogin? _decode(String? raw) {
    if (raw == null) return null;
    final json = jsonDecode(raw);
    return json is Map<String, dynamic> && json['refreshToken'] is String
        ? StoredLogin.fromJson(json)
        : null;
  }

  /// After a login: the refresh token is stored first, then the access token is kept in memory.
  Future<void> begin(StoredLogin login, LoginPair pair) async {
    await _store.write(loginKey, jsonEncode(login.toJson()));
    _login = login;
    _refreshing = null;
    _keep(pair);
    _changes.add(login);
  }

  /// The server said the old token's account was withdrawn: wipe that account (design.md §9.4). The old token
  /// stays until [forgetPrevious], so an app stopped here wipes again next time.
  Future<void> endPrevious() async {
    final previous = _previous;
    if (previous != null)
      await _onEnded(LoginEnd(LoginEndKind.withdrawn, previous.accountId));
  }

  /// After a successful login: the old token was sent once and is not kept (design.md §3.1).
  Future<void> forgetPrevious() async {
    if (_previous == null) return;
    await _store.delete(previousKey);
    _previous = null;
  }

  void _keep(LoginPair pair) {
    final now = _clock();
    final remaining = pair.accessExpiresAt.difference(pair.serverDate ?? now);
    _access = pair.accessToken;
    _deadline = now.add(remaining);
    _unused = pair.accessToken;
  }

  @override
  Future<String?> token() async {
    if (_login == null) return null;
    final refreshing = _refreshing;
    if (refreshing != null) return refreshing;
    final access = _access;
    final deadline = _deadline;
    if (access != null &&
        deadline != null &&
        _clock().isBefore(deadline.subtract(_renewEarly)))
      return access;
    return _refresh();
  }

  @override
  Future<void> invalidate() async {
    if (_refreshing != null) return;
    _access = null;
  }

  Future<String?> _refresh() {
    final login = _login!;
    late final Future<String?> running;
    running = _refreshOnce(login).whenComplete(() {
      if (identical(_refreshing, running)) _refreshing = null;
    });
    _refreshing = running;
    return running;
  }

  Future<String?> _refreshOnce(StoredLogin login) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            _uri(_refreshPath),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'refreshToken': login.refreshToken}),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const ApiException('network', 'Request timed out');
    } on http.ClientException catch (e) {
      throw ApiException('network', e.message);
    }
    final status = response.statusCode;
    if (status >= 200 && status < 300) {
      final Object? decoded;
      try {
        decoded = jsonDecode(utf8.decode(response.bodyBytes));
      } on FormatException {
        // A page that is not the server's (a Wi-Fi login page): not reached, the login stays.
        throw ApiException(
          'network',
          'The refresh answer was not JSON',
          statusCode: status,
        );
      }
      final body = decoded as Map<String, dynamic>;
      final renewed = login.withRefreshToken(body['refreshToken'] as String);
      // Another account logged in (or the login ended) meanwhile: this pair is not ours to keep, and the
      // request that asked for it ends here instead of going out under another account (design.md §9.4).
      if (!identical(_login, login)) {
        throw const ApiException(
          ApiException.loginChangedCode,
          'The login changed during the refresh',
        );
      }
      await _store.write(loginKey, jsonEncode(renewed.toJson()));
      _login = renewed;
      _keep(pairOf(body, response));
      _changes.add(renewed);
      return _access;
    }
    final error = apiErrorOf(response);
    // The server is not saying the login ended: keep it (REQ-020, AC-020 a).
    if (status != 401 && status != 400)
      throw ApiException('network', error.message, statusCode: status);
    if (error.code == 'account_withdrawn') {
      await _withdrawn(login);
    } else {
      await _expired(login);
    }
    throw error;
  }

  /// The data first, then the tokens: an app stopped in between asks again at the next start (AC-022 m).
  Future<void> _withdrawn(StoredLogin login) async {
    await _onEnded(LoginEnd(LoginEndKind.withdrawn, login.accountId));
    if (_login?.refreshToken == login.refreshToken ||
        (login.accountId != null && _login?.accountId == login.accountId)) {
      await _store.delete(loginKey);
      _login = null;
      _access = null;
      _changes.add(null);
    }
    if (_previous != null && _previous!.accountId == login.accountId) {
      await _store.delete(previousKey);
      _previous = null;
    }
  }

  Future<void> _expired(StoredLogin login) async {
    if (!identical(_login, login)) return;
    await _store.write(previousKey, jsonEncode(login.toJson()));
    await _store.delete(loginKey);
    _previous = login;
    _login = null;
    _access = null;
    _changes.add(null);
    await _onEnded(LoginEnd(LoginEndKind.expired, login.accountId));
  }

  /// On the login screen at app start: one refresh with the old token, so a withdrawal made meanwhile is
  /// learned (AC-019 g). A login that still works is restored.
  Future<void> checkPrevious() async {
    final previous = _previous;
    if (previous == null || _login != null) return;
    _login = previous;
    try {
      await _refresh();
      if (_login != null) {
        await _store.delete(previousKey);
        _previous = null;
      }
    } on ApiException catch (e) {
      if (e.code == 'network' && identical(_login, previous)) _login = null;
    }
    if (identical(_login, previous)) _login = null;
  }

  /// The user logged out: the server is told when it can be reached, and nothing is kept (design.md §9.1).
  /// Returns whether the server answered (AC-022 d: an offline logout still logs out this phone).
  Future<bool> logout() async {
    var reached = false;
    if (_login != null) {
      try {
        final access = await token();
        if (access != null) {
          await _client
              .post(
                _uri('/v1/auth/logout'),
                headers: {'Authorization': 'Bearer $access'},
              )
              .timeout(timeout);
          reached = true;
        }
      } catch (_) {
        // Offline: the phone logs out anyway.
      }
    }
    await forgetAll();
    return reached;
  }

  /// Removes both tokens from this phone.
  Future<void> forgetAll() async {
    await _store.delete(loginKey);
    await _store.delete(previousKey);
    _login = null;
    _previous = null;
    _access = null;
    _refreshing = null;
    _unused = null;
    _changes.add(null);
  }

  @override
  void reached(String token) {
    if (token == _unused) _unused = null;
  }

  @override
  void unreached(String token) {
    if (token != _unused) return;
    _unused = null;
    // One use of the new pair, and no more (AC-019 f).
    _idle = _client
        .get(_uri(_accountPath), headers: {'Authorization': 'Bearer $token'})
        .timeout(timeout)
        .then((_) {}, onError: (Object _) {});
  }
}

/// A token pair as the server sends it (`/v1/auth/login`, `/v1/auth/refresh`).
LoginPair pairOf(Map<String, dynamic> body, http.Response response) =>
    LoginPair(
      accessToken: body['accessToken'] as String,
      accessExpiresAt: DateTime.parse(body['accessExpiresAt'] as String),
      serverDate: _httpDate(response.headers['date']),
    );

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// An RFC 7231 date (`Sun, 20 Dec 2026 09:00:00 GMT`), or null.
DateTime? _httpDate(String? value) {
  final match = RegExp(
    r'^\w{3}, (\d{2}) (\w{3}) (\d{4}) (\d{2}):(\d{2}):(\d{2}) GMT$',
  ).firstMatch(value ?? '');
  if (match == null) return null;
  final month = _months.indexOf(match.group(2)!);
  if (month < 0) return null;
  int part(int i) => int.parse(match.group(i)!);
  return DateTime.utc(part(3), month + 1, part(1), part(4), part(5), part(6));
}
