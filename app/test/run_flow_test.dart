// SPEC-AGENT-001 M6 (PR②): runs in the conversation — the intake path, the plan card, step confirms (button and
// voice), contact numbers, hand-off, cancel and the stored line (AC-014d, AC-021..AC-023). Only fakes: no server.
import 'dart:convert';
import 'dart:typed_data';

import 'package:callmate/features/assistant/contacts/contacts_port.dart'
    show ContactsPermission;
import 'package:callmate/shell/run_feed.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'chat_storage_test.dart' show deleteEntry;
import 'chat_test.dart' show pumpChat, sendText, ChatApp;
import 'intent_flow_test.dart' show intent;
import 'support/fake_contacts.dart';
import 'support/shell_support.dart';

const runsServer = ServerInfo(
  realCalls: false,
  brain: 'openai',
  features: {'intent', 'intake_target', 'agent_runs'},
);
const plainServer = ServerInfo(
  realCalls: false,
  brain: 'openai',
  features: {'intent', 'intake_target'},
);

Map<String, Object?> step({
  String id = 'a',
  int index = 0,
  String tool = 'web.read',
  String purpose = '가격 읽기',
  String risk = 'R0',
  String status = 'pending',
  Map<String, Object?>? confirm,
  bool replanAfter = false,
  String? callTaskId,
  String? handoff,
}) => {
  'id': id,
  'index': index,
  'tool': tool,
  'purpose': purpose,
  'risk': risk,
  'status': status,
  'confirm': ?confirm,
  'replanAfter': ?(replanAfter ? true : null),
  'callTaskId': ?callTaskId,
  'handoff': ?(handoff == null ? null : {'reason': handoff}),
};

Map<String, Object?> confirm({
  String id = 'cf-1',
  String risk = 'R2',
  String question = '엄마에게 보낼까요?',
  Map<String, Object?>? call,
  int? amountWon,
}) => {
  'id': id,
  'risk': risk,
  'question': question,
  'preview': '조금 늦어요',
  'status': 'pending',
  'call': ?call,
  'amountWon': ?amountWon,
};

AgentRun run({
  String id = 'r-1',
  int version = 1,
  int planVersion = 1,
  String status = 'awaiting_plan_approval',
  List<Map<String, Object?>>? steps,
}) => AgentRun.fromJson({
  'id': id,
  'version': version,
  'planVersion': planVersion,
  'status': status,
  'request': '노트북 가격 알아보고 주문 직전까지 해 줘',
  'steps':
      steps ??
      [
        step(replanAfter: true),
        step(id: 'b', index: 1, tool: 'web.pay', purpose: '결제 직전', risk: 'R3'),
      ],
  'records': <Object>[],
  'createdAt': '2026-11-26T03:00:00Z',
  'updatedAt': '2026-11-26T03:00:00Z',
});

class FakeRunsRepository extends RunsRepository {
  FakeRunsRepository()
    : super(ApiClient(baseUrl: 'http://fake.invalid', token: ''));

  final log = <String>[];
  final confirms = <Map<String, Object?>>[];
  final approvedVersions = <int>[];
  AgentRun? created;
  AgentRun? next;
  AgentRun? planChanged;

  AgentRun _answer(AgentRun fallback) => next ?? fallback;

  /// SPEC-MEM-001: every run body, in order (the same object a resend would post).
  final bodies = <RunCreateBody>[];

  @override
  Future<AgentRun> createBody(RunCreateBody body) async {
    log.add('create:${body.text}');
    bodies.add(body);
    return created!;
  }

  @override
  Future<AgentRun> approvePlan(String id, {required int version}) async {
    log.add('approve');
    approvedVersions.add(version);
    if (planChanged case final changed?) {
      planChanged = null;
      throw RunPlanChanged(changed);
    }
    return _answer(run(id: id, version: 9, status: 'running'));
  }

  @override
  Future<AgentRun> confirmStep(
    String runId,
    String stepId, {
    required String confirmId,
    required RunDecision decision,
    required ApprovalVia via,
    String? contactNumber,
    int? numberChoice,
    String? reason,
  }) async {
    log.add('confirm');
    confirms.add({
      'stepId': stepId,
      'confirmId': confirmId,
      'decision': decision.name,
      'via': via.name,
      'contactNumber': ?contactNumber,
      'numberChoice': ?numberChoice,
      'reason': ?reason,
    });
    return _answer(run(id: runId, version: 9, status: 'running'));
  }

  @override
  Future<AgentRun> handoffDone(String id) async {
    log.add('handoffDone');
    return _answer(run(id: id, version: 9, status: 'running'));
  }

  @override
  Future<AgentRun> cancel(String id) async {
    log.add('cancel');
    return run(id: id, version: 9, status: 'canceled');
  }

  @override
  Future<void> delete(String id) async => log.add('delete:$id');

  /// Evidence ids the server no longer has (404).
  final goneEvidence = <String>{};

  @override
  Future<Uint8List> evidence(String runId, String evidenceId) async {
    log.add('evidence:$evidenceId');
    if (goneEvidence.contains(evidenceId)) {
      throw const ApiException('not_found', 'gone', statusCode: 404);
    }
    return Uint8List.fromList(base64Decode(_png));
  }
}

/// A 1x1 PNG.
const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

Future<(ChatApp, FakeRunsRepository)> start(
  WidgetTester tester, {
  required AgentRun created,
  ServerInfo server = runsServer,
  FakeContacts? contacts,
  List<CallTask> tasks = const [],
}) async {
  final runs = FakeRunsRepository()..created = created;
  final app = await pumpChat(
    tester,
    intake: intent('task', confidence: 0.88),
    contacts: contacts,
    setup: (repo) {
      repo.serverInfoResult = server;
      repo.tasks = tasks;
    },
    overrides: [runsRepositoryProvider.overrideWithValue(runs)],
  );
  return (app, runs);
}

/// The sentence the server reads as task, and the run it plans.
Future<void> ask(WidgetTester tester) =>
    sendText(tester, '노트북 가격 알아보고 주문 직전까지 해 줘');

/// The step confirm drawn inside the run's one card (owner review 1).
Finder slotConfirm(String id) => find.byKey(Key('chat-run-confirm-$id'));

void main() {
  group('the intake path (AC-022a, AC-021)', () {
    testWidgets(
      'agent_runs listed: the context says agentRuns, task posts the sentence, the plan card shows',
      (tester) async {
        final (app, runs) = await start(tester, created: run());
        await ask(tester);
        expect(app.calls.intakeContexts.single['agentRuns'], isTrue);
        expect(runs.log, ['create:노트북 가격 알아보고 주문 직전까지 해 줘']);
        // Owner review 1: one card for the run, in the conversation only (no copy in the "지금 할 일" slot).
        final slot = find.byKey(const Key('chat-run-r-1'));
        expect(slot, findsOneWidget);
        expect(find.byType(RunCard), findsOneWidget);
        expect(find.text('할 일 계획'), findsOneWidget);
        expect(
          find.descendant(of: slot, matching: find.byType(RiskChip)),
          findsNWidgets(2),
        );
        expect(
          find.descendant(of: slot, matching: find.text('알아본 뒤 다음 단계를 정해요')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: slot, matching: find.text('실행 전에 다시 물어요')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: slot,
            matching: find.widgetWithText(FilledButton, '시작'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'no agent_runs: no agentRuns in the context, and task never posts a run',
      (tester) async {
        final (app, runs) = await start(
          tester,
          created: run(),
          server: plainServer,
        );
        await ask(tester);
        expect(
          app.calls.intakeContexts.single.containsKey('agentRuns'),
          isFalse,
        );
        expect(runs.log, isEmpty);
      },
    );

    testWidgets(
      'a refused run says so and shows the server sentence on its card',
      (tester) async {
        final refused = AgentRun.fromJson({
          'id': 'r-1',
          'version': 1,
          'planVersion': 1,
          'status': 'refused',
          'request': '주식 사 줘',
          'steps': <Object>[],
          'refusal': {
            'category': 'investment_crypto',
            'message': '투자 거래는 콜비가 대신하지 않아요.',
          },
          'createdAt': '2026-11-26T03:00:00Z',
        });
        await start(tester, created: refused);
        await ask(tester);
        expect(find.text('이 일은 콜비가 대신하지 않아요'), findsOneWidget);
        expect(find.text('투자 거래는 콜비가 대신하지 않아요.'), findsOneWidget);
      },
    );
  });

  group('one card per run (owner review 1, AC-022a, AC-022g)', () {
    Map<String, Object?> shownSend({String status = 'pending'}) => {
      ...step(
        id: 'b',
        index: 1,
        tool: 'message.send',
        purpose: '동생에게 문자 보내기',
        risk: 'R2',
        status: status,
      ),
      'startPreview': {'to': '동생에게', 'preview': '오늘 모임 갈게'},
    };

    testWidgets(
      'the plan shows the whole text the R2 step sends and "시작하면 이대로 보내요"; [시작] is the only press',
      (tester) async {
        final (_, runs) = await start(
          tester,
          created: run(steps: [step(), shownSend()]),
        );
        runs.next = run(
          version: 9,
          status: 'completed',
          steps: [
            step(status: 'done'),
            shownSend(status: 'done'),
          ],
        );
        await ask(tester);
        final card = find.byKey(const Key('chat-run-r-1'));
        for (final text in ['동생에게', '오늘 모임 갈게', '시작하면 이대로 보내요']) {
          expect(
            find.descendant(of: card, matching: find.text(text)),
            findsOneWidget,
          );
        }
        expect(find.text('실행 전에 다시 물어요'), findsNothing);
        await tapAndSettle(tester, find.widgetWithText(FilledButton, '시작'));
        expect(runs.log, ['create:노트북 가격 알아보고 주문 직전까지 해 줘', 'approve']);
        expect(runs.confirms, isEmpty);
        expect(find.byType(RunCard), findsOneWidget);
        expect(find.text('할 일 끝남'), findsOneWidget);
        expect(find.widgetWithText(FilledButton, '보내기'), findsNothing);
      },
    );

    testWidgets(
      'a step confirm and a hand-off change the same card; nothing is drawn in the slot',
      (tester) async {
        final (app, _) = await start(
          tester,
          created: run(
            status: 'awaiting_confirm',
            steps: [
              step(
                id: 's',
                tool: 'message.send',
                purpose: '보내기',
                risk: 'R2',
                status: 'awaiting_confirm',
                confirm: confirm(),
              ),
            ],
          ),
        );
        await ask(tester);
        final card = find.byKey(const Key('chat-run-r-1'));
        expect(find.byType(RunCard), findsOneWidget);
        expect(
          find.descendant(of: card, matching: slotConfirm('cf-1')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: card,
            matching: find.widgetWithText(FilledButton, '보내기'),
          ),
          findsOneWidget,
        );
        app.calls.live.emit({
          'type': 'run.updated',
          'run': {
            'id': 'r-1',
            'version': 8,
            'planVersion': 1,
            'status': 'waiting_user',
            'request': '노트북 가격 알아봐 줘',
            'steps': [
              step(
                status: 'handoff',
                risk: 'R2',
                handoff: 'identity_verification',
              ),
            ],
            'records': <Object>[],
            'createdAt': '2026-11-26T03:00:00Z',
          },
        });
        await settle(tester);
        expect(find.byType(RunCard), findsOneWidget);
        expect(
          find.descendant(
            of: card,
            matching: find.widgetWithText(FilledButton, '다 했어요'),
          ),
          findsOneWidget,
        );
      },
    );
  });

  group('[시작] (AC-023d)', () {
    testWidgets(
      'sends the card\'s planVersion; plan_changed redraws the new plan and approves nothing',
      (tester) async {
        final (_, runs) = await start(tester, created: run(planVersion: 2));
        runs.planChanged = run(
          version: 5,
          planVersion: 3,
          steps: [step(purpose: '새 단계')],
        );
        await ask(tester);
        await tapAndSettle(tester, find.widgetWithText(FilledButton, '시작'));
        expect(runs.approvedVersions, [2]);
        expect(find.text('계획이 바뀌었어요'), findsOneWidget);
        expect(find.text('새 단계'), findsWidgets);
        // Only another press approves, with the new version.
        await tapAndSettle(tester, find.widgetWithText(FilledButton, '시작'));
        expect(runs.approvedVersions, [2, 3]);
      },
    );
  });

  group('step confirms (AC-023b, AC-023c)', () {
    AgentRun waiting(
      String risk, {
      Map<String, Object?>? call,
      String tool = 'message.send',
    }) => run(
      status: 'awaiting_confirm',
      steps: [
        step(
          id: 's',
          tool: tool,
          purpose: '보내기',
          risk: risk,
          status: 'awaiting_confirm',
          confirm: confirm(risk: risk, call: call),
        ),
      ],
    );

    testWidgets('R3: "승인" is not sent and the money sentence is said', (
      tester,
    ) async {
      final (_, runs) = await start(tester, created: waiting('R3'));
      await ask(tester);
      expect(slotConfirm('cf-1'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await sendText(tester, '승인');
      expect(runs.confirms, isEmpty);
      expect(find.text('돈이 걸린 단계는 버튼으로 확정해 주세요'), findsOneWidget);
    });

    testWidgets(
      'R2: "승인" after two seconds goes with via spoken and the card\'s confirmId',
      (tester) async {
        final (_, runs) = await start(tester, created: waiting('R2'));
        await ask(tester);
        await tester.pump(const Duration(milliseconds: 2100));
        await sendText(tester, '승인');
        expect(runs.confirms, [
          {
            'stepId': 's',
            'confirmId': 'cf-1',
            'decision': 'approve',
            'via': 'spoken',
          },
        ]);
      },
    );

    testWidgets('R2: "승인" right away is too soon', (tester) async {
      final (_, runs) = await start(tester, created: waiting('R2'));
      await ask(tester);
      await sendText(tester, '승인');
      expect(runs.confirms, isEmpty);
      expect(find.text(SpokenApproveGate.tooSoon.text!), findsOneWidget);
    });

    testWidgets('buttons send via button; [하지 않기] rejects', (tester) async {
      final (_, runs) = await start(tester, created: waiting('R3'));
      await ask(tester);
      await tapAndSettle(tester, find.widgetWithText(TextButton, '하지 않기'));
      expect(runs.confirms.single, {
        'stepId': 's',
        'confirmId': 'cf-1',
        'decision': 'reject',
        'via': 'button',
      });
    });

    testWidgets('a phone call shows the full number and its source', (
      tester,
    ) async {
      await start(
        tester,
        created: waiting(
          'R2',
          tool: 'phone.call',
          call: {
            'source': 'request',
            'sourceLabel': '요청에서',
            'number': '010-1234-5678',
          },
        ),
      );
      await ask(tester);
      expect(
        find.descendant(
          of: slotConfirm('cf-1'),
          matching: find.text('010-1234-5678'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: slotConfirm('cf-1'), matching: find.text('요청에서')),
        findsOneWidget,
      );
    });

    testWidgets(
      'place candidates: [보내기] waits for a pick, then numberChoice goes along',
      (tester) async {
        final (_, runs) = await start(
          tester,
          created: waiting(
            'R2',
            tool: 'phone.call',
            call: {
              'source': 'place',
              'sourceLabel': '장소 검색: 라 파스타',
              'candidates': [
                {'label': '라 파스타 강남', 'number': '02-555-0001'},
                {'label': '라 파스타 역삼', 'number': '02-555-0002'},
              ],
            },
          ),
        );
        await ask(tester);
        final sendButton = find.descendant(
          // The confirm's buttons are the run card's own buttons (one card).
          of: find.byKey(const Key('chat-run-r-1')),
          matching: find.widgetWithText(FilledButton, '보내기'),
        );
        expect(tester.widget<FilledButton>(sendButton).onPressed, isNull);
        await tapAndSettle(tester, find.text('라 파스타 역삼'));
        await tapAndSettle(tester, sendButton);
        expect(runs.confirms.single, {
          'stepId': 's',
          'confirmId': 'cf-1',
          'decision': 'approve',
          'via': 'button',
          'numberChoice': 1,
        });
      },
    );
  });

  group('contact numbers (AC-022e, AC-023c)', () {
    AgentRun contactRun() => run(
      status: 'awaiting_confirm',
      steps: [
        step(
          id: 's',
          tool: 'phone.call',
          purpose: '엄마에게 전화',
          risk: 'R2',
          status: 'awaiting_confirm',
          confirm: confirm(
            question: '엄마에게 전화할까요?',
            call: {
              'source': 'contact',
              'sourceLabel': "연락처에서 '엄마'",
              'contactQuery': '엄마',
            },
          ),
        ),
      ],
    );

    testWidgets(
      'one contact: its name and full number, and contactNumber goes with the button',
      (tester) async {
        final (_, runs) = await start(
          tester,
          created: contactRun(),
          contacts: FakeContacts(
            status: ContactsPermission.granted,
            contacts: [
              const DeviceContact(displayName: '엄마', phones: ['010-3333-0001']),
            ],
          ),
        );
        await ask(tester);
        expect(find.text('010-3333-0001'), findsOneWidget);
        await tapAndSettle(tester, find.widgetWithText(FilledButton, '보내기'));
        expect(runs.confirms.single['contactNumber'], '010-3333-0001');
      },
    );

    testWidgets(
      'two contacts: "승인" before a pick asks for the number; after the pick it carries it',
      (tester) async {
        final (_, runs) = await start(
          tester,
          created: contactRun(),
          contacts: FakeContacts(
            status: ContactsPermission.granted,
            contacts: [
              const DeviceContact(displayName: '엄마', phones: ['010-3333-0001']),
              const DeviceContact(
                displayName: '엄마(회사)',
                phones: ['02-555-6666'],
              ),
            ],
          ),
        );
        await ask(tester);
        await tester.pump(const Duration(milliseconds: 2100));
        await sendText(tester, '승인');
        expect(runs.confirms, isEmpty);
        expect(find.text('번호를 먼저 골라 주세요'), findsOneWidget);
        await tapAndSettle(tester, find.text('엄마(회사)'));
        await sendText(tester, '승인');
        expect(runs.confirms.single, {
          'stepId': 's',
          'confirmId': 'cf-1',
          'decision': 'approve',
          'via': 'spoken',
          'contactNumber': '02-555-6666',
        });
      },
    );

    testWidgets(
      'not found: the sentence and [직접 걸게요] hands it over with contact_not_found',
      (tester) async {
        final (_, runs) = await start(
          tester,
          created: contactRun(),
          contacts: FakeContacts(
            status: ContactsPermission.granted,
            contacts: const [],
          ),
        );
        await ask(tester);
        expect(find.text('연락처에서 번호를 찾지 못했어요'), findsOneWidget);
        await tapAndSettle(tester, find.text('직접 걸게요'));
        expect(runs.confirms.single, {
          'stepId': 's',
          'confirmId': 'cf-1',
          'decision': 'handoff',
          'via': 'button',
          'reason': 'contact_not_found',
        });
      },
    );

    testWidgets('no permission: contact_permission_denied', (tester) async {
      final (_, runs) = await start(
        tester,
        created: contactRun(),
        contacts: FakeContacts(status: ContactsPermission.denied),
      );
      await ask(tester);
      await tapAndSettle(tester, find.text('직접 걸게요'));
      expect(runs.confirms.single['reason'], 'contact_permission_denied');
    });
  });

  group('hand-off and cancel (AC-022d, AC-022f)', () {
    testWidgets('waiting_user: "이 단계는 직접 해 주세요", [다 했어요] goes on', (
      tester,
    ) async {
      final (_, runs) = await start(
        tester,
        created: run(
          status: 'waiting_user',
          steps: [step(status: 'handoff', handoff: 'identity_verification')],
        ),
      );
      await ask(tester);
      expect(find.text('이 단계는 직접 해 주세요'), findsOneWidget);
      await tapAndSettle(tester, find.text('다 했어요'));
      expect(runs.log.last, 'handoffDone');
    });

    for (final (live, status) in [
      (true, 'in_progress'),
      (false, 'completed'),
    ]) {
      testWidgets(
        'cancel with a call ${live ? 'connected' : 'not connected'}',
        (tester) async {
          final (_, runs) = await start(
            tester,
            created: run(
              status: 'running',
              steps: [
                step(
                  tool: 'phone.call',
                  risk: 'R2',
                  status: 'running',
                  callTaskId: 't-1',
                ),
              ],
            ),
            tasks: [shellTask('t-1', '라 파스타', status: status)],
          );
          await ask(tester);
          await tapAndSettle(
            tester,
            find.descendant(
              of: find.byKey(const Key('chat-run-r-1')),
              matching: find.widgetWithText(TextButton, '취소'),
            ),
          );
          expect(find.byKey(const Key('run-cancel-dialog')), findsOneWidget);
          expect(
            find.textContaining('연결된 통화는 바로 끊겨요'),
            live ? findsOneWidget : findsNothing,
          );
          expect(runs.log, isNot(contains('cancel')));
          await tapAndSettle(tester, find.widgetWithText(FilledButton, '멈추기'));
          expect(runs.log.last, 'cancel');
        },
      );
    }
  });

  group(
    'records, evidence, live updates, large text (AC-022b, AC-022c, AC-020)',
    () {
      AgentRun finished() => AgentRun.fromJson({
        'id': 'r-1',
        'version': 4,
        'planVersion': 1,
        'status': 'completed',
        'request': '노트북 가격 알아봐 줘',
        'steps': [step(status: 'done')],
        'records': [
          {
            'at': '2026-11-26T03:00:01Z',
            'actor': 'user',
            'type': 'plan_approved',
            'text': '계획 확인',
          },
          {
            'at': '2026-11-26T03:00:02Z',
            'actor': 'ai',
            'type': 'tool_result',
            'risk': 'R0',
            'text': '가격 3곳',
            'evidenceId': 'ev-1',
          },
          {
            'at': '2026-11-26T03:00:03Z',
            'actor': 'ai',
            'type': 'tool_result',
            'text': '요약',
            'evidenceId': 'ev-2',
          },
        ],
        'result': {
          'outcome': 'success',
          'summary': 'A몰이 가장 싸요',
          'doneSteps': ['a'],
          'followUps': <Object>[],
        },
        'createdAt': '2026-11-26T03:00:00Z',
      });

      testWidgets(
        '[기록 보기]: "AI가 함" lines, [증거 보기] fetches the image; a removed one says so',
        (tester) async {
          final (_, runs) = await start(tester, created: finished());
          runs.goneEvidence.add('ev-2');
          await ask(tester);
          await tapAndSettle(tester, find.text('기록 보기'));
          expect(find.text('행동 기록'), findsOneWidget);
          expect(find.text('AI가 함'), findsNWidgets(2));
          expect(find.text('내가 함'), findsOneWidget);
          await tapAndSettle(tester, find.text('증거 보기').first);
          expect(runs.log.last, 'evidence:ev-1');
          expect(find.byKey(const Key('run-evidence-image')), findsOneWidget);
          await tester.tapAt(const Offset(5, 5));
          await settle(tester);
          await tapAndSettle(tester, find.text('증거 보기').last);
          expect(runs.log.last, 'evidence:ev-2');
          expect(find.text('증거가 지워졌어요'), findsOneWidget);
        },
      );

      testWidgets(
        '[기록 보기]: [닫기] closes the sheet, and the sheet leaves room above it',
        (tester) async {
          await start(tester, created: finished());
          await ask(tester);
          await tapAndSettle(tester, find.text('기록 보기'));
          expect(find.text('행동 기록'), findsOneWidget);
          final screen = tester.getSize(find.byType(MaterialApp));
          final sheet = tester.getRect(find.byType(BottomSheet));
          expect(sheet.top, greaterThan(screen.height * 0.05));
          await tapAndSettle(
            tester,
            find.byKey(const Key('run-records-close')),
          );
          expect(find.text('행동 기록'), findsNothing);
        },
      );

      testWidgets('run.updated from the live channel redraws the card', (
        tester,
      ) async {
        final (app, _) = await start(tester, created: run());
        await ask(tester);
        expect(find.widgetWithText(FilledButton, '시작'), findsOneWidget);
        app.calls.live.emit({
          'type': 'run.updated',
          'run': {
            'id': 'r-1',
            'version': 7,
            'planVersion': 1,
            'status': 'completed',
            'request': '노트북 가격 알아봐 줘',
            'steps': [step(status: 'done')],
            'records': <Object>[],
            'result': {
              'outcome': 'success',
              'summary': '끝났어요',
              'doneSteps': ['a'],
              'followUps': <Object>[],
            },
            'createdAt': '2026-11-26T03:00:00Z',
          },
        });
        await settle(tester);
        expect(find.widgetWithText(FilledButton, '시작'), findsNothing);
        expect(find.byType(RunCard), findsOneWidget);
        expect(find.text('끝났어요'), findsOneWidget);
        // The stored line follows the run, in place (REQ-014).
        final stored = app.store.entries.whereType<ChatRun>().single;
        expect(stored.status, RunStatus.completed);
        expect(stored.resultSummary, '끝났어요');
      });

      testWidgets(
        '360x640 at text scale 2.0: the plan and the confirm cards draw without overflow',
        (tester) async {
          final runs = FakeRunsRepository()
            ..created = run(
              status: 'awaiting_confirm',
              steps: [
                step(
                  id: 's',
                  tool: 'web.pay',
                  purpose: '결제 직전',
                  risk: 'R3',
                  status: 'awaiting_confirm',
                  confirm: confirm(
                    risk: 'R3',
                    amountWon: 30000,
                    question: '결제할까요?',
                  ),
                ),
              ],
            );
          await pumpChat(
            tester,
            intake: intent('task', confidence: 0.88),
            size: const Size(360, 640),
            textScale: 2,
            setup: (repo) => repo.serverInfoResult = runsServer,
            overrides: [runsRepositoryProvider.overrideWithValue(runs)],
          );
          await ask(tester);
          expect(tester.takeException(), isNull);
          expect(slotConfirm('cf-1'), findsOneWidget);
        },
      );
    },
  );

  group('the stored line (AC-014d)', () {
    testWidgets(
      'kept in the conversation store without the place candidates or a full number',
      (tester) async {
        final (app, _) = await start(
          tester,
          created: run(
            status: 'awaiting_confirm',
            steps: [
              step(
                id: 's',
                tool: 'phone.call',
                purpose: '예약 문의',
                risk: 'R2',
                status: 'awaiting_confirm',
                confirm: confirm(
                  call: {
                    'source': 'place',
                    'sourceLabel': '장소 검색: 라 파스타',
                    'candidates': [
                      {'label': '라 파스타 강남', 'number': '02-555-0001'},
                      {'label': '라 파스타 역삼', 'number': '02-555-0002'},
                    ],
                  },
                ),
              ),
            ],
          ),
        );
        await ask(tester);
        final stored = app.store.entries.whereType<ChatRun>().single;
        final json = jsonEncode(stored.toJson());
        expect(stored.runId, 'r-1');
        expect(json, isNot(contains('02-555-0001')));
        expect(json, isNot(contains('02-555-0002')));
        expect(json, isNot(contains('candidates')));
      },
    );

    testWidgets(
      'deleting the line deletes the run on the server too (OD-4 (A))',
      (tester) async {
        final (app, runs) = await start(
          tester,
          created: run(status: 'completed'),
        );
        await ask(tester);
        final line = app.store.entries.whereType<ChatRun>().single;
        await deleteEntry(tester, line.id);
        expect(app.store.entries.whereType<ChatRun>(), isEmpty);
        expect(runs.log, contains('delete:r-1'));
      },
    );
  });
}
