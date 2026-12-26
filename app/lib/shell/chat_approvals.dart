import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kolbi_core/kolbi_core.dart';

import '../features/assistant/conversation.dart';
import '../features/calls/application/calls_controller.dart';
import 'navigation.dart';
import '../core/chat/device_conversation_store.dart'
    show accountDataOwnerProvider;

// SPEC-CHAT-002 plan.md §A.1, design.md §2.1: which in-call approvals the conversation shows, in which order,
// and how the approval banner and the tasks tab bring one there. In the shell, so the calls, inbox and
// assistant features never import each other (SHELL-001 REQ-018).

/// The approval the user opened from a banner or a task row: (task ID, approval ID).
typedef ChatApprovalFocus = ({String taskId, String approvalId});

class ChatApprovalFocusController extends Notifier<ChatApprovalFocus?> {
  bool _announce = false;

  @override
  ChatApprovalFocus? build() {
    // SPEC-AUTH-001 AC-022 c: per account.
    ref.watch(accountDataOwnerProvider);
    return null;
  }

  void set(ChatApprovalFocus focus) {
    _announce = true;
    state = focus;
  }

  /// True once after [set]: the assistant announces the focused head even though it opens on it (N6).
  bool takeAnnounce() {
    final announce = _announce;
    _announce = false;
    return announce;
  }
}

/// Never cleared: the queue compares both IDs, so a finished focus matches nothing (design.md §2.1).
final chatApprovalFocusProvider =
    NotifierProvider<ChatApprovalFocusController, ChatApprovalFocus?>(
      ChatApprovalFocusController.new,
    );

/// The tasks with a status line in the conversation ("chat tasks"), as one comparable key.
final _chatTaskIdsProvider = Provider<String>(
  (ref) => ref.watch(
    conversationProvider.select(
      (s) => ([
        for (final e in s.entries)
          if (e is ChatTaskStatus) e.taskId,
      ]..sort()).join('\n'),
    ),
  ),
);

/// SPEC-SCHED-001 REQ-017: whether [taskId] has a status card in the conversation.
bool isChatTask(WidgetRef ref, String taskId) =>
    ref.read(_chatTaskIdsProvider).split('\n').contains(taskId);

// @MX:ANCHOR: [AUTO] The approvals the conversation answers: the slot, spoken commands, the banner and the
// expiry summary all read this one list.
// @MX:REASON: OD-4 (A) and OD-5 (A) live in chatApprovalQueue; a second, differently filtered list would let a
// banner and the slot disagree about which approval is in the conversation (REQ-001, REQ-011).
// @MX:SPEC: SPEC-CHAT-002 REQ-001
final chatApprovalQueueProvider = Provider<List<ChatApprovalItem>>((ref) {
  final tasks =
      ref.watch(callsControllerProvider).value?.values ?? const <CallTask>[];
  final ids = ref.watch(_chatTaskIdsProvider);
  return chatApprovalQueue(
    tasks,
    chatTaskIds: ids.isEmpty ? const {} : ids.split('\n').toSet(),
    focus: ref.watch(chatApprovalFocusProvider),
  );
});

/// A chat task is on a call (REQ-009: the answer to "끊어").
final chatLiveCallProvider = Provider<bool>((ref) {
  final ids = ref.watch(_chatTaskIdsProvider);
  if (ids.isEmpty) return false;
  final tasks = ref.watch(callsControllerProvider).value ?? const {};
  return ids.split('\n').any((id) => tasks[id]?.status.isLiveCall ?? false);
});

// @MX:ANCHOR: [AUTO] The one way the approval banner and the tasks tab bring an approval to the conversation.
// @MX:REASON: OD-3 / REQ-010 / REQ-012 — the focus pair, the "이미 끝났어요" line and the move to the assistant
// must stay together; features call only this (they never import each other).
// @MX:SPEC: SPEC-CHAT-002 REQ-010
/// REQ-010 / REQ-012: answer [approvalId] of [taskId] in the conversation instead of the task screen. When it
/// already ended, the assistant opens and says so once.
void openApprovalInChat(
  WidgetRef ref,
  GoRouter router,
  String taskId,
  String approvalId,
) {
  final pending = ref
      .read(pendingApprovalsProvider)
      .any((p) => p.task.id == taskId && p.approval.id == approvalId);
  ref.read(chatApprovalFocusProvider.notifier).set((
    taskId: taskId,
    approvalId: approvalId,
  ));
  if (!pending) {
    ref.read(conversationProvider.notifier).say('그 승인 요청은 이미 끝났어요');
  }
  openAssistantForApproval(router);
}

/// Whether the conversation shows [approvalId] of [taskId] (a chat task's, or the focus pair).
bool isChatApproval(WidgetRef ref, String taskId, String approvalId) => ref
    .read(chatApprovalQueueProvider)
    .any((i) => i.taskId == taskId && i.approval.id == approvalId);

/// The approval's status now, or null when the task or the approval is gone.
ApprovalStatus? approvalStatusOf(
  WidgetRef ref,
  String taskId,
  String approvalId,
) => ref
    .read(taskProvider(taskId))
    ?.approvals
    .where((a) => a.id == approvalId)
    .firstOrNull
    ?.status;
