// SPEC-CHAT-003 AC-024 (REQ-022, REQ-024): the routine card entry and the calendar summary template follow the
// CHAT-004 storage rules; an older reader skips the new kind.
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

void main() {
  final at = DateTime.utc(2026, 12, 3, 0);

  test('ChatRoutine round-trips with only its id and title', () {
    final entry = ChatRoutine(
      id: 'e1',
      createdAt: at,
      routineId: 'r1',
      title: '약 먹기',
    );
    final json = entry.toJson();
    expect(json['kind'], 'routine');
    expect(json['payload'], {'routineId': 'r1', 'title': '약 먹기'});
    expect(StoredChatEntry.fromJson(json), entry);
  });

  test('a broken routine entry is skipped', () {
    final json = ChatRoutine(
      id: 'e1',
      createdAt: at,
      routineId: 'r1',
      title: '약 먹기',
    ).toJson();
    (json['payload']! as Map)['routineId'] = 3;
    expect(StoredChatEntry.fromJson(json), isNull);
  });

  test('the calendarAdded summary has no name and round-trips', () {
    final entry = Summary(
      id: 's',
      createdAt: at,
      kind: SummaryKind.calendarAdded,
    );
    expect(entry.text, '캘린더에 일정을 넣었어요');
    expect(entry.payload, {'template': 'calendarAdded'});
    expect(StoredChatEntry.fromJson(entry.toJson()), entry);
  });

  test('an older reader skips the new kind and keeps the rest', () {
    // The reader before this SPEC returned null for any kind it did not know (conversation_store.dart:113);
    // simulate it with a kind this version does not know either.
    final unknown = {
      ...ChatRoutine(
        id: 'e1',
        createdAt: at,
        routineId: 'r1',
        title: 't',
      ).toJson(),
      'kind': 'routineV2',
    };
    final kept = UserSaid(id: 'u', createdAt: at, text: '안녕', spoken: false);
    final read = [
      for (final json in [unknown, kept.toJson()])
        ?StoredChatEntry.fromJson(json),
    ];
    expect(read, [kept]);
  });

  test('the taskStatus entry still stores only taskId and targetName', () {
    final entry = ChatTaskStatus(
      id: 't',
      createdAt: at,
      taskId: 'x',
      targetName: '강남치과',
    );
    expect(entry.payload.keys, ['taskId', 'targetName']);
  });

  test('isPhoneToken keeps the existing piece rule', () {
    expect(isPhoneToken('010-1234-5678'), isTrue);
    expect(isPhoneToken('02-123-4567'), isTrue);
    expect(isPhoneToken('010-1234-5678로'), isFalse);
    expect(isPhoneToken('01012345678'), isFalse);
  });

  // AC-024: the routine entry follows the CHAT-004 retention and delete rules like any other entry.
  test('retention, day delete and clear all take routine entries too', () {
    final now = DateTime.utc(2026, 12, 3, 3);
    ChatRoutine routine(String id, int daysAgo) => ChatRoutine(
      id: id,
      createdAt: now.subtract(Duration(days: daysAgo)),
      routineId: 'r-$id',
      title: '약 먹기',
    );
    final store = MemoryConversationStore()
      ..add(routine('old', 31))
      ..add(routine('week', 8))
      ..add(routine('new', 1));
    store.purge(now, ChatRetention.days30);
    expect(store.entries.map((e) => e.id), ['week', 'new']);
    store.purge(now, ChatRetention.days7);
    expect(store.entries.map((e) => e.id), ['new']);
    final day = entriesOnDay(
      store.entries,
      chatDayOf(store.entries.single.createdAt),
    );
    expect(day.map((e) => e.id), ['new']);
    store.clear();
    expect(store.entries, isEmpty);
  });

  test('a card-number-like title is masked before it is stored', () {
    final entry = ChatRoutine(
      id: 'm',
      createdAt: at,
      routineId: 'r',
      title: '카드 4111 1111 1111 1111 결제일',
    );
    final stored = sanitizeForStorage(entry) as ChatRoutine;
    expect(stored.title, '카드 •••• 결제일');
  });
}
