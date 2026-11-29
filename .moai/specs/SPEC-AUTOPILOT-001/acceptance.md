# SPEC-AUTOPILOT-001 인수 기준 (0.1.3)

## 공통 검증 명령

공유 패키지와 앱:

```bash
(cd packages/kolbi_core && dart test && dart analyze)
(cd app && flutter --suppress-analytics test test/autopilot_test.dart)
(cd app && flutter --suppress-analytics test)
(cd app && flutter --suppress-analytics analyze)
```

변경 범위(저장소 루트):

```bash
git diff --stat <run_start_sha> -- server packages/kolbi_ui app/pubspec.yaml app/lib/features/calls/presentation/plan_card_screen.dart app/lib/core/widgets/trust_notice.dart app/lib/features/routines app/test/support
git diff --stat <run_start_sha> -- app/test packages/kolbi_core/test
```

첫 명령은 빈 출력이어야 하고, 둘째 명령은 새 파일 `app/test/autopilot_test.dart`·`packages/kolbi_core/test/autopilot_test.dart`와 `app/test/assistant_test.dart`(1줄 더함)만 보여야 하고, `git diff <run_start_sha> -- app/test/assistant_test.dart`는 AC-016 표의 한 줄만 더한 것이어야 한다.

기준선(`559af37`, 이 계획 작업에서 실행): 앱 `00:20 +179: All tests passed!`, `kolbi_core` `00:00 +46: All tests passed!`, 서버 `Test Files  23 passed (23)` / `Tests  469 passed (469)`. 서버는 바뀌지 않지만 run 시작과 끝에 한 번씩 `npm --prefix server test`로 같은 수를 확인한다(서버를 띄우지 않는 시험). run 시작 때 manager-develop이 `run_start_sha`와 위 결과를 `progress.md` §E.2 첫 부분에 기록한다.

공통 준비:

- 앱 위젯 시험은 기존 방식(`CountingCallsRepository`/`FakeCallsRepository`의 `intakeResult`·`createRequests`·`createError`·`hold`·`nextCreated`, `FakePlacesRepository`의 `kakaoFour`·`queries`·`searchCalls`, `FakeLocationReader`, `SharedPreferences.setMockInitialValues`, `ProviderScope` 재정의, 고정 시계)을 쓴다. 새 시험은 자기 도우미를 `app/test/autopilot_test.dart` 안에 두고 `app/test/support/**`를 고치지 않는다.
- 사전 값 `autoProfile` = `{requesterName: '김민수', trustNoticeAcknowledged: true, androidSpeechServiceNoticeAcknowledged: true, callStartMode: 'auto'}`, `confirmProfile`은 같은 값에 `callStartMode: 'confirm'`, `defaultProfile`은 `callStartMode` 없는 값.
- 서버 정보: 새 시험은 `CountingCallsRepository`를 `autopilot_test.dart` 안에서 이어받아 `serverInfo`를 바꾼다. `realServer` = `ServerInfo(provider: 'kat', realCalls: true, brain: 'openai')`, `practiceServer` = `ServerInfo(provider: 'simulated', realCalls: false, brain: 'heuristic')`, `unknownServer` = 기존 대역 그대로(`ServerInfo(realCalls: false, brain: 'heuristic')`, `provider` 없음, `app/test/support/fakes.dart:146`), `failingServer` = `serverInfo`가 예외. 따로 적지 않으면 `realServer`.
- 연습 서버의 정해진 해석 `practiceReady` = `IntakeResult.fromJson({draft: {targetName: '라 파스타', phoneNumber: '+8221234567', goal: '라 파스타 02-123-4567 금요일 7시 2명 예약', conditions: [], language: 'ko'}, missing: [], phoneSource: 'text', source: 'heuristic'})`.
- 정해진 해석 `ready` = `IntakeResult.fromJson({draft: {targetName: '라 파스타', phoneNumber: '+8221234567', goal: '금요일 7시 2명 예약', conditions: ['8시도 괜찮아요'], language: 'ko'}, missing: [], phoneSource: 'history', source: 'llm'})`.
- 번호 없는 AI 해석 `needsPlace` = `IntakeResult(draft: PlanDraft(goal: '금요일 7시 2명 예약', source: IntakeSource.llm), missing: ['phoneNumber'], placeQuery: '강남역 파스타집')`. 이때 `kakaoFour`의 첫 걸 수 있는 곳은 "라 파스타"(분류 "양식", 번호 `+8221110000`)다.
- 시간은 `tester.pump(Duration)`으로만 흘린다. 카운트다운 블록에서는 `pumpAndSettle`을 쓰지 않는다.

규칙: 사진 비교 시험을 쓰지 않는다. 시험 먼저(RED) → 구현(GREEN). 서식은 이 SPEC이 만들거나 고친 파일에만. 실제 발신·실제 외부 API를 쓰지 않는다(에픽 D-6).

## AC-001 — 방식 값과 기본값 (REQ-001)

- **Given** 사전 값이 (1) `{requesterName: '김민수', androidSpeechServiceNoticeAcknowledged: true}`(새 사용자) (2) (1)에 `trustNoticeAcknowledged: true`(업데이트한 기존 사용자) (3) (2)에 `callStartMode: 'confirm'` (4) (2)에 `callStartMode: 'xyz'`
- **When** 앱을 띄우고 `ready`가 오는 부탁을 보낸다
- **Then** (1)·(2)는 SCR-A02가 열리고(자동 진행. (1)은 첫 통화 안내가 먼저 뜬다, REQ-013), (3)·(4)는 계획 카드가 열린다(직접 확인). (1)·(2)에서 부탁 뒤에도 `SharedPreferences`에 `callStartMode` 키가 생기지 않는다(기본값은 저장하지 않음). `createRequests`의 JSON과 `intakeCalls`에 `callStartMode`라는 키나 값이 없다
- 시험: `autopilot_test.dart` — "everyone starts in auto mode until they choose"

## AC-002 — 설정의 "전화 거는 방식" 칸 (REQ-002)

- **Given** `confirmProfile`로 띄운 설정 화면(그리고 `defaultProfile`로 띄운 설정 화면)
- **When** 칸을 보고(`defaultProfile`에서는 "자동 진행"이 선택돼 보이는지 본다) "자동 진행"을 누른 뒤 [저장]을 누르지 않고 뒤로 가서 `ready`가 오는 부탁을 보낸다. 이어서 설정에서 이름을 바꾸고 [저장]을 누른다
- **Then** 칸 제목 "전화 거는 방식", 두 항목 "자동 진행"·"직접 확인"과 각 설명, "어느 방식이든 돈이 들거나 약속을 정하는 일은 통화 중에 먼저 물어봐요."가 보이고, 두 항목은 단일 선택 그룹(하나만 `isSelected`, 둘 다 `isInMutuallyExclusiveGroup`)이다. 누른 즉시 저장 값이 `'auto'`이고, 부탁은 SCR-A02를 연다. 이름을 [저장]한 뒤에도 저장 값은 `'auto'`다
- 시험: `autopilot_test.dart` — "settings switch between the two modes at once"

## AC-003 — 직접 확인은 지금 흐름 그대로 (REQ-003)

- **Given** `confirmProfile`
- **When** (1) `ready`가 오는 부탁을 보내고 [이대로 시작]을 누른다 (2) `needsPlace`가 오는 부탁을 보내고 10초를 흘린다 (3) (2)에서 "라 파스타"의 [여기로 전화]를 누른다
- **Then** (1) 계획 카드(`/assistant/plan`)가 열리고, 누르기 전까지 `createRequests`가 비어 있으며, 누른 뒤 `autoStart: true` 요청이 하나다 (2) 장소 목록(`/assistant/places`)이 그대로 있고 SCR-A02가 없으며 `createRequests`가 비어 있다 (3) 계획 카드가 열린다. 세 경우 모두 `AutoDialScreen`이 한 번도 나타나지 않는다
- 시험: `autopilot_test.dart` — "confirm mode keeps the plan card and the place list"

## AC-004 — 정해진 해석은 카운트다운으로 (REQ-004)

- **Given** `autoProfile`
- **When** (1) `realServer`에서 `ready`가 오는 부탁 "라 파스타 금요일 7시 2명 예약해 줘"를 보낸다 (2) `practiceServer`에서 `practiceReady`가 오는 부탁을 보낸다 (3) `practiceServer`에서 `ready`(AI 해석)가 오는 부탁을 보낸다 (4) `serverInfo` 응답을 붙잡아 둔 채 `ready`가 오는 부탁을 보낸다 (5) `serverInfo` 응답을 붙잡아 둔 채 `practiceServer` 대역에서 `practiceReady`가 오는 부탁을 보낸다
- **Then** (1)~(3)은 현재 경로가 `/assistant/dial`이고 `AutoDialScreen`이 보이며 `PlanCardScreen`은 없다. 열린 순간 `createRequests`가 비어 있다. (4)는 서버 정보를 기다리지 않고 바로(다음 프레임) SCR-A02가 열린다(AI 해석은 서버 정보를 보지 않음). (5)는 2초 동안 SCR-A02도 계획 카드도 열리지 않고, 2초가 지나면 서버를 모르는 것으로 보아 계획 카드가 열린다. `kolbi_core` 시험에서 `plan.md` §A.2 표 15줄이 모두 기대값이고, `ServerInfo.fromJson`이 `provider`를 읽으며 없으면 `null`이다
- 시험: `autopilot_test.dart` — "a settled request counts down instead of opening the plan card"; `packages/kolbi_core/test/autopilot_test.dart` — "autoDialReady follows the example table", "ServerInfo reads the provider"

## AC-005 — 정해지지 않은 해석은 지금 화면 (REQ-005)

- **Given** `autoProfile`
- **When** 접수 결과가 (1) `realServer`에서 `practiceReady`(휴리스틱) (2) `unknownServer`에서 `practiceReady` (3) `failingServer`에서 `practiceReady` (4) `practiceServer`에서 옛 서버 404(빈 초안) (5) 이름 없음(`missing: [targetName]`) (6) 걸 수 없는 번호(`numberBlocked`, `missing: [phoneNumber]`) (7) 부탁 "예약" (8) `practiceServer`에서 `practiceReady`의 `phoneSource`를 뺀 것 (9) `needsPlace`인 부탁을 각각 보낸다
- **Then** (1)~(8)은 계획 카드(`/assistant/plan`)가 열리고 (9)는 장소 목록(`/assistant/places`)이 열린다. (1)~(8)에서는 10초를 흘려도 `createRequests`가 비어 있고 `AutoDialScreen`이 나타나지 않는다
- 시험: `autopilot_test.dart` — "unsettled requests open the same screens as before"

## AC-006 — 장소 자동 고르기 (REQ-006)

- **Given** `autoProfile`, `realServer`, `intakeResult = needsPlace`, 장소 대역은 `kakaoFour`
- **When** (1) 부탁을 보낸다 (2) (1)에서 [수정]으로 목록에 돌아와 10초를 흘린다 (3) 새로 띄워 목록에서 검색어를 "망원동 파스타"로 고쳐 [다시 찾기]를 누른다(검색어는 첫 검색 결과가 오기 전에, 대역의 `hold`로 첫 결과를 붙잡아 둔 채 고친다) (4) 근처 부탁(`placeQuery: '치과'`, 위치 아직 안 물음, 장소 대역은 첫 걸 수 있는 곳이 "미소치과"(분류 "치과")인 결과)에서 위치 안내 [계속]을 누르고 위치를 허용한다 (5) 근처 부탁에서 위치를 거부해 동네를 적고 [찾기]를 누른다 (6) `practiceServer`·`unknownServer`에서 (1)과 같은 부탁을 보내고 10초를 흘린다 (7) `placeQuery: '파스타집'`(근처 아님) (8) 대상 이름만 있는 `needsPlace`(`draft.targetName: '라 파스타'`, `placeQuery` 없음, 근처 아님)로 각각 부탁을 보내고 10초를 흘린다
- **Then** (1) 장소 목록 위에 `/assistant/dial`이 열리고 화면의 전화할 곳 "라 파스타", 번호 `02-111-0000`과 출처 라벨(`PhoneSource.search.label`), 주소 "서울 강남구 테헤란로 12"(대역 후보의 `address`, `app/test/support/fake_places_repository.dart:16`)가 보이며, 검색은 한 번(`queries == ['강남역 파스타집']`)이다 (2) 같은 네 후보가 보이고 SCR-A02가 다시 열리지 않으며 `createRequests`가 비어 있다 (3) 고친 검색의 결과로는 SCR-A02가 열리지 않는다 (4) 허용 뒤의 첫 검색 결과로 SCR-A02가 열린다 (5) 동네 검색 결과로는 열리지 않는다 (6) 장소 목록만 보이고 SCR-A02가 열리지 않으며 `createRequests`가 비어 있다(OD-4) (7)·(8) 장소 목록만 보이고 SCR-A02가 열리지 않는다(지역 낱말 없음, 이름 출처는 근처 검색만). 어느 경우에도 장소 결과나 장소 ID가 `SharedPreferences`에 새로 생기지 않는다(시험 전후 키 목록 비교, `callStartMode` 말고는 같음)
- 시험: `autopilot_test.dart` — "the first search result is picked once, only from the automatic search"; (0.1.5, sync 감사 1차 S3) "a late server answer is waited for, at most 2 s and once"와 (감사 2차 R1) "touching the list during the wait keeps it, even after coming back" — 기다리는 동안 상세 시트나 계획 카드를 열었다 닫고 돌아와도 고르지 않는다. 첫 결과가 서버 정보보다 먼저 오면 2초까지 기다려 같은 결과로 고르고, 2초 안에 답이 없으면 목록을 두며 늦은 답으로 다시 고르지 않는다

## AC-007 — 자동 고르기 검사 (REQ-007)

- **Given** `kolbi_core`의 `autoPickFor`와 `placeSearchStartFor`
- **When** `plan.md` §A.3 표 32줄을 넣고, `placeSearchStartFor`에 서버 검색어 있음·대상 이름만 있음·둘 다 없음을 넣고, 지역 낱말 판정에 강남역·망원동·마포구·을지로·가로수길·강남·홍대·수원시(지역), 파스타집·치과·스타벅스·망원·수리·베이커리·스시·냉면·가구·문구·무역·운동·비스트로(지역 아님)를 넣는다. 0.1.5(sync 감사 1차 S2)에서 서울숲길·종로(지역)와 스시로·파스타로·고기로·마라탕길·치킨로·피자길(지역 아님)을 더한다. 감사 2차 R2에서 돈까스길·회전초밥로·샤브샤브로·짬뽕로·순대국길·삼겹살로(지역 아님)를 더한다
- **Then** 32줄이 모두 기대값이고(31줄 "돈까스길 돈까스"와 32줄 "회전초밥로 초밥"은 고르지 않음, 29줄 "스시로 초밥"은 지역 낱말이 없어 고르지 않고, 30줄 "을지로 파스타로"는 "파스타로"를 업종으로 보아 "파스타로 을지로점"을 고름, 17줄 "파스타집" 근처 아님, 18줄 "라 파스타" 이름 출처 근처 아님, 19줄 "강남역 치과" → "OO약국 강남역점", 22줄 "에어컨 수리", 23줄 "베이커리 카페", 24줄 "스시 오마카세", 27줄 근처 "망원 치과" → "망원약국"은 모두 고르지 않고, 25줄 "강남 가구"와 26줄 "수원시 냉면"은 고름), `keywordFrom`이 차례로 `served`·`name`·`sentence`이며, 지역 낱말 판정이 괄호대로다. 앱에서는 `autoProfile`과 (a) 근처 부탁에서 위치를 쓴 첫 결과가 표 6줄 모양(첫 걸 수 있는 곳 "바른의원", 분류 "의원")인 경우 (d) `placeQuery: '강남역 치과'`에 첫 걸 수 있는 곳이 "OO약국 강남역점"(분류 "약국")인 경우 (b) 출처가 `heuristic`인 `needsPlace` (c) 서버 검색어 없이 문장 규칙으로 정해진 검색어에서 장소 목록만 보이고(네 경우 모두), 10초를 흘려도 SCR-A02가 열리지 않으며 `createRequests`가 비어 있다
- 시험: `packages/kolbi_core/test/autopilot_test.dart` — "autoPickFor follows the example table", "placeSearchStartFor records where the keyword came from"; `autopilot_test.dart` — "guarded results keep the place list"

## AC-008 — 카운트다운과 시작 (REQ-008)

- **Given** `autoProfile`, `ready`, `nextCreated = task-9(planning)`
- **When** (1) 부탁을 보내 SCR-A02를 보고 4초를 흘린다 (2) 1초를 더 흘린다 (3) 새로 띄워 1초 뒤 [지금 걸기]를 누른다 (4) 같은 `ready`를 `confirmProfile`로 보내 계획 카드에서 아무것도 고치지 않고 [이대로 시작]을 누른 요청과 (2)의 요청을 비교한다 (5) 대역의 `hold`로 만들기 응답을 붙잡은 채 [지금 걸기]를 누른다
- **Then** (1) 제목 "곧 전화할게요", "라 파스타에 5초 뒤 전화할게요"(1초 뒤 "4초"), 행 "전화할 곳 라 파스타"·"전화번호 02-123-4567"·출처 "지난번 통화한 번호"·"부탁할 일"에 목표와 조건, 신뢰 줄 "통화 첫마디에 AI 비서라고 밝혀요 · 돈이 드는 일은 먼저 물어요", [지금 걸기]·[수정]·[취소]가 보이고 `createRequests`가 비어 있다 (2) 요청이 하나이고 업무 탭에서 `task-9` 상세가 열린다 (3) 1초에 요청이 하나이고 그 뒤 10초를 흘려도 하나다 (4) 두 요청의 `toJson()`이 같다(`autoStart: true`, 목표는 `"금요일 7시 2명 예약\n조건: 8시도 괜찮아요"`). `kolbi_core` 시험에서 `newCallRequestFor`가 맥락 없음을 빈 글자로 보낸다 (5) 세 버튼이 모두 비활성이고 진행 표시가 보인다
- 시험: `autopilot_test.dart` — "the countdown starts the same call as the plan card"; `packages/kolbi_core/test/autopilot_test.dart` — "newCallRequestFor matches an untouched plan card"

## AC-009 — 끝나기 전에는 만들지 않음, 취소 (REQ-009)

- **Given** `autoProfile`, `ready`
- **When** (1) 4.9초까지 100ms씩 흘리며 매번 본다 (2) 3초에 [취소]를 누르고 10초를 더 흘린다 (3) 4.9초에 [지금 걸기]를 누르고 1초를 더 흘린다 (4) 장소 자동 고르기에서 열린 SCR-A02에서 [취소]를 누른다 (5) 2초에 시스템 뒤로 가기(`tester.binding.handlePopRoute()`)를 하고 10초를 더 흘린다. 장소 자동 고르기에서 열린 SCR-A02에서도 같게 한다 (6) 대역의 `hold`로 만들기 응답을 붙잡은 채 [지금 걸기]를 누르고, 시스템 뒤로 가기를 한 뒤 응답을 풀고 2초를 흘린다
- **Then** (1) 매번 `createRequests`가 비어 있다 (2) 요청이 없고, 현재 경로가 `/assistant`이며 입력칸에 보낸 문장이 그대로 있다. 기록 탭에도 새 행이 없다 (3) 요청이 정확히 하나다 (4) 장소 목록을 지나 `/assistant`로 돌아가고 입력칸에 문장이 있으며 요청이 없다 (5) 요청이 없고, 부탁 해석에서 열린 경우 `/assistant`(입력칸에 문장), 장소에서 열린 경우 `/assistant/places`(같은 후보, 다시 자동 고르기 없음)다 (6) 요청이 정확히 하나이고 `tester.takeException()`이 `null`이며, 응답 뒤 업무 탭이나 계획 카드로 저절로 옮겨 가지 않는다
- 시험: `autopilot_test.dart` — "nothing is created before the countdown ends, and cancel creates nothing"; (0.1.5, sync 감사 1차 S4) "edit and cancel leave no countdown text behind" — [취소]·[수정]을 누른 바로 다음 프레임(나가는 중인 화면)에 상태 문장이 세는 문장이 아니라 멈춘 문장이고, 요청이 없다

## AC-010 — [수정] (REQ-010)

- **Given** `autoProfile`
- **When** (1) `ready`의 SCR-A02에서 2초에 [수정]을 누르고 10초를 흘린 뒤 뒤로 간다 (2) 장소 자동 고르기의 SCR-A02에서 [수정]을 누르고 10초를 흘린 뒤 "라 파스타"의 [여기로 전화]를 누른다
- **Then** (1) 계획 카드(`/assistant/plan`)에 같은 대상·번호·목표·조건이 보이고 요청이 없으며, 뒤로 가면 `/assistant`다(SCR-A02로 돌아가지 않음) (2) `/assistant/places`에 같은 네 후보가 보이고 SCR-A02가 다시 열리지 않으며 요청이 없다. [여기로 전화]를 누르면 계획 카드가 열린다(카운트다운 아님)
- 시험: `autopilot_test.dart` — "edit goes back to the plan card or the place list"

## AC-011 — 화면 낭독기와 움직임 줄이기 (REQ-011)

- **Given** `autoProfile`, `ready`
- **When** (1) `accessibilityFeaturesTestValue = FakeAccessibilityFeatures(accessibleNavigation: true)`로 부탁을 보내고 10초를 흘린 뒤 [지금 걸기]를 누른다 (2) `disableAnimations: true`로 부탁을 보내고 5초를 흘린다 (3) 기본 설정으로 부탁을 보내며 알림을 붙잡는다(비서 시험 "orb state is shown in words and announced"와 같은 방식)
- **Then** (1) "라 파스타에 전화할 준비가 됐어요"가 보이고 남은 초가 없으며, 10초 동안 요청이 없고, 누른 뒤 하나다 (2) 원형 진행 표시가 움직이지 않고(SCR-A02 안에 값 없는 `CircularProgressIndicator`·움직이는 `AnimatedBuilder` 없음) 5초에 요청이 하나다 (3) 화면이 열릴 때 상태 문장 알림이 한 번(`Assertiveness.polite`)이고, 4초 동안 더 오지 않는다. 남은 초 숫자는 의미 트리에서 따로 읽히지 않는다
- 시험: `autopilot_test.dart` — "screen readers wait for a tap; reduced motion still counts"

## AC-012 — 앱을 벗어나면 멈춤 (REQ-012)

- **Given** `autoProfile`, `ready`
- **When** 각각 2초에 수명 주기를 (1) `paused` (2) `inactive` (3) `hidden`으로 바꾸고 10초를 흘린 뒤 `resumed`로 돌려 10초를 더 흘리고, 마지막에 [지금 걸기]를 누른다
- **Then** 세 경우 모두 바꾼 뒤 "잠시 멈췄어요. 걸려면 [지금 걸기]를 눌러 주세요."가 보이고, `resumed` 뒤에도 요청이 없으며, 누른 뒤 요청이 하나다
- 시험: `autopilot_test.dart` — "leaving the app stops the countdown for good"

## AC-013 — 이 기기의 첫 통화 (REQ-013)

- **Given** `autoProfile`에서 `trustNoticeAcknowledged`를 뺀 사전 값(`callStartMode: 'auto'`는 그대로), `ready`
- **When** (1) 부탁을 보내 안내가 뜬 채로 10초를 흘리고 [확인했어요]를 누른 뒤 5초를 흘린다 (2) 새로 띄워 안내를 닫고 10초를 흘린 뒤, [지금 걸기]를 누르고 다시 뜬 안내를 닫고, 한 번 더 [지금 걸기]를 눌러 [확인했어요]를 누른다(sync 감사 1차 M1, 0.1.5)
- **Then** (1) 안내가 떠 있는 동안 남은 초가 없고 요청이 없으며, 확인 뒤 5초에 요청이 하나다 (2) 멈춘 상태 문장이 보이고 요청이 없다. [지금 걸기]를 누르면 안내가 다시 뜨고 요청이 없으며, 닫으면 SCR-A02에 남고 요청이 없다. [확인했어요] 뒤에 요청이 정확히 하나이고 `trustNoticeAcknowledged`가 참이다
- 시험: `autopilot_test.dart` — "the first call waits for the trust notice"

## AC-014 — 만들기 실패 (REQ-014)

- **Given** `autoProfile`, `ready`
- **When** `createError`를 (1) `ApiException('blocked_number', '긴급·특수번호에는 걸 수 없어요.', statusCode: 400)` (2) `ApiException('shutting_down', '서버가 종료 중입니다. 잠시 후 다시 시도해 주세요.', statusCode: 503)` (3) 네트워크 오류(`Exception('connection refused')`)로 두고 5초를 흘린 뒤 10초를 더 흘린다
- **Then** 세 경우 모두 오류 문장(`describeError` 결과) 스낵바가 보이고, 현재 경로가 `/assistant/plan`이며 같은 초안이 보이고, 요청은 정확히 하나다
- 시험: `autopilot_test.dart` — "a failed start falls back to the plan card"

## AC-015 — 바꾸지 않는 것 (REQ-015)

- **Given** `autoProfile`
- **When** (1) "매일 밤 9시에 ○○앱 출석 알려 줘"를 보낸다 (2) 이름이 없는 사전 값으로 `ready`가 오는 부탁을 보낸다 (3) 공통 검증의 첫 `git diff --stat`을 실행한다
- **Then** (1) 반복 설정 시트가 열리고 `intakeCalls`가 비어 있으며 SCR-A02가 없다 (2) 설정이 열리고 `intakeCalls`가 비어 있다 (3) 빈 출력이다(`server/` 전체, `kolbi_ui`, 계획 카드, 첫 통화 안내, 반복 기능, 시험 지원 파일). 서버 시험 수는 기준선과 같다(`Tests  469 passed (469)`). 승인 시험(`app/test/approval_card_test.dart`, `approval_flow_test.dart`, 서버 `callService.test.ts`의 승인 블록)은 수정 없이 통과한다
- 시험: `autopilot_test.dart` — "reminders and the name step come first; the server is untouched"; 확인: 위 명령 원문을 `progress.md`에 기록

## AC-016 — 접근성과 기존 시험 (REQ-016)

- **Given** SCR-A02(세는 중·준비·멈춤), 설정 화면의 "전화 거는 방식" 칸
- **When** 네 지침을 검사하고 360×640·`TextScaler.linear(2.0)`으로 띄운 뒤, 전체 회귀와 변경 범위 명령을 실행한다
- **Then** 지침 검사가 모두 통과하고 넘침 오류가 없으며, SCR-A02의 `FilledButton`은 [지금 걸기] 하나이고 큰 글자에서 세 버튼을 `ensureVisible` 뒤 누를 수 있다. 앱·`kolbi_core` 시험 수가 기준선보다 줄지 않고, 공통 검증의 첫 `git diff --stat`이 비어 있으며, 둘째 명령은 새 시험 파일 둘만 보인다. 기존 시험 가운데 바뀌는 곳은 아래 한 줄뿐이다:

  | 파일 | 블록 | 바뀌는 내용 |
  |---|---|---|
  | `app/test/assistant_test.dart` | 공통 사전 값 `profile`(`559af37`의 `:40-44`) | 더하기만: `'callStartMode': 'confirm',` 한 줄. 이유: 기본값이 모두 "자동 진행"(OD-8)이 되어, AI 해석 `draftFor`(`:103-114`, 이름·E.164 번호·`phoneSource: history`·`missing: []`)를 접수 대역에 넣는 세 시험 "dictation fills the request and opens the plan card"(`:205-247`, 대역 `:221`), "the assistant opened as the first route never pops into nothing"(제출 부분 `:660-676`, 대역 `:663`), "[말하기 끝] sends the words heard so far"(`:993-1015`, 대역 `:1003`)가 `autoDialReady`를 지나 SCR-A02로 간다. 세 시험이 확인하려는 것은 받아쓰기·첫 경로·[말하기 끝]이 계획 카드에 닿는 흐름이므로, 단언은 그대로 두고 방식만 "직접 확인"으로 고정한다. 이 파일의 다른 시험은 접수 대역 기본값(빈 초안)을 쓰거나 접수 전에 끝나 이 한 줄로 동작이 바뀌지 않는다. `profileBeforeNotice`(`:45-48`)를 쓰는 시험(`:885-936`, `:937-949`)은 접수 결과를 넣지 않아 그대로다 |

  계획 카드나 장소 목록이 나타난다고 단언하는 기존 시험과, 위 한 줄 말고는 바뀌지 않는 이유(이 계획 작업에서 `grep -n "PlanCardScreen\|PlaceSearchScreen\|plan-start\|이렇게 걸어 볼게요" app/test/*.dart`와 각 시험의 사전 값·접수 대역을 읽어 확인함):

  | 시험 | 단언 | 바뀌지 않는 이유 |
  |---|---|---|
  | `app/test/assistant_test.dart` "dictation fills the request and opens the plan card"(`:205-247`) | AI 해석 `draftFor`(`:103-114`)로 계획 카드 | 위 표의 한 줄로 "직접 확인" |
  | 같은 파일 "the assistant opened as the first route never pops into nothing"(`:631-677`, 제출 부분 `:660-676`) | 계획 카드와 [이대로 시작] | 같은 이유 |
  | 같은 파일 "[말하기 끝] sends the words heard so far"(`:993-1015`) | 계획 카드 | 같은 이유 |
  | 같은 파일 "an older server keeps the blank-plan fallback"(`:249-280`), "text mode carries the whole request box"(`:524-586`), "orb state is shown in words and announced"(`:679-744`) | 계획 카드 | 접수 대역 기본값이 빈 초안(`support/fakes.dart:118`) → 출처 heuristic·이름 없음이라 `autoDialReady` 거짓 |
  | `app/test/intake_flow_test.dart` "home sends one line to intake"(`:73-94`), "falls back to a blank plan card on older servers"(`:166-180`) | "이렇게 걸어 볼게요" | 빈 초안(heuristic) |
  | `app/test/places_test.dart` 전체(장소 목록·계획 카드·`plan-start`, `:161-217`, `:500-593` 등) | 장소 목록과 선택 뒤 계획 카드 | 사전 값 `profile`(`:35-39`)에 `callStartMode`가 없어 "자동 진행"이지만 닿지 않는다: 접수 대역 `missingNumber`(`:42-55`)와 `:187-195`의 초안은 출처 기본값 heuristic이고, 대역의 서버 정보(`support/fakes.dart:146`)에 `provider`가 없어 연습 서버가 아니므로 `autoDialReady` 거짓, 장소 자동 고르기는 실제 서버·AI 해석이 아니라 꺼짐. `:530-533`·`:701-704`의 저장 키 검사는 기본값을 저장하지 않으므로(REQ-001) 그대로 |
  | `app/test/plan_card_test.dart`, `app/test/shell_test.dart`(`:267-297`, `:326-338`), `app/test/accessibility_test.dart`(`:136-137`, `:252-265`, `:446-455`, `:626`), `app/test/trust_notice_test.dart`(`:108-140`), `app/test/follow_up_test.dart`(`:83-100`) | 계획 카드·[이대로 시작] | `/plan`으로 바로 열거나(비서 접수를 거치지 않음, SCR-A02는 비서 접수 뒤에만 열림) 빈 초안(heuristic) |
  | `app/test/routines_test.dart`의 비서 분기 블록 | 반복 설정 시트 | 알림 부탁 분기는 접수 전이고 바뀌지 않음(REQ-015) |
  | `packages/kolbi_core/test/places_test.dart` | `placeSearchStartFor` | 새 칸 `keywordFrom`은 선택 인자이고 기존 단언(검색어·근처)은 그대로 |

  설정 화면이 나오는 기존 시험은 새 칸 때문에 깨지지 않아야 한다. 설정 화면은 `ListView`라 화면 밖 자식을 만들지 않으므로(`app/lib/features/settings/settings_screen.dart:83`), 새 칸이 "AI 비서와 기록" 칸 앞에 들어가면 그 제목을 찾는 시험이 영향받을 수 있다: `app/test/shell_test.dart:215`, `:290`, `:450`, `app/test/trust_notice_test.dart:168`, `app/test/assistant_test.dart:601`, `:654`(대부분 800×2400이라 위험은 낮음). 그 밖에 `accessibility_test.dart`의 설정 화면 블록, `font_overflow_test.dart`. M2 첫 작업에서 이 목록을 실행으로 확인한다. 표 밖에서 깨지는 블록이 있으면 고치기 전에 소유자 확인을 받아 이 표에 더한다(에픽 D-2)
- 시험: `autopilot_test.dart` — "autopilot screens meet the accessibility guidelines"; 확인: 위 `git diff` 원문을 `progress.md`에 기록

## 엣지 케이스

- 카운트다운이 끝나 작업을 만들었지만 서버의 자동 시작이 막히면(`autoStartBlocked`, 예: 동시 통화 한도 `too_many_active_calls`, `server/src/services/callService.ts:333`, `:418-433`), 앱은 이미 업무 탭의 작업 상세에 있고 기존 표시(계획 카드 시험 "explains a blocked auto start on the detail screen", `app/test/plan_card_test.dart:268-289`)가 이유를 보인다. 이 SPEC은 그 표시를 바꾸지 않는다.

- 세는 중에 화면 낭독기가 켜지면 `ready`로 바뀌고 남은 시간은 버린다(AC-011과 같은 시험에 한 줄).
- 웹 주소로 `/assistant/dial`을 바로 열면(`extra` 없음) `/assistant`로 간다(계획 카드 경로와 같음).
- 장소 자동 고르기 뒤 [수정]으로 돌아온 목록에서 다른 곳을 고르면 계획 카드가 열린다(직접 확인 흐름).
- 첫 통화 안내를 확인한 순간 앱을 벗어나면 멈춤 상태다(REQ-012가 REQ-013보다 나중에 적용).
- 0초와 [지금 걸기]가 같은 프레임에 겹쳐도 요청은 하나다(AC-009 (3)).
- 설정에서 "직접 확인"으로 바꾼 뒤 이미 열린 SCR-A02는 그대로 센다(값은 다음 부탁부터, REQ-002).

## 잔여 위험

- 번호 출처가 지난 통화(`history`)인 경우는 실제로 받은 적 있는 상대의 번호이고(`server/src/services/callService.ts:285-292`) 서버가 번호 정책을 다시 검사하지만, 그 사이 가게 번호가 바뀌었을 수 있다. SCR-A02에 출처 라벨 "지난번 통화한 번호"가 보여 사용자가 알아볼 수 있다.
- 지역 낱말 판정은 끝말(`역`·`동`·`구`·`로`·`길`)과 업종 예외 목록, 지역 이름 목록에 기댄다. 목록에 없는 동네 이름("망원", "시청" 등)은 업종 낱말로 읽힌다. 근처가 아닌 검색에서는 지역 낱말이 모자라 고르지 않고, 근처 검색에서는 관련성을 분류로만 보므로 그 낱말이 관련성을 채우지 못한다. 남는 오판은 예외 목록에 없는 업종 낱말이 끝말 때문에 지역으로 읽히는 경우다. 다른 업종 낱말과 함께 있으면 좌표 없는 전국 검색에서 고를 수 있다. 이 경우는 서버 검색어일 때만이고, 남은 업종 낱말이 후보와 맞아야 하며, SCR-A02가 고른 곳의 주소를 보여 다른 도시면 사용자가 [취소]할 수 있다. 화면 검토에서 그런 낱말이 나오면 예외 목록에 더한다. (0.1.5 주석) sync 감사 1차가 찾은 "스시로"·"파스타로"·"고기로"·"마라탕길"은 이제 지역이 아니다: `로`·`길`로 끝나도 앞부분이 음식·가게 낱말 목록(`_businessStems`)에 있으면 업종으로 본다. 감사 2차 R2에서 맞춤법 변형(돈까스)과 흔한 음식 낱말을 더했다. 닫힌 목록이므로 목록 밖 음식·가게 낱말(예: "마카롱길", "쭈꾸미로")은 여전히 같은 범위의 잔여 위험이다. 또 근처 검색에서 분류에 업종 낱말이 없는 맞는 곳(예: "파스타집" → 분류 "양식")은 고르지 않고 목록을 보인다(안전한 쪽).

- 서버의 `placeQuery`가 AI 낱말인지 서버 문장 규칙인지 앱이 알 수 없다. AI 해석인데 AI가 검색어를 주지 않은 드문 경우, 짧고 그럴듯한 문장 규칙 검색어가 관련성 검사를 지나 자동으로 골라질 수 있다. 카운트다운과 [취소]가 마지막 안전망이다. 서버 응답에 출처를 더하는 개정으로 줄일 수 있다(기존 시험 `server/src/http/app.test.ts:698-699` 수정 필요).
- 관련성 검사는 글자 포함 비교라 가게 이름에 검색어가 없는 맞는 곳을 놓친다(목록이 보일 뿐 안전). 반대로 이름에 낱말이 우연히 들어간 다른 업종을 고를 수 있다.
- 5초 안에 사용자가 이름을 잘못 읽고 지나칠 수 있다. 통화 첫마디의 AI 고지와 통화 중 승인(D-7)은 그대로이며, 걸린 뒤에는 작업 상세에서 끊을 수 있다.
- 화면 낭독기 사용 여부는 OS가 알려 주는 값(`accessibleNavigation`)에 기댄다. 일부 보조 기기(스위치 제어 등)는 이 값을 켜지 않을 수 있다. 그런 사용자는 "직접 확인"을 고를 수 있다.
- 기존 사용자도 업데이트 뒤 예고 없이 자동 진행을 만난다(OD-8). SCR-A02 문장과 [취소]·[수정]이 안내 역할을 하며, 설정에서 "직접 확인"을 고를 수 있다.
- 연습 서버에서는 장소 부탁의 새 흐름(자동 고르기)을 볼 수 없다(OD-4). 대상·번호가 있는 부탁의 카운트다운은 볼 수 있다.
- 연습 서버 판단은 `/v1/config`의 `provider`·`realCalls`를 믿는다. 서버 설정이 잘못되어 실제로 거는 서버가 `simulated`라고 답하면 휴리스틱 해석도 자동으로 걸린다. 지금 서버 조립은 실제 통화 제공자가 있으면 `provider`가 `kat`이다(`server/src/container.ts:79-88`, `config.ts:81`).
- 실기기에서 수명 주기 전환(전화 수신, 알림 센터 내림)이 `inactive`/`paused` 가운데 무엇으로 오는지는 위젯 시험으로 볼 수 없다. 둘 다 멈추므로 결과는 같다.

- (sync 주석 2026-11-29) 위 잔여 위험은 run 뒤에도 그대로다: 기존 사용자가 업데이트 뒤 예고 없이 자동 진행을 만남(OD-8), 연습 서버에서는 장소 자동 고르기를 볼 수 없음(OD-4), 지난 통화에서 온 번호는 그 사이 바뀌었을 수 있음, 지역 낱말 오판은 위에 적은 범위 안에 머묾. 통화 첫마디 AI 고지와 통화 중 승인(D-7)의 법률 검토 표시(03 F-CALL-02 "법률 검토 필요")도 바뀌지 않았다.
- (sync 주석 2026-11-29) 소유자 웹 검토(연습 서버): "라 파스타 02-123-4567 금요일 7시 2명 예약해 줘"는 휴리스틱 해석이 대상 이름을 뽑지 못해 `missing`이 남아 계획 카드가 열렸다. REQ-005대로의 안전한 대체 동작이다. 다만 run 보고서가 시연용으로 든 이 문장은 연습 서버에서 자동 진행 조건(규칙 2 이름 있음)을 채우지 못한다. 연습 서버로 카운트다운을 보려면 휴리스틱이 대상 이름을 뽑는 문장이 필요하다.

## 완료 정의 (Definition of Done)

- [ ] AC-001 ~ AC-016 모두 PASS, 명령 원문과 출력이 `progress.md` §E.2에 있음
- [ ] RED 원문이 `.moai/state/verify/SPEC-AUTOPILOT-001/red/`에 있음(M1~M4)
- [ ] M2 첫 작업 기록(`assistant_test.dart` 한 줄을 더한 상태에서, 비서 분기를 넣기 전과 뒤에 표 밖의 기존 앱 시험 전체가 수정 없이 통과)
- [ ] 공통 검증의 첫 `git diff --stat`이 비어 있고, 둘째는 새 시험 파일 둘과 `assistant_test.dart` 한 줄뿐
- [ ] `server/.env`를 읽지 않음, 개발 서버를 띄우거나 멈추지 않음
- [ ] 소유자 화면 확인 1건(연습 서버 웹 화면으로 가능): 기본값 그대로 "라 파스타 02-123-4567 금요일 7시 2명 예약" 같은 부탁에서 5초 뒤 작업이 열리고, [취소]하면 기록에 아무것도 없으며, 번호 없는 장소 부탁은 장소 목록이 그대로 보임. 설정에서 "직접 확인"을 고르면 계획 카드가 다시 보임. 실제 전화 서버의 장소 자동 고르기는 소유자가 가능한 때에 확인
- [ ] 서식은 변경 파일에만 적용
- [ ] sync-phase 문서 항목(`plan.md` §G)이 manager-docs에 넘겨짐

sync 주석(2026-11-29, 본문 기준은 바꾸지 않음):

- AC-001~AC-016 16/16 PASS, 명령 원문과 출력은 `progress.md` §E.2 최종 확인. RED 원문은 `.moai/state/verify/SPEC-AUTOPILOT-001/red/`(M1~M4, M5 첫 실행 포함). 시험 하나("guarded results keep the place list")는 기능이 없던 RED에서도 통과했다(목록이 그대로 있다는 단언이라 회귀 방지 시험으로 둠).
- 기존 시험 변경은 `app/test/assistant_test.dart`의 `'callStartMode': 'confirm'` 한 줄뿐이고, AC-005 (9)의 새 시험은 장소 검색을 붙잡아 "접수 뒤 장소 목록"을 본다.
- 소유자 화면 확인: 웹 검토(2026-11-29)는 했으나 위 문장은 연습 서버에서 계획 카드로 갔다(잔여 위험 sync 주석). 카운트다운이 끝나 작업이 열리는 것, [취소] 뒤 기록이 비는 것, 실제 전화 서버의 장소 자동 고르기는 아직 소유자 확인으로 남는다.
- 소유자가 다음 SPEC으로 대화 중심 방향(가칭 SPEC-CHAT-001)을 정했다. SCR-A02는 그 SPEC에서 대화 메시지로 바뀌고, `autoDialReady`·`autoPickFor`·`newCallRequestFor`와 `callStartMode` 설정은 그대로 다시 쓴다.
