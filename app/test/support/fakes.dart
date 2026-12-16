import 'dart:async';

import 'package:callmate/core/network/api_client.dart';
import 'package:callmate/core/network/live_channel.dart';
import 'package:callmate/features/calls/data/calls_repository.dart';
import 'package:callmate/features/calls/domain/call_models.dart';
import 'package:callmate/features/calls/domain/intake_models.dart';
import 'package:kolbi_core/kolbi_core.dart'
    show
        AttachmentReadResult,
        LookupKind,
        LookupResult,
        MailMessage,
        MailReading;

Map<String, dynamic> taskJson({
  String id = 'task-1',
  int version = 1,
  String status = 'in_progress',
  List<Map<String, dynamic>> approvals = const [],
  Map<String, dynamic>? outcome,
}) {
  final now = DateTime.now().toUtc();
  return {
    'id': id,
    'version': version,
    'targetName': '라 파스타',
    'phoneNumber': '+8221234567',
    'goal': '금요일 저녁 7시 2명 예약',
    'language': 'ko',
    'requesterName': '김민수',
    'status': status,
    'provider': 'simulated',
    'plan': {
      'openingLine': '안녕하세요, 김민수님을 대신해 전화드린 AI 비서입니다.',
      'steps': ['용건 전달', '예약 확인'],
      'questionsToAsk': ['7시에 가능한가요?'],
      'approvalPoints': ['예약금이 필요한 경우'],
      'fallback': '대안 시간 확인',
    },
    'transcript': [
      {
        'id': 't1',
        'speaker': 'callee',
        'text': '네, 라 파스타입니다.',
        'at': now.toIso8601String(),
      },
      {
        'id': 't2',
        'speaker': 'agent',
        'text': '예약 문의드립니다.',
        'at': now.toIso8601String(),
      },
    ],
    'approvals': approvals,
    'outcome': ?outcome,
    'createdAt': now.toIso8601String(),
    'updatedAt': now.toIso8601String(),
    'connectedAt': now.toIso8601String(),
  };
}

Map<String, dynamic> approvalJson({
  String status = 'pending',
  String? userComment,
}) {
  final now = DateTime.now().toUtc();
  return {
    'id': 'approval-1',
    'question': '예약금 1만 원 결제가 필요합니다. 진행할까요?',
    'status': status,
    'requestedAt': now.toIso8601String(),
    'expiresAt': now.add(const Duration(seconds: 90)).toIso8601String(),
    if (userComment != null) 'userComment': userComment,
  };
}

class FakeLiveConnection implements LiveConnection {
  void emit(Map<String, dynamic> message) => _messages.add(message);

  final _messages = StreamController<Map<String, dynamic>>.broadcast();
  final _status = StreamController<LiveStatus>.broadcast();

  @override
  Stream<Map<String, dynamic>> get messages => _messages.stream;
  @override
  Stream<LiveStatus> get status => _status.stream;
  @override
  void connect() => _status.add(LiveStatus.connected);
  @override
  Future<void> close() async {
    await _messages.close();
    await _status.close();
  }
}

class FakeCallsRepository extends CallsRepository {
  FakeCallsRepository(this.tasks)
    : super(ApiClient(baseUrl: 'http://fake.invalid', token: ''));

  List<CallTask> tasks;
  final decisions = <({String approvalId, bool approve, String? comment})>[];

  /// SPEC-SRV-002 REQ-008: the `via` of each decision, in the same order as [decisions].
  final decisionVias = <ApprovalVia?>[];
  final live = FakeLiveConnection();
  CallTask? nextCreated;

  /// When set, `decide` throws this instead of recording the decision.
  Object? decideError;

  /// Every request `create` received, in order (SPEC-INTAKE-001).
  final createRequests = <NewCallRequest>[];

  /// When set, `create` throws this after recording the request.
  Object? createError;

  /// SPEC-SRV-001: errors for the next `create` calls, in order (taken from the front; empty means success).
  final createErrors = <Object>[];

  @override
  Future<CallTask> create(NewCallRequest request) async {
    callLog.add('create');
    createRequests.add(request);
    if (createError case final error?) throw error;
    if (createErrors.isNotEmpty) throw createErrors.removeAt(0);
    await hold?.future;
    return nextCreated!;
  }

  /// Every text `intake` received, in order (SPEC-INTAKE-001).
  final intakeCalls = <String>[];

  /// What `intake` answers; a blank draft of the text when unset.
  IntakeResult? intakeResult;

  /// When set, `intake` throws this after recording the text.
  Object? intakeError;

  /// SPEC-INTENT-001: the context each `intake` received (history, pending, tasks).
  final intakeContexts = <Map<String, Object?>>[];

  @override
  Future<IntakeResult> intake(
    String text,
    CallLanguage language, {
    Map<String, Object?> context = const {},
  }) async {
    callLog.add('intake');
    intakeCalls.add(text);
    intakeContexts.add(context);
    if (intakeError case final error?) throw error;
    await intakeHold?.future;
    return intakeResult ?? IntakeResult(draft: PlanDraft.blank(text));
  }

  /// SPEC-INTG-002: every `/v1/mail/read` (the request and the messages sent), in order.
  final mailReadCalls = <({String request, List<MailMessage> messages})>[];

  /// What `/v1/mail/read` answers (the server JSON); an empty answer when unset.
  Map<String, Object?>? mailReadJson;

  /// When set, `readMail` throws this.
  Object? mailReadError;

  /// When set, `readMail` waits for it (the "N통 읽는 중" line).
  Completer<void>? mailReadHold;

  @override
  Future<MailReading> readMail(
    String request,
    List<MailMessage> messages, {
    DateTime? now,
    List<String> reconnect = const [],
    List<String> missed = const [],
  }) async {
    callLog.add('readMail');
    mailReadCalls.add((request: request, messages: messages));
    await mailReadHold?.future;
    if (mailReadError case final error?) throw error;
    return MailReading.fromServer(
      mailReadJson ?? const {'answer': '', 'items': <Object>[]},
      [for (final m in messages) m.source],
      reconnect: reconnect,
      missed: missed,
    );
  }

  /// SPEC-SRV-002: every note sent to a live call (task ID, text), in order.
  final guidanceCalls = <(String, String)>[];

  /// What `guidance` answers; `sent` when unset.
  GuidanceDelivery guidanceDelivery = GuidanceDelivery.sent;

  /// When set, `guidance` throws this.
  Object? guidanceError;

  @override
  Future<GuidanceResult> guidance(String taskId, String text) async {
    callLog.add('guidance');
    guidanceCalls.add((taskId, text));
    if (guidanceError case final error?) throw error;
    return GuidanceResult(
      CallTask.fromJson(taskJson(id: taskId, status: 'in_progress')),
      guidanceDelivery,
    );
  }

  /// SPEC-SRV-002: every attachment read (the items' kinds and mimes, and the words), in order.
  final attachmentReadCalls =
      <
        ({List<({String kind, String mime, String data})> items, String? text})
      >[];

  /// What `readAttachments` answers; an empty reading when unset.
  AttachmentReadResult? attachmentReadResult;

  /// When set, `readAttachments` throws this.
  Object? attachmentReadError;

  /// When set, `readAttachments` waits for it; the abort trigger ends the wait as aborted.
  Completer<void>? attachmentReadHold;

  @override
  Future<AttachmentReadResult> readAttachments(
    List<({String kind, String mime, String data})> items, {
    String? text,
    Future<void>? abortTrigger,
  }) async {
    callLog.add('readAttachments');
    attachmentReadCalls.add((items: items, text: text));
    if (attachmentReadError case final error?) throw error;
    if (attachmentReadHold case final hold?) {
      final aborted = Completer<void>();
      unawaited(
        abortTrigger?.then((_) {
          if (!aborted.isCompleted) aborted.complete();
        }),
      );
      await Future.any([hold.future, aborted.future]);
      if (aborted.isCompleted) throw const ApiException('aborted', 'aborted');
    }
    return attachmentReadResult ?? const AttachmentReadResult();
  }

  /// SPEC-INTENT-001: every lookup (query and kind), in order.
  final lookupCalls = <(String, LookupKind)>[];

  /// What `lookup` answers; an empty answer when unset.
  LookupResult? lookupResult;

  /// When set, `lookup` throws this.
  Object? lookupError;

  /// When set, `lookup` waits for it; the abort trigger ends the wait as `aborted`.
  Completer<void>? lookupHold;

  /// Sync audit 1 S1: the person names each lookup carried.
  final lookupPersonNames = <List<String>>[];

  @override
  Future<LookupResult> lookup(
    String query,
    LookupKind kind, {
    Future<void>? abortTrigger,
    List<String> personNames = const [],
  }) async {
    callLog.add('lookup');
    lookupCalls.add((query, kind));
    lookupPersonNames.add(personNames);
    if (lookupHold case final hold?) {
      var aborted = false;
      await Future.any([
        hold.future,
        if (abortTrigger != null) abortTrigger.then((_) => aborted = true),
      ]);
      if (aborted) throw const ApiException('aborted', 'Request aborted');
    }
    if (lookupError case final error?) throw error;
    return lookupResult ?? const LookupResult();
  }

  /// When set, `list` throws this (SPEC-UX-001 AC-008 (4)).
  Object? listError;

  /// When set, `create`, `approvePlan` and `decide` wait for it before answering (SPEC-UX-001 AC-007).
  Completer<void>? hold;

  /// Every task id `approvePlan` received, in order.
  final approvePlanCalls = <String>[];

  @override
  Future<List<CallTask>> list() async {
    callLog.add('list');
    if (listError case final error?) throw error;
    return tasks;
  }

  @override
  Future<CallTask> approvePlan(String id, {String? openingLine}) async {
    callLog.add('approvePlan');
    approvePlanCalls.add(id);
    await hold?.future;
    return CallTask.fromJson(taskJson(id: id, version: 9, status: 'dialing'));
  }

  /// What `/v1/config` answers; settable per test (SPEC-SRV-001). The default is unchanged.
  ServerInfo serverInfoValue = const ServerInfo(
    realCalls: false,
    brain: 'heuristic',
  );

  @override
  Future<ServerInfo> serverInfo() async => serverInfoValue;

  @override
  Future<CallTask> decide(
    String taskId,
    String approvalId, {
    required bool approve,
    String? comment,
    ApprovalVia? via,
  }) async {
    callLog.add('decide');
    if (decideError case final error?) throw error;
    await hold?.future;
    // Like the real repository: an AI decision never carries a comment.
    final sent = via == ApprovalVia.ai ? null : comment;
    decisions.add((approvalId: approvalId, approve: approve, comment: sent));
    decisionVias.add(via);
    return CallTask.fromJson(
      taskJson(
        approvals: [
          approvalJson(
            status: approve ? 'approved' : 'rejected',
            userComment: sent,
          ),
        ],
      ),
    );
  }

  @override
  LiveConnection openLiveChannel() => live;

  // SPEC-ASSIST-001 (AC-016): additions only.

  /// Names of the repository calls with a block body, in order (AC-004: only `intake` after the assistant
  /// opens). `serverInfo` and `openLiveChannel` are one-line expression bodies and stay unchanged (AC-016).
  final callLog = <String>[];

  /// When set, `intake` waits for it after recording the text (AC-002: the "처리하고 있어요" state).
  Completer<void>? intakeHold;

  /// Every task id `cancel` received (hang-up included).
  final cancelCalls = <String>[];

  @override
  Future<CallTask> cancel(String id) async {
    callLog.add('cancel');
    cancelCalls.add(id);
    if (cancelErrors.isNotEmpty) throw cancelErrors.removeAt(0);
    if (cancelAnswer case final answer?) return answer(id);
    return CallTask.fromJson(taskJson(id: id, version: 99, status: 'canceled'));
  }

  @override
  Future<void> delete(String id) async {
    callLog.add('delete');
  }

  /// SPEC-SCHED-001: every `reschedule` (id, time), the next error, and what it answers.
  final rescheduleCalls = <(String, DateTime)>[];
  Object? rescheduleError;
  CallTask Function(String id, DateTime callAt)? rescheduleAnswer;

  /// SPEC-SCHED-001 sync audit 1: what `cancel` answers when set.
  CallTask Function(String id)? cancelAnswer;

  /// SPEC-SCHED-001: errors for the next `cancel` calls (taken from the front).
  final cancelErrors = <Object>[];

  @override
  Future<CallTask> reschedule(String id, DateTime callAt) async {
    callLog.add('reschedule');
    rescheduleCalls.add((id, callAt));
    if (rescheduleError case final error?) throw error;
    return rescheduleAnswer!(id, callAt);
  }
}
