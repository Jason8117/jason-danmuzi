// SPEC-INTG-001 AC-024: the review mode's banner sits on the app's base, over every screen, and only then.
import 'package:callmate/shell/connections.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_connections.dart';
import 'support/fake_location_reader.dart';
import 'support/shell_support.dart';

import 'package:callmate/shell/place_search.dart';

const banner = '검토용 가짜 연결';

void main() {
  testWidgets('on: the banner on today, tasks, me and the connections screen', (
    tester,
  ) async {
    await pumpShell(
      tester,
      tasks: mixedTasks(),
      overrides: [
        fakeConnectionsEnabledProvider.overrideWithValue(true),
        locationReaderProvider.overrideWithValue(FakeLocationReader()),
      ],
    );
    expect(find.text(banner), findsOneWidget);
    // The band fills the screen width, not just its text.
    expect(
      tester.getSize(find.byKey(const Key('fake-connections-banner'))).width,
      tester.view.physicalSize.width / tester.view.devicePixelRatio,
    );
    await tapAndSettle(tester, find.byKey(tabTasks));
    expect(find.text(banner), findsOneWidget);
    await tapAndSettle(tester, find.byKey(tabMe));
    expect(find.text(banner), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('me-item-연결 앱 · 스킬')));
    expect(find.byKey(const Key('connections-screen')), findsOneWidget);
    expect(find.text(banner), findsOneWidget);
  });

  testWidgets('off: no banner anywhere', (tester) async {
    await pumpShell(
      tester,
      tasks: mixedTasks(),
      overrides: [
        ...connectionFakes(),
        locationReaderProvider.overrideWithValue(FakeLocationReader()),
      ],
    );
    expect(find.text(banner), findsNothing);
    await tapAndSettle(tester, find.byKey(tabMe));
    await tapAndSettle(tester, find.byKey(const Key('me-item-연결 앱 · 스킬')));
    expect(find.text(banner), findsNothing);
  });
}
