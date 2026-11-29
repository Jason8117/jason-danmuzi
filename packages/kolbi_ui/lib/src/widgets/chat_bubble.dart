import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

enum _Role { user, assistant, working }

/// SPEC-CHAT-001 (D-14 Agent component): one line of the conversation. The user's words sit on the right
/// (a microphone icon when spoken), the assistant's on the left, the working line on the left with a spinner.
class KolbiChatBubble extends StatelessWidget {
  const KolbiChatBubble.user(this.text, {super.key, this.spoken = false})
    : _role = _Role.user;

  const KolbiChatBubble.assistant(this.text, {super.key})
    : _role = _Role.assistant,
      spoken = false;

  const KolbiChatBubble.working(this.text, {super.key})
    : _role = _Role.working,
      spoken = false;

  final String text;
  final bool spoken;
  final _Role _role;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mine = _role == _Role.user;
    final background = mine
        ? scheme.primaryContainer
        : scheme.surfaceContainerHigh;
    final foreground = mine ? scheme.onPrimaryContainer : scheme.onSurface;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.82,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.md,
                vertical: AppSpace.sm,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (spoken) ...[
                    Icon(Icons.mic_none_rounded, size: 16, color: foreground),
                    const SizedBox(width: AppSpace.xs),
                  ],
                  if (_role == _Role.working) ...[
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: reduceMotion
                          ? Icon(
                              Icons.more_horiz_rounded,
                              size: 14,
                              color: foreground,
                            )
                          : CircularProgressIndicator(
                              strokeWidth: 2,
                              color: foreground,
                            ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                  ],
                  Flexible(
                    child: Text(
                      text,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: foreground,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A one-line summary in the middle of the conversation ("장소를 골랐어요").
class KolbiChatNote extends StatelessWidget {
  const KolbiChatNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
