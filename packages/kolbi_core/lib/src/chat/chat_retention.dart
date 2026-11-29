import '../approval_comment.dart' show truncateToCodePoints;
import '../follow_up.dart' show seoulOffset;
import 'chat_entries.dart';

// SPEC-CHAT-004 plan.md §A.1, §A.3, §A.4: what a conversation store keeps and for how long. Pure functions;
// every store adapter applies them the same way (REQ-015).

/// REQ-007 / OD-1: how long the conversation history is kept. Stored under `chatRetention` by [key].
enum ChatRetention {
  days7('7d', 7),
  days30('30d', 30),
  days90('90d', 90),
  forever('forever', null);

  const ChatRetention(this.key, this.days);

  final String key;

  /// Null for "지울 때까지": nothing is removed by time.
  final int? days;

  /// No value or an unknown one reads as 30 days (the default is never stored).
  static ChatRetention parse(String? value) =>
      values.where((r) => r.key == value).firstOrNull ?? days30;
}

/// REQ-006: at most this many entries in a record; the oldest go first.
const chatEntryLimit = 1000;

/// REQ-006: at most this many characters (code points) in one stored string, after masking.
const chatTextLimit = 2000;

/// REQ-006: at most this many UTF-8 bytes in one record (256KB).
const chatRecordByteLimit = 262144;

// @MX:NOTE: [AUTO] 13 or more digits with any of the listed separators between them, half or full width, no
// upper bound (a card number with its expiry and CVC runs past 19). Commas and underscores do not join, so
// two phone numbers separated by a comma stay readable.
// @MX:SPEC: SPEC-CHAT-004 REQ-004
final _longDigits = RegExp(
  r'(?<![0-9０-９])[0-9０-９](?:[\s\-./–—−－·]*[0-9０-９]){12,}',
);

/// REQ-004: long digit runs become `••••` before anything is stored. Requests to the server are not masked.
String maskForStorage(String text) => text.replaceAll(_longDigits, '••••');

String _clean(String text) =>
    truncateToCodePoints(maskForStorage(text), chatTextLimit);

/// The copy of [entry] a store keeps: every string masked, then cut to [chatTextLimit] (mask first, so a card
/// number at the cut cannot leave a short, unmasked head behind).
StoredChatEntry sanitizeForStorage(StoredChatEntry entry) => switch (entry) {
  UserSaid(:final text, :final spoken) => UserSaid(
    id: entry.id,
    createdAt: entry.createdAt,
    text: _clean(text),
    spoken: spoken,
  ),
  AssistantSaid(:final text) => AssistantSaid(
    id: entry.id,
    createdAt: entry.createdAt,
    text: _clean(text),
  ),
  Summary(template: SummaryKind.started, :final targetName) => Summary.started(
    id: entry.id,
    createdAt: entry.createdAt,
    targetName: _clean(targetName!),
  ),
  Summary() => entry,
  ChatTaskStatus(:final taskId, :final targetName) => ChatTaskStatus(
    id: entry.id,
    createdAt: entry.createdAt,
    taskId: taskId,
    targetName: _clean(targetName),
  ),
};

/// REQ-008: the entries still inside [retention] at [now]. An entry from the future (the device clock went
/// back) is always kept; [ChatRetention.forever] keeps everything.
List<StoredChatEntry> entriesToKeep(
  List<StoredChatEntry> entries,
  DateTime now,
  ChatRetention retention,
) {
  final days = retention.days;
  if (days == null) return List.of(entries);
  final cutoff = now.toUtc().subtract(Duration(days: days));
  return [
    for (final e in entries)
      if (!e.createdAt.isBefore(cutoff)) e,
  ];
}

/// REQ-012: the Seoul calendar day of [time] as a UTC midnight (the same rule as the task list's day groups).
DateTime chatDayOf(DateTime time) {
  final seoul = time.toUtc().add(seoulOffset);
  return DateTime.utc(seoul.year, seoul.month, seoul.day);
}

/// The entries created on the Seoul [day] (a [chatDayOf] value).
List<StoredChatEntry> entriesOnDay(
  List<StoredChatEntry> entries,
  DateTime day,
) => [
  for (final e in entries)
    if (chatDayOf(e.createdAt) == day) e,
];

const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

/// The day header: "11월 29일 일요일", with the year when [day] is not in this (Seoul) year.
String chatDayLabel(DateTime day, DateTime now) {
  final weekday = '${_weekdays[day.weekday - 1]}요일';
  final short = '${chatDayShortLabel(day)} $weekday';
  return day.year == chatDayOf(now).year ? short : '${day.year}년 $short';
}

/// "11월 29일", as the day delete confirmation names it.
String chatDayShortLabel(DateTime day) => '${day.month}월 ${day.day}일';
