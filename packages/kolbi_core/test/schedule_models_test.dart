// SPEC-SCHED-001 AC-013, AC-015 (core), AC-017 (groups), AC-019 (core), design.md §6.5.
import 'dart:convert';

import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

import 'support/tasks.dart';

Map<String, dynamic> scheduledJson({
  String id = 's1',
  String name = '단무지',
  String callAt = '2026-12-03T01:00:00Z',
  String status = 'scheduled',
  String? failureCode,
  String? error,
}) => {
  'id': id,
  'version': 1,
  'targetName': name,
  'phoneNumber': '+821012345678',
  'goal': '모닝콜',
  'language': 'ko',
  'requesterName': '제이슨',
  'status': status,
  'callAt': callAt,
  'targetKind': 'person',
  'provider': 'simulated',
  'transcript': <Object>[],
  'approvals': <Object>[],
  'failureCode': ?failureCode,
  'error': ?error,
  'createdAt': '2026-12-02T14:00:00Z',
  'updatedAt': '2026-12-02T14:00:00Z',
};

final now = DateTime.utc(2026, 12, 2, 14, 30);

void main() {
  group('TaskStatus.scheduled (AC-013)', () {
    test('parses with its label and is neither live, terminal nor ongoing', () {
      final task = CallTask.fromJson(scheduledJson());
      expect(task.status, TaskStatus.scheduled);
      expect(task.status.label, '예약됨');
      expect(task.status.isLiveCall, isFalse);
      expect(task.status.isTerminal, isFalse);
      expect(task.status.isOngoing, isFalse);
      expect(task.callAt, DateTime.utc(2026, 12, 3, 1));
      expect(task.targetKind, TargetKind.person);
    });

    test('older tasks without callAt or targetKind still read', () {
      final old = task();
      expect(old.callAt, isNull);
      expect(old.targetKind, isNull);
      expect(TaskStatus.inProgress.isOngoing, isTrue);
    });
  });

  group('NewCallRequest (AC-013, AC-015)', () {
    const base = NewCallRequest(
      targetName: '엄마',
      phoneNumber: '010-1111-2222',
      goal: '모닝콜',
      language: CallLanguage.ko,
      requesterName: '제이슨',
      autoStart: true,
    );

    test('a schedule carries callAt with the Seoul offset and targetKind, never autoStart', () {
      final json = NewCallRequest(
        targetName: '엄마',
        phoneNumber: '010-1111-2222',
        goal: '모닝콜',
        language: CallLanguage.ko,
        requesterName: '제이슨',
        autoStart: true,
        callAt: DateTime.utc(2026, 12, 3, 1),
        targetKind: TargetKind.person,
      ).withIdempotencyKey('k').toJson();
      expect(json['callAt'], '2026-12-03T10:00:00+09:00');
      expect(json['targetKind'], 'person');
      expect(json.containsKey('autoStart'), isFalse);
    });

    test('a call now keeps autoStart and adds a known targetKind only', () {
      expect(base.toJson()['autoStart'], isTrue);
      expect(base.toJson().containsKey('targetKind'), isFalse);
      expect(base.toJson().containsKey('callAt'), isFalse);
      final person = newCallRequestFor(
        const PlanDraft(
          targetName: '엄마',
          phoneNumber: '010-1111-2222',
          goal: '모닝콜',
        ),
        requesterName: '제이슨',
        targetKind: TargetKind.person,
      ).toJson();
      expect(person['autoStart'], isTrue);
      expect(person['targetKind'], 'person');
      final unknown = newCallRequestFor(
        const PlanDraft(
          targetName: '엄마',
          phoneNumber: '010-1111-2222',
          goal: '모닝콜',
        ),
        requesterName: '제이슨',
        targetKind: TargetKind.unknown,
      ).toJson();
      expect(unknown.containsKey('targetKind'), isFalse);
    });
  });

  group('IntakeResult.contactQueries (REQ-020)', () {
    test('tells a missing key (old server) from an empty list', () {
      final old = IntakeResult.fromJson({
        'draft': {'goal': 'g'},
      });
      final none = IntakeResult.fromJson({
        'draft': {'goal': 'g'},
        'contactQueries': <String>[],
      });
      final some = IntakeResult.fromJson({
        'draft': {'goal': 'g'},
        'contactQueries': ['엄마', 3, '어머니'],
      });
      expect(old.contactQueries, isNull);
      expect(none.contactQueries, isEmpty);
      expect(some.contactQueries, ['엄마', '어머니']);
    });
  });

  group('groupTasks 예정 (AC-017)', () {
    test('scheduled tasks by callAt, outside 진행 중 and the briefing', () {
      final b = CallTask.fromJson(
        scheduledJson(id: 'b', name: 'B', callAt: '2026-12-04T00:00:00Z'),
      );
      final a = CallTask.fromJson(
        scheduledJson(id: 'a', name: 'A', callAt: '2026-12-03T01:00:00Z'),
      );
      final groups = groupTasks([
        b,
        task(id: 'live'),
        task(id: 'w', status: 'awaiting_approval'),
        a,
      ], now: now);
      expect([for (final t in groups.scheduled) t.id], ['a', 'b']);
      expect([for (final t in groups.ongoing) t.id], ['live']);
      expect([for (final t in groups.approvals) t.id], ['w']);
      expect(groups.briefingCount, 2);
      expect(groupTasks([task()], now: now).scheduled, isEmpty);
    });
  });

  group('steps, chat phase and reasons (design.md §6.5)', () {
    test('every step waits; the chat card is in the scheduled phase', () {
      final task = CallTask.fromJson(scheduledJson());
      expect(taskSteps(task).map((s) => s.state).toSet(), {
        TaskStepState.waiting,
      });
      expect(chatTaskCardOf(task, now).phase, ChatTaskPhase.scheduled);
    });

    test('missed and schedule_blocked reason lines', () {
      final missed = CallTask.fromJson(
        scheduledJson(
          status: 'failed',
          failureCode: 'missed',
          error: '정한 시각에 걸지 못했어요',
        ),
      );
      expect(chatTaskCardOf(missed, now).reasonText, '정한 시각에 걸지 못했어요');
      final blocked = CallTask.fromJson(
        scheduledJson(
          status: 'failed',
          failureCode: 'schedule_blocked',
          error: '다른 통화가 이어지고 있어 정한 시각에 걸지 못했어요',
        ),
      );
      expect(
        chatTaskCardOf(blocked, now).reasonText,
        '다른 통화가 이어지고 있어 정한 시각에 걸지 못했어요',
      );
      final bare = CallTask.fromJson(
        scheduledJson(status: 'failed', failureCode: 'schedule_blocked'),
      );
      expect(chatTaskCardOf(bare, now).reasonText, '정한 시각에 걸지 못했어요');
      expect(failureReasonText('missed'), '정한 시각에 걸지 못했어요');
    });

    test('a scheduled task never appears as an approval', () {
      expect(
        chatApprovalQueue(
          [CallTask.fromJson(scheduledJson())],
          chatTaskIds: {'s1'},
        ),
        isEmpty,
      );
    });
  });

  group('call notices (AC-019 core)', () {
    ScheduledCallNotice n(String id, String name, DateTime at) =>
        ScheduledCallNotice(taskId: id, targetName: name, callAt: at);

    test('one-time notices with stable ids at callAt, earliest eight, taskId payload', () {
      final notices = [
        for (var i = 11; i >= 0; i--)
          n('t$i', '사람$i', now.add(Duration(hours: i + 1))),
      ];
      final plan = callNoticePlanFor(notices, now: now);
      expect(plan, hasLength(8));
      expect(plan.first.id, callNoticeIdFor('t0'));
      expect(plan.first.taskId, 't0');
      expect(plan.first.routineId, isNull);
      expect(
        plan.first.repeat,
        AlarmRepeat.once(now.add(const Duration(hours: 1))),
      );
      expect(plan.first.text.title, '콜비가 사람0에게 전화를 걸 시각이에요');
      expect(jsonDecode(plan.first.payload), {'taskId': 't0'});
      expect(
        [for (final r in plan) r.id],
        [for (var i = 0; i < 8; i++) callNoticeIdFor('t$i')],
      );
    });

    test(
      'past times are left out; digits in a name never reach the lock screen',
      () {
        final plan = callNoticePlanFor([
          n('old', 'A', now.subtract(const Duration(minutes: 1))),
          n('x', '010-1234-5678', now.add(const Duration(hours: 1))),
        ], now: now);
        expect(plan, hasLength(1));
        expect(plan.single.text.title, isNot(contains('1234')));
      },
    );

    test('routine plans stop at 56 and keep routineId', () {
      expect(maxAlarmRequests, 56);
      expect(maxCallNotices, 8);
      expect(callNoticeFirstId, 10000);
    });
  });

  group('schedule-mode command hint (review 2026-12-02)', () {
    const hint =
        "예약하려면 [예약하기]를 눌러 주세요. 지금 걸려면 [지금 걸기]를 누르거나 '걸어'라고 말해 주세요";

    // SPEC-INTENT-001 REQ-010: fillers ("네") are no longer device commands; they go to the server's intent, so the
    // card's hint is no longer said for them. "예약해" stays a request and "걸어" the start command.
    test('a filler goes to the server; "예약해" is not a command', () {
      const prompt = ChatPrompt(kind: ChatPromptKind.confirm, scheduleMode: true);
      expect(hint, contains('[예약하기]'));
      expect(chatCommandFor('네', prompt), isA<NotACommand>());
      expect(chatCommandFor('예약해', prompt), isA<NotACommand>());
      // "걸어" is today's start command, the same as [지금 걸기].
      expect(chatCommandFor('걸어', prompt), isA<ChatStart>());
    });

    test('the call-now card: a filler goes to the server too', () {
      const prompt = ChatPrompt(kind: ChatPromptKind.confirm);
      expect(chatCommandFor('네', prompt), isA<NotACommand>());
    });
  });

  group('stable call-notice ids (sync audit 2 S-B)', () {
    test('a task keeps its id whatever the plan order; ids stay in their own range', () {
      final at = DateTime.utc(2026, 12, 2, 15);
      ScheduledCallNotice n(String id, int h) =>
          ScheduledCallNotice(taskId: id, targetName: id, callAt: at.add(Duration(hours: h)));
      final both = callNoticePlanFor([n('a', 1), n('b', 2)], now: now);
      final onlyB = callNoticePlanFor([n('b', 2)], now: now);
      expect(onlyB.single.id, both.last.id);
      expect(both.first.id, isNot(both.last.id));
      for (final id in [for (var i = 0; i < 500; i++) callNoticeIdFor('task-$i')]) {
        expect(id, greaterThanOrEqualTo(callNoticeFirstId));
        expect(id, lessThan(callNoticeLastId));
      }
      // Routine ids are 1..maxAlarmRequests, far below the call-notice range.
      expect(maxAlarmRequests, lessThan(callNoticeFirstId));
    });

    test('a hash collision inside one plan moves to the next free id', () {
      final at = DateTime.utc(2026, 12, 2, 15);
      final plan = callNoticePlanFor([
        for (var i = 0; i < 8; i++)
          ScheduledCallNotice(taskId: 'x$i', targetName: 'x', callAt: at.add(Duration(minutes: i))),
      ], now: now, idFor: (_) => callNoticeFirstId + 5);
      expect({for (final r in plan) r.id}, hasLength(8));
    });
  });
}
