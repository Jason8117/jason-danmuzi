// SPEC-ROUTINE-001: the tasks tab routine group, the routine sheet (H06), the routine detail (T07), the
// assistant's reminder branch, reconcile, permission, taps and devices without notifications.
// Only fakes: no real OS notification is scheduled and nothing is opened (epic D-6).
import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Tristate;

import 'package:callmate/app.dart';
import 'package:callmate/core/clock.dart';
import 'package:callmate/core/config/app_settings.dart';
import 'package:callmate/features/calls/application/calls_controller.dart';
import 'package:callmate/features/calls/data/calls_repository.dart';
import 'package:callmate/features/routines/alarms/notification_scheduler.dart';
import 'package:callmate/features/routines/routines_controller.dart';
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

bool chipSelected(WidgetTester tester, String freq) => tester
    .widget<ChoiceChip>(
      find.descendant(
        of: find.byKey(Key('routine-freq-$freq')),
        matching: find.byType(ChoiceChip),
      ),
    )
    .selected;

double top(WidgetTester tester, Finder finder) => tester.getTopLeft(finder).dy;

/// "섞음" without the in-call approval, whose snack bar would queue ahead of the routine toasts.
List<CallTask> quietTasks() =>
    mixedTasks().where((t) => t.pendingApproval == null).toList();

/// Opens the sheet from the tasks tab with an empty list.
Future<Harness> openEmptySheet(
  WidgetTester tester, {
  void Function(Harness)? setup,
  Map<String, Object> prefs = const {
    'requesterName': '김민수',
    'trustNoticeAcknowledged': true,
  },
}) async {
  final harness = await pumpRoutines(
    tester,
    tasks: quietTasks(),
    routines: const [],
    setup: setup,
    prefs: prefs,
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
    expect(chipSelected(tester, 'daily'), isTrue);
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
  testWidgets(
    'the assistant opens the reminder form card for reminder requests',
    (tester) async {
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
        await openChat(tester, text: true);
        await tester.enterText(find.byKey(field), '○○앱 출석체크 매일 밤 9시에 알려 줘');
        await tester.pump();
        await tapAndSettle(tester, find.byKey(send));
        // SPEC-CHAT-003 REQ-021 (OD-6 (A)): the same fields as a card in the conversation's slot.
        expect(find.byKey(sheet), findsNothing, reason: 'profile $profile');
        expect(
          find.byKey(const Key('chat-routine-form')),
          findsOneWidget,
          reason: 'profile $profile',
        );
        expect(currentPath(tester), '/');
        expect(
          tester.widget<TextField>(find.byKey(titleField)).controller!.text,
          '○○앱 출석체크',
        );
        expect(chipSelected(tester, 'daily'), isTrue);
        expect(
          find.descendant(
            of: find.byKey(const Key('routine-time')),
            matching: find.text('오후 9:00'),
          ),
          findsOneWidget,
        );
        expect(harness.calls.intakeCalls, isEmpty);

        // [취소] closes the card with the cancel line; nothing is made.
        await tester.ensureVisible(
          find.byKey(const Key('chat-routine-cancel')),
        );
        await tapAndSettle(
          tester,
          find.byKey(const Key('chat-routine-cancel')),
        );
        expect(find.byKey(const Key('chat-routine-form')), findsNothing);
        expect(harness.routines.count('create'), 0);
      }

      // A call request keeps today's flow: with a profile it goes to intake.
      final harness = await pumpRoutines(tester);
      await openChat(tester, text: true);
      await tester.enterText(
        find.byKey(field),
        '매달 25일에 관리사무소에 전화해서 관리비 물어봐 줘',
      );
      await tester.pump();
      await tapAndSettle(tester, find.byKey(send));
      expect(find.byKey(sheet), findsNothing);
      expect(harness.calls.intakeCalls, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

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

  // AC-019 / REQ-019
  testWidgets('notifications follow the server list', (tester) async {
    final harness = await pumpRoutines(tester, tasks: quietTasks());
    await openTasksTab(tester);
    final container = containerOf(tester);
    final notifier = container.read(routinesControllerProvider.notifier);
    List<Routine> current() =>
        container.read(routinesControllerProvider).value!.values.toList();
    void expectPlanMatches(int calls, String step) {
      expect(harness.scheduler.replaceAllCalls, hasLength(calls), reason: step);
      expect(
        harness.scheduler.pending,
        alarmPlanFor(current(), now: routinesNow),
        reason: step,
      );
    }

    // (1) the first list
    expectPlanMatches(1, 'first list');
    expect(harness.scheduler.pending.map((r) => r.routineId).toSet(), {
      'r1',
      'r2',
    });

    // (2) pause ①
    unawaited(notifier.pause('r1'));
    await settle(tester);
    expectPlanMatches(2, 'pause');
    expect(
      harness.scheduler.pending.where((r) => r.routineId == 'r1'),
      isEmpty,
    );

    // (3) delete ②
    unawaited(notifier.delete('r2'));
    await settle(tester);
    expectPlanMatches(3, 'delete');
    expect(
      harness.scheduler.pending.where((r) => r.routineId == 'r2'),
      isEmpty,
    );

    // (4) another device resumed ③
    final resumed = harness.routines.routines
        .firstWhere((r) => r.id == 'r3')
        .copyWith(enabled: true, version: 2);
    harness.calls.live.emit({
      'type': 'routine.updated',
      'routine': resumed.toJson(),
    });
    await settle(tester);
    expectPlanMatches(4, 'live update');
    expect(harness.scheduler.pending.map((r) => r.routineId), contains('r3'));

    // (5) another device deleted ①
    harness.calls.live.emit({'type': 'routine.deleted', 'routineId': 'r1'});
    await settle(tester);
    expectPlanMatches(5, 'live delete');
    expect(current().map((r) => r.id), isNot(contains('r1')));

    // (6) a late, older update changes nothing
    final stale = resumed.copyWith(enabled: false, version: 1);
    harness.calls.live.emit({
      'type': 'routine.updated',
      'routine': stale.toJson(),
    });
    await settle(tester);
    expectPlanMatches(5, 'stale update');
    expect(current().single.enabled, isTrue);

    // (7) reconnect after the server list changed
    harness.routines.routines = [
      fakeRoutine(
        'r9',
        '새 반복',
        RoutineSchedule(freq: RoutineFreq.daily, time: '08:00'),
      ),
    ];
    final lists = harness.routines.count('list');
    container.read(liveStatusProvider.notifier).set(LiveStatus.disconnected);
    await settle(tester);
    container.read(liveStatusProvider.notifier).set(LiveStatus.connected);
    await settle(tester);
    expect(harness.routines.count('list'), lists + 1);
    expectPlanMatches(6, 'reconnect');
    expect(harness.scheduler.pending.single.routineId, 'r9');
    expect(tester.takeException(), isNull);
  });

  // REQ-019, sync audit 1 S1: reconciles run one at a time and superseded plans are skipped.
  testWidgets('overlapping reconciles leave only the latest plan', (
    tester,
  ) async {
    final harness = await pumpRoutines(tester, tasks: quietTasks());
    await openTasksTab(tester);
    final container = containerOf(tester);
    final notifier = container.read(routinesControllerProvider.notifier);
    List<Routine> current() =>
        container.read(routinesControllerProvider).value!.values.toList();
    expect(harness.scheduler.replaceAllCalls, hasLength(1));

    final gate = Completer<void>();
    harness.scheduler.hold = gate;
    // A: the current list (①, ②) starts scheduling and stalls on the gate.
    unawaited(notifier.reconcile());
    await tester.pump();
    // B and C arrive while A is still scheduling: ① deleted, then ② deleted.
    harness.calls.live.emit({'type': 'routine.deleted', 'routineId': 'r1'});
    await tester.pump();
    harness.calls.live.emit({'type': 'routine.deleted', 'routineId': 'r2'});
    await tester.pump();
    gate.complete();
    await settle(tester);

    final plan = alarmPlanFor(current(), now: routinesNow);
    expect(plan, isEmpty);
    expect(
      harness.scheduler.pending,
      plan,
      reason: 'no request of a superseded plan may stay scheduled',
    );
    // A ran to its end, B was superseded by C before it started.
    expect(harness.scheduler.replaceAllCalls, hasLength(3));
    expect(harness.scheduler.replaceAllCalls.last, plan);
    expect(tester.takeException(), isNull);
  });

  // AC-020 / REQ-020
  testWidgets('notification permission is asked with a purpose first', (
    tester,
  ) async {
    Future<void> save(WidgetTester tester, String title) async {
      await fillDaily(tester, title: title);
      await tapAndSettle(tester, find.byKey(saveButton));
    }

    // (1) not asked yet, off; the OS then allows
    var harness = await openEmptySheet(
      tester,
      setup: (h) {
        h.scheduler.osState = NotificationPermission.disabled;
        h.scheduler.afterRequest = NotificationPermission.enabled;
      },
    );
    await save(tester, '○○앱 출석');
    expect(find.byKey(consent), findsOneWidget);
    expect(find.text(consentText), findsOneWidget);
    expect(harness.scheduler.requestCalls, 0);
    expect(harness.prefs.getBool(notificationAskedKey), isNull);
    expect(harness.scheduler.replaceAllCalls, isEmpty);
    await tapAndSettle(tester, find.byKey(consentContinue));
    expect(harness.scheduler.requestCalls, 1);
    expect(harness.prefs.getBool(notificationAskedKey), isTrue);
    expect(harness.scheduler.replaceAllCalls, hasLength(1));
    expect(inTasks(find.text(permissionOffText)), findsNothing);

    // (2) not asked yet, off; the OS still says no
    harness = await openEmptySheet(
      tester,
      setup: (h) {
        h.scheduler.osState = NotificationPermission.disabled;
        h.scheduler.afterRequest = NotificationPermission.disabled;
      },
    );
    await save(tester, '○○앱 출석');
    await tapAndSettle(tester, find.byKey(consentContinue));
    expect(harness.prefs.getBool(notificationAskedKey), isTrue);
    expect(harness.routines.routines, hasLength(1));
    expect(inTasks(find.text(permissionOffText)), findsOneWidget);
    await tapAndSettle(tester, find.byKey(createButton));
    await save(tester, '운동');
    expect(find.byKey(consent), findsNothing);
    expect(harness.scheduler.requestCalls, 1);
    expect(harness.routines.routines, hasLength(2));
    // Turned on in the OS settings: opening a routine takes the line away and reconciles.
    harness.scheduler.osState = NotificationPermission.enabled;
    final before = harness.scheduler.replaceAllCalls.length;
    await tapAndSettle(tester, card('n1'));
    expect(find.byKey(detail), findsOneWidget);
    expect(find.text(permissionOffText), findsNothing);
    expect(harness.scheduler.replaceAllCalls.length, before + 1);
    await goBack(tester);
    expect(inTasks(find.text(permissionOffText)), findsNothing);

    // (3) asked before and still off: no notice, only the line
    harness = await openEmptySheet(
      tester,
      prefs: {
        'requesterName': '김민수',
        'trustNoticeAcknowledged': true,
        notificationAskedKey: true,
      },
      setup: (h) => h.scheduler.osState = NotificationPermission.disabled,
    );
    expect(inTasks(find.text(permissionOffText)), findsOneWidget);
    await save(tester, '○○앱 출석');
    expect(find.byKey(consent), findsNothing);
    expect(harness.scheduler.requestCalls, 0);
    expect(inTasks(find.text(permissionOffText)), findsOneWidget);

    // (4) already on (Android 12 or earlier, or allowed before): reconcile at once
    harness = await openEmptySheet(tester);
    // The first list was reconciled when the tab opened; saving adds exactly one more.
    final reconciled = harness.scheduler.replaceAllCalls.length;
    await save(tester, '○○앱 출석');
    expect(find.byKey(consent), findsNothing);
    expect(harness.scheduler.replaceAllCalls, hasLength(reconciled + 1));
    expect(harness.scheduler.pending.single.routineId, 'n1');
    expect(harness.scheduler.requestCalls, 0);
    expect(harness.prefs.getBool(notificationAskedKey), isNull);
    expect(tester.takeException(), isNull);
  });

  // AC-021 / REQ-021
  testWidgets('tapping a reminder opens its target', (tester) async {
    Future<Harness> running({void Function(Harness)? setup}) async {
      final harness = await pumpRoutines(
        tester,
        tasks: quietTasks(),
        setup: setup,
      );
      await openTasksTab(tester);
      await tapAndSettle(tester, find.byKey(tabChat));
      unawaited(startReminderTaps(containerOf(tester)));
      await settle(tester);
      return harness;
    }

    // (1) a site: opened, no screen change
    var harness = await running();
    harness.scheduler.emitTap(payloadFor('r1', 'https://m.example.com/attend'));
    await settle(tester);
    expect(harness.opener.opened, ['https://m.example.com/attend']);
    expect(currentPath(tester), '/');

    // (2) no address: the routine screen
    harness = await running();
    harness.scheduler.emitTap(payloadFor('r2'));
    await settle(tester);
    expect(harness.opener.opened, isEmpty);
    expect(currentPath(tester), '/routines/r2');

    // (3) paused: never opened, the routine screen, reconciled
    harness = await running();
    final reconciled = harness.scheduler.replaceAllCalls.length;
    harness.scheduler.emitTap(payloadFor('r3', 'myapp://bill'));
    await settle(tester);
    expect(harness.opener.opened, isEmpty);
    expect(currentPath(tester), '/routines/r3');
    expect(harness.scheduler.replaceAllCalls.length, reconciled + 1);

    // (4) deleted elsewhere
    harness = await running();
    harness.scheduler.emitTap(
      payloadFor('gone', 'https://m.example.com/attend'),
    );
    await settle(tester);
    expect(harness.opener.opened, isEmpty);
    expect(find.text('이 반복 알림은 지워졌어요'), findsOneWidget);

    // (5) the app or site did not open
    harness = await running(setup: (h) => h.opener.result = false);
    harness.scheduler.emitTap(payloadFor('r1', 'https://m.example.com/attend'));
    await settle(tester);
    expect(currentPath(tester), '/routines/r1');
    expect(find.text('정한 곳을 열지 못했어요'), findsOneWidget);

    // (6) the list's address fails the rule (a hand-edited file): the payload's address is never used
    harness = await running(
      setup: (h) {
        h.routines.routines = [
          h.routines.routines.first.copyWith(openUrl: 'javascript:alert(1)'),
          ...h.routines.routines.skip(1),
        ];
      },
    );
    harness.scheduler.emitTap(payloadFor('r1', 'https://m.example.com/attend'));
    await settle(tester);
    expect(harness.opener.opened, isEmpty);
    expect(currentPath(tester), '/routines/r1');

    // (7) launched by the reminder, the list takes 3 s: after 2 s the routine screen, nothing opened
    harness = await pumpRoutines(
      tester,
      tasks: quietTasks(),
      setup: (h) {
        h.scheduler.launch = payloadFor('r1', 'https://m.example.com/attend');
        h.routines.listHold = Completer<void>();
      },
    );
    unawaited(startReminderTaps(containerOf(tester)));
    await tester.pump(const Duration(milliseconds: 1500));
    expect(currentPath(tester), '/');
    await tester.pump(const Duration(milliseconds: 600));
    await settle(tester);
    expect(currentPath(tester), '/routines/r1');
    expect(harness.opener.opened, isEmpty);
    harness.routines.listHold!.complete();
    await settle(tester);
    expect(
      find.descendant(
        of: find.byKey(detail),
        matching: find.text('매일 오후 9:00'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('routine-detail-open')),
        matching: find.text('m.example.com'),
      ),
      findsOneWidget,
    );
    expect(harness.opener.opened, isEmpty);

    // (8) launched by a paused routine's reminder, the list fails
    harness = await pumpRoutines(
      tester,
      tasks: quietTasks(),
      setup: (h) {
        h.scheduler.launch = payloadFor('r3', 'myapp://bill');
        h.routines.listError = httpError(502);
      },
    );
    unawaited(startReminderTaps(containerOf(tester)));
    await settle(tester);
    expect(harness.opener.opened, isEmpty);
    expect(currentPath(tester), '/routines/r3');

    // (9) launched, the list arrives within the 2 s: the list's address opens
    harness = await pumpRoutines(
      tester,
      tasks: quietTasks(),
      setup: (h) {
        h.scheduler.launch = payloadFor(
          'r1',
          'https://payload-only.example.com',
        );
        h.routines.listDelay = const Duration(seconds: 1);
      },
    );
    unawaited(startReminderTaps(containerOf(tester)));
    await tester.pump(const Duration(milliseconds: 1100));
    await settle(tester);
    expect(harness.opener.opened, ['https://m.example.com/attend']);
    expect(currentPath(tester), '/');
    expect(tester.takeException(), isNull);
  });

  // AC-022 / REQ-022
  testWidgets('devices without local notifications still manage routines', (
    tester,
  ) async {
    final harness = await openEmptySheet(
      tester,
      setup: (h) => h.scheduler.supported = false,
    );
    expect(
      find.descendant(
        of: find.byKey(sheet),
        matching: find.text(unsupportedText),
      ),
      findsOneWidget,
    );
    await fillDaily(tester);
    await tapAndSettle(tester, find.byKey(saveButton));
    expect(harness.routines.count('create'), 1);
    expect(find.byKey(consent), findsNothing);
    await tapAndSettle(tester, card('n1'));
    expect(
      find.descendant(
        of: find.byKey(detail),
        matching: find.text(unsupportedText),
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(detailSwitch));
    expect(harness.routines.count('pause'), 1);
    await tapAndSettle(tester, find.byKey(const Key('routine-delete')));
    await tapAndSettle(tester, find.byKey(const Key('routine-delete-confirm')));
    expect(harness.routines.count('delete'), 1);
    expect(harness.scheduler.replaceAllCalls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  // AC-024 / REQ-024
  testWidgets('routine screens meet the accessibility guidelines', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    Future<void> guidelines(String name) async {
      for (final guideline in [
        androidTapTargetGuideline,
        iOSTapTargetGuideline,
        labeledTapTargetGuideline,
        textContrastGuideline,
      ]) {
        await expectLater(
          tester,
          meetsGuideline(guideline),
          reason: '$name ${guideline.description}',
        );
      }
    }

    int filledButtons() =>
        find.byType(FilledButton).hitTestable().evaluate().length;

    // Tasks tab with `three`
    await pumpRoutines(tester, tasks: quietTasks());
    await openTasksTab(tester);
    await guidelines('tasks');
    expect(filledButtons(), lessThanOrEqualTo(1));

    // H06 with weekly chosen
    await tapAndSettle(tester, find.byKey(createButton));
    await tester.enterText(find.byKey(titleField), '운동');
    await tapAndSettle(tester, find.byKey(const Key('routine-freq-weekly')));
    await tapAndSettle(tester, find.byKey(const Key('routine-day-1')));
    await guidelines('sheet');
    expect(
      find.descendant(
        of: find.byKey(sheet),
        matching: find.byType(FilledButton),
      ),
      findsOneWidget,
    );
    for (final (freq, selected) in [
      ('daily', false),
      ('weekly', true),
      ('monthly', false),
    ]) {
      final flags = tester
          .getSemantics(find.byKey(Key('routine-freq-$freq')))
          .flagsCollection;
      expect(flags.isSelected == Tristate.isTrue, selected, reason: freq);
      expect(flags.isInMutuallyExclusiveGroup, isTrue, reason: freq);
    }
    for (final (day, selected) in [(1, true), (2, false)]) {
      final flags = tester
          .getSemantics(find.byKey(Key('routine-day-$day')))
          .flagsCollection;
      expect(flags.isSelected == Tristate.isTrue, selected, reason: 'day $day');
    }

    // T07 of ①
    await pumpRoutines(tester, tasks: quietTasks());
    await openTasksTab(tester);
    await tapAndSettle(tester, card('r1'));
    await guidelines('detail');
    expect(filledButtons(), lessThanOrEqualTo(1));

    // The purpose notice
    await openEmptySheet(
      tester,
      setup: (h) => h.scheduler.osState = NotificationPermission.disabled,
    );
    await fillDaily(tester);
    await tapAndSettle(tester, find.byKey(saveButton));
    expect(find.byKey(consent), findsOneWidget);
    await guidelines('consent');
    expect(
      find.descendant(
        of: find.byKey(consent),
        matching: find.byType(FilledButton),
      ),
      findsOneWidget,
    );

    // 360x640 at 2x text: every screen draws without overflow, and [저장] can still be pressed.
    const small = Size(360, 640);
    final harness = await pumpRoutines(
      tester,
      tasks: quietTasks(),
      size: small,
      textScale: 2,
    );
    await openTasksTab(tester);
    Finder scrollableIn(Key screen) => find
        .descendant(of: find.byKey(screen), matching: find.byType(Scrollable))
        .first;
    await tester.scrollUntilVisible(
      card('r3'),
      200,
      scrollable: scrollableIn(tasksScreen),
    );
    await tester.pump();
    expect(tester.takeException(), isNull, reason: 'tasks');
    await tapAndSettle(tester, card('r1'));
    await tester.scrollUntilVisible(
      find.byKey(const Key('routine-delete')),
      200,
      scrollable: scrollableIn(detail),
    );
    await tester.pump();
    expect(tester.takeException(), isNull, reason: 'detail');
    await goBack(tester);
    await tester.scrollUntilVisible(
      find.byKey(createButton),
      200,
      scrollable: scrollableIn(tasksScreen),
    );
    await tapAndSettle(tester, find.byKey(createButton));
    await tester.enterText(find.byKey(titleField), '운동');
    // Centred in the sheet before tapping: at 2x text the drag handle covers the top edge.
    Future<void> tapCentred(Finder finder) async {
      await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
      await tester.pump();
      await tester.tap(finder);
      await settle(tester);
    }

    await tapCentred(find.byKey(const Key('routine-freq-weekly')));
    await tapCentred(find.byKey(const Key('routine-day-3')));
    expect(tester.takeException(), isNull, reason: 'sheet');
    await Scrollable.ensureVisible(
      tester.element(find.byKey(saveButton)),
      alignment: 0.5,
    );
    await tester.pump();
    await tester.tap(find.byKey(saveButton));
    await settle(tester);
    expect(harness.routines.count('create'), 1);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });
}
