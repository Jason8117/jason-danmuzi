import 'package:meta/meta.dart';

import '../chat/chat_entities.dart';
import 'call_models.dart';
import 'entity_json.dart';

/// Where the draft's number came from. Shown on the plan card so the user can judge it (SPEC-INTAKE-001 REQ-019).
enum PhoneSource {
  text('말씀하신 번호'),
  history('지난번 통화한 번호'),

  /// "다시 걸기": the number of the task being redialed. App-side only; the server never sends it (SPEC-FOLLOWUP-001).
  previousCall('지난번과 같은 번호'),

  /// Chosen on place selection. App-side only; the server never sends it (SPEC-PLACE-001 REQ-019).
  search('검색 결과');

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
    );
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

  /// The call-time signal: no automatic start of any kind for this request (REQ-012, OD-6 (A)).
  bool get scheduled => callAt != null || callAtRequested;
}

/// REQ-021: the goal sent to the server, with the conditions appended as `\n조건: a / b`.
String goalWithConditions(String goal, List<String> conditions) =>
    conditions.isEmpty ? goal : '$goal\n조건: ${conditions.join(' / ')}';
