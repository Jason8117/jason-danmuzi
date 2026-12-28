import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:kolbi_core/kolbi_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/auth/login_port.dart';
import '../core/chat/attachment_files.dart';
import '../core/chat/attachment_read_consent.dart'
    show AttachmentReadConsentController;
import '../core/chat/chat_carry_store.dart' show chatCarryKeyPrefix;
import '../core/chat/conversation_store.dart';
import '../core/chat/device_conversation_store.dart';
import '../core/memory/memory_store.dart' show memoryKeyPrefix;
import '../core/clock.dart';
import '../core/config/app_settings.dart';
import '../core/config/build_mode.dart';
import '../features/account/data/device_secret_store.dart';
import '../features/account/data/login_methods.dart';
import '../features/calls/application/calls_controller.dart';
import '../features/connections/calendar/google_calendar_adapter.dart';
import 'connections.dart' show connectionPrefsProvider;
import 'routine_feed.dart' show notificationSchedulerProvider;

// ---------------------------------------------------------------------------------------------------------------
// SPEC-AUTH-001 REQ-019..022, REQ-024 (design.md §9): the app's login. The development server (`mode: static`)
// keeps working as before; everything here starts only when `/v1/auth/config` says `accounts`.

/// Device keys (shared_preferences; never a token).
abstract final class AuthKeys {
  /// Present once this install has started; missing means a new install, so old Keychain items go (AC-019 e).
  static const installed = 'auth.installed';

  /// The method last used on this phone ("지난번에는 카카오로 로그인했어요").
  static const lastMethod = 'auth.lastMethod';

  /// The intro was seen once; later logouts go straight to the login screen.
  static const introSeen = 'auth.introSeen';

  /// The account the unsplit settings (name, connections, notifications) belong to (design.md §9.4).
  static const settingsOwner = 'auth.settingsOwner';

  /// The device profile's records were taken over once by the first account to finish consent.
  static const inherited = 'auth.inheritedDeviceProfile';

  /// Accounts whose wipe has started and not finished; the next start finishes them (AC-022 m).
  static const wiping = 'auth.wiping';

  /// Each account's retention choice, applied at start to its kept (hidden) record too (AC-022 h).
  static String retention(String account) => 'auth.retention.$account';

  /// [나중에 할게요] on the number step (owner decision 2026-12-26): kept across app starts, gone at the next login,
  /// a wiping logout and a withdrawal.
  static String phoneLater(String account) => 'auth.phoneLater.$account';
}

enum AuthMode {
  /// The development server's shared token: no login screens (also every widget test).
  static_,

  /// Asking the server which kind it is (the first frame of `main()`).
  starting,
  accounts,
}

enum AuthStage { loggedOut, consent, phone, name, ready }

/// The one line the login screen shows (design.md §9.2, §9.3).
enum AuthNotice {
  expired('다시 로그인해 주세요. 기록은 그대로 있어요.'),
  withdrawn('탈퇴가 끝났어요. 이 휴대폰에 있던 기록도 지웠어요.'),

  /// This phone's own withdrawal answered (design.md §7).
  withdrewHere('탈퇴했어요. 서버의 기록은 곧 지워져요'),
  failed('로그인하지 못했어요. 다른 방법으로 해 주세요'),
  offline('잠시 연결이 안 돼요. 다시 시도해 주세요.'),
  withdrawing('탈퇴를 마무리하고 있어요. 잠시 뒤 다시 로그인해 주세요'),
  offlineLogout('서버에 닿지 않아 이 휴대폰에서만 로그아웃했어요.');

  const AuthNotice(this.text);

  final String text;
}

/// The call line under an ended login (design.md §9.2).
const callContinuesLine = '전화는 계속되고 있어요. 로그인하면 이어서 볼 수 있어요.';

@immutable
class AuthState {
  const AuthState({
    this.mode = AuthMode.static_,
    this.stage = AuthStage.ready,
    this.account,
    this.notice,
    this.callContinues = false,
    this.busy = false,
    this.appleUnlink = false,
  });

  final AuthMode mode;
  final AuthStage stage;
  final AccountView? account;
  final AuthNotice? notice;
  final bool callContinues;
  final bool busy;

  /// After a withdrawal whose answer named Apple in `manualRevoke`: the login screen says how to unlink.
  final bool appleUnlink;

  bool get accounts => mode == AuthMode.accounts;

  AuthState copyWith({
    AuthMode? mode,
    AuthStage? stage,
    AccountView? account,
    AuthNotice? notice,
    bool clearNotice = false,
    bool? callContinues,
    bool? busy,
    bool? appleUnlink,
  }) => AuthState(
    mode: mode ?? this.mode,
    stage: stage ?? this.stage,
    account: account ?? this.account,
    notice: clearNotice ? null : (notice ?? this.notice),
    callContinues: callContinues ?? this.callContinues,
    busy: busy ?? this.busy,
    // The Apple line goes with the notice it belongs to (design.md §7).
    appleUnlink: clearNotice ? false : (appleUnlink ?? this.appleUnlink),
  );
}

/// The device's secure storage. Tests override it with [MemorySecretStore].
final secretStoreProvider = Provider<SecretStore>(
  (ref) => const DeviceSecretStore(),
);

/// The HTTP client of the login routes and of a logged-in [ApiClient]. Tests override it with a fake server.
final authHttpClientProvider = Provider<http.Client>((ref) {
  // SPEC-AUTH-001 AC-023 b: nothing leaves an app that must be updated.
  if (ref.watch(appUpdateRequiredProvider)) return NoServerClient();
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

/// The providers' own sign-ins. Tests override it with fakes; the real ones refuse to exist in a test.
final providerSignInsProvider = Provider<Map<LoginMethod, ProviderSignIn>>(
  (ref) => {
    LoginMethod.kakao: KakaoSignIn(),
    LoginMethod.apple: AppleSignIn(),
    LoginMethod.google: PlatformGoogleSignIn(),
  },
);

final sessionTokensProvider = Provider<SessionTokenProvider>((ref) {
  final url = ref.watch(settingsProvider.select((s) => s.serverUrl));
  return SessionTokenProvider(
    baseUri: Uri.parse(url),
    store: ref.watch(secretStoreProvider),
    client: ref.watch(authHttpClientProvider),
    clock: () => ref.read(clockProvider)(),
    onEnded: (end) => ref.read(authControllerProvider.notifier).ended(end),
  );
});

final authClientProvider = Provider<AuthClient>(
  (ref) => AuthClient(
    baseUri: Uri.parse(ref.watch(settingsProvider.select((s) => s.serverUrl))),
    tokens: ref.watch(sessionTokensProvider),
    client: ref.watch(authHttpClientProvider),
  ),
);

/// The methods shown, in design.md §9.3 order: Kakao, Apple (iPhone only), Google.
List<LoginMethod> loginMethodsFor(Map<LoginMethod, ProviderSignIn> signIns) => [
  for (final m in const [
    LoginMethod.kakao,
    LoginMethod.apple,
    LoginMethod.google,
  ])
    if (signIns[m]?.configured ?? false) m,
];

// @MX:ANCHOR: [AUTO] The app's login state: start, login, consent, name, logout, withdrawal and the server's
// "your login ended". The router gate, the login screens and the account screen all read it.
// @MX:REASON: SPEC-AUTH-001 design.md §9.2/§9.4 — one place decides which account's device data is wiped
// (the token's, never "whoever is logged in now") and which screen comes next.
// @MX:SPEC: SPEC-AUTH-001 REQ-019, REQ-020, REQ-021, REQ-022
class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    // Third review M-A: the providers below the login see only the mode, not this controller.
    listenSelf((previous, next) {
      // The first state (not accounts) is the mode's own start; it is not set during the build.
      if (previous != null && previous.accounts != next.accounts) {
        ref.read(accountsModeProvider.notifier).set(next.accounts);
      }
    });
    // AC-022 h: the logged-in account's retention is written as it changes, so its record keeps the same
    // choice once it is hidden (logout) or the app stops.
    ref.listen(settingsProvider.select((s) => s.chatRetention), (_, next) {
      final account = ref.read(activeAccountProvider);
      if (account == null ||
          _prefs.getString(AuthKeys.settingsOwner) != account) {
        return;
      }
      unawaited(_prefs.setString(AuthKeys.retention(account), next.key));
    });
    return const AuthState();
  }

  /// Accounts this phone is withdrawing or has withdrawn in this run: the server's later "account_withdrawn"
  /// for them (a refresh already on its way) changes nothing (design.md §7, review M3).
  final _withdrawnHere = <String>{};

  /// Accounts the server said were withdrawn in this run: a logout racing that answer leaves them alone (N9).
  final _gone = <String>{};

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);
  SessionTokenProvider get _tokens => ref.read(sessionTokensProvider);
  AuthClient get _auth => ref.read(authClientProvider);
  DeviceAccounts get _device => DeviceAccounts(ref);

  /// `main()` before the first frame: the gate shows nothing until [start] knows the server.
  void begin() => state = const AuthState(
    mode: AuthMode.starting,
    stage: AuthStage.loggedOut,
  );

  /// Once per app start. [accountsOnly], by default the release build, skips asking which kind of server this
  /// is: a release build needs a logged-in one (AC-023).
  /// Whatever fails, the app leaves the loading screen (review S2): the login screen, with the stored login
  /// kept for the next try.
  Future<void> start({bool? accountsOnly}) async {
    if (state.mode != AuthMode.starting) begin();
    // AC-023 b: the app shows only the update notice; nothing is asked of a server.
    if (ref.read(appUpdateRequiredProvider)) return;
    try {
      await _start(accountsOnly ?? ref.read(buildModeProvider).release);
    } catch (_) {
      // Review N-1: a stored login stands, as when the server is out of reach (_resume).
      final login = _tokens.login;
      final id = login?.accountId;
      if (login != null && id != null) {
        try {
          await _device.enter(id);
        } catch (_) {}
        state = AuthState(
          mode: AuthMode.accounts,
          stage: AuthStage.ready,
          account: AccountView(id: id, provider: login.provider),
          notice: AuthNotice.offline,
        );
        return;
      }
      state = const AuthState(
        mode: AuthMode.accounts,
        stage: AuthStage.loggedOut,
        notice: AuthNotice.offline,
      );
    }
  }

  Future<void> _start(bool accountsOnly) async {
    // A new install: an old Keychain login must not come back (AC-019 e).
    if (_prefs.getBool(AuthKeys.installed) != true) {
      try {
        await ref.read(secretStoreProvider).deleteAll();
      } catch (_) {}
      await _prefs.setBool(AuthKeys.installed, true);
    }
    if (!accountsOnly) {
      final config = await _auth.config();
      // Review S3: a server that did not answer is not the development server; a stored login decides.
      final accounts = config.reachable
          ? config.accounts
          : await _hasStoredLogin();
      if (!accounts) {
        state = const AuthState();
        return;
      }
    }
    await _device.resumeWipes();
    await _tokens.load();
    if (_tokens.login == null) await _tokens.checkPrevious();
    await _device.purgeKept(current: _tokens.login?.accountId);
    if (_tokens.login == null) {
      state = state.copyWith(
        mode: AuthMode.accounts,
        stage: AuthStage.loggedOut,
      );
      return;
    }
    await _resume();
  }

  Future<bool> _hasStoredLogin() async {
    await _tokens.load();
    return _tokens.login != null || _tokens.previousRefreshToken != null;
  }

  Future<void> _resume() async {
    final login = _tokens.login!;
    final id = login.accountId;
    if (id == null) {
      await _tokens.forgetAll();
      state = state.copyWith(
        mode: AuthMode.accounts,
        stage: AuthStage.loggedOut,
      );
      return;
    }
    await _device.enter(id);
    try {
      _apply(await _auth.account());
    } on ApiException catch (e) {
      // ended() already moved to the login screen.
      if (_tokens.login == null) return;
      // Offline: the stored login stands; the server checks consent on every request.
      state = state.copyWith(
        mode: AuthMode.accounts,
        stage: AuthStage.ready,
        account: AccountView(id: id, provider: login.provider),
        notice: e.isNetwork ? AuthNotice.offline : null,
      );
    }
  }

  /// The next stage from the server's `next` (AC-021 g: unknown steps are skipped; `name` only when this phone
  /// has none; `phone` unless [phoneLater] was pressed for this account since its last login).
  void _apply(LoginResult result) {
    var stage = AuthStage.ready;
    for (final step in result.next) {
      if (step == 'consent') {
        stage = AuthStage.consent;
        break;
      }
      if (step == 'phone' &&
          result.account.phoneVerification &&
          _prefs.getBool(AuthKeys.phoneLater(result.account.id)) != true) {
        stage = AuthStage.phone;
        break;
      }
      if (step == 'name' && ref.read(settingsProvider).requesterName.isEmpty) {
        stage = AuthStage.name;
        break;
      }
    }
    state = AuthState(
      mode: AuthMode.accounts,
      stage: stage,
      account: result.account,
    );
  }

  Future<void> introSeen() async {
    await _prefs.setBool(AuthKeys.introSeen, true);
    state = state.copyWith(); // wakes the gate
  }

  LoginMethod? get lastMethod =>
      LoginMethod.parse(_prefs.getString(AuthKeys.lastMethod));

  /// One login. A cancel says nothing; a failure shows the one failure line (design.md §9.3). Every try starts
  /// with a new challenge (a failed login or a 503 cannot reuse one).
  Future<void> login(LoginMethod method, {String? practiceUser}) async {
    if (state.busy) return;
    // SPEC-AUTH-001 AC-023 e: a release build never asks for a practice login.
    if (method == LoginMethod.fake &&
        (kReleaseMode || ref.read(buildModeProvider).release)) {
      return;
    }
    state = state.copyWith(busy: true, clearNotice: true, callContinues: false);
    try {
      final challenge = await _auth.challenge(
        method.wire,
        practiceUser: practiceUser,
      );
      final ProviderLogin provider;
      if (method == LoginMethod.fake) {
        provider = ProviderLogin(challenge.idToken ?? '');
      } else {
        final signIn = ref.read(providerSignInsProvider)[method];
        if (signIn == null) throw StateError('no sign-in for $method');
        provider = await signIn.signIn(challenge.nonce);
      }
      final result = await _auth.login(
        provider: method.wire,
        challengeId: challenge.challengeId,
        idToken: provider.idToken,
        authorizationCode: provider.authorizationCode,
      );
      if (method != LoginMethod.fake) {
        await _prefs.setString(AuthKeys.lastMethod, method.wire);
      }
      await _device.enter(result.account.id);
      // Owner decision 2026-12-26: a new login asks for the number again.
      await _prefs.remove(AuthKeys.phoneLater(result.account.id));
      _apply(result);
    } on LoginCancelled {
      state = state.copyWith(busy: false);
    } on ApiException catch (e) {
      state = state.copyWith(
        busy: false,
        notice: switch (e.code) {
          'withdrawal_in_progress' => AuthNotice.withdrawing,
          'network' => AuthNotice.offline,
          _ => AuthNotice.failed,
        },
      );
    } catch (_) {
      state = state.copyWith(busy: false, notice: AuthNotice.failed);
    }
  }

  /// Over-14 and the current terms (design.md §9.3). Then the first account to finish consent takes over the
  /// device's own records once (AC-022 e).
  Future<void> consent() async {
    final account = state.account;
    if (account == null || state.busy) return;
    state = state.copyWith(busy: true, clearNotice: true);
    try {
      await _auth.consent(
        termsVersion: account.termsVersion ?? '',
        privacyVersion: account.privacyVersion ?? '',
      );
      await _device.inheritDeviceProfile(account.id);
      _apply(await _auth.account());
    } on ApiException catch (e) {
      if (e.code == 'consent_outdated') {
        try {
          _apply(await _auth.account());
          return;
        } catch (_) {}
      }
      state = state.copyWith(
        busy: false,
        notice: e.isNetwork ? AuthNotice.offline : AuthNotice.failed,
      );
    }
  }

  /// SPEC-AUTH-001 REQ-015: sends a code; returns when it stops working. Errors go to the screen.
  Future<DateTime> startPhone(String phoneNumber) =>
      _auth.startPhone(phoneNumber);

  /// The code typed in; [phoneConfirmed] then takes the answer. Apart, so a pushed screen can close first.
  Future<LoginResult> verifyPhone(String code) => _auth.verifyPhone(code);

  /// On the number step the next step follows; later (the account screen, [번호 확인하기]) only the account
  /// changes, so the confirmed number shows.
  void phoneConfirmed(LoginResult result) {
    if (state.stage == AuthStage.phone) {
      _apply(result);
    } else {
      state = state.copyWith(account: result.account);
    }
  }

  /// [나중에 할게요]: on to the name or home; calls on a real-call server ask for the number again (REQ-016).
  void phoneLater() {
    final account = state.account;
    if (account == null || state.stage != AuthStage.phone) return;
    unawaited(_prefs.setBool(AuthKeys.phoneLater(account.id), true));
    final stage = ref.read(settingsProvider).requesterName.isEmpty
        ? AuthStage.name
        : AuthStage.ready;
    state = state.copyWith(stage: stage);
  }

  /// [그만두기] on the consent screen: the account just made goes the way a withdrawal does (design.md §9.3).
  Future<void> quitConsent() async {
    final account = state.account;
    state = state.copyWith(busy: true);
    try {
      await _auth.withdraw(hangUp: false);
    } catch (_) {
      // The server removes an account without consent after 24 hours anyway (design.md §7.1).
    }
    if (account != null) await _device.wipe(account.id);
    await _tokens.forgetAll();
    state = const AuthState(
      mode: AuthMode.accounts,
      stage: AuthStage.loggedOut,
    );
  }

  /// O03: the name, then home.
  Future<void> saveName(String name) async {
    await ref.read(settingsProvider.notifier).setRequesterName(name);
    state = state.copyWith(stage: AuthStage.ready, clearNotice: true);
  }

  /// The logout dialog (design.md §9.3): records stay hidden unless [wipeRecords]. Settings, connections and
  /// device notifications go either way (AC-022 b).
  Future<void> logout({required bool wipeRecords}) async {
    final account = state.account;
    final reached = await _tokens.logout();
    // The server said meanwhile that the account was withdrawn: ended() wiped it and said so (N9).
    if (account != null && _gone.contains(account.id)) return;
    if (account != null) {
      await _device.leave(account.id, wipeRecords: wipeRecords);
    }
    state = AuthState(
      mode: AuthMode.accounts,
      stage: AuthStage.loggedOut,
      notice: reached ? null : AuthNotice.offlineLogout,
    );
  }

  /// [탈퇴하고 모두 지우기]. Returns the providers to unlink by hand (`manualRevoke`). A lost answer is
  /// checked once; `account_withdrawn` there is handled like any other phone's (AC-022 k).
  Future<List<String>> withdraw() async {
    final account = state.account;
    if (account == null) return const [];
    // From here the server's own "account_withdrawn" for this account (the stream it closes, a refresh on
    // its way) is this withdrawal's, and only this method moves the screen (review M3).
    _withdrawnHere.add(account.id);
    List<String> manual;
    try {
      manual = await _auth.withdraw(hangUp: true);
    } on ApiException catch (e) {
      // Third review S-A: the account was already withdrawn (on another phone): this withdrawal is done.
      if (e.code == 'account_withdrawn') return _withdrawnElsewhere(account.id);
      if (!e.isNetwork) {
        _withdrawnHere.remove(account.id);
        await _loginLost(account.id);
        rethrow;
      }
      try {
        await _auth.account();
      } on ApiException catch (check) {
        // The lost answer was a yes (AC-022 k).
        if (check.code == 'account_withdrawn') {
          return _withdrawnElsewhere(account.id);
        }
        _withdrawnHere.remove(account.id);
        await _loginLost(account.id);
        // Neither answered: nothing is wiped; the next request finds out (design.md §7).
        if (check.isNetwork) throw withdrawUnconfirmed;
        rethrow;
      }
      _withdrawnHere.remove(account.id);
      await _loginLost(account.id);
      rethrow;
    }
    await _device.wipe(account.id);
    await _tokens.forgetAll();
    state = AuthState(
      mode: AuthMode.accounts,
      stage: AuthStage.loggedOut,
      notice: AuthNotice.withdrewHere,
      appleUnlink: manual.contains('apple'),
    );
    return manual;
  }

  /// The server says [account] is withdrawn, but not by an answer to this phone's request (AC-022 i, k): its
  /// device data goes and the screen says so, as for another phone's withdrawal.
  Future<List<String>> _withdrawnElsewhere(String account) async {
    final live = _callLive();
    await _device.wipe(account);
    await _tokens.forgetAll();
    state = AuthState(
      mode: AuthMode.accounts,
      stage: AuthStage.loggedOut,
      notice: AuthNotice.withdrawn,
      callContinues: live,
    );
    return const [];
  }

  /// Review S-a: the withdrawal failed and the login is gone meanwhile (session_revoked, …): the login
  /// screen, as [ended] shows it.
  Future<void> _loginLost(String account) async {
    if (_tokens.login != null || state.account?.id != account) return;
    if (state.stage == AuthStage.loggedOut) return;
    await ended(LoginEnd(LoginEndKind.expired, account));
  }

  /// [이 휴대폰에 보관된 기록 지우기] on the login screen, after its confirmation (AC-022 g).
  Future<void> wipeKeptRecords() => _device.wipeAllKept();

  bool _callLive() {
    // Reading the call list must not start loading it here (riverpod 3.5 has no other way to ask).
    // ignore: deprecated_member_use
    if (!ref.exists(callsControllerProvider)) return false;
    final tasks = ref.read(callsControllerProvider).value?.values ?? const [];
    return tasks.any((t) => t.status.isLiveCall);
  }

  // @MX:WARN: [AUTO] The account to wipe is [LoginEnd.accountId] — the account of the token that was sent —
  // never state.account (who is logged in now). A late answer for A after B logged in must not touch B.
  // @MX:REASON: SPEC-AUTH-001 design.md §9.4, AC-022 l.
  /// The token provider's "your login ended" (design.md §9.2, §9.4).
  Future<void> ended(LoginEnd end) async {
    final current = state.account?.id;
    final ended = end.accountId;
    // Read before a wipe: the call list is the account's and starts again empty (M-new).
    final live = _callLive();
    if (end.kind == LoginEndKind.withdrawn) {
      if (ended != null) _gone.add(ended);
      // Review S-b: the records go before the token provider deletes the tokens (it waits for this), so a
      // phone that stops here still finds the wipe mark at the next start.
      if (ended != null) await _device.wipe(ended);
      // This phone's own withdrawal of [ended] is under way or done: withdraw() owns the screen (review M3).
      // Only "withdrawn" is skipped: a login that expired or was revoked meanwhile ends here (review S-a).
      if (ended != null && _withdrawnHere.contains(ended)) return;
      if (current == null || current == ended) {
        state = AuthState(
          mode: AuthMode.accounts,
          stage: AuthStage.loggedOut,
          notice: AuthNotice.withdrawn,
          callContinues: live,
        );
      }
      return;
    }
    if (current != null && current != ended) return;
    final consented =
        state.stage == AuthStage.ready ||
        state.stage == AuthStage.phone ||
        state.stage == AuthStage.name;
    ref.read(activeAccountProvider.notifier).set(null);
    state = AuthState(
      mode: AuthMode.accounts,
      stage: AuthStage.loggedOut,
      notice: consented ? AuthNotice.expired : null,
      callContinues: consented && live,
    );
  }
}

/// The withdrawal and its check both went unanswered (design.md §7).
const withdrawUnconfirmed = ApiException(
  'withdraw_unconfirmed',
  '탈퇴했는지 확인하지 못했어요. 인터넷에 연결되면 다시 확인할게요',
);

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

/// Tasks booked or still going: the logout dialog and the withdrawal name them first (design.md §7).
final openTasksProvider = Provider<bool>(
  (ref) =>
      (ref.watch(callsControllerProvider).value?.values ?? const <CallTask>[])
          .any((t) => !t.status.isTerminal),
);

/// `main()` after the first frame; tests call it to "start the app" with a fake server.
Future<void> startAuth(ProviderContainer container) =>
    container.read(authControllerProvider.notifier).start();

// ---------------------------------------------------------------------------------------------------------------

/// SPEC-AUTH-001 design.md §9.4: whose device data is shown, kept and wiped.
class DeviceAccounts {
  DeviceAccounts(this._ref);

  final Ref _ref;

  SharedPreferences get _prefs => _ref.read(sharedPreferencesProvider);
  DateTime get _now => _ref.read(clockProvider)().toUtc();

  String _record(String account) => '$chatHistoryKeyPrefix$account';

  /// [account] logged in: its records show; another owner's settings go first (AC-022 c).
  Future<void> enter(String account) async {
    final owner = _prefs.getString(AuthKeys.settingsOwner);
    if (owner != null && owner != account) await _forgetSettings(next: account);
    await _prefs.setString(AuthKeys.settingsOwner, account);
    final kept = _prefs.getString(AuthKeys.retention(account));
    if (kept != null && kept != _ref.read(settingsProvider).chatRetention.key) {
      await _ref
          .read(settingsProvider.notifier)
          .setChatRetention(ChatRetention.parse(kept));
    }
    _ref.read(activeAccountProvider.notifier).set(account);
    _ref.read(accountDataOwnerProvider.notifier).set(account);
    _changed();
  }

  /// Logout: the records stay hidden (or go, when chosen); the settings go.
  Future<void> leave(String account, {required bool wipeRecords}) async {
    await _prefs.setString(
      AuthKeys.retention(account),
      _ref.read(settingsProvider).chatRetention.key,
    );
    _ref.read(activeAccountProvider.notifier).set(null);
    _ref.read(accountDataOwnerProvider.notifier).set(null);
    if (wipeRecords) await _wipeRecords(account);
    await _forgetSettings();
    await _prefs.remove(AuthKeys.settingsOwner);
    _changed();
  }

  /// The server said [account] was withdrawn: its records, files and retention go; the unsplit settings go
  /// only when it owns them. Nothing of any other account is touched (AC-022 l).
  Future<void> wipe(String account) async {
    final pending = {...?_prefs.getStringList(AuthKeys.wiping), account};
    await _prefs.setStringList(AuthKeys.wiping, pending.toList());
    await _wipeRecords(account);
    await _prefs.remove(AuthKeys.retention(account));
    if (_prefs.getString(AuthKeys.settingsOwner) == account) {
      await _forgetSettings();
      await _prefs.remove(AuthKeys.settingsOwner);
    }
    if (_ref.read(activeAccountProvider) == account) {
      _ref.read(activeAccountProvider.notifier).set(null);
    }
    if (_ref.read(accountDataOwnerProvider) == account) {
      _ref.read(accountDataOwnerProvider.notifier).set(null);
    }
    // A file that would not go keeps the mark, so the next start tries again.
    final files = _ref.read(attachmentStoreForProvider(account));
    await files.whenIdle();
    if (await files.isEmpty()) {
      final left = [...?_prefs.getStringList(AuthKeys.wiping)]..remove(account);
      await _prefs.setStringList(AuthKeys.wiping, left);
    }
    _changed();
  }

  /// App start: finish the wipes an earlier run did not (AC-022 m).
  Future<void> resumeWipes() async {
    for (final account in [...?_prefs.getStringList(AuthKeys.wiping)]) {
      await wipe(account);
    }
  }

  Future<void> _wipeRecords(String account) async {
    await _prefs.remove(_record(account));
    // SPEC-MEM-001 design.md §5.4: the account's carry line goes with its record.
    await _prefs.remove('$chatCarryKeyPrefix$account');
    // SPEC-MEM-001 design.md §5.4 (REQ-018): the account's saved facts go with its record, without asking.
    await _prefs.remove('$memoryKeyPrefix$account');
    await _prefs.remove(AuthKeys.phoneLater(account));
    // Owner decision 2026-12-26: the consent to read attachments is the account's own and goes with it.
    await _prefs.remove(AttachmentReadConsentController.keyFor(account));
    await _ref.read(attachmentStoreForProvider(account)).clearAll();
  }

  /// Every kept record on this phone (only shown when nobody is logged in).
  Future<void> wipeAllKept() async {
    for (final key in _prefs.getKeys().toList()) {
      if (key.startsWith('${AttachmentReadConsentController.deviceKey}.')) {
        await _prefs.remove(key);
        continue;
      }
      if (key.startsWith(chatCarryKeyPrefix) ||
          key.startsWith(memoryKeyPrefix)) {
        await _prefs.remove(key);
        continue;
      }
      if (!key.startsWith(chatHistoryKeyPrefix)) continue;
      final profile = key.substring(chatHistoryKeyPrefix.length);
      await _prefs.remove(key);
      await _ref.read(attachmentStoreForProvider(profile)).clearAll();
    }
    await _ref.read(attachmentStoreForProvider(null)).clearAll();
    _changed();
  }

  /// App start: each kept account's own retention applies to its hidden record too (AC-022 h). [current], the
  /// stored login's account, is not a kept record: the settings' retention applies to it when it shows.
  Future<void> purgeKept({String? current}) async {
    final device = _prefs.getString(localProfileIdKey);
    for (final key in _prefs.getKeys().toList()) {
      if (!key.startsWith(chatHistoryKeyPrefix)) continue;
      final profile = key.substring(chatHistoryKeyPrefix.length);
      if (profile == device || profile == current) continue;
      final retention = ChatRetention.parse(
        _prefs.getString(AuthKeys.retention(profile)),
      );
      DeviceConversationStore(_prefs, profile).purge(_now, retention);
    }
  }

  /// The first account to finish consent takes over this device profile's record and files, once.
  Future<void> inheritDeviceProfile(String account) async {
    if (_prefs.getBool(AuthKeys.inherited) == true) return;
    await _prefs.setBool(AuthKeys.inherited, true);
    final device = _prefs.getString(localProfileIdKey);
    // SPEC-MEM-001 design.md §5.4: the device profile's saved facts move to the first account too, once.
    final memory = device == null
        ? null
        : _prefs.getString('$memoryKeyPrefix$device');
    if (memory != null && !_prefs.containsKey('$memoryKeyPrefix$account')) {
      await _prefs.setString('$memoryKeyPrefix$account', memory);
      await _prefs.remove('$memoryKeyPrefix$device');
    }
    if (device == null || !_prefs.containsKey(_record(device))) return;
    final from = DeviceConversationStore(_prefs, device);
    DeviceConversationStore(_prefs, account).importAll(
      from.exportAll(),
      now: _now,
      retention: _ref.read(settingsProvider).chatRetention,
    );
    await _prefs.remove(_record(device));
    await _ref
        .read(attachmentStoreForProvider(null))
        .moveTo(_ref.read(attachmentStoreForProvider(account)));
    _changed();
  }

  /// Name, callback number, connections, the share notice and device notifications (design.md §7).
  Future<void> _forgetSettings({String? next}) async {
    final kept = next == null
        ? null
        : _prefs.getString(AuthKeys.retention(next));
    await _ref
        .read(settingsProvider.notifier)
        .forgetAccountSettings(
          retention: kept == null ? null : ChatRetention.parse(kept),
        );
    for (final key in _prefs.getKeys().toList()) {
      if (key.startsWith('connections.') || key == chatShareNoticeSeenKey) {
        await _prefs.remove(key);
      }
    }
    _ref.invalidate(connectionPrefsProvider);
    final scheduler = _ref.read(notificationSchedulerProvider);
    try {
      await scheduler.replaceAll(const []);
      await scheduler.replaceCallNotices(const []);
    } catch (_) {
      // Notifications are best effort; the server holds the routines.
    }
  }

  void _changed() =>
      _ref.read(chatStoreChangeProvider.notifier).notify(cleared: true);
}

// ---------------------------------------------------------------------------------------------------------------

/// The paths of the login steps (outside the tab shell).
abstract final class AuthPaths {
  static const start = '/start';
  static const welcome = '/welcome';
  static const login = '/login';
  static const consent = '/consent';
  static const name = '/name';

  /// The number step after consent (PR④); later checks use [RouteNames.phone] instead.
  static const phone = '/phone';

  static const all = {start, welcome, login, consent, phone, name};
}

// @MX:NOTE: [AUTO] The one router gate (design.md §9.3): before login every address goes to the intro or the
// login screen, and afterwards to the address first asked for. Inert unless the server is in accounts mode.
/// SPEC-AUTH-001 AC-021 a.
class AuthGate {
  /// The address asked for before login, restored after it.
  String? returnTo;

  /// The account that was looking at [returnTo]: another account's login goes home instead (design.md §9.2).
  String? _returnOwner;
  String? _viewer;

  String? redirect(AuthState auth, Uri uri, {required bool introSeen}) {
    final path = uri.path;
    if (auth.account?.id case final id?) _viewer = id;
    if (!AuthPaths.all.contains(path)) {
      returnTo = uri.toString();
      _returnOwner = _viewer;
    }
    // Review M1: main()'s begin() sent the app to /start before start() learned this is the development
    // server; that is left for the address asked for.
    if (auth.mode == AuthMode.static_) {
      return AuthPaths.all.contains(path) ? _back(null) : null;
    }
    if (auth.mode == AuthMode.starting) {
      return path == AuthPaths.start ? null : AuthPaths.start;
    }
    switch (auth.stage) {
      case AuthStage.loggedOut:
        if (path == AuthPaths.login) return null;
        if (path == AuthPaths.welcome && !introSeen) return null;
        return introSeen ? AuthPaths.login : AuthPaths.welcome;
      case AuthStage.consent:
        return path == AuthPaths.consent ? null : AuthPaths.consent;
      case AuthStage.phone:
        return path == AuthPaths.phone ? null : AuthPaths.phone;
      case AuthStage.name:
        return path == AuthPaths.name ? null : AuthPaths.name;
      case AuthStage.ready:
        if (!AuthPaths.all.contains(path)) return null;
        return _back(auth.account?.id);
    }
  }

  String _back(String? account) {
    final back = returnTo;
    final owner = _returnOwner;
    returnTo = null;
    _returnOwner = null;
    if (back == null) return '/';
    if (owner != null && account != null && owner != account) return '/';
    return back;
  }
}

/// Wakes the router when the login state changes.
class AuthRefresh extends ChangeNotifier {
  void changed() => notifyListeners();
}
