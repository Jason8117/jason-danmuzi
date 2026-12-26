import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'conversation_store.dart';

/// The key of this device's profile ID (REQ-001): 16 random bytes, hex.
const localProfileIdKey = 'localProfileId';

/// Every conversation record lives under this prefix (`chatHistory.<localProfileId>`, and with accounts
/// `chatHistory.<account ID>`, SPEC-AUTH-001 design.md §9.4).
const chatHistoryKeyPrefix = 'chatHistory.';

/// SPEC-AUTH-001 design.md §9.4: whose conversation is shown — the logged-in account, or null for this device's
/// own profile (the development server, and before any login).
class ActiveAccount extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? accountId) => state = accountId;
}

final activeAccountProvider = NotifierProvider<ActiveAccount, String?>(
  ActiveAccount.new,
);

/// SPEC-AUTH-001 AC-022 c (review M-new): whose server data the app holds in memory — the call list, runs,
/// routines and the conversation's passing state. Every one of them starts again when this changes. Unlike
/// [activeAccountProvider] it stays through a login that expired, so the same login comes back to its call
/// (AC-020 c); a logout, a withdrawal or another account changes it.
final accountDataOwnerProvider = NotifierProvider<ActiveAccount, String?>(
  ActiveAccount.new,
);

/// SPEC-AUTH-001 third review M-A: the server is in accounts mode (the login's tokens are used). The login
/// controller keeps it; the API client and everything below it watch this, never the login controller, so the
/// controller can read the call list (is a call going?) without a provider cycle.
class AccountsMode extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool accounts) => state = accounts;
}

final accountsModeProvider = NotifierProvider<AccountsMode, bool>(
  AccountsMode.new,
);

/// This device's profile ID, created and stored on first use.
String ensureLocalProfileId(SharedPreferences prefs) {
  final existing = prefs.get(localProfileIdKey);
  if (existing is String && existing.isNotEmpty) return existing;
  final random = Random.secure();
  final id = [
    for (var i = 0; i < 16; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
  prefs.setString(localProfileIdKey, id);
  return id;
}

// @MX:WARN: [AUTO] Reads and writes SharedPreferences' in-memory values synchronously; no await between the
// read and the write, so two writers never drop each other's change. setString persists in the background.
// @MX:REASON: SPEC-CHAT-004 spec.md §4 — an await between read and write would let a second add overwrite the first.
// @MX:SPEC: SPEC-CHAT-004 REQ-001, REQ-005, REQ-006, REQ-009, REQ-010
/// SPEC-CHAT-004 REQ-001: the conversation history in this device's SharedPreferences, one record per profile.
/// A record of a newer app version is hidden and never overwritten; meanwhile the conversation lives in
/// memory only (OD-6).
class DeviceConversationStore implements ConversationStore {
  DeviceConversationStore(this._prefs, this.profileId);

  final SharedPreferences _prefs;
  final String profileId;

  String get _key => '$chatHistoryKeyPrefix$profileId';

  // The last raw value decoded and what it read as, so an unchanged record is not decoded again (plan §A.0 6).
  String? _lastRaw;
  ChatRecordRead _last = const ChatRecordRead(ChatRecordState.none);

  /// The conversation while a newer record is hidden (memory only).
  var _memoryOnly = <StoredChatEntry>[];

  ChatRecordRead _read() {
    final value = _prefs.get(_key);
    final raw = value is String ? value : null;
    if (raw == null && value != null) {
      return const ChatRecordRead(ChatRecordState.broken);
    }
    if (raw != _lastRaw || raw == null) {
      _lastRaw = raw;
      _last = decodeChatRecord(raw);
    }
    return _last;
  }

  @override
  bool get hiddenNewerRecord => _read().state == ChatRecordState.newer;

  List<StoredChatEntry> get _current =>
      hiddenNewerRecord ? _memoryOnly : _read().entries;

  void _write(List<StoredChatEntry> entries) {
    if (hiddenNewerRecord) {
      _memoryOnly = entries;
      return;
    }
    final raw = encodeChatRecord(profileId, entries);
    _prefs.setString(_key, raw);
    _lastRaw = raw;
    _last = ChatRecordRead(ChatRecordState.current, List.unmodifiable(entries));
  }

  @override
  List<StoredChatEntry> get entries => List.unmodifiable(_current);

  @override
  void add(StoredChatEntry entry) =>
      _write(appendForStorage(_current, entry, profileId: profileId));

  @override
  void update(StoredChatEntry entry) {
    final replaced = replaceForStorage(_current, entry, profileId: profileId);
    if (replaced != null) _write(replaced);
  }

  @override
  void remove(String id) => removeMany([id]);

  @override
  void removeMany(Iterable<String> ids) {
    final gone = ids.toSet();
    final current = _current;
    final kept = [
      for (final e in current)
        if (!gone.contains(e.id)) e,
    ];
    if (kept.length != current.length) _write(kept);
  }

  /// SPEC-AUTH-001 design.md §9.4: this profile's record only; another account's kept record stays hidden.
  @override
  void clear() {
    _prefs.remove(_key);
    _memoryOnly = [];
    _lastRaw = null;
    _last = const ChatRecordRead(ChatRecordState.none);
  }

  @override
  bool purge(DateTime now, ChatRetention retention) {
    // A hidden record cannot be read, so its retention is not applied (OD-6); the memory-only one is.
    final current = _current;
    final kept = entriesToKeep(current, now, retention);
    if (kept.length == current.length) return false;
    _write(kept);
    return true;
  }

  @override
  void purgeOtherProfiles() {
    for (final key in _prefs.getKeys().toList()) {
      if (key.startsWith(chatHistoryKeyPrefix) && key != _key) {
        _prefs.remove(key);
      }
    }
  }

  @override
  ChatArchive exportAll() => ChatArchive(
    schemaVersion: chatSchemaVersion,
    profileId: profileId,
    entries: [for (final e in _current) e.toJson()],
  );

  @override
  bool importAll(
    ChatArchive archive, {
    required DateTime now,
    required ChatRetention retention,
  }) {
    final merged = importForStorage(
      _current,
      archive,
      profileId: profileId,
      now: now,
      retention: retention,
    );
    if (merged == null) return false;
    _write(merged);
    return true;
  }
}

/// S1: what app start does once, after the first frame — profile ID and the retention.
/// Called by `main()`; tests call it to "start the app" (widget tests never run `main()`).
void startChatHistory(ProviderContainer container) =>
    container.read(chatHistoryProvider).start();
