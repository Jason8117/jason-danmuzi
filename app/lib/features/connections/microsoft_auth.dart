import 'package:flutter/foundation.dart';
import 'package:msal_auth/msal_auth.dart';

import 'calendar/calendar_port.dart' show forbidRealAdapterInTests;

// SPEC-INTG-002 design.md §3.3: the Microsoft sign-in as the Outlook connections need it. The package (msal_auth,
// OD-5 (A)) keeps the tokens in its own device cache; the app never stores, logs or sends a token anywhere but the
// Authorization header to graph.microsoft.com (REQ-003).

/// OD-7 (A): each Outlook item asks only for its own permission; `offline_access` and `User.Read` come with both.
const outlookMailScopes = ['Mail.Read', 'offline_access', 'User.Read'];
const outlookCalendarScopes = [
  'Calendars.ReadWrite',
  'offline_access',
  'User.Read',
];

/// The one permission an item adds on top of a sign-in another Outlook item already made (incremental consent).
const outlookMailScope = 'Mail.Read';
const outlookCalendarScope = 'Calendars.ReadWrite';

/// OD-14: the account pages where the user removes Kolbi's consent (the app cannot): personal accounts, then work
/// or school accounts.
const microsoftPersonalConsentUrl = 'https://account.live.com/consent/Manage';
const microsoftWorkAppsUrl = 'https://myapps.microsoft.com';

/// Why an interactive sign-in did not finish.
enum MicrosoftSignInFailure {
  /// The user closed the Microsoft screen.
  cancelled,

  /// The user or the organisation's policy refused a permission.
  refused,

  /// Anything else (network, configuration, the platform).
  failed,
}

class MicrosoftSignInException implements Exception {
  const MicrosoftSignInException(this.kind);
  final MicrosoftSignInFailure kind;

  @override
  String toString() => 'MicrosoftSignInException(${kind.name})';
}

/// Raised by [MicrosoftAuth.silentToken] when Microsoft could not be reached (not a permission problem).
class MicrosoftNetworkException implements Exception {
  const MicrosoftNetworkException();
}

abstract interface class MicrosoftAuth {
  /// False on the web and in a build without `KOLBI_MS_CLIENT_ID` (the Outlook rows then read "unsupported").
  bool get configured;

  /// The first Outlook item: an interactive sign-in asking for [scopes]. Throws [MicrosoftSignInException].
  Future<void> signIn(List<String> scopes);

  /// The second Outlook item (OD-7 (A) incremental consent): asks the signed-in account for [scopes] only.
  /// Throws [MicrosoftSignInException].
  Future<void> addScopes(List<String> scopes);

  /// An access token for [scopes] without any screen, or null when the sign-in or the permission is gone. Throws
  /// [MicrosoftNetworkException] when Microsoft could not be reached.
  Future<String?> silentToken(List<String> scopes);

  /// Clears the device sign-in cache (OD-14: only when both Outlook items are off). May throw.
  Future<void> signOut();
}

/// A build without the Microsoft client id: nothing can be connected, and nothing is ever created.
class UnconfiguredMicrosoftAuth implements MicrosoftAuth {
  const UnconfiguredMicrosoftAuth();

  @override
  bool get configured => false;

  @override
  Future<void> signIn(List<String> scopes) async =>
      throw const MicrosoftSignInException(MicrosoftSignInFailure.failed);

  @override
  Future<void> addScopes(List<String> scopes) async =>
      throw const MicrosoftSignInException(MicrosoftSignInFailure.failed);

  @override
  Future<String?> silentToken(List<String> scopes) async => null;

  @override
  Future<void> signOut() async {}
}

/// The review mode's Microsoft sign-in: always succeeds, never reaches Microsoft.
class FakeMicrosoftAuth implements MicrosoftAuth {
  @override
  bool get configured => true;

  @override
  Future<void> signIn(List<String> scopes) async {}

  @override
  Future<void> addScopes(List<String> scopes) async {}

  @override
  Future<String?> silentToken(List<String> scopes) async => 'review-token';

  @override
  Future<void> signOut() async {}
}

/// Build values (`--dart-define`), never in the repository (plan §A.3). The client id is the Entra app's
/// "Application (client) ID"; Android also needs the redirect `msauth://<package>/<url-encoded signature hash>`.
const microsoftClientId = String.fromEnvironment('KOLBI_MS_CLIENT_ID');
const _androidRedirectUri = String.fromEnvironment(
  'KOLBI_MS_ANDROID_REDIRECT_URI',
);

/// Whether this build can sign in to Microsoft at all (read before any adapter is created).
bool microsoftConfiguredFor(TargetPlatform platform, {required bool web}) {
  if (web || microsoftClientId.isEmpty) return false;
  return switch (platform) {
    TargetPlatform.iOS => true,
    TargetPlatform.android => _androidRedirectUri.isNotEmpty,
    _ => false,
  };
}

/// MSAL adds the OpenID scopes itself (`openid`, `profile`, `offline_access`); they are left out of the request.
List<String> _requestScopes(List<String> scopes) => [
  for (final s in scopes)
    if (s != 'offline_access' && s != 'openid' && s != 'profile') s,
];

MicrosoftSignInException _signInFailure(Object error) => switch (error) {
  MsalUserCancelException() => const MicrosoftSignInException(
    MicrosoftSignInFailure.cancelled,
  ),
  MsalDeclinedScopeException() || MsalServiceException() =>
    const MicrosoftSignInException(MicrosoftSignInFailure.refused),
  _ => const MicrosoftSignInException(MicrosoftSignInFailure.failed),
};

/// The msal_auth 3.5.3 exception kinds (`lib/src/models/exception/`), named here so the rule below needs no
/// package type (only this file imports msal_auth).
enum MsalFailureKind {
  uiRequired,
  noCurrentAccount,
  declinedScope,
  userCancel,
  protectionPolicyRequired,
  workplaceJoinRequired,
  insufficientDeviceStrength,
  service,
  client,
  server,
  internal,
  other,
}

/// What a failed silent token request means for the Outlook rows.
enum MicrosoftSilentFailure {
  /// Only an interactive sign-in can fix it ([다시 연결]).
  reauth,

  /// Microsoft did not answer; it passes by itself ([다시 시도]).
  network,
}

/// `MsalServiceException.errorCode`s that mean the permission is gone or a sign-in screen is needed.
const _serviceReauthCodes = {
  'access_denied',
  'unauthorized_client',
  'invalid_scope',
  'invalid_grant',
  'interaction_required',
  'consent_required',
  'login_required',
};

/// `MsalClientException.errorCode`s that need the account picked again.
const _clientReauthCodes = {'user_mismatch', 'no_account_found'};

/// Nit 2 (review 1): a silent failure is [MicrosoftSilentFailure.reauth] when interaction is required or the
/// permission is missing; the service or the device network not answering, and anything unknown, stay network.
MicrosoftSilentFailure silentMsalFailure(
  MsalFailureKind kind, {
  String? errorCode,
  int? httpStatus,
}) => switch (kind) {
  MsalFailureKind.uiRequired ||
  MsalFailureKind.noCurrentAccount ||
  MsalFailureKind.declinedScope ||
  MsalFailureKind.userCancel ||
  MsalFailureKind.protectionPolicyRequired ||
  MsalFailureKind.workplaceJoinRequired ||
  MsalFailureKind.insufficientDeviceStrength => MicrosoftSilentFailure.reauth,
  MsalFailureKind.service
      when _serviceReauthCodes.contains(errorCode) ||
          httpStatus == 401 ||
          httpStatus == 403 =>
    MicrosoftSilentFailure.reauth,
  MsalFailureKind.client when _clientReauthCodes.contains(errorCode) =>
    MicrosoftSilentFailure.reauth,
  _ => MicrosoftSilentFailure.network,
};

MicrosoftSilentFailure _silentFailureOf(MsalException e) => switch (e) {
  MsalUiRequiredException() => silentMsalFailure(MsalFailureKind.uiRequired),
  MsalNoCurrentAccountException() => silentMsalFailure(
    MsalFailureKind.noCurrentAccount,
  ),
  MsalDeclinedScopeException() => silentMsalFailure(
    MsalFailureKind.declinedScope,
  ),
  MsalUserCancelException() => silentMsalFailure(MsalFailureKind.userCancel),
  MsalProtectionPolicyRequiredException() => silentMsalFailure(
    MsalFailureKind.protectionPolicyRequired,
  ),
  MsalWorkplaceJoinRequiredException() => silentMsalFailure(
    MsalFailureKind.workplaceJoinRequired,
  ),
  MsalInsufficientDeviceStrengthException() => silentMsalFailure(
    MsalFailureKind.insufficientDeviceStrength,
  ),
  MsalServiceException(:final errorCode, :final httpStatusCode) =>
    silentMsalFailure(
      MsalFailureKind.service,
      errorCode: errorCode,
      httpStatus: httpStatusCode,
    ),
  MsalClientException(:final errorCode) => silentMsalFailure(
    MsalFailureKind.client,
    errorCode: errorCode,
  ),
  MsalServerException() => silentMsalFailure(MsalFailureKind.server),
  MsalInternalException() => silentMsalFailure(MsalFailureKind.internal),
  _ => silentMsalFailure(MsalFailureKind.other),
};

// @MX:WARN: [AUTO] The only place a Microsoft access token is handed to the app; callers keep it in a local
// variable for one request (the Graph adapters), and nothing prints, stores or sends it elsewhere.
// @MX:REASON: one Graph token carries every permission the app holds for that resource (OD-7, OD-14), so a leak
// reads mail and calendar together.
// @MX:SPEC: SPEC-INTG-002 REQ-003
/// The real Microsoft sign-in (msal_auth 3.5.3, single account, authority `common` = work, school and personal
/// accounts, OD-6 (A)). The only file that imports the package.
class PlatformMicrosoftAuth implements MicrosoftAuth {
  PlatformMicrosoftAuth() {
    forbidRealAdapterInTests('PlatformMicrosoftAuth');
  }

  Future<SingleAccountPca>? _pca;

  @override
  bool get configured =>
      microsoftConfiguredFor(defaultTargetPlatform, web: kIsWeb);

  Future<SingleAccountPca> _app() => _pca ??= SingleAccountPca.create(
    clientId: microsoftClientId,
    androidConfig: AndroidConfig(
      configFilePath: 'assets/msal_config.json',
      redirectUri: _androidRedirectUri,
    ),
    // No authority: MSAL's default `https://login.microsoftonline.com/common` (work, school and personal).
    // The Safari sign-in sheet; no Authenticator broker, so no extra URL schemes are queried.
    appleConfig: AppleConfig(broker: Broker.safariBrowser),
  );

  @override
  Future<void> signIn(List<String> scopes) async {
    try {
      final app = await _app();
      await app.acquireToken(
        scopes: _requestScopes(scopes),
        prompt: Prompt.selectAccount,
      );
    } on MsalException catch (e) {
      throw _signInFailure(e);
    } catch (_) {
      throw const MicrosoftSignInException(MicrosoftSignInFailure.failed);
    }
  }

  @override
  Future<void> addScopes(List<String> scopes) async {
    try {
      final app = await _app();
      String? hint;
      try {
        hint = (await app.currentAccount).username;
      } on MsalException {
        hint = null;
      }
      // An interactive request for the new permission only, on the same account (Microsoft shows its consent for
      // what is new; the earlier permission stays granted).
      await app.acquireToken(scopes: _requestScopes(scopes), loginHint: hint);
    } on MsalException catch (e) {
      throw _signInFailure(e);
    } catch (_) {
      throw const MicrosoftSignInException(MicrosoftSignInFailure.failed);
    }
  }

  @override
  Future<String?> silentToken(List<String> scopes) async {
    try {
      final app = await _app();
      final result = await app.acquireTokenSilent(
        scopes: _requestScopes(scopes),
      );
      return result.accessToken;
    } on MsalException catch (e) {
      if (_silentFailureOf(e) == MicrosoftSilentFailure.reauth) return null;
      throw const MicrosoftNetworkException();
    } catch (_) {
      throw const MicrosoftNetworkException();
    }
  }

  @override
  Future<void> signOut() async {
    final app = await _app();
    try {
      await app.signOut();
    } on MsalNoCurrentAccountException {
      // Already signed out.
    }
  }
}
