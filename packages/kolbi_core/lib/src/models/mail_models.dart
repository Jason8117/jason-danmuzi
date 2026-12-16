import 'package:meta/meta.dart';

import '../approval_comment.dart' show truncateToCodePoints;
import '../chat/chat_retention.dart' show maskForStorage;
import '../follow_up.dart' show seoulOffset;

// SPEC-INTG-002 design.md §2.2-§2.4: the mail query, the batch sent to `POST /v1/mail/read`, and its answer.
// Pure: no I/O. Mail bodies live only in [MailMessage] (memory); what is stored is [MailReading] (no body).

/// Where a message came from.
enum MailAccountKind {
  gmail('Gmail'),
  outlook('Outlook');

  const MailAccountKind(this.label);
  final String label;
}

/// REQ-008: what to search for; always pass a raw query through [clampMailQuery] first.
@immutable
class MailQuery {
  const MailQuery({required this.keywords, required this.sinceDays});

  final List<String> keywords;
  final int sinceDays;

  /// The server's `mailQuery` (`{keywords, sinceDays}`); null when absent or broken.
  static MailQuery? tryParse(Object? json) {
    if (json is! Map) return null;
    final words = json['keywords'];
    final days = json['sinceDays'];
    if (words is! List) return null;
    return MailQuery(
      keywords: words.whereType<String>().toList(growable: false),
      sinceDays: days is num ? days.toInt() : 30,
    );
  }
}

const mailQueryMaxKeywords = 5;
const mailQueryKeywordChars = 30;
const mailQueryMinDays = 1;
const mailQueryMaxDays = 90;

final _operator = RegExp(
  r'^(?:in|label|is|has|from|to|cc|bcc|after|before|older|newer|older_than|newer_than|filename|category|size|larger|smaller|deliveredto|list|rfc822msgid):',
  caseSensitive: false,
);
final _space = RegExp(r'\s+');

String _cleanKeyword(String raw) {
  final words = raw
      .replaceAll(RegExp(r'[(){}\[\]]'), ' ')
      .split(_space)
      .where(
        (word) =>
            word.isNotEmpty &&
            !word.startsWith('-') &&
            word != 'OR' &&
            word != 'AND' &&
            !_operator.hasMatch(word.replaceAll('"', '')),
      );
  var text = words.join(' ');
  // An odd quote would change what the mail search reads; drop every quote then.
  if ('"'.allMatches(text).length.isOdd) text = text.replaceAll('"', '');
  text = text.trim();
  return truncateToCodePoints(text, mailQueryKeywordChars).trim();
}

// @MX:ANCHOR: [AUTO] The only way a mail query reaches a mail provider.
// @MX:REASON: REQ-008 — the AI's keywords must never widen the search (spam, trash, other labels, exclusions).
// @MX:SPEC: SPEC-INTG-002 REQ-008
/// REQ-008: 1-90 days, at most 5 keywords of 30 characters, search operators removed, quotes balanced.
MailQuery clampMailQuery(MailQuery raw) => MailQuery(
  keywords: [
    for (final k in raw.keywords.map(_cleanKeyword))
      if (k.isNotEmpty) k,
  ].take(mailQueryMaxKeywords).toList(growable: false),
  sinceDays: raw.sinceDays.clamp(mailQueryMinDays, mailQueryMaxDays),
);

/// The Gmail `q`: `제주 호텔 newer_than:30d` (design.md §2.2).
String gmailQ(MailQuery q) =>
    [...q.keywords, 'newer_than:${q.sinceDays}d'].join(' ');

/// The words of a clamped query for Graph: quotes, colons and backslashes become spaces, so a word can never turn
/// into a KQL property clause (`subject:`) or end the OData string early.
List<String> _graphWords(MailQuery q) => [
  for (final k in q.keywords)
    ...k
        .replaceAll(RegExp(r'["\\:]'), ' ')
        .split(_space)
        .where((w) => w.isNotEmpty && w != 'OR' && w != 'AND' && w != 'NOT'),
];

/// The Graph `$search` value for messages: `"제주 AND 호텔 AND 예약"` (SPEC-INTG-002 design.md §2.2, plan §F-4).
/// Microsoft does not document whether one quoted multi-word value is matched as a phrase on messages, so each
/// word stands alone and `AND` (upper case, outside any inner quotes) joins them — the same "every word" meaning as
/// the Gmail `q`. The received-date limit is applied on the device afterwards.
String graphSearch(MailQuery q) => '"${_graphWords(q).join(' AND ')}"';

/// The device-side filter for the Graph fallback (`$filter` by date when `$search` is refused, AC-007 b): every
/// query word appears in the subject or the body, ignoring case.
bool mailMatchesQuery(MailMessage message, MailQuery q) {
  final words = _graphWords(q);
  if (words.isEmpty) return false;
  final text = '${message.subject}\n${message.body}'.toLowerCase();
  return words.every((w) => text.contains(w.toLowerCase()));
}

/// One message found on the device; only the batch goes to the server, nothing of it is stored.
@immutable
class MailMessage {
  const MailMessage({
    required this.account,
    required this.id,
    required this.from,
    required this.subject,
    required this.received,
    required this.body,
  });

  final MailAccountKind account;
  final String id;
  final String from;
  final String subject;
  final DateTime received;
  final String body;

  MailMessage copyWith({String? body}) => MailMessage(
    account: account,
    id: id,
    from: from,
    subject: subject,
    received: received,
    body: body ?? this.body,
  );

  /// One `messages` item of `POST /v1/mail/read` (no id, no headers, no attachments).
  Map<String, Object?> toRequestJson() => {
    'account': account.name,
    'from': from,
    'subject': subject,
    'received': received.toUtc().toIso8601String(),
    'body': body,
  };

  MailSource get source => MailSource(
    account: account.label,
    from: from,
    subject: subject,
    received: received,
  );
}

/// `/v1/mail/read` takes at most this many code points of `request` (server `MAIL_READ_LIMITS.requestChars`).
const mailRequestChars = 500;

/// Review 1 S-1: the chat box allows 1,000 characters, the mail route 500; the sentence is cut before it goes
/// out, so a long request never meets a 400 that [다시 시도] would only repeat.
String clampMailRequest(String request) =>
    truncateToCodePoints(request.trim(), mailRequestChars);

const mailBatchSize = 5;
const mailBodyChars = 4000;
const mailBatchChars = 16000;
const _headerChars = 200;

int _len(String text) => text.runes.length;

/// REQ-008: the newest 5 messages, each body cut to 4,000 characters, sender + subject + body together at most
/// 16,000 (cut from the last message), and 13+ digit runs hidden.
List<MailMessage> prepareMailBatch(List<MailMessage> all) {
  final newest = [...all]..sort((a, b) => b.received.compareTo(a.received));
  final batch = [
    for (final m in newest.take(mailBatchSize))
      MailMessage(
        account: m.account,
        id: m.id,
        from: truncateToCodePoints(maskForStorage(m.from), _headerChars),
        subject: truncateToCodePoints(maskForStorage(m.subject), _headerChars),
        received: m.received,
        body: truncateToCodePoints(maskForStorage(m.body), mailBodyChars),
      ),
  ];
  var total = batch.fold<int>(
    0,
    (sum, m) => sum + _len(m.from) + _len(m.subject) + _len(m.body),
  );
  for (var i = batch.length - 1; i >= 0 && total > mailBatchChars; i--) {
    final body = batch[i].body;
    final keep = (_len(body) - (total - mailBatchChars)).clamp(0, _len(body));
    total -= _len(body) - keep;
    batch[i] = batch[i].copyWith(body: truncateToCodePoints(body, keep));
  }
  return batch;
}

/// The card's source line for one sent message: never the body.
@immutable
class MailSource {
  const MailSource({
    required this.account,
    required this.from,
    required this.subject,
    required this.received,
  });

  /// `Gmail` or `Outlook`.
  final String account;
  final String from;
  final String subject;
  final DateTime received;

  Map<String, Object?> toJson() => {
    'account': account,
    'from': from,
    'subject': subject,
    'received': received.toUtc().toIso8601String(),
  };

  static MailSource? fromJson(Object? json) {
    if (json is! Map) return null;
    final received = json['received'] is String
        ? DateTime.tryParse(json['received'] as String)
        : null;
    final account = json['account'];
    final from = json['from'];
    final subject = json['subject'];
    if (account is! String ||
        from is! String ||
        subject is! String ||
        received == null) {
      return null;
    }
    return MailSource(
      account: account,
      from: from,
      subject: subject,
      received: received,
    );
  }
}

final _dateOnly = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// A server time: a zoned ISO time, or a plain date (all-day) read as Seoul midnight.
DateTime? _timeOf(String? value) {
  if (value == null) return null;
  if (_dateOnly.hasMatch(value)) {
    return DateTime.tryParse('${value}T00:00:00+09:00');
  }
  return DateTime.tryParse(value);
}

/// One booking or schedule the AI read (REQ-013); data only — no number, address or action.
@immutable
class MailItem {
  const MailItem({
    required this.kind,
    required this.title,
    required this.start,
    this.end,
    this.allDay = false,
    this.place,
    this.amountText,
    required this.sourceIndex,
  });

  /// `booking`, `schedule`, `deadline` or `other`.
  final String kind;
  final String title;

  /// As the server sent it: a zoned ISO time, or `YYYY-MM-DD` when [allDay].
  final String start;
  final String? end;
  final bool allDay;
  final String? place;
  final String? amountText;
  final int sourceIndex;

  DateTime get startAt => _timeOf(start)!;
  DateTime? get endAt => _timeOf(end);
  bool get endIsDateOnly => end != null && _dateOnly.hasMatch(end!);

  /// `예약`, `일정`, `마감` or `기타`.
  String get kindLabel => switch (kind) {
    'booking' => '예약',
    'schedule' => '일정',
    'deadline' => '마감',
    _ => '기타',
  };

  Map<String, Object?> toJson() => {
    'kind': kind,
    'title': title,
    'start': start,
    'end': end,
    'allDay': allDay,
    'place': place,
    'amountText': amountText,
    'sourceIndex': sourceIndex,
  };

  static String? _optional(Object? value) =>
      value is String && value.trim().isNotEmpty ? value : null;

  /// Null for an item this app cannot show (no title, a time it cannot read, a bad source index).
  static MailItem? fromJson(Object? json, {required int sourceCount}) {
    if (json is! Map) return null;
    final title = json['title'];
    final start = json['start'];
    final index = json['sourceIndex'];
    if (title is! String || title.trim().isEmpty) return null;
    if (start is! String || _timeOf(start) == null) return null;
    if (index is! int || index < 0 || index >= sourceCount) return null;
    final end = _optional(json['end']);
    if (end != null && _timeOf(end) == null) return null;
    final kind = json['kind'];
    return MailItem(
      kind: const ['booking', 'schedule', 'deadline'].contains(kind)
          ? kind as String
          : 'other',
      title: title,
      start: start,
      end: end,
      allDay: json['allDay'] == true,
      place: _optional(json['place']),
      amountText: _optional(json['amountText']),
      sourceIndex: index,
    );
  }
}

/// REQ-013: what `POST /v1/mail/read` answered, with the sources the app sent; also the stored card (no body).
@immutable
class MailReading {
  MailReading({
    required this.answer,
    List<MailItem> items = const [],
    List<MailSource> sources = const [],
    this.notice,
    this.limitReached = false,
    List<String> reconnect = const [],
    List<String> missed = const [],
  }) : items = List.unmodifiable(items),
       sources = List.unmodifiable(sources),
       reconnect = List.unmodifiable(reconnect),
       missed = List.unmodifiable(missed);

  final String answer;

  /// At most 5.
  final List<MailItem> items;

  /// The messages sent, in the order sent ([MailItem.sourceIndex] points here).
  final List<MailSource> sources;
  final String? notice;
  final bool limitReached;

  /// REQ-019: the accounts that failed with a permission error while another succeeded (`Gmail`).
  final List<String> reconnect;

  /// REQ-019: the accounts that could not be searched for another reason (network, 5xx) while another succeeded.
  final List<String> missed;

  /// Reads the server answer; [sources] are the messages this app sent (the server never echoes them).
  static MailReading fromServer(
    Map<String, Object?> json,
    List<MailSource> sources, {
    List<String> reconnect = const [],
    List<String> missed = const [],
  }) {
    if (json['limitReached'] == true) {
      return MailReading(answer: '', limitReached: true);
    }
    final raw = json['items'];
    return MailReading(
      answer: json['answer'] is String ? json['answer']! as String : '',
      items: [
        if (raw is List)
          for (final item in raw)
            ?MailItem.fromJson(item, sourceCount: sources.length),
      ].take(mailBatchSize).toList(),
      sources: sources,
      notice: MailItem._optional(json['notice']),
      reconnect: reconnect,
      missed: missed,
    );
  }

  Map<String, Object?> toJson() => {
    'answer': answer,
    'items': [for (final i in items) i.toJson()],
    'sources': [for (final s in sources) s.toJson()],
    'notice': notice,
    if (reconnect.isNotEmpty) 'reconnect': reconnect,
    if (missed.isNotEmpty) 'missed': missed,
  };

  /// The stored form; null when a field is broken (the whole entry is then dropped, CHAT-004 rule).
  static MailReading? fromJson(Map<String, Object?> json) {
    final answer = json['answer'];
    final rawItems = json['items'];
    final rawSources = json['sources'];
    if (answer is! String || rawItems is! List || rawSources is! List) {
      return null;
    }
    final sources = rawSources.map(MailSource.fromJson).toList();
    if (sources.any((s) => s == null)) return null;
    final items = [
      for (final i in rawItems)
        MailItem.fromJson(i, sourceCount: sources.length),
    ];
    if (items.any((i) => i == null)) return null;
    final reconnect = json['reconnect'];
    final missed = json['missed'];
    return MailReading(
      answer: answer,
      items: items.cast(),
      sources: sources.cast(),
      notice: MailItem._optional(json['notice']),
      reconnect: reconnect is List
          ? reconnect.whereType<String>().toList()
          : const [],
      missed: missed is List ? missed.whereType<String>().toList() : const [],
    );
  }

  MailReading mapTexts(String Function(String) clean) => MailReading(
    answer: clean(answer),
    items: [
      for (final i in items)
        MailItem(
          kind: i.kind,
          title: clean(i.title),
          start: i.start,
          end: i.end,
          allDay: i.allDay,
          place: i.place == null ? null : clean(i.place!),
          amountText: i.amountText == null ? null : clean(i.amountText!),
          sourceIndex: i.sourceIndex,
        ),
    ],
    sources: [
      for (final s in sources)
        MailSource(
          account: s.account,
          from: clean(s.from),
          subject: clean(s.subject),
          received: s.received,
        ),
    ],
    notice: notice == null ? null : clean(notice!),
    limitReached: limitReached,
    reconnect: reconnect,
    missed: missed,
  );
}

final _phoneShape = RegExp(
  r'(?<![0-9])(?:\+?\d{1,3}[\s\-.]?)?\(?0?\d{1,3}\)?[\s\-.]?\d{3,4}[\s\-.]?\d{4}(?![0-9])|(?<![0-9])1\d{3}[\s\-.]?\d{4}(?![0-9])',
);
final _longDigitRun = RegExp(r'\d(?:[\s.\-]?\d){6,}');
final _addressShape = RegExp(
  r'(?:https?:\/\/|www\.)\S*|[a-z0-9][a-z0-9\-]*(?:\.[a-z0-9\-]+)*\.[a-z]{2,}(?:\/\S*)?(?![a-z0-9])',
  caseSensitive: false,
);

// @MX:NOTE: [AUTO] REQ-020 (OD-13 (A)): the same strip the server runs again on a `mail` history line, so a number
// or an address read from mail never reaches the intent model as something to call or open.
/// Phone numbers, 7+ digit runs (with hyphens, spaces or dots) and link or domain shapes become `…`.
String stripContactLike(String text) => text
    .replaceAll(_addressShape, '…')
    .replaceAll(_phoneShape, '…')
    .replaceAll(_longDigitRun, '…');

const mailHistoryChars = 120;
const _titleChars = 40;

/// `12/20 15:00` (Seoul), or `12/20` for an all-day item.
String mailItemTimeLabel(MailItem item) {
  final s = item.startAt.toUtc().add(seoulOffset);
  final day = '${s.month}/${s.day}';
  if (item.allDay) return day;
  return '$day ${s.hour}:${s.minute.toString().padLeft(2, '0')}';
}

/// REQ-020: the code-made `mail` history line: kind · title · start per item, numbers and addresses stripped,
/// 120 characters. Never the answer, the sources, the place or the amount.
String mailHistoryLine(MailReading reading) {
  if (reading.items.isEmpty) return '[메일] 찾은 예약·일정 없음';
  final body = reading.items
      .map(
        (i) => [
          i.kindLabel,
          truncateToCodePoints(i.title.trim(), _titleChars),
          mailItemTimeLabel(i),
        ].join(' · '),
      )
      .join('; ');
  return truncateToCodePoints(
    '[메일] ${stripContactLike(maskForStorage(body))}',
    mailHistoryChars,
  );
}
