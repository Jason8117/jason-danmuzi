import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../features/calls/application/calls_controller.dart';
import '../features/calls/presentation/call_detail_screen.dart';
import '../features/calls/presentation/widgets/call_task_tile.dart';

/// The headless kinds the shell registers at start (SPEC-SHELL-001 REQ-007): `call`, and `reminder`
/// (SPEC-ROUTINE-001 REQ-014).
final taskKindCatalogProvider = Provider<TaskKindCatalog>(
  (ref) => TaskKindCatalog()
    ..register(const CallTaskKind())
    ..register(const ReminderTaskKind()),
);

/// The screen half of each registered kind.
final taskKindPresentersProvider = Provider<TaskKindPresenters>(
  (ref) => TaskKindPresenters()
    ..register(const CallKindPresenter())
    ..register(const ReminderKindPresenter()),
);

/// How [task] is drawn: its kind's presenter, or the unknown-kind one (REQ-008).
TaskKindPresenter presenterForTask(WidgetRef ref, CallTask task) => ref
    .read(taskKindPresentersProvider)
    .presenterFor(ref.read(taskKindCatalogProvider).resolveTask(task));

/// The call kind: today's existing task row and the existing call detail screen.
class CallKindPresenter extends TaskKindPresenter {
  const CallKindPresenter();

  @override
  String get kindId => kCallKindId;

  @override
  IconData get icon => Icons.call_outlined;

  @override
  Widget buildRow(
    BuildContext context,
    CallTask task, {
    required VoidCallback onTap,
    Widget? trailing,
    String? subtitle,
  }) => CallTaskTile(
    task: task,
    onTap: onTap,
    trailing: trailing,
    subtitle: subtitle,
  );

  @override
  Widget buildDetail(BuildContext context, String taskId) =>
      CallDetailScreen(taskId: taskId);
}

/// The reminder kind (OD-9): a bell row; the routines themselves live in the tasks tab's 반복 group.
class ReminderKindPresenter extends TaskKindPresenter {
  const ReminderKindPresenter();

  @override
  String get kindId => kReminderKindId;

  @override
  IconData get icon => Icons.notifications_outlined;

  @override
  Widget buildRow(
    BuildContext context,
    CallTask task, {
    required VoidCallback onTap,
    Widget? trailing,
    String? subtitle,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: Card(
        key: const Key('kind-reminder-row'),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Row(
              children: [
                Icon(icon, color: theme.colorScheme.primary),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Text(
                    task.targetName,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                ?trailing,
                if (trailing == null)
                  Text(
                    subtitle ?? task.status.label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget buildDetail(BuildContext context, String taskId) => Scaffold(
    appBar: AppBar(),
    body: const MessageView(
      icon: Icons.notifications_outlined,
      title: '반복 알림은 업무 탭의 반복에서 볼 수 있어요',
      message: '업무 탭의 반복 묶음에서 알림을 켜고 끄거나 바꿀 수 있어요.',
    ),
  );
}

/// `/calls/:id`: the detail screen of the task's kind. Until the task is known (loading, or not found),
/// the call screen shows its own loading and not-found states.
class TaskDetailRoute extends ConsumerWidget {
  const TaskDetailRoute({super.key, required this.taskId});

  final String taskId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final task = ref.watch(taskProvider(taskId));
    final presenter = task == null
        ? const CallKindPresenter()
        : presenterForTask(ref, task);
    return presenter.buildDetail(context, taskId);
  }
}
