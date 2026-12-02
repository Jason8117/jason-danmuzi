// SPEC-INTG-001 AC-018 (sending rows): busy ranges computed once before the key, the resend reuses the same
// object, 400 invalid_busy_times resends once without them under a new key, and the task screen form goes the
// same way.
import 'package:callmate/features/calls/application/calls_controller.dart';
import 'package:callmate/features/calls/data/calls_repository.dart';
import 'package:callmate/features/calls/presentation/chat/chat_call_start.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_connections.dart';
import 'support/fakes.dart';
import 'support/shell_support.dart';

const request = NewCallRequest(
  targetName: '강남 미용실',
  phoneNumber: '+8225551234',
  goal: '커트 예약',
  language: CallLanguage.ko,
  requesterName: '김민수',
);

const server = ServerInfo(
  realCalls: false,
  brain: 'heuristic',
  features: {'idempotency', 'busy_times'},
);

final ranges = [
  TimeRange(
    start: seoulToUtc(2026, 12, 5, 14, 0),
    end: seoulToUtc(2026, 12, 5, 15, 0),
  ),
];

void main() {
  late FakeCallsRepository repo;
  late ProviderContainer container;
  late int busyCalls;

  Future<List<TimeRange>?> busy(NewCallRequest r, ServerInfo? s) async {
    busyCalls++;
    return ranges;
  }

  setUp(() {
    repo = FakeCallsRepository(const [])
      ..nextCreated = CallTask.fromJson(taskJson());
    container = ProviderContainer(
      overrides: [callsRepositoryProvider.overrideWithValue(repo)],
    );
    busyCalls = 0;
  });
  tearDown(() => container.dispose());

  CallsController calls() => container.read(callsControllerProvider.notifier);

  test('busy ranges and the key ride on one request; computed once', () async {
    await createWithOneResend(calls(), request, server, busy: busy);
    final sent = repo.createRequests.single;
    expect(sent.busyTimes, ranges);
    expect(sent.idempotencyKey, isNotNull);
    expect(sent.toJson()['busyTimes'], [
      {'start': '2026-12-05T05:00:00Z', 'end': '2026-12-05T06:00:00Z'},
    ]);
    expect(busyCalls, 1);
  });

  test(
    'a network error resends the very same object; the calendar is read once',
    () async {
      repo.createErrors.add(const ApiException('network', 'offline'));
      await createWithOneResend(calls(), request, server, busy: busy);
      expect(repo.createRequests, hasLength(2));
      expect(identical(repo.createRequests[0], repo.createRequests[1]), isTrue);
      expect(repo.createRequests[1].busyTimes, ranges);
      expect(busyCalls, 1);
    },
  );

  test('400 invalid_busy_times: once more without busyTimes, under a new key, no error shown', () async {
    repo.createErrors.add(
      const ApiException(
        'invalid_busy_times',
        '바쁜 시간 형식이 맞지 않아요',
        statusCode: 400,
      ),
    );
    final created = await createWithOneResend(
      calls(),
      request,
      server,
      busy: busy,
    );
    expect(created, isNotNull);
    expect(repo.createRequests, hasLength(2));
    final [first, second] = repo.createRequests;
    expect(first.busyTimes, ranges);
    expect(second.toJson().containsKey('busyTimes'), isFalse);
    expect(second.idempotencyKey, isNotNull);
    expect(second.idempotencyKey, isNot(first.idempotencyKey));
    expect(busyCalls, 1);
  });

  test('when the second try fails too, the error goes on as today', () async {
    repo.createErrors.addAll([
      const ApiException('invalid_busy_times', 'x', statusCode: 400),
      const ApiException('daily_limit', 'y', statusCode: 429),
    ]);
    await expectLater(
      createWithOneResend(calls(), request, server, busy: busy),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'daily_limit')),
    );
    expect(repo.createRequests, hasLength(2));
  });

  test('no busy source: today\'s behaviour', () async {
    await createWithOneResend(calls(), request, server);
    expect(repo.createRequests.single.busyTimes, isNull);
  });

  testWidgets(
    'the task screen form goes through the same path: busyTimes and an Idempotency-Key',
    (tester) async {
      final device = ScriptedCalendar(
        status: PermissionView.granted,
        items: [
          CalendarEventView(
            start: shellNow.add(const Duration(days: 1)),
            end: shellNow.add(const Duration(days: 1, hours: 1)),
            title: '팀 회의',
          ),
        ],
      );
      final app = await pumpShell(
        tester,
        prefs: const {
          'requesterName': '김민수',
          'trustNoticeAcknowledged': true,
          'connections.deviceCalendar.enabled': true,
        },
        setup: (r) => r.serverInfoValue = server,
        overrides: connectionFakes(device: device),
      );
      await pushLocation(tester, '/calls/new');
      await tester.enterText(
        find.widgetWithText(TextFormField, '어디에 전화할까요?'),
        '강남 미용실',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, '전화번호'),
        '02-555-1234',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, '무엇을 해결할까요?'),
        '커트 예약',
      );
      await tapAndSettle(tester, find.text('통화 계획 만들기'));
      final sent = app.createRequests.single;
      expect(sent.idempotencyKey, isNotNull);
      expect(sent.busyTimes, hasLength(1));
      expect(sent.toJson().toString(), isNot(contains('팀 회의')));
    },
  );

  // SPEC-INTG-001 sync audit 1 S1: the plan card (also reached by [다시 걸기] via PlanDraft.fromTask) keeps
  // targetKind; a person call carries no busy ranges, a business call still does.
  for (final (kind, expectBusy) in [
    (TargetKind.person, false),
    (TargetKind.business, true),
  ]) {
    testWidgets(
      'plan card with targetKind ${kind.name}: busy ranges ${expectBusy ? 'sent' : 'not sent'}',
      (tester) async {
        final device = ScriptedCalendar(
          status: PermissionView.granted,
          items: [
            CalendarEventView(
              start: shellNow.add(const Duration(days: 1)),
              end: shellNow.add(const Duration(days: 1, hours: 1)),
              title: '팀 회의',
            ),
          ],
        );
        final app = await pumpShell(
          tester,
          prefs: const {
            'requesterName': '김민수',
            'trustNoticeAcknowledged': true,
            'connections.deviceCalendar.enabled': true,
          },
          setup: (r) => r.serverInfoValue = server,
          overrides: connectionFakes(device: device),
        );
        await pushLocation(
          tester,
          '/plan',
          extra: PlanDraft(
            goal: '모닝콜로 깨워 주기',
            targetName: '엄마',
            phoneNumber: '010-3333-4444',
            targetKind: kind,
          ),
        );
        await tapAndSettle(tester, find.byKey(const Key('plan-start')));
        final sent = app.createRequests.single;
        expect(sent.targetKind, kind);
        expect(sent.busyTimes != null, expectBusy);
      },
    );
  }
}
