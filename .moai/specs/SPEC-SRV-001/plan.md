# SPEC-SRV-001 실행 계획

서버를 먼저 끝내고(M1~M4), 그다음 앱(M5~M6)을 한다. 서버 변경은 모두 더하기라 서버만 들어간 상태에서도 지금 앱이 그대로 돈다(에픽 D-1). 시간 예측은 쓰지 않는다.

## §A 마일스톤

| M | 이름 | 범위(REQ) | 끝나는 조건 |
|---|---|---|---|
| M1 | 모델 계층 | REQ-001·002·003 | `ModelRouter`·제공자 셋·경로 설정, `AiBrain`, `OpenAiBrain`은 겉면. `openaiBrain.test.ts`가 고치지 않고 통과, 라우터·제공자 시험 통과, `/v1/config` `brain` 규칙 |
| M2 | 업무 만들기 경로 | REQ-004·006·007·008·022 | 같은 키 재생·거절·재시작 유지, `conditions`, Today 칸, 빠른 계획(OD-4), `failureCode`와 KAT 순서·시뮬레이터 실패 번호 |
| M3 | 해석·장소·승인·개체·서버 정보 | REQ-009·010·013·015·018·019·021 | 새 해석 필드, AI 경로 검색어, `judgeFirst`, 승인 세부 검사, 개체 구간(해석·요약·통화 글), `mode`·`features` |
| M4 | 평가 세트 | REQ-024 | 예시 파일 다섯, 합성 기록 응답, `npm run eval -- --offline`과 그 vitest |
| M5 | kolbi_core | REQ-005(저장소)·014·016(규칙 지우기)·017·020(순수 함수)·021·023(카드 모델)·025 | 모델 필드, `ServerInfo.has`, `ApiClient` 머리, `autoPickFor` 새 꼴, `approvalAmountFor` 지움, 관문 `needsButton`, `entitiesForText`, 실패 이유 줄 |
| M6 | 앱 화면과 회귀 | REQ-005·011·012·016·020·023 | 출입구 다시 보내기, 사람·걸 시각 분기, 금액·조건 칩, 개체 원천, 업무 카드 이유 줄, 계획 카드 키, 앱 전체 시험·분석, 연습 서버 웹 확인 |

차례: M1 → M2 → M3 → M4 → M5 → M6. M4는 M3의 프롬프트·스키마가 정해진 뒤에 한다. M5는 M3의 응답 모양에 기댄다.

### §A.1 서버 확인 방법(에픽 D-11)

- 소유자의 개발 서버(기본 체크아웃 `tsx watch`)는 실제 통화에 쓰이므로 건드리지 않는다. 작업 트리에서 따로 띄운다: `cd wt-srv-001/server && PORT=8899 HOST=127.0.0.1 CALL_PROVIDER=simulated DATA_FILE=<스크래치>/tasks.json npx tsx src/index.ts`. `npm run dev`는 `--env-file-if-exists=.env`라 쓰지 않는다(작업 트리에 `.env`가 없어도 습관으로 피함). 키를 넣지 않아 규칙 해석기로 돈다.
- 모델 계층의 실제 호출은 run에서 하지 않는다. 소유자가 `--live` 평가로 한다.

### §A.2 결정 기본값

OD-1은 run 시작 전에 오케스트레이터가 소유자에게 확인한다. 나머지 OD는 답이 없으면 권장값으로 하고, 소유자가 다른 값을 고르면 해당 마일스톤 전에 문서를 고친다.

## §B 파일 목록

### §B.1 서버 — 새 파일 (소스 13, 시험 11, 평가 자료 10)

| 파일 | 내용 |
|---|---|
| `server/src/brain/models/types.ts` | `ModelTask`·`ProviderName`·`TextModel`·`Completion`·`FailureReason`·`TaskRoute` |
| `server/src/brain/models/openaiText.ts` | `openaiBrain.ts:212-252`의 요청을 옮김 |
| `server/src/brain/models/anthropicText.ts` | messages API |
| `server/src/brain/models/geminiText.ts` | generateContent |
| `server/src/brain/models/router.ts` | 경로 실행, 제한 시간, 대신 쓸 제공자, 로그 |
| `server/src/brain/models/routes.ts` | `AI_ROUTE_*`·`AI_TIMEOUT_*` 해석 |
| `server/src/brain/models/eval.ts` | 채점 |
| `server/src/brain/aiBrain.ts` | 라우터 위의 `CallBrain`(해석·계획·요약·개체·관련성) |
| `server/src/domain/entities.ts` | `phoneSpans`·`locateMentions`·값 정리 |
| `server/src/domain/approvalDetails.ts` | `kind`·`amountAppearsIn`·`options` 정리 |
| `server/src/domain/idempotency.ts` | 키 꼴, 지문, 24시간 판단, 조건 꼬리 떼기 |
| `server/src/domain/seoulTime.ts` | 서울 날짜·요일·시각 글, 오프셋 ISO |
| `server/scripts/eval.ts` | `--offline`·`--live` 실행기 |
| `server/src/brain/models/*.test.ts`(라우터·제공자 셋·경로·채점), `server/src/domain/{entities,approvalDetails,idempotency,seoulTime}.test.ts`, `server/src/http/idempotency.test.ts` | 시험 |
| `server/eval/fixtures/*.jsonl`(5), `server/eval/recorded/synthetic/*.jsonl`(5) | 평가 자료 |

### §B.2 서버 — 고치는 파일 (19)

`config.ts`(새 키), `container.ts`(라우터·`AiBrain`·`placeJudge` 연결), `index.ts`(시작 로그에 경로 목록), `http/app.ts`(config·tasks·places), `http/schemas.ts`(`conditions`·`judgeFirst`), `domain/types.ts`(새 선택 필드), `domain/intake.ts`(번호 위치 내보내기), `brain/types.ts`, `brain/openaiBrain.ts`(겉면), `brain/heuristicBrain.ts`(새 기본값), `brain/prompts.ts`(Today·Conditions·해석 새 키·요약 mentions·개체·관련성 프롬프트), `services/callService.ts`, `providers/types.ts`(`requestApproval` 두 번째 인자, `EndOptions.failureCode`), `providers/realtimeBridge.ts`(도구 정의·인자·`ai_failed`), `providers/realtimeEvents.ts`(`ApprovalToolArgs`), `providers/simulatedProvider.ts`(실패 번호), `providers/kat/katProvider.ts`(순서·코드), `package.json`(`"eval"` 스크립트만, 의존 없음), `architecture.test.ts`(새 규칙 더하기: `brain/models/`는 services·store·providers를 가져오지 않음).


### §B.3 kolbi_core — 고치는 파일 (11) · 새 파일 (2)

고침: `lib/src/models/call_models.dart`(ServerInfo `mode`·`features`·`has`, CallTask `conditions`·`failureCode`, ApprovalRequest `kind`·`amountWon`·`options`, CallOutcome·TranscriptEntry `entities`, NewCallRequest `conditions`·`idempotencyKey`), `models/intake_models.dart`(`targetKind`·`placeQuerySource`·`nearby`·`callAt`·`entities`, `PlanDraft.fromTask`의 조건), `models/place_models.dart`(`firstRelevance`, `PlaceSearchStart.targetKind`), `network/api_client.dart`(`post(…, headers:)`), `data/calls_repository.dart`(키 머리), `data/places_repository.dart`(`judgeFirst`), `autopilot/autopilot.dart`(지역 규칙 지움, 새 `autoPickFor`, `isPracticeServer`의 `mode`), `places/place_intent.dart`(서버 `nearby`·`targetKind`), `chat/chat_approval.dart`(금액 읽기 지움, `needsButton`), `chat/chat_layout.dart`(`failureText`), `lib/kolbi_core.dart`(내보내기).
새: `lib/src/chat/chat_entity_source.dart`(`entitiesForText`), `lib/src/models/entity_json.dart`(서버 구간 → `ChatEntity` 읽기).

### §B.4 app — 고치는 파일 (9)

`lib/features/calls/presentation/chat/chat_call_start.dart`, `.../chat/chat_approval_card.dart`, `.../widgets/approval_card.dart`(조건 칩 자리), `.../chat/task_status_card.dart`(이유 줄), `.../plan_card_screen.dart`(키·다시 보내기·조건), `lib/features/assistant/assistant_screen.dart`(분기, 말 승인 `kind`, 해석 구간 표), `lib/shell/chat_cards.dart`(개체 원천), `lib/features/places/chat/place_candidates_card.dart`(`judgeFirst`·새 결과), `lib/features/places/place_search_controller.dart`(관련성 전달).

### §B.5 합계

새 파일: 서버 소스 13 + 시험 11 + 평가 자료 10, kolbi_core 2 + 시험 2(`chat_entity_source_test.dart`, `server_info_test.dart`), app 시험 1(`srv_features_test.dart`). 고치는 파일: 서버 19, kolbi_core 11, app 9, 시험 파일(§D). 새 의존 패키지: 없음(서버·앱 모두).

## §C 지키는 것 (PRESERVE)

- `server/src/places/**`(구조 시험), `server/src/routines/**`, `server/src/store/taskStore.ts`(파일 형식 그대로, 새 필드는 업무 객체에만), `server/src/shutdown*.ts`.
- 결정적 관문(§2.2 of spec): `domain/intake.ts`의 가리기·번호 찾기 동작, `domain/approvalComment.ts`, `domain/phone.ts`, 승인 만료 = 거절, 카운트다운 상수, `autoDialReady` 본문, `.create(` 출입구 자리, 대화 기록 가리기.
- `/v1` 기존 필드의 이름·뜻·상태 코드, WebSocket 스냅숏 병합(`version`).
- 프롬프트의 기존 규칙 문장(`prompts.test.ts`가 정규식으로 봄): 규칙 1~7 본문은 바꾸지 않고 칸을 더하기만 한다.
- 손대지 않는 앱 영역: `app/lib/features/routines/**`, 첨부·연결 시트(CHAT-005), `chat_commands.dart`·`chatApprovalCommandFor`·`reminder_intent.dart`(SRV-002 몫).
- 만지지 않는 파일: `server/.env`(읽지도 않음), 기본 체크아웃, 다른 SPEC 폴더, `.moai/state/**`.
- 서식은 고친 Dart 파일에만 `dart format`(저장소 전체 금지).

## §D 바뀌는 기존 시험

### §D.1 서버(vitest)

| 파일:줄 | 지금 | 바뀜 | 이유 |
|---|---|---|---|
| `src/http/app.test.ts:455-491`(셋) | `/v1/config`를 `{provider, brain, realCalls}`로 `toEqual` | `mode`·`features`를 더한 기대값 | REQ-021 |
| `src/providers/kat/katProvider.test.ts:441-445` (c) | 미디어 전 `completed` → 미디어 문장 | 받은 적 있는 경우(가짜 업무 `connectedAt`)에만 미디어 문장 + `failureCode: "media_failed"`, 받은 적 없으면 `dial_failed` 새 행 | REQ-022, R9 |
| `src/providers/kat/katProvider.test.ts:455-466` (e) | 다섯 상태 → 문장 | 문장 그대로 + 코드 단언 더하기, 미디어 없이도 같은 결과 행 더하기 | REQ-022 |
| `src/services/callService.test.ts:762-793` (AC-014 자동 시작) | AI 계획이 끝난 뒤 걸림 | 규칙 계획으로 바로 걸림, AI 계획은 울리는 동안 교체 | REQ-008, OD-4 (A) |
| `src/services/callService.test.ts:794-877` (AC-015 막힌 자동 시작 넷) | 막는 시점이 "계획 끝" | 같은 막힘 기록을 규칙 계획 직후 시점으로 다시 맞춤(`gatedBrain` 대신 가짜 제공자·저장소 시점) | REQ-008 |
| `src/services/callService.test.ts:879-943` (AC-016 범위) | 계획 중 취소·계획 실패면 걸지 않음 | (1) 만들기와 같은 차례에서 이미 걸림 → 취소는 걸린 뒤 끊기로, (2) AI 계획 실패는 통화에 영향 없음 | REQ-008 |
| `src/brain/openaiBrain.test.ts` | — | 바뀌지 않음(겉면이 지금 생성자·로그 모양을 지킴). 바뀌면 run이 멈추고 보고 | REQ-001·002 |
| `src/providers/realtimeBridge.test.ts:99-112`, `:155-181`, `:277-280` | 도구 이름 둘, 인자 하나 호출 | 바뀌지 않음(세부가 없으면 인자 하나) | REQ-015 |
| `src/http/places.test.ts:311-341` | 규칙 해석기 경로의 검색어 | 바뀌지 않음(규칙 경로 그대로) | REQ-010 |

OD-4를 (B)·(C)로 정하면 AC-014~016 행의 바뀜 범위가 달라진다(B는 계획 기다림이 남아 거의 그대로, C는 AI 계획 교체 단언이 빠짐).

### §D.2 kolbi_core(dart test)

| 파일:줄 | 바뀜 | 이유 |
|---|---|---|
| `test/autopilot_test.dart:179-206` 지역 낱말 표 | 지움(함수 지움) | REQ-014, REQ-025 |
| `test/autopilot_test.dart:208-463` 자동 고르기 표 | 서버 `firstRelevance`·`targetKind`·`nearby` 기준 표로 다시 씀(관문 0~2·5·6 행은 유지) | REQ-014 |
| `test/chat_approval_rules_test.dart:317-370` 금액 읽기 묶음 | `approvalAmountFor` 행 지움, `approvalAmountLabel` 행(`:359-363`)은 유지 | REQ-016 |
| `test/chat_approval_rules_test.dart:276-315` 말 승인 관문 | 바뀌지 않음 + `needsButton` 행 더하기 | REQ-017 |
| `test/chat_layout_test.dart:281` 실패 틀 문장 | 바뀌지 않음 + 이유 줄 행 더하기 | REQ-023 |

### §D.3 app(flutter test)

| 파일:줄 | 바뀜 | 이유 |
|---|---|---|
| `test/plan_card_test.dart:181-189` `toJson` 전체 비교 | `'conditions': ['8시도 괜찮음']` 한 줄 더함 | REQ-006 |
| `test/chat_approval_test.dart:1286-1320`, `:1906` 금액 칩 | 시험용 승인 도우미가 `amountWon`을 실음(질문은 그대로). "두 금액이면 칩 없음" 행은 "amountWon 없으면 칩 없음"으로 | REQ-016 |
| `test/chat_countdown_test.dart:407-420`(`kakao` 도우미), `:1608-1963` 장소 경로 묶음 | 자동 고르기를 기대하는 행은 가짜 결과에 `firstRelevance: relevant`와 서버 정보에 `place_relevance`를 실음, 규칙 때문에 목록이던 행은 `not_relevant`로 | REQ-014 |
| `test/autopilot_test.dart:236-249`(`kakao` 도우미)와 그 사용처 | 위와 같음 | REQ-014 |
| `test/support/fakes.dart`, `test/support/fake_places_repository.dart` | 가짜 `search`가 `judgeFirst`를 받고 기록, 가짜 서버 정보를 바꿀 수 있게 | REQ-005·013 |
| `test/chat_test.dart:1053-1075`, `test/chat_countdown_test.dart:904-925`, `test/plan_card_test.dart:254` 응답 없음 | 바뀌지 않음(가짜 서버 정보에 `idempotency` 없음). 새 시험이 `idempotency`가 있을 때를 봄 | REQ-005 |
| `test/chat_test.dart:806-816` `.create(` 출입구 | 바뀌지 않음 | §C |

### §D.4 시험 수

새 시험만 더하고, 지운 시험은 위 표의 행뿐이다. run은 각 마일스톤 끝에 기준선 대비 수를 적는다(서버 469·kolbi_core +323·kolbi_ui +92·앱 +441는 기록값, M1 첫 단계에서 다시 잼).

## §E 위험

| ID | 위험 | 대응 |
|---|---|---|
| R1 | 개발 서버 충돌(D-11): 기본 체크아웃으로 병합하면 `tsx watch`가 다시 켜져 진행 중 실제 통화가 끊김 | run은 작업 트리와 따로 띄운 시뮬레이터 서버만 씀. 병합(PR 머지 뒤 기본 체크아웃 갱신) 때는 오케스트레이터가 소유자와 시각을 맞춤 |
| R2 | 실제 통화 서버의 동작 변화: 빠른 계획(OD-4)·승인 도구 정의·KAT 순서가 실제 통화에 바로 영향 | 모두 시뮬레이터·가짜 제공자 시험으로 덮고, 병합 뒤 첫 실제 통화는 소유자가 연습 번호 아닌 아는 번호로 확인(sync 항목) |
| R3 | 비용 증가(12 R-21): 대신 쓸 제공자 재시도, 관련성, 통화 글 개체 | 새 호출은 셋뿐(§4 of spec). 관련성은 자동 진행 첫 검색에만, 짧은 예산. 통화 글 개체는 OD-3. 시작 로그에 작업별 경로를 남겨 소유자가 비용을 볼 수 있게 함. 평가 `--live`가 토큰 수를 냄 |
| R4 | 제공자 응답 꼴 차이(Anthropic JSON, Gemini 안전 차단 등) | 제공자별 파서 시험(기록된 꼴), 스키마 불일치는 다음 제공자로, 기본 경로는 OpenAI 하나(OD-2) |
| R5 | AI 분류 흔들림: `targetKind`·`callAt`·관련성이 틀리면 잘못 걸거나 막음 | 틀리는 방향을 늘 안전한 쪽으로: 관련성 `unknown`이면 목록, `callAt`이면 자동 막음, 사람이면 묻기. 평가 세트로 바꾸기 전후 비교 |
| R6 | 개체 위치 어긋남(가림·잘림) | 정확히 같은 글에만 구간, `chatEntitiesFor`가 다시 다듬음 |
| R7 | 같은 키 재생이 다른 요청을 삼킴 | 지문 비교로 422, 키는 시작 누름마다 새로 |
| R8 | KAT 받지 않은 전화 알림 꼴을 모름(R9) | 상태 먼저 판단으로 어느 꼴이든 맞게, 소유자 실제 통화 확인을 sync 항목으로 |
| R9 | INTAKE-001 자동 시작 시험의 시점 가정이 바뀜(§D.1) | OD-4 결정 전 run 시작하지 않음(권장 (A)면 표대로) |
| R10 | 웹 CORS가 `Idempotency-Key`를 막음 | M2에서 사전 요청 확인, 필요하면 `allowedHeaders` 더함 |

## §F 실행 방식

- Tier L, 마일스톤 6, 파일 40개 이상, 서버·앱 두 영역이라 오케스트레이터 판단으로 `manager-lead` 또는 `serial`(마일스톤마다 `manager-develop`). 같은 파일을 두 작업이 동시에 쓰지 않는다.
- 커밋: 마일스톤마다 `feat(SPEC-SRV-001): M{N} …`, `--no-verify` 금지, 경로를 밝혀 스테이징.
- 확인 명령: `npm --prefix server ci`, `npm --prefix server test`, `npm --prefix server run typecheck`, `cd packages/kolbi_core && dart test && dart analyze`, `cd packages/kolbi_ui && flutter test`, `cd app && flutter test && flutter analyze`. Flutter는 `flutter pub get --offline`부터.

## §G sync 때 고칠 문서

`docs/product/12_IMPLEMENTATION_PLAN.md` §1 표(SRV-001 행)·§1.2 표 SRV-001 행 처리 표시·§5 기본 모델 줄, `10_PRODUCT_PLAN.md` F-APPR-04 비고(금액은 통화 모델 값), 에픽 overview SRV-001 행, SPEC-CHAT-001·CHAT-002·AUTOPILOT-001·PLACE-001·INTAKE-001의 바뀐 원칙(spec §6)은 각 SPEC에 "SRV-001에서 바뀜" 한 줄, `server/README`가 있으면 새 설정 키 이름.
