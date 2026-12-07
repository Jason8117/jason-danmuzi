import 'dart:math';

import 'package:meta/meta.dart';

import 'agent_models.dart' show RiskLevel;

import '../chat/chat_entities.dart';
import '../connections/busy_times.dart' show TimeRange;
import '../format/seoul_time.dart' show seoulIsoOf;
import 'entity_json.dart';
import 'intake_models.dart';
import 'routine_models.dart';

enum CallLanguage {
  ko('한국어'),
  en('English');

  const CallLanguage(this.label);
  final String label;

  static CallLanguage parse(String? value) => CallLanguage.values.firstWhere(
    (l) => l.name == value,
    orElse: () => CallLanguage.ko,
  );
}

enum TaskStatus {
  /// SPEC-SCHED-001 REQ-013: waiting on the server for its call time; not live, not ongoing, not finished.
  scheduled('예약됨'),
  planning('계획 세우는 중'),
  awaitingApproval('확인 필요'),
  dialing('전화 거는 중'),
  ringing('신호 가는 중'),
  inProgress('통화 중'),
  summarizing('결과 정리 중'),
  completed('완료'),
  failed('실패'),
  canceled('취소됨');

  const TaskStatus(this.label);
  final String label;

  static const _wire = {
    'scheduled': scheduled,
    'planning': planning,
    'awaiting_approval': awaitingApproval,
    'dialing': dialing,
    'ringing': ringing,
    'in_progress': inProgress,
    'summarizing': summarizing,
    'completed': completed,
    'failed': failed,
    'canceled': canceled,
  };

  static TaskStatus parse(String? value) => _wire[value] ?? failed;

  bool get isLiveCall =>
      this == dialing || this == ringing || this == inProgress;
  bool get isTerminal =>
      this == completed || this == failed || this == canceled;

  /// Started and not finished: a scheduled task has not started yet (SPEC-SCHED-001 design.md §6.5).
  bool get isOngoing =>
      !isTerminal && this != awaitingApproval && this != scheduled;
}

enum Speaker { agent, callee, system }

enum ApprovalStatus { pending, approved, rejected, expired }

enum OutcomeResult {
  success('목표 달성'),
  partial('일부 달성'),
  failed('달성 못 함'),

  /// The server produced the summary without an LLM checking it against the goal.
  unverified('결과 미확인');

  const OutcomeResult(this.label);
  final String label;
}

/// How the server produced an outcome. Tasks saved before the field existed, and values this
/// app version does not know, parse as [unknown].
enum OutcomeSource { llm, heuristic, unknown }

T _enumByName<T extends Enum>(List<T> values, Object? name, T fallback) =>
    values.firstWhere((v) => v.name == name, orElse: () => fallback);

List<String> _strings(Object? value) =>
    (value as List<dynamic>? ?? const []).cast<String>();

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toLocal() : null;

@immutable
class TranscriptEntry {
  const TranscriptEntry({
    required this.id,
    required this.speaker,
    required this.text,
    required this.at,
    this.entities = const [],
  });

  factory TranscriptEntry.fromJson(Map<String, dynamic> json) =>
      TranscriptEntry(
        id: json['id'] as String,
        speaker: _enumByName(Speaker.values, json['speaker'], Speaker.system),
        text: json['text'] as String,
        at: _date(json['at']) ?? DateTime.now(),
        entities: entitiesFromJson(json['entities']),
      );

  final String id;
  final Speaker speaker;
  final String text;
  final DateTime at;

  /// The server's spans in [text] (SPEC-SRV-001 REQ-019); empty from older servers and during the call.
  final List<ChatEntity> entities;
}

@immutable
class CallPlan {
  const CallPlan({
    required this.openingLine,
    required this.steps,
    required this.questionsToAsk,
    required this.approvalPoints,
    required this.fallback,
  });

  factory CallPlan.fromJson(Map<String, dynamic> json) => CallPlan(
    openingLine: json['openingLine'] as String? ?? '',
    steps: _strings(json['steps']),
    questionsToAsk: _strings(json['questionsToAsk']),
    approvalPoints: _strings(json['approvalPoints']),
    fallback: json['fallback'] as String? ?? '',
  );

  final String openingLine;
  final List<String> steps;
  final List<String> questionsToAsk;
  final List<String> approvalPoints;
  final String fallback;
}

/// What an approval is about, from the live model through the server's check (SPEC-SRV-001 REQ-015).
enum ApprovalKind {
  payment('payment'),
  fee('fee'),
  contract('contract'),
  bookingConfirm('booking_confirm'),
  personalInfo('personal_info'),
  other('other'),

  /// A kind a later server added that this app does not know; treated like money (closed by default).
  unrecognized('');

  const ApprovalKind(this.wire);
  final String wire;

  /// A missing or non-string kind is null; an unknown string is [unrecognized] (AC-017).
  static ApprovalKind? fromJson(Object? value) {
    if (value is! String) return null;
    for (final kind in values) {
      if (kind != unrecognized && kind.wire == value) return kind;
    }
    return unrecognized;
  }

  // @MX:NOTE: [AUTO] OD-1 (B) (2026-12-01): money kinds are approved only by the [승인] button, never by voice.
  // @MX:SPEC: SPEC-SRV-001 REQ-017
  /// Payment, fee, contract, or a kind this app does not know.
  bool get needsButton =>
      this == payment ||
      this == fee ||
      this == contract ||
      this == unrecognized;
}

@immutable
class ApprovalRequest {
  const ApprovalRequest({
    required this.id,
    required this.question,
    required this.status,
    required this.requestedAt,
    required this.expiresAt,
    this.userComment,
    this.kind,
    this.amountWon,
    this.options = const [],
    this.risk,
  });

  factory ApprovalRequest.fromJson(Map<String, dynamic> json) =>
      ApprovalRequest(
        id: json['id'] as String,
        question: json['question'] as String,
        status: _enumByName(
          ApprovalStatus.values,
          json['status'],
          ApprovalStatus.expired,
        ),
        requestedAt: _date(json['requestedAt']) ?? DateTime.now(),
        expiresAt: _date(json['expiresAt']) ?? DateTime.now(),
        userComment: json['userComment'] as String?,
        kind: ApprovalKind.fromJson(json['kind']),
        amountWon: json['amountWon'] is int ? json['amountWon'] as int : null,
        options: json['options'] is List
            ? (json['options'] as List).whereType<String>().toList(
                growable: false,
              )
            : const [],
        risk: json['risk'] == null ? null : RiskLevel.parse(json['risk']),
      );

  /// SPEC-AGENT-001 REQ-019: the server's level for this approval, read only (the voice gate uses [kind]).
  final RiskLevel? risk;

  /// SPEC-SRV-001 REQ-015: null from older servers or when the model gave none.
  final ApprovalKind? kind;

  /// The server-checked amount the question asks about; the amount chip shows only this (REQ-016).
  final int? amountWon;

  /// Up to three short conditions the live model proposed (OD-9 (A)).
  final List<String> options;

  final String id;
  final String question;
  final ApprovalStatus status;
  final DateTime requestedAt;
  final DateTime expiresAt;

  /// Optional guidance the user attached when approving or rejecting.
  final String? userComment;

  bool get isPending => status == ApprovalStatus.pending;
}

@immutable
class CallOutcome {
  const CallOutcome({
    required this.result,
    required this.summary,
    required this.keyFacts,
    required this.followUps,
    this.source = OutcomeSource.unknown,
    this.appointment,
    this.entities = const [],
    this.nextActions,
  });

  // @MX:NOTE: [AUTO] Unknown result values stay `failed` (pessimistic) so a future server value never reads as success.
  // @MX:SPEC: SPEC-OUTCOME-001 REQ-011
  factory CallOutcome.fromJson(Map<String, dynamic> json) => CallOutcome(
    result: _enumByName(
      OutcomeResult.values,
      json['result'],
      OutcomeResult.failed,
    ),
    source: _enumByName(
      OutcomeSource.values,
      json['source'],
      OutcomeSource.unknown,
    ),
    summary: json['summary'] as String? ?? '',
    keyFacts: _strings(json['keyFacts']),
    followUps: _strings(json['followUps']),
    appointment: Appointment.tryParse(json['appointment']),
    entities: entitiesFromJson(json['entities']),
    nextActions: NextAction.listFromJson(json['nextActions']),
  );

  final OutcomeResult result;
  final OutcomeSource source;
  final String summary;
  final List<String> keyFacts;
  final List<String> followUps;

  /// A date the call confirmed; only LLM outcomes carry one (SPEC-FOLLOWUP-001).
  final Appointment? appointment;

  /// The server's spans in [summary] (SPEC-SRV-001 REQ-018); empty when it sent none.
  final List<ChatEntity> entities;

  /// SPEC-CHAT-003 REQ-019: the next steps the server AI picked (at most three); null when it sent none
  /// (older servers, the rule interpreter, an AI failure), so the chips fall back to the structure.
  final List<NextAction>? nextActions;
}

/// SPEC-CHAT-003 REQ-013, REQ-019: the follow-up kinds, by their wire names.
enum FollowUpKind {
  addCalendar('add_calendar'),
  callAgain('call_again'),
  callAgainChanged('call_again_changed'),
  setReminder('set_reminder'),
  shareResult('share_result'),
  openMap('open_map');

  const FollowUpKind(this.wire);
  final String wire;

  /// Null for a kind this app does not know (it is dropped, never guessed).
  static FollowUpKind? parse(Object? value) =>
      values.where((k) => k.wire == value).firstOrNull;
}

/// One server-suggested next step (design.md §6.1). Only its form is checked here; meaning is the server's.
@immutable
class NextAction {
  const NextAction({
    required this.kind,
    this.label = '',
    this.followUp,
    this.reminderTitle,
    this.reminderSchedule,
  });

  /// Null for an item this app cannot use (unknown kind, not an object).
  static NextAction? tryParse(Object? json) {
    if (json is! Map) return null;
    final kind = FollowUpKind.parse(json['kind']);
    if (kind == null) return null;
    final label = json['label'];
    final followUp = json['followUp'];
    final reminder = json['reminder'];
    final title = reminder is Map ? reminder['title'] : null;
    return NextAction(
      kind: kind,
      label: label is String ? label.trim() : '',
      followUp: followUp is int && followUp >= 0 ? followUp : null,
      reminderTitle: title is String && title.trim().isNotEmpty
          ? title.trim()
          : null,
      reminderSchedule: reminder is Map
          ? RoutineSchedule.tryFromJson(reminder['schedule'])
          : null,
    );
  }

  /// Null when the field is missing or not a list; unusable items are dropped one by one.
  static List<NextAction>? listFromJson(Object? json) {
    if (json is! List) return null;
    return List.unmodifiable([for (final item in json) ?tryParse(item)]);
  }

  final FollowUpKind kind;

  /// The server's short button text (already masked); empty when it sent none.
  final String label;

  /// The `followUps` index this action stands in for (the AI paired them; the app never compares text).
  final int? followUp;
  final String? reminderTitle;
  final RoutineSchedule? reminderSchedule;
}

/// A confirmed date and time from the call. Instants are kept in UTC; display code picks the time zone.
@immutable
class Appointment {
  const Appointment({required this.title, required this.startsAt, this.endsAt});

  /// Null for anything without a parseable `startsAt`, so an odd value never breaks task parsing (REQ-005).
  static Appointment? tryParse(Object? json) {
    if (json is! Map) return null;
    final startsAt = json['startsAt'];
    final start = startsAt is String
        ? DateTime.tryParse(startsAt)?.toUtc()
        : null;
    if (start == null) return null;
    final endsAt = json['endsAt'];
    final title = json['title'];
    return Appointment(
      title: title is String ? title : '',
      startsAt: start,
      endsAt: endsAt is String ? DateTime.tryParse(endsAt)?.toUtc() : null,
    );
  }

  /// Empty when the server sent none; the calendar draft then uses `<상대 이름> 일정`.
  final String title;
  final DateTime startsAt;
  final DateTime? endsAt;
}

@immutable
class CallTask {
  const CallTask({
    required this.id,
    required this.version,
    required this.targetName,
    required this.phoneNumber,
    required this.goal,
    required this.language,
    required this.requesterName,
    required this.status,
    required this.transcript,
    required this.approvals,
    required this.isSimulated,
    required this.createdAt,
    required this.updatedAt,
    this.context,
    this.callbackNumber,
    this.plan,
    this.outcome,
    this.error,
    this.connectedAt,
    this.endedAt,
    this.autoStartBlocked,
    this.kind,
    this.conditions = const [],
    this.failureCode,
    this.callAt,
    this.targetKind,
    this.startedAt,
  });

  factory CallTask.fromJson(Map<String, dynamic> json) => CallTask(
    callAt: json['callAt'] is String
        ? DateTime.tryParse(json['callAt'] as String)?.toUtc()
        : null,
    targetKind: json['targetKind'] is String
        ? TargetKind.parse(json['targetKind'])
        : null,
    conditions: json['conditions'] is List
        ? (json['conditions'] as List).whereType<String>().toList(
            growable: false,
          )
        : const [],
    failureCode: json['failureCode'] is String
        ? json['failureCode'] as String
        : null,
    autoStartBlocked: AutoStartBlocked.tryParse(json['autoStartBlocked']),
    kind: json['kind'] is String ? json['kind'] as String : null,
    id: json['id'] as String,
    version: json['version'] as int? ?? 0,
    targetName: json['targetName'] as String,
    phoneNumber: json['phoneNumber'] as String,
    goal: json['goal'] as String,
    context: json['context'] as String?,
    language: CallLanguage.parse(json['language'] as String?),
    requesterName: json['requesterName'] as String? ?? '',
    callbackNumber: json['callbackNumber'] as String?,
    status: TaskStatus.parse(json['status'] as String?),
    plan: json['plan'] == null
        ? null
        : CallPlan.fromJson(json['plan'] as Map<String, dynamic>),
    transcript: (json['transcript'] as List<dynamic>? ?? const [])
        .map((e) => TranscriptEntry.fromJson(e as Map<String, dynamic>))
        .toList(growable: false),
    approvals: (json['approvals'] as List<dynamic>? ?? const [])
        .map((e) => ApprovalRequest.fromJson(e as Map<String, dynamic>))
        .toList(growable: false),
    outcome: json['outcome'] == null
        ? null
        : CallOutcome.fromJson(json['outcome'] as Map<String, dynamic>),
    error: json['error'] as String?,
    isSimulated: json['provider'] == 'simulated',
    createdAt: _date(json['createdAt']) ?? DateTime.now(),
    updatedAt: _date(json['updatedAt']) ?? DateTime.now(),
    startedAt: _date(json['startedAt']),
    connectedAt: _date(json['connectedAt']),
    endedAt: _date(json['endedAt']),
  );

  final String id;

  /// Server-side change counter; a lower value is an older snapshot of the same task.
  final int version;
  final String targetName;
  final String phoneNumber;
  final String goal;
  final String? context;
  final CallLanguage language;
  final String requesterName;
  final String? callbackNumber;
  final TaskStatus status;
  final CallPlan? plan;
  final List<TranscriptEntry> transcript;
  final List<ApprovalRequest> approvals;
  final CallOutcome? outcome;
  final String? error;
  final bool isSimulated;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// When the server started dialing; null before that (SPEC-SCHED-001 sync audit 1 S1).
  final DateTime? startedAt;
  final DateTime? connectedAt;
  final DateTime? endedAt;

  /// Why the server could not start the call the user confirmed on the plan card.
  final AutoStartBlocked? autoStartBlocked;

  /// The task kind the server sent, if any; null reads as `call` (SPEC-SHELL-001 REQ-008).
  final String? kind;

  /// The user's conditions, stored apart from [goal] by newer servers (SPEC-SRV-001 REQ-006).
  final List<String> conditions;

  /// Why a failed call failed (SPEC-SRV-001 REQ-022); unknown values are kept and read as "전화를 마치지 못했어요".
  final String? failureCode;

  /// SPEC-SCHED-001 REQ-013: when the call is (or was) to be placed, in UTC; null for calls placed at once.
  final DateTime? callAt;

  /// Who the callee is, as the intake read it; null on tasks from before SPEC-SCHED-001.
  final TargetKind? targetKind;

  /// The goal as the user wrote it, conditions included; every screen that shows the goal uses this (REQ-006).
  String get displayGoal => goalWithConditions(goal, conditions);

  ApprovalRequest? get pendingApproval {
    for (final approval in approvals) {
      if (approval.isPending) return approval;
    }
    return null;
  }
}

/// The server's `autoStartBlocked`: the failed check's error code and message (SPEC-INTAKE-001 REQ-015).
@immutable
class AutoStartBlocked {
  const AutoStartBlocked({required this.code, required this.message});

  /// Null for anything but `{code: String, message: String}`, so an odd value never breaks task parsing.
  static AutoStartBlocked? tryParse(Object? json) {
    if (json is! Map) return null;
    final code = json['code'];
    final message = json['message'];
    return code is String && message is String
        ? AutoStartBlocked(code: code, message: message)
        : null;
  }

  final String code;
  final String message;
}

@immutable
class NewCallRequest {
  const NewCallRequest({
    required this.targetName,
    required this.phoneNumber,
    required this.goal,
    required this.language,
    required this.requesterName,
    this.context,
    this.callbackNumber,
    this.autoStart = false,
    this.conditions = const [],
    this.idempotencyKey,
    this.callAt,
    this.targetKind,
    this.busyTimes,
  });

  final String targetName;
  final String phoneNumber;
  final String goal;
  final String? context;
  final CallLanguage language;
  final String requesterName;
  final String? callbackNumber;

  /// The plan card's single confirmation: the server starts the call once the plan is ready (SPEC-INTAKE-001).
  final bool autoStart;

  /// Sent apart from [goal] (which still ends with `\n조건: …` for older servers) (SPEC-SRV-001 REQ-006).
  final List<String> conditions;

  /// One UUID v4 per press of a start button; sent as the `Idempotency-Key` header, never in the body (REQ-005).
  final String? idempotencyKey;

  /// SPEC-SCHED-001 REQ-015 (2): set only by [예약하기]; such a request never carries `autoStart`, so a server that
  /// drops `callAt` does not dial on the spot.
  final DateTime? callAt;

  /// REQ-015 (1): sent when the intake said business or person.
  final TargetKind? targetKind;

  /// SPEC-INTG-001 REQ-018: the user's busy ranges (start/end only), computed once before the key is attached.
  /// Null or empty: the body has no `busyTimes`.
  final List<TimeRange>? busyTimes;

  /// The same request with [ranges] instead of [busyTimes] (null drops them).
  NewCallRequest withBusyTimes(List<TimeRange>? ranges) =>
      _copy(busyTimes: ranges, idempotencyKey: idempotencyKey);

  /// The same request with [key]; the resend reuses this one object (SPEC-SRV-001 REQ-005).
  NewCallRequest withIdempotencyKey(String key) =>
      _copy(busyTimes: busyTimes, idempotencyKey: key);

  NewCallRequest _copy({
    required List<TimeRange>? busyTimes,
    required String? idempotencyKey,
  }) => NewCallRequest(
    targetName: targetName,
    phoneNumber: phoneNumber,
    goal: goal,
    context: context,
    language: language,
    requesterName: requesterName,
    callbackNumber: callbackNumber,
    autoStart: autoStart,
    conditions: conditions,
    idempotencyKey: idempotencyKey,
    callAt: callAt,
    targetKind: targetKind,
    busyTimes: busyTimes,
  );

  Map<String, dynamic> toJson() => {
    'targetName': targetName,
    'phoneNumber': phoneNumber,
    'goal': goal,
    if (context != null && context!.trim().isNotEmpty) 'context': context,
    'language': language.name,
    'requesterName': requesterName,
    if (callbackNumber != null && callbackNumber!.trim().isNotEmpty)
      'callbackNumber': callbackNumber,
    if (autoStart && callAt == null) 'autoStart': true,
    if (conditions.isNotEmpty) 'conditions': conditions,
    if (callAt != null) 'callAt': seoulIsoOf(callAt!),
    if (targetKind == TargetKind.business || targetKind == TargetKind.person)
      'targetKind': targetKind!.name,
    if (busyTimes != null && busyTimes!.isNotEmpty)
      'busyTimes': [for (final range in busyTimes!) range.toJson()],
  };
}

final _secure = Random.secure();

/// A random UUID v4 for an `Idempotency-Key`, from 16 secure random bytes (no package needed, plan §B.3).
String newIdempotencyKey() {
  final bytes = List<int>.generate(16, (_) => _secure.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

@immutable
class ServerInfo {
  const ServerInfo({
    required this.realCalls,
    required this.brain,
    this.provider,
    this.mode,
    this.features = const {},
  });

  factory ServerInfo.fromJson(Map<String, dynamic> json) => ServerInfo(
    realCalls: json['realCalls'] as bool? ?? false,
    brain: json['brain'] as String? ?? 'heuristic',
    provider: json['provider'] is String ? json['provider'] as String : null,
    mode: json['mode'] is String ? json['mode'] as String : null,
    features: json['features'] is List
        ? (json['features'] as List).whereType<String>().toSet()
        : const {},
  );

  /// `live` or `practice` from newer servers (SPEC-SRV-001 REQ-021); null from older ones.
  final String? mode;

  /// The new behaviours this server supports; the app turns them on only when named here (design.md §3).
  final Set<String> features;

  bool has(String feature) => features.contains(feature);

  final bool realCalls;
  final String brain;

  /// `simulated` or `kat` from `/v1/config`; null from older servers (SPEC-AUTOPILOT-001 plan.md §A.2).
  final String? provider;
}
