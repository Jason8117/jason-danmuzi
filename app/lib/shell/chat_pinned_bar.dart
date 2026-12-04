import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../core/clock.dart';
import 'chat_tab.dart';
import 'task_feed.dart';

/// SPEC-CHAT-003 REQ-006 (OD-7 (A)): "승인 대기 M · 진행 중 N · 예정 K · {가장 이른 예정} 예정", zero parts left
/// out; the user's turn is read first.
List<(String, bool)> chatPinnedParts(ChatPinnedStatus status, DateTime now) => [
  if (status.approvals > 0) ('승인 대기 ${status.approvals}', true),
  if (status.ongoing > 0) ('진행 중 ${status.ongoing}', false),
  if (status.scheduled > 0) ('예정 ${status.scheduled}', false),
  if (status.earliestScheduled case final at?)
    ('${scheduledLabel(at, now: now)} 예정', false),
];

/// REQ-006: the one-line pinned status under the chat top bar; null when there is nothing to do.
class ChatPinnedBar extends ConsumerStatefulWidget {
  const ChatPinnedBar({super.key});

  @override
  ConsumerState<ChatPinnedBar> createState() => _ChatPinnedBarState();
}

class _ChatPinnedBarState extends ConsumerState<ChatPinnedBar> {
  String? _said;

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(chatPinnedStatusProvider);
    final now = ref.watch(clockProvider)();
    final parts = chatPinnedParts(status, now);
    final text = parts.map((p) => p.$1).join(' · ');
    // REQ-006: a change is told once, politely; the first drawing is not a change.
    if (_said != null && _said != text && text.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        SemanticsService.sendAnnouncement(
          View.of(context),
          text,
          TextDirection.ltr,
          assertiveness: Assertiveness.polite,
        );
      });
    }
    _said = text;
    if (status.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final base = theme.textTheme.bodyMedium?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    // Owner web review 2026-12-03: the line keeps the conversation's column width (ResponsiveBody, as the
    // history) instead of the whole screen.
    return ResponsiveBody(
      shrinkHeight: true,
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        clipBehavior: Clip.antiAlias,
        child: Semantics(
          button: true,
          label: text,
          excludeSemantics: true,
          child: InkWell(
            key: const Key('chat-pinned-bar'),
            onTap: () => _open(status),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: kMinTapTarget),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
                child: Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            for (final (i, (part, strong))
                                in parts.indexed) ...[
                              if (i > 0) const TextSpan(text: ' · '),
                              if (strong)
                                TextSpan(
                                  text: part,
                                  style: base?.copyWith(
                                    color: scheme.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                )
                              else
                                TextSpan(text: part),
                            ],
                          ],
                        ),
                        style: base,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: base?.color),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// REQ-007: one task goes to it; more open the list sheet.
  Future<void> _open(ChatPinnedStatus status) async {
    if (status.singleTaskId case final id?) {
      await showTaskInChatFrom(ref, id);
      return;
    }
    final picked = await showModalBottomSheet<String>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      builder: (context) => const _PinnedSheet(),
    );
    if (picked != null && mounted) await showTaskInChatFrom(ref, picked);
  }
}

/// SPEC-INTENT-001 REQ-007: the same list sheet, for a task sentence whose task the server could not name;
/// a picked row goes to its card.
Future<void> openTaskListInChat(BuildContext context, WidgetRef ref) async {
  final picked = await showModalBottomSheet<String>(
    useRootNavigator: true,
    context: context,
    isScrollControlled: true,
    builder: (context) => const _PinnedSheet(),
  );
  if (picked != null && context.mounted) await showTaskInChatFrom(ref, picked);
}

/// REQ-007: "지금 맡긴 일" by group; a row returns its task ID.
class _PinnedSheet extends ConsumerWidget {
  const _PinnedSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(taskGroupsProvider);
    final now = ref.watch(clockProvider)();
    final theme = Theme.of(context);
    Widget header(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.lg,
        AppSpace.md,
        AppSpace.lg,
        AppSpace.xs,
      ),
      child: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
    Widget row(CallTask task, String detail) => ListTile(
      key: Key('chat-pinned-row-${task.id}'),
      leading: const Icon(Icons.call_outlined),
      title: Text(task.targetName),
      subtitle: Text(detail, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => Navigator.of(context).pop(task.id),
    );
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          key: const Key('chat-pinned-sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Text('지금 맡긴 일', style: theme.textTheme.titleMedium),
            ),
            if (groups.approvals.isNotEmpty) ...[
              header('승인 대기'),
              for (final t in groups.approvals)
                row(t, t.pendingApproval?.question ?? t.status.label),
            ],
            if (groups.ongoing.isNotEmpty) ...[
              header('진행 중'),
              for (final t in groups.ongoing) row(t, t.status.label),
            ],
            if (groups.scheduled.isNotEmpty) ...[
              header('예정'),
              for (final t in groups.scheduled)
                row(
                  t,
                  t.callAt == null
                      ? t.status.label
                      : scheduledLabel(t.callAt!, now: now),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
