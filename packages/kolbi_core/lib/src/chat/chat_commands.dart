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
const _edit = {'수정', '고칠래', '고쳐', '바꿀래', '바꿔', '수정할래'};
const _start = {'걸어', '전화해', '전화걸어', '시작해', '시작', '지금걸어', '응걸어', '네걸어', '이대로해'};
const _save = {'저장', '저장해', '계속', '계속해'};
const _filler = {'좋아', '네네', '오케이', '응응', '그래', '응', '네'};
const _approval = {'승인', '승인해', '거절', '거절해'};
const _hangUp = {'끊어', '통화끊어', '전화끊어'};
const _trust = {'확인했어요', '확인'};

/// Polite tails tried once (design.md §4.1, spaces removed).
const chatPoliteTails = ['주세요', '해줘', '줄래', '해요', '할게', '할래', '하자', '요', '줘'];

const _ordinalWords = {
  '첫번째': 0,
  '두번째': 1,
  '세번째': 2,
  '네번째': 3,
  '다섯번째': 4,
  '첫째': 0,
  '둘째': 1,
  '셋째': 2,
};
const _ordinalTails = ['', '거', '곳', '집', '로', '으로'];
const _nameTails = ['', '로', '으로', '요', '에걸어'];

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

/// The ordinal in [forms] (0-based), the last one as -1, or null.
int? _ordinal(Set<String> forms) {
  for (final form in forms) {
    for (final tail in _ordinalTails) {
      if (tail.isNotEmpty && !form.endsWith(tail)) continue;
      final stem = form.substring(0, form.length - tail.length);
      if (_ordinalWords[stem] case final i?) return i;
      if (stem == '마지막') return -1;
      final number = RegExp(r'^([1-9])번$').firstMatch(stem);
      if (number != null) return int.parse(number.group(1)!) - 1;
    }
  }
  return null;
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
ChatCommand chatCommandFor(
  String sentence,
  ChatPrompt? prompt, {
  bool liveCall = false,
}) {
  // REQ-004: while the create request is out, nothing is a command or a new request.
  if (prompt != null && prompt.sending) {
    return const ChatAsk(ChatAskReason.sending, _sendingText);
  }
  final forms = _forms(sentence);
  bool any(Set<String> words) => forms.any(words.contains);
  final short = _squash(sentence).length <= _maxCommandLength;

  if (short) {
    if (any(_approval)) {
      return const ChatAsk(ChatAskReason.approval, '지금 기다리는 승인 요청이 없어요');
    }
    if (any(_hangUp)) {
      return ChatAsk(
        ChatAskReason.hangUp,
        liveCall ? '통화를 끊으려면 [통화 끊기]를 눌러 주세요' : '지금 진행 중인 통화가 없어요',
      );
    }
    if (any(_trust)) {
      return const ChatAsk(ChatAskReason.trustNotice, '안내 창의 [확인했어요]를 눌러 주세요');
    }
  }
  if (prompt == null) {
    final commandLike =
        short &&
        (any(chatCancelWords) ||
            any(_edit) ||
            any(_start) ||
            any(_save) ||
            any(_filler) ||
            _ordinal(forms) != null);
    return commandLike
        ? const ChatAsk(
            ChatAskReason.nothingPending,
            '지금 기다리는 일이 없어요. 새 부탁을 말씀해 주세요',
          )
        : const NotACommand();
  }
  final kind = prompt.kind;
  if (short) {
    if (any(chatCancelWords)) return const ChatCancel();
    if (any(_edit)) {
      return kind == ChatPromptKind.confirm || kind == ChatPromptKind.countdown
          ? const ChatEdit()
          : _wrongCard(kind, scheduleMode: prompt.scheduleMode);
    }
    if (any(_start)) {
      return kind == ChatPromptKind.confirm || kind == ChatPromptKind.countdown
          ? const ChatStart()
          : _wrongCard(kind, scheduleMode: prompt.scheduleMode);
    }
    if (any(_save)) {
      return kind == ChatPromptKind.profile
          ? const ChatSave()
          : _wrongCard(kind, scheduleMode: prompt.scheduleMode);
    }
    if (_ordinal(forms) case final ordinal?) {
      if (kind != ChatPromptKind.places)
        return _wrongCard(kind, scheduleMode: prompt.scheduleMode);
      return _pick(prompt, ordinal, byName: false);
    }
    if (any(_filler))
      return ChatAsk(
        ChatAskReason.filler,
        _guidance(kind, scheduleMode: prompt.scheduleMode),
      );
  }
  if (kind == ChatPromptKind.places) return _byName(prompt, forms);
  return const NotACommand();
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

ChatCommand _pick(ChatPrompt prompt, int ordinal, {required bool byName}) {
  final candidates = prompt.candidates;
  if (candidates == null) {
    return const ChatAsk(
      ChatAskReason.noResults,
      '아직 후보가 없어요. 잠시 뒤 다시 말씀해 주세요',
    );
  }
  if (prompt.seenGeneration case final seen? when seen != prompt.generation) {
    return const ChatAsk(ChatAskReason.listChanged, '목록이 바뀌었어요. 다시 골라 주세요');
  }
  final index = ordinal < 0 ? candidates.length - 1 : ordinal;
  if (index < 0 || index >= candidates.length) {
    return ChatAsk(
      ChatAskReason.outOfRange,
      '후보는 ${candidates.length}곳이에요. 몇 번째인지 다시 말해 주세요',
    );
  }
  if (!candidates[index].callable) {
    return const ChatAsk(
      ChatAskReason.notCallable,
      '그곳은 번호가 없거나 걸 수 없어요. 다른 곳을 골라 주세요',
    );
  }
  return ChatPick(index, byName: byName);
}

/// A candidate's whole name (spaces ignored), optionally followed by a short tail. A shorter stem that
/// several names contain is asked back; one that only one name contains stays a request (design.md §4.2).
ChatCommand _byName(ChatPrompt prompt, Set<String> forms) {
  final candidates = prompt.candidates;
  if (candidates == null || candidates.isEmpty) return const NotACommand();
  final names = [for (final c in candidates) _squash(c.name)];
  final stems = {
    for (final form in forms)
      for (final tail in _nameTails)
        if (form.endsWith(tail) && form.length - tail.length >= 2)
          form.substring(0, form.length - tail.length),
  };
  final exact = [
    for (final (i, name) in names.indexed)
      if (name.length >= 2 && stems.contains(name)) i,
  ];
  if (exact.length == 1) return _pick(prompt, exact.single, byName: true);
  final partial = {
    for (final (i, name) in names.indexed)
      for (final stem in stems)
        if (name.contains(stem)) i,
  };
  if (exact.length > 1 || partial.length > 1) {
    if (prompt.seenGeneration case final seen? when seen != prompt.generation) {
      return const ChatAsk(ChatAskReason.listChanged, '목록이 바뀌었어요. 다시 골라 주세요');
    }
    return const ChatAsk(
      ChatAskReason.ambiguous,
      '이름이 같은 곳이 여러 곳이에요. 번호로 말해 주세요',
    );
  }
  return const NotACommand();
}
