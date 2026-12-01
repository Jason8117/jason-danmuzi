// SPEC-CHAT-005 M5: attachment rules (design.md §11.4, 20 rows), the stored kind `userAttachment`, its masking
// and the read-time checks (AC-020, AC-024).
import 'dart:convert';

import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

const mb = 1048576;

ChatAttachment item(
  String file, {
  AttachmentKind kind = AttachmentKind.image,
  String name = 'a.jpg',
  int size = 10,
  String mime = 'image/jpeg',
}) =>
    ChatAttachment(kind: kind, name: name, size: size, mime: mime, file: file);

UserAttachment entry(String id, DateTime at, List<ChatAttachment> items) =>
    UserAttachment(id: id, createdAt: at, items: items);

Map<String, Object?> stored(List<Map<String, Object?>> items) => {
  'schemaVersion': 1,
  'id': 'c-1-0',
  'createdAt': '2026-11-30T05:23:00Z',
  'kind': 'userAttachment',
  'payload': {'items': items},
};

Map<String, Object?> raw({
  String file = 'c-1-0-0.jpg',
  String kind = 'image',
  Object size = 10,
}) => {
  'kind': kind,
  'name': 'a.jpg',
  'size': size,
  'mime': 'image/jpeg',
  'file': file,
};

void main() {
  final jan1 = DateTime.utc(2026, 1, 1);
  final jan2 = DateTime.utc(2026, 1, 2);

  group('design.md §11.4 table', () {
    test('1-4: kinds by MIME, then by extension', () {
      expect(
        attachmentKindOf(mime: 'image/jpeg', name: 'a.jpg'),
        AttachmentKind.image,
      );
      expect(
        attachmentKindOf(mime: 'video/mp4', name: 'b.mp4'),
        AttachmentKind.video,
      );
      expect(
        attachmentKindOf(mime: 'application/pdf', name: '견적서.pdf'),
        AttachmentKind.file,
      );
      expect(
        attachmentKindOf(mime: null, name: 'c.HEIC'),
        AttachmentKind.image,
      );
    });
    test('5-7: size words', () {
      expect(attachmentSizeLabel(3400000), '3.4MB');
      expect(attachmentSizeLabel(980), '980B');
      expect(attachmentSizeLabel(15300), '15KB');
    });
    test('8-9: one item caps', () {
      expect(attachmentCapFor(AttachmentKind.video, 104857601), 100);
      expect(attachmentCapFor(AttachmentKind.file, 20971520), isNull);
      expect(attachmentCapFor(AttachmentKind.file, 20971521), 20);
      expect(attachmentCapFor(AttachmentKind.image, 20971521), 20);
    });
    test('10: files nothing points at go', () {
      expect(
        attachmentFilesToSweep(
          entries: [
            entry('a', jan1, [item('a-0.jpg'), item('a-1.jpg')]),
          ],
          folder: {'a-0.jpg': 1, 'a-1.jpg': 1, 'c-0.jpg': 1},
        ),
        {'c-0.jpg'},
      );
    });
    test('11: over the cap, the oldest go first until under it', () {
      expect(
        attachmentFilesToSweep(
          entries: [
            entry('a', jan1, [item('a-0.jpg', size: 300 * mb)]),
            entry('b', jan2, [item('b-0.jpg', size: 300 * mb)]),
          ],
          folder: {'a-0.jpg': 300 * mb, 'b-0.jpg': 300 * mb},
        ),
        {'a-0.jpg'},
      );
    });
    test('12: a hidden newer record: nothing is swept', () {
      expect(
        attachmentFilesToSweep(
          entries: const [],
          folder: {'x-0.jpg': 1},
          hiddenNewerRecord: true,
        ),
        isEmpty,
      );
    });
    test('13: a protected entry keeps its new file', () {
      expect(
        attachmentFilesToSweep(
          entries: [
            entry('a', jan1, [item('a-0.jpg')]),
          ],
          folder: {'a-0.jpg': 1, 'n-0.jpg': 1},
          protectedEntryIds: {'n'},
        ),
        isEmpty,
      );
    });
    test('13b: the protected prefix needs the dash (c-1-1 does not cover c-1-10-0.jpg)', () {
      expect(
        attachmentFilesToSweep(
          entries: const [],
          folder: {'c-1-10-0.jpg': 1, 'c-1-1-0.jpg': 1},
          protectedEntryIds: {'c-1-1'},
        ),
        {'c-1-10-0.jpg'},
      );
    });
    test('14: the newest attachment entry never goes', () {
      expect(
        attachmentFilesToSweep(
          entries: [
            entry('a', jan1, [item('a-0.jpg', size: 350 * mb)]),
            entry('n', jan2, [item('n-0.jpg', size: 190 * mb)]),
          ],
          folder: {'a-0.jpg': 350 * mb, 'n-0.jpg': 190 * mb},
        ),
        {'a-0.jpg'},
      );
    });
    test('15: picking past 200MB in all is refused', () {
      expect(
        attachmentRefusal(count: 3, total: 199 * mb, adding: 2 * mb),
        AttachmentRefusal.tooMuch,
      );
      expect(
        attachmentRefusal(count: 10, total: 0, adding: 1),
        AttachmentRefusal.tooMany,
      );
      expect(attachmentRefusal(count: 9, total: 0, adding: 1), isNull);
      expect(AttachmentRefusal.tooMany.text, '한 번에 10개까지 붙일 수 있어요');
      expect(AttachmentRefusal.tooMuch.text, '한 번에 200MB까지 붙일 수 있어요');
    });
    test('16: a file that is not a plain name drops the whole entry', () {
      for (final file in ['../x.jpg', 'a/b.jpg', '']) {
        expect(
          StoredChatEntry.fromJson(stored([raw(), raw(file: file)])),
          isNull,
          reason: file,
        );
      }
    });
    test('17: an unknown kind or a negative size drops the entry', () {
      expect(StoredChatEntry.fromJson(stored([raw(kind: 'audio')])), isNull);
      expect(StoredChatEntry.fromJson(stored([raw(size: -1)])), isNull);
      expect(StoredChatEntry.fromJson(stored([raw(size: 1.5)])), isNull);
    });
    // Sync audit 1 N5: a file must belong to its entry (the ID and a dash), or the whole entry goes.
    test('17b: a file of another entry drops the entry', () {
      for (final file in ['c-2-0-0.jpg', 'c-1-00.jpg', 'c-1-0.jpg', 'x.jpg']) {
        expect(
          StoredChatEntry.fromJson(stored([raw(), raw(file: file)])),
          isNull,
          reason: file,
        );
      }
      expect(
        StoredChatEntry.fromJson(stored([raw(), raw(file: 'c-1-0-1.pdf')])),
        isA<UserAttachment>(),
      );
    });
    test(
      '18-20: the writer names files from the entry ID; they pass the reader',
      () {
        final names = [
          attachmentFileName('c-1-0', 0, 'README'),
          attachmentFileName('c-1-0', 0, 'a.webarchive'),
          attachmentFileName('c-1-0', 0, '사진.JPEG'),
        ];
        expect(names, ['c-1-0-0.bin', 'c-1-0-0.bin', 'c-1-0-0.jpeg']);
        for (final name in names) {
          final json = stored([raw(file: name)]);
          expect(
            StoredChatEntry.fromJson(json),
            isA<UserAttachment>(),
            reason: name,
          );
        }
      },
    );
  });

  group('UserAttachment (AC-020)', () {
    final value = entry('c-1-0', DateTime.utc(2026, 11, 30, 5, 23), [
      item('c-1-0-0.jpg', name: 'IMG_0412.jpg', size: 1250000),
      item(
        'c-1-0-1.pdf',
        kind: AttachmentKind.file,
        name: '견적서.pdf',
        size: 3400000,
        mime: 'application/pdf',
      ),
    ]);

    test('round trip, five keys per item, schema 1', () {
      final json =
          jsonDecode(jsonEncode(value.toJson())) as Map<String, Object?>;
      expect(json['kind'], 'userAttachment');
      expect(json['schemaVersion'], 1);
      final items = ((json['payload']! as Map)['items']! as List).cast<Map>();
      for (final i in items) {
        expect(i.keys.toSet(), {'kind', 'name', 'size', 'mime', 'file'});
      }
      expect(StoredChatEntry.fromJson(json), value);
    });

    test('names are masked and cut for storage', () {
      final masked = sanitizeForStorage(
        entry('c-1-0', DateTime.utc(2026), [
          item('c-1-0-0.pdf', name: '카드 4111111111111111.pdf'),
        ]),
      ) as UserAttachment;
      expect(masked.items.single.name, '카드 ••••.pdf');
      final long = sanitizeForStorage(
        entry('c-1-0', DateTime.utc(2026), [
          item('c-1-0-0.pdf', name: '가' * 3000),
        ]),
      ) as UserAttachment;
      expect(long.items.single.name.length, chatTextLimit);
    });

    test('an attachment and a user line share the right-hand group (design.md §3.4 row 10)', () {
      final at = DateTime.utc(2026, 11, 30, 5, 23);
      final items = chatThreadItems([
        entry('f', at, [item('f-0.jpg')]),
        UserSaid(id: 'u', createdAt: at, text: '말', spoken: false),
      ]).whereType<ChatEntryItem>().toList();
      expect(items.map((i) => i.group), [
        ChatGroupPosition.first,
        ChatGroupPosition.last,
      ]);
      expect(items.first.side, ChatSide.right);
      expect(items.map((i) => i.showTime), [false, true]);
    });
  });
}
