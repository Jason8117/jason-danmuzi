# 콜비 — 의존성

## 외부 패키지

버전과 용도 표는 `tech.md` 「기술 스택」에 있다(`server/package.json`, `app/pubspec.yaml`과 대조해 일치함을 확인했다). 여기서는 각 패키지를 실제로 가져다 쓰는 파일만 덧붙인다.

### 서버

| 패키지 | 사용 파일 |
|---|---|
| `fastify` ^5.12.8 | `http/app.ts` |
| `@fastify/cors` ^11.4.3 | `http/app.ts` (`CORS_ORIGINS`가 있을 때만 등록) |
| `@fastify/formbody` ^9.0.2 | `http/app.ts` |
| `@fastify/websocket` ^11.3.7 | `http/app.ts` (`/v1/stream`, `/kat/media`, `maxPayload` 1MiB) |
| `ws` ^8.23.0 | `providers/realtimeBridge.ts`(OpenAI Realtime 클라이언트), `providers/kat/katProvider.ts`(타입) |
| `zod` ^4.6.7 | `config.ts`, `http/schemas.ts`, `http/app.ts`(`ZodError`), `brain/openaiBrain.ts`, `places/kakaoLocalPlaceSearch.ts`(카카오 응답 스키마, SPEC-PLACE-001), `routines/routineStore.ts`(저장 파일 항목 스키마, SPEC-ROUTINE-001) |
| `jose` 6.3.1 | (SPEC-AUTH-001) `auth/identity/{idToken,jwks,providers,apple,notices}.ts`만(제공자 ID 토큰·JWKS·Apple 클라이언트 비밀 서명·제공자 알림 확인; MIT) |
| Node 내장 | `node:crypto`(UUID, HMAC, `timingSafeEqual`; `routines/routineService.ts`의 `randomUUID`), `node:fs/promises`(`routines/routineStore.ts` 포함), `node:path`(`config.ts`의 반복 파일 경로 계산, SPEC-ROUTINE-001), `node:events`, `node:stream`, `node:timers/promises` |

SPEC-AUTH-001: `AUTH_MODE=accounts`의 저장소는 Node 내장 `node:sqlite`(`store/sqlite/database.ts`·`phoneStore.ts`, 판 검사 `nodeVersion.ts`)다. 문자 업체(솔라피)·카카오 연결 끊기·Apple 폐기는 SDK 없이 `limitedFetch.ts`의 `fetch`로 부른다. `package.json`의 `engines.node`는 `>=22`이고, 실제 판 하한은 `nodeVersion.ts`가 기동 때 본다.

OpenAI, KAT Cloud, 카카오 로컬은 SDK 없이 전역 `fetch`와 `ws`로 호출한다(`openaiBrain.ts`, `katProvider.ts`, `places/kakaoLocalPlaceSearch.ts` — 카카오 어댑터는 `fetch`를 주입받아 시험에서 가짜를 쓴다). 새 서버 패키지 의존은 없다(SPEC-PLACE-001, SPEC-ROUTINE-001). SPEC-SRV-001의 글 모델 셋(OpenAI `chat/completions`, Anthropic `/v1/messages`, Gemini `generateContent`)도 SDK 없이 전역 `fetch`로 부른다(`brain/models/openaiText.ts`의 `postForJson`을 `anthropicText.ts`·`geminiText.ts`가 같이 씀). 평가 실행기 `brain/models/evalCli.ts`는 이미 있던 dev 의존 `tsx`로 돌고(`npm run eval`), 새 패키지는 없다.

### 앱

| 패키지 | 사용 파일 |
|---|---|
| `flutter_riverpod` ^3.5.0 | `main.dart`, `app.dart`, `core/config`, `core/router`, `features/**` |
| `go_router` ^18.1.4 | `shell/app_router.dart`(유일한 `GoRouter`), `shell/navigation.dart`·`shell/tab_scaffold.dart`(탭 사이 이동), 화면의 `pushNamed`·`pop` |
| `http` ^1.6.0 | `packages/kolbi_core/lib/src/network/api_client.dart` (앱 `core/network/api_client.dart`는 다시 내보내기) |
| `web_socket_channel` ^3.0.3 | `packages/kolbi_core/lib/src/network/live_channel.dart` (앱 `core/network/live_channel.dart`는 다시 내보내기) |
| `share_plus` ^13.3.1 | `features/calls/presentation/widgets/follow_up_actions.dart`(요약 공유, `.ics` 캘린더 파일 공유; SPEC-FOLLOWUP-001 OD-1) |
| `shared_preferences` ^2.5.6 | `main.dart`, `core/config/app_settings.dart`, `features/assistant/assistant_screen.dart`(Android 음성 인식 서비스 안내 본 여부 `androidSpeechServiceNoticeAcknowledged`, `sharedPreferencesProvider`로), `features/routines/routines_controller.dart`(알림 권한 물었음 `routines.notificationAsked`, `sharedPreferencesProvider`로, SPEC-ROUTINE-001), `core/chat/device_conversation_store.dart`(대화 기록 `chatHistory.<localProfileId>`와 `localProfileId`, `sharedPreferencesProvider`로, SPEC-CHAT-004) |
| `speech_to_text` ^7.5.0 | `features/assistant/speech/platform_speech_recognizer.dart`만(기기 음성 인식, SPEC-ASSIST-001; BSD 3-Clause) |
| `permission_handler` ^13.0.2 | `features/assistant/speech/platform_speech_recognizer.dart`(마이크·음성 인식 권한, 앱 설정 열기; MIT), SPEC-SCHED-001부터 `features/assistant/contacts/platform_contacts.dart`(연락처 권한) |
| `device_calendar_plus` 0.12.0 | `features/connections/calendar/device_calendar_adapter.dart`만(기기 캘린더 권한·읽기·넣기; SPEC-INTG-001 OD-5, 구조 시험이 지킴). 시험은 가짜 포트 |
| `google_sign_in` 7.2.0 | `features/connections/calendar/google_calendar_adapter.dart`의 `PlatformGoogleAuth`와 SPEC-AUTH-001의 로그인용 `PlatformGoogleSignIn`(메일·캘린더 권한 없이 ID 토큰만)만(Google 로그인·캘린더 권한, 토큰은 기기에만; SPEC-INTG-001 OD-2, 구조 시험이 지킴). 웹은 쓰지 않음 |
| `msal_auth` 3.5.3 | `features/connections/microsoft_auth.dart`의 `PlatformMicrosoftAuth`만(Microsoft 로그인, 토큰은 기기에만; SPEC-INTG-002 OD-5, 구조 시험이 지킴). 웹은 쓰지 않음 |
| `flutter_contacts` 2.6.0 | `features/assistant/contacts/platform_contacts.dart`만(기기 연락처 읽기; SPEC-SCHED-001 OD-7, 구조 시험이 지킴). 웹 없음. `kolbi_core`·`kolbi_ui`·위젯 시험에는 없다(시험은 가짜 `ContactsPort`) |
| `geolocator` ^14.1.2 | `features/places/location/platform_location_reader.dart`만(대략 위치 한 번, 위치 권한, 앱 설정 열기; MIT, SPEC-PLACE-001). 장소 기능은 `permission_handler`를 쓰지 않는다. `kolbi_core`·`kolbi_ui`는 위치 패키지를 모른다 |
| `flutter_local_notifications` 22.3.3 | `features/routines/alarms/platform_notification_scheduler.dart`만(기기 로컬 알림 예약·누름·권한 확인; BSD 계열, SPEC-ROUTINE-001) |
| `timezone` 0.11.2 | 같은 파일만(`Asia/Seoul` `TZDateTime`; BSD 계열). `kolbi_core`는 쓰지 않는다 |
| `url_launcher` 6.3.3 | `features/routines/alarms/platform_url_opener.dart`만(알림을 눌렀을 때 주소 열기; BSD 계열). 세 패키지 모두 `kolbi_core`·`kolbi_ui`·위젯 시험에는 없다 |
| `image_picker` 1.2.4 | `features/assistant/attachments/attachment_picker.dart`만(사진·동영상 고르기, 카메라는 사진만; BSD 계열, SPEC-CHAT-005) |
| `file_picker` 13.4.1 | 같은 파일만(파일 고르기, 시스템 고르기 창이라 Android 저장소 권한 없음; MIT, SPEC-CHAT-005) |
| `path_provider` 2.1.6 | `core/chat/attachment_files.dart`만(앱 캐시 폴더 `chat_attachments/`; BSD 계열, SPEC-CHAT-005에서 간접 → 직접). 세 패키지 모두 `kolbi_core`·`kolbi_ui`에는 없다 |
| `flutter_secure_storage` 11.2.0 | (SPEC-AUTH-001) `features/account/data/device_secret_store.dart`만(로그인 토큰을 Keychain·Keystore에; BSD-3) |
| `kakao_flutter_sdk_user` 2.1.0 | (SPEC-AUTH-001) `features/account/data/login_methods.dart`의 `KakaoSignIn`만(ID 토큰을 받은 뒤 SDK가 `shared_preferences`에 둔 카카오 토큰을 바로 지움; Apache-2.0) |
| `sign_in_with_apple` 8.2.0 | (SPEC-AUTH-001) 같은 파일의 `AppleSignIn`만(iPhone만; MIT) |
| `intl` ^0.20.3 | `main.dart`(`initializeDateFormatting('ko')`), 형식 처리, `features/routines/routine_detail_screen.dart`(다음 알림 날짜) |
| `material_ui` ^1.1.0 | 위젯 전반(`package:material_ui/material_ui.dart`), `packages/kolbi_ui` |

SPEC-AUTH-001의 세 패키지가 딸려 온 패키지 23개를 더했고, 기존 패키지 중 `xml`만 7.1.0 → 7.0.1로 내려갔다(카카오 SDK → `flutter_svg` → `vector_graphics_compiler`의 요구). Android `compileSdk`는 37이다.

### 공용 패키지 (SPEC-MODULE-001, 루트 `pubspec.yaml` 워크스페이스)

| 패키지 | 의존(`pubspec.yaml`) |
|---|---|
| `kolbi_core` | `characters` ^1.4.1, `http` ^1.6.0, `intl` ^0.20.3, `meta` ^1.19.0, `web_socket_channel` ^3.0.3; dev `test` ^1.29.0 |
| `kolbi_ui` | `flutter`, `kolbi_core` ^0.1.0, `material_ui` ^1.1.0; dev `flutter_test` |
| `app` | 위 표 + `kolbi_core` ^0.1.0, `kolbi_ui` ^0.1.0 |
| 루트(`kolbi_workspace`) | dev `test` ^1.29.0 (`test/workspace_test.dart`) |

## 내부 의존 그래프

### 서버 (import 문 기준, 타입 전용 import 포함)

```mermaid
flowchart TD
  index[index.ts] --> config[config.ts]
  index --> container[container.ts]
  index --> http[http/app.ts]
  index --> store[store/taskStore.ts]
  index --> logger[logger.ts]
  index --> rstore[routines/routineStore.ts]
  container --> rservice[routines/routineService.ts]
  container --> rstore
  rservice --> events
  rservice --> rtypes[routines/types.ts]
  http --> rservice
  http --> rtypes
  schemas --> ropen[routines/openUrl.ts]
  events --> rtypes
  rstore --> rtypes
  container --> brain[brain/*]
  container --> providers[providers/*]
  container --> service[services/callService.ts]
  container --> events[events/eventBus.ts]
  container --> store
  http --> service
  http --> events
  http --> ptypes[providers/types.ts]
  http --> sm[domain/stateMachine.ts]
  index --> shutdown[shutdown.ts]
  container --> kat[providers/kat/katProvider.ts]
  container --> places[places/placeSearch.ts + 카카오·연습용 제공자]
  http --> places
  places --> phone
  service --> pq[domain/placeQuery.ts]
  service --> phone[domain/phone.ts]
  service --> prompts
  http --> schemas[http/schemas.ts]
  service --> brain
  service --> providers
  service --> store
  service --> events
  service --> sm
  service --> types[domain/types.ts]
  providers --> scenario[domain/scenario.ts]
  brain --> scenario
  brain --> prompts[brain/prompts.ts]
  kat --> phone
  kat --> katschemas[providers/kat/schemas.ts]
  config --> mroutes[brain/models/routes.ts]
  container --> mrouter[brain/models/router.ts]
  container --> mroutes
  container --> aibrain[brain/aiBrain.ts]
  aibrain --> mrouter
  aibrain --> heur[brain/heuristicBrain.ts]
  aibrain --> entities[domain/entities.ts]
  aibrain --> seoul[domain/seoulTime.ts]
  mroutes --> mtext[brain/models/openaiText · anthropicText · geminiText]
  evalcli[brain/models/evalCli.ts] --> evalts[brain/models/eval.ts]
  evalts --> aibrain
  evalts --> mroutes
  http --> idem[domain/idempotency.ts]
  service --> idem
  service --> appr[domain/approvalDetails.ts]
  service --> entities
  service --> seoul
  service --> heur
  prompts --> seoul
  sched[services/scheduler.ts] --> dsched[domain/schedule.ts]
  index --> sched
  shutdown --> sched
  service --> dsched
  dsched --> seoul
  service --> intake[domain/intake.ts]
  service --> busy[domain/busyTimes.ts]
  prompts --> busy
  busy --> dsched
  aibrain --> nexta[domain/nextActions.ts]
  nexta --> rsched[routines/schedule.ts]
  nexta --> intake
  http --> rsched
  brain --> types
  store --> types
  events --> types
```

계층을 벗어나는 지점:

SPEC-POLICY-001과 SPEC-ARCH-001로 해소된 이전 예외(참고용): 번호 정책은 이제 `CallService`가 강제하고 `http/app.ts`는 `domain/phone.ts`를 import하지 않는다. `http/app.ts`는 `KatCallProvider`를 모르며 제공자가 선언한 `ProviderRoutes`만 등록한다. `providers/`는 `brain/`을 import하지 않는다(시나리오는 `domain/scenario.ts`, 에이전트 지시문은 `CallService`가 `buildAgentInstructions`로 만들어 `CallSession`에 담아 전달). 세 규칙은 `architecture.test.ts`가 검사한다.

남은 예외:
- `CallService`는 `CallBrain`·`CallProvider`·`TaskStore`는 인터페이스로 받지만, `EventBus`는 구체 클래스를 타입으로 받는다.
- SPEC-SRV-001: `config.ts`가 `brain/models/routes.ts`·`types.ts`를 가져와 `AI_ROUTE_*`를 읽는다(설정이 모델 계층의 경로 꼴을 앎). `CallService`는 규칙 해석 경로를 위해 `HeuristicBrain`을 직접 하나 만든다(`INTAKE_RULES`, `callService.ts:93`).
- SPEC-INTENT-001: `domain/lookup.ts`가 `brain/models/search.ts`의 `Citation` 타입만 가져온다(타입 import, 실행 의존 없음). `LookupService`는 계획과 달리 `services/`가 아니라 `brain/models/lookupService.ts`에 있다(`brain/models/eval.ts`가 같은 경로로 채점해야 하는데 `architecture.test.ts`가 `brain/models/`의 `services` import를 막음). 연습 가짜 단계만 `services/practiceLookup.ts`이고 `brain/models`의 타입을 가져온다. `container.ts`가 `AI_ROUTE_LOOKUP`의 검색·정리 모델 또는 `practiceLookupSteps()`로 `LookupService`를 조립해 `AppDeps.lookup`으로 넘긴다.
- SPEC-SRV-002: 통화 지시 틀 `GUIDANCE_FRAME`은 `brain/prompts.ts`가 아니라 `domain/guidance.ts`에 있다(`providers/realtimeBridge.ts`가 `brain/`을 import하지 못한다는 구조 시험 때문, `prompts.ts`는 다시 내보내기만). `VisionService`는 `ModelRouter` 밖의 `brain/models/visionService.ts`이고 `domain/attachments.ts`·`domain/intake.ts`(`maskPhoneNumbers`)·`domain/seoulTime.ts`를 가져온다. `brain/models/vision.ts`는 `openaiText.ts`의 `postForJson`과 `anthropicText.ts`의 `ANTHROPIC_VERSION`을 재사용한다. 추론 노력 판단 `brain/models/reasoning.ts`는 `openaiText.ts`·`vision.ts`·`search.ts`·`routes.ts`·`config.ts`·`eval.ts`가 가져온다. 연습 가짜 `services/practiceVision.ts`는 `brain/models/vision.ts`·`types.ts`의 타입만 가져온다. `container.ts`가 `AI_ROUTE_VISION`의 비전 모델 또는 `practiceVisionModels()`로 `VisionService`를 조립해 `AppDeps.vision`으로 넘긴다. `router.ts`·`MODEL_TASKS`는 바뀌지 않았다.
- SPEC-PROMPT-001: Realtime 도구 정의 `TOOLS`와 승인 도구 결과는 `brain/`이 아니라 `domain/realtimeTools.ts`에 있다(`providers/realtimeBridge.ts`가 `brain/`을 import하지 못하는 구조 시험 때문, 평가 `callSim.ts`도 같은 정의를 씀). 반대로 `brain/promptSafety.ts`가 `domain/realtimeTools.ts`를 가져와 도구 정의를 고정 블록 해시 `fixed8`에 넣는다. 지시문 묶음 `PromptSet`은 `index.ts`가 `startPromptSet`으로 한 번 읽어 `createContainer`의 다섯째 인자로 넘기고(시험에서는 생략하면 `loadPromptSet`), 컨테이너가 두뇌·`CallService`·`LookupService`·`VisionService`에 넣는다. 다리는 지시문 글을 모르고 `CallSession.promptTag()`로 판 표시만 로그에 남긴다.

### 앱 (상대 경로 import 기준)

```mermaid
flowchart TD
  main[main.dart] --> appd[app.dart]
  main --> settings[core/config]
  appd --> router[shell/app_router, core/router는 다시 내보내기]
  appd --> listener[presentation/approval_listener]
  router --> screens[presentation 화면]
  router --> tabs[features/inbox · history]
  router --> me[features/me]
  router --> assistant[features/assistant]
  assistant --> intake[shell/request_intake]
  intake --> repo
  intake --> feed
  assistant --> speech[assistant/speech 포트 + 어댑터]
  router --> places[features/places]
  assistant --> navp[shell/navigation openAssistantPlaces]
  places --> placeShell[shell/place_search]
  placeShell --> placesRepo[kolbi_core PlacesRepository]
  placesRepo --> api
  places --> location[places/location 포트 + 어댑터]
  router --> routines[features/routines]
  main --> routineShell[shell/routine_feed]
  tabs --> routineShell
  assistant --> routineShell
  routines --> routineShell
  routineShell --> controller
  routineShell --> routinesRepo[kolbi_core RoutinesRepository]
  routinesRepo --> api
  routines --> alarms[routines/alarms 포트 + 어댑터]
  alarms --> notif[flutter_local_notifications · timezone · url_launcher]
  assistant --> serverShell[shell/server_info]
  places --> serverShell
  serverShell --> repo
  assistant --> autopilot[kolbi_core autopilot]
  places --> autopilot
  assistant --> conv[assistant/conversation ConversationController]
  conv --> convStore[core/chat conversationStoreProvider]
  convStore --> chatCore[kolbi_core chat 항목 · 명령표 · ConversationStore]
  convStore --> deviceStore[core/chat DeviceConversationStore · startChatHistory]
  deviceStore --> prefs[shared_preferences chatHistory.*]
  deviceStore --> chatCore
  main --> deviceStore
  settingsScreen --> convStore
  settingsScreen --> chatDialog[core/chat chat_delete_dialog]
  assistant --> chatDialog
  assistant --> chatCore
  assistant --> cards[shell/chat_cards 카드 등록부]
  cards --> chatCalls[calls/presentation/chat 확인 · 카운트다운 · 진행 상태 카드]
  cards --> chatPlaces[places/chat 장소 후보 카드]
  chatCalls --> gate[chat/chat_call_start startCallFromChat]
  gate --> controller
  chatCalls --> autopilot
  chatPlaces --> autopilot
  listener --> chatAppr[shell/chat_approvals 대화 승인 대기열 · 초점]
  tabs --> chatAppr
  assistant --> chatAppr
  chatAppr --> conv
  chatAppr --> controller
  chatAppr --> chatCore
  cards --> chatApprCard[calls/presentation/chat 대화 승인 카드 · 통화 글 묶음]
  chatApprCard --> controller
  chatPlaces --> placeShell
  chatPlaces --> serverShell
  chatCalls --> chatUi[kolbi_ui KolbiChatCard · KolbiChatBubble]
  assistant --> chatChrome[kolbi_ui KolbiChatTopBar · KolbiLinkedText · 첨부 타일]
  assistant --> picker[assistant/attachments AttachmentPicker]
  picker --> pickPlugins[image_picker · file_picker]
  assistant --> attachStore[core/chat AttachmentFileStore]
  attachStore --> pathProvider[path_provider]
  cards --> taskActions[shell/chat_cards ChatTaskActions · chatEntitySourceProvider]
  location --> geo[geolocator]
  speech --> plugins[speech_to_text · permission_handler]
  screens --> feed
  router --> settingsScreen[features/settings]
  router --> models[kolbi_core models]
  tabs --> feed[shell/task_feed · kind_registration]
  feed --> controller
  screens --> controller[application/calls_controller]
  screens --> models
  controller --> repo[data/calls_repository 공급자 + kolbi_core CallsRepository]
  controller --> live[kolbi_core LiveChannel]
  controller --> models
  repo --> api[kolbi_core ApiClient]
  repo --> live
  repo --> settings
  repo --> models
  settingsScreen --> api
  settingsScreen --> models
  widgetsCommon[kolbi_ui common] --> api
  tabs --> pinned[shell/chat_pinned_bar · chat_tab]
  pinned --> pinnedCore[kolbi_core chatPinnedStatus]
  assistant --> cover[shell/route_cover RootCoverObserver · isRouteShown]
  screens --> resultBlock[chat/task_result_block]
  resultBlock --> chipsCore[kolbi_core followUpChipsFor · buildShareText]
  resultBlock --> cards
  cards --> routinesF[features/routines chat_routine_cards · routine_form_fields]
```

`structure.md`가 적은 대로 주 흐름은 `presentation → application → data → domain`이다. SPEC-MODULE-001 이후 앱 소스는 모델·네트워크·테마·공용 위젯을 `kolbi_core`·`kolbi_ui` 배럴로 가져온다(그래프의 패키지 노드). 예외는 다음과 같다.

- SPEC-SRV-002: 비서 화면은 통화 중 지시와 첨부 읽기를 셸 다리 `shell/request_intake.dart` `requestGuidance`·`requestAttachmentRead`로만 부른다. 첨부 읽기 동의 값 공급자는 `core/chat/attachment_read_consent.dart`에 두어 "내 정보"(`features/me/me_screen.dart`)와 대화(`features/assistant/`)가 서로 import하지 않는다(SHELL-001 REQ-018). 동의 시트는 `features/assistant/attachments/attachment_read_consent.dart`. 첨부 표지는 `PlanDraft.fromAttachment`(메모리 전용)로 넘겨 `app_router.dart`의 `extra` 꼴을 바꾸지 않았다. `architecture_test.dart`의 글 규칙 금지 목록에 `in_call_chips.dart`가 더해졌다.
- SPEC-INTG-002: 비서 화면은 메일에 셸 다리 `shell/mail_lookup.dart` `runMailLookup`·`openMailItemCalendar`로만 닿는다(`allowedCrossFeature`는 빈 집합 그대로). 다리는 `features/connections/mail/`의 포트를 쓰고 결과는 `kolbi_core` 모양(`MailReading`)으로만 돌려준다.
- SPEC-INTENT-001: 비서 화면(`features/assistant/assistant_screen.dart`)은 `/v1/lookup`을 셸 다리 `shell/request_intake.dart` `requestLookup`으로만 부르고(통화 기능의 `callsRepositoryProvider`), 업무 목록 시트는 `shell/chat_pinned_bar.dart` `openTaskListInChat`, 지도는 `shell` `openPlaceInMap`으로 연다. 기능 간 import는 그대로 없다. 새 화면 파일 넷(`intent_router.dart`·`clarify_chips.dart`·`lookup_answer_block.dart`와 `kolbi_core` `chat_context.dart`)에는 글 규칙(`RegExp(`·`contains(`·`startsWith(` 등)이 없음을 `architecture_test.dart`의 새 시험이 본다.
- SPEC-CHAT-003에서 `presentation/home_screen.dart`(오늘 화면)를 지웠다. 그 파일이 갖던 `data/calls_repository.dart` 직접 import 예외도 함께 없어졌다.
- SPEC-SHELL-001 이후 라우터는 `shell/app_router.dart`에 있고, 셸이 `features/` 화면을 모아 등록한다. `core/router/app_router.dart`는 `routerProvider`를 다시 내보내는 파일로만 남았으며, `architecture_test.dart`가 이 파일 하나만 `core` 밖을 가리키도록 고정한다. 업무·기록·내 정보 기능은 `shell/`(공급자·이동 함수)을 가져오고, `shell/task_feed.dart`·`kind_registration.dart`가 `features/calls`를 가져온다.
- `packages/kolbi_ui/lib/src/widgets/common.dart`가 `kolbi_core` 배럴을 import한다(오류가 `ApiException`이면 `userMessage`를 보여 주기 위해서다, `common.dart:269`). 허용된 방향(`kolbi_ui → kolbi_core`)이다.
- 기능 간 의존은 없다. SPEC-AUTOPILOT-001의 비서·장소 선택은 서버 정보를 `shell/server_info.dart`로 받고(`serverInfoProvider`는 통화 기능의 공급자) SCR-A02를 경로 이름(`openAssistantDial`)으로만 연다. 판단 함수는 `kolbi_core` `autopilot/autopilot.dart`이며 새 패키지 의존은 없다. SPEC-CHAT-001에서 SCR-A02와 `openAssistantDial`을 지웠다. 비서는 통화·장소 기능의 대화 카드를 `shell/chat_cards.dart`의 등록부로만 그리고(작업 종류 등록부와 같은 방식), 대화 기록 저장소는 `core/chat/conversation_store.dart`의 공급자로 받는다. SPEC-CHAT-004부터 그 공급자는 기기 어댑터(`core/chat/device_conversation_store.dart`)를 주고, 설정과 비서는 지우기 연산(`chatHistoryProvider`)·바뀜 신호(`chatStoreChangeProvider`)·확인 창(`core/chat/chat_delete_dialog.dart`)을 모두 core에서 받아 서로 가져오지 않는다. 새 패키지 의존은 없다(`shared_preferences`는 이미 있음). 대화에서 만드는 작업은 모두 `features/calls/presentation/chat/chat_call_start.dart`의 `startCallFromChat` 한 곳을 지난다. 새 패키지 의존은 없다. SPEC-PLACE-001의 장소 선택은 비서·통화 기능을 가져오지 않고 저장소·위치를 `shell/place_search.dart`로 받으며, 비서는 장소 선택을 경로 이름(`openAssistantPlaces`)으로만 연다. SPEC-ROUTINE-001의 반복 기능도 비서·통화 기능을 가져오지 않는다. 업무 탭과 비서는 반복 묶음·시트를 `shell/routine_feed.dart`의 다시 내보내기로 받고, 셸 다리가 `features/calls`의 실시간 메시지 방송(`liveMessagesProvider`)에서 반복 이벤트만 넘긴다(작업 이벤트 처리 코드는 그대로). SPEC-ASSIST-001의 비서도 `features/calls`의 접수·템플릿을 직접 가져오지 않고 `shell/request_intake.dart`를 거친다(`shell/task_feed.dart`와 같은 방식). 마지막 1건(`settings_screen.dart` → `calls`의 `trust_notice.dart`)은 SPEC-SHELL-001이 신뢰 안내를 `core/widgets/trust_notice.dart`로 옮겨 풀었고(`settings_screen.dart:8`), `app/test/architecture_test.dart` 허용 목록은 비어 있다. SPEC-CHAT-002의 대화 승인도 기능 간 가져오기 없이 셸을 지난다: 대기열·초점·이동은 `shell/chat_approvals.dart`, 승인 카드 손잡이(`ChatApprovalLink`·`ChatApprovalTarget`)는 `shell/chat_cards.dart`에 있고, 업무 탭(`inbox_screen.dart`)과 알림 띠(`approval_listener.dart`)는 `openApprovalInChat`만 부른다. 셸의 `chat_cards.dart`·`chat_approvals.dart`가 비서 기능의 `conversation.dart`를 가져오고 `conversation.dart`도 `chat_cards.dart`를 가져오는 순환 import가 있다(셸이 기능을 가져오는 것은 원래 구조, `architecture_test.dart` 통과). 새 패키지 의존은 없다. SPEC-CHAT-003도 새 패키지 의존과 기능 간 의존을 더하지 않았다. 결과 블록(`features/calls`)은 칩 실행을 셸 손잡이 `ChatTaskActions`(`shell/chat_cards.dart`)와 셸 함수(`shell/connections.dart`의 `openCalendarAddSheet`·`openTargetInMap`·`showNoCalendarSheet`)로 하고, 반복 양식 카드·알림 카드(`features/routines/chat_routine_cards.dart`)는 카드 등록부(`shell/chat_cards.dart`의 `routineForm`·`routineCard`)를 거쳐 대화 칸이 그린다.

---

Generated by /moai project on 2026-11-20; based on repository state at commit c95953f. Updated by /moai sync on 2026-11-27 for SPEC-MODULE-001 (state at 6cdf8af). Updated by /moai sync on 2026-11-27 for SPEC-APPROVAL/INTAKE/FOLLOWUP-001 (state at 8ad8239). Updated by /moai sync on 2026-11-27 for SPEC-SHELL-001 (state at b67d452). Updated by /moai sync on 2026-11-28 for SPEC-ASSIST-001 (state at 477dac5). Updated by /moai sync on 2026-11-28 for SPEC-PLACE-001 (state at 2d84a91). Updated by /moai sync on 2026-11-29 for SPEC-ROUTINE-001 (state at 36d8f33). Updated by /moai sync on 2026-11-29 for SPEC-AUTOPILOT-001 (state at 6aa880d). Updated by /moai sync on 2026-11-29 for SPEC-CHAT-001 (state at 6edb151). Updated by /moai sync on 2026-11-30 for SPEC-CHAT-004 (device conversation store, settings and assistant share core chat; state at 1d0e01f). Updated by /moai sync on 2026-11-30 for SPEC-CHAT-002 (shell chat approvals bridge; state at 8026b9e). Updated by /moai sync on 2026-12-01 for SPEC-CHAT-005 (image_picker, file_picker, path_provider boundaries; state at c56319d). Updated by /moai sync on 2026-12-02 for SPEC-SRV-001 (model layer imports, no new packages; state at 3d60b6c). Updated by /moai sync on 2026-12-02 for SPEC-SCHED-001 (flutter_contacts; scheduler.ts and domain/schedule.ts; state at d069bc2). Updated by /moai sync on 2026-12-03 for SPEC-INTG-001 (device_calendar_plus, google_sign_in; domain/busyTimes.ts; state at 70cee21). Updated by /moai sync on 2026-12-03 for SPEC-CHAT-003 (nextActions and routines/schedule edges, chat tab shell nodes, home_screen removed; state at 0be63fb). Updated by /moai sync on 2026-12-04 for SPEC-INTENT-001 (lookup edges in brain/models and container, practiceLookup, shell request_intake lookup bridge; state at 2b59266). Updated by /moai sync on 2026-12-05 for SPEC-SRV-002 (domain/guidance and attachments, vision and reasoning edges, container vision wiring, shell guidance and attachment bridges, core attachment consent; state at f1347c3). Updated by /moai sync on 2026-12-05 for SPEC-PROMPT-001 (domain/realtimeTools.ts placement, PromptSet wiring; state at 0da8322). Updated by /moai sync on 2026-12-16 for SPEC-INTG-002 (msal_auth edge, shell mail bridge; state at f8b5894). Updated by /moai sync on 2026-12-26 for SPEC-AUTH-001 (jose, node:sqlite, flutter_secure_storage, kakao_flutter_sdk_user, sign_in_with_apple, xml 7.0.1; state at 1d29e70).
