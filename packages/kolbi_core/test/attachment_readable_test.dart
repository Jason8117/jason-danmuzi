// SPEC-SRV-002 M6: the device-side attachment checks (REQ-018), the stored reading (REQ-019, AC-019) and the
// attachment flow computed from stored entries (REQ-021, AC-021 i, k).
import 'dart:typed_data';

import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

const _mb = 1024 * 1024;

Uint8List jpeg([int bytes = 1024]) =>
    Uint8List(bytes)..setAll(0, [0xff, 0xd8, 0xff, 0xe0]);
Uint8List pdf([int bytes = 1024]) =>
    Uint8List(bytes)..setAll(0, '%PDF-1.7'.codeUnits);

Uint8List gif(int frames) {
  final b = <int>[0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 1, 0, 1, 0, 0x80, 0, 0];
  b.addAll([0, 0, 0, 255, 255, 255]);
  b.addAll([0x21, 0xf9, 4, 0, 0, 0, 0, 0]);
  for (var i = 0; i < frames; i++) {
    b.addAll([0x2c, 0, 0, 0, 0, 1, 0, 1, 0, 0]);
    b.addAll([2, 3, 0x2c, 0x2c, 0x01, 0]);
  }
  b.add(0x3b);
  return Uint8List.fromList(b);
}

final _t0 = DateTime.utc(2026, 12, 4, 5);
var _n = 0;
UserSaid user(String text) =>
    UserSaid(id: 'u${_n++}', createdAt: _t0, text: text, spoken: false);
AssistantSaid bot(String text) =>
    AssistantSaid(id: 'a${_n++}', createdAt: _t0, text: text);
AttachmentReading reading([String combined = 'OO치과 전단지 02-123-4567']) =>
    AttachmentReading(
      id: 'r${_n++}',
      createdAt: _t0,
      forEntryId: 'att-1',
      items: const [
        AttachmentReadingItem(index: 0, kind: 'image', summary: 'OO치과 전단지'),
      ],
      combined: combined,
    );

void main() {
  group('attachmentReadable and the plan (REQ-018)', () {
    test('types and sizes', () {
      expect(attachmentReadable(jpeg()), (kind: 'image', mime: 'image/jpeg'));
      expect(attachmentReadable(pdf()), (kind: 'pdf', mime: 'application/pdf'));
      expect(attachmentReadable(gif(1)), (kind: 'image', mime: 'image/gif'));
      expect(attachmentReadable(gif(2)), AttachmentSkip.type);
      expect(
        attachmentReadable(
          Uint8List.fromList([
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
        AttachmentSkip.type,
      );
      expect(
        attachmentReadable(jpeg((4.5 * _mb).round())),
        AttachmentSkip.tooLarge,
      );
      expect(attachmentReadable(pdf(11 * _mb)), AttachmentSkip.tooLarge);
      expect(gifFrameCountOf(gif(1)), 1);
    });

    test('four images and one PDF at most, 12 MB in all; the rest is skipped with a reason', () {
      final plan = attachmentReadPlan([
        for (var i = 0; i < 5; i++) jpeg(),
        pdf(),
        pdf(),
        Uint8List.fromList('a video?'.codeUnits),
      ]);
      expect(plan.send, [0, 1, 2, 3, 5]);
      expect(plan.skipped, {
        4: AttachmentSkip.tooLarge,
        6: AttachmentSkip.tooLarge,
        7: AttachmentSkip.type,
      });
      final total = attachmentReadPlan([pdf(9 * _mb), jpeg(4 * _mb)]);
      expect(total.send, [0]);
      expect(total.skipped, {1: AttachmentSkip.tooLarge});
    });
  });

  group('stored reading (AC-019)', () {
    test(
      'phone numbers become [전화번호] and card numbers are masked when stored',
      () {
        final stored = sanitizeForStorage(
          AttachmentReading(
            id: 'r',
            createdAt: _t0,
            forEntryId: 'att-1',
            items: const [
              AttachmentReadingItem(
                index: 0,
                kind: 'image',
                summary: '예약 02-123-4567, 카드 1234 5678 9012 3456',
              ),
            ],
            combined: 'OO치과 010-1234-5678 / 1588-0000',
          ),
        ) as AttachmentReading;
        expect(stored.items.single.summary, isNot(contains('02-123-4567')));
        expect(stored.items.single.summary, contains('[전화번호]'));
        expect(stored.items.single.summary, isNot(contains('9012')));
        expect(stored.combined, 'OO치과 [전화번호] / [전화번호]');
      },
    );

    test('round trip through JSON; a broken item drops the entry', () {
      final entry = reading();
      expect(StoredChatEntry.fromJson(entry.toJson()), entry);
      final broken = entry.toJson();
      ((broken['payload']! as Map)['items'] as List).add({'index': 'x'});
      expect(StoredChatEntry.fromJson(broken), isNull);
    });

    test('the reading reaches the intake history as one attachment item', () {
      final context = intakeContextFor(
        entries: [user('이거 봐 줘'), reading('가' * 200)],
        pendingCard: PendingCardKind.none,
        attachmentNotes: '노트',
        attachmentPhones: const ['02-123-4567'],
        fromAttachment: true,
      );
      final history = context['history']! as List;
      expect(history.last, {'role': 'attachment', 'text': '[첨부] ${'가' * 120}'});
      expect(context['attachmentNotes'], '노트');
      expect(context['attachmentPhones'], ['02-123-4567']);
      expect(context['fromAttachment'], isTrue);
    });
  });

  group('attachmentFlowFor (REQ-021, OD-16 (A))', () {
    test('on after a reading, through asking back and a moved-on card', () {
      expect(attachmentFlowFor([user('안녕')]), isFalse);
      expect(attachmentFlowFor([reading()]), isTrue);
      expect(
        attachmentFlowFor([
          reading(),
          bot('무엇을 할까요?'),
          user('응 해 줘'),
          Summary(id: 's', createdAt: _t0, kind: SummaryKind.movedOn),
        ]),
        isTrue,
      );
    });

    test('off after a started or cancelled summary, and once the reading leaves the 6-item window', () {
      expect(
        attachmentFlowFor([
          reading(),
          Summary.started(id: 's', createdAt: _t0, targetName: 'OO치과'),
        ]),
        isFalse,
      );
      expect(
        attachmentFlowFor([
          reading(),
          Summary(id: 's', createdAt: _t0, kind: SummaryKind.cancelled),
        ]),
        isFalse,
      );
      expect(
        attachmentFlowFor([
          reading(),
          for (var i = 0; i < 5; i++) user('말 $i'),
        ]),
        isTrue,
      );
      expect(
        attachmentFlowFor([
          reading(),
          for (var i = 0; i < 6; i++) user('말 $i'),
        ]),
        isFalse,
      );
      // A newer reading after a started summary opens a new flow.
      expect(
        attachmentFlowFor([
          reading(),
          Summary.started(id: 's', createdAt: _t0, targetName: 'OO치과'),
          reading(),
        ]),
        isTrue,
      );
    });
  });

  test(
    'PhoneSource.attachment reads, and an unknown value is null (AC-020 c)',
    () {
      final draft = IntakeResult.fromJson({
        'phoneSource': 'attachment',
        'draft': {'goal': 'g'},
      }).draft;
      expect(draft.phoneSource, PhoneSource.attachment);
      expect(PhoneSource.attachment.label, '첨부에서 읽은 번호');
      expect(
        IntakeResult.fromJson({
          'phoneSource': 'later',
          'draft': {'goal': 'g'},
        }).draft.phoneSource,
        isNull,
      );
    },
  );
}
