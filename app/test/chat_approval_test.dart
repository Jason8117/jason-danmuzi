// SPEC-CHAT-002 in-call approvals in the conversation: the slot and its order (AC-001, AC-002), buttons and
// summaries (AC-003, AC-004), spoken commands (AC-005 .. AC-007), what is stored (AC-014), the amount chip
// (AC-019) and announcements (AC-017). Only fakes: no real calls (epic D-6).
import 'dart:async';

import 'package:callmate/app.dart';
import 'package:callmate/core/chat/device_conversation_store.dart';
import 'package:callmate/core/clock.dart';
import 'package:callmate/core/config/app_settings.dart';
import 'package:callmate/features/assistant/chat_thread.dart';
import 'package:callmate/features/assistant/conversation.dart';
import 'package:callmate/features/assistant/speech/speech_recognizer.dart';
import 'package:callmate/features/calls/data/calls_repository.dart';
import 'package:callmate/features/calls/presentation/approval_listener.dart';
import 'package:callmate/features/calls/presentation/chat/chat_approval_card.dart';
import 'package:callmate/features/calls/presentation/chat/countdown_card.dart';
import 'package:callmate/shell/navigation.dart';
import 'package:callmate/shell/place_search.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart' show AppTheme;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_location_reader.dart';
import 'support/fake_places_repository.dart';
import 'support/fake_speech_recognizer.dart';
import 'support/shell_support.dart';

const field = Key('home-intake-field');
const send = Key('home-intake-send');
const mic = Key('chat-mic');
const approvalCard = Key('chat-approval');
const question = '예약금 1만 원 결제가 필요합니다. 진행할까요?';
const paused = '잠시 멈췄어요. 걸려면 [지금 걸기]를 눌러 주세요.';

const named = <String, Object>{
  'requesterName': '김민수',
  'trustNoticeAcknowledged': true,
  'androidSpeechServiceNoticeAcknowledged': true,
};
const confirmMode = <String, Object>{...named, 'callStartMode': 'confirm'};
const autoMode = <String, Object>{...named, 'callStartMode': 'auto'};

const askBack = '승인 요청에는 [거절]이나 [승인]으로 답해 주세요';
const movedToField = '조건 칸에 옮겼어요. [승인]이나 [거절]을 눌러 주세요';
const answeredYes = '승인 요청에 답했어요(승인)';
const answeredNo = '승인 요청에 답했어요(거절)';
const expiredLine = '승인 요청에 답하지 않아 거절됐어요';
const tooSoon = '방금 온 승인 요청이에요. 카드를 확인하고 다시 말해 주세요';
const changed = '새 승인 요청이 왔어요. 카드를 확인하고 다시 말해 주세요';
const tooMany = '승인 요청이 여러 개예요. 카드의 [승인]을 눌러 주세요';
const alreadySending = '이미 답을 보내고 있어요';

/// A real server, so a ready draft counts down in auto mode.
class ApprovalCalls extends CountingCallsRepository {
  ApprovalCalls(super.tasks);

  /// SPEC-SRV-002: what `/v1/config` lists; none keeps the old-server behaviour of these tests.
  Set<String> features = const {};

  @override
  Future<ServerInfo> serverInfo() async => ServerInfo(
    provider: 'kat',
    realCalls: true,
    brain: 'openai',
    features: features,
  );
}

class ApprovalApp {
  ApprovalApp(this.calls, this.preferences, this.speech, this.places);
  final ApprovalCalls calls;
  final SharedPreferences preferences;
  final FakeSpeechRecognizer speech;
  final FakePlacesRepository places;
}

/// The stored record holding the status lines of [chatTasks] (they are "chat tasks").
Map<String, Object> withChat(
  List<String> chatTasks, {
  Map<String, Object> base = confirmMode,
}) => {
  ...base,
  if (chatTasks.isNotEmpty) ...{
    localProfileIdKey: 'mine',
    '${chatHistoryKeyPrefix}mine': encodeChatRecord('mine', [
      for (final id in chatTasks)
        ChatTaskStatus(
          id: 'status-$id',
          createdAt: shellNow,
          taskId: id,
          targetName: nameOf(id),
        ),
    ]),
  },
};

String nameOf(String taskId) => switch (taskId) {
  'task-1' => '라 파스타',
  'task-2' => '봉골레 키친',
  _ => '곳 $taskId',
};

/// An approval as the server sends it; times are relative to the real clock (the card counts in real time).
Map<String, dynamic> approval(
  String id, {
  String text = question,
  int requestedSecond = 0,
  int seconds = 60,
  String status = 'pending',
  int? amountWon,
}) {
  final now = DateTime.now().toUtc();
  // SPEC-SRV-001 REQ-016: the amount chip reads the server's amountWon; the default question carries 10,000.
  final won = amountWon ?? (text == question ? 10000 : null);
  return {
    'id': id,
    'question': text,
    'status': status,
    // SPEC-AGENT-001 D-D: an approval with no kind is button-only now; these voice tests use a kind voice may
    // approve (the no-kind rule is pinned in chat_approval_rules_test.dart).
    'kind': 'booking_confirm',
    'amountWon': ?won,
    'requestedAt': now
        .add(Duration(seconds: requestedSecond))
        .toIso8601String(),
    'expiresAt': now.add(Duration(seconds: seconds)).toIso8601String(),
  };
}

Map<String, dynamic> taskWith(
  String id, {
  List<Map<String, dynamic>> approvals = const [],
  String status = 'in_progress',
}) => shellTaskJson(id, nameOf(id), approvals: approvals, status: status);

Future<ApprovalApp> pumpApprovals(
  WidgetTester tester, {
  List<CallTask> tasks = const [],
  List<String> chatTasks = const ['task-1'],
  Map<String, Object> base = confirmMode,
  IntakeResult? intake,
  FakeSpeechRecognizer? speech,
  FakePlacesRepository? places,
  Set<String> features = const {},
  Size size = const Size(800, 2400),
  double textScale = 1,
  bool open = true,
}) async {
  await tester.pumpWidget(const SizedBox());
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  SharedPreferences.setMockInitialValues(withChat(chatTasks, base: base));
  final preferences = await SharedPreferences.getInstance();
  final calls = ApprovalCalls(tasks)
    ..features = features
    ..intakeResult = intake
    ..nextCreated = shellTask('task-9', '라 파스타', status: 'planning');
  final recognizer = speech ?? FakeSpeechRecognizer();
  final placesRepo = places ?? FakePlacesRepository();
  await tester.pumpWidget(
    ProviderScope(
      retry: (retryCount, error) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        callsRepositoryProvider.overrideWithValue(calls),
        placesRepositoryProvider.overrideWithValue(placesRepo),
        locationReaderProvider.overrideWithValue(FakeLocationReader()),
        clockProvider.overrideWithValue(() => shellNow),
        speechRecognizerProvider.overrideWithValue(recognizer),
      ],
      child: const CallMateApp(),
    ),
  );
  await settle(tester);
  // SPEC-CHAT-003: the conversation is the first tab; "not open" means another tab (the tasks tab) is selected.
  if (open) {
    await openChat(tester);
  } else {
    await tester.tap(find.byKey(tabTasks).hitTestable());
    await settle(tester);
  }
  return ApprovalApp(calls, preferences, recognizer, placesRepo);
}

Future<void> openChat(WidgetTester tester) async {
  openAssistant(appRouter(tester), text: true);
  await settle(tester);
}

Future<void> closeChat(WidgetTester tester) async {
  await tester.tap(find.byKey(tabTasks).hitTestable());
  await settle(tester);
}

/// Sends a snapshot of [task] over the live channel and draws one frame.
Future<void> emit(
  ApprovalApp app,
  WidgetTester tester,
  Map<String, dynamic> task,
) async {
  app.calls.live.emit({'type': 'task.updated', 'task': task});
  await tester.pump();
}

/// Types [text] and sends it; [wait] frames without moving time much.
Future<void> sendText(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(field), text);
  await tester.pump();
  await tester.tap(find.byKey(send));
  for (var i = 0; i < 6; i++) {
    await tester.pump();
  }
}

/// [seconds] in steps of 100 ms (no settle, so a countdown keeps its pace).
Future<void> wait(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 10).round(); i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> tapNow(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  for (var i = 0; i < 4; i++) {
    await tester.pump();
  }
}

Finder inCard(Finder finder) =>
    find.descendant(of: find.byKey(approvalCard), matching: finder);

Finder get approveButton => inCard(find.widgetWithText(FilledButton, '승인'));
Finder get rejectButton => inCard(find.widgetWithText(OutlinedButton, '거절'));
Finder get conditionField => inCard(find.byType(TextField));

String conditionText(WidgetTester tester) =>
    tester.widget<TextField>(conditionField).controller!.text;

Finder get countdownCard => find.byType(ChatCountdownCard);

/// The conversation records on the device, joined (SPEC-CHAT-004 "저장 값").
String chatValues(SharedPreferences prefs) => [
  for (final key in prefs.getKeys())
    if (key.startsWith(chatHistoryKeyPrefix)) '${prefs.get(key)}',
].join('\n');

/// A chat task on a call with one approval shown for [shownFor] (the 2-second rule passed).
Future<ApprovalApp> pumpWithApproval(
  WidgetTester tester, {
  String id = 'approval-1',
  String text = question,
  Duration shownFor = const Duration(seconds: 3),
  FakeSpeechRecognizer? speech,
  Set<String> features = const {},
  String? kind,
  int? amountWon,
}) async {
  final app = await pumpApprovals(
    tester,
    tasks: [shellTask('task-1', '라 파스타')],
    speech: speech,
    features: features,
  );
  await emit(
    app,
    tester,
    taskWith(
      'task-1',
      approvals: [
        {...approval(id, text: text, amountWon: amountWon), 'kind': ?kind},
      ],
    ),
  );
  await tester.pump(shownFor);
  return app;
}

/// Listens (the microphone button) and lets the fake recognizer play its next script.
Future<void> speak(WidgetTester tester) async {
  await tester.tap(find.byKey(mic));
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pump();
}

List<StoredChatEntry> chatEntries(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(CallMateApp)))
        .read(conversationProvider)
        .entries;

/// How many times the assistant said [text].
int assistantSaid(WidgetTester tester, String text) =>
    chatEntries(tester)
        .whereType<AssistantSaid>()
        .where((e) => e.text == text)
        .length;

/// Whether [text] is a user line.
bool userSaid(WidgetTester tester, String text) =>
    chatEntries(tester).whereType<UserSaid>().any((e) => e.text == text);

/// Types and sends with the keyboard's send action (a banner may cover the send button).
Future<void> submitText(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(field), text);
  await tester.pump();
  await tester.testTextInput.receiveAction(TextInputAction.send);
  for (var i = 0; i < 6; i++) {
    await tester.pump();
  }
}

Future<void> answerBanner(WidgetTester tester) async {
  await tester.tap(find.text('답하기'));
  await settle(tester);
}

bool get assistantOpen =>
    find.byKey(const Key('assistant-screen')).evaluate().isNotEmpty;

void main() {
  group('the approval card in the slot (AC-001, AC-002)', () {
    testWidgets('AC-001: a chat task\'s approval shows the whole card', (
      tester,
    ) async {
      await pumpWithApproval(tester);
      final slot = find.byKey(const Key('chat-pending-slot'));
      expect(
        find.descendant(of: slot, matching: find.byKey(approvalCard)),
        findsOneWidget,
      );
      for (final text in [
        '라 파스타 통화',
        '상대방이 기다리고 있어요',
        question,
        '응답이 없으면 진행하지 않는 것으로 처리돼요.',
        '조건 덧붙이기 (선택)',
        '거절',
        '승인',
        '1만 원까지만',
        ...kApprovalQuickReplies,
      ]) {
        expect(inCard(find.text(text)), findsOneWidget, reason: text);
      }
      expect(inCard(find.byType(ActionChip)), findsNWidgets(4));
      expect(
        inCard(find.byKey(const Key('chat-approval-detail'))),
        findsOneWidget,
      );
      expect(inCard(find.textContaining(RegExp(r'^\d+초$'))), findsOneWidget);
      expect(find.byKey(const Key('chat-approval-queue')), findsNothing);
    });

    testWidgets(
      'AC-001: oldest first, one waiting line; the next comes when it ends',
      (tester) async {
        final app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타'), shellTask('task-2', '봉골레 키친')],
          chatTasks: const ['task-1', 'task-2'],
        );
        app.calls.live.emit({
          'type': 'snapshot',
          'tasks': [
            taskWith(
              'task-2',
              approvals: [approval('approval-2', requestedSecond: 5)],
            ),
            taskWith(
              'task-1',
              approvals: [approval('approval-1', requestedSecond: 1)],
            ),
          ],
        });
        await tester.pump();
        expect(inCard(find.text('라 파스타 통화')), findsOneWidget);
        expect(find.text('다른 승인 요청 1개가 기다려요'), findsOneWidget);
        // A condition for the first one never reaches the second (the card is keyed by the approval ID).
        await tester.enterText(conditionField, '카드 말고 현장 결제로');
        await tester.pump();
        await emit(
          app,
          tester,
          taskWith(
            'task-1',
            approvals: [approval('approval-1', status: 'approved')],
          ),
        );
        await tester.pump();
        expect(inCard(find.text('봉골레 키친 통화')), findsOneWidget);
        expect(find.text('다른 승인 요청 1개가 기다려요'), findsNothing);
        expect(conditionText(tester), isEmpty);
        await tapNow(tester, approveButton);
        expect(app.calls.decisions.single.comment, isNull);
        expect(app.calls.decisions.single.approvalId, 'approval-2');
      },
    );

    testWidgets(
      'AC-001: another task\'s approval does not come by itself (OD-4 (A))',
      (tester) async {
        await pumpApprovals(tester, tasks: mixedTasks(), chatTasks: const []);
        expect(find.byKey(approvalCard), findsNothing);
        expect(find.byKey(const Key('chat-thread')), findsNothing);
      },
    );

    testWidgets('AC-001: answered elsewhere, the card goes', (tester) async {
      final app = await pumpWithApproval(tester);
      await emit(
        app,
        tester,
        taskWith(
          'task-1',
          approvals: [approval('approval-1', status: 'rejected')],
        ),
      );
      await tester.pump();
      expect(find.byKey(approvalCard), findsNothing);
    });

    testWidgets(
      'AC-002: a counting countdown stops; it comes back paused and never counts by itself',
      (tester) async {
        final app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타')],
          base: autoMode,
          intake: readyIntake(),
        );
        await sendText(tester, '라 파스타 금요일 7시 예약해 줘');
        await wait(tester, 2);
        expect(countdownCard, findsOneWidget);
        await emit(
          app,
          tester,
          taskWith('task-1', approvals: [approval('approval-1')]),
        );
        await tester.pump();
        expect(find.byKey(approvalCard), findsOneWidget);
        expect(countdownCard, findsNothing);
        await wait(tester, 10);
        expect(app.calls.createRequests, isEmpty);
        await tapNow(tester, rejectButton);
        await tester.pump();
        expect(find.byKey(approvalCard), findsNothing);
        expect(find.text(paused), findsOneWidget);
        await wait(tester, 10);
        expect(app.calls.createRequests, isEmpty);
        await tapNow(tester, find.byKey(const Key('chat-dial-now')));
        await wait(tester, 1);
        expect(app.calls.createRequests, hasLength(1));
      },
    );

    testWidgets(
      'AC-002: a countdown made under the approval card starts paused',
      (tester) async {
        final hold = Completer<void>();
        final app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타')],
          base: autoMode,
          intake: readyIntake(),
        );
        app.calls.intakeHold = hold;
        await sendText(tester, '라 파스타 금요일 7시 예약해 줘');
        await emit(
          app,
          tester,
          taskWith('task-1', approvals: [approval('approval-1')]),
        );
        hold.complete();
        await wait(tester, 1);
        expect(countdownCard, findsNothing);
        expect(find.byKey(approvalCard), findsOneWidget);
        await wait(tester, 20);
        await tapNow(tester, rejectButton);
        await tester.pump();
        expect(countdownCard, findsOneWidget);
        expect(find.text(paused), findsOneWidget);
        await wait(tester, 10);
        expect(app.calls.createRequests, isEmpty);
        await tapNow(tester, find.byKey(const Key('chat-dial-now')));
        await wait(tester, 1);
        expect(app.calls.createRequests, hasLength(1));
      },
    );

    testWidgets(
      'AC-002: a place card made under the approval card never searches or picks',
      (tester) async {
        final hold = Completer<void>();
        final app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타')],
          base: autoMode,
          intake: const IntakeResult(
            draft: PlanDraft(goal: '금요일 7시 2명 예약', source: IntakeSource.llm),
            missing: ['phoneNumber'],
            placeQuery: '강남역 파스타집',
          ),
        );
        app.calls.intakeHold = hold;
        await sendText(tester, '강남역 근처 파스타집 금요일 7시 2명 예약해 줘');
        await emit(
          app,
          tester,
          taskWith('task-1', approvals: [approval('approval-1')]),
        );
        hold.complete();
        await wait(tester, 1);
        expect(find.byKey(const Key('chat-places')), findsNothing);
        await wait(tester, 20);
        await tapNow(tester, rejectButton);
        await tester.pump();
        expect(find.byKey(const Key('chat-places')), findsOneWidget);
        expect(find.text('다시 찾기'), findsOneWidget);
        await wait(tester, 10);
        expect(app.places.searchCalls, isEmpty);
        expect(countdownCard, findsNothing);
        expect(app.calls.createRequests, isEmpty);
      },
    );

    testWidgets(
      'AC-002: a create request out when the approval comes still lands',
      (tester) async {
        final app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타')],
          intake: readyIntake(),
        );
        await sendText(tester, '라 파스타 금요일 7시 예약해 줘');
        await settle(tester);
        final hold = Completer<void>();
        app.calls.hold = hold;
        await tapNow(tester, find.byKey(const Key('chat-confirm-start')));
        await emit(
          app,
          tester,
          taskWith('task-1', approvals: [approval('approval-1')]),
        );
        hold.complete();
        await wait(tester, 1);
        expect(app.calls.createRequests, hasLength(1));
        expect(find.byKey(const Key('chat-task-task-9')), findsOneWidget);
        expect(find.byKey(approvalCard), findsOneWidget);
      },
    );

    // Owner web review 2026-11-30: at 1456x839 the card was drawn at the top of the chat area with an empty
    // gap above the input. The slot must be only as tall as the card and sit right on the input row.
    for (final size in const [Size(1456, 839), Size(800, 2400)]) {
      testWidgets(
        'web review: the card sits right above the input, sized to itself ($size)',
        (tester) async {
          final app = await pumpApprovals(
            tester,
            tasks: [shellTask('task-1', '라 파스타')],
            size: size,
          );
          await emit(
            app,
            tester,
            taskWith('task-1', approvals: [approval('approval-1')]),
          );
          await settle(tester);
          final slot = tester.getRect(
            find.byKey(const Key('chat-pending-slot')),
          );
          final card = tester.getRect(find.byKey(approvalCard));
          final input = tester.getRect(find.byType(ChatInputArea));
          expect(
            input.top - card.bottom,
            lessThan(1),
            reason: 'no gap between the card and the input row',
          );
          expect(slot.height - card.height, lessThan(1), reason: 'slot $slot');
          expect(
            slot.height + input.height,
            lessThanOrEqualTo(size.height * 0.85 + 1),
          );
        },
      );
    }

    // Owner decision 2026-11-30: the status chip over the input only while something is going on.
    testWidgets(
      'web review: the status chip shows only while listening or sending',
      (tester) async {
        const chip = Key('assistant-status-chip');
        String chipLabel() => tester
            .widget<Text>(
              find.descendant(
                of: find.byKey(chip),
                matching: find.byType(Text),
              ),
            )
            .data!;
        final app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타')],
          intake: readyIntake(),
        );
        expect(find.byKey(const Key('chat-thread')), findsOneWidget);
        expect(find.byKey(const Key('assistant-orb')), findsOneWidget);
        expect(find.byKey(chip), findsNothing);
        expect(find.text('기다리고 있어요'), findsNothing);

        final hold = Completer<void>();
        app.calls.intakeHold = hold;
        await sendText(tester, '라 파스타 금요일 7시 예약해 줘');
        expect(chipLabel(), '처리하고 있어요');
        hold.complete();
        await settle(tester);
        expect(find.byKey(chip), findsNothing);

        await speak(tester);
        expect(chipLabel(), '듣고 있어요');
      },
    );
  });

  group('buttons, summaries and expiry (AC-003, AC-004)', () {
    testWidgets('AC-003: a chip, then [승인]; [거절] with nothing', (tester) async {
      var app = await pumpWithApproval(tester);
      await tapNow(tester, inCard(find.text(kApprovalQuickReplies.first)));
      await tapNow(tester, approveButton);
      await tester.pump();
      expect(app.calls.decisions.single.approve, isTrue);
      expect(app.calls.decisions.single.comment, kApprovalQuickReplies.first);
      expect(find.text(answeredYes), findsOneWidget);
      expect(find.byKey(approvalCard), findsNothing);

      app = await pumpWithApproval(tester);
      await tapNow(tester, rejectButton);
      await tester.pump();
      expect(app.calls.decisions.single.approve, isFalse);
      expect(app.calls.decisions.single.comment, isNull);
      expect(find.text(answeredNo), findsOneWidget);
    });

    testWidgets(
      'AC-003: everything is disabled while sending; a second tap sends nothing',
      (tester) async {
        final app = await pumpWithApproval(tester);
        final hold = Completer<void>();
        app.calls.hold = hold;
        await tapNow(tester, approveButton);
        expect(tester.widget<OutlinedButton>(rejectButton).onPressed, isNull);
        expect(tester.widget<TextField>(conditionField).enabled, isFalse);
        await tester.tap(rejectButton, warnIfMissed: false);
        await tester.pump();
        hold.complete();
        await tester.pump();
        await tester.pump();
        expect(app.calls.decisions, hasLength(1));
        expect(find.text(answeredYes), findsOneWidget);
      },
    );

    testWidgets('AC-003: a 409 keeps the card and the condition; no summary', (
      tester,
    ) async {
      final app = await pumpWithApproval(tester);
      app.calls.decideError = const ApiException(
        'approval_closed',
        'This approval is no longer pending',
        statusCode: 409,
      );
      await tester.enterText(conditionField, '다른 시간도 물어봐 주세요');
      await tester.pump();
      await tapNow(tester, approveButton);
      await tester.pump();
      expect(find.byKey(approvalCard), findsOneWidget);
      expect(conditionText(tester), '다른 시간도 물어봐 주세요');
      expect(find.text(answeredYes), findsNothing);
    });

    // Sync audit 1 S1: the answer reaches the server after the assistant closed; its summary must still be
    // recorded once, through the conversation controller rather than the closed screen's `ref`.
    Future<void> closeWhileSending(
      WidgetTester tester,
      ApprovalApp app,
      Completer<void> hold,
      Finder closer,
    ) async {
      await tester.tap(closer);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(assistantOpen, isFalse);
      hold.complete();
      await settle(tester);
    }

    int summaries(WidgetTester tester, SummaryKind kind) =>
        chatEntries(tester)
            .whereType<Summary>()
            .where((s) => s.template == kind)
            .length;

    testWidgets(
      'audit S1: closing the assistant while [승인] is sent keeps one summary, no error',
      (tester) async {
        final app = await pumpWithApproval(tester);
        final hold = Completer<void>();
        app.calls.hold = hold;
        await tapNow(tester, approveButton);
        await closeWhileSending(tester, app, hold, find.byKey(tabTasks));
        expect(tester.takeException(), isNull);
        expect(app.calls.decisions, hasLength(1));
        expect(summaries(tester, SummaryKind.approvalApproved), 1);
        expect(
          chatValues(app.preferences).contains('approvalApproved'),
          isTrue,
        );
        await openChat(tester);
        expect(find.text(answeredYes), findsOneWidget);
      },
    );

    testWidgets(
      'audit S1: closing the assistant while a spoken "승인" is sent keeps the summary and its echo',
      (tester) async {
        final app = await pumpWithApproval(tester);
        final hold = Completer<void>();
        app.calls.hold = hold;
        await sendText(tester, '승인');
        await closeWhileSending(tester, app, hold, find.byKey(tabTasks));
        expect(tester.takeException(), isNull);
        expect(app.calls.decisions.single.approve, isTrue);
        expect(summaries(tester, SummaryKind.approvalApproved), 1);
        final state = ProviderScope.containerOf(
          tester.element(find.byType(CallMateApp)),
        ).read(conversationProvider);
        expect(state.spokenEchoes.values, ['말로 승인했어요: 라 파스타 — $question']);
      },
    );

    testWidgets(
      'audit S1: [자세히 보기] while [거절] is sent keeps one summary, no error',
      (tester) async {
        final app = await pumpWithApproval(tester);
        final hold = Completer<void>();
        app.calls.hold = hold;
        await tapNow(tester, rejectButton);
        await closeWhileSending(
          tester,
          app,
          hold,
          inCard(find.byKey(const Key('chat-approval-detail'))),
        );
        expect(tester.takeException(), isNull);
        expect(app.calls.decisions.single.approve, isFalse);
        expect(summaries(tester, SummaryKind.approvalRejected), 1);
      },
    );

    testWidgets('AC-004: expiry leaves one summary and sends nothing', (
      tester,
    ) async {
      final app = await pumpWithApproval(tester);
      final expired = taskWith(
        'task-1',
        approvals: [approval('approval-1', status: 'expired')],
      );
      await emit(app, tester, expired);
      await tester.pump();
      expect(find.byKey(approvalCard), findsNothing);
      expect(find.text(expiredLine), findsOneWidget);
      await emit(app, tester, expired);
      await tester.pump();
      expect(find.text(expiredLine), findsOneWidget);
      expect(app.calls.decisions, isEmpty);
    });

    testWidgets('AC-004: expired while the assistant was closed: no summary', (
      tester,
    ) async {
      final app = await pumpApprovals(
        tester,
        tasks: [shellTask('task-1', '라 파스타')],
        open: false,
      );
      await emit(
        app,
        tester,
        taskWith('task-1', approvals: [approval('approval-1')]),
      );
      await emit(
        app,
        tester,
        taskWith(
          'task-1',
          approvals: [approval('approval-1', status: 'expired')],
        ),
      );
      await openChat(tester);
      expect(find.text(expiredLine), findsNothing);
    });

    testWidgets(
      'AC-004: the chat card passes its clock; 30 s and 10 s are read once each',
      (tester) async {
        final handle = tester.ensureSemantics();
        var fakeNow = DateTime.utc(2026, 11, 30, 10);
        final item = ChatApprovalItem(
          taskId: 'task-1',
          targetName: '라 파스타',
          approval: ApprovalRequest(
            id: 'approval-1',
            question: question,
            status: ApprovalStatus.pending,
            requestedAt: fakeNow,
            expiresAt: fakeNow.add(const Duration(seconds: 31)),
          ),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              callsRepositoryProvider.overrideWithValue(
                ApprovalCalls(const []),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: Scaffold(
                body: ChatApprovalCard(item: item, now: () => fakeNow),
              ),
            ),
          ),
        );
        tester.takeAnnouncements();
        for (var i = 0; i < 25; i++) {
          fakeNow = fakeNow.add(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
        }
        final said = [for (final a in tester.takeAnnouncements()) a.message];
        expect(said.where((m) => m == '30초 남았어요'), hasLength(1));
        expect(said.where((m) => m == '10초 남았어요'), hasLength(1));
        handle.dispose();
      },
    );
  });

  group('spoken and typed sentences on the card (AC-005 .. AC-007)', () {
    testWidgets(
      'AC-005: "승인" after 3 s presses [승인] with the condition; the echo shows once, not stored',
      (tester) async {
        final handle = tester.ensureSemantics();
        final app = await pumpWithApproval(tester);
        await tester.enterText(conditionField, '다른 시간도 물어봐 주세요');
        await tester.pump();
        tester.takeAnnouncements();
        await sendText(tester, '승인');
        expect(app.calls.decisions.single.approve, isTrue);
        expect(app.calls.decisions.single.comment, '다른 시간도 물어봐 주세요');
        expect(find.text(answeredYes), findsOneWidget);
        const echo = '말로 승인했어요: 라 파스타 — $question · 조건: 다른 시간도 물어봐 주세요';
        final echoFinder = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith(
                'chat-spoken-echo-',
              ),
        );
        expect(echoFinder, findsOneWidget);
        expect(
          find.descendant(of: echoFinder, matching: find.text(echo)),
          findsOneWidget,
        );
        final assertive = [
          for (final a in tester.takeAnnouncements())
            if (a.assertiveness == Assertiveness.assertive) a.message,
        ];
        expect(assertive, [echo]);
        final stored = chatValues(app.preferences);
        for (final marker in ['말로 승인했어요', question, '1만 원', '다른 시간도']) {
          expect(stored.contains(marker), isFalse, reason: marker);
        }
        expect(stored.contains('approvalApproved'), isTrue);
        expect(stored.contains('"승인"'), isTrue);
        // Deleting the summary takes the echo with it.
        final summaryKey = (tester.widget(echoFinder).key! as ValueKey<String>)
            .value
            .substring('chat-spoken-echo-'.length);
        final summaryRow = find.byKey(ValueKey('chat-entry-$summaryKey'));
        await tester.ensureVisible(summaryRow);
        await Scrollable.ensureVisible(
          tester.element(summaryRow),
          alignment: 0.5,
        );
        await tester.pump();
        await tester.longPress(summaryRow);
        await settle(tester);
        await tapAndSettle(tester, find.byKey(const Key('chat-entry-delete')));
        expect(echoFinder, findsNothing);
        handle.dispose();
      },
    );

    testWidgets('AC-005: each spoken-rule sentence approves exactly once', (
      tester,
    ) async {
      for (final sentence in [
        '승인해 줘',
        '승인할게요',
        '승인합니다',
        '좋아, 승인',
        '네 승인',
        '네, 승인할게요',
        '좋아 승인해',
        '그래 승인',
        '오케이 승인',
        '좋아, 승인해 줘',
      ]) {
        final app = await pumpWithApproval(tester);
        await sendText(tester, sentence);
        expect(app.calls.decisions, hasLength(1), reason: sentence);
        expect(app.calls.decisions.single.approve, isTrue, reason: sentence);
      }
      for (final sentence in ['승인', '응 승인']) {
        final speech = FakeSpeechRecognizer(
          sessions: [
            [SpeechFinal(sentence)],
          ],
        );
        final app = await pumpWithApproval(tester, speech: speech);
        await speak(tester);
        expect(app.calls.decisions, hasLength(1), reason: sentence);
      }
    });

    // SPEC-SRV-002 REQ-010 / REQ-012: a server without approval_reply keeps only the spoken approval rule and the
    // exact cancel/hang-up commands; every other sentence (agreement words, question marks) goes to the field.
    testWidgets('AC-005: agreement, question marks and "승인하자" never approve', (
      tester,
    ) async {
      final app = await pumpWithApproval(tester);
      for (final sentence in [
        '좋아',
        '진행해',
        '그래',
        '오케이',
        '승인?',
        '승인?!',
        '승인？',
        '승인하자',
      ]) {
        await sendText(tester, sentence);
      }
      expect(app.calls.decisions, isEmpty);
      expect(app.calls.intakeCalls, isEmpty);
      expect(assistantSaid(tester, movedToField), 8);
      expect(find.byKey(approvalCard), findsOneWidget);
      for (final sentence in ['네', '응', '좋아', '승인?']) {
        final speech = FakeSpeechRecognizer(
          sessions: [
            [SpeechFinal(sentence)],
          ],
        );
        final spokenApp = await pumpWithApproval(tester, speech: speech);
        await speak(tester);
        expect(spokenApp.calls.decisions, isEmpty, reason: sentence);
        expect(conditionText(tester), sentence, reason: sentence);
      }
    });

    testWidgets('AC-005: conditions and negations go to the field', (
      tester,
    ) async {
      final app = await pumpWithApproval(tester);
      for (final sentence in [
        '승인 안 해',
        '승인하지 마',
        '승인하되 1만 원까지만',
        '1만 원까지만 승인해 줘',
      ]) {
        await sendText(tester, sentence);
        expect(userSaid(tester, sentence), isFalse, reason: sentence);
      }
      expect(app.calls.decisions, isEmpty);
      expect(conditionText(tester), '승인 안 해 승인하지 마 승인하되 1만 원까지만 1만 원까지만 승인해 줘');
    });

    testWidgets(
      'AC-005: two approvals, too soon, sending: nothing; 2 s pass, then one',
      (tester) async {
        var app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타'), shellTask('task-2', '봉골레 키친')],
          chatTasks: const ['task-1', 'task-2'],
        );
        await emit(
          app,
          tester,
          taskWith('task-1', approvals: [approval('approval-1')]),
        );
        await emit(
          app,
          tester,
          taskWith(
            'task-2',
            approvals: [approval('approval-2', requestedSecond: 2)],
          ),
        );
        await tester.pump(const Duration(seconds: 3));
        await sendText(tester, '승인');
        expect(app.calls.decisions, isEmpty);
        expect(assistantSaid(tester, tooMany), 1);

        app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타')],
        );
        app.calls.live.emit({
          'type': 'task.updated',
          'task': taskWith('task-1', approvals: [approval('approval-1')]),
        });
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1500));
        await sendText(tester, '승인');
        expect(app.calls.decisions, isEmpty);
        expect(assistantSaid(tester, tooSoon), 1);
        await tester.pump(const Duration(milliseconds: 600));
        await sendText(tester, '승인');
        expect(app.calls.decisions, hasLength(1));

        app = await pumpWithApproval(tester);
        final hold = Completer<void>();
        app.calls.hold = hold;
        await sendText(tester, '승인');
        await sendText(tester, '승인');
        expect(assistantSaid(tester, alreadySending), 1);
        hold.complete();
        await tester.pump();
        await tester.pump();
        expect(app.calls.decisions, hasLength(1));
      },
    );

    testWidgets('AC-005: a sentence begun on A never approves B', (
      tester,
    ) async {
      final app = await pumpWithApproval(tester);
      await tester.enterText(find.byKey(field), '승');
      await tester.pump();
      await emit(
        app,
        tester,
        taskWith(
          'task-1',
          approvals: [
            approval('approval-1', status: 'expired'),
            approval('approval-2', requestedSecond: 1),
          ],
        ),
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.enterText(find.byKey(field), '승인');
      await tester.pump();
      await tester.tap(find.byKey(send));
      await tester.pump();
      await tester.pump();
      expect(app.calls.decisions, isEmpty);
      expect(assistantSaid(tester, changed), 1);
      await sendText(tester, '승인');
      expect(app.calls.decisions.single.approvalId, 'approval-2');
    });

    testWidgets(
      'AC-005: spoken: listening began on A, the final words come on B',
      (tester) async {
        final speech = FakeSpeechRecognizer(
          sessions: [
            [const SpeechPartial('승')],
          ],
        );
        final app = await pumpWithApproval(tester, speech: speech);
        await speak(tester);
        await emit(
          app,
          tester,
          taskWith(
            'task-1',
            approvals: [
              approval('approval-1', status: 'expired'),
              approval('approval-2', requestedSecond: 1),
            ],
          ),
        );
        await tester.pump(const Duration(seconds: 3));
        speech.emitLate(const SpeechFinal('승인'));
        for (var i = 0; i < 4; i++) {
          await tester.pump();
        }
        expect(app.calls.decisions, isEmpty);
        expect(assistantSaid(tester, changed), 1);
      },
    );

    testWidgets(
      'AC-005: covered by the plan card, the menu sheet or the background: the 2 s start again',
      (tester) async {
        final app = await pumpWithApproval(tester);
        await pushLocation(
          tester,
          '/plan',
          extra: const PlanDraft(goal: '예약', source: IntakeSource.llm),
        );
        await emit(
          app,
          tester,
          taskWith(
            'task-1',
            approvals: [
              approval('approval-1', status: 'expired'),
              approval('approval-2', requestedSecond: 1),
            ],
          ),
        );
        await tester.pump(const Duration(seconds: 3));
        appRouter(tester).pop();
        // The banners shown while the plan card covered the assistant (REQ-011) are swiped away here: this
        // test is about the timer.
        scaffoldMessengerKey.currentState!.clearSnackBars();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await sendText(tester, '승인');
        expect(app.calls.decisions, isEmpty);
        expect(assistantSaid(tester, tooSoon), 1);
        await tester.pump(const Duration(milliseconds: 2100));
        await sendText(tester, '승인');
        expect(app.calls.decisions.single.approvalId, 'approval-2');

        // The conversation menu sheet.
        var other = await pumpWithApproval(tester, shownFor: Duration.zero);
        await tester.tap(find.byKey(const Key('chat-menu')));
        await tester.pump();
        await tester.pump(const Duration(seconds: 3));
        Navigator.of(tester.element(find.byKey(const Key('chat-clear-all'))))
            .pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await sendText(tester, '승인');
        expect(other.calls.decisions, isEmpty);
        expect(assistantSaid(tester, tooSoon), 1);

        // The app in the background.
        other = await pumpWithApproval(tester, shownFor: Duration.zero);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump(const Duration(seconds: 3));
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        await sendText(tester, '승인');
        expect(other.calls.decisions, isEmpty);
        expect(assistantSaid(tester, tooSoon), 1);
      },
    );

    testWidgets('AC-005: a 409 leaves no summary and no echo', (tester) async {
      final app = await pumpWithApproval(tester);
      app.calls.decideError = const ApiException(
        'approval_closed',
        'This approval is no longer pending',
        statusCode: 409,
      );
      await sendText(tester, '승인');
      await tester.pump();
      expect(find.byKey(approvalCard), findsOneWidget);
      expect(find.text(answeredYes), findsNothing);
      expect(find.textContaining('말로 승인했어요'), findsNothing);
    });

    // SPEC-SRV-002 REQ-010: without approval_reply "거절" is no longer decided on the device; it goes to the field
    // and the user presses [거절] (design.md §6). Cancel words are still asked back on the device.
    testWidgets('AC-006: "거절" by text and voice; sending; asked back', (
      tester,
    ) async {
      var app = await pumpWithApproval(tester);
      await sendText(tester, '거절');
      expect(app.calls.decisions, isEmpty);
      expect(conditionText(tester), '거절');

      final speech = FakeSpeechRecognizer(
        sessions: [
          [const SpeechFinal('거절해')],
        ],
      );
      app = await pumpWithApproval(tester, speech: speech);
      await speak(tester);
      expect(app.calls.decisions, isEmpty);
      expect(conditionText(tester), '거절해');

      app = await pumpWithApproval(tester);
      for (final sentence in ['취소', '그만']) {
        await sendText(tester, sentence);
      }
      expect(app.calls.decisions, isEmpty);
      expect(assistantSaid(tester, askBack), 2);
    });

    testWidgets(
      'AC-006: without an approval card "승인"/"거절" have nothing to answer',
      (tester) async {
        final app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타')],
          intake: readyIntake(),
        );
        await sendText(tester, '라 파스타 금요일 7시 예약해 줘');
        await settle(tester);
        await sendText(tester, '승인');
        await sendText(tester, '거절');
        expect(assistantSaid(tester, '지금 기다리는 승인 요청이 없어요'), 2);
        expect(app.calls.decisions, isEmpty);
        expect(find.byKey(const Key('chat-confirm')), findsOneWidget);
      },
    );

    testWidgets(
      'AC-007: another sentence goes to the field, never to intake or the record',
      (tester) async {
        final app = await pumpWithApproval(tester);
        await sendText(tester, '1만 원까지만 해 주세요');
        expect(app.calls.intakeCalls, isEmpty);
        expect(userSaid(tester, '1만 원까지만 해 주세요'), isFalse);
        expect(conditionText(tester), '1만 원까지만 해 주세요');
        expect(assistantSaid(tester, movedToField), 1);
        expect(
          tester.widget<TextField>(find.byKey(field)).controller!.text,
          isEmpty,
        );
        await tapNow(tester, approveButton);
        await tester.pump();
        expect(app.calls.decisions.single.comment, '1만 원까지만 해 주세요');
        expect(chatValues(app.preferences).contains('1만 원까지만'), isFalse);
      },
    );

    testWidgets('AC-007: a full field sends the sentence back to the input', (
      tester,
    ) async {
      await pumpWithApproval(tester);
      await tester.enterText(conditionField, '가' * 500);
      await tester.pump();
      await sendText(tester, '다른 날도 알아봐 주세요');
      expect(assistantSaid(tester, '조건 칸이 가득 찼어요'), 1);
      expect(
        tester.widget<TextField>(find.byKey(field)).controller!.text,
        '다른 날도 알아봐 주세요',
      );
    });

    // Sync audit 1 N1: while the answer is being sent the field is locked, not full.
    testWidgets('audit N1: a sentence while sending says "already sending"', (
      tester,
    ) async {
      final app = await pumpWithApproval(tester);
      final hold = Completer<void>();
      app.calls.hold = hold;
      await tapNow(tester, approveButton);
      await sendText(tester, '다른 날도 알아봐 주세요');
      expect(assistantSaid(tester, alreadySending), 1);
      expect(assistantSaid(tester, '조건 칸이 가득 찼어요'), 0);
      expect(
        tester.widget<TextField>(find.byKey(field)).controller!.text,
        '다른 날도 알아봐 주세요',
      );
      hold.complete();
      await tester.pump();
      await tester.pump();
      expect(app.calls.decisions, hasLength(1));
    });
  });

  group('amount chip, storage and announcements (AC-014, AC-017, AC-019)', () {
    testWidgets(
      'AC-019: the amount chip comes first and only fills the field',
      (tester) async {
        final app = await pumpWithApproval(tester);
        final chips = tester
            .widgetList<ActionChip>(inCard(find.byType(ActionChip)))
            .toList();
        expect((chips.first.label as Text).data, '1만 원까지만');
        expect(
          inCard(find.byKey(const Key('chat-approval-amount'))),
          findsOneWidget,
        );
        await tapNow(tester, find.byKey(const Key('chat-approval-amount')));
        expect(conditionText(tester), '1만 원까지만 진행해 주세요');
        await tapNow(tester, find.byKey(const Key('chat-approval-amount')));
        expect(conditionText(tester), '1만 원까지만 진행해 주세요');
        expect(app.calls.decisions, isEmpty);
        await tapNow(tester, approveButton);
        expect(app.calls.decisions.single.comment, '1만 원까지만 진행해 주세요');
      },
    );

    testWidgets('AC-019 (SRV-001 REQ-016): no amountWon, no chip', (
      tester,
    ) async {
      for (final text in ['다음 주 화요일로 바꿀까요?', '예약금 3만 원을 결제할까요?']) {
        await pumpWithApproval(tester, text: text);
        expect(
          find.byKey(const Key('chat-approval-amount')),
          findsNothing,
          reason: text,
        );
        expect(inCard(find.byType(ActionChip)), findsNWidgets(3), reason: text);
      }
    });

    testWidgets(
      'AC-014: what stays after a restart is the fixed summary only',
      (tester) async {
        final app = await pumpWithApproval(tester);
        await tester.enterText(conditionField, '카드 말고 현장 결제로');
        await tester.pump();
        await tapNow(tester, approveButton);
        await tester.pump();
        final stored = chatValues(app.preferences);
        for (final marker in [
          question,
          '1만 원',
          '카드 말고',
          '네, 라 파스타입니다.',
          '예약 문의드립니다.',
          '까지만',
          'approval-1',
        ]) {
          expect(stored.contains(marker), isFalse, reason: marker);
        }
        expect(stored.contains('{"template":"approvalApproved"}'), isTrue);
      },
    );

    testWidgets(
      'AC-017: one assertive line per approval; reopening does not repeat it',
      (tester) async {
        final handle = tester.ensureSemantics();
        final app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타'), shellTask('task-2', '봉골레 키친')],
          chatTasks: const ['task-1', 'task-2'],
        );
        tester.takeAnnouncements();
        await emit(
          app,
          tester,
          taskWith('task-1', approvals: [approval('approval-1')]),
        );
        await tester.pump();
        List<String> assertive() => [
          for (final a in tester.takeAnnouncements())
            if (a.assertiveness == Assertiveness.assertive) a.message,
        ];
        expect(assertive(), ['승인 요청: 라 파스타 — $question']);
        await closeChat(tester);
        await openChat(tester);
        expect(assertive(), isEmpty);
        await emit(
          app,
          tester,
          taskWith(
            'task-1',
            approvals: [approval('approval-1', status: 'approved')],
          ),
        );
        await emit(
          app,
          tester,
          taskWith(
            'task-2',
            approvals: [approval('approval-2', text: '7시 괜찮을까요?')],
          ),
        );
        await tester.pump();
        expect(assertive(), ['승인 요청: 봉골레 키친 — 7시 괜찮을까요?']);
        // The card itself is not a live region in the conversation.
        expect(
          tester
              .getSemantics(find.byKey(approvalCard))
              .flagsCollection
              .isLiveRegion,
          isFalse,
        );
        handle.dispose();
      },
    );
  });
  group('banner and tasks tab bring the approval to the conversation (AC-010 .. AC-013)', () {
    testWidgets('AC-010: [답하기] on today opens the assistant on that approval', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpApprovals(
        tester,
        tasks: mixedTasks(),
        chatTasks: const [],
        open: false,
      );
      expect(find.byType(SnackBar), findsOneWidget);
      tester.takeAnnouncements();
      await answerBanner(tester);
      expect(assistantOpen, isTrue);
      expect(inCard(find.text('라 파스타 통화')), findsOneWidget);
      expect(detailOf('a'), findsNothing);
      // AC-017: the focused approval is announced once.
      final assertive = [
        for (final a in tester.takeAnnouncements())
          if (a.assertiveness == Assertiveness.assertive) a.message,
      ];
      expect(assertive, ['승인 요청: 라 파스타 — $question']);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(SnackBar), findsNothing);
      handle.dispose();
    });

    testWidgets('AC-010: from another task\'s screen, it closes first', (
      tester,
    ) async {
      final app = await pumpApprovals(
        tester,
        tasks: [shellTask('c', '헤어살롱 봄'), shellTask('d', '관리사무소')],
        chatTasks: const [],
        open: false,
      );
      openTask(appRouter(tester), 'd');
      await settle(tester);
      expect(detailOf('d'), findsOneWidget);
      await emit(
        app,
        tester,
        shellTaskJson('c', '헤어살롱 봄', approvals: [approval('approval-c')]),
      );
      await settle(tester);
      await answerBanner(tester);
      expect(detailOf('d'), findsNothing);
      expect(assistantOpen, isTrue);
      expect(inCard(find.text('헤어살롱 봄 통화')), findsOneWidget);
    });

    testWidgets('AC-010: the opened one goes first, the chat one waits', (
      tester,
    ) async {
      final app = await pumpApprovals(
        tester,
        tasks: [shellTask('task-1', '라 파스타'), shellTask('c', '헤어살롱 봄')],
        open: false,
      );
      await emit(
        app,
        tester,
        taskWith('task-1', approvals: [approval('approval-1')]),
      );
      // A banner with an action stays until it is dismissed; the user swipes this one away.
      await settle(tester);
      scaffoldMessengerKey.currentState!.hideCurrentSnackBar();
      await settle(tester);
      expect(find.byType(SnackBar), findsNothing);
      await emit(
        app,
        tester,
        shellTaskJson(
          'c',
          '헤어살롱 봄',
          approvals: [approval('approval-c', requestedSecond: 5)],
        ),
      );
      await settle(tester);
      await answerBanner(tester);
      expect(inCard(find.text('헤어살롱 봄 통화')), findsOneWidget);
      expect(find.text('다른 승인 요청 1개가 기다려요'), findsOneWidget);
    });

    testWidgets('AC-010: an approval that ended before [답하기]', (tester) async {
      final app = await pumpApprovals(
        tester,
        tasks: mixedTasks(),
        chatTasks: const [],
        open: false,
      );
      expect(find.byType(SnackBar), findsOneWidget);
      await emit(
        app,
        tester,
        shellTaskJson(
          'a',
          '라 파스타',
          approvals: [approval('approval-1', status: 'approved')],
        ),
      );
      await answerBanner(tester);
      expect(assistantOpen, isTrue);
      expect(assistantSaid(tester, '그 승인 요청은 이미 끝났어요'), 1);
      expect(find.byKey(approvalCard), findsNothing);
    });

    testWidgets(
      'AC-010: the focus is the pair: B on the same task is not the focus',
      (tester) async {
        final app = await pumpApprovals(
          tester,
          tasks: mixedTasks(),
          chatTasks: const [],
          open: false,
        );
        await answerBanner(tester);
        expect(inCard(find.text('라 파스타 통화')), findsOneWidget);
        await emit(
          app,
          tester,
          shellTaskJson(
            'a',
            '라 파스타',
            approvals: [
              approval('approval-1', status: 'expired'),
              approval('approval-b', requestedSecond: 1),
            ],
          ),
        );
        await settle(tester);
        expect(find.byKey(approvalCard), findsNothing);
        expect(find.byType(SnackBar), findsOneWidget);
        await submitText(tester, '승인');
        expect(app.calls.decisions, isEmpty);
        expect(assistantSaid(tester, '지금 기다리는 승인 요청이 없어요'), 1);
        await answerBanner(tester);
        expect(find.byKey(approvalCard), findsOneWidget);
        await submitText(tester, '승인');
        expect(app.calls.decisions, isEmpty);
        expect(assistantSaid(tester, tooSoon), 1);
      },
    );

    testWidgets(
      'AC-011: open assistant: no banner for a chat approval, one for another task',
      (tester) async {
        final app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타'), shellTask('c', '헤어살롱 봄')],
        );
        await emit(
          app,
          tester,
          taskWith('task-1', approvals: [approval('approval-1')]),
        );
        await settle(tester);
        expect(find.byType(SnackBar), findsNothing);
        expect(find.byKey(approvalCard), findsOneWidget);
        await tapNow(tester, rejectButton);
        await settle(tester);
        await emit(
          app,
          tester,
          shellTaskJson('c', '헤어살롱 봄', approvals: [approval('approval-c')]),
        );
        await settle(tester);
        expect(find.byType(SnackBar), findsOneWidget);
        await answerBanner(tester);
        expect(assistantOpen, isTrue);
        expect(inCard(find.text('헤어살롱 봄 통화')), findsOneWidget);
      },
    );

    testWidgets(
      'AC-011: with the plan card over the assistant, [답하기] closes it',
      (tester) async {
        final app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타')],
        );
        openAssistantPlan(
          appRouter(tester),
          const PlanDraft(goal: '예약', source: IntakeSource.llm),
        );
        await settle(tester);
        await emit(
          app,
          tester,
          taskWith('task-1', approvals: [approval('approval-1')]),
        );
        await settle(tester);
        expect(find.byType(SnackBar), findsOneWidget);
        await answerBanner(tester);
        expect(appRouter(tester).state.uri.path, '/');
        expect(find.byKey(approvalCard), findsOneWidget);
      },
    );

    testWidgets(
      'AC-011: opened by its button, the head\'s banner closes; another stays',
      (tester) async {
        var app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타')],
          open: false,
        );
        await emit(
          app,
          tester,
          taskWith('task-1', approvals: [approval('approval-1')]),
        );
        await settle(tester);
        expect(find.byType(SnackBar), findsOneWidget);
        await openChat(tester);
        await settle(tester);
        expect(find.byKey(approvalCard), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);

        app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타'), shellTask('task-2', '봉골레 키친')],
          chatTasks: const ['task-1', 'task-2'],
          open: false,
        );
        await emit(
          app,
          tester,
          taskWith('task-1', approvals: [approval('approval-1')]),
        );
        await emit(
          app,
          tester,
          taskWith(
            'task-2',
            approvals: [approval('approval-2', requestedSecond: 3)],
          ),
        );
        await settle(tester);
        expect(find.text('라 파스타 통화: $question'), findsOneWidget);
        await openChat(tester);
        await settle(tester);
        expect(inCard(find.text('라 파스타 통화')), findsOneWidget);
        expect(find.text('봉골레 키친 통화: $question'), findsOneWidget);
        await tester.pump(const Duration(seconds: 2));
        expect(find.text('봉골레 키친 통화: $question'), findsOneWidget);
      },
    );

    testWidgets(
      'AC-011: skipped while open, the banner comes once the assistant closes',
      (tester) async {
        final app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타')],
        );
        await emit(
          app,
          tester,
          taskWith('task-1', approvals: [approval('approval-1')]),
        );
        await settle(tester);
        expect(find.byType(SnackBar), findsNothing);
        await closeChat(tester);
        await settle(tester);
        expect(find.byType(SnackBar), findsOneWidget);
        await openChat(tester);
        await settle(tester);
        expect(find.byType(SnackBar), findsNothing);
        await closeChat(tester);
        await settle(tester);
        expect(find.byType(SnackBar), findsNothing);
      },
    );

    testWidgets(
      'AC-012: the tasks tab\'s in-call approval row opens the conversation',
      (tester) async {
        await pumpApprovals(
          tester,
          tasks: mixedTasks(),
          chatTasks: const [],
          open: false,
        );
        await tapAndSettle(tester, find.byKey(tabTasks));
        await tapAndSettle(tester, find.text('라 파스타'));
        expect(assistantOpen, isTrue);
        expect(inCard(find.text('라 파스타 통화')), findsOneWidget);
        expect(detailOf('a'), findsNothing);

        await pumpApprovals(
          tester,
          tasks: mixedTasks(),
          chatTasks: const [],
          open: false,
        );
        await tapAndSettle(tester, find.byKey(tabTasks));
        await tapAndSettle(tester, find.text('우리동네 치과'));
        expect(detailOf('b'), findsOneWidget);
        expect(assistantOpen, isFalse);
      },
    );

    testWidgets('AC-013: [자세히 보기] on the approval card opens the task screen', (
      tester,
    ) async {
      await pumpWithApproval(tester);
      await tapAndSettle(tester, find.byKey(const Key('chat-approval-detail')));
      expect(detailOf('task-1'), findsOneWidget);
    });
  });
  group('card numbers on the cards, underscores, accessibility (AC-015 .. AC-017)', () {
    const notice = '카드 번호처럼 보이는 숫자는 화면에서만 가렸어요. 전화로는 그대로 전해질 수 있어요';

    IntakeResult intakeWith(
      String goal, {
      List<String> conditions = const [],
    }) => IntakeResult.fromJson({
      'draft': {
        'targetName': '라 파스타',
        'phoneNumber': '+8221234567',
        'goal': goal,
        'conditions': conditions,
        'language': 'ko',
      },
      'missing': <String>[],
      'phoneSource': 'history',
      'source': 'llm',
    });

    testWidgets(
      'AC-015: the countdown hides the card number; the server gets the original',
      (tester) async {
        const goal = '카드 4111 1111 1111 1111로 예약금 결제';
        final app = await pumpApprovals(
          tester,
          tasks: const [],
          chatTasks: const [],
          base: autoMode,
          intake: intakeWith(goal),
        );
        await sendText(tester, '카드 4111 1111 1111 1111로 예약금 결제해 줘');
        await tester.pump();
        expect(app.calls.intakeCalls, ['카드 4111 1111 1111 1111로 예약금 결제해 줘']);
        expect(find.text('카드 ••••로 예약금 결제해 줘'), findsOneWidget);
        expect(countdownCard, findsOneWidget);
        expect(
          find.descendant(
            of: countdownCard,
            matching: find.textContaining('4111'),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: countdownCard,
            matching: find.text('카드 ••••로 예약금 결제'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: countdownCard, matching: find.text(notice)),
          findsOneWidget,
        );
        await wait(tester, 6);
        expect(
          app.calls.createRequests.single.goal,
          contains('4111 1111 1111 1111'),
        );
      },
    );

    testWidgets(
      'AC-015: the confirm card hides it when read, shows it when edited, sends it as is',
      (tester) async {
        const goal = '카드 4111-1111-1111-1111 결제';
        final app = await pumpApprovals(
          tester,
          tasks: const [],
          chatTasks: const [],
          intake: intakeWith(goal, conditions: ['4111_1111_1111_1111로']),
        );
        await sendText(tester, '라 파스타 예약해 줘');
        await settle(tester);
        final card = find.byKey(const Key('chat-confirm'));
        expect(
          find.descendant(of: card, matching: find.textContaining('4111')),
          findsNothing,
        );
        expect(
          find.descendant(of: card, matching: find.text('카드 •••• 결제')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: card, matching: find.text('••••로')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: card, matching: find.text(notice)),
          findsOneWidget,
        );
        await tapAndSettle(
          tester,
          find.descendant(of: card, matching: find.text('카드 •••• 결제')),
        );
        expect(
          tester
              .widget<TextField>(find.byKey(const Key('plan-goal-field')))
              .controller!
              .text,
          goal,
        );
        await tapAndSettle(tester, find.byKey(const Key('chat-confirm-start')));
        expect(app.calls.createRequests.single.goal, contains(goal));
      },
    );

    testWidgets(
      'AC-015: dates and phone numbers stay readable, without the notice',
      (tester) async {
        for (final goal in [
          '2026.11.29 - 2026.12.01 예약',
          '010-1234-5678 02-123-4567로 연락',
          '7시에 2명, 010-1234-5678로 연락',
        ]) {
          await pumpApprovals(
            tester,
            tasks: const [],
            chatTasks: const [],
            intake: intakeWith(goal),
          );
          await sendText(tester, '라 파스타 예약해 줘');
          await settle(tester);
          final card = find.byKey(const Key('chat-confirm'));
          expect(
            find.descendant(of: card, matching: find.text(goal)),
            findsOneWidget,
            reason: goal,
          );
          expect(find.text(notice), findsNothing, reason: goal);
        }
      },
    );

    testWidgets(
      'AC-016: a stored underscore number is not masked again; new lines are',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          ...confirmMode,
          localProfileIdKey: 'mine',
          '${chatHistoryKeyPrefix}mine': encodeChatRecord('mine', [
            UserSaid(
              id: 'old',
              createdAt: shellNow,
              text: '예전 4111_1111_1111_1111',
              spoken: false,
            ),
          ]),
        });
        final preferences = await SharedPreferences.getInstance();
        final before = preferences.getString('${chatHistoryKeyPrefix}mine');
        expect(before, contains('4111_1111_1111_1111'));
        await tester.pumpWidget(
          ProviderScope(
            retry: (retryCount, error) => null,
            overrides: [
              sharedPreferencesProvider.overrideWithValue(preferences),
              callsRepositoryProvider.overrideWithValue(
                ApprovalCalls(const []),
              ),
              clockProvider.overrideWithValue(() => shellNow),
              speechRecognizerProvider.overrideWithValue(
                FakeSpeechRecognizer(),
              ),
            ],
            child: const CallMateApp(),
          ),
        );
        await settle(tester);
        await openChat(tester);
        expect(find.text('예전 4111_1111_1111_1111'), findsOneWidget);
        expect(chatValues(preferences), contains('예전 4111_1111_1111_1111'));
        await sendText(tester, '새로 5111_1111_1111_1111 결제');
        await settle(tester);
        final stored = chatValues(preferences);
        expect(stored, contains('예전 4111_1111_1111_1111'));
        expect(stored.contains('5111_1111'), isFalse);
        expect(stored, contains('새로 •••• 결제'));
      },
    );

    testWidgets(
      'AC-017: the approval card and the call bundle meet the four guidelines',
      (tester) async {
        final handle = tester.ensureSemantics();
        final app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타')],
        );
        await emit(
          app,
          tester,
          taskWith('task-1', approvals: [approval('approval-1')]),
        );
        await settle(tester);
        expect(find.byKey(approvalCard), findsOneWidget);
        expect(find.byKey(const Key('chat-approval-amount')), findsOneWidget);
        expect(find.byKey(const Key('chat-live-task-1')), findsOneWidget);
        expect(find.byKey(const Key('chat-hangup-task-1')), findsOneWidget);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      },
    );

    testWidgets(
      'AC-017: 360x640 at x2: no overflow, both buttons reachable, the input on screen',
      (tester) async {
        final app = await pumpApprovals(
          tester,
          tasks: [shellTask('task-1', '라 파스타')],
          size: const Size(360, 640),
          textScale: 2,
        );
        await emit(
          app,
          tester,
          taskWith('task-1', approvals: [approval('approval-1')]),
        );
        await settle(tester);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(rejectButton);
        await tester.pump();
        await tester.ensureVisible(approveButton);
        await tester.pump();
        await tester.tap(approveButton);
        await settle(tester);
        expect(app.calls.decisions, hasLength(1));
        final input = tester.getRect(
          find.byKey(const Key('assistant-intake-field')),
        );
        expect(input.bottom, lessThanOrEqualTo(640));
        expect(input.top, greaterThanOrEqualTo(0));
        expect(tester.takeException(), isNull);
      },
    );
  });
}

IntakeResult readyIntake() => IntakeResult.fromJson({
  'draft': {
    'targetName': '라 파스타',
    'phoneNumber': '+8221234567',
    'goal': '금요일 7시 2명 예약',
    'conditions': <String>[],
    'language': 'ko',
  },
  'missing': <String>[],
  'phoneSource': 'history',
  'source': 'llm',
});
