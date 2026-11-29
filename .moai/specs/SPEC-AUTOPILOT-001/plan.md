# SPEC-AUTOPILOT-001 구현 계획 (0.1.3)

검토 순서 안내: 바뀔 가능성이 큰 결정(언제 묻지 않고 거는지, 장소를 언제 자동으로 고르는지, 카운트다운 화면의 상태와 이동, 두 방식의 기본값)을 앞에 두고, 경로 등록·내보내기 한 줄 같은 기계적 작업을 뒤에 둔다. 줄 번호는 모두 `559af37` 기준이다.

## A. 접근 방식

### A.0 순서를 이렇게 정한 이유

이 SPEC의 위험은 "사용자가 보지 못한 채 잘못된 곳에 전화가 걸리는 것" 하나다. 그래서 진행 여부를 정하는 두 순수 함수(`autoDialReady`, `autoPickFor`)를 `kolbi_core`에 두고 예시 표를 먼저 시험으로 고정한다(RED). 화면은 그 판단을 따르기만 한다. 서버에는 이미 `autoStart` 경로가 있으므로(`server/src/services/callService.ts:239-263` 만들기, `:391-433` 계획 뒤 자동 시작) 서버는 바꾸지 않는다. "직접 확인" 방식은 지금 코드 경로를 그대로 지나가게 하여, 그 방식으로 도는 기존 시험이 지금 흐름을 그대로 지킨다. 기본값이 모두 "자동 진행"(OD-8)이라 자동 진행 조건에 닿는 기존 시험 셋은 사전 값 한 줄로 "직접 확인"을 고르게 한다(§A.1).

### A.1 두 방식과 기본값 (REQ-001~REQ-003)

- `CallStartMode { auto, confirm }`은 `kolbi_core`의 값 타입이고, 저장은 앱의 `SettingsController`(`app/lib/core/config/app_settings.dart:57-102`)가 맡는다. 키는 `callStartMode`, 값은 글자 `"auto"`/`"confirm"`이다. 키가 없으면 `auto`(새 사용자·기존 사용자 모두, OD-8), 모르는 값은 `confirm`으로 읽는다. 기본값은 저장하지 않는다(그래서 기존 시험의 `SharedPreferences` 키 목록 검사, `app/test/places_test.dart:530-533`·`:701-704`가 그대로다).
- 바꾸기는 `setCallStartMode(mode)` 하나로, 설정 화면의 고르기 칸이 부른다. 설정 화면의 [저장](`settings_screen.dart:161`)과 따로 바로 저장한다. `save()`(`app_settings.dart:84-101`)는 이 값을 지금 값 그대로 보존한다(`trustNoticeAcknowledged`를 지키는 방식과 같음, `:90-91`).
- 기존 시험과의 관계: 기본값이 `auto`이므로 자동 진행 조건(§A.2)에 닿는 기존 시험은 자동 진행으로 바뀐다. 이 계획 작업에서 시험 파일을 읽어 확인한 결과 닿는 것은 `app/test/assistant_test.dart`의 셋뿐이다(AI 해석 `draftFor`, `:103-114`를 접수 대역에 넣는 `:221`, `:663`, `:1003`). 그 파일의 공통 사전 값 `profile`(`:40-44`)에 `'callStartMode': 'confirm'` 한 줄을 더해, 그 셋이 원래 확인하려던 직접 확인 흐름(계획 카드)을 그대로 보게 한다(AC-016 표). 그 밖의 기존 시험은 자동 진행 조건에 닿지 않는다(접수 대역 기본값이 빈 초안이고, 휴리스틱 초안은 연습 서버에서만 자동인데 대역의 서버 정보에는 `provider`가 없음, §A.2).

### A.2 부탁 해석이 "정해졌는지" — `autoDialReady(IntakeResult r, ServerInfo? server)` (REQ-004, REQ-005)

연습 서버 판단: `ServerInfo`(`packages/kolbi_core/lib/src/models/call_models.dart:351-361`)는 지금 `realCalls`와 `brain`만 읽고, `realCalls`가 없으면 거짓으로 읽는다(`:355`). 그래서 "`realCalls == false`"만으로는 칸이 없는 옛 서버도 연습 서버로 보게 된다. `/v1/config`는 `provider`(`"simulated"`/`"kat"`)도 보내므로(`server/src/http/app.ts:182-186`) `ServerInfo`에 `provider`(없으면 `null`)를 더해 읽고, 연습 서버는 `provider == "simulated" && realCalls == false`로만 정한다. `/v1/config`가 이미 `provider`를 보낸다는 점은 응답을 고정한 서버 시험들이 보여 준다(`server/src/http/app.test.ts:463`, `:471`, `:486`, `server/src/http/places.test.ts:285`). 그래서 서버는 바꾸지 않는다.

서버 정보는 통화 기능의 `serverInfoProvider`(`app/lib/features/calls/data/calls_repository.dart:17`)에 있다. 비서와 장소 기능은 다른 기능을 가져올 수 없으므로(`app/test/architecture_test.dart:8`, SHELL-001 REQ-018) 새 shell 다리 `app/lib/shell/server_info.dart`를 둔다. 이 파일은 `request_intake.dart`·`place_search.dart`처럼 기능 사이를 잇는 얇은 파일이며 두 함수만 둔다: `currentServerInfo(ref)`(이미 읽은 값, 없으면 `null`)와 `serverInfoWithin(ref, timeout)`(`serverInfoProvider.future`를 최대 `timeout` 기다리고 실패·시간 초과면 `null`). 비서는 접수 결과의 출처가 휴리스틱일 때만 `serverInfoWithin(ref, 2초)`를 부른다. AI 해석은 서버 정보를 보지 않으므로(규칙 1) 기다리지 않는다.

참이 되려면 아래를 모두 만족해야 한다.

1. `r.draft.source == IntakeSource.llm`, 또는 `r.draft.source == IntakeSource.heuristic`이면서 `server`가 연습 서버
2. `r.missing.isEmpty`
3. `r.draft.targetName?.trim()`이 비어 있지 않음(서버는 부탁 문장에 나온 이름이거나 지난 통화 상대의 이름만 준다, `server/src/services/callService.ts:283-286`)
4. `r.draft.phoneNumber`가 E.164 꼴(`^\+[1-9][0-9]{7,14}$`)이고 `!r.draft.numberBlocked`
5. `r.draft.phoneSource`가 `PhoneSource.text` 또는 `PhoneSource.history`(서버가 번호를 문장이나 지난 통화에서만 찾고 `checkTargetNumber`로 거른다, `callService.ts:276-292`)
6. `r.draft.goal.trim().length >= 5` 그리고 `goalWithConditions(goal.trim(), conditions).length <= 1000`(계획 카드의 `_canStart`, `plan_card_screen.dart:55-60`과 같은 기준. 길이는 UTF-16 단위)

이름(요청자 이름)은 이 함수가 보지 않는다. 비서는 이름이 없으면 접수 전에 설정을 연다(`assistant_screen.dart:135-140`). 만들기 직전에 서버가 번호를 다시 검사한다(`callService.ts:239-247`).

예시 표(`packages/kolbi_core/test/autopilot_test.dart`가 그대로 고정). 서버 칸: 실제 = `ServerInfo(provider: 'kat', realCalls: true)`, 연습 = `ServerInfo(provider: 'simulated', realCalls: false)`, 모름 = `null` 또는 `provider` 없음. 따로 적지 않은 칸은 1줄과 같다(`targetName` 라 파스타, `phoneNumber` +8221234567, `phoneSource` history, `numberBlocked` 거짓, `goal` 금요일 7시 2명 예약, 조건 없음, `missing` []).

| # | source | 서버 | 바뀐 칸 | 결과 |
|---|---|---|---|---|
| 1 | llm | 실제 | — | 참 |
| 2 | heuristic | 실제 | — | 거짓(실제 서버의 휴리스틱) |
| 3 | heuristic | 연습 | `phoneSource` text | 참(OD-4) |
| 4 | heuristic | 모름 | — | 거짓(서버 모름) |
| 5 | llm | 실제 | `targetName` 없음, `missing` [targetName] | 거짓 |
| 6 | llm | 실제 | `phoneNumber` 없음, `phoneSource` 없음, `missing` [phoneNumber] | 거짓(장소 경로로) |
| 7 | llm | 실제 | `phoneNumber` 없음, `numberBlocked` 참, `missing` [phoneNumber] | 거짓 |
| 8 | llm | 실제 | `goal` 예약 | 거짓(5자 미만) |
| 9 | llm | 실제 | `goal` "가" 990개, 조건 [8시도 괜찮아요] | 거짓(합쳐 1,003자) |
| 10 | llm | 실제 | `targetName` "  " | 거짓(빈 이름) |
| 11 | heuristic | 연습 | `PlanDraft.blank('라 파스타 7시 예약')`(옛 서버 404) | 거짓(이름·번호 없음) |
| 12 | llm | 실제 | `missing` [goal] | 거짓 |
| 13 | llm | 연습 | `targetName` 치과, `phoneNumber` +8221110000, 조건 [10시 전이면 좋아요] | 참 |
| 14 | heuristic | 연습 | `phoneSource` 없음 | 거짓(번호 출처 모름) |
| 15 | llm | 실제 | `phoneNumber` 021234567 | 거짓(E.164 아님) |

### A.3 장소를 자동으로 고를지 — `autoPickFor(PlaceSearchStart s, PlaceSearchResult r, ServerInfo? server, {required bool usedPosition})` (REQ-006, REQ-007)

검색어 출처: `PlaceSearchStart`(`packages/kolbi_core/lib/src/models/place_models.dart:97-114`)에 `keywordFrom`(`PlaceKeywordFrom { served, name, sentence }`, 기본값 `sentence`)을 더한다. `placeSearchStartFor`(`packages/kolbi_core/lib/src/places/place_intent.dart:223-241`)가 이미 고르는 세 갈래(`:230-234`)를 그대로 기록한다: 서버가 준 `placeQuery`면 `served`, 해석의 대상 이름이면 `name`, 문장 규칙이면 `sentence`. 생성자 인자는 선택값이라 기존 호출과 시험(`packages/kolbi_core/test/places_test.dart`)은 그대로다.

서버의 `placeQuery`가 AI가 준 낱말인지 서버의 문장 규칙인지는 응답에 나오지 않는다(`callService.ts:302-303`). 서버 응답에 출처를 더하는 안은 `/v1/intake` 키를 고정한 기존 시험(`server/src/http/app.test.ts:698-699`)을 고쳐야 해서 고르지 않았다. 이 차이는 규칙 1(AI 해석일 때만)과 규칙 3(길이)으로 줄이고, 그래도 남는 위험은 규칙 4(어디서 찾았는지)와 규칙 7(관련성)로 줄인다. 잔여 위험에 적는다.

근처 검색이 아니면 서버는 좌표 없이 카카오에 묻고 결과는 전국 정확도순이다(`server/src/places/kakaoLocalPlaceSearch.ts:49-58`, `near`가 없으면 `x`·`y`·`radius`·`sort`를 붙이지 않음). 그래서 지역 낱말 없는 업종 검색("파스타집")이나 지점이 여럿인 가게 이름("라 파스타")은 다른 도시의 곳이 첫 후보가 될 수 있다. 이 때문에 규칙 4를 둔다.

지역 낱말: 검색어를 공백으로 나눈 낱말 가운데 다음 둘 중 하나에 해당하는 것.

- 끝말 판정: 2자 이상이고 `역`·`동`·`구`·`로`·`길` 가운데 하나로 끝나며, 아래 업종 예외 목록에 없음(예: 강남역, 망원동, 마포구, 을지로, 테헤란로, 가로수길)
  - 업종 예외 목록(지역이 아님): 가구, 문구, 공구, 완구, 도구, 야구, 농구, 축구, 탁구, 당구, 친구, 연구, 출구, 입구, 무역, 번역, 통역, 지역, 영역, 운동, 자동, 냉동, 이동, 활동, 도로, 통로, 경로, 미로, 피로, 비스트로, 레트로, 산책길
  - 음식·가게 낱말 + `로`·`길`(0.1.5, sync 감사 1차 S2): `로`·`길`로 끝나고 그 앞부분이 다음 목록에 있으면 지역이 아님(예: 스시로, 파스타로, 고기로, 마라탕길). 스시, 초밥, 파스타, 피자, 치킨, 고기, 마라탕, 국수, 칼국수, 쌀국수, 우동, 라멘, 커피, 갈비, 곱창, 족발, 김밥, 버거, 햄버거, 떡볶이, 돈가스, 카레, 타코, 빵(0.1.5 sync 감사 2차 R2에 더함: 돈까스, 회전초밥, 샤브샤브, 짬뽕, 짜장, 짜장면, 순대, 순대국, 국밥, 해장국, 감자탕, 삼겹살, 닭갈비, 찜닭, 보쌈, 냉면, 막국수, 탕수육, 훠궈, 마라샹궈, 오마카세, 스테이크, 브런치, 베이글, 도넛, 와플, 빙수, 케이크, 디저트). 닫힌 목록이라 목록 밖 변형(예: 마카롱길, 쭈꾸미로)은 남는다. 실제 길 이름이 이 꼴이면 업종으로 읽혀 지역 낱말이 모자라므로 고르지 않는다(안전한 쪽)
- 이름 목록 판정: 다음 목록에 그대로 있음. `시`·`군`·`읍`·`면`·`리`로 끝나는 낱말은 끝말로 판정하지 않고 이 목록으로만 판정한다(수리·스시·냉면·라면·택시·베이커리·갤러리 같은 업종 낱말이 많아서다)
  - 강남, 홍대, 신촌, 이태원, 여의도, 잠실, 판교, 성수, 건대, 명동, 서울, 부산, 대구, 인천, 광주, 대전, 울산, 세종, 제주, 서울시, 부산시, 대구시, 인천시, 광주시, 대전시, 울산시, 세종시, 제주시, 수원시, 성남시, 고양시, 용인시, 창원시, 청주시, 전주시, 천안시, 안양시, 안산시, 화성시, 평택시, 김해시, 포항시, 서귀포시

그 밖의 낱말은 업종·가게 낱말이다.

이 판정이 틀리는 두 방향과 그 범위:
- 지역 이름을 업종 낱말로 읽음(목록에 없는 동네 이름, 예: "망원", "시청"): 근처가 아닌 검색에서는 지역 낱말이 모자라 고르지 않는다(안전). 근처 검색에서는 지역 판정을 쓰지 않지만, 그 낱말이 관련성 검사를 채우지 못하도록 근처 검색의 관련성은 분류로만 본다(규칙 7 (a)). 그래서 "망원 치과"(근처)의 첫 후보 "망원약국"은 고르지 않는다.
- 업종 낱말을 지역 낱말로 읽음: `시`·`군`·`읍`·`면`·`리`는 목록으로만 보므로 생기지 않는다. `역`·`동`·`구`·`로`·`길`로 끝나는 업종 낱말이 예외 목록에 없으면 생긴다. 이때 다른 업종 낱말이 함께 있으면 규칙 4 (b)가 잘못 채워져 좌표 없는 전국 검색 결과에서 고를 수 있다. 이 남는 경우는 (1) 서버 검색어(AI가 고른 낱말)이고 (2) 남은 업종 낱말이 후보 이름·분류에 맞아야 하며 (3) SCR-A02가 고른 곳의 주소를 보여 다른 도시면 사용자가 알아보고 [취소]할 수 있다(§A.4)는 세 겹으로 줄어든다. 예외 목록은 화면 검토에서 놓친 낱말이 나오면 더한다. 잔여 위험에 적는다.

`autoPickFor`가 후보를 돌려주는 조건(모두 만족):

0. `server?.realCalls == true`(실제 전화 서버로 확인됨. 연습 서버·모름이면 고르지 않음, OD-4)
1. `s.draft.source == IntakeSource.llm`
2. `s.keywordFrom != PlaceKeywordFrom.sentence`
3. `s.keyword.trim()`이 비어 있지 않고, 공백으로 나눈 낱말이 4개 이하이며, 글자 수(`characters.length`)가 30 미만(30이면 `_cap`, `place_intent.dart:212-217`에 잘린 것)
4. 어디서 찾았는지가 분명함: (a) `s.nearby`이고 이 검색이 위치를 써서 이루어짐(`usedPosition`), 또는 (b) `s.nearby`가 아니고, `s.keywordFrom == served`이며, 검색어에 지역 낱말과 업종 낱말이 하나 이상씩 있음. 그래서 `name` 출처는 근처 검색일 때만 고른다
5. `r.source == PlaceSearchSource.kakao`(연습용 장소 이름은 "연습용 {검색어} {가~마}"라 관련성 검사가 늘 통과해 버림, `server/src/places/simulatedPlaceSearch.ts:29`)
6. 목록 순서에서 첫 번째 `callable` 후보(`place_models.dart:68`)가 있음. 목록을 다시 정렬하지 않는다(서버가 근처면 거리순으로 받음, `kakaoLocalPlaceSearch.ts:53-58`)
7. 관련성: 목록 순서상 첫 번째 걸 수 있는 후보가 다음을 만족함. 지역 낱말은 이 검사에 쓰지 않는다(예: "강남역 치과"에서 "OO약국 강남역점"이 "강남역" 때문에 지나가지 않게). (a) 근처 검색이고 검색어가 서버 검색어면 후보의 **분류**에 업종 낱말이 하나 이상 있음(이름은 보지 않음. 목록에 없는 동네 이름이 업종 낱말로 읽혀 이름에서 맞는 일을 막음) (b) 근처 검색이고 검색어가 대상 이름이면 후보 이름에 검색어 전체가 들어 있음 (c) 근처가 아니면 후보의 이름 또는 분류에 업종 낱말이 하나 이상 있음. 낱말은 업종 낱말 그대로와, "집"으로 끝나면 "집"을 뗀 꼴이며, 2자 이상인 것만 쓴다. 비교는 공백을 지우고 영문 대소문자를 무시한다. 분류는 카카오 분류의 마지막 마디만 온다(`kakaoLocalPlaceSearch.ts:30`, 예: "양식", "치과", "카페"). 첫 번째 걸 수 있는 후보가 이 검사에 지면 다음 후보를 보지 않고 목록을 보인다(예측하기 쉽게)

예시 표(같은 시험 파일이 고정. 서버는 모두 실제, `s`의 출처는 모두 llm, 결과 출처는 모두 kakao, 근처 아님이고 따로 적은 줄만 다름. 분류는 앱이 받는 마지막 마디):

| # | 검색어(출처, 근처) | 결과(목록 순서, 이름 / 분류 / 번호 판정) | 결과 |
|---|---|---|---|
| 1 | 강남역 파스타집(served) | 라 파스타 강남점 / 양식 / ok | 라 파스타 강남점(분류 "양식"에는 낱말이 없고 이름의 "파스타"로만 맞음) |
| 2 | 강남역 파스타집(served), 해석 heuristic | 1과 같음 | 없음(규칙 1) |
| 3 | 강남역 파스타집(sentence) | 1과 같음 | 없음(규칙 2) |
| 4 | 지난주 주문한 상품 취소하고 환불받고 싶어요 수수료가 가(served) | 연습용 … 가 / 연습용 / ok | 없음(규칙 3, 낱말 7개) |
| 5 | 치과(served, 근처·위치 씀) | 밝은피부과 / 피부과 / invalid, 서울밝은치과의원 / 치과 / ok | 서울밝은치과의원(분류에서 맞음) |
| 6 | 치과(served, 근처·위치 씀) | 바른의원 / 의원 / ok, 미소치과 / 치과 / ok | 없음(규칙 7, 첫 걸 수 있는 곳이 무관) |
| 7 | 약국(served, 근처·위치 씀) | 세 곳 모두 missing | 없음(규칙 6) |
| 8 | 라 파스타(name, 근처·위치 씀) | 라 파스타 / 양식 / ok | 라 파스타(규칙 7 (b), 이름에 "라파스타" 전체가 있음) |
| 9 | 꽃집(served, 근처·위치 씀) | 행복한 꽃가게 / 꽃집 / ok | 행복한 꽃가게(분류에서 맞음) |
| 10 | 치과(served, 근처·위치 씀), 결과 출처 unknown | 미소치과 / 치과 / ok | 없음(규칙 5) |
| 11 | 치과(served, 근처·위치 씀) | 결과 없음 | 없음(규칙 6) |
| 12 | 역삼역 starbucks(served) | STARBUCKS 역삼점 / 카페 / ok | STARBUCKS 역삼점(대소문자 무시) |
| 13 | 파스타집(served, 근처·위치 씀), 서버 연습, 결과 출처 simulated | 연습용 파스타집 가 / 연습용 / ok | 없음(규칙 0·5) |
| 14 | "" (served) | 1과 같음 | 없음(규칙 3) |
| 15 | 가 30개(served) | 가가가… / 기타 / ok | 없음(규칙 3, 30자) |
| 16 | 강남역 파스타집(served), 서버 모름 | 1과 같음 | 없음(규칙 0) |
| 17 | 파스타집(served) | 파스타 하우스 / 양식 / ok | 없음(규칙 4, 지역 낱말 없음) |
| 18 | 라 파스타(name) | 라 파스타 / 양식 / ok | 없음(규칙 4, 이름 출처는 근처 검색만) |
| 19 | 강남역 치과(served) | OO약국 강남역점 / 약국 / ok | 없음(규칙 7, 지역 낱말 "강남역"은 관련성에 안 씀) |
| 20 | 치과(served, 근처·위치 못 씀) | 미소치과 / 치과 / ok | 없음(규칙 4) |
| 21 | 강남역(served) | 강남역 파스타 / 양식 / ok | 없음(규칙 4, 업종 낱말 없음) |
| 22 | 에어컨 수리(served) | OO에어컨 / 가전제품수리 / ok | 없음(규칙 4, "수리"는 지역 아님 → 지역 낱말 없음) |
| 23 | 베이커리 카페(served) | OO베이커리 / 카페 / ok | 없음(규칙 4, "베이커리"는 지역 아님) |
| 24 | 스시 오마카세(served) | 스시 오마카세 OO / 일식 / ok | 없음(규칙 4, "스시"는 지역 아님) |
| 25 | 강남 가구(served) | OO가구 강남점 / 가구 / ok | OO가구 강남점("강남"은 목록의 지역, "가구"는 예외 목록이라 업종) |
| 26 | 수원시 냉면(served) | OO냉면 / 냉면 / ok | OO냉면("수원시"는 목록의 지역, "냉면"은 업종) |
| 27 | 망원 치과(served, 근처·위치 씀) | 망원약국 / 약국 / ok | 없음(규칙 7 (a), 근처 검색은 분류로만 보고 "치과"가 분류에 없음) |
| 28 | 파스타집(served, 근처·위치 씀) | 라 파스타 / 양식 / ok | 없음(규칙 7 (a), 분류 "양식"에 "파스타"가 없음. 목록이 보임) |
| 29 | 스시로 초밥(served) | OO초밥 부산점 / 초밥 / ok | 없음(규칙 4, "스시로"는 업종이라 지역 낱말 없음. 0.1.5) |
| 30 | 을지로 파스타로(served) | 파스타로 을지로점 / 양식 / ok | 파스타로 을지로점("을지로"는 지역, "파스타로"는 업종이고 이름에 맞음. 0.1.5) |
| 31 | 돈까스길 돈까스(served) | OO돈까스 부산점 / 돈까스 / ok | 없음(규칙 4, "돈까스길"은 업종이라 지역 낱말 없음. 0.1.5, 감사 2차) |
| 32 | 회전초밥로 초밥(served) | OO초밥 / 초밥 / ok | 없음(규칙 4, "회전초밥로"는 업종이라 지역 낱말 없음. 0.1.5, 감사 2차) |

화면 연결: `PlaceSearchScreen`(`app/lib/features/places/place_search_screen.dart`)은 상태가 `PlaceResults`로 바뀔 때(`_onState`, `:72-84`) shell 다리의 `currentServerInfo(ref)`(§A.2, 없으면 모름. 0.1.5, sync 감사 1차 S3: 아직 없으면 비서처럼 `serverInfoWithin(ref, 2초)`로 기다리고, 실패·시간 초과는 모름. 기다리는 사이 다시 검색했거나 다른 화면이 위에 열렸으면 고르지 않음. 시도는 여전히 한 번. 감사 2차 R1: 기다리는 동안 사용자가 화면을 한 번이라도 누르거나 후보·상세·다시 찾기를 쓰면, 돌아와도 고르지 않음)와 그 결과의 `usedPosition`을 넘겨 `autoPickFor`를 부르고, 다음을 모두 만족하면 SCR-A02를 연다: 방식이 `auto`, 이 화면에서 아직 자동 고르기를 하지 않음, 이 결과가 첫 자동 검색의 결과. "첫 자동 검색"은 컨트롤러가 표시한다: `begin()`(`place_search_controller.dart:73-83`)과 `acceptLocation()`(`:86-91`)이 부른 첫 `search` 한 번에만 `automatic`을 붙이고, `searchArea`(`:130-131`)·`retry`(`:136-137`)·[다시 찾기](`place_search_screen.dart:89-92`)는 붙이지 않는다. `PlaceResults`에 `automatic`과 `usedPosition`(그 검색이 위치를 썼는지, 지금 `_lastUsedPosition`, `:69`, `:146`) 두 칸을 더한다(`place_search_controller.dart:22-29`). 초안은 지금의 `draftFor`(`:164-177`)를 그대로 쓰고, 고른 후보의 `address`를 `placeAddress`로 넘긴다.

### A.4 카운트다운 화면 SCR-A02 (REQ-008~REQ-014)

새 파일 `app/lib/features/calls/presentation/auto_dial_screen.dart`, 경로 `/assistant/dial`(이름 `assistant-dial`, 비서의 자식 경로, `app/lib/shell/app_router.dart:128-155` 옆). `extra`는 `AutoDialStart{draft: PlanDraft, origin: AutoDialOrigin.intake | place, placeAddress: String?}`이고, 없으면 `/assistant`로 돌린다(계획 카드 경로와 같음, `:131-133`). `AutoDialStart`는 `kolbi_core`의 값 타입이다(장소 기능과 통화 기능이 서로 가져오지 않게).

상태:

| 상태 | 들어오는 때 | 보이는 것 | 나가는 때 |
|---|---|---|---|
| `counting(n)` | 화면이 열리고, 첫 통화 안내가 확인돼 있고, 화면 낭독기가 꺼져 있고, 앱이 `resumed` | "{곳}에 {n}초 뒤 전화할게요", 원형 진행 표시, 세 버튼 | 0초 → `starting`, [지금 걸기] → `starting`, [수정]·[취소] → 화면을 떠남(0.1.5, sync 감사 1차 S4: 누르는 순간 상태를 `paused` 문장으로 바꾸고 다시 만들지 않음. 이동이 듣지 않아도 세는 문장이 남지 않음), 수명 주기가 `resumed` 아님 → `paused` |
| `ready` | 화면 낭독기가 켜져 있음(`MediaQuery.accessibleNavigationOf`) | "{곳}에 전화할 준비가 됐어요", 세 버튼 | [지금 걸기] → `starting` |
| `paused` | 세는 중 앱을 벗어남, 또는 첫 통화 안내를 닫음 | "잠시 멈췄어요. 걸려면 [지금 걸기]를 눌러 주세요." | [지금 걸기] → `starting`. 앱으로 돌아와도 그대로 |
| `starting` | 만들기 요청을 보냄 | 진행 표시, 세 버튼 비활성 | 성공 → `openTask`, 실패 → 스낵바 + 같은 초안의 계획 카드로 바꿈 |
| (화면이 사라짐) | 시스템 뒤로 가기(Android 뒤로, iOS 밀어서 닫기), 웹 주소 이동, 위 화면의 pop 등 어떤 이유로든 `dispose` | — | 타이머를 해제하고 깃발을 세워 그 뒤 만들기를 하지 않는다. `counting`·`ready`·`paused`에서 사라지면 요청이 없다(뒤로 가기는 부탁 해석에서 왔으면 비서, 장소에서 왔으면 장소 목록으로 간다). `starting`에서 사라지면 이미 보낸 요청 하나는 그대로 두고(되돌리지 않음, 작업은 업무 탭에 나타남), 응답이 와도 `mounted`가 아니면 `openTask`·스낵바·계획 카드 이동을 하지 않는다(`plan_card_screen.dart:105`·`:107`과 같은 방식) |

- 세기는 1초 간격의 `Timer.periodic`이고, 원형 진행 표시는 남은 초를 값으로 그린다. 움직임 줄이기(`MediaQuery.disableAnimationsOf`)면 진행 표시를 숫자만으로 바꾼다. 상태 문장은 화면이 열릴 때·`paused`가 될 때 한 번씩 `SemanticsService.sendAnnouncement`(공손)로 알린다.
- 장소 자동 고르기에서 왔으면 "전화번호" 행 아래에 고른 곳의 주소 한 줄(`Place.address`, 없으면 줄 없음)을 보인다. `AutoDialStart`에 표시용 `placeAddress`를 두며 화면 메모리에만 있고 저장하지 않는다(D-8). 다른 도시의 곳을 사용자가 알아보게 하는 마지막 안전망이다.
- 첫 통화 안내: 화면이 열린 뒤 첫 프레임에서 `ensureTrustAcknowledged`(`app/lib/core/widgets/trust_notice.dart:27-38`)를 부르고, 참이면 세기를 시작, 거짓이면 `paused`.
- 만들기: `ref.read(callsControllerProvider.notifier).create(newCallRequestFor(draft, requesterName:, callbackNumber:))`. `newCallRequestFor`는 `kolbi_core`의 순수 함수로, 계획 카드가 고치지 않은 초안에서 보내는 값(`plan_card_screen.dart:94-103`: 대상 공백 정리, 초안 번호, `goalWithConditions(goal.trim(), conditions)`, 맥락 공백 정리(없으면 빈 글자), 언어, 요청자 이름·회신 번호, `autoStart: true`)과 같다. 계획 카드 코드는 바꾸지 않고, 같은 값임을 시험으로 고정한다(AC-008 (4)).
- 한 번만 보내기: `starting`에 들어가는 순간 깃발을 세우고 그 뒤의 0초·[지금 걸기]는 무시한다. `dispose`에서도 타이머를 해제하고 같은 깃발을 세운다.
- 수명 주기: `WidgetsBindingObserver`로 `resumed` 밖의 상태(`inactive`·`hidden`·`paused`·`detached`)가 오면 `counting`을 `paused`로 바꾼다(비서는 `inactive`를 무시하지만, 여기서는 OS 창이 뜨는 일이 없으므로 모두 멈춘다).

### A.5 이동 (REQ-004, REQ-006, REQ-009, REQ-010)

`app/lib/shell/navigation.dart`에 함수 셋을 더한다(기능은 `go`를 직접 부르지 않음, `:6-7`).

- `openAssistantDial(router, start)`: `pushNamed(assistantDial, extra: start)`. 비서(부탁 해석)와 장소 선택(자동 고르기)이 부른다.
- `editAutoDial(router, start)`: 출처가 `intake`면 `pushReplacementNamed(assistantPlan, extra: draft)`(뒤로 가면 비서), `place`면 `pop()`(같은 후보의 장소 목록. 그 화면은 이미 자동 고르기를 한 번 했으므로 다시 하지 않음).
- `cancelAutoDial(router)`: 현재 위치가 `/assistant`가 될 때까지 `pop()`(최대 32번, `openTask`의 경계와 같음 `:21-24`). 비서는 보낸 문장을 입력칸에 이미 남겨 두었다(`assistant_screen.dart:146-147`).

비서의 보내기(`assistant_screen.dart:126-156`)는 알림 부탁 분기(`:129-134`)와 이름 확인(`:135-140`)을 그대로 두고, 접수 뒤의 갈래(`:149-155`)만 바꾼다.

```
mode == auto && autoDialReady(result, server) → openAssistantDial(intake)   // server: 휴리스틱일 때만 serverInfoWithin(ref, 2초), AI 해석이면 null
placeSearchStartFor(text, result) != null → openAssistantPlaces(start)   // 자동 고르기는 장소 화면이 판단
그 밖                                    → openAssistantPlan(draft)
```

### A.6 설정 화면 문구 (REQ-002)

`app/lib/features/settings/settings_screen.dart`의 "AI 비서와 기록" 칸(`:155-159`) 앞에 `SectionCard(title: '전화 거는 방식')`을 더한다. 두 항목의 단일 선택 그룹이다.

- 자동 진행 — "대상과 번호가 정해지면 5초 뒤 바로 걸어요. 그 사이 취소하거나 고칠 수 있어요."
- 직접 확인 — "장소를 직접 고르고, 걸기 전에 계획을 확인한 뒤 [이대로 시작]을 눌러요."
- 칸 아래 한 줄: "어느 방식이든 돈이 들거나 약속을 정하는 일은 통화 중에 먼저 물어봐요."

SCR-A02 문구: 제목 "곧 전화할게요", 행 이름은 계획 카드와 같게 "전화할 곳"·"전화번호"·"부탁할 일", 번호 아래 출처 라벨(`PhoneSource.label`), 신뢰 줄 "통화 첫마디에 AI 비서라고 밝혀요 · 돈이 드는 일은 먼저 물어요"(04 §17.8 SCR-H04 행), 버튼 [지금 걸기](채움)·[수정](선)·[취소](글자). 의미 라벨: 버튼 셋은 글자 그대로, 남은 초 숫자는 의미 트리에서 빼고 상태 문장 하나로 읽는다.

## B. 변경 파일 (`559af37` 기준으로 확인)

### B.1 `kolbi_core`

| 파일 | 변경 | 이유 |
|------|------|------|
| `packages/kolbi_core/lib/src/autopilot/autopilot.dart` | 새 파일 | `CallStartMode`, `AutoDialOrigin`, `AutoDialStart`, `autoDialReady`, `autoPickFor`, `newCallRequestFor`, 카운트다운 길이 상수(5초) (REQ-001, 004, 007, 008) |
| `packages/kolbi_core/lib/src/models/call_models.dart` | 수정(더하기) | `ServerInfo.provider`(선택 인자, 없으면 `null`, `:351-361`) — 연습 서버 판단(§A.2) |
| `packages/kolbi_core/lib/src/models/place_models.dart` | 수정(더하기) | `PlaceKeywordFrom`, `PlaceSearchStart.keywordFrom`(선택 인자, 기본 `sentence`, `:97-114`) |
| `packages/kolbi_core/lib/src/places/place_intent.dart` | 수정 | `placeSearchStartFor`가 검색어 출처를 기록(`:230-240`) |
| `packages/kolbi_core/lib/kolbi_core.dart` | 수정 | 새 공개 이름(`:58`, `:70` 옆과 새 `export` 한 줄) |
| `packages/kolbi_core/test/autopilot_test.dart` | 새 파일 | §A.2 표 15줄, §A.3 표 28줄(0.1.5에 32줄)과 지역 낱말 판정, `keywordFrom` 세 갈래, `ServerInfo.provider` 읽기, `newCallRequestFor` 값 |

### B.2 앱

| 파일 | 변경 | 이유 |
|------|------|------|
| `app/lib/features/calls/presentation/auto_dial_screen.dart` | 새 파일 | SCR-A02(REQ-008~014) |
| `app/lib/features/assistant/assistant_screen.dart` | 수정 | 접수 뒤 갈래(`:149-155`) |
| `app/lib/features/places/place_search_controller.dart` | 수정 | `PlaceResults.automatic`·`usedPosition`(`:22-29`), 첫 자동 검색 표시(`:73-91`, `:139-160`) |
| `app/lib/features/places/place_search_screen.dart` | 수정 | 첫 결과 자동 고르기(`_onState`, `:72-84`), 한 번만 |
| `app/lib/core/config/app_settings.dart` | 수정 | `callStartMode` 값(키 없음 → `auto`, 모르는 값 → `confirm`)·`setCallStartMode`·`save` 보존(`:11-44`, `:57-102`) |
| `app/lib/features/settings/settings_screen.dart` | 수정 | "전화 거는 방식" 칸(`:155` 앞) |
| `app/lib/shell/routes.dart` | 수정 | `RouteNames.assistantDial`(`:16-22` 옆) |
| `app/lib/shell/app_router.dart` | 수정 | `/assistant/dial` 자식 경로(`:128-155`) |
| `app/lib/shell/server_info.dart` | 새 파일 | `currentServerInfo`·`serverInfoWithin` — 비서·장소 기능이 통화 기능의 `serverInfoProvider`를 직접 가져오지 않게 하는 다리(§A.2, `architecture_test.dart:8`) |
| `app/lib/shell/navigation.dart` | 수정 | `openAssistantDial`·`editAutoDial`·`cancelAutoDial`(`:71-76` 옆) |
| `app/test/autopilot_test.dart` | 새 파일 | 두 방식, 연습 서버, 카운트다운, 수정·취소, 낭독기, 수명 주기, 첫 통화 안내, 실패, 알림 부탁, 접근성 |
| `app/test/assistant_test.dart` | 수정(한 줄 더하기) | 공통 사전 값 `profile`(`:40-44`)에 `'callStartMode': 'confirm'`(AC-016 표, OD-8) |

앱 12개(새 3, 수정 9).

합계: `kolbi_core` 6 + 앱 12 = 18개 파일. 서버·`kolbi_ui`·`pubspec.yaml`·플랫폼 설정은 바뀌지 않는다.

### B.3 손대지 않는 것

`server/**`(특히 `services/callService.ts`, `domain/placeQuery.ts`, `http/app.ts`), `packages/kolbi_ui/**`, `app/lib/features/calls/presentation/plan_card_screen.dart`, `app/lib/core/widgets/trust_notice.dart`, `app/lib/features/routines/**`, `app/lib/shell/request_intake.dart`·`place_search.dart`·`routine_feed.dart`(서버 정보 다리는 새 파일 `server_info.dart`에 둔다), `app/pubspec.yaml`, 기존 시험 파일과 시험 지원 파일 전부(`app/test/support/**` 포함. AC-016 표의 `app/test/assistant_test.dart` 한 줄만 예외), 다른 SPEC 디렉터리, `.moai/harness/*`·`.moai/state/*`, `server/.env`(읽지도 않음).

## C. 마일스톤 (우선순위 순, 하나씩 순서대로)

### M1 — 판단 함수와 예시 표 (Priority High)

`autopilot_test.dart`를 먼저 쓴다(RED): §A.2 15줄, §A.3 28줄(0.1.5에 32줄), 지역 낱말 판정 예(강남역·망원동·마포구·을지로·가로수길·강남·홍대·수원시는 지역, 파스타집·치과·스타벅스·망원·수리·베이커리·스시·냉면·가구·운동·비스트로는 아님), `ServerInfo.fromJson`의 `provider`(있음·없음), `placeSearchStartFor`의 `keywordFrom` 세 갈래(서버 검색어·대상 이름·문장), `newCallRequestFor` 값(조건 붙임, 맥락 없음 → 빈 글자, `autoStart` 참). 그다음 `autopilot.dart`, `call_models.dart`(`ServerInfo.provider`), `place_models.dart`, `place_intent.dart`, 내보내기. AC-004·AC-005·AC-007의 함수 부분, AC-008 (4)의 함수 부분.

### M2 — 방식 값과 설정 칸 (Priority High)

첫 작업: `assistant_test.dart`의 `profile`에 한 줄을 더하고(AC-016 표), 비서 분기(M3)를 넣기 전과 넣은 직후에 앱 전체 시험을 돌려 표 밖의 기존 시험이 수정 없이 통과하는지 확인하고 `progress.md`에 기록한다. 표 밖에서 깨지면 고치기 전에 소유자 확인을 받아 AC-016 표에 더한다. 그다음 `autopilot_test.dart`의 방식 블록(RED) → `app_settings.dart`, `settings_screen.dart`. AC-001·AC-002.

### M3 — 카운트다운 화면과 이동 (Priority High)

`autopilot_test.dart`의 부탁 해석 경로 블록(RED): 연습 서버의 휴리스틱 해석(정해짐·안 정해짐), 실제 서버의 휴리스틱 해석, 서버 정보 실패·붙잡힘(휴리스틱만 기다림), 시스템 뒤로 가기(세는 중·`starting` 중), 4초까지 만들기 없음, 5초에 한 번, [지금 걸기], [수정] → 계획 카드, [취소] → 비서와 입력칸, 실패 → 계획 카드, 첫 통화 안내, 수명 주기, 낭독기, 움직임 줄이기, 알림 부탁 분기. 그다음 `auto_dial_screen.dart`, `routes.dart`, `app_router.dart`, `navigation.dart`, `server_info.dart`, `assistant_screen.dart`. AC-003(부탁 해석 쪽), AC-004, AC-005, AC-008~AC-015.

### M4 — 장소 자동 고르기 (Priority High)

장소 경로 블록(RED): 지역 낱말 있는 서버 검색어의 첫 결과에서 카운트다운, 지역 낱말 없는 검색어·이름 출처(근처 아님)는 목록, 검색어 고침·동네·다시 시도 결과는 자동 없음, [수정] → 같은 목록·다시 자동 없음, [취소] → 비서, 근처 부탁의 위치 안내 [계속] 뒤 첫 검색, 검사에 진 결과는 목록. 그다음 `place_search_controller.dart`, `place_search_screen.dart`. AC-003(장소 쪽), AC-006, AC-007, AC-010 (2).

### M5 — 접근성·회귀·범위 (Priority Medium)

지침 네 개, 360×640·글자 2.0, 채운 버튼 수, 전체 회귀, 변경 범위 명령. AC-016.

## D. 위험 요소

| 위험 | 대응 |
|---|---|
| 사용자가 보기 전에 엉뚱한 곳에 걸림 | AI 해석일 때만, 검색어 출처·길이·관련성 검사(§A.3), 5초 카운트다운과 [취소], 낭독기에서는 자동 없음, 앱을 벗어나면 멈춤. 통화 중 돈·약정은 여전히 승인(D-7) |
| 서버의 `placeQuery`가 AI 낱말이 아니라 서버 문장 규칙일 수 있음(응답으로 구별 못 함) | 규칙 3(낱말 4개 이하, 30자 미만), 규칙 4(지역·위치), 규칙 7(관련성)으로 줄임. 그래도 짧고 그럴듯한 오검색어는 남는 위험이며, 서버 응답에 출처를 더하는 개정(`app.test.ts:698-699` 수정 필요)으로 줄일 수 있다 |
| 관련성 검사가 맞는 곳을 놓침(예: "망원동 파스타집" → 이름 "라 칸티나", 분류 "이탈리안") | 놓치면 목록이 보일 뿐 잘못 걸지 않는다(안전한 쪽). 화면 검토 뒤 규칙을 넓힐 수 있다 |
| 좌표 없는 검색에서 다른 도시의 곳이 첫 후보가 됨 | 근처 검색이 아니면 지역 낱말과 업종 낱말이 함께 있는 서버 검색어만, 이름 출처는 근처 검색만(§A.3 규칙 4). `시`·`군`·`읍`·`면`·`리`는 목록으로만, `역`·`동`·`구`·`로`·`길`은 업종 예외 목록과 함께 판정. 남는 오판(예외 목록에 없는 업종 낱말이 끝말로 지역으로 읽힘)은 서버 검색어·관련성·SCR-A02의 주소 표시로 줄임(§A.3 "틀리는 두 방향") |
| 근처 검색에서 목록에 없는 동네 이름이 관련성을 채움("망원 치과" → "망원약국") | 근처 검색의 관련성은 분류로만(규칙 7 (a), 표 27줄). 대신 분류에 업종 낱말이 없는 맞는 곳(표 28줄)은 목록이 보임 |
| 세는 중 뒤로 가기로 화면이 사라진 뒤 타이머가 남아 전화가 걸림 | `dispose`에서 타이머 해제와 깃발(§A.4), AC-009 (5) |
| 같은 카운트다운에서 두 번 걸림 | `starting` 깃발로 한 번만(AC-009 (3)) |
| 카운트다운 시험이 `pumpAndSettle`로 끝까지 흘러감 | 새 시험은 `pump(Duration)`만 쓴다. 기존 시험은 "직접 확인"이라 SCR-A02를 만나지 않는다 |
| 기존 시험이 새 기본값("자동 진행") 때문에 깨짐 | 읽어서 확인한 결과 닿는 것은 `assistant_test.dart`의 셋뿐이라 사전 값 한 줄로 막음(AC-016 표). M2·M3에서 전체 시험으로 다시 확인 |
| 칸 없는 옛 서버를 연습 서버로 잘못 봄(`realCalls` 기본 거짓) | 연습 서버는 `provider == "simulated"`까지 있어야 함(§A.2). 서버 정보를 모르면 연습 서버 아님 |
| 연습 서버의 휴리스틱 해석이 엉뚱한 이름을 줌 | 이름은 서버가 문장·지난 통화에서만 주고(`callService.ts:283-286`), 번호도 문장·지난 통화에서만 오며, 실제로 걸리지 않는 연습 통화다. 장소 자동 고르기는 연습 서버에서 끔 |
| 설정 화면에 칸이 늘어 기존 설정 화면 시험(접근성·글자 크기)이 영향받음 | M2 첫 작업에서 확인. 깨지면 고치기 전 소유자 확인(D-2) |
| 기존 사용자가 업데이트 뒤 예고 없이 카운트다운을 봄(OD-8) | 화면이 "{곳}에 5초 뒤 전화할게요"와 [취소]·[수정]을 보이고, 설정에서 "직접 확인"을 고를 수 있음 |
| 연습 서버에서 장소 부탁은 새 흐름이 안 보임 | OD-4 결정대로. 대상·번호가 있는 부탁으로는 볼 수 있음 |
| 화면 낭독기 판단(`accessibleNavigation`)이 플랫폼마다 늦게 바뀜 | 화면이 열릴 때와 바뀔 때 모두 읽어, 세는 중 켜지면 `ready`로 바꿈 |
| 첫 통화 안내 시트와 카운트다운이 겹침 | 안내를 확인한 뒤에 세기 시작(REQ-013) |

## E. 하네스·복잡도 지표

| 지표 | 값 |
|---|---|
| Tier | M — 서버 변경 없음, `kolbi_core` 순수 함수 셋과 값 타입, 앱 새 화면 하나·경로 하나·설정 칸 하나와 두 화면 분기, 서버 정보 shell 다리, 18개 파일, 600~900줄 예상(시험 포함). 파일 수가 M 안내(5~15개)를 셋 넘지만 그 셋은 한 줄 더하기(`ServerInfo.provider`, 기존 시험의 사전 값)와 얇은 shell 다리(`server_info.dart`, 함수 둘)이고 줄 수·REQ·AC는 M 범위라 M을 유지한다. 감사가 L을 요구하면 판단 규칙을 design.md로 옮긴다 |
| REQ / AC | 16 / 16 (Tier M 상한 16 / 16) |
| 산출물 | spec.md, plan.md, acceptance.md, progress.md |
| 권장 하네스 | standard(발신 시점이 바뀌는 안전 경계라 thorough도 고려) |
| 방법론 | TDD(순수 함수·화면 상태는 시험 먼저) |
| 모드 | serial(앱과 `kolbi_core` 두 영역, 마일스톤 5개, 파일 18개. 화면이 판단 함수에 기대는 순차 작업) |

## F. 자체 검증

run 완료 보고는 다음을 원문 출력과 함께 담는다: AC별 PASS/FAIL 표와 명령, `cd packages/kolbi_core && dart test`·`dart analyze`, `cd app && flutter --suppress-analytics test` 마지막 줄, `flutter --suppress-analytics analyze`, `git diff --stat <run_start_sha> -- server packages/kolbi_ui app/pubspec.yaml app/lib/features/calls/presentation/plan_card_screen.dart app/lib/core/widgets/trust_notice.dart app/lib/features/routines app/test/support`(빈 출력), `git diff --stat <run_start_sha> -- app/test packages/kolbi_core/test`(새 파일 둘과 `assistant_test.dart` 한 줄), `git diff <run_start_sha> -- app/test/assistant_test.dart`(더한 한 줄뿐), M2 첫 작업 기록, 서식을 적용한 파일 목록.

## G. sync-phase 문서 항목

- `docs/planning/03_SERVICE_FEATURE_PLAN.md` §2.3(`:58-68`, 특히 L2 행 `:66`과 P17 문장 `:60`): `spec.md` §6의 분류(자동 진행은 L1의 변형, L2가 아님)와 L2·OD-7과의 관계를 적고, L1 행을 "사용자가 고르는 두 방식(직접 확인 = 지금 L1, 자동 진행 = 5초 카운트다운 뒤 실행)"으로 고치고, 소유자 결정 2026-11-29와 SPEC-AUTOPILOT-001을 근거로 적음. L2와 §14 OD-7(`:1044`)은 그대로라는 한 줄. F-CALL-01(`:169`)·F-APPR-01(`:247`)·F-PLACE-02(`:156`)·SC-01(`:112`)·흐름 1의 3~5단계(`:530-534`)에 "자동 진행에서는" 주석. §2.4 C-1~C-8(`:70-84`)은 바뀌지 않는다는 한 줄.
- `docs/planning/03_SERVICE_FEATURE_PLAN.md` §2.3의 P17 문장(`:60`) 옆: "Phase 2에 L2가 더해지면 고르는 방식이 직접 확인·자동 진행·L2 셋이 되어 P17의 '두 개'를 넘으므로, 그때 단계 수를 다시 정해야 한다"는 한 줄.
- `docs/planning/03_SERVICE_FEATURE_PLAN.md` F-SET-01(`:330`)과 화면 트리의 SCR-M06 "맡기는 방식"(`:473`): 이 SPEC의 "전화 거는 방식"이 Phase 1에서 SCR-M01 설정에 먼저 들어갔고, Phase 2에 F-SET-01·SCR-M06이 생기면 그 화면으로 옮겨 L2 항목과 함께 둔다는 한 줄.
- `docs/planning/04_DESIGN_PLAN.md`: SCR-M06 행(`:907`)과 트리(`:332`)에 같은 관계, §17에 SCR-A02 "곧 전화할게요" 화면 명세(상태 표, 문구, 접근성), §7.4 SCR-H04(`:503-552`) 진입에 "자동 진행의 [수정]·멈춤"을 더함, §7.2 SCR-H02(`:432`) 진입에 자동 고르기, §7.15 SCR-M01 설정(`:875`)에 "전화 거는 방식" 칸.
- `docs/planning/06_DESIGN_DECISIONS.md` §2 결정 목록(`:32-49`): 새 DR(두 방식, 카운트다운 5초, 낭독기에서 자동 없음) 한 줄과 §4 화면 ID 표에 SCR-A02.
- `.moai/specs/EPIC-ASSISTANT-UX/overview.md`(`:121`, `:128`) "소유자 결정 3"에 바뀐 점 한 줄(2026-11-29).
- `.moai/specs/EPIC-KOLBI-APP/overview.md` §2 표의 AUTOPILOT 행(상태·Tier M·문서 목록·`depends_on`), §4.5 문단을 "전체 문서 있음"으로.
- `docs/product/11_ARCHITECTURE.md` §2.5 경로 표(`:210` 옆)에 `/assistant/dial`, 구현 문단에 두 방식과 `kolbi_core` 판단 함수.
- `docs/product/10_PRODUCT_PLAN.md` F-CALL-01·F-APPR-01 행(`:91`, `:132`) 비고, `docs/product/12_IMPLEMENTATION_PLAN.md` SPEC 표에 AUTOPILOT 행.
- `.moai/project/structure.md`·`codemaps/`: 앱 경로 `/assistant/dial`, `kolbi_core/lib/src/autopilot/`.
- `README.md`: 전화 거는 방식 한 단락(두 방식, 기본값, 승인은 그대로).
