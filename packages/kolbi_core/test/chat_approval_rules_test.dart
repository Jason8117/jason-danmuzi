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

String describeCommand(ChatApprovalCommand c) => switch (c) {
  ApprovalApprove() => 'approve',
  ApprovalReject() => 'reject',
  ApprovalNeedsButton() => 'button',
  ApprovalAskBack() => 'askBack',
  ApprovalHangUpAsk() => 'hangUp',
  NotApprovalCommand() => 'other',
};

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

  group('chatApprovalCommandFor (design.md §5.3, approval card shown)', () {
    const rows = <(String, String)>[
      ('거절', 'reject'),
      ('거절해 주세요', 'reject'),
      ('안 돼요', 'reject'),
      ('안 돼?', 'askBack'),
      ('거절？', 'askBack'),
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
      ('승인?', 'button'),
      ('승인?!', 'button'),
      ('승인？', 'button'),
      ('좋아, 승인해 줘?', 'button'),
      ('네', 'button'),
      ('좋아요!', 'button'),
      ('진행해 주세요', 'button'),
      ('오케이', 'button'),
      ('승인하자', 'button'),
      ('승인 부탁해요', 'button'),
      ('승인 승인', 'button'),
      ('승인해 줘요', 'button'),
      ('승인 안 해', 'other'),
      ('승인하지 마', 'other'),
      ('승인하되 1만 원까지만', 'other'),
      ('1만 원까지만 승인해 줘', 'other'),
      ('취소', 'askBack'),
      ('끊어', 'hangUp'),
      ('1만 원까지만 해 주세요', 'other'),
      ('거절하고 다른 데 찾아 줘', 'other'),
    ];
    for (final (sentence, expected) in rows) {
      test('"$sentence" → $expected', () {
        expect(describeCommand(chatApprovalCommandFor(sentence)), expected);
      });
    }

    test('the table has the 40 "approval card shown" rows', () {
      expect(rows.length, 40);
    });

    test('more spoken forms (AC-005, AC-006, AC-009)', () {
      for (final s in ['승인해 줘', '좋아, 승인해 줘', '응 승인']) {
        expect(
          describeCommand(chatApprovalCommandFor(s)),
          'approve',
          reason: s,
        );
      }
      for (final s in ['좋아', '진행해', '그래', '응', '승인하자']) {
        expect(describeCommand(chatApprovalCommandFor(s)), 'button', reason: s);
      }
      for (final s in ['그만', '안 돼?']) {
        expect(
          describeCommand(chatApprovalCommandFor(s)),
          'askBack',
          reason: s,
        );
      }
      for (final s in ['통화 끊어', '전화 끊어 줘']) {
        expect(describeCommand(chatApprovalCommandFor(s)), 'hangUp', reason: s);
      }
      expect(describeCommand(chatApprovalCommandFor('거절해')), 'reject');
      // A question mark anywhere never approves.
      expect(describeCommand(chatApprovalCommandFor('승?인')), isNot('approve'));
      // Longer than 15 characters without spaces: the condition field.
      expect(
        describeCommand(chatApprovalCommandFor('승인승인승인승인승인승인승인승인')),
        'other',
      );
    });

    test('every non-approve answer carries its sentence', () {
      expect(
        (chatApprovalCommandFor('네') as ApprovalNeedsButton).text,
        "승인하려면 '승인'이라고 말하거나 카드의 [승인]을 눌러 주세요",
      );
      expect(
        (chatApprovalCommandFor('취소') as ApprovalAskBack).text,
        '승인 요청에는 [거절]이나 [승인]으로 답해 주세요',
      );
      expect(
        (chatApprovalCommandFor('끊어') as ApprovalHangUpAsk).text,
        '통화를 끊으려면 [통화 끊기]를 눌러 주세요',
      );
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

  group(
    'approvalAmountFor and approvalAmountLabel (AC-019, design.md §3.3)',
    () {
      const rows = <(String, int?, String?)>[
        ('예약금 1만 원 결제가 필요합니다. 진행할까요?', 10000, '1만 원까지만'),
        ('예약금 3만 원을 결제할까요?', 30000, '3만 원까지만'),
        ('선결제 30,000원이 필요하대요', 30000, '3만 원까지만'),
        ('1만5천원 결제해도 될까요?', 15000, '1만 5천 원까지만'),
        ('1만 5천 원 결제해도 될까요?', 15000, '1만 5천 원까지만'),
        ('보증금 5000원이 있어요', 5000, '5,000원까지만'),
        ('5천 원이 추가돼요', 5000, '5,000원까지만'),
        ('12,345원 결제할까요?', 12345, '12,345원까지만'),
        ('예약금 ３만 원', 30000, '3만 원까지만'),
        ('예약금 1만 원이고, 취소하면 1만 원은 돌려받지 못해요', 10000, '1만 원까지만'),
        ('다음 주 화요일로 바꿀까요?', null, null),
        ('7시에 2명 가능할까요?', null, null),
        ('예약금 1만 원과 보증금 2만 원이 필요해요', null, null),
        ('1만~2만 원 사이예요', null, null),
        ('1만 원에서 2만 원 사이예요', null, null),
        ('2만 원 이상 나올 수 있어요', null, null),
        ('약 3만 원 정도예요', null, null),
        ('1인당 2만 원이에요', null, null),
        ('한 사람에 2만 원씩이에요', null, null),
        ('1.5만 원이에요', null, null),
        ('삼만 원 결제할까요?', null, null),
        ('만 원 결제할까요?', null, null),
        ('1억 5000만 원이에요', null, null),
        ('50원이 더 나와요', null, null),
        ('병원 예약을 확정할까요?', null, null),
        (r'$30 결제할까요?', null, null),
      ];
      for (final (question, value, chip) in rows) {
        test('"$question" → $value', () {
          final read = approvalAmountFor(question);
          expect(read, value);
          expect(read == null ? null : '${approvalAmountLabel(read)}까지만', chip);
        });
      }

      test('the table has 26 rows', () => expect(rows.length, 26));

      test('labels', () {
        expect(approvalAmountLabel(30000), '3만 원');
        expect(approvalAmountLabel(15000), '1만 5천 원');
        expect(approvalAmountLabel(5000), '5,000원');
        expect(approvalAmountLabel(12345), '12,345원');
        expect(approvalAmountLabel(1200000), '120만 원');
      });

      test('more limits: 1만 2000원, 최대, 부터', () {
        expect(approvalAmountFor('1만 2000원이에요'), 12000);
        expect(approvalAmountFor('최대 3만 원이에요'), isNull);
        expect(approvalAmountFor('3만 원부터예요'), isNull);
      });
    },
  );
}
