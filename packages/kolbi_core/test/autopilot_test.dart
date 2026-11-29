// SPEC-AUTOPILOT-001: when the app proceeds without asking (plan.md §A.2, §A.3), and the request it sends.
import 'package:kolbi_core/kolbi_core.dart';
import 'package:test/test.dart';

const realServer = ServerInfo(
  provider: 'kat',
  realCalls: true,
  brain: 'openai',
);
const practiceServer = ServerInfo(
  provider: 'simulated',
  realCalls: false,
  brain: 'heuristic',
);

/// "모름": an older server without `provider`, which also reads `realCalls` as false.
const noProviderServer = ServerInfo(realCalls: false, brain: 'heuristic');

IntakeResult intake({
  IntakeSource source = IntakeSource.llm,
  String? targetName = '라 파스타',
  String? phoneNumber = '+8221234567',
  PhoneSource? phoneSource = PhoneSource.history,
  bool numberBlocked = false,
  String goal = '금요일 7시 2명 예약',
  List<String> conditions = const [],
  List<String> missing = const [],
}) => IntakeResult(
  draft: PlanDraft(
    goal: goal,
    targetName: targetName,
    phoneNumber: phoneNumber,
    phoneSource: phoneSource,
    numberBlocked: numberBlocked,
    conditions: conditions,
    source: source,
  ),
  missing: missing,
);

Place place(
  String name,
  String category, {
  PlacePhoneCheck check = PlacePhoneCheck.ok,
  String number = '+8221110000',
}) => Place(
  id: name,
  name: name,
  category: category,
  phoneNumber: check == PlacePhoneCheck.ok ? number : null,
  phoneCheck: check,
);

PlaceSearchStart start(
  String keyword, {
  PlaceKeywordFrom from = PlaceKeywordFrom.served,
  bool nearby = false,
  IntakeSource source = IntakeSource.llm,
}) => PlaceSearchStart(
  draft: PlanDraft(goal: '금요일 7시 2명 예약', source: source),
  requestText: keyword,
  keyword: keyword,
  nearby: nearby,
  keywordFrom: from,
);

PlaceSearchResult kakao(List<Place> places) =>
    PlaceSearchResult(source: PlaceSearchSource.kakao, places: places);

void main() {
  // AC-004 / AC-005 (plan.md §A.2, fifteen rows)
  test('autoDialReady follows the example table', () {
    final rows = <(int, IntakeResult, ServerInfo?, bool)>[
      (1, intake(), realServer, true),
      (2, intake(source: IntakeSource.heuristic), realServer, false),
      (
        3,
        intake(source: IntakeSource.heuristic, phoneSource: PhoneSource.text),
        practiceServer,
        true,
      ),
      (4, intake(source: IntakeSource.heuristic), null, false),
      (4, intake(source: IntakeSource.heuristic), noProviderServer, false),
      (5, intake(targetName: null, missing: ['targetName']), realServer, false),
      (
        6,
        intake(phoneNumber: null, phoneSource: null, missing: ['phoneNumber']),
        realServer,
        false,
      ),
      (
        7,
        intake(
          phoneNumber: null,
          numberBlocked: true,
          missing: ['phoneNumber'],
        ),
        realServer,
        false,
      ),
      (8, intake(goal: '예약'), realServer, false),
      (9, intake(goal: '가' * 990, conditions: ['8시도 괜찮아요']), realServer, false),
      (10, intake(targetName: '  '), realServer, false),
      (
        11,
        IntakeResult(draft: PlanDraft.blank('라 파스타 7시 예약')),
        practiceServer,
        false,
      ),
      (12, intake(missing: ['goal']), realServer, false),
      (
        13,
        intake(
          targetName: '치과',
          phoneNumber: '+8221110000',
          conditions: ['10시 전이면 좋아요'],
        ),
        practiceServer,
        true,
      ),
      (
        14,
        intake(source: IntakeSource.heuristic, phoneSource: null),
        practiceServer,
        false,
      ),
      (15, intake(phoneNumber: '021234567'), realServer, false),
    ];
    for (final (row, result, server, expected) in rows) {
      expect(autoDialReady(result, server), expected, reason: 'row $row');
    }
    // Row 9 is just over the limit: 990 + "\n조건: 8시도 괜찮아요" = 1,003 UTF-16 units.
    expect(goalWithConditions('가' * 990, ['8시도 괜찮아요']).length, 1003);
    expect(
      autoDialReady(
        intake(goal: '가' * 986, conditions: ['8시도 괜찮아요']),
        realServer,
      ),
      isTrue,
    );
  });

  test('ServerInfo reads the provider', () {
    final kat = ServerInfo.fromJson({
      'provider': 'kat',
      'realCalls': true,
      'brain': 'openai',
    });
    expect(kat.provider, 'kat');
    expect(kat.realCalls, isTrue);
    final old = ServerInfo.fromJson({'realCalls': false, 'brain': 'heuristic'});
    expect(old.provider, isNull);
    expect(ServerInfo.fromJson({'provider': 3}).provider, isNull);
    expect(isPracticeServer(practiceServer), isTrue);
    expect(
      isPracticeServer(noProviderServer),
      isFalse,
      reason: 'realCalls alone is not enough',
    );
    expect(isPracticeServer(realServer), isFalse);
    expect(
      isPracticeServer(
        const ServerInfo(provider: 'simulated', realCalls: true, brain: 'x'),
      ),
      isFalse,
    );
    expect(isPracticeServer(null), isFalse);
  });

  test('call start mode reads missing as auto and unknown as confirm', () {
    expect(CallStartMode.parse(null), CallStartMode.auto);
    expect(CallStartMode.parse('auto'), CallStartMode.auto);
    expect(CallStartMode.parse('confirm'), CallStartMode.confirm);
    expect(CallStartMode.parse('xyz'), CallStartMode.confirm);
    expect(autoDialCountdown, const Duration(seconds: 5));
  });

  // AC-007 (plan.md §A.3 region words)
  test('region words are suffixes or the fixed list, minus business words', () {
    for (final word in [
      '강남역',
      '망원동',
      '마포구',
      '을지로',
      '테헤란로',
      '가로수길',
      '강남',
      '홍대',
      '수원시',
      '서울숲길',
      '종로',
    ]) {
      expect(isRegionWord(word), isTrue, reason: word);
    }
    for (final word in [
      '파스타집', '치과', '스타벅스', '망원', '수리', '베이커리', '스시', '냉면', //
      '가구', '문구', '무역', '운동', '비스트로', '역', '라면', '택시',
      // Sync audit 1 (S2): a food word with 로/길 is a business, not a road.
      '스시로', '파스타로', '고기로', '마라탕길', '치킨로', '피자길',
      // Sync audit 2 (R2): spelling variants and other common foods.
      '돈까스길', '회전초밥로', '샤브샤브로', '짬뽕로', '순대국길', '삼겹살로',
    ]) {
      expect(isRegionWord(word), isFalse, reason: word);
    }
  });

  // AC-007 (plan.md §A.3, thirty-two rows)
  test('autoPickFor follows the example table', () {
    final pasta = kakao([place('라 파스타 강남점', '양식')]);
    final rows =
        <
          (int, PlaceSearchStart, PlaceSearchResult, ServerInfo?, bool, String?)
        >[
          (1, start('강남역 파스타집'), pasta, realServer, false, '라 파스타 강남점'),
          (
            2,
            start('강남역 파스타집', source: IntakeSource.heuristic),
            pasta,
            realServer,
            false,
            null,
          ),
          (
            3,
            start('강남역 파스타집', from: PlaceKeywordFrom.sentence),
            pasta,
            realServer,
            false,
            null,
          ),
          (
            4,
            start('지난주 주문한 상품 취소하고 환불받고 싶어요 수수료가 가'),
            kakao([place('연습용 지난주 가', '연습용')]),
            realServer,
            false,
            null,
          ),
          (
            5,
            start('치과', nearby: true),
            kakao([
              place('밝은피부과', '피부과', check: PlacePhoneCheck.invalid),
              place('서울밝은치과의원', '치과'),
            ]),
            realServer,
            true,
            '서울밝은치과의원',
          ),
          (
            6,
            start('치과', nearby: true),
            kakao([place('바른의원', '의원'), place('미소치과', '치과')]),
            realServer,
            true,
            null,
          ),
          (
            7,
            start('약국', nearby: true),
            kakao([
              for (final n in ['가', '나', '다'])
                place('$n약국', '약국', check: PlacePhoneCheck.missing),
            ]),
            realServer,
            true,
            null,
          ),
          (
            8,
            start('라 파스타', from: PlaceKeywordFrom.name, nearby: true),
            kakao([place('라 파스타', '양식')]),
            realServer,
            true,
            '라 파스타',
          ),
          (
            9,
            start('꽃집', nearby: true),
            kakao([place('행복한 꽃가게', '꽃집')]),
            realServer,
            true,
            '행복한 꽃가게',
          ),
          (
            10,
            start('치과', nearby: true),
            PlaceSearchResult(
              source: PlaceSearchSource.unknown,
              places: [place('미소치과', '치과')],
            ),
            realServer,
            true,
            null,
          ),
          (11, start('치과', nearby: true), kakao([]), realServer, true, null),
          (
            12,
            start('역삼역 starbucks'),
            kakao([place('STARBUCKS 역삼점', '카페')]),
            realServer,
            false,
            'STARBUCKS 역삼점',
          ),
          (
            13,
            start('파스타집', nearby: true),
            PlaceSearchResult(
              source: PlaceSearchSource.simulated,
              places: [place('연습용 파스타집 가', '연습용')],
            ),
            practiceServer,
            true,
            null,
          ),
          (14, start(''), pasta, realServer, false, null),
          (
            15,
            start('가' * 30),
            kakao([place('가' * 30, '기타')]),
            realServer,
            false,
            null,
          ),
          (16, start('강남역 파스타집'), pasta, null, false, null),
          (16, start('강남역 파스타집'), pasta, noProviderServer, false, null),
          (
            17,
            start('파스타집'),
            kakao([place('파스타 하우스', '양식')]),
            realServer,
            false,
            null,
          ),
          (
            18,
            start('라 파스타', from: PlaceKeywordFrom.name),
            kakao([place('라 파스타', '양식')]),
            realServer,
            false,
            null,
          ),
          (
            19,
            start('강남역 치과'),
            kakao([place('OO약국 강남역점', '약국')]),
            realServer,
            false,
            null,
          ),
          (
            20,
            start('치과', nearby: true),
            kakao([place('미소치과', '치과')]),
            realServer,
            false,
            null,
          ),
          (
            21,
            start('강남역'),
            kakao([place('강남역 파스타', '양식')]),
            realServer,
            false,
            null,
          ),
          (
            22,
            start('에어컨 수리'),
            kakao([place('OO에어컨', '가전제품수리')]),
            realServer,
            false,
            null,
          ),
          (
            23,
            start('베이커리 카페'),
            kakao([place('OO베이커리', '카페')]),
            realServer,
            false,
            null,
          ),
          (
            24,
            start('스시 오마카세'),
            kakao([place('스시 오마카세 OO', '일식')]),
            realServer,
            false,
            null,
          ),
          (
            25,
            start('강남 가구'),
            kakao([place('OO가구 강남점', '가구')]),
            realServer,
            false,
            'OO가구 강남점',
          ),
          (
            26,
            start('수원시 냉면'),
            kakao([place('OO냉면', '냉면')]),
            realServer,
            false,
            'OO냉면',
          ),
          (
            27,
            start('망원 치과', nearby: true),
            kakao([place('망원약국', '약국')]),
            realServer,
            true,
            null,
          ),
          (
            28,
            start('파스타집', nearby: true),
            kakao([place('라 파스타', '양식')]),
            realServer,
            true,
            null,
          ),
          (
            29,
            start('스시로 초밥'),
            kakao([place('OO초밥 부산점', '초밥')]),
            realServer,
            false,
            null,
          ),
          (
            30,
            start('을지로 파스타로'),
            kakao([place('파스타로 을지로점', '양식')]),
            realServer,
            false,
            '파스타로 을지로점',
          ),
          (
            31,
            start('돈까스길 돈까스'),
            kakao([place('OO돈까스 부산점', '돈까스')]),
            realServer,
            false,
            null,
          ),
          (
            32,
            start('회전초밥로 초밥'),
            kakao([place('OO초밥', '초밥')]),
            realServer,
            false,
            null,
          ),
        ];
    for (final (row, s, r, server, usedPosition, expected) in rows) {
      expect(
        autoPickFor(s, r, server, usedPosition: usedPosition)?.name,
        expected,
        reason: 'row $row',
      );
    }
  });

  test('placeSearchStartFor records where the keyword came from', () {
    IntakeResult missing({String? targetName, String? placeQuery}) =>
        IntakeResult(
          draft: PlanDraft(goal: '예약', targetName: targetName),
          missing: const ['phoneNumber'],
          placeQuery: placeQuery,
        );
    final served = placeSearchStartFor(
      '강남역 근처 파스타집 예약해 줘',
      missing(placeQuery: '강남역 파스타집'),
    )!;
    expect(served.keywordFrom, PlaceKeywordFrom.served);
    expect(served.keyword, '강남역 파스타집');
    final name = placeSearchStartFor(
      '라 파스타 예약해 줘',
      missing(targetName: '라 파스타'),
    )!;
    expect(name.keywordFrom, PlaceKeywordFrom.name);
    expect(name.keyword, '라 파스타');
    final sentence = placeSearchStartFor('내일 치과 예약 바꿔 줘', missing())!;
    expect(sentence.keywordFrom, PlaceKeywordFrom.sentence);
    expect(sentence.keyword, '치과');
    // The constructor keeps working without the new argument (existing callers and tests).
    expect(
      PlaceSearchStart(
        draft: const PlanDraft(goal: 'x'),
        requestText: 'x',
        keyword: 'x',
        nearby: false,
      ).keywordFrom,
      PlaceKeywordFrom.sentence,
    );
  });

  // AC-008 (4): the plan card sends these values when nothing is edited (plan_card_screen.dart:94-103).
  test('newCallRequestFor matches an untouched plan card', () {
    const draft = PlanDraft(
      targetName: ' 라 파스타 ',
      phoneNumber: '+8221234567',
      goal: ' 금요일 7시 2명 예약 ',
      conditions: ['8시도 괜찮아요'],
      phoneSource: PhoneSource.history,
      source: IntakeSource.llm,
    );
    final request = newCallRequestFor(
      draft,
      requesterName: '김민수',
      callbackNumber: '010-1234-5678',
    );
    expect(request.targetName, '라 파스타');
    expect(request.phoneNumber, '+8221234567');
    expect(request.goal, '금요일 7시 2명 예약\n조건: 8시도 괜찮아요');
    expect(request.context, '');
    expect(request.language, CallLanguage.ko);
    expect(request.autoStart, isTrue);
    expect(request.toJson(), {
      'targetName': '라 파스타',
      'phoneNumber': '+8221234567',
      'goal': '금요일 7시 2명 예약\n조건: 8시도 괜찮아요',
      'language': 'ko',
      'requesterName': '김민수',
      'callbackNumber': '010-1234-5678',
      'autoStart': true,
    });
    final withContext = newCallRequestFor(
      const PlanDraft(
        goal: '예약 확인',
        targetName: 'a',
        phoneNumber: '+8221234567',
        context: ' 2층 ',
      ),
      requesterName: '김민수',
      callbackNumber: '',
    );
    expect(withContext.context, '2층');
    expect(withContext.toJson().containsKey('callbackNumber'), isFalse);
  });

  test(
    'AutoDialStart carries the draft, the origin and the display address',
    () {
      const s = AutoDialStart(
        draft: PlanDraft(goal: 'x'),
        origin: AutoDialOrigin.place,
        placeAddress: '서울 강남구 테헤란로 12',
      );
      expect(s.origin, AutoDialOrigin.place);
      expect(s.placeAddress, '서울 강남구 테헤란로 12');
      expect(
        const AutoDialStart(
          draft: PlanDraft(goal: 'x'),
          origin: AutoDialOrigin.intake,
        ).placeAddress,
        isNull,
      );
    },
  );
}
