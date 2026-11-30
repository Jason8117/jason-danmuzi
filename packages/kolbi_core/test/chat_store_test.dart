// SPEC-CHAT-004 M1: masking (AC-004), retention and Seoul days (AC-007, AC-008, AC-012), caps (AC-006), the
// record read rules (AC-005), export/import (AC-014) and the port suite on the memory adapter (AC-015).
import 'dart:convert';

import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

import 'support/conversation_store_contract.dart';

void main() {
  group('maskForStorage (AC-004)', () {
    const masked = '••••';
    const rows = <(String, String)>[
      ('4111 1111 1111 1111', masked),
      ('4111-1111-1111-1111', masked),
      ('4111 1111 1111 1111 1228', masked),
      ('4111-1111-1111-1111 12 28 123', masked),
      ('4111  1111  1111  1111', masked),
      ('4111.1111.1111.1111', masked),
      ('4111/1111/1111/1111', masked),
      ('４１１１ １１１１ １１１１ １１１１', masked),
      ('010-1234-5678 02-123-4567', masked),
      ('010-1234-5678', '010-1234-5678'),
      ('02-123-4567', '02-123-4567'),
      ('123456789012', '123456789012'),
      ('2026.11.29 19:00', '2026.11.29 19:00'),
      ('카드 4111111111111111로 결제', '카드 ••••로 결제'),
      ('４１１１－１１１１－１１１１－１１１１', masked),
      ('2026-11-29 19:00', '2026-11-29 19:00'),
      ('2026.11.29 - 2026.12.01', masked),
      ('010-1234-5678, 010-9876-5432', '010-1234-5678, 010-9876-5432'),
      ('15000 20000 30000', masked),
      // SPEC-CHAT-002 AC-016 (OD-10 (B)): underscores join too.
      ('4111_1111_1111_1111', masked),
    ];
    for (final (input, expected) in rows) {
      test(input, () => expect(maskForStorage(input), expected));
    }
    test('the other separators: – — − ·', () {
      for (final sep in ['–', '—', '−', '·']) {
        expect(
          maskForStorage('4111${sep}1111${sep}1111${sep}1111'),
          masked,
          reason: sep,
        );
      }
    });
  });

  group('retention (AC-007, AC-008)', () {
    test('parse: no value and unknown values read as 30 days', () {
      expect(ChatRetention.parse(null), ChatRetention.days30);
      expect(ChatRetention.parse('abc'), ChatRetention.days30);
      expect(ChatRetention.parse('7d'), ChatRetention.days7);
      expect(ChatRetention.parse('90d'), ChatRetention.days90);
      expect(ChatRetention.parse('forever'), ChatRetention.forever);
      expect(
        [for (final r in ChatRetention.values) r.key],
        ['7d', '30d', '90d', 'forever'],
      );
    });

    test('entriesToKeep: older than the retention goes; future and "until deleted" stay', () {
      final now = DateTime.utc(2026, 11, 29, 3);
      UserSaid at(String id, Duration ago) => UserSaid(
        id: id,
        createdAt: now.subtract(ago),
        text: id,
        spoken: false,
      );
      final entries = [
        at('d400', const Duration(days: 400)),
        at('d31', const Duration(days: 31)),
        at('d29', const Duration(days: 29)),
        at('d8', const Duration(days: 8)),
        at('future', const Duration(days: -1)),
      ];
      List<String> keep(ChatRetention r) => [
        for (final e in entriesToKeep(entries, now, r)) e.id,
      ];
      expect(keep(ChatRetention.days30), ['d29', 'd8', 'future']);
      expect(keep(ChatRetention.days7), ['future']);
      expect(keep(ChatRetention.days90), ['d31', 'd29', 'd8', 'future']);
      expect(keep(ChatRetention.forever), [
        'd400',
        'd31',
        'd29',
        'd8',
        'future',
      ]);
    });
  });

  group('Seoul days (AC-012)', () {
    test('the day boundary is Seoul midnight, whatever the device zone', () {
      final e2359 = DateTime.utc(2026, 11, 28, 14, 59); // 11-28 23:59 in Seoul
      final e0000 = DateTime.utc(2026, 11, 28, 15); // 11-29 00:00 in Seoul
      final e1500 = DateTime.utc(2026, 11, 29, 6); // 11-29 15:00 in Seoul
      expect(chatDayOf(e2359), DateTime.utc(2026, 11, 28));
      expect(chatDayOf(e0000), DateTime.utc(2026, 11, 29));
      expect(chatDayOf(e1500.toLocal()), DateTime.utc(2026, 11, 29));
      final entries = [
        for (final (id, t) in [('a', e2359), ('b', e0000), ('c', e1500)])
          UserSaid(id: id, createdAt: t, text: id, spoken: false),
      ];
      expect(
        [
          for (final e in entriesOnDay(entries, DateTime.utc(2026, 11, 29)))
            e.id,
        ],
        ['b', 'c'],
      );
    });

    test('labels: this year without the year, another year with it', () {
      final now = DateTime.utc(2026, 11, 29, 6);
      expect(chatDayLabel(DateTime.utc(2026, 11, 28), now), '11월 28일 토요일');
      expect(chatDayLabel(DateTime.utc(2026, 11, 29), now), '11월 29일 일요일');
      expect(
        chatDayLabel(DateTime.utc(2025, 12, 31), now),
        '2025년 12월 31일 수요일',
      );
      expect(chatDayShortLabel(DateTime.utc(2026, 11, 29)), '11월 29일');
    });
  });

  group('record read rules (AC-005)', () {
    String record(Object? version, Object? entries) => jsonEncode({
      'schemaVersion': version,
      'profileId': 'p1',
      'entries': entries,
    });
    final at = DateTime.utc(2026, 11, 29);
    final a = UserSaid(id: 'a', createdAt: at, text: '하나', spoken: false);
    final b = AssistantSaid(id: 'b', createdAt: at, text: '둘');

    test('nothing stored', () {
      final read = decodeChatRecord(null);
      expect(read.state, ChatRecordState.none);
      expect(read.entries, isEmpty);
    });

    test('broken records read as empty and writable', () {
      for (final raw in [
        '{oops',
        '[]',
        jsonEncode({'entries': <Object>[]}),
        record('1', [a.toJson()]),
        record(0, [a.toJson()]),
        record(1.5, [a.toJson()]),
        record(1, 'not a list'),
      ]) {
        final read = decodeChatRecord(raw);
        expect(read.state, ChatRecordState.broken, reason: raw);
        expect(read.entries, isEmpty, reason: raw);
      }
    });

    test('a higher version is hidden, never read', () {
      final read = decodeChatRecord(record(2, [a.toJson()]));
      expect(read.state, ChatRecordState.newer);
      expect(read.entries, isEmpty);
    });

    test('version 1 keeps the known entries and skips unknown kinds and broken fields', () {
      final read = decodeChatRecord(
        record(1, [
          a.toJson(),
          {...a.toJson(), 'id': 'u', 'kind': 'voiceNote'},
          {...b.toJson(), 'payload': 'oops'},
          'not a map',
          b.toJson(),
        ]),
      );
      expect(read.state, ChatRecordState.current);
      expect(read.entries, [a, b]);
    });

    test('encode writes version 1, the profile and the entries', () {
      final raw = encodeChatRecord('p1', [a, b]);
      final json = jsonDecode(raw) as Map<String, Object?>;
      expect(json['schemaVersion'], 1);
      expect(json['profileId'], 'p1');
      expect(decodeChatRecord(raw).entries, [a, b]);
    });

    test('limitForStorage drops the oldest beyond 1,000 entries or 256KB', () {
      final many = [
        for (var i = 0; i < 1005; i++)
          UserSaid(id: 'e$i', createdAt: at, text: '$i', spoken: false),
      ];
      final kept = limitForStorage(many, profileId: 'p1');
      expect(kept.length, chatEntryLimit);
      expect(kept.first.id, 'e5');
      final big = [
        for (var i = 0; i < 60; i++)
          UserSaid(id: 'e$i', createdAt: at, text: '가' * 1900, spoken: false),
      ];
      final fit = limitForStorage(big, profileId: 'p1');
      expect(
        utf8.encode(encodeChatRecord('p1', fit)).length <= chatRecordByteLimit,
        true,
      );
      expect(
        utf8.encode(encodeChatRecord('p1', [...fit.take(1), ...fit])).length >
            chatRecordByteLimit,
        true,
        reason: 'only as many dropped as needed',
      );
      expect(fit.last.id, 'e59');
    });
  });

  group('archive (AC-014)', () {
    test('toJson and fromJson round-trip; anything else is refused', () {
      const archive = ChatArchive(
        schemaVersion: 1,
        profileId: 'p1',
        entries: [],
      );
      expect(ChatArchive.fromJson(archive.toJson())?.profileId, 'p1');
      expect(ChatArchive.fromJson({'schemaVersion': 1}), isNull);
    });
  });

  group('memory adapter port suite (AC-015)', () {
    conversationStoreContract(
      name: 'MemoryConversationStore',
      make: () => MemoryConversationStore(profileId: 'p1'),
      test: test,
      expect: expect,
    );

    test('the memory adapter never hides a newer record', () {
      expect(MemoryConversationStore().hiddenNewerRecord, false);
    });
  });

  // SPEC-CHAT-002 AC-015 (OD-9 (A), design.md §3.4): only card-number-like runs are hidden on the cards.
  group('maskCardNumbersForDisplay (SPEC-CHAT-002 AC-015)', () {
    const rows = <(String, String)>[
      ('카드 4111 1111 1111 1111로 결제', '카드 ••••로 결제'),
      ('카드 4111-1111-1111-1111 결제', '카드 •••• 결제'),
      ('4111_1111_1111_1111', '••••'),
      ('4111 1111 1111 1111 1228', '••••'),
      ('４１１１ １１１１ １１１１ １１１１', '••••'),
      ('2026.11.29 - 2026.12.01 예약', '2026.11.29 - 2026.12.01 예약'),
      ('010-1234-5678 02-123-4567로 연락', '010-1234-5678 02-123-4567로 연락'),
      ('7시에 2명, 010-1234-5678로 연락', '7시에 2명, 010-1234-5678로 연락'),
      ('2026.11.29 4111111111111111', '2026.11.29 ••••'),
      ('2026.11.29 19:00', '2026.11.29 19:00'),
      ('123456789012', '123456789012'),
      ('15000 20000 30000', '••••'),
    ];
    for (final (input, expected) in rows) {
      test(input, () => expect(maskCardNumbersForDisplay(input), expected));
    }
    test('the table has the 12 rows of design.md §3.4', () {
      expect(rows.length, 12);
    });
  });
}
