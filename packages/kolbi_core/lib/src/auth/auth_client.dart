import 'package:http/http.dart' as http;

import '../network/api_client.dart';
import 'session.dart';

/// `GET /v1/auth/config`: which server this is (design.md §3.1). [providers] is empty for the static server.
class AuthConfig {
  const AuthConfig({
    required this.accounts,
    this.providers = const [],
    this.reachable = true,
  });

  /// The development server's one token (`mode: "static"`), or an old server without the route.
  static const static_ = AuthConfig(accounts: false);

  /// The server did not answer: the caller decides from what this phone holds (a stored login).
  static const unreachable = AuthConfig(accounts: false, reachable: false);

  final bool accounts;
  final List<String> providers;

  /// False when the server could not be reached; [accounts] then says nothing.
  final bool reachable;
}

/// `POST /v1/auth/challenge`. [idToken] comes back only for the practice provider (design.md §11).
class LoginChallenge {
  const LoginChallenge({
    required this.challengeId,
    required this.nonce,
    this.idToken,
  });

  final String challengeId;

  /// The raw nonce: Kakao and Apple get it as is; the server compares its hash (design.md §3.1).
  final String nonce;
  final String? idToken;
}

/// The account as `/v1/auth/login` and `GET /v1/account` describe it.
class AccountView {
  const AccountView({
    required this.id,
    required this.provider,
    this.phoneVerification = false,
    this.phone,
    this.termsVersion,
    this.privacyVersion,
  });

  factory AccountView.fromJson(Map<String, dynamic> json) {
    final consent = json['consent'];
    return AccountView(
      id: json['id'] as String,
      provider: json['provider'] is String ? json['provider'] as String : '',
      phoneVerification: json['phoneVerification'] == true,
      phone: json['phone'] is String ? json['phone'] as String : null,
      termsVersion: consent is Map && consent['termsVersion'] is String
          ? consent['termsVersion'] as String
          : null,
      privacyVersion: consent is Map && consent['privacyVersion'] is String
          ? consent['privacyVersion'] as String
          : null,
    );
  }

  final String id;
  final String provider;
  final bool phoneVerification;

  /// The confirmed number, masked by the server (`010-****-1234`); null while none is confirmed.
  final String? phone;

  /// The versions to agree to (design.md §3.1: the server names the current ones).
  final String? termsVersion;
  final String? privacyVersion;
}

class LoginResult {
  const LoginResult({required this.account, required this.next});

  final AccountView account;

  /// What the account still has to do: `consent`, `phone`, `name` (design.md §9.3).
  final List<String> next;
}

List<String> _next(Object? value) => value is List
    ? [
        for (final v in value)
          if (v is String) v,
      ]
    : const [];

/// SPEC-AUTH-001 REQ-019, REQ-021: the login routes. Logged-in calls go through [tokens].
class AuthClient {
  AuthClient({required Uri baseUri, required this.tokens, http.Client? client})
    : _public = ApiClient(baseUrl: baseUri.toString(), client: client),
      _api = ApiClient(
        baseUrl: baseUri.toString(),
        tokens: tokens,
        client: client,
      );

  final SessionTokenProvider tokens;
  final ApiClient _public;
  final ApiClient _api;

  /// An old server without the route, or any other answer, is the static server (acceptance edge case). No
  /// answer at all is [AuthConfig.unreachable].
  Future<AuthConfig> config() async {
    try {
      final body = await _public.get('/v1/auth/config');
      if (body is Map && body['mode'] == 'accounts') {
        return AuthConfig(accounts: true, providers: _next(body['providers']));
      }
    } on ApiException catch (e) {
      if (e.isNetwork) return AuthConfig.unreachable;
    }
    return AuthConfig.static_;
  }

  Future<LoginChallenge> challenge(
    String provider, {
    String? practiceUser,
  }) async {
    final body = await _public.post('/v1/auth/challenge', {
      'provider': provider,
      'practiceUser': ?practiceUser,
    }) as Map<String, dynamic>;
    return LoginChallenge(
      challengeId: body['challengeId'] as String,
      nonce: body['nonce'] as String,
      idToken: body['idToken'] as String?,
    );
  }

  /// A failed login keeps the old refresh token for the next try; a successful one sends it once and forgets
  /// it, wiping its account first when the server says it was withdrawn (design.md §3.1, §9.4).
  Future<LoginResult> login({
    required String provider,
    required String challengeId,
    required String idToken,
    String? authorizationCode,
  }) async {
    final previous = tokens.previousRefreshToken;
    final (decoded, response) = await _public.postWithResponse(
      '/v1/auth/login',
      {
        'provider': provider,
        'challengeId': challengeId,
        'idToken': idToken,
        'authorizationCode': ?authorizationCode,
        'previousRefreshToken': ?previous,
      },
    );
    final body = decoded as Map<String, dynamic>;
    final account = AccountView.fromJson(
      body['account'] as Map<String, dynamic>,
    );
    // The server's Date, so a wrong phone clock does not matter (as for a refresh).
    final pair = pairOf(body, response);
    if (body['previousLogin'] == 'withdrawn') await tokens.endPrevious();
    await tokens.begin(
      StoredLogin(
        accountId: account.id,
        provider: account.provider,
        refreshToken: body['refreshToken'] as String,
      ),
      pair,
    );
    await tokens.forgetPrevious();
    return LoginResult(account: account, next: _next(body['next']));
  }

  Future<LoginResult> account() async {
    final body = await _api.get('/v1/account') as Map<String, dynamic>;
    return LoginResult(
      account: AccountView.fromJson(body),
      next: _next(body['next']),
    );
  }

  /// 409 `consent_outdated` names new versions: the caller shows them again.
  Future<void> consent({
    required String termsVersion,
    required String privacyVersion,
  }) => _api.post('/v1/account/consents', {
    'termsVersion': termsVersion,
    'privacyVersion': privacyVersion,
    'over14': true,
  });

  /// SPEC-AUTH-001 REQ-015: sends a code to [phoneNumber]; returns when it stops working (3 minutes).
  Future<DateTime> startPhone(String phoneNumber) async {
    final body = await _api.post('/v1/account/phone/start', {
      'phoneNumber': phoneNumber,
    });
    final at = body is Map ? DateTime.tryParse('${body['expiresAt']}') : null;
    return at ?? DateTime.now().add(const Duration(minutes: 3));
  }

  /// The code typed in; the answer is the account with its masked number.
  Future<LoginResult> verifyPhone(String code) async {
    final body = await _api.post('/v1/account/phone/verify', {
      'code': code,
    }) as Map<String, dynamic>;
    return LoginResult(
      account: AccountView.fromJson(body),
      next: _next(body['next']),
    );
  }

  /// Returns the providers whose link the user removes by hand (`manualRevoke`, design.md §7).
  Future<List<String>> withdraw({required bool hangUp}) async {
    final body = await _api.post('/v1/account/withdraw', {
      'confirm': true,
      'hangUp': hangUp,
    });
    return body is Map ? _next(body['manualRevoke']) : const [];
  }
}
