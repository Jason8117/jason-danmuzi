import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/chat/conversation_store.dart'
    show chatShareNoticeSeenKey;
import '../../../../core/config/app_settings.dart';
import '../../../../shell/chat_cards.dart' show ChatTaskActions;
import '../../../../shell/connections.dart'
    show
        calendarAddedFor,
        hasConnectedCalendarProvider,
        openCalendarAddSheet,
        openTargetInMap,
        showNoCalendarSheet;
import '../../../../shell/routes.dart';
import '../widgets/follow_up_actions.dart';

/// At most this many "알아낸 내용" lines in the card; the rest is behind "+N개 더" (REQ-011).
const _factLines = 3;

const _unverifiedLine = '자동 요약이라 목표를 이뤘는지 확인하지 못했어요';
const _shareNotice = '공유 시트에서 받는 사람을 골라 보내요. 콜비가 직접 보내지 않아요';

/// "12월 5일 (금) 오후 3:00" in Seoul whatever the device's time zone (SPEC-CHAT-003 §4).
String _appointmentLabel(DateTime start) =>
    DateFormat('M월 d일 (E) a h:mm', 'ko').format(start.toUtc().add(seoulOffset));

// @MX:NOTE: [AUTO] REQ-023: no RegExp and no text matching here — the chips come from followUpChipsFor (server
// nextActions + run conditions) and a to-do line is hidden only by the index the server AI paired with a chip.
// @MX:SPEC: SPEC-CHAT-003 REQ-011, REQ-013 .. REQ-018
/// SPEC-CHAT-003 REQ-011, REQ-013: what a finished chat task card adds under its summary bubble — the result block
/// (appointment, facts, to-dos) and the follow-up chip row. Read from the task each time; nothing is stored.
class TaskResultBlock extends ConsumerStatefulWidget {
  const TaskResultBlock({
    super.key,
    required this.task,
    required this.actions,
    required this.openDetail,
  });

  final CallTask task;
  final ChatTaskActions actions;

  /// "+N개 더" opens the same task screen as the card's [자세히 보기].
  final VoidCallback openDetail;

  @override
  ConsumerState<TaskResultBlock> createState() => _TaskResultBlockState();
}

class _TaskResultBlockState extends ConsumerState<TaskResultBlock> {
  /// A chip is running; every chip waits for it.
  bool _busy = false;

  /// REQ-016: the share notice shown under the chips (the first share on this device).
  bool _notice = false;

  CallTask get task => widget.task;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareIcs() async {
    final ics = buildCalendarDraft(
      task,
      now: ref.read(followUpClockProvider)(),
    );
    await ref
        .read(followUpServiceProvider)
        .shareFile(
          bytes: Uint8List.fromList(utf8.encode(ics)),
          name: 'appointment.ics',
          mimeType: 'text/calendar',
        );
  }

  /// REQ-014: a connected calendar gets the INTG-001 preview ([추가] adds); none gets connect-or-file.
  Future<void> _calendar() async {
    final connected = await ref.read(hasConnectedCalendarProvider.future);
    if (!mounted) return;
    if (connected) {
      await openCalendarAddSheet(
        context,
        task,
        onIcs: _shareIcs,
        onAdded: () => widget.actions.calendarAdded?.call(),
      );
      if (mounted) setState(() {});
      return;
    }
    final router = GoRouter.of(context);
    await showNoCalendarSheet(
      context,
      onConnect: () => router.pushNamed(RouteNames.connections),
      onIcs: _shareIcs,
    );
  }

  /// REQ-016 (R2): the OS share sheet is where the user picks and sends; the text is masked in buildShareText.
  Future<void> _share() async {
    final prefs = ref.read(sharedPreferencesProvider);
    if (!(prefs.getBool(chatShareNoticeSeenKey) ?? false)) {
      await prefs.setBool(chatShareNoticeSeenKey, true);
      if (mounted) setState(() => _notice = true);
    }
    final service = ref.read(followUpServiceProvider);
    final text = buildShareText(task);
    try {
      await service.shareText(text);
    } catch (_) {
      await service.copyText(text);
    }
  }

  void _tap(FollowUpChip chip) => switch (chip.kind) {
    FollowUpKind.addCalendar => _run(_calendar),
    FollowUpKind.shareResult => _run(_share),
    FollowUpKind.openMap => _run(() => openTargetInMap(ref, task.targetName)),
    FollowUpKind.callAgainChanged =>
      (widget.actions.redialEditing ?? widget.actions.redial)(
        PlanDraft.fromTask(task),
      ),
    FollowUpKind.callAgain => widget.actions.redial(PlanDraft.fromTask(task)),
    FollowUpKind.setReminder => widget.actions.setReminder?.call(
      chip.reminder!,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final outcome = task.outcome;
    if (outcome == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final chips = [
      for (final chip in followUpChipsFor(task))
        if (chip.kind != FollowUpKind.setReminder ||
            widget.actions.setReminder != null)
          chip,
    ];
    // REQ-011: a to-do the server AI paired with a shown chip is said by the chip instead.
    final paired = {for (final c in chips) ?c.followUp};
    final todos = [
      for (final (i, line) in outcome.followUps.indexed)
        if (!paired.contains(i)) line,
    ];
    final facts = outcome.keyFacts;
    String shown(String text) => maskCardNumbersForDisplay(text);
    Widget header(String title) => Semantics(
      container: true,
      header: true,
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpace.sm),
        child: Text(title, style: theme.textTheme.titleSmall),
      ),
    );
    final added = calendarAddedFor(ref, task.id);
    final lines = <Widget>[
      if (outcome.appointment case final appointment?)
        Text(
          '약속 · ${_appointmentLabel(appointment.startsAt)}',
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      if (outcome.result == OutcomeResult.unverified)
        Text(_unverifiedLine, style: muted),
      if (facts.isNotEmpty) ...[
        header('알아낸 내용'),
        for (final fact in facts.take(_factLines)) Text('• ${shown(fact)}'),
        if (facts.length > _factLines)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: Key('chat-task-more-${task.id}'),
              onPressed: widget.openDetail,
              child: Text('+${facts.length - _factLines}개 더'),
            ),
          ),
      ],
      if (todos.isNotEmpty) ...[
        header('해야 할 일'),
        for (final todo in todos) Text('• ${shown(todo)}'),
      ],
    ];
    return Column(
      key: Key('chat-task-result-block-${task.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (lines.isNotEmpty)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: lines,
            ),
          ),
        if (chips.isNotEmpty) ...[
          const SizedBox(height: AppSpace.sm),
          // REQ-025: the row wraps at 360 wide and 1.5x text.
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.xs,
            children: [
              for (final chip in chips)
                Semantics(
                  container: true,
                  button: true,
                  label: '${_label(chip, added)}, 단추',
                  excludeSemantics: true,
                  child: ActionChip(
                    key: Key('chat-chip-${chip.kind.wire}'),
                    avatar: Icon(_icon(chip.kind), size: 18),
                    label: Text(_label(chip, added)),
                    onPressed: _busy ? null : () => _tap(chip),
                  ),
                ),
            ],
          ),
        ],
        if (_notice)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.xs),
            child: Text(
              _shareNotice,
              key: const Key('chat-share-notice'),
              style: muted,
            ),
          ),
      ],
    );
  }

  /// REQ-014: an added appointment's chip says so; tapping it again asks through INTG-001's sheet.
  /// Sync audit 1 N1: the server's label goes through the same card-number mask as the block lines.
  String _label(FollowUpChip chip, bool added) =>
      chip.kind == FollowUpKind.addCalendar && added
      ? '캘린더에 넣음'
      : maskCardNumbersForDisplay(chip.label);

  IconData _icon(FollowUpKind kind) => switch (kind) {
    FollowUpKind.addCalendar => Icons.event_available_rounded,
    FollowUpKind.callAgain ||
    FollowUpKind.callAgainChanged => Icons.replay_rounded,
    FollowUpKind.setReminder => Icons.notifications_active_outlined,
    FollowUpKind.shareResult => Icons.ios_share_rounded,
    FollowUpKind.openMap => Icons.map_outlined,
  };
}
