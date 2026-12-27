import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../chat/device_conversation_store.dart';
import '../clock.dart';
import '../config/app_settings.dart';

/// SPEC-MEM-001 design.md §2.4 / §5.4: every owner's saved facts live under this prefix, with the same owner as the
/// conversation record (`memory.<account ID>`, or `memory.<localProfileId>`).
const memoryKeyPrefix = 'memory.';

/// The memory of one owner in this device's SharedPreferences (one JSON value, 256KB at most by the limits).
/// A record written by a newer app version is left alone: it reads as empty and is never overwritten.
class DeviceMemoryStore extends MemoryStore {
  DeviceMemoryStore(this._prefs, this.owner);

  final SharedPreferences _prefs;
  final String owner;

  String get _key => '$memoryKeyPrefix$owner';

  bool _newer = false;

  @override
  MemoryState load() {
    final raw = _prefs.get(_key);
    _newer = false;
    if (raw is! String) return const MemoryState();
    try {
      final json = jsonDecode(raw);
      if (json is Map &&
          json['version'] is int &&
          (json['version'] as int) > MemoryState.version) {
        _newer = true;
      }
      return MemoryState.fromJson(json);
    } on FormatException {
      return const MemoryState();
    }
  }

  @override
  void save(MemoryState state) {
    load();
    if (_newer) return;
    _prefs.setString(_key, jsonEncode(state.toJson()));
  }
}

/// The memory store of whoever's conversation shows (the same owner rule as the conversation and the carry).
final memoryStoreProvider = Provider<MemoryStore>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final account = ref.watch(activeAccountProvider);
  return DeviceMemoryStore(prefs, account ?? ensureLocalProfileId(prefs));
});

// @MX:NOTE: [AUTO] The screen-facing side of the memory port: every change goes through the store (which checks the
// sensitive rule and the limits) and the state is read back, so the memory screen and the chat lines agree.
// @MX:SPEC: SPEC-MEM-001 REQ-008
/// The current owner's memory, for the memory screen and the chat lines.
class MemoryController extends Notifier<MemoryState> {
  @override
  MemoryState build() => ref.watch(memoryStoreProvider).state;

  MemoryStore get _store => ref.read(memoryStoreProvider);
  DateTime get _now => ref.read(clockProvider)();

  T _apply<T>(T Function(MemoryStore store) change) {
    final result = change(_store);
    state = _store.state;
    return result;
  }

  MemoryChange add(
    MemoryCategory category,
    String text, {
    MemorySource source = MemorySource.typed,
  }) => _apply(
    (s) => s.add(category: category, text: text, source: source, at: _now),
  );

  MemoryChange? update(String id, {String? text, MemoryCategory? category}) =>
      _apply((s) => s.update(id, text: text, category: category, at: _now));

  bool remove(String id) => _apply((s) => s.remove(id));

  void clear() => _apply((s) => s.clear());

  void setEnabled(bool enabled) => _apply((s) => s.setEnabled(enabled));

  void markUsed(Iterable<String> ids) => _apply((s) => s.markUsed(ids, _now));
}

final memoryProvider = NotifierProvider<MemoryController, MemoryState>(
  MemoryController.new,
);
