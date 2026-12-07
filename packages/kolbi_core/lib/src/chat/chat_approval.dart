import 'package:meta/meta.dart';

import '../models/call_models.dart';
import 'chat_commands.dart' show ExactCommand, exactChatCommandFor;

// SPEC-CHAT-002 design.md §2.1, §3.3, §5: in-call approvals in the conversation. Pure functions only; the
// screen decides what to draw and sends nothing by itself.

/// One in-call approval the conversation can answer.
@immutable
class ChatApprovalItem {
  const ChatApprovalItem({
    required this.taskId,
    required this.targetName,
    required this.approval,
  });

  final String taskId;
  final String targetName;
  final ApprovalRequest approval;
}

// @MX:ANCHOR: [AUTO] The single ordering of approvals shown in the conversation's "지금 할 일" slot.
// @MX:REASON: OD-4 (A) decides which approvals come in by themselves and OD-5 (A) their order; the focus is a
// (task ID, approval ID) pair so a new approval on the same task is never treated as the one the user opened.
// @MX:SPEC: SPEC-CHAT-002 REQ-001
/// Pending in-call approvals of unfinished tasks that are chat tasks ([chatTaskIds]) or the [focus] pair:
/// the focus first, then by request time, expiry time and task ID.
List<ChatApprovalItem> chatApprovalQueue(
  Iterable<CallTask> tasks, {
  required Set<String> chatTaskIds,
  ({String taskId, String approvalId})? focus,
}) {
  bool isFocus(ChatApprovalItem i) =>
      focus != null &&
      i.taskId == focus.taskId &&
      i.approval.id == focus.approvalId;
  final items = [
    for (final task in tasks)
      if (!task.status.isTerminal)
        if (task.pendingApproval case final approval?)
          if (chatTaskIds.contains(task.id) ||
              (focus != null &&
                  task.id == focus.taskId &&
                  approval.id == focus.approvalId))
            ChatApprovalItem(
              taskId: task.id,
              targetName: task.targetName,
              approval: approval,
            ),
  ];
  items.sort((a, b) {
    final f = (isFocus(a) ? 0 : 1).compareTo(isFocus(b) ? 0 : 1);
    if (f != 0) return f;
    final r = a.approval.requestedAt.compareTo(b.approval.requestedAt);
    if (r != 0) return r;
    final e = a.approval.expiresAt.compareTo(b.approval.expiresAt);
    if (e != 0) return e;
    return a.taskId.compareTo(b.taskId);
  });
  return items;
}

/// SPEC-SRV-002 REQ-007 (1)(2): the only sentences the device decides while an approval card holds the slot.
/// Everything else is the server's `approval_reply` (or the condition field when the server cannot answer).
enum DeviceApprovalCommand {
  /// The spoken approval rule matched (design.md §5.1); the screen still checks [spokenApproveGate].
  approve(null),

  /// An exact cancel command: asked back, never a rejection.
  cancelAskBack('승인 요청에는 [거절]이나 [승인]으로 답해 주세요'),

  /// An exact hang-up command (OD-11): never hangs up.
  hangUpAsk('통화를 끊으려면 [통화 끊기]를 눌러 주세요');

  const DeviceApprovalCommand(this.text);

  /// The assistant's sentence; null for [approve].
  final String? text;
}

/// design.md §5.1 (OD-1 (C)): body = [prefix] stem [tail], whole match. Changing these lists changes the SPEC.
const kSpokenApprovePrefixes = ['네', '응', '좋아', '그래', '오케이'];
const kSpokenApproveStems = ['승인', '승인해', '승인할게', '승인합니다', '승인이요'];
const kSpokenApproveTails = ['요', '줘', '주세요'];

final _spokenApprove = RegExp(
  '^(?:${kSpokenApprovePrefixes.join('|')})?'
  '(?:${kSpokenApproveStems.join('|')})'
  '(?:${kSpokenApproveTails.join('|')})?\$',
);

final _questionMark = RegExp('[?？]');
final _punctuationAndSpace = RegExp(r'[.,!?？~。、！，\s]');

// @MX:ANCHOR: [AUTO] The only sentences decided on the device while an approval card holds the slot.
// @MX:REASON: Only the spoken approval rule may approve without the server, and only through spokenApproveGate;
// a question mark never approves (OD-1 (C)). SPEC-SRV-002 REQ-012 removed the reject/agree/hang-up word sets.
// @MX:SPEC: SPEC-SRV-002 REQ-007
/// What [sentence] means for the approval card on the device, or null when the server (or the condition field)
/// decides. Pure; never reaches the server.
DeviceApprovalCommand? deviceApprovalCommandFor(String sentence) {
  switch (exactChatCommandFor(sentence)) {
    case ExactCommand.cancel:
      return DeviceApprovalCommand.cancelAskBack;
    case ExactCommand.hangUp:
      return DeviceApprovalCommand.hangUpAsk;
    case ExactCommand.call || null:
      break;
  }
  final body = sentence.trim().replaceAll(_punctuationAndSpace, '');
  if (_questionMark.hasMatch(sentence) || !_spokenApprove.hasMatch(body)) {
    return null;
  }
  return DeviceApprovalCommand.approve;
}

/// design.md §5.2: whether a matched spoken approval may press [승인], or why not.
enum SpokenApproveGate {
  allowed(null),
  tooMany('승인 요청이 여러 개예요. 카드의 [승인]을 눌러 주세요'),
  changed('새 승인 요청이 왔어요. 카드를 확인하고 다시 말해 주세요'),
  tooSoon('방금 온 승인 요청이에요. 카드를 확인하고 다시 말해 주세요'),
  busy('이미 답을 보내고 있어요'),

  /// SPEC-SRV-001 REQ-017 (OD-1 (B)): money kinds, and kinds this app does not know, need the button.
  /// SPEC-AGENT-001 D-D: an approval with no kind too.
  needsButton('돈이 걸린 승인은 [승인] 버튼으로 확정해 주세요');

  const SpokenApproveGate(this.text);

  /// The assistant's sentence for a refusal; null when allowed.
  final String? text;
}

/// The first broken condition in the order of design.md §5.2: one approval, a kind that may be approved by voice
/// (SPEC-SRV-001 design.md §4.4), the same head as when the input started, two seconds as the shown head, not sending.
SpokenApproveGate spokenApproveGate({
  required int queueLength,
  required bool settled,
  required bool sameAsSeen,
  required bool busy,
  ApprovalKind? kind,
}) {
  if (queueLength != 1) return SpokenApproveGate.tooMany;
  // SPEC-AGENT-001 D-D (REQ-019): no kind reads as R3 like the server's risk, so it needs the button too.
  if (kind == null || kind.needsButton) return SpokenApproveGate.needsButton;
  if (!sameAsSeen) return SpokenApproveGate.changed;
  if (!settled) return SpokenApproveGate.tooSoon;
  if (busy) return SpokenApproveGate.busy;
  return SpokenApproveGate.allowed;
}

String _grouped(int n) =>
    n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

/// The chip wording for [won] (design.md §3.3): "3만 원", "1만 5천 원", "5,000원".
String approvalAmountLabel(int won) {
  if (won >= 10000 && won % 10000 == 0) return '${won ~/ 10000}만 원';
  if (won >= 10000 && won % 1000 == 0) {
    return '${won ~/ 10000}만 ${(won % 10000) ~/ 1000}천 원';
  }
  return '${_grouped(won)}원';
}
