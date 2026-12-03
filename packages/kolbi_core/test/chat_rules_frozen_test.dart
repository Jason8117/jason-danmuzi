// SPEC-CHAT-003 AC-023 (REQ-023): the three on-device word rules stay exactly as they are; their meaning moves
// to the server intent (SRV-002), so this SPEC adds no word and no sentence to them.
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

  test('new follow-up sentences are not new commands', () {
    for (final sentence in ['다시 걸어 줘', '조건 바꿔서 다시', '알림 꺼 줘', '내 알림 보여 줘']) {
      expect(
        chatCommandFor(sentence, null),
        isA<NotACommand>(),
        reason: sentence,
      );
      expect(
        chatApprovalCommandFor(sentence),
        isA<NotApprovalCommand>(),
        reason: sentence,
      );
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
