import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kolbi_core/kolbi_core.dart';

import '../features/assistant/conversation.dart';
import '../features/calls/application/calls_controller.dart';
import 'app_router.dart';
import 'chat_approvals.dart';
import 'navigation.dart';
import 'routine_feed.dart' show reminderListWait;
import 'task_feed.dart';
import '../core/chat/device_conversation_store.dart'
    show accountDataOwnerProvider;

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
  Set<String> build() {
    // SPEC-AUTH-001 AC-022 c: per account.
    ref.watch(accountDataOwnerProvider);
    return const {};
  }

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
  bool build() {
    ref.watch(accountDataOwnerProvider);
    return false;
  }

  void show() => state = true;

  void clear() => state = false;
}

final chatResultDotProvider = NotifierProvider<ChatResultDot, bool>(
  ChatResultDot.new,
);

/// REQ-007, REQ-009: a task card the conversation should bring into view and mark, once it is drawn; the chat
/// screen takes it and clears it.
class ChatScrollRequest extends Notifier<String?> {
  @override
  String? build() {
    ref.watch(accountDataOwnerProvider);
    return null;
  }

  void request(String taskId) => state = taskId;

  String? take() {
    final id = state;
    state = null;
    return id;
  }
}

final chatScrollRequestProvider = NotifierProvider<ChatScrollRequest, String?>(
  ChatScrollRequest.new,
);

/// The tasks with a status line in the conversation.
Set<String> chatTaskIdsOf(List<StoredChatEntry> entries) => {
  for (final e in entries)
    if (e is ChatTaskStatus) e.taskId,
};

/// REQ-005: the pinned line's numbers, from the same groups as the tasks tab and its badge.
final chatPinnedStatusProvider = Provider<ChatPinnedStatus>(
  (ref) => chatPinnedStatus(
    ref.watch(taskGroupsProvider),
    chatApprovalTaskIds: {
      for (final item in ref.watch(chatApprovalQueueProvider)) item.taskId,
    },
  ),
);

// @MX:ANCHOR: [AUTO] "그 업무로": the pinned line, its sheet rows and the scheduled-call notice all land here.
// @MX:REASON: REQ-007 / REQ-009 order — an approval takes the slot, a card in the history is scrolled to and marked,
// otherwise the task screen; a cold start does not wait for the list when the history already has the card.
// @MX:SPEC: SPEC-CHAT-003 REQ-007, REQ-009
/// Goes to [taskId] from the conversation's point of view. [listWait] bounds the wait for the task list (a cold
/// start); with the list known it does not wait.
Future<void> showTaskInChat(
  ProviderContainer container,
  String taskId, {
  Duration listWait = reminderListWait,
}) async {
  final router = container.read(routerProvider);
  final inChat = chatTaskIdsOf(container.read(conversationProvider).entries)
      .contains(taskId);
  if (inChat) {
    openAssistant(router, text: true);
    container.read(chatScrollRequestProvider.notifier).request(taskId);
  }
  final known = container.read(callsControllerProvider);
  Map<String, CallTask>? list;
  if (known.hasValue && !known.isLoading) {
    list = known.value;
  } else {
    try {
      list = await container
          .read(callsControllerProvider.future)
          .timeout(listWait);
    } catch (_) {
      list = null;
    }
  }
  final task = list?[taskId];
  final approval = task == null || task.status.isTerminal
      ? null
      : task.pendingApproval;
  if (approval != null) {
    container.read(chatApprovalFocusProvider.notifier).set((
      taskId: taskId,
      approvalId: approval.id,
    ));
    openAssistantForApproval(router);
    return;
  }
  if (!inChat) openTask(router, taskId);
}

/// [showTaskInChat] from a widget.
Future<void> showTaskInChatFrom(WidgetRef ref, String taskId) =>
    showTaskInChat(ProviderScope.containerOf(ref.context), taskId);

/// REQ-008 (OD-8 (A)): a task made outside the conversation also gets its status line and summary there.
void recordTaskInChat(WidgetRef ref, CallTask task) => ref
    .read(conversationProvider.notifier)
    .recordTask(
      taskId: task.id,
      targetName: task.targetName,
      scheduledAt: task.status == TaskStatus.scheduled ? task.callAt : null,
      person: task.targetKind == TargetKind.person,
    );

/// REQ-010: finished chat tasks while the conversation is not on top get the dot and the "새 결과 N" list. Called
/// by the tab shell whenever the task list or the location changes.
void trackChatResults(
  WidgetRef ref,
  Map<String, CallTask>? before,
  Map<String, CallTask> after,
  GoRouter router,
) {
  final ids = chatTaskIdsOf(ref.read(conversationProvider).entries);
  final unseen = ref.read(chatUnseenResultsProvider.notifier);
  // Gone from the store or from the history: off the list.
  unseen.retainOnly({
    for (final id in ids)
      if (after.containsKey(id)) id,
  });
  if (ref.read(chatUnseenResultsProvider).isEmpty &&
      ref.read(chatResultDotProvider)) {
    ref.read(chatResultDotProvider.notifier).clear();
  }
  if (before == null || isChatOnTop(router)) return;
  for (final id in ids) {
    final was = before[id];
    final now = after[id];
    if (was != null &&
        !was.status.isTerminal &&
        now != null &&
        now.status.isTerminal) {
      unseen.add(id);
      ref.read(chatResultDotProvider.notifier).show();
    }
  }
}
