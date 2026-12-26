import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// How the user logs in (design.md §9.3 order: Kakao, Apple on iPhone, Google). [fake] is the practice login of
/// a development build only (design.md §11).
enum LoginMethod {
  kakao('kakao', '카카오'),
  apple('apple', 'Apple'),
  google('google', 'Google'),
  fake('fake', '시험 사용자');

  const LoginMethod(this.wire, this.label);

  /// The server's provider name.
  final String wire;
  final String label;

  static LoginMethod? parse(String? value) => [
    for (final m in values)
      if (m.wire == value) m,
  ].firstOrNull;
}

/// What a provider's own sign-in gave: its ID token (and Apple's one-time code, which the server needs to
/// revoke the link at withdrawal).
@immutable
class ProviderLogin {
  const ProviderLogin(this.idToken, {this.authorizationCode});

  final String idToken;
  final String? authorizationCode;
}

/// The user closed the provider's screen: the login screen says nothing (design.md §9.3).
class LoginCancelled implements Exception {
  const LoginCancelled();
}

/// One provider's sign-in. [nonce] is the server's raw challenge nonce; the provider puts it in the ID token.
abstract interface class ProviderSignIn {
  /// False in a build without the provider's keys; the button is not shown.
  bool get configured;

  /// Throws [LoginCancelled] when the user cancels; any other error is a failed login.
  Future<ProviderLogin> signIn(String nonce);
}

/// design.md §11: whether the practice A/B buttons show. A function of its inputs so a test can decide it; the
/// call site also wraps the buttons in the `kReleaseMode` constant, so a release build carries no trace of them.
bool showFakeLogin({required bool releaseMode, required bool fakeLogin}) =>
    !releaseMode && fakeLogin;

/// `KOLBI_FAKE_LOGIN=true` in a development build (design.md §11).
const fakeLoginDefine = bool.fromEnvironment('KOLBI_FAKE_LOGIN');

/// A real sign-in created inside `flutter test` is a bug: tests override the providers with fakes.
void forbidRealSignInInTests(String name) {
  if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
    throw StateError(
      '$name must not be created in a test; override its provider with a fake',
    );
  }
}
