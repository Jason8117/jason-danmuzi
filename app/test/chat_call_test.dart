// SPEC-CHAT-002 the call in the conversation: the transcript bundle under a chat task's status card (AC-008)
// and [통화 끊기] with the "끊어" answers (AC-009). Only fakes: no real calls (epic D-6).
import 'dart:async';

import 'package:callmate/app.dart';
import 'package:callmate/core/chat/device_conversation_store.dart';
import 'package:callmate/core/clock.dart';
import 'package:callmate/core/config/app_settings.dart';
import 'package:callmate/features/assistant/conversation.dart';
import 'package:callmate/features/assistant/speech/speech_recognizer.dart';
import 'package:callmate/features/calls/data/calls_repository.dart';
import 'package:callmate/shell/navigation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech_recognizer.dart';
import 'support/shell_support.dart';

const field = Key('home-intake-field');
const send = Key('home-intake-send');
const mic = Key('chat-mic');
const live = Key('chat-live-task-1');
const toggle = Key('chat-live-toggle-task-1');
const hangUp = Key('chat-hangup-task-1');

const named = <String, Object>{
  'requesterName': '김민수',
  'trustNoticeAcknowledged': true,
  'androidSpeechServiceNoticeAcknowledged': true,
  'callStartMode': 'confirm',
};

const lines = ['첫째 줄이에요', '둘째 줄이에요', '셋째 줄이에요', '넷째 줄이에요', '다섯째 줄이에요'];

/// [cancel] can be held, so "disabled while sending" is visible.
class CallCalls extends CountingCallsRepository {
  CallCalls(super.tasks);

  Completer<void>? cancelHold;

  @override
  Future<CallTask> cancel(String id) async {
    final task = await super.cancel(id);
    await cancelHold?.future;
    return task;
  }
}

Map<String, dynamic> callTask({
  String status = 'in_progress',
  int lineCount = 5,
  List<Map<String, dynamic>> approvals = const [],
}) {
  final at = DateTime.now().toUtc().toIso8601String();
  return {
    ...shellTaskJson('task-1', '라 파스타', status: status, approvals: approvals),
    'transcript': [
      for (var i = 0; i < lineCount; i++)
        {
          'id': 't$i',
          'speaker': i.isEven ? 'callee' : 'agent',
          'text': i < lines.length ? lines[i] : '줄 $i',
          'at': at,
        },
    ],
  };
}

class CallApp {
  CallApp(this.calls, this.preferences, this.speech);
  final CallCalls calls;
  final SharedPreferences preferences;
  final FakeSpeechRecognizer speech;
}

Future<CallApp> pumpCall(
  WidgetTester tester, {
  Map<String, dynamic>? task,
  bool chatTask = true,
  IntakeResult? intake,
  FakeSpeechRecognizer? speech,
}) async {
  await tester.pumpWidget(const SizedBox());
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    ...named,
    if (chatTask) ...{
      localProfileIdKey: 'mine',
      '${chatHistoryKeyPrefix}mine': encodeChatRecord('mine', [
        ChatTaskStatus(
          id: 'status-1',
          createdAt: shellNow,
          taskId: 'task-1',
          targetName: '라 파스타',
        ),
      ]),
    },
  });
  final preferences = await SharedPreferences.getInstance();
  final calls = CallCalls([CallTask.fromJson(task ?? callTask())])
    ..intakeResult = intake;
  final recognizer = speech ?? FakeSpeechRecognizer();
  await tester.pumpWidget(
    ProviderScope(
      retry: (retryCount, error) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        callsRepositoryProvider.overrideWithValue(calls),
        clockProvider.overrideWithValue(() => shellNow),
        speechRecognizerProvider.overrideWithValue(recognizer),
      ],
      child: const CallMateApp(),
    ),
  );
  await settle(tester);
  openAssistant(appRouter(tester), text: true);
  await settle(tester);
  return CallApp(calls, preferences, recognizer);
}

Future<void> emit(
  CallApp app,
  WidgetTester tester,
  Map<String, dynamic> task,
) async {
  app.calls.live.emit({'type': 'task.updated', 'task': task});
  await tester.pump();
  await tester.pump();
}

Future<void> sendText(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(field), text);
  await tester.pump();
  await tester.tap(find.byKey(send));
  for (var i = 0; i < 6; i++) {
    await tester.pump();
  }
}

Finder inLive(String text) =>
    find.descendant(of: find.byKey(live), matching: find.text(text));

int assistantSaid(WidgetTester tester, String text) =>
    ProviderScope.containerOf(tester.element(find.byType(CallMateApp)))
        .read(conversationProvider)
        .entries
        .whereType<AssistantSaid>()
        .where((e) => e.text == text)
        .length;

String chatValues(SharedPreferences prefs) => [
  for (final key in prefs.getKeys())
    if (key.startsWith(chatHistoryKeyPrefix)) '${prefs.get(key)}',
].join('\n');

void main() {
  group('the transcript bundle (AC-008)', () {
    testWidgets('planning: none; on a call: the last 3, all, then 3 again', (
      tester,
    ) async {
      final app = await pumpCall(tester, task: callTask(status: 'planning'));
      expect(find.byKey(live), findsNothing);
      await emit(app, tester, callTask());
      expect(find.byKey(live), findsOneWidget);
      for (final line in lines.take(2)) {
        expect(inLive(line), findsNothing, reason: line);
      }
      for (final line in lines.skip(2)) {
        expect(inLive(line), findsOneWidget, reason: line);
      }
      expect(
        find.descendant(of: find.byKey(live), matching: find.text('콜비')),
        findsWidgets,
      );
      await tapAndSettle(tester, find.byKey(toggle));
      for (final line in lines) {
        expect(inLive(line), findsOneWidget, reason: line);
      }
      expect(
        find.descendant(of: find.byKey(toggle), matching: find.text('접기')),
        findsOneWidget,
      );
      await tapAndSettle(tester, find.byKey(toggle));
      expect(inLive(lines.first), findsNothing);
      expect(
        find.descendant(of: find.byKey(toggle), matching: find.text('전체 보기')),
        findsOneWidget,
      );
    });

    testWidgets(
      'a new line shows and is not announced; the status text stays single',
      (tester) async {
        final handle = tester.ensureSemantics();
        final app = await pumpCall(tester);
        tester.takeAnnouncements();
        await emit(app, tester, callTask(lineCount: 6));
        expect(inLive('줄 5'), findsOneWidget);
        expect(tester.takeAnnouncements(), isEmpty);
        expect(
          find.descendant(
            of: find.byKey(const Key('chat-task-task-1')),
            matching: find.text('통화 중'),
          ),
          findsOneWidget,
        );
        handle.dispose();
      },
    );

    testWidgets(
      'after the call: one folded line that opens; no "(0줄)" button',
      (tester) async {
        final app = await pumpCall(tester);
        await emit(app, tester, callTask(status: 'summarizing'));
        expect(find.text('통화 글 보기 (5줄)'), findsOneWidget);
        expect(inLive(lines.last), findsNothing);
        await tapAndSettle(tester, find.byKey(toggle));
        for (final line in lines) {
          expect(inLive(line), findsOneWidget, reason: line);
        }
        final ended = await pumpCall(
          tester,
          task: callTask(status: 'dialing', lineCount: 0),
        );
        await emit(ended, tester, callTask(status: 'canceled', lineCount: 0));
        expect(find.byKey(live), findsNothing);
        expect(find.textContaining('(0줄)'), findsNothing);
      },
    );

    testWidgets('the transcript is never stored', (tester) async {
      final app = await pumpCall(tester);
      await emit(app, tester, callTask(lineCount: 6));
      final stored = chatValues(app.preferences);
      for (final line in [...lines, '줄 5']) {
        expect(stored.contains(line), isFalse, reason: line);
      }
    });
  });

  group('[통화 끊기] and "끊어" (AC-009)', () {
    testWidgets('one cancel, no dialog, disabled while sending, one summary', (
      tester,
    ) async {
      final app = await pumpCall(tester);
      final hold = Completer<void>();
      app.calls.cancelHold = hold;
      await tester.tap(find.byKey(hangUp));
      await tester.pump();
      expect(find.byType(AlertDialog), findsNothing);
      expect(app.calls.cancelCalls, ['task-1']);
      final button = find.descendant(
        of: find.byKey(hangUp),
        matching: find.byType(FilledButton),
      );
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      await tester.tap(find.byKey(hangUp), warnIfMissed: false);
      await tester.pump();
      expect(app.calls.cancelCalls, ['task-1']);
      hold.complete();
      await settle(tester);
      expect(find.text('통화를 끊었어요'), findsOneWidget);
      expect(find.byKey(hangUp), findsNothing, reason: 'the call ended');
      expect(chatValues(app.preferences).contains('hungUp'), isTrue);
    });

    testWidgets('an ended call has no button', (tester) async {
      await pumpCall(tester, task: callTask(status: 'completed'));
      expect(find.byKey(hangUp), findsNothing);
    });

    testWidgets('"끊어" by text and voice only answers', (tester) async {
      final speech = FakeSpeechRecognizer(
        sessions: [
          [const SpeechFinal('통화 끊어')],
        ],
      );
      final app = await pumpCall(tester, speech: speech);
      await sendText(tester, '끊어');
      await sendText(tester, '통화 끊어');
      await tester.tap(find.byKey(mic));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(app.calls.cancelCalls, isEmpty);
      expect(app.calls.intakeCalls, isEmpty);
      expect(assistantSaid(tester, '통화를 끊으려면 [통화 끊기]를 눌러 주세요'), 3);

      // With an approval card, the card's branch answers the same.
      await emit(
        app,
        tester,
        callTask(
          approvals: [
            {
              ...pendingApproval(),
              'requestedAt': DateTime.now().toUtc().toIso8601String(),
            },
          ],
        ),
      );
      await sendText(tester, '전화 끊어 줘');
      expect(app.calls.cancelCalls, isEmpty);
      expect(assistantSaid(tester, '통화를 끊으려면 [통화 끊기]를 눌러 주세요'), 4);
    });

    testWidgets('no chat call: "지금 진행 중인 통화가 없어요"; the confirm card stays', (
      tester,
    ) async {
      final app = await pumpCall(
        tester,
        task: callTask(status: 'planning'),
        intake: IntakeResult.fromJson({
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
        }),
      );
      await sendText(tester, '끊어');
      expect(app.calls.intakeCalls, isEmpty);
      expect(assistantSaid(tester, '지금 진행 중인 통화가 없어요'), 1);
      await sendText(tester, '라 파스타 금요일 7시 예약해 줘');
      await settle(tester);
      expect(find.byKey(const Key('chat-confirm')), findsOneWidget);
      await sendText(tester, '끊어');
      expect(assistantSaid(tester, '지금 진행 중인 통화가 없어요'), 2);
      expect(find.byKey(const Key('chat-confirm')), findsOneWidget);
      expect(app.calls.cancelCalls, isEmpty);
      expect(app.calls.intakeCalls, hasLength(1));
    });
  });
}
