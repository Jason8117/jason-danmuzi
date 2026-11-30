import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';

import '../features/assistant/conversation.dart';
import '../features/calls/application/calls_controller.dart';

// SPEC-CHAT-002 plan.md §A.1, design.md §2.1: which in-call approvals the conversation shows, in which order,
// and how the approval banner and the tasks tab bring one there. In the shell, so the calls, inbox and
// assistant features never import each other (SHELL-001 REQ-018).

/// The approval the user opened from a banner or a task row: (task ID, approval ID).
typedef ChatApprovalFocus = ({String taskId, String approvalId});

class ChatApprovalFocusController extends Notifier<ChatApprovalFocus?> {
  bool _announce = false;

  @override
  ChatApprovalFocus? build() => null;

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
