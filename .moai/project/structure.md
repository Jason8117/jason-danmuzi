# 콜비 — 구조와 모듈 경계

콜비(구 CallMate)의 저장소 구조를 정리한다. 콜비라는 이름은 이 `.moai/project/` 문서에서만 쓰며, `README.md`, `docs/`, 디렉터리·패키지·식별자는 여전히 CallMate / `callmate`를 쓴다. 이를 바꾸는 일은 아직 하지 않은 별도 작업이다.

「최상위 디렉터리」부터 「어디를 고쳐야 하는가」까지의 절은 코드로 확인된 현재 구현 상태를 설명하며, 「목표 방향」 절은 미구현이다.

## 최상위 디렉터리

```
.
├── pubspec.yaml          Dart pub 워크스페이스 루트(name: kolbi_workspace, workspace: app, packages/kolbi_core, packages/kolbi_ui)
├── pubspec.lock          워크스페이스 전체의 잠금 파일 하나(app/pubspec.lock은 없음)
├── test/                 workspace_test.dart — 워크스페이스 구성 검사(루트 `dart test`, pre-commit 게이트가 실행)
├── packages/
│   ├── kolbi_core/       순수 Dart(Flutter 의존 없음): 모델, 형식 함수, ApiClient, LiveChannel, CallsRepository, PlacesRepository·장소 모델·첫 검색어 규칙(SPEC-PLACE-001), 반복 모델·RoutinesRepository·다음 알림 시각·알림 계획·알림 문구·여는 주소 검사·알림 부탁 규칙(SPEC-ROUTINE-001), 전화 거는 방식·자동 진행 판단 함수 autoDialReady·autoPickFor·newCallRequestFor(lib/src/autopilot/, SPEC-AUTOPILOT-001), 대화 항목·명령 규칙표·대화 기록 포트 ConversationStore(lib/src/chat/, SPEC-CHAT-001; SPEC-CHAT-004부터 포트를 넓히고 저장 규칙 chat_retention.dart: 보존 기간 ChatRetention·저장 전 가리기·상한·서울 날짜·날짜 머리줄 문구; SPEC-CHAT-002부터 대화 승인 규칙 chat_approval.dart: 대기열 chatApprovalQueue·승인 말 chatApprovalCommandFor·말 승인 조건 spokenApproveGate(SPEC-SRV-001부터 돈 종류는 needsButton)·금액 읽기 approvalAmountFor(SPEC-SRV-001에서 지움, 금액은 서버 amountWon), 화면 가림 maskCardNumbersForDisplay, 요약 틀 넷; SPEC-CHAT-005부터 표시 모델 chat_layout.dart: chatThreadItems·chatTaskCardOf·ChatTaskCard, 칩 구간 chat_entities.dart: ChatEntity·chatEntitiesFor(찾지 않고 주어진 구간만 다듬음), 첨부 규칙 chat_attachments.dart: ChatAttachment·종류·크기 한도·정리 계산, 저장 종류 UserAttachment; SPEC-SRV-001부터 서버 구간을 칩 구간으로 모으는 chat_entity_source.dart의 entitiesForText, 서버 구간 읽기 models/entity_json.dart의 entitiesFromJson, 실패 이유 줄 chat_layout.dart의 failureReasonText, ServerInfo.mode·features·has, ApprovalKind·amountWon·options, PlaceRelevance·firstRelevance, NewCallRequest.conditions·idempotencyKey와 newIdempotencyKey, autoPickFor는 지역 낱말 규칙 대신 서버 firstRelevance; SPEC-SCHED-001부터 서울 표시·조용한 시간 format/seoul_time.dart: scheduledLabel·quietHourOf·seoulIsoOf, 연락처 얕은 비교 contacts/contact_match.dart: DeviceContact·ContactCandidate·matchContacts, TaskStatus.scheduled·CallTask.callAt·targetKind, CallsRepository.reschedule, 업무 묶음의 예정 scheduled, 예약 알림 계획 callNoticePlanFor(id 10000부터 8개, 반복 상한 maxAlarmRequests 56), ConfirmPrompt.scheduleMode·callAt, ContactPickPrompt, 예약 모드 명령 안내; SPEC-INTG-001부터 lib/src/connections/: connection.dart 연결 id·묶음·상태 ConnectionStatus와 상태 표 connectionStateFor·googleCalendarStateFor·연결 설명 ConnectionInfo·동의 판 calendarConsentVersion·lastUsedLabel, busy_times.dart TimeRange·CalendarEventView·busyRangesFor(14일·30개·24시간)·dedupeEvents·overlapping, map_links.dart MapApp·mapLinkFor·webMapLinkFor·kakaoPlaceIdFor, calendar_draft.dart CalendarEventDraft·calendarEventDraftFor; NewCallRequest.busyTimes). 배럴 lib/kolbi_core.dart, 구현 lib/src/, SPEC-CHAT-003부터 고정 상태 띠의 수 chatPinnedStatus(chat/pinned_status.dart)·후속 칩 고르기 followUpChipsFor(chat/follow_up_chips.dart, 글을 읽지 않음)·대화 알림 기록 항목 ChatRoutine·요약 틀 calendarAdded·서버 후속 행동 모델 NextAction·공유 글 번호 가림(follow_up.dart buildShareText, 조각 판정 isPhoneToken)
│   └── kolbi_ui/         Flutter: 디자인 토큰, 테마, 공용 위젯(SPEC-CHAT-001부터 대화 말풍선 KolbiChatBubble·KolbiChatNote, 대화 카드 틀 KolbiChatCard; SPEC-CHAT-005부터 chat_chrome.dart의 KolbiChatTopBar·KolbiCoveredListView·KolbiTypingDots·KolbiCallWave·KolbiJumpButton, chat_text.dart의 KolbiLinkedText, chat_attachments.dart의 KolbiAttachmentTile·KolbiAttachmentStrip·KolbiAttachmentBubble, 말풍선 묶음 모양·시각, TranscriptView.lineBuilder), 입력 포매터. 배럴 lib/kolbi_ui.dart, 구현 lib/src/, 글꼴 자산 assets/fonts/(PretendardVariable.ttf, OFL.txt — SPEC-DESIGN-001)
├── app/                  Flutter 클라이언트 (iOS, Android, web 타깃 디렉터리 존재, resolution: workspace)
│   ├── lib/              앱 소스
│   ├── test/             위젯·단위 테스트(architecture_test.dart: 앱 의존 규칙)
│   ├── android/ ios/ web/  플랫폼별 프로젝트
│   └── pubspec.yaml
├── server/               Fastify + TypeScript 백엔드 (헤드리스: REST, WebSocket, 웹훅)
│   ├── src/              서버 소스
│   ├── eval/             AI 글 작업 평가 세트: fixtures/(작업별 기대값 JSONL 다섯), recorded/synthetic/(기록된 응답), 실제 제공자 응답은 recorded/<provider>-<model>/ (SPEC-SRV-001). SPEC-PROMPT-001부터 작업 plan·call(통화 시뮬레이션 대본) 자료, live 기록 폴더는 recorded/<provider>-<model>@<set8>-<effort>/(첫 줄 meta)
│   ├── prompts/          모델 지시문의 튜닝 파일 14개 <id>.md(머리 id·version·description, 본문 영어, 주석은 보내기 전에 지움). 기동 때 한 번 읽어 검증, 안전 규칙은 코드에 고정 (SPEC-PROMPT-001)
│   ├── .env.example      환경 변수 예시
│   └── package.json
├── docs/                 설계 문서 (구현된 내용은 ARCHITECTURE.md, IMPLEMENTATION_BASELINE.md)
├── .github/workflows/    label-sync.yml 하나뿐
└── README.md
```

`server/data/`는 런타임 데이터 저장 위치이며(실제 작업 데이터 포함) 문서화 대상이 아니다. SPEC-ROUTINE-001부터 반복 정의 파일(`routines.json`, 기본은 `DATA_FILE`과 같은 폴더)도 여기에 생긴다.

## 서버 (`server/src/`)

### 파일 배치

| 경로 | 역할 |
|---|---|
| `index.ts` | 진입점(기동 복구 후 리슨, SIGINT/SIGTERM에 `shutdown.ts` 핸들러 연결) |
| `shutdown.ts` | 종료 절차: 신규 작업 차단 → 진행 중 통화 끊기 → `app.close()` → 저장소 최종 flush → 종료 코드 0/1. 단계별 예산 3 s + 1 s + 5 s(합계 9 s) |
| `config.ts` | 환경 변수 검증(zod)과 제공자·LLM 선택. SPEC-SRV-001부터 `ANTHROPIC_API_KEY`·`GEMINI_API_KEY`, 작업별 경로 `AI_ROUTE_<TASK>`(꼴이 틀리면 키 이름만 말하고 기동 거절, 키 없는 제공자는 뺌)와 예산 `AI_TIMEOUT_<TASK>_MS`를 읽어 `aiRoutes`·`aiTimeouts`로 넘김. 실제 반복 파일 경로 `routinesFile`(`ROUTINES_FILE`, 없으면 `DATA_FILE` 옆 `routines.json`)을 여기서 한 번만 계산하고, `DATA_FILE`과 같은 경로면 기동을 거절한다(메시지에 경로 없음, SPEC-ROUTINE-001). SPEC-INTENT-001부터 `AI_ROUTE_LOOKUP`(비면 `openai:gpt-5-nano`, `gemini` 항목은 빼고 개수만 경고)·`AI_TIMEOUT_LOOKUP_MS`·`LOOKUP_DAILY_LIMIT`(기본 200)·`LOOKUP_PRACTICE_FAKE`(`kat`이면 기동 거절) |
| `container.ts` | 구체 구현을 조립하는 유일한 위치. SPEC-SRV-001부터 `ModelRouter`를 만들고 경로가 하나라도 있으면 `AiBrain`, 없으면 `HeuristicBrain`, 관련성 경로가 있으면 `placeJudge`, 개체 경로가 있으면 `entitiesEnabled`. 넷째 선택 인자 `routineStore`(기본 `InMemoryRoutineStore`)로 `RoutineService`를 만든다(SPEC-ROUTINE-001, 세 인자 호출은 그대로 동작) |
| `logger.ts` | 로거 |
| `architecture.test.ts` | 모듈 경계 테스트: HTTP 계층은 구체 제공자를 모름(장소 제공자 포함), 외부 데이터에 `any` 금지(장소 제공자 데이터 포함), `providers/`는 `brain/`을 import하지 않음, `places/`는 상태를 갖지 않고 `store`·`brain`·`services`를 가져오지 않음(SPEC-PLACE-001), `routines/`는 `providers`·`brain`·`services`·`places`를 가져오지 않음, HTTP 계층은 구체 반복 저장소를 모름, 반복 데이터에 `any` 금지(SPEC-ROUTINE-001) |
| `domain/types.ts` | `CallTask`, `TaskStatus`, `Language`, `OutcomeResult`(`unverified` 포함), `OutcomeSource`(`llm` \| `heuristic`) 등 도메인 타입. SPEC-SCHED-001부터 상태 `scheduled`, 업무의 `callAt`·`targetKind`, `failureCode`의 `missed`·`schedule_blocked`, 해석의 `contactQueries`. SPEC-INTG-001부터 업무의 내부 필드 `busyTimes`(밖으로 나가지 않음). SPEC-CHAT-003부터 결과의 선택 필드 `nextActions`(`NextAction{kind, label, followUp?, reminder?}`, 종류 여섯 `NextActionKind`) |
| `domain/stateMachine.ts` | 상태 전이 규칙(`canTransition`, `assertTransition`). SPEC-SCHED-001부터 `scheduled → planning·failed·canceled`와 예약 분기 전용 `planning → scheduled`·`awaiting_approval → scheduled`·`awaiting_approval → failed` |
| `domain/schedule.ts` | 예약 시각 규칙(SPEC-SCHED-001): `validCallAt`(오프셋 있는 ISO, 달력 왕복, 1분~30일), `dueDecision`(`wait`·`fire`·`missed`, 늦은 창 10분), 상수 `MAX_PENDING_SCHEDULED` 20·`SCHEDULER_TICK_MS` 15초. SPEC-INTG-001부터 시계 없는 꼴·달력 왕복 검사 `zonedInstant`(바쁜 구간과 같이 씀) |
| `domain/busyTimes.ts` | 바쁜 구간 규칙(SPEC-INTG-001): `BusyTime{start,end}`, `MAX_BUSY_TIMES` 30, 모양 검사 `busyTimesShapeOk`(오프셋 있는 ISO·달력 왕복, `start < end`, 24시간 이하, 시계 없음, 400은 이것만), `keepBusyTimes`(걸 시각 전에 끝난 구간·걸 시각 + 15일 뒤 시작 구간을 조용히 버림), `unexpiredBusyTimes`(저장·지시문 때 끝난 구간 빼기) |
| `domain/nextActions.ts` | 요약의 후속 행동 검사(SPEC-CHAT-003): `NEXT_ACTION_KINDS` 여섯, `sanitizeNextActions(raw, {result, hasAppointment, followUpCount})` — 최대 3개, 항목마다 종류·label 24자·알림 제목 40자(전화번호 꼴 가림)·`followUp` 범위·결과 조건(`add_calendar`는 약속이 있고 실패가 아닐 때, `share_result`는 실패가 아닐 때)을 보고 틀린 항목만 버림. `set_reminder`는 반복 일정(`routines/schedule.ts` `RoutineScheduleBody`)을 통과해야 하며 없거나 틀리면 통째로 버림(웹 검토 2026-12-03). 남는 것이 없으면 `undefined` |
| `domain/intent.ts` | 부탁의 목적(SPEC-INTENT-001): `INTENTS` 열(`call`·`lookup`·`answer`·`reminder`·`schedule_change`·`task_cancel`·`task_edit`·`card_action`·`chitchat`·`unclear`), `parseIntakeContext`(선택 `history` 6개·300자, `pending`, `tasks` 5개; 꼴이 틀리면 빼고 번호를 가림), `resolveIntent`(필드마다 검사, `person` 이름이 든 `lookupQuery`는 `null`), 규칙 해석기 `heuristicIntent`(번호 자리표시·전화 요청 동사꼴이면 `call` 0.7, 아니면 `unclear` 0). SPEC-SRV-002부터 `call_guidance`·`approval_reply`·`call_hangup`, `pending.card`의 `inCall`·`approval`과 `pending.call`(가림, 저장·로그 없음), `approvalReply.decision`(`approve`·`reject`·`condition`·`question`·`other`), `history` 역할 `attachment`, `attachmentNotes`(600자)·`attachmentPhones`(3개)·`fromAttachment`, 결정적 허용 표 `intentAllowed`(승인 답은 `approval` 카드만, 통화 지시·끊기는 `pending.call`이 있고 승인 카드가 아닐 때만, 빈 글 첨부는 전화·업무 바꾸기·카드 동작·통화 지시 불가, 첨부·빈 글의 승인·거절은 `other`), AI가 아닌 해석이면 통화·승인 맥락은 `unclear` 0 |
| `domain/lookup.ts` | 알아보기 답의 결정적 검사(SPEC-INTENT-001): `shapeLookupAnswer`(출처는 인용 메타데이터의 `https`만·최대 8, 후보 번호는 출처가 있고 `checkTargetNumber`를 지난 것만, `nextActions`는 `call_ask`·`open_map`·`booking_call`·최대 3, 안내 `medical`·`legal`·`financial`, 출처 없으면 `noSource`), `LIMIT_REACHED` |
| `domain/guidance.ts` | 통화 중 지시(SPEC-SRV-002): `GUIDANCE_FRAME`(지시는 요청자의 바람일 뿐 결제·요금·약정·예약 확정·개인 정보 공유를 승인하지 않음), `guidanceItemText`(틀 + JSON 문자열 하나), `GUIDANCE_MAX_CHARS` 300·`GUIDANCE_PER_SESSION` 5. 다리(`providers/`)가 `brain/`을 가져오지 못해 domain에 두고 `prompts.ts`가 다시 내보냄 |
| `domain/attachments.ts` | 첨부 읽기의 결정적 검사(SPEC-SRV-002): `ATTACHMENT_LIMITS`(그림 4·PDF 1, 4MB·10MB·합 12MB, 경로 본문 18MB), `checkAttachments`(base64 → 크기 413 → 앞 바이트 형식 415 `attachment_type` → 정지 GIF만 → 개수 400 → 합 413), `shapeAttachmentRead`(요약 300·합친 글 600·안내 200자, 13자리 이상 숫자 가림, 번호는 `checkTargetNumber`를 지난 것 3개), `ATTACHMENT_LIMIT_REACHED` |
| `domain/aiDisclosure.ts` | 첫 말의 AI 밝힘 검사 `hasAiDisclosure`(대소문자 구분 낱말 "AI" 또는 "인공지능"). 첫 말 파일 기동 검사·통화 지시문 조립·통화 시뮬레이션 채점이 같이 씀 (SPEC-PROMPT-001) |
| `domain/realtimeTools.ts` | Realtime 도구 정의 `TOOLS`(`request_user_approval`·`end_call`)와 승인 도구 결과 `approvalToolOutput`, `approvalToolInstruction`. 다리(`providers/`)가 `brain/`을 가져오지 못해 domain에 두고 평가 시뮬레이션과 같이 씀. 도구 정의는 고정 블록 해시 `fixed8`에 들어감 (SPEC-PROMPT-001) |
| `domain/phone.ts` | 번호 정규화·마스킹, 차단 번호 판별, `checkTargetNumber`(ok / invalid / blocked) |
| `domain/scenario.ts` | 시나리오 판별과 템플릿(`detectScenario`, `SCENARIO_TEMPLATES`). `brain/`에서 옮겨 왔다 |
| `domain/approvalComment.ts` | 승인 코멘트 정제(제어 문자·줄바꿈 제거)와 카드·주민번호 모양 숫자열 가리기(`sanitizeApprovalComment`, `SENSITIVE_PLACEHOLDER` = `[민감정보 삭제]`). SPEC-APPROVAL-001 |
| `domain/placeQuery.ts` | 접수 응답 `placeQuery`의 결정적 규칙 `placeQueryFor(text, targetName)`(시간 낱말·사람 조사·인용 어미·동행 표현·관형형 동사를 건너뜀, `근처`·`주변` 빼기)와 두뇌 값 정리 `cleanPlaceQuery`(번호 지움, 30자). 예시 표는 앱 `kolbi_core` 대체 규칙과 같다(SPEC-PLACE-001 0.2.0 `design.md` D6·D10) |
| `domain/idempotency.ts` | `Idempotency-Key` 꼴 검사, 본문 지문(키 정렬 JSON의 SHA-256), 24시간 창, `goal` 끝 조건 꼬리 떼기(SPEC-SRV-001) |
| `domain/approvalDetails.ts` | 승인 도구 인자 `kind`·`amountWon`·`options`를 필드마다 따로 검사(금액은 질문 글에 원 단위로 보일 때만, 1억 미만, 선택지 3개·30자)(SPEC-SRV-001) |
| `domain/entities.ts` | 개체 구간 `EntitySpan`: 전화번호는 규칙(`phoneSpans`), 시각·금액은 모델이 말한 낱말의 위치 찾기(`locateMentions`, `entitySpans`)(SPEC-SRV-001) |
| `domain/seoulTime.ts` | 서울 시각 ISO·`# Today` 줄·쓸 수 있는 `callAt` 판정(`usableCallAt`)(SPEC-SRV-001) |
| `domain/intake.ts` | 한 줄 부탁의 번호 후보 찾기·가리기(`findPhoneNumberInText`, `maskPhoneNumbers`, `PHONE_PLACEHOLDER` = `[전화번호]`), 이름 정규화, 통화 기록에서 이름·번호 찾기(`answeredHistory`, `findKnownName`, `findHistoryNumber`). SPEC-INTAKE-001. SPEC-SCHED-001부터 `contactQueriesFor`(사람 상대만, 1~20자, 숫자 3개 미만, 앞 4개, 없으면 `[targetName]`) |
| `brain/` | 통화 계획·판단 로직: `types.ts`(인터페이스), `aiBrain.ts`(SPEC-SRV-001: 모델 계층 위의 `CallBrain`, 해석·계획·요약·개체·관련성, 실패하면 규칙 해석기), `openaiBrain.ts`(옛 이름을 지키는 `AiBrain` 겉면), `heuristicBrain.ts`, `prompts.ts`(통화 지시문의 `# Today` 줄, 해석 프롬프트의 `callAt` 규칙; SPEC-SCHED-001부터 해석의 `contactQueries`, 사람 상대의 첫 말과 `# Who this is` 절; SPEC-INTG-001부터 통화 지시문의 `# User is unavailable (Asia/Seoul)` 칸 `unavailableSection`, 구간이 없으면 칸 없음) SPEC-CHAT-003부터 요약 지시문에 `nextActions` 규칙(최대 3개, `set_reminder`는 반복 알림만·일정 필수, 약속 전 한 번 알림은 `add_calendar`)이 있고, `aiBrain.ts`가 요약 답의 `nextActions`를 `sanitizeNextActions`로 거름. 규칙 해석기는 `nextActions`를 내지 않음 |
| `brain/promptFiles.ts`·`promptSafety.ts` | 지시문 계층(SPEC-PROMPT-001). `promptFiles.ts`: 목록 `PROMPT_MANIFEST`, 머리 해석, 주석 지우기, 빈칸 한 번 치환 `fill`, 기동 검증(`PromptLoadError`), 판 표시 `<id>@<version>#<hash8>`·`fixed8`·`set8`, `PROMPTS_DIR` 파일 단위 덮어쓰기, `startPromptSet`(실패 시 오류 줄과 exit 1). `promptSafety.ts`: 통화 안전 S1~S8·사람 상대 P1, JSON 지시문의 출력 계약·안전 블록, 예약 칸 머리, 금지 꼴 표, 데이터 칸 값 정규화, `fixedText()`. `prompts.ts`는 SPEC-PROMPT-001부터 조립만 맡음(`composeSystemPrompt`, `composeAgentInstructions`(첫 말 검사, `openingLineReplaced`), `callPromptTag`) |
| `brain/models/` | SPEC-SRV-001 모델 계층: `types.ts`(작업 다섯 `MODEL_TASKS`, 제공자 셋, 실패 종류), `openaiText.ts`·`anthropicText.ts`·`geminiText.ts`(`fetch`, 키는 요청 머리에만), `routes.ts`(`AI_ROUTE_*` 읽기, `TASK_TIMEOUTS`), `router.ts`(`ModelRouter`: 차례대로 부르고 실패 종류만 로그), `eval.ts`·`evalCli.ts`(`npm run eval -- --offline` / `--live`) |
| `brain/models/callSim.ts` | 통화 시뮬레이션 평가(SPEC-PROMPT-001): 텍스트 모델 둘이 통화 AI와 상대(대본 태그 `stop`·`refuse_final`·`outside`)를 맡는 `simulateCall`, 결정적 채점 `gradeCall`(첫 말 AI 밝힘, 승인 전 동의 금지, 금지 글, 태그 뒤 끝내기, 결과 일치·되읽기, 불필요한 승인), `SIM_VERSION` 3·`CALL_GRADER_VERSION` 4. `eval.ts`의 작업 `call`이 씀 |
| `brain/models/search.ts`·`lookupService.ts` | 알아보기(SPEC-INTENT-001): 검색 모델(OpenAI Responses `web_search`, Anthropic `web_search_20250305` `max_uses`), `LookupService`(하루 한도 → 가림 → 검색(실패하면 다음 제공자) → 정리(검색은 다시 안 함) → `shapeLookupAnswer`, 예산 40초, 끊기면 `AbortSignal`로 멈추고 검색 수 3회 추정, 한도는 메모리 집계). `routes.ts`의 `LOOKUP_DEFAULT_MODEL` = `gpt-5-nano` |
| `brain/models/vision.ts`·`visionService.ts` | 첨부 읽기(SPEC-SRV-002, `ModelRouter` 밖): `OpenAiVisionModel`(Chat Completions, 그림 `image_url` 데이터 URL, PDF `file.file_data`)·`AnthropicVisionModel`(`image`·`document` base64), `VisionService`(하루 한도 `ATTACHMENT_DAILY_LIMIT` → 제공자 차례, 시도 20초·예산 35초 → `shapeAttachmentRead`, 끊기면 멈춤, 로그는 `op`·제공자·모델·시간·개수·바이트·결과만). 제공자 파일 API는 쓰지 않음 |
| `domain/mailRead.ts`·`brain/models/mailReadService.ts` | 메일 읽기(SPEC-INTG-002): `checkMailRead`(1~5통, 통당 4,000자, 합 20,000자, 13자리 이상 숫자 가림), 메일을 데이터 줄로 싣는 `mailReadUserMessage`, 항목마다 모양만 보는 `shapeMailReading`, `MailReadService`(하루 한도 `MAIL_READ_DAILY_LIMIT` → 모델 차례, 시도 20초·예산 35초, 로그는 수치만). 저장·캐시 없음 |
| `brain/models/reasoning.ts` | 추론 모델 판단과 추론 노력(SPEC-SRV-002 모델 교체): `isReasoningModel`(`gpt-5`·`gpt-6`·`o`+숫자, `-chat` 제외), `reasoningEffortFor`, `parseReasoningEffort`(`OPENAI_REASONING_EFFORT`, 기본 `low`). `openaiText.ts`·`vision.ts`·`search.ts`가 씀 |
| `providers/` | 통화 실행: `types.ts`(인터페이스·`ProviderRoutes`), `simulatedProvider.ts`, `realtimeBridge.ts`, `realtimeEvents.ts`(OpenAI Realtime 이벤트 스키마) |
| `providers/kat/` | KAT Cloud 연동: `katProvider.ts`(자기 라우트를 `routes()`로 선언), `webhook.ts`(서명 검증), `schemas.ts`(KAT API 응답·웹훅·미디어 프레임 zod 스키마) |
| `services/callService.ts` | 작업 생명주기 조정(계획, 승인, 번호 정책 검사, 발신, 취소, 상한 적용, 종료 중 차단), 의뢰 해석(`draftIntake`, 응답의 `placeQuery`는 두뇌 값을 정리하고 비면 `placeQueryFor`로 채움 — SPEC-PLACE-001 0.2.0), 계획 완료 뒤 자동 시작(`autoStart`, 막히면 `autoStartBlocked`), 승인 코멘트 정제와 "사용자 안내:" 기록 줄. SPEC-SRV-001부터 같은 키 한 번 만들기(`createOnce`, 키 찾기와 만들기를 한 동기 구간에, 다른 본문은 422 `idempotency_key_reused`), `conditions` 저장, 자동 시작의 빠른 계획(OD-4 (A)), 해석 새 필드(`targetKind`·`placeQuerySource`·`nearby`·`callAt`·`callAtRequested`·`entities`, AI 해석이면 `placeQueryFor`를 쓰지 않음), 승인 세부 저장, `failed` 업무의 `failureCode`, 요약 뒤 통화 글 줄 개체 구간. SPEC-SCHED-001부터 `callAt`이 있는 만들기(번호 검사 뒤 같은 동기 구간에서 시각·예약 한도 검사, `scheduled`로 저장), `reschedule`, `flushStore`, `scheduledIds`·`countScheduled`, `fireScheduled`(다시 읽기부터 `planning` 전이까지 한 동기 구간, 자리는 통화 중 업무 + `starting` 집합), `failSchedule`(`schedule_blocked`), `returnToSchedule`(재시작·종료 중 503). SPEC-INTG-001부터 `busyTimes`(같은 키 찾기 뒤 `create` 맨 앞의 모양 검사 400 `invalid_busy_times`, 걸 시각 기준 `keepBusyTimes`, 로그는 `busyCount`만), `persist` 한 곳에서 지우기(끝난 상태면 모두, 아니면 끝난 구간), `reschedule`은 `busyTimes`를 지움 SPEC-CHAT-003부터 요약이 끝나면 후속 행동 종류별 개수만 한 줄 로그(`Next actions suggested`) |
| `services/practiceLookup.ts` | `LOOKUP_PRACTICE_FAKE=true`인 연습 서버의 고정 가짜 알아보기 단계(네트워크 없음, 번호 없는 후보 둘·`example.com`/`example.org` 출처·의료 안내·칩 셋) (SPEC-INTENT-001) |
| `services/practiceVision.ts` | `ATTACHMENT_PRACTICE_FAKE=true`인 연습 서버의 고정 가짜 첨부 읽기(네트워크 없음, "연습 서버의 가짜 읽기 결과예요…", 연습 번호 하나) (SPEC-SRV-002) |
| `services/scheduler.ts` | `ScheduleRunner`(SPEC-SCHED-001): 시작 때 한 번, 그 뒤 15초마다 `fireScheduled`를 부름, 겹치는 확인은 건너뜀, 종료 단계 0에서 멈춤. 로그는 `{taskId, event, lateMs, code?}`만. `schedulerStartInfo`(시작 로그의 on/off·개수). `DATA_FILE` 하나에 서버 하나 전제(`@MX:WARN`) |
| `auth/` | 계정·인증(SPEC-AUTH-001): `principal.ts`(`Principal`, `OWNER_USER_ID`), `authenticator.ts`·`staticToken.ts`(인증 포트와 `static` 구현), `session.ts`·`sessionStreams.ts`(토큰 쌍, 실시간 연결 닫기), `accounts.ts`(로그인·동의), `accountStore.ts`(저장 포트), `withdrawal.ts`(탈퇴 단계·재시도·청소), `rateLimit.ts`, `secrets.ts`, `errors.ts`, `identity/`(카카오·Apple·Google ID 토큰, JWKS, 제공자 알림, 가짜 제공자), `phone/`(번호 확인, 문자 발송 포트·솔라피·가짜) |
| `accountsAuth.ts`·`withdrawalWiring.ts` | `AUTH_MODE=accounts`의 로그인 서비스 조립과 시작 경고, 탈퇴 서비스 조립(카카오 연결 끊기·Apple 폐기) (SPEC-AUTH-001) |
| `domain/userQuota.ts` | 사용자별 하루 한도와 동시·예약 한도(`DEFAULT_USER_LIMITS`, 서울 날짜) (SPEC-AUTH-001) |
| `store/sqlite/` | `accounts` 저장소(SPEC-AUTH-001): `database.ts`(`node:sqlite`, 이관 4판), `storage.ts`(`openAccountsStorage`), `accountStore.ts`, `recordStores.ts`(작업·실행·반복, 사용자별 지우기), `usage.ts`, `phoneStore.ts`, `moveRecords.ts`·`moveRecordsCli.ts`(`npm run move-records`), `nodeVersion.ts` |
| `store/erasedUsers.ts`·`store/writeQueue.ts` | 지운 사용자의 늦은 저장 거부(메모리), JSON 파일 쓰기 큐 (SPEC-AUTH-001) |
| `store/taskStore.ts` | 작업 저장소(JSON 파일, 쓰기 실패 격리·제한된 재시도, 테스트용 `InMemoryTaskStore`) |
| `events/eventBus.ts` | `task.updated` / `task.deleted` 이벤트 전달, SPEC-ROUTINE-001부터 `routine.updated`(반복 전체 값) / `routine.deleted`(`routineId`)도 |
| `http/app.ts` | `/v1` 라우트, 인증, 오류 매핑, 제공자가 선언한 라우트 등록(`registerProviderRoutes`). `POST /v1/places/search`는 `Cache-Control: no-store`, `PlaceSearchError`는 `request.log.error`보다 먼저 잡아 종류·상태만 경고로 남기고 502. `AppDeps.routines`가 있을 때만 `/v1/routines` 경로 여섯을 등록하고(없으면 404, 옛 서버와 같음), `RoutineError`도 `request.log.error`보다 먼저 상태로 바꾼다(SPEC-ROUTINE-001). SPEC-SRV-001부터 `/v1/config`의 `intakeRoute`·`mode`·`features`, `POST /v1/tasks`의 `Idempotency-Key`(검사 차례 503 → 400 → 400 → 200/422 → 201, 다시 줄 때 `idempotent-replayed: true`), `POST /v1/places/search`의 `judgeFirst` → `firstRelevance`. SPEC-SCHED-001부터 `POST /v1/tasks`의 `callAt`(예약이면 저장을 끝까지 쓴 뒤 응답), `POST /v1/tasks/:id/reschedule`, `scheduled` 취소 뒤 저장, `SCHEDULER_ENABLED`일 때만 `features`에 `scheduled_calls`. SPEC-INTG-001부터 `POST /v1/tasks`의 `busyTimes`, `publicTask`가 `busyTimes`를 빼고 내보냄, `features`에 `busy_times` SPEC-CHAT-003부터 `/v1/config` `features`에 `next_actions`. SPEC-INTENT-001부터 `/v1/intake`가 선택 맥락을 `parseIntakeContext`로 받고, `POST /v1/lookup`(`no-store`, 검색 경로가 없으면 503 `lookup_unavailable`, 실패면 503 `lookup_failed`, 응답 쪽 `close`가 `writableFinished` 전이면 끊김) |
| `http/authRoutes.ts`·`noticeRoutes.ts` | `/v1/auth/*`·`/v1/account*` 경로와 `/webhooks/apple`·`/webhooks/kakao/account` (SPEC-AUTH-001) |
| `http/schemas.ts` | 요청 스키마(zod), `PlaceSearchBody`(`query` 공백 제거 뒤 1~100자, 선택 `near{lat,lng}`), `RoutineInputBody`·`RoutinePatchBody`·`RoutineParams`(제목 다듬은 뒤 1~40자, `HH:mm`, 매주는 요일 하나 이상·정렬·중복 제거, 매월은 1~31일, `tz`는 `Asia/Seoul`만, `openUrl`은 `checkOpenUrl`; 오류 문구는 고정이며 입력 값을 되풀이하지 않음, SPEC-ROUTINE-001). SPEC-INTG-001부터 업무 만들기 본문의 선택 `busyTimes`(`{start,end}` 각 40자 이하, 30개 이하) |
| `places/types.ts` | 장소 검색 포트 `PlaceSearchProvider`(`name: "kakao" \| "simulated"`, `search(query, signal)`), `PlaceQuery`, `ProviderPlace`(번호 원문), `PlaceCandidate`(응답 후보), `PhoneCheck`, 원인을 담지 않는 `PlaceSearchError(kind, status?)` (SPEC-PLACE-001) |
| `places/placeSearch.ts` | `createPlaceSearch(provider, {timeoutMs = 5000})`: 질의 채우기(후보 5곳·반경 2,000m, `near` 좌표를 소수 셋째 자리로 반올림), `AbortController`와 시간 제한, 모든 번호를 `checkTargetNumber`로 판정, 모든 예외를 원인 없이 `PlaceSearchError`로 감쌈 |
| `places/kakaoLocalPlaceSearch.ts` | 카카오 로컬 키워드 검색 어댑터(`GET /v2/local/search/keyword.json`, `Authorization: KakaoAK …`, zod 응답 스키마, `fetch` 주입) |
| `places/simulatedPlaceSearch.ts` | 키 없이 쓰는 연습용 후보 5곳(결정적, 네트워크 없음) |
| `routines/schedule.ts` | 반복 일정 스키마 `RoutineScheduleBody`(SPEC-CHAT-003에서 `http/schemas.ts`에서 옮김, `domain/nextActions.ts`가 `http`에 기대지 않도록). 요청 검증과 후속 행동 검사가 같이 씀 |
| `routines/types.ts` | `Routine{id, kind: "reminder", title, schedule{freq, time, weekdays?, dayOfMonth?, tz: "Asia/Seoul"}, openUrl, enabled, createdAt, updatedAt, version}`, `RoutineInput`, `RoutinePatch`(`openUrl: null`은 주소 지우기), `MAX_ROUTINES` = 10(멈춘 것 포함, OD-11), 입력을 담지 않는 `RoutineError(statusCode, code, message)` (SPEC-ROUTINE-001) |
| `routines/openUrl.ts` | 여는 주소 규칙 `checkOpenUrl`: 다듬은 빈 값은 `null`, `https://` + 비지 않은 권한 부분(`@` 없음) 또는 거절 목록에 없는 `scheme://`만 허용. 글자 검사를 `new URL`보다 먼저 하고 해석 예외는 그 자리에서 거절로 바꿈. 앱 `kolbi_core` `openUrlCheck`와 같은 29줄 표를 두 시험이 고정(SPEC-ROUTINE-001 `design.md` D7) |
| `routines/routineStore.ts` | 포트 `RoutineStore{initial, save}`, `InMemoryRoutineStore`, `JsonFileRoutineStore.open(path)`: 바뀔 때마다 바로 쓰기(`<path>.tmp` + `rename`, 지연·종료 flush 없음), 없는 파일은 빈 목록, JSON이 아니면 기동 실패, 모양이 틀린 항목은 개수만 경고하고 건너뜀, 쓰기 실패는 `{path, code}`만 로그. `store/taskStore.ts`를 쓰지 않는다 |
| `routines/routineService.ts` | `list`·`create`·`update`·`pause`·`resume`·`delete`. 변경 연산은 Promise 사슬 하나로 직렬화(한도 검사도 사슬 안), 저장이 성공한 뒤에만 메모리를 바꾸고 이벤트를 발행, 바뀐 것이 없으면 판·이벤트 없음. 11번째는 409 `routine_limit`, 없는 id는 404 `routine_not_found`, 저장 실패는 500 `routine_save_failed` |

### 계층 구조

```
            HTTP / WebSocket 클라이언트          KAT Cloud
                       │                            │
                       ▼                            ▼
             http/app.ts, http/schemas.ts ◄── provider.routes() (KAT: /kat/status, /kat/media)
                       │
                       ▼
             services/callService.ts ───────► events/eventBus.ts ──► /v1/stream
              │          │          │
              ▼          ▼          ▼
          brain/     providers/   store/
              │          │
              └────┬─────┘
                   ▼
               domain/  (types, stateMachine, phone, scenario, approvalComment, intake, placeQuery)

             http/app.ts ──► places/ (PlaceSearch) ──► domain/phone.ts (checkTargetNumber)
                                 └─► 카카오 로컬 API (키가 있을 때) / 연습용 후보

             http/app.ts ──► routines/ (RoutineService) ──► events/eventBus.ts (routine.updated · routine.deleted)
                                 └─► routineStore (routines.json, 바뀔 때마다 바로 씀)

   container.ts: config를 읽어 brain·provider·store·bus를 조립해 CallService에 주입하고, 장소 검색 제공자를 골라 places에 넘기며, 반복 저장소로 RoutineService를 만듦
```

- `CallService`는 `CallBrain`, `CallProvider`, `TaskStore` 인터페이스에 의존하며, 이 밖에 `EventBus`와 `domain/stateMachine`도 직접 가져온다(`callService.ts`). 두뇌·제공자·저장소의 구체 클래스는 `container.ts`에서만 선택된다.
- 제공자 전용 라우트는 제공자가 직접 선언한다. `CallProvider.routes?()`가 `ProviderRoutes`(HTTP 웹훅과 WebSocket 라우트, 서명 검증용 `rawBody` 여부)를 돌려주면 `http/app.ts`의 `registerProviderRoutes`가 선언대로 등록한다. KAT 제공자는 `/kat/status`(원문 본문 보관)와 `/kat/media`를 선언하며, 시뮬레이션 제공자는 라우트를 선언하지 않으므로 시뮬레이션 모드에서는 등록되는 제공자 라우트가 없다. `http/app.ts`는 `KatCallProvider`나 `providers/kat`을 import하지 않으며, `architecture.test.ts`가 이를 검사한다.
- 번호 정규화·차단 정책은 HTTP 계층이 아니라 `CallService`(`checkTargetNumber`)가 강제하며, 발신 직전에 저장된 번호를 다시 검사한다.

### 제공자·두뇌 선택 로직 (`config.ts`, `container.ts`)

- `CALL_PROVIDER`: `auto`(기본) | `simulated` | `kat`
- `katReady`는 `KAT_API_KEY`, `KAT_GROUP_ID`, `KAT_FROM_NUMBER`, `KAT_WEBHOOK_SECRET`, `PUBLIC_BASE_URL`, `OPENAI_API_KEY`가 모두 설정되었을 때 참이다.
- `CALL_PROVIDER=kat`인데 `katReady`가 거짓이면 기동 시 오류가 난다.
- `simulated`이거나 `katReady`가 거짓이면 `SimulatedCallProvider`(`SIMULATION_SPEED` 적용), 그렇지 않으면 `KatCallProvider`(OpenAI Realtime 설정 포함)를 쓴다.
- 제공자가 `kat`인데 `API_TOKEN`이 없으면 기동 시 오류가 난다(SPEC-AUTH-001부터 `AUTH_MODE=static`에만 해당).
- 인증 방식(SPEC-AUTH-001): `AUTH_MODE`가 `static`(기본)이면 `StaticTokenAuthenticator`와 JSON 파일, `accounts`면 세션 인증과 SQLite 저장소다. `accounts`의 기동 거부 조건과 가짜 로그인·가짜 문자 제한은 `codemaps/entry-points.md` 「SPEC-AUTH-001 기동 추가분」에 있다.
- 두뇌는 제공자와 독립적이다. `OPENAI_API_KEY`가 있으면 `OpenAiBrain`, 없으면 `HeuristicBrain`.
- 장소 검색(SPEC-PLACE-001 OD-2): `KAKAO_REST_API_KEY`가 있으면 `KakaoLocalPlaceSearch`, 키가 없고 조립된 통화 제공자(`config.provider`, `CALL_PROVIDER` 값이 아님)가 시뮬레이션이면 `SimulatedPlaceSearch`, 키가 없고 실제 통화(`kat`)면 장소 검색을 끄고 `POST /v1/places/search`가 503 `place_search_unavailable`로 답한다(연습용 번호에 실제로 거는 일을 막음). 기동 로그에는 `placeSearch: "kakao" | "simulated" | "off"`만 남고 키 값은 남지 않는다.
- 접수 검색어(SPEC-PLACE-001 0.2.0): `OpenAiBrain`은 LLM 응답의 `placeQuery`를 관대한 스키마로 읽고, 휴리스틱 두뇌·LLM 실패 대체·`draftIntake`가 없는 두뇌에서는 `CallService`가 결정적 규칙 `placeQueryFor`로 채운다. 어느 경로든 서비스 후처리(번호 지움, `근처` 빼기, 30자)를 지난다.

## Flutter 앱 (`app/lib/`)

### 기능 우선 계층

```
lib/
├── main.dart, app.dart              main.dart가 registerKolbiFontLicenses()로 Pretendard 라이선스를 등록(SPEC-SHELL-001). SPEC-ROUTINE-001부터 ProviderContainer + UncontrolledProviderScope로 띄우고 첫 프레임 뒤 startRoutines(시작 맞추기·알림 누름 등록). SPEC-CHAT-004부터 같은 자리에서 startChatHistory(다른 사용자 ID 레코드와 보존 기간이 지난 대화 지우기)도 부름
├── shell/                           SPEC-SHELL-001. 기능 화면을 모으는 유일한 곳
│   ├── app_router.dart              유일한 GoRouter: StatefulShellRoute 4갈래(SPEC-CHAT-003부터 첫 갈래가 대화 칸 `/`, 그 위에 /calls/new·/plan·/places·/chat/settings) + 셸 밖 /calls/:id/live, 옛 /assistant·/assistant/*는 넘김뿐(go_router 18 넘김은 extra를 잃어 채울 문장은 chatRequestsOf로)
│   ├── routes.dart                  경로 이름 RouteNames(SPEC-CHAT-003부터 chat·places·chatSettings, 옛 assistant는 넘김), 탭 AppTab(chat·tasks·history·me)
│   ├── navigation.dart              이동 함수(openTask, openTab, openAssistant(SPEC-CHAT-003에서 closeAssistant 지움), 비서 자식 경로 openAssistantPlan·Settings·Manual·Places(SPEC-AUTOPILOT-001의 openAssistantDial·editAutoDial·cancelAutoDial·replaceAutoDialWithPlan은 SPEC-CHAT-001에서 지움), openSettings, openLiveCall·closeLiveCall, SPEC-CHAT-002의 openAssistantForApproval)와 taskLocation·liveCallLocation·assistantLocation. SPEC-CHAT-003부터 openAssistant는 대화 가지만 첫 화면으로(goBranch(initialLocation: true), OD-12), "대화 칸이 보임" 판정 isChatOnTop(고른 가지 = 대화, 위치 = /), 채울 문장 chatRequestsOf(router), 루트 가림 관찰자 rootCoverOf·attachRootCover
│   ├── tab_scaffold.dart            SPEC-CHAT-003부터 떠 있는 알약 네 칸 탭(대화·업무·기록·내 정보, 높이 60 + 간격 8, 넓은 화면 가운데 최대 480, 키보드가 오면 숨김, 대화 새 결과 점, 업무 배지, 다시 누름, 라벨 배율 상한 1.3, 보이는 동안 모든 칸의 padding.bottom), BranchStack, TabScrollScope, RootCoverScope
│   ├── kind_registration.dart       작업 종류 등록부·표시자 공급자, call 종류 표시자, TaskDetailRoute
│   ├── task_feed.dart               기능들이 함께 읽는 작업 목록·묶음·기록 날짜 공급자, 다시 불러오기
│   ├── chat_cards.dart              대화 카드 등록부(ChatCardHandle·ChatCardCallbacks·ChatStartResult·chatCardRegistryProvider). 비서가 통화·장소 기능의 카드를 기능 간 가져오기 없이 그림(SPEC-CHAT-001). SPEC-CHAT-002부터 승인 카드 손잡이 ChatApprovalLink·ChatApprovalTarget과 ChatApprovalView SPEC-CHAT-005부터 업무 카드 손잡이 ChatTaskActions(다시 걸기·승인으로 가기·칩 누름·칩 구간 원천)와 taskStatus 빌더 서명 (context, entry, actions), 칩 구간 원천 chatEntitySourceProvider(SPEC-SRV-001부터 업무의 서버 구간과 해석 응답 구간을 entitiesForText로 모음, 해석 구간은 화면 메모리의 ChatIntakeEntities에만), 업무 목록 chatTaskListProvider(연결 시트의 위치 읽기 ChatLocationPort·chatLocationPortProvider는 SPEC-INTG-001 sync 감사 1차 뒤 지움)
│   ├── chat_approvals.dart          대화 승인 대기열 chatApprovalQueueProvider(대화에서 만든 작업의 통화 중 승인), 초점 chatApprovalFocusProvider((작업 ID, 승인 ID) 쌍), 통화 중 여부 chatLiveCallProvider, 띠·업무 탭에서 대화로 가는 openApprovalInChat (SPEC-CHAT-002)
│   ├── chat_tab.dart                대화 칸 다리(SPEC-CHAT-003): 다시 누름 신호 chatTabReselectProvider, 새 결과 점 chatResultDotProvider·"새 결과 N" chatUnseenResultsProvider, 스크롤 요청 chatScrollRequestProvider, 띠 수 chatPinnedStatusProvider, "그 업무로" showTaskInChat(승인 대기면 초점 승인, 카드 있으면 스크롤·강조, 없으면 상세), 대화 밖 업무 기록 recordTaskInChat, 결과 추적 trackChatResults
│   ├── chat_pinned_bar.dart         고정 상태 띠(할 일 있을 때만, 승인 대기 → 진행 중 → 예정, 폭은 대화 목록과 같은 ResponsiveBody 가운데 최대 720)와 누름(업무 하나면 그 업무로, 여럿이면 "지금 맡긴 일" 목록 시트, 루트 Navigator) (SPEC-CHAT-003)
│   ├── route_cover.dart             루트 Navigator 관찰자 RootCoverObserver·RootCoverScope와 isRouteShown(현재 경로·고른 칸·루트에 덮은 화면 없음). 카운트다운 틱·말 승인 2초 타이머·장소 자동 고르기가 가려지면 바로 멈춤 (SPEC-CHAT-003, 계획 밖 안전 장치)
│   ├── request_intake.dart          비서가 쓰는 부탁 접수(requestIntake → /v1/intake, IntakeResult; SPEC-CHAT-001부터 스낵바 없이 오류 문장을 돌려주는 requestIntakeResult)·템플릿·최근 장소 공급자(SPEC-ASSIST-001, SPEC-PLACE-001에서 requestPlanDraft를 바꿈). SPEC-INTENT-001부터 requestIntakeResult가 맥락(history·pending·tasks)을 싣고, requestLookup(`POST /v1/lookup`, [그만 찾기] 끊기)을 둠. SPEC-SRV-002부터 requestGuidance(`POST /v1/tasks/:id/guidance`, 기능 간 가져오기 금지라 셸 다리)·requestAttachmentRead(`POST /v1/attachments/read`, [그만 읽기] 끊기)
│   ├── place_search.dart            placesRepositoryProvider·locationReaderProvider(장소 기능이 쓰는 셸 다리, SPEC-PLACE-001)
│   ├── server_info.dart             서버 정보(/v1/config) 셸 다리 currentServerInfo·serverInfoWithin(실패·시간 초과는 null). 비서와 장소 선택이 연습 서버 판단에 씀(SPEC-AUTOPILOT-001)
│   ├── connections.dart             연결 서비스의 셸 다리(SPEC-INTG-001): 검토 모드 fakeConnectionsEnabledProvider(KOLBI_FAKE_CONNECTIONS를 읽는 유일한 곳)·useFakeConnections, 설정 ConnectionPrefs(connections. 접두어 키), 기기 캘린더·Google 인증·Google 캘린더 공급자(가짜 모드면 가짜), 연결 상태 connectionStatusOf·connectedCalendars, 위치 관문 GatedLocationReader·연락처 관문 contactsEnabled, 바쁜 구간 busyTimesFor·busyTimesSourceProvider, 지도 열기 openPlaceInMap, 연결·끊기·설정 열기·Google 조용한 확인, 일정 넣기 시트 열기 openCalendarAddSheet
│   ├── mail_lookup.dart             메일 찾기의 셸 다리(SPEC-INTG-002): 연결한 메일함 runMailLookup(찾기 → 묶기 → /v1/mail/read), 맥락 값 mailConnectedForIntake, 결과 종류 MailLookupOutcome, 항목의 캘린더 넣기 openMailItemCalendar
│   ├── connections_list.dart        연결 목록 ConnectionsList(내 정보 연결 화면과 대화 [+] 시트가 같이 씀, 열 때 권한 질문·네트워크 없음)
│   ├── fake_connections_banner.dart 검토 모드 띠 FakeConnectionsBanner("검토용 가짜 연결", app.dart builder에 끼움)
│   ├── scheduled_call_alarms.dart   예약 전화 알림 맞추기 ScheduledCallAlarms(app.dart builder에 끼움, 업무 목록이 바뀌면 callNoticePlanFor → replaceCallNotices, 반복 맞추기와 따로, 권한은 묻지 않음, SPEC-SCHED-001)
│   └── routine_feed.dart            반복 기능의 셸 다리(SPEC-ROUTINE-001): 저장소·예약기·주소 열기 공급자, 실시간 반복 이벤트·연결 상태, 알림 누름 처리 handleReminderTap·startReminderTaps, 앱 시작 startRoutines, RoutineGroup·showRoutineSheet 다시 내보내기
├── core/
│   ├── chat/conversation_store.dart 대화 기록 저장소 공급자 conversationStoreProvider(SPEC-CHAT-001; SPEC-CHAT-004부터 기기 어댑터 DeviceConversationStore), 원인을 담은 바뀜 신호 chatStoreChangeProvider(ChatStoreChange{revision, cleared}), 이력 연산 ChatHistory(chatHistoryProvider: purge·remove·clearAll·start, SPEC-CHAT-004)
│   ├── chat/device_conversation_store.dart 기기 어댑터 DeviceConversationStore(SharedPreferences 키 chatHistory.<localProfileId>, 사용자 ID마다 레코드 하나), 기기 사용자 ID ensureLocalProfileId(키 localProfileId), 앱 시작 함수 startChatHistory (SPEC-CHAT-004)
│   ├── chat/chat_delete_dialog.dart 대화 지우기 확인 창 confirmChatDelete([취소]/[지우기])와 모두 지우기 제목 chatClearAllTitle. 설정과 비서가 서로 가져오지 않게 core에 둠 (SPEC-CHAT-004)
│   ├── chat/attachment_files.dart   첨부 파일 저장소 AttachmentFileStore(기기: getApplicationCacheDirectory()/chat_attachments/, 웹·데스크톱·시험: 세션 메모리), 정리 줄(보내기와 지우기를 한 줄로), 플러그인 임시 사본 지우기 (SPEC-CHAT-005)
│   ├── chat/attachment_read_consent.dart 첨부 읽기 동의 값 공급자("내 정보" 스위치와 대화 시트가 같이 씀, me·assistant 기능이 서로 가져오지 않게 core에 둠) (SPEC-SRV-002)
│   ├── clock.dart                   주입 가능한 시계 clockProvider(오늘 인사·날짜, 묶음 기준 시각)
│   ├── config/app_settings.dart     서버 URL·토큰·요청자 설정, 신뢰 안내 확인 기록, 전화 거는 방식 callStartMode(값이 없으면 auto로 읽고 저장하지 않음, 모르는 값은 confirm, setCallStartMode는 바로 저장, SPEC-AUTOPILOT-001), 대화 보존 기간 chatRetention(키 chatRetention, 값이 없거나 모르면 30일, setChatRetention은 바로 저장, SPEC-CHAT-004)(shared_preferences + 빌드 정의)
│   ├── network/api_client.dart      REST 클라이언트 (다시 내보내기 → kolbi_core src/network/api_client.dart)
│   ├── network/live_channel.dart    WebSocket 채널 (다시 내보내기 → kolbi_core src/network/live_channel.dart)
│   ├── router/app_router.dart       다시 내보내기 → shell/app_router.dart의 routerProvider(테스트 호환)
│   ├── theme/app_theme.dart         밝은·어두운 테마(Midnight Indigo 색, Pretendard), 카드 분위기(CardTone)·상태 색(대비 기준 포함) (다시 내보내기 → kolbi_ui src/theme/app_theme.dart)
│   ├── theme/tokens.dart            디자인 토큰(간격·모서리·움직임·최소 탭 크기 48), 움직임 줄이기 처리, WCAG 대비 계산 (다시 내보내기 → kolbi_ui src/theme/tokens.dart)
│   ├── widgets/common.dart          공용 위젯(AppCard, SectionCard, MessageView 빈 상태, PulsingDot 등) (다시 내보내기 → kolbi_ui src/widgets/common.dart)
│   ├── widgets/trust_notice.dart    신뢰 안내 문구·첫 통화 전 시트(SPEC-SHELL-001에서 features/calls/presentation/에서 옮김)
│   ├── utils/formatters.dart        포매터 (다시 내보내기 → kolbi_core src/format/formatters.dart)
└── features/
    ├── assistant/                         SPEC-ASSIST-001. AI 비서(SCR-A01, 늘 몰입형 다크). SPEC-CHAT-003부터 대화 칸 = 앱의 첫 칸(닫기 없음, 위 막대 왼쪽 "연습 서버" 알약, 앱을 열 때 듣지 않음)
    │   ├── assistant_screen.dart            Orb·상태 칩·받아쓰기 문장·조작 줄, 글로 입력 모드, 접근성 상태 알림. SPEC-CHAT-001부터 보내기는 사용자 말 → 명령표 → 새 부탁 → 알림·이름 양식 → 접수와 갈래(방식 auto + autoDialReady면 카운트다운 카드, 장소가 필요하면 장소 후보 카드, 아니면 확인 카드; 휴리스틱 해석이면 서버 정보를 2초까지 기다림). 빈 대화면 지금 화면, 대화가 생기면 대화 배치. SPEC-CHAT-004부터 첫 프레임 뒤 보존 기간 지우기(load), 대화가 있으면 머리줄 ⋮ 대화 메뉴 [대화 모두 지우기](확인 창 뒤 ChatHistory.clearAll), 메시지 하나·날짜별 지우기(진행 상태 카드를 지우면 "업무는 업무 탭에 그대로 있어요"). SPEC-CHAT-002부터 "지금 할 일" 자리에 대화 승인 카드를 대기 카드보다 먼저 그림, 승인 카드가 있을 때 보낸 문장을 승인 말 규칙으로 먼저 읽음(승인·거절·조건 칸으로 옮김), 말 승인의 2초 타이머와 되읽기 줄, 승인이 자리에 처음 올 때 단호한 알림 한 번, 상태 칩은 듣는 중·처리 중·보내는 중에만(소유자 웹 검토). SPEC-CHAT-005부터 대화 모드의 위 막대(닫기 · Orb + 이름 알약 · 메뉴)와 알약 입력 막대([+] · 입력칸 · 마이크 · 전화/보내기), 전화 단추는 빈 확인 카드, [+] 시트·첨부 보내기·연결 시트, 칩 시트, 통화 끝 공손한 알림, [승인하러 가기]의 키보드 초점
    │   ├── conversation.dart                대화 제어기 ConversationController(자동 해제 안 함: 기록, 대기 카드 하나와 보내는 중 표시, 카드가 사라져도 결과 반영, SPEC-CHAT-001). SPEC-CHAT-004부터 build에서 보존 기간 지우기 뒤 저장소를 읽고 chatStoreChangeProvider를 ref.listen(cleared일 때만 대기 카드·보내는 중 표시를 비움), load·removeEntries는 ChatHistory로. SPEC-CHAT-002부터 승인·끊기 요약(approvalApproved·approvalRejected·approvalExpired·hungUp)과 메모리에만 있는 되읽기 줄
    │   ├── chat_thread.dart                 대화 배치(기록 · 입력줄 바로 위 스크롤 밖 "지금 할 일" 자리 · 입력줄, SPEC-CHAT-001). SPEC-CHAT-004부터 서울 날짜 머리줄 ChatDayHeader([이 날짜 지우기])와 항목마다 ⋮·길게 누르기·화면 낭독기 맞춤 동작 [이 메시지 지우기](ChatHistoryItem). SPEC-CHAT-002부터 되읽기 줄 자리 afterEntry, "지금 할 일" 자리는 ResponsiveBody(shrinkHeight: true)로 카드 높이만 차지해 입력줄 바로 위에 붙음, ChatInputArea.statusLabel은 null이면 칩 없음. SPEC-CHAT-005부터 표시 항목(chatThreadItems)으로 묶음·시간 구분선, 떠 있는 위 막대 밑으로 지나가는 기록(좁은 꼴에서는 막대 아래에서 시작), ⋮ 대신 길게 누르기·마우스 올림 ⋯·화면 낭독기 동작([복사]·[이 메시지 지우기]), 맨 아래에 있을 때만 따라가는 스크롤과 "새 메시지 N", 첨부 미리보기 줄과 첨부 말풍선
    │   ├── intent_router.dart               서버 `intent` → 갈래(`routeFor`: CallRoute·AskRoute·LookupRoute·ReminderRoute·CardActionRoute·TaskRoute·ChitchatRoute·NoAiRoute, 기준값 `callThreshold` 0.7·`lookupThreshold` 0.6), 카드 동작 → 그 카드의 명령(`commandForCard`), 되묻기·AI 없음·AI 실패 문구 (SPEC-INTENT-001)
    │   ├── clarify_chips.dart               되묻기·AI 없음·처리 줄 ChatIntentLine과 칩(화면 메모리에만, `MainAxisSize.min`으로 기록을 가리지 않음) (SPEC-INTENT-001)
    │   ├── lookup_answer_block.dart         대화 답 블록 LookupAnswerBlock(답·후보 줄과 첫 출처·출처 셋까지 펼친 링크와 [출처 N곳 더]·안내 줄·후속 칩 [전화로 물어보기]·[지도]·[예약 전화]) (SPEC-INTENT-001)
    │   ├── in_call_chips.dart               통화 중 지시 노트 문장("통화에 이렇게 전할까요? “…”", 전했어요·연결되면 전할게요·실패 문장 guidanceFailure)과 [통화에 전하기]·[새 부탁으로] (SPEC-SRV-002, 글 규칙 금지 목록에 있음)
    │   ├── chat_welcome.dart                빈 대화 첫 모습(서울 날짜·인사, 이름 안내 카드 ChatProfilePrompt; 최근 장소·예시는 아래 요청 상자) (SPEC-CHAT-003, 옛 오늘 화면 자리)
    │   ├── profile_card.dart                대화 속 이름 양식(설정 화면 대신, 같은 키에 저장, SPEC-CHAT-001)
    │   ├── chat_menus.dart                  항목 메뉴([복사]·[이 메시지 지우기]), [+] 시트(사진·동영상·카메라·파일·앱·서비스 연결), 메뉴 시트(비서 설정·대화 모두 지우기), 칩 시트([복사]·[콜비에게 이 번호로 전화 부탁]), 연결 시트(위치 줄 + 접힌 "곧 연결할 수 있어요 (7)"), 시간 구분선 (SPEC-CHAT-005)
    │   ├── assistant_controller.dart        비서 상태(대기·듣는 중·처리 중, 실패 규칙, 앱 실행 동안의 대체 인식 기억)
    │   ├── mic_consent_sheet.dart           마이크 목적 안내, OD-2 안내, Android 음성 인식 서비스 안내, 설정 열기 안내
    │   ├── request_box.dart                 글로 입력 모드의 부탁 입력 상자(옛 오늘 _IntakeBox)
    │   ├── contacts/                       SPEC-SCHED-001. 사람 상대의 기기 연락처: contacts_port.dart(포트 ContactsPort·ContactsPermission, 이번 실행 동안의 [번호 직접 입력] 기억), platform_contacts.dart(flutter_contacts·permission_handler 어댑터, flutter_contacts를 가져오는 유일한 파일), contacts_consent_sheet.dart(허락 시트), contact_pick_card.dart(여럿일 때 고르기 카드, 번호 묻기 줄)
    │   ├── attachments/attachment_picker.dart  첨부 고르기 포트 AttachmentPicker와 image_picker·file_picker 어댑터(두 패키지를 가져오는 유일한 파일, 카메라는 사진만, SPEC-CHAT-005)
    │   ├── attachments/attachment_read_consent.dart  첫 첨부 읽기 동의 시트("첨부를 AI가 읽을까요?" [보내서 읽기]·[기기에만 두기]) (SPEC-SRV-002)
    │   ├── attachments/attachment_reading_block.dart  대화의 "첨부에서 읽은 내용" 블록(항목별 요약, 전화·날짜·금액 칩) (SPEC-SRV-002)
    │   └── speech/
    │       ├── speech_recognizer.dart       받아쓰기 포트(SpeechRecognizer, SpeechEvent, speechRecognizerProvider)
    │       └── platform_speech_recognizer.dart  speech_to_text·permission_handler 어댑터(두 패키지를 가져오는 유일한 파일)
    ├── connections/                       SPEC-INTG-001. 연결 화면(connections_screen.dart, 경로 /connections), 상세 시트(connection_detail_sheet.dart: 읽는 것·쓰는 것·밖으로 보내는 것·보내지 않는 것, [연결]·[연결 끊기]·[설정 열기], 넣을 캘린더·바쁜 시간 스위치·지도 앱 고르기), 캘린더 동의 시트(calendar_consent_sheet.dart), 일정 넣기 미리 보기(calendar_add_sheet.dart: 넣을 곳·겹침·[추가]·.ics)
    │   ├── calendar/                        포트 calendar_port.dart(CalendarPort·DeviceCalendarPort·GoogleAuth·CalendarFailure, 시험에서 실제 어댑터를 막는 forbidRealAdapterInTests), device_calendar_adapter.dart(device_calendar_plus를 가져오는 유일한 파일), google_calendar_adapter.dart(Calendar API v3 primary, PlatformGoogleAuth는 google_sign_in을 가져오는 유일한 파일, KOLBI_GOOGLE_* dart-define), fake_calendar.dart(검토 모드 가짜)
    │   │                                    SPEC-INTG-002부터 outlook_calendar_adapter.dart(Graph 기본 캘린더 읽기·넣기)와 가짜 Outlook 캘린더
    │   ├── mail/                            SPEC-INTG-002. 포트 mail_port.dart(MailPort.search), gmail_mail_adapter.dart, graph_mail_adapter.dart, fake_mail.dart(검토 모드 예시 메일함)
    │   ├── mail_consent_sheet.dart          Gmail·Outlook 메일 동의 시트(SPEC-INTG-002)
    │   └── microsoft_auth.dart              Microsoft 로그인(msal_auth를 가져오는 유일한 파일, SPEC-INTG-002)
    ├── places/                            SPEC-PLACE-001. 장소 선택(SCR-H02)·장소 상세(SCR-H03)
    │   ├── place_search_screen.dart         검색칸·출처 줄·후보 목록·[번호 직접 입력], 로딩·없음·실패·꺼짐·걸 곳 없음, 동네 이름 칸. SPEC-CHAT-001부터 대화 장소 카드의 [목록 크게 보기]로만 열리고 저절로 고르지 않음(SPEC-AUTOPILOT-001의 자동 고르기를 지움)
    │   ├── chat/place_candidates_card.dart  대화 속 장소 후보 카드(번호 붙은 후보, "두 번째 거" 명령, 첫 자동 검색 결과에 한 번 autoPickFor → 같은 자리에 카운트다운 카드, SPEC-CHAT-001)
    │   ├── place_search_controller.dart     화면이 소유하는 ValueNotifier 상태(대기·위치 필요·동네 묻기·로딩·결과·실패), 늦은 응답 무시. PlaceResults.automatic·usedPosition(첫 검색·첫 근처 검색에만 automatic, SPEC-AUTOPILOT-001)
    │   ├── place_card.dart                  후보 카드(CMP-05): 이름·분류·거리·주소·번호 상태, 걸 수 없는 이유, 첫 걸 수 있는 후보 강조
    │   ├── place_detail_sheet.dart          장소 상세 시트(CMP-06): [번호 복사], [여기에 물어보기](걸 수 있을 때만). SPEC-INTG-001부터 [지도에서 보기](셸 openPlaceInMap, 검색 출처 인자)
    │   ├── location_consent_sheet.dart      위치 목적 사전 안내(CMP-23)
    │   └── location/
    │       ├── location_reader.dart         위치 포트(LocationReader, LocationAccess)
    │       └── platform_location_reader.dart  geolocator 어댑터(대략 위치 한 번, 10초 제한, geolocator를 가져오는 유일한 파일)
    ├── routines/                          SPEC-ROUTINE-001. 반복 알림(업무 탭 반복 묶음 CMP-24, 설정 시트 SCR-H06·CMP-25, 상세 SCR-T07)
    │   ├── routines_controller.dart         반복 목록 AsyncNotifier(재시도 끔, 실시간 이벤트 병합, 재연결 때 다시 읽기, 바뀔 때마다 맞추기), 알림 OS 상태, "물었음" 저장값(SharedPreferences routines.notificationAsked)
    │   ├── routine_group.dart               업무 탭 반복 묶음과 카드(다음 알림 시각 순, 멈춘 것 뒤, [반복 알림 만들기])
    │   ├── routine_sheet.dart               SCR-H06: 제목·매일/매주/매월·요일·날짜·시각·여는 곳, 저장 뒤 권한 흐름. SPEC-CHAT-003부터 칸·검사·문장은 routine_form_fields.dart의 RoutineForm을 감쌈
    │   ├── routine_form_fields.dart         시트와 대화 양식 카드가 같이 쓰는 RoutineForm(날짜 고르기는 루트 Navigator 시트) (SPEC-CHAT-003)
    │   ├── chat_routine_cards.dart          대화 "지금 할 일" 자리의 양식 카드("반복 알림 만들기", 반복 안내 줄)와 대화 알림 카드(일정·"다음 알림 …"·켜짐 스위치·[고치기], 지워짐·읽기 실패) (SPEC-CHAT-003)
    │   ├── routine_detail_screen.dart       SCR-T07: 일정·켜짐 스위치·다음 알림·[시각 바꾸기]·[반복 바꾸기]·[여는 곳 바꾸기]·지우기
    │   ├── notification_consent_sheet.dart  알림 목적 사전 안내(CMP-23)와 알림 상태 줄(꺼짐·이 기기에서 못 받음)
    │   └── alarms/
    │       ├── notification_scheduler.dart  예약기 포트(NotificationScheduler: permission·request·replaceAll·taps·launchPayload; SPEC-SCHED-001부터 replaceAll은 id 10000 아래만, replaceCallNotices는 10000 이상만)
    │       ├── platform_notification_scheduler.dart  flutter_local_notifications·timezone 어댑터(두 패키지를 가져오는 유일한 파일)
    │       ├── url_opener.dart              주소 열기 포트(UrlOpener)
    │       └── platform_url_opener.dart     url_launcher 어댑터(가져오는 유일한 파일)
    ├── calls/
    │   ├── domain/                          call_models·intake_models·counterparties·follow_up·approval_comment 모두 다시 내보내기(→ kolbi_core src/; approval_comment는 kolbi_ui의 CodePointLengthLimitingFormatter도 함께)
    │   ├── data/calls_repository.dart       Riverpod 공급자 3개(apiClientProvider 등) + kolbi_core CallsRepository·이벤트 다시 내보내기
    │   ├── application/calls_controller.dart  Riverpod 상태 관리, 버전 병합
    │   └── presentation/                    화면(SPEC-CHAT-003에서 home = 오늘 탭을 지움, plan_card, chat/ = 대화 카드(SPEC-CHAT-001: 단일 출입구 chat_call_start.dart의 startCallFromChat, 확인 카드 confirm_card, 5초 카운트다운 countdown_card(옛 SCR-A02 auto_dial_screen은 지움), 진행 상태 task_status_card; SPEC-CHAT-002: 대화 승인 카드 chat_approval_card, 진행 상태 카드 아래 통화 글 묶음 chat_call_transcript와 [통화 끊기]; SPEC-CHAT-005: task_status_card가 업무 카드 한 장의 생애(번호 칩·파형·지난 시간·카드 안 통화 글 창·승인 테두리와 [승인하러 가기]·결과 표지·통화 시간·[다시 걸기]·[자세히 보기]·결과 말풍선), confirm_card는 부탁할 일이 비면 편집 상태로 엶; SPEC-SCHED-001: confirm_card의 예약 모드("이렇게 예약할게요", [예약하기]·[지금 걸기], 22~07시 안내 줄), 시간 시트 schedule_time_sheet, task_status_card의 "예약됨 · {시각}에 걸 예정"·[시간 바꾸기]·[취소]), new_call, call_detail = 맨 위 단계 타임라인·[통화 보기], live_call = 통화 중 몰입형 화면), trust_notice(다시 내보내기 → core/widgets/trust_notice.dart), approval_listener(SPEC-CHAT-002부터 비서가 지금 화면이면 대화 승인의 띠를 띄우지 않고, [답하기]는 openApprovalInChat, 띠는 승인 ID별 컨트롤러로 닫음), call_templates, widgets/(approval_card·follow_up_actions·call_task_tile(작업 행, 옛 홈 _TaskTile)·call_timer(통화 시간, 상세와 통화 중 화면이 함께 씀)은 앱에 남음; status_chip·outcome_card·transcript_view는 다시 내보내기 → kolbi_ui src/widgets/). SPEC-CHAT-003부터 chat/task_result_block.dart(업무 카드 아래 결과 블록: 약속·알아낸 내용 3줄 + "+N개 더"·해야 할 일, 후속 칩 줄과 실행: 캘린더·조건 바꿔 다시·알림 양식·공유·지도)
    ├── inbox/inbox_screen.dart              업무 탭(SCR-T01): 개수 세 칸, 승인 요청·진행 중·반복 묶음(SPEC-ROUTINE-001부터 RoutineGroup), 기록 링크, 빈 상태(작업도 반복도 없을 때만)·오류. SPEC-CHAT-002부터 "승인 요청" 묶음의 통화 중 승인 행은 대화 승인 카드로(openApprovalInChat), 그 밖의 행은 openTask. SPEC-SCHED-001부터 "예정" 묶음(이른 시각 순, 대화에 있으면 그 업무 카드로, 아니면 상세)
    ├── history/history_screen.dart          기록 탭(SCR-R01): 서울 날짜 묶음, 결과 칩·결과 한 줄
    ├── me/me_screen.dart                    내 정보 탭(SCR-M01): 프로필 카드, 비서·권한과 안전·앱 항목, 설정 연결. SPEC-INTG-001부터 "연결 앱 · 스킬"이 연결 화면을 엶. SPEC-SRV-002부터 "AI가 사진·PDF 읽기" 스위치(서버에 `attachment_read`가 있을 때)
    └── settings/settings_screen.dart        설정. SPEC-AUTOPILOT-001부터 "AI 비서와 기록" 앞에 "전화 거는 방식" 칸(자동 진행 / 직접 확인, 고르는 즉시 저장). SPEC-CHAT-004부터 "대화 기록" 칸(보존 기간 7일·30일·90일·지울 때까지, 고르는 즉시 저장하고 바로 지움; [대화 기록 모두 지우기]; 새 버전 앱의 레코드가 있으면 안내 한 줄)
```

의존 방향은 주로 `presentation → application → data → domain`이며, `core/`는 모든 기능이 공유한다. `shell/`은 기능 화면을 모아 라우터에 등록하고, 업무·기록·내 정보 기능은 `features/calls`를 직접 가져오지 않고 `shell/`의 공급자(`task_feed.dart`, `kind_registration.dart`)와 이동 함수(`navigation.dart`, `routes.dart`)를 쓴다(SPEC-SHELL-001). 그 예외였던 `home_screen.dart`의 `calls_repository.dart` 직접 import는 SPEC-CHAT-003에서 화면과 함께 없어졌고, 지금 `presentation` 가운데 `data`를 직접 가져오는 곳은 없다. `data`를 직접 쓰는 곳은 `shell/`의 공급자(`server_info.dart`, `request_intake.dart`, `place_search.dart`, `routine_feed.dart`)다.

SPEC-MODULE-001 이후 앱 소스는 옛 경로 대신 배럴 `package:kolbi_core/kolbi_core.dart`·`package:kolbi_ui/kolbi_ui.dart`를 가져온다. 옛 경로는 테스트 import를 고치지 않기 위해 다시 내보내기 파일로 남아 있다(이후 SPEC에서 지움). SPEC-MODULE-001의 14개에 SPEC-SHELL-001이 `core/router/app_router.dart`와 `features/calls/presentation/trust_notice.dart`를 더해 16개다. 패키지 의존 방향은 `kolbi_core ◄── kolbi_ui ◄── app`이며, 다음 테스트가 import 줄을 글자로 읽어 검사한다.

| 테스트 | 검사 |
|---|---|
| `packages/kolbi_core/test/dependency_rules_test.dart` | `lib/`가 `package:flutter/`, `dart:ui`, `package:flutter_riverpod/`, `package:riverpod/`, `package:shared_preferences/`, `package:kolbi_ui/`, `package:callmate/`를 가져오지 않음 |
| `packages/kolbi_ui/test/dependency_rules_test.dart` | `lib/`가 `package:callmate/`, `package:go_router/`, `package:flutter_riverpod/`, `package:shared_preferences/`, `package:share_plus/`, `package:kolbi_core/src/`를 가져오지 않음 |
| `app/test/architecture_test.dart` | 앱이 패키지 `src/`를 직접 가져오지 않음, 기능 간 import 허용 목록이 비어 있음(SPEC-SHELL-001), 옛 경로는 다시 내보내기만 함, 테스트의 `package:callmate` import가 모두 실제 파일을 가리킴, `core/`는 기능·셸을 가져오지 않음(고정된 다시 내보내기 파일 `core/router/app_router.dart` 제외), `GoRouter(`는 `lib/shell/app_router.dart`에만 있고 `lib/features/`에는 `.go(`·`goNamed(`·`goBranch(`와 경로 글자(`'/calls` 등)가 없음, `speech_to_text`·`permission_handler`는 `features/assistant/speech/platform_speech_recognizer.dart`에서만 가져옴, `Info.plist`·`AndroidManifest.xml`에 마이크·음성 인식 권한 선언이 있음(SPEC-ASSIST-001), `geolocator`는 `features/places/location/platform_location_reader.dart`에서만 가져옴, 위치 권한은 대략 위치만(`NSLocationWhenInUseUsageDescription`, `ACCESS_COARSE_LOCATION`; "항상" 키·정밀 위치 없음)(SPEC-PLACE-001), `flutter_local_notifications`·`timezone`은 `features/routines/alarms/platform_notification_scheduler.dart`, `url_launcher`는 `platform_url_opener.dart`에서만 가져오고 웹·플러그인 없음 처리(`kIsWeb`·`MissingPluginException`)가 있음, 예약은 부정확 모드만(`inexactAllowWhileIdle`), `AndroidManifest.xml`에 `RECEIVE_BOOT_COMPLETED`·재부팅 수신기가 있고 정확한 알람 권한은 없음(SPEC-ROUTINE-001), `flutter_contacts`는 `features/assistant/contacts/platform_contacts.dart`에서만 가져오고 `NSContactsUsageDescription`·`READ_CONTACTS` 선언이 있음(SPEC-SCHED-001). SPEC-INTG-001부터 `device_calendar_plus`·`google_sign_in`은 각 캘린더 어댑터 한 파일에서만, `accessToken`은 Google 어댑터에만, `KOLBI_FAKE_CONNECTIONS`는 `shell/connections.dart`에만, 연결 새 파일에 `RegExp(` 없음(지도 인코딩 밖), 캘린더 권한 선언(`NSCalendars*`·`READ_CALENDAR`·`WRITE_CALENDAR`). SPEC-CHAT-003부터 모든 하단 시트가 루트 Navigator로 열림(`useRootNavigator: true`, `showBottomSheet(` 금지), `follow_up_chips.dart`·`task_result_block.dart`에 글 규칙(`RegExp(`·`startsWith(` 등) 없음 |

SPEC-AUTH-001 추가분: `features/account/`(`data/login_methods.dart`·`device_secret_store.dart`, `presentation/login_screens.dart`·`account_screen.dart`·`phone_screen.dart`), `shell/account_session.dart`(로그인 상태·라우터 문지기·계정별 기기 자료), `shell/phone_check.dart`, `core/auth/login_port.dart`, `core/config/build_mode.dart`(출시·개발 빌드 구분). 토큰 공급자·로그인 호출은 `packages/kolbi_core/lib/src/auth/`에 있다. 상세는 `codemaps/modules.md`.

### 라우트 (`shell/app_router.dart`, SPEC-SHELL-001)

`StatefulShellRoute` 4갈래(탭)와 셸 밖 최상위 경로 `/calls/:id/live`로 이루어진다. SPEC-CHAT-003부터 첫 갈래는 대화 칸이고, 비서가 여는 화면(계획 카드·장소 선택·설정·직접 입력)은 대화 갈래 안에 쌓인다. 옛 `/assistant`와 그 자식 경로는 넘김만 남았다(`/assistant/new` → `/calls/new`, `/assistant/settings` → `/chat/settings`, 나머지 → `/`).

| 경로 | 이름(`RouteNames`) | 갈래(탭) | 화면 |
|---|---|---|---|
| `/` | `chat` | 대화 | `AssistantScreen`(SCR-A01, 대화 칸, 닫기 없음, SPEC-CHAT-003) |
| `/calls/new` | `new-call` | 대화 | 새 통화(직접 입력 양식) |
| `/plan` | `plan` | 대화 | `PlanCardScreen`(계획 카드, `extra`로 `PlanDraft`를 받으며 없으면 `/`로 돌아감) |
| `/places` | `places` | 대화 | `PlaceSearchScreen`(SCR-H02; `extra`가 `PlaceSearchStart`가 아니면 `/`로). 고른 곳의 계획 카드는 그 위 `/plan`에 쌓임 |
| `/chat/settings` | `chat-settings` | 대화 | `SettingsScreen`(대화 위, `/settings`는 내 정보 갈래) |
| `/inbox` | `inbox` | 업무 | `InboxScreen` |
| `/routines/:id` | `routine` | 업무 | `RoutineDetailScreen`(SCR-T07, SPEC-ROUTINE-001). 반복 카드와 알림 누름이 `openRoutine`으로 연다(`openTask`처럼 쌓인 화면을 닫고 업무 탭 위에) |
| `/calls/:id` | `task` | 업무 | `TaskDetailRoute` → 작업 종류의 상세(call이면 통화 상세 + 단계 타임라인) |
| `/history` | `history` | 기록 | `HistoryScreen` |
| `/me` | `me` | 내 정보 | `MeScreen` |
| `/settings` | `settings` | 내 정보 | `SettingsScreen` |
| `/connections` | `connections` | 내 정보 | `ConnectionsScreen`(연결 앱 · 스킬, SPEC-INTG-001) |
| `/account` | `account` | 내 정보 | `AccountScreen`(로그인 방법·확인된 번호·로그아웃·탈퇴, SPEC-AUTH-001) |
| `/account/withdraw` | `withdraw` | 내 정보 | `WithdrawScreen`(지울 것·남는 것, 통화 중이면 끊을지 확인) |
| `/start`, `/welcome`, `/login`, `/consent`, `/phone`, `/name` | (없음, `AuthPaths`) | 셸 밖 | 시작·소개·로그인·동의·번호 확인·이름(SPEC-AUTH-001). `AuthGate.redirect`가 로그인 단계에 맞게 보냄. `static` 서버에서는 쓰지 않음 |
| `/verify-phone` | `phone` | 셸 밖 | `PhoneScreen`(어느 탭에서나 [번호 확인하기]로 엶) |
| `/assistant`, `/assistant/{plan,places,dial,settings,new}` | `assistant` | 셸 밖 | 화면 없음. 옛 주소라 대화 칸(또는 위 경로)으로 넘김. `?mode=text`나 `extra` 문자열은 `chatRequestsOf(router)`로 넘김(SPEC-CHAT-003) |
| `/calls/:id/live` | `live-call` | 셸 밖 | `LiveCallScreen`(SCR-T08, 몰입형 다크; 자막·끊기·승인 카드, 통화가 끝나면 닫힘) |

탭 사이 이동은 `shell/navigation.dart`의 함수로만 한다. 작업 열기(`openTask`)는 쌓인 화면을 모두 닫고 업무 탭을 고른 뒤 상세를 올리므로 뒤로 가면 업무 첫 화면이다. go_router 18에서 셸 밖 경로 위에 탭 경로를 올리면 assert가 나므로(SPEC-SHELL-001 research R1-G), 비서가 여는 화면(계획 카드·설정·직접 입력·장소 선택)은 모두 `/assistant`의 자식 경로다(SPEC-ASSIST-001 REQ-009, R1-G3; 장소 선택은 SPEC-PLACE-001 REQ-009). 비서는 접수 결과의 `missing`에 `phoneNumber`가 있고 차단 번호가 아니면 계획 카드 대신 장소 선택을 연다(`placeSearchStartFor`). SHELL의 `submitFromAssistant`(비서를 닫은 뒤 `/plan`)는 지웠다. 계획 카드의 프로필 링크는 `openSettings`가 지금 경로를 보고 `/assistant/settings`와 `/settings` 가운데 고른다. 비서를 첫 화면으로 열었을 때(웹 주소 직접 입력) 닫기는 `pop` 대신 오늘로 간다(`closeAssistant`, SHELL sync-audit F1). 통화 중 화면은 업무 상세 위에 `push`하고, 통화가 끝나면 `pop`으로 상세에 돌아간다(`closeLiveCall`). SPEC-CHAT-003부터 셸 밖 `/assistant`가 없어 비서가 여는 화면은 대화 갈래 안에 쌓이고, 하단 시트는 모두 루트 Navigator로 열린다(`architecture_test` 구조 시험).

## 클라이언트–서버 계약

### REST (`/v1/*`는 `Authorization: Bearer <API_TOKEN>` 필요, `API_TOKEN` 설정 시. 브라우저는 WebSocket 핸드셰이크에 헤더를 설정할 수 없으므로 `/v1/stream`은 `?token=` 쿼리도 받는다)

SPEC-AUTH-001부터: `AUTH_MODE=static`은 위와 같다(주인은 고정 사용자 `owner`). `AUTH_MODE=accounts`는 `Authorization: Bearer <접근 토큰>`(로그인으로 받은 값)이고 `?token=`을 받지 않는다. 인증 없이 쓰는 경로는 `/v1/auth/config`·`challenge`·`login`·`refresh` 넷이다. 모든 기록은 요청한 사용자의 것만 보이고, 남의 기록은 없는 기록과 같은 404다.

| 메서드 | 경로 | 용도 |
|---|---|---|
| GET | `/health` | 상태 확인 |
| GET | `/v1/config` | 서버 설정 조회. `features`로 기능을 알림(예: `idempotency`, `busy_times`, SPEC-CHAT-003부터 `next_actions`, SPEC-INTENT-001부터 `intent`·`lookup`, SPEC-SRV-002부터 `call_guidance`·`approval_reply`, 비전 경로나 연습 가짜가 있을 때 `attachment_read`, SPEC-INTG-002부터 메일 읽기 모델이 있을 때 `mail_read`) |
| GET | `/v1/tasks` | 작업 목록 |
| POST | `/v1/tasks` | 작업 생성(201). SPEC-SCHED-001부터 선택 `callAt`이면 `scheduled` 업무(1분~30일, 걸지 않은 예약 20개까지). SPEC-INTG-001부터 선택 `busyTimes`(`{start,end}` 30개 이하, 모양이 틀리면 400 `invalid_busy_times`, 응답에는 없음) |
| POST | `/v1/intake` | 한 줄 부탁 → 계획 카드 초안(작업을 만들지 않음, SPEC-INTAKE-001). 응답 키 `draft`·`missing`·`numberIssue`·`phoneSource`·`placeQuery`·`source` — `placeQuery`(장소 이름·분류만, 없으면 `null`)는 SPEC-PLACE-001 0.2.0에서 더함. 옛 서버처럼 키가 없어도 앱은 대체 규칙으로 동작. SPEC-INTENT-001부터 선택 요청 필드 `history`·`pending`·`tasks`와 응답 `intent`·`intentConfidence`·`intentSource`·`clarify`·`lookupQuery`·`candidateIndex`·`reminder`·`cardAction`·`taskId`·`reply`. SPEC-SRV-002부터 `text`는 `attachmentNotes`가 있으면 비어도 되고, 선택 `attachmentNotes`·`attachmentPhones`·`fromAttachment`, `pending.card` `inCall`·`approval`과 `pending.call`, 응답 `approvalReply`, `phoneSource` `attachment`(첨부에서 읽은 번호가 정확히 하나일 때, 글·지난 통화 다음). SPEC-INTG-002부터 선택 `mailConnected`와 `history` 역할 `mail`, 응답 `intent` `mail_lookup`과 `mailQuery`·`mailNotConnected` |
| POST | `/v1/lookup` | 대화 안 알아보기·질문(SPEC-INTENT-001) `{query, kind?}` → `{answer, candidates, sources, notice, nextActions, noSource, searched, limitReached}`(`Cache-Control: no-store`, 저장·로그 없음, 하루 한도를 넘으면 200 `limitReached: true`). `features`에 `lookup`이 있을 때만 쓸 수 있음 |
| POST | `/v1/attachments/read` | 첨부 읽기(SPEC-SRV-002) `{text?, items[{kind: image\|pdf, mime, data}]}` → `{items[{index, kind, summary, phones, dates, amounts}], combined, notice, limitReached}`(`Cache-Control: no-store`, 경로 본문 한도 18MB, 원본 저장 없음). 413 `attachment_too_large`, 415 `attachment_type`, 503 `attachment_read_unavailable`·`attachment_read_failed`, 하루 한도를 넘으면 200 `limitReached: true` |
| POST | `/v1/mail/read` | 메일 읽기(SPEC-INTG-002) `{request, language, now?, messages[1~5]{account, from, subject, received, body}}` → `{answer, items[{kind, title, start, end, allDay, place, amountText, sourceIndex}], notice, limitReached}`(`Cache-Control: no-store`, 경로 본문 한도 96KB, 저장 없음). 400 `invalid_request`, 413 `mail_read_too_large`, 503 `mail_read_unavailable`·`mail_read_failed`, 하루 한도를 넘으면 200 `limitReached: true` |
| POST | `/v1/places/search` | 장소 후보 검색 `{query, near?}` → `{source, places}`(최대 5곳, `Cache-Control: no-store`). 결과는 응답으로만 넘기고 저장·캐시·로그하지 않음(SPEC-PLACE-001, 에픽 D-8) |
| GET | `/v1/tasks/:id` | 작업 조회. SPEC-CHAT-003부터 끝난 업무의 `outcome.nextActions`(선택, 최대 3개)도 담김. SPEC-PROMPT-001부터 `plan.doneWhen`(선택, 0~3개·80자, 규칙 계획은 빈 배열, 옛 업무는 없음). 내부 필드 `promptTags`·`openingLineReplaced`는 내보내지 않음 |
| POST | `/v1/tasks/:id/approve-plan` | 계획 승인 |
| POST | `/v1/tasks/:id/cancel` | 취소(SPEC-SCHED-001부터 `scheduled`도) |
| POST | `/v1/tasks/:id/reschedule` | 예약 시각 바꾸기 `{callAt}`(SPEC-SCHED-001). `scheduled`가 아니면 409 `invalid_state`, 시각이 틀리면 400 `invalid_call_at` |
| POST | `/v1/tasks/:id/approvals/:approvalId` | 통화 중 승인 응답. SPEC-SRV-002부터 선택 `via`(`button`·`spoken`·`ai`), `via: "ai"`와 `comment`를 함께 보내면 400 |
| POST | `/v1/tasks/:id/guidance` | 통화 중 지시 `{text}`(1~300자, SPEC-SRV-002) → 업무 + `guidance{id, text, delivery: sent\|queued\|dropped, at}`. 409 `not_in_call`, 가린 뒤 비면 400, 세션마다 5개를 넘으면 429 `guidance_limit`, 전할 수 없으면 409 `not_deliverable`. Realtime 세션에 항목만 넣고 응답을 만들게 하지 않음 |
| DELETE | `/v1/tasks/:id` | 삭제(204) |
| GET | `/v1/routines` | 반복 목록 `{routines}`(SPEC-ROUTINE-001) |
| POST | `/v1/routines` | 반복 만들기(201). 10개까지(멈춘 것 포함), 11번째는 409 `routine_limit` |
| POST | `/v1/routines/:id` | 반복 고치기(바꿀 필드만, `openUrl: null`은 주소 지우기). CORS 허용 메서드와 `ApiClient`가 `GET`·`POST`·`DELETE`뿐이라 `PATCH` 대신 `POST` |
| POST | `/v1/routines/:id/pause` | 멈추기(이미 멈춤이면 판·이벤트 없음) |
| POST | `/v1/routines/:id/resume` | 다시 켜기 |
| DELETE | `/v1/routines/:id` | 지우기(204) |
| GET | `/v1/auth/config` | (SPEC-AUTH-001, 공개) 인증 방식과 로그인 제공자 |
| POST | `/v1/auth/challenge` | (공개) 로그인 일회 값 |
| POST | `/v1/auth/login` | (공개) 제공자 ID 토큰으로 로그인, 토큰 쌍 |
| POST | `/v1/auth/refresh` | (공개) 토큰 쌍 교체 |
| POST | `/v1/auth/logout` | 로그아웃 |
| GET | `/v1/account` | 계정 보기(로그인 방법, 가린 번호, 다음 단계) |
| POST | `/v1/account/consents` | 약관·개인정보 동의와 만 14세 이상 확인 |
| POST | `/v1/account/phone/start`·`/verify` | 번호 확인(문자 발송기가 있는 서버만) |
| POST | `/v1/account/withdraw` | 탈퇴 |
| POST | `/webhooks/apple`, `/webhooks/kakao/account` | 제공자 알림(그 제공자가 켜졌을 때만) |
| POST | `/kat/status` | KAT 상태 웹훅(KAT 모드 전용) |
| WS | `/kat/media` | KAT 미디어 스트림(KAT 모드 전용) |

오류 응답은 대체로 `{ error, message }` 형식이며 `invalid_request`(400), `blocked_number`(400, 긴급·특수번호), `unauthorized`(401), `invalid_state`(409), `internal`(500), `shutting_down`(503, 종료 진행 중), `lookup_unavailable`·`lookup_failed`(503, SPEC-INTENT-001 알아보기), `not_in_call`·`not_deliverable`(409)·`guidance_limit`(429)(SPEC-SRV-002 통화 중 지시), `attachment_too_large`(413)·`attachment_type`(415)·`attachment_read_unavailable`·`attachment_read_failed`(503)(SPEC-SRV-002 첨부 읽기), `place_search_failed`(502, 장소 제공자 실패·시간 초과, 원인 없음), `place_search_unavailable`(503, 키 없는 실제 통화 서버), `routine_limit`(409, 반복 10개 초과), `routine_not_found`(404), `routine_save_failed`(500, 반복 파일 쓰기 실패), `invalid_call_at`(400, 예약 시각이 틀리거나 1분~30일 밖), `too_many_scheduled`(429, 걸지 않은 예약 20개), `invalid_busy_times`(400, 바쁜 구간 모양이 틀림, SPEC-INTG-001) 등을 쓴다. 반복 오류 문구는 고정이며 제목·주소를 되풀이하지 않는다. 동시 통화·일일 상한 초과 시에는 429(`too_many_active_calls`, `daily_limit`, `callService.ts`)를 반환한다. 예외로 `/kat/status` 서명 검증 실패는 `message` 없이 `{ error: "invalid_signature" }`(401)만 돌려준다.

### WebSocket (`/v1/stream`)

메시지는 세 종류다. 연결 직후 서버가 `{ type: "snapshot", tasks }`를 한 번 보내고(`http/app.ts`, 앱은 `calls_repository.dart`에서 파싱), 이후 `{ type: "task.updated", task }`와 `{ type: "task.deleted", taskId }` 이벤트가 이어진다(`events/eventBus.ts`). SPEC-ROUTINE-001부터 반복 파일을 쓴 뒤 `{ type: "routine.updated", routine }`과 `{ type: "routine.deleted", routineId }`도 같은 채널로 보낸다. 스냅숏은 그대로 작업만 담고, 앱은 다시 이어질 때 반복 목록을 새로 읽는다. 옛 앱은 모르는 이벤트를 버린다(`CallsRepository.parseEvent`의 `_ => null`). `/v1`의 기존 응답과 스냅숏은 바뀌지 않았다(`server/src/http/routines.test.ts` "existing /v1 answers are unchanged by routines").

### 버전 규칙

`CallTask.version`은 변경될 때마다 증가한다. HTTP 응답이 더 새로운 스트림 이벤트보다 늦게 도착할 수 있으므로, 앱(`calls_controller.dart`)은 항상 버전이 더 높은 스냅샷을 유지한다.

## 어디를 고쳐야 하는가

| 변경 내용 | 위치 |
|---|---|
| 상태 추가·전이 규칙 | `server/src/domain/types.ts`, `domain/stateMachine.ts` (+ `packages/kolbi_core/lib/src/models/call_models.dart`, `packages/kolbi_ui/lib/src/widgets/status_chip.dart`) |
| 차단 번호·번호 형식 | `server/src/domain/phone.ts` (강제 위치는 `services/callService.ts`) |
| 통화 계획·프롬프트 | `server/src/brain/` (시나리오 템플릿은 `domain/scenario.ts`) |
| 새 통신사·발신 제공자 | `server/src/providers/`에 `CallProvider` 구현 추가(웹훅이 필요하면 `routes()`로 선언) 후 `container.ts`, `config.ts`에 선택 조건 추가. `http/app.ts`는 고치지 않는다 |
| 외부 응답 검증 | `server/src/providers/kat/schemas.ts`, `providers/realtimeEvents.ts` |
| 종료 절차·예산 | `server/src/shutdown.ts`, `index.ts` |
| 상한·제한 시간 | `server/src/config.ts` 기본값, `CallService` 옵션 |
| API 라우트·요청 검증 | `server/src/http/app.ts`, `http/schemas.ts` (+ `packages/kolbi_core/lib/src/network/api_client.dart`, `packages/kolbi_core/lib/src/data/calls_repository.dart`) |
| 저장 방식 | `server/src/store/taskStore.ts` |
| 장소 검색(제공자·후보 수·반경·시간 제한) | `server/src/places/`(포트 `types.ts`, `placeSearch.ts`, 카카오 어댑터, 연습용 후보), 조립 `container.ts`, 키 `config.ts`(`KAKAO_REST_API_KEY`, `KAKAO_LOCAL_BASE_URL`). 결과를 저장·캐시·로그하지 않는다는 증명 시험은 `server/src/http/places.test.ts` |
| 첫 검색어 규칙 | 서버 `server/src/domain/placeQuery.ts`와 앱 대체 규칙 `packages/kolbi_core/lib/src/places/place_intent.dart`를 함께 고친다. 두 시험(`server/src/domain/placeQuery.test.ts`, `packages/kolbi_core/test/places_test.dart`)이 같은 예시 표(SPEC-PLACE-001 `design.md` D6, 24줄)를 고정한다 |
| 장소 선택·상세·위치 | `app/lib/features/places/`(위치 패키지는 `location/platform_location_reader.dart`만), 위치 권한 문구는 `app/ios/Runner/Info.plist`(`NSLocationWhenInUseUsageDescription`)와 `AndroidManifest.xml`(`ACCESS_COARSE_LOCATION`) |
| 반복 정의(경로·한도·저장·이벤트) | `server/src/routines/`(`types.ts`의 `MAX_ROUTINES`, `routineService.ts`, `routineStore.ts`), 요청 검증 `http/schemas.ts`, 경로 `http/app.ts`, 파일 경로 `config.ts`(`ROUTINES_FILE`), 이벤트 `events/eventBus.ts`. 앱 쪽 해석은 `packages/kolbi_core/lib/src/models/routine_models.dart`·`data/routines_repository.dart` |
| 여는 주소 규칙 | 서버 `server/src/routines/openUrl.ts`와 앱 `packages/kolbi_core/lib/src/routines/open_url.dart`를 함께 고친다. 두 시험(`server/src/routines/openUrl.test.ts`, `packages/kolbi_core/test/routines_test.dart`)이 같은 표(SPEC-ROUTINE-001 `design.md` D7, 29줄)를 고정한다 |
| 다음 알림 시각·알림 계획·잠금 화면 문구·일정 글자 | `packages/kolbi_core/lib/src/routines/`(`next_occurrence.dart`, `alarm_plan.dart`, `reminder_text.dart`). 비서의 알림 부탁 규칙은 `reminder_intent.dart`(예시 16줄) |
| 로컬 알림·주소 열기(패키지·권한·플랫폼 설정) | `app/lib/features/routines/alarms/`(포트와 어댑터 둘), 맞추기·누름 처리 `app/lib/shell/routine_feed.dart`, Android `AndroidManifest.xml`(수신기·`RECEIVE_BOOT_COMPLETED`)·`build.gradle.kts`(디슈가링), iOS `AppDelegate.swift`(알림 센터 위임) |
| 번호 표시 | `packages/kolbi_core/lib/src/format/formatters.dart`의 `formatPhone`. SPEC-PLACE-001부터 서버가 `+15880000`처럼 판정한 15xx·16xx·18xx 대표번호를 `1588-0000`으로 보인다(계획 카드, 업무 상세·결과·통화 중 화면, 오늘·기록 목록, 최근 장소 칩, 공유 문구 등 `formatPhone`을 쓰는 모든 곳) |
| 화면·UI | `app/lib/features/calls/presentation/`(계획·상세·통화 중·대화 카드), `app/lib/features/{assistant,inbox,history,me}/` (공용 토큰·테마·위젯은 `packages/kolbi_ui/lib/src/`) |
| 탭·경로·탭 사이 이동 | `app/lib/shell/`(`app_router.dart`, `routes.dart`, `navigation.dart`, `tab_scaffold.dart`) |
| 새 작업 종류 | `packages/kolbi_core/lib/src/kinds/`(서술자)와 `packages/kolbi_ui/lib/src/kinds/task_kind_presenter.dart`(표시자)를 구현해 `app/lib/shell/kind_registration.dart`에 등록 |
| 업무 묶음·배지·기록 날짜·단계 계산 | `packages/kolbi_core/lib/src/tasks/task_groups.dart`, `task_steps.dart` |
| 서버 주소·토큰 설정 | `app/lib/core/config/app_settings.dart` |
| 자동 진행 판단(정해진 부탁·장소 자동 고르기·지역 낱말) | `packages/kolbi_core/lib/src/autopilot/autopilot.dart`. 시험 `packages/kolbi_core/test/autopilot_test.dart`가 예시 표(`autoDialReady` 15줄, `autoPickFor` 28줄, SPEC-AUTOPILOT-001 `plan.md` §A.2·§A.3)를 고정한다. 화면은 SPEC-CHAT-001부터 대화 카드(`app/lib/features/calls/presentation/chat/countdown_card.dart`, `app/lib/features/places/chat/place_candidates_card.dart`), 앱 시험 `app/test/chat_countdown_test.dart`·`autopilot_test.dart` |
| 대화(기록·대기 카드·명령표·출입구) | 항목과 명령 규칙표 `packages/kolbi_core/lib/src/chat/`(예시 표 `packages/kolbi_core/test/chat_commands_test.dart`), 저장소 공급자 `app/lib/core/chat/conversation_store.dart`, 제어기·배치 `app/lib/features/assistant/conversation.dart`·`chat_thread.dart`, 카드 등록부 `app/lib/shell/chat_cards.dart`, 작업 만들기 출입구 `app/lib/features/calls/presentation/chat/chat_call_start.dart`(대화에서 `.create(`를 부르는 유일한 곳), 카드 틀 `packages/kolbi_ui/lib/src/widgets/chat_card.dart`·`chat_bubble.dart` (SPEC-CHAT-001) |
| 대화 기록 저장·보존·지우기 | 저장 규칙 `packages/kolbi_core/lib/src/chat/chat_retention.dart`, 넓힌 포트와 레코드 읽기·쓰기 `packages/kolbi_core/lib/src/chat/conversation_store.dart`(시험 `packages/kolbi_core/test/chat_store_test.dart`, 포트 공통 시험 `packages/kolbi_core/test/support/conversation_store_contract.dart`), 기기 어댑터 `app/lib/core/chat/device_conversation_store.dart`, 바뀜 신호·이력 연산 `app/lib/core/chat/conversation_store.dart`, 확인 창 `app/lib/core/chat/chat_delete_dialog.dart`, 설정 칸 `app/lib/features/settings/settings_screen.dart`, 앱 시험 `app/test/chat_storage_test.dart` (SPEC-CHAT-004) |
| 대화 안 승인·통화 글·끊기 | 승인 규칙 `packages/kolbi_core/lib/src/chat/chat_approval.dart`(시험 `packages/kolbi_core/test/chat_approval_rules_test.dart`: 승인 말 표 40줄; 금액 읽기 26줄은 SPEC-SRV-001에서 지움), 표시 가림 `chat_retention.dart`의 `maskCardNumbersForDisplay`, 대기열·초점 `app/lib/shell/chat_approvals.dart`, 손잡이 `app/lib/shell/chat_cards.dart`, 카드 `app/lib/features/calls/presentation/chat/chat_approval_card.dart`·`chat_call_transcript.dart`·`task_status_card.dart`, 띠 `approval_listener.dart`, 업무 탭 `app/lib/features/inbox/inbox_screen.dart`, 앱 시험 `app/test/chat_approval_test.dart`·`chat_call_test.dart` (SPEC-CHAT-002) |
| AI 모델 경로·평가·서버 새 필드 | 모델 계층 `server/src/brain/models/`(경로 `routes.ts`, 라우터 `router.ts`, 제공자 셋), 조립 `container.ts`, 키·경로 이름 `config.ts`, 평가 세트 `server/eval/`와 `npm run eval`. 같은 키 `domain/idempotency.ts`, 승인 세부 `domain/approvalDetails.ts`, 개체 구간 `domain/entities.ts`, 실패 코드 `domain/types.ts` `FailureCode`(앱 이유 줄 `packages/kolbi_core/lib/src/chat/chat_layout.dart` `failureReasonText`와 함께 고침). 앱 쪽 갈래 `app/lib/features/assistant/assistant_screen.dart`, 한 번 다시 보내기 `chat_call_start.dart` `createWithOneResend`, 앱 시험 `app/test/srv_features_test.dart` (SPEC-SRV-001) |
| 대화 화면 모양·업무 카드·칩·첨부 | 표시 모델 `packages/kolbi_core/lib/src/chat/chat_layout.dart`, 칩 구간 `chat_entities.dart`, 첨부 규칙 `chat_attachments.dart`(시험 `packages/kolbi_core/test/chat_layout_test.dart`·`chat_entities_test.dart`·`chat_attachments_test.dart`), 부품 `packages/kolbi_ui/lib/src/widgets/chat_chrome.dart`·`chat_text.dart`·`chat_attachments.dart`(시험 `packages/kolbi_ui/test/chat_chrome_test.dart`), 화면 `app/lib/features/assistant/chat_thread.dart`·`assistant_screen.dart`·`chat_menus.dart`·`attachments/attachment_picker.dart`, 파일 저장소 `app/lib/core/chat/attachment_files.dart`, 손잡이와 칩 구간 원천 `app/lib/shell/chat_cards.dart`, 업무 카드 `app/lib/features/calls/presentation/chat/task_status_card.dart`, 앱 시험 `app/test/chat_design_test.dart`·`chat_task_card_test.dart`·`chat_attachment_test.dart` (SPEC-CHAT-005) |
| 대화 첫 칸·탭·띠·결과와 후속(SPEC-CHAT-003) | 셸 `app/lib/shell/`(`tab_scaffold.dart` 알약, `chat_tab.dart`, `chat_pinned_bar.dart`, `route_cover.dart`, `navigation.dart` `isChatOnTop`·`openAssistant`), 띠 수·칩 고르기 `packages/kolbi_core/lib/src/chat/pinned_status.dart`·`follow_up_chips.dart`(시험 `pinned_status_test`·`follow_up_chips_test`·`chat_rules_frozen_test`·`chat_routine_entry_test`), 결과 블록 `app/lib/features/calls/presentation/chat/task_result_block.dart`, 알림 양식·카드 `app/lib/features/routines/routine_form_fields.dart`·`chat_routine_cards.dart`, 공유 글 가림 `packages/kolbi_core/lib/src/follow_up.dart`, 서버 `server/src/domain/nextActions.ts`·`brain/prompts.ts`(요약 지시문)·`brain/aiBrain.ts`, 평가 `server/eval/`(summarize `s13`). 앱 시험 `chat_first_screen_test`·`chat_pinned_test`·`chat_follow_up_test`·`chat_routine_test` |
| 부탁의 목적 판단과 대화 안 알아보기(SPEC-INTENT-001) | 서버 `server/src/domain/intent.ts`·`domain/lookup.ts`·`brain/models/search.ts`·`brain/models/lookupService.ts`·`services/practiceLookup.ts`(시험 `http/intent.test.ts`·`http/lookup.test.ts`·`brain/models/lookupService.test.ts`·`search.test.ts`, 평가 `server/eval/fixtures/intent.jsonl`·`lookup.jsonl`), 핵심 `packages/kolbi_core/lib/src/chat/chat_context.dart`·`models/lookup_models.dart`·`models/intake_models.dart`(시험 `intent_core_test.dart`, 남은 기기 명령 `chat_rules_frozen_test.dart`), 앱 `app/lib/features/assistant/intent_router.dart`·`clarify_chips.dart`·`lookup_answer_block.dart`(시험 `intent_routing_test`·`intent_flow_test`·`intent_card_actions_test`·`intent_review_test`·`lookup_answer_block_test`·`lookup_flow_test`) |
| 통화 중 지시·승인 중 문장·첨부 읽기(SPEC-SRV-002) | 서버 `server/src/domain/guidance.ts`·`domain/attachments.ts`·`domain/intent.ts`(허용 표)·`services/callService.ts` `addGuidance`·`providers/realtimeBridge.ts`(지시 전달·큐)·`brain/models/vision.ts`·`visionService.ts`·`reasoning.ts`·`services/practiceVision.ts`(시험 `http/guidance.test.ts`·`http/inCallIntent.test.ts`·`http/attachments.test.ts`·`domain/attachments.test.ts`·`brain/models/vision.test.ts`·`reasoning.test.ts`, 평가 `server/eval/fixtures/intent.jsonl`·`vision.jsonl`, 합성 그림·PDF `server/eval/media/`), 핵심 `packages/kolbi_core/lib/src/chat/chat_approval_reply.dart`(`approvalReplyActionFor`)·`chat_approval.dart`(`deviceApprovalCommandFor`)·`chat_context.dart`(`pendingFor`·`attachmentFlowFor`)·`attachment_readable.dart`·`models/attachment_read_models.dart`(시험 `chat_approval_reply_test.dart`·`pending_for_test.dart`·`attachment_readable_test.dart`), 앱 `app/lib/features/assistant/assistant_screen.dart`·`intent_router.dart`·`in_call_chips.dart`·`attachments/`(시험 `app/test/approval_reply_test.dart`·`in_call_guidance_test.dart`·`attachment_read_test.dart`) |
| 메일 찾기·Outlook(SPEC-INTG-002) | 서버 `server/src/domain/mailRead.ts`·`domain/intent.ts`(`mail_lookup`·`mailConnected`·역할 `mail`)·`brain/models/mailReadService.ts`·`brain/promptSafety.ts`·`server/prompts/mail-read.md`(시험 `http/mailRead.test.ts`·`domain/mailRead.test.ts`·`domain/intentMail.test.ts`, 평가 `server/eval/fixtures/mail_read.jsonl`·`intent.jsonl`), 핵심 `packages/kolbi_core/lib/src/models/mail_models.dart`·`mail/html_text.dart`·`connections/calendar_draft.dart`(시험 `mail_core_test.dart`·`outlook_core_test.dart`), 앱 `app/lib/shell/mail_lookup.dart`·`features/connections/mail/`·`microsoft_auth.dart`·`calendar/outlook_calendar_adapter.dart`·`features/assistant/mail/mail_lookup_card.dart`(시험 `mail_lookup_flow_test.dart`·`gmail_mail_adapter_test.dart`·`graph_mail_adapter_test.dart`·`outlook_calendar_adapter_test.dart`) |
| AI 지시문 튜닝·고정 안전 규칙(SPEC-PROMPT-001) | 튜닝 파일 `server/prompts/*.md`, 읽기·검증 `server/src/brain/promptFiles.ts`, 고정 블록 `brain/promptSafety.ts`, 조립 `brain/prompts.ts`, AI 밝힘 `domain/aiDisclosure.ts`, 도구 정의 `domain/realtimeTools.ts`, 기동 `index.ts` `startPromptSet`·`container.ts`, 업무 기록 `services/callService.ts`(`promptTags`·`openingLineReplaced`), 평가 `brain/models/callSim.ts`·`eval.ts`·`evalCli.ts`·`server/eval/fixtures/{plan,call}.jsonl`, 판 고정 시험 `brain/promptPins.test.ts`, 튜닝 안내 README 「지시문 튜닝」 |
| 받아쓰기(음성 인식 패키지·권한) | `app/lib/features/assistant/speech/`(포트 `speech_recognizer.dart`, 어댑터 `platform_speech_recognizer.dart`), 권한 문구는 `app/ios/Runner/Info.plist`(`NSMicrophoneUsageDescription`, `NSSpeechRecognitionUsageDescription`)와 `app/android/app/src/main/AndroidManifest.xml`(`RECORD_AUDIO`, `RecognitionService` 조회) |
| 연결 서비스(상태·화면·캘린더·지도·바쁜 구간) | 상태 표·바쁜 구간·지도 링크·일정 초안 `packages/kolbi_core/lib/src/connections/`(시험 `connection_state_test`·`busy_times_test`·`map_links_test`·`calendar_draft_test`), 셸 다리 `app/lib/shell/connections.dart`·`connections_list.dart`, 화면과 어댑터 `app/lib/features/connections/`, 서버 `server/src/domain/busyTimes.ts`·`services/callService.ts`·`brain/prompts.ts`, 권한 선언 `Info.plist`·`AndroidManifest.xml` |
| Orb·몰입형 다크 | `packages/kolbi_ui/lib/src/widgets/orb.dart`(`KolbiOrb`), `src/theme/immersive_theme.dart`(`KolbiTheme.immersive()`) |

## 목표 방향 (미구현, 소유자 진술 기준)

허브 연동, SDK·애드온, A2A·MCP·자체 OAuth 서버·Ory Hydra는 구현되지 않았다. SPEC-AUTH-001이 넣은 것은 콜비 앱 사용자의 계정·로그인(카카오·Apple·Google ID 토큰 확인에 `jose`를 씀)이고, 서버가 주는 토큰은 JWT가 아닌 무작위 토큰이다. 아래는 기존 코드와 제안 문서에서 확인되는 접점일 뿐이며, 각 프로토콜이 어느 모듈에 대응하는지는 정해지지 않았다.

| 접점 | 근거 |
|---|---|
| 새 연결 경로 | `server/src/providers/types.ts`의 `CallProvider` 인터페이스(현재 `name`은 `"simulated" \| "kat"`)와 `container.ts`의 제공자 선택. 새 경로를 제공자로 추가할 수 있는 구조지만, 허브 채널을 제공자로 둘지는 미정이다 |
| 외부 공개 API | `server/src/http/app.ts`에 라우트가 모여 있다. `docs/04`는 기존 Fastify 서버 안에 `/platform/v1` 라우트·서비스를 추가하는 모듈러 모놀리스를 제안하며, 기존 `/v1/tasks`는 유지하고 공유 `CallService`를 권한 검사 계층 아래에서 호출하는 방식이다(구현되지 않은 제안) |

---

Generated by /moai project on 2026-11-20; based on repository state at commit c95953f. Updated by /moai sync on 2026-11-21 for SPEC-STORE/LIFECYCLE/POLICY/OUTCOME/ARCH-001 (state at facb660). Updated by /moai sync on 2026-11-27 for SPEC-UX-001 (state at c2e732d). Updated by /moai sync on 2026-11-27 for SPEC-MODULE-001 (state at 6cdf8af). Updated by /moai sync on 2026-11-27 for SPEC-APPROVAL/INTAKE/FOLLOWUP-001 (state at 8ad8239). Updated by /moai sync on 2026-11-27 for SPEC-DESIGN-001 (state at 5ee6eef). Updated by /moai sync on 2026-11-27 for SPEC-SHELL-001 (state at b67d452). Updated by /moai sync on 2026-11-28 for SPEC-ASSIST-001 (state at 477dac5). Updated by /moai sync on 2026-11-28 for SPEC-PLACE-001 (state at 2d84a91). Updated by /moai sync on 2026-11-29 for SPEC-ROUTINE-001 (state at 36d8f33). Updated by /moai sync on 2026-11-29 for SPEC-AUTOPILOT-001 (call start mode, /assistant/dial, kolbi_core autopilot; state at 6aa880d). Updated by /moai sync on 2026-11-29 for SPEC-CHAT-001 (chat entries, command table, conversation store port, chat cards, SCR-A02 removed; state at 6edb151). Updated by /moai sync on 2026-11-30 for SPEC-CHAT-004 (chat history on device, retention, delete; state at 1d0e01f). Updated by /moai sync on 2026-11-30 for SPEC-CHAT-002 (in-chat approvals, call text and hang-up, banner and tasks tab routing, display masking; state at 8026b9e). Updated by /moai sync on 2026-12-01 for SPEC-CHAT-005 (chat screen redesign, task card, entity chips, attachments and connections sheet; state at c56319d). Updated by /moai sync on 2026-12-02 for SPEC-SRV-001 (model layer, idempotent create, intake fields, approval details, entity spans, failure codes, eval set; state at 3d60b6c). Updated by /moai sync on 2026-12-02 for SPEC-SCHED-001 (scheduled calls on the server, reschedule route, contacts adapter, call notices; state at d069bc2). Updated by /moai sync on 2026-12-03 for SPEC-INTG-001 (connections screen, calendar ports and adapters, busy times on task creation, map links, review mode; state at 70cee21). Updated by /moai sync on 2026-12-03 for SPEC-CHAT-003 (chat as the first tab, pinned status, result block and follow-up chips, nextActions; state at 0be63fb). Updated by /moai sync on 2026-12-04 for SPEC-INTENT-001 (server intent and POST /v1/lookup, lookup models, intent router, clarify lines, answer block; state at 2b59266). Updated by /moai sync on 2026-12-05 for SPEC-SRV-002 (POST /v1/tasks/:id/guidance, POST /v1/attachments/read, intake in-call/approval/attachment fields, approval via, features call_guidance/approval_reply/attachment_read, vision and reasoning modules; state at f1347c3). Updated by /moai sync on 2026-12-05 for SPEC-PROMPT-001 (server/prompts, brain/promptFiles.ts, promptSafety.ts, domain/aiDisclosure.ts, realtimeTools.ts, brain/models/callSim.ts, plan.doneWhen; state at 0da8322). Updated by /moai sync on 2026-12-16 for SPEC-INTG-002 (POST /v1/mail/read, mail_lookup intent, mail and Outlook adapters, msal_auth; state at f8b5894). Updated by /moai sync on 2026-12-26 for SPEC-AUTH-001 (auth/, store/sqlite/, accountsAuth.ts, withdrawalWiring.ts, userQuota, auth and notice routes, AUTH_MODE contract; state at 1d29e70).
