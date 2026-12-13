import 'package:meta/meta.dart';

import '../follow_up.dart' show seoulOffset;
import '../routines/reminder_text.dart' show clockLabel;

/// SPEC-INTG-001 REQ-001: every connection the list shows. SPEC-INTG-002: Gmail joins Google, Outlook Microsoft.
enum ConnectionId {
  deviceContacts,
  deviceCalendar,
  location,
  maps,
  deviceMail,
  googleCalendar,
  gmail,
  outlookMail,
  outlookCalendar,
}

enum ConnectionGroup { device, google, microsoft, soon }

/// REQ-001/002: one state per connection; [label] is the status word the list shows.
enum ConnectionStatus {
  connected('연결됨'),
  notConnected('연결 안 됨'),
  denied('권한 거부'),
  off('쓰지 않음'),
  needsReauth('다시 연결해 주세요'),
  unsupported('이 기기에서는 쓸 수 없어요'),
  soon('준비 중'),
  infoOnly('읽기 없음');

  const ConnectionStatus(this.label);
  final String label;
}

/// The OS permission as the connection list reads it (no prompt).
enum PermissionView {
  granted,
  notAsked,
  denied,
  permanentlyDenied,
  unsupported,
}

/// The last silent Google permission check, kept on the device so the list needs no network (REQ-014).
enum GoogleCheck {
  ok,
  failed,
  none;

  static GoogleCheck parse(String? value) => switch (value) {
    'ok' => ok,
    'failed' => failed,
    _ => none,
  };
}

// @MX:ANCHOR: [AUTO] The single state table for device connections (design §3.1); the list, the gate and the tests read it.
// @MX:REASON: disconnecting a device connection must read `off`, never `notConnected`, or the gate and the list disagree.
/// Device connections (contacts, calendar, location): OS permission plus the in-app switch (OD-9).
ConnectionStatus connectionStateFor({
  required PermissionView permission,
  required bool enabled,
}) => switch (permission) {
  PermissionView.unsupported => ConnectionStatus.unsupported,
  PermissionView.permanentlyDenied => ConnectionStatus.denied,
  PermissionView.granted =>
    enabled ? ConnectionStatus.connected : ConnectionStatus.off,
  PermissionView.notAsked ||
  PermissionView.denied => ConnectionStatus.notConnected,
};

/// Google Calendar: [supported] is false on the web or when the build has no client id.
ConnectionStatus googleCalendarStateFor({
  required bool supported,
  required bool linked,
  required GoogleCheck lastCheck,
}) {
  if (!supported) return ConnectionStatus.unsupported;
  if (!linked) return ConnectionStatus.notConnected;
  return lastCheck == GoogleCheck.failed
      ? ConnectionStatus.needsReauth
      : ConnectionStatus.connected;
}

/// SPEC-INTG-002 design.md §2.1: Gmail, Outlook mail and Outlook calendar. [supported] is false on the web or
/// without a client id; [enabled] is the release switch (`KOLBI_GMAIL_ENABLED`, `KOLBI_OUTLOOK_ENABLED`, OD-4).
ConnectionStatus mailStateFor({
  required bool supported,
  required bool enabled,
  required bool linked,
  required GoogleCheck lastCheck,
}) {
  if (!supported) return ConnectionStatus.unsupported;
  if (!enabled) return ConnectionStatus.soon;
  if (!linked) return ConnectionStatus.notConnected;
  return lastCheck == GoogleCheck.failed
      ? ConnectionStatus.needsReauth
      : ConnectionStatus.connected;
}

/// The consent sentence version for the calendar connections; raise it when what leaves the device changes (REQ-003).
const calendarConsentVersion = 1;

/// Sync audit 1 N1: the contacts and location sheets are other sentences with their own versions.
const contactsConsentVersion = 1;
const locationConsentVersion = 1;

/// SPEC-INTG-002 REQ-005: the mail consent sheet (Gmail, Outlook mail).
const mailConsentVersion = 1;

/// SPEC-INTG-002 design.md §2.1: the Outlook calendar sheet (it asks for its own Microsoft permission).
const outlookCalendarConsentVersion = 1;

/// The version the stored consent of [id] is compared with.
int consentVersionFor(ConnectionId id) => switch (id) {
  ConnectionId.deviceContacts => contactsConsentVersion,
  ConnectionId.location => locationConsentVersion,
  ConnectionId.gmail || ConnectionId.outlookMail => mailConsentVersion,
  ConnectionId.outlookCalendar => outlookCalendarConsentVersion,
  _ => calendarConsentVersion,
};

/// Plain sentences for one connection: what it reads, writes, sends out and never sends (REQ-001, REQ-003).
@immutable
class ConnectionInfo {
  const ConnectionInfo({
    required this.id,
    required this.group,
    required this.title,
    this.reads = const [],
    this.writes = const [],
    this.sends = const [],
    this.notSent = const [],
    this.fixedState,
  });

  final ConnectionId id;
  final ConnectionGroup group;
  final String title;
  final List<String> reads;
  final List<String> writes;
  final List<String> sends;
  final List<String> notSent;

  /// `infoOnly` for device mail; null when the state is computed.
  final ConnectionStatus? fixedState;
}

const _calendarSends = [
  '업체에 전화할 때 바쁜 시간대(시작·끝만, 일정 제목 없음)를 콜비 서버와 통화를 거는 AI(외부 AI 통화 모델 제공자)에게 알려요. '
      '상대 업체에는 그 시간이 어렵다고만 말해요',
];
const _calendarNotSent = ['일정 제목·장소·참석자'];

/// The device mail notice (REQ-010).
const deviceMailNotice =
    '휴대폰 메일 앱의 메일은 다른 앱이 읽을 수 없어요. 메일 보내기가 생기면 메일 앱의 작성 화면을 열어 드려요';

const _infos = <ConnectionInfo>[
  ConnectionInfo(
    id: ConnectionId.deviceContacts,
    group: ConnectionGroup.device,
    title: '연락처',
    reads: ['이름과 전화번호(기기 안에서만, 사람에게 전화할 때)'],
    sends: ['고른 전화번호 하나(전화를 걸 때)'],
    notSent: ['주소록 목록'],
  ),
  ConnectionInfo(
    id: ConnectionId.deviceCalendar,
    group: ConnectionGroup.device,
    title: '캘린더',
    reads: [
      '"쓸 캘린더"로 고른 캘린더 일정의 시작·끝·제목(기기 안에서만). 처음에는 숨기지 않았고 고칠 수 있는 내 캘린더를 골라 두고, 연결 화면에서 바꿀 수 있어요',
    ],
    writes: ['[추가]를 누른 일정 하나'],
    sends: _calendarSends,
    notSent: _calendarNotSent,
  ),
  ConnectionInfo(
    id: ConnectionId.location,
    group: ConnectionGroup.device,
    title: '위치',
    reads: ['지금 위치(근처 장소를 찾을 때만)'],
    sends: ['장소 검색 요청의 위치'],
    notSent: ['위치 기록'],
  ),
  ConnectionInfo(
    id: ConnectionId.maps,
    group: ConnectionGroup.device,
    title: '지도',
    writes: ['고른 지도 앱으로 장소 열기'],
    notSent: ['위치'],
  ),
  ConnectionInfo(
    id: ConnectionId.deviceMail,
    group: ConnectionGroup.device,
    title: '메일',
    fixedState: ConnectionStatus.infoOnly,
  ),
  ConnectionInfo(
    id: ConnectionId.googleCalendar,
    group: ConnectionGroup.google,
    title: '구글 캘린더',
    reads: ['기본 캘린더 일정의 시작·끝·제목(기기 안에서만)'],
    writes: ['[추가]를 누른 일정 하나'],
    sends: _calendarSends,
    notSent: [..._calendarNotSent, 'Google 로그인 정보'],
  ),
  ConnectionInfo(
    id: ConnectionId.gmail,
    group: ConnectionGroup.google,
    title: 'Gmail',
    reads: ['채팅에서 메일을 찾아 달라고 할 때만, 관계있는 메일 최대 5통의 보낸 사람·제목·날짜·본문 일부'],
    sends: ['Kolbi 서버·AI 제공자(고른 메일 일부, 예약·일정을 읽을 때만). 서버는 메일을 저장하지 않아요'],
    notSent: ['메일 보내기·지우기', '첨부', '묻지 않을 때 읽기', 'Google 로그인 정보'],
  ),
  ConnectionInfo(
    id: ConnectionId.outlookMail,
    group: ConnectionGroup.microsoft,
    title: 'Outlook 메일',
    reads: ['채팅에서 메일을 찾아 달라고 할 때만, 관계있는 메일 최대 5통의 보낸 사람·제목·날짜·본문 일부'],
    sends: ['Kolbi 서버·AI 제공자(고른 메일 일부, 예약·일정을 읽을 때만). 서버는 메일을 저장하지 않아요'],
    notSent: ['메일 보내기·지우기', '첨부', '묻지 않을 때 읽기', 'Microsoft 로그인 정보'],
  ),
  ConnectionInfo(
    id: ConnectionId.outlookCalendar,
    group: ConnectionGroup.microsoft,
    title: 'Outlook 캘린더',
    reads: ['기본 캘린더 일정의 시작·끝·제목(기기 안에서만)'],
    writes: ['[추가]를 누른 일정 하나'],
    sends: _calendarSends,
    notSent: [..._calendarNotSent, 'Microsoft 로그인 정보'],
  ),
];

ConnectionInfo connectionInfoOf(ConnectionId id) =>
    _infos.firstWhere((info) => info.id == id);

/// "오늘 오후 3:10에 씀", "어제 오전 9:05에 씀", "11월 20일에 씀" (Seoul time, REQ-002).
String lastUsedLabel(DateTime at, {required DateTime now}) {
  final wall = at.toUtc().add(seoulOffset);
  final today = now.toUtc().add(seoulOffset);
  final days = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(wall.year, wall.month, wall.day)).inDays;
  final clock = clockLabel(wall.hour, wall.minute);
  return switch (days) {
    0 => '오늘 $clock에 씀',
    1 => '어제 $clock에 씀',
    _ => '${wall.month}월 ${wall.day}일에 씀',
  };
}
