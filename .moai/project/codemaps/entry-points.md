# 콜비 — 진입점

## 서버 기동 (`server/src/index.ts`)

최상위 `await`로 차례대로 실행된다.

1. `loadConfig()` — 환경 변수를 zod로 검증하고(SPEC-SRV-001부터 `AI_ROUTE_*` 꼴이 틀리면 키 이름만 말하고 멈추며, 키 없는 제공자를 뺀 작업별 경로 `aiRoutes`를 만든다) `provider`(`simulated` | `kat`)와 `llm`(`openai` | `heuristic`)을 정한다. `CALL_PROVIDER=kat`인데 필수 변수가 빠졌거나, `kat`인데 `API_TOKEN`이 없으면 여기서 예외로 멈춘다. SPEC-ROUTINE-001부터 실제 반복 파일 경로 `routinesFile`(`ROUTINES_FILE`, 없으면 `DATA_FILE` 옆 `routines.json`)도 여기서 계산하며, `DATA_FILE`과 같은 경로면 예외로 멈춘다(메시지에 경로 없음). SPEC-INTENT-001부터 `LOOKUP_PRACTICE_FAKE=true`인데 `kat`이면 기동을 거절한다. SPEC-SRV-002부터 `ATTACHMENT_PRACTICE_FAKE=true`인데 `kat`이면(`auto`가 `kat`으로 정해진 경우 포함) 기동을 거절하고, `OPENAI_REASONING_EFFORT`가 허용 값이 아니면 키 이름과 허용 값만 말하고 멈추며, `AI_ROUTE_VISION`(비면 `openai:${OPENAI_MODEL}`, Gemini 항목은 빼고 개수만 셈)으로 `visionRoute`를 만든다. 기본 모델은 `OPENAI_MODEL` `gpt-6-luna`, `OPENAI_REALTIME_MODEL` `gpt-realtime-2.1`이다.
   - (SPEC-PROMPT-001) 바로 뒤 `startPromptSet({ overrideDir: config.PROMPTS_DIR, … })` — 지시문 파일 14개를 읽어 검증한다. 틀리면 오류 줄을 남기고 `process.exit(1)`(저장소·포트를 열기 전). 통과하면 "Prompts loaded" 로그(판 표시·`override`·`fixed8`·`set8`)와 동결 `PromptSet`을 4단계 `createContainer`의 다섯째 인자로 넘긴다.
2. `JsonFileTaskStore.open(config.DATA_FILE)` — 파일을 읽어 메모리에 올린다. 파일이 없으면(`ENOENT`) 빈 저장소로 시작하고, 그 밖의 읽기·파싱 오류는 그대로 던진다. `version`이 없는 옛 레코드는 0으로 채운다.
3. `JsonFileRoutineStore.open(config.routinesFile)` — 반복 파일을 읽는다(SPEC-ROUTINE-001). 없으면 빈 목록, JSON이 아니면 기동 실패, 모양이 틀린 항목은 개수만 경고하고 건너뛴다. 바뀔 때마다 바로 쓰므로 종료 때 flush가 없다.
4. `createContainer(config, store, logger, routineStore)` — `EventBus`, 두뇌, 제공자, `CallService`, `RoutineService`를 만들고 `{ calls, bus, providerRoutes, realCalls, places, routines }`를 돌려준다. SPEC-SRV-001부터 `ModelRouter`와 `AiBrain`(경로가 없으면 `HeuristicBrain`)을 만들고 `intakeRoute`·`aiRoutes`·`placeJudge`·`entitiesEnabled`도 돌려준다. `providerRoutes`는 제공자가 선언한 라우트(KAT 모드에서만), `places`는 SPEC-PLACE-001의 장소 검색이다(`KAKAO_REST_API_KEY`가 있으면 카카오, 없고 시뮬레이션이면 연습용, 없고 실제 통화면 `undefined`). SPEC-INTENT-001부터 `lookup`(`LookupService`, `AI_ROUTE_LOOKUP` 검색·정리 모델 또는 `LOOKUP_PRACTICE_FAKE`의 가짜 단계, 둘 다 없으면 없음)도 돌려주고, `AI_ROUTE_LOOKUP`에서 뺀 Gemini 항목 수를 경고한다. 기동 로그에는 `lookup`(경로 `provider:model` 목록 또는 `"off"`)이 실린다. SPEC-SRV-002부터 `vision`(`VisionService`, `AI_ROUTE_VISION`의 비전 모델 또는 `ATTACHMENT_PRACTICE_FAKE`의 가짜 모델, 둘 다 없으면 없음, 하루 한도 `ATTACHMENT_DAILY_LIMIT`)도 돌려주고 뺀 Gemini 항목 수를 경고한다. OpenAI 글·비전 모델에는 `OPENAI_REASONING_EFFORT`를 넘긴다. 기동 로그에는 `vision`(경로 목록 또는 `"off"`)이 실린다.
5. `calls.recoverInterruptedTasks()` — 재시작 전에 끝나지 않은 작업을 정리한다(`data-flow.md` 「재시작 복구」).
6. `buildApp({ config, calls, bus, providerRoutes, realCalls, places, routines, intakeRoute, placeJudge, entitiesEnabled })` — Fastify 인스턴스를 만들고 라우트를 등록한다.
7. `API_TOKEN`이 없으면 API가 열려 있다는 경고를 남긴다.
8. `app.listen({ port, host })` 후 `"CallMate server ready"` 로그(제공자, 두뇌, SPEC-SRV-001부터 작업별 `aiRoutes`(`provider:model`만, 키 없음), 포트, `PUBLIC_BASE_URL`의 호스트만, SPEC-PLACE-001부터 `placeSearch: "kakao" | "simulated" | "off"` — 키 값은 없음, SPEC-ROUTINE-001부터 반복 개수 `routines` — 제목·주소는 없음).
9. (SPEC-SCHED-001) `listen()`과 복구 뒤 `new ScheduleRunner(calls, logger)`, `SCHEDULER_ENABLED`이면 `start()`(곧바로 한 번 확인한 뒤 15초마다). 8의 시작 로그에 `scheduler: "on" | "off"`와 `scheduledTasks`(개수만)가 붙는다.

종료: `SIGINT`·`SIGTERM`을 한 번씩 받으면 `app.close()` → `store.flush()`(대기 중인 저장을 즉시 기록) → `process.exit(0)`. 진행 중인 통화를 끊거나 승인을 정리하는 단계는 없다. SPEC-SCHED-001부터 `shutdown.ts`의 첫 단계에서 예약 실행기를 멈춘다(`stop_scheduler`). 예약 업무는 `scheduled`로 남는다.

### SPEC-AUTH-001 기동 추가분 (2026-12-26)

- `loadConfig()`가 `AUTH_MODE`(`static` 기본 | `accounts`)를 읽는다. `accounts`에서는 다음 경우 기동을 멈춘다: `API_TOKEN`이 함께 있음, `AUTH_SECRET`이 없거나 32바이트보다 짧음, 로그인 제공자가 하나도 없음(연습 서버는 `FAKE_LOGIN`), 실제 제공자와 `FAKE_LOGIN`을 함께 켬, 실제 전화(`CALL_PROVIDER=kat`)인데 문자 발송 설정(`SOLAPI_API_KEY`·`SOLAPI_API_SECRET`·`SMS_FROM_NUMBER`)이 없음, `FAKE_SMS`와 `SOLAPI_API_KEY`를 함께 둠. `FAKE_LOGIN`·`FAKE_SMS`는 실제 전화, `NODE_ENV=production`, 루프백이 아닌 `HOST`, `PUBLIC_BASE_URL` 가운데 하나와 함께 켜면 멈춘다. "실제 전화에는 `API_TOKEN` 필수" 규칙은 `static`에만 남는다.
- `accounts`이면 `openAccountsStorage(config)`(`store/sqlite/storage.ts`)가 SQLite 데이터베이스(`DATABASE_FILE`, 기본은 `DATA_FILE` 옆 `kolbi.db`, 파일 권한 0600)를 열고 이관(현재 4판)을 적용한다. 이때 작업·반복·실행의 JSON 파일은 열지 않고 데이터베이스 쪽 저장소를 쓴다. Node 판 검사는 `store/sqlite/nodeVersion.ts`가 한다(연습 서버 22.13 이상, 실제 전화 24.15 이상).
- 이어서 `createAccountsAuth()`(`accountsAuth.ts`)가 제공자 확인기·로그인·토큰·번호 확인 서비스를 만들고, `createContainer`에는 사용량(`quota`)·지운 사용자 확인(`erased`)·지우기(`eraser`)가 넘어간다.
- `listen()` 전에 `withdrawals.resume()`이 꺼지기 전에 멈춘 탈퇴를 이어 하고, 뒤에 `withdrawals.start()`가 제공자 폐기·연결 끊기 재시도와 동의하지 않은 계정의 24시간 청소를 돌린다. 종료할 때 `withdrawals.stop()`.
- 시작 경고(`startWarnings`): `FAKE_LOGIN`·`FAKE_SMS`가 켜졌을 때, `PUBLIC_BASE_URL`이 있는데 `TRUST_PROXY`가 없을 때. API가 열려 있다는 경고(7단계)는 `static`에서만 낸다.
- 시작 로그에 `loginProviders`(제공자 이름)와 `phoneCodes`(`fake` | `solapi` | `off`)가 붙는다.

## HTTP 미들웨어 (`server/src/http/app.ts` `buildApp`)

등록 순서:

1. `@fastify/formbody`, `@fastify/websocket`(`maxPayload` 1MiB). 본문 한도는 64KiB.
2. `CORS_ORIGINS`가 있으면 `@fastify/cors`(메서드 GET, POST, DELETE). 그래서 반복 고치기·멈추기·다시 켜기도 `POST`다(SPEC-ROUTINE-001).
3. `preParsing` 훅: 제공자가 `rawBody: true`로 선언한 HTTP 라우트(KAT는 `/kat/status`)의 원문 본문을 `rawBody`에 보관한다. 서명이 원문 바이트 기준이기 때문이다(`registerProviderRoutes`).
4. 오류 처리기: `PlaceSearchError` → 502 `place_search_failed`(`request.log.error`보다 먼저 잡아 종류·상태 코드만 경고로 남기고 `Cache-Control: no-store`, SPEC-PLACE-001), `ZodError` → 400 `invalid_request`, `ServiceError` → 자체 코드, `RoutineError` → 자체 상태·코드(`request.log.error`보다 먼저, 고정 문구, SPEC-ROUTINE-001), `InvalidTransitionError` → 409 `invalid_state`, 그 밖의 4xx → `bad_request`, 나머지 → 500 `internal`.
5. `onRequest` 훅: `/v1/`로 시작하고 `API_TOKEN`이 설정된 경우에만 토큰을 `timingSafeEqual`로 비교한다. `/v1/stream`만 `?token=`도 받는다. 요청 로그에서는 `token=` 값을 `***`로 가린다. SPEC-AUTH-001부터 이 훅은 `Authenticator`를 부른다. `static`은 `StaticTokenAuthenticator`(위와 같은 비교, 주인은 고정 사용자 `owner`), `accounts`는 세션 확인기(접근 토큰 해시 조회)다. 결과 `Principal`(`tenantId`·`appId`·`userId`·`scopes`·`via`)이 `request.principal`에 붙는다. 라우터가 고른 경로에 `public` 표시가 있는 넷(`/v1/auth/config`·`challenge`·`login`·`refresh`)만 인증 없이 지나고, `accounts`에서는 `?token=`을 받지 않는다. 동의 전 계정은 `beforeConsent` 표시 경로(로그아웃·계정 보기·동의·탈퇴)만 쓸 수 있다.

## 라우트

메서드·경로·용도 표는 `structure.md` 「클라이언트–서버 계약」에 있다. 아래는 각 핸들러가 호출하는 코드다.

| 경로 | 핸들러가 하는 일 |
|---|---|
| `GET /health` | `{ ok: true }` |
| `GET /v1/config` | `{ provider, brain, realCalls: provider === "kat" }`. SPEC-AUTOPILOT-001부터 앱이 `provider`도 읽어 연습 서버(`simulated`이고 `realCalls` 거짓)를 판단한다(서버는 바뀌지 않음). SPEC-SRV-001부터 `intakeRoute`(해석 경로 `provider:model` 목록), `mode`(`live`·`practice`), `features`(늘 다섯 + 경로가 있을 때 `entities`·`place_relevance`)를 더한다 SPEC-SCHED-001부터 `SCHEDULER_ENABLED`일 때만 `features`에 `scheduled_calls` SPEC-CHAT-003부터 `features`에 `next_actions`(요약 결과에 후속 행동을 실음). SPEC-INTENT-001부터 `features`에 `intent`(늘)와 `lookup`(`deps.lookup`이 있을 때). SPEC-SRV-002부터 `call_guidance`·`approval_reply`(늘)와 `attachment_read`(`deps.vision`이 있을 때) |
| `GET /v1/tasks` | `calls.list()` → `{ tasks }` (생성 시각 내림차순) |
| `GET /v1/tasks/:id` | `calls.get(id)`, 없으면 404 `not_found`. `id`는 UUID 검증. SPEC-CHAT-003부터 끝난 업무의 `outcome.nextActions`(선택, `sanitizeNextActions`를 지난 최대 3개)가 실림 |
| `POST /v1/tasks` | `CreateTaskBody` 검증(선택 `autoStart`, SPEC-SRV-001부터 선택 `conditions`) → `calls.create(input, { autoStart })`(종료 중 503 `shutting_down`, `checkTargetNumber`로 400 `invalid_phone` / `blocked_number`, 상한 429) → 201. SPEC-SRV-001: 선택 머리 `Idempotency-Key`가 있으면 꼴 검사(400 `invalid_idempotency_key`) 뒤 `calls.createOnce(input, { autoStart, idempotency: { key, fingerprint } })` — 같은 키·같은 본문은 200과 `idempotent-replayed: true`, 다른 본문은 422 `idempotency_key_reused`. 키 찾기와 만들기 사이에 `await`가 없다 SPEC-SCHED-001부터 선택 `callAt`·`targetKind`: `calls.create(input, { autoStart, callAt })`가 400 `invalid_call_at`·429 `too_many_scheduled`를 내거나 `scheduled` 업무를 만들고, 예약이면 `calls.flushStore()` 뒤 응답. SPEC-INTG-001부터 선택 `busyTimes`: `calls.create(input, { autoStart, callAt, busyTimes })`가 같은 키 찾기 뒤 모양 검사로 400 `invalid_busy_times`를 내거나 걸 시각 기준으로 남길 구간만 저장(응답에는 없음) |
| `POST /v1/intake` | `IntakeBody`(`text`, `language`) 검증 → `calls.draftIntake()` → 계획 카드 초안(작업을 만들지 않음, 종료 중 503). 응답의 `placeQuery`는 두뇌 값을 `cleanPlaceQuery`로 정리하고 비면 `placeQueryFor`(SPEC-PLACE-001 0.2.0). SPEC-SRV-001부터 AI 해석이면 `placeQueryFor`를 쓰지 않고, 응답에 `targetKind`·`placeQuerySource`·`nearby`·`callAt`·`callAtRequested`·`entities`가 더해진다. SPEC-INTENT-001부터 `parseIntakeContext(request.body)`로 선택 맥락(`history`·`pending`·`tasks`, 꼴이 틀리면 400 없이 뺌)을 받아 `draftIntake(text, language, context)`로 넘기고, 응답에 `intent`·`intentConfidence`·`intentSource`·`clarify`·`lookupQuery`·`candidateIndex`·`reminder`·`cardAction`·`taskId`·`reply`가 늘 실린다. SPEC-SRV-002부터 `text`는 `attachmentNotes`가 있으면 비어도 되고(둘 다 없으면 400), 맥락에 `pending.card` `inCall`·`approval`·`pending.call`·`attachmentNotes`·`attachmentPhones`·`fromAttachment`가 더해지며, 응답에 `approvalReply`가 늘 실린다(`approval_reply`가 아니면 `null`) |
| `POST /v1/lookup` | (SPEC-INTENT-001) `Cache-Control: no-store`를 먼저 붙이고, `deps.lookup`이 없으면 503 `lookup_unavailable`. 있으면 `LookupBody`(`query` 1~1000자, `kind` 기본 `lookup`) 검증 → 응답 쪽 `reply.raw` `close`가 `writableFinished` 전이면 `AbortController`를 끊음 → `lookup.lookup(body, signal)` → 답(하루 한도면 200 `limitReached: true`). `LookupFailed`면 503 `lookup_failed`. 문장·답은 저장·로그하지 않음 |
| `POST /v1/attachments/read` | (SPEC-SRV-002) 경로 옵션 `bodyLimit` 18MB(그 초과는 오류 처리기가 413 `attachment_too_large`로). `Cache-Control: no-store`를 먼저 붙이고, `deps.vision`이 없으면 503 `attachment_read_unavailable`. 있으면 `AttachmentReadBody` 검증 → `checkAttachments`(400·413·415) → `reply.raw` `close`가 `writableFinished` 전이면 `AbortController`를 끊음 → `vision.read()`. `VisionFailed`면 503 `attachment_read_failed` |
| `POST /v1/mail/read` | (SPEC-INTG-002) 경로 옵션 `bodyLimit` 96KB(넘으면 413 `mail_read_too_large`). `Cache-Control: no-store`를 먼저 붙이고, `deps.mailReader`가 없으면 503 `mail_read_unavailable`. 있으면 `checkMailRead`(400 `invalid_request`) → `reply.raw` `close`가 `writableFinished` 전이면 `AbortController`를 끊음 → `mailReader.read()`. 실패는 503 `mail_read_failed` |
| `POST /v1/places/search` | `Cache-Control: no-store`를 먼저 붙이고, `places`가 없으면 제공자를 부르지 않고 503 `place_search_unavailable`, 있으면 `PlaceSearchBody` 검증 → `places.search()` → `{ source, places }`. 제공자 실패는 오류 처리기에서 502(SPEC-PLACE-001) SPEC-SRV-001부터 선택 `judgeFirst`가 참이고 관련성 경로(`placeJudge`)가 있으면 첫 걸 수 있는 곳의 이름·분류·주소만 모델에 보내 `firstRelevance`(`relevant`·`not_relevant`·`unknown`, 실패는 `unknown`)를 붙인다 |
| `POST /v1/tasks/:id/approve-plan` | `ApprovePlanBody`(선택적 `plan` 부분 덮어쓰기) → `calls.approvePlan()` |
| `POST /v1/tasks/:id/cancel` | `calls.cancel()`. SPEC-SCHED-001부터 취소 전 상태가 `scheduled`였으면 `calls.flushStore()` 뒤 응답 |
| `POST /v1/tasks/:id/reschedule` | (SPEC-SCHED-001) `RescheduleBody`(`callAt`) 검증 → `calls.reschedule(id, callAt)`(종료 중 503, `scheduled`가 아니면 409 `invalid_state`, 시각이 틀리면 400 `invalid_call_at`) → `calls.flushStore()` |
| `POST /v1/tasks/:id/approvals/:approvalId` | `ApprovalDecisionBody`(`decision`, 선택적 `comment`, SPEC-SRV-002부터 선택 `via`: `button`·`spoken`·`ai`, `via: "ai"` + `comment`는 400) → `calls.respondToApproval()` |
| `POST /v1/tasks/:id/guidance` | (SPEC-SRV-002) `TaskParams`·`GuidanceBody`(`text` 1~300자) 검증 → `calls.addGuidance(id, text)`(409 `not_in_call` → 가린 뒤 비면 400 → 429 `guidance_limit` → 제공자 `dropped`면 409 `not_deliverable`) → 업무 + `guidance{id, text, delivery, at}` |
| `DELETE /v1/tasks/:id` | `calls.delete()` → 204 |
| `GET /v1/routines` | `routines.list()` → `{ routines }`. `AppDeps.routines`가 없으면 `/v1/routines` 경로 여섯이 모두 등록되지 않아 404(옛 서버와 같음, 앱의 반복 묶음은 이때 지금 문장만 보임) (SPEC-ROUTINE-001) |
| `POST /v1/routines` | `RoutineInputBody` 검증 → `routines.create()`(한도 409 `routine_limit`) → 201 |
| `POST /v1/routines/:id` | `RoutineParams`·`RoutinePatchBody` 검증 → `routines.update()`(없으면 404 `routine_not_found`) |
| `POST /v1/routines/:id/pause`·`/resume` | `routines.pause()`·`resume()`. 이미 그 상태면 판·이벤트 없이 그대로 돌려줌 |
| `DELETE /v1/routines/:id` | `routines.delete()` → 204 |
| `WS /v1/stream` | 연결 즉시 `snapshot` 전송(작업만, SPEC-ROUTINE-001에서도 불변) → `bus.subscribe`로 이후 이벤트 전달(`routine.updated`·`routine.deleted` 포함) → 25초마다 ping → 닫히면 구독·타이머 해제 |
| `GET /v1/auth/config` | (SPEC-AUTH-001, 공개) `static`이면 `{ mode: "static" }`, `accounts`면 `{ mode: "accounts", providers }` |
| `POST /v1/auth/challenge`·`/login`·`/refresh` | (공개, IP별·갱신별 한도를 넘으면 429) 로그인 일회 값 발급 → 제공자 ID 토큰 확인, (제공자, `sub`)로 계정 찾기·만들기, 토큰 쌍 발급 → 토큰 쌍 교체(버려진 갱신 토큰 재사용 감지) |
| `POST /v1/auth/logout` | 그 로그인의 토큰 폐기, 열린 실시간 연결을 4401로 닫음 |
| `GET /v1/account`, `POST /v1/account/consents` | 계정 보기, 동의 기록(`termsVersion`·`privacyVersion`·`over14: true`, 판이 지금과 다르면 409 `consent_outdated`) |
| `POST /v1/account/phone/start`·`/verify` | 문자 발송기가 설정됐을 때만 등록. IP 한도를 먼저 보고 `phones.start`·`phones.verify` |
| `POST /v1/account/withdraw` | `{ confirm: true, hangUp }` → `withdrawals.withdraw`. 통화 중인데 `hangUp`이 거짓이면 아무것도 바꾸지 않고 409 `call_in_progress` |
| `POST /webhooks/apple`, `POST /webhooks/kakao/account` | (`/v1` 밖) 그 제공자가 켜졌을 때만 등록. 알림을 확인하고 저장한 뒤 응답(Apple 200, 카카오 202), 키를 읽지 못하면 503 |

### 제공자 선언 라우트 (`registerProviderRoutes`)

제공자가 `routes()`로 선언한 라우트만 등록된다. KAT 제공자(`KatCallProvider.routes()`)가 아래 두 라우트를 선언하며, 시뮬레이션 제공자는 선언하지 않으므로 시뮬레이션 모드에서는 404다.

| 경로 | 처리 |
|---|---|
| `POST /kat/status` | 서명이 유효하지 않으면 401 `{ error: "invalid_signature" }`. 유효하면 `providers/kat/schemas.ts`의 `StatusWebhook`으로 검증해 처리한 뒤 204 |
| `WS /kat/media` | `KatCallProvider.attachMediaStream`. 시작 프레임은 `StartFrame` 스키마로 검증 |

## 웹훅 처리 (`providers/kat/katProvider.ts`)

- `handleStatusWebhook`: `data.metadata.taskId` 또는 `callId`로 진행 중인 통화를 찾는다. 못 찾으면 무시한다.
  - `media_stream.call.ringing` → `session.markRinging()`
  - `media_stream.call.answered` 또는 `status === "in-progress"` → `session.markConnected()`
  - `media_stream.call.completed` / `failed` → 음성이 한 번도 연결되지 않았으면 터널·WSS 점검 안내를 담은 오류로 종료, `status === "completed"`면 정상 종료, 그 밖에는 `FAILURE_MESSAGES`의 오류로 종료
- `attachMediaStream`: 업그레이드 요청의 스트림 서명을 먼저 검증하고(실패 시 소켓을 닫는다), 10초 안에 `start` 이벤트가 오지 않으면 닫는다. `start`가 오면 `customParameters`의 토큰을 확인한 뒤 OpenAI Realtime과 연결한다(`bridgeToRealtime`). 이후 세부 흐름은 일부만 읽었다(미확인 부분 있음).
- 서명 검증 함수는 `providers/kat/webhook.ts`의 `verifyKatHttpSignature`, `verifyKatStreamSignature`다.

## 앱 진입점

### `app/lib/main.dart`

1. `WidgetsFlutterBinding.ensureInitialized()`
2. `registerKolbiFontLicenses()` — Pretendard OFL 문구를 앱 라이선스 목록에 등록(SPEC-SHELL-001)
3. `SharedPreferences.getInstance()`와 `initializeDateFormatting('ko')`를 동시에 기다린다.
4. `sharedPreferencesProvider`를 로드된 인스턴스로 덮어쓴 `ProviderContainer`를 만들고 `UncontrolledProviderScope`로 `CallMateApp`을 실행한다(SPEC-ROUTINE-001에서 `ProviderScope`를 바꿈: 아래 시작 작업이 위젯 트리 밖에서 같은 컨테이너를 쓰기 위함).
5. 첫 프레임 뒤 `startRoutines(container)`(`shell/routine_feed.dart`): OS 알림 상태와 반복 목록을 읽어 예약을 맞추고(`alarmPlanFor` → `replaceAll`), 알림 누름 구독과 알림으로 켜진 경우의 누름 처리(`handleReminderTap`)를 시작한다. 위젯 시험은 `CallMateApp`만 띄우므로 이 길을 지나지 않는다.
6. 같은 첫 프레임 뒤 콜백에서 `startChatHistory(container)`(`core/chat/device_conversation_store.dart`, SPEC-CHAT-004): 기기 사용자 ID(`localProfileId`)를 정하고, 다른 ID의 `chatHistory.*` 레코드와 보존 기간(`chatRetention`, 기본 30일)이 지난 대화를 지운다. 위젯 시험은 `main()`을 지나지 않으므로 시험은 이 함수를 직접 부른다.
7. (SPEC-AUTH-001) 컨테이너를 만든 직후 `authControllerProvider.notifier.begin()`, 첫 프레임 뒤 `startChatHistory` 다음에 `startAuth(container)`(`shell/account_session.dart`): 업데이트가 필요한 출시 빌드면 아무것도 하지 않는다. 개발 빌드는 `/v1/auth/config`를 읽어 `static`이면 지금처럼 들어가고(서버가 답하지 않으면 저장된 로그인이 있는지로 정함), 출시 빌드는 늘 `accounts`로 다룬다. `accounts`면 새로 설치한 기기의 옛 보안 저장소 값을 지운 뒤 저장된 토큰으로 로그인을 되살리고, 통신 실패면 저장된 로그인으로 들어가 오프라인 안내를 띄운다.

### `app/lib/app.dart`

`CallMateApp`은 `MaterialApp.router`를 만든다. SPEC-SCHED-001부터 `builder` 안에 `ScheduledCallAlarms`(업무 목록의 예약을 기기 정보 알림으로 맞춤)가 있고, SPEC-INTG-001부터 가장 바깥은 `FakeConnectionsBanner`(검토 모드일 때만 모든 화면 위에 "검토용 가짜 연결" 띠)다. 제목 `'CallMate'`, 라이트·다크 테마, `routerProvider`, 전역 `scaffoldMessengerKey`, 로케일 `ko`(지원 `ko`, `en`). `builder`가 모든 화면을 `ApprovalListener`로 감싸므로, 어느 화면에 있든 새 통화 중 승인이 오면 진동과 함께 12초짜리 스낵바(「답하기」 → `openTask`: 쌓인 화면을 닫고 업무 탭에서 `/calls/:id`)가 뜬다. 이미 그 상세 화면이나 그 작업의 통화 중 화면에 있으면(`taskLocation`·`liveCallLocation`과 비교, SPEC-ASSIST-001) 띄우지 않는다. 비서 화면에서는 스낵바가 뜨고, 「답하기」로 옮겨 가면 받아쓰기는 취소된다. SPEC-CHAT-002부터 「답하기」는 `openTask` 대신 `openApprovalInChat`(`shell/chat_approvals.dart`)으로 그 승인을 초점으로 비서 대화의 승인 카드를 열고, 비서가 지금 화면이면 대화에서 만든 작업의 승인에는 스낵바를 띄우지 않는다(대화 밖 작업의 승인은 그대로 띄움). 동작 단추가 있는 스낵바는 저절로 닫히지 않으므로 승인 ID별 컨트롤러로 닫는다. `ApprovalListener`가 대화 승인 대기열을 들으므로 대화 제어기(대화 기록 읽기와 보존 기간 지우기)가 앱 시작 때 만들어진다. 작업 종류 등록은 `app.dart`가 아니라 셸 공급자(`shell/kind_registration.dart`)가 처음 읽힐 때 이루어진다.

### 라우트 (`app/lib/shell/app_router.dart`, SPEC-SHELL-001)

`app/lib/core/router/app_router.dart`는 `routerProvider`를 다시 내보내기만 한다. 경로·이름·갈래 표는 `structure.md` 「라우트」에 있다. 코드에서 더 확인한 내용:

| 경로 | 정의된 갈래 | 진입 경로(코드) |
|---|---|---|
| `/` | 대화(0) | 앱 시작, 대화 탭 누름, `openAssistant`(SPEC-CHAT-003부터 대화 가지만 첫 화면으로 `goBranch(initialLocation: true)`, 셸이 없으면 `router.go('/')`; 업무 빈 상태 [비서에게 맡기기] 등), 승인 스낵바 「답하기」와 업무 탭 통화 중 승인 행(`openApprovalInChat` → `openAssistantForApproval`), 예약 통화 알림 누름·고정 띠 목록의 업무(`showTaskInChat`: 대화에 카드가 있으면 스크롤·강조, 승인 대기면 초점 승인, 없으면 상세) |
| `/calls/new` | 대화(0) | 직접 입력 양식(옛 `/assistant/new`의 넘김). 만든 업무는 `recordTaskInChat`으로 대화에도 남음 |
| `/plan` | 대화(0) | 대화 확인 카드의 [자세히 보기](`openAssistantPlan`), 결과의 [다시 걸기](`PlanDraft.fromTask`), 장소 선택에서 고른 곳. `extra`가 `PlanDraft`가 아니면 `/`로. [이대로 시작] 뒤 업무는 `recordTaskInChat`으로 대화에도 남음 |
| `/places` | 대화(0) | 대화 장소 후보 카드의 [목록 크게 보기](`openAssistantPlaces`). `extra`가 `PlaceSearchStart`가 아니면 `/`로. 저절로 고르지 않음 |
| `/chat/settings` | 대화(0) | 대화에서 보낼 때 프로필(이름)이 없을 때, 대화 메뉴의 비서 설정(`openAssistantSettings`, 옛 `/assistant/settings`의 넘김) |
| `/inbox` | 업무(1) | 업무 탭 누름, `openTab(tasks)`(브리핑 "업무 보기 →"), `openTask`의 첫 단계 |
| `/routines/:id` | 업무(1) | 업무 탭 반복 카드, 알림 누름(지워졌거나 멈췄거나 주소가 없거나 열 수 없거나 목록이 2초 안에 확인되지 않을 때), 열기 실패("정한 곳을 열지 못했어요"). 모두 `openRoutine`(SPEC-ROUTINE-001) |
| `/calls/:id` | 업무(1) | `openTask`(업무·기록의 작업 행, [이대로 시작] 뒤, 직접 입력 저장 뒤, 승인 스낵바 「답하기」(SPEC-CHAT-002부터는 대화 승인 카드로 감), SPEC-CHAT-001부터 대화 진행 상태 카드의 [자세히 보기], SPEC-CHAT-002부터 대화 승인 카드의 [자세히 보기]와 업무 탭 "승인 요청"의 통화 중 승인이 아닌 행, SPEC-CHAT-005부터 통화가 끝난 업무 카드의 [자세히 보기]) |
| `/history` | 기록(2) | 기록 탭 누름, 업무의 "끝난 업무는 기록에서 볼 수 있어요"(`openTab(history)`) |
| `/me` | 내 정보(3) | 내 정보 탭 누름 |
| `/settings` | 내 정보(3) | `pushNamed`로 지금 화면 위에: 내 정보의 프로필 카드·"서버 연결(개발용)", 계획 카드(비서 아래가 아닐 때, `openSettings`), 업무·기록의 오류 화면 |
| `/assistant`, `/assistant/{plan,places,dial,settings,new}` | 셸 밖(넘김만) | 옛 주소. SPEC-CHAT-003부터 화면이 없고 `/assistant/new` → `/calls/new`, `/assistant/settings` → `/chat/settings`, 나머지 → `/`로 넘긴다. go_router 18 넘김은 `extra`를 잃으므로 `?mode=text`와 `extra` 문자열은 `chatRequestsOf(router)`(`ChatRequest{text, fill}`)로 대화 칸에 넘긴다 |
| `/calls/:id/live` | 셸 밖 | 통화 상세의 [통화 보기](통화 중일 때만, `openLiveCall`). 통화가 끝나면 `closeLiveCall`로 상세에 돌아감 |

- SPEC-CHAT-003부터 탭 막대는 셸 `Stack` 위에 떠 있는 알약 네 칸(대화·업무·기록·내 정보)이고 셸 안 모든 경로에서 보이며, 키보드가 올라오면 숨고 셸 밖 `/calls/:id/live`에서는 없다. 하단 시트는 모두 루트 Navigator로 열려 알약을 덮는다. 대화 칸과 통화 중 화면은 기기 모드와 무관하게 몰입형 다크(`KolbiTheme.immersive()`)다. 현재 탭을 다시 누르면 쌓인 화면을 닫고, 이미 첫 화면이면 맨 위로 스크롤한다(대화 칸은 `chatTabReselectProvider`로 맨 아래로). "대화 칸이 보임"은 `isChatOnTop`(고른 가지 = 대화, 위치 = `/`)이고 승인 알림 띠가 쓴다. 대화 칸 안의 카운트다운·말 승인 타이머·장소 자동 고르기는 `isRouteShown`(루트 가림 `RootCoverObserver` 포함)으로 멈춘다.
- `/calls/:id`는 `TaskDetailRoute`가 작업의 `kind`로 표시자를 찾아 상세를 연다. `call`이면 `CallDetailScreen(taskId)`이고 맨 위에 6단계 타임라인이 있다.
- `/calls/new`는 `state.extra`로 `CallTemplate`(템플릿에서 시작) 또는 `CallTask`(다시 걸기)를 받는다.
- `/plan`은 `state.extra`가 `PlanDraft`일 때만 `PlanCardScreen(draft)`을 열고, 아니면 `/`로 돌려보낸다. SPEC-CHAT-003부터 비서 위의 계획 카드도 대화 갈래의 이 경로다(옛 `/assistant/plan`은 넘김).
- (SPEC-AUTH-001) 셸 밖에 로그인 경로 `/start`·`/welcome`·`/login`·`/consent`·`/phone`·`/name`(`AuthPaths`)과 어느 탭에서나 여는 `/verify-phone`(`RouteNames.phone`)이 있고, 내 정보 갈래에 `/account`(`RouteNames.account`)와 `/account/withdraw`(`RouteNames.withdraw`)가 있다. 라우터의 `redirect`는 `AuthGate.redirect`다. `static` 서버면 로그인 경로를 쓰지 않고, `accounts`면 `AuthStage`(`loggedOut`·`consent`·`phone`·`name`·`ready`)에 맞는 경로로 보내며, 로그인 전에 열려던 주소는 같은 계정으로 돌아왔을 때만 되돌려 준다.
- 라우터는 Riverpod `Provider`이며 dispose 시 함께 정리된다.

### 빌드 정의 (`--dart-define`)

| 이름 | 읽는 곳 | 우선순위 |
|---|---|---|
| `CALLMATE_SERVER_URL` | `AppSettings.defaultServerUrl` | 설정 화면 저장값 → 빌드 정의 → Android `http://10.0.2.2:8787` → 그 밖 `http://127.0.0.1:8787` |
| `CALLMATE_API_TOKEN` | `SettingsController.build` | 설정 화면 저장값 → 빌드 정의 → 빈 문자열 |

| `KOLBI_DEV_SETTINGS` | `core/config/build_mode.dart` | (SPEC-AUTH-001) 참이면 출시 빌드에서도 개발 설정을 보이고 저장값을 씀(소유자 기기용) |
| `KOLBI_FAKE_LOGIN` | `core/auth/login_port.dart` | (SPEC-AUTH-001) 개발 빌드에서만 가짜 로그인 버튼 |
| `KOLBI_KAKAO_NATIVE_APP_KEY` | `features/account/data/login_methods.dart` | (SPEC-AUTH-001) 카카오 로그인 키. iOS는 추적하지 않는 `ios/Flutter/Kakao.xcconfig`, Android는 `-PKOLBI_KAKAO_NATIVE_APP_KEY`로도 넣음 |

SPEC-AUTH-001부터 출시 빌드(`kReleaseMode`이고 `KOLBI_DEV_SETTINGS`가 없음)는 `CALLMATE_SERVER_URL`만 쓰고, `CALLMATE_API_TOKEN`과 설정 화면에 저장된 주소·토큰은 무시한다. 주소가 없거나 `https`가 아니면 "앱을 최신 버전으로 업데이트해 주세요" 화면만 보이고 `NoServerClient`가 모든 요청을 기기 안에서 막는다.

서버의 빌드 정의에 해당하는 것은 없다. 서버 설정은 모두 실행 시 환경 변수(`tech.md`)로 받는다.

---

Generated by /moai project on 2026-11-20; based on repository state at commit c95953f. Updated by /moai sync on 2026-11-27 for SPEC-APPROVAL/INTAKE/FOLLOWUP-001 (state at 8ad8239). Updated by /moai sync on 2026-11-27 for SPEC-SHELL-001 (state at b67d452). Updated by /moai sync on 2026-11-28 for SPEC-ASSIST-001 (state at 477dac5). Updated by /moai sync on 2026-11-28 for SPEC-PLACE-001 (state at 2d84a91). Updated by /moai sync on 2026-11-29 for SPEC-ROUTINE-001 (state at 36d8f33). Updated by /moai sync on 2026-11-29 for SPEC-AUTOPILOT-001 (/assistant/dial; state at 6aa880d). Updated by /moai sync on 2026-11-29 for SPEC-CHAT-001 (SCR-A02 removed, chat cards; state at 6edb151). Updated by /moai sync on 2026-11-30 for SPEC-CHAT-004 (startChatHistory at app start; state at 1d0e01f). Updated by /moai sync on 2026-11-30 for SPEC-CHAT-002 (approval banner and tasks tab open the chat approval card; state at 8026b9e). Updated by /moai sync on 2026-12-01 for SPEC-CHAT-005 (task card [자세히 보기] after the call; state at c56319d). Updated by /moai sync on 2026-12-02 for SPEC-SRV-001 (/v1/config mode and features, Idempotency-Key, intake fields, judgeFirst, aiRoutes startup log; state at 3d60b6c). Updated by /moai sync on 2026-12-02 for SPEC-SCHED-001 (schedule runner start and stop, reschedule route, ScheduledCallAlarms; state at d069bc2). Updated by /moai sync on 2026-12-03 for SPEC-INTG-001 (busyTimes on POST /v1/tasks, FakeConnectionsBanner; state at 70cee21). Updated by /moai sync on 2026-12-03 for SPEC-CHAT-003 (chat tab routes, old assistant redirects, features next_actions; state at 0be63fb). Updated by /moai sync on 2026-12-04 for SPEC-INTENT-001 (POST /v1/intake context and intent fields, POST /v1/lookup, features intent and lookup; state at 2b59266). Updated by /moai sync on 2026-12-05 for SPEC-SRV-002 (POST /v1/tasks/:id/guidance, POST /v1/attachments/read, intake in-call/approval/attachment fields, approval via, features call_guidance/approval_reply/attachment_read, vision wiring and start checks; state at f1347c3). Updated by /moai sync on 2026-12-05 for SPEC-PROMPT-001 (startPromptSet start step; state at 0da8322). Updated by /moai sync on 2026-12-16 for SPEC-INTG-002 (POST /v1/mail/read; state at f8b5894). Updated by /moai sync on 2026-12-26 for SPEC-AUTH-001 (AUTH_MODE start checks, accounts storage and withdrawal start, Authenticator hook, auth/account/notice routes, auth routes and AuthGate, release build defines; state at 1d29e70).
