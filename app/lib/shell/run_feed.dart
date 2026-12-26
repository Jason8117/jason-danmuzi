import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';

import '../core/chat/device_conversation_store.dart'
    show accountDataOwnerProvider;
import '../features/calls/application/calls_controller.dart';
import '../features/calls/data/calls_repository.dart';

// SPEC-AGENT-001 design.md §7 (REQ-020, REQ-022): the conversation reaches the server's runs through the shell,
// like routine_feed.dart; features never import each other. Runs come over the tasks' live channel.

/// `/v1/runs` over the app's API client. Tests override it with a fake.
final runsRepositoryProvider = Provider<RunsRepository>(
  (ref) => RunsRepository(ref.watch(apiClientProvider)),
);

/// REQ-022: the run cards and `context.agentRuns` exist only while `/v1/config` lists `agent_runs`.
final agentRunsEnabledProvider = Provider<bool>(
  (ref) => ref.watch(serverInfoProvider).value?.has('agent_runs') ?? false,
);

/// The runs the app knows, by id: from the live channel (snapshot `runs`, `run.updated`, `run.deleted`) and from
/// each HTTP answer; the higher `version` always wins, as for tasks.
class RunsController extends Notifier<Map<String, AgentRun>> {
  @override
  Map<String, AgentRun> build() {
    // SPEC-AUTH-001 AC-022 c: another account (or none) starts with no runs.
    ref.watch(accountDataOwnerProvider);
    final subscription = ref
        .watch(liveMessagesProvider)
        .stream
        .map(RunsRepository.parseEvent)
        .listen((event) {
          if (event != null) apply(event);
        });
    ref.onDispose(subscription.cancel);
    return const {};
  }

  static AgentRun _newer(AgentRun? existing, AgentRun incoming) =>
      existing != null && existing.version > incoming.version
      ? existing
      : incoming;

  void apply(RunsEvent event) {
    switch (event) {
      case RunsSnapshot(:final runs):
        state = {for (final r in runs) r.id: _newer(state[r.id], r)};
      case RunUpdated(:final run):
        state = {...state, run.id: _newer(state[run.id], run)};
      case RunDeleted(:final runId):
        if (state.containsKey(runId)) state = Map.of(state)..remove(runId);
    }
  }

  /// An HTTP answer (create, approve, confirm, cancel …).
  AgentRun upsert(AgentRun run) {
    apply(RunUpdated(run));
    return state[run.id]!;
  }
}

final runsControllerProvider =
    NotifierProvider<RunsController, Map<String, AgentRun>>(RunsController.new);

/// N-7: a task's status for the cancel confirmation ("연결된 통화는 바로 끊겨요").
final runTaskStatusProvider = Provider<TaskStatus? Function(String taskId)>((
  ref,
) {
  final tasks = ref.watch(callsControllerProvider).value ?? const {};
  return (id) => tasks[id]?.status;
});
