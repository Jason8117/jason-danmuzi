import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

// SPEC-CHAT-005 design.md §6.3: phone numbers, times and amounts as chip text inside the conversation. The
// spans are given (structured values or the server's AI extraction); this widget never looks for them.

String _chipLabel(ChatEntityKind kind, String shown) => switch (kind) {
  ChatEntityKind.phone => '전화번호 $shown, 누르면 메뉴',
  ChatEntityKind.time => '시각 $shown, 누르면 메뉴',
  ChatEntityKind.amount => '금액 $shown, 누르면 메뉴',
};

/// [text] with each of [entities] drawn as a tappable chip (primary colour, dotted underline, 48 to tap).
/// Spans that do not fit the text are dropped ([chatEntitiesFor]). Chip `i` carries the key `chat-token-i`.
///
/// With [inlineColor] (a filled bubble whose fill is the primary colour), a chip is drawn in that colour with a
/// solid underline and sized like the text, so the line reads and flows exactly as the plain sentence.
class KolbiLinkedText extends StatelessWidget {
  const KolbiLinkedText(
    this.text, {
    super.key,
    required this.entities,
    required this.onTap,
    this.style,
    this.inlineColor,
  });

  final String text;
  final List<ChatEntity> entities;
  final void Function(ChatEntity entity) onTap;
  final TextStyle? style;
  final Color? inlineColor;

  @override
  Widget build(BuildContext context) {
    final base = style ?? DefaultTextStyle.of(context).style;
    final tokens = chatEntitiesFor(text, entities);
    if (tokens.isEmpty) return Text(text, style: base);
    final inline = inlineColor;
    final chipColor = inline ?? Theme.of(context).colorScheme.primary;
    final chipStyle = base.copyWith(
      color: chipColor,
      decoration: TextDecoration.underline,
      decorationStyle: inline == null
          ? TextDecorationStyle.dotted
          : TextDecorationStyle.solid,
      decorationColor: chipColor,
    );
    final spans = <InlineSpan>[];
    var at = 0;
    for (final (i, token) in tokens.indexed) {
      if (token.start > at) {
        spans.add(TextSpan(text: text.substring(at, token.start)));
      }
      spans.add(
        WidgetSpan(
          // Inline chips sit on the text baseline, so the line keeps its height.
          alignment: inline == null
              ? PlaceholderAlignment.middle
              : PlaceholderAlignment.baseline,
          baseline: inline == null ? null : TextBaseline.alphabetic,
          // Its own node, so a chip stays a separate button inside a merged bubble or row.
          child: Semantics(
            container: true,
            button: true,
            label: _chipLabel(
              token.kind,
              text.substring(token.start, token.end),
            ),
            excludeSemantics: true,
            child: InkWell(
              key: Key('chat-token-$i'),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              onTap: () => onTap(token),
              child: inline != null
                  ? Text(
                      text.substring(token.start, token.end),
                      style: chipStyle,
                    )
                  : ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: kMinTapTarget,
                        minHeight: kMinTapTarget,
                      ),
                      child: Center(
                        widthFactor: 1,
                        child: Text(
                          text.substring(token.start, token.end),
                          style: chipStyle,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      );
      at = token.end;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return Text.rich(TextSpan(style: base, children: spans));
  }
}
