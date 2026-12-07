// SPEC-SRV-001 M6: the app behaviours the new server fields turn on. Only fakes: no real calls, no real model
// or Kakao request (epic D-6). Feature-gated behaviours are switched on through the fake `/v1/config`.
import 'package:callmate/features/calls/presentation/widgets/call_task_tile.dart';
import 'package:callmate/shell/chat_cards.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'chat_approval_test.dart' as ap;
import 'chat_design_test.dart' as ds;
import 'chat_task_card_test.dart' as tc;
import 'chat_test.dart' as ct;
import 'support/fake_places_repository.dart';
import 'support/shell_support.dart';

const _uuidV4 =
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$';

ServerInfo server(Set<String> features, {bool realCalls = false}) => ServerInfo(
  provider: realCalls ? 'kat' : 'simulated',
  realCalls: realCalls,
  brain: 'openai',
  mode: realCalls ? 'live' : 'practice',
  features: features,
);

IntakeResult intake(
  Map<String, dynamic> top, {
  String? name,
  String? phone,
  List<String> missing = const [],
}) => IntakeResult.fromJson({
  'draft': {
    'targetName': name,
    'phoneNumber': phone,
    'goal': '금요일 7시 2명 예약',
    'conditions': <String>[],
    'language': 'ko',
  },
  'missing': missing,
  'phoneSource': phone == null ? null : 'history',
  'source': 'llm',
  ...top,
});

const scheduleLine = '정한 시각에 거는 전화는 아직 못 해요. 지금 걸려면 확인하고 시작해 주세요';
final placesCard = find.byKey(const Key('chat-places'));
final countdown = find.byKey(const Key('chat-countdown'));

int said(WidgetTester tester, String text) => ap.assistantSaid(tester, text);

void main() {
  group('one keyed resend (AC-005)', () {
    testWidgets('a network error is resent once with the same request object', (
      tester,
    ) async {
      final app = await ct.pumpChat(
        tester,
        prefs: ct.confirmMode,
        intake: ct.readyResult(),
        setup: (r) => r
          ..serverInfoResult = server({'idempotency'})
          ..createErrors.add(
            const ApiException('network', 'Request timed out'),
          ),
      );
      await ct.sendText(tester, '라 파스타 예약해 줘');
      await tester.tap(find.byKey(ct.confirmStart));
      await settle(tester);
      final requests = app.calls.createRequests;
      expect(requests, hasLength(2));
      expect(identical(requests[0], requests[1]), isTrue);
      expect(requests[0].idempotencyKey, matches(RegExp(_uuidV4)));
      expect(find.text('전화가 걸렸을 수도 있어요. 업무 탭에서 먼저 확인해 주세요'), findsNothing);
      expect(find.byKey(const Key('chat-task-task-9')), findsOneWidget);
    });

    testWidgets(
      'two network errors: the "may have called" line and one list read',
      (tester) async {
        final app = await ct.pumpChat(
          tester,
          prefs: ct.confirmMode,
          intake: ct.readyResult(),
          setup: (r) => r
            ..serverInfoResult = server({'idempotency'})
            ..createErrors.addAll(const [
              ApiException('network', 'a'),
              ApiException('network', 'b'),
            ]),
        );
        await ct.sendText(tester, '라 파스타 예약해 줘');
        final before = app.calls.listCalls;
        await tester.tap(find.byKey(ct.confirmStart));
        await settle(tester);
        expect(app.calls.createRequests, hasLength(2));
        expect(find.text('전화가 걸렸을 수도 있어요. 업무 탭에서 먼저 확인해 주세요'), findsOneWidget);
        expect(app.calls.listCalls, before + 1);
      },
    );

    testWidgets('422 idempotency_key_reused: no resend and its own line', (
      tester,
    ) async {
      final app = await ct.pumpChat(
        tester,
        prefs: ct.confirmMode,
        intake: ct.readyResult(),
        setup: (r) => r
          ..serverInfoResult = server({'idempotency'})
          ..createErrors.add(
            const ApiException('idempotency_key_reused', 'x', statusCode: 422),
          ),
      );
      await ct.sendText(tester, '라 파스타 예약해 줘');
      await tester.tap(find.byKey(ct.confirmStart));
      await settle(tester);
      expect(app.calls.createRequests, hasLength(1));
      expect(said(tester, '같은 시작 요청이 이미 처리됐어요. 업무 탭에서 확인해 주세요'), 1);
    });

    testWidgets('without the feature: one request and no key', (tester) async {
      final app = await ct.pumpChat(
        tester,
        prefs: ct.confirmMode,
        intake: ct.readyResult(),
        setup: (r) => r.createErrors.add(const ApiException('network', 'x')),
      );
      await ct.sendText(tester, '라 파스타 예약해 줘');
      await tester.tap(find.byKey(ct.confirmStart));
      await settle(tester);
      expect(app.calls.createRequests, hasLength(1));
      expect(app.calls.createRequests.single.idempotencyKey, isNull);
    });
  });

  group('person and call-time branches (AC-011, AC-012)', () {
    testWidgets(
      'a person without a number is asked for it; no place search, no countdown',
      (tester) async {
        final app = await ct.pumpChat(
          tester,
          intake: intake(
            {'targetKind': 'person'},
            name: '엄마',
            missing: const ['phoneNumber'],
          ),
          setup: (r) => r.serverInfoResult = server({'intake_target'}),
        );
        await ct.sendText(tester, '엄마한테 전화해 줘');
        expect(said(tester, '엄마의 전화번호를 알려 주세요'), 1);
        expect(ct.confirmCard, findsOneWidget);
        expect(
          tester
              .widget<TextField>(find.byKey(const Key('plan-phone-field')))
              .autofocus,
          isTrue,
        );
        expect(placesCard, findsNothing);
        expect(countdown, findsNothing);
        expect(app.places.queries, isEmpty);
      },
    );

    testWidgets(
      'no name: the generic question; with a call time the schedule line comes first',
      (tester) async {
        await ct.pumpChat(
          tester,
          intake: intake(
            {'targetKind': 'person'},
            missing: const ['phoneNumber', 'targetName'],
          ),
          setup: (r) => r.serverInfoResult = server({'intake_target'}),
        );
        await ct.sendText(tester, '그분께 내일 일정 물어봐 줘');
        expect(said(tester, '전화할 분의 번호를 알려 주세요'), 1);

        await ct.pumpChat(
          tester,
          intake: intake(
            {
              'targetKind': 'person',
              'callAt': '2026-12-02T10:00:00+09:00',
              'callAtRequested': true,
            },
            name: '엄마',
            missing: const ['phoneNumber'],
          ),
          setup: (r) => r.serverInfoResult = server({'intake_target'}),
        );
        await ct.sendText(tester, '내일 오전 10시에 엄마한테 전화해 줘');
        final lines = ap
            .chatEntries(tester)
            .whereType<AssistantSaid>()
            .map((e) => e.text)
            .toList();
        expect(
          lines.indexOf(scheduleLine),
          lessThan(lines.indexOf('엄마의 전화번호를 알려 주세요')),
        );
        expect(ct.confirmCard, findsOneWidget);
      },
    );

    testWidgets(
      'without intake_target the person path is today\'s place search',
      (tester) async {
        await ct.pumpChat(
          tester,
          intake: intake(
            {'targetKind': 'person'},
            name: '엄마',
            missing: const ['phoneNumber'],
          ),
        );
        await ct.sendText(tester, '엄마한테 전화해 줘');
        expect(placesCard, findsOneWidget);
      },
    );

    testWidgets(
      '(a)(b) a call time or a requested one: no countdown, the line and the confirm card',
      (tester) async {
        for (final top in [
          {'callAt': '2026-12-02T10:00:00+09:00', 'callAtRequested': true},
          {'callAt': null, 'callAtRequested': true},
        ]) {
          final app = await ct.pumpChat(
            tester,
            intake: intake(top, name: '라 파스타', phone: '+8221234567'),
            setup: (r) =>
                r.serverInfoResult = server({'intake_target'}, realCalls: true),
          );
          await ct.sendText(tester, '라 파스타 예약해 줘');
          await tester.pump(const Duration(seconds: 10));
          expect(countdown, findsNothing, reason: '$top');
          expect(said(tester, scheduleLine), 1, reason: '$top');
          expect(ct.confirmCard, findsOneWidget, reason: '$top');
          expect(app.calls.createRequests, isEmpty);
          await tester.tap(find.byKey(ct.confirmStart));
          await settle(tester);
          expect(
            app.calls.createRequests,
            hasLength(1),
            reason: 'the confirm card still starts at once',
          );
        }
      },
    );

    testWidgets(
      '(c)(d) a place request with a call time: no auto pick; a chosen place opens the confirm card',
      (tester) async {
        final app = await ct.pumpChat(
          tester,
          intake: intake(
            {
              'placeQuery': '강남역 파스타집',
              'placeQuerySource': 'llm',
              'callAt': '2026-12-02T10:00:00+09:00',
              'callAtRequested': true,
            },
            missing: const ['phoneNumber'],
          ),
          places: FakePlacesRepository(),
          setup: (r) => r.serverInfoResult = server({
            'intake_target',
            'place_relevance',
          }, realCalls: true),
        );
        await ct.sendText(tester, '오늘 저녁 8시에 강남역 파스타집에 전화해 줘');
        await tester.pump(const Duration(seconds: 10));
        expect(placesCard, findsOneWidget);
        expect(countdown, findsNothing);
        expect(app.places.searchCalls.single.judgeFirst, isFalse);
        await tester.tap(find.byKey(const Key('place-call-k1')));
        await settle(tester);
        expect(countdown, findsNothing);
        expect(ct.confirmCard, findsOneWidget);
        expect(app.calls.createRequests, isEmpty);
      },
    );

    // Sync audit 1 S1: the call-time signal alone is proof of a new server, so it blocks every automatic start even
    // while `/v1/config` is unknown, failed, or does not list `intake_target`.
    testWidgets(
      'a call time blocks the countdown without intake_target or with the server info unknown',
      (tester) async {
        final cases = <String, void Function(ct.HoldingCallsRepository)>{
          'unknown': (r) =>
              r.serverInfoError = const ApiException('network', 'down'),
          'features {}': (r) => r.serverInfoResult = server({}),
          'features {idempotency}': (r) =>
              r.serverInfoResult = server({'idempotency'}),
        };
        for (final MapEntry(key: label, value: setup) in cases.entries) {
          for (final top in [
            {'callAt': '2026-12-02T10:00:00+09:00', 'callAtRequested': true},
            {'callAt': null, 'callAtRequested': true},
          ]) {
            final app = await ct.pumpChat(
              tester,
              intake: intake(top, name: '라 파스타', phone: '+8221234567'),
              setup: setup,
            );
            await ct.sendText(tester, '내일 10시에 라 파스타 예약해 줘');
            await tester.pump(const Duration(seconds: 10));
            expect(countdown, findsNothing, reason: '$label $top');
            expect(said(tester, scheduleLine), 1, reason: '$label $top');
            expect(ct.confirmCard, findsOneWidget, reason: '$label $top');
            expect(app.calls.createRequests, isEmpty, reason: '$label $top');
          }
        }
      },
    );

    testWidgets(
      'a place request with a call time and no intake_target: no auto pick; a chosen place opens the confirm card',
      (tester) async {
        final app = await ct.pumpChat(
          tester,
          intake: intake(
            {
              'placeQuery': '강남역 파스타집',
              'placeQuerySource': 'llm',
              'callAtRequested': true,
            },
            missing: const ['phoneNumber'],
          ),
          places: FakePlacesRepository(),
          setup: (r) =>
              r.serverInfoResult = server({'place_relevance'}, realCalls: true),
        );
        await ct.sendText(tester, '이따 강남역 파스타집에 전화해 줘');
        await tester.pump(const Duration(seconds: 10));
        expect(said(tester, scheduleLine), 1);
        expect(placesCard, findsOneWidget);
        expect(countdown, findsNothing);
        await tester.tap(find.byKey(const Key('place-call-k1')));
        await settle(tester);
        await tester.pump(const Duration(seconds: 10));
        expect(countdown, findsNothing);
        expect(ct.confirmCard, findsOneWidget);
        expect(app.calls.createRequests, isEmpty);
      },
    );

    testWidgets('no call time: today\'s countdown', (tester) async {
      await ct.pumpChat(
        tester,
        intake: intake(
          {'callAt': null, 'callAtRequested': false},
          name: '라 파스타',
          phone: '+8221234567',
        ),
        setup: (r) =>
            r.serverInfoResult = server({'intake_target'}, realCalls: true),
      );
      await ct.sendText(tester, '라 파스타 예약해 줘');
      expect(countdown, findsOneWidget);
    });
  });

  group('judgeFirst (AC-014)', () {
    testWidgets(
      'only the first automatic search on a real server that judges places asks',
      (tester) async {
        var app = await ct.pumpChat(
          tester,
          intake: ct.needsPlace,
          places: FakePlacesRepository()..judged = PlaceRelevance.notRelevant,
          setup: (r) =>
              r.serverInfoResult = server({'place_relevance'}, realCalls: true),
        );
        await ct.sendText(tester, '강남역 파스타집 예약해 줘');
        await tester.pump(const Duration(seconds: 3));
        expect(app.places.searchCalls.single.judgeFirst, isTrue);
        expect(placesCard, findsOneWidget, reason: 'not relevant: the list');
        await tester.tap(find.byKey(const Key('place-search-again')));
        await settle(tester);
        expect(app.places.searchCalls.last.judgeFirst, isFalse);

        for (final info in [
          server({'place_relevance'}),
          server(const {}, realCalls: true),
        ]) {
          app = await ct.pumpChat(
            tester,
            intake: ct.needsPlace,
            setup: (r) => r.serverInfoResult = info,
          );
          await ct.sendText(tester, '강남역 파스타집 예약해 줘');
          await tester.pump(const Duration(seconds: 3));
          expect(
            app.places.searchCalls.first.judgeFirst,
            isFalse,
            reason: '$info',
          );
          expect(countdown, findsNothing);
        }
      },
    );
  });

  group('approval details (AC-016, AC-017)', () {
    Future<ap.ApprovalApp> pumpOne(
      WidgetTester tester,
      Map<String, dynamic> extra,
    ) async {
      final app = await ap.pumpApprovals(
        tester,
        tasks: [shellTask('task-1', '라 파스타')],
      );
      await ap.emit(
        app,
        tester,
        ap.taskWith(
          'task-1',
          approvals: [
            {...ap.approval('approval-1'), ...extra},
          ],
        ),
      );
      await tester.pump(const Duration(seconds: 3));
      return app;
    }

    testWidgets(
      'the amount chip shows amountWon, then the options, then the fixed replies',
      (tester) async {
        await pumpOne(tester, {
          'amountWon': 15000,
          'options': ['카드로만'],
        });
        final chips = tester
            .widgetList<ActionChip>(ap.inCard(find.byType(ActionChip)))
            .map((c) => (c.label as Text).data)
            .toList();
        expect(chips.take(2), ['1만 5천 원까지만', '카드로만']);
        expect(chips.skip(2), kApprovalQuickReplies);
        await ap.tapNow(tester, find.byKey(const Key('approval-option-0')));
        expect(ap.conditionText(tester), '카드로만');
        final size = tester.getSize(find.byKey(const Key('approval-option-0')));
        expect(size.height, greaterThanOrEqualTo(48));
      },
    );

    testWidgets(
      'money kinds and unknown kinds need the button; others are approved by voice',
      (tester) async {
        for (final kind in ['payment', 'fee', 'contract', 'deposit']) {
          final app = await pumpOne(tester, {'kind': kind});
          await ap.sendText(tester, '승인');
          expect(app.calls.decisions, isEmpty, reason: kind);
          expect(said(tester, '돈이 걸린 승인은 [승인] 버튼으로 확정해 주세요'), 1, reason: kind);
        }
        for (final kind in ['booking_confirm', 'personal_info', 'other']) {
          final app = await pumpOne(tester, {'kind': kind});
          await ap.sendText(tester, '승인');
          expect(app.calls.decisions, hasLength(1), reason: kind);
        }
      },
    );

    // SPEC-AGENT-001 D-D (REQ-019, AC-019b): an approval without a kind is R3 too, so the app takes only the button,
    // whatever risk the server attached.
    testWidgets(
      'no kind needs the button too, with or without the server risk',
      (tester) async {
        for (final risk in [null, 'R2', 'R3']) {
          final app = await ap.pumpApprovals(
            tester,
            tasks: [shellTask('task-1', '라 파스타')],
          );
          await ap.emit(
            app,
            tester,
            ap.taskWith(
              'task-1',
              approvals: [
                {
                  ...(Map.of(ap.approval('approval-1'))..remove('kind')),
                  'risk': ?risk,
                },
              ],
            ),
          );
          await tester.pump(const Duration(seconds: 3));
          await ap.sendText(tester, '승인');
          expect(app.calls.decisions, isEmpty, reason: '$risk');
          expect(
            said(tester, '돈이 걸린 승인은 [승인] 버튼으로 확정해 주세요'),
            1,
            reason: '$risk',
          );
        }
      },
    );
  });

  group('server spans and the reason line (AC-020, AC-023)', () {
    testWidgets(
      'outcome and transcript spans become chips; a masked summary has none',
      (tester) async {
        final json = tc.taskJson(
          'task-1',
          status: 'completed',
          outcome: {
            ...tc.outcome('success', '금요일 7시 예약했어요.'),
            'entities': [
              {
                'kind': 'time',
                'start': 0,
                'end': 6,
                'value': '2026-12-04T19:00:00+09:00',
              },
            ],
          },
        );
        await ds.pumpDesign(
          tester,
          seed: [tc.statusEntry('task-1')],
          tasks: [CallTask.fromJson(json)],
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('chat-task-result-task-1')),
            matching: find.byKey(const Key('chat-token-0')),
          ),
          findsOneWidget,
        );

        final masked = tc.taskJson(
          'task-2',
          status: 'completed',
          outcome: {
            ...tc.outcome('success', '카드 4111 1111 1111 1111 금요일 7시'),
            'entities': [
              {
                'kind': 'time',
                'start': 25,
                'end': 31,
                'value': '2026-12-04T19:00:00+09:00',
              },
            ],
          },
        );
        await ds.pumpDesign(
          tester,
          seed: [tc.statusEntry('task-2')],
          tasks: [CallTask.fromJson(masked)],
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('chat-task-result-task-2')),
            matching: find.byKey(const Key('chat-token-0')),
          ),
          findsNothing,
        );
      },
    );

    testWidgets('the request\'s spans stay in memory only', (tester) async {
      final app = await ct.pumpChat(
        tester,
        prefs: ct.confirmMode,
        intake: IntakeResult.fromJson({
          'draft': {
            'targetName': '라 파스타',
            'phoneNumber': '+8221110000',
            'goal': '예약',
            'language': 'ko',
          },
          'missing': <String>[],
          'phoneSource': 'text',
          'source': 'llm',
          'entities': [
            {'kind': 'phone', 'start': 6, 'end': 17, 'value': '+8221110000'},
          ],
        }),
      );
      await ct.sendText(tester, '라 파스타 02-111-0000 예약');
      expect(find.byKey(const Key('chat-token-0')), findsWidgets);
      expect(app.store.added.toString(), isNot(contains('+8221110000')));
      final container = ProviderScope.containerOf(
        tester.element(find.byKey(ct.field)),
      );
      expect(
        container.read(chatIntakeEntitiesProvider)['라 파스타 02-111-0000 예약'],
        hasLength(1),
      );
    });

    testWidgets('a failed task shows its reason under the result label', (
      tester,
    ) async {
      final json = {
        ...tc.taskJson(
          'task-1',
          status: 'failed',
          outcome: tc.outcome('failed', '상대방과 연결되지 않았습니다.'),
        ),
        'failureCode': 'busy',
      };
      await ds.pumpDesign(
        tester,
        seed: [tc.statusEntry('task-1')],
        tasks: [CallTask.fromJson(json)],
      );
      expect(find.byKey(const Key('chat-task-reason-task-1')), findsOneWidget);
      expect(find.text('상대가 통화 중이었어요'), findsOneWidget);
      expect(find.text('상대방과 연결되지 않았습니다.'), findsOneWidget);

      await ds.pumpDesign(
        tester,
        seed: [tc.statusEntry('task-1')],
        tasks: [
          CallTask.fromJson({...json, 'failureCode': 'weird'}),
        ],
        size: const Size(360, 800),
        textScale: 2,
      );
      expect(find.text('전화를 마치지 못했어요'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('conditions on screens that show the goal (AC-006)', () {
    testWidgets('the task list line shows the goal with its conditions', (
      tester,
    ) async {
      final task = CallTask.fromJson({
        ...tc.taskJson('task-1', status: 'planning'),
        'goal': '예약',
        'conditions': ['8시도 괜찮음', '창가'],
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CallTaskTile(task: task, onTap: () {}),
          ),
        ),
      );
      expect(find.text('예약\n조건: 8시도 괜찮음 / 창가'), findsOneWidget);
      expect(PlanDraft.fromTask(task).conditions, ['8시도 괜찮음', '창가']);
    });
  });
}
