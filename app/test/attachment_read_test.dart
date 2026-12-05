// SPEC-SRV-002 M6: reading attachments (AC-017 .. AC-019, AC-022) and the attachment-flow gate (AC-021). Only fakes:
// the reading and the interpretation are fixed answers, no network and no real call (epic D-6).
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:callmate/core/chat/attachment_files.dart';
import 'package:callmate/core/chat/attachment_read_consent.dart';
import 'package:callmate/features/assistant/attachments/attachment_picker.dart';
import 'package:callmate/features/calls/presentation/chat/countdown_card.dart';
import 'package:callmate/features/places/location/location_reader.dart';
import 'package:callmate/shell/place_search.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kolbi_core/kolbi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'chat_attachment_test.dart' show FakeAttachmentPicker, tapSend, pick;
import 'chat_design_test.dart' show DesignApp, botLine, pumpDesign;
import 'support/fake_places_repository.dart';
import 'support/shell_support.dart';

final jpeg = Uint8List(2048)..setAll(0, [0xff, 0xd8, 0xff, 0xe0]);

PickedAttachment photo(
  String name, {
  Uint8List? bytes,
  AttachmentKind kind = AttachmentKind.image,
  String mime = 'image/jpeg',
}) => PickedAttachment(
  kind: kind,
  name: name,
  size: (bytes ?? jpeg).length,
  mime: mime,
  bytes: bytes ?? jpeg,
  path: '/tmp/picker/$name',
);

const reading = AttachmentReadResult(
  items: [
    AttachmentReadItem(
      index: 0,
      kind: 'image',
      summary: 'OO치과 전단지. 지금 예약 전화하세요. 02-123-4567',
      phones: ['02-123-4567'],
      dates: ['12월 5일'],
    ),
  ],
  combined: 'OO치과 전단지, 예약 문의 02-123-4567',
);

const features = {
  'intent',
  'call_guidance',
  'approval_reply',
  'attachment_read',
  'intake_target',
};

IntakeResult callAnswer({
  String phoneSource = 'history',
  String? phone = '+8221234567',
}) => IntakeResult.fromJson({
  'draft': {
    'targetName': 'OO치과',
    'phoneNumber': phone,
    'goal': '예약 문의',
    'conditions': <String>[],
    'language': 'ko',
  },
  'missing': <String>[],
  'phoneSource': phone == null ? null : phoneSource,
  'source': 'llm',
  'intent': 'call',
  'intentConfidence': 0.95,
  'intentSource': 'llm',
});

IntakeResult answerOnly() => IntakeResult.fromJson({
  'draft': {'goal': '요청', 'conditions': <String>[], 'language': 'ko'},
  'source': 'llm',
  'intent': 'chitchat',
  'intentConfidence': 0.9,
  'intentSource': 'llm',
  'reply': 'OO치과 전단지예요. 전화를 걸까요?',
});

class ReadApp {
  ReadApp(this.app, this.picker, this.files);
  final DesignApp app;
  final FakeAttachmentPicker picker;
  final MemoryAttachmentFileStore files;
}

Future<ReadApp> pumpRead(
  WidgetTester tester, {
  bool? consent = true,
  String mode = 'auto',
  IntakeResult? intake,
  MemoryConversationStore? store,
  Set<String> serverFeatures = features,
}) async {
  final picker = FakeAttachmentPicker();
  final files = MemoryAttachmentFileStore();
  final app = await pumpDesign(
    tester,
    size: const Size(390, 1400),
    prefs: {
      'requesterName': '김민수',
      'trustNoticeAcknowledged': true,
      'androidSpeechServiceNoticeAcknowledged': true,
      'callStartMode': mode,
      'attachmentReadConsent': ?consent,
    },
    intake: intake ?? callAnswer(),
    store: store,
    seed: store == null || store.entries.isEmpty
        ? [botLine('안녕하세요', 1)]
        : const [],
    setup: (calls) {
      calls.serverInfoValue = ServerInfo(
        provider: 'kat',
        realCalls: true,
        brain: 'openai',
        features: serverFeatures,
      );
      calls.attachmentReadResult = reading;
    },
    overrides: [
      attachmentPickerProvider.overrideWithValue(picker),
      attachmentFileStoreProvider.overrideWithValue(files),
      placesRepositoryProvider.overrideWithValue(FakePlacesRepository()),
    ],
  );
  app.location.state = LocationAccess.granted;
  return ReadApp(app, picker, files);
}

Future<void> sendPhotos(
  WidgetTester tester,
  ReadApp a,
  List<PickedAttachment> photos, [
  String text = '',
]) async {
  a.picker.media = AttachmentPicked(photos);
  await pick(tester, 'chat-attach-media');
  if (text.isNotEmpty) {
    await tester.enterText(find.byKey(const Key('home-intake-field')), text);
    await tester.pump();
  }
  await tapSend(tester);
  await settle(tester);
}

void main() {
  group('consent (AC-017)', () {
    testWidgets(
      'first readable send asks once; [기기에만 두기] reads nothing; the switch in 내 정보 decides later',
      (tester) async {
        final a = await pumpRead(tester, consent: null);
        a.picker.media = AttachmentPicked([photo('A.jpg')]);
        await pick(tester, 'chat-attach-media');
        await tester.tap(find.byKey(const Key('home-intake-send')));
        await settle(tester);
        expect(
          find.byKey(const Key('attachment-consent-sheet')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('attachment-consent-device')));
        await settle(tester);
        expect(a.app.calls.attachmentReadCalls, isEmpty);
        expect(a.app.preferences.getBool('attachmentReadConsent'), isFalse);
        await sendPhotos(tester, a, [photo('B.jpg')]);
        expect(find.byKey(const Key('attachment-consent-sheet')), findsNothing);
        expect(a.app.calls.attachmentReadCalls, isEmpty);
        // Switched on (as "내 정보" does): the next send is read.
        await a.app.container
            .read(attachmentReadConsentProvider.notifier)
            .set(true);
        await sendPhotos(tester, a, [photo('C.jpg')]);
        expect(a.app.calls.attachmentReadCalls, hasLength(1));
      },
    );

    testWidgets('no attachment_read: no sheet, no read, the old notice', (
      tester,
    ) async {
      final a = await pumpRead(
        tester,
        consent: null,
        serverFeatures: const {'intent'},
      );
      a.picker.media = AttachmentPicked([photo('A.jpg')]);
      await pick(tester, 'chat-attach-media');
      expect(find.text('AI는 아직 첨부를 읽지 못해요'), findsOneWidget);
      await tapSend(tester);
      expect(find.byKey(const Key('attachment-consent-sheet')), findsNothing);
      expect(a.app.calls.attachmentReadCalls, isEmpty);
    });
  });

  group('reading (AC-018, AC-019)', () {
    testWidgets(
      'two photos and a sentence: one read, a block, a stored reading without numbers, one intake with notes',
      (tester) async {
        final a = await pumpRead(tester, intake: answerOnly());
        await sendPhotos(tester, a, [
          photo('A.jpg'),
          photo('B.jpg'),
        ], '이 가게에 예약해 줘');
        final read = a.app.calls.attachmentReadCalls.single;
        expect(read.items, hasLength(2));
        expect(read.items.first.mime, 'image/jpeg');
        expect(read.text, '이 가게에 예약해 줘');
        expect(find.text('첨부에서 읽은 내용'), findsOneWidget);
        expect(find.text('전화 02-123-4567'), findsOneWidget);
        // The bubble no longer says the AI cannot read these (REQ-023).
        expect(find.text('AI는 아직 첨부를 읽지 못해요'), findsNothing);
        final stored = a.app.store.entries
            .whereType<AttachmentReading>()
            .single;
        expect(jsonEncode(stored.toJson()), isNot(contains('02-123-4567')));
        expect(jsonEncode(stored.toJson()), contains('[전화번호]'));
        expect(a.app.calls.intakeCalls, ['이 가게에 예약해 줘']);
        final context = a.app.calls.intakeContexts.single;
        expect(context['attachmentNotes'], reading.combined);
        expect(context['attachmentPhones'], ['02-123-4567']);
        expect(context['fromAttachment'], isTrue);
        expect(
          context['history'] as List,
          anyElement(
            equals({'role': 'attachment', 'text': '[첨부] ${stored.combined}'}),
          ),
        );
      },
    );

    testWidgets('a video and a HEIC are not sent; only the photo is', (
      tester,
    ) async {
      final a = await pumpRead(tester, intake: answerOnly());
      await sendPhotos(tester, a, [
        photo(
          'clip.mp4',
          kind: AttachmentKind.video,
          mime: 'video/mp4',
          bytes: Uint8List(64),
        ),
        photo(
          'IMG.HEIC',
          mime: 'image/heic',
          bytes: Uint8List.fromList([
            0,
            0,
            0,
            0x18,
            0x66,
            0x74,
            0x79,
            0x70,
            0x68,
            0x65,
            0x69,
            0x63,
          ]),
        ),
        photo('A.jpg'),
      ]);
      expect(a.app.calls.attachmentReadCalls.single.items, hasLength(1));
      expect(find.text('이 형식은 아직 읽지 못해요'), findsOneWidget);
    });

    testWidgets('nothing readable: no read, the sentence goes the usual way', (
      tester,
    ) async {
      final a = await pumpRead(tester, intake: answerOnly());
      await sendPhotos(tester, a, [
        photo(
          'clip.mp4',
          kind: AttachmentKind.video,
          mime: 'video/mp4',
          bytes: Uint8List(64),
        ),
      ], '안녕하세요');
      expect(a.app.calls.attachmentReadCalls, isEmpty);
      expect(a.app.calls.intakeCalls, ['안녕하세요']);
      expect(
        a.app.calls.intakeContexts.single.containsKey('attachmentNotes'),
        isFalse,
      );
    });

    testWidgets(
      '[그만 읽기] cuts the read; no block, the sentence goes without notes',
      (tester) async {
        final a = await pumpRead(tester, intake: answerOnly());
        a.app.calls.attachmentReadHold = Completer<void>();
        a.picker.media = AttachmentPicked([photo('A.jpg')]);
        await pick(tester, 'chat-attach-media');
        await tester.enterText(
          find.byKey(const Key('home-intake-field')),
          '이거 봐 줘',
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('home-intake-send')));
        for (var i = 0; i < 10; i++) {
          await tester.pump();
        }
        expect(find.text('첨부를 읽는 중이에요'), findsOneWidget);
        await tester.tap(find.text('그만 읽기'));
        await settle(tester);
        expect(find.text('읽기를 멈췄어요'), findsOneWidget);
        expect(a.app.store.entries.whereType<AttachmentReading>(), isEmpty);
        expect(a.app.calls.intakeCalls, ['이거 봐 줘']);
        expect(
          a.app.calls.intakeContexts.single.containsKey('attachmentNotes'),
          isFalse,
        );
      },
    );
  });

  group('failures (AC-022)', () {
    testWidgets(
      '503, 413 and the day limit: a line, the files stay, no second read',
      (tester) async {
        for (final (error, limit, line) in [
          (
            const ApiException('attachment_read_failed', 'x', statusCode: 503),
            false,
            '첨부를 읽지 못했어요',
          ),
          (
            const ApiException('attachment_too_large', 'x', statusCode: 413),
            false,
            '첨부가 너무 커요',
          ),
          (null, true, '오늘 첨부 읽기 횟수를 다 썼어요'),
        ]) {
          final a = await pumpRead(tester, intake: answerOnly());
          a.app.calls
            ..attachmentReadError = error
            ..attachmentReadResult = limit
                ? const AttachmentReadResult(limitReached: true)
                : reading;
          await sendPhotos(tester, a, [photo('A.jpg')], '이거 봐 줘');
          expect(find.text(line), findsOneWidget, reason: line);
          expect(a.app.calls.attachmentReadCalls, hasLength(1));
          expect(a.files.files, hasLength(1));
          expect(a.app.calls.intakeCalls, ['이거 봐 줘']);
          expect(
            a.app.calls.intakeContexts.single.containsKey('attachmentNotes'),
            isFalse,
          );
        }
      },
    );

    testWidgets(
      '[다시 시도] after an AI failure sends the same notes again without reading again',
      (tester) async {
        final a = await pumpRead(
          tester,
          intake: IntakeResult.fromJson({
            'draft': {'goal': '요청', 'conditions': <String>[], 'language': 'ko'},
            'source': 'heuristic',
            'intent': 'unclear',
            'intentConfidence': 0,
            'intentSource': 'fallback',
          }),
        );
        await sendPhotos(tester, a, [photo('A.jpg')]);
        expect(a.app.calls.intakeCalls, ['']);
        await tester.tap(find.text('다시 시도'));
        await settle(tester);
        expect(a.app.calls.attachmentReadCalls, hasLength(1));
        expect(a.app.calls.intakeCalls, ['', '']);
        final last = a.app.calls.intakeContexts.last;
        expect(last['attachmentNotes'], reading.combined);
        expect(last['attachmentPhones'], ['02-123-4567']);
        expect(last['fromAttachment'], isTrue);
      },
    );
  });

  group('the attachment-flow gate (AC-021)', () {
    testWidgets(
      'a. a flyer with no words, auto mode, a known number: the confirm card only, never a countdown',
      (tester) async {
        final a = await pumpRead(tester);
        await sendPhotos(tester, a, [photo('flyer.jpg')]);
        expect(find.byKey(const Key('chat-confirm')), findsOneWidget);
        expect(
          find.byKey(const Key('chat-confirm-attachment')),
          findsOneWidget,
        );
        expect(find.byType(ChatCountdownCard), findsNothing);
        await tester.pump(const Duration(seconds: 10));
        await settle(tester);
        expect(a.app.calls.createRequests, isEmpty);
        expect(a.app.calls.intakeContexts.single['fromAttachment'], isTrue);
      },
    );

    testWidgets(
      'h, k. the flow lasts through asking back, and ends once a card is cancelled',
      (tester) async {
        final a = await pumpRead(tester, intake: answerOnly());
        await sendPhotos(tester, a, [photo('flyer.jpg')]);
        a.app.calls.intakeResult = callAnswer();
        await tester.enterText(
          find.byKey(const Key('home-intake-field')),
          '응 해 줘',
        );
        await tester.pump();
        await tapSend(tester);
        expect(a.app.calls.intakeContexts.last['fromAttachment'], isTrue);
        expect(
          find.byKey(const Key('chat-confirm-attachment')),
          findsOneWidget,
        );
        expect(find.byType(ChatCountdownCard), findsNothing);
        // [취소] on the card stores the cancelled summary: the flow is over.
        await tester.enterText(
          find.byKey(const Key('home-intake-field')),
          '취소',
        );
        await tester.pump();
        await tapSend(tester);
        await tester.enterText(
          find.byKey(const Key('home-intake-field')),
          '치킨집에 전화해서 두 마리 주문해 줘',
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('home-intake-send')));
        for (var i = 0; i < 10; i++) {
          await tester.pump();
        }
        expect(
          a.app.calls.intakeContexts.last.containsKey('fromAttachment'),
          isFalse,
        );
        expect(find.byType(ChatCountdownCard), findsOneWidget);
      },
    );

    testWidgets(
      'i. after a restart the stored reading still makes it an attachment flow',
      (tester) async {
        final store = MemoryConversationStore();
        var a = await pumpRead(tester, intake: answerOnly(), store: store);
        await sendPhotos(tester, a, [photo('flyer.jpg')]);
        expect(store.entries.whereType<AttachmentReading>(), hasLength(1));
        a = await pumpRead(tester, store: store);
        await tester.enterText(
          find.byKey(const Key('home-intake-field')),
          '응 거기 전화해 줘',
        );
        await tester.pump();
        await tapSend(tester);
        expect(a.app.calls.intakeContexts.last['fromAttachment'], isTrue);
        expect(
          find.byKey(const Key('chat-confirm-attachment')),
          findsOneWidget,
        );
        expect(find.byType(ChatCountdownCard), findsNothing);
      },
    );

    testWidgets(
      'e. a confirm card and a reading whose answer is card_action start: no countdown',
      (tester) async {
        final a = await pumpRead(tester, mode: 'confirm', intake: answerOnly());
        a.app.calls.intakeResult = callAnswer();
        await tester.enterText(
          find.byKey(const Key('home-intake-field')),
          'OO치과에 예약 전화해 줘',
        );
        await tester.pump();
        await tapSend(tester);
        expect(find.byKey(const Key('chat-confirm')), findsOneWidget);
        a.app.calls.intakeResult = IntakeResult.fromJson({
          'draft': {'goal': '요청', 'conditions': <String>[], 'language': 'ko'},
          'source': 'llm',
          'intent': 'card_action',
          'intentConfidence': 0.95,
          'intentSource': 'llm',
          'cardAction': {'kind': 'start'},
        });
        await sendPhotos(tester, a, [photo('flyer.jpg')], '이거 봐 줘');
        expect(find.byType(ChatCountdownCard), findsNothing);
        expect(find.text('카드의 버튼으로 시작해 주세요'), findsOneWidget);
        expect(a.app.calls.createRequests, isEmpty);
      },
    );

    testWidgets(
      'b, g, l. no number: the place card never picks by itself; a hand pick and the full list say so',
      (tester) async {
        final a = await pumpRead(
          tester,
          intake: IntakeResult.fromJson({
            'draft': {
              'targetName': '라 파스타',
              'goal': '예약 문의',
              'conditions': <String>[],
              'language': 'ko',
            },
            'missing': ['phoneNumber'],
            'source': 'llm',
            'placeQuery': '라 파스타',
            'placeQuerySource': 'llm',
            'targetKind': 'business',
            'intent': 'call',
            'intentConfidence': 0.95,
            'intentSource': 'llm',
          }),
        );
        await sendPhotos(tester, a, [photo('flyer.jpg')]);
        expect(find.byKey(const Key('chat-places')), findsOneWidget);
        await tester.pump(const Duration(seconds: 10));
        await settle(tester);
        // b: still the candidates, no countdown, nothing created.
        expect(find.byKey(const Key('chat-places')), findsOneWidget);
        expect(find.byType(ChatCountdownCard), findsNothing);
        // g: a hand pick in auto mode opens the confirm card with the attachment line.
        await tester.ensureVisible(
          find.byKey(const Key('place-call-k1')).first,
        );
        await tester.tap(find.byKey(const Key('place-call-k1')).first);
        await settle(tester);
        expect(find.byType(ChatCountdownCard), findsNothing);
        expect(
          find.byKey(const Key('chat-confirm-attachment')),
          findsOneWidget,
        );
        expect(a.app.calls.createRequests, isEmpty);
      },
    );

    testWidgets(
      'j. the ask chip [전화로 맡기기] after an attachment reading opens the confirm card only',
      (tester) async {
        final a = await pumpRead(
          tester,
          intake: IntakeResult.fromJson({
            'draft': {
              'targetName': 'OO치과',
              'phoneNumber': '+8221234567',
              'goal': '예약 문의',
              'conditions': <String>[],
              'language': 'ko',
            },
            'phoneSource': 'history',
            'source': 'heuristic',
            'intent': 'unclear',
            'intentConfidence': 0,
            'intentSource': 'fallback',
          }),
        );
        await sendPhotos(tester, a, [photo('flyer.jpg')]);
        await tester.tap(find.text('전화로 맡기기'));
        await settle(tester);
        expect(
          find.byKey(const Key('chat-confirm-attachment')),
          findsOneWidget,
        );
        expect(find.byType(ChatCountdownCard), findsNothing);
        expect(a.app.calls.createRequests, isEmpty);
      },
    );
  });
}
