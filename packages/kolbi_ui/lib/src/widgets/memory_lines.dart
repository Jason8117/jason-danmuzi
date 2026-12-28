import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// SPEC-MEM-001 REQ-010 / OD-10 (A): "기억: …", one line per saved fact a card used (the plan, the confirm card, a
/// lookup answer, a run result). Each line reads as one sentence for a screen reader.
class KolbiMemoryLines extends StatelessWidget {
  const KolbiMemoryLines(this.lines, {super.key});

  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    if (lines.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Column(
      key: const Key('memory-lines'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, line) in lines.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Icon(
                    Icons.bookmark_outline_rounded,
                    size: 16,
                    color: style?.color,
                  ),
                ),
                const SizedBox(width: AppSpace.xs),
                Expanded(
                  child: Text(
                    '기억: $line',
                    key: Key('memory-line-$i'),
                    style: style,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
