import 'dart:typed_data';

import '../chat/run_gate.dart' show ContactLookupKind;
import '../models/agent_models.dart';
import '../models/call_models.dart' show CallLanguage;
import '../network/api_client.dart';
import 'calls_repository.dart' show ApprovalVia;

// SPEC-AGENT-001 design.md §4 (REQ-020, REQ-022, REQ-023): the only place that knows the /v1/runs layout. Every
// step confirm carries `confirmId`, `decision` and `via`; every plan approval carries the `version` the card showed.

sealed class RunsEvent {
  const RunsEvent();
}

/// The stream's snapshot `runs` key (only from a server with the agent_runs feature).
class RunsSnapshot extends RunsEvent {
  const RunsSnapshot(this.runs);
  final List<AgentRun> runs;
}

class RunUpdated extends RunsEvent {
  const RunUpdated(this.run);
  final AgentRun run;
}

class RunDeleted extends RunsEvent {
  const RunDeleted(this.runId);
  final String runId;
}

/// AC-023d: 409 `plan_changed` — the card is drawn again from [run] and nothing was approved.
class RunPlanChanged implements Exception {
  const RunPlanChanged(this.run);
  final AgentRun run;
}

enum RunDecision { approve, reject, handoff }

/// `CreateRunBody.said`'s limit (design.md §3.4).
const runSaidChars = 500;

// @MX:NOTE: [AUTO] SPEC-MEM-001 design.md §3.4 (plan §B-4): built once per run start, so a resend carries the
// same bytes and the server's request fingerprint (which covers the context) matches. Without [said] the body is
// `{text, language}` exactly as before (REQ-019).
// @MX:SPEC: SPEC-MEM-001 REQ-002
/// The `POST /v1/runs` body: [text] is the stand-alone request (or the sentence), [said] the sentence as typed,
/// [context] the conversation context and [memory] the saved facts the intake used.
class RunCreateBody {
  const RunCreateBody({
    required this.text,
    required this.language,
    this.said,
    this.context,
    this.memory,
  });

  final String text;
  final CallLanguage language;
  final String? said;
  final Map<String, Object?>? context;
  final List<Map<String, Object?>>? memory;

  Map<String, Object?> toJson() => {
    'text': text,
    if (said case final s?)
      'said': String.fromCharCodes(s.runes.take(runSaidChars)),
    'context': ?context,
    'memory': ?memory,
    'language': language.name,
  };
}

class RunsRepository {
  RunsRepository(this._api);

  final ApiClient _api;

  AgentRun _run(Object? json) =>
      AgentRun.fromJson((json! as Map).cast<String, Object?>());

  Future<AgentRun> create(String text, CallLanguage language) =>
      createBody(RunCreateBody(text: text, language: language));

  /// [body] is encoded once here; the client's resend (a refused token) posts the same map.
  Future<AgentRun> createBody(RunCreateBody body) async =>
      _run(await _api.post('/v1/runs', body.toJson()));

  Future<List<AgentRun>> list() async {
    final json = (await _api.get('/v1/runs') as Map).cast<String, Object?>();
    return [
      for (final r in (json['runs'] as List? ?? const []))
        if (r is Map) _run(r),
    ];
  }

  Future<AgentRun> get(String id) async => _run(await _api.get('/v1/runs/$id'));

  /// [version] is the `planVersion` the card was drawn from; a different current plan throws [RunPlanChanged].
  Future<AgentRun> approvePlan(String id, {required int version}) async {
    try {
      return _run(
        await _api.post('/v1/runs/$id/approve-plan', {'version': version}),
      );
    } on ApiException catch (e) {
      final run = e.body?['run'];
      if (e.code == 'plan_changed' && run is Map)
        throw RunPlanChanged(_run(run));
      rethrow;
    }
  }

  // @MX:ANCHOR: [AUTO] Every run step decision leaves the app here, with confirmId, decision and via.
  // @MX:REASON: REQ-023: the server refuses a confirm without them; contactNumber rides on a contact approval by
  // button or voice alike, numberChoice on a place pick, reason on a contact handoff.
  // @MX:SPEC: SPEC-AGENT-001 REQ-023
  Future<AgentRun> confirmStep(
    String runId,
    String stepId, {
    required String confirmId,
    required RunDecision decision,
    required ApprovalVia via,
    String? contactNumber,
    int? numberChoice,
    String? reason,
  }) async => _run(
    await _api.post('/v1/runs/$runId/steps/$stepId/confirm', {
      'confirmId': confirmId,
      'decision': decision.name,
      'via': via.name,
      'contactNumber': ?contactNumber,
      'numberChoice': ?numberChoice,
      'reason': ?reason,
    }),
  );

  /// A contact call the device could not number goes back to the user (N-3).
  Future<AgentRun> handContactCall(
    String runId,
    String stepId, {
    required String confirmId,
    required ContactLookupKind kind,
  }) => confirmStep(
    runId,
    stepId,
    confirmId: confirmId,
    decision: RunDecision.handoff,
    via: ApprovalVia.button,
    reason: kind.reason,
  );

  Future<AgentRun> handoffDone(String id) async =>
      _run(await _api.post('/v1/runs/$id/handoff-done'));

  Future<AgentRun> cancel(String id) async =>
      _run(await _api.post('/v1/runs/$id/cancel'));

  Future<void> delete(String id) => _api.delete('/v1/runs/$id');

  /// REQ-013 / OD-4: shown when asked, never stored on the device.
  Future<Uint8List> evidence(String runId, String evidenceId) =>
      _api.getBytes('/v1/runs/$runId/evidence/$evidenceId');

  /// The run events of the live channel; tasks stay with [CallsRepository.parseEvent].
  static RunsEvent? parseEvent(Map<String, dynamic> json) =>
      switch (json['type']) {
        'snapshot' when json['runs'] is List => RunsSnapshot([
          for (final r in json['runs'] as List)
            if (r is Map) AgentRun.fromJson(r.cast<String, Object?>()),
        ]),
        'run.updated' when json['run'] is Map => RunUpdated(
          AgentRun.fromJson((json['run'] as Map).cast<String, Object?>()),
        ),
        'run.deleted' when json['runId'] is String => RunDeleted(
          json['runId'] as String,
        ),
        _ => null,
      };
}
