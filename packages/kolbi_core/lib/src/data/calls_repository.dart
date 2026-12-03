import '../network/api_client.dart';
import '../network/live_channel.dart';
import '../models/call_models.dart';
import '../models/intake_models.dart';
import '../models/lookup_models.dart';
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

/// The only place that knows the server's URL layout and wire format.
class CallsRepository {
  CallsRepository(this._api);

  final ApiClient _api;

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

  Future<CallTask> decide(
    String taskId,
    String approvalId, {
    required bool approve,
    String? comment,
  }) async {
    final trimmed = comment?.trim();
    return _task(
      await _api.post('/v1/tasks/$taskId/approvals/$approvalId', {
        'decision': approve ? 'approve' : 'reject',
        if (trimmed != null && trimmed.isNotEmpty) 'comment': trimmed,
      }),
    );
  }

  Future<void> delete(String id) => _api.delete('/v1/tasks/$id');

  LiveConnection openLiveChannel() =>
      LiveChannel(_api.webSocketUri('/v1/stream'));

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
