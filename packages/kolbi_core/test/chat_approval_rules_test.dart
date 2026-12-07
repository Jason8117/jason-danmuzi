// SPEC-CHAT-002 M1: the chat approval queue (AC-001), the approval card commands and the spoken approval rule
// (AC-005, AC-006, design.md §5), the spoken approval gate (§5.2) and the amount chip reader (AC-019, §3.3).
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

final _t0 = DateTime.utc(2026, 11, 30, 10);

ApprovalRequest approval(
  String id, {
  int requestedSecond = 0,
  int expiresSecond = 90,
  ApprovalStatus status = ApprovalStatus.pending,
  String question = '예약금 1만 원 결제가 필요합니다. 진행할까요?',
}) => ApprovalRequest(
  id: id,
  question: question,
  status: status,
  requestedAt: _t0.add(Duration(seconds: requestedSecond)),
  expiresAt: _t0.add(Duration(seconds: expiresSecond)),
);

CallTask task(
  String id, {
  TaskStatus status = TaskStatus.inProgress,
  List<ApprovalRequest> approvals = const [],
  String? name,
}) => CallTask(
  id: id,
  version: 1,
  targetName: name ?? '곳 $id',
  phoneNumber: '010-0000-0000',
  goal: '예약',
  language: CallLanguage.ko,
  requesterName: '김',
  status: status,
  transcript: const [],
  approvals: approvals,
  isSimulated: false,
  createdAt: _t0,
  updatedAt: _t0,
);

String describeQueue(List<ChatApprovalItem> queue) =>
    queue.map((i) => '${i.taskId}/${i.approval.id}').join(',');

void main() {
  group('chatApprovalQueue (AC-001)', () {
    test(
      'chat tasks only, oldest request first, then expiry, then task ID',
      () {
        final tasks = [
          task('t2', approvals: [approval('a2', requestedSecond: 5)]),
          task('t1', approvals: [approval('a1', requestedSecond: 1)]),
          task(
            't3',
            approvals: [approval('a3', requestedSecond: 1, expiresSecond: 60)],
          ),
          task(
            't5',
            approvals: [approval('a5', requestedSecond: 1, expiresSecond: 60)],
          ),
          task('t4', approvals: [approval('a4')]),
        ];
        final queue = chatApprovalQueue(
          tasks,
          chatTaskIds: {'t1', 't2', 't3', 't5'},
        );
        expect(describeQueue(queue), 't3/a3,t5/a5,t1/a1,t2/a2');
        expect(queue.first.targetName, '곳 t3');
      },
    );

    test('the focus pair comes first, even when it is not a chat task', () {
      final tasks = [
        task('t1', approvals: [approval('a1', requestedSecond: 1)]),
        task('x', approvals: [approval('ax', requestedSecond: 9)]),
      ];
      expect(
        describeQueue(
          chatApprovalQueue(
            tasks,
            chatTaskIds: {'t1'},
            focus: (taskId: 'x', approvalId: 'ax'),
          ),
        ),
        'x/ax,t1/a1',
      );
    });

    test('ended tasks, answered approvals and plan approvals are left out', () {
      final tasks = [
        task('t1', status: TaskStatus.completed, approvals: [approval('a1')]),
        task(
          't2',
          approvals: [approval('a2', status: ApprovalStatus.approved)],
        ),
        task('t3', status: TaskStatus.awaitingApproval),
        task('t4', status: TaskStatus.failed, approvals: [approval('a4')]),
      ];
      expect(
        chatApprovalQueue(
          tasks,
          chatTaskIds: {'t1', 't2', 't3', 't4'},
          focus: (taskId: 't1', approvalId: 'a1'),
        ),
        isEmpty,
      );
    });

    test('a new approval on the focus task is not the focus (task ID and approval ID)', () {
      // A expired and B arrived in the same snapshot.
      final x = task(
        'x',
        approvals: [
          approval('A', status: ApprovalStatus.expired),
          approval('B', requestedSecond: 20),
        ],
      );
      final t1 = task('t1', approvals: [approval('a1', requestedSecond: 30)]);
      const focus = (taskId: 'x', approvalId: 'A');
      // Not a chat task: B is not in the queue.
      expect(
        describeQueue(
          chatApprovalQueue([x, t1], chatTaskIds: {'t1'}, focus: focus),
        ),
        't1/a1',
      );
      // A chat task: B comes in by request time, not first.
      final early = task('t0', approvals: [approval('a0', requestedSecond: 2)]);
      expect(
        describeQueue(
          chatApprovalQueue(
            [x, t1, early],
            chatTaskIds: {'t1', 'x', 't0'},
            focus: focus,
          ),
        ),
        't0/a0,x/B,t1/a1',
      );
    });

    test('a focus on an unknown task matches nothing', () {
      expect(
        chatApprovalQueue(
          [
            task('t1', approvals: [approval('a1')]),
          ],
          chatTaskIds: const {},
          focus: (taskId: 'gone', approvalId: 'a1'),
        ),
        isEmpty,
      );
    });
  });

  group('spoken approval rule (AC-005, design.md §5.1)', () {
    test('5 prefixes, 5 stems, 3 tails', () {
      expect(kSpokenApprovePrefixes, ['네', '응', '좋아', '그래', '오케이']);
      expect(kSpokenApproveStems, ['승인', '승인해', '승인할게', '승인합니다', '승인이요']);
      expect(kSpokenApproveTails, ['요', '줘', '주세요']);
      expect(kSpokenApprovePrefixes.length, 5);
      expect(kSpokenApproveStems.length, 5);
      expect(kSpokenApproveTails.length, 3);
    });
  });

  // SPEC-SRV-002 REQ-012 / AC-012a: the device keeps only the spoken approval rule, exact cancel and exact hang-up.
  // The other rows of the old 40-row table moved to server/eval/fixtures/intent.jsonl (ar01..ar16, progress.md).
  group('deviceApprovalCommandFor (SPEC-SRV-002 AC-012a)', () {
    const rows = <(String, String)>[
      ('승인', 'approve'),
      ('승인!', 'approve'),
      ('승인해 줘', 'approve'),
      ('승인해 주세요.', 'approve'),
      ('승인할게요', 'approve'),
      ('승인합니다', 'approve'),
      ('승인이요', 'approve'),
      ('좋아, 승인', 'approve'),
      ('네 승인', 'approve'),
      ('네, 승인할게요', 'approve'),
      ('좋아 승인해', 'approve'),
      ('좋아, 승인해 줘', 'approve'),
      ('그래 승인', 'approve'),
      ('오케이 승인', 'approve'),
      ('응 승인', 'approve'),
      ('승인?', 'server'),
      ('승인？', 'server'),
      ('좋아, 승인해 줘?', 'server'),
      ('승?인', 'server'),
      ('취소', 'cancel'),
      ('그만', 'cancel'),
      ('취소해 주세요', 'cancel'),
      ('끊어', 'hangUp'),
      ('통화 끊어', 'hangUp'),
      ('전화 끊어 줘', 'hangUp'),
      // Everything the old word sets decided now goes to the server (or the condition field).
      ('거절', 'server'),
      ('거절해', 'server'),
      ('안 돼요', 'server'),
      ('네', 'server'),
      ('좋아요!', 'server'),
      ('진행해 주세요', 'server'),
      ('승인하자', 'server'),
      ('승인 안 해', 'server'),
      ('1만 원까지만 승인해 줘', 'server'),
      ('응 그걸로 해', 'server'),
      ('아니 다른 시간', 'server'),
      ('걸어', 'server'),
      ('승인승인승인승인승인승인승인승인', 'server'),
    ];
    String describe(DeviceApprovalCommand? c) => switch (c) {
      DeviceApprovalCommand.approve => 'approve',
      DeviceApprovalCommand.cancelAskBack => 'cancel',
      DeviceApprovalCommand.hangUpAsk => 'hangUp',
      null => 'server',
    };
    for (final (sentence, expected) in rows) {
      test('"$sentence" -> $expected', () {
        expect(describe(deviceApprovalCommandFor(sentence)), expected);
      });
    }

    test('every cancel word and hang-up command is decided on the device', () {
      for (final word in [
        '취소',
        '취소해',
        '그만',
        '그만해',
        '안할래',
        '안걸래',
        '됐어',
        '하지마',
        '멈춰',
      ]) {
        expect(
          deviceApprovalCommandFor(word),
          DeviceApprovalCommand.cancelAskBack,
          reason: word,
        );
      }
    });

    test('the device sentences', () {
      expect(DeviceApprovalCommand.approve.text, isNull);
      expect(
        DeviceApprovalCommand.cancelAskBack.text,
        '승인 요청에는 [거절]이나 [승인]으로 답해 주세요',
      );
      expect(DeviceApprovalCommand.hangUpAsk.text, '통화를 끊으려면 [통화 끊기]를 눌러 주세요');
    });
  });

  group('spokenApproveGate (design.md §5.2)', () {
    const rows = <(int, bool, bool, bool, SpokenApproveGate)>[
      (1, true, true, false, SpokenApproveGate.allowed),
      (1, false, true, false, SpokenApproveGate.tooSoon),
      (1, true, false, false, SpokenApproveGate.changed),
      (1, false, false, false, SpokenApproveGate.changed),
      (2, true, true, false, SpokenApproveGate.tooMany),
      (1, true, true, true, SpokenApproveGate.busy),
    ];
    for (final (queueLength, settled, sameAsSeen, busy, expected) in rows) {
      test(
        '($queueLength, $settled, $sameAsSeen, $busy) → ${expected.name}',
        () {
          expect(
            spokenApproveGate(
              queueLength: queueLength,
              settled: settled,
              sameAsSeen: sameAsSeen,
              busy: busy,
              // SPEC-AGENT-001 D-D: a kind voice may approve, so the table keeps testing the other conditions.
              kind: ApprovalKind.bookingConfirm,
            ),
            expected,
          );
        },
      );
    }

    test('every refusal has its sentence', () {
      expect(SpokenApproveGate.tooMany.text, '승인 요청이 여러 개예요. 카드의 [승인]을 눌러 주세요');
      expect(
        SpokenApproveGate.changed.text,
        '새 승인 요청이 왔어요. 카드를 확인하고 다시 말해 주세요',
      );
      expect(
        SpokenApproveGate.tooSoon.text,
        '방금 온 승인 요청이에요. 카드를 확인하고 다시 말해 주세요',
      );
      expect(SpokenApproveGate.busy.text, '이미 답을 보내고 있어요');
      expect(SpokenApproveGate.allowed.text, isNull);
    });
  });

  // SPEC-SRV-001 REQ-016: the amount now comes only from the server's amountWon; the reading table is gone.
  group('approvalAmountLabel (AC-019, design.md §3.3)', () {
    test('labels', () {
      expect(approvalAmountLabel(30000), '3만 원');
      expect(approvalAmountLabel(15000), '1만 5천 원');
      expect(approvalAmountLabel(5000), '5,000원');
      expect(approvalAmountLabel(12345), '12,345원');
      expect(approvalAmountLabel(1200000), '120만 원');
    });
  });

  // SPEC-SRV-001 AC-017 (OD-1 (B)): money kinds and kinds this app does not know need the button.
  group('spokenApproveGate needsButton (SRV-001 AC-017)', () {
    SpokenApproveGate gate(ApprovalKind? kind, {int queueLength = 1}) =>
        spokenApproveGate(
          queueLength: queueLength,
          settled: true,
          sameAsSeen: true,
          busy: false,
          kind: kind,
        );

    // SPEC-AGENT-001 D-D (REQ-019, AC-019b): no kind is read as R3 too, so it needs the button.
    test(
      'payment, fee, contract, unrecognized and no kind need the button',
      () {
        for (final kind in [
          ApprovalKind.payment,
          ApprovalKind.fee,
          ApprovalKind.contract,
          ApprovalKind.unrecognized,
          null,
        ]) {
          expect(gate(kind), SpokenApproveGate.needsButton, reason: '$kind');
        }
        expect(
          SpokenApproveGate.needsButton.text,
          '돈이 걸린 승인은 [승인] 버튼으로 확정해 주세요',
        );
      },
    );

    test('other kinds keep the old rule', () {
      for (final kind in [
        ApprovalKind.other,
        ApprovalKind.bookingConfirm,
        ApprovalKind.personalInfo,
      ]) {
        expect(gate(kind), SpokenApproveGate.allowed, reason: '$kind');
      }
    });

    // SPEC-AGENT-001 AC-019b: the app reads the server's risk, but the gate result never depends on it.
    test('risk is read and never changes the gate', () {
      ApprovalRequest approval(Map<String, Object?> extra) =>
          ApprovalRequest.fromJson({
            'id': 'a',
            'question': 'q',
            'status': 'pending',
            'requestedAt': '2026-12-06T05:00:00Z',
            'expiresAt': '2026-12-06T05:01:30Z',
            ...extra,
          });
      expect(approval({'risk': 'R2'}).risk, RiskLevel.r2);
      expect(approval({}).risk, isNull);
      for (final kind in [null, 'payment', 'booking_confirm', 'other']) {
        final results = {
          for (final risk in [null, 'R2', 'R3', 'R9'])
            gate(approval({'kind': ?kind, 'risk': ?risk}).kind),
        };
        expect(results, hasLength(1), reason: '$kind');
      }
    });

    test('a long queue is still tooMany first', () {
      expect(
        gate(ApprovalKind.payment, queueLength: 2),
        SpokenApproveGate.tooMany,
      );
    });

    test('needsButton comes before changed, tooSoon and busy', () {
      expect(
        spokenApproveGate(
          queueLength: 1,
          settled: false,
          sameAsSeen: false,
          busy: true,
          kind: ApprovalKind.fee,
        ),
        SpokenApproveGate.needsButton,
      );
    });
  });
}
