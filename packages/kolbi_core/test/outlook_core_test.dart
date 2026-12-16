import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

// SPEC-INTG-002 PR②b: the pure Outlook parts (design.md §2.1, §2.2).

MailMessage _m(String subject, String body) => MailMessage(
  account: MailAccountKind.outlook,
  id: 'o1',
  from: 'a@b.example',
  subject: subject,
  received: DateTime.utc(2026, 12, 10),
  body: body,
);

void main() {
  group('AC-001 Outlook states (REQ-001)', () {
    for (final id in [ConnectionId.outlookMail, ConnectionId.outlookCalendar]) {
      test('${id.name}: Microsoft group, computed state, sentences filled', () {
        final info = connectionInfoOf(id);
        expect(info.group, ConnectionGroup.microsoft);
        expect(info.fixedState, isNull);
        expect(info.reads, isNotEmpty);
        expect(info.notSent, contains('Microsoft 로그인 정보'));
      });
    }

    test('a: the web (or no client id) reads unsupported; c: the release switch off reads soon', () {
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
      expect(
        mailStateFor(
          supported: true,
          enabled: true,
          linked: false,
          lastCheck: GoogleCheck.none,
        ),
        ConnectionStatus.notConnected,
      );
    });

    test('d: a failed check (401) reads needsReauth', () {
      expect(
        mailStateFor(
          supported: true,
          enabled: true,
          linked: true,
          lastCheck: GoogleCheck.failed,
        ),
        ConnectionStatus.needsReauth,
      );
    });

    test('the Outlook calendar has its own consent version; Outlook mail shares the mail one', () {
      expect(
        consentVersionFor(ConnectionId.outlookCalendar),
        outlookCalendarConsentVersion,
      );
      expect(consentVersionFor(ConnectionId.outlookMail), mailConsentVersion);
    });

    test('the Outlook calendar tells where busy times go, like the other calendars (AC-005 b)', () {
      expect(
        connectionInfoOf(ConnectionId.outlookCalendar).sends,
        connectionInfoOf(ConnectionId.googleCalendar).sends,
      );
    });
  });

  group('graphSearch (REQ-007, plan §F-4)', () {
    test('every word on its own, joined with AND, inside one OData string', () {
      final q = clampMailQuery(
        const MailQuery(keywords: ['제주 호텔', '예약'], sinceDays: 30),
      );
      expect(graphSearch(q), '"제주 AND 호텔 AND 예약"');
    });

    test('quotes, colons and backslashes cannot form a KQL clause or close the string', () {
      final q = clampMailQuery(
        const MailQuery(keywords: ['subject:호텔', r'a\b', '"확인"'], sinceDays: 7),
      );
      final value = graphSearch(q);
      expect(value.startsWith('"') && value.endsWith('"'), isTrue);
      expect(value.substring(1, value.length - 1), isNot(contains('"')));
      expect(value, isNot(contains(':')));
      expect(value, isNot(contains(r'\')));
      expect(value, contains('호텔'));
    });

    test('a lone OR / AND / NOT from the AI never becomes an operator', () {
      const q = MailQuery(keywords: ['호텔 OR 광고', 'NOT 예약'], sinceDays: 7);
      expect(graphSearch(q), '"호텔 AND 광고 AND 예약"');
    });
  });

  group('mailMatchesQuery (AC-007 b fallback)', () {
    const q = MailQuery(keywords: ['제주', '호텔'], sinceDays: 30);

    test('every word in the subject or the body, ignoring case', () {
      expect(mailMatchesQuery(_m('[예약 확인] 제주', '바다 호텔 체크인'), q), isTrue);
      expect(
        mailMatchesQuery(
          _m('Booking', 'HOTEL'),
          const MailQuery(keywords: ['hotel'], sinceDays: 1),
        ),
        isTrue,
      );
    });

    test('a missing word or no words at all is no match', () {
      expect(mailMatchesQuery(_m('제주 여행', '항공권'), q), isFalse);
      expect(
        mailMatchesQuery(
          _m('a', 'b'),
          const MailQuery(keywords: [], sinceDays: 1),
        ),
        isFalse,
      );
    });
  });
}
