import '../models/routine_models.dart';
import '../network/api_client.dart';

/// A routine event on the live channel (SPEC-ROUTINE-001 design.md D3).
sealed class RoutinesEvent {
  const RoutinesEvent();
}

class RoutineUpdated extends RoutinesEvent {
  const RoutineUpdated(this.routine);
  final Routine routine;
}

class RoutineDeleted extends RoutinesEvent {
  const RoutineDeleted(this.routineId);
  final String routineId;
}

Routine _routine(Object? json) {
  final routine = Routine.tryFromJson(json);
  if (routine == null) {
    throw const ApiException('invalid_response', '반복 알림을 읽지 못했어요.');
  }
  return routine;
}

/// `/v1/routines` (design.md D1). Uses only GET, POST and DELETE, like every other route.
class RoutinesRepository {
  RoutinesRepository(this._api);

  final ApiClient _api;

  /// An older server answers 404; callers tell that apart by `ApiException.statusCode`.
  Future<List<Routine>> list() async =>
      Routine.listFromJson(await _api.get('/v1/routines'));

  Future<Routine> create(RoutineDraft draft) async =>
      _routine(await _api.post('/v1/routines', draft.toJson()));

  Future<Routine> update(String id, RoutinePatch patch) async =>
      _routine(await _api.post('/v1/routines/$id', patch.toJson()));

  Future<Routine> pause(String id) async =>
      _routine(await _api.post('/v1/routines/$id/pause'));

  Future<Routine> resume(String id) async =>
      _routine(await _api.post('/v1/routines/$id/resume'));

  Future<void> delete(String id) => _api.delete('/v1/routines/$id');

  /// Only the two routine events; everything else (task events included) is null.
  static RoutinesEvent? parseEvent(Map<String, dynamic> json) {
    switch (json['type']) {
      case 'routine.updated':
        final routine = Routine.tryFromJson(json['routine']);
        return routine == null ? null : RoutineUpdated(routine);
      case 'routine.deleted':
        final id = json['routineId'];
        return id is String && id.isNotEmpty ? RoutineDeleted(id) : null;
      default:
        return null;
    }
  }
}
