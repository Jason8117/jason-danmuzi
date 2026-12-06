import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'chat_card.dart';
import 'risk_chip.dart';

// SPEC-AGENT-001 design.md §7 (REQ-022): the run card in the conversation and the hand-off card. Pure widgets:
// every button is a callback; nothing is sent from here.

String _title(RunStatus status) => switch (status) {
  RunStatus.planning => '할 일 계획 중',
  RunStatus.awaitingPlanApproval => '할 일 계획',
  RunStatus.running ||
  RunStatus.awaitingConfirm ||
  RunStatus.waitingUser ||
  RunStatus.summarizing => '할 일 진행 중',
  RunStatus.completed => '할 일 끝남',
  RunStatus.failed => '할 일을 마치지 못했어요',
  RunStatus.canceled => '할 일 취소됨',
  RunStatus.refused => '콜비가 대신하지 않는 일이에요',
  RunStatus.unknown => '할 일',
};

String _stepState(RunStepStatus status) => switch (status) {
  RunStepStatus.pending => '대기',
  RunStepStatus.awaitingConfirm => '확인 대기',
  RunStepStatus.running => '하는 중',
  RunStepStatus.done => '끝남',
  RunStepStatus.failed => '실패',
  RunStepStatus.skipped => '하지 않음',
  RunStepStatus.refused => '거절됨',
  RunStepStatus.handoff => '직접 할 단계',
};

/// The run in the conversation: its steps with level chips, then [시작]/[취소] or the result and [기록 보기].
class RunCard extends StatelessWidget {
  const RunCard({
    super.key,
    required this.run,
    this.onStart,
    this.onCancel,
    this.onRecords,
    this.planChanged = false,
    this.busy = false,
  });

  final AgentRun run;

  /// [시작]: only while the plan waits (the screen sends the card's `planVersion`).
  final VoidCallback? onStart;
  final VoidCallback? onCancel;
  final VoidCallback? onRecords;

  /// AC-023d: the server answered `plan_changed`; this card shows the new plan.
  final bool planChanged;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final terminal = run.status.isTerminal;
    final summary = run.resultSummary;
    return Semantics(
      container: true,
      label: '할 일: ${_title(run.status)}',
      child: KolbiChatCard(
        title: _title(run.status),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (planChanged)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.sm),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    '계획이 바뀌었어요',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            Text(run.request, style: theme.textTheme.bodyMedium),
            const SizedBox(height: AppSpace.sm),
            for (final step in run.steps)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.sm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RiskChip(step.risk),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(step.purpose, style: theme.textTheme.bodyMedium),
                          if (runStepNote(step) case final note?)
                            Text(note, style: muted),
                          if (step.replanAfter)
                            Text(runReplanNote, style: muted),
                          if (step.previouslyDeclined)
                            Text('앞에서 하지 않기로 한 단계예요', style: muted),
                          if (run.status != RunStatus.awaitingPlanApproval)
                            Text(_stepState(step.status), style: muted),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (run.refusalMessage case final message?)
              Text(message, style: theme.textTheme.bodyMedium),
            if (terminal && summary != null) ...[
              const Divider(),
              Text(summary, style: theme.textTheme.bodyMedium),
            ],
            if (terminal && run.status != RunStatus.refused)
              Text('끝난 단계 ${run.doneSteps.length}개', style: muted),
          ],
        ),
        actions: [
          if (!terminal && onCancel != null)
            TextButton(
              onPressed: busy ? null : onCancel,
              child: const Text('취소'),
            ),
          if (terminal && onRecords != null)
            TextButton(onPressed: onRecords, child: const Text('기록 보기')),
          if (run.status == RunStatus.awaitingPlanApproval && onStart != null)
            FilledButton(
              onPressed: busy ? null : onStart,
              child: const Text('시작'),
            ),
        ],
      ),
    );
  }
}

/// design.md §7 `waiting_user`: a step the user does; the run goes on after [다 했어요].
class HandoffCard extends StatelessWidget {
  const HandoffCard({
    super.key,
    required this.message,
    this.onDone,
    this.onCancel,
    this.busy = false,
  });

  final String message;
  final VoidCallback? onDone;
  final VoidCallback? onCancel;
  final bool busy;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: '직접 할 단계: $message',
    child: KolbiChatCard(
      title: '이 단계는 직접 해 주세요',
      body: Text(message, style: Theme.of(context).textTheme.bodyMedium),
      actions: [
        TextButton(onPressed: busy ? null : onCancel, child: const Text('취소')),
        FilledButton(
          onPressed: busy ? null : onDone,
          child: const Text('다 했어요'),
        ),
      ],
    ),
  );
}
