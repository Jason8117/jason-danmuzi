// SPEC-WEB-001 screen check 1 (finding 1): the caller's name is asked only when a call is about to be set up.
// A web-only request (a run of R0 reads, a lookup) goes on without it; a call request still asks first.
import 'package:callmate/shell/run_feed.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'chat_test.dart' show pumpChat, sendText;
import 'intent_flow_test.dart' show intent;
import 'intent_card_actions_test.dart' show chatOf, intentServer;
import 'run_flow_test.dart' show FakeRunsRepository, runsServer, run;

/// Nobody has typed a name yet.
const unnamed = <String, Object>{
  'trustNoticeAcknowledged': true,
  'androidSpeechServiceNoticeAcknowledged': true,
  'callStartMode': 'confirm',
};

void main() {
  testWidgets('a web comparison run starts without the name form', (
    tester,
  ) async {
    final runs = FakeRunsRepository()..created = run();
    final app = await pumpChat(
      tester,
      prefs: unnamed,
      intake: intent('task', confidence: 0.88),
      setup: (repo) => repo.serverInfoResult = runsServer,
      overrides: [runsRepositoryProvider.overrideWithValue(runs)],
    );
    await sendText(
      tester,
      'shop.example.test랑 mall.example.test에서 무선 이어폰 가격 비교해 줘',
    );
    expect(app.calls.intakeCalls, hasLength(1));
    expect(runs.log, [
      'create:shop.example.test랑 mall.example.test에서 무선 이어폰 가격 비교해 줘',
    ]);
    expect(chatOf(tester).pending, isNot(isA<ProfilePrompt>()));
    expect(find.text('전화할 때 상대에게 알려 드릴 이름을 먼저 알려 주세요'), findsNothing);
    expect(find.byType(RunCard), findsOneWidget);
  });

  testWidgets('a call request still asks for the name first, then goes on', (
    tester,
  ) async {
    final app = await pumpChat(
      tester,
      prefs: unnamed,
      intake: intent('call'),
      setup: (repo) => repo.serverInfoValue = intentServer,
    );
    await sendText(tester, 'OO치과에 전화해서 예약해 줘');
    expect(chatOf(tester).pending, isA<ProfilePrompt>());
    expect(app.calls.callLog, isNot(contains('create')));
    await tester.enterText(find.byKey(const Key('chat-profile-name')), '김민수');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat-profile-save')));
    await tester.pumpAndSettle();
    // The same reading goes on to the call card; the sentence is not read again.
    expect(chatOf(tester).pending, isA<ConfirmPrompt>());
    expect(app.calls.intakeCalls, hasLength(1));
  });
}
