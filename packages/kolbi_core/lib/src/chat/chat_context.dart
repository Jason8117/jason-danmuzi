import 'package:meta/meta.dart';

import '../models/call_models.dart';
import '../models/intake_models.dart';
import 'chat_approval.dart' show ChatApprovalItem;
import 'chat_entries.dart';
import 'chat_retention.dart' show maskForStorage;
import '../models/mail_models.dart' show mailHistoryLine;

// SPEC-INTENT-001 REQ-001 (design.md §2.1): the optional context `POST /v1/intake` gets. Pure; the server masks
// phone numbers again and keeps nothing. Only the user's and the assistant's bubbles go out — never result
// blocks, task cards, call text, summaries, attachments or answer blocks.

/// The card waiting in the "지금 할 일" spot, as the server names it.
enum PendingCardKind {
  confirm,
  countdown,
  placeChoice,
  nameForm,
  reminderForm,
  none,

  /// SPEC-SRV-002 REQ-005: no card, but a chat call is live.
  inCall,

  /// SPEC-SRV-002 REQ-005: an in-call approval card holds the slot.
  approval,
}

/// SPEC-SRV-002 REQ-005: the `pending.card` for a sentence and, when a chat call is live, its `pending.call`.
@immutable
class IntakePendingChoice {
  const IntakePendingChoice(this.card, {this.call});

  final PendingCardKind card;

  /// The `pending.call` map, or null when no live call goes with the sentence.
  final Map<String, Object?>? call;
}

/// SPEC-SRV-002 design.md §5.1: the chat task on a call now; with two, the one whose call connected last.
CallTask? liveChatCall(Iterable<CallTask> tasks, Set<String> chatTaskIds) {
  CallTask? live;
  for (final task in tasks) {
    if (task.status != TaskStatus.inProgress ||
        chatTaskIds.lookup(task.id) == null) {
      continue;
    }
    final at = task.connectedAt ?? task.updatedAt;
    final best = live?.connectedAt ?? live?.updatedAt;
    if (live == null || at.isAfter(best!)) live = task;
  }
  return live;
}

Map<String, Object?> _callOf(
  String taskId,
  String targetName, [
  ApprovalRequest? approval,
]) => {
  'taskId': taskId,
  'targetName': targetName,
  if (approval != null)
    'approval': {
      'question': approval.question,
      'kind': approval.kind?.wire ?? '',
      if (approval.amountWon case final won?) 'amountWon': won,
      'options': approval.options,
    },
};

// @MX:ANCHOR: [AUTO] The fixed order of which card a sentence is about (approval > request card > live call).
// @MX:REASON: REQ-005; the server allows call_guidance only with pending.call and approval_reply only on the
// approval card, so this choice decides what the AI may answer at all.
// @MX:SPEC: SPEC-SRV-002 REQ-005
/// The `pending` for the next intake: the approval card first, then the request card ([requestCard], already
/// mapped by the screen; [PendingCardKind.none] when none), then a live chat call. `pending.call` goes along only
/// when [callGuidanceEnabled] (the server lists `call_guidance`).
IntakePendingChoice pendingFor({
  required ChatApprovalItem? approvalHead,
  required PendingCardKind requestCard,
  required Iterable<CallTask> tasks,
  required Set<String> chatTaskIds,
  required bool callGuidanceEnabled,
}) {
  if (approvalHead != null) {
    // The approval's own call always goes along: the AI reads the reply against this question (REQ-004).
    return IntakePendingChoice(
      PendingCardKind.approval,
      call: _callOf(
        approvalHead.taskId,
        approvalHead.targetName,
        approvalHead.approval,
      ),
    );
  }
  final live = callGuidanceEnabled ? liveChatCall(tasks, chatTaskIds) : null;
  final call = live == null ? null : _callOf(live.id, live.targetName);
  if (requestCard != PendingCardKind.none) {
    return IntakePendingChoice(requestCard, call: call);
  }
  return IntakePendingChoice(
    live == null ? PendingCardKind.none : PendingCardKind.inCall,
    call: call,
  );
}

const _historyItems = 6;
const _historyChars = 300;
const _listItems = 5;
const _taskItems = 5;

String _cut(String text, int max) {
  final chars = text.runes.toList();
  return chars.length <= max ? text : String.fromCharCodes(chars.take(max));
}

/// The candidate names of the last answer block when it is the newest non-user entry (REQ-001, AC-015b).
List<String> lookupCandidatesFrom(List<ChatEntry> entries) {
  for (final entry in entries.reversed) {
    if (entry is UserSaid) continue;
    if (entry is LookupAnswer) {
      return [for (final c in entry.result.candidates.take(_listItems)) c.name];
    }
    if (entry is StoredChatEntry) return const [];
  }
  return const [];
}

// @MX:NOTE: [AUTO] What leaves the device for the intent call: bubbles only (masked for storage first),
// the pending card's kind and names, and up to five open tasks. Never sent to the search call (REQ-017).
// @MX:SPEC: SPEC-INTENT-001 REQ-001
/// The `history`, `pending` and `tasks` fields for [CallsRepository.intake].
Map<String, Object?> intakeContextFor({
  required List<ChatEntry> entries,
  required PendingCardKind pendingCard,
  List<String> placeNames = const [],
  List<CallTask> tasks = const [],
  Map<String, Object?>? call,
  String? attachmentNotes,
  List<String> attachmentPhones = const [],
  bool fromAttachment = false,
  bool agentRuns = false,
  bool? mailConnected,
}) {
  final bubbles = _historyOf(entries);
  final history = bubbles.length > _historyItems
      ? bubbles.sublist(bubbles.length - _historyItems)
      : bubbles;
  final open = tasks.where((t) => !t.status.isTerminal).take(_taskItems);
  return {
    if (history.isNotEmpty) 'history': history,
    // SPEC-SRV-002 REQ-020/021: what AI read from the attachments (untrusted data for the model), the numbers it
    // read, and whether this sentence belongs to an attachment flow.
    if (attachmentNotes != null && attachmentNotes.trim().isNotEmpty)
      'attachmentNotes': attachmentNotes,
    if (attachmentPhones.isNotEmpty) 'attachmentPhones': attachmentPhones,
    if (fromAttachment) 'fromAttachment': true,
    // SPEC-AGENT-001 REQ-021: only when the server lists agent_runs; the server still overwrites it.
    if (agentRuns) 'agentRuns': true,
    // SPEC-INTG-002 REQ-011: only toward a server that lists mail_read (null otherwise, so older prompts stay).
    'mailConnected': ?mailConnected,
    'pending': {
      'card': pendingCard.name,
      'placeNames': [
        for (final n in placeNames.take(_listItems)) maskForStorage(n),
      ],
      'lookupCandidates': lookupCandidatesFrom(entries),
      // SPEC-SRV-002 REQ-004: untrusted call text; the server masks it and keeps nothing.
      if (call != null) 'call': call,
    },
    if (open.isNotEmpty)
      'tasks': [
        for (final t in open)
          {
            'id': t.id,
            'name': maskForStorage(t.targetName),
            'kind': t.targetKind == TargetKind.person ? 'person' : 'business',
            'status': t.status.name,
            if (t.callAt case final at?) 'callAt': at.toIso8601String(),
          },
      ],
  };
}

/// Sync audit 1 S1: the open person counterparties' names, sent with a lookup so the server masks them out of
/// the search query (the names go to our server only, never to the search provider).
List<String> personNamesFor(List<CallTask> tasks) => [
  for (final t in tasks)
    if (!t.status.isTerminal && t.targetKind == TargetKind.person) t.targetName,
];

const _attachmentLineChars = 120;

/// SPEC-SRV-002 REQ-020: the `history` line for one stored attachment reading.
String attachmentHistoryLine(AttachmentReading reading) =>
    '[첨부] ${_cut(reading.combined, _attachmentLineChars)}';

/// The conversation as `history` items, oldest first: the user's and the assistant's bubbles and (SPEC-SRV-002
/// REQ-020) one `attachment` item per stored reading. Screen-memory lines are never in [entries].
List<Map<String, String>> _historyOf(List<ChatEntry> entries) => [
  for (final entry in entries)
    if (entry case UserSaid(:final text))
      {'role': 'user', 'text': _cut(maskForStorage(text), _historyChars)}
    else if (entry case AssistantSaid(:final text))
      {'role': 'assistant', 'text': _cut(maskForStorage(text), _historyChars)}
    else if (entry case AttachmentReading())
      {'role': 'attachment', 'text': attachmentHistoryLine(entry)}
    // SPEC-INTG-002 REQ-020: one code-made line per mail result; never its answer, sources, place or amount.
    else if (entry case MailLookupResult(:final reading))
      {'role': 'mail', 'text': mailHistoryLine(reading)},
];

// @MX:ANCHOR: [AUTO] Whether the next sentence belongs to an attachment flow, from the stored conversation only.
// @MX:REASON: SPEC-SRV-002 REQ-021 / OD-16 (A): the call gate (_callFlow) reads this, so it must give the same answer
// after a restart; it ends only with a created task, a cancelled card or the reading leaving the 6-item window.
// @MX:SPEC: SPEC-SRV-002 REQ-021
/// True while a stored [AttachmentReading] is inside the intake history window (6 items) and no `started` or
/// `cancelled` summary was stored after it. Asking back and a card closed for a new request (`movedOn`) do not end it.
bool attachmentFlowFor(List<ChatEntry> entries) {
  final items = _historyOf(entries);
  final window = items.length > _historyItems
      ? items.sublist(items.length - _historyItems)
      : items;
  if (window.every((item) => item['role'] != 'attachment')) return false;
  for (final entry in entries.reversed) {
    if (entry is AttachmentReading) return true;
    if (entry case Summary(
      template: SummaryKind.started || SummaryKind.cancelled,
    )) {
      return false;
    }
  }
  return false;
}
