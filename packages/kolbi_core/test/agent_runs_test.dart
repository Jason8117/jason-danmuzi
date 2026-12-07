// SPEC-AGENT-001 M6 (PR②): the app's run model, repository, gates, stored ChatRun and the shared masking table.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

import 'support/runs.dart';

http.Response jsonResponse(Object? body, int status) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  group('RiskLevel (AC-023a)', () {
    test(
      'R0..R3 read as themselves; an unknown or missing value reads as R3',
      () {
        expect(RiskLevel.parse('R0'), RiskLevel.r0);
        expect(RiskLevel.parse('R1'), RiskLevel.r1);
        expect(RiskLevel.parse('R2'), RiskLevel.r2);
        expect(RiskLevel.parse('R3'), RiskLevel.r3);
        expect(RiskLevel.parse('R9'), RiskLevel.r3);
        expect(RiskLevel.parse(null), RiskLevel.r3);
        expect(RiskLevel.parse(2), RiskLevel.r3);
      },
    );

    test('labels (D-13)', () {
      expect(
        [for (final r in RiskLevel.values) r.label],
        ['공개 정보', '내 정보', '보내기', '돈·약속'],
      );
    });

    test('a step whose risk is R9 or missing is read as R3 and its card is button-only', () {
      final run = AgentRun.fromJson(
        runJson(
          status: 'awaiting_confirm',
          steps: [
            stepJson(
              id: 'a',
              risk: 'R9',
              status: 'awaiting_confirm',
              confirm: confirmJson(risk: 'R9'),
            ),
            stepJson(id: 'b', index: 1, risk: null),
          ],
        ),
      );
      expect(run.steps[0].risk, RiskLevel.r3);
      expect(run.steps[0].confirm!.risk, RiskLevel.r3);
      expect(run.steps[1].risk, RiskLevel.r3);
      expect(
        runConfirmGate(
          risk: run.steps[0].confirm!.risk,
          queueLength: 1,
          settled: true,
          sameAsSeen: true,
          busy: false,
        ),
        RunConfirmGate.needsButton,
      );
    });
  });

  group('AgentRun.fromJson', () {
    test('reads the public run shape', () {
      final run = AgentRun.fromJson(
        runJson(
          status: 'awaiting_confirm',
          planVersion: 2,
          steps: [
            stepJson(status: 'done', replanAfter: true),
            stepJson(
              id: 's2',
              index: 1,
              tool: 'phone.call',
              purpose: '예약 문의',
              risk: 'R2',
              status: 'awaiting_confirm',
              callTaskId: 't-9',
              confirm: confirmJson(
                question: '라 파스타에 전화할까요?',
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
          records: [
            {
              'id': 'rec-1',
              'at': '2026-12-06T05:00:02.000Z',
              'actor': 'ai',
              'type': 'tool_result',
              'stepId': 's1',
              'tool': 'web.read',
              'risk': 'R0',
              'text': '가격 3곳',
              'evidenceId': 'ev-1',
            },
          ],
        ),
      );
      expect(run.id, 'r-1');
      expect(run.planVersion, 2);
      expect(run.status, RunStatus.awaitingConfirm);
      expect(run.steps.first.replanAfter, isTrue);
      final confirm = run.pendingConfirm!;
      expect(confirm.step.id, 's2');
      expect(confirm.confirm.id, 'cf-1');
      expect(confirm.confirm.call!.source, RunPhoneSource.place);
      expect(confirm.confirm.call!.candidates.map((c) => c.number), [
        '02-555-0001',
        '02-555-0002',
      ]);
      expect(run.records.single.actor, RecordActor.ai);
      expect(run.records.single.evidenceId, 'ev-1');
      expect(run.steps[1].callTaskId, 't-9');
    });

    test('unknown status and actor values read on the closed side', () {
      final run = AgentRun.fromJson(
        runJson(
          status: 'teleporting',
          records: [
            {
              'id': 'x',
              'at': '2026-12-06T05:00:02.000Z',
              'actor': 'robot',
              'type': 'something_new',
              'text': 't',
            },
          ],
        ),
      );
      expect(run.status, RunStatus.unknown);
      expect(run.records.single.actor, RecordActor.system);
    });
  });

  group('runConfirmGate (AC-023b, AC-023c)', () {
    RunConfirmGate gate(
      RiskLevel risk, {
      int queueLength = 1,
      bool settled = true,
      bool sameAsSeen = true,
      bool busy = false,
      bool numberReady = true,
    }) => runConfirmGate(
      risk: risk,
      queueLength: queueLength,
      settled: settled,
      sameAsSeen: sameAsSeen,
      busy: busy,
      numberReady: numberReady,
    );

    test('R3 never by voice, whatever else holds', () {
      expect(gate(RiskLevel.r3), RunConfirmGate.needsButton);
      expect(gate(RiskLevel.r3, queueLength: 2), RunConfirmGate.needsButton);
      expect(RunConfirmGate.needsButton.text, '돈이 걸린 단계는 버튼으로 확정해 주세요');
    });

    test('R2 follows spokenApproveGate', () {
      expect(gate(RiskLevel.r2), RunConfirmGate.allowed);
      expect(gate(RiskLevel.r2, queueLength: 2), RunConfirmGate.tooMany);
      expect(gate(RiskLevel.r2, sameAsSeen: false), RunConfirmGate.changed);
      expect(gate(RiskLevel.r2, settled: false), RunConfirmGate.tooSoon);
      expect(gate(RiskLevel.r2, busy: true), RunConfirmGate.busy);
      expect(RunConfirmGate.tooMany.text, SpokenApproveGate.tooMany.text);
    });

    test('a contact call before its number is picked is not sent', () {
      expect(gate(RiskLevel.r2, numberReady: false), RunConfirmGate.pickFirst);
      expect(RunConfirmGate.pickFirst.text, '번호를 먼저 골라 주세요');
    });

    test('R0 and R1 never have a confirm card; read on the closed side', () {
      expect(gate(RiskLevel.r0), RunConfirmGate.allowed);
      expect(gate(RiskLevel.r1), RunConfirmGate.allowed);
    });
  });

  group('contactLookupFor (AC-022e)', () {
    const one = ContactCandidate(displayName: '엄마', phone: '010-1111-2222');
    const two = ContactCandidate(displayName: '엄마(회사)', phone: '02-555-6666');
    test('one, several, none, and no permission', () {
      expect(
        contactLookupFor([one], permitted: true).kind,
        ContactLookupKind.found,
      );
      expect(
        contactLookupFor([one, two], permitted: true).kind,
        ContactLookupKind.choose,
      );
      expect(
        contactLookupFor([], permitted: true).kind,
        ContactLookupKind.notFound,
      );
      expect(
        contactLookupFor([one], permitted: false).kind,
        ContactLookupKind.permissionDenied,
      );
      expect(ContactLookupKind.notFound.reason, 'contact_not_found');
      expect(
        ContactLookupKind.permissionDenied.reason,
        'contact_permission_denied',
      );
    });
  });

  group('startPreview and the step note (owner review 1, AC-022g)', () {
    RunStep parsed(
      Map<String, Object?> extra, {
      String risk = 'R2',
      String tool = 'message.send',
    }) => RunStep.fromJson({...stepJson(risk: risk, tool: tool), ...extra});

    test('reads who it reaches, the whole text and a call\'s number', () {
      final s = parsed({
        'startPreview': {
          'to': '라 파스타에 전화',
          'preview': '금요일 7시 예약 문의',
          'number': '+8221110000',
          'sourceLabel': '요청에서',
        },
      }, tool: 'phone.call');
      expect(s.startPreview!.to, '라 파스타에 전화');
      expect(s.startPreview!.preview, '금요일 7시 예약 문의');
      expect(s.startPreview!.number, '+8221110000');
      expect(s.startPreview!.sourceLabel, '요청에서');
      expect(parsed({'startPreview': 'x'}).startPreview, isNull);
      expect(parsed(const {}).startPreview, isNull);
    });

    test('a shown step goes as shown; the others still ask right before', () {
      const shown = {
        'startPreview': {'to': '동생에게', 'preview': '모임 갈게'},
      };
      expect(runStepNote(parsed(shown)), '시작하면 이대로 보내요');
      expect(runStepNote(parsed(shown, tool: 'phone.call')), '시작하면 이대로 전화해요');
      expect(runStepNote(parsed(shown, tool: 'web.submit')), '시작하면 이대로 제출해요');
      expect(runStepNote(parsed(const {})), '실행 전에 다시 물어요');
      expect(
        runStepNote(parsed(const {}, risk: 'R3', tool: 'web.pay')),
        '실행 전에 다시 물어요',
      );
      expect(
        runStepNote(parsed(const {}, risk: 'R1', tool: 'calendar.read')),
        isNull,
      );
    });
  });

  group('runSlotOf and runHasLiveCall (AC-022d, AC-022f)', () {
    test('what the slot shows for each state', () {
      RunSlot slot(String status, {List<Map<String, Object?>>? steps}) =>
          runSlotOf(AgentRun.fromJson(runJson(status: status, steps: steps)));
      expect(slot('awaiting_plan_approval'), RunSlot.plan);
      expect(
        slot(
          'awaiting_confirm',
          steps: [stepJson(status: 'awaiting_confirm', confirm: confirmJson())],
        ),
        RunSlot.confirm,
      );
      expect(slot('waiting_user'), RunSlot.handoff);
      expect(slot('running'), RunSlot.none);
      expect(slot('completed'), RunSlot.none);
    });

    test('a call in dialing, ringing or in progress warns before cancel', () {
      final run = AgentRun.fromJson(
        runJson(
          status: 'running',
          steps: [
            stepJson(tool: 'phone.call', status: 'running', callTaskId: 't-1'),
          ],
        ),
      );
      for (final s in [
        TaskStatus.dialing,
        TaskStatus.ringing,
        TaskStatus.inProgress,
      ]) {
        expect(runHasLiveCall(run, (_) => s), isTrue, reason: s.name);
      }
      for (final s in [
        TaskStatus.awaitingApproval,
        TaskStatus.completed,
        null,
      ]) {
        expect(runHasLiveCall(run, (_) => s), isFalse, reason: '$s');
      }
      expect(runCancelText(true), contains('연결된 통화는 바로 끊겨요'));
      expect(runCancelText(false), isNot(contains('연결된 통화')));
    });
  });

  group('RunsRepository (AC-022a, AC-023c, AC-023d)', () {
    late List<http.Request> requests;
    late http.Response Function(http.Request) answer;
    RunsRepository repo() => RunsRepository(
      ApiClient(
        baseUrl: 'http://server.test',
        token: 't',
        client: MockClient((request) async {
          requests.add(request);
          return answer(request);
        }),
      ),
    );
    setUp(() {
      requests = [];
      answer = (_) => jsonResponse(runJson(), 201);
    });

    test('create posts the sentence and language', () async {
      final run = await repo().create('노트북 가격 알아봐 줘', CallLanguage.ko);
      expect(run.id, 'r-1');
      expect(requests.single.url.path, '/v1/runs');
      expect(jsonDecode(requests.single.body), {
        'text': '노트북 가격 알아봐 줘',
        'language': 'ko',
      });
    });

    test('approve-plan always carries the version the card showed', () async {
      answer = (_) => jsonResponse(runJson(status: 'running'), 200);
      await repo().approvePlan('r-1', version: 2);
      expect(requests.single.url.path, '/v1/runs/r-1/approve-plan');
      expect(jsonDecode(requests.single.body), {'version': 2});
    });

    test('409 plan_changed hands back the current run', () async {
      answer = (_) => jsonResponse({
        'error': 'plan_changed',
        'message': 'The plan changed',
        'run': runJson(planVersion: 3),
      }, 409);
      await expectLater(
        repo().approvePlan('r-1', version: 2),
        throwsA(
          isA<RunPlanChanged>().having(
            (e) => e.run.planVersion,
            'planVersion',
            3,
          ),
        ),
      );
    });

    test('every step confirm carries confirmId, decision and via', () async {
      answer = (_) => jsonResponse(runJson(status: 'running'), 200);
      final r = repo();
      await r.confirmStep(
        'r-1',
        's2',
        confirmId: 'cf-1',
        decision: RunDecision.approve,
        via: ApprovalVia.spoken,
        contactNumber: '010-1111-2222',
      );
      await r.confirmStep(
        'r-1',
        's2',
        confirmId: 'cf-1',
        decision: RunDecision.approve,
        via: ApprovalVia.button,
        numberChoice: 1,
      );
      await r.confirmStep(
        'r-1',
        's2',
        confirmId: 'cf-1',
        decision: RunDecision.handoff,
        via: ApprovalVia.button,
        reason: ContactLookupKind.notFound.reason,
      );
      expect(requests.map((q) => q.url.path).toSet(), {
        '/v1/runs/r-1/steps/s2/confirm',
      });
      expect(
        [for (final q in requests) jsonDecode(q.body)],
        [
          {
            'confirmId': 'cf-1',
            'decision': 'approve',
            'via': 'spoken',
            'contactNumber': '010-1111-2222',
          },
          {
            'confirmId': 'cf-1',
            'decision': 'approve',
            'via': 'button',
            'numberChoice': 1,
          },
          {
            'confirmId': 'cf-1',
            'decision': 'handoff',
            'via': 'button',
            'reason': 'contact_not_found',
          },
        ],
      );
    });

    test('handoff-done, cancel, delete and evidence', () async {
      answer = (q) => q.url.path.contains('/evidence/')
          ? http.Response.bytes([137, 80, 78, 71], 200)
          : q.method == 'DELETE'
          ? http.Response('', 204)
          : jsonResponse(runJson(status: 'canceled'), 200);
      final r = repo();
      await r.handoffDone('r-1');
      await r.cancel('r-1');
      await r.delete('r-1');
      final bytes = await r.evidence('r-1', 'ev-1');
      expect(bytes, Uint8List.fromList([137, 80, 78, 71]));
      expect(
        [for (final q in requests) '${q.method} ${q.url.path}'],
        [
          'POST /v1/runs/r-1/handoff-done',
          'POST /v1/runs/r-1/cancel',
          'DELETE /v1/runs/r-1',
          'GET /v1/runs/r-1/evidence/ev-1',
        ],
      );
    });

    test('run events are read only here; the calls path stays null', () {
      final updated = {'type': 'run.updated', 'run': runJson()};
      final deleted = {'type': 'run.deleted', 'runId': 'r-1'};
      final snapshot = {
        'type': 'snapshot',
        'tasks': <Object>[],
        'runs': [runJson()],
      };
      expect(RunsRepository.parseEvent(updated), isA<RunUpdated>());
      expect((RunsRepository.parseEvent(deleted)! as RunDeleted).runId, 'r-1');
      expect(
        (RunsRepository.parseEvent(snapshot)! as RunsSnapshot).runs.single.id,
        'r-1',
      );
      // A snapshot without runs (feature off) says nothing about runs.
      expect(
        RunsRepository.parseEvent({'type': 'snapshot', 'tasks': <Object>[]}),
        isNull,
      );
      expect(CallsRepository.parseEvent(updated), isNull);
      expect(CallsRepository.parseEvent(deleted), isNull);
      expect(CallsRepository.parseEvent(snapshot), isA<TasksSnapshot>());
    });
  });

  group('intake context (AC-022a)', () {
    test('agentRuns only when the app shows runs', () {
      final off = intakeContextFor(
        entries: const [],
        pendingCard: PendingCardKind.none,
      );
      final on = intakeContextFor(
        entries: const [],
        pendingCard: PendingCardKind.none,
        agentRuns: true,
      );
      expect(off.containsKey('agentRuns'), isFalse);
      expect(on['agentRuns'], isTrue);
    });

    test('ChatIntent reads task', () {
      expect(ChatIntent.parse('task'), ChatIntent.task);
    });
  });

  group('ChatRun (AC-014d)', () {
    final now = DateTime.utc(2026, 12, 6, 5);
    AgentRun placeRun() => AgentRun.fromJson(
      runJson(
        status: 'awaiting_confirm',
        request: '카드 1234 5678 9012 3456 으로 결제한 곳에 전화해 줘',
        steps: [
          stepJson(
            tool: 'phone.call',
            purpose: '예약 문의 전화',
            risk: 'R2',
            status: 'awaiting_confirm',
            confirm: confirmJson(
              call: {
                'source': 'place',
                'sourceLabel': '장소 검색: 라 파스타',
                'number': '02-555-0001',
                'candidates': [
                  {'label': '라 파스타 강남', 'number': '02-555-0001'},
                  {'label': '라 파스타 역삼', 'number': '02-555-0002'},
                ],
              },
            ),
          ),
        ],
        records: [
          {
            'id': 'rec-1',
            'at': '2026-12-06T05:00:02.000Z',
            'actor': 'system',
            'type': 'confirm_requested',
            'stepId': 's1',
            'risk': 'R2',
            'text': '라 파스타에 전화할까요?',
          },
        ],
        result: {
          'outcome': 'partial',
          'summary': '예약 문의를 했어요',
          'doneSteps': ['s1'],
          'followUps': <Object>[],
        },
      ),
    );

    test('keeps id, request, step summaries, result and record lines — no candidates, no full numbers', () {
      final entry = ChatRun.fromRun(placeRun(), id: 'c-1', createdAt: now);
      final json = jsonEncode(sanitizeForStorage(entry).toJson());
      expect(json, isNot(contains('02-555-0001')));
      expect(json, isNot(contains('02-555-0002')));
      expect(json, isNot(contains('candidates')));
      expect(json, isNot(contains('1234 5678 9012 3456')));
      expect(json, contains('••••'));
      final back =
          StoredChatEntry.fromJson(
                (jsonDecode(json) as Map).cast<String, Object?>(),
              )!
              as ChatRun;
      expect(back.runId, 'r-1');
      expect(back.steps.single.purpose, '예약 문의 전화');
      expect(back.steps.single.risk, RiskLevel.r2);
      expect(back.resultSummary, '예약 문의를 했어요');
      expect(back.records.single.text, '라 파스타에 전화할까요?');
      expect(back.records.single.actor, RecordActor.system);
    });

    test('retention, masking and length follow CHAT-004 (entriesToKeep, sanitizeForStorage)', () {
      final old = ChatRun.fromRun(
        placeRun(),
        id: 'old',
        createdAt: now.subtract(const Duration(days: 8)),
      );
      final fresh = ChatRun.fromRun(placeRun(), id: 'new', createdAt: now);
      expect(
        [
          for (final e in entriesToKeep([old, fresh], now, ChatRetention.days7))
            e.id,
        ],
        ['new'],
      );
      final long = ChatRun.fromRun(
        AgentRun.fromJson(runJson(request: '가' * 3000)),
        id: 'l',
        createdAt: now,
      );
      expect(
        (sanitizeForStorage(long) as ChatRun).request.runes.length,
        chatTextLimit,
      );
    });

    test('a store keeps one ChatRun per id and updates it in place', () {
      final store = MemoryConversationStore()
        ..add(UserSaid(id: 'u', createdAt: now, text: '부탁', spoken: false))
        ..add(ChatRun.fromRun(placeRun(), id: 'c-1', createdAt: now))
        ..add(AssistantSaid(id: 'a', createdAt: now, text: '네'));
      final done = AgentRun.fromJson(runJson(status: 'completed'));
      store.update(ChatRun.fromRun(done, id: 'c-1', createdAt: now));
      expect([for (final e in store.entries) e.id], ['u', 'c-1', 'a']);
      expect((store.entries[1] as ChatRun).status, RunStatus.completed);
    });
  });

  // AC-012c: the shared table the server runs too (server/src/agent/mask.test.ts), here against maskForStorage.
  group('shared masking table, app side (AC-012c)', () {
    final file = File('../../server/src/agent/__fixtures__/mask-table.json');
    final rows = (jsonDecode(file.readAsStringSync()) as List)
        .cast<Map<String, Object?>>();
    test('has 14 same-span rows and 6 difference rows', () {
      expect(rows, hasLength(20));
      expect(rows.where((r) => r['sameSpanAsApp'] == true), hasLength(14));
    });
    for (final row in rows) {
      final text = row['text']! as String;
      final server = (row['server']! as String).replaceAll('[민감정보 삭제]', '••••');
      test('${row['note']}', () {
        final app = maskForStorage(text);
        if (row['sameSpanAsApp'] == true) {
          expect(app, server, reason: text);
        } else {
          // The recorded difference: the app joins and masks a run the server keeps.
          expect(app, isNot(server), reason: text);
          expect(app, contains('••••'), reason: text);
          expect(server, text, reason: 'the server keeps this row');
        }
      });
    }
  });
}
