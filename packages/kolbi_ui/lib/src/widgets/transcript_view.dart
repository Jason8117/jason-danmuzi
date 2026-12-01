import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

import 'package:kolbi_core/kolbi_core.dart';

/// Chat-style rendering of a call: the AI on the right, the other party on the left.
class TranscriptView extends StatelessWidget {
  const TranscriptView({
    super.key,
    required this.entries,
    required this.calleeName,
    this.agentName = 'AI 비서',
    this.lineBuilder,
  });

  final List<TranscriptEntry> entries;
  final String calleeName;

  /// The name over the AI's bubbles; the live call screen says "콜비" (SPEC-ASSIST-001 REQ-011).
  final String agentName;

  /// SPEC-CHAT-005 design.md §4.3: draws the words of a speaker's line (the conversation's in-card transcript
  /// adds chips); null draws plain text, as before.
  final Widget Function(
    BuildContext context,
    TranscriptEntry entry,
    TextStyle? style,
  )?
  lineBuilder;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final entry in entries)
          _Bubble(
            entry: entry,
            calleeName: calleeName,
            agentName: agentName,
            lineBuilder: lineBuilder,
          ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.entry,
    required this.calleeName,
    required this.agentName,
    this.lineBuilder,
  });

  final TranscriptEntry entry;
  final String calleeName;
  final String agentName;
  final Widget Function(
    BuildContext context,
    TranscriptEntry entry,
    TextStyle? style,
  )?
  lineBuilder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (entry.speaker == Speaker.system) {
      // SPEC-UX-001 §8: the user's guidance lines read as a small centered pill; other system lines stay plain.
      final guidance =
          entry.text.startsWith('사용자 안내:') ||
          entry.text.startsWith('User guidance:');
      if (guidance) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.md,
                vertical: AppSpace.xs,
              ),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.record_voice_over_outlined,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Flexible(
                    child: Text(
                      entry.text,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
        child: Text(
          entry.text,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      );
    }

    final isAgent = entry.speaker == Speaker.agent;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Column(
        crossAxisAlignment: isAgent
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.sm,
              vertical: AppSpace.xs,
            ),
            child: Text(
              isAgent ? agentName : calleeName,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.78,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.md,
                vertical: AppSpace.sm,
              ),
              decoration: BoxDecoration(
                color: isAgent
                    ? scheme.primary
                    : scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(AppRadius.lg),
                  topRight: const Radius.circular(AppRadius.lg),
                  bottomLeft: Radius.circular(
                    isAgent ? AppRadius.lg : AppSpace.xs,
                  ),
                  bottomRight: Radius.circular(
                    isAgent ? AppSpace.xs : AppRadius.lg,
                  ),
                ),
              ),
              child: Builder(
                builder: (context) {
                  final style = theme.textTheme.bodyMedium?.copyWith(
                    color: isAgent ? scheme.onPrimary : scheme.onSurface,
                  );
                  return lineBuilder?.call(context, entry, style) ??
                      Text(entry.text, style: style);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
