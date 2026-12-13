import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'risk_chip.dart';

/// SPEC-AGENT-001 design.md §7 [기록 보기] (REQ-012, REQ-022): the run's record in time order — who did it (AI,
/// the user, the server), the level, the line, and [증거 보기] where there is evidence.
class RunRecordSheet extends StatelessWidget {
  const RunRecordSheet({
    super.key,
    required this.records,
    this.onEvidence,
    this.missingEvidence = const {},
    this.textEvidence = const {},
  });

  final List<RunRecord> records;
  final ValueChanged<String>? onEvidence;

  /// Evidence the server no longer has (kept 30 days): "증거가 지워졌어요".
  final Set<String> missingEvidence;

  /// SPEC-WEB-001 AC-019c: evidence that is page text, opened as text ("읽은 글 보기"), not as a picture.
  final Set<String> textEvidence;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    // Screen check 1 (finding 8): time order, a repeated server line once, older English status words in Korean.
    final sorted = runRecordLines(records);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Semantics(
            header: true,
            child: Text('행동 기록', style: theme.textTheme.titleMedium),
          ),
        ),
        for (final r in sorted)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.lg,
              0,
              AppSpace.lg,
              AppSpace.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppSpace.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(chatClockLabel(r.at), style: muted),
                    Text(
                      r.actor.label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: r.actor == RecordActor.ai
                            ? FontWeight.w700
                            : null,
                      ),
                    ),
                    if (r.risk case final risk?) RiskChip(risk),
                  ],
                ),
                Text(r.text, style: theme.textTheme.bodyMedium),
                if (r.evidenceId case final id?)
                  missingEvidence.contains(id)
                      ? Text('증거가 지워졌어요', style: muted)
                      : TextButton(
                          onPressed: onEvidence == null
                              ? null
                              : () => onEvidence!(id),
                          child: Text(
                            textEvidence.contains(id) ? '읽은 글 보기' : '증거 보기',
                          ),
                        ),
              ],
            ),
          ),
      ],
    );
  }
}
