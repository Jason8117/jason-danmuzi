// SPEC-WEB-001 REQ-023 (OD-11 (A′), owner decision 2026-12-09), design.md §4.5: the fixed words a replanned
// web.search may add on top of the request's own words, and the Korean particles stripped from a word's end.
// The list is code on purpose: only words that carry no page content and no address may pass. Changing it is a
// reviewed commit with its table test (searchQuery.test.ts).

const WORDS = [
  // Korean
  "최저가", "가격", "할인", "정가", "후기", "리뷰", "평점", "비교", "순위", "추천", "영업시간", "휴무", "위치", "메뉴",
  "예약", "재고", "배송", "배송비", "쿠폰", "공식", "매장", "근처", "오늘", "내일", "이번", "주말", "신상품", "사용법",
  "사양", "가격비교", "최신", "중고", "새상품", "정품", "판매처", "구매", "무료배송", "전화", "시간", "요금",
  "가성비", "인기", "할인가", "특가", "용량", "크기", "색상",
  // English
  "price", "prices", "review", "reviews", "cheapest", "compare", "comparison", "hours", "best", "deal", "deals",
  "discount", "rating", "ratings", "menu", "location", "stock", "shipping", "official", "store", "near", "today",
  "used", "new", "spec", "specs",
];

/** Normalized (NFKC, lowercase) general words. */
export const GENERAL_WORDS: ReadonlySet<string> = new Set(WORDS.map((word) => word.normalize("NFKC").toLowerCase()));

/** Particles stripped once from a word's end, longest first (design.md §4.5). */
export const PARTICLES: readonly string[] = [
  "에서", "으로", "까지", "부터", "이랑", "하고",
  "을", "를", "이", "가", "은", "는", "의", "에", "로", "와", "과", "도", "만", "랑",
];
