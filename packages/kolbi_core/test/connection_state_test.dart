// SPEC-INTG-001 AC-001: one state per connection from OS permission, the in-app switch and the Google record.
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

void main() {
  group('connectionStateFor — device connections (design §3.1)', () {
    final rows = <(PermissionView, bool, ConnectionStatus)>[
      (PermissionView.granted, true, ConnectionStatus.connected),
      (PermissionView.granted, false, ConnectionStatus.off),
      (PermissionView.notAsked, true, ConnectionStatus.notConnected),
      (PermissionView.notAsked, false, ConnectionStatus.notConnected),
      (PermissionView.denied, true, ConnectionStatus.notConnected),
      (PermissionView.denied, false, ConnectionStatus.notConnected),
      (PermissionView.permanentlyDenied, true, ConnectionStatus.denied),
      (PermissionView.permanentlyDenied, false, ConnectionStatus.denied),
      (PermissionView.unsupported, true, ConnectionStatus.unsupported),
      (PermissionView.unsupported, false, ConnectionStatus.unsupported),
    ];
    for (final (permission, enabled, expected) in rows) {
      test('$permission + enabled=$enabled → $expected', () {
        expect(
          connectionStateFor(permission: permission, enabled: enabled),
          expected,
        );
      });
    }
  });

  group('googleCalendarStateFor (design §3.1 Google table)', () {
    final rows = <(bool, bool, GoogleCheck, ConnectionStatus)>[
      (false, true, GoogleCheck.ok, ConnectionStatus.unsupported),
      (false, false, GoogleCheck.none, ConnectionStatus.unsupported),
      (true, false, GoogleCheck.none, ConnectionStatus.notConnected),
      (true, false, GoogleCheck.failed, ConnectionStatus.notConnected),
      (true, true, GoogleCheck.ok, ConnectionStatus.connected),
      (true, true, GoogleCheck.none, ConnectionStatus.connected),
      (true, true, GoogleCheck.failed, ConnectionStatus.needsReauth),
    ];
    for (final (supported, linked, check, expected) in rows) {
      test(
        'supported=$supported linked=$linked lastCheck=$check → $expected',
        () {
          expect(
            googleCalendarStateFor(
              supported: supported,
              linked: linked,
              lastCheck: check,
            ),
            expected,
          );
        },
      );
    }

    test('GoogleCheck reads and writes the stored value', () {
      expect(GoogleCheck.parse('ok'), GoogleCheck.ok);
      expect(GoogleCheck.parse('failed'), GoogleCheck.failed);
      expect(GoogleCheck.parse(null), GoogleCheck.none);
      expect(GoogleCheck.parse('odd'), GoogleCheck.none);
    });
  });

  group('ConnectionInfo (REQ-001, REQ-002)', () {
    test('nine connections, each with a group and the four sentence lists', () {
      expect(ConnectionId.values, hasLength(9));
      for (final id in ConnectionId.values) {
        final info = connectionInfoOf(id);
        expect(info.id, id);
        expect(info.title, isNotEmpty);
        expect(info.reads, isA<List<String>>());
        expect(info.writes, isA<List<String>>());
        expect(info.sends, isA<List<String>>());
        expect(info.notSent, isA<List<String>>());
      }
    });

    test(
      'Gmail and Outlook are always soon, device mail is always info only',
      () {
        for (final id in [
          ConnectionId.gmail,
          ConnectionId.outlookMail,
          ConnectionId.outlookCalendar,
        ]) {
          expect(connectionInfoOf(id).fixedState, ConnectionStatus.soon);
          expect(connectionInfoOf(id).group, ConnectionGroup.soon);
        }
        expect(
          connectionInfoOf(ConnectionId.deviceMail).fixedState,
          ConnectionStatus.infoOnly,
        );
        expect(
          connectionInfoOf(ConnectionId.deviceCalendar).fixedState,
          isNull,
        );
        expect(
          connectionInfoOf(ConnectionId.googleCalendar).group,
          ConnectionGroup.google,
        );
        expect(
          connectionInfoOf(ConnectionId.deviceContacts).group,
          ConnectionGroup.device,
        );
      },
    );

    test('the calendar sentences name the three places busy times go (REQ-003, REQ-023)', () {
      for (final id in [
        ConnectionId.deviceCalendar,
        ConnectionId.googleCalendar,
      ]) {
        final sends = connectionInfoOf(id).sends.join(' ');
        expect(sends, contains('콜비 서버와 통화를 거는 AI(외부 AI 통화 모델 제공자)'));
        expect(sends, contains('상대 업체에는 그 시간이 어렵다고만 말해요'));
        expect(sends, contains('시작·끝만'));
        expect(connectionInfoOf(id).notSent.join(' '), contains('일정 제목'));
      }
    });

    test('status words (REQ-002)', () {
      expect(ConnectionStatus.values.map((s) => s.label), [
        '연결됨',
        '연결 안 됨',
        '권한 거부',
        '쓰지 않음',
        '다시 연결해 주세요',
        '이 기기에서는 쓸 수 없어요',
        '준비 중',
        '읽기 없음',
      ]);
    });
  });

  group('lastUsedLabel (REQ-002)', () {
    final now = DateTime.utc(2026, 12, 2, 7); // 16:00 Seoul
    test('today, yesterday, other days in Seoul time', () {
      expect(
        lastUsedLabel(DateTime.utc(2026, 12, 2, 6, 10), now: now),
        '오늘 오후 3:10에 씀',
      );
      expect(
        lastUsedLabel(DateTime.utc(2026, 12, 1, 0, 5), now: now),
        '어제 오전 9:05에 씀',
      );
      expect(
        lastUsedLabel(DateTime.utc(2026, 11, 20, 0), now: now),
        '11월 20일에 씀',
      );
    });
  });
}
