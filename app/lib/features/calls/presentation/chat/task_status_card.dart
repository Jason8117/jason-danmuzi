import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../shell/navigation.dart';
import '../../application/calls_controller.dart';

/// SPEC-CHAT-001 REQ-020: a task created from the conversation, kept current by the task list (and its live
/// channel). No transcript and no approvals here (SPEC-CHAT-002).
class ChatTaskStatusCard extends ConsumerWidget {
  const ChatTaskStatusCard({super.key, required this.entry});

  final ChatTaskStatus entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final list = ref.watch(callsControllerProvider);
    final task = ref.watch(taskProvider(entry.taskId));
    final Widget body;
    if (task != null) {
      final step = taskSteps(task)
          .where((s) => s.state == TaskStepState.current)
          .firstOrNull;
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(task.targetName, style: theme.textTheme.titleSmall),
              StatusChip(
                task.status,
                needsApproval: task.pendingApproval != null,
              ),
            ],
          ),
          if (step != null) ...[
            const SizedBox(height: AppSpace.xs),
            Text('${step.id.label} · ${step.description}', style: muted),
          ],
        ],
      );
    } else {
      body = Text(switch (list) {
        AsyncValue(hasValue: true) => '${entry.targetName} — 지워진 업무예요',
        AsyncError() => '상태를 불러오지 못했어요',
        _ => '불러오는 중',
      }, style: theme.textTheme.bodyLarge);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Card(
        key: Key('chat-task-${entry.taskId}'),
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.md,
            AppSpace.sm,
            AppSpace.md,
          ),
          child: Row(
            children: [
              Expanded(child: body),
              if (task != null)
                TextButton(
                  key: Key('chat-task-detail-${entry.taskId}'),
                  onPressed: () => openTask(GoRouter.of(context), task.id),
                  child: const Text('자세히 보기'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
