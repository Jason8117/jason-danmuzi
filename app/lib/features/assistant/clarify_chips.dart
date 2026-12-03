import 'package:material_ui/material_ui.dart';
import 'package:kolbi_ui/kolbi_ui.dart';

import 'intent_router.dart';

// SPEC-INTENT-001 REQ-004, REQ-012, REQ-016, REQ-022: the assistant's ask-back, working and failure lines with
// their chips. Screen memory only (REQ-024): nothing here is stored. No text rules: the chips come from the
// intent table.

/// One assistant line in the "지금 할 일" spot, with chips and an optional stop button.
class ChatIntentLine extends StatelessWidget {
  const ChatIntentLine({
    super.key,
    required this.text,
    this.chips = const [],
    this.onChip,
    this.stopLabel,
    this.onStop,
    this.working = false,
  });

  final String text;
  final List<AskChip> chips;
  final void Function(AskChip chip)? onChip;
  final String? stopLabel;
  final VoidCallback? onStop;

  /// A processing line (REQ-012): a small spinner before the text, announced politely.
  final bool working;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      // Owner web review 2026-12-03: only as tall as the line and its chips; a full-height column took the slot's
      // whole share and left the history no room.
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            child: Row(
              children: [
                if (working) ...[
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: AppSpace.sm),
                ],
                Flexible(
                  child: Text(
                    text,
                    key: const Key('chat-intent-line'),
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
              ],
            ),
          ),
          if (chips.isNotEmpty || onStop != null) ...[
            const SizedBox(height: AppSpace.sm),
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                for (final chip in chips)
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: ActionChip(
                      key: Key('chat-intent-chip-${chip.text}'),
                      label: Text(chip.text),
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      onPressed: onChip == null ? null : () => onChip!(chip),
                    ),
                  ),
                if (onStop != null)
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: OutlinedButton(
                      key: const Key('chat-lookup-stop'),
                      onPressed: onStop,
                      child: Text(stopLabel ?? '그만 찾기'),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
