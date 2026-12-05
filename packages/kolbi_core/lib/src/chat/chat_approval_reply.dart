import 'package:meta/meta.dart';

import '../models/call_models.dart';
import '../models/intake_models.dart';
import 'chat_approval.dart';
import 'chat_retention.dart' show maskCardNumbersForDisplay;

// SPEC-SRV-002 design.md §5.3: what the app does with the AI's reading of a sentence typed while an approval card
// holds the slot. Pure; the screen sends nothing unless this says so, and every input is the value when the answer
// arrived (audit 3 P5).

/// What the screen does with one `approval_reply` answer.
@immutable
sealed class ApprovalReplyAction {
  const ApprovalReplyAction();
}

/// Approve by the spoken-approval path (read-back line), `via: "ai"`, never a comment.
final class ApprovalReplyApprove extends ApprovalReplyAction {
  const ApprovalReplyApprove();
}

/// Reject, `via: "ai"`, never a comment.
final class ApprovalReplyReject extends ApprovalReplyAction {
  const ApprovalReplyReject();
}

/// Put the sentence, as typed, at the end of the condition field (the screen handles a full field).
final class ApprovalReplyCondition extends ApprovalReplyAction {
  const ApprovalReplyCondition();
}

/// Say [text] (memory only); with [restore] the sentence goes back into the input.
final class ApprovalReplySay extends ApprovalReplyAction {
  const ApprovalReplySay(this.text, {this.restore = false});

  final String text;
  final bool restore;
}

/// Drop the answer; say [text] when there is one (the head changed).
final class ApprovalReplyDrop extends ApprovalReplyAction {
  const ApprovalReplyDrop([this.text]);

  final String? text;
}

/// SPEC-SRV-002 REQ-008/009 sentences.
abstract final class ApprovalReplyText {
  static const money = '돈이 걸린 승인은 [승인] 버튼으로 확정해 주세요';
  static const personalInfo = '개인 정보를 알려 주는 승인은 [승인] 버튼으로 확정해 주세요';
  static const condition = '조건을 붙여 보내려면 [승인]이나 [거절]을 눌러 주세요';
  static const pressApprove = '승인하려면 카드의 [승인]을 눌러 주세요';
  static const useButtons = '승인 요청에는 카드의 [승인]이나 [거절]로 답해 주세요';
  static const askBack = '승인 요청에는 [거절]이나 [승인]으로 답해 주세요';
  static const answerFirst = '승인 요청에 먼저 답해 주세요';
  static const checkCard = '카드의 내용을 확인해 주세요';
  static const headChanged = '새 승인 요청이 왔어요. 카드를 확인하고 다시 말해 주세요';
  static const hangUp = '통화를 끊으려면 [통화 끊기]를 눌러 주세요';
  static const checking = '확인하고 있어요';
  static const stillChecking = '앞 문장을 확인하고 있어요';
}

/// OD-3 (A) thresholds; re-set by the owner's `--live --task intent` run.
const kAiApproveConfidence = 0.85;
const kAiRejectConfidence = 0.8;

final _questionMark = RegExp('[?？]');

// @MX:ANCHOR: [AUTO] The only gate between an AI reading and an approval or rejection sent to a live call.
// @MX:REASON: OD-3 (A): AI approval only for booking_confirm or an amount-free other, 0.85, no question mark, an
// empty condition field never filled by AI for this approval, the same head and spokenApproveGate; never from an
// attachment reading or an empty sentence. test/chat_approval_reply_test.dart pins the table.
// @MX:SPEC: SPEC-SRV-002 REQ-008
/// What to do with one answer for the approval card, from the values at the moment the answer arrived.
ApprovalReplyAction approvalReplyActionFor({
  required ChatIntent intent,
  required ApprovalReplyDecision? decision,
  required double confidence,
  required String sentence,
  required ApprovalKind? kind,
  required int? amountWon,
  required String sentForApprovalId,
  required String? headApprovalId,
  required SpokenApproveGate gate,
  required bool busy,
  required String condition,
  required bool aiConditionUsed,
  required bool fromAttachment,
  bool pressedSince = false,
  String? reply,
}) {
  // REQ-009: a changed, gone or answered head drops the answer; only a new head is told.
  if (headApprovalId == null || pressedSince) return const ApprovalReplyDrop();
  if (headApprovalId != sentForApprovalId) {
    return const ApprovalReplyDrop(ApprovalReplyText.headChanged);
  }
  // REQ-007 last sentence / audit 3 P1: an attachment reading never answers the approval.
  if (fromAttachment)
    return const ApprovalReplySay(ApprovalReplyText.useButtons);
  if (intent == ChatIntent.callHangup) {
    return const ApprovalReplySay(ApprovalReplyText.hangUp);
  }
  if (intent != ChatIntent.approvalReply || decision == null) {
    return const ApprovalReplySay(ApprovalReplyText.answerFirst, restore: true);
  }
  final spoken = sentence.trim().isNotEmpty;
  final conditioned = condition.trim().isNotEmpty || aiConditionUsed;
  switch (decision) {
    case ApprovalReplyDecision.approve:
      if (!spoken) return const ApprovalReplySay(ApprovalReplyText.useButtons);
      if ((kind?.needsButton ?? false) || amountWon != null) {
        return const ApprovalReplySay(ApprovalReplyText.money);
      }
      if (kind == ApprovalKind.personalInfo) {
        return const ApprovalReplySay(ApprovalReplyText.personalInfo);
      }
      if (conditioned)
        return const ApprovalReplySay(ApprovalReplyText.condition);
      final allowedKind =
          kind == ApprovalKind.bookingConfirm || kind == ApprovalKind.other;
      if (!allowedKind ||
          confidence < kAiApproveConfidence ||
          _questionMark.hasMatch(sentence)) {
        return const ApprovalReplySay(ApprovalReplyText.pressApprove);
      }
      if (gate != SpokenApproveGate.allowed) {
        return ApprovalReplySay(gate.text ?? ApprovalReplyText.pressApprove);
      }
      if (busy) return ApprovalReplySay(SpokenApproveGate.busy.text!);
      return const ApprovalReplyApprove();
    case ApprovalReplyDecision.reject:
      if (!spoken) return const ApprovalReplySay(ApprovalReplyText.useButtons);
      if (conditioned)
        return const ApprovalReplySay(ApprovalReplyText.condition);
      if (confidence < kAiRejectConfidence) {
        return const ApprovalReplySay(ApprovalReplyText.askBack);
      }
      if (busy) return ApprovalReplySay(SpokenApproveGate.busy.text!);
      return const ApprovalReplyReject();
    case ApprovalReplyDecision.condition:
      return spoken
          ? const ApprovalReplyCondition()
          : const ApprovalReplySay(ApprovalReplyText.useButtons);
    case ApprovalReplyDecision.question:
      final text = reply?.trim();
      return ApprovalReplySay(
        text == null || text.isEmpty
            ? ApprovalReplyText.checkCard
            : maskCardNumbersForDisplay(text),
      );
    case ApprovalReplyDecision.other:
      return const ApprovalReplySay(
        ApprovalReplyText.answerFirst,
        restore: true,
      );
  }
}
