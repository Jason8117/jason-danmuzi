// SPEC-INTG-001 AC-016 (add with preview), AC-017 (overlap lines), AC-006 (last use), AC-024 (review mode adds
// to memory only), AC-025 (the time comes from outcome.appointment, not the summary).
import 'package:callmate/features/connections/calendar/calendar_port.dart';
import 'package:callmate/features/connections/calendar/fake_calendar.dart';
import 'package:callmate/features/connections/calendar/outlook_calendar_adapter.dart';
import 'package:callmate/shell/connections.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_connections.dart';
import 'support/shell_support.dart';

Map<String, dynamic> appointmentOutcome({
  String summary = '12월 9일 오후 4시로 바꿨어요',
}) => {
  ...successOutcome(summary),
  'appointment': {
    'title': '강남 미용실 커트',
    'startsAt': '2026-12-05T14:00:00+09:00',
  },
};

CallTask finished({String id = 'done-1', Map<String, dynamic>? outcome}) =>
    shellTask(
      id,
      '강남 미용실',
      status: 'completed',
      outcome: outcome ?? appointmentOutcome(),
    );

CalendarEventView ev(int h1, int m1, int h2, int m2, String title) =>
    CalendarEventView(
      start: seoulToUtc(2026, 12, 5, h1, m1),
      end: seoulToUtc(2026, 12, 5, h2, m2),
      title: title,
    );

final addButton = find.byKey(const Key('follow-up-calendar-add'));
final add = find.byKey(const Key('calendar-add'));

Future<SharedPreferences> openTask(
  WidgetTester tester, {
  CallTask? task,
  ScriptedCalendar? device,
  ScriptedCalendar? google,
  Map<String, Object> prefs = const {
    'connections.deviceCalendar.enabled': true,
  },
}) async {
  final t = task ?? finished();
  await pumpShell(
    tester,
    tasks: [t],
    prefs: {'requesterName': '김민수', 'trustNoticeAcknowledged': true, ...prefs},
    overrides: connectionFakes(
      device: device ?? ScriptedCalendar(status: PermissionView.granted),
      google: google,
    ),
  );
  await pushLocation(tester, '/calls/${t.id}');
  return SharedPreferences.getInstance();
}

void main() {
  setUpAll(() => initializeDateFormatting('ko'));

  // SPEC-INTG-002 AC-010 c / AC-010 a: the Outlook default calendar is a target; an event in both the device and
  // Outlook calendars shows one overlap line.
  testWidgets(
    'AC-010 c: "Outlook 기본 캘린더" is offered and [추가] writes there only',
    (tester) async {
      final t = finished();
      final device = ScriptedCalendar(
        status: PermissionView.granted,
        items: [ev(13, 30, 14, 30, '팀 회의')],
      );
      final outlook = ScriptedCalendar(
        items: [ev(13, 30, 14, 30, '팀 회의')],
        calendarList: const [outlookDefaultCalendar],
      );
      await pumpShell(
        tester,
        tasks: [t],
        prefs: {
          'requesterName': '김민수',
          'trustNoticeAcknowledged': true,
          'connections.deviceCalendar.enabled': true,
          'connections.outlookCalendar.linked': true,
          'connections.outlookCalendar.lastCheck': 'ok',
        },
        overrides: [
          ...connectionFakes(device: device),
          microsoftAuthProvider.overrideWithValue(ScriptedMicrosoftAuth()),
          outlookCalendarPortProvider.overrideWithValue(outlook),
        ],
      );
      await pushLocation(tester, '/calls/${t.id}');
      await tapAndSettle(tester, addButton);
      final target = find.byKey(
        const Key('calendar-add-target-outlook:default'),
      );
      expect(target, findsOneWidget);
      expect(
        find.descendant(of: target, matching: find.text('Outlook 기본 캘린더')),
        findsOneWidget,
      );
      expect(find.text("그 시간에 '팀 회의' 일정이 있어요"), findsOneWidget);
      await tapAndSettle(tester, target);
      await tapAndSettle(tester, add);
      expect(outlook.inserted, hasLength(1));
      expect(outlook.inserted.single.calendarId, 'default');
      expect(device.inserted, isEmpty);
    },
  );

  testWidgets(
    'AC-016/025: preview first, add only on [추가], the time from the appointment',
    (tester) async {
      final device = ScriptedCalendar(status: PermissionView.granted);
      final prefs = await openTask(tester, device: device);
      expect(addButton, findsOneWidget);
      expect(find.text('캘린더 파일 보내기'), findsOneWidget);
      await tapAndSettle(tester, addButton);
      expect(find.byKey(const Key('calendar-add-sheet')), findsOneWidget);
      expect(find.text('강남 미용실 커트'), findsWidgets);
      expect(find.text('12월 5일 (토) 오후 2:00 ~ 오후 3:00'), findsOneWidget);
      expect(find.text('AI 비서가 통화에서 확인한 내용으로 만든 일정이에요'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('calendar-add-sheet')),
          matching: find.textContaining('12월 9일'),
        ),
        findsNothing,
      );
      expect(device.inserted, isEmpty);
      await tapAndSettle(tester, add);
      expect(device.inserted, hasLength(1));
      expect(device.inserted.single.calendarId, 'personal');
      expect(find.text('개인에 넣었어요'), findsOneWidget);
      expect(prefs.getStringList('connections.calendar.addedTaskIds'), [
        'done-1',
      ]);
      expect(
        prefs.getString('connections.deviceCalendar.lastUsedAt'),
        shellNow.toIso8601String(),
      );
    },
  );

  testWidgets(
    'AC-016: the same task again says so and asks; [그래도 넣기] adds once more',
    (tester) async {
      final device = ScriptedCalendar(status: PermissionView.granted);
      await openTask(
        tester,
        device: device,
        prefs: const {
          'connections.deviceCalendar.enabled': true,
          'connections.calendar.addedTaskIds': ['done-1'],
        },
      );
      await tapAndSettle(tester, addButton);
      expect(find.text('이미 넣은 일정이에요'), findsOneWidget);
      expect(add, findsNothing);
      await tapAndSettle(tester, find.byKey(const Key('calendar-add-again')));
      expect(device.inserted, hasLength(1));
    },
  );

  testWidgets(
    'AC-016/006: a failure says why, offers the .ics file, and leaves last use alone',
    (tester) async {
      final device = ScriptedCalendar(status: PermissionView.granted)
        ..failWith = const CalendarFailure(CalendarFailureKind.server);
      final prefs = await openTask(tester, device: device);
      await tapAndSettle(tester, addButton);
      await tapAndSettle(tester, add);
      expect(find.text('캘린더에 넣지 못했어요'), findsOneWidget);
      expect(find.byKey(const Key('calendar-add-ics')), findsOneWidget);
      expect(
        prefs.containsKey('connections.deviceCalendar.lastUsedAt'),
        isFalse,
      );
      expect(prefs.containsKey('connections.calendar.addedTaskIds'), isFalse);
    },
  );

  testWidgets(
    'AC-016: no connected calendar or no appointment → no [캘린더에 추가]',
    (tester) async {
      await openTask(tester, prefs: const {});
      expect(addButton, findsNothing);
      await openTask(
        tester,
        task: finished(id: 'plain', outcome: successOutcome()),
      );
      expect(addButton, findsNothing);
    },
  );

  testWidgets(
    'AC-017: overlapping events only (touching is not), deduplicated across device and Google',
    (tester) async {
      final device = ScriptedCalendar(
        status: PermissionView.granted,
        items: [
          ev(13, 30, 14, 30, '팀 회의'),
          ev(12, 0, 13, 0, '점심'),
          CalendarEventView.allDay(year: 2026, month: 12, day: 5, title: '휴가'),
          ev(15, 0, 16, 0, '저녁'),
        ],
      );
      final google = ScriptedCalendar(
        items: [
          ev(13, 30, 14, 30, ' 팀 회의 '),
          CalendarEventView.allDay(year: 2026, month: 12, day: 5, title: '휴가'),
        ],
      );
      await openTask(
        tester,
        device: device,
        google: google,
        prefs: const {
          'connections.deviceCalendar.enabled': true,
          'connections.google.linked': true,
        },
      );
      await tapAndSettle(tester, addButton);
      expect(find.text("그 시간에 '팀 회의' 일정이 있어요"), findsOneWidget);
      expect(find.text("그 시간에 '휴가' 일정이 있어요"), findsOneWidget);
      expect(find.textContaining("'점심'"), findsNothing);
      expect(find.textContaining("'저녁'"), findsNothing);
    },
  );

  testWidgets(
    'AC-009: the calendar chosen on the connections screen is where [추가] puts it',
    (tester) async {
      final device = ScriptedCalendar(
        status: PermissionView.granted,
        calendarList: const [
          WritableCalendar(id: 'personal', name: '개인', isDefault: true),
          WritableCalendar(id: 'work', name: '회사'),
        ],
      );
      await openTask(
        tester,
        device: device,
        prefs: const {
          'connections.deviceCalendar.enabled': true,
          'connections.calendar.target': 'device:work',
        },
      );
      await tapAndSettle(tester, addButton);
      await tapAndSettle(tester, add);
      expect(device.inserted.single.calendarId, 'work');
      expect(find.text('회사에 넣었어요'), findsOneWidget);
    },
  );

  testWidgets(
    'audit 1 M1: the overlap lines read only the chosen calendars; none chosen says so',
    (tester) async {
      final device = ScriptedCalendar(status: PermissionView.granted);
      await openTask(
        tester,
        device: device,
        prefs: const {
          'connections.deviceCalendar.enabled': true,
          'connections.deviceCalendar.readIds': ['personal'],
        },
      );
      await tapAndSettle(tester, addButton);
      expect(device.readIds, [
        ['personal'],
      ]);

      final none = ScriptedCalendar(status: PermissionView.granted);
      await openTask(
        tester,
        device: none,
        prefs: const {
          'connections.deviceCalendar.enabled': true,
          'connections.deviceCalendar.readIds': <String>[],
        },
      );
      await tapAndSettle(tester, addButton);
      expect(none.reads, 0);
      expect(find.text('읽을 캘린더를 고르지 않아 겹치는 일정은 보지 않았어요'), findsOneWidget);
      await tapAndSettle(tester, add);
      expect(none.inserted, hasLength(1));
    },
  );

  testWidgets(
    'audit 2 R1: the list cannot be read and nothing is stored: the preview says so',
    (tester) async {
      final device = ScriptedCalendar(status: PermissionView.granted)
        ..readableFailWith = const CalendarFailure(CalendarFailureKind.server);
      await openTask(tester, device: device);
      await tapAndSettle(tester, addButton);
      expect(find.text('캘린더 목록을 읽지 못해 겹치는 일정은 보지 않았어요'), findsOneWidget);
      expect(find.text('읽을 캘린더를 고르지 않아 겹치는 일정은 보지 않았어요'), findsNothing);
    },
  );

  testWidgets('AC-017: at most three overlap lines', (tester) async {
    await openTask(
      tester,
      device: ScriptedCalendar(
        status: PermissionView.granted,
        items: [for (var i = 0; i < 5; i++) ev(14, i, 14, 30 + i, '회의 $i')],
      ),
    );
    await tapAndSettle(tester, addButton);
    expect(find.textContaining('일정이 있어요'), findsNWidgets(3));
  });

  testWidgets(
    'AC-024: in the review mode [추가] goes to the memory calendar only',
    (tester) async {
      await pumpShell(
        tester,
        tasks: [finished()],
        prefs: const {
          'requesterName': '김민수',
          'trustNoticeAcknowledged': true,
          'connections.deviceCalendar.enabled': true,
        },
        overrides: [fakeConnectionsEnabledProvider.overrideWithValue(true)],
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
      );
      final memory =
          container.read(deviceCalendarPortProvider) as FakeDeviceCalendar;
      await memory.request();
      container.invalidate(connectedCalendarsProvider);
      await pushLocation(tester, '/calls/done-1');
      await tapAndSettle(tester, addButton);
      await tapAndSettle(tester, add);
      expect(memory.added, hasLength(1));
      expect(find.text('검토용 캘린더에 넣었어요'), findsOneWidget);
    },
  );
}
