import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';

/// SPEC-CHAT-001 REQ-001: the conversation history's store. App memory in this SPEC; SPEC-CHAT-004 overrides
/// it with the device adapter. In core so settings can clear it later without a feature-to-feature import.
final conversationStoreProvider = Provider<ConversationStore>(
  (ref) => MemoryConversationStore(),
);
