import 'package:meta/meta.dart';

import '../chat/chat_entities.dart';
import 'call_models.dart';
import 'entity_json.dart';
import 'mail_models.dart' show MailQuery;
import 'routine_models.dart';

/// Where the draft's number came from. Shown on the plan card so the user can judge it (SPEC-INTAKE-001 REQ-019).
enum PhoneSource {
  text('말씀하신 번호'),
  history('지난번 통화한 번호'),

  /// "다시 걸기": the number of the task being redialed. App-side only; the server never sends it (SPEC-FOLLOWUP-001).
  previousCall('지난번과 같은 번호'),

  /// Chosen on place selection. App-side only; the server never sends it (SPEC-PLACE-001 REQ-019).
  search('검색 결과'),

  /// SPEC-SRV-002 REQ-020: the one number read from the user's attachment; never an automatic start.
  attachment('첨부에서 읽은 번호');

  const PhoneSource(this.label);
  final String label;
}

/// How the server interpreted the request. Unknown values read as [heuristic], the less trusted one.
enum IntakeSource { llm, heuristic }

/// Who the call is for, as the server's AI read it (SPEC-SRV-001 REQ-009). Older servers and unknown values: [unknown].
enum TargetKind {
  business,
  person,
  unknown;

  static TargetKind parse(Object? value) => switch (value) {
    'business' => business,
    'person' => person,
    _ => unknown,
  };
}

String? _string(Object? value) => value is String ? value : null;

List<String> _strings(Object? value) => value is List
    ? value.whereType<String>().toList(growable: false)
    : const [];

/// SPEC-INTENT-001 REQ-002: what the user wants, as the server's AI read it. Unknown values read as [unclear].
enum ChatIntent {
  call,
  lookup,
  answer,
  reminder,
  scheduleChange,
  taskCancel,
  taskEdit,
  cardAction,
  chitchat,
  unclear,

  /// SPEC-SRV-002 REQ-004: something to tell the person on the live call (never sent without [통화에 전하기]).
  callGuidance,

  /// SPEC-SRV-002 REQ-004: the user's answer to the approval card; see [IntakeResult.approvalDecision].
  approvalReply,

  /// SPEC-SRV-002 REQ-004: the user wants the live call ended (the app only points at [통화 끊기]).
  callHangup,

  /// SPEC-AGENT-001 REQ-021: a multi-step run (`POST /v1/runs`); only when the app sent `agentRuns`.
  task,

  /// SPEC-INTG-002 REQ-011: a search of the user's own mail; see [IntakeResult.mailQuery].
  mailLookup;

  static const _wire = {
    'call': call,
    'lookup': lookup,
    'answer': answer,
    'reminder': reminder,
    'schedule_change': scheduleChange,
    'task_cancel': taskCancel,
    'task_edit': taskEdit,
    'card_action': cardAction,
    'chitchat': chitchat,
    'unclear': unclear,
    'call_guidance': callGuidance,
    'approval_reply': approvalReply,
    'call_hangup': callHangup,
    'task': task,
    'mail_lookup': mailLookup,
  };

  static ChatIntent parse(Object? value) => _wire[value] ?? unclear;
}

/// REQ-022: who decided. Unknown values read as [heuristic], the less trusted one.
enum IntentSource {
  llm,
  heuristic,
  fallback;

  static IntentSource parse(Object? value) =>
      values.where((v) => v.name == value).firstOrNull ?? heuristic;
}

/// REQ-002: what the server's AI wants done with the card in the "지금 할 일" spot.
enum CardActionKind { cancel, edit, start, save, pick }

/// SPEC-SRV-002 REQ-004: what the AI read the user's sentence as, for the approval card. Unknown reads as [other].
enum ApprovalReplyDecision {
  approve,
  reject,
  condition,
  question,
  other;

  static ApprovalReplyDecision? parse(Object? json) {
    if (json is! Map) return null;
    return values.where((v) => v.name == json['decision']).firstOrNull ?? other;
  }
}

/// REQ-002: a card action; [index] only for [CardActionKind.pick].
@immutable
class CardAction {
  const CardAction(this.kind, {this.index});
  final CardActionKind kind;
  final int? index;

  static CardAction? tryParse(Object? json) {
    if (json is! Map) return null;
    final kind = CardActionKind.values
        .where((k) => k.name == json['kind'])
        .firstOrNull;
    if (kind == null) return null;
    if (kind != CardActionKind.pick) return CardAction(kind);
    final index = json['index'];
    return index is int && index >= 0 ? CardAction(kind, index: index) : null;
  }
}

/// REQ-004: the question to ask back and up to three choices.
@immutable
class Clarify {
  const Clarify(this.question, this.choices);
  final String question;
  final List<String> choices;

  static Clarify? tryParse(Object? json) {
    if (json is! Map || json['question'] is! String) return null;
    final question = (json['question'] as String).trim();
    if (question.isEmpty) return null;
    return Clarify(question, _strings(json['choices']).take(3).toList());
  }
}

int? _index(Object? value) => value is int && value >= 0 ? value : null;

/// The plan-card draft: what `POST /v1/intake` proposed, before the user edits it.
@immutable
class PlanDraft {
  const PlanDraft({
    required this.goal,
    this.targetName,
    this.phoneNumber,
    this.conditions = const [],
    this.context,
    this.language = CallLanguage.ko,
    this.phoneSource,
    this.numberBlocked = false,
    this.source = IntakeSource.heuristic,
    this.targetKind,
    this.fromAttachment = false,
    this.memoryLines = const [],
    this.placeSearchHeld = false,
  });

  /// REQ-022: what an older server (404 on /v1/intake) gets — the request text as the goal and nothing else.
  factory PlanDraft.blank(String text) => PlanDraft(goal: text.trim());

  /// SPEC-FOLLOWUP-001 REQ-007: redial with the previous task's details; no intake request, no LLM.
  factory PlanDraft.fromTask(CallTask task) => PlanDraft(
    targetName: task.targetName,
    phoneNumber: task.phoneNumber,
    goal: task.goal,
    conditions: task.conditions,
    context: task.context,
    language: task.language,
    phoneSource: PhoneSource.previousCall,
    targetKind: task.targetKind,
  );

  final String? targetName;

  /// E.164, or null when the server found none.
  final String? phoneNumber;
  final String goal;
  final List<String> conditions;
  final String? context;
  final CallLanguage language;
  final PhoneSource? phoneSource;

  /// The request held only an emergency or special-service number.
  final bool numberBlocked;
  final IntakeSource source;

  /// Who the callee is, carried to the plan card so its call keeps the person/business rules (SPEC-SCHED-001
  /// REQ-012, SPEC-INTG-001 REQ-018: no busy ranges for a person). Null when unknown.
  final TargetKind? targetKind;

  /// SPEC-SRV-002 REQ-021: the request came from an attachment flow — screen memory only, never stored or sent.
  /// The confirm and plan cards say so, and nothing built from this draft starts by itself.
  final bool fromAttachment;

  /// SPEC-MEM-001 REQ-010 (OD-8 (A)): one "기억" line per saved fact the intake used — screen memory only, never
  /// stored or sent. The confirm card shows them, and nothing built from such a draft starts by itself.
  final List<String> memoryLines;

  /// SPEC-MEM-001 design.md §3.8-3: the server's memory gate held the place search; the confirm card says so.
  final bool placeSearchHeld;

  /// This draft marked as coming from an attachment flow.
  PlanDraft asFromAttachment() => _copy(fromAttachment: true);

  /// This draft with the memory marks (SPEC-MEM-001 design.md §3.6, §3.8-3).
  PlanDraft withMemory({
    required List<String> lines,
    required bool placeSearchHeld,
  }) => _copy(memoryLines: lines, placeSearchHeld: placeSearchHeld);

  PlanDraft _copy({
    bool? fromAttachment,
    List<String>? memoryLines,
    bool? placeSearchHeld,
  }) => PlanDraft(
    goal: goal,
    targetName: targetName,
    phoneNumber: phoneNumber,
    conditions: conditions,
    context: context,
    language: language,
    phoneSource: phoneSource,
    numberBlocked: numberBlocked,
    source: source,
    targetKind: targetKind,
    fromAttachment: fromAttachment ?? this.fromAttachment,
    memoryLines: memoryLines ?? this.memoryLines,
    placeSearchHeld: placeSearchHeld ?? this.placeSearchHeld,
  );
}

/// A parsed `POST /v1/intake` response. Parsing never throws on unknown or malformed values.
@immutable
class IntakeResult {
  const IntakeResult({
    required this.draft,
    this.missing = const [],
    this.placeQuery,
    this.targetKind = TargetKind.unknown,
    this.servedPlaceQuerySource = false,
    this.nearby,
    this.callAt,
    this.callAtRequested = false,
    this.entities = const [],
    this.contactQueries,
    this.hasIntent = false,
    this.intent = ChatIntent.unclear,
    this.intentConfidence = 0,
    this.intentSource = IntentSource.heuristic,
    this.clarify,
    this.lookupQuery,
    this.lookupQueryDropped,
    this.candidateIndex,
    this.reminder,
    this.cardAction,
    this.taskId,
    this.reply,
    this.approvalDecision,
    this.mailQuery,
    this.mailNotConnected = false,
    this.request,
    this.carryServed = false,
    this.carry,
    this.memoryUsed = const [],
    this.memoryCandidate,
    this.memoryRefused = false,
    this.placeSearchHold = false,
  });

  factory IntakeResult.fromJson(Map<String, dynamic> json) {
    final draft = json['draft'] is Map
        ? (json['draft'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    return IntakeResult(
      draft: PlanDraft(
        targetName: _string(draft['targetName']),
        phoneNumber: _string(draft['phoneNumber']),
        goal: _string(draft['goal']) ?? '',
        conditions: _strings(draft['conditions']),
        context: _string(draft['context']),
        language: CallLanguage.parse(_string(draft['language'])),
        phoneSource: PhoneSource.values
            .where((s) => s.name == json['phoneSource'])
            .firstOrNull,
        numberBlocked: json['numberIssue'] == 'blocked',
        source: json['source'] == 'llm'
            ? IntakeSource.llm
            : IntakeSource.heuristic,
      ),
      missing: _strings(json['missing']),
      placeQuery: _string(json['placeQuery']),
      targetKind: TargetKind.parse(json['targetKind']),
      servedPlaceQuerySource: json.containsKey('placeQuerySource'),
      nearby: json['nearby'] is bool ? json['nearby'] as bool : null,
      callAt: json['callAt'] is String
          ? DateTime.tryParse(json['callAt'] as String)?.toUtc()
          : null,
      callAtRequested: json['callAtRequested'] == true,
      entities: entitiesFromJson(json['entities']),
      contactQueries: json['contactQueries'] is List
          ? (json['contactQueries'] as List).whereType<String>().toList(
              growable: false,
            )
          : null,
      hasIntent: json.containsKey('intent'),
      intent: ChatIntent.parse(json['intent']),
      intentConfidence: switch (json['intentConfidence']) {
        final num n when n >= 0 && n <= 1 => n.toDouble(),
        _ => 0,
      },
      intentSource: IntentSource.parse(json['intentSource']),
      clarify: Clarify.tryParse(json['clarify']),
      lookupQuery: _string(json['lookupQuery']),
      lookupQueryDropped: json['lookupQueryDropped'] == 'person_name'
          ? 'person_name'
          : null,
      candidateIndex: _index(json['candidateIndex']),
      reminder: _reminder(json['reminder']),
      cardAction: CardAction.tryParse(json['cardAction']),
      taskId: _string(json['taskId']),
      reply: _string(json['reply']),
      approvalDecision: ApprovalReplyDecision.parse(json['approvalReply']),
      mailQuery: MailQuery.tryParse(json['mailQuery']),
      mailNotConnected: json['mailNotConnected'] == true,
      request: switch (json['request']) {
        final String r when r.trim().isNotEmpty => r.trim(),
        _ => null,
      },
      carryServed: json.containsKey('carry'),
      carry: switch (json['carry']) {
        final String c when c.trim().isNotEmpty => c.trim(),
        _ => null,
      },
      memoryUsed: json['memoryUsed'] is List
          ? (json['memoryUsed'] as List).whereType<String>().toList(
              growable: false,
            )
          : const [],
      memoryCandidate: IntakeMemoryCandidate.tryParse(json['memoryCandidate']),
      memoryRefused: json['memoryRefused'] == 'sensitive',
      placeSearchHold: json['placeSearchHold'] == true,
    );
  }

  static RoutineDraft? _reminder(Object? json) {
    if (json is! Map || json['title'] is! String) return null;
    final schedule = RoutineSchedule.tryFromJson(json['schedule']);
    final title = (json['title'] as String).trim();
    return schedule == null || title.isEmpty
        ? null
        : RoutineDraft(title: title, schedule: schedule);
  }

  final PlanDraft draft;
  final List<String> missing;

  /// The server's place search term (SPEC-PLACE-001 REQ-023); null from older servers. Never stored.
  final String? placeQuery;

  /// SPEC-SRV-001 REQ-009: who to call, as the AI read it.
  final TargetKind targetKind;

  /// The response had a `placeQuerySource` key: a newer server, whose AI path never uses the sentence rule (REQ-010).
  final bool servedPlaceQuerySource;

  /// The server's "근처" reading; null from older servers (the app rule then applies).
  final bool? nearby;

  /// When the user asked the call to be made, if the server could read it; never used to dial (SCHED-001).
  final DateTime? callAt;

  /// The user asked for a call time, even one the server could not use (REQ-009).
  final bool callAtRequested;

  /// Spans in the request text (REQ-018); kept in screen memory only, never stored (CHAT-005 REQ-020).
  final List<ChatEntity> entities;

  /// SPEC-SCHED-001 REQ-011/020: names to search in the contacts; null when the server sent no such key (older
  /// server: the app then searches for the target name).
  final List<String>? contactQueries;

  /// SPEC-INTENT-001: the response carried `intent` (a new server). Old servers use the fallback path (REQ-009).
  final bool hasIntent;
  final ChatIntent intent;

  /// 0..1; 0 for anything unreadable.
  final double intentConfidence;
  final IntentSource intentSource;
  final Clarify? clarify;

  /// The stand-alone search question (REQ-002); null means "send the sentence as typed" (REQ-012, REQ-017).
  final String? lookupQuery;

  /// Sync audit 1 S1: `person_name` when the server dropped the query for a person's name; the app then asks
  /// again and never sends the sentence instead.
  final String? lookupQueryDropped;

  /// With [ChatIntent.call]: which answer-block candidate the user means (REQ-002, AC-015b).
  final int? candidateIndex;
  final RoutineDraft? reminder;
  final CardAction? cardAction;
  final String? taskId;
  final String? reply;

  /// SPEC-SRV-002: with [ChatIntent.approvalReply] only; null otherwise and from older servers.
  final ApprovalReplyDecision? approvalDecision;

  /// SPEC-INTG-002 REQ-011: with [ChatIntent.mailLookup] only; pass it through [clampMailQuery] before use.
  final MailQuery? mailQuery;

  /// SPEC-INTG-002 REQ-011: the model asked for mail while the app said none is connected ([reply] says so).
  final bool mailNotConnected;

  /// SPEC-MEM-001 design.md §3.3: the stand-alone errand of a task / lookup / call (the conversation-context
  /// variant only). A run is made from it; null means the sentence as typed.
  final String? request;

  /// SPEC-MEM-001 design.md §2.3: the answer had a `carry` key — [carry] then replaces (or, null, clears) the
  /// stored line. False from older servers: the stored line is left alone.
  final bool carryServed;
  final String? carry;

  /// SPEC-MEM-001 design.md §3.3: the ids of the saved facts the model used (after the server's gate).
  final List<String> memoryUsed;
  final IntakeMemoryCandidate? memoryCandidate;

  /// The server refused a candidate as sensitive (`memoryRefused: "sensitive"`).
  final bool memoryRefused;

  /// SPEC-MEM-001 design.md §3.8-3: the gate stopped the place search; the confirm card opens without searching.
  final bool placeSearchHold;

  /// The call-time signal: no automatic start of any kind for this request (REQ-012, OD-6 (A)).
  bool get scheduled => callAt != null || callAtRequested;

  /// This answer with [next] as its draft (SPEC-MEM-001: the draft that carries the "기억" lines).
  IntakeResult withDraft(PlanDraft next) => IntakeResult(
    draft: next,
    missing: missing,
    placeQuery: placeQuery,
    targetKind: targetKind,
    servedPlaceQuerySource: servedPlaceQuerySource,
    nearby: nearby,
    callAt: callAt,
    callAtRequested: callAtRequested,
    entities: entities,
    contactQueries: contactQueries,
    hasIntent: hasIntent,
    intent: intent,
    intentConfidence: intentConfidence,
    intentSource: intentSource,
    clarify: clarify,
    lookupQuery: lookupQuery,
    lookupQueryDropped: lookupQueryDropped,
    candidateIndex: candidateIndex,
    reminder: reminder,
    cardAction: cardAction,
    taskId: taskId,
    reply: reply,
    approvalDecision: approvalDecision,
    mailQuery: mailQuery,
    mailNotConnected: mailNotConnected,
    request: request,
    carryServed: carryServed,
    carry: carry,
    memoryUsed: memoryUsed,
    memoryCandidate: memoryCandidate,
    memoryRefused: memoryRefused,
    placeSearchHold: placeSearchHold,
  );
}

/// SPEC-MEM-001 design.md §3.3: a fact the model offers to remember (`told` saves at once, `noticed` asks).
@immutable
class IntakeMemoryCandidate {
  const IntakeMemoryCandidate({
    required this.kind,
    required this.category,
    required this.text,
  });

  static IntakeMemoryCandidate? tryParse(Object? json) {
    if (json is! Map) return null;
    final kind = json['kind'];
    final category = json['category'];
    final text = json['text'];
    if (kind is! String || category is! String || text is! String) return null;
    if (kind != 'told' && kind != 'noticed') return null;
    return IntakeMemoryCandidate(kind: kind, category: category, text: text);
  }

  /// `told` or `noticed`.
  final String kind;
  final String category;
  final String text;
}

/// REQ-021: the goal sent to the server, with the conditions appended as `\n조건: a / b`.
String goalWithConditions(String goal, List<String> conditions) =>
    conditions.isEmpty ? goal : '$goal\n조건: ${conditions.join(' / ')}';
