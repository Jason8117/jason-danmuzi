import 'package:meta/meta.dart';

import 'chat_entries.dart';

// SPEC-CHAT-001 REQ-016, REQ-017 (OD-5): typed or spoken commands for the pending card, by a fixed table
// (design.md §4) on the device. Nothing here creates a call: "start" only asks for a new countdown.

/// What a sentence means for the pending card.
@immutable
sealed class ChatCommand {
  const ChatCommand();
}

/// [취소].
final class ChatCancel extends ChatCommand {
  const ChatCancel();
}

/// [수정] / open the fields.
final class ChatEdit extends ChatCommand {
  const ChatEdit();
}

/// A new five-second countdown (never a call by itself).
final class ChatStart extends ChatCommand {
  const ChatStart();
}

/// [저장하고 계속].
final class ChatSave extends ChatCommand {
  const ChatSave();
}

/// Choose the candidate at [index] (0-based, in shown order).
final class ChatPick extends ChatCommand {
  const ChatPick(this.index, {this.byName = false});

  final int index;
  final bool byName;
}

/// Why nothing was done.
enum ChatAskReason {
  sending,
  outOfRange,
  notCallable,
  ambiguous,
  noResults,
  listChanged,
  wrongCard,
  filler,
  nothingPending,
  approval,
  trustNotice,

  /// SPEC-CHAT-002 REQ-009 (OD-11): "끊어" never hangs up.
  hangUp,
}

/// Do nothing and answer [text] (one sentence for the assistant).
final class ChatAsk extends ChatCommand {
  const ChatAsk(this.reason, this.text);

  final ChatAskReason reason;
  final String text;
}

/// Not a command: a new request.
final class NotACommand extends ChatCommand {
  const NotACommand();
}

/// The cancel words (also asked back on an approval card, SPEC-CHAT-002 design.md §5 row 4).
const chatCancelWords = {
  '취소',
  '취소해',
  '그만',
  '그만해',
  '안할래',
  '안걸래',
  '됐어',
  '하지마',
  '멈춰',
};
const _approval = {'승인', '승인해', '거절', '거절해'};
const _hangUp = {'끊어', '통화끊어', '전화끊어'};

/// Polite tails tried once (design.md §4.1, spaces removed).
const chatPoliteTails = ['주세요', '해줘', '줄래', '해요', '할게', '할래', '하자', '요', '줘'];

/// Commands longer than this (without spaces) are requests; picking by name is exempt.
const _maxCommandLength = 15;

String _squash(String s) => s.replaceAll(RegExp(r'\s+'), '');

/// The sentence without its end punctuation, without spaces, and once with each polite tail removed.
Set<String> _forms(String sentence) {
  final trimmed = sentence.trim().replaceAll(RegExp(r'[.!?~。]+$'), '');
  final base = _squash(trimmed);
  return {
    base,
    for (final tail in chatPoliteTails)
      if (base.length > tail.length && base.endsWith(tail))
        base.substring(0, base.length - tail.length),
  };
}

// SPEC-SCHED-001 review 2026-12-02: no "예약해" phrase rule (AI-first); [예약하기] is a button, and "걸어" stays
// today's start command, which is [지금 걸기].
String _guidance(ChatPromptKind kind, {bool scheduleMode = false}) =>
    switch (kind) {
      ChatPromptKind.confirm when scheduleMode =>
        "예약하려면 [예약하기]를 눌러 주세요. 지금 걸려면 [지금 걸기]를 누르거나 '걸어'라고 말해 주세요",
      ChatPromptKind.countdown => "걸려면 [지금 걸기]를 누르거나 '걸어'라고 말해 주세요",
      ChatPromptKind.confirm => "시작하려면 [이대로 시작]을 누르거나 '걸어'라고 말해 주세요",
      ChatPromptKind.places => "후보를 누르거나 '두 번째 거'처럼 번호로 말해 주세요",
      ChatPromptKind.profile => '이름을 적고 [저장하고 계속]을 눌러 주세요',
      ChatPromptKind.contactPick => '걸 분을 누르거나 [번호 직접 입력]을 눌러 주세요',
    };

const _sendingText = '전화를 거는 중이에요. 끝나면 다시 말씀해 주세요';

ChatAsk _wrongCard(ChatPromptKind kind, {bool scheduleMode = false}) => ChatAsk(
  ChatAskReason.wrongCard,
  '지금은 그렇게 할 수 없어요. ${_guidance(kind, scheduleMode: scheduleMode)}',
);

// @MX:ANCHOR: [AUTO] The only interpreter of typed and spoken commands for a pending card.
// @MX:REASON: A wider match turns a new request into a cancel or a pick, and "start" must never mean a call
// (REQ-016, REQ-017); the example table in test/chat_commands_test.dart pins every row.
// @MX:SPEC: SPEC-CHAT-001 REQ-016
/// What [sentence] means for [prompt] (null: no pending card). Pure; never reaches the server.
///
/// [liveCall] (SPEC-CHAT-002 REQ-009): whether a chat task is on a call; it only picks the "끊어" answer.
///
/// [serverAnswersApproval] (SPEC-SRV-002 REQ-012): the server lists `approval_reply`, so "승인해" with no approval
/// card goes to `/v1/intake` (a `chitchat` reply); without it the device keeps its notice as the fallback.
ChatCommand chatCommandFor(
  String sentence,
  ChatPrompt? prompt, {
  bool liveCall = false,
  bool serverAnswersApproval = false,
}) {
  // REQ-004: while the create request is out, nothing is a command or a new request.
  if (prompt != null && prompt.sending) {
    return const ChatAsk(ChatAskReason.sending, _sendingText);
  }
  final forms = _forms(sentence);
  bool any(Set<String> words) => forms.any(words.contains);
  final short = _squash(sentence).length <= _maxCommandLength;

  if (short) {
    // SPEC-SRV-002 REQ-012: only the fallback path (old server) answers this on the device.
    if (!serverAnswersApproval) {
      if (fallbackApprovalNotice(sentence) case final notice?) return notice;
    }
    if (any(_hangUp)) {
      return ChatAsk(
        ChatAskReason.hangUp,
        liveCall ? '통화를 끊으려면 [통화 끊기]를 눌러 주세요' : '지금 진행 중인 통화가 없어요',
      );
    }
  }
  // SPEC-INTENT-001 REQ-010: only the exact commands are decided here; every other sentence is the server's.
  final exact = short ? exactChatCommandFor(sentence) : null;
  if (prompt == null) {
    return exact == null
        ? const NotACommand()
        : const ChatAsk(
            ChatAskReason.nothingPending,
            '지금 기다리는 일이 없어요. 새 부탁을 말씀해 주세요',
          );
  }
  final kind = prompt.kind;
  return switch (exact) {
    ExactCommand.cancel => const ChatCancel(),
    ExactCommand.call =>
      kind == ChatPromptKind.confirm || kind == ChatPromptKind.countdown
          ? const ChatStart()
          : _wrongCard(kind, scheduleMode: prompt.scheduleMode),
    _ => const NotACommand(),
  };
}

/// SPEC-SRV-002 REQ-010/012: the device's "no approval waiting" answer, kept for old servers and network errors.
ChatAsk? fallbackApprovalNotice(String sentence) {
  if (_squash(sentence).length > _maxCommandLength) return null;
  return _forms(sentence).any(_approval.contains)
      ? const ChatAsk(ChatAskReason.approval, '지금 기다리는 승인 요청이 없어요')
      : null;
}

/// SPEC-INTENT-001 REQ-006: the only commands the device still decides on its own.
enum ExactCommand { cancel, call, hangUp }

const _exactCall = {'걸어', '지금걸어'};

// @MX:ANCHOR: [AUTO] The kept device commands: cancel 9, call 2, hang up 3 (AC-010a, chat_rules_frozen_test.dart).
// @MX:REASON: Everything else is the server's intent call; these stay so a card can be stopped offline and fast.
// @MX:SPEC: SPEC-INTENT-001 REQ-006
/// [sentence] as an exact short command after one end mark and one polite tail are removed; null otherwise.
ExactCommand? exactChatCommandFor(String sentence) {
  final forms = _forms(sentence);
  bool any(Set<String> words) => forms.any(words.contains);
  if (any(chatCancelWords)) return ExactCommand.cancel;
  if (any(_exactCall)) return ExactCommand.call;
  if (any(_hangUp)) return ExactCommand.hangUp;
  return null;
}
