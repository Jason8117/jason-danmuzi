import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

// SPEC-INTG-002 PR②a: the pure mail parts (design.md §2).

MailMessage _m(
  String id,
  DateTime at, {
  String body = '본문',
  MailAccountKind account = MailAccountKind.gmail,
}) => MailMessage(
  account: account,
  id: id,
  from: 'Hotel <a@hotel.test>',
  subject: '예약 $id',
  received: at,
  body: body,
);

MailReading _reading(List<MailItem> items) => MailReading(
  answer: '제주 호텔 예약은 하나예요. 문의 010-1234-5678',
  items: items,
  sources: [
    MailSource(
      account: 'Gmail',
      from: 'Hotel Jeju <book@hotel.test>',
      subject: '예약 확인 SECRET-SUBJECT',
      received: DateTime.utc(2026, 12, 10),
    ),
  ],
);

void main() {
  group('mailStateFor (AC-001)', () {
    test('web → unsupported; release without the switch → soon', () {
      expect(
        mailStateFor(
          supported: false,
          enabled: true,
          linked: true,
          lastCheck: GoogleCheck.ok,
        ),
        ConnectionStatus.unsupported,
      );
      expect(
        mailStateFor(
          supported: true,
          enabled: false,
          linked: false,
          lastCheck: GoogleCheck.none,
        ),
        ConnectionStatus.soon,
      );
    });

    test('not linked, failed check, connected', () {
      expect(
        mailStateFor(
          supported: true,
          enabled: true,
          linked: false,
          lastCheck: GoogleCheck.none,
        ),
        ConnectionStatus.notConnected,
      );
      expect(
        mailStateFor(
          supported: true,
          enabled: true,
          linked: true,
          lastCheck: GoogleCheck.failed,
        ),
        ConnectionStatus.needsReauth,
      );
      expect(
        mailStateFor(
          supported: true,
          enabled: true,
          linked: true,
          lastCheck: GoogleCheck.ok,
        ),
        ConnectionStatus.connected,
      );
    });

    test('Gmail sits in the Google group with the mail consent version', () {
      final gmail = connectionInfoOf(ConnectionId.gmail);
      expect(gmail.group, ConnectionGroup.google);
      expect(gmail.fixedState, isNull);
      expect(consentVersionFor(ConnectionId.gmail), mailConsentVersion);
      expect(gmail.sends.join(), contains('AI 제공자'));
    });
  });

  group('clampMailQuery (AC-008 a)', () {
    test('days 0 → 1 and 200 → 90, six keywords → five', () {
      expect(
        clampMailQuery(const MailQuery(keywords: ['a'], sinceDays: 0))
            .sinceDays,
        1,
      );
      expect(
        clampMailQuery(const MailQuery(keywords: ['a'], sinceDays: 200))
            .sinceDays,
        90,
      );
      expect(
        clampMailQuery(
          const MailQuery(
            keywords: ['a', 'b', 'c', 'd', 'e', 'f'],
            sinceDays: 30,
          ),
        ).keywords,
        ['a', 'b', 'c', 'd', 'e'],
      );
    });

    test('operators, exclusions, OR/AND and parentheses are removed', () {
      final q = clampMailQuery(
        const MailQuery(
          keywords: [
            '호텔 in:spam',
            'in:trash',
            'in:anywhere 예약',
            'label:work',
            '-in:inbox',
            'a OR b',
            '(제주)',
            'IS:unread',
          ],
          sinceDays: 30,
        ),
      );
      expect(q.keywords, ['호텔', '예약', 'a b', '제주']);
      expect(gmailQ(q), '호텔 예약 a b 제주 newer_than:30d');
    });

    test('an odd quote is dropped, a pair stays; 30 characters', () {
      final q = clampMailQuery(
        MailQuery(keywords: ['"제주 호텔', '"제주 호텔"', 'x' * 50], sinceDays: 7),
      );
      expect(q.keywords[0], '제주 호텔');
      expect(q.keywords[1], '"제주 호텔"');
      expect(q.keywords[2].length, 30);
    });
  });

  group('prepareMailBatch (AC-008 b, c)', () {
    test('Gmail 4 + Outlook 4 → newest 5, bodies cut and masked', () {
      final all = [
        for (var i = 0; i < 4; i++) _m('g$i', DateTime.utc(2026, 12, 1 + i)),
        for (var i = 0; i < 4; i++)
          _m(
            'o$i',
            DateTime.utc(2026, 12, 10 + i),
            account: MailAccountKind.outlook,
            body: '카드 1234567890123 ${'가' * 5000}',
          ),
      ];
      final batch = prepareMailBatch(all);
      expect(batch.map((m) => m.id), ['o3', 'o2', 'o1', 'o0', 'g3']);
      expect(batch.first.body.runes.length, mailBodyChars);
      expect(batch.first.body, isNot(contains('1234567890123')));
      expect(batch.first.body, contains('••••'));
    });

    test('over 16,000 in total → the last messages are cut first', () {
      final batch = prepareMailBatch([
        for (var i = 0; i < 5; i++)
          _m('m$i', DateTime.utc(2026, 12, 10 - i), body: '가' * 4000),
      ]);
      int total(MailMessage m) =>
          m.from.runes.length + m.subject.runes.length + m.body.runes.length;
      expect(batch.fold<int>(0, (s, m) => s + total(m)), mailBatchChars);
      expect(batch.first.body.runes.length, 4000);
      expect(batch.last.body.runes.length, lessThan(4000));
    });

    test('the request JSON has only the five fields', () {
      final json = _m('x', DateTime.utc(2026, 12, 1)).toRequestJson();
      expect(json.keys.toSet(), {
        'account',
        'from',
        'subject',
        'received',
        'body',
      });
    });
  });

  group('stripContactLike and mailHistoryLine (AC-020 c)', () {
    test('numbers and addresses become …', () {
      final out = stripContactLike(
        '전화 010-1234-5678, 02 123 4567, https://pay.example/x 와 pay.example.com, 1234567',
      );
      expect(out, isNot(contains('010')));
      expect(out, isNot(contains('pay.example')));
      expect(out, isNot(contains('1234567')));
      expect(out, isNot(contains('https')));
    });

    test('one line per result: kind · title · start, 120 chars, no answer or source', () {
      final line = mailHistoryLine(
        _reading([
          const MailItem(
            kind: 'booking',
            title: '제주 호텔 010-1234-5678 https://pay.example pay.example.com',
            start: '2026-12-20T15:00:00+09:00',
            place: '제주시 노형동 SECRET-PLACE',
            amountText: '320,000원',
            sourceIndex: 0,
          ),
          const MailItem(
            kind: 'schedule',
            title: '병원',
            start: '2026-12-24',
            allDay: true,
            sourceIndex: 0,
          ),
        ]),
      );
      expect(line, startsWith('[메일] '));
      expect(line.runes.length, lessThanOrEqualTo(mailHistoryChars));
      expect(line, contains('예약 · 제주 호텔'));
      expect(line, contains('12/20 15:00'));
      expect(line, contains('일정 · 병원 · 12/24'));
      for (final banned in [
        '010-1234-5678',
        'pay.example',
        'SECRET-PLACE',
        '320,000',
        'SECRET-SUBJECT',
        'hotel.test',
        '하나예요',
      ]) {
        expect(line, isNot(contains(banned)));
      }
    });

    test('no items → fixed line', () {
      expect(mailHistoryLine(_reading(const [])), '[메일] 찾은 예약·일정 없음');
    });
  });

  // Review 1 S-1: the server takes at most 500 code points of `request`; the chat box allows 1,000.
  group('clampMailRequest (S-1)', () {
    test('a 1,000-character sentence goes out as 500 code points', () {
      final long = '가' * 1000;
      final cut = clampMailRequest(long);
      expect(cut.runes.length, mailRequestChars);
      expect(mailRequestChars, 500);
    });

    test('a short sentence is kept as is; a pair is never split', () {
      expect(clampMailRequest('제주 호텔 예약 언제였지?'), '제주 호텔 예약 언제였지?');
      final emoji = '😀' * 600;
      final cut = clampMailRequest(emoji);
      expect(cut.runes.length, 500);
      expect(cut.runes.every((r) => r == 0x1F600), isTrue);
    });

    test('readMail sends at most 500 code points to /v1/mail/read', () async {
      final requests = <http.Request>[];
      final repo = CallsRepository(
        ApiClient(
          baseUrl: 'http://server.test',
          token: '',
          client: MockClient((request) async {
            requests.add(request);
            return http.Response.bytes(
              utf8.encode(jsonEncode({'answer': '', 'items': <Object>[]})),
              200,
            );
          }),
        ),
      );
      await repo.readMail('나' * 1000, [_m('a', DateTime.utc(2026, 12, 10))]);
      final body = jsonDecode(requests.single.body) as Map<String, dynamic>;
      expect((body['request'] as String).runes.length, lessThanOrEqualTo(500));
    });
  });

  group('MailReading', () {
    final sources = [
      MailSource(
        account: 'Gmail',
        from: 'a',
        subject: 's',
        received: DateTime.utc(2026, 12, 1),
      ),
    ];

    test(
      'S-2: reconnect and missed accounts survive the stored round trip',
      () {
        final r = MailReading.fromServer(
          {'answer': '하나', 'items': <Object>[]},
          sources,
          reconnect: const ['Gmail'],
          missed: const ['Outlook'],
        );
        final back = MailReading.fromJson(
          jsonDecode(jsonEncode(r.toJson())) as Map<String, Object?>,
        )!;
        expect(back.reconnect, ['Gmail']);
        expect(back.missed, ['Outlook']);
        expect(back.mapTexts((t) => t).missed, ['Outlook']);
        expect(
          MailReading.fromServer({'answer': ''}, sources).toJson(),
          isNot(contains('missed')),
        );
      },
    );

    test('limitReached answer', () {
      final r = MailReading.fromServer({'limitReached': true}, sources);
      expect(r.limitReached, isTrue);
      expect(r.items, isEmpty);
    });

    test('a bad item is dropped on its own', () {
      final r = MailReading.fromServer({
        'answer': '하나',
        'items': [
          {
            'kind': 'booking',
            'title': '호텔',
            'start': '2026-12-20T15:00:00+09:00',
            'end': null,
            'allDay': false,
            'place': null,
            'amountText': null,
            'sourceIndex': 0,
          },
          {'title': '범위 밖', 'start': '2026-12-20', 'sourceIndex': 3},
          {'title': '시간 없음', 'sourceIndex': 0},
        ],
        'notice': null,
      }, sources);
      expect(r.items.map((i) => i.title), ['호텔']);
      expect(r.sources, sources);
    });
  });

  group('MailLookupResult storage (AC-020 a, b)', () {
    test('round trip keeps answer, items and sources only', () {
      final entry = MailLookupResult(
        id: 'e1',
        createdAt: DateTime.utc(2026, 12, 13),
        reading: _reading([
          const MailItem(
            kind: 'booking',
            title: '제주 호텔',
            start: '2026-12-20T15:00:00+09:00',
            sourceIndex: 0,
          ),
        ]),
      );
      final stored = sanitizeForStorage(entry) as MailLookupResult;
      final json = jsonEncode(stored.toJson());
      expect(json, isNot(contains('010-1234-5678')));
      final back =
          StoredChatEntry.fromJson(
                (jsonDecode(json) as Map).cast<String, Object?>(),
              )!
              as MailLookupResult;
      expect(back.reading.items.single.title, '제주 호텔');
      expect(back.reading.sources.single.subject, '예약 확인 SECRET-SUBJECT');
      expect(back.reading.answer, stored.reading.answer);
    });

    test(
      'the intake history carries it as one mail line, never as assistant text',
      () {
        final ctx = intakeContextFor(
          entries: [
            UserSaid(
              id: 'u',
              createdAt: DateTime.utc(2026),
              text: '호텔 예약 찾아줘',
              spoken: false,
            ),
            MailLookupResult(
              id: 'm',
              createdAt: DateTime.utc(2026),
              reading: _reading(const []),
            ),
          ],
          pendingCard: PendingCardKind.none,
          mailConnected: true,
        );
        final history = (ctx['history']! as List).cast<Map<String, String>>();
        expect(history.map((h) => h['role']), ['user', 'mail']);
        expect(history.last['text'], '[메일] 찾은 예약·일정 없음');
        expect(ctx['mailConnected'], isTrue);
        expect(
          intakeContextFor(
            entries: const [],
            pendingCard: PendingCardKind.none,
          ).containsKey('mailConnected'),
          isFalse,
        );
      },
    );
  });

  group('intake mail fields', () {
    test('mail_lookup with mailQuery; mailNotConnected', () {
      final r = IntakeResult.fromJson({
        'draft': {'goal': 'x'},
        'intent': 'mail_lookup',
        'mailQuery': {
          'keywords': ['호텔'],
          'sinceDays': 14,
        },
      });
      expect(r.intent, ChatIntent.mailLookup);
      expect(r.mailQuery!.keywords, ['호텔']);
      expect(r.mailQuery!.sinceDays, 14);
      expect(r.mailNotConnected, isFalse);
      final off = IntakeResult.fromJson({
        'draft': {'goal': 'x'},
        'intent': 'answer',
        'mailNotConnected': true,
      });
      expect(off.mailNotConnected, isTrue);
      expect(off.mailQuery, isNull);
    });
  });

  group('mailEventDraftFor (AC-018 a, d)', () {
    test('title, times, place and the mail note; no task id', () {
      final draft = mailEventDraftFor(
        const MailItem(
          kind: 'booking',
          title: '제주 호텔',
          start: '2026-12-20T15:00:00+09:00',
          end: '2026-12-22T11:00:00+09:00',
          place: '제주',
          sourceIndex: 0,
        ),
        MailSource(
          account: 'Gmail',
          from: 'Hotel',
          subject: '예약 확인',
          received: DateTime.utc(2026),
        ),
      );
      expect(draft.taskId, isNull);
      expect(draft.place, '제주');
      expect(draft.note, '메일: Hotel · 예약 확인');
      expect(draft.end.difference(draft.start), const Duration(hours: 44));
    });

    // Sync audit S-3: a date-only end is the last day, included.
    for (final (end, days, label) in [
      (null, 1, '12월 26일 (토) 종일'),
      ('2026-12-26', 1, '12월 26일 (토) 종일'),
      ('2026-12-27', 2, '12월 26일 (토) ~ 12월 27일 (일) 종일'),
      ('2026-12-26T00:00:00+09:00', 1, '12월 26일 (토) 종일'),
    ]) {
      test('all-day item with end $end lasts $days day(s)', () {
        final draft = mailEventDraftFor(
          MailItem(
            kind: 'booking',
            title: '별빛캠핑장',
            start: '2026-12-26',
            end: end,
            allDay: true,
            sourceIndex: 0,
          ),
          null,
        );
        expect(draft.end.difference(draft.start), Duration(days: days));
        expect(calendarDraftTimeLabel(draft), label);
      });
    }
  });

  group('htmlToText (REQ-006, AC-006 b)', () {
    test(
      'drops script, style and head; keeps hidden text; blocks become lines',
      () {
        final text = htmlToText(
          '<html><head><title>T</title><style>p{color:red}</style></head><body>'
          '<script>alert(1)</script><p>체크인&nbsp;12/20</p><div>A &amp; B</div>'
          '<div style="display:none">숨은 글</div><br>끝&#33;</body></html>',
        );
        expect(text, contains('체크인 12/20'));
        expect(text, contains('A & B'));
        expect(text, contains('숨은 글'));
        expect(text, contains('끝!'));
        expect(text, isNot(contains('alert')));
        expect(text, isNot(contains('color')));
        expect(text, isNot(contains('<')));
        expect(text.split('\n').length, greaterThan(2));
      },
    );
  });

  group('buildDraftIcs (REQ-018)', () {
    test(
      'a mail draft becomes an .ics without a task, with its place and note',
      () {
        final draft = mailEventDraftFor(
          MailItem.fromJson({
            'kind': 'booking',
            'title': '제주 호텔',
            'start': '2026-12-20T15:00:00+09:00',
            'end': '2026-12-22T11:00:00+09:00',
            'place': '제주시',
            'sourceIndex': 0,
          }, sourceCount: 1)!,
          null,
        );
        final ics = buildDraftIcs(draft, now: DateTime.utc(2026, 12, 13));
        expect(ics, contains('DTSTART:20261220T060000Z'));
        expect(ics, contains('DTEND:20261222T020000Z'));
        expect(ics, contains('SUMMARY:제주 호텔'));
        expect(ics, contains('LOCATION:제주시'));
        expect(ics, contains('DESCRIPTION:메일'));
      },
    );
  });
}
