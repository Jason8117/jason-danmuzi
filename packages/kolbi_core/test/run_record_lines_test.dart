// SPEC-WEB-001 screen check 1 (finding 8): the record sheet's lines — no line twice in a row, the status in Korean.
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

RunRecord rec(
  String at,
  String actor,
  String text, {
  String type = 'tool_result',
  String? stepId,
}) => RunRecord.fromJson({
  'at': at,
  'actor': actor,
  'type': type,
  'text': text,
  'stepId': ?stepId,
});

void main() {
  group('runRecordLines', () {
    test('the server line and the AI line with the same text for one step show once (the AI line)', () {
      final lines = runRecordLines([
        rec(
          '2026-12-06T05:00:02Z',
          'ai',
          '가격 알아보기',
          type: 'tool_called',
          stepId: 's1',
        ),
        rec(
          '2026-12-06T05:00:01Z',
          'system',
          '가격 알아보기',
          type: 'step_started',
          stepId: 's1',
        ),
        rec('2026-12-06T05:00:03Z', 'ai', '끝났어요.', stepId: 's1'),
        rec(
          '2026-12-06T05:00:04Z',
          'system',
          '가격 알아보기',
          type: 'step_started',
          stepId: 's2',
        ),
        rec(
          '2026-12-06T05:00:05Z',
          'ai',
          '가격 알아보기',
          type: 'tool_called',
          stepId: 's2',
        ),
        rec('2026-12-06T05:00:06Z', 'ai', '끝났어요.', stepId: 's2'),
      ]);
      expect(
        [for (final l in lines) '${l.actor.label}:${l.text}'],
        ['AI가 함:가격 알아보기', 'AI가 함:끝났어요.', 'AI가 함:가격 알아보기', 'AI가 함:끝났어요.'],
      );
    });

    test('stored records (no step id) drop the same pair too; two lines from the same actor stay', () {
      final lines = runRecordLines([
        rec('2026-12-06T05:00:01Z', 'system', '읽기'),
        rec('2026-12-06T05:00:02Z', 'ai', '읽기'),
        rec('2026-12-06T05:00:03Z', 'ai', '끝났어요.'),
        rec('2026-12-06T05:00:04Z', 'ai', '끝났어요.'),
      ]);
      expect([for (final l in lines) l.text], ['읽기', '끝났어요.', '끝났어요.']);
    });

    test('an English status word from an older server reads in Korean', () {
      final lines = runRecordLines([
        rec(
          '2026-12-06T05:00:01Z',
          'system',
          'completed',
          type: 'run_finished',
        ),
        rec(
          '2026-12-06T05:00:02Z',
          'system',
          'failed: robots_disallowed',
          type: 'run_finished',
        ),
        rec('2026-12-06T05:00:03Z', 'system', 'refused'),
        rec('2026-12-06T05:00:04Z', 'system', 'idle_timeout'),
        rec('2026-12-06T05:00:05Z', 'ai', 'completed'),
        rec(
          '2026-12-06T05:00:06Z',
          'system',
          'plan_invalid',
          type: 'plan_replanned',
        ),
        rec('2026-12-06T05:00:07Z', 'system', '다 마쳤어요.', type: 'run_finished'),
      ]);
      expect(
        [for (final l in lines) l.text],
        [
          '다 마쳤어요.',
          '마치지 못했어요.',
          '할 수 없는 부탁이라 멈췄어요.',
          '오래 답이 없어 멈췄어요.',
          'completed',
          '남은 단계를 다시 계획하지 못했어요.',
          '다 마쳤어요.',
        ],
      );
    });
  });
}
