import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';

import '../../../core/chat/device_conversation_store.dart' show accountDataOwnerProvider;
import '../data/calls_repository.dart';

class LiveStatusController extends Notifier<LiveStatus> {
  @override
  LiveStatus build() => LiveStatus.connecting;

  void set(LiveStatus status) => state = status;
}

final liveStatusProvider = NotifierProvider<LiveStatusController, LiveStatus>(LiveStatusController.new);

/// Every raw live-channel message, re-broadcast so the shell can hand routine events to the routines feature
/// over the same WebSocket (SPEC-ROUTINE-001 design.md D8.2). The task handling below is unchanged.
final liveMessagesProvider = Provider<StreamController<Map<String, dynamic>>>((ref) {
  final controller = StreamController<Map<String, dynamic>>.broadcast();
  ref.onDispose(controller.close);
  return controller;
});

/// Source of truth for every call task on screen.
///
/// Loads once over REST, then keeps itself current from the server's live
/// stream. Every message is a full task snapshot carrying a version, and an
/// HTTP response can land after a newer stream event, so the higher version
/// always wins.
class CallsController extends AsyncNotifier<Map<String, CallTask>> {
  CallsRepository get _repo => ref.read(callsRepositoryProvider);

  /// Bumped on every build; an answer to a request made before it is not this list's (SPEC-AUTH-001 M-new).
  int _scope = 0;
  bool _built = false;
  String? _account;

  @override
  Future<Map<String, CallTask>> build() async {
    // SPEC-AUTH-001 AC-022 c: another account (or none) is a new list; the last one's tasks never show while
    // the new one loads, and nothing of it is merged in.
    final account = ref.watch(accountDataOwnerProvider);
    _scope++;
    if (_built && account != _account) state = const AsyncData({});
    _built = true;
    _account = account;
    final repo = ref.watch(callsRepositoryProvider);
    final channel = repo.openLiveChannel();
    final liveMessages = ref.read(liveMessagesProvider);
    final subscriptions = <StreamSubscription<dynamic>>[
      channel.messages.listen((json) {
        if (!liveMessages.isClosed) liveMessages.add(json);
      }),
      channel.status.listen((status) => ref.read(liveStatusProvider.notifier).set(status)),
      channel.messages.listen((json) {
        final event = CallsRepository.parseEvent(json);
        if (event != null) _apply(event);
      }),
    ];
    ref.onDispose(() {
      for (final s in subscriptions) {
        s.cancel();
      }
      channel.close();
    });
    channel.connect();

    final tasks = await repo.list();
    return _merge(state.value, tasks);
  }

  static CallTask _newer(CallTask? existing, CallTask incoming) =>
      existing != null && existing.version > incoming.version ? existing : incoming;

  /// A snapshot defines which tasks exist; for each one, keep the newer copy.
  static Map<String, CallTask> _merge(Map<String, CallTask>? current, List<CallTask> snapshot) =>
      {for (final t in snapshot) t.id: _newer(current?[t.id], t)};

  void _apply(CallsEvent event) {
    final current = state.value;
    switch (event) {
      case TasksSnapshot(:final tasks):
        state = AsyncData(_merge(current, tasks));
      case TaskUpdated(:final task):
        if (current != null) state = AsyncData({...current, task.id: _newer(current[task.id], task)});
      case TaskDeleted(:final taskId):
        if (current != null) state = AsyncData(Map.of(current)..remove(taskId));
    }
  }

  CallTask _upsert(CallTask task) {
    _apply(TaskUpdated(task));
    return task;
  }

  Future<void> refresh() async {
    final scope = _scope;
    final tasks = await _repo.list();
    if (scope == _scope) _apply(TasksSnapshot(tasks));
  }

  /// The task [request] answers, kept only when the list is still the one it was sent for.
  Future<CallTask> _keep(Future<CallTask> request) async {
    final scope = _scope;
    final task = await request;
    return scope == _scope ? _upsert(task) : task;
  }

  Future<CallTask> create(NewCallRequest request) => _keep(_repo.create(request));

  Future<CallTask> approvePlan(String id, {String? openingLine}) =>
      _keep(_repo.approvePlan(id, openingLine: openingLine));

  Future<CallTask> cancel(String id) => _keep(_repo.cancel(id));

  /// SPEC-SCHED-001 REQ-009/016: moves a scheduled call; 409 once the server started it.
  Future<CallTask> reschedule(String id, DateTime callAt) => _keep(_repo.reschedule(id, callAt));

  Future<CallTask> decide(
    String taskId,
    String approvalId, {
    required bool approve,
    String? comment,
    ApprovalVia? via,
  }) =>
      _keep(_repo.decide(taskId, approvalId, approve: approve, comment: comment, via: via));

  Future<void> delete(String id) async {
    final scope = _scope;
    await _repo.delete(id);
    if (scope == _scope) _apply(TaskDeleted(id));
  }
}

final callsControllerProvider =
    AsyncNotifierProvider<CallsController, Map<String, CallTask>>(CallsController.new);

final sortedTasksProvider = Provider<AsyncValue<List<CallTask>>>((ref) {
  return ref.watch(callsControllerProvider).whenData(
        (tasks) => tasks.values.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
      );
});

final taskProvider = Provider.family<CallTask?, String>((ref, id) {
  return ref.watch(callsControllerProvider.select((value) => value.value?[id]));
});

typedef PendingApproval = ({CallTask task, ApprovalRequest approval});

final pendingApprovalsProvider = Provider<List<PendingApproval>>((ref) {
  final tasks = ref.watch(callsControllerProvider).value?.values ?? const <CallTask>[];
  return [
    for (final task in tasks)
      if (task.pendingApproval case final approval?) (task: task, approval: approval),
  ];
});
