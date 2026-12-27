import 'package:meta/meta.dart';

import '../contacts/contact_match.dart';

import '../autopilot/autopilot.dart';
import '../models/agent_models.dart';
import '../models/intake_models.dart';
import '../models/lookup_models.dart';
import '../models/mail_models.dart';
import '../models/place_models.dart';
import 'chat_attachments.dart';
import '../memory/memory.dart' show MemoryCategory;

// SPEC-CHAT-001 design.md §3.1: the nine kinds of conversation entry. Only the four stored kinds have a JSON
// form (schema version 1); pending cards and the working line live in memory and can never reach a store.

/// The stored entry schema (SPEC-CHAT-004 reads and writes this version).
const chatSchemaVersion = 1;

/// One line of the conversation. [createdAt] is always kept in UTC.
@immutable
sealed class ChatEntry {
  ChatEntry({required this.id, required DateTime createdAt})
    : createdAt = createdAt.toUtc();

  final String id;
  final DateTime createdAt;
}

/// The kinds a conversation store holds (user said, assistant said, summary, task status, attachments).
sealed class StoredChatEntry extends ChatEntry {
  StoredChatEntry({required super.id, required super.createdAt});

  /// `userSaid`, `assistantSaid`, `summary`, `taskStatus`, `userAttachment`, `routine` or `lookupAnswer`.
  String get kind;

  Map<String, Object?> get payload;

  Map<String, Object?> toJson() => {
    'schemaVersion': chatSchemaVersion,
    'id': id,
    'createdAt': createdAt.toIso8601String(),
    'kind': kind,
    'payload': payload,
  };

  /// Null for anything this version cannot read (another schema version, an unknown kind, a broken field).
  static StoredChatEntry? fromJson(Map<String, Object?> json) {
    if (json['schemaVersion'] != chatSchemaVersion) return null;
    final id = json['id'];
    final at = json['createdAt'] is String
        ? DateTime.tryParse(json['createdAt']! as String)
        : null;
    final payload = json['payload'];
    if (id is! String || at == null || payload is! Map) return null;
    final p = payload.cast<String, Object?>();
    switch (json['kind']) {
      case 'userSaid':
        final text = p['text'];
        if (text is! String) return null;
        return UserSaid(
          id: id,
          createdAt: at,
          text: text,
          spoken: p['spoken'] == true,
        );
      case 'assistantSaid':
        final text = p['text'];
        if (text is! String) return null;
        return AssistantSaid(id: id, createdAt: at, text: text);
      case 'summary':
        final kind = SummaryKind.values
            .where((k) => k.name == p['template'])
            .firstOrNull;
        if (kind == null) return null;
        if (kind == SummaryKind.started) {
          final name = p['targetName'];
          if (name is! String) return null;
          return Summary.started(id: id, createdAt: at, targetName: name);
        }
        return Summary(id: id, createdAt: at, kind: kind);
      case 'taskStatus':
        final taskId = p['taskId'];
        final name = p['targetName'];
        if (taskId is! String || name is! String) return null;
        return ChatTaskStatus(
          id: id,
          createdAt: at,
          taskId: taskId,
          targetName: name,
        );
      case 'routine':
        // SPEC-CHAT-003 REQ-022: the routine card keeps only its id and title; the rest is read live.
        final routineId = p['routineId'];
        final title = p['title'];
        if (routineId is! String || title is! String) return null;
        return ChatRoutine(
          id: id,
          createdAt: at,
          routineId: routineId,
          title: title,
        );
      case 'lookupAnswer':
        // SPEC-INTENT-001 REQ-024: the answer block; a broken field drops the whole row (CHAT-004 rule).
        if (p['answer'] is! String) return null;
        if (p['candidates'] is! List || p['sources'] is! List) return null;
        return LookupAnswer(
          id: id,
          createdAt: at,
          result: LookupResult.fromJson(p),
          memoryLines: _strings(p['memoryLines']),
        );
      case 'attachmentReading':
        // SPEC-SRV-002 REQ-019: one bad item drops the whole entry, like an attachment entry.
        final forEntryId = p['forEntryId'];
        final combined = p['combined'];
        final items = p['items'];
        if (forEntryId is! String || combined is! String || items is! List) {
          return null;
        }
        final read = items.map(AttachmentReadingItem.fromJson).toList();
        if (read.any((i) => i == null)) return null;
        return AttachmentReading(
          id: id,
          createdAt: at,
          forEntryId: forEntryId,
          items: read.cast(),
          combined: combined,
        );
      case 'mailLookup':
        // SPEC-INTG-002 REQ-020: an older app skips this kind; a broken field drops the whole row.
        final reading = MailReading.fromJson(p);
        if (reading == null) return null;
        return MailLookupResult(id: id, createdAt: at, reading: reading);
      case 'run':
        // SPEC-AGENT-001 REQ-014 / AC-014d: an older app skips this kind (the default below).
        return ChatRun.fromPayload(id, at, p);
      case 'memoryNote':
        // SPEC-MEM-001 design.md §5.2: an older app skips this kind (the default below).
        final note = MemoryNoteKind.values
            .where((k) => k.name == p['note'])
            .firstOrNull;
        final text = p['text'];
        if (note == null || text is! String) return null;
        return MemoryNote(
          id: id,
          createdAt: at,
          note: note,
          text: text,
          memoryId: p['memoryId'] is String ? p['memoryId']! as String : null,
          category: MemoryCategory.parse(p['category']),
        );
      case 'userAttachment':
        // SPEC-CHAT-005 design.md §11.3: one bad item drops the whole entry (audit S11).
        final items = p['items'];
        if (items is! List || items.isEmpty) return null;
        final read = items.map(ChatAttachment.fromJson).toList();
        if (read.any((i) => i == null)) return null;
        // Sync audit 1 N5: every file belongs to this entry ("{ID}-…"), never to another message.
        if (read.any((i) => !i!.file.startsWith('$id-'))) return null;
        return UserAttachment(id: id, createdAt: at, items: read.cast());
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is StoredChatEntry &&
      other.runtimeType == runtimeType &&
      other.id == id &&
      other.createdAt == createdAt &&
      _mapEquals(other.payload, payload);

  @override
  int get hashCode =>
      Object.hash(runtimeType, id, createdAt, Object.hashAll(payload.values));
}

bool _mapEquals(Map<String, Object?> a, Map<String, Object?> b) =>
    a.length == b.length &&
    a.keys.every((k) => b.containsKey(k) && _valueEquals(b[k], a[k]));

bool _valueEquals(Object? a, Object? b) => switch ((a, b)) {
  (final List x, final List y) =>
    x.length == y.length &&
        [for (var i = 0; i < x.length; i++) _valueEquals(x[i], y[i])]
            .every((e) => e),
  (final Map x, final Map y) => _mapEquals(
    x.cast<String, Object?>(),
    y.cast<String, Object?>(),
  ),
  _ => a == b,
};

/// SPEC-AGENT-001 REQ-014 (OD-4 (A)): a run started from the conversation, kept by CHAT-004 rules. It holds the
/// run id, the (server-masked) request, a line per step, the result summary and the record lines; never the
/// place candidates, the full number of a confirm card or any evidence image. The live card reads the run itself.
final class ChatRun extends StoredChatEntry {
  ChatRun({
    required super.id,
    required super.createdAt,
    required this.runId,
    required this.request,
    required this.status,
    this.steps = const [],
    this.resultSummary,
    this.records = const [],
    this.comparison,
    this.sourceHosts = const [],
    this.memoryLines = const [],
  });

  /// The stored copy of [run] (design.md §7): step purposes and levels, no confirm card contents.
  /// SPEC-MEM-001: [memoryLines] are the saved facts the run was sent with (the card's "기억" lines).
  factory ChatRun.fromRun(
    AgentRun run, {
    required String id,
    required DateTime createdAt,
    List<String> memoryLines = const [],
  }) => ChatRun(
    id: id,
    createdAt: createdAt,
    runId: run.id,
    request: run.request,
    status: run.status,
    steps: [
      for (final s in run.steps)
        ChatRunStep(purpose: s.purpose, risk: s.risk, status: s.status),
    ],
    resultSummary: run.resultSummary ?? run.refusalMessage,
    records: [
      for (final r
          in run.records.length > chatRunRecordLimit
              ? run.records.sublist(run.records.length - chatRunRecordLimit)
              : run.records)
        ChatRunRecord(at: r.at, actor: r.actor, text: r.text),
    ],
    // SPEC-WEB-001 REQ-020 (design.md §8): the table, the summary and the source hosts; never evidence text.
    comparison: run.comparison?.storedCopy((t) => t),
    sourceHosts: {for (final s in run.sources) s.host}.take(10).toList(),
    memoryLines: memoryLines,
  );

  static ChatRun? fromPayload(String id, DateTime at, Map<String, Object?> p) {
    final runId = p['runId'];
    final request = p['request'];
    final steps = p['steps'];
    final records = p['records'];
    if (runId is! String || request is! String) return null;
    if (steps is! List || records is! List) return null;
    final readSteps = [
      for (final s in steps)
        if (s is Map && s['purpose'] is String)
          ChatRunStep(
            purpose: s['purpose'] as String,
            risk: RiskLevel.parse(s['risk']),
            status: RunStepStatus.parse(s['status']),
          )
        else
          null,
    ];
    final readRecords = [
      for (final r in records)
        if (r is Map && r['text'] is String && r['at'] is String)
          ChatRunRecord(
            at: DateTime.tryParse(r['at'] as String)?.toUtc() ?? at,
            actor: RecordActor.parse(r['actor']),
            text: r['text'] as String,
          )
        else
          null,
    ];
    // CHAT-004 rule: one broken item drops the whole entry.
    if (readSteps.contains(null) || readRecords.contains(null)) return null;
    return ChatRun(
      id: id,
      createdAt: at,
      runId: runId,
      request: request,
      status: RunStatus.parse(p['status']),
      steps: readSteps.cast(),
      resultSummary: p['resultSummary'] as String?,
      records: readRecords.cast(),
      comparison: RunComparison.fromJson(p['comparison']),
      sourceHosts: [
        for (final h
            in (p['sourceHosts'] is List
                ? p['sourceHosts']! as List
                : const []))
          if (h is String) h,
      ],
      memoryLines: _strings(p['memoryLines']),
    );
  }

  final String runId;
  final String request;
  final RunStatus status;
  final List<ChatRunStep> steps;
  final String? resultSummary;
  final List<ChatRunRecord> records;

  /// SPEC-WEB-001: the comparison table (rows keep only their host) and the hosts of the sources used.
  final RunComparison? comparison;
  final List<String> sourceHosts;

  /// SPEC-MEM-001 REQ-010 / OD-10: one "기억" line per saved fact this run took (masked like any text).
  final List<String> memoryLines;

  @override
  String get kind => 'run';

  @override
  Map<String, Object?> get payload => {
    'runId': runId,
    'request': request,
    'status': status.wire,
    'steps': [
      for (final s in steps)
        {'purpose': s.purpose, 'risk': s.risk.wire, 'status': s.status.wire},
    ],
    'resultSummary': ?resultSummary,
    'records': [
      for (final r in records)
        {'at': r.at.toIso8601String(), 'actor': r.actor.name, 'text': r.text},
    ],
    'comparison': ?comparison?.toJson(),
    if (sourceHosts.isNotEmpty) 'sourceHosts': sourceHosts,
    if (memoryLines.isNotEmpty) 'memoryLines': memoryLines,
  };
}

/// String items of a stored list; anything else is skipped.
List<String> _strings(Object? value) => [
  if (value is List)
    for (final v in value)
      if (v is String) v,
];

/// The record lines a [ChatRun] keeps at most (the newest), so one run never fills the 256KB record.
const chatRunRecordLimit = 60;

@immutable
class ChatRunStep {
  const ChatRunStep({
    required this.purpose,
    required this.risk,
    required this.status,
  });
  final String purpose;
  final RiskLevel risk;
  final RunStepStatus status;
}

@immutable
class ChatRunRecord {
  const ChatRunRecord({
    required this.at,
    required this.actor,
    required this.text,
  });
  final DateTime at;
  final RecordActor actor;
  final String text;
}

/// SPEC-CHAT-005 REQ-020 (OD-11): what the user attached, as names, sizes, kinds and file names on this device.
/// The bytes live only in the device's attachment folder; nothing here reaches the server.
final class UserAttachment extends StoredChatEntry {
  UserAttachment({
    required super.id,
    required super.createdAt,
    required List<ChatAttachment> items,
  }) : items = List.unmodifiable(items);

  final List<ChatAttachment> items;

  @override
  String get kind => 'userAttachment';

  @override
  Map<String, Object?> get payload => {
    'items': [for (final i in items) i.toJson()],
  };
}

/// What the user sent, typed or [spoken].
final class UserSaid extends StoredChatEntry {
  UserSaid({
    required super.id,
    required super.createdAt,
    required this.text,
    required this.spoken,
  });

  final String text;
  final bool spoken;

  @override
  String get kind => 'userSaid';

  @override
  Map<String, Object?> get payload => {'text': text, 'spoken': spoken};
}

/// The assistant's answer, a question back, or an error.
final class AssistantSaid extends StoredChatEntry {
  AssistantSaid({
    required super.id,
    required super.createdAt,
    required this.text,
  });

  final String text;

  @override
  String get kind => 'assistantSaid';

  @override
  Map<String, Object?> get payload => {'text': text};
}

/// The fixed one-line templates a finished pending card leaves behind (design.md §3.1).
enum SummaryKind {
  chosePlace,
  cancelled,
  movedOn,
  toPlanCard,
  toPlaceList,
  profileSaved,

  /// The only template with a place name: the target of the task that was actually created.
  started,

  /// SPEC-CHAT-002 REQ-003, REQ-004, REQ-009: in-call answers and hang-up, never with a name or the question.
  approvalApproved,
  approvalRejected,
  approvalExpired,
  hungUp,

  /// SPEC-CHAT-003 REQ-014: a calendar event was added from a chip; no calendar name and no title.
  calendarAdded,
}

/// A fixed-template line. Only [SummaryKind.started] carries a name, so a place that was merely shown or
/// chosen can never end up in a stored summary.
final class Summary extends StoredChatEntry {
  Summary({
    required super.id,
    required super.createdAt,
    required SummaryKind kind,
  }) : template = kind,
       targetName = null {
    if (kind == SummaryKind.started) {
      throw ArgumentError.value(kind, 'kind', 'use Summary.started');
    }
  }

  Summary.started({
    required super.id,
    required super.createdAt,
    required String this.targetName,
  }) : template = SummaryKind.started;

  final SummaryKind template;
  final String? targetName;

  String get text => switch (template) {
    SummaryKind.chosePlace => '장소를 골랐어요',
    SummaryKind.cancelled => '취소했어요. 전화는 걸지 않았어요',
    SummaryKind.movedOn => '앞의 부탁은 걸지 않고 새 부탁으로 넘어갔어요',
    SummaryKind.toPlanCard => '계획 카드에서 이어 가요',
    SummaryKind.toPlaceList => '장소 목록 화면에서 이어 가요',
    SummaryKind.profileSaved => '이름을 저장했어요',
    SummaryKind.started => '$targetName에 전화를 시작했어요',
    SummaryKind.approvalApproved => '승인 요청에 답했어요(승인)',
    SummaryKind.approvalRejected => '승인 요청에 답했어요(거절)',
    SummaryKind.approvalExpired => '승인 요청에 답하지 않아 거절됐어요',
    SummaryKind.hungUp => '통화를 끊었어요',
    SummaryKind.calendarAdded => '캘린더에 일정을 넣었어요',
  };

  @override
  String get kind => 'summary';

  @override
  Map<String, Object?> get payload => {
    'template': template.name,
    if (targetName != null) 'targetName': targetName,
  };
}

/// A task created from the conversation; its state is read from the task list, never stored.
///
/// Named `ChatTaskStatus` because `TaskStatus` is already the task status enum in this package.
final class ChatTaskStatus extends StoredChatEntry {
  ChatTaskStatus({
    required super.id,
    required super.createdAt,
    required this.taskId,
    required this.targetName,
  });

  final String taskId;
  final String targetName;

  @override
  String get kind => 'taskStatus';

  @override
  Map<String, Object?> get payload => {
    'taskId': taskId,
    'targetName': targetName,
  };
}

/// SPEC-CHAT-003 REQ-022: a reminder routine saved from the conversation. Only its id and title are stored; the
/// schedule, the next alarm and the on/off state are read from the routine list.
final class ChatRoutine extends StoredChatEntry {
  ChatRoutine({
    required super.id,
    required super.createdAt,
    required this.routineId,
    required this.title,
  });

  final String routineId;
  final String title;

  @override
  String get kind => 'routine';

  @override
  Map<String, Object?> get payload => {'routineId': routineId, 'title': title};
}

/// SPEC-INTENT-001 REQ-024 (OD-9 (A)): a lookup answer block, kept with its candidates and sources so the answer
/// still shows what it rests on after a restart.
final class LookupAnswer extends StoredChatEntry {
  LookupAnswer({
    required super.id,
    required super.createdAt,
    required this.result,
    this.memoryLines = const [],
  });

  final LookupResult result;

  /// SPEC-MEM-001 OD-10 (A): one "기억" line per saved fact the search query used.
  final List<String> memoryLines;

  @override
  String get kind => 'lookupAnswer';

  @override
  Map<String, Object?> get payload => {
    ...result.toJson(),
    if (memoryLines.isNotEmpty) 'memoryLines': memoryLines,
  };
}

/// SPEC-MEM-001 design.md §5.2: what a memory line in the conversation says.
enum MemoryNoteKind {
  /// "이렇게 기억했어요: …" with [고치기] [지우기].
  saved,

  /// "기억해 둘까요? …" with [기억하기]; saved only on that tap (OD-3 (A)).
  suggested,

  /// "이런 정보는 기억하지 않아요".
  refused,

  /// "기억이 가득 찼어요 …" with [기억 화면 열기].
  full,

  /// "기억이 꺼져 있어요" with [기억 화면 열기].
  off,
}

/// SPEC-MEM-001 design.md §5.2: a memory line (read-back, suggestion, refusal). Stored with the conversation, never
/// sent as history (the fact would reach the model twice). [text] is the fact; [memoryId] the saved one.
final class MemoryNote extends StoredChatEntry {
  MemoryNote({
    required super.id,
    required super.createdAt,
    required this.note,
    this.text = '',
    this.memoryId,
    this.category,
  });

  final MemoryNoteKind note;
  final String text;
  final String? memoryId;

  /// The category a suggestion saves into.
  final MemoryCategory? category;

  @override
  String get kind => 'memoryNote';

  @override
  Map<String, Object?> get payload => {
    'note': note.name,
    'text': text,
    'memoryId': ?memoryId,
    'category': ?category?.wire,
  };
}

/// SPEC-SRV-002 REQ-019 (OD-11 (A)): what AI read from the attachments of [forEntryId], stored with numbers masked.
/// The phone, date and amount chips are screen memory only.
final class AttachmentReading extends StoredChatEntry {
  AttachmentReading({
    required super.id,
    required super.createdAt,
    required this.forEntryId,
    required List<AttachmentReadingItem> items,
    required this.combined,
  }) : items = List.unmodifiable(items);

  /// The [UserAttachment] this reading belongs to.
  final String forEntryId;
  final List<AttachmentReadingItem> items;
  final String combined;

  @override
  String get kind => 'attachmentReading';

  @override
  Map<String, Object?> get payload => {
    'forEntryId': forEntryId,
    'items': [
      for (final i in items)
        {'index': i.index, 'kind': i.kind, 'summary': i.summary},
    ],
    'combined': combined,
  };
}

/// SPEC-INTG-002 REQ-020 (OD-13): what was read from the user's mail — the answer, the items and the source lines
/// (sender, subject, date). Never a mail body. The intake history sees it only as [mailHistoryLine].
final class MailLookupResult extends StoredChatEntry {
  MailLookupResult({
    required super.id,
    required super.createdAt,
    required this.reading,
  });

  final MailReading reading;

  @override
  String get kind => 'mailLookup';

  @override
  Map<String, Object?> get payload => reading.toJson();
}

/// One attachment's summary in an [AttachmentReading].
@immutable
class AttachmentReadingItem {
  const AttachmentReadingItem({
    required this.index,
    required this.kind,
    required this.summary,
  });

  final int index;

  /// `image` or `pdf`.
  final String kind;
  final String summary;

  static AttachmentReadingItem? fromJson(Object? json) {
    if (json is! Map) return null;
    final index = json['index'];
    final kind = json['kind'];
    final summary = json['summary'];
    if (index is! int ||
        (kind != 'image' && kind != 'pdf') ||
        summary is! String) {
      return null;
    }
    return AttachmentReadingItem(
      index: index,
      kind: kind as String,
      summary: summary,
    );
  }
}

/// "부탁을 살펴보고 있어요" while intake answers; screen only.
final class Working extends ChatEntry {
  Working({required super.id, required super.createdAt});

  String get text => '부탁을 살펴보고 있어요';
}

/// The four card kinds that wait for the user, for the command table.
enum ChatPromptKind { profile, confirm, countdown, places, contactPick }

/// A card in the "지금 할 일" slot (at most one). Never stored, never restored.
sealed class PendingEntry extends ChatEntry {
  PendingEntry({required super.id, required super.createdAt});

  ChatPromptKind get promptKind;
}

/// The name form; [text] is the request waiting for it.
final class ProfilePrompt extends PendingEntry {
  ProfilePrompt({
    required super.id,
    required super.createdAt,
    required this.text,
  });

  final String text;

  @override
  ChatPromptKind get promptKind => ChatPromptKind.profile;
}

final class ConfirmPrompt extends PendingEntry {
  ConfirmPrompt({
    required super.id,
    required super.createdAt,
    required this.draft,
    this.focusNumber = false,
    this.scheduleMode = false,
    this.callAt,
    this.targetKind,
    this.editGoal = false,
  });

  final PlanDraft draft;

  /// SPEC-CHAT-003 REQ-015: [조건 바꿔 다시] opens the card with "부탁할 일" already being edited.
  final bool editGoal;

  /// SPEC-SRV-001 REQ-011: a person without a number; the empty number field takes the focus.
  final bool focusNumber;

  /// SPEC-SCHED-001 REQ-014: the card shows the call time and [예약하기]; only when the server lists
  /// `scheduled_calls` and the intake had a call-time signal.
  final bool scheduleMode;

  /// The time the server read (`IntakeResult.callAt`); null when it could not read one. Never read from text.
  final DateTime? callAt;

  /// REQ-015 (1): sent with every request the card starts.
  final TargetKind? targetKind;

  @override
  ChatPromptKind get promptKind => ChatPromptKind.confirm;
}

/// The countdown. [placeStart] is the search a place came from, so [수정] can search the same term again.
final class CountdownPrompt extends PendingEntry {
  CountdownPrompt({
    required super.id,
    required super.createdAt,
    required this.start,
    this.placeStart,
  });

  final AutoDialStart start;
  final PlaceSearchStart? placeStart;

  @override
  ChatPromptKind get promptKind => ChatPromptKind.countdown;
}

/// Place candidates; the results themselves live only in the card widget (D-8).
final class PlacesPrompt extends PendingEntry {
  PlacesPrompt({
    required super.id,
    required super.createdAt,
    required this.start,
    required this.autoPick,
  });

  final PlaceSearchStart start;

  /// Whether the card's first automatic search may pick a place (SPEC-CHAT-001 REQ-019).
  final bool autoPick;

  @override
  ChatPromptKind get promptKind => ChatPromptKind.places;
}

/// SPEC-SCHED-001 REQ-020: more than one contact matched. The candidates live in memory only, never stored
/// (REQ-022). Picking one opens [draft] with that number.
final class ContactPickPrompt extends PendingEntry {
  ContactPickPrompt({
    required super.id,
    required super.createdAt,
    required this.draft,
    required this.candidates,
    this.scheduleMode = false,
    this.callAt,
    this.targetKind,
  });

  final PlanDraft draft;
  final List<ContactCandidate> candidates;
  final bool scheduleMode;
  final DateTime? callAt;
  final TargetKind? targetKind;

  @override
  ChatPromptKind get promptKind => ChatPromptKind.contactPick;
}

/// One candidate as the command table sees it.
@immutable
class ChatCandidate {
  const ChatCandidate({required this.name, required this.callable});

  final String name;
  final bool callable;
}

/// What the command table knows about the pending card (design.md §4).
@immutable
class ChatPrompt {
  const ChatPrompt({
    required this.kind,
    this.sending = false,
    this.candidates,
    this.generation = 0,
    this.seenGeneration,
    this.scheduleMode = false,
  });

  final ChatPromptKind kind;

  /// SPEC-SCHED-001: the confirm card is in schedule mode ([예약하기] / [지금 걸기]); only the hints change.
  final bool scheduleMode;

  /// The create request went out and has not answered.
  final bool sending;

  /// The candidates shown now, in their shown order; null while there are no results yet.
  final List<ChatCandidate>? candidates;

  /// Bumped whenever the candidate list changes.
  final int generation;

  /// [generation] when the user started typing or listening; null when unknown.
  final int? seenGeneration;
}
