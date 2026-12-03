import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/clock.dart';
import '../../../../shell/chat_cards.dart' show ChatTaskActions;
import '../../../../shell/navigation.dart';
import '../../../../shell/server_info.dart';
import '../../application/calls_controller.dart';
import 'chat_call_transcript.dart';
import 'schedule_time_sheet.dart';
import 'task_result_block.dart';

/// SPEC-SCHED-001 REQ-016: the answers of the schedule card's buttons.
const scheduleStartedLine = '이미 전화를 걸기 시작했어요';
const rescheduleNetworkLine = '연결이 안 돼 바꾸지 못했어요. 다시 해 주세요';
const cancelScheduleNetworkLine = '연결이 안 돼 취소하지 못했어요. 다시 해 주세요';
const scheduleCanceledLine = '예약을 취소했어요. 전화는 걸지 않아요';
const scheduleHungUpLine = '이미 전화를 걸기 시작해서 통화를 끊었어요';
const scheduleEndedLine = '이미 통화가 끝났어요';

/// SPEC-CHAT-001 REQ-020: a task created from the conversation, kept current by the task list (and its live
/// channel). SPEC-CHAT-002 REQ-008 / REQ-009: its call text and [통화 끊기]; approvals go to the slot.
///
/// SPEC-CHAT-005 design.md §4: one card through the task's life — a header (title, number, status chip, wave and
/// elapsed time while on the call), the step while preparing, the transcript window and buttons while on the
/// call, the result mark, call time, [다시 걸기] and [자세히 보기] once it ended, and the result bubble under it.
/// It reads only [chatTaskCardOf]; nothing it shows is stored.
class ChatTaskStatusCard extends ConsumerStatefulWidget {
  const ChatTaskStatusCard({
    super.key,
    required this.entry,
    required this.actions,
  });

  final ChatTaskStatus entry;
  final ChatTaskActions actions;

  @override
  ConsumerState<ChatTaskStatusCard> createState() => _ChatTaskStatusCardState();
}

class _ChatTaskStatusCardState extends ConsumerState<ChatTaskStatusCard> {
  Timer? _tick;

  // @MX:NOTE: [AUTO] A one-second timer only while on the call with a connection time, so an idle conversation
  // schedules nothing; each tick reads the app clock again (design.md §1.2, plan.md R3).
  void _syncTick(CallTask? task) {
    final ticking =
        task != null && task.status.isLiveCall && task.connectedAt != null;
    if (ticking && _tick == null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!ticking && _tick != null) {
      _tick!.cancel();
      _tick = null;
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final actions = widget.actions;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final list = ref.watch(callsControllerProvider);
    final task = ref.watch(taskProvider(entry.taskId));
    _syncTick(task);
    if (task == null) {
      return _frame(
        context,
        attention: false,
        child: Text(switch (list) {
          AsyncValue(hasValue: true) => '${entry.targetName} — 지워진 업무예요',
          AsyncError() => '상태를 불러오지 못했어요',
          _ => '불러오는 중',
        }, style: theme.textTheme.bodyLarge),
      );
    }
    final model = chatTaskCardOf(task, ref.read(clockProvider)());
    final approval = task.pendingApproval;
    final chatApproval =
        approval != null &&
        !task.status.isTerminal &&
        actions.isChatApproval(task.id);
    final step = model.phase == ChatTaskPhase.preparing
        ? taskSteps(task)
              .where((s) => s.state == TaskStepState.current)
              .firstOrNull
        : null;
    final detail = TextButton(
      key: Key('chat-task-detail-${task.id}'),
      onPressed: () => openTask(GoRouter.of(context), task.id),
      child: const Text('자세히 보기'),
    );
    final live = model.phase == ChatTaskPhase.live;
    final ended = model.phase == ChatTaskPhase.ended;
    final scheduled = model.phase == ChatTaskPhase.scheduled;
    final now = ref.read(clockProvider)();
    final callAt = task.callAt;
    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.call_rounded, size: 18, color: scheme.primary),
          ),
        ),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(model.title, style: theme.textTheme.titleSmall),
                  // The number is a field the app holds, so it is a chip span of itself (REQ-018).
                  KolbiLinkedText(
                    model.subtitle,
                    entities: [
                      ChatEntity(
                        kind: ChatEntityKind.phone,
                        start: 0,
                        end: model.subtitle.length,
                        value: model.subtitle,
                      ),
                    ],
                    onTap: actions.onEntity,
                    style: muted,
                  ),
                ],
              ),
              StatusChip(task.status, needsApproval: approval != null),
              if (live) const KolbiCallWave(),
              if (model.elapsed case final elapsed?)
                Semantics(
                  label: '통화 시간 ${_spoken(elapsed)}',
                  excludeSemantics: true,
                  child: Text(elapsed, style: theme.textTheme.labelLarge),
                ),
            ],
          ),
        ),
      ],
    );
    final card = _frame(
      context,
      attention: chatApproval,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          if (step != null) ...[
            const SizedBox(height: AppSpace.xs),
            Text('${step.id.label} · ${step.description}', style: muted),
          ],
          // SPEC-SCHED-001 REQ-016: when it will call; whether this server places it; the quiet-hours line.
          if (scheduled && callAt != null) ...[
            const SizedBox(height: AppSpace.xs),
            Text(
              '${scheduledLabel(callAt, now: now)}에 걸 예정',
              key: Key('chat-task-scheduled-${task.id}'),
              style: theme.textTheme.bodyLarge,
            ),
            Text(
              (currentServerInfo(ref)?.has('scheduled_calls') ?? false)
                  ? '앱을 닫아도 정한 시각에 걸려요'
                  : '이 서버는 지금 예약 전화를 걸지 않아요',
              style: muted,
            ),
            if (quietHourOf(callAt) case final quiet?)
              Text(quiet.line, style: muted),
          ],
          if (ended &&
              (model.resultLabel != null || model.duration != null)) ...[
            const SizedBox(height: AppSpace.sm),
            Wrap(
              spacing: AppSpace.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (model.resultLabel case final label?)
                  StatusChip.category(switch (model.resultTone) {
                    ChatResultTone.positive => StatusCategory.done,
                    ChatResultTone.critical => StatusCategory.failed,
                    _ => StatusCategory.waiting,
                  }, label),
                if (model.duration case final duration?)
                  Text(duration, style: muted),
              ],
            ),
          ],
          // SPEC-SRV-001 REQ-023: why a failed call failed, under the result label.
          if (ended && model.reasonText != null) ...[
            const SizedBox(height: AppSpace.xs),
            Text(
              model.reasonText!,
              key: Key('chat-task-reason-${task.id}'),
              style: muted,
            ),
          ],
          ChatCallTranscript(
            task: task,
            lineBuilder: (context, line, style) => Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4, right: 4),
                    child: Icon(
                      Icons.graphic_eq,
                      size: 12,
                      color: style?.color ?? scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Flexible(
                  child: KolbiLinkedText(
                    line.text,
                    entities: actions.entitiesFor(line.text),
                    onTap: actions.onEntity,
                    style: style,
                  ),
                ),
              ],
            ),
            trailing: live
                ? _HangUpButton(taskId: task.id, onHungUp: actions.onHungUp)
                : null,
          ),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: AppSpace.xs,
            children: [
              if (chatApproval)
                FilledButton.tonalIcon(
                  key: Key('chat-task-approval-${task.id}'),
                  onPressed: () => actions.goToApproval(task.id, approval.id),
                  icon: const Icon(Icons.arrow_downward_rounded),
                  label: const Text('승인하러 가기'),
                ),
              if (scheduled) ...[
                OutlinedButton(
                  key: const Key('chat-task-reschedule'),
                  onPressed: () => _reschedule(task),
                  child: const Text('시간 바꾸기'),
                ),
                TextButton(
                  key: const Key('chat-task-cancel-schedule'),
                  onPressed: () => _cancelSchedule(task),
                  child: const Text('취소'),
                ),
              ],
              if (ended)
                OutlinedButton(
                  key: Key('chat-task-redial-${task.id}'),
                  onPressed: () => actions.redial(PlanDraft.fromTask(task)),
                  child: const Text('다시 걸기'),
                ),
              detail,
            ],
          ),
        ],
      ),
    );
    final result = model.resultText;
    // SPEC-CHAT-003 REQ-011 (OD-3 (A)): the result block and the chips under the summary of a finished task.
    final block = ended && task.outcome != null
        ? TaskResultBlock(
            task: task,
            actions: actions,
            openDetail: () => openTask(GoRouter.of(context), task.id),
          )
        : null;
    if (result == null) {
      if (block == null) return card;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [card, const SizedBox(height: AppSpace.sm), block],
      );
    }
    final shown = maskCardNumbersForDisplay(result);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        card,
        // A long press here does nothing: the bubble belongs to the card and goes with it (REQ-016).
        GestureDetector(
          onLongPress: () {},
          excludeFromSemantics: true,
          child: KolbiChatBubble.assistant(
            shown,
            key: Key('chat-task-result-${task.id}'),
            entities: actions.entitiesFor(shown),
            onEntity: actions.onEntity,
          ),
        ),
        ?block,
      ],
    );
  }

  void _say(String text) => widget.actions.say?.call(text);

  /// [시간 바꾸기]: the time sheet, then one reschedule (REQ-016).
  Future<void> _reschedule(CallTask task) async {
    final calls = ref.read(callsControllerProvider.notifier);
    final picked = await showScheduleTimeSheet(
      context,
      now: ref.read(clockProvider)(),
      initial: task.callAt,
    );
    if (picked == null || !mounted) return;
    try {
      final moved = await calls.reschedule(task.id, picked);
      if (moved.callAt case final at?) {
        _say('${scheduledLabel(at, now: ref.read(clockProvider)())}에 걸도록 바꿨어요');
      }
    } on ApiException catch (error) {
      if (error.code == 'invalid_state') {
        _say(scheduleStartedLine);
        try {
          await calls.refresh();
        } catch (_) {}
      } else if (error.isNetwork) {
        _say(rescheduleNetworkLine);
      } else {
        _say(describeError(error));
      }
    } catch (error) {
      _say(describeError(error));
    }
  }

  /// [취소]: asks once, then cancels the schedule (REQ-016).
  Future<void> _cancelSchedule(CallTask task) async {
    final calls = ref.read(callsControllerProvider.notifier);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: const Text('예약한 전화를 취소할까요?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('닫기'),
          ),
          FilledButton(
            key: const Key('chat-task-cancel-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('예약 취소'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final result = await calls.cancel(task.id);
      // Sync audit 1 S1: the runner may have placed the call while the dialog was open; the server then
      // hangs it up (or cancels it before dialing). Say what actually happened.
      // Sync audit 2 N-2: a call that already ended before the cancel landed is said as such.
      _say(switch (result) {
        CallTask(status: TaskStatus.completed || TaskStatus.failed) =>
          scheduleEndedLine,
        CallTask(startedAt: _?) => scheduleHungUpLine,
        _ => scheduleCanceledLine,
      });
    } on ApiException catch (error) {
      if (error.code == 'invalid_state') {
        _say(scheduleStartedLine);
      } else {
        _say(error.isNetwork ? cancelScheduleNetworkLine : describeError(error));
      }
    } catch (error) {
      _say(describeError(error));
    }
  }

  Widget _frame(
    BuildContext context, {
    required bool attention,
    required Widget child,
  }) {
    final border = attention
        ? Theme.of(context).colorScheme.tone(CardTone.attention).accent
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Card(
        key: Key('chat-task-${widget.entry.taskId}'),
        margin: EdgeInsets.zero,
        shape: border == null
            ? null
            : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
                side: BorderSide(color: border, width: 2),
              ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.md,
            AppSpace.md,
            AppSpace.sm,
            AppSpace.sm,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// "1:46" → "1분 46초".
String _spoken(String elapsed) {
  final parts = elapsed.split(':');
  final minutes = int.parse(parts[0]);
  final seconds = int.parse(parts[1]);
  return minutes == 0 ? '$seconds초' : '$minutes분 $seconds초';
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
