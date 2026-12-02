import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import '../core/clock.dart';
import '../features/routines/alarms/notification_scheduler.dart';
import 'routine_feed.dart' show notificationSchedulerProvider;
import 'task_feed.dart';

// @MX:NOTE: [AUTO] SPEC-SCHED-001 REQ-019 (OD-3 (A)): its own path, apart from the routine reconcile, so a failed
// routine list read never stops call notices and each side replaces only its id range. It never asks for the
// notification permission; without it nothing is scheduled.
// @MX:SPEC: SPEC-SCHED-001
/// Keeps the device's scheduled-call notices equal to the scheduled tasks: whenever the task list (list read,
/// live stream, app start or resume) changes a scheduled task's id, time or name.
class ScheduledCallAlarms extends ConsumerStatefulWidget {
  const ScheduledCallAlarms({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ScheduledCallAlarms> createState() =>
      _ScheduledCallAlarmsState();
}

class _ScheduledCallAlarmsState extends ConsumerState<ScheduledCallAlarms> {
  String? _applied;
  Future<void> _queue = Future.value();

  static String _keyOf(List<ScheduledCallNotice> notices) => [
    for (final n in notices)
      '${n.taskId}|${n.callAt.toUtc().toIso8601String()}|${n.targetName}',
  ].join('\n');

  @override
  void initState() {
    super.initState();
    ref.listenManual<List<ScheduledCallNotice>?>(
      scheduledCallNoticesProvider,
      (_, next) => _sync(next),
      fireImmediately: true,
    );
  }

  void _sync(List<ScheduledCallNotice>? notices) {
    // Sync audit 2 S-A: an unknown list (loading, or offline at start) never replaces the device's notices.
    if (notices == null) return;
    final key = _keyOf(notices);
    if (key == _applied) return;
    final scheduler = ref.read(notificationSchedulerProvider);
    final now = ref.read(clockProvider)();
    // One replace at a time, in order. Sync audit 1 N1: the key counts as applied only after a successful
    // replace, so without permission or after a failure the next list change tries again.
    _queue = _queue.then((_) async {
      try {
        if (await scheduler.permission() != NotificationPermission.enabled) {
          return;
        }
        await scheduler.replaceCallNotices(
          callNoticePlanFor(notices, now: now),
        );
        _applied = key;
      } catch (_) {
        // Retried on the next change; never thrown at the screens.
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
