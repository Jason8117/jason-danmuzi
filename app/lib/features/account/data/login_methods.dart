import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../../core/auth/login_port.dart';

/// Build values (`--dart-define`), never in the repository (plan §A.4).
const _kakaoNativeAppKey = String.fromEnvironment('KOLBI_KAKAO_NATIVE_APP_KEY');

/// Kakao (kakao_flutter_sdk_user 2.1.0): the KakaoTalk app when it is installed, else Kakao's web login.
class KakaoSignIn implements ProviderSignIn {
  KakaoSignIn() {
    forbidRealSignInInTests('KakaoSignIn');
  }

  Future<void>? _ready;

  @override
  bool get configured => !kIsWeb && _kakaoNativeAppKey.isNotEmpty;

  @override
  Future<ProviderLogin> signIn(String nonce) async {
    await (_ready ??= KakaoSdk.init(nativeAppKey: _kakaoNativeAppKey));
    final OAuthToken token;
    try {
      token = await isKakaoTalkInstalled()
          ? await UserApi.instance.loginWithKakaoTalk(nonce: nonce)
          : await UserApi.instance.loginWithKakaoAccount(nonce: nonce);
    } on PlatformException catch (e) {
      if (e.code == 'CANCELED') throw const LoginCancelled();
      rethrow;
    } on KakaoAuthException catch (e) {
      if (e.error == AuthErrorCause.accessDenied) throw const LoginCancelled();
      rethrow;
    } finally {
      // The Kakao SDK keeps its own tokens in shared_preferences; Kolbi needs only the ID token below.
      await TokenManagerProvider.instance.manager.clear();
    }
    final idToken = token.idToken;
    if (idToken == null) throw StateError('Kakao returned no ID token');
    return ProviderLogin(idToken);
  }
}

/// Sign in with Apple (sign_in_with_apple 8.2.0), iPhone only. No name or email is asked for.
class AppleSignIn implements ProviderSignIn {
  AppleSignIn() {
    forbidRealSignInInTests('AppleSignIn');
  }

  @override
  bool get configured => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Future<ProviderLogin> signIn(String nonce) async {
    final AuthorizationCredentialAppleID credential;
    try {
      credential = await SignInWithApple.getAppleIDCredential(
        scopes: const [],
        nonce: nonce,
      );
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) {
        throw const LoginCancelled();
      }
      rethrow;
    }
    final idToken = credential.identityToken;
    if (idToken == null) throw StateError('Apple returned no ID token');
    return ProviderLogin(
      idToken,
      authorizationCode: credential.authorizationCode,
    );
  }
}
