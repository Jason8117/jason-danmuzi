import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../shell/navigation.dart';
import '../../application/calls_controller.dart';
import 'chat_call_transcript.dart';

/// SPEC-CHAT-001 REQ-020: a task created from the conversation, kept current by the task list (and its live
/// channel). SPEC-CHAT-002 REQ-008 / REQ-009: its call text and [통화 끊기] sit under the card; approvals go to
/// the conversation's slot, not here.
class ChatTaskStatusCard extends ConsumerWidget {
  const ChatTaskStatusCard({super.key, required this.entry, this.onHungUp});

  final ChatTaskStatus entry;

  /// The hang-up was accepted (the conversation's summary).
  final VoidCallback? onHungUp;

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
    final card = Padding(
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
    if (task == null) return card;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        card,
        ChatCallTranscript(
          task: task,
          trailing: task.status.isLiveCall
              ? _HangUpButton(taskId: task.id, onHungUp: onHungUp)
              : null,
        ),
      ],
    );
  }
}

/// SPEC-CHAT-002 REQ-009 (OD-11 (A)): the live call screen's hang-up, once, with no confirmation.
class _HangUpButton extends ConsumerStatefulWidget {
  const _HangUpButton({required this.taskId, this.onHungUp});

  final String taskId;
  final VoidCallback? onHungUp;

  @override
  ConsumerState<_HangUpButton> createState() => _HangUpButtonState();
}

class _HangUpButtonState extends ConsumerState<_HangUpButton> {
  bool _busy = false;

  Future<void> _hangUp() async {
    if (_busy) return;
    setState(() => _busy = true);
    final onHungUp = widget.onHungUp;
    final ok = await runWithFeedback(
      context,
      () => ref.read(callsControllerProvider.notifier).cancel(widget.taskId),
    );
    if (ok) onHungUp?.call();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return KeyedSubtree(
      key: Key('chat-hangup-${widget.taskId}'),
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.error,
          foregroundColor: scheme.onError,
        ),
        onPressed: _busy ? null : _hangUp,
        icon: _busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.call_end),
        label: const Text('통화 끊기'),
      ),
    );
  }
}
