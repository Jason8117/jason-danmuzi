import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart' show CallStartMode, ChatRetention;
import 'package:shared_preferences/shared_preferences.dart';

import 'build_mode.dart';

/// Overridden in `main()` once SharedPreferences has loaded.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) =>
      throw UnimplementedError('sharedPreferencesProvider must be overridden'),
);

@immutable
class AppSettings {
  const AppSettings({
    required this.serverUrl,
    this.apiToken = '',
    this.requesterName = '',
    this.callbackNumber = '',
    this.trustNoticeAcknowledged = false,
    this.callStartMode = CallStartMode.auto,
    this.chatRetention = ChatRetention.days30,
  });

  final String serverUrl;
  final String apiToken;
  final String requesterName;
  final String callbackNumber;

  /// The user confirmed the trust notice once on this device (SPEC-FOLLOWUP-001 REQ-014).
  final bool trustNoticeAcknowledged;

  /// SPEC-AUTOPILOT-001 REQ-001: device only, never sent to the server; [CallStartMode.auto] until chosen.
  final CallStartMode callStartMode;

  /// SPEC-CHAT-004 REQ-007: how long the conversation history is kept; 30 days until chosen (OD-1).
  final ChatRetention chatRetention;

  bool get hasProfile => requesterName.trim().isNotEmpty;

  AppSettings copyWith({
    String? serverUrl,
    String? apiToken,
    String? requesterName,
    String? callbackNumber,
    bool? trustNoticeAcknowledged,
    CallStartMode? callStartMode,
    ChatRetention? chatRetention,
  }) {
    return AppSettings(
      serverUrl: serverUrl ?? this.serverUrl,
      apiToken: apiToken ?? this.apiToken,
      requesterName: requesterName ?? this.requesterName,
      callbackNumber: callbackNumber ?? this.callbackNumber,
      trustNoticeAcknowledged:
          trustNoticeAcknowledged ?? this.trustNoticeAcknowledged,
      callStartMode: callStartMode ?? this.callStartMode,
      chatRetention: chatRetention ?? this.chatRetention,
    );
  }

  /// The Android emulator reaches the host machine through 10.0.2.2, not localhost.
  static String get defaultServerUrl {
    const fromBuild = String.fromEnvironment('CALLMATE_SERVER_URL');
    if (fromBuild.isNotEmpty) return fromBuild;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8787';
    }
    return 'http://127.0.0.1:8787';
  }
}

/// Review S1: `CALLMATE_API_TOKEN` as a constant the compiler drops from a release build without
/// `KOLBI_DEV_SETTINGS`, whatever was passed to it.
const _buildApiToken = kReleaseMode && !devSettingsDefine
    ? ''
    : String.fromEnvironment('CALLMATE_API_TOKEN');

class SettingsController extends Notifier<AppSettings> {
  static const _serverUrl = 'serverUrl';
  static const _apiToken = 'apiToken';
  static const _requesterName = 'requesterName';
  static const _callbackNumber = 'callbackNumber';
  static const _trustNoticeAcknowledged = 'trustNoticeAcknowledged';
  static const _callStartMode = 'callStartMode';
  static const _chatRetention = 'chatRetention';

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  AppSettings build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    // SPEC-AUTH-001 AC-023 a: a release build uses the built-in address only; what a development build stored
    // is ignored and removed, and `CALLMATE_API_TOKEN` is not read.
    final devSettings = ref.watch(buildModeProvider).showsDevSettings;
    if (!devSettings) {
      for (final key in const [_serverUrl, _apiToken]) {
        if (prefs.containsKey(key)) unawaited(prefs.remove(key));
      }
    }
    return AppSettings(
      serverUrl: devSettings
          ? prefs.getString(_serverUrl) ?? AppSettings.defaultServerUrl
          : releaseServerUrl(ref.watch(buildServerUrlProvider)) ?? '',
      apiToken: devSettings ? prefs.getString(_apiToken) ?? _buildApiToken : '',
      requesterName: prefs.getString(_requesterName) ?? '',
      callbackNumber: prefs.getString(_callbackNumber) ?? '',
      trustNoticeAcknowledged: prefs.getBool(_trustNoticeAcknowledged) ?? false,
      // The default is not stored; only a choice the user makes is (REQ-001, OD-8).
      callStartMode: CallStartMode.parse(prefs.getString(_callStartMode)),
      chatRetention: ChatRetention.parse(prefs.getString(_chatRetention)),
    );
  }

  /// REQ-002: the settings choice is stored at once, apart from the form's [저장].
  Future<void> setCallStartMode(CallStartMode mode) async {
    await _prefs.setString(_callStartMode, mode.name);
    state = state.copyWith(callStartMode: mode);
  }

  /// SPEC-CHAT-004 REQ-007: stored at once, like [setCallStartMode]; the caller purges the history.
  Future<void> setChatRetention(ChatRetention retention) async {
    await _prefs.setString(_chatRetention, retention.key);
    state = state.copyWith(chatRetention: retention);
  }

  /// Stored on the device; the notice is not shown again once this succeeds.
  Future<void> acknowledgeTrustNotice() async {
    await _prefs.setBool(_trustNoticeAcknowledged, true);
    state = state.copyWith(trustNoticeAcknowledged: true);
  }

  /// SPEC-AUTH-001 design.md §9.3 (O03): the name step after the first login.
  Future<void> setRequesterName(String name) async {
    await _prefs.setString(_requesterName, name.trim());
    state = state.copyWith(requesterName: name.trim());
  }

  /// SPEC-AUTH-001 design.md §7, §9.4: the account's own settings go at logout, when another account logs in
  /// and when their owner is withdrawn. The development server address and token stay. [retention] is the
  /// next account's kept choice, or null for the default.
  Future<void> forgetAccountSettings({ChatRetention? retention}) async {
    await Future.wait([
      for (final key in const [
        _requesterName,
        _callbackNumber,
        _trustNoticeAcknowledged,
        _callStartMode,
      ])
        _prefs.remove(key),
      if (retention == null)
        _prefs.remove(_chatRetention)
      else
        _prefs.setString(_chatRetention, retention.key),
    ]);
    ref.invalidateSelf();
  }

  Future<void> save(AppSettings settings) async {
    final normalized = settings.copyWith(
      serverUrl: settings.serverUrl.trim().replaceAll(RegExp(r'/+$'), ''),
      apiToken: settings.apiToken.trim(),
      requesterName: settings.requesterName.trim(),
      callbackNumber: settings.callbackNumber.trim(),
      // Not a form field: the settings form builds a fresh AppSettings, which must not forget the acknowledgement.
      trustNoticeAcknowledged: state.trustNoticeAcknowledged,
      callStartMode: state.callStartMode,
      chatRetention: state.chatRetention,
    );
    final devSettings = ref.read(buildModeProvider).showsDevSettings;
    await Future.wait([
      if (devSettings) ...[
        _prefs.setString(_serverUrl, normalized.serverUrl),
        _prefs.setString(_apiToken, normalized.apiToken),
      ],
      _prefs.setString(_requesterName, normalized.requesterName),
      _prefs.setString(_callbackNumber, normalized.callbackNumber),
    ]);
    state = devSettings
        ? normalized
        : normalized.copyWith(
            serverUrl: state.serverUrl,
            apiToken: state.apiToken,
          );
  }
}

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(
  SettingsController.new,
);
