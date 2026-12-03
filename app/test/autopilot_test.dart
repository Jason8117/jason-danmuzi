// SPEC-AUTOPILOT-001 (자동 진행 / 직접 확인). Only fakes: no real calls, no real external API (epic D-6).
// Countdown blocks move time with `tester.pump(Duration)` only, never `pumpAndSettle`.
import 'dart:async';
import 'dart:ui' show CheckedState, SemanticsFlags, Tristate;

import 'package:callmate/app.dart';
import 'package:callmate/core/clock.dart';
import 'package:callmate/core/config/app_settings.dart';
import 'package:callmate/features/assistant/speech/speech_recognizer.dart';
import 'package:callmate/features/calls/data/calls_repository.dart';
import 'package:callmate/features/calls/presentation/plan_card_screen.dart';
import 'package:callmate/features/places/place_search_screen.dart';
import 'package:callmate/features/settings/settings_screen.dart';
import 'package:callmate/shell/navigation.dart';
import 'package:callmate/shell/place_search.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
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

/// SPEC-CHAT-001: the countdown is a card in the assistant's conversation (SCR-A02 is gone).
Finder get countdownCard => find.byKey(const Key('chat-countdown'));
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
      expect(countdownCard, findsOneWidget);
      expect(planCard, findsNothing);
      await tester.tap(find.byKey(const Key('chat-dial-cancel')));
      await settle(tester);

      await settingsOf(tester).setCallStartMode(CallStartMode.confirm);
      expect(app.preferences.getString('callStartMode'), 'confirm');
    });
  });

  group('intake path (M3)', () {
    // SPEC-CHAT-001: the rest of this group moved to chat_countdown_test.dart (acceptance.md AC-023 table 2).
    testWidgets(
      'a direct /assistant/dial link without a start goes to the assistant',
      (tester) async {
        await pumpAutopilotApp(tester, openAssistantFirst: false);
        appRouter(tester).go('/assistant/dial');
        await settle(tester);
        expect(currentPath(tester), '/');
        expect(countdownCard, findsNothing);
      },
    );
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
        // SPEC-CHAT-001: the countdown parts moved to chat_countdown_test.dart (AC-022).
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
