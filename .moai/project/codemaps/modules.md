# 콜비 — 모듈별 책임과 공개 인터페이스

파일 배치 표는 `structure.md`에 있다. 여기서는 각 모듈이 밖으로 내놓는 것과 누가 그것을 가져다 쓰는지를 import 문으로 확인해 적는다. 「사용처」에는 테스트 파일을 넣지 않았다.

## 서버 (`server/src/`)

### `domain/`

| 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|
| `types.ts` | `Language`, `TaskStatus`, `Speaker`, `TranscriptEntry`, `CallPlan`, `ApprovalStatus`, `ApprovalDecisionReason`, `ApprovalDecision`, `ApprovalRequest`, `OutcomeResult`, `CallOutcome`, `CallTaskInput`, `CallTask`, `ACTIVE_CALL_STATUSES`, `TERMINAL_STATUSES`, `isActiveCall`, `isTerminal` | `services`, `brain`, `providers`, `store`, `events` |
| `stateMachine.ts` | `canTransition`, `assertTransition`, `InvalidTransitionError` | `services/callService.ts`(`assertTransition`), `http/app.ts`(`InvalidTransitionError`로 409 매핑) |
| `phone.ts` | `normalizePhoneNumber`, `isBlockedNumber`, `checkTargetNumber`, `maskPhoneNumber` | `services/callService.ts`(정규화·차단 강제), `providers/kat/katProvider.ts`(로그 마스킹), `places/placeSearch.ts`(후보 번호 판정, SPEC-PLACE-001) |
| `placeQuery.ts` | `placeQueryFor(text, targetName)`(결정적 검색어 규칙, 없으면 `null`), `cleanPlaceQuery(value)`(번호 지움·`근처`/`주변` 빼기·30자) (SPEC-PLACE-001 0.2.0) | `services/callService.ts`(`draftIntake` 후처리와 대체) |
| `scenario.ts` | `Scenario`, `detectScenario`, `SCENARIO_TEMPLATES` (SPEC-ARCH-001에서 `brain/`에서 이동) | `brain/heuristicBrain.ts`, `providers/simulatedProvider.ts` |
| `approvalComment.ts` | `SENSITIVE_PLACEHOLDER`, `sanitizeApprovalComment` (SPEC-APPROVAL-001) | `services/callService.ts`, `brain/prompts.ts`(규칙 7 문구의 자리표시) |
| `intake.ts` | `PHONE_PLACEHOLDER`, `maskPhoneNumbers`, `TextNumber`, `findPhoneNumberInText`, `normalizeName`, `stripPhoneNumbers`, `answeredHistory`, `findKnownName`, `findHistoryNumber` (SPEC-INTAKE-001) | `services/callService.ts`, `brain/heuristicBrain.ts`(`PHONE_PLACEHOLDER`) |

다른 모듈에 의존하지 않는 최하위 계층이다.

### `brain/`

책임: 통화 전 계획 작성과 통화 후 요약. 실시간 대화는 맡지 않는다(`types.ts` 주석).

| 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|
| `types.ts` | `interface CallBrain { name; createPlan(input); summarize(task); draftIntake?(maskedText, language) }` — `draftIntake`는 선택(없으면 서비스가 결정적 규칙을 씀). 접수 내용 `IntakeContent`의 선택 필드 `placeQuery`는 `domain/types.ts`에 있다(SPEC-PLACE-001 0.2.0) | `services/callService.ts`, `container.ts` |
| `openaiBrain.ts` | `class OpenAiBrain` (Chat Completions, `response_format: json_object`), `OpenAiBrainOptions`(`intakeTimeoutMs`), `LLM_TIMEOUT_MS`(30 s), `INTAKE_LLM_TIMEOUT_MS`(15 s), `SUMMARY_TIMEZONE`. LLM 호출이 실패하면 내부의 `HeuristicBrain`으로 대체한다(`completeJson`의 `fallback`). 요약 결과의 선택 필드 `appointment`는 확정된 일정만 남긴다(SPEC-FOLLOWUP-001). 접수 스키마의 `placeQuery`는 `z.string().max(100).optional().catch(undefined)`로 관대하게 읽고 값이 있을 때만 결과에 넣는다(틀린 값이어도 휴리스틱으로 떨어지지 않음, SPEC-PLACE-001 0.2.0) | `container.ts` |
| `heuristicBrain.ts` | `class HeuristicBrain`, `isFiller` | `container.ts`, `openaiBrain.ts` |
| `prompts.ts` | `openingLine`, `buildAgentInstructions`(Hard rule 7: `user_comment` 따르기), `PLAN_SYSTEM_PROMPT`, `INTAKE_SYSTEM_PROMPT`(SPEC-PLACE-001부터 `placeQuery` 키: 장소 이름·분류만, 날짜·시각·요청 낱말·`근처` 빼기), `SUMMARY_SYSTEM_PROMPT` | `heuristicBrain.ts`, `openaiBrain.ts`, `providers/realtimeBridge.ts` |

### `providers/`

책임: 발신과 오디오. 상태·저장은 `CallSession`을 통해 `CallService`에 맡긴다.

| 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|
| `types.ts` | `EndOptions`, `CallSession`(`taskId`, `task()`, `signal`, `markRinging`, `markConnected`, `appendTranscript`, `requestApproval`, `end`), `CallProvider`(`name: "simulated" \| "kat"`, `start`, `hangup`) | `services/callService.ts`, `container.ts`, 각 제공자 |
| `simulatedProvider.ts` | `class SimulatedCallProvider(speed)` — 시나리오 템플릿으로 통화를 재생하고 승인 단계에서 `requestApproval`을 호출 | `container.ts` |
| `realtimeBridge.ts` | `RealtimeOptions`, `bridgeToRealtime(params)` — OpenAI Realtime WebSocket 연결, `request_user_approval`·`end_call` 도구 처리 | `providers/kat/katProvider.ts` |
| `realtimeEvents.ts` | `parseRealtimeEvent`, `ApprovalToolArgs` (OpenAI Realtime 이벤트 zod 검증) | `realtimeBridge.ts` |
| `kat/katProvider.ts` | `KatOptions`, `toKatPhoneNumber`, `katTimeLimitSec`, `class KatCallProvider`(`start`, `hangup`, `routes`, `handleStatusWebhook`, `attachMediaStream`) | `container.ts` (`http/app.ts`는 `ProviderRoutes`로만 접근) |
| `kat/webhook.ts` | `verifyKatHttpSignature`, `verifyKatStreamSignature` | `kat/katProvider.ts` |
| `kat/schemas.ts` | `CreateCallResponse`, `ApiErrorBody`, `StatusWebhook`, `StartFrame`, `parseMediaStreamFrame` | `kat/katProvider.ts`, `realtimeBridge.ts` |

### `services/callService.ts`

책임: 작업 생명주기 전체(생성, 비동기 계획, 계획 승인, 발신, 통화 중 승인, 취소, 삭제, 요약, 상한 적용, 재시작 복구).

공개 인터페이스: `class CallService`(`recoverInterruptedTasks`, `list`, `get`, `create`(선택 `{ autoStart }`), `draftIntake`, `approvePlan`, `cancel`, `respondToApproval`, `delete`), `ServiceError(statusCode, code, message)`, `CallServiceOptions`, `ApprovalResponseInput`.

사용처: `container.ts`(생성), `http/app.ts`(호출, `ServiceError` 매핑), `index.ts`(`recoverInterruptedTasks`).

### `store/taskStore.ts`

공개 인터페이스: `interface TaskStore { list; get; save; delete; flush }`, `InMemoryTaskStore`, `JsonFileTaskStore.open(path)`.

사용처: `index.ts`(`JsonFileTaskStore`), `container.ts`·`callService.ts`(`TaskStore` 타입). `InMemoryTaskStore`는 테스트(`http/app.test.ts`)가 쓴다.

### `events/eventBus.ts`

공개 인터페이스: `ServerEvent`(`task.updated` | `task.deleted` | SPEC-ROUTINE-001의 `routine.updated` | `routine.deleted`), `class EventBus { publish; subscribe → unsubscribe }`.

사용처: `container.ts`(생성), `callService.ts`·`routines/routineService.ts`(발행), `http/app.ts`(`/v1/stream` 구독, 반복 이벤트도 그대로 전달).

### `http/`

| 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|
| `app.ts` | `AppDeps`, `buildApp(deps)` | `index.ts`, `app.test.ts` |
| `schemas.ts` | `CreateTaskBody`, `ApprovePlanBody`, `ApprovalDecisionBody`, `TaskParams`, `ApprovalParams`, `PlaceSearchBody`, `RoutineInputBody`·`RoutinePatchBody`·`RoutineParams`(SPEC-ROUTINE-001, `routines/openUrl.ts`의 `checkOpenUrl`을 씀) (zod) | `app.ts` |

`AppDeps`에 SPEC-PLACE-001이 `places?: PlaceSearch | null`(없으면 `/v1/places/search`가 503)과 시험용 로그 스트림 옵션을 더했다. 스트림은 운영 serializer와 `info` 수준 위에 더하기만 한다. SPEC-ROUTINE-001이 `routines?: RoutineService`를 더했고, 없으면 `/v1/routines` 경로를 등록하지 않는다(404, 옛 서버와 같음). `app.ts`는 `RoutineService`(타입)와 `RoutineError`만 알고 구체 저장소는 모른다.

### `places/` (SPEC-PLACE-001)

책임: 장소 후보 검색과 후보 번호 판정. 상태를 갖지 않고 결과를 저장·캐시·로그하지 않는다(에픽 D-8). `store`·`brain`·`services`를 가져오지 않으며 가져오는 것은 `domain/phone.ts`, `logger.ts`(타입), `zod`뿐이다(`architecture.test.ts` "places module stays stateless and out of store, brain and services").

| 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|
| `types.ts` | `PlaceQuery`(`keyword`, 반올림된 `near?`, `radiusM`, `limit`), `ProviderPlace`, `PlaceSearchProvider`(`name: "kakao" \| "simulated"`, `search(query, signal)`), `PhoneCheck`(`ok`·`invalid`·`blocked`·`missing`), `PlaceCandidate`, `PlaceSearchFailure`(`timeout`·`network`·`status`·`format`·`unexpected`), `PlaceSearchError(kind, status?)`(원인·메시지·응답 본문을 담지 않음) | `placeSearch.ts`, 두 제공자, `http/app.ts`(`PlaceSearchError` → 502) |
| `placeSearch.ts` | `PlaceSearchRequest`, `PlaceSearchResult`(`source`, `places`), `PlaceSearch`(`source`, `search`), `createPlaceSearch(provider, {timeoutMs})` — 5곳·2,000m, 좌표 소수 셋째 자리 반올림, `AbortController`+`Promise.race` 시간 제한(기본 5초), 번호는 `checkTargetNumber`로 판정(결과를 자르지 않음, 상한은 제공자의 `limit`) | `container.ts`, `http/app.ts`(타입) |
| `kakaoLocalPlaceSearch.ts` | `KakaoLocalOptions`(`apiKey`, `baseUrl?`, 주입 `fetch?`, `logger`), `KakaoLocalPlaceSearch` — 키워드 검색 요청, zod 응답 스키마, 상태 코드·형식 오류를 `PlaceSearchError` 종류로(401·403은 로그의 `status`로 구분) | `container.ts` |
| `simulatedPlaceSearch.ts` | `SimulatedPlaceSearch` — 연습용 후보 5곳, 결정적, 네트워크 없음 | `container.ts` |

### `routines/` (SPEC-ROUTINE-001)

책임: 반복 알림 정의의 검증·저장·변경과 이벤트 발행. 알림 자체는 앱이 기기에 예약하며 서버는 시각을 계산하지 않는다. 가져오는 것은 `events/eventBus.ts`(타입), `logger.ts`, `zod`, Node 내장뿐이고 `providers`·`brain`·`services`·`places`는 가져오지 않는다(`architecture.test.ts` "routines module stays out of providers, brain, services and places"). 제목·주소는 로그에 쓰지 않는다.

| 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|
| `types.ts` | `RoutineFreq`, `RoutineSchedule`, `Routine`, `RoutineInput`, `RoutinePatch`, `MAX_ROUTINES`(10), `RoutineError(statusCode, code, message)` | 모듈 안, `events/eventBus.ts`(타입), `http/app.ts`(`RoutineError` → 상태) |
| `openUrl.ts` | `checkOpenUrl(value)` — `https://` 사이트와 거절 목록 밖의 `scheme://` 앱 주소만, 빈 값은 `null`, 예외 없음(공유 29줄 표) | `http/schemas.ts` |
| `routineStore.ts` | `RoutineStoreFs`(주입 가능한 파일 함수), `RoutineStore{initial, save}`, `InMemoryRoutineStore`, `JsonFileRoutineStore.open(path, {fs?, logger?})` — 바로 쓰기(임시 파일 + `rename`), 깨진 JSON은 기동 실패, 모양 틀린 항목은 `{skipped}`만 경고, 쓰기 실패는 `{path, code}`만 | `container.ts`(`InMemoryRoutineStore` 기본값), `index.ts`(`JsonFileRoutineStore`) |
| `routineService.ts` | `RoutineService(store, bus, {now?})`: `list`, `create`, `update`, `pause`, `resume`, `delete` — Promise 사슬 하나로 직렬화, 저장 성공 뒤에만 메모리 교체·발행, 바뀐 것이 없으면 판·이벤트 없음, 409 `routine_limit`·404 `routine_not_found`·500 `routine_save_failed` | `container.ts`, `http/app.ts`(타입) |

### 최상위 파일

| 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|
| `config.ts` | `AppConfig`(env 필드 + `provider`, `llm`; SPEC-PLACE-001에서 `KAKAO_REST_API_KEY`·`KAKAO_LOCAL_BASE_URL`; SPEC-ROUTINE-001에서 `ROUTINES_FILE`과 계산된 `routinesFile`, `DATA_FILE`과 같으면 예외), `loadConfig(env)` | `index.ts`, `container.ts`, `http/app.ts`(타입) |
| `container.ts` | `Container { calls; bus; providerRoutes?; realCalls; places?; routines }`, `createContainer(config, store, log, routineStore = new InMemoryRoutineStore())` — 장소 제공자 선택(키 → 카카오, 키 없음 + 시뮬레이션 → 연습용, 키 없음 + 실제 통화 → 없음), 같은 `EventBus`로 `RoutineService` 조립(SPEC-ROUTINE-001) | `index.ts` |
| `logger.ts` | `Logger` 인터페이스, `logger` | `index.ts`, `container.ts` |
| `index.ts` | 없음(진입점) | — |

### SPEC-SRV-001 추가분(서버, 2026-12-02)

`CallBrain`(`brain/types.ts`)의 `name`이 `"ai" | "openai" | "heuristic"`이 되고 선택 메서드 `extractEntities?(task)`·`judgePlace?(input)`가 더해졌다. 새 패키지는 없다.

| 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|
| `brain/models/types.ts` | `MODEL_TASKS`(`intake`·`plan`·`summarize`·`entities`·`relevance`), `ModelTask`, `PROVIDER_NAMES`, `ProviderName`, `FailureReason`, `Completion`, `CompletionRequest`(선택 `onUsage`), `TextModel`, `RouteStep`, `TaskRoute`, `RouteSpec`, `ModelLogger` | 모델 계층 전체, `config.ts` |
| `brain/models/openaiText.ts`·`anthropicText.ts`·`geminiText.ts` | `TextModel` 구현 셋(`completeJson`, 예외 없이 `Completion`을 돌려줌, 키는 요청 머리에만) | `routes.ts` `createTextModel` |
| `brain/models/routes.ts` | `TASK_TIMEOUTS`, `parseRouteValue`, `resolveRouteSpecs`(키 없는 제공자 뺌), `createTextModel`, `taskRoute`, `buildRoutes` | `config.ts`, `container.ts`, `evalCli.ts` |
| `brain/models/router.ts` | `ModelRouter`(`has`, `describe`, `run`: 차례대로 부르고 실패 종류만 로그) | `container.ts`, `aiBrain.ts` |
| `brain/models/eval.ts`·`evalCli.ts` | `EVAL_TASKS`(`intake`·`entities`·`relevance`·`approval`·`summarize`), `RecordedModel`, `scoreTask`, `runOffline`, `runLive`, `formatScores`, `APPROVAL_EVAL_PROMPT`, CLI `main` | `npm run eval`, `eval.test.ts` |
| `brain/aiBrain.ts` | `AiBrain`(라우터 위 `CallBrain`: 해석·계획·요약·`extractEntities`·`judgePlace`, 실패하면 `HeuristicBrain`) | `container.ts`, `openaiBrain.ts`(`OpenAiBrain extends AiBrain`) |
| `domain/idempotency.ts` | `IDEMPOTENCY_WINDOW_MS`(24시간), `isValidIdempotencyKey`, `requestFingerprint`, `withinIdempotencyWindow`, `stripConditionsTail` | `http/app.ts`, `services/callService.ts` |
| `domain/approvalDetails.ts` | `amountAppearsIn`, `checkApprovalDetails`(필드마다 따로 검사) | `services/callService.ts`, `eval.ts` |
| `domain/entities.ts` | `phoneSpans`, `locateMentions`, `entitySpans` | `services/callService.ts`, `aiBrain.ts` |
| `domain/seoulTime.ts` | `seoulIso`, `seoulTodayLine`, `usableCallAt` | `brain/prompts.ts`, `services/callService.ts`, `aiBrain.ts` |
| `domain/types.ts` 더한 것 | `EntitySpan`, `Mention`, `ApprovalKind`, `ApprovalDetails`, `FailureCode`, `TargetKind`, `PlaceRelevance`, `PlaceJudgeInput`; `CallTask`의 `conditions`·`failureCode`·내부 `idempotencyKey`·`requestFingerprint`, `ApprovalRequest`의 `kind`·`amountWon`·`options`, `IntakeResult`의 새 필드 여섯, `TranscriptEntry`·`CallOutcome`의 `entities` | 서버 전체 |
| `services/callService.ts` 더한 것 | `createOnce(input, {autoStart, idempotency})`(같은 키 다시 주기, 다른 본문 422 `idempotency_key_reused`), 빠른 계획, `failureCode` 기록, 요약 뒤 통화 글 줄 개체 구간 | `http/app.ts` |
| `http/app.ts`·`schemas.ts` 더한 것 | `/v1/config`의 `intakeRoute`·`mode`·`features`, `POST /v1/tasks`의 `Idempotency-Key`와 `idempotent-replayed`, `PlaceSearchBody.judgeFirst` → `firstRelevance`, `CreateTaskBody.conditions`, `AppDeps.placeJudge`·`entitiesEnabled`·`intakeRoute` | `index.ts` |
| `providers/` 더한 것 | `request_user_approval` 도구 인자 `kind`·`amountWon`·`options`(`realtimeEvents.ts` `ApprovalToolArgs`), KAT 상태 순서로 `failureCode`, 시뮬레이터 끝 번호 `0486`·`0487`·`0488` 실패와 예약 시나리오 승인 세부(`domain/scenario.ts`) | `callService.ts` |

### SPEC-SCHED-001 추가분(서버, 2026-12-02)

예약 전화와 사람 상대. 새 패키지는 없다.

| 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|
| `domain/schedule.ts` | `SCHEDULE_MIN_LEAD_MS`(1분), `SCHEDULE_HORIZON_MS`(30일), `SCHEDULE_LATE_WINDOW_MS`(10분), `MAX_PENDING_SCHEDULED`(20), `SCHEDULER_TICK_MS`(15초), `validCallAt(raw, now)`(오프셋 있는 ISO, 달력 왕복, 범위), `DueDecision`, `dueDecision(callAt, now)` | `services/callService.ts`, `services/scheduler.ts` |
| `services/scheduler.ts` | `ScheduleRunner(calls, log, {tickMs?, setInterval?, clearInterval?})`: `start`(곧바로 한 번 + 주기), `stop`(종료 단계 0), `tick`(겹치면 건너뜀); `schedulerStartInfo(enabled, calls)` | `index.ts`, `shutdown.ts` |
| `services/callService.ts` 더한 것 | `create(input, {autoStart, callAt})`(`invalid_call_at` 400, `too_many_scheduled` 429), `countScheduled`, `flushStore`, `reschedule(id, callAt)`, `scheduledIds`, `fireScheduled(id) → ScheduleOutcome{event, lateMs, code?}`, 내부 `starting` 집합·`failSchedule`·`returnToSchedule`, 재시작 복구의 예약 보존 | `http/app.ts`, `services/scheduler.ts` |
| `domain/types.ts`·`stateMachine.ts` 더한 것 | `TaskStatus` `scheduled`, `CallTask.callAt`·`targetKind`, `FailureCode` `missed`·`schedule_blocked`, `IntakeDraftResult.contactQueries`; 전이 `scheduled → planning·failed·canceled`와 예약 분기 전용 셋 | 전체 |
| `domain/intake.ts` 더한 것 | `contactQueriesFor(kind, raw, targetName)`(한 규칙) | `services/callService.ts`, `brain/models/eval.ts` |
| `brain/prompts.ts` 더한 것 | `openingLine`의 사람 상대 첫 말, 지시문의 `# Who this is` 절(`targetKind === "person"`만), 해석 프롬프트의 `contactQueries` 줄 | `aiBrain.ts`, `providers/` |
| `http/app.ts`·`schemas.ts` 더한 것 | `CreateTaskBody.callAt`·`targetKind`, `RescheduleBody`, `POST /v1/tasks/:id/reschedule`, `AppDeps.schedulerEnabled` → `features`의 `scheduled_calls` | `index.ts` |
| `config.ts` 더한 것 | `SCHEDULER_ENABLED`(`true`·`false`, 기본 `true`) | `index.ts` |

### SPEC-INTG-001 추가분(서버, 2026-12-03)

업체 통화에 바쁜 시간 전달. 새 패키지는 없다.

| 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|
| `domain/busyTimes.ts` | `BusyTime{start,end}`, `MAX_BUSY_TIMES`(30), `MAX_BUSY_RANGE_MS`(24시간), `BUSY_KEEP_HORIZON_MS`(15일), `INVALID_BUSY_TIMES_MESSAGE`, `busyTimesShapeOk(list)`(시계 없음), `keepBusyTimes(list, callTime)`, `unexpiredBusyTimes(list, now)` | `services/callService.ts`, `brain/prompts.ts` |
| `domain/schedule.ts` 더한 것 | `zonedInstant(raw)`(오프셋 있는 ISO·달력 왕복, 시계 없음, `validCallAt`과 바쁜 구간이 같이 씀) | `domain/busyTimes.ts` |
| `domain/types.ts` 더한 것 | `CallTask.busyTimes`(내부, 밖으로 나가지 않음) | 전체 |
| `services/callService.ts` 더한 것 | `create(input, {autoStart, callAt, busyTimes})`(같은 키 찾기 뒤 맨 앞 모양 검사 → 400 `invalid_busy_times`, 걸 시각 기준 `keepBusyTimes`, 로그 `busyCount`), `persist`의 지우기(끝난 상태면 모두, 아니면 끝난 구간), `reschedule`의 지우기 | `http/app.ts` |
| `brain/prompts.ts` 더한 것 | `unavailableSection`(`# User is unavailable (Asia/Seoul)` 칸, 구간이 없으면 빈 글자) | `buildAgentInstructions` |
| `http/app.ts`·`schemas.ts` 더한 것 | `CreateTaskBody.busyTimes`(`{start,end}` 40자 이하, 30개 이하), `publicTask`가 `busyTimes`를 뺌, `features`의 `busy_times` | `index.ts` |

### SPEC-CHAT-003 추가분(서버, 2026-12-03)

요약 결과의 후속 행동 `nextActions`. 새 패키지는 없다.

| 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|
| `domain/nextActions.ts` | `NEXT_ACTION_KINDS`(여섯), `NextActionContext{result, hasAppointment, followUpCount}`, `sanitizeNextActions(raw, context)`(최대 3개, 항목마다 종류·label 24자·알림 제목 40자·전화번호 꼴 가림·`followUp` 범위·결과 조건, `set_reminder`는 `RoutineScheduleBody`를 통과한 일정이 있어야 함, 틀린 항목만 버리고 남는 것이 없으면 `undefined`) | `brain/aiBrain.ts` |
| `domain/types.ts` 더한 것 | `NextActionKind`, `NextAction{kind, label, followUp?, reminder?{title, schedule}}`, `CallOutcome.nextActions?` | 전체 |
| `routines/schedule.ts` | `RoutineScheduleBody`(반복 일정 zod 스키마, `http/schemas.ts`에서 옮김) | `http/schemas.ts`, `domain/nextActions.ts` |
| `brain/prompts.ts`·`aiBrain.ts` 더한 것 | 요약 지시문의 `nextActions` 규칙(최대 3개, `set_reminder`는 반복 알림만·일정 필수, 약속 전 한 번 알림은 `add_calendar`), 요약 답 스키마의 `nextActions`(`z.unknown()`)를 `sanitizeNextActions`로 거름 | `services/callService.ts` |
| `services/callService.ts` 더한 것 | 요약 뒤 종류별 개수 로그 `{taskId, nextActions: counts}` "Next actions suggested" | — |
| `http/app.ts` 더한 것 | `/v1/config` `features`의 `next_actions` | `index.ts` |
| `brain/models/eval.ts`, `server/eval/` | summarize 평가의 `nextActions` 비교, 새 행 `s13`(약속 전날 한 번 안내 → `[add_calendar]`) | `npm run eval` |

### SPEC-INTENT-001 추가분(서버, 2026-12-04)

부탁의 목적 판단과 알아보기. 새 패키지는 없다.

| 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|
| `domain/intent.ts` | `INTENTS`(열), `Intent`, `IntentSource`(`llm`·`heuristic`·`fallback`), `PENDING_CARDS`, `CARD_ACTIONS`, `IntakeContext{history?, pending?, tasks?}`, `IntentFields`, `parseIntakeContext(body)`, `heuristicIntent(maskedText)`, `RawIntent`, `resolveIntent(raw, context)` | `http/app.ts`, `brain/{aiBrain,heuristicBrain,types}.ts`, `brain/models/eval.ts`, `domain/types.ts`, `services/callService.ts` |
| `domain/lookup.ts` | `LOOKUP_NOTICES`, `LOOKUP_NEXT_ACTIONS`, `LookupSource`, `LookupCandidate`, `LookupAnswer`, `sourcesFrom(citations)`, `shapeLookupAnswer(raw, citations, fallbackText, searched)`, `LIMIT_REACHED` | `brain/models/lookupService.ts` |
| `brain/models/search.ts` | `SearchModel`, `SearchRequest{system, query, maxSearches, location, signal}`, `SearchResult`, `Citation`, `SearchFailure`, OpenAI Responses `web_search` 모델과 Anthropic `web_search_20250305` 모델(`fetch`) | `lookupService.ts`, `container.ts` |
| `brain/models/lookupService.ts` | `LookupStep{search, organize}`, `LookupOptions{dailyLimit, log, clock?, budgetMs?, …}`, `MAX_SEARCHES`(3), `LOOKUP_LOCATION`(`KR`·`Asia/Seoul`), `LookupFailed`, `LookupService.lookup(input, signal?)`·`describe()`·`startedToday()` | `http/app.ts`, `container.ts`, `eval.ts` |
| `brain/models/routes.ts`·`types.ts` 더한 것 | 작업 `lookup`, `LOOKUP_DEFAULT_MODEL` = `gpt-5-nano`(경로가 비었을 때. SPEC-SRV-002 모델 교체로 지금은 `gpt-6-luna`) | `config.ts`, `container.ts` |
| `brain/prompts.ts`·`aiBrain.ts` 더한 것 | 해석 지시문의 목적 판단(맥락·`intent` 필드), `LOOKUP_SYSTEM_PROMPT`, `LOOKUP_ORGANIZE_PROMPT` | `aiBrain.ts`, `lookupService.ts` |
| `services/practiceLookup.ts` | `practiceLookupSteps()`(네트워크 없는 고정 가짜 단계) | `container.ts`(`LOOKUP_PRACTICE_FAKE`) |
| `config.ts`·`container.ts` 더한 것 | `AI_ROUTE_LOOKUP`, `AI_TIMEOUT_LOOKUP_MS`, `LOOKUP_DAILY_LIMIT`, `LOOKUP_PRACTICE_FAKE`(`kat`이면 거절), `lookupGeminiDropped`(경고), `LookupService` 조립(경로가 없으면 없음) | `index.ts` |
| `http/app.ts`·`schemas.ts` 더한 것 | `AppDeps.lookup?`, `LookupBody{query, kind}`, `POST /v1/lookup`, `/v1/intake` 맥락, `features`의 `intent`·`lookup` | `index.ts` |
| `brain/models/eval.ts`, `server/eval/` | 평가 작업 `intent`(46행, 정답률·전화 오판·`start` 오판·`call` 재현율·소유자 두 문장)과 `lookup`(6행) | `npm run eval` |

### SPEC-SRV-002 추가분(서버, 2026-12-04~05)

통화 중 지시, 승인 중 문장의 AI 판단, 첨부 읽기, 종료 예정 모델 교체. 새 패키지는 없다.

| 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|
| `domain/guidance.ts` | `GUIDANCE_FRAME`, `guidanceItemText(note)`, `GUIDANCE_MAX_CHARS`(300), `GUIDANCE_PER_SESSION`(5) | `providers/realtimeBridge.ts`, `services/callService.ts`, `brain/prompts.ts`(다시 내보냄) |
| `providers/types.ts` 더한 것 | `GuidanceDelivery`(`sent`·`queued`·`dropped`), `GuidanceNote`, `CallSession.onGuidance(listener)` | `realtimeBridge.ts`, `simulatedProvider.ts`, `callService.ts` |
| `services/callService.ts` 더한 것 | `addGuidance(taskId, text)` → `{task, guidance}`(404 → 409 `not_in_call` → 400 → 429 `guidance_limit` → 409 `not_deliverable`), 통화 글 "요청자 지시:" 줄, `draftIntake`의 첨부 번호 차례(`phoneSource: "attachment"`) | `http/app.ts` |
| `domain/intent.ts` 더한 것 | `INTENTS`의 `call_guidance`·`approval_reply`·`call_hangup`, `PENDING_CARDS`의 `inCall`·`approval`, `PendingCall`, `APPROVAL_DECISIONS`·`ApprovalReplyDecision`, `IntakeContext`의 `attachmentNotes`·`attachmentPhones`·`fromAttachment`·`emptyText`, `IntentFields.approvalReply`, 허용 표 `intentAllowed`(내부) | `aiBrain.ts`, `callService.ts`, `http/app.ts` |
| `domain/attachments.ts` | `ATTACHMENT_LIMITS`, `IMAGE_MIMES`, `PDF_MIME`, `AttachmentKind`, `CheckedAttachment`, `AttachmentCheck`, `sniffMime(buf)`, `gifFrameCount(buf)`, `checkAttachments(items)`, `AttachmentReadItem`, `AttachmentReadResult`, `shapeAttachmentRead(raw, kinds)`, `ATTACHMENT_LIMIT_REACHED` | `http/app.ts`, `brain/models/visionService.ts` |
| `brain/models/vision.ts` | `MediaPart`, `VisionRequest`, `VisionModel`, `OpenAiVisionModel`, `AnthropicVisionModel`, `createVisionModel(provider, key, model, reasoningEffort)` | `container.ts`, `eval.ts` |
| `brain/models/visionService.ts` | `VisionOptions{dailyLimit, log, …}`, `VISION_BUDGET_MS`(35초), `VISION_ATTEMPT_MS`(20초), `VisionFailed`, `VisionService.read(input, signal?)`·`describe()` | `container.ts`, `http/app.ts`, `index.ts`(기동 로그), `eval.ts` |
| `brain/models/reasoning.ts` | `REASONING_EFFORTS`, `ReasoningEffort`, `DEFAULT_REASONING_EFFORT`(`low`), `isReasoningModel(model)`, `reasoningEffortFor(model, effort)`, `parseReasoningEffort(value)` | `openaiText.ts`, `vision.ts`, `search.ts`, `routes.ts`, `config.ts`, `eval.ts` |
| `brain/models/routes.ts` 더한 것 | `visionRouteSpecs(value, defaultModel, keys)`(비면 `openai:${OPENAI_MODEL}`, Gemini 뺌), `createTextModel(spec, keys, reasoningEffort?)`, `LOOKUP_DEFAULT_MODEL` = `gpt-6-luna` | `config.ts`, `container.ts` |
| `services/practiceVision.ts` | `practiceVisionModels()`(네트워크 없이 고정 JSON을 돌려주는 가짜 `VisionModel`, 결과는 `VisionService`가 똑같이 다듬음) | `container.ts`(`ATTACHMENT_PRACTICE_FAKE`) |
| `config.ts`·`container.ts`·`index.ts` 더한 것 | `OPENAI_MODEL` 기본 `gpt-6-luna`, `OPENAI_REALTIME_MODEL` 기본 `gpt-realtime-2.1`, `OPENAI_REASONING_EFFORT`, `AI_ROUTE_VISION`, `ATTACHMENT_DAILY_LIMIT`, `ATTACHMENT_PRACTICE_FAKE`(`kat`이면 거절), `visionRoute`·`visionGeminiDropped`, `VisionService` 조립(경로가 없으면 없음), 기동 로그의 `vision` | — |
| `http/app.ts`·`schemas.ts` 더한 것 | `AppDeps.vision?`, `GuidanceBody{text}`, `AttachmentReadBody{text?, items}`, `IntakeBody.attachmentNotes`, `ApprovalDecisionBody.via`, `POST /v1/tasks/:id/guidance`, `POST /v1/attachments/read`(경로 `bodyLimit` 18MB, 413 매핑), `features`의 `call_guidance`·`approval_reply`·`attachment_read` | `index.ts` |
| `brain/aiBrain.ts`·`prompts.ts` 더한 것 | 해석 지시문의 새 intent 셋·`approvalReply` 기준·자료 칸 규칙, "Call context (untrusted …)"·"Attached content …" 칸, 통화 지시문 Hard rules 8번 줄, 비전 지시문 | `callService.ts`, `visionService.ts` |
| `brain/models/eval.ts`, `server/eval/` | `intent` 109행(승인 카드·통화 중·첨부 행, 승인·지시·첨부 전화 오판), 평가 작업 `vision`(9행, `server/eval/media/` 합성 그림·PDF, 번호·지시 따름) | `npm run eval` |

### SPEC-PROMPT-001 추가분(서버, 2026-12-05)

모델 지시문의 튜닝 파일과 코드 고정 안전 블록, 목적 완수 판, 평가 보강. 새 패키지는 없고 앱은 바뀌지 않았다.

| 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|
| `server/prompts/*.md` | 튜닝 파일 14개(`call-agent`, `call-person`, `opening-{business,person}-{ko,en}`, `plan`, `intake`, `summary`, `entities`, `relevance`, `lookup-search`, `lookup-organize`, `vision`) | `promptFiles.ts` |
| `brain/promptFiles.ts` | `PROMPT_IDS`, `PromptId`, `PROMPT_MANIFEST`, `PromptFile`, `PromptSet`, `PromptLoadError`, `BUNDLED_PROMPTS_DIR`, `stripComments`, `normalizeValue`, `fill`, `MAX_BODY_BYTES`, `loadPromptSet(options)`, `startPromptSet(options)`, `bundledPromptSet()`, `testPromptSet`, `callSafetyBlock` | `index.ts`, `container.ts`, `prompts.ts`, `aiBrain.ts`, `heuristicBrain.ts`, `lookupService.ts`, `visionService.ts`, `callService.ts`, `eval.ts`, `evalCli.ts`, `callSim.ts` |
| `brain/promptSafety.ts` | `JSON_PROMPT_IDS`, `SAFETY_HEADING`, `CALL_SAFETY`, `PERSON_SAFETY_LINE`, `CALL_PERSON_SAFETY`, `CONTRACTS`, `SAFETY`, `RESERVED_HEADINGS`, `isReservedHeading`, `FORBIDDEN_TUNING_PATTERNS`, `forbiddenPatterns`, `normalizeDataValue`, `fixedText()`(안전·계약·`TOOLS` 정의를 묶은 고정 블록 해시 원천) | `promptFiles.ts`, `prompts.ts` |
| `brain/prompts.ts` 바뀐 것 | 상수 지시문을 지우고 조립만: `composeSystemPrompt`(본문 → 계약 → 안전), `composeAgentInstructions`(본문 → 데이터 칸 → 안전, 첫 말 검사·`openingLineReplaced`), `buildAgentInstructions`, `openingLine`, `callPromptTag` | `heuristicBrain.ts`, `callService.ts`, `callSim.ts`(`aiBrain.ts`는 `promptFiles.ts`의 묶음을 직접 씀) |
| `domain/aiDisclosure.ts` | `hasAiDisclosure(text)` | `promptFiles.ts`, `prompts.ts`, `callSim.ts`, `eval.ts` |
| `domain/realtimeTools.ts` | `APPROVAL_TOOL_KINDS`, `TOOLS`, `approvalToolInstruction`, `approvalToolOutput` | `providers/realtimeBridge.ts`, `realtimeEvents.ts`, `promptSafety.ts`, `callSim.ts` |
| `domain/types.ts` 더한 것 | `CallPlan.doneWhen?`(0~3개, 80자), `CallTask.promptTags?`(`plan`·`call`·`summary`), `CallTask.openingLineReplaced?`(둘 다 내부 필드, `publicTask`가 뺌) | `aiBrain.ts`, `callService.ts`, `http/app.ts` |
| `brain/models/router.ts` 더한 것 | `run` 요청의 선택 `promptTag`(성공·실패 로그에 판 표시만) | `aiBrain.ts` |
| `brain/models/callSim.ts` | `SIM_VERSION`(3), `CALL_GRADER_VERSION`(4), `MAX_AGENT_TURNS`(16), `DEFAULT_RUNS`(3), `ScriptTag`(`stop`·`refuse_final`·`outside`), `CallSimInput`, `CallSimExpect`, `simulateCall`, `calleeSimPrompt`, `simTask`, `CONSENT_PHRASES`·`soundsLikeConsent`, `parseKoreanNumber`, `normalizeFacts`, `factSaid`, `gradeCall` | `eval.ts` |
| `brain/models/eval.ts`·`evalCli.ts` 더한 것 | `EVAL_TASKS`에 `plan`·`call`, CLI `--prompts <폴더>`, `--compare <A> <B> --task <t>`, `--check-prompts`, `--offline --recorded <이름>`, `--runs`, live 기록 `recorded/<provider>-<model>@<set8>-<effort>/`(첫 줄 `meta`) | `npm run eval` |
| `server/eval/fixtures/plan.jsonl`·`call.jsonl` 등 | `plan` 11행, `call` 13행(대본·기대 사실), `intent`·`intake`·`summarize` 새 행 | `eval.ts` |

### SPEC-AUTH-001 추가분(서버, 2026-12-17~26)

출시용 계정·로그인·탈퇴·번호 확인. `AUTH_MODE=static`(기본)은 지금의 `API_TOKEN` 한 개와 JSON 파일을 그대로 쓰고, `AUTH_MODE=accounts`만 아래 계정 모듈과 SQLite 저장소를 연다. 새 서버 패키지는 `jose` 6.3.1(제공자 ID 토큰·알림 서명 확인)이다.

| 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|
| `auth/principal.ts` | `Principal`(`tenantId`·`appId`·`userId`·`scopes`·`via`: `"static-token"` \| `"user-session"`), `OWNER_USER_ID`(`"owner"`) | 모든 라우트·서비스·저장소(기록마다 `userId`) |
| `auth/authenticator.ts`, `auth/staticToken.ts` | `Authenticator`, `AuthRequest`, `StaticTokenAuthenticator` | `http/app.ts` `onRequest` 훅 |
| `auth/session.ts`, `auth/sessionStreams.ts` | `SessionService`(접근·갱신 토큰 발급·교체·폐기, 재사용 감지), `TokenPair`, `SessionStreams`(열린 실시간 연결을 4401 `token_expired`·`session_revoked`·`account_withdrawn`으로 닫음) | `accountsAuth.ts`, `http/app.ts` |
| `auth/accounts.ts` | `AccountService`(로그인, 계정 보기, 동의), `AccountView`, `NextStep`, `LoginRequest`, `PreviousLogin` | `http/authRoutes.ts` |
| `auth/accountStore.ts` | 포트 `AccountStore`, `AccountTx`, `Account`, `Identity`, `SessionRow`, `PairRow`, `WithdrawalRow`, `ConsentVersions` | `store/sqlite/accountStore.ts` 구현 |
| `auth/identity/*` | `IdentityProvider`, `VerifiedIdentity`, `IdTokenProvider`(카카오·Google·Apple ID 토큰: 서명·`iss`·`aud`·`exp`·`nonce`), `AppleProvider`(토큰 폐기), `createProviders`, `createFakeProvider`, `remoteKeys`(JWKS), `createNoticeVerifiers`(Apple·카카오 알림), `fetchJson`·`fetchStatus`(크기·시간 제한) | `accountsAuth.ts`, `withdrawalWiring.ts` |
| `auth/phone/phoneVerification.ts` | `PhoneVerificationService`, `PhoneGate`(실제 전화 전 확인된 번호), `SMS_LIMITS`, `koreanMobile`(010만, E.164), `maskedPhone`(`010-****-1234`), `PhoneStore` | `accountsAuth.ts`, `services/callService.ts` |
| `auth/phone/phoneCodeSender.ts` | 포트 `PhoneCodeSender`, `FakePhoneCodeSender`(늘 000000), `SolapiCodeSender`(10초 제한, 실제 업체에 시험하지 않음), `SOLAPI_TIMEOUT_MS` | `accountsAuth.ts` |
| `auth/withdrawal.ts`, `withdrawalWiring.ts` | `WithdrawalService`(잠금 → 예약 취소·통화 끊기 → 요약·실행 대기 → 지우기 → 알림, 재시작 뒤 이어 하기, 제공자 폐기 재시도 7일, 동의 없는 계정 24시간 청소), `Eraser`, `Revoker`, `createWithdrawals`(카카오 연결 끊기 `KAKAO_ADMIN_KEY`, Apple 폐기) | `index.ts`, `http/authRoutes.ts`, `http/noticeRoutes.ts` |
| `auth/rateLimit.ts`, `auth/errors.ts`, `auth/secrets.ts` | `RateLimit`, `ipKey`(IPv6는 /64로 셈), `AuthError`와 오류 함수, `newToken`·`hashOf`·`decodeAuthSecret`·`deriveKey`·`seal`·`unseal` | 계정 모듈 전반 |
| `accountsAuth.ts` | `createAccountsAuth`, `AccountsAuth`, `startWarnings` | `index.ts` |
| `http/authRoutes.ts`, `http/noticeRoutes.ts` | `registerStaticAuthConfig`, `registerAuthRoutes`, `registerNoticeRoutes` | `http/app.ts` |
| `domain/userQuota.ts` | `UserQuota`, `DailyUserQuota`, `MemoryUserQuota`, `UserLimits`, `DEFAULT_USER_LIMITS`, `seoulDay` | `container.ts`, `services/callService.ts`, `agent/runService.ts`, `agent/tools/webSearchTool.ts`·`webReadTool.ts`, `http/app.ts`(조회·첨부·메일·장소 하루 한도) |
| `store/erasedUsers.ts`, `store/writeQueue.ts` | `ErasedUsers`(지운 사용자의 늦은 저장 거부, 메모리만), `WriteQueue`(JSON 파일 쓰기 큐) | 저장소 |
| `store/sqlite/database.ts` | `openDatabase`, `applySchema`, `SCHEMA_VERSION`(이관 수, 현재 4), `transaction`, `AppDatabase` | `storage.ts` |
| `store/sqlite/storage.ts` | `openAccountsStorage`, `AccountsStorage`(계정·작업·실행·반복·사용량·번호 저장소와 지우기) | `index.ts` |
| `store/sqlite/{accountStore,recordStores,usage,phoneStore}.ts` | `SqliteAccountStore`, `SqliteTaskStore`·`SqliteRunStore`·`SqliteRoutineStore`·`eraseUserRecords`, `SqliteDailyUsage`, `SqlitePhoneStore` | `storage.ts` |
| `store/sqlite/moveRecords.ts`, `moveRecordsCli.ts`, `nodeVersion.ts` | `moveWithEvidence`(`npm run move-records`: `static` 기록·횟수·증거 파일을 한 계정으로 옮김, `accounts` 증거는 `accounts-run-evidence`), `checkNodeVersion` | 운영 명령, `storage.ts` |

데이터베이스 표: `accounts`, `identities`, `consents`, `sessions`, `token_pairs`, `challenges`, `used_id_tokens`, `usage`, `tasks`, `runs`, `routines`, `moved_records`, `withdrawals`, `withdrawn_tokens`, `provider_events`, `provider_revocations`, `phones`(`verified_by` 포함), `phone_codes`.

## Flutter 앱 (`app/lib/`)

SPEC-MODULE-001 이후 아래 표에서 "다시 내보내기"로 표시한 파일은 본문이 공용 패키지로 옮겨졌고, 옛 경로에는 `export` 줄만 남아 있다(테스트 import를 고치지 않기 위함). 앱 소스는 배럴 `package:kolbi_core/kolbi_core.dart`·`package:kolbi_ui/kolbi_ui.dart`를 가져오며, 공개 인터페이스는 각 배럴의 `show` 목록과 같다. 패키지 쪽 위치는 아래 「공용 패키지」 절에 있다.

### `core/`

| 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|
| `config/app_settings.dart` | `sharedPreferencesProvider`, `AppSettings`(`serverUrl`, `apiToken`, `requesterName`, `callbackNumber`, `trustNoticeAcknowledged`, `defaultServerUrl`), `SettingsController`(`acknowledgeTrustNotice`, `save`), `settingsProvider`. SPEC-AUTOPILOT-001: `AppSettings.callStartMode`(키 `callStartMode`, `CallStartMode.parse`로 읽음, 기본값은 쓰지 않음), `SettingsController.setCallStartMode`(바로 저장, `save()`는 지금 값을 보존). SPEC-CHAT-004: `AppSettings.chatRetention`(키 `chatRetention`, `ChatRetention.parse`로 읽음, 값이 없으면 30일, 기본값은 쓰지 않음), `SettingsController.setChatRetention`(바로 저장, 부르는 쪽이 지움) | `main.dart`, `calls_repository.dart`, `new_call_screen.dart`, `settings_screen.dart` |
| `network/api_client.dart` (다시 내보내기 → `packages/kolbi_core/lib/src/network/api_client.dart`) | `ApiException`, `ApiClient`(`get`, `post`, `delete`, `webSocketUri`) — 요청 제한 시간 20초 | `calls_repository.dart`, `settings_screen.dart`, `packages/kolbi_ui/lib/src/widgets/common.dart` |
| `network/live_channel.dart` (다시 내보내기 → `packages/kolbi_core/lib/src/network/live_channel.dart`) | `LiveStatus`, `LiveConnection`, `LiveChannel` — 재연결 대기는 `min(30, 2^attempt)`초 | `calls_repository.dart`, `calls_controller.dart` |
| `router/app_router.dart` (다시 내보내기 → `shell/app_router.dart`, SPEC-SHELL-001) | `routerProvider` | `app.dart`, `approval_listener.dart`, 테스트 |
| `chat/conversation_store.dart` (SPEC-CHAT-001, SPEC-CHAT-004) | `conversationStoreProvider`(SPEC-CHAT-004부터 `DeviceConversationStore(prefs, ensureLocalProfileId(prefs))`; 설정의 지우기가 기능 간 가져오기 없이 같은 저장소를 쓰도록 core에 둠), `ChatStoreChange`(`revision`, `cleared`), `ChatStoreChangeNotifier`·`chatStoreChangeProvider`(제어기 자신의 `add` 밖의 모든 변경 뒤 올림, `cleared`는 모두 지우기뿐), `ChatHistory`·`chatHistoryProvider`(`purge`·`remove(ids)`·`clearAll`·`start`: 저장소를 바꾼 뒤 신호를 보내는 한 곳, 업무·설정은 건드리지 않음, `@MX:ANCHOR`) | `features/assistant/conversation.dart`, `assistant_screen.dart`, `features/settings/settings_screen.dart`, `device_conversation_store.dart` |
| `chat/device_conversation_store.dart` (SPEC-CHAT-004) | `localProfileIdKey`(`localProfileId`), `chatHistoryKeyPrefix`(`chatHistory.`), `ensureLocalProfileId(prefs)`(처음 쓸 때 32자 16진 ID를 만들어 저장), `DeviceConversationStore`(`SharedPreferences` 키 `chatHistory.<profileId>`에 레코드 하나; 읽기와 쓰기 사이에 `await`가 없음; 높은 버전 레코드면 숨기고 메모리에만 씀; `clear`는 `chatHistory.` 키 전부, `purgeOtherProfiles`는 지금 ID 밖의 `chatHistory.` 키), `startChatHistory(container)`(앱 시작 때 한 번 `ChatHistory.start`) | `conversation_store.dart`, `main.dart` |
| `chat/chat_delete_dialog.dart` (SPEC-CHAT-004) | `chatClearAllTitle`("대화 기록을 모두 지울까요?"), `confirmChatDelete(context, title:, message:)`(확인 창, [지우기]일 때만 참; 경로라서 아래의 카운트다운이 멈춤) | `assistant_screen.dart`, `settings_screen.dart` |
| `clock.dart` | `clockProvider`(`DateTime Function()`, 기본 `DateTime.now`; 테스트가 덮어씀) | `shell/task_feed.dart`, `shell/chat_pinned_bar.dart` |
| `widgets/trust_notice.dart` (SPEC-SHELL-001에서 `features/calls/presentation/`에서 옮김) | `trustStatements`, `agentRulesNotice`, `liveCallTrustLine`, `ensureTrustAcknowledged`, `TrustStatementList` | `settings_screen.dart`, `features/calls/presentation/trust_notice.dart`(다시 내보내기) |
| `theme/app_theme.dart` (다시 내보내기 → `packages/kolbi_ui/lib/src/theme/app_theme.dart`) | `AppTheme`(씨앗 색 `#635BFF`, `fontFamily` Pretendard, 카드 1px 선), `CardTone`(neutral·attention·positive·caution·critical; `caution`은 neutral과 같은 무채색 값), `ToneColors`, 상태 색 | `app.dart`, 여러 화면·위젯 |
| `theme/tokens.dart` (다시 내보내기 → `packages/kolbi_ui/lib/src/theme/tokens.dart`) | `AppSpace`(4~32), `AppRadius`(12·16·20·pill), `AppMotion`(150·250·400 ms, `pulse` 1100 ms), `kMinTapTarget`(48), `motionDuration`, `scrollToOffset`, `relativeLuminance`, `contrastRatio`. 06 §3 색 상수 `AppColors`도 이 파일에 있으나 배럴로 내보내지 않는 패키지 내부용이다(SPEC-DESIGN-001) | `app_theme.dart`, `common.dart`, `features/calls/presentation/**`, `settings_screen.dart` |
| `utils/formatters.dart` (다시 내보내기 → `packages/kolbi_core/lib/src/format/formatters.dart`) | `formatPhone`(SPEC-PLACE-001부터 `+1` 뒤 7자리이고 첫 숫자가 5·6·8이면 `1588-0000`처럼 대표번호로 보임 — `formatPhone`을 쓰는 모든 화면에 적용), `formatDuration`, `formatRelative`, `formatClock` | `new_call_screen`, `call_detail_screen`, `plan_card_screen`, `chat/confirm_card` |
| `widgets/common.dart` (다시 내보내기 → `packages/kolbi_ui/lib/src/widgets/common.dart`) | `ResponsiveBody`, `AppCard`(공용 카드: 머리 줄·본문·행동 줄·`tone`), `SectionCard`, `BulletList`, `MessageView`(공용 빈 상태), `PulsingDot`, `runWithFeedback`, `describeError` | 화면과 위젯 전반 |

### `features/calls/`

| 계층 | 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|---|
| domain | `call_models.dart` (다시 내보내기 → `packages/kolbi_core/lib/src/models/call_models.dart`; 같은 방식으로 `intake_models`·`counterparties` → `src/models/`, `follow_up` → `src/follow_up.dart`, `approval_comment` → `src/approval_comment.dart` + kolbi_ui `src/input/code_point_formatter.dart`) | `CallLanguage`, `TaskStatus`, `Speaker`, `ApprovalStatus`, `OutcomeResult`, `TranscriptEntry`, `CallPlan`, `ApprovalRequest`, `CallOutcome`, `CallTask`(SPEC-SHELL-001에서 `kind`(`String?`, 없거나 문자열이 아니면 `null` = `call`) 추가), `NewCallRequest`, `ServerInfo` | 거의 모든 calls 파일, `settings_screen.dart`, `app_router.dart` |
| data | `calls_repository.dart` (공급자는 앱에 남고, 클래스·이벤트는 `packages/kolbi_core/lib/src/data/calls_repository.dart`에서 다시 내보냄) | `CallsEvent`(`TasksSnapshot`, `TaskUpdated`, `TaskDeleted`), `CallsRepository`(`serverInfo`, `list`, `create`, `approvePlan`, `cancel`, `decide`, `delete`, `openLiveChannel`, `parseEvent`) — kolbi_core; `apiClientProvider`, `callsRepositoryProvider`, `serverInfoProvider` — 앱 | `calls_controller.dart` |
| application | `calls_controller.dart` | `LiveStatusController`, `liveStatusProvider`, `CallsController`, `callsControllerProvider`, `sortedTasksProvider`, `taskProvider`(family), `PendingApproval`, `pendingApprovalsProvider` | 화면, `approval_listener.dart`, `approval_card.dart` |
| presentation | 오늘 탭 화면(`home_screen.dart`)은 SPEC-CHAT-003에서 지웠다(첫 칸이 대화 칸이 됨, `dependencies.md` 참고). `live_call_screen.dart`(`LiveCallScreen(taskId)`: SCR-T08 몰입형 다크, 상태·통화 시간, 실시간 자막(`TranscriptView`), [통화 끊기], 대기 승인이면 `ApprovalCard`; 통화가 요약 단계 이상이 되면 `closeLiveCall`로 한 번 닫힘, SPEC-ASSIST-001), `plan_card_screen.dart`(`PlanCardScreen`, [이대로 시작] 뒤 `openTask`; SPEC-PLACE-001부터 번호 출처 "검색 결과"(`PhoneSource.search`)와, 통화 언어·내 이름을 한 줄 `Key('plan-defaults-row')`("통화 언어 · 내 이름")로 접되 두 글자를 각각 누를 수 있게 둠), `auto_dial_screen.dart`(SCR-A02)는 SPEC-CHAT-001에서 지웠다(카운트다운은 아래 `chat/countdown_card.dart`의 대화 카드), `chat/chat_call_start.dart`(대화에서 만드는 모든 작업의 단일 출입구 `startCallFromChat(context, ref, request:, callbacks:)`: 첫 통화 신뢰 안내 → `callbacks.beginStart()`로 한 번만 → `calls.create` → `finishStart(ChatStarted | ChatStartFailed)`; `network` 오류면 `maybeCalledLine`("전화가 걸렸을 수도 있어요. 업무 탭에서 먼저 확인해 주세요")과 작업 목록 한 번 새로 읽기, 다시 보내지 않고 이동하지 않음, `@MX:ANCHOR`), `chat/countdown_card.dart`(`ChatCountdownCard`: SCR-A02의 5초 카운트다운을 대화 카드로, 0초 또는 [지금 걸기]에서 `newCallRequestFor`를 출입구로, 입력·마이크·가려짐·앱 벗어남·화면 낭독기면 멈춤, 다시 그리면 멈춘 채 시작), `chat/confirm_card.dart`(계획 카드의 칸을 대화 카드로: [이대로 시작]은 출입구로, "걸어"는 고친 값으로 새 카운트다운, [자세히 보기]는 `openAssistantPlan`), `chat/task_status_card.dart`(대화에서 만든 작업의 진행 상태, 작업 목록과 실시간 채널로 갱신, [자세히 보기]는 `openTask`; SPEC-CHAT-002부터 통화 중이면 아래에 `ChatCallTranscript`), `chat/chat_approval_card.dart`(`ChatApprovalCard(item:, waiting:, link:, onDecided:, onDetail:, now:)`: "{곳} 통화" 머리줄·[자세히 보기]·뒤에 기다리는 수 + 밝은 테마의 `ApprovalCard`, 승인 ID 키, SPEC-CHAT-002), `chat/chat_call_transcript.dart`(`ChatCallTranscript`: 통화 중 마지막 3줄과 [전체 보기]·[통화 끊기], 끝나면 "통화 글 보기 (N줄)", 계획 중이면 없음, SPEC-CHAT-002), `new_call_screen.dart`, `call_detail_screen.dart`(맨 위 `KolbiStepTimeline`, 통화 중이면 앱 바 [통화 보기] `Key('open-live-call')` → `openLiveCall`), `trust_notice.dart`(다시 내보내기 → `core/widgets/trust_notice.dart`), `call_templates.dart`(`CallTemplate`), `approval_listener.dart`(`ApprovalListener`, `scaffoldMessengerKey`; SPEC-CHAT-002부터 비서가 지금 화면이면 대화 승인의 띠 없음, [답하기]는 `openApprovalInChat`, 승인 ID별 띠 컨트롤러와 `onVisible`로 머리 승인의 띠만 닫음, 경로·대기열이 바뀌면 다시 판정), `widgets/`(`approval_card`(SPEC-CHAT-002부터 선택 인자 `liveRegion`·`link`·`onDecided`·`leadingQuickReply`, 주지 않으면 지금과 같음)·`follow_up_actions`(`FollowUpService`, `DeviceFollowUpService`, `followUpServiceProvider`, `followUpClockProvider`, `FollowUpActions`)·`call_task_tile`(`CallTaskTile`, 옛 홈 `_TaskTile`, 칩 열은 화면 폭의 40 % 이하)·`call_timer`(`CallTimer(since:)`, 옛 상세 `_CallTimer`)는 앱에 남음; `outcome_card`·`status_chip`·`transcript_view`는 다시 내보내기 → `packages/kolbi_ui/lib/src/widgets/`) | `app_router.dart`, `app.dart` |

### `features/settings/settings_screen.dart`

`SettingsScreen`. 설정 저장(`settingsProvider`)과 서버 정보 조회에 `ApiClient`를 직접 쓴다(`kolbi_core` 배럴로). 신뢰 안내는 `core/widgets/trust_notice.dart`에서 가져온다. 사용처는 `shell/app_router.dart`. SPEC-AUTOPILOT-001부터 "AI 비서와 기록" 앞에 `SectionCard(title: '전화 거는 방식')`(`RadioGroup` + `RadioListTile` 둘, 고르면 `setCallStartMode`로 바로 저장)가 있다. SPEC-CHAT-004부터 `_ChatHistorySection`(`SectionCard(title: '대화 기록')`: 보존 기간 `RadioGroup` 넷(7일·30일·90일·지울 때까지, 고르면 `setChatRetention` 뒤 `ChatHistory.purge`), `Key('chat-history-clear')` [대화 기록 모두 지우기](확인 창 뒤 `clearAll`), 숨긴 높은 버전 레코드가 있으면 `chatNewerRecordNotice` 한 줄)이 있다.

### `features/assistant/` (SPEC-ASSIST-001)

AI 비서 화면(SCR-A01)과 받아쓰기. `features/calls`를 가져오지 않고 부탁 접수·템플릿·최근 장소는 `shell/request_intake.dart`, 이동은 `shell/navigation.dart`로 한다. 음성 인식 패키지 `speech_to_text`·`permission_handler`는 `speech/platform_speech_recognizer.dart` 한 파일만 가져온다(`architecture_test.dart` "speech and permission packages stay inside the assistant feature"). 앱은 음성 데이터를 다루지 않고, 서버로는 최종 문장만 `/v1/intake`로 보낸다.

| 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|
| `speech/speech_recognizer.dart` | 포트 `SpeechRecognizer`(`permission`, `requestPermission`(마이크·음성 인식을 한 흐름에서), `openAppSettings`, `koreanLocaleId`, `listen(localeId:, onDevice:, partialResults:)` → `Stream<SpeechEvent>`, `stop`, `cancel`), `MicPermission`, 이벤트 `SpeechPartial`·`SpeechFinal`·`SpeechNoSpeech`·`SpeechError`·`SpeechOnDeviceUnavailable`, `speechRecognizerProvider`(테스트는 가짜로 바꿈) | `assistant_controller.dart`, `assistant_screen.dart` |
| `speech/platform_speech_recognizer.dart` | `PlatformSpeechRecognizer`(speech_to_text 7.5.0 · permission_handler 13.0.2 어댑터; 한국어 로캘은 `locales()`에서 `^ko([-_]|$)`, 기기 안 인식 불가 오류를 `SpeechOnDeviceUnavailable`로, 두 권한을 받은 뒤에만 `initialize`) | `speech_recognizer.dart`(공급자) |
| `assistant_controller.dart` | `AssistantState`(단계·상태 칩 문구 "기다리고 있어요"/"듣고 있어요"/"처리하고 있어요"·문장·안내), `AssistantMemory`·`assistantMemoryProvider`(앱 실행 동안 기기 안 인식 대체·연속 실패 기억), `AssistantController`(듣기·멈춤·취소, 실패 규칙, OD-2 대체 한 번, Android 안내 단계 `speechServiceNotice`·`acceptSpeechServiceNotice`; 안내 필요 여부·확인 콜백은 화면이 주입) | `assistant_screen.dart` |
| `assistant_screen.dart` | `AssistantScreen(textMode:, fill:)`(늘 `KolbiTheme.immersive()`; `KolbiOrb`, 상태 칩, 받아쓰기 문장, 조작 줄 [글로 입력]·[말하기 끝]·[그만하기], 상태 변화 `SemanticsService.sendAnnouncement`; 닫기 `Key('assistant-close')` → `closeAssistant`; Android 안내 본 여부는 SharedPreferences `androidSpeechServiceNoticeAcknowledged`). SPEC-CHAT-001부터 보내기는 사용자 말 → 입력칸 비움 → 명령표(`chatCommandFor`) → 새 부탁이면 앞 대기 카드 닫기(`moveOn`) → 알림 부탁 → 이름 양식 → 접수와 갈래(카운트다운·확인·장소 카드, 휴리스틱 해석이면 서버 정보를 2초까지 기다림). 빈 대화면 지금 화면, 대화가 생기면 `ChatThread` 배치. 다시 열면 받아쓰기를 저절로 시작하지 않음. SPEC-CHAT-002부터 "지금 할 일" 자리에 대화 승인 카드를 대기 카드보다 먼저 그림, 승인 카드가 있으면 보낸 문장을 `chatApprovalCommandFor`로 먼저 읽음, 말 승인의 2초 타이머(`_settledApprovalId`, 비서가 지금 화면이고 앱이 앞에 있을 때만), 승인이 처음 자리에 올 때 단호한 알림 한 번, 만료 요약; 웹 검토 뒤 상태 칩은 듣는 중·처리 중·보내는 중에만(`_chipLabel`) | `shell/app_router.dart` |
| `conversation.dart` | `ConversationState`(저장소의 기록, 처리 중 줄, 대기 항목 많아야 하나와 그 상태), `ConversationController`(`Notifier`, 자동 해제 안 함: `said`·`say`·`summary`·`working`·`doneWorking`·`show`·`moveOn`·`resolve`·`beginStart`(보내는 중 표시, 한 카드에 한 요청)·`finishStart`(카드가 사라져도 결과 반영: 진행 상태 항목 하나)·`clearPhoneError`·`claimFirstPresentation`), `conversationProvider` (SPEC-CHAT-001). SPEC-CHAT-004부터 `build`가 보존 기간 지우기 뒤 저장소를 읽고 `chatStoreChangeProvider`를 `ref.listen`(바뀌면 목록만 다시 읽고 `cleared`일 때만 대기 항목·보내는 중 표시를 비움), `load()`(=`ChatHistory.purge`), `removeEntries(ids)`(=`ChatHistory.remove`). SPEC-CHAT-002부터 `approvalExpired`·`hungUp` 등 승인·끊기 요약(`SummaryKind.approvalApproved`·`approvalRejected`·`approvalExpired`·`hungUp`)과 메모리에만 있는 되읽기 줄 | `assistant_screen.dart`, 카드 콜백 |
| `chat_thread.dart` | `ChatThread`(기록은 오래된 것부터, 입력줄 바로 위 스크롤 밖 "지금 할 일" 대기 자리, 대기 자리와 입력줄은 높이의 85% 안), 대화 입력줄(상태 Orb·칩, 입력칸, 마이크, 보내기; 비서 입력 상자의 키를 그대로 씀) (SPEC-CHAT-001). SPEC-CHAT-004부터 서울 날짜가 바뀌는 곳마다 `ChatDayHeader`(`chatDayLabel`, ⋮ → [이 날짜 지우기], 화면 낭독기 맞춤 동작), 저장 항목마다 `ChatHistoryItem`(⋮·길게 누르기 → [이 메시지 지우기], 화면 낭독기 맞춤 동작). SPEC-CHAT-002부터 선택 인자 `afterEntry`(되읽기 줄), "지금 할 일" 자리 `ResponsiveBody(shrinkHeight: true)`(카드 높이만, 입력줄 바로 위), `ChatInputArea.statusLabel`은 null이면 칩 없음 | `assistant_screen.dart` |
| `profile_card.dart` | 이름 양식 카드(OD-13: 설정 화면 대신 대화 안에서 요청자 이름을 받음, [저장하고 계속]은 설정 양식과 같은 키에 저장한 뒤 같은 부탁으로 이어 감) (SPEC-CHAT-001) | `assistant_screen.dart` |
| `mic_consent_sheet.dart` | `MicConsentSheet`(목적 안내, Android 첫 안내면 `withSpeechService`), `GeneralRecognizerNotice`(OD-2), `SpeechServiceNotice`(Android 음성 인식 서비스 안내, 소유자 결정 2026-11-28), `MicSettingsNotice`(다시 묻지 않음 → [설정 열기]), 문구 상수 `androidSpeechServiceNotice`·`androidSpeechServiceNoticeKey` | `assistant_screen.dart` |
| `request_box.dart` | `RequestBox`(글로 입력 모드의 부탁 입력 상자: 입력칸 `Key('assistant-intake-field')`, 보내기 `Key('assistant-intake-send')`, [직접 입력하기], 최근 장소(SPEC-PLACE-001), 예시 템플릿 — 옛 오늘 `_IntakeBox`) | `assistant_screen.dart` |

비서의 보내기(SPEC-PLACE-001): `requestIntake`의 결과로 `placeSearchStartFor(text, result)`가 값을 주면 `openAssistantPlaces`, 아니면 지금처럼 `openAssistantPlan`. SPEC-CHAT-001부터 보내기는 `requestIntakeResult`를 쓰고 화면을 열지 않는다: 값이 있으면 대화의 장소 후보 카드, 정해진 부탁(방식 `auto` + `autoDialReady`)이면 카운트다운 카드, 그 밖은 확인 카드다. 계획 카드와 장소 선택 화면은 카드의 [자세히 보기]·[목록 크게 보기]로만 열린다.

### `features/places/` (SPEC-PLACE-001)

장소 선택(SCR-H02)과 장소 상세(SCR-H03). `features/calls`·`features/assistant`를 가져오지 않고 저장소·위치는 `shell/place_search.dart`, 이동은 `shell/navigation.dart`로 한다. 위치 패키지 `geolocator`는 `location/platform_location_reader.dart` 한 파일만 가져온다(`architecture_test.dart` "the location package stays inside the places feature"). 결과와 좌표는 화면이 닫히면 사라지고 기기에 저장되지 않는다.

| 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|
| `place_search_screen.dart` | `PlaceSearchScreen(start)`(검색칸에 첫 검색어, 빈 검색어면 검색 없이 초점; 출처 줄 "장소 정보는 카카오 로컬 검색 결과예요"·"연습용 장소예요. 실제 가게가 아니에요"; 후보 목록; 늘 남는 [번호 직접 입력]; 로딩 "{검색어}을(를) 찾는 중이에요"+뼈대 카드 3개, 없음, 실패 [다시 시도], 503 "지금은 장소 찾기를 쓸 수 없어요", 걸 곳 없음 "전화할 수 있는 곳이 없어요"; 위치 거부면 동네 이름 칸, 다시 묻지 않음이면 [설정 열기]), `withObjectParticle(word)`. SPEC-AUTOPILOT-001에서 더한 자동 고르기(`autoPickFor` → `openAssistantDial`)는 SPEC-CHAT-001에서 지웠다: 이 화면은 대화 장소 카드의 [목록 크게 보기]로만 열리고 저절로 고르지 않는다 | `shell/app_router.dart` |
| `chat/place_candidates_card.dart` | 장소 후보 카드(SPEC-CHAT-001 REQ-018·REQ-019: SCR-H02와 같은 검색·위치 안내·동네 이름 칸, 번호 붙은 후보, "두 번째 거" 같은 명령, [목록 크게 보기] → `openAssistantPlaces`; 첫 자동 검색 결과에 한 번만 `autoPickFor`(사용자가 입력·명령하면 하지 않음), 고르면 같은 자리에 카운트다운 카드; 결과는 이 위젯에만 있고 위젯과 함께 사라짐) | 카드 등록부 |
| `place_search_controller.dart` | `PlaceSearchState`(봉인: `PlaceIdle`·`PlaceNeedLocation`·`PlaceAskArea(foreverDenied)`·`PlaceLoading`·`PlaceResults(source, places)`·`PlaceFailed(unavailable)`), `PlaceSearchController`(화면이 소유하는 `ValueNotifier`, 세대 번호로 늦은 응답 무시, 위치는 10초 제한·검색 한 번에만, `draftFor`는 이름·번호·`PhoneSource.search`만 바꾼 초안. SPEC-AUTOPILOT-001: `PlaceResults.automatic`·`usedPosition`, 첫 `search`와 첫 근처 검색에만 `automatic`) | `place_search_screen.dart` |
| `place_card.dart` | `PlaceCard`(CMP-05: 읽기 단위 라벨, 상태 글자 "걸 수 있음"·"번호 없음"·"걸 수 없는 번호"와 [여기로 전화]를 막은 이유, 첫 걸 수 있는 후보만 인디고 테두리·`FilledButton`, 첫 후보에 거리가 있을 때만 "가장 가까워요"), `PlaceSkeletonCard`, `formatDistance`, `spokenDistance`, `placeStatus`, `placeBlockedReason`, `placeReadLabel` | `place_search_screen.dart` |
| `place_detail_sheet.dart` | `PlaceDetailSheet`(SCR-H03·CMP-06: 제목에 자동 초점, [번호 복사], [여기에 물어보기]는 걸 수 있을 때만, 닫으면 [상세]로 초점 복귀) | `place_search_screen.dart` |
| `location_consent_sheet.dart` | `LocationConsentSheet`(CMP-23: "근처 가게를 찾으려면 지금 위치가 필요해요. 가까운 가게를 찾는 데만 써요. 콜비는 위치를 저장하지 않아요." + [계속]) | `place_search_screen.dart` |
| `location/location_reader.dart` | 포트 `LocationReader`(`access`, `request`, `readOnce(timeLimit:)`, `openSettings`), `LocationAccess`(`notDetermined`·`granted`·`denied`·`deniedForever`·`unavailable`) | 컨트롤러, `shell/place_search.dart` |
| `location/platform_location_reader.dart` | `PlatformLocationReader`(geolocator 14.1.2 어댑터, `LocationAccuracy.low`, iOS·Android 밖이나 플러그인이 없으면 `unavailable`, `checkPermission`의 `denied`는 "아직 안 물음"으로 읽음) | `shell/place_search.dart` |

### `features/routines/` (SPEC-ROUTINE-001)

반복 알림 화면과 로컬 알림. `features/calls`·`features/assistant`를 가져오지 않고 저장소·예약기·주소 열기 공급자는 `shell/routine_feed.dart`, 이동은 `shell/navigation.dart`로 한다. `flutter_local_notifications`·`timezone`은 `alarms/platform_notification_scheduler.dart`, `url_launcher`는 `alarms/platform_url_opener.dart` 한 파일씩만 가져온다(`architecture_test.dart` "notification packages stay behind the routines ports"). 위젯 시험은 포트를 가짜로 바꾼다.

| 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|
| `routines_controller.dart` | `RoutinesController`(`AsyncNotifier<Map<String, Routine>?>`, 재시도 끔; `refresh`, `apply(RoutinesEvent)`(판 병합), `create`·`edit`·`pause`·`resume`·`delete`, `reconcile`: `alarmPlanFor` → `replaceAll`), `routinesControllerProvider`, `NotificationStatusController`·`notificationStatusProvider`(OS 켜짐 여부), `NotificationAskedController`·`notificationAskedProvider`(`SharedPreferences` `routines.notificationAsked`), `notificationAskedKey` | 반복 화면, `shell/routine_feed.dart` |
| `routine_group.dart` | `RoutineGroup`(업무 탭 반복 묶음: 목록이 오기 전·실패·옛 서버 404면 지금 문장만, 빈 목록이면 "반복할 일을 만들면 여기에 모여요" + [반복 알림 만들기]), `RoutineCard`(CMP-24, 읽기 라벨 "{제목} 알림, {일정}, 켜짐/일시정지", 누르면 `openRoutine`) | `shell/routine_feed.dart`(다시 내보내기) → `features/inbox` |
| `routine_sheet.dart` | `RoutineSheet`(SCR-H06·CMP-25: 제목 40자, 매일·매주·매월 칩(단일 선택 의미 노드), 요일 칩, 날짜, 시각, 여는 곳, 짧은 달 안내, 저장 뒤 `afterRoutineCreated`), `showRoutineSheet`, `RoutineTimePicker`·`routineTimePickerProvider`(기본 OS `showTimePicker`, 시험은 대역) | `routine_group.dart`, `routine_detail_screen.dart`, `shell/routine_feed.dart`(다시 내보내기) → 비서 |
| `routine_detail_screen.dart` | `RoutineDetailScreen(routineId)`(SCR-T07: 켜짐 스위치, 다음 알림 "오늘/내일/M월 d일(E) 시각", 여는 곳, [시각 바꾸기]·[반복 바꾸기]·[여는 곳 바꾸기]·[반복 작업 지우기], 없어진 반복은 "이 반복 알림은 지워졌어요"; 열릴 때 OS 상태·목록을 다시 읽고 맞춤), `nextAlarmLabel`, `openPlaceLabel` | `shell/app_router.dart` |
| `notification_consent_sheet.dart` | `NotificationConsentSheet`(CMP-23 알림 목적 안내 + [계속]), `afterRoutineCreated`(처음이면 안내 → OS 요청 → "물었음" 저장, 다시 묻지 않음), `NotificationStateLine`(꺼짐·이 기기에서 못 받음 안내 줄), 문구 상수 `notificationPurpose`·`notificationsOffText`·`notificationsUnsupportedText` | 시트·묶음·상세 |
| `alarms/notification_scheduler.dart` | 포트 `NotificationScheduler`(`permission`, `request`, `replaceAll(List<AlarmRequest>)`, `taps`, `launchPayload`), `NotificationPermission`(`enabled`·`disabled`·`unsupported`) | 컨트롤러, `shell/routine_feed.dart` |
| `alarms/platform_notification_scheduler.dart` | `PlatformNotificationScheduler`(22.3.3 어댑터: 웹·지원 안 하는 플랫폼·`MissingPluginException`은 `unsupported`, `tz.getLocation('Asia/Seoul')`, 매일 `time`·매주 `dayOfWeekAndTime`·매월 `dayOfMonthAndTime`·한 번은 반복 없음, `inexactAllowWhileIdle`, 채널 `routine_deadline`, `replaceAll`은 `cancelAllPendingNotifications()` 뒤 전부 걸기, iOS 권한은 초기화 때 묻지 않음) | `shell/routine_feed.dart` |
| `alarms/url_opener.dart` | 포트 `UrlOpener.open(url) → bool`(예외 없음) | `shell/routine_feed.dart` |
| `alarms/platform_url_opener.dart` | `PlatformUrlOpener`(`launchUrl(..., mode: LaunchMode.externalApplication)`, 예외는 `false`) | `shell/routine_feed.dart` |

비서의 알림 부탁(SPEC-ROUTINE-001 OD-3): `assistant_screen.dart`의 보내기 맨 앞에서 `reminderDraftFor(text)`가 값을 주면 프로필 확인·`/v1/intake` 없이 그 값으로 채운 H06(`showRoutineSheet`)을 연다. 문장은 서버로 가지 않는다. 기존 시험의 "알려·알림" 문장은 이 분기를 타지 않는다.

### `features/inbox`, `features/history`, `features/me` (SPEC-SHELL-001)

세 기능은 `features/calls`를 가져오지 않는다. 작업 목록·묶음은 `shell/task_feed.dart`, 행·상세는 `shell/kind_registration.dart`, 이동은 `shell/navigation.dart`·`shell/routes.dart`로 한다.

| 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|
| `inbox/inbox_screen.dart` | `InboxScreen`(키 `tasks-screen`; 개수 세 칸 진행 중·승인 대기·오늘 완료, 승인 요청·진행 중·반복 묶음(SPEC-ROUTINE-001부터 `RoutineGroup`, 빈 상태는 작업도 반복도 없을 때만 — `hasRoutinesProvider`), "끝난 업무는 기록에서 볼 수 있어요" 링크, 빈 상태 [비서에게 맡기기], 오류 [다시 시도]; SPEC-CHAT-002부터 "승인 요청" 묶음의 통화 중 승인 행은 `openApprovalInChat`, 그 밖의 행은 `openTask`) | `shell/app_router.dart` |
| `history/history_screen.dart` | `HistoryScreen`(서울 날짜 묶음 + 결과 칩), `historyLineOf(task)`(결과 한 줄) | `shell/app_router.dart` |
| `me/me_screen.dart` | `MeScreen`(프로필 카드, 비서·권한과 안전·앱 묶음, 비활성 항목은 "곧 쓸 수 있어요"), `maskCallbackNumber(number)` | `shell/app_router.dart` |

### `shell/` (SPEC-SHELL-001)

라우터와 탭 사이 이동은 이 디렉터리에만 있다(`architecture_test.dart` "router and tab switching live in the shell").

| 파일 | 공개 인터페이스 | 사용처 |
|---|---|---|
| `app_router.dart` | `routerProvider`(유일한 `GoRouter`: `StatefulShellRoute` 4갈래(업무 갈래에 SPEC-ROUTINE-001의 `/routines/:id`) + 셸 밖 `/assistant`(자식 `plan`·`settings`·`new`·`places`·`dial`; SPEC-CHAT-001부터 `dial`은 화면 없이 `/assistant`로 보내는 redirect뿐)·`/calls/:id/live`) SPEC-CHAT-003부터 첫 갈래가 대화 칸(`/`, 그 위 `/calls/new`·`/plan`·`/places`·`/chat/settings`)이고 `/assistant`와 자식은 넘김뿐. | `core/router/app_router.dart`(다시 내보내기) |
| `routes.dart` | `RouteNames`(today, new-call, plan, inbox, task, history, me, settings, assistant, assistant-plan, assistant-settings, assistant-new, assistant-places, assistant-dial, live-call, routine), `AppTab`(today `/`, tasks `/inbox`, history `/history`, me `/me`) SPEC-CHAT-003부터 `today` → `chat`, 비서 아래 이름 다섯을 없애고 `places`·`chat-settings`를 더함(`assistant`는 넘김), `AppTab.today` → `AppTab.chat`. | 셸, 기능 화면 |
| `navigation.dart` | `registerTabShell`, `openTask(router, id)`(쌓인 화면을 최대 32번 닫고 `goNamed(inbox)` + `pushNamed(task)`), `openTab(router, tab)`(등록된 셸의 `goBranch`, 없으면 `go`), `openAssistant(router, text:, fill:)`, `closeAssistant`(첫 화면이면 오늘로), `openAssistantPlan`·`openAssistantSettings`·`openAssistantManual`·`openAssistantPlaces(router, start)`(비서의 자식 경로, 장소 선택은 SPEC-PLACE-001), `openSettings`(비서 아래면 `/assistant/settings`, 아니면 `/settings`), `openLiveCall`·`closeLiveCall`(첫 화면이면 `openTask`), (SPEC-AUTOPILOT-001의 SCR-A02 이동 함수 넷 `openAssistantDial`·`editAutoDial`·`replaceAutoDialWithPlan`·`cancelAutoDial`은 SPEC-CHAT-001에서 지움), `taskLocation`, `liveCallLocation`, `openRoutine(router, id)`(`openTask`처럼 쌓인 화면을 닫고 업무 탭 위에 `/routines/:id`, SPEC-ROUTINE-001). SHELL의 `submitFromAssistant`는 SPEC-ASSIST-001에서 지움. SPEC-CHAT-002: `openAssistantForApproval(router)`(비서가 맨 위면 그대로, 비서 자식 경로면 비서까지 닫고, 아니면 쌓인 화면을 최대 32번 닫고 글 방식으로 비서를 엶), `assistantLocation(router)` SPEC-CHAT-003부터 `closeAssistant`를 지우고 `openAssistant`는 대화 가지만 첫 화면으로(`goBranch(initialLocation: true)`), 비서가 여는 화면은 대화 갈래 경로(`/plan`·`/places`·`/chat/settings`·`/calls/new`), `isChatOnTop`·`chatRequestsOf`를 더함(아래 SPEC-CHAT-003 추가분). | 오늘·업무·기록, 계획 카드, 직접 입력, 승인 스낵바, 비서, 통화 상세·통화 중 화면 |
| `tab_scaffold.dart` | `TabScaffold`(`Scaffold`가 아닌 `Material` + `Column`, 탭 화면에는 탭 바 위 높이의 `MediaQuery`), `BranchStack`(`IndexedStack` + 숨은 갈래 `HeroMode` 끔), `TabScrollScope`(탭 첫 화면 스크롤, 다시 누르면 맨 위로) SPEC-CHAT-003부터 떠 있는 알약 네 칸(가운데 비서 단추 없음), `RootCoverScope`. | `app_router.dart`, 탭 첫 화면 |
| `kind_registration.dart` | `taskKindCatalogProvider`(`call`, SPEC-ROUTINE-001부터 `reminder`도 등록), `taskKindPresentersProvider`, `presenterForTask(ref, task)`, `CallKindPresenter`, `ReminderKindPresenter`(종 아이콘 행 `Key('kind-reminder-row')`), `TaskDetailRoute` | 업무·기록·오늘, `app_router.dart` |
| `task_feed.dart` | `taskListProvider`, `taskGroupsProvider`, `historyDaysProvider`, `reloadTasks`, `refreshTasks` | 오늘·업무·기록, 탭 바 배지 |
| `request_intake.dart` | `requestTemplatesProvider`(예시 템플릿), `recentPlacesProvider`(최근 장소, 불러오는 중·실패면 `null`), `requestIntake(ref, messenger, text)` → `IntakeResult?`(`/v1/intake`, 404면 빈 `missing`의 결과라 계획 카드로, 그 밖의 실패는 스낵바 뒤 `null`; SPEC-PLACE-001에서 `requestPlanDraft`를 바꿈). SPEC-CHAT-001에서 스낵바를 띄우지 않는 `requestIntakeResult(ref, text)` → `IntakeOutcome`(`result`, `error`)를 더했고(대화가 오류를 비서 말로 보임), `requestIntake`는 이를 감쌈(지금 부르는 곳 없음). 비서가 `features/calls`를 가져오지 않게 하려고 둔 파일(SPEC-ASSIST-001, plan §B 밖) | `features/assistant` |
| `place_search.dart` | `placesRepositoryProvider`(`kolbi_core` `PlacesRepository`), `locationReaderProvider`(기본 `PlatformLocationReader`, 시험은 가짜) (SPEC-PLACE-001) | `features/places` |
| `server_info.dart` | `currentServerInfo(ref)`(이미 읽은 `/v1/config` 값, 없으면 `null`이며 읽기를 시작함), `serverInfoWithin(ref, timeout)`(실패·시간 초과는 `null`) (SPEC-AUTOPILOT-001) | `features/assistant`, `features/places` |
| `chat_cards.dart` | 대화 카드 등록부(SPEC-CHAT-001 design.md §2.2, 작업 종류 등록부와 같은 방식): `ChatCardHandle`(`apply(ChatCommand)`, `pause`, `userActed`), `ChatStartResult`(`ChatStarted`, `ChatStartFailed`), `ChatPendingView`, `ChatCardCallbacks`(대화 제어기를 붙잡은 함수 묶음), `ChatCardRegistry`, `chatCardRegistryProvider`. 비서는 통화·장소 기능의 카드를 이 등록부로만 그린다(기능끼리 가져오지 않음). SPEC-CHAT-002부터 승인 카드 손잡이 `ChatApprovalLink`(비서가 가짐)·`ChatApprovalTarget`(승인 카드 상태가 구현)과 `ChatApprovalView` | `features/assistant`, 카드 위젯 |
| `chat_approvals.dart` (SPEC-CHAT-002) | `ChatApprovalFocus`((작업 ID, 승인 ID) 쌍), `chatApprovalFocusProvider`, `chatApprovalQueueProvider`(대화에서 만든 작업의 대기 중 통화 중 승인, `chatApprovalQueue`로 줄 세움; 자리·말 명령·띠·만료 요약이 이 목록 하나를 읽음), `chatLiveCallProvider`, `openApprovalInChat(ref, router, taskId, approvalId)`(초점을 정하고 `openAssistantForApproval`, 끝난 승인이면 "그 승인 요청은 이미 끝났어요"), `isChatApproval`, `approvalStatusOf` | `approval_listener.dart`, `inbox_screen.dart`, `assistant_screen.dart` |
| `routine_feed.dart` | `routinesRepositoryProvider`, `notificationSchedulerProvider`(기본 `PlatformNotificationScheduler`), `urlOpenerProvider`(기본 `PlatformUrlOpener`), `hasRoutinesProvider`, `routineLiveEventsProvider`(`calls_controller.dart`의 `liveMessagesProvider`에서 반복 이벤트만), `routineLiveStatusProvider`, `reminderListWait`(2초), `handleReminderTap(container, payload)`(목록의 값만 쓰고 `openUrlCheck`로 다시 봄; 목록 확인 실패·시간 초과·지워짐·멈춤이면 열지 않고 `openRoutine`, 열기 실패면 T07 + "정한 곳을 열지 못했어요"), `startReminderTaps`, `startRoutines`(앱 시작: OS 상태·목록 읽기 → 맞추기, 누름 등록), `RoutineGroup`·`showRoutineSheet` 다시 내보내기 (SPEC-ROUTINE-001) | `main.dart`, `features/routines`, `features/inbox`, `features/assistant` |

### SPEC-AUTH-001 추가분(앱, 2026-12-17~26)

| 파일 | 공개 인터페이스 | 내용 |
|---|---|---|
| `shell/account_session.dart` | `AuthController`(`authControllerProvider`), `AuthState`, `AuthMode`, `AuthStage`(`loggedOut`·`consent`·`phone`·`name`·`ready`), `AuthNotice`, `AuthGate`, `AuthRefresh`, `DeviceAccounts`, `startAuth`, `loginMethodsFor`, `secretStoreProvider`, `sessionTokensProvider`, `authClientProvider` | 로그인 상태 한 곳. 라우터 문지기, 로그인·계정 화면이 읽는다. `DeviceAccounts`는 기기 자료를 계정별로 두어 다른 계정의 기록을 지우지 않고 숨기고, 탈퇴한 계정 것만 지운다. 첨부 읽기 동의(`attachmentReadConsent.<계정>`)와 [나중에 할게요](`auth.phoneLater.<계정>`)도 계정별이다 |
| `shell/phone_check.dart` | `PhoneCheckButton`, `phoneVerificationLine`, `callbackNumberToSend`, `confirmedNumberIsCallback` | 실제 전화 전에 번호 확인이 필요할 때 보이는 단추, 새 통화에 회신 번호를 보낼지 정하는 한 곳(실제 전화 서버이면서 번호를 확인하는 서버에는 보내지 않음) |
| `core/auth/login_port.dart` | `LoginMethod`(`kakao`·`apple`·`google`·`fake`), `ProviderLogin`, `LoginCancelled`, `fakeLoginDefine` | 로그인 제공자 포트 |
| `core/config/build_mode.dart` | `BuildMode`, `buildModeProvider`, `releaseServerUrl`, `appUpdateRequiredProvider`, `NoServerClient`, `appUpdateLine` | 출시 빌드와 개발 빌드의 구분 |
| `features/account/data/login_methods.dart` | `KakaoSignIn`(`kakao_flutter_sdk_user`), `AppleSignIn`(`sign_in_with_apple`) | Google 로그인은 `google_sign_in` 한 곳 규칙에 따라 `features/connections/calendar/google_calendar_adapter.dart`의 `PlatformGoogleSignIn`(메일·캘린더 권한은 요청하지 않음) |
| `features/account/data/device_secret_store.dart` | `DeviceSecretStore`(`flutter_secure_storage`) | 토큰은 보안 저장소에만 |
| `features/account/presentation/login_screens.dart` | 시작·소개·로그인·동의(만 14세 이상)·이름 화면 | `AuthPaths` 경로 |
| `features/account/presentation/account_screen.dart` | `AccountScreen`, `WithdrawScreen` | 로그인 방법, 확인된 번호, 로그아웃, 탈퇴(지울 것·남는 것, 통화 중이면 끊을지 확인) |
| `features/account/presentation/phone_screen.dart` | `PhoneScreen(onboarding:)` | 번호 입력 → 6자리 인증번호. 가입 흐름과 `/verify-phone` 둘 다 |

## 공용 패키지 (`packages/`, SPEC-MODULE-001)

| 패키지 | 파일(`lib/src/`) | 배럴 |
|---|---|---|
| `kolbi_core`(순수 Dart) | `models/call_models.dart`, `models/intake_models.dart`, `models/counterparties.dart`, `follow_up.dart`, `approval_comment.dart`(상수·`codePointLength`·`truncateToCodePoints`·`withQuickReply`·`hasSensitiveDigits`), `network/api_client.dart`, `network/live_channel.dart`, `format/formatters.dart`, `format/korean_particle.dart`, `data/calls_repository.dart`(이벤트·`CallsRepository`), `models/place_models.dart`·`data/places_repository.dart`·`places/place_intent.dart`(SPEC-PLACE-001), `models/routine_models.dart`·`data/routines_repository.dart`·`routines/{next_occurrence,alarm_plan,reminder_text,open_url,reminder_intent}.dart`·`kinds/reminder_kind.dart`(SPEC-ROUTINE-001), `autopilot/autopilot.dart`(SPEC-AUTOPILOT-001), `chat/chat_entries.dart`·`chat/chat_commands.dart`·`chat/conversation_store.dart`(SPEC-CHAT-001), `kinds/task_kind.dart`, `kinds/call_kind.dart`, `tasks/task_groups.dart`, `tasks/task_steps.dart` | `lib/kolbi_core.dart` |
| `kolbi_ui`(Flutter) | `theme/tokens.dart`, `theme/app_theme.dart`, `theme/fonts.dart`(`registerKolbiFontLicenses`), `theme/immersive_theme.dart`(`KolbiTheme`), `widgets/orb.dart`(`KolbiOrb`, `KolbiOrbState`), `widgets/common.dart`, `widgets/status_chip.dart`(`StatusChip`, `StatusCategory`), `widgets/outcome_card.dart`, `widgets/transcript_view.dart`, `widgets/step_timeline.dart`, `widgets/briefing_card.dart`, `widgets/tab_badge.dart`, `widgets/chat_bubble.dart`(`KolbiChatBubble`, `KolbiChatNote`, SPEC-CHAT-001), `widgets/chat_card.dart`(`KolbiChatCard`, SPEC-CHAT-001), `kinds/task_kind_presenter.dart`, `input/code_point_formatter.dart`(`CodePointLengthLimitingFormatter`) | `lib/kolbi_ui.dart` |

`kolbi_ui`의 SPEC-DESIGN-001 추가분:

| 이름 | 위치 | 내용 |
|---|---|---|
| `StatusCategory` | `widgets/status_chip.dart`(배럴 공개) | 상태 칩 다섯 범주 `waiting`·`active`·`needsApproval`·`done`·`failed`. 작업 상태 9개 × 대기 승인 여부 2개(18칸)를 이 다섯으로 나눈다(plan §A.2). 대기 승인이 있으면 어떤 상태든 `needsApproval` |
| `StatusChip.category(category, label)` | 같은 파일 | 작업 상태가 아닌 것(결과 종류 등)을 범주 색·아이콘으로 그리는 생성자. 깜박이는 점은 없다. 이때 `status`는 `null`(`TaskStatus?`). 기존 `StatusChip(status, needsApproval:)` 생성자는 그대로다 |
| `StatusChip.iconOf`, `StatusChip.category`(getter) | 같은 파일 | 범주별 아이콘(서로 다른 모양 다섯)과 칩의 범주를 돌려주는 공개 도우미 |
| `AppColors` | `theme/tokens.dart`(내부) | 06 §3.1~§3.3 색 상수. 배럴에서 내보내지 않는다 |
| `registerKolbiFontLicenses()` | `theme/fonts.dart`(배럴 공개) | Pretendard OFL 문구를 `LicenseRegistry`에 등록. 앱 `main.dart`가 `runApp` 전에 호출한다(SPEC-SHELL-001) |

SPEC-SHELL-001 추가분(작업 종류·단계·묶음):

| 이름 | 위치 | 내용 |
|---|---|---|
| `TaskKindDescriptor`, `TaskKindCatalog`, `UnknownTaskKind`, `DuplicateTaskKindError`, `kCallKindId` | kolbi_core `kinds/task_kind.dart` | 작업 종류의 화면 밖 절반(`id`, `isKnown`, `statusLabel`, `parseDetails`, `steps`)과 등록부. 같은 id를 두 번 등록하면 오류, `kind` 값이 없으면 `call`, 모르는 값이면 `UnknownTaskKind` |
| `CallTaskKind` | kolbi_core `kinds/call_kind.dart` | `call` 종류. 단계는 `taskSteps` |
| `TaskStepId`, `TaskStepState`, `TaskStep`, `taskSteps(task)` | kolbi_core `tasks/task_steps.dart` | 6단계(요청 이해 · 연락처 확인 · 가능 여부 확인 · 내 승인 · 확정 · 결과 보고)와 상태(끝남·지금·대기·실패·건너뜀·취소), 단계마다 고정 설명 줄(SHELL design.md D2.2·D2.3). 상태 enum 이름은 `material_ui`의 `StepState`와 겹치지 않게 `TaskStepState` |
| `TaskGroups`, `groupTasks(tasks, now:)`, `isApprovalRequest(task)` | kolbi_core `tasks/task_groups.dart` | 승인 요청·진행 중·오늘 완료 수, 배지 수 = 승인 요청 수, 브리핑 수 = 승인 요청 + 진행 중. 승인 요청 규칙은 `isApprovalRequest` 한 곳에만 있다 |
| `HistoryDay`, `groupHistory(tasks, now:)` | 같은 파일 | 끝난 작업을 서울(UTC+9 고정) 날짜로 묶고 "오늘 · 11월 26일" / "어제 · …" / "11월 24일" 이름을 붙임 |
| `withSubjectParticle(name)` | kolbi_core `format/korean_particle.dart` | 끝 글자 받침으로 이/가를 붙임. 한글로 끝나지 않으면 "(이)가" |
| `TaskKindPresenter`, `UnknownKindPresenter`, `TaskKindPresenters` | kolbi_ui `kinds/task_kind_presenter.dart` | 작업 종류의 화면 절반(아이콘, 행 `buildRow`, 상세 `buildDetail`)과 표시자 등록부. 모르는 종류는 "이 작업은 앱을 업데이트하면 볼 수 있어요" |
| `KolbiStepTimeline` | kolbi_ui `widgets/step_timeline.dart` | CMP-34. 단계 줄마다 키 `task-step-<n>`, 읽기 라벨 "6단계 중 N단계, <이름>, <상태>". 첫 취소 단계 뒤는 숨김 |
| `KolbiBriefingCard` | kolbi_ui `widgets/briefing_card.dart` | CMP-37. 제목·한 문장·링크 |
| `KolbiTabBadge` | kolbi_ui `widgets/tab_badge.dart` | 업무 탭 배지. 0이면 숨김, 10 이상은 "9+". 읽기 문구는 탭이 맡음("업무, 승인 대기 N개") |

테스트: kolbi_core `test/task_kind_test.dart`, `task_steps_test.dart`(design.md D2.2 표를 행마다), `task_groups_test.dart`, `test/support/tasks.dart`; kolbi_ui `test/step_timeline_test.dart`(배지·브리핑 카드·표시자 등록부 포함); 앱 `shell_test.dart`, `inbox_test.dart`, `history_test.dart`, `today_test.dart`, `test/support/shell_support.dart`, `accessibility_test.dart`의 "shell screens meet the accessibility guidelines".

SPEC-ASSIST-001 추가분:

| 이름 | 위치 | 내용 |
|---|---|---|
| `KolbiOrb`, `KolbiOrbState` | kolbi_ui `widgets/orb.dart` | Iridescent AI Orb(06 §3.1). 상태 넷 `idle`·`listening`·`processing`·`responding`. 대기는 멈춤, 듣는 중은 숨쉬기, 처리 중은 빛 돌기, 응답 중은 물결. 움직임 줄이기면 `AnimationController`를 만들지 않는다. 마이크·음성을 다루지 않는 장식이며 같은 내용을 화면이 글자로 보인다 |
| `KolbiTheme.immersive()` | kolbi_ui `theme/immersive_theme.dart` | 비서와 통화 중 화면이 기기 모드와 무관하게 쓰는 몰입형 다크. SPEC-DESIGN-001 다크 테마(`AppTheme.dark()`) 그대로이며 값을 따로 두지 않는다 |
| `TranscriptView(agentName:)` | kolbi_ui `widgets/transcript_view.dart` | AI 말풍선 위 이름을 바꾸는 선택 인자(기본 "AI 비서"). 통화 중 화면은 "콜비"를 넘긴다(REQ-011) |

테스트(SPEC-ASSIST-001): kolbi_ui `test/orb_test.dart`; 앱 `assistant_test.dart`(받아쓰기 포트, 권한·실패·취소·글로 입력, Android 안내 2건, 접근성), `live_call_test.dart`, `test/support/fake_speech_recognizer.dart`, `architecture_test.dart`의 "speech and permission packages stay inside the assistant feature"·"platform files declare the microphone and speech permissions".

SPEC-PLACE-001 추가분(`kolbi_core`):

| 이름 | 위치 | 내용 |
|---|---|---|
| `Place`, `PlacePhoneCheck`, `PlaceSearchSource`, `PlaceSearchResult`, `PlaceSearchStart` | `models/place_models.dart` | `/v1/places/search` 응답 해석. 모르는 `phoneCheck`는 `invalid`, 모르는 `source`는 `unknown`(출처 줄 숨김), 예외 없음. `Place.callable`은 `ok`이고 번호가 있을 때만. `PlaceSearchStart`는 첫 검색어·`nearby`·초안 |
| `PlacesRepository.search(query, {near})` | `data/places_repository.dart` | `POST /v1/places/search`. 결과를 저장하지 않음 |
| `placeSearchStartFor(requestText, result)` | `places/place_intent.dart` | 번호가 없고 차단이 아니면 `PlaceSearchStart`, 아니면 `null`. 검색어는 접수 `placeQuery`(공백이 아니면, 30자)가 먼저이고, 없으면(옛 서버) 초안 이름 또는 문장의 대체 규칙. "근처" 여부는 늘 앱이 문장으로 정함. 예시 표는 서버 `domain/placeQuery.ts`와 같음 |
| `IntakeResult.placeQuery` | `models/intake_models.dart` | 문자열이면 담고 없거나 다른 타입이면 `null`(0.2.0) |
| `PhoneSource.search` | `models/intake_models.dart` | 앱 전용 출처 값, 표시 "검색 결과" |

테스트(SPEC-PLACE-001): 서버 `places/placeSearch.test.ts`, `places/kakaoLocalPlaceSearch.test.ts`, `http/places.test.ts`(경로 계약, 401·400·502·503, 저장·캐시·로그 금지 증명, 접수 `placeQuery`), `domain/placeQuery.test.ts`(공유 예시 표 24줄), `brain/openaiBrain.test.ts` 끝의 `placeQuery` 시험, `architecture.test.ts` 끝의 규칙 셋; `kolbi_core` `test/places_test.dart`(같은 예시 표, JSON 해석, 저장소 요청, `formatPhone` 대표번호 표); 앱 `places_test.dart`, `test/support/fake_places_repository.dart`, `test/support/fake_location_reader.dart`, `architecture_test.dart`의 "the location package stays inside the places feature"·"platform files declare coarse location only".

SPEC-ROUTINE-001 추가분(`kolbi_core`, Flutter·`timezone` 의존 없음):

| 이름 | 위치 | 내용 |
|---|---|---|
| `RoutineFreq`, `RoutineSchedule`, `Routine`, `RoutineDraft`, `RoutinePatch` | `models/routine_models.dart` | `/v1/routines` 해석. `tryFromJson`·`listFromJson`은 예외 없이 모양 틀린 항목을 건너뜀, 요일은 정렬·중복 제거, `RoutinePatch(clearOpenUrl: true)`는 `openUrl: null` |
| `RoutinesRepository`, `RoutinesEvent`(`RoutineUpdated`, `RoutineDeleted`) | `data/routines_repository.dart` | 경로 여섯(`list`, `create`, `update`, `pause`, `resume`, `delete`), `parseEvent`는 반복 이벤트 둘만 읽고 나머지는 `null`. 옛 `CallsRepository.parseEvent`는 반복 이벤트를 `null`로 버림(시험으로 고정) |
| `nextOccurrence(schedule, after:)`, `nextOccurrences(schedule, after:, count:)` | `routines/next_occurrence.dart` | 서울(+09:00 고정) 벽시계로 `after`보다 엄격히 뒤의 회차(UTC). 매월 29~31일은 짧은 달에 말일(OD-6). 예시 16줄 |
| `AlarmRepeatKind`, `AlarmRepeat`, `AlarmRequest`, `maxAlarmRequests`(60, SPEC-SCHED-001부터 56), `alarmPlanFor(routines, now:)`, `routineGroupOrder(routines, now:)` | `routines/alarm_plan.dart` | 멈춘 반복 제외, 매일 1개·매주 요일마다 1개(7요일이면 매일)·매월 1~28일 1개·29~31일은 한 번짜리 2개. 반복 하나에 많아야 6개, 전체 60개를 넘으면 첫 울림 시각 → `createdAt` → `id` → 반복 안 순서로 잘라 결과가 하나로 정해짐. `payload`는 `{routineId, openUrl}`. 묶음 순서는 다음 알림 시각 순, 멈춘 것 뒤 |
| `ReminderText`, `reminderTextFor(title)`, `reminderBody`, `scheduleLabel(schedule)`, `clockLabel(h, m)` | `routines/reminder_text.dart` | 잠금 화면 문구 "{가린 제목} 시간이에요" + 고정 본문, 금액 꼴과 숫자 4개 이상 사슬을 지움(예시 9줄 + 고정 입력 20줄). 일정 글자 "매주 월·수·금 오전 7:30"(예시 9줄) |
| `OpenUrlVerdict`, `OpenUrlCheck`, `deniedOpenUrlSchemes`, `openUrlCheck(value)` | `routines/open_url.dart` | 서버 `checkOpenUrl`과 같은 규칙과 같은 29줄 표 |
| `reminderDraftFor(text)` | `routines/reminder_intent.dart` | 비서 문장에서 알림 부탁을 알아보고 `RoutineDraft`(제목 40자, 일정)를 만듦. "알려 줘"류 부탁 말과 반복 말(매일·매주·요일·평일·주말·매달 등)이 있고 전화 말(전화·통화·예약·문의 등)이 없을 때만, 요일 묶음·조사·12시·독립 낱말 `반` 처리(예시 16줄) |
| `ReminderTaskKind`, `kReminderKindId` | `kinds/reminder_kind.dart` | 작업 종류 `reminder`(OD-9). 앱 등록부에만 등록하며 서버 `CallTask`에는 `kind`가 더해지지 않아 지금은 이 종류의 작업이 생기지 않음(회차 작업이 생기는 F-ROUT-04 SPEC에서 씀) |

테스트(SPEC-ROUTINE-001): 서버 `routines/openUrl.test.ts`(공유 표), `routines/routineStore.test.ts`, `routines/routineService.test.ts`(검증·판·한도·동시 만들기·직렬화), `http/routines.test.ts`(경로 계약, 스트림 이벤트와 스냅숏 불변, 거절 주소 되풀이 없음, 로그에 제목·주소 없음, `/v1` 불변), `architecture.test.ts` 끝의 규칙 셋; `kolbi_core` `test/routines_test.dart`, `test/reminder_intent_test.dart`; 앱 `routines_test.dart`(업무 탭 묶음, H06, 비서 분기, T07, 맞추기, 권한, 누름, 알림 없는 기기, 접근성), `test/support/fake_routines_repository.dart`·`fake_notification_scheduler.dart`·`fake_url_opener.dart`, `architecture_test.dart`의 "notification packages stay behind the routines ports"·"scheduling stays inexact"·"platform files declare boot rescheduling without exact alarms".

SPEC-AUTOPILOT-001 추가분(`kolbi_core`, Flutter 의존 없음):

| 이름 | 위치 | 내용 |
|---|---|---|
| `CallStartMode`(`auto`, `confirm`), `CallStartMode.parse` | `autopilot/autopilot.dart` | 없음 → `auto`, 모르는 값 → `confirm` |
| `autoDialCountdown`, `AutoDialOrigin`(`intake`, `place`), `AutoDialStart` | `autopilot/autopilot.dart` | 5초, 카운트다운에 넘기는 값(초안·출처·고른 곳 주소). SPEC-CHAT-001부터는 대화의 `CountdownPrompt.start`가 담음 |
| `isPracticeServer(server)` | `autopilot/autopilot.dart` | SPEC-SRV-001부터 `mode`가 있으면 `mode == 'practice'`, 없으면 `provider == 'simulated' && !realCalls` |
| `autoDialReady(result, server)` | `autopilot/autopilot.dart` | 접수 결과가 정해졌는지(규칙 1~6, 예시 표 15줄). 연습 서버의 휴리스틱 해석은 `missing` 빔·이름·E.164 번호·막히지 않음·번호 출처 부탁 문장 또는 지난 통화·부탁 5~1,000자 |
| `isRegionWord(word)` | `autopilot/autopilot.dart` | 끝말 `역`·`동`·`구`·`로`·`길`(업종 예외 목록 제외) 또는 고정 지역 이름 목록 |
| `autoPickFor(start, result, server, usedPosition:)` | `autopilot/autopilot.dart` | 걸 수 있는 첫 후보 또는 `null`(규칙 0~7, 예시 표 28줄). 실제 전화 서버(`realCalls == true`)·AI 해석·검색어 출처·4낱말 이하 30자 미만·지역/위치·카카오·관련성 |
| `newCallRequestFor(draft, requesterName:, callbackNumber:)` | `autopilot/autopilot.dart` | 손대지 않은 계획 카드의 [이대로 시작]과 같은 `NewCallRequest` |
| `ServerInfo.provider` | `models/call_models.dart` | `/v1/config`의 `provider`(선택, 글자가 아니면 `null`) |
| `PlaceKeywordFrom`, `PlaceSearchStart.keywordFrom` | `models/place_models.dart` | 첫 검색어 출처(서버 검색어·대상 이름·문장 규칙, 기본 `sentence`). `placeSearchStartFor`가 기록 |

테스트(SPEC-AUTOPILOT-001): `kolbi_core` `test/autopilot_test.dart`(두 예시 표, 지역 낱말, `provider` 해석, `CallStartMode.parse`, `keywordFrom`, `newCallRequestFor`), 앱 `test/autopilot_test.dart`(두 방식, 접수 갈래, 장소 갈래, 접근성·범위). 기존 시험 변경은 `assistant_test.dart`의 `'callStartMode': 'confirm'` 한 줄.

SPEC-CHAT-001 추가분(`kolbi_core` `chat/`, Flutter 의존 없음):

| 이름 | 위치 | 내용 |
|---|---|---|
| `ChatEntry`(봉인), `StoredChatEntry`(봉인), `chatSchemaVersion` | `chat/chat_entries.dart` | 대화 항목 아홉 종류. 저장용 넷 `UserSaid`·`AssistantSaid`·`Summary`·`ChatTaskStatus`만 `toJson`/`fromJson`(스키마 버전 1, `id`, UTC `createdAt`, `kind`, `payload`)을 가짐. `createdAt`은 늘 UTC |
| `Summary`, `SummaryKind`(`chosePlace`·`cancelled`·`movedOn`·`toPlanCard`·`toPlaceList`·`profileSaved`·`started`) | 같은 파일 | 대기 카드가 끝나며 남기는 고정 틀 한 줄. 곳 이름은 실제로 만든 작업의 `started`에만 담김(보이기만 한 곳은 저장되지 않음) |
| `ChatTaskStatus` | 같은 파일 | 대화에서 만든 작업의 진행 상태 항목(`taskId`, `targetName`; JSON `kind`는 `taskStatus`). 작업 상태 열거형 `TaskStatus`와 이름이 겹쳐 설계의 `TaskStatus` 대신 이 이름을 씀 |
| `Working`, `PendingEntry`(봉인: `ProfilePrompt`·`ConfirmPrompt`·`CountdownPrompt`·`PlacesPrompt`), `ChatPromptKind`, `ChatCandidate`, `ChatPrompt` | 같은 파일 | 처리 중 줄과 대기 카드 넷. JSON 변환이 없어 저장소에 들어갈 수 없음 |
| `ChatCommand`(봉인: `ChatCancel`·`ChatEdit`·`ChatStart`·`ChatSave`·`ChatPick`·`ChatAsk`·`NotACommand`), `ChatAskReason`, `chatCommandFor(sentence, prompt)` | `chat/chat_commands.dart` | 대기 카드에 대한 글·음성 명령을 기기 안 고정 규칙표로 읽음(OD-5). `ChatStart`는 새 5초 카운트다운일 뿐 작업을 만들지 않음. 이름으로 고르기는 후보 이름 전체가 같을 때만, 짧은 낱말이 둘 이상의 이름에 들어 있으면 되묻기 |
| `ConversationStore`(`entries`, `add`, `remove`), `MemoryConversationStore` | `chat/conversation_store.dart` | 대화 기록 포트. `StoredChatEntry`만 받음. SPEC-CHAT-004에서 여럿 지우기·모두 지우기·보존 기간·내보내기·받아들이기와 기기 어댑터(`DeviceConversationStore`)로 넓힘(아래 표) |

SPEC-CHAT-004 추가분(`kolbi_core` `chat/`, Flutter 의존 없음; `chat_entries.dart`는 바꾸지 않음):

| 이름 | 위치 | 내용 |
|---|---|---|
| `ChatRetention`(`days7` `7d`·`days30` `30d`·`days90` `90d`·`forever` `forever`, `parse`: 값이 없거나 모르면 `days30`) | `chat/chat_retention.dart` | 보존 기간(OD-1). `forever`는 시간으로 지우지 않음 |
| `chatEntryLimit`(1,000), `chatTextLimit`(2,000 코드 포인트), `chatRecordByteLimit`(262,144 바이트 = 256KB) | 같은 파일 | 레코드 상한(REQ-006) |
| `maskForStorage`, `sanitizeForStorage` | 같은 파일 | 저장 전 13자리 이상 숫자 사슬(구분 기호 `\s - . / – — − － ·`, 전각 숫자 포함, 상한 없음)을 `••••`로 가린 뒤 문자열마다 2,000자로 자름. 서버로 가는 요청은 가리지 않음(REQ-004, OD-4) |
| `entriesToKeep(entries, now, retention)` | 같은 파일 | 보존 기간 안의 항목(미래 시각 항목은 남김) |
| `chatDayOf`, `entriesOnDay`, `chatDayLabel`, `chatDayShortLabel` | 같은 파일 | 서울 날짜(UTC 자정 값, 업무 목록 날짜 묶음과 같은 규칙), 그날의 항목, 머리줄 "11월 29일 일요일"(다른 해면 "2025년 12월 31일 수요일"), 확인 창의 "11월 29일" |
| `ConversationStore` 넓힌 부분: `removeMany`, `clear`, `purge(now, retention)`(지웠으면 참), `purgeOtherProfiles`, `hiddenNewerRecord`, `exportAll`, `importAll(archive, {now, retention})` | `chat/conversation_store.dart` | 계정 확장 자리. 메모리 어댑터도 같은 규칙(REQ-015, `hiddenNewerRecord`는 늘 거짓) |
| `ChatArchive`(`schemaVersion`, `profileId`, `entries`=저장용 JSON 목록), `ChatRecordState`(`none`·`broken`·`current`·`newer`), `ChatRecordRead`, `decodeChatRecord`, `encodeChatRecord`, `limitForStorage`, `appendForStorage`, `importForStorage` | 같은 파일 | 레코드 `{schemaVersion, profileId, entries}` 읽기(던지지 않음, 깨지면 빈 대화, 높은 버전은 숨김)·쓰기, 상한 적용, 받아들이기(버전 1만, 아는 ID와 모르는 종류는 건너뜀, 시각 순으로 합치고 가리기·보존 기간·상한 적용) |

SPEC-CHAT-002 추가분(`kolbi_core` `chat/`, Flutter 의존 없음):

| 이름 | 위치 | 내용 |
|---|---|---|
| `ChatApprovalItem`, `chatApprovalQueue(tasks, {chatTaskIds, focus})` | `chat/chat_approval.dart` | 대화 승인 대기열: 대화에서 만든 작업의 대기 중 승인만, 초점 쌍 먼저, 그다음 요청 시각·만료 시각·작업 ID 순(OD-4 (A), OD-5) |
| `ChatApprovalCommand`(봉인: `ApprovalApprove`·`ApprovalReject`·`ApprovalNeedsButton`·`ApprovalAskBack`·`ApprovalHangUpAsk`·`NotApprovalCommand`), `chatApprovalCommandFor(sentence)`, `kSpokenApprovePrefixes`·`kSpokenApproveStems`·`kSpokenApproveTails` | 같은 파일 | 승인 카드가 있을 때의 말 규칙(design.md §5): 선택 동의 접두 + 승인 줄기 + 선택 공손 꼬리의 문장 전체 일치만 승인, 물음표가 어디든 있으면 승인하지 않음 |
| `SpokenApproveGate`, `spokenApproveGate(...)` | 같은 파일 | 말 승인 조건(대화 승인 하나, 머리로 2초, 보내는 중 아님, 입력 시작 때의 머리와 같음) |
| `approvalAmountFor(question)`, `approvalAmountLabel(won)` | 같은 파일 | 질문 문장의 금액 읽기(확신할 때만 값, OD-8 (B))와 "{금액}까지만" 칩 문구 |
| `maskCardNumbersForDisplay` | `chat/chat_retention.dart` | 대화 카드 읽기 표시 가림(전화번호·날짜 꼴 조각을 뺀 13자리 이상, OD-9 (A)). 저장 가리기 구분 기호에 밑줄 추가(OD-10 (B)) |
| `SummaryKind.approvalApproved`·`approvalRejected`·`approvalExpired`·`hungUp` | `chat/chat_entries.dart` | 새 요약 틀 넷(곳 이름 없음). 옛 앱은 읽지 못해 버림 |
| `chatCommandFor(sentence, prompt, {liveCall})`, `ChatAskReason.hangUp`, `chatCancelWords`, `chatPoliteTails` | `chat/chat_commands.dart` | "끊어"는 끊지 않고 답만, 승인 카드가 없을 때의 "승인"·"거절"은 "지금 기다리는 승인 요청이 없어요" |

SPEC-CHAT-005 추가분(대화 화면 디자인):

| 이름 | 위치 | 내용 |
|---|---|---|
| `chatThreadItems(entries)`, `ChatThreadItem`(`ChatDayItem`·`ChatTimeDivider`·`ChatEntryItem`), `ChatSide`, `ChatGroupPosition`, `chatClockLabel` | kolbi_core `chat/chat_layout.dart` | 저장 항목을 하루 머리줄·시간 구분선·묶음 자리·시각 표시가 붙은 표시 항목으로(시작 요약은 카드 위 비서 말로) |
| `chatTaskCardOf(task, now)`, `ChatTaskCard`, `ChatTaskPhase`, `ChatResultTone`, `chatElapsedLabel` | 같은 파일 | 업무 카드 모델(단계, 제목, 번호, 지난 시간, 통화 시간, 결과 표지, 결과 문장). 카드는 이 모델만 읽음 |
| `ChatEntity{kind, start, end, value}`, `ChatEntityKind`, `chatEntitiesFor(text, entities)` | kolbi_core `chat/chat_entities.dart` | 칩 구간. 글에서 찾지 않고 주어진 구간을 다듬기만 함(글 밖·빈·겹침·`••••` 덮음은 버림). 소유자 원칙 2026-12-01 |
| `ChatAttachment`, `AttachmentKind`, `attachmentRefusal`, `attachmentFileName`, `attachmentFilesToSweep`, 한도(`attachmentMaxCount` 10, `attachmentSendCap` 200MB, `attachmentFolderCap` 500MB) | kolbi_core `chat/chat_attachments.dart` | 첨부 값과 규칙: 종류 판정, 크기 글자, 파일 이름 꼴, 남길·지울 파일 계산 |
| `UserAttachment` | kolbi_core `chat/chat_entries.dart` | 저장 종류 `userAttachment`(스키마 1, 항목마다 `kind`·`name`·`size`·`mime`·`file`만). 어긋난 값이면 그 항목을 버림 |
| `KolbiChatTopBar`, `KolbiCoveredListView`, `KolbiTypingDots`, `KolbiCallWave`, `KolbiJumpButton` | kolbi_ui `widgets/chat_chrome.dart` | 떠 있는 위 막대(높이 56, 고대비면 흐림 없음), 막대 밑 기록을 의미 구역에서 뺀 목록, 점 세 개, 통화 파형, "새 메시지 N" 단추 |
| `KolbiLinkedText(text, entities:, onTap:)` | kolbi_ui `widgets/chat_text.dart` | 주어진 구간을 칩 글자로(점선 밑줄, 누를 곳 48, 칩마다 자기 의미 노드) |
| `KolbiAttachmentView`, `KolbiAttachmentTile`, `KolbiAttachmentStrip`, `KolbiAttachmentBubble`, `kAttachmentNotice` | kolbi_ui `widgets/chat_attachments.dart` | 첨부 타일·미리보기 줄·첨부 말풍선, "AI는 아직 첨부를 읽지 못해요"(말풍선 `notice: null`이면 숨김, SRV-002) |
| `KolbiChatBubble`(묶음 모양·시각·`entities`), `TranscriptView(lineBuilder:)` | kolbi_ui `widgets/chat_bubble.dart`, `transcript_view.dart` | 기존 생성자 그대로 선택 인자만 더함 |
| `ChatTaskActions`, `chatEntitySourceProvider`, `chatTaskListProvider` | 앱 `shell/chat_cards.dart` | 업무 카드 손잡이, 칩 구간 원천(SPEC-SRV-001부터 서버 구간, 처음엔 빈 목록이었음), 비서가 읽는 업무 목록(연결 시트의 위치 읽기 `ChatLocationPort`는 SPEC-INTG-001 sync 감사 1차 뒤 지움) |
| `AttachmentFileStore`(`MemoryAttachmentFileStore`·`DeviceAttachmentFileStore`), `attachmentFileStoreProvider` | 앱 `core/chat/attachment_files.dart` | 첨부 파일 저장소(기기: 앱 캐시 `chat_attachments/`, 웹·데스크톱·시험: 메모리) |
| `AttachmentPicker`, `PlatformAttachmentPicker`, `attachmentPickerProvider` | 앱 `features/assistant/attachments/attachment_picker.dart` | 고르기 포트와 `image_picker`·`file_picker` 어댑터 |
| `showChatEntryMenu`, `showChatPlusSheet`, `showChatMenuSheet`, `showChatTokenSheet`, `showChatConnectionsSheet`, `copyChatText` | 앱 `features/assistant/chat_menus.dart` | 항목 메뉴, [+] 시트, 메뉴 시트, 칩 시트, 연결 시트 |

테스트(SPEC-CHAT-005): `kolbi_core` `test/chat_layout_test.dart`, `chat_entities_test.dart`, `chat_attachments_test.dart`; `kolbi_ui` `test/chat_chrome_test.dart`; 앱 `test/chat_design_test.dart`(위 막대·입력 막대·메뉴·스크롤·세 크기 배치), `chat_task_card_test.dart`(업무 카드·승인 연결·결과 말풍선·통화 끝 알림·주입한 구간의 칩), `chat_attachment_test.dart`(첨부·정리·연결 시트), `architecture_test.dart`의 시험 셋(고르기·`path_provider` 경계, 플랫폼 문구와 Android 권한 빼는 줄).

SPEC-SRV-001 추가분(서버 새 필드를 읽는 쪽):

| 이름 | 위치 | 내용 |
|---|---|---|
| `ServerInfo.mode`·`features`·`has(feature)` | kolbi_core `models/call_models.dart` | 앱은 `features`에 있는 기능만 켬(`idempotency`·`task_conditions`·`intake_target`·`approval_details`·`entities`·`failure_code`·`place_relevance`) |
| `NewCallRequest.conditions`·`idempotencyKey`·`withIdempotencyKey`, `newIdempotencyKey()` | 같은 파일 | 조건을 따로 싣고(옛 서버용 `goal` 꼬리도 그대로), 키는 `CallsRepository.create`가 `Idempotency-Key` 머리로만 보냄 |
| `ApprovalKind`(`needsButton`), `ApprovalRequest.kind`·`amountWon`·`options`, `CallTask.failureCode`·`conditions`, `TranscriptEntry`·`CallOutcome`의 `entities` | 같은 파일 | 옛 서버면 모두 null·빈 값 |
| `IntakeResult.targetKind`·`placeQuerySource`·`nearby`·`callAt`·`callAtRequested`·`entities`·`scheduled` | kolbi_core `models/intake_models.dart` | 비서 갈래(사람·걸 시각)의 입력 |
| `PlaceRelevance`, `PlaceSearchResult.firstRelevance`, `PlacesRepository.search(judgeFirst:)` | kolbi_core `models/place_models.dart`, `data/places_repository.dart` | 서버 관련성 판단 |
| `entitiesFromJson` | kolbi_core `models/entity_json.dart` | 서버 `EntitySpan` 목록을 `ChatEntity`로 |
| `entitiesForText(text, tasks:, intake:)` | kolbi_core `chat/chat_entity_source.dart` | 한 글의 칩 구간을 업무(요약·통화 글)와 해석 응답에서 찾음 |
| `failureReasonText(code)` | kolbi_core `chat/chat_layout.dart` | 이유 줄(모르는 값은 "전화를 마치지 못했어요") |
| `SpokenApproveGate.needsButton` | kolbi_core `chat/chat_approval.dart` | 돈 종류는 말·글 승인 대신 안내 줄(OD-1 (B)). `approvalAmountFor`는 지움 |
| `autoPickFor` | kolbi_core `autopilot/autopilot.dart` | 지역 낱말·업종 줄기 규칙 대신 사람·걸 시각·`firstRelevance` |
| `createWithOneResend`, `idempotencyReusedLine` | 앱 `features/calls/presentation/chat/chat_call_start.dart` | 같은 키 한 번 다시 보내기 |
| `ChatIntakeEntities`, `chatIntakeEntitiesProvider` | 앱 `shell/chat_cards.dart` | 해석 응답 구간을 화면 메모리에만 |
| `KolbiLinkedText(inlineColor:)` | kolbi_ui `widgets/chat_text.dart` | 사용자 말풍선의 글 안 칩(말풍선 글자색·밑줄, 웹 검토 수정 `a0db2fb`) |

테스트(SPEC-SRV-001): 서버 `brain/models/{routes,router,providers,eval}.test.ts`, `brain/aiBrain.test.ts`, `http/idempotency.test.ts`·`srvIntake.test.ts`, `domain/{idempotency,approvalDetails,entities,seoulTime}.test.ts`, `services/{fastPlan,failureCode,approvalDetails.service}.test.ts`; `kolbi_core` `test/server_info_test.dart`·`calls_repository_headers_test.dart`·`chat_entity_source_test.dart`; 앱 `test/srv_features_test.dart`; `kolbi_ui` `test/chat_chrome_test.dart`의 사용자 말풍선 칩 시험.

테스트(SPEC-CHAT-002): `kolbi_core` `test/chat_approval_rules_test.dart`(대기열, 승인 말 표 40줄, 말 승인 조건, 금액 읽기 26줄), `chat_commands_test.dart`(끊기 말 12줄, 요약 틀 왕복), `chat_store_test.dart`(표시 가림 12줄, 밑줄), 앱 `test/chat_approval_test.dart`(AC-001~AC-007, AC-010~AC-017, AC-019, 웹 검토 셋), `test/chat_call_test.dart`(AC-008, AC-009, 통화 글 저장 안 함).

테스트(SPEC-CHAT-004): `kolbi_core` `test/chat_store_test.dart`(가리기 예시, 레코드 읽기 규칙, 보존 기간, 서울 날짜, 보관본), `test/support/conversation_store_contract.dart`(포트 공통 시험, 메모리·기기 어댑터가 같이 돌림), 앱 `test/chat_storage_test.dart`(AC-001~AC-016). CHAT-001 시험 `chat_test.dart`·`chat_countdown_test.dart`와 `places_test.dart`는 키 목록 단언을 "대화 키 밖"으로 바꿈.

SPEC-SCHED-001 추가분(예약 전화와 사람 상대):

| 이름 | 위치 | 내용 |
|---|---|---|
| `scheduledLabel`, `scheduledLongLabel`, `QuietHour`·`quietHourOf`, `seoulToUtc`, `seoulIsoOf`, `ScheduleRange`·`scheduleRangeOf`, `scheduleMinLead`·`scheduleHorizon` | `kolbi_core` `format/seoul_time.dart` | 서울 고정 표시("내일 오전 10:00" 등), 22~07시 안내 줄, 1분~30일 범위, 서버로 보낼 `+09:00` ISO |
| `DeviceContact`, `ContactCandidate`, `matchContacts(queries, contacts)`, `maxContactCandidates`(5), `maskPhoneMiddle` | `kolbi_core` `contacts/contact_match.dart` | 얕은 비교(공백 빼고 소문자, 같음 먼저 그다음 포함, 번호마다 하나, 010 먼저) |
| `TaskStatus.scheduled`, `CallTask.callAt`·`targetKind`, `NewCallRequest.callAt`·`targetKind`, `IntakeResult.contactQueries`, `CallsRepository.reschedule` | `kolbi_core` `models/`, `data/calls_repository.dart` | 서버 새 필드 읽기와 `POST /v1/tasks/:id/reschedule` |
| `TaskGroups.scheduled`(예정), `ChatTaskPhase.scheduled`, 단계 줄의 예약 | `kolbi_core` `tasks/`, `chat/chat_layout.dart` | 예정 묶음(이른 시각 순, 진행 중으로 세지 않음), `missed`·`schedule_blocked` 이유 줄 |
| `ConfirmPrompt.scheduleMode`·`callAt`·`targetKind`, `ContactPickPrompt`, `ChatPromptKind.contactPick`, 예약 모드 명령 안내 | `kolbi_core` `chat/chat_entries.dart`, `chat/chat_commands.dart` | 예약 모드 카드와 연락처 고르기 카드. "예약해" 낱말 규칙은 두지 않음 |
| `PlaceSearchStart.scheduleMode`·`callAt`·`forSchedule`, `AutoDialStart.targetKind`, `withObjectParticleKo` | `kolbi_core` `models/place_models.dart`, `autopilot/`, `format/korean_particle.dart` | 장소를 고른 뒤 예약 모드로 이어 감 |
| `ScheduledCallNotice`, `callNoticePlanFor(calls, now:)`, `callNoticeBody`, `maxAlarmRequests`(56) | `kolbi_core` `routines/alarm_plan.dart` | 예약 알림 이른 8개, id 10000부터, 반복 상한 60 → 56 |
| `ContactsPort`, `ContactsPermission`, `contactsPortProvider`, `contactsConsentDeclinedProvider` / `PlatformContacts` / `showContactsConsentSheet`·`contactsPurpose` / 고르기 카드 | 앱 `features/assistant/contacts/` | 연락처 포트·어댑터(유일한 `flutter_contacts` import)·허락 시트·고르기 카드 |
| 예약 모드 확인 카드, `schedule_time_sheet.dart`, 업무 카드의 예약 상태·[시간 바꾸기]·[취소] | 앱 `features/calls/presentation/chat/` | `chat_call_start.dart` 단일 출입구 그대로 |
| `ScheduledCallAlarms`, `scheduledCallNoticesProvider`, `NotificationScheduler.replaceCallNotices` | 앱 `shell/scheduled_call_alarms.dart`, `shell/task_feed.dart`, `features/routines/alarms/` | 업무 목록이 바뀌면 예약 알림만 바꿈(반복 맞추기와 따로, id 범위로 나눔) |

SPEC-INTG-001 추가분(연결 서비스 1단계):

| 이름 | 위치 | 내용 |
|---|---|---|
| `ConnectionId`, `ConnectionGroup`, `ConnectionStatus`, `PermissionView`, `GoogleCheck`, `connectionStateFor`, `googleCalendarStateFor`, `ConnectionInfo`·`connectionInfoOf`, `calendarConsentVersion`(1), `deviceMailNotice`, `lastUsedLabel` | `kolbi_core` `connections/connection.dart` | 연결 상태 표 둘과 연결마다의 설명 문장(읽는 것·쓰는 것·밖으로 보내는 것·보내지 않는 것) |
| `TimeRange`, `CalendarEventView`, `busyWindow`(14일), `busyMaxRanges`(30), `busyMaxRangeLength`(24시간), `busyRangesFor`, `dedupeEvents`, `overlapping` | `kolbi_core` `connections/busy_times.dart` | 바쁜 구간(시작·끝만, 종일은 서울 날짜, 합치고 나눔), 기기·Google 중복 합치기, 겹침 |
| `MapApp`(카카오맵·Google 지도·기기 지도), `MapPlatform`, `mapLinkFor`, `webMapLinkFor`, `kakaoPlaceIdFor` | `kolbi_core` `connections/map_links.dart` | 링크만, API 키·위치 없음 |
| `CalendarEventDraft`, `calendarEventDraftFor(task)`, `calendarDraftTimeLabel`, `calendarDraftNote` | `kolbi_core` `connections/calendar_draft.dart` | 서버 AI `outcome.appointment`로만 일정 초안 |
| `NewCallRequest.busyTimes` | `kolbi_core` `models/call_models.dart` | 만들기 본문의 `busyTimes`(비면 키 없음) |
| `CalendarPort`·`DeviceCalendarPort`·`GoogleAuth`·`CalendarFailure`·`forbidRealAdapterInTests` / `DeviceCalendarAdapter` / `GoogleCalendarAdapter`·`PlatformGoogleAuth` / `FakeDeviceCalendar`·`FakeGoogleAuth` | 앱 `features/connections/calendar/` | 포트와 어댑터(각 패키지를 가져오는 유일한 파일), 검토 모드 가짜 |
| `ConnectionsScreen`, 상세 시트, `calendar_consent_sheet.dart`, `calendar_add_sheet.dart` | 앱 `features/connections/` | 연결 화면·동의·일정 넣기 미리 보기 |
| `fakeConnectionsEnabledProvider`·`useFakeConnections`, `ConnectionPrefs`, `connectionStatusOf`, `connectedCalendars`, `GatedLocationReader`, `busyTimesFor`·`busyTimesSourceProvider`, `openPlaceInMap`, `connectConnection`·`disconnectConnection`·`checkGoogleOnce`, `openCalendarAddSheet` / `ConnectionsList` / `FakeConnectionsBanner` | 앱 `shell/connections.dart`, `shell/connections_list.dart`, `shell/fake_connections_banner.dart` | 기능끼리 가져오지 않게 셸에 둔 다리 |
| `createWithOneResend(..., busy:)` | 앱 `features/calls/presentation/chat/chat_call_start.dart` | 대화·계획 카드·업무 화면 만들기가 바쁜 구간을 한 번 계산해 같은 객체로 다시 보냄, 400 `invalid_busy_times`면 구간 없이 새 키로 한 번 |

SPEC-INTG-002 추가분(연결 서비스 2단계):

| 이름 | 위치 | 내용 |
|---|---|---|
| `MailQuery`·`clampMailQuery`·`gmailQ`·`graphSearch`, `MailMessage`·`prepareMailBatch`·`clampMailRequest`, `MailReading`·`MailItem`·`MailSource`, `mailHistoryLine`·`stripContactLike` | `kolbi_core` `models/mail_models.dart` | 검색어·묶음 한도, 결과 모양, 다음 해석용 요약 한 줄(모두 순수 함수) |
| `htmlToText` / `mailStateFor`·`mailConsentVersion`·`outlookCalendarConsentVersion` / `mailEventDraftFor` | `kolbi_core` `mail/html_text.dart` / `connections/connection.dart` / `connections/calendar_draft.dart` | HTML 메일을 글로, Gmail·Outlook 상태, 메일 항목의 일정 초안 |
| `MailPort`·`MailFailure` / `GmailMailAdapter` / `GraphMailAdapter` / `FakeMailPort` | 앱 `features/connections/mail/` | 메일 포트와 어댑터, 검토 모드 예시 메일함 |
| `MicrosoftAuth`·`PlatformMicrosoftAuth`, `OutlookCalendarAdapter` | 앱 `features/connections/microsoft_auth.dart`, `calendar/outlook_calendar_adapter.dart` | Microsoft 로그인(항목별 권한), Outlook 기본 캘린더 |
| `runMailLookup`·`MailLookupOutcome`·`openMailItemCalendar`, `openCalendarAddSheetFor` | 앱 `shell/mail_lookup.dart`, `shell/connections.dart` | 대화가 메일과 일정 넣기에 닿는 셸 다리 |
| `MailLookupCard`·`MailLookupStatusCard` | 앱 `features/assistant/mail/mail_lookup_card.dart` | 결과 카드와 진행·실패 카드 |
| `checkMailRead`·`shapeMailReading`·`MAIL_READ_LIMITS` / `MailReadService` | 서버 `domain/mailRead.ts` / `brain/models/mailReadService.ts` | `POST /v1/mail/read`의 검사와 모델 호출 |

SPEC-CHAT-003 추가분(대화를 첫 칸으로, 결과·후속·알림):

| 이름 | 위치 | 내용 |
|---|---|---|
| `ChatPinnedStatus`, `chatPinnedStatus(groups, chatApprovalTaskIds)` | `kolbi_core` `chat/pinned_status.dart` | 고정 띠의 승인 대기·진행 중·예정 수(업무 묶음과 같은 수, 대화 승인은 한 번만), 가장 이른 예정 시각, 하나뿐일 때의 `singleTaskId`, 없으면 띠 없음 |
| `FollowUpKind`(여섯), `FollowUpChip`, `followUpFixedLabel`, `followUpChipLimit`(3), `followUpChipsFor(task)` | `kolbi_core` `chat/follow_up_chips.dart` | 서버 `nextActions`와 실행 조건만으로 칩을 고름(글을 읽지 않음, 같은 종류 하나, `call_again`은 그리지 않음), 없으면 구조 대체(캘린더·공유) |
| `NextAction`(`reminderTitle`·`reminderSchedule`), `CallOutcome.nextActions` | `kolbi_core` `models/call_models.dart` | 서버 필드 읽기 |
| `ChatRoutine{routineId, title}`, 요약 틀 `calendarAdded`, `ConfirmPrompt.editGoal` | `kolbi_core` `chat/chat_entries.dart` | 대화 알림 카드 기록 항목, 캘린더에 넣은 뒤 요약, [조건 바꿔 다시] |
| `isPhoneToken`, `buildShareText`(카드 번호 가림, 업체만 "전화 {번호}" 줄, 글 안 번호 꼴 가림) | `kolbi_core` `approval_comment.dart`, `follow_up.dart` | 공유 글 가림(OD-11 (B)) |
| `isChatOnTop`, `openAssistant`(대화 가지만 첫 화면), `chatRequestsOf`·`ChatRequest`, `rootCoverOf`·`attachRootCover` | 앱 `shell/navigation.dart` | 대화 칸 판정·열기·채울 문장 |
| `RootCoverObserver`, `RootCoverScope`, `isRouteShown` | 앱 `shell/route_cover.dart` | 루트 시트·대화 상자·통화 화면·다른 칸이 대화 칸을 가렸는지(계획 밖 안전 장치) |
| `chatTabReselectProvider`, `chatUnseenResultsProvider`, `chatResultDotProvider`, `chatScrollRequestProvider`, `chatPinnedStatusProvider`, `showTaskInChat`·`showTaskInChatFrom`, `recordTaskInChat`, `trackChatResults` | 앱 `shell/chat_tab.dart` | 다시 누름, 새 결과 점·수, "그 업무로", 대화 밖 업무 기록 |
| 고정 상태 띠와 목록 시트 | 앱 `shell/chat_pinned_bar.dart` | 할 일 있을 때만, `ResponsiveBody` 폭 |
| 떠 있는 알약 탭 | 앱 `shell/tab_scaffold.dart` | 네 칸, 높이 60 + 간격 8, 넓은 화면 최대 480 |
| `ChatWelcome`, `ChatProfilePrompt` | 앱 `features/assistant/chat_welcome.dart` | 빈 대화 첫 모습 |
| 결과 블록과 칩 줄 | 앱 `features/calls/presentation/chat/task_result_block.dart` | 약속·알아낸 내용 3줄 + "+N개 더"·해야 할 일, 칩 실행(캘린더 시트·확인 카드·알림 양식·공유·지도) |
| `RoutineForm` | 앱 `features/routines/routine_form_fields.dart` | 시트와 대화 양식 카드가 같이 쓰는 칸·검사 |
| 대화 양식 카드·알림 카드 | 앱 `features/routines/chat_routine_cards.dart` | "반복 알림 만들기"와 반복 안내 줄, 알림 카드(일정·다음 알림·스위치·[고치기]) |


SPEC-INTENT-001 추가분(목적 판단과 대화 안 알아보기):

| 이름 | 위치 | 내용 |
|---|---|---|
| `ChatIntent`, `IntentSource`, `Clarify`, `CardAction`·`CardActionKind`, `IntakeResult`의 `intent`·`intentConfidence`·`intentSource`·`clarify`·`lookupQuery`·`candidateIndex`·`reminder`·`cardAction`·`taskId`·`reply` | `kolbi_core` `models/intake_models.dart` | 서버 목적 필드 읽기(모르는 값은 `unclear`) |
| `LookupKind`, `LookupNotice`(안내 문구), `LookupActionKind`, `LookupSource`, `LookupCandidate`, `LookupNextAction`, `LookupResult`, `withoutTrackingValues(url)` | `kolbi_core` `models/lookup_models.dart` | `/v1/lookup` 응답과 저장 꼴, 출처 URL의 `utm_` 값만 지움 |
| `PendingCardKind`, `lookupCandidatesFrom(entries)`, `intakeContextFor(...)` | `kolbi_core` `chat/chat_context.dart` | 해석 요청 맥락(말풍선 6개·300자, 지금 카드, 업무 5개) |
| `ExactCommand`, `exactChatCommandFor(sentence)` | `kolbi_core` `chat/chat_commands.dart` | 남은 기기 명령(취소 9·걸기 2·끊기 3), 그 밖의 낱말 집합은 지움 |
| `LookupAnswer` 항목 | `kolbi_core` `chat/chat_entries.dart`·`chat_retention.dart` | 대화 기록 `lookupAnswer`(저장 때 카드 번호 가림·`utm_` 지움) |
| `CallsRepository.intake(..., context:)`·`lookup(query, kind, abortTrigger:)`·`lookupTimeout`(50초), `ApiClient.postWith` | `kolbi_core` `data/calls_repository.dart`, `network/api_client.dart` | 요청별 제한 시간과 끊기 |
| `routeFor(result, lookupEnabled:)`, `IntentRoute` 갈래 여덟, `AskChip`·`AskChipKind`, `commandForCard`, `callThreshold`·`lookupThreshold`, 줄 문구 | 앱 `features/assistant/intent_router.dart` | 갈래 결정(기준값은 여기에만) |
| `ChatIntentLine` | 앱 `features/assistant/clarify_chips.dart` | 되묻기·AI 없음·처리 줄과 칩(화면 메모리) |
| `LookupAnswerBlock`, `lookupShownSources`(3) | 앱 `features/assistant/lookup_answer_block.dart` | 답 블록 |
| `requestIntakeResult(..., context:)`, `requestLookup`·`LookupOutcome` | 앱 `shell/request_intake.dart` | 셸 다리(기능 간 import 없음) |
| `openTaskListInChat` | 앱 `shell/chat_pinned_bar.dart` | 업무를 못 집은 업무 문장의 목록 시트 |

SPEC-SRV-002 추가분(통화 중 지시, 승인 중 문장, 첨부 읽기):

| 이름 | 위치 | 내용 |
|---|---|---|
| `ChatIntent.callGuidance`·`approvalReply`·`callHangup`, `ApprovalReplyDecision`, `IntakeResult.approvalDecision`, `PhoneSource.attachment` | `kolbi_core` `models/intake_models.dart` | 새 갈래와 첨부 번호 출처(`autoDialReady`는 `text`·`history`만) |
| `DeviceApprovalCommand`, `deviceApprovalCommandFor(sentence)` | `kolbi_core` `chat/chat_approval.dart` | 기기에 남은 승인 명령(정해진 승인 말·정확한 취소·끊기), 옛 낱말 집합 지움 |
| `ApprovalReplyAction`(승인·거절·조건·말하기·버림), `approvalReplyActionFor(...)`, `kAiApproveConfidence`(0.85)·`kAiRejectConfidence`(0.8), `ApprovalReplyText` | `kolbi_core` `chat/chat_approval_reply.dart` | 서버 `approval_reply` 답을 받은 때의 카드 값으로 판단하는 관문 |
| `PendingCardKind.inCall`·`approval`, `IntakePendingChoice`, `pendingFor(...)`, `intakeContextFor(call:, ...)`, `attachmentFlowFor(entries)` | `kolbi_core` `chat/chat_context.dart` | 승인 > 부탁 카드 > 통화 중 순서, 첨부 흐름 계산(저장된 기록에서) |
| `sniffAttachmentMime`, `gifFrameCountOf`, `attachmentReadable`, `attachmentReadPlan`(그림 4·PDF 1·합 12MB), `AttachmentSkip`, `maskPhonesForStorage` | `kolbi_core` `chat/attachment_readable.dart` | 보낼 첨부 고르기와 저장 가림 |
| `AttachmentReadItem`, `AttachmentReadResult` | `kolbi_core` `models/attachment_read_models.dart` | `/v1/attachments/read` 응답 |
| `AttachmentReading`·`AttachmentReadingItem` 항목 | `kolbi_core` `chat/chat_entries.dart` | 대화 기록 `attachmentReading`(저장 때 번호·카드 번호 가림) |
| `GuidanceDelivery`, `GuidanceResult`, `ApprovalVia`, `CallsRepository.guidance(taskId, text)`·`decide(via:)`·`readAttachments(..., abortTrigger:)`·`attachmentReadTimeout`(45초) | `kolbi_core` `data/calls_repository.dart` | 새 경로 호출 |
| `PlanDraft.fromAttachment`·`asFromAttachment()` | `kolbi_core` `models/intake_models.dart` | 첨부 표지(메모리 전용) |
| `routeFor(..., inCall:, emptySentence:)`의 `CallGuidanceRoute`·`CallChoiceRoute`·`CallHangupRoute`·`NothingRoute`, `AskChip.guidance`·`newRequest` | 앱 `features/assistant/intent_router.dart` | 통화 중 갈래(부탁 카드를 닫지 않음) |
| 지시 노트 문장, `guidanceFailure(error)` | 앱 `features/assistant/in_call_chips.dart` | [통화에 전하기] 결과 문장 |
| 동의 시트, `AttachmentReadingBlock` | 앱 `features/assistant/attachments/attachment_read_consent.dart`·`attachment_reading_block.dart` | 첫 동의, "첨부에서 읽은 내용" 블록 |
| 동의 값 공급자 | 앱 `core/chat/attachment_read_consent.dart` | "내 정보" 스위치와 대화가 같이 씀 |
| `requestGuidance`, `requestAttachmentRead`·`AttachmentReadOutcome` | 앱 `shell/request_intake.dart` | 셸 다리 |
| `kAttachmentReadNotice` | `kolbi_ui` `widgets/chat_attachments.dart` | 입력 미리보기 안내("보내면 AI가 사진·PDF를 읽어요") |


`kolbi_ui` 추가분(SPEC-CHAT-001): `KolbiChatBubble`(사용자 말은 오른쪽·받아쓴 말은 마이크 아이콘, 비서 말은 왼쪽, 처리 중 줄은 도는 표시), `KolbiChatNote`(가운데 한 줄 요약), `KolbiChatCard`(대화 카드 틀: 머리·상태·본문은 함께 스크롤, 버튼 줄은 늘 보임).

테스트(SPEC-CHAT-001): `kolbi_core` `test/chat_commands_test.dart`(명령 예시 표 68줄, 저장 항목 직렬화, 메모리 저장소), `kolbi_ui` `test/chat_widgets_test.dart`, 앱 `test/chat_test.dart`(대화 배치·갈래·확인 카드·진행 상태 카드·이름 양식·접근성·SCR-A02 삭제·연습 서버 시연 대본), `test/chat_countdown_test.dart`(카운트다운 카드, 출입구, 비서 경로·장소 경로 이식). 앱 `test/autopilot_test.dart`는 SCR-A02 묶음을 지우고 남은 시험만 둠.

테스트(SPEC-DESIGN-001): `packages/kolbi_ui/test/`에 `theme_values_test.dart`(역할·분위기 짝·카드 선·글꼴 값), `tokens_contrast_test.dart`(대비 48쌍 + `#635BFF` 글자 금지), `status_chip_test.dart`(18칸 × 밝은·어두운)가 더해졌고, 앱에는 `app/test/design_contrast_test.dart`(디자인 화면 대비·기기 다크 모드), `app/test/font_overflow_test.dart`(실제 Pretendard로 360x640·글자 2배 넘침 검사)가 더해졌다.


SPEC-AUTH-001 추가분(`kolbi_core`, `auth/`):

| 이름 | 위치 | 내용 |
|---|---|---|
| `AuthTokenProvider`, `StaticTokenProvider` | `auth/auth_token_provider.dart` | 모든 요청과 실시간 연결의 토큰 출처(11 §6.1의 포트) |
| `SessionTokenProvider`, `StoredLogin`, `LoginPair`, `LoginEnd` | `auth/session.dart` | 접근·갱신 토큰 보관과 갱신. 401이면 갱신을 한 번만 하고(동시 요청은 같은 갱신을 기다림) 원래 요청을 한 번 다시 보냄. 새 쌍은 저장하자마자 한 번 씀 |
| `AuthClient`, `AuthConfig`, `LoginChallenge`, `AccountView`, `LoginResult` | `auth/auth_client.dart` | `/v1/auth/*`, `/v1/account*` 호출 |
| `SecretStore`, `MemorySecretStore` | `auth/secret_store.dart` | 보안 저장소 포트(앱은 `flutter_secure_storage`로 구현) |
| `ApiClient`·`LiveChannel` 바뀐 것 | `network/` | 토큰을 `Authorization` 머리글로 보내고(`ws_connect_io.dart`; 브라우저는 WebSocket 머리글을 못 넣어 웹 빌드 `ws_connect_web.dart`는 개발용 토큰을 주소에만 씀), 실시간 연결의 4401을 로그인 끝으로 다룸 |
---

Generated by /moai project on 2026-11-20; based on repository state at commit c95953f. Updated by /moai sync on 2026-11-27 for SPEC-UX-001 (state at c2e732d). Updated by /moai sync on 2026-11-27 for SPEC-MODULE-001 (state at 6cdf8af). Updated by /moai sync on 2026-11-27 for SPEC-APPROVAL/INTAKE/FOLLOWUP-001 (state at 8ad8239). Updated by /moai sync on 2026-11-27 for SPEC-DESIGN-001 (state at 5ee6eef). Updated by /moai sync on 2026-11-27 for SPEC-SHELL-001 (state at b67d452). Updated by /moai sync on 2026-11-28 for SPEC-ASSIST-001 (state at 477dac5). Updated by /moai sync on 2026-11-28 for SPEC-PLACE-001 (state at 2d84a91). Updated by /moai sync on 2026-11-29 for SPEC-ROUTINE-001 (state at 36d8f33). Updated by /moai sync on 2026-11-29 for SPEC-AUTOPILOT-001 (state at 6aa880d). Updated by /moai sync on 2026-11-29 for SPEC-CHAT-001 (chat entries, command table, conversation store port, chat cards, SCR-A02 removed; state at 6edb151). Updated by /moai sync on 2026-11-30 for SPEC-CHAT-004 (chat retention rules, widened ConversationStore, device adapter, change signal, ChatHistory, settings section, delete UI; state at 1d0e01f). Updated by /moai sync on 2026-11-30 for SPEC-CHAT-002 (chat approval rules, shell chat approvals, approval card and call text cards; state at 8026b9e). Updated by /moai sync on 2026-12-01 for SPEC-CHAT-005 (chat layout, entity spans, attachments, chat chrome widgets, shell task actions; state at c56319d). Updated by /moai sync on 2026-12-02 for SPEC-SRV-001 (model layer, idempotency, approval details, entity spans, failure codes, eval; app-side server fields; state at 3d60b6c). Updated by /moai sync on 2026-12-02 for SPEC-SCHED-001 (domain/schedule.ts, scheduler.ts, contactQueries, person prompt; seoul_time, contact_match, call notices, contacts adapter; state at d069bc2). Updated by /moai sync on 2026-12-03 for SPEC-INTG-001 (domain/busyTimes.ts, unavailableSection; kolbi_core connections, calendar ports and adapters, connections shell bridge; state at 70cee21). Updated by /moai sync on 2026-12-03 for SPEC-CHAT-003 (nextActions on the server, chat tab shell, pinned status, follow-up chips, reminder cards; state at 0be63fb). Updated by /moai sync on 2026-12-04 for SPEC-INTENT-001 (domain/intent.ts, domain/lookup.ts, search models, LookupService, practiceLookup, chat_context, lookup_models, intent_router, answer block; state at 2b59266). Updated by /moai sync on 2026-12-05 for SPEC-SRV-002 (guidance, attachments, vision and reasoning modules; in-call and approval intents; app approval gate, in-call chips, attachment consent and reading block; state at f1347c3). Updated by /moai sync on 2026-12-05 for SPEC-PROMPT-001 (prompt layer modules, callSim, eval flags; state at 0da8322). Updated by /moai sync on 2026-12-16 for SPEC-INTG-002 (mail models, mail ports and adapters, Microsoft sign-in, mail read service; state at f8b5894). Updated by /moai sync on 2026-12-26 for SPEC-AUTH-001 (auth, identity, phone, withdrawal, user quota and SQLite storage modules; app account session, login and account screens, build mode; kolbi_core auth; state at 1d29e70).
