// SPEC-SCHED-001 AC-024: shallow, deterministic matching; the AI names the queries.
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

DeviceContact c(String name, [List<String> phones = const ['010-1111-2222']]) =>
    DeviceContact(displayName: name, phones: phones);

List<String> names(List<ContactCandidate> list) => [
  for (final x in list) x.displayName,
];

void main() {
  test('exact match first, then containment', () {
    final result = matchContacts(
      ['엄마'],
      [
        c('우리엄마', ['010-3333-0003']),
        c('엄마(회사)', ['02-555-6666']),
        c('엄마', ['010-3333-0001']),
      ],
    );
    expect(names(result), ['엄마', '우리엄마', '엄마(회사)']);
  });

  test('case and spaces are ignored', () {
    expect(names(matchContacts(['Danmuzi'], [c('danmuzi kim')])), [
      'danmuzi kim',
    ]);
    expect(names(matchContacts(['단 무지'], [c('단무지')])), ['단무지']);
  });

  test('a one-letter query matches equal names only', () {
    expect(
      names(
        matchContacts(
          ['엄'],
          [
            c('엄마', ['010-3333-0001']),
            c('엄', ['010-3333-0002']),
          ],
        ),
      ),
      ['엄'],
    );
    expect(
      matchContacts(
        ['김'],
        [
          for (var i = 0; i < 10; i++) c('김철수$i', ['010-3333-000$i']),
        ],
      ),
      isEmpty,
    );
  });

  test('the same number saved twice is one candidate', () {
    final result = matchContacts(
      ['엄마', '어머니'],
      [
        c('어머니', ['010-1111-2222']),
        c('어머니', ['01011112222']),
      ],
    );
    expect(result, hasLength(1));
  });

  test('at most five', () {
    final result = matchContacts(
      ['친구'],
      [
        for (var i = 1; i <= 8; i++) c('친구$i', ['010-3333-000$i']),
      ],
    );
    expect(result, hasLength(5));
  });

  test('no titles resolved on the device', () {
    expect(matchContacts(['엄마'], [c('모친')]), isEmpty);
  });

  test(
    'a mobile number is preferred; contacts without numbers are skipped',
    () {
      final result = matchContacts(
        ['엄마'],
        [
          c('엄마', ['02-555-6666', '010-3333-4444']),
          c('엄마2', const []),
        ],
      );
      expect(result.single.phone, '010-3333-4444');
    },
  );

  test('maskPhoneMiddle hides the middle digits', () {
    expect(maskPhoneMiddle('010-1234-5678'), '010-••••-5678');
    expect(maskPhoneMiddle('+82 10-1234-5678'), '010-••••-5678');
    expect(maskPhoneMiddle('02-555-6666'), '02-••••-6666');
  });
}
