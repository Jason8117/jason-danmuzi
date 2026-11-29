// SPEC-ROUTINE-001 AC-017 / REQ-017 (design.md D10): reminder requests to the assistant.
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

void main() {
  test('reminder request vectors', () {
    // (sentence, freq, weekdays, dayOfMonth, time, title); freq null = no draft.
    const vectors = <(String, RoutineFreq?, List<int>, int?, String, String)>[
      (
        '○○앱 출석체크 매일 밤 9시에 알려 줘',
        RoutineFreq.daily,
        [],
        null,
        '21:00',
        '○○앱 출석체크',
      ),
      (
        '매주 월수금 아침 7시 반에 운동 알려줘',
        RoutineFreq.weekly,
        [1, 3, 5],
        null,
        '07:30',
        '운동',
      ),
      ('매달 25일 관리비 확인 알림', RoutineFreq.monthly, [], 25, '09:00', '관리비 확인'),
      (
        '평일 오후 6시에 퇴근 알려 주세요',
        RoutineFreq.weekly,
        [1, 2, 3, 4, 5],
        null,
        '18:00',
        '퇴근',
      ),
      (
        '주말마다 10시에 분리수거 챙겨 줘',
        RoutineFreq.weekly,
        [6, 7],
        null,
        '10:00',
        '분리수거',
      ),
      ('매일 쿠폰 확인 알려 줘', RoutineFreq.daily, [], null, '09:00', '쿠폰 확인'),
      ('매달 25일에 관리사무소에 전화해서 관리비 물어봐 줘', null, [], null, '', ''),
      ('내일 오후 3시에 알려 줘', null, [], null, '', ''),
      ('강남역 근처 파스타집, 금요일 7시 2명 예약해 줘', null, [], null, '', ''),
      ('매일 밤 9시', null, [], null, '', ''),
      ('매일 밤 12시에 일기 알려 줘', RoutineFreq.daily, [], null, '00:00', '일기'),
      ('매일 낮 12시 약 챙겨 줘', RoutineFreq.daily, [], null, '12:00', '약'),
      ('매주 토일 아침 8시에 산책 알려 줘', RoutineFreq.weekly, [6, 7], null, '08:00', '산책'),
      ('매주 수금 정리 알려 줘', RoutineFreq.weekly, [1], null, '09:00', '수금 정리'),
      ('매일 저녁 7시 반찬 만들기 알려 줘', RoutineFreq.daily, [], null, '19:00', '반찬 만들기'),
      ('매일 밤 2시에 약 알려 줘', RoutineFreq.daily, [], null, '02:00', '약'),
    ];
    expect(vectors, hasLength(16));
    for (final (text, freq, days, day, time, title) in vectors) {
      final draft = reminderDraftFor(text);
      if (freq == null) {
        expect(draft, isNull, reason: text);
        continue;
      }
      expect(draft, isNotNull, reason: text);
      expect(draft!.schedule.freq, freq, reason: text);
      expect(draft.schedule.weekdays, days, reason: text);
      expect(draft.schedule.dayOfMonth, day, reason: text);
      expect(draft.schedule.time, time, reason: text);
      expect(draft.title, title, reason: text);
      expect(draft.openUrl, isNull, reason: text);
    }
  });

  test('titles are trimmed to 40 characters and never empty', () {
    expect(reminderDraftFor('매일 9시에 알려 줘')!.title, '반복 알림');
    final long = reminderDraftFor('매일 ${'가' * 50} 알려 줘')!;
    expect(long.title.length, 40);
    expect(reminderDraftFor('월요일마다 7시 30분에 회의 알려 줘')!.schedule.time, '07:30');
    expect(reminderDraftFor('월요일마다 7시 30분에 회의 알려 줘')!.schedule.weekdays, [1]);
    expect(reminderDraftFor('월요일마다 7시 30분에 회의 알려 줘')!.title, '회의');
  });
}
