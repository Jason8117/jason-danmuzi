import '../network/api_client.dart';
import '../auth/auth_token_provider.dart';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../network/live_channel.dart';
import '../models/call_models.dart';
import '../models/intake_models.dart';
import '../models/lookup_models.dart';
import '../models/mail_models.dart';
import '../models/attachment_read_models.dart';
import '../format/seoul_time.dart' show seoulIsoOf;

sealed class CallsEvent {
  const CallsEvent();
}

class TasksSnapshot extends CallsEvent {
  const TasksSnapshot(this.tasks);
  final List<CallTask> tasks;
}

class TaskUpdated extends CallsEvent {
  const TaskUpdated(this.task);
  final CallTask task;
}

class TaskDeleted extends CallsEvent {
  const TaskDeleted(this.taskId);
  final String taskId;
}

/// SPEC-SRV-002 REQ-001: what the server did with a note for the live call.
enum GuidanceDelivery { sent, queued }

/// SPEC-SRV-002 REQ-001: the task after the note, and how it went.
class GuidanceResult {
  const GuidanceResult(this.task, this.delivery);
  final CallTask task;
  final GuidanceDelivery delivery;
}

/// SPEC-SRV-002 REQ-008: who decided an approval. Only [ai] goes without a comment, always.
enum ApprovalVia { button, spoken, ai }

/// The only place that knows the server's URL layout and wire format.
class CallsRepository {
  /// [connector] opens the login live channel's socket; tests pass a fake one (the default is the platform's).
  CallsRepository(this._api, {this.connector});

  final ApiClient _api;
  final WebSocketChannel Function(Uri uri, Map<String, String> headers)?
  connector;

  CallTask _task(dynamic json) =>
      CallTask.fromJson(json as Map<String, dynamic>);

  Future<ServerInfo> serverInfo() async =>
      ServerInfo.fromJson(await _api.get('/v1/config') as Map<String, dynamic>);

  Future<List<CallTask>> list() async {
    final json = await _api.get('/v1/tasks') as Map<String, dynamic>;
    return (json['tasks'] as List<dynamic>).map(_task).toList();
  }

  /// The key goes in the `Idempotency-Key` header only when the request has one (SPEC-SRV-001 REQ-005).
  Future<CallTask> create(NewCallRequest request) async => _task(
    await _api.post('/v1/tasks', request.toJson(), {
      if (request.idempotencyKey != null)
        'Idempotency-Key': request.idempotencyKey!,
    }),
  );

  /// SPEC-INTAKE-001: a plan-card draft for a one-line request. Creates no task. An older server answers 404;
  /// callers tell that apart by `ApiException.statusCode`, because its body carries no error code of ours.
  /// [context] (SPEC-INTENT-001 REQ-001): the `history`, `pending` and `tasks` from [intakeContextFor].
  Future<IntakeResult> intake(
    String text,
    CallLanguage language, {
    Map<String, Object?> context = const {},
  }) async => IntakeResult.fromJson(
    await _api.post('/v1/intake', {
      'text': text,
      'language': language.name,
      ...context,
    }) as Map<String, dynamic>,
  );

  /// SPEC-INTENT-001 REQ-012: the server's 40 s lookup budget plus 10 s; every other request keeps 20 s.
  static const lookupTimeout = Duration(seconds: 50);

  /// `POST /v1/lookup`. [abortTrigger] is [그만 찾기]: the request is cut and its answer dropped.
  Future<LookupResult> lookup(
    String query,
    LookupKind kind, {
    Future<void>? abortTrigger,
    List<String> personNames = const [],
  }) async => LookupResult.fromJson(
    (await _api.postWith(
      '/v1/lookup',
      {
        'query': query,
        'kind': kind.name,
        // Sync audit 1 S1: masked out of the query by the server before any search.
        if (personNames.isNotEmpty) 'personNames': personNames,
      },
      const {},
      timeout: lookupTimeout,
      abortTrigger: abortTrigger,
    ) as Map).cast<String, Object?>(),
  );

  /// SPEC-SRV-002 REQ-018: the server's 35 s reading budget plus 10 s.
  static const attachmentReadTimeout = Duration(seconds: 45);

  /// `POST /v1/attachments/read`. [abortTrigger] is [그만 읽기]: the request is cut and its answer dropped.
  Future<AttachmentReadResult> readAttachments(
    List<({String kind, String mime, String data})> items, {
    String? text,
    Future<void>? abortTrigger,
  }) async => AttachmentReadResult.fromJson(
    (await _api.postWith(
      '/v1/attachments/read',
      {
        if (text != null && text.trim().isNotEmpty) 'text': text.trim(),
        'items': [
          for (final i in items)
            {'kind': i.kind, 'mime': i.mime, 'data': i.data},
        ],
      },
      const {},
      timeout: attachmentReadTimeout,
      abortTrigger: abortTrigger,
    ) as Map).cast<String, Object?>(),
  );

  /// SPEC-INTG-002 REQ-012: the server's mail budget plus 10 s.
  static const mailReadTimeout = Duration(seconds: 45);

  /// `POST /v1/mail/read`: [messages] is a [prepareMailBatch] result. The bodies are sent once and never stored.
  Future<MailReading> readMail(
    String request,
    List<MailMessage> messages, {
    DateTime? now,
    List<String> reconnect = const [],
    List<String> missed = const [],
  }) async => MailReading.fromServer(
    (await _api.postWith(
      '/v1/mail/read',
      {
        'request': clampMailRequest(request),
        'language': 'ko',
        if (now != null) 'now': now.toUtc().toIso8601String(),
        'messages': [for (final m in messages) m.toRequestJson()],
      },
      const {},
      timeout: mailReadTimeout,
    ) as Map).cast<String, Object?>(),
    [for (final m in messages) m.source],
    reconnect: reconnect,
    missed: missed,
  );

  Future<CallTask> approvePlan(String id, {String? openingLine}) async => _task(
    await _api.post('/v1/tasks/$id/approve-plan', {
      if (openingLine != null) 'plan': {'openingLine': openingLine},
    }),
  );

  Future<CallTask> cancel(String id) async =>
      _task(await _api.post('/v1/tasks/$id/cancel'));

  /// SPEC-SCHED-001 REQ-009: 409 `invalid_state` once the server started the call, 400 `invalid_call_at`.
  Future<CallTask> reschedule(String id, DateTime callAt) async => _task(
    await _api.post('/v1/tasks/$id/reschedule', {'callAt': seoulIsoOf(callAt)}),
  );

  /// [via] (SPEC-SRV-002 REQ-008): sent only when given; [ApprovalVia.ai] never carries [comment].
  Future<CallTask> decide(
    String taskId,
    String approvalId, {
    required bool approve,
    String? comment,
    ApprovalVia? via,
  }) async {
    final trimmed = via == ApprovalVia.ai ? null : comment?.trim();
    return _task(
      await _api.post('/v1/tasks/$taskId/approvals/$approvalId', {
        'decision': approve ? 'approve' : 'reject',
        if (trimmed != null && trimmed.isNotEmpty) 'comment': trimmed,
        if (via != null) 'via': via.name,
      }),
    );
  }

  /// SPEC-SRV-002 REQ-001/006: the user's sentence, as typed, for the live call. 409 `not_in_call` /
  /// `not_deliverable`, 429 `guidance_limit` come back as [ApiException].
  Future<GuidanceResult> guidance(String taskId, String text) async {
    final json = (await _api.post('/v1/tasks/$taskId/guidance', {
      'text': text,
    }) as Map).cast<String, dynamic>();
    final note = json['guidance'];
    final delivery = note is Map && note['delivery'] == 'queued'
        ? GuidanceDelivery.queued
        : GuidanceDelivery.sent;
    return GuidanceResult(CallTask.fromJson(json), delivery);
  }

  Future<void> delete(String id) => _api.delete('/v1/tasks/$id');

  /// SPEC-AUTH-001: a login token is read again for every connect and sent as a header.
  LiveConnection openLiveChannel() => _api.tokens is SessionTokens
      ? LiveChannel.withTarget(
          () => _api.liveTarget('/v1/stream'),
          invalidate: _api.tokens.invalidate,
          connector: connector,
        )
      : LiveChannel(_api.webSocketUri('/v1/stream'));

  static CallsEvent? parseEvent(Map<String, dynamic> json) {
    return switch (json['type']) {
      'snapshot' => TasksSnapshot(
        (json['tasks'] as List<dynamic>)
            .map((e) => CallTask.fromJson(e as Map<String, dynamic>))
            .toList(),
      ),
      'task.updated' => TaskUpdated(
        CallTask.fromJson(json['task'] as Map<String, dynamic>),
      ),
      'task.deleted' => TaskDeleted(json['taskId'] as String),
      _ => null,
    };
  }
}
