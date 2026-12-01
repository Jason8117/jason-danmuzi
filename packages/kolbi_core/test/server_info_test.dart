// SPEC-SRV-001 M5: the app's reading of the new server fields. Every field is optional; old servers send none.
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

Map<String, dynamic> taskJson([Map<String, dynamic> extra = const {}]) => {
  'id': 't-1',
  'version': 1,
  'targetName': '라 파스타',
  'phoneNumber': '+8221110000',
  'goal': '예약',
  'language': 'ko',
  'status': 'completed',
  'transcript': <Object>[],
  'approvals': <Object>[],
  'createdAt': '2026-12-01T05:00:00Z',
  'updatedAt': '2026-12-01T05:00:00Z',
  ...extra,
};

void main() {
  group('ServerInfo mode and features (AC-021)', () {
    test(
      'reads mode and features; unknown feature names are kept but harmless',
      () {
        final info = ServerInfo.fromJson({
          'provider': 'simulated',
          'brain': 'openai',
          'realCalls': false,
          'intakeRoute': ['openai:gpt-4.1-mini'],
          'mode': 'practice',
          'features': ['idempotency', 'intake_target', 7, 'future_thing'],
        });
        expect(info.mode, 'practice');
        expect(info.has('idempotency'), isTrue);
        expect(info.has('intake_target'), isTrue);
        expect(info.has('place_relevance'), isFalse);
        final old = ServerInfo.fromJson({
          'realCalls': false,
          'brain': 'heuristic',
        });
        expect(old.mode, isNull);
        expect(old.has('idempotency'), isFalse);
        expect(
          ServerInfo.fromJson({'features': 'idempotency'}).has('idempotency'),
          isFalse,
        );
      },
    );

    test('isPracticeServer uses mode when present, otherwise the old rule', () {
      expect(
        isPracticeServer(
          const ServerInfo(realCalls: false, brain: 'x', mode: 'practice'),
        ),
        isTrue,
      );
      expect(
        isPracticeServer(
          const ServerInfo(
            realCalls: false,
            brain: 'x',
            provider: 'simulated',
            mode: 'live',
          ),
        ),
        isFalse,
      );
      expect(
        isPracticeServer(
          const ServerInfo(
            realCalls: true,
            brain: 'x',
            provider: 'kat',
            mode: 'live',
          ),
        ),
        isFalse,
      );
      expect(
        isPracticeServer(
          const ServerInfo(realCalls: false, brain: 'x', provider: 'simulated'),
        ),
        isTrue,
      );
      expect(
        isPracticeServer(const ServerInfo(realCalls: false, brain: 'x')),
        isFalse,
      );
    });
  });

  group('CallTask conditions and failureCode (AC-006, AC-023)', () {
    test('displayGoal joins the conditions like goalWithConditions', () {
      final task = CallTask.fromJson(
        taskJson({
          'conditions': ['8시도 괜찮음', '창가'],
          'failureCode': 'busy',
          'status': 'failed',
        }),
      );
      expect(task.conditions, ['8시도 괜찮음', '창가']);
      expect(task.displayGoal, '예약\n조건: 8시도 괜찮음 / 창가');
      expect(task.failureCode, 'busy');
      final plain = CallTask.fromJson(taskJson());
      expect(plain.conditions, isEmpty);
      expect(plain.displayGoal, '예약');
      expect(plain.failureCode, isNull);
      expect(
        CallTask.fromJson(taskJson({'conditions': 'x', 'failureCode': 3}))
            .conditions,
        isEmpty,
      );
    });

    test('PlanDraft.fromTask carries the conditions (redial)', () {
      final draft = PlanDraft.fromTask(
        CallTask.fromJson(
          taskJson({
            'conditions': ['창가'],
          }),
        ),
      );
      expect(draft.conditions, ['창가']);
      expect(draft.goal, '예약');
    });
  });

  group('ApprovalRequest details (AC-016, AC-017)', () {
    Map<String, dynamic> approval([Map<String, dynamic> extra = const {}]) => {
      'id': 'a-1',
      'question': '예약금 1만 원을 결제할까요?',
      'status': 'pending',
      'requestedAt': '2026-12-01T05:00:00Z',
      'expiresAt': '2026-12-01T05:01:30Z',
      ...extra,
    };

    test(
      'reads kind, amountWon and options; unknown kinds read as unrecognized',
      () {
        final a = ApprovalRequest.fromJson(
          approval({
            'kind': 'payment',
            'amountWon': 15000,
            'options': ['카드로만', 3, '창가'],
          }),
        );
        expect(a.kind, ApprovalKind.payment);
        expect(a.amountWon, 15000);
        expect(a.options, ['카드로만', '창가']);
        expect(
          ApprovalRequest.fromJson(approval({'kind': 'booking_confirm'})).kind,
          ApprovalKind.bookingConfirm,
        );
        expect(
          ApprovalRequest.fromJson(approval({'kind': 'personal_info'})).kind,
          ApprovalKind.personalInfo,
        );
        expect(
          ApprovalRequest.fromJson(approval({'kind': 'deposit'})).kind,
          ApprovalKind.unrecognized,
        );
        final none = ApprovalRequest.fromJson(approval());
        expect(none.kind, isNull);
        expect(none.amountWon, isNull);
        expect(none.options, isEmpty);
        expect(
          ApprovalRequest.fromJson(
            approval({'amountWon': '15000', 'options': '카드로만'}),
          ).amountWon,
          isNull,
        );
      },
    );

    test('money kinds', () {
      expect(ApprovalKind.payment.needsButton, isTrue);
      expect(ApprovalKind.fee.needsButton, isTrue);
      expect(ApprovalKind.contract.needsButton, isTrue);
      expect(ApprovalKind.unrecognized.needsButton, isTrue);
      expect(ApprovalKind.other.needsButton, isFalse);
      expect(ApprovalKind.bookingConfirm.needsButton, isFalse);
      expect(ApprovalKind.personalInfo.needsButton, isFalse);
    });
  });

  group('entity spans from the server (AC-020)', () {
    test('outcome and transcript lines read spans; bad ones are skipped', () {
      final task = CallTask.fromJson(
        taskJson({
          'outcome': {
            'result': 'success',
            'summary': '금요일 7시 예약. 예약금 1만 원.',
            'entities': [
              {
                'kind': 'time',
                'start': 0,
                'end': 6,
                'value': '2026-12-04T19:00:00+09:00',
              },
              {'kind': 'amount', 'start': 14, 'end': 18, 'value': '10000'},
              {'kind': 'email', 'start': 0, 'end': 1, 'value': 'x'},
              {'kind': 'time', 'start': 'a', 'end': 1, 'value': 'x'},
            ],
          },
          'transcript': [
            {
              'id': 'l1',
              'speaker': 'callee',
              'text': '02-111-0000으로 주세요',
              'at': '2026-12-01T05:00:00Z',
              'entities': [
                {
                  'kind': 'phone',
                  'start': 0,
                  'end': 11,
                  'value': '+8221110000',
                },
              ],
            },
            {
              'id': 'l2',
              'speaker': 'agent',
              'text': '네',
              'at': '2026-12-01T05:00:00Z',
            },
          ],
        }),
      );
      expect(task.outcome!.entities, const [
        ChatEntity(
          kind: ChatEntityKind.time,
          start: 0,
          end: 6,
          value: '2026-12-04T19:00:00+09:00',
        ),
        ChatEntity(
          kind: ChatEntityKind.amount,
          start: 14,
          end: 18,
          value: '10000',
        ),
      ]);
      expect(task.transcript[0].entities, const [
        ChatEntity(
          kind: ChatEntityKind.phone,
          start: 0,
          end: 11,
          value: '+8221110000',
        ),
      ]);
      expect(task.transcript[1].entities, isEmpty);
    });
  });

  group('IntakeResult new fields (AC-009, AC-010)', () {
    test('reads targetKind, placeQuerySource, nearby, callAt, callAtRequested and entities', () {
      final r = IntakeResult.fromJson({
        'draft': {
          'targetName': '엄마',
          'phoneNumber': null,
          'goal': '모닝콜',
          'conditions': <Object>[],
          'language': 'ko',
        },
        'missing': ['phoneNumber'],
        'source': 'llm',
        'placeQuery': null,
        'targetKind': 'person',
        'placeQuerySource': null,
        'nearby': false,
        'callAt': '2026-12-02T10:00:00+09:00',
        'callAtRequested': true,
        'entities': [
          {
            'kind': 'time',
            'start': 0,
            'end': 9,
            'value': '2026-12-02T10:00:00+09:00',
          },
        ],
      });
      expect(r.targetKind, TargetKind.person);
      expect(r.servedPlaceQuerySource, isTrue);
      expect(r.nearby, isFalse);
      expect(r.callAt, DateTime.utc(2026, 12, 2, 1));
      expect(r.callAtRequested, isTrue);
      expect(r.scheduled, isTrue);
      expect(r.entities.single.kind, ChatEntityKind.time);

      final old = IntakeResult.fromJson({
        'draft': {'goal': '예약'},
        'source': 'llm',
      });
      expect(old.targetKind, TargetKind.unknown);
      expect(old.servedPlaceQuerySource, isFalse);
      expect(old.nearby, isNull);
      expect(old.callAt, isNull);
      expect(old.scheduled, isFalse);
      expect(old.entities, isEmpty);

      final requestedOnly = IntakeResult.fromJson({
        'draft': {'goal': '예약'},
        'callAt': null,
        'callAtRequested': true,
      });
      expect(requestedOnly.scheduled, isTrue);
      expect(
        IntakeResult.fromJson({
          'draft': {'goal': 'x'},
          'targetKind': 'shop',
        }).targetKind,
        TargetKind.unknown,
      );
    });

    IntakeResult missingNumber({
      String? targetName,
      String? placeQuery,
      Map<String, dynamic> extra = const {},
    }) => IntakeResult.fromJson({
      'draft': {'goal': '예약', 'targetName': ?targetName},
      'missing': ['phoneNumber'],
      'source': 'llm',
      'placeQuery': placeQuery,
      ...extra,
    });

    test('placeSearchStartFor: server nearby wins; new servers skip the sentence rule', () {
      final served = placeSearchStartFor(
        '근처 치과 예약해 줘',
        missingNumber(
          placeQuery: '치과',
          extra: {'placeQuerySource': 'llm', 'nearby': false},
        ),
      )!;
      expect(served.nearby, isFalse, reason: 'the server said not nearby');
      expect(
        placeSearchStartFor(
          '치과 예약해 줘',
          missingNumber(
            placeQuery: '치과',
            extra: {'placeQuerySource': 'llm', 'nearby': true},
          ),
        )!.nearby,
        isTrue,
      );
      expect(
        placeSearchStartFor(
          '근처 치과 예약해 줘',
          missingNumber(placeQuery: '치과'),
        )!.nearby,
        isTrue,
        reason: 'old server: the app rule',
      );

      final byName = placeSearchStartFor(
        '라 파스타 예약해 줘',
        missingNumber(targetName: '라 파스타', extra: {'placeQuerySource': null}),
      )!;
      expect(byName.keywordFrom, PlaceKeywordFrom.name);
      expect(byName.keyword, '라 파스타');
      expect(
        placeSearchStartFor(
          '내일 치과 예약 바꿔 줘',
          missingNumber(extra: {'placeQuerySource': null}),
        ),
        isNull,
      );
      expect(
        placeSearchStartFor('내일 치과 예약 바꿔 줘', missingNumber())!.keywordFrom,
        PlaceKeywordFrom.sentence,
      );
    });

    test('placeSearchStartFor carries targetKind and the call-time signal', () {
      final s = placeSearchStartFor(
        '라 파스타 예약해 줘',
        missingNumber(
          targetName: '라 파스타',
          extra: {
            'placeQuerySource': null,
            'targetKind': 'business',
            'callAtRequested': true,
          },
        ),
      )!;
      expect(s.targetKind, TargetKind.business);
      expect(s.scheduled, isTrue);
    });
  });

  group('PlaceSearchResult.firstRelevance (AC-013)', () {
    test('reads the three values; absent or unknown strings', () {
      expect(
        PlaceSearchResult.fromJson({
          'source': 'kakao',
          'firstRelevance': 'relevant',
        }).firstRelevance,
        PlaceRelevance.relevant,
      );
      expect(
        PlaceSearchResult.fromJson({
          'source': 'kakao',
          'firstRelevance': 'not_relevant',
        }).firstRelevance,
        PlaceRelevance.notRelevant,
      );
      expect(
        PlaceSearchResult.fromJson({
          'source': 'kakao',
          'firstRelevance': 'unknown',
        }).firstRelevance,
        PlaceRelevance.unknown,
      );
      expect(
        PlaceSearchResult.fromJson({
          'source': 'kakao',
          'firstRelevance': 'maybe',
        }).firstRelevance,
        PlaceRelevance.unknown,
      );
      expect(
        PlaceSearchResult.fromJson({'source': 'kakao'}).firstRelevance,
        isNull,
      );
    });
  });

  group('NewCallRequest conditions and Idempotency-Key (AC-005, AC-006)', () {
    test('conditions go in toJson only when present; the key never does', () {
      final request = NewCallRequest(
        targetName: '라 파스타',
        phoneNumber: '+8221110000',
        goal: '예약\n조건: 창가',
        language: CallLanguage.ko,
        requesterName: '김민수',
        conditions: const ['창가'],
        idempotencyKey: newIdempotencyKey(),
      );
      expect(request.toJson()['conditions'], ['창가']);
      expect(request.toJson().containsKey('idempotencyKey'), isFalse);
      expect(request.toJson().values.contains(request.idempotencyKey), isFalse);
      const plain = NewCallRequest(
        targetName: 'a',
        phoneNumber: 'b',
        goal: 'c',
        language: CallLanguage.ko,
        requesterName: 'd',
      );
      expect(plain.toJson().containsKey('conditions'), isFalse);
      expect(plain.idempotencyKey, isNull);
    });

    test('newIdempotencyKey is a random UUID v4', () {
      final v4 = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      );
      final keys = {for (var i = 0; i < 50; i++) newIdempotencyKey()};
      expect(keys, hasLength(50));
      expect(keys.every(v4.hasMatch), isTrue);
    });

    test(
      'newCallRequestFor carries the draft conditions next to the goal tail',
      () {
        final request = newCallRequestFor(
          const PlanDraft(
            goal: '예약',
            targetName: 'a',
            phoneNumber: '+8221110000',
            conditions: ['창가'],
          ),
          requesterName: '김민수',
        );
        expect(request.goal, '예약\n조건: 창가');
        expect(request.conditions, ['창가']);
      },
    );
  });
}
