import 'package:meta/meta.dart';

// SPEC-AGENT-001 design.md §2.1, §7: the run the server's /v1/runs returns (publicRun), read leniently. Unknown
// values always read on the closed side: an unknown or missing risk is R3 (REQ-023), an unknown status is
// [RunStatus.unknown] (no buttons), an unknown actor is the server.

/// D-13: the four approval levels, each with its own word.
enum RiskLevel {
  r0('R0', '공개 정보'),
  r1('R1', '내 정보'),
  r2('R2', '보내기'),
  r3('R3', '돈·약속');

  const RiskLevel(this.wire, this.label);

  final String wire;
  final String label;

  // @MX:NOTE: [AUTO] REQ-023: never lower than R3 for a value this app does not know (closed side).
  // @MX:SPEC: SPEC-AGENT-001 REQ-023
  static RiskLevel parse(Object? value) =>
      values.where((r) => r.wire == value).firstOrNull ?? r3;
}

enum RunStatus {
  planning('planning'),
  awaitingPlanApproval('awaiting_plan_approval'),
  running('running'),
  awaitingConfirm('awaiting_confirm'),
  waitingUser('waiting_user'),
  summarizing('summarizing'),
  completed('completed'),
  failed('failed'),
  canceled('canceled'),
  refused('refused'),

  /// A status a later server added: no buttons but [취소].
  unknown('');

  const RunStatus(this.wire);
  final String wire;

  static RunStatus parse(Object? value) =>
      values.where((s) => s != unknown && s.wire == value).firstOrNull ??
      unknown;

  bool get isTerminal =>
      this == completed ||
      this == failed ||
      this == canceled ||
      this == refused;
}

enum RunStepStatus {
  pending('pending'),
  awaitingConfirm('awaiting_confirm'),
  running('running'),
  done('done'),
  failed('failed'),
  skipped('skipped'),
  refused('refused'),
  handoff('handoff');

  const RunStepStatus(this.wire);
  final String wire;

  static RunStepStatus parse(Object? value) =>
      values.where((s) => s.wire == value).firstOrNull ?? pending;
}

enum RunPhoneSource { request, contact, place }

/// Who did a recorded thing: the AI, the user, or the server itself.
enum RecordActor {
  ai,
  user,
  system;

  static RecordActor parse(Object? value) =>
      values.where((a) => a.name == value).firstOrNull ?? system;

  /// design.md §7 [기록 보기]: "AI가 함 / 내가 함 / 콜비 서버".
  String get label => switch (this) {
    ai => 'AI가 함',
    user => '내가 함',
    system => '콜비 서버',
  };
}

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toUtc() : null;
String _str(Object? value) => value is String ? value : '';
Map<String, Object?> _map(Object? value) =>
    value is Map ? value.cast<String, Object?>() : const {};
List<Map<String, Object?>> _maps(Object? value) => value is List
    ? [
        for (final v in value)
          if (v is Map) v.cast<String, Object?>(),
      ]
    : const [];

/// One place-search choice (shown only while the confirm waits; never stored, design.md §2.6).
@immutable
class PhoneChoice {
  const PhoneChoice({required this.label, required this.number});
  final String label;
  final String number;
}

/// The phone part of a confirm (REQ-018): the full number and where it came from.
@immutable
class PhoneConfirm {
  const PhoneConfirm({
    required this.source,
    required this.sourceLabel,
    this.number,
    this.contactQuery,
    this.candidates = const [],
  });

  factory PhoneConfirm.fromJson(Map<String, Object?> json) => PhoneConfirm(
    source:
        RunPhoneSource.values
            .where((s) => s.name == json['source'])
            .firstOrNull ??
        RunPhoneSource.request,
    sourceLabel: _str(json['sourceLabel']),
    number: json['number'] as String?,
    contactQuery: json['contactQuery'] as String?,
    candidates: [
      for (final c in _maps(json['candidates']))
        if (c['number'] is String)
          PhoneChoice(label: _str(c['label']), number: c['number']! as String),
    ],
  );

  final RunPhoneSource source;
  final String sourceLabel;
  final String? number;
  final String? contactQuery;
  final List<PhoneChoice> candidates;
}

@immutable
class StepConfirm {
  const StepConfirm({
    required this.id,
    required this.risk,
    required this.question,
    required this.preview,
    required this.status,
    this.amountWon,
    this.call,
    this.expiresAt,
  });

  factory StepConfirm.fromJson(Map<String, Object?> json) => StepConfirm(
    id: _str(json['id']),
    risk: RiskLevel.parse(json['risk']),
    question: _str(json['question']),
    preview: _str(json['preview']),
    status: _str(json['status']),
    amountWon: json['amountWon'] is int ? json['amountWon']! as int : null,
    call: json['call'] is Map
        ? PhoneConfirm.fromJson(_map(json['call']))
        : null,
    expiresAt: _date(json['expiresAt']),
  );

  final String id;
  final RiskLevel risk;
  final String question;
  final String preview;
  final String status;
  final int? amountWon;
  final PhoneConfirm? call;
  final DateTime? expiresAt;

  bool get isPending => status == 'pending';
}

/// What the plan card shows for an R2 step that [시작] approves as it is (owner review 1, 2026-12-06): who it
/// reaches and the whole content; a call also carries its full number from the request.
@immutable
class RunStartPreview {
  const RunStartPreview({
    required this.to,
    required this.preview,
    this.number,
    this.sourceLabel,
  });

  static RunStartPreview? fromJson(Object? json) {
    if (json is! Map) return null;
    final map = _map(json);
    return RunStartPreview(
      to: _str(map['to']),
      preview: _str(map['preview']),
      number: map['number'] as String?,
      sourceLabel: map['sourceLabel'] as String?,
    );
  }

  final String to;
  final String preview;
  final String? number;
  final String? sourceLabel;
}

@immutable
class RunStep {
  const RunStep({
    required this.id,
    required this.index,
    required this.tool,
    required this.purpose,
    required this.risk,
    required this.status,
    this.confirm,
    this.callTaskId,
    this.replanAfter = false,
    this.handoffReason,
    this.previouslyDeclined = false,
    this.outputSummary,
    this.startPreview,
  });

  factory RunStep.fromJson(Map<String, Object?> json) => RunStep(
    id: _str(json['id']),
    index: json['index'] is int ? json['index']! as int : 0,
    tool: _str(json['tool']),
    purpose: _str(json['purpose']),
    risk: RiskLevel.parse(json['risk']),
    status: RunStepStatus.parse(json['status']),
    confirm: json['confirm'] is Map
        ? StepConfirm.fromJson(_map(json['confirm']))
        : null,
    callTaskId: json['callTaskId'] as String?,
    replanAfter: json['replanAfter'] == true,
    handoffReason: _map(json['handoff'])['reason'] as String?,
    previouslyDeclined: json['previouslyDeclined'] == true,
    outputSummary: _map(json['output'])['summary'] as String?,
    startPreview: RunStartPreview.fromJson(json['startPreview']),
  );

  final String id;
  final int index;
  final String tool;
  final String purpose;
  final RiskLevel risk;
  final RunStepStatus status;
  final StepConfirm? confirm;
  final String? callTaskId;
  final bool replanAfter;
  final String? handoffReason;
  final bool previouslyDeclined;
  final String? outputSummary;

  /// Set while the plan is shown when [시작] approves this step with the content above (no second confirm).
  final RunStartPreview? startPreview;
}

@immutable
class RunRecord {
  const RunRecord({
    required this.at,
    required this.actor,
    required this.text,
    this.type = '',
    this.risk,
    this.evidenceId,
  });

  factory RunRecord.fromJson(Map<String, Object?> json) => RunRecord(
    at: _date(json['at']) ?? DateTime.utc(1970),
    actor: RecordActor.parse(json['actor']),
    text: _str(json['text']),
    type: _str(json['type']),
    risk: json['risk'] == null ? null : RiskLevel.parse(json['risk']),
    evidenceId: json['evidenceId'] as String?,
  );

  final DateTime at;
  final RecordActor actor;
  final String text;
  final String type;
  final RiskLevel? risk;
  final String? evidenceId;
}

@immutable
class AgentRun {
  const AgentRun({
    required this.id,
    required this.version,
    required this.planVersion,
    required this.status,
    required this.request,
    required this.steps,
    this.records = const [],
    this.resultSummary,
    this.resultOutcome,
    this.doneSteps = const [],
    this.refusalMessage,
    this.failureCode,
    required this.createdAt,
  });

  factory AgentRun.fromJson(Map<String, Object?> json) {
    final result = _map(json['result']);
    return AgentRun(
      id: _str(json['id']),
      version: json['version'] is int ? json['version']! as int : 0,
      planVersion: json['planVersion'] is int ? json['planVersion']! as int : 1,
      status: RunStatus.parse(json['status']),
      request: _str(json['request']),
      steps: [for (final s in _maps(json['steps'])) RunStep.fromJson(s)],
      records: [for (final r in _maps(json['records'])) RunRecord.fromJson(r)],
      resultSummary: result['summary'] as String?,
      resultOutcome: result['outcome'] as String?,
      doneSteps: [
        for (final d
            in (result['doneSteps'] is List
                ? result['doneSteps']! as List
                : const []))
          if (d is String) d,
      ],
      refusalMessage: _map(json['refusal'])['message'] as String?,
      failureCode: json['failureCode'] as String?,
      createdAt: _date(json['createdAt']) ?? DateTime.utc(1970),
    );
  }

  final String id;
  final int version;

  /// The plan the [시작] button confirms (REQ-008: sent as `version`).
  final int planVersion;
  final RunStatus status;
  final String request;
  final List<RunStep> steps;
  final List<RunRecord> records;
  final String? resultSummary;
  final String? resultOutcome;
  final List<String> doneSteps;
  final String? refusalMessage;
  final String? failureCode;
  final DateTime createdAt;

  /// The step waiting on a confirm card, with its confirm.
  ({RunStep step, StepConfirm confirm})? get pendingConfirm {
    for (final step in steps) {
      final confirm = step.confirm;
      if (step.status == RunStepStatus.awaitingConfirm &&
          confirm != null &&
          confirm.isPending) {
        return (step: step, confirm: confirm);
      }
    }
    return null;
  }

  /// The step handed to the user (`waiting_user`).
  RunStep? get handoffStep =>
      steps.where((s) => s.status == RunStepStatus.handoff).lastOrNull;
}
