// SPEC-CHAT-001 countdown card (AC-009 .. AC-013) and the SCR-A02 assertions moved from autopilot_test.dart
// (acceptance.md AC-023 table 2). Only fakes: no real calls, no real external API (epic D-6). Countdown
// blocks move time with `tester.pump(Duration)` only, never `pumpAndSettle`.
import 'dart:async';

import 'package:callmate/core/clock.dart';
import 'package:callmate/core/config/app_settings.dart';
import 'package:callmate/features/assistant/conversation.dart';
import 'package:callmate/features/calls/application/calls_controller.dart';
import 'package:callmate/features/calls/data/calls_repository.dart';
import 'package:callmate/shell/chat_cards.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/shell_support.dart';

const dialNow = Key('chat-dial-now');
const dialEdit = Key('chat-dial-edit');
const dialCancel = Key('chat-dial-cancel');
const countdownCard = Key('chat-countdown');
const paused = '잠시 멈췄어요. 걸려면 [지금 걸기]를 눌러 주세요.';

const acknowledged = <String, Object>{
  'requesterName': '김민수',
  'trustNoticeAcknowledged': true,
};

/// acceptance.md "정해진 초안": the AI's interpretation, a name, an E.164 number from an earlier call.
final readyDraft = IntakeResult.fromJson({
  'draft': {
    'targetName': '라 파스타',
    'phoneNumber': '+8221234567',
    'goal': '금요일 7시 2명 예약',
    'conditions': ['8시도 괜찮아요'],
    'language': 'ko',
  },
  'missing': <String>[],
  'phoneSource': 'history',
  'source': 'llm',
}).draft;

/// [seconds] of countdown in steps of 100 ms (no settle).
Future<void> wait(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 10).round(); i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> tapNow(WidgetTester tester, Key key) async {
  await tester.tap(find.byKey(key));
  for (var i = 0; i < 4; i++) {
    await tester.pump();
  }
}

// ---------------------------------------------------------------------------------------------------------
// Card-level host (M2): the registry's card for the controller's pending entry, without the assistant.

class CardHost {
  CardHost(this.container, this.calls, this.visible, this.busy);
  final ProviderContainer container;
  final CountingCallsRepository calls;
  final ValueNotifier<bool> visible;
  final ValueNotifier<bool> busy;

  ConversationController get conversation =>
      container.read(conversationProvider.notifier);
  ConversationState get state => container.read(conversationProvider);
}

class _HostBody extends ConsumerStatefulWidget {
  const _HostBody(this.visible, this.busy);
  final ValueNotifier<bool> visible;
  final ValueNotifier<bool> busy;

  @override
  ConsumerState<_HostBody> createState() => _HostBodyState();
}

class _HostBodyState extends ConsumerState<_HostBody> {
  ChatCardHandle? handle;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(conversationProvider);
    final view = state.pendingView;
    return ValueListenableBuilder<bool>(
      valueListenable: widget.visible,
      builder: (context, visible, _) => Column(
        children: [
          Expanded(
            child: ListView(
              children: [
                for (final entry in state.entries)
                  Text(switch (entry) {
                    UserSaid(:final text) => text,
                    AssistantSaid(:final text) => text,
                    Summary(:final text) => text,
                    ChatTaskStatus(:final targetName) => 'status:$targetName',
                  }),
              ],
            ),
          ),
          if (visible && view != null)
            Flexible(
              flex: 3,
              child: ref
                  .read(chatCardRegistryProvider)
                  .pending(
                    context,
                    view,
                    ref
                        .read(conversationProvider.notifier)
                        .callbacksFor(
                          view.entry.id,
                          inputBusy: () => widget.busy.value,
                          attach: (h) => handle = h,
                          detach: (h) {
                            if (identical(handle, h)) handle = null;
                          },
                        ),
                  ),
            ),
        ],
      ),
    );
  }
}

Future<CardHost> pumpCard(
  WidgetTester tester, {
  Map<String, Object> prefs = acknowledged,
  AutoDialStart? start,
  void Function(CountingCallsRepository repo)? setup,
  bool busy = false,
}) async {
  await tester.pumpWidget(const SizedBox());
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  SharedPreferences.setMockInitialValues(prefs);
  final preferences = await SharedPreferences.getInstance();
  final calls = CountingCallsRepository(const [])
    ..nextCreated = shellTask('task-9', '라 파스타', status: 'planning');
  setup?.call(calls);
  final container = ProviderContainer(
    retry: (retryCount, error) => null,
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      callsRepositoryProvider.overrideWithValue(calls),
      clockProvider.overrideWithValue(() => shellNow),
    ],
  );
  addTearDown(container.dispose);
  final visible = ValueNotifier(true);
  final inputBusy = ValueNotifier(busy);
  container
      .read(conversationProvider.notifier)
      .show(
        (id, at) => CountdownPrompt(
          id: id,
          createdAt: at,
          start:
              start ??
              AutoDialStart(draft: readyDraft, origin: AutoDialOrigin.intake),
        ),
      );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: _HostBody(visible, inputBusy)),
      ),
    ),
  );
  await tester.pump();
  return CardHost(container, calls, visible, inputBusy);
}

String statusText(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('chat-countdown-status'))).data!;

void main() {
  group('countdown card (M2)', () {
    testWidgets(
      'counts five seconds and starts the same call as the plan card',
      (tester) async {
        final host = await pumpCard(tester);
        expect(find.text('곧 전화할게요'), findsOneWidget);
        expect(statusText(tester), '라 파스타에 5초 뒤 전화할게요');
        for (final text in [
          '라 파스타',
          '02-123-4567',
          '지난번 통화한 번호',
          '금요일 7시 2명 예약',
          '조건: 8시도 괜찮아요',
          '통화 첫마디에 AI 비서라고 밝혀요 · 돈이 드는 일은 먼저 물어요',
        ]) {
          expect(find.text(text), findsOneWidget, reason: text);
        }
        for (var i = 0; i < 49; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          expect(
            host.calls.createRequests,
            isEmpty,
            reason: '${(i + 1) * 100} ms',
          );
        }
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump();
        expect(host.calls.createRequests, hasLength(1));
        expect(
          host.calls.createRequests.single.toJson(),
          newCallRequestFor(
            readyDraft,
            requesterName: '김민수',
            callbackNumber: '',
          ).toJson(),
        );
        expect(host.state.pending, isNull);
        expect(
          host.state.entries.whereType<ChatTaskStatus>().single.taskId,
          'task-9',
        );
        expect(find.text('라 파스타에 전화를 시작했어요'), findsOneWidget);
        await wait(tester, 10);
        expect(host.calls.createRequests, hasLength(1));
      },
    );

    testWidgets('[지금 걸기] sends once; sending disables every button', (
      tester,
    ) async {
      final hold = Completer<void>();
      final host = await pumpCard(tester, setup: (r) => r.hold = hold);
      await wait(tester, 2);
      await tapNow(tester, dialNow);
      expect(host.calls.createRequests, hasLength(1));
      expect(statusText(tester), '라 파스타에 전화를 걸고 있어요');
      for (final key in [dialNow, dialEdit, dialCancel]) {
        expect(
          tester.widget<ButtonStyleButton>(find.byKey(key)).onPressed,
          isNull,
          reason: '$key',
        );
      }
      expect(
        find.descendant(
          of: find.byKey(countdownCard),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(dialNow), warnIfMissed: false);
      await wait(tester, 10);
      expect(host.calls.createRequests, hasLength(1));
      hold.complete();
      await tester.pump();
      await tester.pump();
      expect(host.calls.createRequests, hasLength(1));
      expect(host.state.entries.whereType<ChatTaskStatus>(), hasLength(1));
    });

    testWidgets('a result after the card is gone still lands, once', (
      tester,
    ) async {
      for (final viaZero in [false, true]) {
        final hold = Completer<void>();
        final host = await pumpCard(tester, setup: (r) => r.hold = hold);
        if (viaZero) {
          await wait(tester, 5);
        } else {
          await wait(tester, 1);
          await tapNow(tester, dialNow);
        }
        expect(
          host.calls.createRequests,
          hasLength(1),
          reason: 'zero=$viaZero',
        );
        // The card leaves the screen while the request is out.
        host.visible.value = false;
        await tester.pump();
        expect(find.byKey(countdownCard), findsNothing);
        hold.complete();
        await tester.pump();
        await tester.pump();
        expect(host.state.pending, isNull, reason: 'zero=$viaZero');
        expect(host.state.entries.whereType<ChatTaskStatus>(), hasLength(1));
        host.visible.value = true;
        await tester.pump();
        expect(find.byKey(dialNow), findsNothing);
        expect(host.calls.createRequests, hasLength(1));
      }
    });

    testWidgets('drawn again before sending, the card starts paused', (
      tester,
    ) async {
      final host = await pumpCard(tester);
      await wait(tester, 2);
      host.visible.value = false;
      await tester.pump();
      host.visible.value = true;
      await tester.pump();
      await tester.pump();
      expect(statusText(tester), paused);
      await wait(tester, 10);
      expect(host.calls.createRequests, isEmpty);
      // While sending, the card drawn again shows the sending state and sends nothing more.
      final hold = Completer<void>();
      host.calls.hold = hold;
      await tapNow(tester, dialNow);
      host.visible.value = false;
      await tester.pump();
      host.visible.value = true;
      await tester.pump();
      expect(statusText(tester), '라 파스타에 전화를 걸고 있어요');
      await tester.tap(find.byKey(dialNow), warnIfMissed: false);
      await tester.pump();
      expect(host.calls.createRequests, hasLength(1));
      hold.complete();
      await tester.pump();
    });

    testWidgets('the sending mark lets one request through per card', (
      tester,
    ) async {
      final host = await pumpCard(tester, busy: true);
      final id = host.state.pending!.id;
      expect(host.conversation.beginStart('other'), isFalse);
      expect(host.conversation.beginStart(id), isTrue);
      expect(
        host.conversation.beginStart(id),
        isFalse,
        reason: 'already sending',
      );
      expect(host.state.sending, isTrue);
      // A move-on while sending keeps the card.
      host.conversation.moveOn();
      expect(host.state.pending?.id, id);
      host.conversation.finishStart(id, const ChatStartFailed('x'));
      expect(host.conversation.beginStart(host.state.pending!.id), isTrue);
    });

    testWidgets('a busy input opens the card paused', (tester) async {
      final host = await pumpCard(tester, busy: true);
      expect(statusText(tester), paused);
      await wait(tester, 10);
      expect(host.calls.createRequests, isEmpty);
    });

    testWidgets('cancel and edit create nothing and leave no counting text', (
      tester,
    ) async {
      var host = await pumpCard(tester);
      await wait(tester, 2);
      await tapNow(tester, dialCancel);
      await wait(tester, 10);
      expect(host.calls.createRequests, isEmpty);
      expect(host.state.pending, isNull);
      expect(find.text('취소했어요. 전화는 걸지 않았어요'), findsOneWidget);
      expect(find.textContaining('초 뒤 전화할게요'), findsNothing);

      host = await pumpCard(tester);
      await wait(tester, 2);
      await tapNow(tester, dialEdit);
      await wait(tester, 10);
      expect(host.calls.createRequests, isEmpty);
      expect(host.state.pending, isA<ConfirmPrompt>());
      expect((host.state.pending! as ConfirmPrompt).draft, same(readyDraft));

      // From a place: the same search again, without auto-pick.
      final placeStart = PlaceSearchStart(
        draft: readyDraft,
        requestText: '강남역 파스타집',
        keyword: '강남역 파스타집',
        nearby: false,
        keywordFrom: PlaceKeywordFrom.served,
      );
      host = await pumpCard(tester);
      host.conversation.show(
        (id, at) => CountdownPrompt(
          id: id,
          createdAt: at,
          start: AutoDialStart(
            draft: readyDraft,
            origin: AutoDialOrigin.place,
            placeAddress: '서울 강남구 테헤란로 12',
          ),
          placeStart: placeStart,
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('서울 강남구 테헤란로 12'), findsOneWidget);
      await tapNow(tester, dialEdit);
      final next = host.state.pending! as PlacesPrompt;
      expect(next.start, same(placeStart));
      expect(next.autoPick, isFalse);
    });

    testWidgets('a sheet or dialog over the card pauses it for good', (
      tester,
    ) async {
      for (final sheet in [false, true]) {
        final host = await pumpCard(tester);
        await wait(tester, 2);
        final context = tester.element(find.byKey(countdownCard));
        if (sheet) {
          showModalBottomSheet<void>(
            context: context,
            builder: (_) => const Text('시트'),
          );
        } else {
          showDialog<void>(context: context, builder: (_) => const Text('창'));
        }
        await wait(tester, 10);
        expect(host.calls.createRequests, isEmpty, reason: 'sheet=$sheet');
        Navigator.of(tester.element(find.text(sheet ? '시트' : '창'))).pop();
        await wait(tester, 10);
        expect(statusText(tester), paused, reason: 'sheet=$sheet');
        expect(host.calls.createRequests, isEmpty, reason: 'sheet=$sheet');
      }
    });

    testWidgets('leaving the app stops the countdown for good', (tester) async {
      for (final state in [
        AppLifecycleState.paused,
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
      ]) {
        final host = await pumpCard(tester);
        await wait(tester, 2);
        tester.binding.handleAppLifecycleStateChanged(state);
        await wait(tester, 10);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await wait(tester, 10);
        expect(statusText(tester), paused, reason: '$state');
        expect(host.calls.createRequests, isEmpty, reason: '$state');
        await tapNow(tester, dialNow);
        expect(host.calls.createRequests, hasLength(1), reason: '$state');
      }
    });

    testWidgets('screen readers wait for a tap; reduced motion still counts', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      tester.takeAnnouncements();
      var host = await pumpCard(tester);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      await tester.pump();
      expect(statusText(tester), '라 파스타에 전화할 준비가 됐어요');
      expect(find.textContaining('초 뒤 전화할게요'), findsNothing);
      await wait(tester, 10);
      expect(host.calls.createRequests, isEmpty);
      final said = tester
          .takeAnnouncements()
          .where((a) => a.message.contains('라 파스타'))
          .map((a) => a.message);
      expect(said, ['라 파스타에 전화할 준비가 됐어요']);
      await tapNow(tester, dialNow);
      expect(host.calls.createRequests, hasLength(1));

      // Turned on while counting (off → on): ready, the time left is dropped.
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      host = await pumpCard(tester);
      await wait(tester, 2);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      await tester.pump();
      await tester.pump();
      expect(statusText(tester), '라 파스타에 전화할 준비가 됐어요');
      await wait(tester, 10);
      expect(host.calls.createRequests, isEmpty);

      // A spoken "걸어" counts even with the reader on, and other changes do not turn it back.
      final handle =
          (tester.state(find.byType(_HostBody)) as _HostBodyState).handle!;
      handle.apply(const ChatStart());
      await tester.pump();
      expect(statusText(tester), '라 파스타에 5초 뒤 전화할게요');
      // Another MediaQuery dependency changes (reduced motion), the reader stays on.
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(
            accessibleNavigation: true,
            disableAnimations: true,
          );
      await tester.pump();
      await tester.pump();
      await wait(tester, 4.9);
      expect(host.calls.createRequests, isEmpty);
      expect(statusText(tester), contains('초 뒤 전화할게요'));
      await wait(tester, 0.2);
      await tester.pump();
      expect(host.calls.createRequests, hasLength(1));
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();

      // Reduced motion: no moving ring, it still counts.
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      host = await pumpCard(tester);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      await tester.pump();
      for (var s = 0; s < 4; s++) {
        expect(
          find.descendant(
            of: find.byKey(countdownCard),
            matching: find.byType(CircularProgressIndicator),
          ),
          findsNothing,
        );
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(host.calls.createRequests, hasLength(1));
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
    });

    testWidgets(
      'one polite announcement when the card opens, none per second',
      (tester) async {
        tester.takeAnnouncements();
        await pumpCard(tester);
        await wait(tester, 4);
        final said = tester
            .takeAnnouncements()
            .where((a) => a.message.contains('라 파스타'))
            .toList();
        expect(said.map((a) => a.message), ['라 파스타에 5초 뒤 전화할게요']);
        expect(said.single.assertiveness, Assertiveness.polite);
        await wait(tester, 2);
      },
    );

    testWidgets('the first call waits for the trust notice', (tester) async {
      const firstCall = {'requesterName': '김민수'};
      var host = await pumpCard(tester, prefs: firstCall);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('전화하기 전에 알려 드려요'), findsOneWidget);
      await wait(tester, 10);
      expect(host.calls.createRequests, isEmpty);
      await tester.tap(find.text('확인했어요'));
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      expect(statusText(tester), '라 파스타에 5초 뒤 전화할게요');
      await wait(tester, 5);
      await tester.pump();
      expect(host.calls.createRequests, hasLength(1));

      // Closed without [확인했어요]: paused; [지금 걸기] shows the notice again, sends only after it.
      host = await pumpCard(tester, prefs: firstCall);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 400));
      await wait(tester, 10);
      expect(statusText(tester), paused);
      expect(host.calls.createRequests, isEmpty);
      await tapNow(tester, dialNow);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('전화하기 전에 알려 드려요'), findsOneWidget);
      expect(host.calls.createRequests, isEmpty);
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 400));
      expect(host.calls.createRequests, isEmpty);
      await tapNow(tester, dialNow);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('확인했어요'));
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      expect(host.calls.createRequests, hasLength(1));
      expect(
        host.container.read(settingsProvider).trustNoticeAcknowledged,
        isTrue,
      );
    });

    testWidgets('a failed start falls back to the confirm card, never resent', (
      tester,
    ) async {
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
        final host = await pumpCard(
          tester,
          setup: (r) => r.createError = error,
        );
        await wait(tester, 5);
        await tester.pump();
        expect(host.calls.createRequests, hasLength(1), reason: '$error');
        expect(
          find.text(describeError(error)),
          findsOneWidget,
          reason: '$error',
        );
        final pending = host.state.pending;
        expect(pending, isA<ConfirmPrompt>(), reason: '$error');
        expect((pending! as ConfirmPrompt).draft, same(readyDraft));
        expect(
          host.state.phoneError,
          error is ApiException && error.code == 'blocked_number'
              ? describeError(error)
              : isNull,
        );
        await wait(tester, 10);
        expect(host.calls.createRequests, hasLength(1), reason: '$error');
      }
    });

    testWidgets('no answer: "may have called", one list refresh, no retry', (
      tester,
    ) async {
      final host = await pumpCard(
        tester,
        setup: (r) =>
            r.createError = const ApiException('network', 'Request timed out'),
      );
      // Let the first list load settle before counting refreshes.
      host.container.read(callsControllerProvider);
      await tester.pump();
      await tester.pump();
      final before = host.calls.listCalls;
      await wait(tester, 5);
      await tester.pump();
      await tester.pump();
      expect(host.calls.createRequests, hasLength(1));
      expect(find.text('전화가 걸렸을 수도 있어요. 업무 탭에서 먼저 확인해 주세요'), findsOneWidget);
      expect(host.calls.listCalls, before + 1);
      await wait(tester, 30);
      expect(host.calls.createRequests, hasLength(1));
    });
  });
}
