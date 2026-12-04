// SPEC-CHAT-001 AC-001 (stored entries, store port) and AC-016 (command table, design.md §4).
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

ChatCandidate c(String name, {bool callable = true}) =>
    ChatCandidate(name: name, callable: callable);

const three = [
  ChatCandidate(name: '라 파스타', callable: true),
  ChatCandidate(name: '파스타 하우스', callable: true),
  ChatCandidate(name: '봉골레 키친', callable: true),
];

ChatPrompt countdown({bool sending = false}) =>
    ChatPrompt(kind: ChatPromptKind.countdown, sending: sending);
const confirm = ChatPrompt(kind: ChatPromptKind.confirm);
const profile = ChatPrompt(kind: ChatPromptKind.profile);
ChatPrompt places(
  List<ChatCandidate>? candidates, {
  int generation = 1,
  int? seen,
}) => ChatPrompt(
  kind: ChatPromptKind.places,
  candidates: candidates,
  generation: generation,
  seenGeneration: seen,
);

/// What a row expects, as a short string: `cancel`, `edit`, `start`, `save`, `pick:2` (1-based), `ask:<reason>`, `none`.
String describe(ChatCommand command) => switch (command) {
  ChatCancel() => 'cancel',
  ChatEdit() => 'edit',
  ChatStart() => 'start',
  ChatSave() => 'save',
  ChatPick(:final index) => 'pick:${index + 1}',
  ChatAsk(:final reason) => 'ask:${reason.name}',
  NotACommand() => 'none',
};

void main() {
  group('command table (design.md §4.3, AC-016)', () {
    final rows = <(int, ChatPrompt?, String, String)>[
      (1, countdown(), '취소', 'cancel'),
      (2, countdown(), '취소해 주세요.', 'cancel'),
      (3, countdown(), '취소하고 다른 데 예약해 줘', 'none'),
      (4, confirm, '걸어 줘', 'start'),
      (5, countdown(), '지금 걸어', 'start'),
      (
        6,
        confirm,
        '수정할래요',
        'none',
      ), // INTENT-001 REQ-010: was 'edit', now the server's intent
      (
        7,
        places(three),
        '두 번째 거',
        'none',
      ), // INTENT-001 REQ-010: was 'pick:2', now the server's intent
      (
        8,
        places(three),
        '2번으로',
        'none',
      ), // INTENT-001 REQ-010: was 'pick:2', now the server's intent
      (
        9,
        places(three),
        '다섯 번째',
        'none',
      ), // INTENT-001 REQ-010: was 'ask:outOfRange', now the server's intent
      (
        10,
        places(three),
        '마지막 거',
        'none',
      ), // INTENT-001 REQ-010: was 'pick:3', now the server's intent
      (
        11,
        places([c('라 파스타 강남점'), c('라 파스타 역삼점')]),
        '라 파스타로',
        'none',
      ), // INTENT-001 REQ-010: was 'ask:ambiguous', now the server's intent
      (
        12,
        places([c('라 파스타 강남점'), c('라 파스타 역삼점')]),
        '라파스타 강남점으로',
        'none',
      ), // INTENT-001 REQ-010: was 'pick:1', now the server's intent
      (
        13,
        places([c('라 파스타'), c('파스타 하우스', callable: false), c('봉골레 키친')]),
        '두 번째',
        'none',
      ), // INTENT-001 REQ-010: was 'ask:notCallable', now the server's intent
      (14, null, '취소', 'ask:nothingPending'),
      (15, confirm, '승인', 'ask:approval'),
      (
        16,
        countdown(),
        '확인했어요',
        'none',
      ), // INTENT-001 REQ-010: was 'ask:trustNotice', now the server's intent
      (
        17,
        profile,
        '저장',
        'none',
      ), // INTENT-001 REQ-010: was 'save', now the server's intent
      (18, confirm, '내일 7시로 바꿔 줘', 'none'),
      (
        19,
        places(three),
        '첫째',
        'none',
      ), // INTENT-001 REQ-010: was 'pick:1', now the server's intent
      (
        20,
        confirm,
        '네 걸어',
        'none',
      ), // INTENT-001 REQ-010: was 'start', now the server's intent
      (
        21,
        confirm,
        '2번',
        'none',
      ), // INTENT-001 REQ-010: was 'ask:wrongCard', now the server's intent
      (22, places(three), '걸어', 'ask:wrongCard'),
      (
        23,
        countdown(),
        '저장',
        'none',
      ), // INTENT-001 REQ-010: was 'ask:wrongCard', now the server's intent
      (24, null, '2번', 'none'), // INTENT-001 REQ-010: was 'ask:nothingPending', now the server's intent
      (
        25,
        countdown(),
        '좋아',
        'none',
      ), // INTENT-001 REQ-010: was 'ask:filler', now the server's intent
      (
        26,
        confirm,
        '오케이',
        'none',
      ), // INTENT-001 REQ-010: was 'ask:filler', now the server's intent
      (
        27,
        places([c('스타벅스 강남역삼거리점'), c('투썸플레이스 강남점')]),
        '스타벅스 강남역삼거리점으로',
        'none',
      ), // INTENT-001 REQ-010: was 'pick:1', now the server's intent
      (28, countdown(), '취 소 해 줘', 'cancel'),
      (
        29,
        places(three, generation: 2, seen: 1),
        '두 번째',
        'none',
      ), // INTENT-001 REQ-010: was 'ask:listChanged', now the server's intent
      (30, countdown(sending: true), '취소', 'ask:sending'),
      // run-phase additions: boundaries, tails, cards, unrelated sentences.
      (31, countdown(), '그만해요', 'cancel'),
      (32, countdown(), '안 할래', 'cancel'),
      (33, confirm, '하지 마!', 'cancel'),
      (34, profile, '취소', 'cancel'),
      (35, places(three), '그만', 'cancel'),
      (
        36,
        confirm,
        '고쳐 줘',
        'none',
      ), // INTENT-001 REQ-010: was 'edit', now the server's intent
      (
        37,
        places(three),
        '수정',
        'none',
      ), // INTENT-001 REQ-010: was 'ask:wrongCard', now the server's intent
      (38, profile, '걸어', 'ask:wrongCard'),
      (
        39,
        profile,
        '2번',
        'none',
      ), // INTENT-001 REQ-010: was 'ask:wrongCard', now the server's intent
      (
        40,
        confirm,
        '저장해',
        'none',
      ), // INTENT-001 REQ-010: was 'ask:wrongCard', now the server's intent
      (
        41,
        profile,
        '계속해 주세요',
        'none',
      ), // INTENT-001 REQ-010: was 'save', now the server's intent
      (
        42,
        countdown(),
        '전화해 줘',
        'none',
      ), // INTENT-001 REQ-010: was 'start', now the server's intent
      (
        43,
        countdown(),
        '시작해요~',
        'none',
      ), // INTENT-001 REQ-010: was 'start', now the server's intent
      (
        44,
        confirm,
        '이대로 해',
        'none',
      ), // INTENT-001 REQ-010: was 'start', now the server's intent
      (
        45,
        places(three),
        '첫 번째 곳',
        'none',
      ), // INTENT-001 REQ-010: was 'pick:1', now the server's intent
      (
        46,
        places(three),
        '3번 집',
        'none',
      ), // INTENT-001 REQ-010: was 'pick:3', now the server's intent
      (
        47,
        places(three),
        '세 번째로',
        'none',
      ), // INTENT-001 REQ-010: was 'pick:3', now the server's intent
      (
        48,
        places(three),
        '9번',
        'none',
      ), // INTENT-001 REQ-010: was 'ask:outOfRange', now the server's intent
      (
        49,
        places(null),
        '두 번째',
        'none',
      ), // INTENT-001 REQ-010: was 'ask:noResults', now the server's intent
      (
        50,
        places(three),
        '봉골레 키친으로',
        'none',
      ), // INTENT-001 REQ-010: was 'pick:3', now the server's intent
      (
        51,
        places(three),
        '봉골레 키친에 걸어',
        'none',
      ), // INTENT-001 REQ-010: was 'pick:3', now the server's intent
      (
        52,
        places(three),
        '파스타',
        'none',
      ), // INTENT-001 REQ-010: was 'ask:ambiguous', now the server's intent
      (53, places(three), '라 파스타 금요일 7시 2명 예약해 줘', 'none'),
      (54, null, '라 파스타 금요일 7시 예약해 줘', 'none'),
      (55, null, '좋아', 'none'), // INTENT-001 REQ-010: was 'ask:nothingPending', now the server's intent
      (56, null, '승인해', 'ask:approval'),
      (
        57,
        null,
        '확인했어요',
        'none',
      ), // INTENT-001 REQ-010: was 'ask:trustNotice', now the server's intent
      (58, countdown(), '거절', 'ask:approval'),
      (
        59,
        confirm,
        '확인',
        'none',
      ), // INTENT-001 REQ-010: was 'ask:trustNotice', now the server's intent
      (
        60,
        countdown(),
        '네네',
        'none',
      ), // INTENT-001 REQ-010: was 'ask:filler', now the server's intent
      // 15 characters without spaces is still a command candidate; 16 is a request.
      (61, countdown(), '취소취소취소취소취소취소취소취', 'none'),
      (62, countdown(), '취소 하고 다른 곳으로 바꿔 줘요', 'none'),
      (63, countdown(sending: true), '다른 데도 알아봐 줘', 'ask:sending'),
      (
        64,
        places(three, generation: 3, seen: 3),
        '2번',
        'none',
      ), // INTENT-001 REQ-010: was 'pick:2', now the server's intent
      (
        65,
        places(three, generation: 2, seen: 1),
        '라 파스타로',
        'none',
      ), // INTENT-001 REQ-010: was 'ask:listChanged', now the server's intent
      (
        66,
        places(const []),
        '1번',
        'none',
      ), // INTENT-001 REQ-010: was 'ask:outOfRange', now the server's intent
      (67, countdown(), '멈춰', 'cancel'),
      (68, confirm, '됐어요', 'cancel'),
    ];
    for (final (n, prompt, sentence, expected) in rows) {
      test('#$n ${prompt?.kind.name ?? 'none'} "$sentence" → $expected', () {
        expect(describe(chatCommandFor(sentence, prompt)), expected);
      });
    }

    test(
      'the table has at least 40 rows',
      () => expect(rows.length, greaterThanOrEqualTo(40)),
    );

    test('every ask carries one sentence for the assistant', () {
      expect(
        (chatCommandFor('승인', confirm) as ChatAsk).text,
        '지금 기다리는 승인 요청이 없어요',
      );
      expect(
        (chatCommandFor('취소', null) as ChatAsk).text,
        '지금 기다리는 일이 없어요. 새 부탁을 말씀해 주세요',
      );
      expect(
        (chatCommandFor('아무거나', countdown(sending: true)) as ChatAsk).text,
        '전화를 거는 중이에요. 끝나면 다시 말씀해 주세요',
      );
      // SPEC-INTENT-001 REQ-010: the place and wrong-card asks went with their words; "걸어" on a place card
      // keeps the wrong-card line.
      expect(
        (chatCommandFor('걸어', places(three)) as ChatAsk).text,
        startsWith('지금은 그렇게 할 수 없어요. '),
      );
    });
  });

  group('stored entries (AC-001)', () {
    final at = DateTime.parse('2026-11-29T10:00:07+09:00');
    final stored = <StoredChatEntry>[
      UserSaid(id: 'e-1', createdAt: at, text: '라 파스타 예약해 줘', spoken: true),
      AssistantSaid(id: 'e-2', createdAt: at, text: '이 중에서 골라 주세요'),
      Summary(id: 'e-3', createdAt: at, kind: SummaryKind.chosePlace),
      Summary.started(id: 'e-4', createdAt: at, targetName: '라 파스타'),
      ChatTaskStatus(
        id: 'e-5',
        createdAt: at,
        taskId: 'task-9',
        targetName: '라 파스타',
      ),
    ];

    for (final entry in stored) {
      test('${entry.runtimeType} ${entry.id} round-trips through JSON', () {
        final json = entry.toJson();
        expect(json['schemaVersion'], 1);
        expect(json['id'], entry.id);
        expect(json['createdAt'], '2026-11-29T01:00:07.000Z');
        expect((json['createdAt']! as String).endsWith('Z'), isTrue);
        expect(json['kind'], isA<String>());
        expect(json['payload'], isA<Map<String, Object?>>());
        final back = StoredChatEntry.fromJson(json);
        expect(back, entry);
        expect(back!.createdAt.isUtc, isTrue);
      });
    }

    test('kinds and payloads are the CHAT-004 shape', () {
      expect(stored.map((e) => e.toJson()['kind']), [
        'userSaid',
        'assistantSaid',
        'summary',
        'summary',
        'taskStatus',
      ]);
      expect(stored[0].toJson()['payload'], {
        'text': '라 파스타 예약해 줘',
        'spoken': true,
      });
      expect(stored[4].toJson()['payload'], {
        'taskId': 'task-9',
        'targetName': '라 파스타',
      });
    });

    test('a summary carries a place name only when a task was started', () {
      for (final kind in SummaryKind.values.where(
        (k) => k != SummaryKind.started,
      )) {
        final summary = Summary(id: 's', createdAt: at, kind: kind);
        expect(summary.targetName, isNull, reason: kind.name);
        expect(summary.toJson()['payload'], {
          'template': kind.name,
        }, reason: kind.name);
      }
      expect(
        () => Summary(id: 's', createdAt: at, kind: SummaryKind.started),
        throwsArgumentError,
      );
      final started = Summary.started(
        id: 's',
        createdAt: at,
        targetName: '라 파스타',
      );
      expect(started.text, '라 파스타에 전화를 시작했어요');
      expect(started.toJson()['payload'], {
        'template': 'started',
        'targetName': '라 파스타',
      });
      expect(
        Summary(id: 's', createdAt: at, kind: SummaryKind.cancelled).text,
        '취소했어요. 전화는 걸지 않았어요',
      );
      expect(
        Summary(id: 's', createdAt: at, kind: SummaryKind.chosePlace).text,
        '장소를 골랐어요',
      );
      expect(
        Summary(id: 's', createdAt: at, kind: SummaryKind.movedOn).text,
        '앞의 부탁은 걸지 않고 새 부탁으로 넘어갔어요',
      );
    });

    test('unknown or broken records read as nothing', () {
      for (final json in <Map<String, Object?>>[
        {},
        {
          'schemaVersion': 2,
          'id': 'x',
          'createdAt': '2026-11-29T01:00:00.000Z',
          'kind': 'userSaid',
          'payload': {'text': 'a', 'spoken': false},
        },
        {
          'schemaVersion': 1,
          'id': 'x',
          'createdAt': '2026-11-29T01:00:00.000Z',
          'kind': 'countdown',
          'payload': {},
        },
        {
          'schemaVersion': 1,
          'id': 'x',
          'createdAt': 'nope',
          'kind': 'userSaid',
          'payload': {'text': 'a', 'spoken': false},
        },
        {
          'schemaVersion': 1,
          'id': 'x',
          'createdAt': '2026-11-29T01:00:00.000Z',
          'kind': 'summary',
          'payload': {'template': 'started'},
        },
      ]) {
        expect(StoredChatEntry.fromJson(json), isNull, reason: '$json');
      }
    });

    test('pending cards and the working line have no stored form', () {
      final draft = const PlanDraft(goal: '금요일 7시 2명 예약');
      final screenOnly = <ChatEntry>[
        Working(id: 'w', createdAt: at),
        ProfilePrompt(id: 'p1', createdAt: at, text: '예약해 줘'),
        ConfirmPrompt(id: 'p2', createdAt: at, draft: draft),
        CountdownPrompt(
          id: 'p3',
          createdAt: at,
          start: AutoDialStart(draft: draft, origin: AutoDialOrigin.intake),
        ),
        PlacesPrompt(
          id: 'p4',
          createdAt: at,
          start: PlaceSearchStart(
            draft: draft,
            requestText: '파스타집',
            keyword: '파스타집',
            nearby: false,
            keywordFrom: PlaceKeywordFrom.sentence,
          ),
          autoPick: true,
        ),
      ];
      for (final entry in screenOnly) {
        expect(
          entry,
          isNot(isA<StoredChatEntry>()),
          reason: '${entry.runtimeType}',
        );
      }
      expect(Working(id: 'w', createdAt: at).text, '부탁을 살펴보고 있어요');
      // The store takes StoredChatEntry only, so `store.add(ConfirmPrompt(...))` does not compile.
      final store = MemoryConversationStore();
      expect(store.add, isA<void Function(StoredChatEntry)>());
    });
  });

  group('memory store (AC-001)', () {
    test('adds and removes one entry at a time, in order', () {
      final at = DateTime.utc(2026, 11, 29);
      final store = MemoryConversationStore();
      expect(store.entries, isEmpty);
      final a = UserSaid(id: 'a', createdAt: at, text: '하나', spoken: false);
      final b = AssistantSaid(id: 'b', createdAt: at, text: '둘');
      store
        ..add(a)
        ..add(b);
      expect(store.entries, [a, b]);
      store.remove('a');
      expect(store.entries, [b]);
      store.remove('missing');
      expect(store.entries, [b]);
      expect(() => (store.entries as List).add(a), throwsUnsupportedError);
    });
  });

  // SPEC-CHAT-002 AC-009 (OD-11): "끊어" never hangs up; the answer depends on a live chat call.
  group('hang-up words (SPEC-CHAT-002 AC-009)', () {
    for (final sentence in ['끊어', '통화 끊어', '전화 끊어 줘']) {
      for (final liveCall in [true, false]) {
        for (final prompt in <ChatPrompt?>[null, confirm]) {
          test(
            '"$sentence" liveCall=$liveCall ${prompt?.kind.name ?? 'none'}',
            () {
              final command = chatCommandFor(
                sentence,
                prompt,
                liveCall: liveCall,
              );
              expect(describe(command), 'ask:hangUp');
              expect(
                (command as ChatAsk).text,
                liveCall ? '통화를 끊으려면 [통화 끊기]를 눌러 주세요' : '지금 진행 중인 통화가 없어요',
              );
            },
          );
        }
      }
    }
  });

  // SPEC-CHAT-002 AC-003, AC-004, AC-009, AC-014: the four new fixed templates carry no name.
  group('approval and hang-up summaries (SPEC-CHAT-002)', () {
    test('texts, round trip and storage', () {
      final at = DateTime.utc(2026, 11, 30);
      const texts = {
        SummaryKind.approvalApproved: '승인 요청에 답했어요(승인)',
        SummaryKind.approvalRejected: '승인 요청에 답했어요(거절)',
        SummaryKind.approvalExpired: '승인 요청에 답하지 않아 거절됐어요',
        SummaryKind.hungUp: '통화를 끊었어요',
      };
      for (final MapEntry(key: kind, value: text) in texts.entries) {
        final summary = Summary(
          id: 's-${kind.name}',
          createdAt: at,
          kind: kind,
        );
        expect(summary.text, text);
        expect(summary.toJson()['payload'], {'template': kind.name});
        final back = StoredChatEntry.fromJson(summary.toJson())! as Summary;
        expect(back.template, kind);
        expect(back.toJson(), summary.toJson());
        expect(sanitizeForStorage(summary).toJson(), summary.toJson());
      }
    });
  });
}
