# SPEC-SRV-001 인수 기준

모든 기준은 가짜 제공자(`fetch` 바꿔치기)·가짜 저장소·시뮬레이터로 확인한다(에픽 D-6). "서버 계약 시험"은 `app.inject`·`CallService` 단위 시험, "위젯 시험"은 Flutter `testWidgets`이다. AC 번호는 REQ 번호와 같다.

## 모델 계층

**AC-001** (REQ-001)
- Given `AI_ROUTE_INTAKE=anthropic:m-a,openai:m-o`와 두 키(가짜 값)가 있는 설정,
- When 해석을 한 번 하고 가짜 `fetch`가 Anthropic 끝점에 올바른 JSON을 돌려주면,
- Then 요청은 Anthropic 끝점 하나뿐이고(`x-api-key` 머리, 키는 URL에 없음), 결과 `source`는 `llm`이다. `AI_ROUTE_*`가 없으면 모든 작업이 `openai:${OPENAI_MODEL}` 한 단계이고, `ANTHROPIC_API_KEY`가 없으면 `anthropic` 단계가 빠진다. 꼴이 틀린 `AI_ROUTE_PLAN`은 시작을 멈추고 오류 글에 키 이름만 있고 값은 없다. `package.json` 의존 목록은 바뀌지 않는다.

**AC-002** (REQ-002)
- Given 첫 제공자가 (a) 제한 시간 (b) 500 (c) JSON 아님 (d) 스키마 불일치를 내는 가짜 `fetch`,
- When 해석·계획·요약·개체·관련성을 각각 한 번 하면,
- Then 각 경우 두 번째 제공자로 넘어가 그 값이 쓰이고 중간 실패 로그는 `{op, provider, model, reason[, status][, taskId]}`만 있으며 `op`는 작업 이름(`intake`·`plan`·`summarize`·`entities`·`relevance`)이다. 두 제공자 모두 실패하면 해석·계획·요약은 `HeuristicBrain`과 같은 결과, 개체는 구간 없음, 관련성은 `unknown`이다. 해석 전체는 15초 예산을 넘지 않는다(가짜 시계). 모든 로그를 합친 글에 요청 문장·응답 글·키 값이 없다. 마지막 실패 로그는 지금 모양 그대로다. `openaiBrain.test.ts`는 `:287`의 해석 입력 JSON 기대값에 `now`·`timezone`을 더하는 것(REQ-007, 고정 시계) 밖에는 고치지 않고 통과한다(`:311`·`:522`의 `toEqual`과 로그 `op` 단언 `:106`·`:143`·`:174`·`:189`·`:247`·`:258`·`:344`·`:363`·`:497` 그대로).

**AC-003** (REQ-003)
- Given KAT 설정(가짜 값)과 `ANTHROPIC_API_KEY`만 있고 `OPENAI_API_KEY`가 없는 설정,
- When `loadConfig`를 부르고 시뮬레이터 설정으로 `/v1/config`를 부르면,
- Then 지금처럼 `CALL_PROVIDER=kat`은 거절되고, `AI_ROUTE_INTAKE=anthropic:m-a`인 시뮬레이터 설정에서 `brain`은 `"openai"`(AI 사용의 옛 값 이름), `intakeRoute`는 `["anthropic:m-a"]`이다. 키가 하나도 없으면 `brain: "heuristic"`, `intakeRoute: []`. 실시간 다리의 연결 주소·세션 모델은 `OPENAI_REALTIME_MODEL` 그대로다.

## 업무 만들기

**AC-004** (REQ-004)
- Given 시뮬레이터 서버와 `Idempotency-Key: k-1`,
- When 같은 본문으로 `POST /v1/tasks`를 두 번 보내면,
- Then 처음은 201, 두 번째는 200 + `Idempotent-Replayed: true` + 같은 `id`이고 업무는 하나, 계획·발신도 한 번이다. 같은 키 두 요청을 `Promise.all`로 동시에 보내도 업무는 하나이고 응답은 201 하나와 200 하나다. 같은 키에 다른 본문(번호만 다름 포함)이면 422 `idempotency_key_reused`이고 업무는 늘지 않는다. `language`를 뺀 본문과 `"ko"`를 넣은 본문은 같은 지문이다(zod 기본값 뒤 계산). 키 `""`·129자·제어 문자는 400 `invalid_idempotency_key`, 키가 맞고 본문이 틀리면 400 본문 오류. `JsonFileTaskStore`로 저장·다시 열기 뒤에도 재생된다. 자동 시작 업무는 `store.flush()`가 끝나기 전에 `provider.start`가 불리지 않는다(가짜 저장소가 `flush`를 붙잡아 둠). 저장이 끝나기 전에 서버가 죽은 경우(붙잡힌 `flush`를 버리고 디스크 내용으로 새 서비스를 엶) 발신은 0번이고, 같은 키로 다시 보내면 업무 하나·발신 한 번이다. `flush`가 실패하면 발신 0번, `autoStartBlocked.code`는 `store_unavailable`이다. 가짜 시계로 24시간 1초 뒤에는 같은 키로 새 업무가 생긴다. 키 없는 요청은 지금과 같다. 응답과 스트림의 업무에 키·지문 필드가 없다: design §2.2의 출구 여덟(`GET /v1/tasks`·`/:id`, `POST /v1/tasks` 201·재생 200, `approve-plan`·`cancel`·승인 결정 응답, WebSocket `snapshot`·`task.updated`)마다 `idempotencyKey`·`requestFingerprint` 키가 없다. 종료 중이면 키와 상관없이 503이다. KAT 시작 요청의 `Idempotency-Key`는 지금처럼 `task.id`다.

**AC-005** (REQ-005) — 위젯 시험과 `kolbi_core` 단위 시험
- Given 가짜 서버 정보 `features: ['idempotency']`와 첫 `create`만 `ApiException('network')`를 던지는 가짜 저장소(`fakes.dart`의 차례별 오류 목록),
- When 확인 카드에서 [이대로 시작]을 누르면,
- Then `createRequests`는 2개이고 두 요청은 같은 객체(`identical`)이며 `idempotencyKey`는 UUID v4다. 결과는 성공(진행 상태 카드, "걸렸을 수도" 줄 없음)이다. 두 번 모두 실패하면 "전화가 걸렸을 수도 있어요. 업무 탭에서 먼저 확인해 주세요"와 목록 읽기 한 번이다. 다시 누르면 새 키다. 422 `idempotency_key_reused`면 요청 1개와 "같은 시작 요청이 이미 처리됐어요. 업무 탭에서 확인해 주세요" 줄이다. 계획 카드 시작도 같은 두 요청·같은 객체이고, 두 번 모두 실패하면 지금 스낵바(`plan_card_test.dart:249-256`)다. `features`가 없으면 요청 1개, 키 없음(기존 시험 `chat_test.dart:1053-1075`·`chat_countdown_test.dart:904-925`·`plan_card_test.dart:249-256` 그대로 통과). `.create(` 출입구 시험(`chat_test.dart:806-816`)이 그대로 통과한다. `kolbi_core` `MockClient` 시험: 키가 있으면 `POST /v1/tasks` 머리에 `Idempotency-Key`가 있고 본문(`toJson`)에는 없으며, 키가 없으면 머리도 없다.

**AC-006** (REQ-006)
- Given `goal: "예약\n조건: 8시도 괜찮음 / 창가"`, `conditions: ["8시도 괜찮음", "창가"]`,
- When `POST /v1/tasks`를 보내면,
- Then 저장된 업무는 `goal: "예약"`, `conditions` 둘이고, 계획 입력과 통화 지시문 "# Conditions" 칸에 둘이 줄마다 있다. `goal`이 그 꼴로 끝나지 않으면 `goal`은 그대로다. `conditions` 없는 옛 요청은 지금과 같다. 6개·201자는 400. 앱 `NewCallRequest.toJson()`은 조건이 있을 때만 `conditions`를 싣고 `goal`은 지금처럼 꼬리를 붙인다(`plan_card_test.dart:181-189` 기대값에 한 줄 더함). `PlanDraft.fromTask`는 업무의 `conditions`를 옮긴다. `CallTask.displayGoal`은 `"예약\n조건: 8시도 괜찮음 / 창가"`이고, 업무 상세·통화 중 화면·업무 목록 줄·다시 걸기 칸이 이 값을 보인다(조건 없는 업무는 지금 글 그대로).

**AC-007** (REQ-007)
- Given 가짜 시계 2026-12-01T05:05:00Z,
- When 통화 지시문·계획 입력·해석 입력을 만들면,
- Then 지시문에 "2026-12-01 (Tue) 14:05, Asia/Seoul" 칸이 있고, 계획·해석 입력 JSON에 `now: "2026-12-01T14:05:00+09:00"`, `timezone: "Asia/Seoul"`이 있다. `prompts.test.ts`는 고치지 않고 통과한다. `callService.test.ts:167`은 서비스에 준 시계로 `buildAgentInstructions`를 부르도록 고친다(plan §D.1).

**AC-008** (REQ-008, OD-4 (A) 결정)
- Given 계획을 늦게(울리는 동안) 돌려주는 가짜 AI 해석기와 가짜 제공자,
- When `autoStart: true` 업무를 만들면,
- Then AI 계획을 기다리지 않고 저장 `flush` 뒤 `dialing`이 되며 그때 `plan`은 규칙 계획(인사말은 자동 시작 틀)이다. AI 계획이 `ringing` 중 도착하면 `questionsToAsk` 등이 바뀌고 `openingLine`은 그대로이며, 그 뒤 만든 지시문에 AI 질문이 있다. 지시문을 만든 뒤 도착한 AI 계획은 버려진다. AI 계획이 실패해도 통화는 계속된다. 만든 직후(`flush`가 끝나기 전) 취소하면 업무는 `canceled`이고 `provider.start`는 0번이다(`callService.test.ts:880-890` (1) 고치지 않고 통과, 가짜 저장소가 `flush`를 붙잡아 둔 행도 같음). 막힌 자동 시작(동시 한도·하루 한도·종료 중·저장 실패)은 `autoStartBlocked`로 남고, 그 뒤 도착한 AI 계획은 그 업무의 `plan`을 바꿔 사용자가 직접 시작할 때 AI 계획으로 건다. 계획 교체는 저장 전에 `store.get`으로 업무가 아직 있는지 본다. `autoStart` 없는 업무는 지금처럼 AI 계획을 기다린다.

## 해석

**AC-009** (REQ-009) — 서버 계약 시험
- Given 모델이 `{targetName:"엄마", goal:"모닝콜", targetKind:"person", nearby:false, callAt:"2026-12-02T10:00:00+09:00", placeQuery:null}`을 돌려주는 가짜 `fetch`와 가짜 시계 2026-12-01T14:05+09:00,
- When "내일 오전 10시에 엄마한테 전화해 줘"를 해석하면,
- Then 응답에 `targetKind:"person"`, `placeQuerySource:null`, `nearby:false`, `callAt` 그 값, `callAtRequested:true`가 있다. `callAt`이 지금보다 30초 뒤·지난 시각(같은 날 오전 9시)·400일 뒤·오프셋 없음·읽을 수 없는 글이면 `callAt`은 null이고 `callAtRequested`는 참이다. 모델이 `callAt`을 주지 않거나 null이면 둘 다 null·거짓이다. `targetKind:"shop"`은 `unknown`, `nearby:"yes"`는 false, 이 값들이 틀려도 `source`는 `llm`이다. 해석기 단독 결과(`brain.draftIntake`)에는 모델이 주지 않았거나 틀린 새 필드가 없다(기본값은 서비스가 채움). 규칙 해석기 경로는 `unknown`·false·null·false·(`placeQuery`가 있으면) `rule`이다. 해석 시스템 프롬프트(`INTAKE_SYSTEM_PROMPT`, `prompts.ts:64`)에 design §2.3의 `callAt` 규칙 문장이 그대로 있다(`ONLY when the user says WHEN THIS CALL should be made`와 반대 예 "내일 7시 예약해 줘"를 품음). 모델이 "내일 7시 예약해 줘"에 `callAt: null`을 주면 `callAt` null·`callAtRequested` 거짓이고 앱은 지금처럼 자동 진행한다(AC-012 끝 문장).

**AC-010** (REQ-010)
- Given 모델이 `placeQuery`를 주지 않는(또는 공백) 가짜 `fetch`,
- When "근처 치과 내일 오전 예약해 줘"를 해석하면,
- Then `placeQuery`는 null이고 `placeQuerySource`는 null이다(문장 규칙을 쓰지 않음). 모델이 "근처 치과 010-1234-5678"을 주면 "치과"·`llm`. 규칙 해석기 경로의 `places.test.ts:311-341`은 고치지 않고 통과한다. 앱 `placeSearchStartFor` 단위 시험 네 행: 서버 `nearby`가 있으면 그 값, 없으면 지금 규칙; `placeQuerySource` 키가 있고 검색어가 null이며 이름이 있으면 이름 검색어(`keywordFrom: name`), 이름도 없으면 null(문장 규칙 쓰지 않음); `placeQuerySource` 키가 없으면(옛 서버) 지금처럼 문장 규칙.

**AC-011** (REQ-011) — 위젯 시험
- Given `features: ['intake_target']`과 해석 결과 `targetKind: person`, `targetName: 엄마`, 번호 없음,
- When 자동 진행 방식에서 "엄마한테 전화해 줘"를 보내면,
- Then 장소 카드·장소 검색 요청이 없고, 비서 줄 "엄마의 전화번호를 알려 주세요"와 번호 칸이 비어 있고 포커스가 간 확인 카드가 있으며 카운트다운이 없다. 이름이 없으면 "전화할 분의 번호를 알려 주세요". 같은 결과에 `callAt`(또는 `callAtRequested: true`)이 있으면 같은 확인 카드 하나에 걸 시각 안내 줄이 먼저, 번호 묻는 줄이 뒤에 있다. `features`가 없으면 지금처럼 장소 카드가 열린다. 막힌 번호면 지금 동작 그대로다.

**AC-012** (REQ-012, OD-6 (A) 결정) — 위젯 시험
- Given `features: ['intake_target']`, 자동 진행 방식,
- When (a) 번호까지 정해진 해석 결과에 `callAt`이 있음 (b) `callAt: null`이고 `callAtRequested: true`(지난 시각) (c) 번호 없는 가게 부탁에 `callAt`이 있고 장소 결과의 `firstRelevance`가 `relevant` (d) (c)에서 사용자가 목록의 장소를 누름,
- Then (a)(b) 카운트다운이 없고 비서 줄 "정한 시각에 거는 전화는 아직 못 해요. 지금 걸려면 확인하고 시작해 주세요"와 확인 카드가 있다. (c) 장소 카드가 열리되 자동으로 고르지 않는다. (d) 카운트다운이 아니라 고른 장소로 채운 확인 카드가 열린다. 확인 카드의 [이대로 시작]은 지금처럼 바로 건다. `callAt`이 없고 `callAtRequested`가 거짓이면 지금처럼 카운트다운이다(장소 직접 고르기도 지금처럼 카운트다운).

## 장소

**AC-013** (REQ-013) — 서버 계약 시험
- Given 시뮬레이터 장소 검색과 관련성 작업 경로(가짜 `fetch`),
- When `judgeFirst: true`로 검색하면,
- Then 응답에 `firstRelevance`가 있고 모델 입력에는 검색어·위치 사용 여부·첫 걸 수 있는 곳의 이름·업종·주소만 있다(다른 후보·좌표 없음). 모델 응답 `{relevant:true, located:false}`는 `not_relevant`, 실패·3초 초과는 `unknown`. `judgeFirst`가 없으면 모델 호출 0번이고 필드가 없다. 관련성 경로가 없으면 `features`에 `place_relevance`가 없고 필드도 없다. 응답에 `cache-control: no-store`, 저장소·사건·로그에 검색어와 결과가 없다. 구조 시험(`architecture.test.ts:74-108`)이 고치지 않고 통과한다.

**AC-014** (REQ-014)
- Given `autoPickFor` 새 예시 표,
- When 표의 각 행을 돌리면,
- Then 자동으로 고르는 행은 실제 통화 서버·AI 해석·서버/이름 검색어·카카오·첫 걸 수 있는 곳·`firstRelevance: relevant`·사람 아님·걸 시각 신호 없음·("근처"면 위치 씀)을 모두 갖춘 행뿐이고, 결과는 서버 순서의 첫 걸 수 있는 곳이다. `firstRelevance` 없음·`unknown`·`not_relevant`·`targetKind: person`·`scheduled: true`이면 null이다. 지역 낱말 규칙이 소스에 없다(`grep -rn "isRegionWord\|_regionNames\|_regionSuffixes\|_businessStems" packages/kolbi_core/lib app/lib` 0줄). 장소 후보 카드는 자동 진행의 첫 자동 검색이고 서버가 `realCalls: true`·`place_relevance`일 때만 `judgeFirst: true`를 보낸다(가짜 저장소 기록: 연습 서버·`features` 없음·두 번째 검색은 `judgeFirst` 없음).

## 승인

**AC-015** (REQ-015) — 서버 시험
- Given 가짜 실시간 소켓이 `request_user_approval` 인자를 보냄,
- When 인자가 (a) `{question:"예약금 1만 원을 결제할까요?", kind:"payment", amountWon:10000, options:["1만 원까지만"]}` (b) `amountWon: 20000`(질문에 없음) (c) `kind:"tip"` (d) `options`에 카드 번호가 든 말·40자 말·네 개 (e) `{question}`만 (f) `{question:"예약금 1만 원을 결제할까요?", kind:"payment", amountWon:"10000", options:"카드로만"}` (g) `amountWon: 10000.5`·`-1`·`100000000` (h) `question` 없이 `{kind:"fee"}`,
- Then (a) 승인 기록에 세 값이 그대로, (b) `amountWon`만 없음, (c) `kind`만 없음(질문·다른 필드 그대로), (d) 카드 번호는 가림 표시로 바뀌고 30자 넘는 말은 빠지고 최대 3개, (e) 세부 필드 없음이며 `requestApproval`은 인자 하나로 불린다(`realtimeBridge.test.ts:155-181`·`:277-280` 그대로), (f) 질문은 원래 질문 그대로이고 `kind:"payment"`만 남으며 `amountWon`·`options`는 없음, (g) `amountWon` 없음, (h) 질문은 "진행해도 될까요?"이고 `kind:"fee"`가 남는다. `amountAppearsIn`은 "30,000원"·"30000원"·"3만 원"·"1만 5천 원"·"30만 원"(300000)·"10,000 won"을 찾고, "130000원"에서 30000을, "1만 5천 원"에서 5000을, "15,000원"에서 5000을 찾지 않는다. 단위 꼬리·소수점·금액 아닌 숫자도 찾지 않는다(design §4.3): "예약금 30만 원을 결제할까요?"에서 30, "예약금 3만 원"에서 3, "1천만 원 계약"에서 1000, "1.5만 원"에서 5(그리고 15000), "1인당 예약금 1만 원을 결제할까요?"에서 1, "예약금 30,000이 필요해요"에서 30000. 이 행들에서 모델이 그 값을 주면 승인 기록에 `amountWon`이 없다. 세션 업데이트의 도구 정의에 `kind` enum 여섯 값이 있다. 시뮬레이터 예약 시나리오의 승인은 `kind:"payment"`·`amountWon:10000`, 요금제 시나리오는 질문 "할인 뒤 월 요금은 44,000원이고 12개월 약정이 붙습니다. 진행할까요?"와 `kind:"contract"`·`amountWon:44000`(할인액 5,500원이 아니라 동의하는 월 청구액), 취소 시나리오는 `kind:"fee"`(금액 없음)로 기록된다(같은 서비스 검사를 지남).

**AC-016** (REQ-016) — 위젯 시험
- Given 대화 승인 카드,
- When 승인에 `amountWon: 15000`과 `options: ["카드로만"]`이 있으면,
- Then 금액 칩 "1만 5천 원까지만"(키 `chat-approval-amount`)이 첫 칩, 그 뒤 "카드로만" 칩, 그 뒤 고정 빠른 답이 있고 누르면 조건 칸에 더해진다(보내지 않음). 질문에 금액이 있어도 `amountWon`이 없으면 금액 칩이 없다. `approvalAmountFor`가 소스에 없다(`grep -rn approvalAmountFor packages app/lib` 0줄). 칩은 48×48 이상, 이름이 있다.

**AC-017** (REQ-017, OD-1 (B) 결정)
- Given 승인 하나가 자리에 2초 넘게 있음,
- When 사용자가 "승인"이라고 말하고 그 승인의 `kind`가 `payment`·`fee`·`contract`이거나 앱이 모르는 값(`"deposit"`)이면,
- Then 결정이 보내지지 않고 비서 줄 "돈이 걸린 승인은 [승인] 버튼으로 확정해 주세요"가 있다. `booking_confirm`·`personal_info`·`other`·`kind` 없음이면 지금처럼 승인된다. 대기열이 둘이면 지금처럼 `tooMany`가 먼저다. `ApprovalRequest.fromJson`은 모르는 `kind` 문자열을 버리지 않고 "모르는 종류"로 읽는다. `spokenApproveGate` 기존 표 시험은 고치지 않고 통과한다. 연습 서버(시뮬레이터 예약 시나리오)에서 금액 칩과 이 관문을 화면으로 볼 수 있다.

## 개체 구간

**AC-018** (REQ-018) — 서버 시험
- Given 해석 모델이 `mentions: [{kind:"time", text:"금요일 7시", value:"2026-12-04T19:00:00+09:00"}, {kind:"amount", text:"없는 말", value:"1000"}]`을 돌려줌,
- When "라 파스타 02-111-0000 금요일 7시 예약"을 해석하면,
- Then `entities`는 전화번호(시작 6, 끝 17, `+8221110000`)와 시각(시작 18, 끝 24) 둘이고 원문에 없는 말은 빠진다. 값이 틀린 시각(오프셋 없음)·금액(소수, 1억 이상)은 빠진다. 결과 요약의 구간은 요약 응답의 `summaryMentions`로 같은 규칙을 따르고 추가 호출이 없다(`fetch` 호출 수 그대로). 요약에 구간이 없으면 `outcome`에 `entities` 키가 없다(`openaiBrain.test.ts:404` 그대로). 규칙 해석기 결과는 번호 구간뿐이다. 막힌 번호(119)는 구간이 없다.

**AC-019** (REQ-019, OD-3 (B) 결정)
- Given 통화 글 다섯 줄로 끝난 업무와 개체 경로,
- When 요약이 끝나면,
- Then 개체 작업이 업무당 한 번 불리고(시스템 줄은 입력에 없음), 맞는 줄에 `entities`가 붙고 업무가 한 번 더 저장·발행된다. 실패하면 구간 없이 업무는 `completed` 그대로다. 통화 중에는 개체 호출이 없다. 개체 경로가 없으면 호출이 없고 `features`에 `entities`가 없다.

**AC-020** (REQ-020) — 위젯 시험
- Given 업무 스냅숏의 `outcome.summary`와 통화 글 줄에 서버 구간이 있음,
- When 대화의 업무 카드를 그리면,
- Then 결과 말풍선과 통화 글 줄에서 구간 자리만 칩이고 칩을 누르면 칩 시트가 열리며 복사 값은 `value`다. 요약에 13자리 이상 숫자가 있어 화면 가림으로 글이 바뀌면 그 말풍선에는 칩이 없다. 해석 원문 구간은 사용자 말풍선에 칩으로 보이고 대화 기록 저장소에는 구간이 없다(저장 레코드 검사). 서버 구간이 없으면 칩은 업무 카드 번호뿐이다(CHAT-005 시험 그대로).

## 서버 정보와 실패

**AC-021** (REQ-021)
- Given 시뮬레이터·KAT 설정(가짜 값),
- When `GET /v1/config`를 부르면,
- Then 시뮬레이터는 `mode: "practice"`, KAT은 `"live"`이고 `features`는 design §2.1 목록(키가 없으면 `entities`·`place_relevance` 빠짐), `intakeRoute`는 REQ-003대로다(`app.test.ts:455-491`·`places.test.ts:285-289`·`routines.test.ts:320` 기대값 바뀜, plan §D.1). 앱 `ServerInfo.fromJson`은 `mode`·`features`를 읽고 모르는 이름은 무시한다. `intakeRoute`는 앱이 쓰는 곳이 없어 읽지 않는다(감사 2회차 N-5, 서버 응답에만 있음). `isPracticeServer`는 `mode: practice`면 참, `mode: live`면 `provider`와 상관없이 거짓, `mode`가 없으면 지금 규칙이다(기존 시험 `autopilot_test.dart:143-168` 그대로).

**AC-022** (REQ-022)
- Given 가짜 KAT 상태 알림과 시뮬레이터,
- When (a) 미디어 없이 `failed`+`busy` (b) 미디어 없이 `failed`+`no-answer` (c) 받은 뒤(`connectedAt` 있음) 미디어 없이 `completed` (d) 받지 않고 미디어 없이 `completed` (e) `provider.start` 예외 (f) 서버 재시작 복구 (g) 받았지만 대화 없음 (h) 대화 전 실시간 과금 오류 (i) 시뮬레이터 번호 끝 `0486`·`0487`·`0488` (j) 받지 않고 미디어 없이 `failed`+`failed` (k) 대화가 오간 뒤 실시간 과금 오류 (l) 미디어 인증 실패,
- Then 업무 `failureCode`와 `error`는 (a) `busy`·"상대방이 통화 중입니다." (b) `no_answer`·"상대방이 전화를 받지 않았습니다." (c) `media_failed`·지금 미디어 문장(`katProvider.ts:261-265`) (d) `dial_failed`·"통화가 연결되지 않았습니다. 상대가 받았는데도 이 문장이 보이면 음성 연결(PUBLIC_BASE_URL 터널·WSS /kat/media) 문제일 수 있어요."(KAT 제공자가 정한 문장, 터널 단서 보존 — design §8.2. 시뮬레이터의 연결 안 됨은 지금 문장 "통화가 연결되지 않았습니다.") (e) `dial_failed`·지금 걸기 실패 문장 (f) `interrupted`·지금 재시작 문장 (g) `no_conversation`·지금 문장(`callService.ts:604`) (h) `ai_failed`·지금 음성 AI 문장 (i) `busy`·`no_answer`·`rejected`와 KAT 표와 같은 문장 (j) `dial_failed`·"전화 연결에 실패했습니다." (k) 상태 `completed`, `failureCode` 없음 (l) `media_failed`·지금 인증 실패 문장이다. 미디어 붙은 뒤의 다섯 상태 시험(`katProvider.test.ts:455-466`)은 문장 그대로이고 코드 단언만 더한다. 성공한 통화에는 `failureCode`가 없다. 바뀌는 기존 단언은 plan §D.1의 `session.end` 행뿐이다.

**AC-023** (REQ-023) — 위젯 시험
- Given `failed`로 끝난 업무에 `failureCode: busy`와 요약,
- When 대화의 업무 카드를 그리면,
- Then 결과 표지 아래 "상대가 통화 중이었어요" 줄이 있고 결과 말풍선은 요약 그대로다. `failureCode: "weird"`는 "전화를 마치지 못했어요". `failureCode`가 없으면 줄이 없다(`chat_layout_test.dart:281`·`chat_task_card_test.dart:360` 그대로). 글자 2배·360폭에서 넘치지 않는다.

## 평가와 지운 규칙

**AC-024** (REQ-024)
- Given `server/eval/fixtures/` 다섯 파일(각 10행 이상, 해석은 사람·걸 시각 행 포함, 그리고 `callAt` 두 방향 행: 걸 시각 행 5개 이상과 부탁할 일의 시각만 있는 반대 행 5개 이상 — 기대 `callAt: null`, 예 "내일 7시 예약해 줘"·"3시에 가능한지 물어봐 줘")과 `recorded/synthetic/`,
- When `npm --prefix server run eval -- --offline`을 돌리면,
- Then 네트워크 호출 없이(가짜 `fetch`가 불리지 않음) 작업별 맞은 수·필드별 틀린 수 표가 나오고 종료 코드 0이다. 해석 표는 `callAt` 오탐(기대 null인데 값)과 놓침(기대 값인데 null)을 따로 적고, `recorded/synthetic/`에는 두 방향 모두 맞은 응답과 일부러 틀린 응답이 있어 vitest가 오탐 1·놓침 1을 센다. vitest가 같은 오프라인 실행과 채점 규칙(design §9)을 시험한다. 실행기 `src/brain/models/evalCli.ts`는 `npm --prefix server run typecheck` 범위 안이다. `--live`는 키가 없는 제공자를 건너뛰고 그 사실만 적으며, 출력·저장 파일 어디에도 키 값과 요청 원문이 없다(시험은 가짜 `fetch`로 `--live` 경로를 돌려 확인). 응답 저장은 `recorded/<provider>-<model>/`에만 한다.

**AC-025** (REQ-025)
- Given run이 끝난 트리,
- When 다음을 확인하면: `grep -rn "approvalAmountFor\|isRegionWord\|_regionNames\|_regionSuffixes\|_businessStems" packages app/lib` 0줄, `grep -n "placeQueryFor" server/src/services/callService.ts`가 규칙 해석기 경로 한 곳뿐, `HeuristicBrain`은 라우터 실패·키 없음·시험에서만 생성, `maskPhoneNumbers`·`findPhoneNumberInText`·`sanitizeApprovalComment`·`spokenApproveGate`·`autoDialReady`·`autoDialCountdown`·`maskCardNumbersForDisplay` 시험이 고치지 않고 통과,
- Then 모두 성립하고, 서버 `npm test`·`typecheck`, `kolbi_core` `dart test`·`dart analyze`, `kolbi_ui` `flutter test`, 앱 `flutter test`·`flutter analyze`(새 문제 없음)가 통과하며 `app/pubspec.yaml`·`server/package.json` 의존 목록이 바뀌지 않는다. 하나라도 성립하지 않으면 run은 완료가 아니다.

sync 주석(2026-12-02, 본문 기준은 바꾸지 않음):

- AC-001~AC-025 25/25 PASS. 시험 이름 대응 표와 명령 출력은 `progress.md` §E.2(출력 전문 `.moai/state/verify/SPEC-SRV-001/final/`, 웹 검토 수정 뒤 `review-fix/`, RED 원문 `red/`, 기준선 `baseline/`).
- AC-024: `npm run eval -- --offline` exit 0. 해석 표 13/15는 `recorded/synthetic/`에 일부러 넣은 `callAt` 오탐 1·놓침 1 때문이며 기준대로다. 실제 제공자 품질(`--live`)은 재지 않았다.
- AC-025: 지운 규칙 grep 0줄, `placeQueryFor`는 규칙 해석기 경로 한 곳(`callService.ts:357`), `new HeuristicBrain`은 `container.ts`(경로 없음)·`aiBrain.ts`(실패 대체)·`callService.ts`(규칙 해석 경로) 셋. pubspec 변경 없음, `server/package.json`은 `eval` 스크립트 줄만. 앱 analyze는 기준선 info 1건(`test/support/fakes.dart:67:5`, 줄 번호만 옮김).
- 계획과 다르게 한 점 10개는 `progress.md` §E.2 "계획과 다른 점"에 있다. 그 가운데 5(`/v1/config`를 모를 때도 `judgeFirst`를 보냄)는 AC-013·AC-014의 판정을 바꾸지 않지만 실제 통화 서버에서 판단 호출이 한 번 더 생길 수 있다(3초 예산 안).
- 소유자 웹 검토(2026-12-02, AI 키 없는 연습 서버, Chrome 1456×839): 금액 칩 "1만 원까지만"(AC-016), 돈 종류 승인에 글 "승인"이 "돈이 걸린 승인은 [승인] 버튼으로 확정해 주세요"로 막힘(AC-017), 끝 번호 0486의 "실패 · 통화 중"·"상대가 통화 중이었어요"·[다시 걸기](AC-022 (i), AC-023). 사용자 말풍선의 번호 칩이 보이지 않던 문제는 `a0db2fb`에서 고치고 다시 확인함(AC-020). 소유자는 "확인했어", 바꿀 것 없음. 키가 없어 AC-009~AC-014·AC-018·AC-019의 AI 경로는 화면으로 보지 않았고 시험으로만 덮는다.
- 알려진 한계(병합 뒤 실제 통화에서 확인): KAT `answered`/`in-progress` 알림과 AC-022 (c)(d)의 실제 구분, 미디어 소켓 시점, `task.id`로 하는 KAT 중복 차단, 받지 않은 통화의 터널 문장, `--live` 평가의 `callAt` 오탐률과 작업별 기본 모델(OD-2). 커버리지 수치는 커버리지 패키지가 없어 재지 않았다.
