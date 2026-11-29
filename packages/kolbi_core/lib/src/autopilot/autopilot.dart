import 'package:characters/characters.dart';
import 'package:meta/meta.dart';

import '../models/call_models.dart';
import '../models/intake_models.dart';
import '../models/place_models.dart';

// SPEC-AUTOPILOT-001: when the app proceeds to a call without asking. The screens only follow these two
// decisions (plan.md §A.0); the server's autoStart path and in-call approvals are unchanged.

/// How a request becomes a call (REQ-001). Stored on the device only; a missing value is [auto] (OD-8).
enum CallStartMode {
  /// A settled request counts down on SCR-A02, then starts like [이대로 시작].
  auto,

  /// Today's flow: the place list, then the plan card and [이대로 시작].
  confirm;

  /// Missing → [auto] (everyone, OD-8); an unknown value → [confirm], the safer one.
  static CallStartMode parse(String? value) => switch (value) {
    null || 'auto' => auto,
    _ => confirm,
  };
}

/// OD-1: the countdown on SCR-A02.
const autoDialCountdown = Duration(seconds: 5);

/// Where SCR-A02 was opened from; [CallStartMode.auto]'s [수정] goes back accordingly (REQ-010).
enum AutoDialOrigin { intake, place }

/// What SCR-A02 receives. Kept in screen memory only; [placeAddress] is for display, never stored (D-8).
@immutable
class AutoDialStart {
  const AutoDialStart({
    required this.draft,
    required this.origin,
    this.placeAddress,
  });

  final PlanDraft draft;
  final AutoDialOrigin origin;

  /// The auto-picked place's address, so a place in another city can be spotted before the call (§A.4).
  final String? placeAddress;
}

/// A practice server: `/v1/config` says `simulated` and no real calls. An older server without `provider`
/// also reads `realCalls` as false, so `realCalls` alone is not enough (plan.md §A.2).
bool isPracticeServer(ServerInfo? server) =>
    server != null && server.provider == 'simulated' && !server.realCalls;

final _e164 = RegExp(r'^\+[1-9][0-9]{7,14}$');

/// Same limit as the plan card and the server's `CreateTaskBody`, in UTF-16 units.
const _maxGoalLength = 1000;

// @MX:ANCHOR: [AUTO] The only gate between an intake result and a call that starts without the plan card.
// @MX:REASON: Every condition here keeps a call from starting on a guess (REQ-004, REQ-005, OD-3, OD-4); widening one needs an owner decision.
// @MX:SPEC: SPEC-AUTOPILOT-001 REQ-004
/// True only when the target and number are settled (plan.md §A.2 rules 1-6). The requester's name is
/// checked before intake by the assistant, and the server checks the number again on create.
bool autoDialReady(IntakeResult r, ServerInfo? server) {
  final d = r.draft;
  final trusted =
      d.source == IntakeSource.llm ||
      (d.source == IntakeSource.heuristic && isPracticeServer(server));
  final phone = d.phoneNumber;
  final goal = d.goal.trim();
  return trusted &&
      r.missing.isEmpty &&
      (d.targetName?.trim().isNotEmpty ?? false) &&
      phone != null &&
      _e164.hasMatch(phone) &&
      !d.numberBlocked &&
      (d.phoneSource == PhoneSource.text ||
          d.phoneSource == PhoneSource.history) &&
      goal.length >= 5 &&
      goalWithConditions(goal, d.conditions).length <= _maxGoalLength;
}

/// Region-word suffixes (plan.md §A.3); `시`·`군`·`읍`·`면`·`리` are judged by [_regionNames] only.
const _regionSuffixes = ['역', '동', '구', '로', '길'];

/// Words with a region suffix that are businesses or things, not places.
const _notRegion = {
  '가구',
  '문구',
  '공구',
  '완구',
  '도구',
  '야구',
  '농구',
  '축구',
  '탁구',
  '당구',
  '친구',
  '연구',
  '출구', //
  '입구',
  '무역',
  '번역',
  '통역',
  '지역',
  '영역',
  '운동',
  '자동',
  '냉동',
  '이동',
  '활동',
  '도로',
  '통로', //
  '경로', '미로', '피로', '비스트로', '레트로', '산책길',
};

/// Food and shop words that read as a road with `로`·`길` ("스시로", "마라탕길"), sync audit 1 (S2). A road
/// name mistaken for one of these only keeps the list (no region word), the safe direction.
const _businessStems = {
  '스시', '초밥', '파스타', '피자', '치킨', '고기', '마라탕', '국수', '칼국수', '쌀국수', '우동', '라멘', //
  '커피', '갈비', '곱창', '족발', '김밥', '버거', '햄버거', '떡볶이', '돈가스', '카레', '타코', '빵', //
  // Sync audit 2 (R2): spelling variants and other common foods.
  '돈까스', '회전초밥', '샤브샤브', '짬뽕', '짜장', '짜장면', '순대', '순대국', '국밥', '해장국', //
  '감자탕', '삼겹살', '닭갈비', '찜닭', '보쌈', '냉면', '막국수', '탕수육', '훠궈', '마라샹궈', //
  '오마카세', '스테이크', '브런치', '베이글', '도넛', '와플', '빙수', '케이크', '디저트', //
};

const _regionNames = {
  '강남', '홍대', '신촌', '이태원', '여의도', '잠실', '판교', '성수', '건대', '명동', '서울', '부산', //
  '대구', '인천', '광주', '대전', '울산', '세종', '제주', '서울시', '부산시', '대구시', '인천시', //
  '광주시', '대전시', '울산시', '세종시', '제주시', '수원시', '성남시', '고양시', '용인시', '창원시', //
  '청주시', '전주시', '천안시', '안양시', '안산시', '화성시', '평택시', '김해시', '포항시', '서귀포시',
};

/// A word of a search term that names where to search (plan.md §A.3 "지역 낱말").
bool isRegionWord(String word) {
  final w = word.trim();
  if (_regionNames.contains(w)) return true;
  return w.characters.length >= 2 &&
      _regionSuffixes.any(w.endsWith) &&
      !_notRegion.contains(w) &&
      !((w.endsWith('로') || w.endsWith('길')) &&
          _businessStems.contains(w.substring(0, w.length - 1)));
}

String _squash(String text) =>
    text.replaceAll(RegExp(r'\s+'), '').toLowerCase();

// @MX:ANCHOR: [AUTO] Decides whether place selection calls a place the user did not choose.
// @MX:REASON: Each rule (plan.md §A.3 0-7) closes a way to call the wrong place; the example table pins them all.
// @MX:SPEC: SPEC-AUTOPILOT-001 REQ-007
/// The place to call without showing the list, or null to show it. The first callable place in the
/// server's order, only when every rule holds; a first callable place that fails relevance ends the check.
Place? autoPickFor(
  PlaceSearchStart s,
  PlaceSearchResult r,
  ServerInfo? server, {
  required bool usedPosition,
}) {
  // 0-2: a real-call server, an AI interpretation, a term that did not come from the sentence rule.
  if (server?.realCalls != true) return null;
  if (s.draft.source != IntakeSource.llm) return null;
  if (s.keywordFrom == PlaceKeywordFrom.sentence) return null;
  // 3: short and not cut at 30 characters.
  final keyword = s.keyword.trim();
  if (keyword.isEmpty) return null;
  final words = keyword.split(RegExp(r'\s+'));
  if (words.length > 4 || keyword.characters.length >= 30) return null;
  // 4: clear where it searched.
  final business = words.where((w) => !isRegionWord(w)).toList();
  final placed = s.nearby
      ? usedPosition
      : s.keywordFrom == PlaceKeywordFrom.served &&
            business.isNotEmpty &&
            business.length < words.length;
  if (!placed) return null;
  // 5-6: Kakao, and the first callable place in the server's order (never re-sorted).
  if (r.source != PlaceSearchSource.kakao) return null;
  final first = r.places.where((p) => p.callable).firstOrNull;
  if (first == null) return null;
  // 7: relevance; region words never count.
  final name = _squash(first.name);
  final category = _squash(first.category ?? '');
  if (s.nearby && s.keywordFrom == PlaceKeywordFrom.name) {
    return name.contains(_squash(keyword)) ? first : null;
  }
  final terms = {
    for (final w in business) ...[
      w,
      if (w.endsWith('집')) w.substring(0, w.length - 1),
    ],
  }.map(_squash).where((t) => t.characters.length >= 2);
  final relevant = s.nearby
      ? terms.any(category.contains)
      : terms.any((t) => name.contains(t) || category.contains(t));
  return relevant ? first : null;
}

/// The request [이대로 시작] sends from an untouched plan card (plan_card_screen.dart:94-103), so the
/// countdown and the plan card start the same call (AC-008 (4)).
NewCallRequest newCallRequestFor(
  PlanDraft draft, {
  required String requesterName,
  String? callbackNumber,
}) => NewCallRequest(
  targetName: draft.targetName?.trim() ?? '',
  phoneNumber: draft.phoneNumber ?? '',
  goal: goalWithConditions(draft.goal.trim(), draft.conditions),
  context: draft.context?.trim() ?? '',
  language: draft.language,
  requesterName: requesterName,
  callbackNumber: callbackNumber,
  autoStart: true,
);
