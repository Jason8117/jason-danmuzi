// SPEC-AUTOPILOT-001 (자동 진행 / 직접 확인). Only fakes: no real calls, no real external API (epic D-6).
// Countdown blocks move time with `tester.pump(Duration)` only, never `pumpAndSettle`.
import 'dart:async';
import 'dart:ui' show CheckedState, SemanticsFlags, Tristate;

import 'package:callmate/app.dart';
import 'package:callmate/core/clock.dart';
import 'package:callmate/core/config/app_settings.dart';
import 'package:callmate/features/assistant/speech/speech_recognizer.dart';
import 'package:callmate/features/calls/data/calls_repository.dart';
import 'package:callmate/features/calls/presentation/auto_dial_screen.dart';
import 'package:callmate/features/calls/presentation/plan_card_screen.dart';
import 'package:callmate/features/places/location/location_reader.dart';
import 'package:callmate/features/places/place_search_screen.dart';
import 'package:callmate/features/settings/settings_screen.dart';
import 'package:callmate/shell/navigation.dart';
import 'package:callmate/shell/place_search.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart' show describeError;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_location_reader.dart';
import 'support/fake_places_repository.dart';
import 'support/fake_speech_recognizer.dart';
import 'support/shell_support.dart';

const field = Key('home-intake-field');
const send = Key('home-intake-send');

const defaultProfile = <String, Object>{
  'requesterName': '김민수',
  'trustNoticeAcknowledged': true,
  'androidSpeechServiceNoticeAcknowledged': true,
};
const autoProfile = <String, Object>{
  ...defaultProfile,
  'callStartMode': 'auto',
};
const confirmProfile = <String, Object>{
  ...defaultProfile,
  'callStartMode': 'confirm',
};

const realServer = ServerInfo(
  provider: 'kat',
  realCalls: true,
  brain: 'openai',
);
const practiceServer = ServerInfo(
  provider: 'simulated',
  realCalls: false,
  brain: 'heuristic',
);

/// The existing fake's answer: no `provider` (support/fakes.dart:146).
const unknownServer = ServerInfo(realCalls: false, brain: 'heuristic');

/// The calls fake with a settable `/v1/config` answer: a value, an error, or held until completed.
class AutopilotCallsRepository extends CountingCallsRepository {
  AutopilotCallsRepository() : super(const []);

  ServerInfo server = realServer;
  Object? serverError;
  Completer<void>? serverHold;
  int serverInfoCalls = 0;

  @override
  Future<ServerInfo> serverInfo() async {
    serverInfoCalls++;
    await serverHold?.future;
    if (serverError case final error?) throw error;
    return server;
  }
}

class AutopilotApp {
  AutopilotApp(this.calls, this.places, this.preferences, this.location);
  final AutopilotCallsRepository calls;
  final FakePlacesRepository places;
  final SharedPreferences preferences;
  final FakeLocationReader location;
}

/// The whole app with fakes, opened on the assistant in text mode.
Future<AutopilotApp> pumpAutopilotApp(
  WidgetTester tester, {
  Map<String, Object> prefs = autoProfile,
  IntakeResult? intake,
  void Function(AutopilotCallsRepository repo)? setup,
  FakePlacesRepository? places,
  FakeLocationReader? location,
  Size size = const Size(800, 2400),
  double textScale = 1,
  bool openAssistantFirst = true,
  List<Override> overrides = const [],
}) async {
  await tester.pumpWidget(const SizedBox());
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  SharedPreferences.setMockInitialValues(prefs);
  final preferences = await SharedPreferences.getInstance();
  final calls = AutopilotCallsRepository()
    ..intakeResult = intake
    ..nextCreated = shellTask('task-9', '라 파스타', status: 'planning');
  setup?.call(calls);
  final placesRepo = places ?? FakePlacesRepository();
  final reader = location ?? FakeLocationReader();
  await tester.pumpWidget(
    ProviderScope(
      retry: (retryCount, error) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        callsRepositoryProvider.overrideWithValue(calls),
        placesRepositoryProvider.overrideWithValue(placesRepo),
        locationReaderProvider.overrideWithValue(reader),
        clockProvider.overrideWithValue(() => shellNow),
        speechRecognizerProvider.overrideWithValue(FakeSpeechRecognizer()),
        ...overrides,
      ],
      child: const CallMateApp(),
    ),
  );
  await settle(tester);
  if (openAssistantFirst) {
    openAssistant(appRouter(tester), text: true);
    await settle(tester);
  }
  return AutopilotApp(calls, placesRepo, preferences, reader);
}

String currentPath(WidgetTester tester) => appRouter(tester).state.uri.path;

SettingsController settingsOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(CallMateApp)))
        .read(settingsProvider.notifier);

AppSettings settingsValue(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(CallMateApp)))
        .read(settingsProvider);

const modeAuto = Key('call-start-mode-auto');
const modeConfirm = Key('call-start-mode-confirm');

Map<String, dynamic> readyJson({
  Map<String, dynamic> draft = const {},
  List<String> missing = const [],
  String? phoneSource = 'history',
  String source = 'llm',
  String? numberIssue,
}) => {
  'draft': {
    'targetName': '라 파스타',
    'phoneNumber': '+8221234567',
    'goal': '금요일 7시 2명 예약',
    'conditions': ['8시도 괜찮아요'],
    'language': 'ko',
    ...draft,
  },
  'missing': missing,
  'phoneSource': ?phoneSource,
  'source': source,
  'numberIssue': ?numberIssue,
};

/// acceptance.md `ready`: settled by the AI, the number from an earlier call.
final ready = IntakeResult.fromJson(readyJson());

/// acceptance.md `practiceReady`: the heuristic interpretation with the number in the sentence.
final practiceReady = IntakeResult.fromJson(
  readyJson(
    draft: {'goal': '라 파스타 02-123-4567 금요일 7시 2명 예약', 'conditions': <String>[]},
    phoneSource: 'text',
    source: 'heuristic',
  ),
);

/// acceptance.md `needsPlace`: no number, the AI's search term.
const needsPlace = IntakeResult(
  draft: PlanDraft(goal: '금요일 7시 2명 예약', source: IntakeSource.llm),
  missing: ['phoneNumber'],
  placeQuery: '강남역 파스타집',
);

const request = '라 파스타 금요일 7시 2명 예약해 줘';
const dialNow = Key('auto-dial-now');
const dialEdit = Key('auto-dial-edit');
const dialCancel = Key('auto-dial-cancel');

/// Sends [text] and lets intake answer and the next screen build, without moving time (the countdown
/// starts at t = 0 of the next pump with a duration).
Future<void> sendText(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(field), text);
  await tester.pump();
  await tester.ensureVisible(find.byKey(send));
  await tester.pump();
  await tester.tap(find.byKey(send));
  for (var i = 0; i < 6; i++) {
    await tester.pump();
  }
}

/// [seconds] of countdown in steps of 100 ms (no settle).
Future<void> wait(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 10).round(); i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> tapNow(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  for (var i = 0; i < 4; i++) {
    await tester.pump();
  }
}

Finder get dialScreen => find.byType(AutoDialScreen);
Finder get planCard => find.byType(PlanCardScreen);
Finder get placeList => find.byType(PlaceSearchScreen, skipOffstage: false);

TextEditingController input(WidgetTester tester) =>
    tester.widget<TextField>(find.byKey(field)).controller!;

const placeRequest = '강남역 근처 파스타집, 금요일 7시 2명 예약해 줘';
const nearRequest = '근처 치과 내일 오전 예약해 줘';

IntakeResult needs({
  String? placeQuery,
  String? targetName,
  IntakeSource source = IntakeSource.llm,
}) => IntakeResult(
  draft: PlanDraft(
    goal: '금요일 7시 2명 예약',
    targetName: targetName,
    source: source,
  ),
  missing: const ['phoneNumber'],
  placeQuery: placeQuery,
);

PlaceSearchResult kakao(List<Place> places) =>
    PlaceSearchResult(source: PlaceSearchSource.kakao, places: places);

Place place(String id, String name, String category, String number) => Place(
  id: id,
  name: name,
  category: category,
  address: '서울 마포구 망원로 $id',
  phone: number,
  phoneNumber: '+82${number.replaceAll('-', '').substring(1)}',
  phoneCheck: PlacePhoneCheck.ok,
);

final misoDental = kakao([place('m1', '미소치과', '치과', '02-333-0000')]);

/// The keys stored before and after a place flow differ only by what the test chose (D-8).
Set<String> storedKeys(SharedPreferences prefs) => prefs.getKeys().toSet();

void main() {
  group('two modes (M2)', () {
    testWidgets('the stored mode is read without saving a default', (
      tester,
    ) async {
      const newUser = {
        'requesterName': '김민수',
        'androidSpeechServiceNoticeAcknowledged': true,
      };
      final cases = <(Map<String, Object>, CallStartMode)>[
        (newUser, CallStartMode.auto),
        ({...newUser, 'trustNoticeAcknowledged': true}, CallStartMode.auto),
        (
          {
            ...newUser,
            'trustNoticeAcknowledged': true,
            'callStartMode': 'confirm',
          },
          CallStartMode.confirm,
        ),
        (
          {...newUser, 'trustNoticeAcknowledged': true, 'callStartMode': 'xyz'},
          CallStartMode.confirm,
        ),
      ];
      for (final (prefs, mode) in cases) {
        final app = await pumpAutopilotApp(
          tester,
          prefs: prefs,
          openAssistantFirst: false,
        );
        expect(settingsValue(tester).callStartMode, mode, reason: '$prefs');
        expect(
          app.preferences.getString('callStartMode'),
          prefs['callStartMode'],
          reason: 'nothing written',
        );
      }
    });

    testWidgets('settings switch between the two modes at once', (
      tester,
    ) async {
      // defaultProfile: "자동 진행" shows as chosen and nothing is stored.
      var app = await pumpAutopilotApp(
        tester,
        prefs: defaultProfile,
        openAssistantFirst: false,
      );
      await pushLocation(tester, '/settings');
      await tester.ensureVisible(find.text('전화 거는 방식'));
      await tester.pump();
      expect(_selected(tester, modeAuto), isTrue);
      expect(_selected(tester, modeConfirm), isFalse);
      expect(app.preferences.containsKey('callStartMode'), isFalse);

      app = await pumpAutopilotApp(
        tester,
        prefs: confirmProfile,
        openAssistantFirst: false,
      );
      await pushLocation(tester, '/settings');
      await tester.ensureVisible(find.text('전화 거는 방식'));
      await tester.pump();
      expect(find.text('자동 진행'), findsOneWidget);
      expect(
        find.text('대상과 번호가 정해지면 5초 뒤 바로 걸어요. 그 사이 취소하거나 고칠 수 있어요.'),
        findsOneWidget,
      );
      expect(find.text('직접 확인'), findsOneWidget);
      expect(
        find.text('장소를 직접 고르고, 걸기 전에 계획을 확인한 뒤 [이대로 시작]을 눌러요.'),
        findsOneWidget,
      );
      expect(
        find.text('어느 방식이든 돈이 들거나 약속을 정하는 일은 통화 중에 먼저 물어봐요.'),
        findsOneWidget,
      );
      for (final key in [modeAuto, modeConfirm]) {
        expect(_flags(tester, key).isInMutuallyExclusiveGroup, isTrue);
      }
      expect(_selected(tester, modeConfirm), isTrue);
      expect(_selected(tester, modeAuto), isFalse);

      await tester.tap(find.byKey(modeAuto));
      await tester.pump();
      expect(
        app.preferences.getString('callStartMode'),
        'auto',
        reason: 'saved without [저장]',
      );
      expect(settingsValue(tester).callStartMode, CallStartMode.auto);
      expect(_selected(tester, modeAuto), isTrue);
      expect(_selected(tester, modeConfirm), isFalse);

      // [저장] of the form keeps the chosen mode.
      await tester.enterText(find.widgetWithText(TextFormField, '이름'), '이영희');
      await tapAndSettle(tester, find.widgetWithText(FilledButton, '저장'));
      expect(app.preferences.getString('callStartMode'), 'auto');
      expect(settingsValue(tester).callStartMode, CallStartMode.auto);
      expect(settingsValue(tester).requesterName, '이영희');

      // Back to the assistant: the next request counts down (M3).
      app.calls.intakeResult = ready;
      await settle(tester);
      openAssistant(appRouter(tester), text: true);
      await settle(tester);
      await sendText(tester, request);
      expect(dialScreen, findsOneWidget);
      expect(planCard, findsNothing);
      await tapNow(tester, dialCancel);
      await settle(tester);

      await settingsOf(tester).setCallStartMode(CallStartMode.confirm);
      expect(app.preferences.getString('callStartMode'), 'confirm');
    });
  });

  group('intake path (M3)', () {
    testWidgets('everyone starts in auto mode until they choose', (
      tester,
    ) async {
      const newUser = {
        'requesterName': '김민수',
        'androidSpeechServiceNoticeAcknowledged': true,
      };
      final cases = <(Map<String, Object>, bool)>[
        (newUser, true),
        ({...newUser, 'trustNoticeAcknowledged': true}, true),
        (
          {
            ...newUser,
            'trustNoticeAcknowledged': true,
            'callStartMode': 'confirm',
          },
          false,
        ),
        (
          {...newUser, 'trustNoticeAcknowledged': true, 'callStartMode': 'xyz'},
          false,
        ),
      ];
      for (final (i, (prefs, auto)) in cases.indexed) {
        final app = await pumpAutopilotApp(tester, prefs: prefs, intake: ready);
        await sendText(tester, request);
        await settle(tester);
        expect(
          dialScreen,
          auto ? findsOneWidget : findsNothing,
          reason: 'case ${i + 1}',
        );
        expect(
          planCard,
          auto ? findsNothing : findsOneWidget,
          reason: 'case ${i + 1}',
        );
        if (i == 0) {
          expect(
            find.text('전화하기 전에 알려 드려요'),
            findsOneWidget,
            reason: 'first call notice first',
          );
        }
        if (auto) {
          expect(
            app.preferences.containsKey('callStartMode'),
            isFalse,
            reason: 'default not stored',
          );
        }
        expect(app.calls.intakeCalls, [request]);
        for (final r in app.calls.createRequests) {
          expect(r.toJson().toString(), isNot(contains('callStartMode')));
        }
      }
    });

    testWidgets('confirm mode keeps the plan card and the place list', (
      tester,
    ) async {
      var app = await pumpAutopilotApp(
        tester,
        prefs: confirmProfile,
        intake: ready,
      );
      await sendText(tester, request);
      await settle(tester);
      expect(currentPath(tester), '/assistant/plan');
      expect(app.calls.createRequests, isEmpty);
      await wait(tester, 10);
      expect(app.calls.createRequests, isEmpty);
      await tapAndSettle(tester, find.byKey(const Key('plan-start')));
      expect(app.calls.createRequests, hasLength(1));
      expect(app.calls.createRequests.single.autoStart, isTrue);
      expect(dialScreen, findsNothing);

      app = await pumpAutopilotApp(
        tester,
        prefs: confirmProfile,
        intake: needsPlace,
      );
      await sendText(tester, '강남역 근처 파스타집, 금요일 7시 2명 예약해 줘');
      await settle(tester);
      await wait(tester, 10);
      expect(currentPath(tester), '/assistant/places');
      expect(dialScreen, findsNothing);
      expect(app.calls.createRequests, isEmpty);
      await tapAndSettle(tester, find.text('여기로 전화').first);
      expect(planCard, findsOneWidget);
      expect(dialScreen, findsNothing);
    });

    testWidgets(
      'a settled request counts down instead of opening the plan card',
      (tester) async {
        final cases = <(String, ServerInfo, IntakeResult)>[
          ('real, AI', realServer, ready),
          ('practice, heuristic', practiceServer, practiceReady),
          ('practice, AI', practiceServer, ready),
        ];
        for (final (name, server, result) in cases) {
          final app = await pumpAutopilotApp(
            tester,
            intake: result,
            setup: (r) => r.server = server,
          );
          await sendText(tester, request);
          expect(currentPath(tester), '/assistant/dial', reason: name);
          expect(dialScreen, findsOneWidget, reason: name);
          expect(planCard, findsNothing, reason: name);
          expect(app.calls.createRequests, isEmpty, reason: name);
        }

        // (4) The AI interpretation does not wait for /v1/config.
        final held = Completer<void>();
        var app = await pumpAutopilotApp(
          tester,
          intake: ready,
          setup: (r) => r.serverHold = held,
        );
        await sendText(tester, request);
        expect(dialScreen, findsOneWidget, reason: 'opened at once');

        // (5) A heuristic one waits up to 2 s, then reads the server as unknown.
        final held2 = Completer<void>();
        app = await pumpAutopilotApp(
          tester,
          intake: practiceReady,
          setup: (r) => r
            ..server = practiceServer
            ..serverHold = held2,
        );
        await sendText(tester, request);
        await tester.pump(const Duration(milliseconds: 1900));
        expect(dialScreen, findsNothing);
        expect(planCard, findsNothing);
        await tester.pump(const Duration(milliseconds: 200));
        await settle(tester);
        expect(planCard, findsOneWidget);
        expect(dialScreen, findsNothing);
        expect(app.calls.createRequests, isEmpty);
        held.complete();
        held2.complete();
      },
    );

    testWidgets('unsettled requests open the same screens as before', (
      tester,
    ) async {
      final cases =
          <
            (
              String,
              IntakeResult?,
              void Function(AutopilotCallsRepository),
              String,
            )
          >[
            (
              'real server, heuristic',
              practiceReady,
              (r) {},
              '/assistant/plan',
            ),
            (
              'unknown server',
              practiceReady,
              (r) => r.server = unknownServer,
              '/assistant/plan',
            ),
            (
              'failing server',
              practiceReady,
              (r) => r.serverError = Exception('down'),
              '/assistant/plan',
            ),
            (
              'older server 404',
              null,
              (r) => r
                ..server = practiceServer
                ..intakeError = const ApiException(
                  'not_found',
                  'x',
                  statusCode: 404,
                ),
              '/assistant/plan',
            ),
            (
              'no name',
              IntakeResult.fromJson(
                readyJson(draft: {'targetName': null}, missing: ['targetName']),
              ),
              (r) {},
              '/assistant/plan',
            ),
            (
              'blocked number',
              IntakeResult.fromJson(
                readyJson(
                  draft: {'phoneNumber': null},
                  missing: ['phoneNumber'],
                  numberIssue: 'blocked',
                ),
              ),
              (r) {},
              '/assistant/plan',
            ),
            (
              'short request',
              IntakeResult.fromJson(
                readyJson(draft: {'goal': '예약', 'conditions': <String>[]}),
              ),
              (r) {},
              '/assistant/plan',
            ),
            (
              'practice, number source unknown',
              IntakeResult.fromJson(
                readyJson(
                  draft: {
                    'goal': '라 파스타 02-123-4567 금요일 7시 2명 예약',
                    'conditions': <String>[],
                  },
                  phoneSource: null,
                  source: 'heuristic',
                ),
              ),
              (r) => r.server = practiceServer,
              '/assistant/plan',
            ),
          ];
      for (final (name, result, setup, path) in cases) {
        final app = await pumpAutopilotApp(
          tester,
          intake: result,
          setup: setup,
        );
        await sendText(tester, request);
        await tester.pump(const Duration(seconds: 3));
        await settle(tester);
        expect(currentPath(tester), path, reason: name);
        await wait(tester, 10);
        expect(app.calls.createRequests, isEmpty, reason: name);
        expect(dialScreen, findsNothing, reason: name);
      }

      // (9) No number: intake opens the place list, never the countdown itself (the search is held, so
      // the list's own auto-pick, tested in M4, does not run here).
      final app = await pumpAutopilotApp(
        tester,
        intake: needsPlace,
        places: FakePlacesRepository()..hold = Completer<void>(),
      );
      await sendText(tester, request);
      await settle(tester);
      await wait(tester, 10);
      expect(currentPath(tester), '/assistant/places');
      expect(dialScreen, findsNothing);
      expect(app.calls.createRequests, isEmpty);
    });

    testWidgets('the countdown starts the same call as the plan card', (
      tester,
    ) async {
      // (1)(2) The screen, then one request at 5 s.
      var app = await pumpAutopilotApp(tester, intake: ready);
      await sendText(tester, request);
      expect(find.text('곧 전화할게요'), findsOneWidget);
      expect(find.text('라 파스타에 5초 뒤 전화할게요'), findsOneWidget);
      expect(find.text('전화할 곳'), findsOneWidget);
      expect(find.text('라 파스타'), findsOneWidget);
      expect(find.text('전화번호'), findsOneWidget);
      expect(find.text('02-123-4567'), findsOneWidget);
      expect(find.text('지난번 통화한 번호'), findsOneWidget);
      expect(find.text('부탁할 일'), findsOneWidget);
      expect(find.text('금요일 7시 2명 예약'), findsOneWidget);
      expect(find.text('조건: 8시도 괜찮아요'), findsOneWidget);
      expect(
        find.text('통화 첫마디에 AI 비서라고 밝혀요 · 돈이 드는 일은 먼저 물어요'),
        findsOneWidget,
      );
      for (final key in [dialNow, dialEdit, dialCancel]) {
        expect(find.byKey(key), findsOneWidget);
      }
      expect(find.text('지금 걸기'), findsOneWidget);
      expect(find.text('수정'), findsOneWidget);
      expect(find.text('취소'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('라 파스타에 4초 뒤 전화할게요'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(app.calls.createRequests, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(app.calls.createRequests, hasLength(1));
      expect(detailOf('task-9'), findsOneWidget);
      final fromCountdown = app.calls.createRequests.single.toJson();
      expect(fromCountdown['autoStart'], isTrue);
      expect(fromCountdown['goal'], '금요일 7시 2명 예약\n조건: 8시도 괜찮아요');

      // (3) [지금 걸기] at 1 s: one request, still one 10 s later.
      app = await pumpAutopilotApp(tester, intake: ready);
      await sendText(tester, request);
      await tester.pump(const Duration(seconds: 1));
      await tapNow(tester, dialNow);
      expect(app.calls.createRequests, hasLength(1));
      await wait(tester, 10);
      expect(app.calls.createRequests, hasLength(1));

      // (4) An untouched plan card sends the same request.
      app = await pumpAutopilotApp(
        tester,
        prefs: confirmProfile,
        intake: ready,
      );
      await sendText(tester, request);
      await settle(tester);
      await tapAndSettle(tester, find.byKey(const Key('plan-start')));
      expect(app.calls.createRequests.single.toJson(), fromCountdown);

      // (5) While the create request is held, every button is disabled and progress shows.
      final hold = Completer<void>();
      app = await pumpAutopilotApp(
        tester,
        intake: ready,
        setup: (r) => r.hold = hold,
      );
      await sendText(tester, request);
      await tester.pump(const Duration(seconds: 1));
      await tapNow(tester, dialNow);
      for (final key in [dialNow, dialEdit, dialCancel]) {
        expect(
          tester.widget<ButtonStyleButton>(find.byKey(key)).onPressed,
          isNull,
          reason: '$key',
        );
      }
      expect(
        find.descendant(
          of: dialScreen,
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      hold.complete();
      await settle(tester);
    });

    testWidgets(
      'nothing is created before the countdown ends, and cancel creates nothing',
      (tester) async {
        // (1) Nothing up to 4.9 s.
        var app = await pumpAutopilotApp(tester, intake: ready);
        await sendText(tester, request);
        for (var i = 0; i < 49; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          expect(
            app.calls.createRequests,
            isEmpty,
            reason: '${(i + 1) * 100} ms',
          );
        }

        // (2) [취소] at 3 s: nothing, back on the assistant with the sentence.
        app = await pumpAutopilotApp(tester, intake: ready);
        await sendText(tester, request);
        await tester.pump(const Duration(seconds: 3));
        await tapNow(tester, dialCancel);
        await wait(tester, 10);
        await settle(tester);
        expect(app.calls.createRequests, isEmpty);
        expect(currentPath(tester), '/assistant');
        expect(input(tester).text, request);
        expect(app.calls.tasks, isEmpty);

        // (3) [지금 걸기] at 4.9 s, then the 5 s tick: exactly one.
        app = await pumpAutopilotApp(tester, intake: ready);
        await sendText(tester, request);
        await wait(tester, 4.9);
        await tester.tap(find.byKey(dialNow));
        await tester.pump(const Duration(seconds: 1));
        await settle(tester);
        expect(app.calls.createRequests, hasLength(1));

        // (5) System back at 2 s: nothing, the assistant with the sentence.
        app = await pumpAutopilotApp(tester, intake: ready);
        await sendText(tester, request);
        await tester.pump(const Duration(seconds: 2));
        await tester.binding.handlePopRoute();
        await wait(tester, 10);
        await settle(tester);
        expect(app.calls.createRequests, isEmpty);
        expect(currentPath(tester), '/assistant');
        expect(input(tester).text, request);

        // (6) Back while the request is held: that one request stands, no navigation afterwards.
        final hold = Completer<void>();
        app = await pumpAutopilotApp(
          tester,
          intake: ready,
          setup: (r) => r.hold = hold,
        );
        await sendText(tester, request);
        await tester.pump(const Duration(seconds: 1));
        await tapNow(tester, dialNow);
        await tester.binding.handlePopRoute();
        await settle(tester);
        hold.complete();
        await tester.pump(const Duration(seconds: 2));
        await settle(tester);
        expect(app.calls.createRequests, hasLength(1));
        expect(tester.takeException(), isNull);
        expect(currentPath(tester), '/assistant');
        expect(detailOf('task-9'), findsNothing);
        expect(planCard, findsNothing);
      },
    );

    testWidgets('edit and cancel leave no countdown text behind', (
      tester,
    ) async {
      // Sync audit 1 (S4): the leaving screen (or one whose navigation failed) never keeps counting text.
      for (final key in [dialCancel, dialEdit]) {
        final app = await pumpAutopilotApp(tester, intake: ready);
        await sendText(tester, request);
        await tester.pump(const Duration(seconds: 2));
        await tester.tap(find.byKey(key));
        await tester.pump();
        final status = find.byKey(
          const Key('auto-dial-status'),
          skipOffstage: false,
        );
        expect(status, findsOneWidget, reason: '$key: still on the way out');
        expect(
          tester.widget<Text>(status).data,
          '잠시 멈췄어요. 걸려면 [지금 걸기]를 눌러 주세요.',
          reason: '$key',
        );
        await wait(tester, 10);
        await settle(tester);
        expect(app.calls.createRequests, isEmpty, reason: '$key');
      }
    });

    testWidgets('edit goes back to the plan card or the place list', (
      tester,
    ) async {
      final app = await pumpAutopilotApp(tester, intake: ready);
      await sendText(tester, request);
      await tester.pump(const Duration(seconds: 2));
      await tapNow(tester, dialEdit);
      await settle(tester);
      await wait(tester, 10);
      expect(currentPath(tester), '/assistant/plan');
      expect(dialScreen, findsNothing);
      expect(find.text('라 파스타'), findsOneWidget);
      expect(find.text('02-123-4567'), findsOneWidget);
      expect(find.text('금요일 7시 2명 예약'), findsOneWidget);
      expect(find.text('8시도 괜찮아요'), findsOneWidget);
      expect(app.calls.createRequests, isEmpty);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(currentPath(tester), '/assistant');
    });

    testWidgets('screen readers wait for a tap; reduced motion still counts', (
      tester,
    ) async {
      // (1) Screen reader: no countdown until [지금 걸기].
      var app = await pumpAutopilotApp(tester, intake: ready);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      await sendText(tester, request);
      expect(find.text('라 파스타에 전화할 준비가 됐어요'), findsOneWidget);
      expect(find.textContaining('초 뒤 전화할게요'), findsNothing);
      await wait(tester, 10);
      expect(app.calls.createRequests, isEmpty);
      await tapNow(tester, dialNow);
      expect(app.calls.createRequests, hasLength(1));
      await settle(tester);

      // Turned on while counting: ready, the time left is dropped.
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      app = await pumpAutopilotApp(tester, intake: ready);
      await sendText(tester, request);
      await tester.pump(const Duration(seconds: 2));
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      await tester.pump();
      expect(find.text('라 파스타에 전화할 준비가 됐어요'), findsOneWidget);
      await wait(tester, 10);
      expect(app.calls.createRequests, isEmpty);
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();

      // (2) Reduced motion: no moving progress, and it still counts.
      app = await pumpAutopilotApp(tester, intake: ready);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      await sendText(tester, request);
      for (var s = 0; s < 4; s++) {
        expect(
          find.descendant(
            of: dialScreen,
            matching: find.byType(CircularProgressIndicator),
          ),
          findsNothing,
        );
        // The countdown row (the list's overscroll indicator has its own AnimatedBuilder).
        expect(
          find.descendant(
            of: find.byKey(const Key('auto-dial-countdown')),
            matching: find.byType(AnimatedBuilder),
          ),
          findsNothing,
        );
        expect(find.byKey(const Key('auto-dial-countdown')), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pump(const Duration(seconds: 1));
      expect(app.calls.createRequests, hasLength(1));
      await settle(tester);
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();

      // (3) One polite announcement when the screen opens, none per second.
      app = await pumpAutopilotApp(tester, intake: ready);
      tester.takeAnnouncements();
      await sendText(tester, request);
      await wait(tester, 4);
      final said = tester
          .takeAnnouncements()
          .where((a) => a.message.contains('라 파스타'))
          .toList();
      expect(said.map((a) => a.message), ['라 파스타에 5초 뒤 전화할게요']);
      expect(said.single.assertiveness, Assertiveness.polite);
      final semantics = tester.getSemantics(find.text('라 파스타에 1초 뒤 전화할게요'));
      expect(semantics.label, '라 파스타에 1초 뒤 전화할게요');
      expect(
        find.bySemanticsLabel('1'),
        findsNothing,
        reason: 'the number alone is not read',
      );
      await wait(tester, 2);
      await settle(tester);
    });

    testWidgets('leaving the app stops the countdown for good', (tester) async {
      for (final state in [
        AppLifecycleState.paused,
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
      ]) {
        final app = await pumpAutopilotApp(tester, intake: ready);
        await sendText(tester, request);
        await tester.pump(const Duration(seconds: 2));
        tester.binding.handleAppLifecycleStateChanged(state);
        await wait(tester, 10);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await wait(tester, 10);
        expect(
          find.text('잠시 멈췄어요. 걸려면 [지금 걸기]를 눌러 주세요.'),
          findsOneWidget,
          reason: '$state',
        );
        expect(app.calls.createRequests, isEmpty, reason: '$state');
        await tapNow(tester, dialNow);
        expect(app.calls.createRequests, hasLength(1), reason: '$state');
        await settle(tester);
      }
    });

    testWidgets('the first call waits for the trust notice', (tester) async {
      final firstCall = {...autoProfile}..remove('trustNoticeAcknowledged');
      var app = await pumpAutopilotApp(tester, prefs: firstCall, intake: ready);
      await sendText(tester, request);
      await settle(tester);
      expect(find.text('전화하기 전에 알려 드려요'), findsOneWidget);
      await wait(tester, 10);
      expect(find.textContaining('초 뒤 전화할게요'), findsNothing);
      expect(app.calls.createRequests, isEmpty);
      await tester.tap(find.text('확인했어요'));
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      expect(find.text('라 파스타에 5초 뒤 전화할게요'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(app.calls.createRequests, hasLength(1));
      await settle(tester);

      app = await pumpAutopilotApp(tester, prefs: firstCall, intake: ready);
      await sendText(tester, request);
      await settle(tester);
      await tester.binding.handlePopRoute(); // closes the sheet
      await settle(tester);
      await wait(tester, 10);
      expect(dialScreen, findsOneWidget);
      expect(find.text('잠시 멈췄어요. 걸려면 [지금 걸기]를 눌러 주세요.'), findsOneWidget);
      expect(app.calls.createRequests, isEmpty);
      // Sync audit 1 (M1): [지금 걸기] from that pause shows the notice again and sends nothing until
      // [확인했어요] (SPEC-FOLLOWUP-001 REQ-014).
      await tapNow(tester, dialNow);
      await settle(tester);
      expect(find.text('전화하기 전에 알려 드려요'), findsOneWidget);
      expect(app.calls.createRequests, isEmpty);
      await tester.binding.handlePopRoute(); // closes the sheet again
      await settle(tester);
      expect(dialScreen, findsOneWidget);
      expect(app.calls.createRequests, isEmpty);
      await tapNow(tester, dialNow);
      await settle(tester);
      await tester.tap(find.text('확인했어요'));
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      expect(app.calls.createRequests, hasLength(1));
      expect(settingsValue(tester).trustNoticeAcknowledged, isTrue);
      await settle(tester);
      expect(app.calls.createRequests, hasLength(1));
    });

    testWidgets('a failed start falls back to the plan card', (tester) async {
      final errors = <Object>[
        const ApiException(
          'blocked_number',
          '긴급·특수번호에는 걸 수 없어요.',
          statusCode: 400,
        ),
        const ApiException(
          'shutting_down',
          '서버가 종료 중입니다. 잠시 후 다시 시도해 주세요.',
          statusCode: 503,
        ),
        Exception('connection refused'),
      ];
      for (final error in errors) {
        final app = await pumpAutopilotApp(
          tester,
          intake: ready,
          setup: (r) => r.createError = error,
        );
        await sendText(tester, request);
        await tester.pump(const Duration(seconds: 5));
        await tester.pump();
        expect(
          find.text(describeError(error)),
          findsOneWidget,
          reason: '$error',
        );
        await wait(tester, 10);
        await settle(tester);
        expect(currentPath(tester), '/assistant/plan', reason: '$error');
        expect(planCard, findsOneWidget);
        expect(find.text('라 파스타'), findsOneWidget);
        expect(app.calls.createRequests, hasLength(1), reason: '$error');
      }
    });

    testWidgets(
      'reminders and the name step come first; the server is untouched',
      (tester) async {
        var app = await pumpAutopilotApp(tester, intake: ready);
        await sendText(tester, '매일 밤 9시에 ○○앱 출석 알려 줘');
        await settle(tester);
        expect(find.byKey(const Key('routine-sheet')), findsOneWidget);
        expect(app.calls.intakeCalls, isEmpty);
        expect(dialScreen, findsNothing);

        final noName = {...autoProfile}..remove('requesterName');
        app = await pumpAutopilotApp(tester, prefs: noName, intake: ready);
        await sendText(tester, request);
        await settle(tester);
        expect(currentPath(tester), '/assistant/settings');
        expect(app.calls.intakeCalls, isEmpty);
        expect(dialScreen, findsNothing);
      },
    );

    testWidgets(
      'a direct /assistant/dial link without a start goes to the assistant',
      (tester) async {
        await pumpAutopilotApp(tester, openAssistantFirst: false);
        await pushLocation(tester, '/assistant/dial');
        expect(currentPath(tester), '/assistant');
        expect(dialScreen, findsNothing);
      },
    );
  });

  group('place path (M4)', () {
    testWidgets(
      'the first search result is picked once, only from the automatic search',
      (tester) async {
        // (1) The first callable place of the first search, over the place list.
        var app = await pumpAutopilotApp(tester, intake: needsPlace);
        final before = storedKeys(app.preferences);
        await sendText(tester, placeRequest);
        await settle(tester);
        expect(currentPath(tester), '/assistant/dial');
        expect(placeList, findsOneWidget, reason: 'the list stays underneath');
        expect(find.text('라 파스타'), findsOneWidget);
        expect(find.text('02-111-0000'), findsOneWidget);
        expect(find.text(PhoneSource.search.label), findsOneWidget);
        expect(find.text('서울 강남구 테헤란로 12'), findsOneWidget);
        expect(app.places.queries, ['강남역 파스타집']);
        expect(app.calls.createRequests, isEmpty);

        // (2) [수정]: the same four places, no second auto-pick.
        await tapNow(tester, dialEdit);
        await settle(tester);
        await wait(tester, 10);
        expect(currentPath(tester), '/assistant/places');
        for (final name in ['라 파스타', '파스타 하우스', '봉골레 키친', '응급 파스타']) {
          expect(find.text(name), findsOneWidget, reason: name);
        }
        expect(dialScreen, findsNothing);
        expect(app.calls.createRequests, isEmpty);
        expect(storedKeys(app.preferences), before, reason: 'no place stored');

        // (3) The search term edited before the first result: the edited search never auto-picks.
        final hold = Completer<void>();
        app = await pumpAutopilotApp(
          tester,
          intake: needsPlace,
          places: FakePlacesRepository()..hold = hold,
        );
        await sendText(tester, placeRequest);
        await settle(tester);
        await tester.enterText(
          find.byKey(const Key('place-search-field')),
          '망원동 파스타',
        );
        await tester.tap(find.byKey(const Key('place-search-again')));
        await tester.pump();
        hold.complete();
        await settle(tester);
        await wait(tester, 10);
        expect(app.places.queries, ['강남역 파스타집', '망원동 파스타']);
        expect(currentPath(tester), '/assistant/places');
        expect(dialScreen, findsNothing);

        // (4) A "근처" request: the first search after [계속] and the OS dialog.
        app = await pumpAutopilotApp(
          tester,
          intake: needs(placeQuery: '치과'),
          places: FakePlacesRepository(result: misoDental),
        );
        await sendText(tester, nearRequest);
        await settle(tester);
        expect(
          find.byKey(const Key('location-consent-continue')),
          findsOneWidget,
        );
        await tapAndSettle(
          tester,
          find.byKey(const Key('location-consent-continue')),
        );
        expect(currentPath(tester), '/assistant/dial');
        expect(find.text('미소치과'), findsOneWidget);
        expect(app.places.searchCalls.single.near, isNotNull);

        // (5) Denied: the neighbourhood search never auto-picks.
        app = await pumpAutopilotApp(
          tester,
          intake: needs(placeQuery: '치과'),
          places: FakePlacesRepository(result: misoDental),
          location: FakeLocationReader(answer: LocationAccess.denied),
        );
        await sendText(tester, nearRequest);
        await settle(tester);
        await tapAndSettle(
          tester,
          find.byKey(const Key('location-consent-continue')),
        );
        await tester.enterText(
          find.byKey(const Key('place-area-field')),
          '망원동',
        );
        await tapAndSettle(tester, find.byKey(const Key('place-area-search')));
        await wait(tester, 10);
        expect(app.places.queries, ['망원동 치과']);
        expect(currentPath(tester), '/assistant/places');
        expect(dialScreen, findsNothing);

        // (6) Practice or unknown server: the list only (OD-4).
        for (final server in [practiceServer, unknownServer]) {
          app = await pumpAutopilotApp(
            tester,
            intake: needsPlace,
            setup: (r) => r.server = server,
          );
          await sendText(tester, placeRequest);
          await settle(tester);
          await wait(tester, 10);
          expect(
            currentPath(tester),
            '/assistant/places',
            reason: '${server.provider}',
          );
          expect(dialScreen, findsNothing);
          expect(app.calls.createRequests, isEmpty);
        }

        // (7) No region word; (8) a target name outside a "근처" search.
        for (final (name, result) in [
          ('파스타집', needs(placeQuery: '파스타집')),
          ('name', needs(targetName: '라 파스타')),
        ]) {
          app = await pumpAutopilotApp(tester, intake: result);
          await sendText(tester, '라 파스타 금요일 7시 2명 예약해 줘');
          await settle(tester);
          await wait(tester, 10);
          expect(currentPath(tester), '/assistant/places', reason: name);
          expect(dialScreen, findsNothing, reason: name);
          expect(storedKeys(app.preferences), before, reason: name);
        }
      },
    );

    testWidgets('a late server answer is waited for, at most 2 s and once', (
      tester,
    ) async {
      // Sync audit 1 (S3): the first result can arrive before `/v1/config`.
      // (1) The answer comes shortly after the result: the same pick as when it was already known.
      var hold = Completer<void>();
      var app = await pumpAutopilotApp(
        tester,
        intake: needsPlace,
        setup: (r) => r.serverHold = hold,
      );
      await sendText(tester, placeRequest);
      await settle(tester);
      expect(placeList, findsOneWidget);
      expect(dialScreen, findsNothing);
      await tester.pump(const Duration(milliseconds: 200));
      hold.complete();
      await settle(tester);
      expect(currentPath(tester), '/assistant/dial');
      expect(
        find.descendant(of: dialScreen, matching: find.text('서울 강남구 테헤란로 12')),
        findsOneWidget,
      );
      expect(app.calls.createRequests, isEmpty);
      await tapNow(tester, dialCancel);
      await settle(tester);

      // (2) No answer within 2 s: unknown, the list stays, and a later answer picks nothing.
      hold = Completer<void>();
      app = await pumpAutopilotApp(
        tester,
        intake: needsPlace,
        setup: (r) => r.serverHold = hold,
      );
      await sendText(tester, placeRequest);
      await settle(tester);
      await wait(tester, 2.5);
      hold.complete();
      await settle(tester);
      await wait(tester, 10);
      expect(currentPath(tester), '/assistant/places');
      expect(dialScreen, findsNothing);
      expect(app.calls.createRequests, isEmpty);
      expect(app.places.queries, ['강남역 파스타집']);
    });

    testWidgets(
      'touching the list during the wait keeps it, even after coming back',
      (tester) async {
        // Sync audit 2 (R1): a sheet or plan card opened and closed while `/v1/config` is still out.
        final opens = <(String, Finder)>[
          ('detail sheet', find.text('상세')),
          ('plan card', find.text('여기로 전화')),
        ];
        for (final (name, button) in opens) {
          final hold = Completer<void>();
          final app = await pumpAutopilotApp(
            tester,
            intake: needsPlace,
            setup: (r) => r.serverHold = hold,
          );
          await sendText(tester, placeRequest);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          expect(placeList, findsOneWidget, reason: name);
          // Open and close well inside the 2 s wait.
          await tester.tap(button.first);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          await tester.binding.handlePopRoute();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(currentPath(tester), '/assistant/places', reason: name);
          hold.complete();
          await settle(tester);
          await wait(tester, 10);
          expect(currentPath(tester), '/assistant/places', reason: name);
          expect(dialScreen, findsNothing, reason: name);
          expect(app.calls.createRequests, isEmpty, reason: name);
        }
      },
    );

    testWidgets('guarded results keep the place list', (tester) async {
      final cases =
          <(String, IntakeResult, PlaceSearchResult, String, LocationAccess)>[
            (
              'nearby, unrelated first place',
              needs(placeQuery: '치과'),
              kakao([
                place('b1', '바른의원', '의원', '02-444-0000'),
                place('m1', '미소치과', '치과', '02-333-0000'),
              ]),
              nearRequest,
              LocationAccess.granted,
            ),
            (
              'region word does not count',
              needs(placeQuery: '강남역 치과'),
              kakao([place('p1', 'OO약국 강남역점', '약국', '02-555-0000')]),
              '강남역 치과 예약해 줘',
              LocationAccess.notDetermined,
            ),
            (
              'heuristic',
              needs(placeQuery: '강남역 파스타집', source: IntakeSource.heuristic),
              kakaoFour,
              placeRequest,
              LocationAccess.notDetermined,
            ),
            (
              'sentence rule',
              needs(),
              kakaoFour,
              placeRequest,
              LocationAccess.notDetermined,
            ),
          ];
      for (final (name, result, places, text, access) in cases) {
        final app = await pumpAutopilotApp(
          tester,
          intake: result,
          places: FakePlacesRepository(result: places),
          location: FakeLocationReader(state: access),
        );
        await sendText(tester, text);
        await settle(tester);
        await wait(tester, 10);
        expect(app.places.queries, hasLength(1), reason: name);
        expect(currentPath(tester), '/assistant/places', reason: name);
        expect(dialScreen, findsNothing, reason: name);
        expect(app.calls.createRequests, isEmpty, reason: name);
      }
    });

    testWidgets('cancel and back from an auto-picked place', (tester) async {
      // AC-009 (4): [취소] passes the list and lands on the assistant with the sentence.
      var app = await pumpAutopilotApp(tester, intake: needsPlace);
      await sendText(tester, placeRequest);
      await settle(tester);
      expect(currentPath(tester), '/assistant/dial');
      await tapNow(tester, dialCancel);
      await settle(tester);
      await wait(tester, 10);
      expect(currentPath(tester), '/assistant');
      expect(input(tester).text, placeRequest);
      expect(app.calls.createRequests, isEmpty);

      // AC-009 (5): system back returns to the same list, with no second auto-pick.
      app = await pumpAutopilotApp(tester, intake: needsPlace);
      await sendText(tester, placeRequest);
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));
      await tester.binding.handlePopRoute();
      await settle(tester);
      await wait(tester, 10);
      expect(currentPath(tester), '/assistant/places');
      expect(find.text('파스타 하우스'), findsOneWidget);
      expect(dialScreen, findsNothing);
      expect(app.calls.createRequests, isEmpty);
      expect(app.places.queries, ['강남역 파스타집']);
    });

    testWidgets('edit from an auto-picked place keeps the confirm flow', (
      tester,
    ) async {
      // AC-010 (2)
      final app = await pumpAutopilotApp(tester, intake: needsPlace);
      await sendText(tester, placeRequest);
      await settle(tester);
      await tapNow(tester, dialEdit);
      await settle(tester);
      await wait(tester, 10);
      expect(currentPath(tester), '/assistant/places');
      expect(dialScreen, findsNothing);
      expect(app.calls.createRequests, isEmpty);
      await tapAndSettle(tester, find.text('여기로 전화').first);
      expect(currentPath(tester), '/assistant/plan');
      expect(planCard, findsOneWidget);
      expect(dialScreen, findsNothing);
    });
  });

  group('accessibility and scope (M5)', () {
    Future<void> guidelines(WidgetTester tester, String name) async {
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
      expect(tester.takeException(), isNull, reason: '$name: no overflow');
    }

    testWidgets('autopilot screens meet the accessibility guidelines', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      for (final (size, scale) in [
        (const Size(800, 2400), 1.0),
        (const Size(360, 640), 2.0),
      ]) {
        final label = '${size.width.toInt()}x${size.height.toInt()} @$scale';
        // Counting: one filled button, all three reachable and tappable with big text.
        var app = await pumpAutopilotApp(
          tester,
          intake: ready,
          size: size,
          textScale: scale,
        );
        await sendText(tester, request);
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('라 파스타에 5초 뒤 전화할게요'), findsOneWidget, reason: label);
        await guidelines(tester, 'counting $label');
        // The list builds lazily: bring the buttons into view before counting them.
        await tester.ensureVisible(find.byKey(dialCancel));
        await tester.pump();
        expect(
          find.descendant(of: dialScreen, matching: find.byType(FilledButton)),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: dialScreen,
            matching: find.widgetWithText(FilledButton, '지금 걸기'),
          ),
          findsOneWidget,
        );
        for (final key in [dialNow, dialEdit]) {
          await tester.ensureVisible(find.byKey(key));
          await tester.pump();
          expect(
            find.byKey(key).hitTestable(),
            findsOneWidget,
            reason: '$key $label',
          );
        }
        await tapNow(tester, dialCancel);
        await settle(tester);
        expect(currentPath(tester), '/assistant', reason: label);
        expect(app.calls.createRequests, isEmpty);

        // Paused (left the app), then [수정].
        app = await pumpAutopilotApp(
          tester,
          intake: ready,
          size: size,
          textScale: scale,
        );
        await sendText(tester, request);
        await tester.pump(const Duration(seconds: 1));
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(
          find.text('잠시 멈췄어요. 걸려면 [지금 걸기]를 눌러 주세요.'),
          findsOneWidget,
          reason: label,
        );
        await guidelines(tester, 'paused $label');
        await tapNow(tester, dialEdit);
        await settle(tester);
        expect(currentPath(tester), '/assistant/plan', reason: label);

        // Ready (screen reader), then [지금 걸기].
        app = await pumpAutopilotApp(
          tester,
          intake: ready,
          size: size,
          textScale: scale,
        );
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(accessibleNavigation: true);
        await sendText(tester, request);
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('라 파스타에 전화할 준비가 됐어요'), findsOneWidget, reason: label);
        await guidelines(tester, 'ready $label');
        await tapNow(tester, dialNow);
        expect(app.calls.createRequests, hasLength(1), reason: label);
        await settle(tester);
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue();

        // The settings section.
        await pumpAutopilotApp(
          tester,
          size: size,
          textScale: scale,
          openAssistantFirst: false,
        );
        await pushLocation(tester, '/settings');
        // The settings list builds lazily (settings_screen.dart ListView): scroll the section in.
        const footnote = '어느 방식이든 돈이 들거나 약속을 정하는 일은 통화 중에 먼저 물어봐요.';
        await tester.scrollUntilVisible(
          find.text(footnote),
          200,
          scrollable: find
              .descendant(
                of: find.byType(SettingsScreen),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.pump();
        expect(find.text(footnote), findsOneWidget);
        await guidelines(tester, 'settings $label');
        await tester.ensureVisible(find.byKey(modeConfirm));
        await tester.pump();
        await tester.tap(find.byKey(modeConfirm));
        await tester.pump();
        expect(
          settingsValue(tester).callStartMode,
          CallStartMode.confirm,
          reason: label,
        );
      }
      handle.dispose();
    });
  });
}

/// The tile reads as selected and its radio as checked (merged into the tile's node).
bool _selected(WidgetTester tester, Key key) {
  final flags = _flags(tester, key);
  return flags.isSelected == Tristate.isTrue &&
      flags.isChecked == CheckedState.isTrue;
}

SemanticsFlags _flags(WidgetTester tester, Key key) =>
    tester.getSemantics(find.byKey(key)).getSemanticsData().flagsCollection;
