import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_settings.dart';
import 'device_conversation_store.dart';

/// SPEC-MEM-001 design.md §2.3: every carry line lives under this prefix, with the same owner as the conversation
/// record (`chatCarry.<account ID>`, or `chatCarry.<localProfileId>`).
const chatCarryKeyPrefix = 'chatCarry.';

/// The carry line of one owner in this device's SharedPreferences. Nothing else writes these keys.
class ChatCarryStore {
  ChatCarryStore(this._prefs, this.owner);

  final SharedPreferences _prefs;
  final String owner;

  String get _key => '$chatCarryKeyPrefix$owner';

  ConversationCarry? read() {
    final raw = _prefs.get(_key);
    if (raw is! String) return null;
    try {
      return ConversationCarry.fromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }

  void write(ConversationCarry carry) =>
      _prefs.setString(_key, jsonEncode(carry.toJson()));

  void clear() => _prefs.remove(_key);
}

/// The carry store of whoever's conversation shows (the same owner rule as [conversationStoreProvider]).
final chatCarryStoreProvider = Provider<ChatCarryStore>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final account = ref.watch(activeAccountProvider);
  return ChatCarryStore(prefs, account ?? ensureLocalProfileId(prefs));
});
