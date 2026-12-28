import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'chat_card.dart';
import 'memory_lines.dart';
import 'risk_chip.dart';
import 'run_confirm_card.dart';
import 'run_web.dart';

// SPEC-AGENT-001 design.md §7 (REQ-022): the run card in the conversation and the hand-off card. Pure widgets:
// every button is a callback; nothing is sent from here. Owner review 1 (2026-12-06): one run is one card — the
// plan, its progress, a step confirm or a hand-off and the result all change inside the same card.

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

/// The run in the conversation: its steps with level chips, then [시작]/[취소], a step confirm or a hand-off with
/// its own buttons, or the result and [기록 보기].
class RunCard extends StatelessWidget {
  const RunCard({
    super.key,
    required this.run,
    this.onStart,
    this.onCancel,
    this.onRecords,
    this.planChanged = false,
    this.busy = false,
    this.confirm,
    this.handoff,
    this.onOpenLink,
    this.memoryLines = const [],
  });

  final AgentRun run;

  /// SPEC-MEM-001 REQ-010 / OD-10: one "기억" line per saved fact the run took (plan and result alike).
  final List<String> memoryLines;

  /// [시작]: only while the plan waits (the screen sends the card's `planVersion`).
  final VoidCallback? onStart;
  final VoidCallback? onCancel;
  final VoidCallback? onRecords;

  /// AC-023d: the server answered `plan_changed`; this card shows the new plan.
  final bool planChanged;
  final bool busy;

  /// The step confirm waiting now, drawn inside this card with its buttons (they replace [취소]).
  final RunConfirmCard? confirm;

  /// The step the user does now, drawn inside this card with [취소]/[다 했어요].
  final HandoffCard? handoff;

  /// SPEC-WEB-001 REQ-020: a source link was tapped (an https address; the app opens it through url_opener).
  final ValueChanged<String>? onOpenLink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final terminal = run.status.isTerminal;
    final summary = run.resultSummary;
    final planning = run.status == RunStatus.awaitingPlanApproval;
    final confirm = this.confirm;
    final handoff = this.handoff;
    // SPEC-WEB-001: the web notes only show on runs that read the web.
    final web =
        run.comparison != null ||
        run.sources.isNotEmpty ||
        run.steps.any(isWebStepLine);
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
            if (memoryLines.isNotEmpty) ...[
              KolbiMemoryLines(memoryLines),
              const SizedBox(height: AppSpace.xs),
            ],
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
                          if (isWebStepLine(step))
                            RunWebStepLine(step: step)
                          else
                            Text(
                              step.purpose,
                              style: theme.textTheme.bodyMedium,
                            ),
                          if (planning && step.startPreview != null)
                            _StartContent(step.startPreview!),
                          if (planning)
                            if (runStepNote(step) case final note?)
                              Text(note, style: muted),
                          if (step.replanAfter)
                            Text(runReplanNote, style: muted),
                          if (step.previouslyDeclined)
                            Text('앞에서 하지 않기로 한 단계예요', style: muted),
                          if (step.loginLikely)
                            Text(runLoginNote, style: muted),
                          if (run.status != RunStatus.awaitingPlanApproval)
                            Text(
                              isWebStepLine(step)
                                  ? runWebStepState(run, step)
                                  : _stepState(step.status),
                              style: muted,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (confirm != null) ...[
              const Divider(),
              Row(
                children: [
                  RiskChip(confirm.risk),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Text(
                      confirm.confirm.question,
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.xs),
              KeyedSubtree(key: confirm.key, child: confirm.buildBody(context)),
            ],
            if (handoff != null) ...[
              const Divider(),
              Text('이 단계는 직접 해 주세요', style: theme.textTheme.titleSmall),
              Text(handoff.message, style: theme.textTheme.bodyMedium),
            ],
            if (run.refusalMessage case final message?)
              Text(message, style: theme.textTheme.bodyMedium),
            if (terminal && summary != null) ...[
              const Divider(),
              Text(summary, style: theme.textTheme.bodyMedium),
              if (web && runSummaryHasNumbers(summary))
                Text(runSummaryNumbersNote, style: muted),
            ],
            if (terminal && run.comparison != null) ...[
              const SizedBox(height: AppSpace.sm),
              RunComparisonView(table: run.comparison!),
            ],
            if (terminal && run.sources.isNotEmpty) ...[
              const SizedBox(height: AppSpace.sm),
              RunSourcesView(sources: run.sources, onOpenLink: onOpenLink),
            ],
            if (terminal)
              if (runSearchBasisNote(run) case final note?)
                Text(note, style: muted),
            if (terminal && run.status != RunStatus.refused)
              Text('끝난 단계 ${run.doneSteps.length}개', style: muted),
          ],
        ),
        actions: [
          if (confirm != null)
            ...confirm.buildActions()
          else if (handoff != null)
            ...handoff.buildActions()
          else ...[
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
        ],
      ),
    );
  }
}

/// Owner review 1: the whole content an R2 step will send when [시작] approves it — who it reaches, the full text,
/// and a call's number with its source.
class _StartContent extends StatelessWidget {
  const _StartContent(this.content);
  final RunStartPreview content;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      padding: const EdgeInsets.all(AppSpace.sm),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppSpace.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(content.to, style: theme.textTheme.labelLarge),
          if (content.number case final number?)
            Text(
              [?content.sourceLabel, number].join(' · '),
              style: theme.textTheme.bodyMedium,
            ),
          if (content.preview.isNotEmpty)
            Text(content.preview, style: theme.textTheme.bodyMedium),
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

  /// [취소] and [다 했어요]; the run card embeds them (owner review 1).
  List<Widget> buildActions() => [
    TextButton(onPressed: busy ? null : onCancel, child: const Text('취소')),
    FilledButton(onPressed: busy ? null : onDone, child: const Text('다 했어요')),
  ];

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: '직접 할 단계: $message',
    child: KolbiChatCard(
      title: '이 단계는 직접 해 주세요',
      body: Text(message, style: Theme.of(context).textTheme.bodyMedium),
      actions: buildActions(),
    ),
  );
}
