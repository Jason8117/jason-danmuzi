import 'package:flutter/foundation.dart';
import 'package:kolbi_core/kolbi_core.dart';

// SPEC-INTENT-001 design.md §5.1: what the screen does with the server's intent. Pure: no words are read here —
// the meaning is the server AI's (AC architecture test: no text rules in this file).

/// OD-7 (A): start values; the owner's `--live` run may change them (plan §D.1).
const callThreshold = 0.7;
const lookupThreshold = 0.6;

const defaultAskQuestion = '전화로 알아볼까요, 검색으로 알아볼까요?';
const defaultChitchatReply = '무엇을 도와드릴까요? 전화 걸기, 알아보기, 반복 알림을 맡길 수 있어요';
const noAiText =
    "이 서버에는 AI가 연결되지 않아 알아보기나 질문에 답할 수 없어요. 전화를 맡기려면 '○○에 전화해 줘'처럼 말씀해 주세요";

/// The no-AI line when the server still lists `lookup` (a practice server with the fake lookup): it names both chips.
const noAiWithLookupText =
    '이 서버에는 AI가 연결되지 않아 부탁의 뜻을 판단하지 못했어요. 전화로 맡기거나 검색으로 알아볼 수 있어요.';

/// The AI-failure line when the server still lists `lookup`: it names all three chips.
const aiDownWithLookupText =
    '지금 AI가 답하지 않아 부탁의 뜻을 판단하지 못했어요. 다시 시도하거나, 전화로 맡기거나 검색으로 알아볼 수 있어요.';

/// Sync audit 1 S1: the server took a person's name out and nothing was left to search.
const personNameAskText = '누구 이름이 들어간 내용은 검색하지 않아요. 무엇을 찾을지 다시 말해 주세요';

/// Sync audit 1 N3: an AI server that lists no `lookup` (no search route).
const lookupOffText = '이 서버에서는 검색으로 알아보기를 쓸 수 없어요. 전화로 알아볼 수 있어요.';
const aiDownText = '지금 AI가 답하지 않아요. 잠시 뒤 다시 시도하거나 전화로 맡겨 주세요';

/// One chip under an ask-back line: a server choice (sent as the next sentence), the call or the search.
@immutable
class AskChip {
  const AskChip.text(String this.label) : kind = AskChipKind.text;
  const AskChip.call() : kind = AskChipKind.call, label = null;
  const AskChip.search() : kind = AskChipKind.search, label = null;

  /// REQ-022: no AI — the call flow by the user's choice.
  const AskChip.entrust() : kind = AskChipKind.entrust, label = null;

  /// REQ-022: the AI did not answer — send the same sentence again.
  const AskChip.retry() : kind = AskChipKind.retry, label = null;

  /// SPEC-SRV-002 REQ-006: send the sentence, as typed, to the live call (OD-13 (A): always this one press).
  const AskChip.guidance() : kind = AskChipKind.guidance, label = null;

  /// SPEC-SRV-002 REQ-006: interpret the same sentence again without the live call.
  const AskChip.newRequest() : kind = AskChipKind.newRequest, label = null;

  final AskChipKind kind;
  final String? label;

  String get text => switch (kind) {
    AskChipKind.text => label!,
    AskChipKind.call => '전화로 알아보기',
    AskChipKind.search => '검색으로 알아보기',
    AskChipKind.entrust => '전화로 맡기기',
    AskChipKind.retry => '다시 시도',
    AskChipKind.guidance => '통화에 전하기',
    AskChipKind.newRequest => '새 부탁으로',
  };

  @override
  bool operator ==(Object other) =>
      other is AskChip && other.kind == kind && other.label == label;

  @override
  int get hashCode => Object.hash(kind, label);

  @override
  String toString() => 'AskChip($text)';
}

enum AskChipKind { text, call, search, entrust, retry, guidance, newRequest }

@immutable
sealed class IntentRoute {
  const IntentRoute();
}

/// Today's call flow; [allowAuto] false without the AI (REQ-022: the confirm card only).
final class CallRoute extends IntentRoute {
  const CallRoute({required this.allowAuto, this.candidateIndex});
  final bool allowAuto;
  final int? candidateIndex;
}

/// REQ-004: nothing starts; one line and, unless the question needs a typed answer, chips.
final class AskRoute extends IntentRoute {
  const AskRoute(this.question, this.chips);
  final String question;
  final List<AskChip> chips;
}

/// REQ-012: [query] null sends the sentence as typed (the server masks it).
final class LookupRoute extends IntentRoute {
  const LookupRoute(this.query, this.kind);
  final String? query;
  final LookupKind kind;
}

/// REQ-005: the reminder form, filled when the server read the title and schedule.
final class ReminderRoute extends IntentRoute {
  const ReminderRoute(this.draft);
  final RoutineDraft? draft;
}

/// REQ-006: for the card in the slot.
final class CardActionRoute extends IntentRoute {
  const CardActionRoute(this.action);
  final CardAction action;
}

/// REQ-007: to the task and its button; nothing is changed by text.
final class TaskRoute extends IntentRoute {
  const TaskRoute(this.taskId, this.button);
  final String? taskId;
  final String button;
}

/// SPEC-SRV-002 REQ-006: "통화에 이렇게 전할까요?" with [통화에 전하기]·[새 부탁으로]; nothing is sent yet.
final class CallGuidanceRoute extends IntentRoute {
  const CallGuidanceRoute();
}

/// SPEC-SRV-002 REQ-006: the user wants to hang up; the app only points at [통화 끊기].
final class CallHangupRoute extends IntentRoute {
  const CallHangupRoute();
}

/// SPEC-SRV-002 REQ-006 / REQ-010: unclear (or no AI) while a call is live: the same two chips.
final class CallChoiceRoute extends IntentRoute {
  const CallChoiceRoute();
}

/// SPEC-SRV-002 REQ-006: an empty sentence (attachment only) never shows guidance chips.
final class NothingRoute extends IntentRoute {
  const NothingRoute();
}

/// SPEC-AGENT-001 REQ-021: the sentence goes to `POST /v1/runs`; the run card shows its plan. SPEC-MEM-001 REQ-002:
/// with the server's stand-alone [request], the run is made from it and the sentence goes along as `said`.
final class RunRoute extends IntentRoute {
  const RunRoute({this.request});
  final String? request;
}

/// SPEC-INTG-002 REQ-017: the one mail card; the shell searches the linked mailboxes.
final class MailLookupRoute extends IntentRoute {
  const MailLookupRoute(this.query);
  final MailQuery? query;
}

/// SPEC-INTG-002 REQ-011: the server's fixed line that no mailbox is linked; the app adds [연결하기] (or the web
/// line). No mail card and no `/v1/mail/read`.
final class MailNotConnectedRoute extends IntentRoute {
  const MailNotConnectedRoute(this.reply);
  final String? reply;
}

/// REQ-008.
final class ChitchatRoute extends IntentRoute {
  const ChitchatRoute(this.reply);
  final String reply;
}

/// REQ-022: no model answered; [retry] for an AI server whose model failed.
///
/// [lookup]: the server still lists `lookup` (only a practice server with LOOKUP_PRACTICE_FAKE, or a route set
/// apart from intake), so [검색으로 알아보기] is offered too (REQ-004, REQ-023: the chip follows `features`).
final class NoAiRoute extends IntentRoute {
  const NoAiRoute({required this.retry, this.lookup = false});
  final bool retry;
  final bool lookup;
  String get text => switch ((retry, lookup)) {
    (true, true) => aiDownWithLookupText,
    (true, false) => aiDownText,
    (false, true) => noAiWithLookupText,
    (false, false) => noAiText,
  };
  List<AskChip> get chips => [
    if (retry) const AskChip.retry(),
    const AskChip.entrust(),
    if (lookup) const AskChip.search(),
  ];
}

List<AskChip> _chips(Clarify? clarify, {required bool lookupEnabled}) => [
  for (final choice in clarify?.choices ?? const <String>[])
    AskChip.text(choice),
  const AskChip.call(),
  if (lookupEnabled) const AskChip.search(),
];

AskRoute _ask(Clarify? clarify, {required bool lookupEnabled}) => AskRoute(
  clarify?.question ?? defaultAskQuestion,
  // REQ-004: a clarify with no choices ("어느 동네에서 찾을까요?") waits for a typed answer.
  clarify != null && clarify.choices.isEmpty
      ? const []
      : _chips(clarify, lookupEnabled: lookupEnabled),
);

// @MX:ANCHOR: [AUTO] The one table from a new server's intent to what the screen opens.
// @MX:REASON: Only CallRoute may lead to the confirm card or a countdown (REQ-003, REQ-011); every other route
// shows a line, chips, a form or an answer, and the thresholds live only here (OD-7).
// @MX:SPEC: SPEC-INTENT-001 REQ-003
///
/// [inCall] (SPEC-SRV-002 REQ-006): the request carried `pending.call`. [emptySentence]: nothing was typed.
IntentRoute routeFor(
  IntakeResult r, {
  required bool lookupEnabled,
  bool inCall = false,
  bool emptySentence = false,
  bool runsEnabled = false,
}) {
  if (inCall) {
    final callSide = switch (r.intent) {
      _ when r.intentSource != IntentSource.llm => const CallChoiceRoute(),
      ChatIntent.callGuidance => const CallGuidanceRoute(),
      ChatIntent.callHangup => const CallHangupRoute(),
      ChatIntent.unclear => const CallChoiceRoute(),
      _ => null,
    };
    if (callSide != null) {
      // Audit 3 P6: an empty sentence has nothing to tell the call.
      return emptySentence && callSide is! CallHangupRoute
          ? const NothingRoute()
          : callSide;
    }
  }
  if (r.intentSource != IntentSource.llm) {
    return r.intent == ChatIntent.call
        ? CallRoute(allowAuto: false, candidateIndex: r.candidateIndex)
        : NoAiRoute(
            retry: r.intentSource == IntentSource.fallback,
            lookup: lookupEnabled,
          );
  }
  final ask = _ask(r.clarify, lookupEnabled: lookupEnabled);
  // SPEC-INTG-002 REQ-011: the server only sends these when the app said whether mail is linked.
  if (r.mailNotConnected) return MailNotConnectedRoute(r.reply);
  return switch (r.intent) {
    ChatIntent.mailLookup => MailLookupRoute(r.mailQuery),
    ChatIntent.call when r.intentConfidence >= callThreshold => CallRoute(
      allowAuto: true,
      candidateIndex: r.candidateIndex,
    ),
    // Sync audit 1 S1: never fall back to the sentence when the server dropped the query for a name.
    ChatIntent.lookup || ChatIntent.answer when r.lookupQueryDropped != null =>
      const AskRoute(personNameAskText, []),
    ChatIntent.lookup || ChatIntent.answer
        when r.clarify == null && r.intentConfidence >= lookupThreshold =>
      LookupRoute(
        r.lookupQuery,
        r.intent == ChatIntent.answer ? LookupKind.answer : LookupKind.lookup,
      ),
    ChatIntent.reminder => ReminderRoute(r.reminder),
    ChatIntent.cardAction when r.cardAction != null => CardActionRoute(
      r.cardAction!,
    ),
    ChatIntent.scheduleChange => TaskRoute(r.taskId, '시간 바꾸기'),
    ChatIntent.taskCancel => TaskRoute(r.taskId, '취소'),
    ChatIntent.taskEdit => TaskRoute(r.taskId, '다시 걸기'),
    ChatIntent.chitchat => ChitchatRoute(r.reply ?? defaultChitchatReply),
    // SPEC-AGENT-001 REQ-021: only while this app shows runs (the server allows task only then too).
    ChatIntent.task when runsEnabled && !emptySentence => RunRoute(
      request: r.request,
    ),
    _ => ask,
  };
}

/// REQ-006 / AC-006d: an AI card action as the card's own command, or null when that card has no such action.
/// `start` only (re)opens a countdown — the cards never dial on it.
ChatCommand? commandForCard(CardAction action, ChatPromptKind? card) =>
    switch ((action.kind, card)) {
      (_, null) => null,
      (CardActionKind.cancel, _) => const ChatCancel(),
      (
        CardActionKind.edit || CardActionKind.start,
        ChatPromptKind.confirm || ChatPromptKind.countdown,
      ) =>
        action.kind == CardActionKind.edit
            ? const ChatEdit()
            : const ChatStart(),
      (CardActionKind.save, ChatPromptKind.profile) => const ChatSave(),
      (CardActionKind.pick, ChatPromptKind.places) => ChatPick(action.index!),
      _ => null,
    };
