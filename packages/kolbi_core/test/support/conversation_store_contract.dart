// SPEC-CHAT-004 REQ-015 / AC-015: one port test suite every ConversationStore runs (the memory adapter in
// kolbi_core, the device adapter in the app). It takes `test` and `expect` as arguments so it needs no test
// package of its own and both `package:test` and `package:flutter_test` can drive it.
import 'dart:convert';

import 'package:kolbi_core/kolbi_core.dart';

typedef ContractTest = void Function(
  String description,
  dynamic Function() body,
);
typedef ContractExpect = void Function(
  dynamic actual,
  dynamic expected, {
  String? reason,
});

final contractNow = DateTime.utc(2026, 11, 29, 3);

UserSaid user(String id, String text, {DateTime? at}) =>
    UserSaid(id: id, createdAt: at ?? contractNow, text: text, spoken: false);

/// The port suite. [make] returns an empty store bound to the profile `p1`; [encodedSize] measures what the
/// store keeps (the device record's UTF-8 length; the memory adapter's equivalent record).
void conversationStoreContract({
  required String name,
  required ConversationStore Function() make,
  required ContractTest test,
  required ContractExpect expect,
}) {
  List<String> ids(ConversationStore s) => [for (final e in s.entries) e.id];

  test('$name: add, remove and removeMany one call at a time, in order', () {
    final s = make()
      ..add(user('a', '하나'))
      ..add(AssistantSaid(id: 'b', createdAt: contractNow, text: '둘'))
      ..add(user('c', '셋'))
      ..add(user('d', '넷'));
    expect(ids(s), ['a', 'b', 'c', 'd']);
    s.remove('b');
    s.remove('missing');
    expect(ids(s), ['a', 'c', 'd']);
    s.removeMany(['a', 'd', 'missing']);
    expect(ids(s), ['c']);
    s.clear();
    expect(s.entries, isEmptyList);
  });

  // SPEC-AGENT-001 REQ-014: a run's line is replaced in place, masked like add; a missing ID changes nothing.
  test('$name: update replaces an entry in place and masks it', () {
    final s = make()
      ..add(user('a', '하나'))
      ..add(user('b', '둘'))
      ..add(user('c', '셋'));
    s.update(user('b', '카드 4111111111111111'));
    s.update(user('missing', '없음'));
    expect(ids(s), ['a', 'b', 'c']);
    expect((s.entries[1] as UserSaid).text, '카드 ••••');
  });

  test(
    '$name: every stored string is masked, then cut to 2,000 characters',
    () {
      final s = make()
        ..add(user('a', '카드 4111111111111111로 결제'))
        ..add(
          AssistantSaid(
            id: 'b',
            createdAt: contractNow,
            text: '번호 4111 1111 1111 1111',
          ),
        )
        ..add(
          Summary.started(
            id: 'c',
            createdAt: contractNow,
            targetName: '가게 4111-1111-1111-1111',
          ),
        )
        ..add(
          ChatTaskStatus(
            id: 'd',
            createdAt: contractNow,
            taskId: 't-1',
            targetName: '4111111111111111 상회',
          ),
        )
        ..add(user('e', '가' * 3000))
        ..add(user('f', '${'나' * 1990}4111111111111111'));
      final e = s.entries;
      expect((e[0] as UserSaid).text, '카드 ••••로 결제');
      expect((e[1] as AssistantSaid).text, '번호 ••••');
      expect((e[2] as Summary).targetName, '가게 ••••');
      expect((e[3] as ChatTaskStatus).targetName, '•••• 상회');
      expect((e[3] as ChatTaskStatus).taskId, 't-1');
      expect((e[4] as UserSaid).text.runes.length, chatTextLimit);
      final last = (e[5] as UserSaid).text;
      expect(
        last.endsWith('••••'),
        true,
        reason: last.substring(last.length - 8),
      );
      expect(RegExp(r'\d').hasMatch(last), false, reason: 'masked before cut');
    },
  );

  test('$name: at most 1,000 entries, the oldest goes first', () {
    final s = make();
    for (var i = 0; i < chatEntryLimit; i++) {
      s.add(user('e$i', '말 $i'));
    }
    expect(s.entries.length, chatEntryLimit);
    s.add(user('new', '하나 더'));
    expect(s.entries.length, chatEntryLimit);
    expect(s.entries.first.id, 'e1');
    expect(s.entries.last.id, 'new');
  });

  test('$name: the record stays within 256KB, the oldest goes first', () {
    final s = make();
    for (var i = 0; i < 60; i++) {
      s.add(user('e$i', '가' * 1900));
    }
    final size = utf8.encode(jsonEncode(s.exportAll().toJson())).length;
    expect(size <= chatRecordByteLimit, true, reason: '$size');
    expect(s.entries.last.id, 'e59');
    expect(s.entries.first.id == 'e0', false, reason: 'oldest dropped');
  });

  test(
    '$name: purge keeps what is inside the retention and anything from the future',
    () {
      final s = make()
        ..add(
          user(
            'old',
            '8일 전',
            at: contractNow.subtract(const Duration(days: 8)),
          ),
        )
        ..add(
          user(
            'recent',
            '6일 전',
            at: contractNow.subtract(const Duration(days: 6)),
          ),
        )
        ..add(
          user('future', '내일', at: contractNow.add(const Duration(days: 1))),
        );
      expect(s.purge(contractNow, ChatRetention.forever), false);
      expect(ids(s), ['old', 'recent', 'future']);
      expect(s.purge(contractNow, ChatRetention.days7), true);
      expect(ids(s), ['recent', 'future']);
      expect(s.purge(contractNow, ChatRetention.days7), false);
    },
  );

  test('$name: export carries schema version 1, the profile and UTC times', () {
    final s = make()..add(user('a', '하나', at: DateTime(2026, 11, 29, 10)));
    final archive = s.exportAll();
    expect(archive.schemaVersion, 1);
    expect(archive.profileId, 'p1');
    expect(
      (archive.entries.single['createdAt']! as String).endsWith('Z'),
      true,
    );
  });

  test(
    '$name: import round-trips, skips known IDs, rebinds the profile, refuses other versions',
    () {
      final source = make();
      for (var i = 1; i <= 5; i++) {
        source.add(
          user('e$i', '말 $i', at: contractNow.subtract(Duration(days: 6 - i))),
        );
      }
      final archive = source.exportAll();
      final target = make();
      expect(
        target.importAll(
          archive,
          now: contractNow,
          retention: ChatRetention.days30,
        ),
        true,
      );
      expect(ids(target), ['e1', 'e2', 'e3', 'e4', 'e5']);
      expect(
        target.importAll(
          archive,
          now: contractNow,
          retention: ChatRetention.days30,
        ),
        true,
      );
      expect(ids(target).length, 5);

      final other = ChatArchive(
        schemaVersion: 1,
        profileId: 'someone-else',
        entries: [user('x', '다른 기기').toJson()],
      );
      expect(
        target.importAll(
          other,
          now: contractNow,
          retention: ChatRetention.days30,
        ),
        true,
      );
      expect(ids(target).last, 'x');
      expect(target.exportAll().profileId, 'p1');

      final newer = ChatArchive(
        schemaVersion: 2,
        profileId: 'p1',
        entries: [user('y', '새 버전').toJson()],
      );
      expect(
        target.importAll(
          newer,
          now: contractNow,
          retention: ChatRetention.days30,
        ),
        false,
      );
      expect(ids(target).contains('y'), false);
    },
  );

  test(
    '$name: import merges by time, drops unknown kinds, masks and applies the retention',
    () {
      DateTime ago(int days) => contractNow.subtract(Duration(days: days));
      final s = make()
        ..add(user('d5', '5일 전', at: ago(5)))
        ..add(user('d3', '3일 전', at: ago(3)))
        ..add(user('d1', '1일 전', at: ago(1)));
      final archive = ChatArchive(
        schemaVersion: 1,
        profileId: 'p1',
        entries: [
          user('d4', '카드 4111111111111111', at: ago(4)).toJson(),
          user('d2', '2일 전', at: ago(2)).toJson(),
          {...user('u', '모름', at: ago(2)).toJson(), 'kind': 'voiceNote'},
          user('d9', '9일 전', at: ago(9)).toJson(),
        ],
      );
      expect(
        s.importAll(archive, now: contractNow, retention: ChatRetention.days7),
        true,
      );
      expect(ids(s), ['d5', 'd4', 'd3', 'd2', 'd1']);
      expect((s.entries[1] as UserSaid).text, '카드 ••••');
    },
  );
}

const isEmptyList = <StoredChatEntry>[];
