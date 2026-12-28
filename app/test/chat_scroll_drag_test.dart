// Owner sim check 2026-12-28: a slow upward drag on a long conversation was pulled back to the bottom, so earlier
// messages could not be read.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'chat_design_test.dart' show pumpDesign, longHistory;
import 'support/shell_support.dart';

void main() {
  testWidgets('a slow upward drag moves the history away from the bottom', (
    tester,
  ) async {
    await pumpDesign(tester, seed: longHistory(40));
    await settle(tester);
    final list = find.byKey(const Key('chat-thread'));
    final drag = await tester.startGesture(tester.getCenter(list));
    for (var i = 0; i < 60; i++) {
      await drag.moveBy(const Offset(0, 4));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await drag.up();
    await settle(tester);
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)).first,
        )
        .position;
    expect(position.extentAfter, greaterThan(100));
  });
}
