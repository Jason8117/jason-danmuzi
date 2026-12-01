import 'package:material_ui/material_ui.dart';

import 'package:kolbi_core/kolbi_core.dart' show ChatEntity, ChatGroupPosition;

import '../theme/tokens.dart';
import 'chat_chrome.dart' show KolbiTypingDots;
import 'chat_text.dart';

enum _Role { user, assistant, working }

/// SPEC-CHAT-001 (D-14 Agent component): one line of the conversation. The user's words sit on the right
/// (a microphone icon when spoken), the assistant's on the left, the working line on the left as three dots.
///
/// SPEC-CHAT-005 design.md §3.3: [group] shapes the corners of a run of bubbles, [time] is drawn under the
/// bubble, and on the dark theme the user's bubble is Periwinkle with Midnight text. The width is at most
/// 82% of the column and never over 560.
class KolbiChatBubble extends StatelessWidget {
  const KolbiChatBubble.user(
    this.text, {
    super.key,
    this.spoken = false,
    this.group = ChatGroupPosition.alone,
    this.time,
    // SPEC-SRV-001 REQ-020: the request text's spans from the server; given, never found here.
    this.entities = const [],
    this.onEntity,
  }) : _role = _Role.user;

  const KolbiChatBubble.assistant(
    this.text, {
    super.key,
    this.group = ChatGroupPosition.alone,
    this.time,
    this.entities = const [],
    this.onEntity,
  }) : _role = _Role.assistant,
       spoken = false;

  /// Three dots; [text] is only what the screen reader says.
  const KolbiChatBubble.working(this.text, {super.key})
    : _role = _Role.working,
      spoken = false,
      group = ChatGroupPosition.alone,
      time = null,
      entities = const [],
      onEntity = null;

  final String text;
  final bool spoken;
  final ChatGroupPosition group;
  final String? time;

  /// Chip spans in [text] (design.md §6; the user's request text since SPEC-SRV-001); given, never found here.
  final List<ChatEntity> entities;
  final void Function(ChatEntity entity)? onEntity;
  final _Role _role;

  static const double maxWidth = 560;

  BorderRadius _corners(bool mine) {
    const big = Radius.circular(AppRadius.lg);
    const small = Radius.circular(AppSpace.xs);
    final top =
        group == ChatGroupPosition.middle || group == ChatGroupPosition.last
        ? small
        : big;
    final bottom =
        group == ChatGroupPosition.middle || group == ChatGroupPosition.first
        ? small
        : big;
    return mine
        ? BorderRadius.only(
            topLeft: big,
            bottomLeft: big,
            topRight: top,
            bottomRight: bottom,
          )
        : BorderRadius.only(
            topRight: big,
            bottomRight: big,
            topLeft: top,
            bottomLeft: bottom,
          );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mine = _role == _Role.user;
    final dark = theme.brightness == Brightness.dark;
    final background = mine
        ? (dark ? AppColors.periwinkle : scheme.primaryContainer)
        : scheme.surfaceContainerHigh;
    final foreground = mine
        ? (dark ? AppColors.midnight : scheme.onPrimaryContainer)
        : scheme.onSurface;
    final textStyle = theme.textTheme.bodyLarge?.copyWith(color: foreground);
    final joinedAbove =
        group == ChatGroupPosition.middle || group == ChatGroupPosition.last;
    final joinedBelow =
        group == ChatGroupPosition.first || group == ChatGroupPosition.middle;
    final Widget body = switch (_role) {
      _Role.working => KolbiTypingDots(label: text),
      _ when entities.isNotEmpty && onEntity != null => KolbiLinkedText(
        text,
        entities: entities,
        onTap: onEntity!,
        style: textStyle,
        // On the user's filled bubble the chip takes the bubble's text colour (SPEC-SRV-001 review).
        inlineColor: mine ? foreground : null,
      ),
      _ => Text(text, style: textStyle),
    };
    return Padding(
      padding: EdgeInsets.only(
        top: joinedAbove ? 1 : AppSpace.xs,
        bottom: joinedBelow ? 1 : AppSpace.xs,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.hasBoundedWidth
              ? constraints.maxWidth
              : MediaQuery.sizeOf(context).width;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: mine
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              Align(
                alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: (width * 0.82).clamp(0, maxWidth).toDouble(),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: background,
                      borderRadius: _corners(mine),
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
                            Icon(
                              Icons.mic_none_rounded,
                              size: 16,
                              color: foreground,
                            ),
                            const SizedBox(width: AppSpace.xs),
                          ],
                          Flexible(child: body),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (time case final time?)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    time,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          );
        },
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
