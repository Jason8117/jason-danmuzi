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
- Then 각 경우 두 번째 제공자로 넘어가 그 값이 쓰이고 중간 실패 로그는 `{op, provider, model, reason[, status]}`만 있다. 두 제공자 모두 실패하면 해석·계획·요약은 `HeuristicBrain`과 같은 결과, 개체는 구간 없음, 관련성은 `unknown`이다. 해석 전체는 15초 예산을 넘지 않는다(가짜 시계). 모든 로그를 합친 글에 요청 문장·응답 글·키 값이 없다. 제공자 하나 경로의 마지막 실패 로그는 지금 모양 그대로이며 `openaiBrain.test.ts`는 고치지 않고 통과한다.

**AC-003** (REQ-003)
- Given KAT 설정(가짜 값)과 `ANTHROPIC_API_KEY`만 있고 `OPENAI_API_KEY`가 없는 설정,
- When `loadConfig`를 부르면,
- Then 지금처럼 `CALL_PROVIDER=kat`은 거절되고, 시뮬레이터 설정에서 `/v1/config`의 `brain`은 `"anthropic"`이다. 키가 하나도 없으면 `"heuristic"`, OpenAI만 있으면 `"openai"`. 실시간 다리의 연결 주소·세션 모델은 `OPENAI_REALTIME_MODEL` 그대로다.

## 업무 만들기

**AC-004** (REQ-004)
- Given 시뮬레이터 서버와 `Idempotency-Key: k-1`,
- When 같은 본문으로 `POST /v1/tasks`를 두 번 보내면,
- Then 처음은 201, 두 번째는 200 + `Idempotent-Replayed: true` + 같은 `id`이고 업무는 하나, 계획·발신도 한 번이다. 같은 키에 다른 본문이면 422 `idempotency_key_reused`이고 업무는 늘지 않는다. 키 `""`·129자·제어 문자는 400 `invalid_idempotency_key`. `JsonFileTaskStore`로 저장·다시 열기 뒤에도 재생된다. 가짜 시계로 24시간 1초 뒤에는 같은 키로 새 업무가 생긴다. 키 없는 요청은 지금과 같다. 응답과 스트림의 업무에 키·지문 필드가 없다. 종료 중이면 키와 상관없이 503이다.

**AC-005** (REQ-005) — 위젯 시험
- Given 가짜 서버 정보 `features: ['idempotency']`와 첫 `create`만 `ApiException('network')`를 던지는 가짜 저장소,
- When 확인 카드에서 [이대로 시작]을 누르면,
- Then `createRequests`는 2개이고 두 요청의 `idempotencyKey`는 같은 UUID v4이며, 결과는 성공(진행 상태 카드, "걸렸을 수도" 줄 없음)이다. 두 번 모두 실패하면 "전화가 걸렸을 수도 있어요. 업무 탭에서 먼저 확인해 주세요"와 목록 읽기 한 번이다. 다시 누르면 새 키다. 계획 카드 시작도 같다. `features`가 없으면 요청 1개, 키 없음(기존 시험 `chat_test.dart:1053-1075`·`chat_countdown_test.dart:904-925`·`plan_card_test.dart:254` 그대로 통과). `.create(` 출입구 시험(`chat_test.dart:806-816`)이 그대로 통과한다.

**AC-006** (REQ-006)
- Given `goal: "예약\n조건: 8시도 괜찮음 / 창가"`, `conditions: ["8시도 괜찮음", "창가"]`,
- When `POST /v1/tasks`를 보내면,
- Then 저장된 업무는 `goal: "예약"`, `conditions` 둘이고, 계획 입력과 통화 지시문 "# Conditions" 칸에 둘이 줄마다 있다. `goal`이 그 꼴로 끝나지 않으면 `goal`은 그대로다. `conditions` 없는 옛 요청은 지금과 같다. 6개·201자는 400. 앱 `NewCallRequest.toJson()`은 조건이 있을 때 `conditions`를 싣고 `goal`은 지금처럼 꼬리를 붙인다(`plan_card_test.dart:181-189` 기대값에 한 줄 더함). `PlanDraft.fromTask`는 업무의 `conditions`를 옮긴다.

**AC-007** (REQ-007)
- Given 가짜 시계 2026-12-01T05:05:00Z,
- When 통화 지시문·계획 입력·해석 입력을 만들면,
- Then 지시문에 "2026-12-01 (Tue) 14:05, Asia/Seoul" 칸이 있고, 계획·해석 입력 JSON에 `now: "2026-12-01T14:05:00+09:00"`, `timezone: "Asia/Seoul"`이 있다. `prompts.test.ts`는 고치지 않고 통과한다.

**AC-008** (REQ-008, OD-4 (A) 기준)
- Given 계획을 늦게(울리는 동안) 돌려주는 가짜 AI 해석기와 가짜 제공자,
- When `autoStart: true` 업무를 만들면,
- Then AI 계획을 기다리지 않고 `dialing`이 되며 그때 `plan`은 규칙 계획(인사말은 자동 시작 틀)이다. AI 계획이 `ringing` 중 도착하면 `questionsToAsk` 등이 바뀌고 `openingLine`은 그대로이며, 그 뒤 만든 지시문에 AI 질문이 있다. 지시문을 만든 뒤 도착한 AI 계획은 버려진다. AI 계획이 실패해도 통화는 계속된다. 막힌 자동 시작(동시 한도·하루 한도·종료 중)은 지금처럼 `autoStartBlocked`로 남는다. `autoStart` 없는 업무는 지금처럼 AI 계획을 기다린다. OD-4를 (B)·(C)로 정하면 이 기준을 그 값으로 다시 쓴다.

## 해석

**AC-009** (REQ-009) — 서버 계약 시험
- Given 모델이 `{targetName:"엄마", goal:"모닝콜", targetKind:"person", nearby:false, callAt:"2026-12-02T10:00:00+09:00", placeQuery:null}`을 돌려주는 가짜 `fetch`와 가짜 시계 2026-12-01T14:05+09:00,
- When "내일 오전 10시에 엄마한테 전화해 줘"를 해석하면,
- Then 응답에 `targetKind:"person"`, `placeQuerySource:null`, `nearby:false`, `callAt` 그 값이 있다. `callAt`이 지금보다 30초 뒤·400일 뒤·오프셋 없음이면 null. `targetKind:"shop"`은 `unknown`, `nearby:"yes"`는 false, 이 값들이 틀려도 `source`는 `llm`이다. 규칙 해석기 경로는 `unknown`·false·null·(`placeQuery`가 있으면) `rule`이다.

**AC-010** (REQ-010)
- Given 모델이 `placeQuery`를 주지 않는(또는 공백) 가짜 `fetch`,
- When "근처 치과 내일 오전 예약해 줘"를 해석하면,
- Then `placeQuery`는 null이고 `placeQuerySource`는 null이다(문장 규칙을 쓰지 않음). 모델이 "근처 치과 010-1234-5678"을 주면 "치과"·`llm`. 규칙 해석기 경로의 `places.test.ts:311-341`은 고치지 않고 통과한다. 앱 `placeSearchStartFor`는 서버 `nearby`가 있으면 그 값을, 없으면 지금 규칙을 쓴다(단위 시험 두 행).

**AC-011** (REQ-011) — 위젯 시험
- Given `features: ['intake_target']`과 해석 결과 `targetKind: person`, `targetName: 엄마`, 번호 없음,
- When 자동 진행 방식에서 "엄마한테 전화해 줘"를 보내면,
- Then 장소 카드·장소 검색 요청이 없고, 비서 줄 "엄마의 전화번호를 알려 주세요"와 번호 칸이 빈 확인 카드가 있으며 카운트다운이 없다. 이름이 없으면 "전화할 분의 번호를 알려 주세요". `features`가 없으면 지금처럼 장소 카드가 열린다. 막힌 번호면 지금 동작 그대로다.

**AC-012** (REQ-012) — 위젯 시험
- Given `features: ['intake_target']`, 자동 진행 방식, 번호까지 정해진 해석 결과에 `callAt`이 있음,
- When 부탁을 보내면,
- Then 카운트다운이 없고 비서 줄 "정한 시각에 거는 전화는 아직 못 해요. 지금 걸려면 확인하고 시작해 주세요"와 확인 카드가 있다. 번호가 없으면 장소 카드가 열리되 자동으로 고르지 않는다(관련성 `relevant`여도). 확인 카드의 [이대로 시작]은 지금처럼 바로 건다. `callAt`이 없으면 지금처럼 카운트다운이다.

## 장소

**AC-013** (REQ-013) — 서버 계약 시험
- Given 시뮬레이터 장소 검색과 관련성 작업 경로(가짜 `fetch`),
- When `judgeFirst: true`로 검색하면,
- Then 응답에 `firstRelevance`가 있고 모델 입력에는 검색어·위치 사용 여부·첫 걸 수 있는 곳의 이름·업종·주소만 있다(다른 후보·좌표 없음). 모델 응답 `{relevant:true, located:false}`는 `not_relevant`, 실패·3초 초과는 `unknown`. `judgeFirst`가 없으면 모델 호출 0번이고 필드가 없다. 관련성 경로가 없으면 `features`에 `place_relevance`가 없고 필드도 없다. 응답에 `cache-control: no-store`, 저장소·사건·로그에 검색어와 결과가 없다. 구조 시험(`architecture.test.ts:74-108`)이 고치지 않고 통과한다.

**AC-014** (REQ-014)
- Given `autoPickFor` 새 예시 표,
- When 표의 각 행을 돌리면,
- Then 자동으로 고르는 행은 실제 통화 서버·AI 해석·서버/이름 검색어·카카오·첫 걸 수 있는 곳·`firstRelevance: relevant`·사람 아님·("근처"면 위치 씀)을 모두 갖춘 행뿐이고, 결과는 서버 순서의 첫 걸 수 있는 곳이다. `firstRelevance` 없음·`unknown`·`not_relevant`·`targetKind: person`이면 null이다. `isRegionWord`·지역 낱말 표가 소스에 없다(`grep -n "isRegionWord\|_regionNames\|_businessStems" packages/kolbi_core/lib` 0줄). 장소 후보 카드는 자동 진행의 첫 자동 검색에서만 `judgeFirst: true`를 보낸다(가짜 저장소 기록).

## 승인

**AC-015** (REQ-015) — 서버 시험
- Given 가짜 실시간 소켓이 `request_user_approval` 인자를 보냄,
- When 인자가 (a) `{question:"예약금 1만 원을 결제할까요?", kind:"payment", amountWon:10000, options:["1만 원까지만"]}` (b) `amountWon: 20000`(질문에 없음) (c) `kind:"tip"` (d) `options`에 카드 번호가 든 말·40자 말·네 개 (e) `{question}`만,
- Then (a) 승인 기록에 세 값이 그대로, (b) `amountWon` 없음, (c) `kind:"other"`, (d) 카드 번호는 가림 표시로 바뀌고 30자 넘는 말은 빠지고 최대 3개, (e) 세부 필드 없음이며 `requestApproval`은 인자 하나로 불린다(`realtimeBridge.test.ts:155-181`·`:277-280` 그대로). `amountAppearsIn`은 "30,000원"·"30000원"·"3만 원"·"1만 5천 원"을 찾고 "130000원"에서 30000을 찾지 않는다. 세션 업데이트의 도구 정의에 `kind` enum 여섯 값이 있다. 시뮬레이터 승인도 같은 검사를 지난다.

**AC-016** (REQ-016) — 위젯 시험
- Given 대화 승인 카드,
- When 승인에 `amountWon: 15000`과 `options: ["카드로만"]`이 있으면,
- Then 금액 칩 "1만 5천 원까지만"(키 `chat-approval-amount`)이 첫 칩, 그 뒤 "카드로만" 칩, 그 뒤 고정 빠른 답이 있고 누르면 조건 칸에 더해진다(보내지 않음). 질문에 금액이 있어도 `amountWon`이 없으면 금액 칩이 없다. `approvalAmountFor`가 소스에 없다(`grep -rn approvalAmountFor packages app/lib` 0줄). 칩은 48×48 이상, 이름이 있다.

**AC-017** (REQ-017, OD-1 (B) 기준)
- Given 승인 하나가 자리에 2초 넘게 있음,
- When 사용자가 "승인"이라고 말하고 그 승인의 `kind`가 `payment`·`fee`·`contract`이면,
- Then 결정이 보내지지 않고 비서 줄 "돈이 드는 승인은 카드의 [승인]을 눌러 주세요"가 있다. `booking_confirm`·`other`·`kind` 없음이면 지금처럼 승인된다. 대기열이 둘이면 지금처럼 `tooMany`가 먼저다. `spokenApproveGate` 기존 표 시험은 고치지 않고 통과한다. OD-1을 (A)로 정하면 이 기준은 "모든 종류 지금처럼"으로, (C)면 "`amountWon`이 있으면 막음"으로 다시 쓴다.

## 개체 구간

**AC-018** (REQ-018) — 서버 시험
- Given 해석 모델이 `mentions: [{kind:"time", text:"금요일 7시", value:"2026-12-04T19:00:00+09:00"}, {kind:"amount", text:"없는 말", value:"1000"}]`을 돌려줌,
- When "라 파스타 02-111-0000 금요일 7시 예약"을 해석하면,
- Then `entities`는 전화번호(시작 6, 끝 17, `+8221110000`)와 시각(원문 위치) 둘이고 원문에 없는 말은 빠진다. 값이 틀린 시각(오프셋 없음)·금액(소수, 1억 이상)은 빠진다. 결과 요약의 구간은 요약 응답의 `summaryMentions`로 같은 규칙을 따르고 추가 호출이 없다(`fetch` 호출 수 그대로). 규칙 해석기 결과는 번호 구간뿐이다. 막힌 번호(119)는 구간이 없다.

**AC-019** (REQ-019, OD-3 (B) 기준)
- Given 통화 글 다섯 줄로 끝난 업무와 개체 경로,
- When 요약이 끝나면,
- Then 개체 작업이 업무당 한 번 불리고(시스템 줄은 입력에 없음), 맞는 줄에 `entities`가 붙고 업무가 한 번 더 저장·발행된다. 실패하면 구간 없이 업무는 `completed` 그대로다. 통화 중에는 개체 호출이 없다. 개체 경로가 없으면 호출이 없고 `features`에 `entities`가 없다. OD-3을 (A)로 정하면 호출 0번이 기준이다.

**AC-020** (REQ-020) — 위젯 시험
- Given 업무 스냅숏의 `outcome.summary`와 통화 글 줄에 서버 구간이 있음,
- When 대화의 업무 카드를 그리면,
- Then 결과 말풍선과 통화 글 줄에서 구간 자리만 칩이고 칩을 누르면 칩 시트가 열리며 복사 값은 `value`다. 요약에 13자리 이상 숫자가 있어 화면 가림으로 글이 바뀌면 그 말풍선에는 칩이 없다. 해석 원문 구간은 사용자 말풍선에 칩으로 보이고 대화 기록 저장소에는 구간이 없다(저장 레코드 검사). 서버 구간이 없으면 칩은 업무 카드 번호뿐이다(CHAT-005 시험 그대로).

## 서버 정보와 실패

**AC-021** (REQ-021)
- Given 시뮬레이터·KAT 설정(가짜 값),
- When `GET /v1/config`를 부르면,
- Then 시뮬레이터는 `mode: "practice"`, KAT은 `"live"`이고 `features`는 design §2.1 목록(키가 없으면 `entities`·`place_relevance` 빠짐)이다(`app.test.ts:455-491` 기대값 바뀜). 앱 `ServerInfo.fromJson`은 `mode`·`features`를 읽고 모르는 이름은 무시한다. `isPracticeServer`는 `mode: practice`면 참, `mode: live`면 `provider`와 상관없이 거짓, `mode`가 없으면 지금 규칙이다(기존 시험 `autopilot_test.dart:143-168` 그대로).

**AC-022** (REQ-022)
- Given 가짜 KAT 상태 알림과 시뮬레이터,
- When (a) 미디어 없이 `failed`+`busy` (b) 미디어 없이 `failed`+`no-answer` (c) 받은 뒤 미디어 없이 `completed` (d) 받지 않고 미디어 없이 `completed` (e) `provider.start` 예외 (f) 서버 재시작 복구 (g) 받았지만 대화 없음 (h) 실시간 과금 오류 (i) 시뮬레이터 번호 끝 `0486`·`0487`·`0488`,
- Then 업무 `failureCode`는 (a) `busy` (b) `no_answer` (c) `media_failed` (d) `dial_failed` (e) `dial_failed` (f) `interrupted` (g) `no_conversation` (h) `ai_failed` (i) `busy`·`no_answer`·`rejected`이고 `error` 문장은 지금 문장이다. 미디어 붙은 뒤의 다섯 상태 시험(`katProvider.test.ts:455-466`)은 문장 그대로 통과한다. 성공한 통화에는 `failureCode`가 없다.

**AC-023** (REQ-023) — 위젯 시험
- Given `failed`로 끝난 업무에 `failureCode: busy`와 요약,
- When 대화의 업무 카드를 그리면,
- Then 결과 표지 아래 "상대가 통화 중이었어요" 줄이 있고 결과 말풍선은 요약 그대로다. `failureCode: "weird"`는 "전화를 마치지 못했어요". `failureCode`가 없으면 줄이 없다(`chat_layout_test.dart:281`·`chat_task_card_test.dart:360` 그대로). 글자 2배·360폭에서 넘치지 않는다.

## 평가와 지운 규칙

**AC-024** (REQ-024)
- Given `server/eval/fixtures/` 다섯 파일(각 10행 이상, 해석은 사람·걸 시각 행 포함)과 `recorded/synthetic/`,
- When `npm --prefix server run eval -- --offline`을 돌리면,
- Then 네트워크 호출 없이(가짜 `fetch`가 불리지 않음) 작업별 맞은 수·필드별 틀린 수 표가 나오고 종료 코드 0이다. vitest가 같은 오프라인 실행과 채점 규칙(design §9)을 시험한다. `--live`는 키가 없는 제공자를 건너뛰고 그 사실만 적으며, 출력·저장 파일 어디에도 키 값과 요청 원문이 없다(시험은 가짜 `fetch`로 `--live` 경로를 돌려 확인). 응답 저장은 `recorded/<provider>-<model>/`에만 한다.

**AC-025** (REQ-025)
- Given run이 끝난 트리,
- When 다음을 확인하면: `grep -rn "approvalAmountFor\|isRegionWord\|_regionSuffixes\|_businessStems" packages app/lib` 0줄, `grep -n "placeQueryFor" server/src/services/callService.ts`가 규칙 해석기 경로 한 곳뿐, `HeuristicBrain`은 라우터 실패·키 없음·시험에서만 생성, `maskPhoneNumbers`·`findPhoneNumberInText`·`sanitizeApprovalComment`·`spokenApproveGate`·`autoDialReady`·`autoDialCountdown`·`maskCardNumbersForDisplay` 시험이 고치지 않고 통과,
- Then 모두 성립하고, 서버 `npm test`·`typecheck`, `kolbi_core` `dart test`·`dart analyze`, `kolbi_ui` `flutter test`, 앱 `flutter test`·`flutter analyze`(새 문제 없음)가 통과하며 `app/pubspec.yaml`·`server/package.json` 의존 목록이 바뀌지 않는다.
