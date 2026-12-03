// SPEC-SHELL-001 AC-015, AC-016 (today, design.md D5) and the tonal [내 정보 입력] button, rewritten for
// SPEC-CHAT-003 AC-003 (OD-2 (A)): the today screen's first part is now the empty conversation's first look.
import 'package:callmate/features/calls/domain/call_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'support/shell_support.dart';

Finder inToday(Finder finder) =>
    find.descendant(of: find.byKey(chatScreen), matching: finder);

/// The mixed set plus a finished, connected call, so "최근 장소" has an entry.
List<CallTask> withRecentPlace() => [
  ...mixedTasks(),
  shellTask(
    'f',
    '동네 세탁소',
    status: 'completed',
    outcome: successOutcome(),
    updatedAt: '2026-11-24T10:00:00+09:00',
  ),
];

const profile = {'requesterName': '지은', 'trustNoticeAcknowledged': true};

void main() {
  setUpAll(() => initializeDateFormatting('ko'));

  testWidgets('the empty conversation keeps date, greeting and recent places', (
    tester,
  ) async {
    // (1) SPEC-CHAT-003 AC-003: date, greeting, then the request box with "최근 장소"; no briefing, no shortcuts.
    await pumpShell(tester, tasks: withRecentPlace(), prefs: profile);
    final order = [
      find.text('11월 26일 목요일'),
      find.text('좋은 오후예요, 지은 님.'),
      find.text('최근 장소'),
    ];
    final tops = [
      for (final f in order) tester.getTopLeft(inToday(f).first).dy,
    ];
    for (var i = 1; i < tops.length; i++) {
      expect(tops[i], greaterThan(tops[i - 1]), reason: 'item $i');
    }
    for (final key in [
      'today-briefing',
      'shortcut-call',
      'shortcut-search',
      'shortcut-calendar',
      'shortcut-mail',
      'today-approvals-count',
    ]) {
      expect(find.byKey(Key(key)), findsNothing, reason: key);
    }
    expect(find.byKey(const Key('chat-profile-prompt')), findsNothing);
    // The finished tasks are not listed in the conversation's first look.
    expect(inToday(find.text('관리사무소')), findsNothing);

    // (2) no tasks: the same first look, nothing about "오늘 맡긴 일"
    await pumpShell(tester, prefs: profile);
    expect(find.byKey(const Key('chat-welcome')), findsOneWidget);
    expect(find.text('오늘은 맡긴 일이 없어요.'), findsNothing);
  });

  testWidgets('greeting follows the time of day', (tester) async {
    for (final (hour, greeting) in [
      (9, '좋은 아침이에요'),
      (14, '좋은 오후예요'),
      (21, '좋은 저녁이에요'),
    ]) {
      // Seoul hour → UTC
      await pumpShell(
        tester,
        tasks: mixedTasks(),
        prefs: profile,
        now: DateTime.utc(2026, 11, 26, hour - 9),
      );
      expect(
        find.textContaining(RegExp('^$greeting')),
        findsOneWidget,
        reason: '$hour',
      );
    }
    // Without a name the greeting ends after the time of day.
    await pumpShell(
      tester,
      tasks: mixedTasks(),
      prefs: const {'trustNoticeAcknowledged': true},
    );
    expect(find.text('좋은 오후예요.'), findsOneWidget);
  });

  // SPEC-CHAT-003 AC-003: a recent place starts a request in the input; nothing is sent.
  testWidgets('a recent place fills the input without sending', (tester) async {
    final repo = await pumpShell(
      tester,
      tasks: withRecentPlace(),
      prefs: profile,
    );
    await tapAndSettle(tester, inToday(find.textContaining('동네 세탁소')).first);
    final field = tester.widget<TextField>(
      find.byKey(const Key('home-intake-field')),
    );
    expect(field.controller!.text, '동네 세탁소에 ');
    expect(repo.createRequests, isEmpty);
  });

  testWidgets('the profile prompt uses the tonal colors', (tester) async {
    final handle = tester.ensureSemantics();
    for (final dark in [false, true]) {
      await pumpShell(
        tester,
        tasks: mixedTasks(),
        prefs: const {'trustNoticeAcknowledged': true},
        dark: dark,
      );
      final button = find.ancestor(
        of: find.text('내 정보 입력'),
        matching: find.byType(FilledButton),
      );
      final style = tester.widget<FilledButton>(button).style!;
      final scheme = Theme.of(tester.element(button)).colorScheme;
      expect(
        style.backgroundColor?.resolve({}),
        scheme.primaryContainer,
        reason: 'dark=$dark',
      );
      expect(
        style.foregroundColor?.resolve({}),
        scheme.onPrimaryContainer,
        reason: 'dark=$dark',
      );
      await expectLater(
        tester,
        meetsGuideline(textContrastGuideline),
        reason: 'dark=$dark',
      );
    }
    handle.dispose();
  });
}
