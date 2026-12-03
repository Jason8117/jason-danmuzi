import 'package:flutter_riverpod/flutter_riverpod.dart';

// SPEC-CHAT-003 design.md §1: the chat tab's shell state — what the tab bar and the conversation share. In the
// shell, so the assistant, calls and routines features never import each other (SHELL-001 REQ-018).

/// REQ-001 (e): bumps each time the already selected chat tab is tapped again; the conversation scrolls to its
/// newest line.
class ChatTabReselect extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final chatTabReselectProvider = NotifierProvider<ChatTabReselect, int>(
  ChatTabReselect.new,
);

/// REQ-010: chat tasks that finished while the conversation was not on top, in memory only (never stored).
class ChatUnseenResults extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void add(String taskId) {
    if (!state.contains(taskId)) state = {...state, taskId};
  }

  void remove(String taskId) {
    if (state.contains(taskId)) state = {...state}..remove(taskId);
  }

  void retainOnly(Set<String> taskIds) {
    final kept = state.intersection(taskIds);
    if (kept.length != state.length) state = kept;
  }
}

final chatUnseenResultsProvider =
    NotifierProvider<ChatUnseenResults, Set<String>>(ChatUnseenResults.new);

/// REQ-010: the chat tab's dot ("대화, 새 결과 있음"); it goes once the conversation is on top, while the
/// "새 결과 N" button keeps counting [chatUnseenResultsProvider] until each card is seen.
class ChatResultDot extends Notifier<bool> {
  @override
  bool build() => false;

  void show() => state = true;

  void clear() => state = false;
}

final chatResultDotProvider = NotifierProvider<ChatResultDot, bool>(
  ChatResultDot.new,
);
