// SPEC-WEB-001 M6 (PR②; REQ-019, REQ-020; AC-019c/d, AC-020a/b/c): a web run in the conversation — one card,
// source links through url_opener (https only), text evidence as text, and the stored line. Only fakes.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:callmate/shell/routine_feed.dart' show urlOpenerProvider;
import 'package:callmate/shell/run_feed.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'chat_test.dart' show pumpChat, ChatApp;
import 'intent_flow_test.dart' show intent;
import 'run_flow_test.dart' show FakeRunsRepository, runsServer, ask;
import 'support/fake_url_opener.dart';
import 'support/shell_support.dart';

AgentRun webRun({List<Map<String, Object?>> sources = const []}) =>
    AgentRun.fromJson({
      'id': 'r-1',
      'version': 4,
      'planVersion': 1,
      'status': 'completed',
      'request': '텀블러 가격 두 곳 비교해 줘',
      'steps': [
        {
          'id': 'a',
          'index': 0,
          'tool': 'web.read',
          'args': {'url': 'https://shop.example.com/item/tumbler'},
          'purpose': 'A몰 가격 읽기',
          'risk': 'R0',
          'status': 'done',
          'sourceKind': 'direct_read',
          'evidence': [
            {
              'id': 'ev-text',
              'kind': 'text',
              'mime': 'text/plain',
              'bytes': 80,
              'sha256': 'x',
              'at': '2026-11-26T03:00:02Z',
            },
          ],
        },
      ],
      'records': [
        {
          'at': '2026-11-26T03:00:02Z',
          'actor': 'ai',
          'type': 'tool_result',
          'stepId': 'a',
          'risk': 'R0',
          'text': 'shop.example.com/item/tumbler 읽음',
          'evidenceId': 'ev-text',
        },
        {
          'at': '2026-11-26T03:00:03Z',
          'actor': 'ai',
          'type': 'tool_result',
          'text': '화면',
          'evidenceId': 'ev-png',
        },
      ],
      'result': {
        'outcome': 'success',
        'summary': 'A몰이 18,000원이에요',
        'doneSteps': ['a'],
        'followUps': <Object>[],
        'comparison': {
          'title': '텀블러 가격 비교',
          'columns': ['가격'],
          'rows': [
            {
              'label': 'A몰',
              'cells': [
                {'text': '18,000원', 'check': 'verified', 'won': 18000},
              ],
              'sourceStep': 0,
              'url': 'shop.example.com/item/tumbler',
            },
          ],
        },
        'sources': sources.isEmpty
            ? [
                {
                  'where': 'shop.example.com/item/tumbler',
                  'kind': 'direct_read',
                },
              ]
            : sources,
        'sourceKinds': ['direct_read'],
      },
      'createdAt': '2026-11-26T03:00:00Z',
    });

class TextEvidenceRuns extends FakeRunsRepository {
  @override
  Future<Uint8List> evidence(String runId, String evidenceId) async {
    if (evidenceId != 'ev-text') return super.evidence(runId, evidenceId);
    log.add('evidence:$evidenceId');
    return Uint8List.fromList(
      utf8.encode(
        'url: shop.example.com/item/tumbler\nfetched: 2026-11-26T03:00:02.000Z\nstatus: 200\n\n텀블러 18,000원 무료 배송',
      ),
    );
  }
}

Future<(ChatApp, TextEvidenceRuns, FakeUrlOpener)> start(
  WidgetTester tester,
  AgentRun created,
) async {
  final runs = TextEvidenceRuns()..created = created;
  final opener = FakeUrlOpener();
  final app = await pumpChat(
    tester,
    intake: intent('task', confidence: 0.88),
    setup: (repo) => repo.serverInfoResult = runsServer,
    overrides: [
      runsRepositoryProvider.overrideWithValue(runs),
      urlOpenerProvider.overrideWithValue(opener),
    ],
  );
  return (app, runs, opener);
}

void main() {
  testWidgets(
    'one card with the table; a source opens through url_opener (AC-019d, AC-020a)',
    (tester) async {
      final (_, _, opener) = await start(tester, webRun());
      await ask(tester);
      expect(find.byType(RunCard), findsOneWidget);
      expect(find.text('텀블러 가격 비교'), findsOneWidget);
      expect(opener.opened, isEmpty);
      await tapAndSettle(
        tester,
        find.text('shop.example.com/item/tumbler · 직접 읽음'),
      );
      expect(opener.opened, ['https://shop.example.com/item/tumbler']);
    },
  );

  testWidgets('http and javascript: sources never reach url_opener (AC-020a)', (
    tester,
  ) async {
    final (_, _, opener) = await start(
      tester,
      webRun(
        sources: [
          {'where': 'http://a.example.com/x', 'kind': 'direct_read'},
          {'where': 'javascript:alert(1)', 'kind': 'direct_read'},
        ],
      ),
    );
    await ask(tester);
    await tapAndSettle(tester, find.text('http://a.example.com/x · 직접 읽음'));
    await tapAndSettle(tester, find.text('javascript:alert(1) · 직접 읽음'));
    expect(opener.opened, isEmpty);
  });

  testWidgets(
    '[읽은 글 보기] opens text with the address and time; a picture stays a picture (AC-019c)',
    (tester) async {
      final (_, runs, _) = await start(tester, webRun());
      await ask(tester);
      await tapAndSettle(tester, find.text('기록 보기'));
      await tapAndSettle(tester, find.text('읽은 글 보기'));
      expect(runs.log.last, 'evidence:ev-text');
      expect(find.byType(RunTextEvidenceView), findsOneWidget);
      expect(find.byKey(const Key('run-evidence-image')), findsNothing);
      expect(find.text('shop.example.com/item/tumbler'), findsWidgets);
      expect(find.textContaining('읽은 시각'), findsOneWidget);
      expect(find.text('텀블러 18,000원 무료 배송'), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await settle(tester);
      await tapAndSettle(tester, find.text('증거 보기'));
      expect(runs.log.last, 'evidence:ev-png');
      expect(find.byKey(const Key('run-evidence-image')), findsOneWidget);
    },
  );

  testWidgets(
    'the stored line keeps the table and source hosts, no evidence (AC-020b)',
    (tester) async {
      final (app, _, _) = await start(tester, webRun());
      await ask(tester);
      final stored = app.store.entries.whereType<ChatRun>().single;
      final json = jsonEncode(stored.toJson());
      expect(stored.comparison!.rows.single.cells.single.text, '18,000원');
      expect(stored.sourceHosts, ['shop.example.com']);
      // Rows keep only their host; the page text (the evidence) is never stored. Record lines stay as AGENT-001
      // keeps them (masked, cut).
      expect(stored.comparison!.rows.single.where, 'shop.example.com');
      expect(json, isNot(contains('ev-text')));
      expect(json, isNot(contains('무료 배송')));
    },
  );

  test('url_launcher is imported by one file only (AC-020c)', () {
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => f.readAsStringSync().contains('package:url_launcher/'))
        .map((f) => f.path)
        .toList();
    expect(files, ['lib/features/routines/alarms/platform_url_opener.dart']);
  });
}
