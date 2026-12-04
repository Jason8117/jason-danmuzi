import '../models/call_models.dart';
import '../models/intake_models.dart';
import 'chat_entries.dart';
import 'chat_retention.dart' show maskForStorage;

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
}) {
  final bubbles = [
    for (final entry in entries)
      if (entry case UserSaid(:final text))
        {'role': 'user', 'text': _cut(maskForStorage(text), _historyChars)}
      else if (entry case AssistantSaid(:final text))
        {
          'role': 'assistant',
          'text': _cut(maskForStorage(text), _historyChars),
        },
  ];
  final history = bubbles.length > _historyItems
      ? bubbles.sublist(bubbles.length - _historyItems)
      : bubbles;
  final open = tasks.where((t) => !t.status.isTerminal).take(_taskItems);
  return {
    if (history.isNotEmpty) 'history': history,
    'pending': {
      'card': pendingCard.name,
      'placeNames': [
        for (final n in placeNames.take(_listItems)) maskForStorage(n),
      ],
      'lookupCandidates': lookupCandidatesFrom(entries),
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
