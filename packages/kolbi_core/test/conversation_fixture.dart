// SPEC-MEM-001 M2: the reproduction case's conversation (design.md §8 pre-check 1) — a price comparison run, a
// lookup answer, and enough bubbles around them to push the run in and out of the 6-item window.
import 'package:kolbi_core/kolbi_core.dart';

final _t0 = DateTime.utc(2026, 12, 27, 3);

DateTime _at(int minutes) => _t0.add(Duration(minutes: minutes));

/// The finished "젠틀몬스터 선글라스 가격 비교" run: two shop rows, one with a full address in its cell.
ChatRun sunglassesRun({String id = 'e-run', int at = 1}) => ChatRun(
  id: id,
  createdAt: _at(at),
  runId: 'r-1',
  request: '젠틀몬스터 선글라스 가격 비교해 줘',
  status: RunStatus.completed,
  resultSummary:
      'A몰이 129,000원으로 제일 싸요. 문의 010-1234-5678, https://a-shop.example.com/item',
  comparison: const RunComparison(
    title: '선글라스 가격',
    columns: ['가격'],
    rows: [
      RunComparisonRow(
        label: 'A몰',
        cells: [RunCell(text: '129,000원', check: RunCellCheck.verified)],
        where: 'www.a-shop.example.com',
      ),
      RunComparisonRow(
        label: 'B몰',
        cells: [
          RunCell(text: '135,000원 (02-555-1234)', check: RunCellCheck.verified),
        ],
        where: 'm.b-mall.example.co.kr',
      ),
    ],
  ),
  sourceHosts: const ['www.a-shop.example.com', 'm.b-mall.example.co.kr'],
);

/// A lookup answer whose candidate carries a phone number and an address.
LookupAnswer dentistAnswer({String id = 'e-lookup', int at = 3}) =>
    LookupAnswer(
      id: id,
      createdAt: _at(at),
      result: const LookupResult(
        answer: '가나치과가 가까워요. 02-123-4567',
        candidates: [
          LookupCandidate(
            name: '가나치과',
            address: '서울 강남구 1',
            phone: '+8221234567',
          ),
          LookupCandidate(name: '다라치과'),
        ],
        question: '정자동 치과',
      ),
    );

/// The reproduction conversation: the request, the run, an assistant line, a lookup and its question.
List<StoredChatEntry> sunglassesConversation() => [
  UserSaid(
    id: 'e-ask',
    createdAt: _at(0),
    text: '젠틀몬스터 선글라스 가격 비교해 줘',
    spoken: false,
  ),
  sunglassesRun(),
  AssistantSaid(id: 'e-reply', createdAt: _at(2), text: '비교했어요'),
  dentistAnswer(),
];

/// [sunglassesConversation] followed by [extra] chit-chat pairs (two items each), so the run slides back.
List<StoredChatEntry> sunglassesThenChat(int extra) => [
  ...sunglassesConversation(),
  for (var i = 0; i < extra; i++) ...[
    UserSaid(
      id: 'e-u$i',
      createdAt: _at(10 + 2 * i),
      text: '잡담 $i',
      spoken: false,
    ),
    AssistantSaid(id: 'e-a$i', createdAt: _at(11 + 2 * i), text: '네 $i'),
  ],
];
