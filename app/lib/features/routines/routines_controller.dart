import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kolbi_core/kolbi_core.dart';

import '../../core/chat/device_conversation_store.dart'
    show accountDataOwnerProvider;
import '../../core/clock.dart';
import '../../core/config/app_settings.dart';
import '../../shell/routine_feed.dart';
import 'alarms/notification_scheduler.dart';

/// `SharedPreferences` key: the purpose notice was answered once (design.md D9.3, OD-7). Never cleared.
const notificationAskedKey = 'routines.notificationAsked';

/// Riverpod 3 retries a failed load by itself; routines never do (design.md D8.1). An older server's 404
/// or a test's HTTP 400 stays as it is, with no retry timer left behind.
Duration? _noRetry(int retryCount, Object error) => null;

/// The routine list from `/v1/routines`, by id. `null` = an older server without routines (404).
///
/// Every change here is followed by reconcile: the device schedule is replaced with
/// `alarmPlanFor(list)` (REQ-019), so paused and deleted routines never stay scheduled.
class RoutinesController extends AsyncNotifier<Map<String, Routine>?> {
  RoutinesRepository get _repo => ref.read(routinesRepositoryProvider);

  /// Set when the live channel dropped; the next `connected` reads the list again (design.md D8.2).
  bool _dropped = false;

  /// Bumped on every build; an answer to a request made before it is not this list's (SPEC-AUTH-001 M-new).
  int _scope = 0;
  bool _built = false;
  String? _account;

  @override
  Future<Map<String, Routine>?> build() async {
    // SPEC-AUTH-001 AC-022 c: another account (or none) is a new list; the last one's routines never show
    // while it loads, and nothing of them is merged in.
    final account = ref.watch(accountDataOwnerProvider);
    ref.watch(routinesRepositoryProvider);
    _scope++;
    if (_built && account != _account) state = const AsyncData(null);
    _built = true;
    _account = account;
    final events = ref.read(routineLiveEventsProvider).listen(apply);
    ref.onDispose(events.cancel);
    ref.listen(routineLiveStatusProvider, (previous, next) {
      if (next == LiveStatus.disconnected) _dropped = true;
      if (next == LiveStatus.connected && _dropped) {
        _dropped = false;
        unawaited(refresh());
      }
    });
    final list = await _load();
    if (list != null) unawaited(_reconcileWith(list.values));
    return list;
  }

  Future<Map<String, Routine>?> _load() async {
    try {
      final routines = await ref.read(routinesRepositoryProvider).list();
      return _merge(state.value, routines);
    } on ApiException catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }

  static Routine _newer(Routine? existing, Routine incoming) =>
      existing != null && existing.version > incoming.version
      ? existing
      : incoming;

  /// The server list defines which routines exist; for each, keep the newer copy.
  static Map<String, Routine> _merge(
    Map<String, Routine>? current,
    List<Routine> fresh,
  ) => {for (final r in fresh) r.id: _newer(current?[r.id], r)};

  /// Reads the list again (reconnect, pull-to-refresh, opening a routine) and reconciles.
  Future<void> refresh() async {
    final scope = _scope;
    try {
      final list = await _load();
      if (scope != _scope) return;
      state = AsyncData(list);
      if (list != null) await _reconcileWith(list.values);
    } catch (error, stack) {
      if (scope == _scope && !state.hasValue) state = AsyncError(error, stack);
    }
  }

  /// A `routine.updated` / `routine.deleted` event; a lower version never wins.
  Future<void> apply(RoutinesEvent event) async {
    final current = state.value;
    if (current == null) return;
    final Map<String, Routine> next;
    switch (event) {
      case RoutineUpdated(:final routine):
        final kept = _newer(current[routine.id], routine);
        if (identical(kept, current[routine.id])) return;
        next = {...current, routine.id: kept};
      case RoutineDeleted(:final routineId):
        if (!current.containsKey(routineId)) return;
        next = Map.of(current)..remove(routineId);
    }
    state = AsyncData(next);
    await _reconcileWith(next.values);
  }

  Routine _upsert(Routine routine) {
    final current = state.value ?? const {};
    state = AsyncData({
      ...current,
      routine.id: _newer(current[routine.id], routine),
    });
    return routine;
  }

  /// Saving a new routine does not reconcile here: the permission flow after the sheet does (design.md D9.3).
  Future<Routine> create(RoutineDraft draft) async {
    final scope = _scope;
    final routine = await _repo.create(draft);
    return scope == _scope ? _upsert(routine) : routine;
  }

  Future<Routine> edit(String id, RoutinePatch patch) =>
      _changed(_repo.update(id, patch));

  Future<Routine> pause(String id) => _changed(_repo.pause(id));

  Future<Routine> resume(String id) => _changed(_repo.resume(id));

  Future<void> delete(String id) async {
    final scope = _scope;
    await _repo.delete(id);
    if (scope != _scope) return;
    final current = state.value;
    if (current == null) return;
    final next = Map.of(current)..remove(id);
    state = AsyncData(next);
    await _reconcileWith(next.values);
  }

  Future<Routine> _changed(Future<Routine> request) async {
    final scope = _scope;
    final answer = await request;
    if (scope != _scope) return answer;
    final routine = _upsert(answer);
    await reconcile();
    return routine;
  }

  /// Replaces the device schedule with the plan for the current list, when notifications are on.
  Future<void> reconcile() async {
    final current = state.value;
    if (current != null) await _reconcileWith(current.values);
  }

  /// True while a reconcile is talking to the scheduler.
  bool _reconciling = false;

  /// The newest list waiting for the running reconcile to finish; older waiting lists are dropped.
  List<Routine>? _nextList;

  /// Completes when the plan for [_nextList] (or a newer one) has been applied.
  Completer<void>? _nextDone;

  // @MX:WARN: [AUTO] Reconciles never overlap: replaceAll clears, then schedules one request at a time, so two
  // running together can leave a paused or deleted routine scheduled (sync audit 1 S1).
  // @MX:REASON: REQ-019; only the latest waiting list is applied, superseded ones are skipped.
  Future<void> _reconcileWith(Iterable<Routine> routines) {
    _nextList = routines.toList();
    final done = _nextDone ??= Completer<void>();
    if (!_reconciling) unawaited(_drain());
    return done.future;
  }

  Future<void> _drain() async {
    _reconciling = true;
    try {
      while (_nextList != null) {
        final routines = _nextList!;
        final done = _nextDone!;
        _nextList = null;
        _nextDone = null;
        try {
          await _applyPlan(routines);
          done.complete();
        } catch (error, stack) {
          done.completeError(error, stack);
        }
      }
    } finally {
      _reconciling = false;
    }
  }

  Future<void> _applyPlan(List<Routine> routines) async {
    final scheduler = ref.read(notificationSchedulerProvider);
    final permission = await scheduler.permission();
    if (permission != NotificationPermission.enabled) return;
    await scheduler.replaceAll(
      alarmPlanFor(routines, now: ref.read(clockProvider)()),
    );
  }
}

// @MX:ANCHOR: [AUTO] The routine list every routine screen, the tasks tab and the reminder tap handler read.
// @MX:REASON: retry is off on purpose (design.md D8.1); the existing widget tests rely on no retry timers.
final routinesControllerProvider =
    AsyncNotifierProvider<RoutinesController, Map<String, Routine>?>(
      RoutinesController.new,
      retry: _noRetry,
    );

/// The OS notification state as last read; refreshed on start, after saving and when a routine opens.
class NotificationStatusController
    extends AsyncNotifier<NotificationPermission> {
  @override
  Future<NotificationPermission> build() =>
      ref.read(notificationSchedulerProvider).permission();

  void set(NotificationPermission permission) => state = AsyncData(permission);

  /// Reads the OS again; returns true when notifications came on since the last read.
  Future<bool> refresh() async {
    final before = state.value;
    final now = await ref.read(notificationSchedulerProvider).permission();
    state = AsyncData(now);
    return before != NotificationPermission.enabled &&
        now == NotificationPermission.enabled;
  }
}

final notificationStatusProvider =
    AsyncNotifierProvider<NotificationStatusController, NotificationPermission>(
      NotificationStatusController.new,
      retry: _noRetry,
    );

/// Whether the purpose notice was answered on this device (stored in `SharedPreferences`).
class NotificationAskedController extends Notifier<bool> {
  @override
  bool build() =>
      ref.read(sharedPreferencesProvider).getBool(notificationAskedKey) ??
      false;

  Future<void> markAsked() async {
    await ref
        .read(sharedPreferencesProvider)
        .setBool(notificationAskedKey, true);
    state = true;
  }
}

final notificationAskedProvider =
    NotifierProvider<NotificationAskedController, bool>(
      NotificationAskedController.new,
    );
