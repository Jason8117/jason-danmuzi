// SPEC-CHAT-003 AC-001 (g), sync audit 1 S1: on a small phone at 1.5x, the schedule time sheet, the contacts
// consent sheet and the calendar preview sheet each keep their button on screen and clear of the tab pill, and
// one tap on it does the sheet's work once.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'chat_follow_up_test.dart' as fu;
import 'chat_test.dart' as ct;
import 'contacts_test.dart' as cn;
import 'schedule_test.dart' as st;
import 'support/fake_contacts.dart';
import 'support/shell_support.dart';

const small = Size(360, 640);
const pill = Key('tab-pill');

void expectClear(WidgetTester tester, Finder button) {
  final rect = tester.getRect(button);
  expect(rect.top, greaterThanOrEqualTo(0), reason: '$rect');
  expect(rect.bottom, lessThanOrEqualTo(small.height), reason: '$rect');
  expect(rect.left, greaterThanOrEqualTo(0), reason: '$rect');
  expect(rect.right, lessThanOrEqualTo(small.width), reason: '$rect');
  // The root sheet is drawn over the shell, so the pill (still laid out at the same height) sits under it: the
  // tap at the button's centre reaches the button and never the pill.
  final hits = tester
      .hitTestOnBinding(rect.center)
      .path
      .map((e) => e.target)
      .toSet();
  expect(hits, contains(tester.renderObject(button)));
  final pills = find.byKey(pill);
  if (pills.evaluate().isNotEmpty) {
    expect(hits.contains(tester.renderObject(pills)), isFalse);
  }
}

void main() {
  testWidgets('schedule time sheet: [적용] on screen, applies once', (
    tester,
  ) async {
    await ct.pumpChat(
      tester,
      intake: st.intake(),
      size: small,
      textScale: 1.5,
      setup: (r) => r.serverInfoResult = st.scheduling,
    );
    await ct.sendText(tester, '나중에 단무지한테 전화해 줘');
    await tester.ensureVisible(find.byKey(const Key('plan-call-at')));
    await tapAndSettle(tester, find.byKey(const Key('plan-call-at')));
    await tapAndSettle(tester, find.byKey(const Key('schedule-chip-1h')));
    final apply = find.byKey(const Key('schedule-sheet-apply'));
    expectClear(tester, apply);
    await tapAndSettle(tester, apply);
    expect(find.byKey(const Key('schedule-sheet')), findsNothing);
    expect(st.callAtText(tester), '오늘(11월 26일 목) 오후 1:00');
    expect(tester.takeException(), isNull);
  });

  testWidgets('contacts consent sheet: [허용] on screen, asks once', (
    tester,
  ) async {
    final contacts = FakeContacts(
      contacts: [cn.contact('어머니', '010-1111-2222')],
    );
    await ct.pumpChat(
      tester,
      prefs: ct.confirmMode,
      intake: cn.personIntake(),
      contacts: contacts,
      size: small,
      textScale: 1.5,
      setup: (r) => r.serverInfoResult = cn.server(const {'intake_target'}),
    );
    await ct.sendText(tester, '엄마한테 내일 7시에 모닝콜 해 줘');
    expectClear(tester, cn.allow);
    await tester.tap(cn.allow);
    await settle(tester);
    expect(contacts.requests, 1);
    expect(find.byKey(const Key('contacts-consent-sheet')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('calendar preview sheet: [추가] on screen, adds once', (
    tester,
  ) async {
    final (_, fakes) = await fu.pumpResult(
      tester,
      fu.done(fu.resultOutcome(nextActions: null)),
      size: small,
      textScale: 1.5,
    );
    final chip = find.byKey(fu.chip('add_calendar'));
    await tester.ensureVisible(chip);
    await settle(tester);
    await tapAndSettle(tester, chip);
    final add = find.byKey(const Key('calendar-add'));
    expectClear(tester, add);
    await tapAndSettle(tester, add);
    expect(fakes.device.inserted, hasLength(1));
    expect(tester.takeException(), isNull);
  });
}
