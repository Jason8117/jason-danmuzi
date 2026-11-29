import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// SPEC-CHAT-001 (D-14): the frame every chat card shares — a header row, the status and the body (scrolling
/// together when space is short), and a button row that always stays in view (so [취소] never needs a scroll, REQ-022). One filled button per
/// card is the caller's rule.
class KolbiChatCard extends StatelessWidget {
  const KolbiChatCard({
    super.key,
    required this.title,
    required this.body,
    required this.actions,
    this.leading,
    this.status,
  });

  final String title;

  /// Before the title (the countdown ring).
  final Widget? leading;

  /// Under the title, outside the scrolling body (the countdown sentence).
  final Widget? status;
  final Widget body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.lg,
          AppSpace.md,
          AppSpace.lg,
          AppSpace.sm,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header, status and body scroll together when space is short (360x640, text x2); the button row
            // below never scrolls.
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        if (leading case final leading?) ...[
                          leading,
                          const SizedBox(width: AppSpace.md),
                        ],
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              title,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (status case final status?) ...[
                      const SizedBox(height: AppSpace.xs),
                      status,
                    ],
                    const SizedBox(height: AppSpace.sm),
                    body,
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.xs,
              alignment: WrapAlignment.end,
              children: actions,
            ),
          ],
        ),
      ),
    );
  }
}
