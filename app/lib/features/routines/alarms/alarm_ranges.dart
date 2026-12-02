import 'package:kolbi_core/kolbi_core.dart';

/// What [AlarmRanges] needs from the OS notification plugin. Platform facts it relies on
/// (flutter_local_notifications 22.3.3): `cancel(id)` removes the pending request AND a notification with that id
/// already shown; `cancelAllPending` removes pending requests only and never a shown one.
abstract interface class PendingAlarmBackend {
  Future<List<int>> pendingIds();
  Future<void> cancelAllPending();
  Future<void> cancel(int id);
  Future<void> schedule(AlarmRequest request);
}

// @MX:WARN: [AUTO] Routines are cleared only with cancelAllPending (pending only, so a shown 21:00 reminder the
// user has not tapped survives, ROUTINE-001 design.md D5); cancel(id) is used only for pending one-time call
// notices, which are never shown while pending.
// @MX:REASON: SPEC-SCHED-001 sync audit 1 M1: per-id cancel wiped shown repeating reminders.
// @MX:SPEC: SPEC-SCHED-001
/// The two notice plans on one device: routine reminders (ids below [callNoticeFirstId]) and scheduled-call
/// notices (from [callNoticeFirstId]), each kept as last given in this process. One replace runs at a time.
class AlarmRanges {
  AlarmRanges(this._backend);

  final PendingAlarmBackend _backend;
  List<AlarmRequest> _notices = const [];
  Future<void> _queue = Future.value();

  Future<void> _serial(Future<void> Function() run) =>
      _queue = _queue.then((_) => run(), onError: (_) => run());

  /// Clears every pending request (never a shown one) and schedules [requests] plus the last notice plan, so
  /// neither range erases the other.
  Future<void> replaceRoutines(List<AlarmRequest> requests) =>
      _serial(() async {
        await _backend.cancelAllPending();
        for (final request in [...requests, ..._notices]) {
          await _backend.schedule(request);
        }
      });

  /// Replaces only the pending call notices; routine reminders are not touched, so this works even when the
  /// routine list could not be read (SPEC-SCHED-001 REQ-019). A pending call notice is a one-time request
  /// that has not fired yet, so cancelling it by id removes nothing shown.
  Future<void> replaceNotices(List<AlarmRequest> requests) => _serial(() async {
    _notices = List.unmodifiable(requests);
    for (final id in await _backend.pendingIds()) {
      if (id >= callNoticeFirstId) await _backend.cancel(id);
    }
    for (final request in requests) {
      await _backend.schedule(request);
    }
  });
}
