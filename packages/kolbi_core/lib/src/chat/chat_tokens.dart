import 'package:meta/meta.dart';

import 'chat_approval.dart' show amountSpanHedged, amountSpansIn;

// SPEC-CHAT-005 design.md §6: phone numbers, times and amounts in the assistant's words, the result bubble and
// the in-card transcript become chips. Narrow on purpose: a missing chip is better than a wrong one.

enum ChatTokenKind { phone, time, amount }

/// One chip: [start, end) of the text it was found in.
@immutable
class ChatToken {
  const ChatToken({
    required this.kind,
    required this.start,
    required this.end,
    required this.text,
    this.digits,
  });

  final ChatTokenKind kind;
  final int start;
  final int end;

  /// The shown characters.
  final String text;

  /// Only the digits, for a phone number; null otherwise.
  final String? digits;

  @override
  bool operator ==(Object other) =>
      other is ChatToken &&
      other.kind == kind &&
      other.start == start &&
      other.end == end &&
      other.text == text;

  @override
  int get hashCode => Object.hash(kind, start, end, text);

  @override
  String toString() => 'ChatToken(${kind.name}, $start, $end, $text)';
}

// 0 + area/mobile prefix, then two groups split by the same kind of mark (or none): 9 to 11 digits in all.
final _phone = RegExp(
  r'(?<![0-9][\-. ]?)0[0-9]{1,2}([\-. ]?)[0-9]{3,4}\1[0-9]{4}(?![\-. ]?[0-9])',
);
final _representative = RegExp(
  r'(?<![0-9][\-. ]?)(?:1588|1577|1644|1600|1661|1899)[\-. ]?[0-9]{4}(?![\-. ]?[0-9])',
);
final _clockTime = RegExp(
  r'(?<![0-9])(?:(?:오전|오후|저녁|아침|밤) ?)?(?:1[0-2]|[1-9])시(?!간)(?: ?(?:[0-5]?[0-9]분|반))?',
);
final _hhmm = RegExp(r'(?<![0-9:])(?:[01][0-9]|2[0-3]):[0-5][0-9](?![0-9:])');
final _nonDigit = RegExp('[^0-9]');
final _fullWidthDigit = RegExp('[０-９]');

/// The chips in [text], left to right (design.md §6.1): on an overlap the earlier one wins, and at the same
/// place phone > amount > time.
List<ChatToken> chatTokensFor(String text) {
  if (text.isEmpty) return const [];
  // Full-width digits read as ASCII; one character for one, so positions stay the same.
  final ascii = text.replaceAllMapped(
    _fullWidthDigit,
    (m) => String.fromCharCode(m[0]!.codeUnitAt(0) - 0xFF10 + 0x30),
  );
  final found = <(ChatToken, int)>[];
  void add(ChatTokenKind kind, int start, int end, int rank) {
    final shown = text.substring(start, end);
    found.add((
      ChatToken(
        kind: kind,
        start: start,
        end: end,
        text: shown,
        digits: kind == ChatTokenKind.phone
            ? ascii.substring(start, end).replaceAll(_nonDigit, '')
            : null,
      ),
      rank,
    ));
  }

  for (final m in _phone.allMatches(ascii)) {
    final digits = m[0]!.replaceAll(_nonDigit, '').length;
    if (digits >= 9 && digits <= 11) {
      add(ChatTokenKind.phone, m.start, m.end, 0);
    }
  }
  for (final m in _representative.allMatches(ascii)) {
    add(ChatTokenKind.phone, m.start, m.end, 0);
  }
  for (final (value, start, end) in amountSpansIn(ascii)) {
    if (value < 100 || value >= 100000000) continue;
    if (amountSpanHedged(ascii, start, end)) continue;
    add(ChatTokenKind.amount, start, end, 1);
  }
  for (final m in [
    ..._clockTime.allMatches(ascii),
    ..._hhmm.allMatches(ascii),
  ]) {
    add(ChatTokenKind.time, m.start, m.end, 2);
  }

  found.sort((a, b) {
    final s = a.$1.start.compareTo(b.$1.start);
    return s != 0 ? s : a.$2.compareTo(b.$2);
  });
  final out = <ChatToken>[];
  for (final (token, _) in found) {
    if (out.isNotEmpty && token.start < out.last.end) continue;
    out.add(token);
  }
  return out;
}
