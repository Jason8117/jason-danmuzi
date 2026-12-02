// SPEC-CHAT-003 AC-005: the pinned status line's numbers come from the task groups (REQ-005).
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

import 'support/tasks.dart';

/// 2026-12-03 12:00 in Seoul.
final now = DateTime.utc(2026, 12, 3, 3);

ChatPinnedStatus statusOf(
  List<CallTask> tasks, {
  Set<String> chatApprovalTaskIds = const {},
}) => chatPinnedStatus(
  groupTasks(tasks, now: now),
  chatApprovalTaskIds: chatApprovalTaskIds,
);

void main() {
  test('no tasks: all zero and empty', () {
    final s = statusOf([]);
    expect((s.ongoing, s.approvals, s.scheduled), (0, 0, 0));
    expect(s.isEmpty, isTrue);
    expect(s.earliestScheduled, isNull);
    expect(s.singleTaskId, isNull);
  });

  test('ongoing 2, approval 1, scheduled 1 with the earliest call time', () {
    final s = statusOf([
      task(id: 'o1'),
      task(id: 'o2'),
      task(id: 'a', approvals: [approval()]),
      task(id: 's', status: 'scheduled', callAt: '2026-12-04T10:00:00+09:00'),
      task(id: 's2', status: 'scheduled', callAt: '2026-12-05T10:00:00+09:00'),
    ]);
    expect((s.ongoing, s.approvals, s.scheduled), (2, 1, 2));
    expect(s.earliestScheduled, DateTime.utc(2026, 12, 4, 1));
    expect(s.isEmpty, isFalse);
    expect(s.singleTaskId, isNull);
  });

  test('a chat approval of the same task is not counted twice', () {
    final s = statusOf(
      [
        task(id: 'a', approvals: [approval()]),
      ],
      chatApprovalTaskIds: {'a'},
    );
    expect(s.approvals, 1);
  });

  test('a chat approval of a task not in the groups still counts once', () {
    final s = statusOf([task(id: 'o')], chatApprovalTaskIds: {'x'});
    expect(s.approvals, 1);
    expect(s.ongoing, 1);
  });

  test('finished tasks only: all zero', () {
    final s = statusOf([
      task(id: 'd', status: 'completed', outcome: outcome()),
      task(id: 'f', status: 'failed', transcript: false),
    ]);
    expect(s.isEmpty, isTrue);
  });

  test('one task: singleTaskId is its id', () {
    expect(statusOf([task(id: 'only')]).singleTaskId, 'only');
    expect(
      statusOf(
        [
          task(id: 'only', approvals: [approval()]),
        ],
        chatApprovalTaskIds: {'only'},
      ).singleTaskId,
      'only',
    );
  });

  test('the approval count equals the tasks tab badge', () {
    final tasks = [
      task(id: 'a', approvals: [approval()]),
      task(id: 'b', status: 'awaiting_approval', transcript: false),
      task(id: 'c'),
    ];
    expect(statusOf(tasks).approvals, groupTasks(tasks, now: now).badgeCount);
  });
}
