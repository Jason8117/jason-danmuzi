import 'package:meta/meta.dart';

import '../models/call_models.dart';
import 'chat_commands.dart' show chatCancelWords, chatPoliteTails;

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

/// What a sentence means while an approval card holds the slot (design.md §5).
@immutable
sealed class ChatApprovalCommand {
  const ChatApprovalCommand();
}

/// The spoken approval rule matched (row 1); the screen still checks [spokenApproveGate].
final class ApprovalApprove extends ChatApprovalCommand {
  const ApprovalApprove();
}

/// The card's [거절] (row 3).
final class ApprovalReject extends ChatApprovalCommand {
  const ApprovalReject();
}

/// Approval-like words that never approve (rows 2, 5, 7).
final class ApprovalNeedsButton extends ChatApprovalCommand {
  const ApprovalNeedsButton();

  String get text => "승인하려면 '승인'이라고 말하거나 카드의 [승인]을 눌러 주세요";
}

/// A question-marked rejection or a cancel word (row 4).
final class ApprovalAskBack extends ChatApprovalCommand {
  const ApprovalAskBack();

  String get text => '승인 요청에는 [거절]이나 [승인]으로 답해 주세요';
}

/// "끊어" and the like (row 6, OD-11): never hangs up.
final class ApprovalHangUpAsk extends ChatApprovalCommand {
  const ApprovalHangUpAsk();

  String get text => '통화를 끊으려면 [통화 끊기]를 눌러 주세요';
}

/// Anything else (row 8): it goes to the card's condition field (OD-7).
final class NotApprovalCommand extends ChatApprovalCommand {
  const NotApprovalCommand();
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

const _reject = {'거절', '거절해', '거절할게', '안돼'};
const _agree = {'진행해', '진행', '좋아', '네', '응', '그래', '오케이', '네네', '응응', '해'};
const _hangUp = {'끊어', '통화끊어', '전화끊어'};
const _approveHedges = ['안', '않', '마', '말', '지만', '되', '면', '까지', '만'];
const _maxCommandLength = 15;

final _questionMark = RegExp('[?？]');
final _punctuationAndSpace = RegExp(r'[.,!?？~。、！，\s]');
final _digit = RegExp('[0-9０-９]');

// @MX:ANCHOR: [AUTO] The only interpreter of sentences while an approval card holds the slot.
// @MX:REASON: Only row 1 can approve money; a question mark, a condition or a negation must never reach it
// (OD-1 (C), REQ-005); test/chat_approval_rules_test.dart pins the 40-row table of design.md §5.3.
// @MX:SPEC: SPEC-CHAT-002 REQ-005
/// What [sentence] means for the approval card in the slot. Pure; never reaches the server.
ChatApprovalCommand chatApprovalCommandFor(String sentence) {
  final question = _questionMark.hasMatch(sentence);
  final body = sentence.trim().replaceAll(_punctuationAndSpace, '');
  if (body.isEmpty || body.length > _maxCommandLength) {
    return const NotApprovalCommand();
  }
  final forms = {
    body,
    for (final tail in chatPoliteTails)
      if (body.length > tail.length && body.endsWith(tail))
        body.substring(0, body.length - tail.length),
  };
  bool any(Set<String> words) => forms.any(words.contains);

  if (_spokenApprove.hasMatch(body)) {
    return question ? const ApprovalNeedsButton() : const ApprovalApprove();
  }
  if (any(_reject)) {
    return question ? const ApprovalAskBack() : const ApprovalReject();
  }
  if (any(chatCancelWords)) return const ApprovalAskBack();
  if (any(_agree)) return const ApprovalNeedsButton();
  if (any(_hangUp)) return const ApprovalHangUpAsk();
  if (body.contains('승인') &&
      !_digit.hasMatch(body) &&
      !_approveHedges.any(body.contains)) {
    return const ApprovalNeedsButton();
  }
  return const NotApprovalCommand();
}

/// design.md §5.2: whether a matched spoken approval may press [승인], or why not.
enum SpokenApproveGate {
  allowed(null),
  tooMany('승인 요청이 여러 개예요. 카드의 [승인]을 눌러 주세요'),
  changed('새 승인 요청이 왔어요. 카드를 확인하고 다시 말해 주세요'),
  tooSoon('방금 온 승인 요청이에요. 카드를 확인하고 다시 말해 주세요'),
  busy('이미 답을 보내고 있어요');

  const SpokenApproveGate(this.text);

  /// The assistant's sentence for a refusal; null when allowed.
  final String? text;
}

/// The first broken condition in the order of design.md §5.2: one approval, the same head as when the input
/// started, two seconds as the shown head, not sending.
SpokenApproveGate spokenApproveGate({
  required int queueLength,
  required bool settled,
  required bool sameAsSeen,
  required bool busy,
}) {
  if (queueLength != 1) return SpokenApproveGate.tooMany;
  if (!sameAsSeen) return SpokenApproveGate.changed;
  if (!settled) return SpokenApproveGate.tooSoon;
  if (busy) return SpokenApproveGate.busy;
  return SpokenApproveGate.allowed;
}

// design.md §3.3: one won amount read from the question, or null when unsure.
final _manForm = RegExp(r'(\d+) ?만(?: ?(\d+) ?천)?(?: ?(\d+))?');
final _cheonForm = RegExp(r'(\d+) ?천');
final _arabicForm = RegExp(r'\d{1,3}(?:,\d{3})+|\d+');
final _won = RegExp(r' ?원');
final _unitOutsideCandidates = RegExp(r'\d+ ?(?:만|천)');
const _wonParticles = [
  '이에요', '예요', '입니다', '으로', '까지', //
  '을', '를', '이', '가', '은', '는', '의', '에', '로', '과', '와', '도', '만',
];
const _beforeHedges = ['약', '대략', '최대', '최소'];
const _afterHedges = [
  '이상', '이하', '미만', '초과', '정도', '쯤', '내외', '안팎', '넘', '부터', '에서', //
];
const _perUnitAnywhere = ['인당', '개당', '시간당', '마다'];
const _rangeAnywhere = ['~', '∼', '〜', '사이'];

bool _endsWord(String rest) =>
    rest.isEmpty ||
    RegExp(r'^[\s.,!?？~。、！，)(\]\[]').hasMatch(rest) ||
    _wonParticles.any(rest.startsWith);

String _skipOneSpace(String s) => s.startsWith(' ') ? s.substring(1) : s;

/// The candidate starting at [i] as (value, end after "원"), trying ② → ③ → ①.
(int, int)? _candidateAt(String text, int i) {
  for (final (form, value) in <(RegExp, int Function(Match))>[
    (
      _manForm,
      (m) =>
          int.parse(m[1]!) * 10000 +
          int.parse(m[2] ?? '0') * 1000 +
          int.parse(m[3] ?? '0'),
    ),
    (_cheonForm, (m) => int.parse(m[1]!) * 1000),
    (_arabicForm, (m) => int.parse(m[0]!.replaceAll(',', ''))),
  ]) {
    final m = form.matchAsPrefix(text, i);
    if (m == null) continue;
    final won = _won.matchAsPrefix(text, m.end);
    if (won == null) continue;
    if (!_endsWord(text.substring(won.end))) continue;
    return (value(m), won.end);
  }
  return null;
}

/// Every won amount form in [text] as (value, start, end), left to right (design.md §3.3 forms ① ② ③).
/// Shared with the conversation's chips (SPEC-CHAT-005 design.md §6.1); [text] keeps its positions.
List<(int, int, int)> amountSpansIn(String text) {
  final candidates = <(int, int, int)>[];
  var i = 0;
  while (i < text.length) {
    final c = text[i];
    final prev = i == 0 ? '' : text[i - 1];
    if (RegExp(r'\d').hasMatch(c) && !RegExp(r'[\d,.]').hasMatch(prev)) {
      if (_candidateAt(text, i) case (final value, final end)) {
        candidates.add((value, i, end));
        i = end;
        continue;
      }
    }
    i++;
  }
  return candidates;
}

/// Whether the amount at [start, end) in [text] is hedged: an approximation or limit before or after it,
/// "씩", a per-unit word or a range mark next to it (the single-amount rule, read for one span).
bool amountSpanHedged(String text, int start, int end) {
  final before = text.substring(0, start);
  final trimmedBefore = before.endsWith(' ')
      ? before.substring(0, before.length - 1)
      : before;
  if (_beforeHedges.any(trimmedBefore.endsWith)) return true;
  if (_perUnitAnywhere.any(trimmedBefore.endsWith)) return true;
  if (_rangeAnywhere.any(trimmedBefore.endsWith)) return true;
  final rest = text.substring(end);
  final after = _skipOneSpace(rest);
  if (_afterHedges.any(after.startsWith)) return true;
  if (rest.startsWith('씩')) return true;
  if (_rangeAnywhere.any(after.startsWith)) return true;
  return false;
}

// @MX:NOTE: [AUTO] Reads one amount or gives up: two values, a range, an approximation, a limit, a per-unit
// price, 억 or anything outside the three forms is null, so a wrong chip is never shown (OD-8 (B)).
// @MX:SPEC: SPEC-CHAT-002 REQ-019
/// The single won amount in [question] (design.md §3.3), or null when not sure.
int? approvalAmountFor(String question) {
  final text = question
      .replaceAllMapped(
        RegExp('[０-９]'),
        (m) => String.fromCharCode(m[0]!.codeUnitAt(0) - 0xFF10 + 0x30),
      )
      .replaceAll(RegExp(r'\s+'), ' ');
  if (text.contains('억')) return null;
  if (_rangeAnywhere.any(text.contains)) return null;
  if (_perUnitAnywhere.any(text.contains)) return null;

  final candidates = amountSpansIn(text);
  if (candidates.isEmpty) return null;
  if ({for (final (v, _, _) in candidates) v}.length != 1) return null;

  for (final unit in _unitOutsideCandidates.allMatches(text)) {
    final inside = candidates.any(
      (c) => unit.start >= c.$2 && unit.end <= c.$3,
    );
    if (!inside) return null;
  }
  for (final (_, start, end) in candidates) {
    final before = text.substring(0, start);
    final trimmedBefore = before.endsWith(' ')
        ? before.substring(0, before.length - 1)
        : before;
    if (_beforeHedges.any(trimmedBefore.endsWith)) return null;
    final after = _skipOneSpace(text.substring(end));
    if (_afterHedges.any(after.startsWith)) return null;
    if (text.substring(end).startsWith('씩')) return null;
  }
  final value = candidates.first.$1;
  if (value < 100 || value >= 100000000) return null;
  return value;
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
