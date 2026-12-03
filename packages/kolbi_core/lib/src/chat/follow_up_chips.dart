import 'package:meta/meta.dart';

import '../follow_up.dart' show offersCalendarDraft;
import '../models/call_models.dart';
import '../models/intake_models.dart';
import '../models/routine_models.dart';

/// The reminder a [FollowUpKind.setReminder] chip fills the form with (REQ-018).
@immutable
class FollowUpReminder {
  const FollowUpReminder({required this.title, this.schedule});

  final String title;

  /// Null: the form's defaults.
  final RoutineSchedule? schedule;
}

/// One chip of a finished task card's follow-up row (SPEC-CHAT-003 REQ-013).
@immutable
class FollowUpChip {
  const FollowUpChip({
    required this.kind,
    required this.label,
    this.followUp,
    this.reminder,
  });

  final FollowUpKind kind;

  /// The server's label when it sent one, otherwise the kind's fixed text.
  final String label;

  /// The `followUps` index this chip stands in for; that line is hidden while the chip is shown (REQ-011).
  final int? followUp;
  final FollowUpReminder? reminder;
}

/// The fixed text of each kind when the server sent no label.
String followUpFixedLabel(FollowUpKind kind) => switch (kind) {
  FollowUpKind.addCalendar => '캘린더에 넣기',
  FollowUpKind.callAgain => '다시 걸기',
  FollowUpKind.callAgainChanged => '조건 바꿔 다시',
  FollowUpKind.setReminder => '알림 만들기',
  FollowUpKind.shareResult => '결과 공유',
  FollowUpKind.openMap => '지도에서 보기',
};

/// At most this many chips in a row (OD-5 (A)).
const followUpChipLimit = 3;

// @MX:ANCHOR: [AUTO] The only place that decides a chat task card's follow-up chips.
// @MX:REASON: Meaning comes from the server's nextActions; only run conditions are checked here and no text is
// read (REQ-023, AC-023 forbids RegExp and text matching in this file).
// @MX:SPEC: SPEC-CHAT-003 REQ-013
/// The chips for [task]. The calendar connection is not an input: it only decides the sheet after a tap.
List<FollowUpChip> followUpChipsFor(CallTask task) {
  final outcome = task.outcome;
  if (task.status != TaskStatus.completed || outcome == null) return const [];
  final failed = outcome.result == OutcomeResult.failed;
  bool allowed(FollowUpKind kind, NextAction? action) => switch (kind) {
    FollowUpKind.addCalendar => !failed && offersCalendarDraft(outcome),
    FollowUpKind.callAgain => false,
    FollowUpKind.callAgainChanged => true,
    FollowUpKind.setReminder => action?.reminderTitle != null,
    FollowUpKind.shareResult => !failed,
    FollowUpKind.openMap => task.targetKind != TargetKind.person,
  };
  final actions = outcome.nextActions;
  // Sync audit 1 N2: a newer server's list of kinds this app cannot read (all dropped while reading) counts as
  // no list, so the structural fallback still offers its chips.
  if (actions == null || actions.isEmpty) {
    return [
      for (final kind in const [
        FollowUpKind.addCalendar,
        FollowUpKind.shareResult,
      ])
        if (allowed(kind, null))
          FollowUpChip(kind: kind, label: followUpFixedLabel(kind)),
    ];
  }
  final chips = <FollowUpChip>[];
  final seen = <FollowUpKind>{};
  for (final action in actions) {
    if (chips.length == followUpChipLimit) break;
    if (!allowed(action.kind, action) || !seen.add(action.kind)) continue;
    final title = action.reminderTitle;
    chips.add(
      FollowUpChip(
        kind: action.kind,
        label: action.label.isEmpty
            ? followUpFixedLabel(action.kind)
            : action.label,
        followUp: action.followUp,
        reminder: action.kind == FollowUpKind.setReminder && title != null
            ? FollowUpReminder(title: title, schedule: action.reminderSchedule)
            : null,
      ),
    );
  }
  return List.unmodifiable(chips);
}
