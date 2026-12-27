import 'dart:math';

import 'package:meta/meta.dart';

import 'sensitive_memory.dart';

// SPEC-MEM-001 design.md §2.4 (OD-1, OD-3, OD-4, OD-5 (A)): the user's saved facts. They live only on this phone,
// under one key per owner (`memory.<owner>`), and go to the server only inside an intake or a run body.

/// OD-4 (A): at most this many facts.
const memoryItemLimit = 50;

/// A fact's length in characters.
const memoryTextChars = 100;

/// design.md §3.4: a run takes at most this many (the intake's `memoryUsed`).
const memoryRunItems = 10;

/// The four categories (OD-4 (A): no number category).
enum MemoryCategory {
  // ignore: constant_identifier_names
  about_me('나에 대해', usedInSearch: false),
  places('자주 가는 곳', usedInSearch: true),
  people('사람 호칭', usedInSearch: false),
  preferences('말투와 선호', usedInSearch: true);

  const MemoryCategory(this.label, {required this.usedInSearch});

  final String label;

  /// OD-10 (A): the server lets only these reach a search query; the others it blocks.
  final bool usedInSearch;

  String get wire => name;

  static MemoryCategory? parse(Object? value) =>
      values.where((c) => c.wire == value).firstOrNull;
}

/// Where a fact came from.
enum MemorySource {
  told('말로 기억함'),
  noticed('대화에서 알아챔'),
  typed('직접 입력');

  const MemorySource(this.label);
  final String label;

  static MemorySource? parse(Object? value) =>
      values.where((s) => s.name == value).firstOrNull;
}

@immutable
class MemoryItem {
  MemoryItem({
    required this.id,
    required this.category,
    required this.text,
    required this.source,
    required DateTime createdAt,
    required DateTime updatedAt,
    DateTime? lastUsedAt,
  }) : createdAt = createdAt.toUtc(),
       updatedAt = updatedAt.toUtc(),
       lastUsedAt = lastUsedAt?.toUtc();

  final String id;
  final MemoryCategory category;
  final String text;
  final MemorySource source;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastUsedAt;

  /// Null for anything that is not a valid stored fact (a newer rule that refuses it included).
  static MemoryItem? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final text = json['text'];
    final category = MemoryCategory.parse(json['category']);
    final source = MemorySource.parse(json['source']);
    DateTime? at(Object? v) => v is String ? DateTime.tryParse(v) : null;
    final created = at(json['createdAt']);
    final updated = at(json['updatedAt']);
    if (id is! String || id.isEmpty || text is! String) return null;
    if (category == null ||
        source == null ||
        created == null ||
        updated == null) {
      return null;
    }
    if (memoryTextRejection(text) != null) return null;
    return MemoryItem(
      id: id,
      category: category,
      text: text,
      source: source,
      createdAt: created,
      updatedAt: updated,
      lastUsedAt: at(json['lastUsedAt']),
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'category': category.wire,
    'text': text,
    'source': source.name,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    if (lastUsedAt case final at?) 'lastUsedAt': at.toIso8601String(),
  };

  MemoryItem _copy({
    MemoryCategory? category,
    String? text,
    DateTime? updatedAt,
    DateTime? lastUsedAt,
  }) => MemoryItem(
    id: id,
    category: category ?? this.category,
    text: text ?? this.text,
    source: source,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    lastUsedAt: lastUsedAt ?? this.lastUsedAt,
  );

  @override
  bool operator ==(Object other) =>
      other is MemoryItem &&
      other.id == id &&
      other.category == category &&
      other.text == text &&
      other.source == source &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt &&
      other.lastUsedAt == lastUsedAt;

  @override
  int get hashCode =>
      Object.hash(id, category, text, source, createdAt, updatedAt, lastUsedAt);
}

/// design.md §2.4: the whole stored state of one owner.
@immutable
class MemoryState {
  const MemoryState({this.enabled = true, this.items = const []});

  static const version = 1;

  /// OD-5 (A): off sends nothing and suggests nothing; the items stay.
  final bool enabled;
  final List<MemoryItem> items;

  /// Anything else than a version-1 state reads as an empty, enabled one; broken items are skipped.
  static MemoryState fromJson(Object? json) {
    if (json is! Map || json['version'] != version) return const MemoryState();
    final items = json['items'];
    return MemoryState(
      enabled: json['enabled'] != false,
      items: [
        if (items is List)
          for (final item in items) ?MemoryItem.fromJson(item),
      ].take(memoryItemLimit).toList(growable: false),
    );
  }

  Map<String, Object?> toJson() => {
    'version': version,
    'enabled': enabled,
    'items': [for (final i in items) i.toJson()],
  };

  MemoryItem? byId(String id) => items.where((i) => i.id == id).firstOrNull;

  /// design.md §2.4: inside a category, the newest update first.
  List<MemoryItem> inCategory(MemoryCategory category) =>
      items.where((i) => i.category == category).toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
}

/// Why a fact was not saved (design.md §2.4).
enum MemoryRejection { sensitive, full, empty, tooLong }

/// What [MemoryStore.add] and [MemoryStore.update] did.
sealed class MemoryChange {
  const MemoryChange();
}

final class MemorySaved extends MemoryChange {
  const MemorySaved(this.item);
  final MemoryItem item;
}

final class MemoryRejected extends MemoryChange {
  const MemoryRejected(this.reason);
  final MemoryRejection reason;
}

/// The rule every saved text passes again in code (REQ-013, OD-4 (A)); null when it may be saved.
MemoryRejection? memoryTextRejection(String text) {
  final t = text.trim();
  if (t.isEmpty) return MemoryRejection.empty;
  if (t.runes.length > memoryTextChars) return MemoryRejection.tooLong;
  if (sensitiveMemoryReason(t) != null) return MemoryRejection.sensitive;
  return null;
}

String _newId() {
  final random = Random.secure();
  return [
    for (var i = 0; i < 16; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

// @MX:ANCHOR: [AUTO] The memory port: the device adapter, the test fake and every save path go through it.
// @MX:REASON: SPEC-MEM-001 design.md §2.4: the sensitive check, the 50 / 100 limits and OD-5 live here once, so no
// screen can save a fact the rules refuse.
// @MX:SPEC: SPEC-MEM-001 REQ-008
/// The memory store port. Adapters only read and write the whole state ([load] / [save]).
abstract class MemoryStore {
  MemoryState load();
  void save(MemoryState state);

  MemoryState get state => load();

  MemoryChange add({
    required MemoryCategory category,
    required String text,
    required MemorySource source,
    required DateTime at,
  }) {
    final current = load();
    final t = text.trim();
    if (memoryTextRejection(t) case final reason?)
      return MemoryRejected(reason);
    if (current.items.length >= memoryItemLimit) {
      return const MemoryRejected(MemoryRejection.full);
    }
    final item = MemoryItem(
      id: _newId(),
      category: category,
      text: t,
      source: source,
      createdAt: at,
      updatedAt: at,
    );
    save(
      MemoryState(enabled: current.enabled, items: [...current.items, item]),
    );
    return MemorySaved(item);
  }

  /// Null when there is no such fact.
  MemoryChange? update(
    String id, {
    String? text,
    MemoryCategory? category,
    required DateTime at,
  }) {
    final current = load();
    final item = current.byId(id);
    if (item == null) return null;
    final t = text?.trim();
    if (t != null) {
      if (memoryTextRejection(t) case final reason?)
        return MemoryRejected(reason);
    }
    final next = item._copy(category: category, text: t, updatedAt: at);
    save(
      MemoryState(
        enabled: current.enabled,
        items: [for (final i in current.items) i.id == id ? next : i],
      ),
    );
    return MemorySaved(next);
  }

  bool remove(String id) {
    final current = load();
    if (current.byId(id) == null) return false;
    save(
      MemoryState(
        enabled: current.enabled,
        items: [
          for (final i in current.items)
            if (i.id != id) i,
        ],
      ),
    );
    return true;
  }

  /// OD-5 (A): "모든 기억 지우기"; the switch stays where it was.
  void clear() => save(MemoryState(enabled: load().enabled));

  void setEnabled(bool enabled) =>
      save(MemoryState(enabled: enabled, items: load().items));

  void markUsed(Iterable<String> ids, DateTime at) {
    final used = ids.toSet();
    final current = load();
    if (!current.items.any((i) => used.contains(i.id))) return;
    save(
      MemoryState(
        enabled: current.enabled,
        items: [
          for (final i in current.items)
            used.contains(i.id) ? i._copy(lastUsedAt: at) : i,
        ],
      ),
    );
  }
}

/// A store held in memory (tests, and a server without the feature never writes anything).
class InMemoryMemoryStore extends MemoryStore {
  InMemoryMemoryStore([this._state = const MemoryState()]);

  MemoryState _state;

  @override
  MemoryState load() => _state;

  @override
  void save(MemoryState state) => _state = state;
}

Map<String, Object?> _wireItem(MemoryItem i) => {
  'id': i.id,
  'category': i.category.wire,
  'text': i.text,
};

/// design.md §3.2: the intake's `memory` — every fact while memory is on; null (no key at all) when it is off.
List<Map<String, Object?>>? memoryForIntake(MemoryState state) =>
    state.enabled ? [for (final i in state.items) _wireItem(i)] : null;

/// The facts the intake said it used, in store order (none while memory is off), [memoryRunItems] at most.
List<MemoryItem> memoryUsedItems(MemoryState state, List<String> ids) {
  if (!state.enabled || ids.isEmpty) return const [];
  final wanted = ids.toSet();
  return state.items
      .where((i) => wanted.contains(i.id))
      .take(memoryRunItems)
      .toList();
}

/// design.md §3.4: the run body's `memory` — only the used facts.
List<Map<String, Object?>> memoryForRun(List<MemoryItem> used) => [
  for (final i in used) _wireItem(i),
];
