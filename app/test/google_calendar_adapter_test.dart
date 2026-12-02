// SPEC-INTG-001 AC-014 (adapter rows), AC-015: Google Calendar over a MockClient; no real Google, no token kept.
import 'dart:async';
import 'dart:convert';

import 'package:callmate/features/connections/calendar/calendar_port.dart';
import 'package:callmate/features/connections/calendar/google_calendar_adapter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kolbi_core/kolbi_core.dart';

import 'support/fake_connections.dart';

void main() {
  late ScriptedGoogleAuth auth;
  late List<http.Request> requests;
  late List<GoogleCheck> checks;

  GoogleCalendarAdapter adapter(
    Future<http.Response> Function(http.Request) answer,
  ) => GoogleCalendarAdapter(
    auth: auth,
    client: MockClient((request) {
      requests.add(request);
      return answer(request);
    }),
    onCheck: checks.add,
  );

  setUp(() {
    auth = ScriptedGoogleAuth();
    requests = [];
    checks = [];
  });

  final draft = CalendarEventDraft(
    title: '강남 미용실 커트',
    start: seoulToUtc(2026, 12, 5, 14, 0),
    end: seoulToUtc(2026, 12, 5, 15, 0),
    note: '요약\n\n$calendarDraftNote',
    taskId: 't1',
  );

  test('calendar.events.owned cannot list calendars: only the primary one, no request', () async {
    final a = adapter((_) async => http.Response('{}', 200));
    final list = await a.calendars();
    expect(list.single.id, 'primary');
    expect(list.single.name, '구글 캘린더 · 기본');
    expect(requests, isEmpty);
  });

  test('reads with the documented parameters and a Bearer header; all-day dates read as Seoul days', () async {
    final a = adapter(
      (_) async => http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'items': [
              {
                'summary': '팀 회의',
                'start': {'dateTime': '2026-12-05T13:30:00+09:00'},
                'end': {'dateTime': '2026-12-05T14:30:00+09:00'},
              },
              {
                'summary': '휴가',
                'start': {'date': '2026-12-05'},
                'end': {'date': '2026-12-06'},
              },
            ],
          }),
        ),
        200,
      ),
    );
    final events = await a.events(
      seoulToUtc(2026, 12, 2, 10, 0),
      seoulToUtc(2026, 12, 16, 10, 0),
    );
    final request = requests.single;
    expect(request.method, 'GET');
    expect(request.url.path, '/calendar/v3/calendars/primary/events');
    expect(request.url.queryParameters, {
      'timeMin': '2026-12-02T01:00:00Z',
      'timeMax': '2026-12-16T01:00:00Z',
      'singleEvents': 'true',
      'orderBy': 'startTime',
      'maxResults': '250',
    });
    expect(request.headers['Authorization'], 'Bearer fake-token-123');
    expect(events[0].title, '팀 회의');
    expect(events[0].start, seoulToUtc(2026, 12, 5, 13, 30));
    expect(events[1].allDay, isTrue);
    expect(events[1].start, seoulToUtc(2026, 12, 5, 0, 0));
    expect(events[1].end, seoulToUtc(2026, 12, 6, 0, 0));
    expect(checks, [GoogleCheck.ok]);
  });

  test('insert posts summary, description and Seoul times to the primary calendar; a token per use', () async {
    final a = adapter((_) async => http.Response('{"id":"e1"}', 200));
    await a.insert(draft);
    await a.insert(draft);
    expect(auth.silentCalls, 2);
    final body = jsonDecode(requests.first.body) as Map<String, dynamic>;
    expect(requests.first.method, 'POST');
    expect(requests.first.url.path, '/calendar/v3/calendars/primary/events');
    expect(body, {
      'summary': '강남 미용실 커트',
      'description': '요약\n\n$calendarDraftNote',
      'start': {'dateTime': '2026-12-05T14:00:00+09:00'},
      'end': {'dateTime': '2026-12-05T15:00:00+09:00'},
    });
    expect(body.toString(), isNot(contains('fake-token-123')));
  });

  for (final (status, kind, check) in [
    (401, CalendarFailureKind.permission, GoogleCheck.failed),
    (403, CalendarFailureKind.permission, GoogleCheck.failed),
    (500, CalendarFailureKind.server, null),
    (503, CalendarFailureKind.server, null),
  ]) {
    test('$status → $kind, lastCheck ${check ?? 'unchanged'}', () async {
      final a = adapter((_) async => http.Response('{}', status));
      await expectLater(
        a.insert(draft),
        throwsA(isA<CalendarFailure>().having((f) => f.kind, 'kind', kind)),
      );
      expect(checks, [?check]);
    });
  }

  test(
    'a network exception is a network failure and records nothing',
    () async {
      final a = adapter((_) async => throw http.ClientException('offline'));
      await expectLater(
        a.insert(draft),
        throwsA(
          isA<CalendarFailure>().having(
            (f) => f.kind,
            'kind',
            CalendarFailureKind.network,
          ),
        ),
      );
      expect(checks, isEmpty);
    },
  );

  testWidgets(
    'no answer in 10 seconds is a network failure and records nothing',
    (tester) async {
      final a = adapter((_) => Completer<http.Response>().future);
      Object? error;
      unawaited(
        a.insert(draft).then<void>((_) {}, onError: (Object e) => error = e),
      );
      await tester.pump(const Duration(seconds: 9));
      expect(error, isNull);
      await tester.pump(const Duration(seconds: 2));
      expect(
        error,
        isA<CalendarFailure>().having(
          (f) => f.kind,
          'kind',
          CalendarFailureKind.network,
        ),
      );
      expect(checks, isEmpty);
    },
  );

  test('silent token null while Google answers: permission failure, lastCheck failed', () async {
    auth.token = null;
    final a = adapter((_) async => http.Response('{}', 401));
    await expectLater(
      a.insert(draft),
      throwsA(
        isA<CalendarFailure>().having(
          (f) => f.kind,
          'kind',
          CalendarFailureKind.permission,
        ),
      ),
    );
    expect(checks, [GoogleCheck.failed]);
    expect(requests.single.headers.containsKey('Authorization'), isFalse);
  });

  test(
    'silent token null while offline: network failure, nothing recorded',
    () async {
      auth.token = null;
      final a = adapter((_) async => throw http.ClientException('offline'));
      await expectLater(
        a.insert(draft),
        throwsA(
          isA<CalendarFailure>().having(
            (f) => f.kind,
            'kind',
            CalendarFailureKind.network,
          ),
        ),
      );
      expect(checks, isEmpty);
    },
  );

  test('the sign-in could not reach Google: network failure, nothing recorded, no request', () async {
    auth.offline = true;
    final a = adapter((_) async => http.Response('{}', 200));
    await expectLater(
      a.insert(draft),
      throwsA(
        isA<CalendarFailure>().having(
          (f) => f.kind,
          'kind',
          CalendarFailureKind.network,
        ),
      ),
    );
    expect(checks, isEmpty);
    expect(requests, isEmpty);
  });

  test('check() records ok, and stays quiet when offline', () async {
    await adapter((_) async => http.Response('{"items":[]}', 200)).check();
    expect(checks, [GoogleCheck.ok]);
    checks.clear();
    await adapter((_) async => throw http.ClientException('offline')).check();
    expect(checks, isEmpty);
  });

  test('parseGoogleEvent skips items without times', () {
    expect(parseGoogleEvent({'summary': 'x'}), isNull);
    expect(
      parseGoogleEvent({
        'start': {'dateTime': 'bad'},
        'end': {'dateTime': 'bad'},
      }),
      isNull,
    );
  });
}
