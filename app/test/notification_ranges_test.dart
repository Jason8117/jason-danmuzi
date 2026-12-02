// SPEC-SCHED-001 sync audit 1 M1: routine reminders already shown must survive every reconcile (SPEC-ROUTINE-001
// design.md D5). The fake backend models the platform: cancel(id) also removes a shown notification,
// cancelAllPending removes pending ones only.
import 'package:callmate/features/routines/alarms/alarm_ranges.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';

class FakeAlarmBackend implements PendingAlarmBackend {
  final pending = <int, AlarmRequest>{};
  final delivered = <int>{};
  final log = <String>[];

  /// The OS fires [id]: shown; a one-time request leaves the pending list, a repeating one stays.
  void fire(int id) {
    delivered.add(id);
    if (pending[id]?.repeat.kind == AlarmRepeatKind.once) pending.remove(id);
  }

  @override
  Future<List<int>> pendingIds() async => pending.keys.toList();

  @override
  Future<void> cancelAllPending() async {
    log.add('cancelAllPending');
    pending.clear();
  }

  @override
  Future<void> cancel(int id) async {
    log.add('cancel($id)');
    pending.remove(id);
    delivered.remove(id);
  }

  @override
  Future<void> schedule(AlarmRequest request) async =>
      pending[request.id] = request;
}

final now = DateTime.utc(2026, 12, 2, 3);

AlarmRequest routine(int id) => AlarmRequest(
  id: id,
  routineId: 'r$id',
  repeat: const AlarmRepeat.daily(21, 0),
  text: const ReminderText(title: '마감 시간이에요', body: 'b'),
  payload: '{"routineId":"r$id"}',
);

List<AlarmRequest> notices(List<String> ids) => callNoticePlanFor([
  for (final (i, id) in ids.indexed)
    ScheduledCallNotice(
      taskId: id,
      targetName: 'N$i',
      callAt: now.add(Duration(hours: i + 1)),
    ),
], now: now);

void main() {
  test('a shown routine reminder survives both reconciles', () async {
    final backend = FakeAlarmBackend();
    final ranges = AlarmRanges(backend);
    await ranges.replaceRoutines([routine(1), routine(2)]);
    await ranges.replaceNotices(notices(['a', 'b']));
    backend.fire(1); // 21:00 shown, not tapped yet

    await ranges.replaceRoutines([routine(1), routine(2)]); // start reconcile
    await ranges.replaceNotices(notices(['a'])); // a schedule canceled

    expect(backend.delivered, contains(1));
    expect(
      backend.log.where((l) => l == 'cancel(1)' || l == 'cancel(2)'),
      isEmpty,
    );
    expect(backend.pending.keys.toSet(), {1, 2, callNoticeIdFor('a')});
  });

  test('replacing routines keeps the last notice plan; replacing notices never touches routines', () async {
    final backend = FakeAlarmBackend();
    final ranges = AlarmRanges(backend);
    await ranges.replaceNotices(notices(['a', 'b']));
    await ranges.replaceRoutines([routine(1)]);
    expect(backend.pending.keys.toSet(), {1, callNoticeIdFor('a'), callNoticeIdFor('b')});
    await ranges.replaceNotices(const []);
    expect(backend.pending.keys.toSet(), {1});
    await ranges.replaceRoutines(const []);
    expect(backend.pending, isEmpty);
  });

  test(
    'notices are replaced without a routine plan (routine list read failed)',
    () async {
      final backend = FakeAlarmBackend();
      // Left by the previous app run; this process has no routine plan yet.
      await backend.schedule(routine(3));
      final ranges = AlarmRanges(backend);
      await ranges.replaceNotices(notices(['a']));
      expect(backend.pending.keys.toSet(), {3, callNoticeIdFor('a')});
      expect(backend.log, isNot(contains('cancelAllPending')));
    },
  );

  test('a shown one-time notice is never canceled, even when another task is planned next (audit 2 S-B, N-1)', () async {
    final backend = FakeAlarmBackend();
    final ranges = AlarmRanges(backend);
    await ranges.replaceNotices(notices(['a', 'b']));
    final shownId = callNoticeIdFor('a');
    backend.fire(shownId); // a's call time came; its notice is shown
    // The real plan after a's schedule is gone: only b, with b's own id.
    await ranges.replaceNotices(notices(['b']));
    expect(backend.delivered, contains(shownId));
    expect(backend.log, isNot(contains('cancel($shownId)')));
    expect(backend.pending.keys.toSet(), {callNoticeIdFor('b')});
  });
}
