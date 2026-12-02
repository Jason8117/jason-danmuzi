import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';

import '../core/clock.dart';
import '../features/calls/application/calls_controller.dart';

// The shell hands the task list to the tabs, so inbox, history and me never import features/calls
// (SPEC-SHELL-001 REQ-018). Every count comes from kolbi_core's groupTasks / groupHistory (REQ-013).

/// All tasks, newest first, with the loading and error states of the first load.
final taskListProvider = Provider<AsyncValue<List<CallTask>>>(
  (ref) => ref.watch(sortedTasksProvider),
);

/// Badge, tasks tab and today lists.
final taskGroupsProvider = Provider<TaskGroups>((ref) {
  final tasks =
      ref.watch(callsControllerProvider).value?.values ?? const <CallTask>[];
  return groupTasks(tasks, now: ref.watch(clockProvider)());
});

/// SPEC-SCHED-001 REQ-019: the scheduled tasks as the call-notice plan needs them, earliest first. Null while the
/// task list has no value (still loading, or failed without an earlier list): nothing is known, so nothing may be
/// cleared (sync audit 2 S-A).
final scheduledCallNoticesProvider = Provider<List<ScheduledCallNotice>?>((ref) {
  final list = ref.watch(callsControllerProvider);
  if (!list.hasValue) return null;
  final tasks = list.value?.values ?? const <CallTask>[];
  return [
    for (final t in tasks)
      if (t.status == TaskStatus.scheduled && t.callAt != null)
        ScheduledCallNotice(
          taskId: t.id,
          targetName: t.targetName,
          callAt: t.callAt!,
        ),
  ]..sort((a, b) {
    final at = a.callAt.compareTo(b.callAt);
    return at != 0 ? at : a.taskId.compareTo(b.taskId);
  });
});

/// The history tab's days.
final historyDaysProvider = Provider<List<HistoryDay>>((ref) {
  final tasks =
      ref.watch(callsControllerProvider).value?.values ?? const <CallTask>[];
  return groupHistory(tasks, now: ref.watch(clockProvider)());
});

/// Loads the list again, like the home screen's [다시 시도].
void reloadTasks(WidgetRef ref) => ref.invalidate(callsControllerProvider);

/// Pull-to-refresh.
Future<void> refreshTasks(WidgetRef ref) =>
    ref.read(callsControllerProvider.notifier).refresh();
