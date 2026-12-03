import 'package:meta/meta.dart';

import '../tasks/task_groups.dart';

/// SPEC-CHAT-003 REQ-005: the numbers of the chat tab's pinned status line.
@immutable
class ChatPinnedStatus {
  const ChatPinnedStatus({
    required this.approvals,
    required this.ongoing,
    required this.scheduled,
    this.earliestScheduled,
    this.singleTaskId,
  });

  /// 승인 대기: the tasks tab's approval group plus chat approvals of tasks not in it, each task once.
  final int approvals;
  final int ongoing;
  final int scheduled;

  /// The soonest scheduled call time (UTC), or null.
  final DateTime? earliestScheduled;

  /// The task's id when exactly one task is counted; the line then opens that task (REQ-007).
  final String? singleTaskId;

  int get total => approvals + ongoing + scheduled;

  /// Nothing to show: the line is not drawn (OD-7 (A)).
  bool get isEmpty => total == 0;
}

// @MX:NOTE: [AUTO] Built on groupTasks so the pinned line, the tasks tab and its badge always agree (AC-005).
// @MX:SPEC: SPEC-CHAT-003 REQ-005
/// The pinned line from [groups]. [chatApprovalTaskIds] are the tasks of the chat approval queue; one that is
/// already in the approval group is not counted again.
ChatPinnedStatus chatPinnedStatus(
  TaskGroups groups, {
  Set<String> chatApprovalTaskIds = const {},
}) {
  final approvalIds = {for (final t in groups.approvals) t.id};
  final extra = chatApprovalTaskIds.difference(approvalIds);
  final ids = {
    ...approvalIds,
    ...extra,
    for (final t in groups.ongoing) t.id,
    for (final t in groups.scheduled) t.id,
  };
  DateTime? earliest;
  for (final t in groups.scheduled) {
    final at = t.callAt;
    if (at != null && (earliest == null || at.isBefore(earliest))) {
      earliest = at;
    }
  }
  return ChatPinnedStatus(
    approvals: approvalIds.length + extra.length,
    ongoing: groups.ongoing.length,
    scheduled: groups.scheduled.length,
    earliestScheduled: earliest,
    singleTaskId: ids.length == 1 ? ids.single : null,
  );
}
