// SPEC-INTG-002 AC-009: the Outlook default calendar over Graph with a MockClient (no real Microsoft).
import 'dart:convert';

import 'package:callmate/features/connections/calendar/calendar_port.dart';
import 'package:callmate/features/connections/calendar/outlook_calendar_adapter.dart';
import 'package:callmate/features/connections/microsoft_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kolbi_core/kolbi_core.dart';

import 'support/fake_connections.dart';

void main() {
  late ScriptedMicrosoftAuth auth;
  late List<http.Request> requests;
  late List<GoogleCheck> checks;

  OutlookCalendarAdapter adapter(
    Future<http.Response> Function(http.Request) answer,
  ) => OutlookCalendarAdapter.forTest(
    auth: auth,
    client: MockClient((request) {
      requests.add(request);
      return answer(request);
    }),
    onCheck: checks.add,
  );

  setUp(() {
    auth = ScriptedMicrosoftAuth();
    requests = [];
    checks = [];
  });

  http.Response json(Object body, [int status = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status);

  final from = seoulToUtc(2026, 12, 14, 0, 0);
  final to = seoulToUtc(2026, 12, 21, 0, 0);

  test('a: calendarView with Seoul offsets and the Seoul Prefer header; timed, all-day, cancelled', () async {
    final a = adapter(
      (r) async => json({
        'value': [
          {
            'subject': '팀 회의',
            'start': {
              'dateTime': '2026-12-15T14:00:00.0000000',
              'timeZone': 'Asia/Seoul',
            },
            'end': {
              'dateTime': '2026-12-15T15:00:00.0000000',
              'timeZone': 'Asia/Seoul',
            },
          },
          {
            'subject': 'UTC로 온 일정',
            'start': {
              'dateTime': '2026-12-16T01:00:00.0000000',
              'timeZone': 'UTC',
            },
            'end': {
              'dateTime': '2026-12-16T02:00:00.0000000',
              'timeZone': 'UTC',
            },
          },
          {
            'subject': '휴가',
            'isAllDay': true,
            'start': {
              'dateTime': '2026-12-17T00:00:00.0000000',
              'timeZone': 'Asia/Seoul',
            },
            'end': {
              'dateTime': '2026-12-19T00:00:00.0000000',
              'timeZone': 'Asia/Seoul',
            },
          },
          {
            'subject': '취소됨',
            'isCancelled': true,
            'start': {'dateTime': '2026-12-18T10:00:00', 'timeZone': 'UTC'},
            'end': {'dateTime': '2026-12-18T11:00:00', 'timeZone': 'UTC'},
          },
        ],
      }),
    );
    final events = await a.events(from, to);
    final r = requests.single;
    expect(r.url.path, '/v1.0/me/calendar/calendarView');
    expect(r.url.queryParameters['startDateTime'], '2026-12-14T00:00:00+09:00');
    expect(r.url.queryParameters['endDateTime'], '2026-12-21T00:00:00+09:00');
    expect(r.headers['Prefer'], 'outlook.timezone="Asia/Seoul"');
    expect(r.headers['Authorization'], 'Bearer ms-fake-token-456');
    expect(auth.silentScopes.single, [outlookCalendarScope]);
    expect(events, hasLength(3));
    expect(events[0].title, '팀 회의');
    expect(events[0].start, seoulToUtc(2026, 12, 15, 14, 0));
    expect(events[0].end, seoulToUtc(2026, 12, 15, 15, 0));
    expect(events[1].start, DateTime.utc(2026, 12, 16, 1));
    expect(events[2].allDay, isTrue);
    expect(events[2].title, '휴가');
    expect(checks, [GoogleCheck.ok]);
  });

  test(
    'a2: follows Graph nextLink pages, never another host, at most $outlookMaxPages',
    () async {
      var page = 0;
      final a = adapter((r) async {
        page++;
        return json({
          'value': [
            {
              'subject': 'p$page',
              'start': {
                'dateTime': '2026-12-15T0$page:00:00',
                'timeZone': 'UTC',
              },
              'end': {'dateTime': '2026-12-15T0$page:30:00', 'timeZone': 'UTC'},
            },
          ],
          '@odata.nextLink':
              'https://graph.microsoft.com/v1.0/me/calendar/calendarView?\$skip=${page * 200}',
        });
      });
      final events = await a.events(from, to);
      expect(requests, hasLength(outlookMaxPages));
      expect(events.map((e) => e.title), ['p1', 'p2', 'p3']);

      requests.clear();
      final b = adapter(
        (r) async =>
            json({'value': [], '@odata.nextLink': 'https://evil.example/next'}),
      );
      await b.events(from, to);
      expect(requests, hasLength(1));
    },
  );

  test('a3: a nextLink on Graph\'s host but not https is not followed (no Bearer in the clear)', () async {
    final a = adapter(
      (r) async => json({
        'value': [],
        '@odata.nextLink': 'http://graph.microsoft.com/v1.0/me/calendar/calendarView?\$skip=200',
      }),
    );
    await a.events(from, to);
    expect(requests, hasLength(1));
    expect(requests.single.url.scheme, 'https');
  });

  test(
    'b: insert posts one event to the default calendar with Seoul wall times',
    () async {
      final a = adapter((r) async => json({'id': 'e1'}, 201));
      await a.insert(
        CalendarEventDraft(
          title: '치과 예약',
          start: seoulToUtc(2026, 12, 15, 15, 0),
          end: seoulToUtc(2026, 12, 15, 16, 0),
          note: '콜비가 잡은 일정',
          place: '강남역 치과',
        ),
      );
      final r = requests.single;
      expect(r.method, 'POST');
      expect(r.url.path, '/v1.0/me/calendar/events');
      expect(r.headers['Content-Type'], startsWith('application/json'));
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      expect(body['subject'], '치과 예약');
      expect(body['body'], {'contentType': 'text', 'content': '콜비가 잡은 일정'});
      expect(body['start'], {
        'dateTime': '2026-12-15T15:00:00',
        'timeZone': 'Asia/Seoul',
      });
      expect(body['end'], {
        'dateTime': '2026-12-15T16:00:00',
        'timeZone': 'Asia/Seoul',
      });
      expect(body['location'], {'displayName': '강남역 치과'});
      expect(await a.calendars(), [outlookDefaultCalendar]);
    },
  );

  test('c: 401/403 → permission + failed; 5xx → server; offline → network, nothing recorded', () async {
    Future<CalendarFailureKind> kindOf(int status) async {
      try {
        await adapter((r) async => json({}, status)).events(from, to);
      } on CalendarFailure catch (f) {
        return f.kind;
      }
      fail('no failure');
    }

    expect(await kindOf(401), CalendarFailureKind.permission);
    expect(await kindOf(403), CalendarFailureKind.permission);
    expect(checks, [GoogleCheck.failed, GoogleCheck.failed]);
    checks.clear();
    expect(await kindOf(503), CalendarFailureKind.server);
    expect(checks, isEmpty);
    auth.offline = true;
    expect(await kindOf(200), CalendarFailureKind.network);
    auth.offline = false;
    auth.token = null;
    requests.clear();
    expect(await kindOf(200), CalendarFailureKind.permission);
    expect(requests, isEmpty);
  });
}
