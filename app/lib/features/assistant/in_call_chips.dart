import 'package:kolbi_core/kolbi_core.dart';

// SPEC-SRV-002 REQ-006 (design.md §5.2): the in-call guidance sentences. Screen memory except [guidanceSentText],
// the only one stored (REQ-011). No text rules: what a sentence means is the server AI's.

/// "통화에 이렇게 전할까요? “…”" (memory only).
String guidanceAskText(String sentence) => '통화에 이렇게 전할까요? “$sentence”';

const guidanceChoiceText = '통화에 전할까요, 새 부탁으로 할까요?';
const callHangupText = '통화를 끊으려면 [통화 끊기]를 눌러 주세요';

/// Stored after [통화에 전하기] went through (no note text, REQ-011).
const guidanceSentText = '통화에 전했어요';
const guidanceQueuedText = '통화가 연결되면 전할게요';

const guidanceEndedText = '통화가 이미 끝났어요';
const guidanceNotDeliverableText = '지금은 통화에 전할 수 없어요';
const guidanceLimitText = '이번 통화에는 지시를 더 보낼 수 없어요';
const guidanceFailedText = '통화에 전하지 못했어요. 다시 눌러 주세요';

/// REQ-006: the sentence for a failed [통화에 전하기]; only a network error keeps the chips for another press.
({String text, bool retry}) guidanceFailure(Object error) => switch (error) {
  ApiException(code: 'not_in_call') => (text: guidanceEndedText, retry: false),
  ApiException(code: 'not_deliverable') => (
    text: guidanceNotDeliverableText,
    retry: false,
  ),
  ApiException(code: 'guidance_limit') => (
    text: guidanceLimitText,
    retry: false,
  ),
  _ => (text: guidanceFailedText, retry: true),
};
