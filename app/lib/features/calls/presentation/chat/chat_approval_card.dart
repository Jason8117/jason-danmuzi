import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../shell/chat_cards.dart' show ChatApprovalLink;
import '../widgets/approval_card.dart';

/// SPEC-CHAT-002 REQ-001, design.md §3: the in-call approval in the conversation's "지금 할 일" slot — a header
/// ("{곳} 통화", [자세히 보기]), how many more wait, and the same approval card as the task and live call screens,
/// in the light theme it was designed in. Keyed by the approval ID, so nothing carries over to the next one.
class ChatApprovalCard extends StatelessWidget {
  const ChatApprovalCard({
    super.key,
    required this.item,
    this.waiting = 0,
    this.link,
    this.onDecided,
    this.onDetail,
    this.onShowTask,
    this.now = DateTime.now,
  });

  final ChatApprovalItem item;

  /// Other chat approvals behind this one.
  final int waiting;
  final ChatApprovalLink? link;
  final void Function(bool approve)? onDecided;

  /// [자세히 보기]: the task screen (REQ-013), opened by the shell.
  final VoidCallback? onDetail;

  /// SPEC-CHAT-005 REQ-013: tapping "{곳} 통화" brings the task's card into view; null keeps it plain text.
  final VoidCallback? onShowTask;

  /// The approval card's clock (tests pass a fake one).
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = AppTheme.light();
    // SPEC-SRV-001 REQ-016: only the server-checked amount; the app no longer reads the question.
    final amount = item.approval.amountWon;
    final label = amount == null ? null : approvalAmountLabel(amount);
    final title = Text(
      '${item.targetName} 통화',
      style: theme.textTheme.titleSmall,
    );
    // SPEC-CHAT-005 design.md §4.5: [승인하러 가기] moves the keyboard focus here, never to the buttons below.
    return Focus(
      key: const Key('chat-approval-focus'),
      focusNode: link?.focusNode,
      child: _Highlight(
        highlights: link?.highlights,
        child: KeyedSubtree(
          key: const Key('chat-approval'),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      key: const Key('chat-approval-task'),
                      onTap: onShowTask,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: kMinTapTarget,
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: title,
                        ),
                      ),
                    ),
                  ),
                  TextButton(
                    key: const Key('chat-approval-detail'),
                    onPressed: onDetail,
                    child: const Text('자세히 보기'),
                  ),
                ],
              ),
              if (waiting > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.xs),
                  child: Text(
                    '다른 승인 요청 $waiting개가 기다려요',
                    key: const Key('chat-approval-queue'),
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              Flexible(
                child: Theme(
                  data: light,
                  child: Material(
                    color: light.colorScheme.surface,
                    borderRadius: BorderRadius.circular(12),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(AppSpace.sm),
                      child: ApprovalCard(
                        key: ValueKey(item.approval.id),
                        taskId: item.taskId,
                        approval: item.approval,
                        now: now,
                        liveRegion: false,
                        link: link,
                        onDecided: onDecided,
                        leadingQuickReply: label == null
                            ? null
                            : (
                                key: const Key('chat-approval-amount'),
                                label: '$label까지만',
                                text: '$label까지만 진행해 주세요',
                              ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.sm),
            ],
          ),
        ),
      ),
    );
  }
}

/// SPEC-CHAT-005 REQ-013: one short frame around the slot card after [승인하러 가기]. With reduced motion the
/// frame appears and clears without fading.
class _Highlight extends StatefulWidget {
  const _Highlight({required this.highlights, required this.child});

  final ValueListenable<int>? highlights;
  final Widget child;

  @override
  State<_Highlight> createState() => _HighlightState();
}

class _HighlightState extends State<_Highlight> {
  static const _shown = Duration(milliseconds: 1500);

  bool _on = false;
  Timer? _off;

  @override
  void initState() {
    super.initState();
    widget.highlights?.addListener(_flash);
  }

  @override
  void didUpdateWidget(_Highlight old) {
    super.didUpdateWidget(old);
    if (old.highlights != widget.highlights) {
      old.highlights?.removeListener(_flash);
      widget.highlights?.addListener(_flash);
    }
  }

  void _flash() {
    _off?.cancel();
    setState(() => _on = true);
    _off = Timer(_shown, () {
      if (mounted) setState(() => _on = false);
    });
  }

  @override
  void dispose() {
    _off?.cancel();
    widget.highlights?.removeListener(_flash);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AnimatedContainer(
      key: const Key('chat-approval-highlight'),
      duration: reduce ? Duration.zero : const Duration(milliseconds: 200),
      foregroundDecoration: _on
          ? BoxDecoration(
              border: Border.all(
                color: Theme.of(context).colorScheme.primary,
                width: 2,
              ),
              borderRadius: BorderRadius.circular(12),
            )
          : null,
      child: widget.child,
    );
  }
}
