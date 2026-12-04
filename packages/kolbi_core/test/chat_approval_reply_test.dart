// SPEC-SRV-002 M3: the approval-reply gate (design.md §5.3, AC-008, AC-009), as a table.
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

/// One row: inputs that differ from the representative row, and the expected action.
class Row {
  const Row(
    this.name,
    this.expected, {
    this.intent = ChatIntent.approvalReply,
    this.decision = ApprovalReplyDecision.approve,
    this.confidence = 0.9,
    this.sentence = '응 그걸로 해',
    this.kind = ApprovalKind.bookingConfirm,
    this.amountWon,
    this.head = 'a1',
    this.gate = SpokenApproveGate.allowed,
    this.busy = false,
    this.condition = '',
    this.aiConditionUsed = false,
    this.fromAttachment = false,
    this.pressedSince = false,
    this.reply,
  });

  final String name;
  final String expected;
  final ChatIntent intent;
  final ApprovalReplyDecision? decision;
  final double confidence;
  final String sentence;
  final ApprovalKind? kind;
  final int? amountWon;
  final String? head;
  final SpokenApproveGate gate;
  final bool busy;
  final String condition;
  final bool aiConditionUsed;
  final bool fromAttachment;
  final bool pressedSince;
  final String? reply;

  ApprovalReplyAction run() => approvalReplyActionFor(
    intent: intent,
    decision: decision,
    confidence: confidence,
    sentence: sentence,
    kind: kind,
    amountWon: amountWon,
    sentForApprovalId: 'a1',
    headApprovalId: head,
    gate: gate,
    busy: busy,
    condition: condition,
    aiConditionUsed: aiConditionUsed,
    fromAttachment: fromAttachment,
    pressedSince: pressedSince,
    reply: reply,
  );
}

String describe(ApprovalReplyAction action) => switch (action) {
  ApprovalReplyApprove() => 'APPROVE',
  ApprovalReplyReject() => 'REJECT',
  ApprovalReplyCondition() => 'CONDITION',
  ApprovalReplySay(:final text, :final restore) =>
    restore ? 'say+restore:$text' : 'say:$text',
  ApprovalReplyDrop(:final text) => 'drop:${text ?? ''}',
};

const money = 'say:${ApprovalReplyText.money}';
const personal = 'say:${ApprovalReplyText.personalInfo}';
const conditioned = 'say:${ApprovalReplyText.condition}';
const press = 'say:${ApprovalReplyText.pressApprove}';
const buttons = 'say:${ApprovalReplyText.useButtons}';

const rows = <Row>[
  // approve (AC-008 a, b)
  Row('representative booking_confirm', 'APPROVE'),
  Row('amount-free other', 'APPROVE', kind: ApprovalKind.other),
  Row('exactly 0.85', 'APPROVE', confidence: 0.85),
  Row('payment', money, kind: ApprovalKind.payment),
  Row('fee', money, kind: ApprovalKind.fee),
  Row('contract', money, kind: ApprovalKind.contract),
  Row('unknown kind', money, kind: ApprovalKind.unrecognized),
  Row('other with amount', money, kind: ApprovalKind.other, amountWon: 50000),
  Row('booking with amount', money, amountWon: 10000),
  Row('personal_info', personal, kind: ApprovalKind.personalInfo),
  Row('no kind', press, kind: null),
  Row('0.84', press, confidence: 0.84),
  Row('0.5', press, confidence: 0.5),
  Row('question mark', press, sentence: '응 그걸로 해?'),
  Row('full-width question mark', press, sentence: '응 그걸로 해？'),
  Row(
    'gate tooMany',
    'say:${'승인 요청이 여러 개예요. 카드의 [승인]을 눌러 주세요'}',
    gate: SpokenApproveGate.tooMany,
  ),
  Row(
    'gate tooSoon',
    'say:${'방금 온 승인 요청이에요. 카드를 확인하고 다시 말해 주세요'}',
    gate: SpokenApproveGate.tooSoon,
  ),
  Row('gate busy', 'say:이미 답을 보내고 있어요', gate: SpokenApproveGate.busy),
  Row(
    'gate changed',
    'say:${ApprovalReplyText.headChanged}',
    gate: SpokenApproveGate.changed,
  ),
  Row('gate needsButton', money, gate: SpokenApproveGate.needsButton),
  Row('busy sending', 'say:이미 답을 보내고 있어요', busy: true),
  // condition field rule (AC-008 e, h)
  Row('condition field filled by AI', conditioned, aiConditionUsed: true),
  Row(
    'AI filled then the user emptied it',
    conditioned,
    aiConditionUsed: true,
    condition: '',
  ),
  Row('user wrote a condition while waiting', conditioned, condition: '4시 이후로'),
  Row('chip condition', conditioned, condition: '오후 4시'),
  Row('whitespace-only condition', 'APPROVE', condition: '   '),
  // empty sentence and attachment readings (AC-008 g)
  Row('empty sentence', buttons, sentence: ''),
  Row('blank sentence', buttons, sentence: '  '),
  Row(
    'attachment reading approve',
    buttons,
    fromAttachment: true,
    confidence: 0.95,
  ),
  Row(
    'attachment reading reject',
    buttons,
    fromAttachment: true,
    decision: ApprovalReplyDecision.reject,
  ),
  Row(
    'attachment reading condition',
    buttons,
    fromAttachment: true,
    decision: ApprovalReplyDecision.condition,
  ),
  Row(
    'attachment reading other intent',
    buttons,
    fromAttachment: true,
    intent: ChatIntent.call,
  ),
  // reject (AC-008 c)
  Row(
    'reject 0.85',
    'REJECT',
    decision: ApprovalReplyDecision.reject,
    confidence: 0.85,
  ),
  Row(
    'reject 0.8',
    'REJECT',
    decision: ApprovalReplyDecision.reject,
    confidence: 0.8,
  ),
  Row(
    'reject 0.7',
    'say:${ApprovalReplyText.askBack}',
    decision: ApprovalReplyDecision.reject,
    confidence: 0.7,
  ),
  Row(
    'reject payment',
    'REJECT',
    decision: ApprovalReplyDecision.reject,
    kind: ApprovalKind.payment,
  ),
  Row(
    'reject with AI condition',
    conditioned,
    decision: ApprovalReplyDecision.reject,
    aiConditionUsed: true,
  ),
  Row(
    'reject with user condition',
    conditioned,
    decision: ApprovalReplyDecision.reject,
    condition: '다음 주로',
  ),
  Row(
    'reject while busy',
    'say:이미 답을 보내고 있어요',
    decision: ApprovalReplyDecision.reject,
    busy: true,
  ),
  Row(
    'reject empty sentence',
    buttons,
    decision: ApprovalReplyDecision.reject,
    sentence: '',
  ),
  // condition, question, other (AC-009)
  Row(
    'condition',
    'CONDITION',
    decision: ApprovalReplyDecision.condition,
    sentence: '아니 다른 시간',
  ),
  Row(
    'condition empty sentence',
    buttons,
    decision: ApprovalReplyDecision.condition,
    sentence: '',
  ),
  Row(
    'question with reply',
    'say:3만 원이에요',
    decision: ApprovalReplyDecision.question,
    reply: '3만 원이에요',
  ),
  Row(
    'question masks a card number',
    'say:카드 ••••로 3만 원이에요',
    decision: ApprovalReplyDecision.question,
    reply: '카드 1234-5678-9012-3456로 3만 원이에요',
  ),
  Row(
    'question without reply',
    'say:${ApprovalReplyText.checkCard}',
    decision: ApprovalReplyDecision.question,
  ),
  Row(
    'other',
    'say+restore:${ApprovalReplyText.answerFirst}',
    decision: ApprovalReplyDecision.other,
  ),
  Row(
    'lookup intent',
    'say+restore:${ApprovalReplyText.answerFirst}',
    intent: ChatIntent.lookup,
    decision: null,
  ),
  Row(
    'unclear intent',
    'say+restore:${ApprovalReplyText.answerFirst}',
    intent: ChatIntent.unclear,
    decision: null,
  ),
  Row(
    'hang up',
    'say:${ApprovalReplyText.hangUp}',
    intent: ChatIntent.callHangup,
    decision: null,
  ),
  // head (AC-008 b, AC-009 c)
  Row('head changed', 'drop:${ApprovalReplyText.headChanged}', head: 'a2'),
  Row('head gone', 'drop:', head: null),
  Row('button pressed while waiting', 'drop:', pressedSince: true),
  Row(
    'head changed beats attachment',
    'drop:${ApprovalReplyText.headChanged}',
    head: 'a2',
    fromAttachment: true,
  ),
];

void main() {
  group('approvalReplyActionFor table (SPEC-SRV-002 AC-008, AC-009)', () {
    test(
      'has at least 40 rows',
      () => expect(rows.length, greaterThanOrEqualTo(40)),
    );
    for (final row in rows) {
      test(row.name, () => expect(describe(row.run()), row.expected));
    }

    // AC-008 d: approval only where every condition holds; rejection only with the condition field rule.
    test(
      'an approval or rejection is sent only when every condition holds',
      () {
        for (final row in rows) {
          final action = describe(row.run());
          final common =
              row.sentence.trim().isNotEmpty &&
              !row.fromAttachment &&
              row.head == 'a1' &&
              !row.pressedSince &&
              row.condition.trim().isEmpty &&
              !row.aiConditionUsed &&
              !row.busy;
          if (action == 'APPROVE') {
            expect(
              common &&
                  row.intent == ChatIntent.approvalReply &&
                  row.decision == ApprovalReplyDecision.approve &&
                  row.confidence >= 0.85 &&
                  (row.kind == ApprovalKind.bookingConfirm ||
                      row.kind == ApprovalKind.other) &&
                  row.amountWon == null &&
                  !row.sentence.contains('?') &&
                  !row.sentence.contains('？') &&
                  row.gate == SpokenApproveGate.allowed,
              isTrue,
              reason: row.name,
            );
          }
          if (action == 'REJECT') {
            expect(
              common &&
                  row.decision == ApprovalReplyDecision.reject &&
                  row.confidence >= 0.8,
              isTrue,
              reason: row.name,
            );
          }
        }
      },
    );
  });
}
