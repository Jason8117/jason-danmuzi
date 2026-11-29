import '../models/call_models.dart';
import '../tasks/task_steps.dart';
import 'task_kind.dart';

/// The id of reminder tasks (SPEC-ROUTINE-001 REQ-014, OD-9).
const kReminderKindId = 'reminder';

/// Reminder tasks: registered so a future occurrence task (F-ROUT-04) reads as a bell row, not an unknown kind.
/// The server adds no `kind` to call tasks in this SPEC, so nothing produces one yet.
class ReminderTaskKind implements TaskKindDescriptor {
  const ReminderTaskKind();

  @override
  String get id => kReminderKindId;

  @override
  bool get isKnown => true;

  @override
  String statusLabel(CallTask task) => task.status.label;

  @override
  Object? parseDetails(Map<String, dynamic> json) => null;

  @override
  List<TaskStep> steps(CallTask task) => const [];
}
