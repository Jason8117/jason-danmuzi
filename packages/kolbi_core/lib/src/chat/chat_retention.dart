import '../approval_comment.dart' show isPhoneToken, truncateToCodePoints;
import 'attachment_readable.dart' show maskPhonesForStorage;
import '../follow_up.dart' show seoulOffset;
import '../models/lookup_models.dart';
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
// upper bound (a card number with its expiry and CVC runs past 19). Underscores join too (SPEC-CHAT-002
// OD-10 (B)); commas do not, so two phone numbers separated by a comma stay readable.
// @MX:SPEC: SPEC-CHAT-004 REQ-004
final _longDigits = RegExp(
  r'(?<![0-9０-９])[0-9０-９](?:[\s\-./–—−－·_]*[0-9０-９]){12,}',
);

/// REQ-004: long digit runs become `••••` before anything is stored. Requests to the server are not masked.
String maskForStorage(String text) => text.replaceAll(_longDigits, '••••');

final _datePiece = RegExp(r'^(?:19|20)\d{2}[.\-/]\d{1,2}[.\-/]\d{1,2}$');
final _anyDigit = RegExp('[0-9０-９]');
final _piece = RegExp(r'\S+');

// @MX:NOTE: [AUTO] Display only (SPEC-CHAT-002 OD-9 (A)): inside a storage digit run, phone and date pieces
// break the count, and only a stretch of 13 or more digits becomes `••••`. The server still gets the original.
// @MX:SPEC: SPEC-CHAT-002 REQ-015
/// The text of a conversation card with card-number-like runs hidden (design.md §3.4).
String maskCardNumbersForDisplay(String text) =>
    text.replaceAllMapped(_longDigits, (chain) {
      final run = chain[0]!;
      final out = StringBuffer();
      var written = 0;
      var digits = 0;
      int? start;
      int? end;
      void close() {
        if (start != null && digits >= 13) {
          out
            ..write(run.substring(written, start))
            ..write('••••');
          written = end!;
        }
        start = null;
        end = null;
        digits = 0;
      }

      for (final piece in _piece.allMatches(run)) {
        final token = piece[0]!;
        if (isPhoneToken(token) || _datePiece.hasMatch(token)) {
          close();
          continue;
        }
        final count = _anyDigit.allMatches(token).length;
        if (count == 0) continue;
        start ??= piece.start;
        end = piece.end;
        digits += count;
      }
      close();
      out.write(run.substring(written));
      return out.toString();
    });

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
  // SPEC-CHAT-003 REQ-024: the routine title is the user's own text, masked and cut the same way.
  ChatRoutine(:final routineId, :final title) => ChatRoutine(
    id: entry.id,
    createdAt: entry.createdAt,
    routineId: routineId,
    title: _clean(title),
  ),
  // SPEC-INTENT-001 REQ-024: every text masked and cut; stored source URLs lose only their utm_ values (OD-9).
  LookupAnswer(:final result) => LookupAnswer(
    id: entry.id,
    createdAt: entry.createdAt,
    result: result.copyWith(
      answer: _clean(result.answer),
      question: result.question == null ? null : _clean(result.question!),
      candidates: [
        for (final c in result.candidates)
          LookupCandidate(
            name: _clean(c.name),
            address: c.address == null ? null : _clean(c.address!),
            phone: c.phone,
            sourceIds: c.sourceIds,
          ),
      ],
      sources: [
        for (final s in result.sources)
          LookupSource(
            id: s.id,
            url: withoutTrackingValues(s.url),
            title: _clean(s.title),
          ),
      ],
    ),
    memoryLines: [for (final m in entry.memoryLines) _clean(m)],
  ),
  // SPEC-SRV-002 REQ-019: masked and cut like any text, and phone numbers too (the chips are memory only).
  AttachmentReading(:final forEntryId, :final items, :final combined) =>
    AttachmentReading(
      id: entry.id,
      createdAt: entry.createdAt,
      forEntryId: forEntryId,
      items: [
        for (final i in items)
          AttachmentReadingItem(
            index: i.index,
            kind: i.kind,
            summary: _clean(maskPhonesForStorage(i.summary)),
          ),
      ],
      combined: _clean(maskPhonesForStorage(combined)),
    ),
  // SPEC-INTG-002 REQ-020: every text masked and cut, phone numbers too (like an attachment reading).
  MailLookupResult(:final reading) => MailLookupResult(
    id: entry.id,
    createdAt: entry.createdAt,
    reading: reading.mapTexts((t) => _clean(maskPhonesForStorage(t))),
  ),
  // SPEC-AGENT-001 REQ-014: every text masked and cut like any other line (no candidates or numbers are kept).
  ChatRun() => ChatRun(
    id: entry.id,
    createdAt: entry.createdAt,
    runId: entry.runId,
    request: _clean(entry.request),
    status: entry.status,
    steps: [
      for (final s in entry.steps)
        ChatRunStep(purpose: _clean(s.purpose), risk: s.risk, status: s.status),
    ],
    resultSummary: entry.resultSummary == null
        ? null
        : _clean(entry.resultSummary!),
    records: [
      for (final r in entry.records)
        ChatRunRecord(at: r.at, actor: r.actor, text: _clean(r.text)),
    ],
    // SPEC-WEB-001 REQ-020: the table and the source hosts are masked and cut like any other text.
    comparison: entry.comparison?.storedCopy(_clean),
    sourceHosts: [for (final h in entry.sourceHosts) _clean(h)],
    memoryLines: [for (final m in entry.memoryLines) _clean(m)],
  ),
  // SPEC-MEM-001 design.md §5.2: the fact is the user's own text, masked and cut like any other line.
  MemoryNote(:final note, :final text, :final memoryId, :final category) =>
    MemoryNote(
      id: entry.id,
      createdAt: entry.createdAt,
      note: note,
      text: _clean(text),
      memoryId: memoryId,
      category: category,
    ),
  // SPEC-CHAT-005 design.md §11.3: the names are masked and cut like any other text.
  UserAttachment(:final items) => UserAttachment(
    id: entry.id,
    createdAt: entry.createdAt,
    items: [for (final i in items) i.copyWith(name: _clean(i.name))],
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
