// SPEC-CHAT-005 M5: attachments and the connections sheet (AC-004, AC-020, AC-024, AC-025). Only fakes: a fake
// picker, the in-memory file store and a fake location port. Nothing reaches the server.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:callmate/core/chat/attachment_files.dart';
import 'package:callmate/core/chat/conversation_store.dart';
import 'package:callmate/features/assistant/attachments/attachment_picker.dart';
import 'package:callmate/features/places/location/location_reader.dart';
import 'package:callmate/shell/navigation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:kolbi_ui/kolbi_ui.dart' show KolbiAttachmentStrip;
import 'package:material_ui/material_ui.dart';

import 'chat_design_test.dart'
    show DesignApp, botLine, pumpDesign, readyIntake, userLine;
import 'support/shell_support.dart';

const mb = 1048576;

/// The first 16 bytes of the fake picture, as base64 (must never be stored).
final picture = Uint8List.fromList(List.generate(64, (i) => i + 1));
final pictureHead = base64Encode(picture.sublist(0, 16));

PickedAttachment picked(
  String name,
  int size, {
  AttachmentKind kind = AttachmentKind.image,
  String mime = 'image/jpeg',
}) => PickedAttachment(
  kind: kind,
  name: name,
  size: size,
  mime: mime,
  bytes: picture,
  path: '/tmp/picker/$name',
);

class FakeAttachmentPicker extends AttachmentPicker {
  FakeAttachmentPicker({this.camera = true});

  bool camera;
  AttachmentPick media = const AttachmentCancelled();
  AttachmentPick photo = const AttachmentCancelled();
  AttachmentPick files = const AttachmentCancelled();
  int clearCalls = 0;

  @override
  bool get canUseCamera => camera;

  @override
  Future<AttachmentPick> pickMedia() async => media;

  @override
  Future<AttachmentPick> takePhoto() async => photo;

  @override
  Future<AttachmentPick> pickFiles() async => files;

  @override
  Future<void> clearTemporaryFiles() async => clearCalls++;
}

class Attach {
  Attach(this.app, this.picker, this.files);
  final DesignApp app;
  final FakeAttachmentPicker picker;
  final MemoryAttachmentFileStore files;
}

Future<Attach> pumpAttach(
  WidgetTester tester, {
  FakeAttachmentPicker? picker,
  MemoryAttachmentFileStore? files,
  List<StoredChatEntry> seed = const [],
  MemoryConversationStore? store,
  Size size = const Size(390, 844),
  double textScale = 1,
  DateTime Function()? clock,
  IntakeResult? intake,
  LocationAccess location = LocationAccess.granted,
}) async {
  final p = picker ?? FakeAttachmentPicker();
  final f = files ?? MemoryAttachmentFileStore();
  final app = await pumpDesign(
    tester,
    seed: seed.isEmpty && (store == null || store.entries.isEmpty)
        ? [botLine('안녕하세요', 1)]
        : seed,
    store: store,
    size: size,
    textScale: textScale,
    clock: clock,
    intake: intake ?? readyIntake(),
    overrides: [
      attachmentPickerProvider.overrideWithValue(p),
      attachmentFileStoreProvider.overrideWithValue(f),
    ],
  );
  app.location.state = location;
  return Attach(app, p, f);
}

Future<void> openPlus(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('chat-plus')));
  await settle(tester);
}

Future<void> pick(WidgetTester tester, String item) async {
  await openPlus(tester);
  await tester.tap(find.byKey(Key(item)));
  await settle(tester);
}

Future<void> tapSend(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('home-intake-send')));
  await settle(tester);
}

String storedValue(DesignApp app) => [
  for (final key in app.preferences.getKeys())
    if (key.startsWith('chatHistory.')) '${app.preferences.get(key)}',
  for (final e in app.store.entries) jsonEncode(e.toJson()),
].join('\n');

Finder attachmentBubble() => find.byWidgetPredicate(
  (w) =>
      w.key is ValueKey<String> &&
      (w.key! as ValueKey<String>).value.startsWith('chat-attachment-'),
);

void main() {
  group('the [+] sheet with the picker (AC-004)', () {
    testWidgets(
      'the camera row follows canUseCamera; connections opens its sheet',
      (tester) async {
        final a = await pumpAttach(tester);
        await openPlus(tester);
        final keys = [
          'chat-attach-media',
          'chat-attach-camera',
          'chat-attach-file',
          'chat-attach-connections',
        ];
        final tops = [
          for (final k in keys) tester.getRect(find.byKey(Key(k))).top,
        ];
        expect([...tops]..sort(), tops);
        await tester.tap(find.byKey(const Key('chat-attach-connections')));
        await settle(tester);
        expect(find.byKey(const Key('chat-connections-sheet')), findsOneWidget);
        a.picker.camera = false;
        await tester.tapAt(const Offset(10, 10));
        await settle(tester);
        await openPlus(tester);
        expect(find.byKey(const Key('chat-attach-camera')), findsNothing);
        expect(find.byKey(const Key('chat-attach-media')), findsOneWidget);
        expect(find.byKey(const Key('chat-attach-file')), findsOneWidget);
      },
    );
  });

  group('picking, previewing and sending (AC-024)', () {
    testWidgets('preview, remove, send without words, then with words', (
      tester,
    ) async {
      final a = await pumpAttach(tester, size: const Size(390, 1200));
      a.picker.media = AttachmentPicked([
        picked('IMG_1.jpg', 1200000),
        picked('IMG_2.jpg', 1200000),
      ]);
      a.picker.files = AttachmentPicked([
        picked(
          '견적서.pdf',
          3400000,
          kind: AttachmentKind.file,
          mime: 'application/pdf',
        ),
      ]);
      await pick(tester, 'chat-attach-media');
      await pick(tester, 'chat-attach-file');
      final preview = find.byKey(const Key('chat-attach-preview'));
      expect(preview, findsOneWidget);
      expect(find.text('견적서.pdf · 3.4MB'), findsOneWidget);
      expect(find.text('AI는 아직 첨부를 읽지 못해요'), findsOneWidget);
      await tester.tap(find.byKey(const Key('chat-attach-remove-1')));
      await tester.pump();
      expect(find.byKey(const Key('chat-attach-remove-2')), findsNothing);
      // An empty input still sends: the end button is send, on.
      expect(find.byKey(const Key('chat-call')), findsNothing);
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('home-intake-send')))
            .onPressed,
        isNotNull,
      );
      await tapSend(tester);
      expect(attachmentBubble(), findsOneWidget);
      expect(preview, findsNothing);
      expect(find.text('AI는 아직 첨부를 읽지 못해요'), findsOneWidget);
      expect(a.app.calls.intakeCalls, isEmpty);
      expect(a.app.calls.createRequests, isEmpty);
      expect(a.files.files.length, 2);
      expect(a.files.discarded, hasLength(3));
      final entry = a.app.store.entries.whereType<UserAttachment>().single;
      expect(entry.items.map((i) => i.file), [
        '${entry.id}-0.jpg',
        '${entry.id}-1.pdf',
      ]);

      a.picker.media = AttachmentPicked([picked('IMG_3.jpg', 1000)]);
      await pick(tester, 'chat-attach-media');
      await tester.enterText(
        find.byKey(const Key('home-intake-field')),
        '내일 예약해 줘',
      );
      await tester.pump();
      await tapSend(tester);
      expect(a.app.calls.intakeCalls, ['내일 예약해 줘']);
      final kinds = [for (final e in a.app.store.entries) e.kind];
      expect(
        kinds.lastIndexOf('userAttachment'),
        lessThan(kinds.lastIndexOf('userSaid')),
      );
    });

    testWidgets('a bubble deleted takes its files; other files stay', (
      tester,
    ) async {
      final a = await pumpAttach(tester);
      a.picker.media = AttachmentPicked([picked('A.jpg', 10)]);
      await pick(tester, 'chat-attach-media');
      await tapSend(tester);
      a.picker.media = AttachmentPicked([picked('B.jpg', 10)]);
      await pick(tester, 'chat-attach-media');
      await tapSend(tester);
      expect(a.files.files.length, 2);
      final first = a.app.store.entries.whereType<UserAttachment>().first;
      final bubble = find.byKey(ValueKey('chat-entry-${first.id}'));
      await tester.ensureVisible(bubble);
      await Scrollable.ensureVisible(tester.element(bubble), alignment: 0.5);
      await tester.pump();
      await tester.longPress(bubble);
      await settle(tester);
      expect(find.byKey(const Key('chat-entry-copy')), findsNothing);
      await tester.tap(find.byKey(const Key('chat-entry-delete')));
      await settle(tester);
      expect(a.files.files.keys, [
        '${a.app.store.entries.whereType<UserAttachment>().single.id}-0.jpg',
      ]);
    });

    testWidgets(
      'clear-all leaves no file; the 31-day retention sweeps on restart',
      (tester) async {
        final files = MemoryAttachmentFileStore();
        final store = MemoryConversationStore();
        var a = await pumpAttach(tester, files: files, store: store);
        a.picker.media = AttachmentPicked([picked('A.jpg', 10)]);
        await pick(tester, 'chat-attach-media');
        await tapSend(tester);
        expect(files.files, hasLength(1));
        // 31 days later the app starts again: retention (30 days) removes the entry and its file.
        a = await pumpAttach(
          tester,
          files: files,
          store: store,
          clock: () => shellNow.add(const Duration(days: 31)),
        );
        await files.whenIdle();
        await tester.pump();
        expect(store.entries.whereType<UserAttachment>(), isEmpty);
        expect(files.files, isEmpty);

        a.app.chat.say('다시 시작해요');
        await settle(tester);
        a.picker.media = AttachmentPicked([picked('B.jpg', 10)]);
        await pick(tester, 'chat-attach-media');
        await tapSend(tester);
        expect(files.files, hasLength(1));
        await tester.tap(find.byKey(const Key('chat-menu')));
        await settle(tester);
        await tester.tap(find.byKey(const Key('chat-clear-all')));
        await settle(tester);
        await tester.tap(find.text('지우기').last);
        await settle(tester);
        expect(files.files, isEmpty);
      },
    );

    testWidgets(
      'limits: too big, too many, too much in all — each copy is discarded',
      (tester) async {
        final a = await pumpAttach(tester);
        a.picker.files = AttachmentPicked([
          picked(
            '견적서2.pdf',
            21 * mb,
            kind: AttachmentKind.file,
            mime: 'application/pdf',
          ),
        ]);
        await pick(tester, 'chat-attach-file');
        expect(find.text('견적서2.pdf은 너무 커서 붙이지 못했어요 (최대 20MB)'), findsOneWidget);
        expect(find.byKey(const Key('chat-attach-preview')), findsNothing);
        expect(a.files.discarded, ['/tmp/picker/견적서2.pdf']);

        a.picker.media = AttachmentPicked([
          for (var i = 0; i < 11; i++) picked('P$i.jpg', 10),
        ]);
        await pick(tester, 'chat-attach-media');
        expect(find.text('한 번에 10개까지 붙일 수 있어요'), findsOneWidget);
        expect(
          tester
              .widget<KolbiAttachmentStrip>(
                find.byKey(const Key('chat-attach-preview')),
              )
              .items,
          hasLength(10),
        );
        expect(a.files.discarded, contains('/tmp/picker/P10.jpg'));
      },
    );

    testWidgets('199MB in the preview: a 2MB file is refused', (tester) async {
      final a = await pumpAttach(tester);
      a.picker.media = AttachmentPicked([
        for (var i = 0; i < 2; i++)
          picked(
            'V$i.mp4',
            99 * mb + mb ~/ 2,
            kind: AttachmentKind.video,
            mime: 'video/mp4',
          ),
      ]);
      await pick(tester, 'chat-attach-media');
      a.picker.files = AttachmentPicked([
        picked(
          'c.pdf',
          2 * mb,
          kind: AttachmentKind.file,
          mime: 'application/pdf',
        ),
      ]);
      await pick(tester, 'chat-attach-file');
      expect(find.text('한 번에 200MB까지 붙일 수 있어요'), findsOneWidget);
      expect(a.files.discarded, contains('/tmp/picker/c.pdf'));
    });

    testWidgets('a refusal says where to turn it on; a cancel says nothing', (
      tester,
    ) async {
      final a = await pumpAttach(tester);
      a.picker.media = const AttachmentDenied(AttachmentSource.photos);
      await pick(tester, 'chat-attach-media');
      expect(find.text('설정 앱에서 콜비의 사진 접근을 켜 주세요'), findsOneWidget);
      expect(find.byKey(const Key('chat-attach-preview')), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
      a.picker.media = const AttachmentCancelled();
      await pick(tester, 'chat-attach-media');
      expect(find.byKey(const Key('chat-attach-notice')), findsNothing);
    });

    testWidgets('closing drops the preview and cleans the plugin copies once', (
      tester,
    ) async {
      final a = await pumpAttach(tester);
      a.picker.media = AttachmentPicked([
        picked('A.jpg', 10),
        picked('B.jpg', 10),
      ]);
      await pick(tester, 'chat-attach-media');
      await tester.tap(find.byKey(tabTasks).hitTestable());
      await settle(tester);
      expect(a.picker.clearCalls, 1);
      expect(a.files.discarded, ['/tmp/picker/A.jpg', '/tmp/picker/B.jpg']);
      openAssistant(appRouter(tester), text: true);
      await settle(tester);
      expect(find.byKey(const Key('chat-attach-preview')), findsNothing);
      expect(a.files.files, isEmpty);
    });

    testWidgets(
      'closing right after a send waits for the copy before cleaning',
      (tester) async {
        final a = await pumpAttach(tester);
        final hold = Completer<void>();
        a.files.holdCopies = hold;
        a.picker.media = AttachmentPicked([picked('A.jpg', 10)]);
        await pick(tester, 'chat-attach-media');
        await tester.tap(find.byKey(const Key('home-intake-send')));
        await tester.pump();
        await tester.tap(find.byKey(tabTasks).hitTestable());
        await settle(tester);
        expect(a.picker.clearCalls, 0);
        hold.complete();
        await settle(tester);
        expect(a.picker.clearCalls, 1);
        expect(a.files.files, hasLength(1));
      },
    );

    // Sync audit 1 S1: the send stays locked while the copy waits, so the words go to intake once, after the
    // attachment bubble.
    testWidgets(
      'a second tap or Enter while the copy waits sends nothing more; attachment first',
      (tester) async {
        final a = await pumpAttach(tester);
        final hold = Completer<void>();
        a.files.holdCopies = hold;
        a.picker.media = AttachmentPicked([picked('A.jpg', 10)]);
        await pick(tester, 'chat-attach-media');
        await tester.enterText(
          find.byKey(const Key('home-intake-field')),
          '내일 예약해 줘',
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('home-intake-send')));
        await tester.pump();
        expect(
          tester
              .widget<IconButton>(find.byKey(const Key('home-intake-send')))
              .onPressed,
          isNull,
        );
        await tester.tap(
          find.byKey(const Key('home-intake-send')),
          warnIfMissed: false,
        );
        await tester.pump();
        await tester.showKeyboard(find.byKey(const Key('home-intake-field')));
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pump();
        expect(a.app.calls.intakeCalls, isEmpty);
        hold.complete();
        await settle(tester);
        expect(a.app.calls.intakeCalls, ['내일 예약해 줘']);
        final kinds = [for (final e in a.app.store.entries) e.kind];
        expect(kinds.where((k) => k == 'userSaid'), hasLength(1));
        expect(kinds.where((k) => k == 'userAttachment'), hasLength(1));
        expect(
          kinds.indexOf('userAttachment'),
          lessThan(kinds.indexOf('userSaid')),
        );
      },
    );
  });

  group('sweeps racing sends (AC-024 (12))', () {
    testWidgets('a delete while a copy waits keeps the new file', (
      tester,
    ) async {
      final a = await pumpAttach(
        tester,
        seed: [botLine('지울 말', 2), userLine('남는 말', 1)],
      );
      final hold = Completer<void>();
      a.files.holdCopies = hold;
      a.picker.media = AttachmentPicked([picked('A.jpg', 10)]);
      await pick(tester, 'chat-attach-media');
      await tester.tap(find.byKey(const Key('home-intake-send')));
      await tester.pump();
      a.app.chat.removeEntries([a.app.store.entries.first.id]);
      await tester.pump();
      hold.complete();
      await settle(tester);
      final entry = a.app.store.entries.whereType<UserAttachment>().single;
      expect(a.files.files.keys, ['${entry.id}-0.jpg']);
    });

    testWidgets('A then B, a delete between: both files stay', (tester) async {
      final a = await pumpAttach(tester, seed: [botLine('지울 말', 2)]);
      a.picker.media = AttachmentPicked([picked('A.jpg', 10)]);
      await pick(tester, 'chat-attach-media');
      await tester.tap(find.byKey(const Key('home-intake-send')));
      final hold = Completer<void>();
      a.files.holdCopies = hold;
      a.picker.media = AttachmentPicked([
        picked('B.mp4', 10, kind: AttachmentKind.video, mime: 'video/mp4'),
      ]);
      await pick(tester, 'chat-attach-media');
      await tester.tap(find.byKey(const Key('home-intake-send')));
      await tester.pump();
      a.app.chat.removeEntries([a.app.store.entries.first.id]);
      hold.complete();
      await settle(tester);
      await a.files.whenIdle();
      expect(a.app.store.entries.whereType<UserAttachment>(), hasLength(2));
      expect(a.files.files, hasLength(2));
    });

    testWidgets('a failed copy does not stop the queue', (tester) async {
      final a = await pumpAttach(tester);
      a.files.failCopies = 1;
      a.picker.media = AttachmentPicked([picked('A.jpg', 10)]);
      await pick(tester, 'chat-attach-media');
      await tapSend(tester);
      a.picker.media = AttachmentPicked([picked('B.jpg', 10)]);
      await pick(tester, 'chat-attach-media');
      await tapSend(tester);
      expect(a.files.files, hasLength(1));
      expect(find.text('파일이 이 기기에 없어요'), findsOneWidget);
    });

    testWidgets('clear-all during a send: no bubble, no file', (tester) async {
      final a = await pumpAttach(tester);
      final hold = Completer<void>();
      a.files.holdCopies = hold;
      a.picker.media = AttachmentPicked([picked('A.jpg', 10)]);
      await pick(tester, 'chat-attach-media');
      await tester.tap(find.byKey(const Key('home-intake-send')));
      await tester.pump();
      a.app.container.read(chatHistoryProvider).clearAll();
      hold.complete();
      await settle(tester);
      await a.files.whenIdle();
      expect(a.app.store.entries.whereType<UserAttachment>(), isEmpty);
      expect(a.files.files, isEmpty);
      expect(attachmentBubble(), findsNothing);
    });

    testWidgets('over 500MB the newest entry stays and the oldest files go', (
      tester,
    ) async {
      final a = await pumpAttach(tester);
      for (final name in ['V1.mp4', 'V2.mp4', 'V3.mp4']) {
        a.picker.media = AttachmentPicked([
          picked(name, 10, kind: AttachmentKind.video, mime: 'video/mp4'),
        ]);
        await pick(tester, 'chat-attach-media');
        await tapSend(tester);
      }
      // Make the stored files large: 3 × 200MB.
      for (final k in [...a.files.files.keys]) {
        a.files.files[k] = Uint8List(200 * mb);
      }
      a.picker.media = AttachmentPicked([picked('small.jpg', 10)]);
      await pick(tester, 'chat-attach-media');
      await tapSend(tester);
      await a.files.whenIdle();
      final ids = a.app.store.entries
          .whereType<UserAttachment>()
          .map((e) => e.id)
          .toList();
      expect(a.files.files.containsKey('${ids.first}-0.mp4'), isFalse);
      expect(a.files.files.containsKey('${ids.last}-0.jpg'), isTrue);
    });
  });

  group('stored values and the web store (AC-020, AC-024 (11))', () {
    testWidgets(
      'only names, sizes, kinds and file names; masked names; redrawn from the store',
      (tester) async {
        final files = MemoryAttachmentFileStore();
        final store = MemoryConversationStore();
        var a = await pumpAttach(tester, files: files, store: store);
        a.picker.files = AttachmentPicked([
          picked(
            '카드 4111111111111111.pdf',
            10,
            kind: AttachmentKind.file,
            mime: 'application/pdf',
          ),
        ]);
        a.picker.media = AttachmentPicked([picked('IMG_1.jpg', 64)]);
        await pick(tester, 'chat-attach-file');
        await pick(tester, 'chat-attach-media');
        await tapSend(tester);
        final value = storedValue(a.app);
        expect(value.contains(pictureHead), isFalse);
        expect(value.contains('4111111111111111'), isFalse);
        expect(value.contains('AI는 아직 첨부를 읽지 못해요'), isFalse);
        expect(find.textContaining('카드 ••••.pdf'), findsOneWidget);
        final entry = store.entries.whereType<UserAttachment>().single;
        expect(entry.items.first.file, '${entry.id}-0.pdf');
        final items = ((entry.toJson()['payload']! as Map)['items']! as List)
            .cast<Map>();
        for (final i in items) {
          expect(i.keys.toSet(), {'kind', 'name', 'size', 'mime', 'file'});
        }
        // Redrawn with the same store and files: the picture is there.
        a = await pumpAttach(tester, files: files, store: store);
        expect(attachmentBubble(), findsOneWidget);
        expect(find.text('파일이 이 기기에 없어요'), findsNothing);
        expect(find.byType(Image), findsWidgets);
        // A new (empty) session store: the bubble says the file is gone, without overflow.
        a = await pumpAttach(tester, store: store);
        expect(tester.takeException(), isNull);
        expect(find.text('파일이 이 기기에 없어요'), findsOneWidget);
        expect(find.textContaining('IMG_1.jpg'), findsOneWidget);
      },
    );
  });

  group('the connections sheet (AC-025)', () {
    Future<Attach> openConnections(
      WidgetTester tester,
      LocationAccess access,
    ) async {
      final a = await pumpAttach(tester, location: access);
      await pick(tester, 'chat-attach-connections');
      return a;
    }

    // SPEC-INTG-001 REQ-002 replaced the seven "준비 중" rows with the connections list; the location row still
    // only reads the state (never asks) and opening the sheet stores nothing in the chat records.
    testWidgets(
      'the connections list, location read but never asked, nothing stored',
      (tester) async {
        final handle = tester.ensureSemantics();
        final a = await openConnections(tester, LocationAccess.granted);
        final before = storedValue(a.app);
        expect(find.byKey(const Key('chat-connections-sheet')), findsOneWidget);
        expect(find.byKey(const Key('connections-list')), findsOneWidget);
        expect(find.text('곧 연결할 수 있어요 (7)'), findsNothing);
        // SPEC-INTG-002 AC-001 b: Gmail moved to Google and Outlook to Microsoft (non-release build); no soon
        // fold is left, and the rows keep the touch height.
        expect(find.byKey(const Key('connections-soon')), findsNothing);
        final outlook = find.byKey(const Key('connection-outlookMail'));
        expect(tester.getSize(outlook).height, greaterThanOrEqualTo(48));
        expect(
          find.descendant(
            of: find.byKey(const Key('connection-location')),
            matching: find.text('연결됨'),
          ),
          findsOneWidget,
        );
        final rows = [
          'deviceContacts',
          'deviceCalendar',
          'location',
          'maps',
          'deviceMail',
          'googleCalendar',
          'googleMaps',
        ];
        final tops = [
          for (final r in rows)
            tester.getRect(find.byKey(Key('connection-$r'))).top,
        ];
        expect([...tops]..sort(), tops);
        expect(find.text('연결하지 않은 앱의 정보는 읽지 않아요'), findsOneWidget);
        await tester.tapAt(const Offset(10, 10));
        await settle(tester);
        expect(a.app.location.requestCalls, 0);
        expect(storedValue(a.app), before);
        handle.dispose();
      },
    );

    testWidgets('the location states read without asking', (tester) async {
      for (final (access, text) in [
        (LocationAccess.notDetermined, '연결 안 됨'),
        (LocationAccess.denied, '연결 안 됨'),
        (LocationAccess.deniedForever, '권한 거부'),
        (LocationAccess.unavailable, '이 기기에서는 쓸 수 없어요'),
      ]) {
        final a = await openConnections(tester, access);
        expect(
          find.descendant(
            of: find.byKey(const Key('connection-location')),
            matching: find.text(text),
          ),
          findsOneWidget,
          reason: '$access',
        );
        expect(a.app.location.requestCalls, 0);
      }
    });
  });
}
