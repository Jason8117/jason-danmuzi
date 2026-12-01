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
    final amount = approvalAmountFor(item.approval.question);
    final label = amount == null ? null : approvalAmountLabel(amount);
    final title = Text(
      '${item.targetName} 통화',
      style: theme.textTheme.titleSmall,
    );
    // SPEC-CHAT-005 design.md §4.5: [승인하러 가기] moves the keyboard focus here, never to the buttons below.
    return Focus(
      key: const Key('chat-approval-focus'),
      focusNode: link?.focusNode,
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
    );
  }
}
