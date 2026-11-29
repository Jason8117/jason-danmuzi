import 'chat_entries.dart';

// SPEC-CHAT-001 REQ-001: the conversation history's one source of truth. The port takes stored entries only,
// so a pending card cannot be written to a store by construction. SPEC-CHAT-004 widens the port (remove
// many, clear, purge, export/import, change signal) and adds the device adapter.

abstract interface class ConversationStore {
  /// Every stored entry, in the order added. Read synchronously; unmodifiable.
  List<StoredChatEntry> get entries;

  /// Appends one entry.
  void add(StoredChatEntry entry);

  /// Removes the entry with [id]; nothing happens when there is none.
  void remove(String id);
}

/// App memory only: the conversation survives closing the assistant, not restarting the app.
class MemoryConversationStore implements ConversationStore {
  final _entries = <StoredChatEntry>[];

  @override
  List<StoredChatEntry> get entries => List.unmodifiable(_entries);

  @override
  void add(StoredChatEntry entry) => _entries.add(entry);

  @override
  void remove(String id) => _entries.removeWhere((e) => e.id == id);
}
