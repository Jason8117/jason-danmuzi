// SPEC-ROUTINE-001: the tasks tab routine group, the routine sheet (H06), the routine detail (T07), the
// assistant's reminder branch, reconcile, permission, taps and devices without notifications.
// Only fakes: no real OS notification is scheduled and nothing is opened (epic D-6).
import 'dart:async';
import 'dart:convert';

import 'package:callmate/app.dart';
import 'package:callmate/core/clock.dart';
import 'package:callmate/core/config/app_settings.dart';
import 'package:callmate/features/calls/data/calls_repository.dart';
import 'package:callmate/features/routines/routine_sheet.dart';
import 'package:callmate/shell/kind_registration.dart';
import 'package:callmate/shell/routine_feed.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_notification_scheduler.dart';
import 'support/fake_routines_repository.dart';
import 'support/fake_url_opener.dart';
import 'support/shell_support.dart';

class Harness {
  Harness(this.calls, this.routines, this.scheduler, this.opener, this.prefs);
  final CountingCallsRepository calls;
  final FakeRoutinesRepository routines;
  final FakeNotificationScheduler scheduler;
  final FakeUrlOpener opener;
  final SharedPreferences prefs;
}

/// The time the fake picker answers (the OS picker cannot be driven reliably in a widget test).
TimeOfDay? pickedTime;

/// The whole app with the routine fakes; like `pumpShell`, which this SPEC does not change.
Future<Harness> pumpRoutines(
  WidgetTester tester, {
  List<CallTask> tasks = const [],
  List<Routine>? routines,
  Map<String, Object> prefs = const {
    'requesterName': '김민수',
    'trustNoticeAcknowledged': true,
  },
  Size size = const Size(800, 2400),
  double textScale = 1,
  void Function(Harness harness)? setup,
  bool settleAfter = true,
}) async {
  await tester.pumpWidget(const SizedBox());
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  SharedPreferences.setMockInitialValues(prefs);
  final preferences = await SharedPreferences.getInstance();
  final harness = Harness(
    CountingCallsRepository(tasks),
    FakeRoutinesRepository(routines ?? threeRoutines()),
    FakeNotificationScheduler(),
    FakeUrlOpener(),
    preferences,
  );
  setup?.call(harness);
  pickedTime = null;
  await tester.pumpWidget(
    ProviderScope(
      retry: (retryCount, error) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        callsRepositoryProvider.overrideWithValue(harness.calls),
        routinesRepositoryProvider.overrideWithValue(harness.routines),
        notificationSchedulerProvider.overrideWithValue(harness.scheduler),
        urlOpenerProvider.overrideWithValue(harness.opener),
        clockProvider.overrideWithValue(() => routinesNow),
        routineTimePickerProvider.overrideWithValue(
          (context, initial) async => pickedTime,
        ),
      ],
      child: const CallMateApp(),
    ),
  );
  if (settleAfter) await settle(tester);
  return harness;
}

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(CallMateApp)));

Finder inTasks(Finder finder) =>
    find.descendant(of: find.byKey(tasksScreen), matching: finder);

Future<void> openTasksTab(WidgetTester tester) =>
    tapAndSettle(tester, find.byKey(tabTasks));

Finder card(String id) => find.byKey(Key('routine-card-$id'));
const createButton = Key('routine-create');
const sheet = Key('routine-sheet');
const titleField = Key('routine-title');
const urlField = Key('routine-open-url');
const notice = Key('routine-notice');
const saveButton = Key('routine-save');
const detail = Key('routine-detail');
const detailSwitch = Key('routine-detail-switch');
const permissionOff = Key('routine-permission-off');
const unsupportedLine = Key('routine-unsupported');
const consent = Key('notification-consent');
const consentContinue = Key('notification-consent-continue');

const emptySentence = '반복할 일을 만들면 여기에 모여요';
const permissionOffText = '알림이 꺼져 있어 알려 드릴 수 없어요. 설정에서 콜비 알림을 켜 주세요.';
const unsupportedText = '이 기기에서는 알림을 받을 수 없어요. 휴대폰 앱에서 받을 수 있어요.';
const consentText =
    '정한 시각에 알려 드리려면 알림 허용이 필요해요. 알림에는 제목만 보이고 금액이나 번호는 보이지 않아요.';

String currentPath(WidgetTester tester) => appRouter(tester).state.uri.path;

String payloadFor(String routineId, [String? openUrl]) =>
    jsonEncode({'routineId': routineId, 'openUrl': openUrl});

double top(WidgetTester tester, Finder finder) => tester.getTopLeft(finder).dy;

/// "섞음" without the in-call approval, whose snack bar would queue ahead of the routine toasts.
List<CallTask> quietTasks() =>
    mixedTasks().where((t) => t.pendingApproval == null).toList();

/// Opens the sheet from the tasks tab with an empty list.
Future<Harness> openEmptySheet(
  WidgetTester tester, {
  void Function(Harness)? setup,
}) async {
  final harness = await pumpRoutines(
    tester,
    tasks: quietTasks(),
    routines: const [],
    setup: setup,
  );
  await openTasksTab(tester);
  await tapAndSettle(tester, find.byKey(createButton));
  return harness;
}

Future<void> fillDaily(
  WidgetTester tester, {
  String title = '○○앱 출석',
  String url = '',
}) async {
  await tester.enterText(find.byKey(titleField), title);
  pickedTime = const TimeOfDay(hour: 21, minute: 0);
  await tapAndSettle(tester, find.byKey(const Key('routine-time')));
  if (url.isNotEmpty) await tester.enterText(find.byKey(urlField), url);
  await tester.pump();
}

void main() {
  setUpAll(() => initializeDateFormatting('ko'));

  // AC-015 / REQ-015
  testWidgets('the tasks tab lists routines', (tester) async {
    // (1)
    await pumpRoutines(tester, tasks: mixedTasks());
    await openTasksTab(tester);
    final group = find.byKey(const Key('tasks-group-routines'));
    for (final id in ['r1', 'r2', 'r3']) {
      expect(inTasks(card(id)), findsOneWidget, reason: id);
      expect(top(tester, group), lessThan(top(tester, card(id))));
    }
    expect(top(tester, card('r1')), lessThan(top(tester, card('r2'))));
    expect(top(tester, card('r2')), lessThan(top(tester, card('r3'))));
    for (final (id, texts) in [
      ('r1', ['○○앱 출석', '매일 오후 9:00', '켜짐']),
      ('r2', ['운동', '매주 월·수·금 오전 7:30', '켜짐']),
      ('r3', ['관리비 확인', '매월 25일 오전 9:00', '일시정지']),
    ]) {
      for (final text in texts) {
        expect(
          find.descendant(of: card(id), matching: find.text(text)),
          findsOneWidget,
          reason: '$id $text',
        );
      }
    }
    expect(
      inTasks(find.widgetWithText(OutlinedButton, '반복 알림 만들기')),
      findsOneWidget,
    );
    expect(inTasks(find.text(emptySentence)), findsNothing);
    expect(
      tester.getSemantics(card('r1')).label,
      contains('○○앱 출석 알림, 매일 오후 9:00, 켜짐'),
    );
    // Approval and ongoing groups are unchanged, above the routines.
    expect(
      top(tester, find.byKey(const Key('tasks-group-ongoing'))),
      lessThan(top(tester, group)),
    );

    // (2) empty list
    await pumpRoutines(tester, tasks: mixedTasks(), routines: const []);
    await openTasksTab(tester);
    expect(inTasks(find.text(emptySentence)), findsOneWidget);
    expect(inTasks(find.byKey(createButton)), findsOneWidget);

    // (3) older server, (4) 502, (5) still loading
    for (final setup in <void Function(Harness)>[
      (h) => h.routines.listError = httpError(404),
      (h) => h.routines.listError = httpError(502),
      (h) => h.routines.listHold = Completer<void>(),
    ]) {
      final harness = await pumpRoutines(
        tester,
        tasks: mixedTasks(),
        setup: setup,
      );
      await openTasksTab(tester);
      expect(inTasks(find.text(emptySentence)), findsOneWidget);
      expect(inTasks(find.byKey(createButton)), findsNothing);
      expect(
        inTasks(find.byKey(const Key('tasks-group-approvals'))),
        findsOneWidget,
      );
      expect(
        inTasks(find.byKey(const Key('tasks-group-ongoing'))),
        findsOneWidget,
      );
      harness.routines.listHold?.complete();
      await settle(tester);
    }

    // (6) no tasks but routines: the group view, not the empty state
    await pumpRoutines(tester);
    await openTasksTab(tester);
    expect(inTasks(find.text('아직 맡긴 일이 없어요')), findsNothing);
    expect(inTasks(card('r1')), findsOneWidget);
    expect(inTasks(card('r3')), findsOneWidget);

    // (7) nothing at all: the empty state as before
    await pumpRoutines(tester, routines: const []);
    await openTasksTab(tester);
    expect(inTasks(find.text('아직 맡긴 일이 없어요')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // AC-016 / REQ-016
  testWidgets('routine sheet saves a reminder', (tester) async {
    // (1)
    var harness = await openEmptySheet(tester);
    expect(find.byKey(sheet), findsOneWidget);
    final order = [
      find.byKey(titleField),
      find.byKey(const Key('routine-freq-daily')),
      find.byKey(const Key('routine-time')),
      find.byKey(urlField),
      find.byKey(notice),
      find.byKey(saveButton),
    ];
    for (var i = 0; i + 1 < order.length; i++) {
      expect(
        top(tester, order[i]),
        lessThan(top(tester, order[i + 1])),
        reason: '$i',
      );
    }
    for (final freq in ['daily', 'weekly', 'monthly']) {
      expect(find.byKey(Key('routine-freq-$freq')), findsOneWidget);
    }
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const Key('routine-freq-daily')))
          .selected,
      isTrue,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('routine-time')),
        matching: find.text('오전 9:00'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(notice),
        matching: find.text('알림을 드리고, 처리는 직접 해 주세요. 누르면 콜비의 반복 화면이 열려요.'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(sheet),
        matching: find.byType(FilledButton),
      ),
      findsOneWidget,
    );

    // (2)
    await fillDaily(tester, url: 'https://m.example.com/attend');
    expect(
      find.descendant(
        of: find.byKey(const Key('routine-time')),
        matching: find.text('오후 9:00'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(notice),
        matching: find.text('알림을 드리고, 처리는 직접 해 주세요. 누르면 정한 곳을 바로 열어요.'),
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(saveButton));
    expect(harness.routines.created, hasLength(1));
    final draft = harness.routines.created.single;
    expect(draft.title, '○○앱 출석');
    expect(
      draft.schedule,
      RoutineSchedule(freq: RoutineFreq.daily, time: '21:00'),
    );
    expect(draft.openUrl, 'https://m.example.com/attend');
    expect(find.byKey(sheet), findsNothing);
    expect(find.text('업무의 반복에 넣었어요'), findsOneWidget);
    expect(inTasks(card('n1')), findsOneWidget);

    // (3) weekly without a day
    harness = await openEmptySheet(tester);
    await tester.enterText(find.byKey(titleField), '운동');
    await tapAndSettle(tester, find.byKey(const Key('routine-freq-weekly')));
    expect(find.byKey(const Key('routine-day-1')), findsOneWidget);
    await tapAndSettle(tester, find.byKey(saveButton));
    expect(find.text('요일을 하나 이상 골라 주세요'), findsOneWidget);
    expect(harness.routines.count('create'), 0);

    // (4) monthly 31st
    await tapAndSettle(tester, find.byKey(const Key('routine-freq-monthly')));
    expect(find.text('짧은 달은 마지막 날에 알려 드려요'), findsNothing);
    await tapAndSettle(tester, find.byKey(const Key('routine-day-of-month')));
    await tapAndSettle(tester, find.text('31일').last);
    expect(find.text('짧은 달은 마지막 날에 알려 드려요'), findsOneWidget);

    // (5) addresses that may not be opened
    harness = await openEmptySheet(tester);
    for (final url in ['javascript:alert(1)', 'telprompt:112']) {
      await fillDaily(tester, url: url);
      await tapAndSettle(tester, find.byKey(saveButton));
      expect(find.text('이 주소는 열 수 없어요'), findsOneWidget, reason: url);
      expect(harness.routines.count('create'), 0, reason: url);
    }

    // (5a) blanks are no address
    await tester.enterText(find.byKey(urlField), '   ');
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(notice),
        matching: find.text('알림을 드리고, 처리는 직접 해 주세요. 누르면 콜비의 반복 화면이 열려요.'),
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(saveButton));
    expect(harness.routines.created.single.openUrl, isNull);

    // (6) saving: the button is disabled
    harness = await openEmptySheet(
      tester,
      setup: (h) => h.routines.createHold = Completer<void>(),
    );
    await fillDaily(tester);
    await tester.tap(find.byKey(saveButton));
    await tester.pump();
    expect(
      tester.widget<FilledButton>(find.byKey(saveButton)).onPressed,
      isNull,
    );
    harness.routines.createHold!.complete();
    await settle(tester);

    // (7) 409, (8) 502: the sheet stays
    for (final (error, text) in [
      (httpError(409, 'routine_limit'), '반복 알림은 10개까지 만들 수 있어요'),
      (httpError(502), '저장하지 못했어요. 잠시 뒤 다시 시도해 주세요'),
    ]) {
      await openEmptySheet(
        tester,
        setup: (h) => h.routines.createError = error,
      );
      await fillDaily(tester);
      await tapAndSettle(tester, find.byKey(saveButton));
      expect(find.text(text), findsOneWidget);
      expect(find.byKey(sheet), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  // AC-017 / REQ-017
  testWidgets('the assistant opens the routine sheet for reminder requests', (
    tester,
  ) async {
    const field = Key('home-intake-field');
    const send = Key('home-intake-send');
    for (final profile in [false, true]) {
      final harness = await pumpRoutines(
        tester,
        prefs: {
          'trustNoticeAcknowledged': true,
          if (profile) 'requesterName': '김민수',
        },
      );
      await pushLocation(tester, '/assistant?mode=text');
      await tester.enterText(find.byKey(field), '○○앱 출석체크 매일 밤 9시에 알려 줘');
      await tester.pump();
      await tapAndSettle(tester, find.byKey(send));
      expect(find.byKey(sheet), findsOneWidget, reason: 'profile $profile');
      expect(currentPath(tester), '/assistant');
      expect(
        tester.widget<TextField>(find.byKey(titleField)).controller!.text,
        '○○앱 출석체크',
      );
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const Key('routine-freq-daily')))
            .selected,
        isTrue,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('routine-time')),
          matching: find.text('오후 9:00'),
        ),
        findsOneWidget,
      );
      expect(harness.calls.intakeCalls, isEmpty);

      // Closing the sheet leaves the sentence in the assistant.
      await tester.tapAt(const Offset(10, 10));
      await settle(tester);
      expect(find.byKey(sheet), findsNothing);
      expect(
        tester.widget<TextField>(find.byKey(field)).controller!.text,
        '○○앱 출석체크 매일 밤 9시에 알려 줘',
      );
    }

    // A call request keeps today's flow: with a profile it goes to intake.
    final harness = await pumpRoutines(tester);
    await pushLocation(tester, '/assistant?mode=text');
    await tester.enterText(find.byKey(field), '매달 25일에 관리사무소에 전화해서 관리비 물어봐 줘');
    await tester.pump();
    await tapAndSettle(tester, find.byKey(send));
    expect(find.byKey(sheet), findsNothing);
    expect(harness.calls.intakeCalls, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  // AC-018 / REQ-018
  testWidgets('routine detail pauses, edits and deletes', (tester) async {
    final harness = await pumpRoutines(tester, tasks: quietTasks());
    await openTasksTab(tester);

    // (1)
    await tapAndSettle(tester, card('r1'));
    expect(currentPath(tester), '/routines/r1');
    expect(find.byKey(detail), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(detail),
        matching: find.text('매일 오후 9:00'),
      ),
      findsOneWidget,
    );
    expect(tester.widget<Switch>(find.byKey(detailSwitch)).value, isTrue);
    expect(
      tester.getSemantics(find.byKey(detailSwitch)).label,
      contains('○○앱 출석 알림, 켜짐'),
    );
    expect(find.text('다음 알림 오늘 오후 9:00'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('routine-detail-open')),
        matching: find.text('m.example.com'),
      ),
      findsOneWidget,
    );
    final buttons = [
      'routine-change-time',
      'routine-change-repeat',
      'routine-change-open',
      'routine-delete',
    ];
    for (var i = 0; i + 1 < buttons.length; i++) {
      expect(
        top(tester, find.byKey(Key(buttons[i]))),
        lessThan(top(tester, find.byKey(Key(buttons[i + 1])))),
      );
    }
    await goBack(tester);
    expect(find.byKey(tasksScreen), findsOneWidget);
    await tapAndSettle(tester, card('r1'));

    // (2) pause, (3) resume
    await tapAndSettle(tester, find.byKey(detailSwitch));
    expect(harness.routines.count('pause'), 1);
    expect(find.text('일시정지 중이에요'), findsOneWidget);
    expect(
      tester.getSemantics(find.byKey(detailSwitch)).label,
      contains('○○앱 출석 알림, 일시정지'),
    );
    await tapAndSettle(tester, find.byKey(detailSwitch));
    expect(harness.routines.count('resume'), 1);
    expect(find.text('다음 알림 오늘 오후 9:00'), findsOneWidget);

    // (4) a failed pause puts the switch back
    harness.routines.pauseError = httpError(502);
    await tapAndSettle(tester, find.byKey(detailSwitch));
    expect(tester.widget<Switch>(find.byKey(detailSwitch)).value, isTrue);
    expect(find.text('바꾸지 못했어요. 잠시 뒤 다시 시도해 주세요'), findsOneWidget);
    harness.routines.pauseError = null;

    // (7) a new time
    pickedTime = const TimeOfDay(hour: 22, minute: 0);
    await tapAndSettle(tester, find.byKey(const Key('routine-change-time')));
    expect(harness.routines.patches.last.$2.schedule?.time, '22:00');
    expect(find.text('다음 알림 오늘 오후 10:00'), findsOneWidget);

    // (5) delete after confirming
    await tapAndSettle(tester, find.byKey(const Key('routine-delete')));
    expect(find.text('이 반복 알림을 지울까요? 지우면 되돌릴 수 없어요.'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('routine-delete-confirm')));
    expect(harness.routines.count('delete'), 1);
    expect(find.byKey(tasksScreen), findsOneWidget);
    expect(inTasks(card('r1')), findsNothing);
    expect(inTasks(card('r2')), findsOneWidget);
    expect(inTasks(card('r3')), findsOneWidget);

    // (6) a deleted id
    await pushLocation(tester, '/routines/r1');
    expect(find.text('이 반복 알림은 지워졌어요'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // AC-014 / REQ-014
  testWidgets('reminder tasks get their own row', (tester) async {
    await pumpRoutines(
      tester,
      tasks: [
        shellTask('k1', '출석 알림', kind: 'reminder'),
        shellTask('k2', '나 사이트', kind: 'web'),
      ],
    );
    await openTasksTab(tester);
    final row = inTasks(find.byKey(const Key('kind-reminder-row')));
    expect(row, findsOneWidget);
    expect(
      find.descendant(
        of: row,
        matching: find.byIcon(Icons.notifications_outlined),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.text('출석 알림')),
      findsOneWidget,
    );
    expect(inTasks(find.text('이 앱에서 아직 볼 수 없는 작업이에요')), findsOneWidget);
    expect(containerOf(tester).read(taskKindCatalogProvider).ids, [
      'call',
      'reminder',
    ]);
  });
}
