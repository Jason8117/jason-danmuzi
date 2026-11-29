import 'package:characters/characters.dart';

import '../models/routine_models.dart';

// SPEC-ROUTINE-001 design.md D10 (OD-3): a fixed word rule that recognises "remind me every …" in the
// assistant. The sentence never leaves the device; the routine sheet lets the user correct every field.

const _requestPhrases = [
  '알려 주세요',
  '알려주세요',
  '알려 줘',
  '알려줘',
  '깨워 줘',
  '챙겨 줘',
  '알림',
];
const _callWords = ['전화', '통화', '걸어', '물어봐', '예약', '문의'];
const _particles = ['마다', '까지', '에'];
const _dayChars = '월화수목금토일';

/// The token without one trailing particle (마다, 까지, 에).
String _base(String token) {
  for (final p in _particles) {
    if (token.length > p.length && token.endsWith(p)) {
      return token.substring(0, token.length - p.length);
    }
  }
  return token;
}

/// The ISO weekdays a token names, or null: "수요일", "월수금", "월·수·금마다", "토일".
List<int>? _weekdaysOf(String token) {
  final base = _base(token);
  final full = RegExp('^([$_dayChars])요일\$').firstMatch(base);
  if (full != null) return [_dayChars.indexOf(full[1]!) + 1];
  final letters = base.replaceAll(RegExp('[·,]'), '');
  if (letters == '토일') return [6, 7];
  if (letters.length < 3 || letters.length > 7) return null;
  final days = <int>[];
  for (final ch in letters.split('')) {
    final index = _dayChars.indexOf(ch);
    if (index == -1 || (days.isNotEmpty && index + 1 <= days.last)) return null;
    days.add(index + 1);
  }
  return days;
}

enum _Repeat { weekdays, weekdaysWord, weekendWord, weekly, monthly, daily }

_Repeat? _repeatOf(String token) {
  final base = _base(token);
  for (final word in [token, base]) {
    switch (word) {
      case '매일' || '날마다':
        return _Repeat.daily;
      case '매주':
        return _Repeat.weekly;
      case '매달' || '매월':
        return _Repeat.monthly;
      case '평일':
        return _Repeat.weekdaysWord;
      case '주말':
        return _Repeat.weekendWord;
    }
  }
  return _weekdaysOf(token) != null ? _Repeat.weekdays : null;
}

final _dayWord = RegExp(r'^(\d{1,2})일$');

/// A time: optional part of day, the hour, then minutes or a standalone "반". A particle may follow.
final _timeExpr = RegExp(
  r'(?<=^|\s)(?:(오전|아침|새벽|낮|오후|저녁|밤)\s*)?(\d{1,2})시'
  r'(?:\s*(\d{1,2})분|\s*(반)(?=(?:에|까지|마다)?(?:\s|$)))?(?:에|까지|마다)?(?=\s|$)',
);

int? _hourFor(String? partOfDay, int n) {
  if (n > 23) return null;
  return switch (partOfDay) {
    '오전' || '아침' || '새벽' => n == 12 ? 0 : n,
    '낮' => n >= 1 && n <= 6 ? n + 12 : n,
    '오후' || '저녁' => n >= 1 && n <= 11 ? n + 12 : n,
    '밤' => n == 12 ? 0 : (n >= 5 && n <= 11 ? n + 12 : n),
    _ => n,
  };
}

String _two(int v) => v.toString().padLeft(2, '0');

/// A routine draft when [text] asks to be reminded on a repeat and mentions no call; otherwise null.
RoutineDraft? reminderDraftFor(String text) {
  if (_callWords.any(text.contains)) return null;
  if (!_requestPhrases.any(text.contains)) return null;

  final tokens = text.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
  final repeats = {for (final t in tokens) ?_repeatOf(t)};
  if (repeats.isEmpty) return null;

  // One repeat, by priority: weekday words > 평일·주말 > 매주 > 매달·매월 > 매일.
  final RoutineFreq freq;
  var weekdays = <int>[];
  int? dayOfMonth;
  if (repeats.contains(_Repeat.weekdays)) {
    freq = RoutineFreq.weekly;
    weekdays = {for (final t in tokens) ...?_weekdaysOf(t)}.toList()..sort();
  } else if (repeats.contains(_Repeat.weekdaysWord) ||
      repeats.contains(_Repeat.weekendWord)) {
    freq = RoutineFreq.weekly;
    weekdays = [
      if (repeats.contains(_Repeat.weekdaysWord)) ...[1, 2, 3, 4, 5],
      if (repeats.contains(_Repeat.weekendWord)) ...[6, 7],
    ];
  } else if (repeats.contains(_Repeat.weekly)) {
    freq = RoutineFreq.weekly;
    weekdays = [1];
  } else if (repeats.contains(_Repeat.monthly)) {
    freq = RoutineFreq.monthly;
    dayOfMonth = 1;
    for (final t in tokens) {
      final n = int.tryParse(_dayWord.firstMatch(_base(t))?[1] ?? '');
      if (n != null && n >= 1 && n <= 31) {
        dayOfMonth = n;
        break;
      }
    }
  } else {
    freq = RoutineFreq.daily;
  }

  // Title: the sentence without the request, time, repeat, weekday and (monthly) day words.
  var rest = text;
  for (final phrase in _requestPhrases) {
    rest = rest.replaceAll(phrase, ' ');
  }
  var time = '09:00';
  final match = _timeExpr.firstMatch(rest);
  if (match != null) {
    final hour = _hourFor(match[1], int.parse(match[2]!));
    final minute = match[4] != null ? 30 : int.tryParse(match[3] ?? '') ?? 0;
    if (hour != null && minute <= 59) {
      time = '${_two(hour)}:${_two(minute)}';
      rest = rest.replaceRange(match.start, match.end, ' ');
    }
  }
  final kept = [
    for (final t in rest.split(RegExp(r'\s+')))
      if (t.isNotEmpty &&
          _repeatOf(t) == null &&
          !(freq == RoutineFreq.monthly && _dayWord.hasMatch(_base(t))))
        t,
  ];
  var title = kept.join(' ').trim();
  if (title.characters.length > 40)
    title = title.characters.take(40).toString();
  if (title.isEmpty) title = '반복 알림';

  return RoutineDraft(
    title: title,
    schedule: RoutineSchedule(
      freq: freq,
      time: time,
      weekdays: weekdays,
      dayOfMonth: dayOfMonth,
    ),
  );
}
