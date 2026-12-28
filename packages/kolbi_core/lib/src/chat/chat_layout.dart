import 'package:meta/meta.dart';

import '../follow_up.dart' show seoulOffset;
import '../format/formatters.dart' show formatPhone;
import '../models/call_models.dart';
import 'chat_entries.dart';
import 'chat_retention.dart' show chatDayOf;

// SPEC-CHAT-005 design.md §3.4, §4.1: what the conversation draws, computed from the stored entries and the
// task list. Pure functions; nothing here is stored.

/// Which side a history entry sits on.
enum ChatSide { right, left, center }

/// Where a bubble sits in a run of bubbles on the same side.
enum ChatGroupPosition { alone, first, middle, last }

/// One line of the drawn history.
@immutable
sealed class ChatThreadItem {
  const ChatThreadItem();
}

/// "11월 30일 월요일": a new Seoul day ([day] is a [chatDayOf] value).
final class ChatDayItem extends ChatThreadItem {
  const ChatDayItem(this.day);

  final DateTime day;
}

/// "오후 2:23": an hour or more since the line before, on the same day.
final class ChatTimeDivider extends ChatThreadItem {
  const ChatTimeDivider(this.label);

  final String label;
}

/// A stored entry with its side, its place in a group and whether its time is shown under it.
final class ChatEntryItem extends ChatThreadItem {
  const ChatEntryItem({
    required this.entry,
    required this.side,
    required this.group,
    required this.showTime,
  });

  final StoredChatEntry entry;
  final ChatSide side;
  final ChatGroupPosition group;
  final bool showTime;

  /// The time under the bubble ("오후 2:23"), or null when not shown.
  String? get time => showTime ? chatClockLabel(entry.createdAt) : null;
}

/// "오전 9:07", "오후 2:23" in Seoul time.
String chatClockLabel(DateTime time) {
  final seoul = time.toUtc().add(seoulOffset);
  final hour = seoul.hour % 12 == 0 ? 12 : seoul.hour % 12;
  final noon = seoul.hour < 12 ? '오전' : '오후';
  return '$noon $hour:${seoul.minute.toString().padLeft(2, '0')}';
}

ChatSide _sideOf(StoredChatEntry entry) => switch (entry) {
  UserSaid() || UserAttachment() => ChatSide.right,
  AssistantSaid() => ChatSide.left,
  Summary(template: SummaryKind.started) => ChatSide.left,
  Summary() => ChatSide.center,
  // SPEC-INTENT-001 REQ-024: the answer block is an assistant card, like a result block.
  ChatTaskStatus() || ChatRoutine() || LookupAnswer() => ChatSide.left,
  // SPEC-SRV-002 REQ-019: the reading block sits under the attachment, as an assistant card.
  AttachmentReading() => ChatSide.left,
  // SPEC-AGENT-001 REQ-022: the run card is an assistant card.
  ChatRun() => ChatSide.left,
  // SPEC-INTG-002 REQ-020: the mail result card is an assistant card.
  MailLookupResult() => ChatSide.left,
  // SPEC-MEM-001 design.md §5.2: a memory line is an assistant line with its own buttons.
  MemoryNote() => ChatSide.left,
};

/// Bubbles group; task cards, routine cards, answer blocks and centre summaries never do.
bool _isBubble(StoredChatEntry entry) =>
    entry is! ChatTaskStatus &&
    entry is! ChatRoutine &&
    entry is! LookupAnswer &&
    entry is! AttachmentReading &&
    entry is! ChatRun &&
    entry is! MailLookupResult &&
    entry is! MemoryNote &&
    _sideOf(entry) != ChatSide.center;

const _groupGap = Duration(seconds: 60);
const _dividerGap = Duration(minutes: 60);
const _startedGap = Duration(seconds: 10);

// @MX:ANCHOR: [AUTO] The single display order of the conversation history (day headers, time dividers, groups).
// @MX:REASON: The stored order never changes (SPEC-CHAT-004); only this function moves a started summary above
// its card, and the thread, its tests and the menu keys all read the items it returns.
// @MX:SPEC: SPEC-CHAT-005 REQ-005, REQ-006
/// The drawn history for [entries] (oldest first), by the five rules of design.md §3.4.
List<ChatThreadItem> chatThreadItems(List<StoredChatEntry> entries) {
  // Rule 5: a started summary right after its own card (same name, 10 seconds) is drawn above it.
  final ordered = List.of(entries);
  for (var i = 1; i < ordered.length; i++) {
    final card = ordered[i - 1];
    final summary = ordered[i];
    if (card is ChatTaskStatus &&
        summary is Summary &&
        summary.template == SummaryKind.started &&
        summary.targetName == card.targetName &&
        summary.createdAt.difference(card.createdAt).abs() <= _startedGap) {
      ordered[i - 1] = summary;
      ordered[i] = card;
      i++;
    }
  }

  final items = <ChatThreadItem>[];
  // Indices into [items] of the current group's entries.
  final group = <int>[];
  void closeGroup() {
    for (final (n, index) in group.indexed) {
      final item = items[index] as ChatEntryItem;
      final position = group.length == 1
          ? ChatGroupPosition.alone
          : n == 0
          ? ChatGroupPosition.first
          : n == group.length - 1
          ? ChatGroupPosition.last
          : ChatGroupPosition.middle;
      items[index] = ChatEntryItem(
        entry: item.entry,
        side: item.side,
        group: position,
        showTime:
            position == ChatGroupPosition.alone ||
            position == ChatGroupPosition.last,
      );
    }
    group.clear();
  }

  StoredChatEntry? previous;
  for (final entry in ordered) {
    var broken = previous == null;
    if (previous == null ||
        chatDayOf(previous.createdAt) != chatDayOf(entry.createdAt)) {
      closeGroup();
      items.add(ChatDayItem(chatDayOf(entry.createdAt)));
      broken = true;
    } else if (entry.createdAt.difference(previous.createdAt) >= _dividerGap) {
      closeGroup();
      items.add(ChatTimeDivider(chatClockLabel(entry.createdAt)));
      broken = true;
    }
    final side = _sideOf(entry);
    final joins =
        !broken &&
        _isBubble(entry) &&
        _isBubble(previous!) &&
        _sideOf(previous) == side &&
        entry.createdAt.difference(previous.createdAt) <= _groupGap;
    if (!joins) closeGroup();
    items.add(
      ChatEntryItem(
        entry: entry,
        side: side,
        group: ChatGroupPosition.alone,
        showTime: false,
      ),
    );
    if (_isBubble(entry)) {
      group.add(items.length - 1);
    } else {
      closeGroup();
    }
    previous = entry;
  }
  closeGroup();
  return items;
}

/// design.md §4.1: what stage the task card shows.
/// [scheduled]: waiting for its call time on the server (SPEC-SCHED-001 REQ-016).
enum ChatTaskPhase { scheduled, preparing, live, wrapping, ended }

/// The colour family of the result mark (D-13).
enum ChatResultTone { positive, neutral, critical }

/// The task card's model (design.md §4.1); the card reads only this.
@immutable
class ChatTaskCard {
  const ChatTaskCard({
    required this.phase,
    required this.title,
    required this.subtitle,
    this.elapsed,
    this.duration,
    this.resultLabel,
    this.resultTone,
    this.resultText,
    this.reasonText,
  });

  final ChatTaskPhase phase;

  /// "라 파스타 통화".
  final String title;

  /// The shown number ("02-123-4567").
  final String subtitle;

  /// "1:46" while live and connected.
  final String? elapsed;

  /// "통화 1분 46초" once wrapping or ended, when both ends are known.
  final String? duration;
  final String? resultLabel;
  final ChatResultTone? resultTone;

  /// The result bubble under the card, or null for none.
  final String? resultText;

  /// Why a failed call failed, under the result label (SPEC-SRV-001 REQ-023); null for none.
  final String? reasonText;

  bool get canRedial => phase == ChatTaskPhase.ended;
}

ChatTaskPhase _phaseOf(TaskStatus status) => switch (status) {
  TaskStatus.scheduled => ChatTaskPhase.scheduled,
  TaskStatus.planning || TaskStatus.awaitingApproval => ChatTaskPhase.preparing,
  TaskStatus.dialing ||
  TaskStatus.ringing ||
  TaskStatus.inProgress => ChatTaskPhase.live,
  TaskStatus.summarizing => ChatTaskPhase.wrapping,
  TaskStatus.completed ||
  TaskStatus.failed ||
  TaskStatus.canceled => ChatTaskPhase.ended,
};

/// "1:46" (minutes are not capped at 60).
String chatElapsedLabel(Duration d) =>
    '${d.inMinutes}:${d.inSeconds.remainder(60).toString().padLeft(2, '0')}';

/// The task card for [task] at [now] (design.md §4.1).
/// design.md §8.1: the reason line for a `failureCode`; unknown codes read as one sentence, none as null.
String? failureReasonText(String? code) => switch (code) {
  null => null,
  'busy' => '상대가 통화 중이었어요',
  'no_answer' => '상대가 전화를 받지 않았어요',
  'rejected' => '상대가 전화를 거절했어요',
  'dial_failed' => '전화를 걸지 못했어요',
  'media_failed' => '통화 음성이 연결되지 않았어요',
  'ai_failed' => '음성 AI 문제로 통화를 마쳤어요',
  'no_conversation' => '상대가 받았지만 대화가 이어지지 않았어요',
  'interrupted' => '서버가 다시 시작되어 통화가 멈췄어요',
  // SPEC-SCHED-001 REQ-016: schedule_blocked shows the task's own reason when it has one (chatTaskCardOf).
  'missed' || 'schedule_blocked' => '정한 시각에 걸지 못했어요',
  _ => '전화를 마치지 못했어요',
};

ChatTaskCard chatTaskCardOf(CallTask task, DateTime now) {
  final phase = _phaseOf(task.status);
  String? elapsed;
  if (phase == ChatTaskPhase.live && task.connectedAt != null) {
    final d = now.toUtc().difference(task.connectedAt!.toUtc());
    elapsed = chatElapsedLabel(d.isNegative ? Duration.zero : d);
  }
  String? duration;
  if ((phase == ChatTaskPhase.wrapping || phase == ChatTaskPhase.ended) &&
      task.connectedAt != null &&
      task.endedAt != null) {
    final d = task.endedAt!.difference(task.connectedAt!);
    final s = d.isNegative ? 0 : d.inSeconds;
    duration = s < 60 ? '통화 $s초' : '통화 ${s ~/ 60}분 ${s % 60}초';
  }
  final outcome = task.outcome;
  final summary = outcome?.summary.trim() ?? '';
  return ChatTaskCard(
    phase: phase,
    title: '${task.targetName} 통화',
    subtitle: formatPhone(task.phoneNumber),
    elapsed: elapsed,
    duration: duration,
    resultLabel: outcome?.result.label,
    resultTone: switch (outcome?.result) {
      null => null,
      OutcomeResult.success => ChatResultTone.positive,
      OutcomeResult.failed => ChatResultTone.critical,
      OutcomeResult.partial ||
      OutcomeResult.unverified => ChatResultTone.neutral,
    },
    resultText: summary.isNotEmpty
        ? outcome!.summary
        : task.status == TaskStatus.failed
        ? '${task.targetName} 통화를 마치지 못했어요. [다시 걸기]로 다시 해 볼 수 있어요'
        : null,
    reasonText: task.status != TaskStatus.failed
        ? null
        : task.failureCode == 'schedule_blocked' &&
              (task.error?.trim().isNotEmpty ?? false)
        ? task.error!.trim()
        : failureReasonText(task.failureCode),
  );
}
