// SPEC-ROUTINE-001: a routines repository that behaves like the server, with errors, holds and a call log.
import 'dart:async';

import 'package:kolbi_core/kolbi_core.dart';

/// 2026-11-29 (Sun) 20:00 in Seoul (acceptance.md common set-up).
final routinesNow = DateTime.utc(2026, 11, 29, 11);

Routine fakeRoutine(
  String id,
  String title,
  RoutineSchedule schedule, {
  String? openUrl,
  bool enabled = true,
  int createdHour = 1,
  int version = 1,
}) {
  final at = DateTime.utc(2026, 11, 1, createdHour);
  return Routine(
    id: id,
    title: title,
    schedule: schedule,
    openUrl: openUrl,
    enabled: enabled,
    createdAt: at,
    updatedAt: at,
    version: version,
  );
}

/// The standard set `three`: ① daily 21:00 with a site, ② Mon/Wed/Fri 07:30 without an address,
/// ③ monthly 25th 09:00 with an app address, paused.
List<Routine> threeRoutines() => [
  fakeRoutine(
    'r1',
    '○○앱 출석',
    RoutineSchedule(freq: RoutineFreq.daily, time: '21:00'),
    openUrl: 'https://m.example.com/attend',
    createdHour: 1,
  ),
  fakeRoutine(
    'r2',
    '운동',
    RoutineSchedule(
      freq: RoutineFreq.weekly,
      time: '07:30',
      weekdays: [1, 3, 5],
    ),
    createdHour: 2,
  ),
  fakeRoutine(
    'r3',
    '관리비 확인',
    RoutineSchedule(freq: RoutineFreq.monthly, time: '09:00', dayOfMonth: 25),
    openUrl: 'myapp://bill',
    enabled: false,
    createdHour: 3,
  ),
];

ApiException httpError(int status, [String code = '']) => ApiException(
  code.isEmpty ? 'http_$status' : code,
  '요청을 처리하지 못했어요.',
  statusCode: status,
);

class FakeRoutinesRepository extends RoutinesRepository {
  FakeRoutinesRepository([List<Routine>? routines])
    : routines = [...?routines],
      super(ApiClient(baseUrl: 'http://fake.invalid', token: ''));

  /// The server's list.
  List<Routine> routines;

  /// Every call, in order: list, create, edit, pause, resume, delete.
  final calls = <String>[];
  final created = <RoutineDraft>[];
  final patches = <(String, RoutinePatch)>[];

  Object? listError;
  Completer<void>? listHold;
  Duration? listDelay;
  Object? createError;
  Completer<void>? createHold;
  Object? editError;
  Object? pauseError;
  Object? resumeError;
  Object? deleteError;
  int _next = 0;

  int count(String call) => calls.where((c) => c == call).length;

  @override
  Future<List<Routine>> list() async {
    calls.add('list');
    if (listHold case final hold?) await hold.future;
    if (listDelay case final delay?) await Future<void>.delayed(delay);
    if (listError case final error?) throw error;
    return [...routines];
  }

  @override
  Future<Routine> create(RoutineDraft draft) async {
    calls.add('create');
    created.add(draft);
    if (createHold case final hold?) await hold.future;
    if (createError case final error?) throw error;
    final at = routinesNow.add(Duration(seconds: ++_next));
    final routine = Routine(
      id: 'n$_next',
      title: draft.title,
      schedule: draft.schedule,
      openUrl: draft.openUrl,
      enabled: true,
      createdAt: at,
      updatedAt: at,
      version: 1,
    );
    routines = [...routines, routine];
    return routine;
  }

  Routine _replace(String id, Routine Function(Routine) change) {
    final index = routines.indexWhere((r) => r.id == id);
    if (index == -1) throw httpError(404, 'routine_not_found');
    final next = change(routines[index]);
    routines = [...routines]..[index] = next;
    return next;
  }

  @override
  Future<Routine> update(String id, RoutinePatch patch) async {
    calls.add('edit');
    patches.add((id, patch));
    if (editError case final error?) throw error;
    return _replace(
      id,
      (r) => r.copyWith(
        title: patch.title,
        schedule: patch.schedule,
        openUrl: patch.openUrl,
        clearOpenUrl: patch.clearOpenUrl,
        version: r.version + 1,
      ),
    );
  }

  @override
  Future<Routine> pause(String id) async {
    calls.add('pause');
    if (pauseError case final error?) throw error;
    return _replace(
      id,
      (r) => r.enabled ? r.copyWith(enabled: false, version: r.version + 1) : r,
    );
  }

  @override
  Future<Routine> resume(String id) async {
    calls.add('resume');
    if (resumeError case final error?) throw error;
    return _replace(
      id,
      (r) => r.enabled ? r : r.copyWith(enabled: true, version: r.version + 1),
    );
  }

  @override
  Future<void> delete(String id) async {
    calls.add('delete');
    if (deleteError case final error?) throw error;
    if (!routines.any((r) => r.id == id)) {
      throw httpError(404, 'routine_not_found');
    }
    routines = routines.where((r) => r.id != id).toList();
  }
}
