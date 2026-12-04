// SPEC-CHAT-003 AC-023 (REQ-023): the on-device word rules never grow. SPEC-INTENT-001 REQ-010 (AC-010a): the
// command table shrank to the exact commands (cancel 9, call 2, hang up 3) plus the approval notice the approval
// rules keep (OD-1 (A), SRV-002); everything else is the server's intent.
import 'dart:io';

import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_core/src/chat/chat_commands.dart'
    show chatCancelWords, chatPoliteTails;
import 'package:test/test.dart';

void main() {
  test('the exported word sets are unchanged', () {
    expect(chatCancelWords, {
      '취소',
      '취소해',
      '그만',
      '그만해',
      '안할래',
      '안걸래',
      '됐어',
      '하지마',
      '멈춰',
    });
    expect(chatPoliteTails, [
      '주세요',
      '해줘',
      '줄래',
      '해요',
      '할게',
      '할래',
      '하자',
      '요',
      '줘',
    ]);
    expect(kSpokenApprovePrefixes, ['네', '응', '좋아', '그래', '오케이']);
    expect(kSpokenApproveStems, ['승인', '승인해', '승인할게', '승인합니다', '승인이요']);
    expect(kSpokenApproveTails, ['요', '줘', '주세요']);
  });

  test('only the exact commands and the approval notice are left (SPEC-INTENT-001 AC-010a)', () {
    final code = File('lib/src/chat/chat_commands.dart').readAsStringSync();
    for (final gone in [
      '_edit',
      '_save',
      '_filler',
      '_trust',
      '_ordinalWords',
      '_ordinalTails',
      '_nameTails',
    ]) {
      expect(code, isNot(contains('const $gone ')), reason: gone);
      expect(RegExp('\\b$gone\\b').hasMatch(code), isFalse, reason: gone);
    }
    const confirm = ChatPrompt(
      kind: ChatPromptKind.confirm,
      sending: false,
      generation: 0,
    );
    const places = ChatPrompt(
      kind: ChatPromptKind.places,
      sending: false,
      generation: 0,
      candidates: [
        ChatCandidate(name: 'A식당', callable: true),
        ChatCandidate(name: 'B식당', callable: true),
      ],
    );
    // The commands left on the device.
    for (final word in chatCancelWords) {
      expect(chatCommandFor(word, confirm), isA<ChatCancel>(), reason: word);
    }
    for (final word in ['걸어', '지금 걸어']) {
      expect(chatCommandFor(word, confirm), isA<ChatStart>(), reason: word);
    }
    for (final word in ['끊어', '통화 끊어', '전화 끊어']) {
      expect(
        chatCommandFor(word, confirm),
        isA<ChatAsk>().having((a) => a.reason, 'r', ChatAskReason.hangUp),
        reason: word,
      );
    }
    // SPEC-SRV-002 REQ-012: the approval notice is the fallback path's only (old server, network error).
    for (final word in ['승인', '승인해', '거절', '거절해']) {
      expect(
        chatCommandFor(word, null),
        isA<ChatAsk>().having((a) => a.reason, 'r', ChatAskReason.approval),
        reason: word,
      );
      expect(
        fallbackApprovalNotice(word),
        isA<ChatAsk>().having((a) => a.reason, 'r', ChatAskReason.approval),
        reason: word,
      );
      expect(
        chatCommandFor(word, null, serverAnswersApproval: true),
        isA<NotACommand>(),
        reason: word,
      );
    }
    // The words that went to the server.
    for (final word in [
      '수정',
      '고쳐',
      '응 걸어',
      '전화해',
      '이대로 해',
      '시작',
      '저장',
      '계속',
      '좋아',
      '네',
      '확인했어요',
      '확인',
    ]) {
      expect(chatCommandFor(word, confirm), isA<NotACommand>(), reason: word);
    }
    for (final word in ['두 번째 거', '첫번째', '마지막', 'A식당', 'B식당으로', '2번']) {
      expect(chatCommandFor(word, places), isA<NotACommand>(), reason: word);
    }
    expect(chatCommandFor('좋아', null), isA<NotACommand>());
    expect(
      chatCommandFor('취소', null),
      isA<ChatAsk>().having((a) => a.reason, 'r', ChatAskReason.nothingPending),
    );
  });

  test('new follow-up sentences are not new commands', () {
    for (final sentence in ['다시 걸어 줘', '조건 바꿔서 다시', '알림 꺼 줘', '내 알림 보여 줘']) {
      expect(
        chatCommandFor(sentence, null),
        isA<NotACommand>(),
        reason: sentence,
      );
      expect(deviceApprovalCommandFor(sentence), isNull, reason: sentence);
    }
  });

  test(
    'reminder sentences without a repeat stay outside the reminder rule',
    () {
      expect(reminderDraftFor('알림 꺼 줘'), isNull);
      expect(reminderDraftFor('내 알림 보여 줘'), isNull);
      expect(reminderDraftFor('다시 걸어 줘'), isNull);
    },
  );
}
