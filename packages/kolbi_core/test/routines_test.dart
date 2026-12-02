// SPEC-ROUTINE-001: routine models, next occurrence, alarm plan, lock-screen text, open url rule, events.
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

import 'support/tasks.dart';

/// A Seoul wall-clock time as the UTC instant it is.
DateTime seoul(int y, int m, int d, [int h = 0, int min = 0, int s = 0]) =>
    DateTime.utc(y, m, d, h, min, s).subtract(seoulOffset);

RoutineSchedule daily(String time) =>
    RoutineSchedule(freq: RoutineFreq.daily, time: time);
RoutineSchedule weekly(List<int> days, String time) =>
    RoutineSchedule(freq: RoutineFreq.weekly, time: time, weekdays: days);
RoutineSchedule monthly(int day, String time) =>
    RoutineSchedule(freq: RoutineFreq.monthly, time: time, dayOfMonth: day);

Routine routine(
  String id,
  String title,
  RoutineSchedule schedule, {
  String? openUrl,
  bool enabled = true,
  DateTime? createdAt,
  int version = 1,
}) {
  final at = createdAt ?? DateTime.utc(2026, 11, 1);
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

/// acceptance.md common set-up: 2026-11-29 (Sun) 20:00 in Seoul.
final now = seoul(2026, 11, 29, 20);

/// The standard set `three` (acceptance.md).
List<Routine> three() => [
  routine(
    'r1',
    '○○앱 출석',
    daily('21:00'),
    openUrl: 'https://m.example.com/attend',
    createdAt: DateTime.utc(2026, 11, 1, 1),
  ),
  routine(
    'r2',
    '운동',
    weekly([1, 3, 5], '07:30'),
    createdAt: DateTime.utc(2026, 11, 1, 2),
  ),
  routine(
    'r3',
    '관리비 확인',
    monthly(25, '09:00'),
    openUrl: 'myapp://bill',
    enabled: false,
    createdAt: DateTime.utc(2026, 11, 1, 3),
  ),
];

final _phone = RegExp(r'\d{2,4}[-. ]?\d{3,4}[-. ]?\d{4}');
final _amount = RegExp(r'\d[\d,]*\s*(만|천|억)?\s*원');
final _plusDigit = RegExp(r'\+\d');

void expectLockScreenSafe(ReminderText text, {String? openUrl}) {
  final all = '${text.title}${text.body}';
  expect(_phone.hasMatch(all), isFalse, reason: all);
  expect(_amount.hasMatch(all), isFalse, reason: all);
  expect(all.contains('₩'), isFalse, reason: all);
  expect(_plusDigit.hasMatch(all), isFalse, reason: all);
  expect(text.body, '눌러서 바로 열고, 처리는 직접 해 주세요.');
  expect(text.title, endsWith('시간이에요'));
  if (openUrl != null) expect(all.contains(openUrl), isFalse, reason: all);
}

/// design.md D7: the shared table, row for row the same as server/src/routines/openUrl.test.ts.
/// null = no address (not a rejection); otherwise (allowed, stored value).
final openUrlVectors = <(String, OpenUrlVerdict, String?)>[
  (
    'https://m.example.com/attend?x=1',
    OpenUrlVerdict.allowed,
    'https://m.example.com/attend?x=1',
  ),
  (' https://example.com ', OpenUrlVerdict.allowed, 'https://example.com'),
  ('kakaotalk://open', OpenUrlVerdict.allowed, 'kakaotalk://open'),
  ('myapp://event/123', OpenUrlVerdict.allowed, 'myapp://event/123'),
  ('http://example.com', OpenUrlVerdict.rejected, null),
  ('javascript:alert(1)', OpenUrlVerdict.rejected, null),
  ('JavaScript:alert(1)', OpenUrlVerdict.rejected, null),
  ('data:text/html,x', OpenUrlVerdict.rejected, null),
  ('file:///etc/passwd', OpenUrlVerdict.rejected, null),
  ('intent://scan/#Intent;scheme=zxing;end', OpenUrlVerdict.rejected, null),
  ('tel:01012345678', OpenUrlVerdict.rejected, null),
  ('https://user:pw@example.com', OpenUrlVerdict.rejected, null),
  ('https://exa mple.com', OpenUrlVerdict.rejected, null),
  ('example.com', OpenUrlVerdict.rejected, null),
  ('https://', OpenUrlVerdict.rejected, null),
  ('https://${'a' * 2041}', OpenUrlVerdict.rejected, null),
  ('HTTPS://Example.com/a', OpenUrlVerdict.allowed, 'HTTPS://Example.com/a'),
  ('https:example.com', OpenUrlVerdict.rejected, null),
  ('https:///example.com', OpenUrlVerdict.rejected, null),
  ('telprompt:112', OpenUrlVerdict.rejected, null),
  ('TelPrompt:119', OpenUrlVerdict.rejected, null),
  ('telprompt://01012345678', OpenUrlVerdict.rejected, null),
  ('facetime://x', OpenUrlVerdict.rejected, null),
  ('facetime-prompt://01012345678', OpenUrlVerdict.rejected, null),
  ('sip://user@example.com', OpenUrlVerdict.rejected, null),
  ('itms-services://?action=download-manifest', OpenUrlVerdict.rejected, null),
  ('shortcuts://run-shortcut?name=x', OpenUrlVerdict.rejected, null),
  ('kakaotalk:open', OpenUrlVerdict.rejected, null),
  ('https://a.com:99999/', OpenUrlVerdict.rejected, null),
  ('https://a%20b.com', OpenUrlVerdict.rejected, null),
  ('https://a%00.com', OpenUrlVerdict.rejected, null),
  ('https://ex%2Fample.com', OpenUrlVerdict.rejected, null),
  ('', OpenUrlVerdict.none, null),
  ('   ', OpenUrlVerdict.none, null),
];

/// design.md D7 rule 5, every scheme on the deny list.
const deniedSchemes = [
  'http',
  'javascript',
  'vbscript',
  'data',
  'blob',
  'file',
  'filesystem',
  'content',
  'about',
  'chrome',
  'chrome-extension', 'view-source', 'ws', 'wss', 'ftp', //
  'intent', 'android-app', //
  'tel',
  'telprompt',
  'sms',
  'smsto',
  'mms',
  'mmsto',
  'imessage',
  'mailto',
  'facetime',
  'facetime-audio',
  'facetime-group',
  'facetime-prompt',
  'facetime-audio-prompt',
  'sip',
  'sips',
  'callto',
  'wtai', //
  'itms',
  'itmss',
  'itms-apps',
  'itms-appss',
  'itms-services',
  'market',
  'shortcuts',
  'prefs',
  'app-prefs',
  'app-settings',
];

Map<String, dynamic> routineJson({
  String id = 'r1',
  String title = '○○앱 출석',
  Map<String, dynamic>? schedule,
  Object? openUrl = 'https://m.example.com/attend',
  bool enabled = true,
  int version = 1,
}) => {
  'id': id,
  'kind': 'reminder',
  'title': title,
  'schedule':
      schedule ?? {'freq': 'daily', 'time': '21:00', 'tz': 'Asia/Seoul'},
  'openUrl': openUrl,
  'enabled': enabled,
  'createdAt': '2026-11-01T01:00:00.000Z',
  'updatedAt': '2026-11-01T01:00:00.000Z',
  'version': version,
};

void main() {
  // AC-010 / REQ-010 (design.md D4)
  test('next occurrence vectors', () {
    final vectors = [
      (
        daily('21:00'),
        seoul(2026, 11, 29, 20, 59),
        DateTime.utc(2026, 11, 29, 12),
      ),
      (daily('21:00'), seoul(2026, 11, 29, 21), DateTime.utc(2026, 11, 30, 12)),
      (
        daily('00:00'),
        seoul(2026, 11, 29, 23, 59, 30),
        DateTime.utc(2026, 11, 29, 15),
      ),
      (daily('09:00'), seoul(2026, 12, 31, 10), DateTime.utc(2027, 1, 1, 0)),
      (
        daily('08:00'),
        DateTime.utc(2026, 11, 29, 23, 30),
        DateTime.utc(2026, 11, 30, 23),
      ),
      (
        weekly([1, 3, 5], '09:00'),
        seoul(2026, 11, 29, 10),
        DateTime.utc(2026, 11, 30, 0),
      ),
      (
        weekly([5], '18:00'),
        seoul(2026, 12, 4, 18, 0, 1),
        DateTime.utc(2026, 12, 11, 9),
      ),
      (
        weekly([5], '18:00'),
        seoul(2026, 12, 4, 17, 59),
        DateTime.utc(2026, 12, 4, 9),
      ),
      (
        weekly([1, 2, 3, 4, 5, 6, 7], '07:30'),
        seoul(2026, 12, 5, 8),
        DateTime.utc(2026, 12, 5, 22, 30),
      ),
      (
        monthly(31, '09:00'),
        seoul(2026, 11, 29, 10),
        DateTime.utc(2026, 11, 30, 0),
      ),
      (
        monthly(31, '09:00'),
        seoul(2026, 11, 30, 10),
        DateTime.utc(2026, 12, 31, 0),
      ),
      (monthly(29, '09:00'), seoul(2027, 2, 1), DateTime.utc(2027, 2, 28, 0)),
      (monthly(29, '09:00'), seoul(2028, 2, 1), DateTime.utc(2028, 2, 29, 0)),
      (
        monthly(30, '09:00'),
        seoul(2028, 2, 29, 10),
        DateTime.utc(2028, 3, 30, 0),
      ),
      (
        monthly(1, '00:00'),
        seoul(2026, 12, 31, 23, 59),
        DateTime.utc(2026, 12, 31, 15),
      ),
      (
        monthly(15, '10:00'),
        seoul(2026, 11, 15, 9, 59),
        DateTime.utc(2026, 11, 15, 1),
      ),
    ];
    expect(vectors, hasLength(16));
    for (final (i, (schedule, after, expected)) in vectors.indexed) {
      for (final form in [after, after.toLocal()]) {
        final next = nextOccurrence(schedule, after: form);
        expect(next, expected, reason: 'row ${i + 1}');
        expect(next.isUtc, isTrue, reason: 'row ${i + 1}');
      }
    }

    expect(
      nextOccurrences(
        monthly(31, '09:00'),
        after: seoul(2027, 1, 31, 10),
        count: 3,
      ),
      [
        DateTime.utc(2027, 2, 28),
        DateTime.utc(2027, 3, 31),
        DateTime.utc(2027, 4, 30),
      ],
    );
  });

  // AC-011 / REQ-011 (design.md D5)
  test('alarm plan from routines', () {
    // (a)
    final plan = alarmPlanFor(three(), now: now);
    expect(plan.map((r) => r.id), [1, 2, 3, 4]);
    expect(plan[0].routineId, 'r1');
    expect(plan[0].repeat, const AlarmRepeat.daily(21, 0));
    expect(jsonDecode(plan[0].payload), {
      'routineId': 'r1',
      'openUrl': 'https://m.example.com/attend',
    });
    expect(plan.sublist(1).map((r) => r.repeat), const [
      AlarmRepeat.weekly(1, 7, 30),
      AlarmRepeat.weekly(3, 7, 30),
      AlarmRepeat.weekly(5, 7, 30),
    ]);
    expect(jsonDecode(plan[1].payload), {'routineId': 'r2', 'openUrl': null});
    expect(plan.where((r) => r.routineId == 'r3'), isEmpty);

    // (b)
    final withLast = [
      ...three(),
      routine(
        'r4',
        '쿠폰 마감',
        monthly(31, '09:00'),
        createdAt: DateTime.utc(2026, 11, 1, 4),
      ),
    ];
    final planB = alarmPlanFor(withLast, now: now);
    expect(planB, hasLength(6));
    expect(planB.sublist(4).map((r) => r.repeat), [
      AlarmRepeat.once(DateTime.utc(2026, 11, 30)),
      AlarmRepeat.once(DateTime.utc(2026, 12, 31)),
    ]);
    expect(planB.map((r) => r.id), [1, 2, 3, 4, 5, 6]);

    // (c) ten routines on six weekdays each
    List<Routine> sixDays(int count) => [
      for (var i = 0; i < count; i++)
        routine(
          'w${i.toString().padLeft(2, '0')}',
          '반복 $i',
          weekly([
            1,
            2,
            3,
            4,
            5,
            6,
          ], '${(i + 7).toString().padLeft(2, '0')}:00'),
          createdAt: DateTime.utc(2026, 11, 1, i),
        ),
    ];
    // SPEC-SCHED-001 REQ-019: routines keep 56 of the 64 iOS slots (60 before).
    expect(alarmPlanFor(sixDays(10), now: now), hasLength(56));

    // (d) seven weekdays are one daily alarm
    final all = alarmPlanFor([
      routine('w7', '매일', weekly([1, 2, 3, 4, 5, 6, 7], '07:30')),
    ], now: now);
    expect(all.map((r) => r.repeat), const [AlarmRepeat.daily(7, 30)]);

    // (e) an older server or a hand-edited file: never more than 56, earliest first fire kept
    final eleven = sixDays(11);
    final planE = alarmPlanFor(eleven, now: now);
    expect(planE, hasLength(56));
    DateTime firstFire(AlarmRequest r) => switch (r.repeat) {
      AlarmRepeat(kind: AlarmRepeatKind.once, :final atUtc) => atUtc!,
      final repeat => nextOccurrence(
        RoutineSchedule(
          freq: RoutineFreq.weekly,
          time:
              '${repeat.hour.toString().padLeft(2, '0')}:${repeat.minute.toString().padLeft(2, '0')}',
          weekdays: [repeat.weekday!],
        ),
        after: now,
      ),
    };
    final kept = planE.map(firstFire).toList();
    final everything = [
      for (final r in eleven)
        for (final day in r.schedule.weekdays)
          nextOccurrence(weekly([day], r.schedule.time), after: now),
    ]..sort();
    final latestKept = kept.reduce((a, b) => a.isAfter(b) ? a : b);
    expect(latestKept, everything[55]);
    expect(planE.map((r) => r.id), List.generate(56, (i) => i + 1));

    // Same input, same result.
    expect(alarmPlanFor(eleven, now: now), planE);
    expect(alarmPlanFor(withLast, now: now), planB);
  });

  // AC-012 / REQ-012 (design.md D6)
  test('reminder text keeps amounts and numbers off the lock screen', () {
    const table = [
      ('○○앱 출석', '○○앱 출석 시간이에요'),
      ('쿠폰 마감 010-1234-5678', '쿠폰 마감 시간이에요'),
      ('관리비 5만원 확인', '관리비 확인 시간이에요'),
      ('₩30,000 결제일', '결제일 시간이에요'),
      ('회원번호 1234 5678 출석', '회원번호 출석 시간이에요'),
      ('밤 9시 출석', '밤 9시 출석 시간이에요'),
      ('02.555.0142', '반복 알림 시간이에요'),
      ('확인.원두', '확인.원두 시간이에요'),
      ('+82 10 1234 5678 출석', '출석 시간이에요'),
      // Sync audit 1 S2: full-width digits, comma-grouped numbers and amounts in 천/만/억.
      ('０１０-１２３４-５６７８ 출석', '출석 시간이에요'),
      ('회비 1,234,567 납부', '회비 납부 시간이에요'),
      ('쿠폰 30,000 사용', '쿠폰 사용 시간이에요'),
      ('5만 3천원 결제', '결제 시간이에요'),
    ];
    for (final (input, title) in table) {
      final text = reminderTextFor(input);
      expect(text.title, title, reason: input);
      expect(text.body, '눌러서 바로 열고, 처리는 직접 해 주세요.');
    }

    const fixed = [
      '010-1234-5678 확인',
      '02 555 0142 관리실',
      '+82 10 1234 5678',
      '관리비 5만원',
      '30,000원 결제',
      '₩12,000 충전',
      '1억 원 적금',
      '회원번호 1234 5678',
      '밤 9시 출석',
      '3일 마감 쿠폰',
      '확인.원두',
      '0212345678',
      '010.1234.5678 문자',
      '쿠폰 3천 원 할인 010-9876-5432',
      '카드 1234-5678-9012-3456',
      '₩ 5,000 출금',
      '포인트 12,500원 소멸',
      '+1 650 555 0100 미국',
      '9시 3일 2026년',
      '1544 1234 고객센터 5만 원',
    ];
    expect(fixed, hasLength(20));
    for (final input in [...fixed, for (final (i, _) in table) i]) {
      expectLockScreenSafe(reminderTextFor(input));
    }

    final plan = alarmPlanFor([
      routine(
        'p1',
        '쿠폰 3천 원 할인 010-9876-5432',
        daily('09:00'),
        openUrl: 'https://marker-7c7c.example.com/a',
      ),
    ], now: now);
    expect(plan, hasLength(1));
    expectLockScreenSafe(plan.single.text, openUrl: 'marker-7c7c');
  });

  // AC-015 / REQ-015 (design.md D6.1)
  test('schedule label vectors', () {
    final vectors = [
      (daily('21:00'), '매일 오후 9:00'),
      (daily('00:30'), '매일 오전 12:30'),
      (daily('12:00'), '매일 오후 12:00'),
      (weekly([1, 3, 5], '07:30'), '매주 월·수·금 오전 7:30'),
      (weekly([6, 7], '10:00'), '매주 토·일 오전 10:00'),
      (weekly([1, 2, 3, 4, 5, 6, 7], '07:30'), '매일 오전 7:30'),
      (monthly(25, '09:00'), '매월 25일 오전 9:00'),
      (monthly(31, '09:00'), '매월 31일 오전 9:00'),
      (monthly(1, '00:00'), '매월 1일 오전 12:00'),
    ];
    for (final (schedule, label) in vectors) {
      expect(scheduleLabel(schedule), label);
    }
  });

  // AC-015 / REQ-015 (design.md D8.4, D9.1): enabled by next alarm, paused last in creation order.
  test('routine group order', () {
    final list = [
      ...three(),
      routine(
        'r5',
        '멈춘 둘째',
        daily('06:00'),
        enabled: false,
        createdAt: DateTime.utc(2026, 10, 1),
      ),
    ];
    expect(routineGroupOrder(list, now: now).map((r) => r.id), [
      'r1',
      'r2',
      'r5',
      'r3',
    ]);
  });

  // AC-006 / REQ-006 (design.md D7)
  test('open url vectors shared with the server', () {
    expect(
      openUrlVectors,
      hasLength(34),
    ); // 33 table rows; the last row has two inputs.
    for (final (input, verdict, stored) in openUrlVectors) {
      final check = openUrlCheck(input);
      expect(check.verdict, verdict, reason: input);
      expect(check.url, stored, reason: input);
      expect(check.allowed, verdict == OpenUrlVerdict.allowed, reason: input);
    }
    expect(openUrlCheck(null).verdict, OpenUrlVerdict.none);
    for (final scheme in deniedSchemes) {
      expect(
        openUrlCheck('$scheme://x').verdict,
        OpenUrlVerdict.rejected,
        reason: scheme,
      );
    }
    expect(openUrlCheck('https://x').verdict, OpenUrlVerdict.allowed);
    // Never throws, whatever the parser thinks of the input.
    expect(() => openUrlCheck('myapp://%zz'), returnsNormally);
    for (final odd in [
      'https://[::1',
      'a://b',
      '\u0000https://x',
      r'https://x\y',
      'x' * 3000,
    ]) {
      expect(() => openUrlCheck(odd), returnsNormally, reason: odd);
      expect(openUrlCheck(odd).allowed, isFalse, reason: odd);
    }
  });

  // AC-013 / REQ-013 (design.md D3)
  test('routine json and events', () {
    final ok = Routine.tryFromJson(routineJson());
    expect(ok, isNotNull);
    expect(ok!.id, 'r1');
    expect(ok.title, '○○앱 출석');
    expect(ok.schedule.freq, RoutineFreq.daily);
    expect(ok.schedule.time, '21:00');
    expect(ok.schedule.hour, 21);
    expect(ok.openUrl, 'https://m.example.com/attend');
    expect(ok.enabled, isTrue);
    expect(ok.version, 1);
    expect(ok.createdAt, DateTime.utc(2026, 11, 1, 1));

    final yearly = routineJson(schedule: {'freq': 'yearly', 'time': '09:00'});
    final badDays = routineJson(
      id: 'r3',
      schedule: {
        'freq': 'weekly',
        'time': '09:00',
        'weekdays': ['x'],
      },
    );
    expect(Routine.tryFromJson(yearly), isNull);
    expect(Routine.tryFromJson(badDays), isNull);
    expect(Routine.tryFromJson('not a map'), isNull);
    expect(
      Routine.tryFromJson({
        ...routineJson(),
        'extra': 1,
        'nested': {'a': 1},
      })?.id,
      'r1',
    );
    expect(Routine.tryFromJson(routineJson(openUrl: null))?.openUrl, isNull);

    final list = Routine.listFromJson({
      'routines': [
        routineJson(),
        yearly,
        badDays,
        routineJson(
          id: 'r2',
          schedule: {
            'freq': 'weekly',
            'time': '07:30',
            'weekdays': [5, 1, 3],
          },
        ),
      ],
    });
    expect(list.map((r) => r.id), ['r1', 'r2']);
    expect(list[1].schedule.weekdays, [1, 3, 5]);
    expect(Routine.listFromJson({'routines': 'x'}), isEmpty);

    final updated = RoutinesRepository.parseEvent({
      'type': 'routine.updated',
      'routine': routineJson(version: 2),
    });
    expect(updated, isA<RoutineUpdated>());
    expect((updated! as RoutineUpdated).routine.version, 2);
    final deleted = RoutinesRepository.parseEvent({
      'type': 'routine.deleted',
      'routineId': 'r1',
    });
    expect(deleted, isA<RoutineDeleted>());
    expect((deleted! as RoutineDeleted).routineId, 'r1');
    expect(
      RoutinesRepository.parseEvent({
        'type': 'task.updated',
        'task': {'id': 'x'},
      }),
      isNull,
    );
    expect(
      RoutinesRepository.parseEvent({'type': 'snapshot', 'tasks': <Object>[]}),
      isNull,
    );
    expect(
      RoutinesRepository.parseEvent({
        'type': 'routine.updated',
        'routine': yearly,
      }),
      isNull,
    );
    expect(RoutinesRepository.parseEvent({'type': 'routine.deleted'}), isNull);
  });

  test('old clients ignore routine events', () {
    expect(
      CallsRepository.parseEvent({
        'type': 'routine.updated',
        'routine': routineJson(),
      }),
      isNull,
    );
    expect(
      CallsRepository.parseEvent({
        'type': 'routine.deleted',
        'routineId': 'r1',
      }),
      isNull,
    );
  });

  test('routines repository requests', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      final path = request.url.path;
      if (request.method == 'GET')
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'routines': [routineJson()],
            }),
          ),
          200,
        );
      if (request.method == 'DELETE') return http.Response('', 204);
      if (path == '/v1/routines')
        return http.Response.bytes(utf8.encode(jsonEncode(routineJson())), 201);
      return http.Response.bytes(
        utf8.encode(jsonEncode(routineJson(version: 2))),
        200,
      );
    });
    final repo = RoutinesRepository(
      ApiClient(baseUrl: 'http://server.test', token: 't', client: client),
    );

    expect((await repo.list()).single.id, 'r1');
    await repo.create(
      RoutineDraft(
        title: '○○앱 출석',
        schedule: daily('21:00'),
        openUrl: 'https://m.example.com/attend',
      ),
    );
    await repo.update('r1', const RoutinePatch(title: '출석체크'));
    await repo.update('r1', const RoutinePatch(clearOpenUrl: true));
    await repo.pause('r1');
    await repo.resume('r1');
    await repo.delete('r1');

    expect(requests.map((r) => '${r.method} ${r.url.path}'), [
      'GET /v1/routines',
      'POST /v1/routines',
      'POST /v1/routines/r1',
      'POST /v1/routines/r1',
      'POST /v1/routines/r1/pause',
      'POST /v1/routines/r1/resume',
      'DELETE /v1/routines/r1',
    ]);
    expect(jsonDecode(requests[1].body), {
      'title': '○○앱 출석',
      'schedule': {'freq': 'daily', 'time': '21:00', 'tz': 'Asia/Seoul'},
      'openUrl': 'https://m.example.com/attend',
    });
    expect(jsonDecode(requests[2].body), {'title': '출석체크'});
    expect(jsonDecode(requests[3].body), {'openUrl': null});
  });

  // AC-014 / REQ-014 (design.md D8.4)
  test('reminder kind descriptor', () {
    final catalog = TaskKindCatalog()
      ..register(const CallTaskKind())
      ..register(const ReminderTaskKind());
    expect(catalog.ids, ['call', 'reminder']);
    expect(kReminderKindId, 'reminder');
    final kind = catalog.resolve('reminder');
    expect(kind, isA<ReminderTaskKind>());
    expect(kind.isKnown, isTrue);
    final reminder = task(kind: 'reminder');
    expect(kind.statusLabel(reminder), reminder.status.label);
    expect(kind.steps(reminder), isEmpty);
    expect(kind.parseDetails(const {}), isNull);
    expect(catalog.resolve('web').isKnown, isFalse);
    expect(groupTasks([reminder], now: now).routines, isEmpty);
  });

  // Value semantics and the remaining JSON branches (added after GREEN to cover the model file).
  test('routine values compare by value and round-trip through json', () {
    final weekly = RoutineSchedule(
      freq: RoutineFreq.weekly,
      time: '07:30',
      weekdays: [5, 1, 1],
    );
    expect(
      weekly,
      RoutineSchedule(
        freq: RoutineFreq.weekly,
        time: '07:30',
        weekdays: [1, 5],
      ),
    );
    expect(
      weekly.hashCode,
      RoutineSchedule(
        freq: RoutineFreq.weekly,
        time: '07:30',
        weekdays: [1, 5],
      ).hashCode,
    );
    expect(weekly == daily('07:30'), isFalse);
    expect(weekly.toString(), contains('weekly'));
    expect(weekly.toJson(), {
      'freq': 'weekly',
      'time': '07:30',
      'weekdays': [1, 5],
      'tz': 'Asia/Seoul',
    });
    expect(monthly(31, '09:00').toJson(), {
      'freq': 'monthly',
      'time': '09:00',
      'dayOfMonth': 31,
      'tz': 'Asia/Seoul',
    });
    expect(
      RoutineSchedule(
        freq: RoutineFreq.daily,
        time: '09:00',
        weekdays: [1],
      ).weekdays,
      isEmpty,
    );

    for (final bad in [
      {'freq': 'daily', 'time': '9:00'},
      {'freq': 'daily', 'time': '09:00', 'tz': 'UTC'},
      {'freq': 'weekly', 'time': '09:00', 'weekdays': <int>[]},
      {
        'freq': 'weekly',
        'time': '09:00',
        'weekdays': [8],
      },
      {'freq': 'monthly', 'time': '09:00'},
      {'freq': 'monthly', 'time': '09:00', 'dayOfMonth': 32},
      'x',
    ]) {
      expect(RoutineSchedule.tryFromJson(bad), isNull, reason: '$bad');
    }
    expect(
      RoutineSchedule.tryFromJson(monthly(31, '09:00').toJson()),
      monthly(31, '09:00'),
    );

    final r = Routine.tryFromJson(routineJson())!;
    expect(Routine.tryFromJson(r.toJson())!.toJson(), r.toJson());
    for (final broken in [
      {...routineJson(), 'id': ''},
      {...routineJson(), 'kind': 'call'},
      {...routineJson(), 'openUrl': 3},
      {...routineJson(), 'enabled': 'yes'},
      {...routineJson(), 'version': '1'},
      {...routineJson(), 'createdAt': 'not a date'},
    ]) {
      expect(Routine.tryFromJson(broken), isNull, reason: '$broken');
    }
    final edited = r.copyWith(
      title: '출석',
      enabled: false,
      version: 2,
      updatedAt: DateTime.utc(2026, 12),
    );
    expect(
      [edited.title, edited.enabled, edited.version, edited.openUrl],
      ['출석', false, 2, r.openUrl],
    );
    expect(r.copyWith(clearOpenUrl: true).openUrl, isNull);
    expect(const RoutinePatch(openUrl: 'kakaotalk://open').toJson(), {
      'openUrl': 'kakaotalk://open',
    });
    expect(RoutinePatch(schedule: daily('09:00')).toJson(), {
      'schedule': daily('09:00').toJson(),
    });

    final plan = alarmPlanFor(three(), now: now);
    expect(plan.first.hashCode, alarmPlanFor(three(), now: now).first.hashCode);
    expect(plan.first.toString(), contains('r1'));
    expect(
      AlarmRepeat.once(DateTime.utc(2026, 12, 1)).toString(),
      contains('once'),
    );
    expect(reminderTextFor('x').toString(), contains('시간이에요'));
    expect(reminderTextFor('x').hashCode, reminderTextFor('x').hashCode);
  });
}
