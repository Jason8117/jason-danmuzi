import 'package:kolbi_core/kolbi_core.dart';

// SPEC-MEM-001 design.md §5.2-5.3: the user-facing words of memory, in one place (해요체; the app is "콜비").

String memorySavedLine(String text) => '이렇게 기억했어요: $text';
String memorySuggestLine(String text) => '기억해 둘까요? $text';
const memoryRefusedLine = '이런 정보는 기억하지 않아요';
const memoryFullLine = '기억이 가득 찼어요. 기억 화면에서 정리해 주세요';
const memoryOffLine = '기억이 꺼져 있어요';
const memoryDeletedLine = '지운 기억이에요';

/// design.md §5.2 (m-1): above the confirm card when the server's gate held the place search.
const placeSearchHeldLine = '기억한 내용은 장소 검색에 쓰지 않아서 장소를 찾지 않았어요';

/// design.md §5.3 (OD-10 (A)): which categories a search may use.
const memorySearchNote =
    '자주 가는 곳·말투와 선호는 찾기 검색어에 쓰일 수 있어요. 나에 대해·사람 호칭은 검색에 쓰지 않아요.';
const memoryEmptyLine = "'우리 집은 정자동이야, 기억해 줘'처럼 말하면 여기에 모여요";
const memoryStaysLine = '대화 기록을 지워도 기억은 남아요. 기억은 이 휴대폰에만 있어요.';
const memoryUnavailableLine = '이 서버에서는 기억을 쓸 수 없어요';
const memoryClearAllTitle = '모든 기억을 지울까요?';
const memoryClearAllMessage = '이 휴대폰에 있는 기억이 모두 지워져요. 대화 기록은 그대로예요.';

/// The line for a fact the rules refused (the store checked again).
String memoryRejectionLine(MemoryRejection reason) => switch (reason) {
  MemoryRejection.sensitive => memoryRefusedLine,
  MemoryRejection.full => memoryFullLine,
  MemoryRejection.empty => '기억할 내용을 적어 주세요',
  MemoryRejection.tooLong => '$memoryTextChars자까지 기억할 수 있어요',
};

/// "12월 27일 · 말로 기억함".
String memoryMetaLine(MemoryItem item) {
  final seoul = item.updatedAt.add(const Duration(hours: 9));
  return '${seoul.month}월 ${seoul.day}일 · ${item.source.label}';
}
