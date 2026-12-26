# 콜비 — 기술 스택과 개발 환경

콜비(구 CallMate)의 현재 기술 스택이다. 콜비라는 이름은 이 `.moai/project/` 문서에서만 쓴다. `README.md`, `docs/`, 패키지·식별자 이름(`callmate-server`, `CALLMATE_SERVER_URL` 등)은 여전히 CallMate / `callmate`이며, 이를 바꾸는 일은 아직 하지 않은 별도 작업이다.

## 기술 스택

### 서버 (`server/package.json`)

| 패키지 | 버전 | 용도 |
|---|---|---|
| Node.js | >=22 | 런타임 (TypeScript ESM) |
| fastify | ^5.12.8 | HTTP 서버 |
| @fastify/cors | ^11.4.3 | 브라우저(Flutter web) CORS |
| @fastify/formbody | ^9.0.2 | 폼 본문 파싱(KAT 웹훅) |
| @fastify/websocket | ^11.3.7 | `/v1/stream`, `/kat/media` |
| ws | ^8.23.0 | WebSocket 클라이언트(OpenAI Realtime) |
| zod | ^4.6.7 | 환경 변수·요청 검증 |
| jose | 6.3.1(정확히 고정) | (SPEC-AUTH-001) 카카오·Apple·Google ID 토큰과 제공자 알림의 서명 확인(JWKS), Apple 클라이언트 비밀 서명. MIT, 딸린 의존성 0. `auth/identity/`에서만 씀 |
| typescript (dev) | ^7.0.2 | 타입 검사·빌드 |
| tsx (dev) | ^4.23.15 | 개발 모드 실행 |
| vitest (dev) | ^5.1.1 | 테스트 |
| @types/node (dev) | ^26.6.6 | Node.js 타입 정의 |
| @types/ws (dev) | ^8.18.2 | ws 타입 정의 |

SPEC-SRV-001(2026-12-02)은 서버 패키지를 더하지 않았다. OpenAI·Anthropic·Gemini 글 모델은 SDK 없이 전역 `fetch`로 부르고(`server/src/brain/models/`), `package.json`에는 `eval` 스크립트 줄만 더했다. SPEC-CHAT-003(2026-12-03)도 서버·앱·패키지 의존을 바꾸지 않았다(`pubspec`·lock·`package.json`·lock diff 0 바이트). SPEC-INTENT-001(2026-12-04)도 마찬가지다(검색 모델은 같은 `fetch`로 OpenAI Responses `web_search`·Anthropic `web_search_20250305`를 부름, `ad4d219` 대비 의존 diff 0 바이트). SPEC-SRV-002(2026-12-05)도 의존을 바꾸지 않았다(비전 모델도 같은 `fetch`로 OpenAI Chat Completions `image_url`·`file`, Anthropic `image`·`document` 블록을 부름, 제공자 파일 API는 쓰지 않음). SPEC-PROMPT-001(2026-12-05)도 의존을 바꾸지 않았다. 지시문 파일 머리는 의존 없는 작은 해석기(`brain/promptFiles.ts`)로 읽는다(`git diff --stat 1050ba4..0da8322 -- server/package.json server/package-lock.json app/pubspec.yaml app/pubspec.lock 'packages/*/pubspec.yaml' pubspec.lock` 출력 없음).

### 앱 (`app/pubspec.yaml`, 버전 0.1.0+1)

| 패키지 | 버전 | 용도 |
|---|---|---|
| Dart SDK | ^3.14.0 | 언어 |
| flutter_riverpod | ^3.5.0 | 상태 관리 |
| go_router | ^18.1.4 | 라우팅 |
| http | ^1.6.0 | REST 통신 |
| web_socket_channel | ^3.0.3 | 실시간 스트림 |
| share_plus | ^13.3.1 | 요약·캘린더 파일 공유(SPEC-FOLLOWUP-001) |
| shared_preferences | ^2.5.6 | 서버 주소·토큰 저장(SPEC-CHAT-004부터 대화 기록 `chatHistory.<localProfileId>`도). SPEC-INTG-001부터 연결 설정 `connections.` 접두어 키(사용 스위치·동의 판·마지막 사용·쓸 캘린더·넣을 캘린더·바쁜 시간 스위치·지도 앱·넣은 업무 id·Google 연결 기록·`lastCheck`, 토큰은 없음). SPEC-CHAT-003부터 공유 안내 본 적 `chat.shareNoticeSeen`("대화 모두 지우기"에서 지움) |
| speech_to_text | ^7.5.0 | 기기 음성 인식 받아쓰기(SPEC-ASSIST-001, BSD 3-Clause). `features/assistant/speech/`에서만 씀 |
| permission_handler | ^13.0.2 | 마이크·음성 인식 권한, 앱 설정 열기(SPEC-ASSIST-001, MIT). `features/assistant/speech/`에서 씀. SPEC-SCHED-001부터 연락처 권한도(`features/assistant/contacts/platform_contacts.dart`) |
| flutter_contacts | 2.6.0(정확히 고정) | 사람 상대의 번호를 기기 연락처에서 읽기(SPEC-SCHED-001 OD-7). `features/assistant/contacts/platform_contacts.dart`에서만 씀(구조 시험). 로컬 pub 캐시에 없어 M5 첫 확인(plan §A.3)에서 pub.dev로 판을 확인하고 내려받음. 요구: Dart `^3.12.0`, Flutter `>=3.44.0`, Android `minSdk 24`·`compileSdk 36`, iOS 13.0, 웹 없음. `pubspec.lock`에는 이 항목 하나만 더해짐 |
| geolocator | ^14.1.2 | "근처" 부탁의 대략 위치 한 번 읽기와 위치 권한(SPEC-PLACE-001, MIT, Baseflow). `features/places/location/platform_location_reader.dart`에서만 씀. 전이 의존 13개(`geolocator_android`·`geolocator_apple` 등)가 `pubspec.lock`에 더해짐 |
| flutter_local_notifications | 22.3.3(정확히 고정) | 반복 알림의 기기 로컬 예약·누름(SPEC-ROUTINE-001 OD-1, BSD 계열). `features/routines/alarms/platform_notification_scheduler.dart`에서만 씀. 최신 23.x는 `compileSdk` 37이 필요해 고르지 않음. 22.3.3 요구: Flutter 3.38.1 이상, `compileSdk` 36, iOS 13+, Android API 24+, SwiftPM 매니페스트 `.iOS("13.0")` |
| timezone | 0.11.2(정확히 고정) | `Asia/Seoul` 위치의 `TZDateTime`으로 예약(SPEC-ROUTINE-001, BSD 계열). 같은 어댑터 파일에서만 씀. `kolbi_core`는 이 패키지 없이 서울 +09:00 벽시계를 직접 계산 |
| url_launcher | 6.3.3(정확히 고정) | 알림을 누르면 `https://` 사이트나 앱 주소 열기(`launchUrl(..., mode: LaunchMode.externalApplication)`, `canLaunchUrl`은 안 씀; SPEC-ROUTINE-001, BSD 계열). `features/routines/alarms/platform_url_opener.dart`에서만 씀. 세 패키지로 전이 의존 7개가 `pubspec.lock`에 더해졌고 기존 의존의 판은 바뀌지 않음. SPEC-INTG-001부터 장소를 지도 앱으로 여는 링크도 이 파일을 거침(새 가져오기 없음, 웹은 새 탭) |
| image_picker | 1.2.4(정확히 고정) | 대화 [+]의 사진·동영상 고르기와 카메라(사진만, 너비 2048·품질 85; SPEC-CHAT-005, BSD 계열). `features/assistant/attachments/attachment_picker.dart`에서만 씀. Android 13 이상은 시스템 사진 선택기라 권한이 필요 없음 |
| file_picker | 13.4.1(정확히 고정) | 대화 [+]의 [파일] 고르기(SPEC-CHAT-005, MIT). 같은 어댑터 파일에서만 씀. Android는 시스템 고르기 창(`ACTION_GET_CONTENT`·`ACTION_OPEN_DOCUMENT`)이라 저장소 권한이 없음(꼴 A). 13에서 `FilePicker.platform`이 없어져 정적 `FilePicker.clearTemporaryFiles()`·`PlatformFile.readAsBytes()`를 씀 |
| path_provider | 2.1.6(정확히 고정, 간접 → 직접) | 첨부 파일 폴더 `getApplicationCacheDirectory()/chat_attachments/`(SPEC-CHAT-005, BSD 계열). `core/chat/attachment_files.dart`에서만 씀 |
| device_calendar_plus | 0.12.0(정확히 고정) | 기기 캘린더 권한·읽기·넣기(SPEC-INTG-001 OD-5). `features/connections/calendar/device_calendar_adapter.dart`에서만 씀(구조 시험). 판은 M3 첫 확인(plan §A.3)에서 정함. 요구: Android `minSdk` 24·`compileSdk` 35, iOS 13 이상(앱은 `minSdk` 24·`compileSdk` 36, iOS 15.0, SPEC-INTG-002부터 iOS 16.0) |
| google_sign_in | 7.2.0(정확히 고정) | Google 로그인과 캘린더 권한(범위 `calendar.events.owned` 하나, SPEC-INTG-001 OD-2·OD-4), SPEC-INTG-002부터 Gmail 읽기 권한(`gmail.readonly`, 항목을 연결할 때만). 토큰은 이 패키지가 기기에서 관리하고 앱은 저장·로그·서버 전송을 하지 않음. `features/connections/calendar/google_calendar_adapter.dart`의 `PlatformGoogleAuth`에서만 씀(구조 시험). 두 패키지로 `pubspec.lock`에 새 항목 10개가 더해졌고 기존 항목의 판은 바뀌지 않음 |
| msal_auth | 3.5.3(정확히 고정) | Microsoft 로그인(Outlook 메일·캘린더, SPEC-INTG-002 OD-5). 토큰은 이 패키지가 기기에서 관리하고 앱은 저장·로그·서버 전송을 하지 않음. `features/connections/microsoft_auth.dart`에서만 씀(구조 시험). 앱 iOS 최소판을 15.0에서 16.0으로 올림. iOS는 키체인 그룹 `com.microsoft.adalcache`와 URL 스킴 `msauth.<번들 ID>`, Android는 `BrowserTabActivity`와 `assets/msal_config.json`. `pubspec.lock`에 새 항목 1개. Android 빌드는 아직 돌리지 않음 |
| flutter_secure_storage | 11.2.0(정확히 고정) | (SPEC-AUTH-001) 로그인 토큰을 Keychain·Keystore에(BSD-3). `features/account/data/device_secret_store.dart`에서만 씀 |
| kakao_flutter_sdk_user | 2.1.0(정확히 고정) | (SPEC-AUTH-001) 카카오 로그인(Apache-2.0). `features/account/data/login_methods.dart`에서만 씀. 받은 뒤 SDK가 둔 카카오 토큰은 바로 지움 |
| sign_in_with_apple | 8.2.0(정확히 고정) | (SPEC-AUTH-001) Apple 로그인, iPhone만(MIT). 같은 파일에서만 씀 |
| intl | ^0.20.3 | 날짜·숫자 형식 |
| material_ui | ^1.1.0 | UI 컴포넌트 (`material`이 아님) |
| flutter_lints (dev) | ^6.0.0 | 린트 |

### 글꼴 자산 (`packages/kolbi_ui/assets/fonts/`, SPEC-DESIGN-001)

| 파일 | 크기 | 출처·라이선스 |
|---|---|---|
| `PretendardVariable.ttf` | 6,739,336 바이트(약 6.7MB) | github.com/orioncactus/pretendard 태그 v1.3.9의 `packages/pretendard/dist/public/variable/PretendardVariable.ttf`. sha256 `3090ccde0442bb347aa7685d9ba8b17436a60682df6e8f92a9a670de14056e22` |
| `OFL.txt` | 4,418 바이트 | 같은 태그의 `LICENSE`(SIL Open Font License 1.1). sha256 `d31ddd9f2bed32fd7e302a205cf2380ba0de6529152d239ef99cfb6f261bfc04` |

- `packages/kolbi_ui/pubspec.yaml`에 글꼴 패밀리 `Pretendard`(가변 글꼴 파일 하나)와 자산 `assets/fonts/OFL.txt`를 등록했다. 테마는 `packages/kolbi_ui/Pretendard`로 이 글꼴을 쓴다. 새 패키지 의존성은 없다.
- 라이선스 문구는 `registerKolbiFontLicenses()`(`packages/kolbi_ui/lib/src/theme/fonts.dart`)가 `LicenseRegistry`에 넣는다. 앱 `main.dart`가 시작할 때 이 함수를 부른다(SPEC-SHELL-001, 2026-11-27). 그래서 앱의 라이선스 화면에 Pretendard가 나온다.
- 앱 크기: `flutter build web --debug` 결과 `build/web`이 53,288 KB에서 59,888 KB로 6,600 KB 늘었다(SPEC-DESIGN-001 run 단계 측정). 계획 때 가정한 약 2MB보다 크다. 가변 글꼴의 굵기 축이 플랫폼마다 `FontWeight`를 따르는지는 실기기에서 확인하지 않았다(`fontVariations` 미지정).

## 개발 환경 요구 사항

- Node.js 22 이상. SPEC-AUTH-001의 `AUTH_MODE=accounts`는 내장 `node:sqlite` 때문에 연습 서버 22.13 이상(23 줄은 23.4 이상), 실제 전화 24.15 이상(`store/sqlite/nodeVersion.ts`가 기동 때 확인)
- Dart ^3.14.0을 지원하는 Flutter SDK

## 명령어

아래 명령은 저장소에 정의된 것들이며, 이 문서를 작성하면서 실제로 실행하지는 않았다. 저장소 루트에 Makefile은 없다.

서버(`server/`):

| 명령 | 내용 |
|---|---|
| `npm run dev` | `tsx watch --env-file-if-exists=.env src/index.ts` |
| `npm run start` | `node --env-file-if-exists=.env dist/index.js` |
| `npm run build` | `tsc -p tsconfig.json` |
| `npm run typecheck` | `tsc -p tsconfig.json --noEmit` |
| `npm test` | `vitest run` |
| `npm run eval` | `tsx src/brain/models/evalCli.ts`(SPEC-SRV-001). `-- --offline [--task <task>]`은 `server/eval/recorded/synthetic/`의 기록된 응답을 네트워크 없이 채점, `-- --live --task <task> --route <provider:model,…>`은 소유자용으로 환경의 키로 실제 제공자를 부르고 응답을 `server/eval/recorded/<provider>-<model>/`에 저장 |

앱(`app/`): `flutter analyze`, `flutter test`, `flutter run` (Flutter 표준 명령).

## 환경 변수 (`server/src/config.ts`)

| 이름 | 기본값 | 설명 |
|---|---|---|
| `PORT` | 8787 | 포트 |
| `HOST` | 127.0.0.1 | 바인드 주소 |
| `API_TOKEN` | 없음 | `/v1/*` Bearer 토큰. `AUTH_MODE=static`의 실제 통화 모드에서는 필수, `accounts`에서는 함께 두면 기동 거절(SPEC-AUTH-001) |
| `CORS_ORIGINS` | 없음 | 허용 오리진(쉼표 구분, Flutter web용) |
| `DATA_FILE` | `data/tasks.json` | 작업 저장 파일 |
| `CALL_PROVIDER` | `auto` | `auto` / `simulated` / `kat` |
| `PUBLIC_BASE_URL` | 없음 | KAT 웹훅·미디어용 공개 HTTPS 주소 |
| `OPENAI_API_KEY` | 없음 | OpenAI 글 모델과 실시간 음성 모델의 키. KAT 모드 필수. SPEC-SRV-001부터 어느 제공자든 경로가 하나라도 있으면 `AiBrain`, 없으면 `HeuristicBrain` |
| `OPENAI_MODEL` | `gpt-6-luna` | `AI_ROUTE_*`를 비운 작업이 쓰는 기본 경로 `openai:${OPENAI_MODEL}`(OD-2 (A)). SPEC-SRV-002(2026-12-05 소유자 결정)에서 종료 예정 `gpt-4.1-mini`(2027-01-14)를 대체 모델로 바꿈 |
| `OPENAI_REASONING_EFFORT` | `low` | (SPEC-SRV-002) OpenAI 추론 모델에만 보내는 추론 노력(`none`·`minimal`·`low`·`medium`·`high`·`xhigh`·`max`, 그 밖은 기동 거절). 추론 모델 판단은 `brain/models/reasoning.ts` 한 곳(`gpt-5`·`gpt-6`·`o`+숫자로 시작, `-chat` 제외). Chat Completions는 `reasoning_effort`, Responses(알아보기 검색)는 `reasoning.effort`, 비추론 모델에는 필드 없음. `--live` 평가도 같은 값을 읽음 |
| `ANTHROPIC_API_KEY`, `GEMINI_API_KEY` | 없음 | (SPEC-SRV-001) Anthropic·Gemini 글 모델 키. 없으면 그 제공자가 경로에서 빠진다. 값은 요청 머리(`x-api-key`, `x-goog-api-key`)에만 쓰고 로그에 남기지 않는다 |
| `AI_ROUTE_INTAKE`, `AI_ROUTE_PLAN`, `AI_ROUTE_SUMMARIZE`, `AI_ROUTE_ENTITIES`, `AI_ROUTE_RELEVANCE` | 없음(`openai:${OPENAI_MODEL}`) | (SPEC-SRV-001) 작업별 제공자 차례 `provider:model,provider:model`. 꼴이 틀리면 기동 거절(메시지는 키 이름만) |
| `AI_ROUTE_LOOKUP` | 없음(`openai:gpt-6-luna`) | (SPEC-INTENT-001) 알아보기 작업 `lookup`의 제공자 차례. 다른 작업과 달리 비면 `OPENAI_MODEL`이 아니라 고정값 `gpt-6-luna`(`routes.ts` `LOOKUP_DEFAULT_MODEL`. INTENT-001 때는 `gpt-5-nano`였고 2026-12-11 종료로 SPEC-SRV-002에서 바꿈). `gemini` 항목은 기동 때 경고하고 뺀다(OD-10). 예산은 `AI_TIMEOUT_LOOKUP_MS` |
| `LOOKUP_DAILY_LIMIT` | 200 | (SPEC-INTENT-001) 서울 날짜마다 서버 전체에서 시작할 수 있는 알아보기 수(끊긴 것도 셈). 메모리에서만 세어 재시작하면 0 |
| `LOOKUP_PRACTICE_FAKE` | `false` | (SPEC-INTENT-001) `true`면 AI 키 없이 고정 가짜 알아보기 답을 냄(웹 검토용). 연습 서버(`simulated`)에서만, `kat`이면 기동 거절 |
| `AI_ROUTE_VISION` | 없음(`openai:${OPENAI_MODEL}`) | (SPEC-SRV-002) 첨부 읽기(`POST /v1/attachments/read`)의 제공자 차례. OpenAI·Anthropic만 쓰고 `gemini` 항목은 기동 때 경고하고 뺀다(OD-10). `ModelRouter` 밖의 `VisionService`가 쓴다(시도 20초, 예산 35초). `gpt-6-luna` 모델 문서에 PDF 입력이 없어, PDF가 거절되면 다음 제공자로 넘어가므로 Anthropic 단계를 두 번째로 두기를 권함 |
| `ATTACHMENT_DAILY_LIMIT` | 100 | (SPEC-SRV-002) 서울 날짜마다 서버 전체에서 시작할 수 있는 첨부 읽기 수(끊긴 것도 셈). 메모리에서만 세어 재시작하면 0. 넘으면 200 `limitReached: true` |
| `AI_ROUTE_MAIL` | 없음(`AI_ROUTE_VISION`의 경로) | (SPEC-INTG-002) 메일 읽기(`POST /v1/mail/read`)의 모델 차례. OpenAI·Anthropic만. 쓸 모델이 없으면 `features`에 `mail_read`가 없고 경로는 503 |
| `MAIL_READ_DAILY_LIMIT` | 50 | (SPEC-INTG-002) 서울 날짜마다 서버 전체에서 시작할 수 있는 메일 읽기 수(끊긴 것도 셈). 메모리에서만 세어 재시작하면 0. 넘으면 200 `limitReached: true` |
| `ATTACHMENT_PRACTICE_FAKE` | `false` | (SPEC-SRV-002) `true`면 AI 키 없이 고정 가짜 첨부 읽기 결과를 냄(웹 검토용). 연습 서버(`simulated`)에서만, `kat`이면 기동 거절(`auto`가 `kat`으로 정해진 경우 포함) |
| `PROMPTS_DIR` | 없음 | (SPEC-PROMPT-001) 같은 이름의 `<id>.md`가 저장소 `server/prompts/<id>.md`를 파일 단위로 대신하는 폴더. 저장소 파일과 같은 기동 검증을 거치고, 틀린 파일·없는 폴더면 서버가 뜨지 않는다. 기동 때 한 번만 읽으므로 고친 뒤 다시 켜야 한다(먼저 `npm --prefix server run eval -- --check-prompts --prompts <폴더>`) |
| `AI_TIMEOUT_INTAKE_MS`, `AI_TIMEOUT_PLAN_MS`, `AI_TIMEOUT_SUMMARIZE_MS`, `AI_TIMEOUT_ENTITIES_MS`, `AI_TIMEOUT_RELEVANCE_MS`, `AI_TIMEOUT_LOOKUP_MS` | `routes.ts` `TASK_TIMEOUTS`(예: 해석 15초, 관련성 3초), 알아보기 40초 | (SPEC-SRV-001) 작업 전체 예산(밀리초). `AI_TIMEOUT_LOOKUP_MS`(SPEC-INTENT-001)는 `LookupService` 예산을 정하고 최대 40000으로 묶인다(앱 대기 50초 = 예산 + 10초) |
| `OPENAI_REALTIME_MODEL` | `gpt-realtime-2.1` | 실시간 음성 모델. SPEC-SRV-002(2026-12-05 소유자 결정)에서 종료 예정 `gpt-realtime`(2027-01-20)을 바꿈. Realtime 다리의 `session.update` 꼴은 그대로 |
| `OPENAI_REALTIME_VOICE` | `marin` | 음성 |
| `KAT_API_KEY`, `KAT_GROUP_ID`, `KAT_FROM_NUMBER`, `KAT_WEBHOOK_SECRET` | 없음 | KAT Cloud 자격 정보 |
| `KAT_API_BASE_URL` | `https://studio-gateway.zerocall.kr` | KAT API 주소 |
| `MAX_CONCURRENT_CALLS` | 2 | 동시 통화 상한 |
| `MAX_CALLS_PER_DAY` | 30 | 일일 통화 상한 |
| `APPROVAL_TIMEOUT_SEC` | 90 | 통화 중 승인 응답 제한 시간 |
| `MAX_CALL_DURATION_SEC` | 600 | 통화당 최대 길이 |
| `SIMULATION_SPEED` | 1 | 시뮬레이션 진행 속도 배율 |
| `KAKAO_REST_API_KEY` | 없음 | 카카오 로컬 REST API 키(SPEC-PLACE-001). 서버 환경 변수로만 받고 앱·로그에 넣지 않는다. 없으면 시뮬레이션 서버는 연습용 장소, 실제 통화 서버는 장소 검색 꺼짐(503). `server/.env.example`에 빈 값과 설명이 있다. 카카오 개발자 콘솔에서 그 앱의 카카오맵(로컬) API 사용 설정을 켜야 한다(꺼져 있으면 403 → 502) |
| `ROUTINES_FILE` | `DATA_FILE`과 같은 폴더의 `routines.json` | 반복 정의 파일(SPEC-ROUTINE-001). `loadConfig`가 실제 경로를 한 번 계산하고(`config.routinesFile`), `DATA_FILE`과 같은 경로면 기동을 거절한다(메시지에 경로 없음). 그래서 임시 `DATA_FILE`로 띄운 서버는 반복 파일도 그 폴더에 쓴다. `server/.env.example`에 주석으로 있다 |
| `SCHEDULER_ENABLED` | `true` | (SPEC-SCHED-001) `false`면 예약 실행기를 켜지 않는다. 예약은 받고 취소·시간 바꾸기도 되지만 정한 시각에 걸지 않으며, `/v1/config` `features`에 `scheduled_calls`가 빠진다. `true`·`false` 밖의 값은 기동 거절. `server/.env.example`에 주석으로 있다 |
| `KAKAO_LOCAL_BASE_URL` | `https://dapi.kakao.com` | 카카오 로컬 API 주소(시험·대체용). `https`만 받고 `http`는 `127.0.0.1`·`localhost`일 때만 받는다. 어기면 기동 때 실패하며 오류 문구에 값을 싣지 않는다 |

SPEC-AUTH-001의 계정 변수(값은 저장소에 넣지 않음, 설명과 빈 값은 `server/.env.example`):

| 이름 | 기본값 | 설명 |
|---|---|---|
| `AUTH_MODE` | `static` | `static`: `API_TOKEN` 하나, 사용자 `owner` 하나(지금과 같음). `accounts`: 사용자별 로그인과 SQLite 저장소 |
| `AUTH_SECRET` | 없음 | `accounts` 필수. 무작위 32바이트 이상의 base64. 저장된 Apple 토큰을 풀 때도 쓰므로 바꾸면 안 됨 |
| `KAKAO_NATIVE_APP_KEY`, `KAKAO_ADMIN_KEY`, `KAKAO_APP_ID` | 없음 | 카카오 로그인(그 밖에 `KAKAO_REST_API_KEY`도 필요), 탈퇴 때 연결 끊기, 계정 상태 알림 |
| `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY`, `APPLE_CLIENT_ID` | 없음 | Apple 로그인과 탈퇴 때 토큰 폐기, 서버 알림 |
| `GOOGLE_CLIENT_IDS` | 없음 | Google 로그인의 `aud` 목록(쉼표 구분: 서버 클라이언트 ID와 iOS 클라이언트 ID) |
| `FAKE_LOGIN` | 없음 | 연습 서버 전용 가짜 로그인 |
| `SOLAPI_API_KEY`, `SOLAPI_API_SECRET`, `SMS_FROM_NUMBER` | 없음 | 번호 확인 문자(솔라피). 실제 전화 `accounts` 서버는 셋 다 필수. 없으면 번호 확인 경로가 없음 |
| `FAKE_SMS` | 없음 | 연습 서버 전용. 문자를 보내지 않고 인증번호는 늘 000000 |
| `TERMS_VERSION`, `PRIVACY_VERSION` | 1 | 약관·개인정보 판. 바꾸면 모두 다시 동의 |
| `TRUST_PROXY` | 없음 | 요청 주소를 믿을 프록시의 IP·CIDR(쉼표 구분) |
| `ACCESS_TOKEN_TTL_SEC`, `REFRESH_IDLE_DAYS` | 1800, 90 | 접근 토큰 수명(초), 쓰지 않으면 로그인이 끝나는 날 수 |
| `AUTH_IP_PER_MINUTE`, `AUTH_REFRESH_PER_MINUTE` | 120, 10 | 주소당 분당 로그인·일회 값·갱신 시도(IPv6는 /64), 로그인당 분당 갱신 |
| `DATABASE_FILE` | `DATA_FILE` 옆 `kolbi.db` | 사용자·기록·사용량 데이터베이스(0600, 한 번에 서버 하나) |
| `USER_CONCURRENT_CALLS`, `USER_PENDING_SCHEDULED` | 1, 5 | 사용자별 동시 통화, 기다리는 예약 |
| `USER_*_PER_DAY` | 통화 10, 작업 30, 실행 20, 조회 30, 첨부 20, 메일 20, 웹 50, 요청 해석 200, 장소 100 | 사용자별 하루(서울 날짜) 한도(`USER_CALLS_PER_DAY`, `USER_TASK_CREATE_PER_DAY`, `USER_RUN_CREATE_PER_DAY`, `USER_LOOKUP_PER_DAY`, `USER_ATTACHMENT_PER_DAY`, `USER_MAIL_READ_PER_DAY`, `USER_WEB_PER_DAY`, `USER_INTAKE_PER_DAY`, `USER_PLACE_SEARCH_PER_DAY`) |

명령 `npm run move-records`(SPEC-AUTH-001): `static` 기록 파일에서 계정으로 옮길 수 있는 작업·실행·반복의 개수만 보여 준다. `-- --apply --user <계정 ID>`를 붙이면 옮기고 증거 파일도 복사한다.

앱 빌드 정의: `CALLMATE_SERVER_URL`, `CALLMATE_API_TOKEN` (`--dart-define`, `app/lib/core/config/app_settings.dart`). `app_settings.dart`는 `prefs.getString(...) ?? <기본값>` 형태로 읽으므로 설정 화면에 저장한 값이 우선한다. 저장값이 없으면 `apiToken`은 `String.fromEnvironment('CALLMATE_API_TOKEN')`을, `serverUrl`은 `AppSettings.defaultServerUrl`을 쓴다.

SPEC-AUTH-001의 `--dart-define`: `KOLBI_DEV_SETTINGS`(출시 빌드에서도 개발 설정), `KOLBI_FAKE_LOGIN`(개발 빌드의 가짜 로그인), `KOLBI_KAKAO_NATIVE_APP_KEY`(카카오 SDK 초기화. 돌아오는 주소 `kakao<키>://`용으로 iOS는 추적하지 않는 `ios/Flutter/Kakao.xcconfig`의 `KAKAO_NATIVE_APP_KEY`, Android는 Gradle 속성 `-PKOLBI_KAKAO_NATIVE_APP_KEY`도 필요). 출시 빌드는 `CALLMATE_SERVER_URL`(https만)만 쓰고 `CALLMATE_API_TOKEN`과 저장된 주소·토큰을 무시한다.

SPEC-INTG-001의 `--dart-define` 이름(값은 저장소에 넣지 않음): `KOLBI_GOOGLE_IOS_CLIENT_ID`(iOS OAuth 클라이언트 ID), `KOLBI_GOOGLE_SERVER_CLIENT_ID`(웹 클라이언트 ID, Android `serverClientId`), 둘 다 `google_calendar_adapter.dart`에서만 읽음. 값이 없으면 구글 캘린더 줄은 "이 빌드에는 Google 연결 설정이 없어요". `KOLBI_FAKE_CONNECTIONS=true`는 검토용 가짜 연결(릴리스 빌드에서는 꺼짐, `shell/connections.dart`에서만 읽음). 서버 환경 변수는 새로 생기지 않았다.

SPEC-INTG-002의 빌드 값(값은 저장소에 넣지 않음): `KOLBI_MS_CLIENT_ID`(Entra 앱 ID, 없으면 Outlook 두 항목은 "이 빌드에는 Microsoft 연결 설정이 없어요"), `KOLBI_MS_ANDROID_REDIRECT_URI`와 Gradle 속성 `KOLBI_MS_SIGNATURE_HASH`(Android), `KOLBI_GMAIL_ENABLED`·`KOLBI_OUTLOOK_ENABLED`(출시 빌드에서만 봄, 켜지 않으면 "준비 중").

## 외부 시스템

- **OpenAI**: 글 작업(Chat Completions `json_object`, `brain/models/openaiText.ts`, SPEC-SRV-001 전에는 `OpenAiBrain`), 실시간 음성 대화(Realtime WebSocket, `providers/realtimeBridge.ts`). 통화 모델은 SPEC-SRV-001에서도 OpenAI 실시간 그대로다.
- **Anthropic**(SPEC-SRV-001, 선택): `POST https://api.anthropic.com/v1/messages`, 머리 `x-api-key`·`anthropic-version`(고정값 `ANTHROPIC_VERSION`, `brain/models/anthropicText.ts`)·`content-type`. 응답 `content`에서 `type: "text"` 블록을 찾는다. `temperature` 등은 보내지 않는다.
- **Google Gemini**(SPEC-SRV-001, 선택): `POST https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent`, 키는 `x-goog-api-key` 머리에만(`?key=` 쿼리는 쓰지 않음), `brain/models/geminiText.ts`. 막힌 요청·글 없는 후보는 `empty_content`.
- **카카오 로컬**(SPEC-PLACE-001): 키워드 검색 `GET /v2/local/search/keyword.json`(`Authorization: KakaoAK <키>`, `size` 5, "근처"면 반경 2,000m·거리순). 검색어와 반올림한 좌표(소수 셋째 자리, 약 100m)만 보내고, 응답은 앱에 그대로 넘긴 뒤 서버에 저장·캐시·로그하지 않는다(카카오 답변 "실시간 호출로만 사용", 에픽 D-8). 쿼터는 키워드 검색 일 100,000건이며 사용자별 제한은 아직 없다. 실제 키로 한 번 확인하는 일은 소유자 확인으로 남았다.
- **Google Calendar API**(SPEC-INTG-001, 앱에서만): `https://www.googleapis.com/calendar/v3`의 `calendars/primary/events` 읽기·넣기, `Authorization: Bearer <기기 토큰>`, 10초 제한. 서버는 Google에 닿지 않는다
- **Gmail API**(SPEC-INTG-002, 앱에서만): `https://gmail.googleapis.com/gmail/v1/users/me`의 `messages` 목록과 `messages/{id}?format=full`(최대 5통), 범위 `gmail.readonly`, 10초 제한. 첨부는 받지 않는다
- **Microsoft Graph**(SPEC-INTG-002, 앱에서만): `https://graph.microsoft.com/v1.0`의 `/me/messages`(`$search`, 400이면 날짜 `$filter` 한 번), `/me/calendar/calendarView`, `/me/calendar/events`. 권한 `Mail.Read`·`Calendars.ReadWrite`(항목마다 따로), 요청마다 10초 제한. 서버는 Microsoft에 닿지 않는다
- **KAT Cloud**: 070 번호 발신, 상태 웹훅(`/kat/status`), 미디어 스트림(`/kat/media`), 웹훅 서명 검증(`providers/kat/webhook.ts`). 한국 IP에서만 접근 가능하다. 이전의 Twilio 연동은 커밋 a7b5244에서 KAT Cloud로 교체되었다.

## 테스트와 CI 현황

서버 테스트는 10개 파일, 182개이며 모두 통과한다(`npm test`, facb660에서 2026-11-21 측정). `npm run typecheck` 종료 코드 0.

- 서버: `architecture.test.ts`(모듈 경계), `shutdown.test.ts`, `domain/domain.test.ts`, `http/app.test.ts`(제공자 선언 라우트, `/v1/stream` 포함 통합 테스트), `services/callService.test.ts`, `store/taskStore.test.ts`, `brain/heuristicBrain.test.ts`, `brain/openaiBrain.test.ts`, `providers/realtimeBridge.test.ts`, `providers/kat/katProvider.test.ts`
- 앱: `test/approval_flow_test.dart`, `test/calls_controller_test.dart`, `test/unit_test.dart`, `test/support/fakes.dart` 등(이번 sync에서는 Flutter 테스트를 다시 실행하지 않았다)

실제 OpenAI·KAT 호출을 하는 테스트는 없다. 커버리지 도구가 설치되어 있지 않아 커버리지 수치는 미확인.

CI: `.github/workflows/label-sync.yml`만 있으며 빌드·테스트를 실행하는 CI는 없다.

## 코드로 확인된 제약

- 긴급·특수번호 112, 119, 113, 114, 117, 118, 122, 125, 182 발신 차단(`domain/phone.ts`의 규칙을 `CallService`가 작업 생성 시와 발신 직전에 강제). 차단 시 HTTP 400 `blocked_number`
- 종료 진행 중에는 신규 작업을 HTTP 503 `shutting_down`으로 거부(`services/callService.ts`)
- LLM이 검증하지 않은 휴리스틱 요약은 `result: "unverified"`, `source: "heuristic"`으로 기록하며 성공을 주장하지 않는다(`brain/heuristicBrain.ts`, `domain/types.ts`)
- KAT `timeLimit` = `MAX_CALL_DURATION_SEC`(기본 600) + 30, [10, 14400]으로 제한(`providers/kat/katProvider.ts`). 운영 주의 사항은 `docs/OPERATIONS.md`
- 승인 코멘트 최대 500자, 작업 `context` 최대 1000자, `callbackNumber` 최대 32자(`http/schemas.ts`)
- KAT 제공자 사용 시 `API_TOKEN` 필수(`AUTH_MODE=static`만, SPEC-AUTH-001), `CALL_PROVIDER=kat`이면 KAT·OpenAI 변수 6개 모두 필수(`config.ts`)
- `AUTH_MODE=static` 저장소는 단일 JSON 파일이다. SPEC-AUTH-001부터 `AUTH_MODE=accounts`는 SQLite 데이터베이스 하나(`DATABASE_FILE`)에 계정·로그인·사용량·기록을 둔다(서버 한 대 전용)
- (SPEC-AUTH-001) `accounts` + 실제 전화는 확인된 번호가 있어야 통화를 시작·예약한다(403 `phone_verification_required`). 회신 번호는 확인된 번호만 쓴다(400 `callback_not_verified`)
- (SPEC-AUTH-001) 서버는 토큰·인증번호·제공자 ID·이메일·전체 전화번호를 로그에 남기지 않는다
- 푸시 알림이 없어 앱이 연결된 동안에만 승인 요청을 받는다
- 받아쓰기는 기기 음성 인식만 쓰고 앱은 음성을 저장·업로드하지 않으며 서버로는 최종 문장만 `/v1/intake`로 보낸다(SPEC-ASSIST-001 REQ-004). 기기 안 인식을 쓸 수 없으면 OS 제공자(애플·구글)가 음성을 처리할 수 있고, Android에서는 speech_to_text가 알리지 않고 네트워크 인식기를 쓸 수 있어 첫 받아쓰기 전에 안내를 한 번 보인다(OD-2 Android 편차, 소유자 결정 2026-11-28). 권한 선언은 iOS `Info.plist`(`NSMicrophoneUsageDescription`, `NSSpeechRecognitionUsageDescription`), Android `AndroidManifest.xml`(`RECORD_AUDIO`, `android.speech.RecognitionService` 조회)
- 장소 검색 결과(이름·주소·번호·장소 ID)는 서버 저장소·이벤트·로그 어디에도 남지 않으며, `server/src/http/places.test.ts`의 증명 시험이 저장소 바이트, 이벤트 수, Fastify 로그 스트림을 붙잡아 확인한다. 응답은 `Cache-Control: no-store`. 제공자 오류는 원인 없는 `PlaceSearchError`로 감싸 502로 바꾸고 종류·상태 코드만 경고로 남긴다. `/v1/intake` 응답의 `placeQuery`도 응답에만 실리고 로그·저장소에 남지 않는다(SPEC-PLACE-001 REQ-004·REQ-024)
- 위치는 "근처" 부탁에서만 사전 안내(CMP-23) 뒤 묻고, 대략 위치(`LocationAccuracy.low`)를 10초 제한으로 한 번 읽어 그 검색 요청 하나에만 싣는다. 기기에 저장하지 않는다. 권한 선언은 iOS `NSLocationWhenInUseUsageDescription`("가까운 가게를 찾는 데만 써요. 콜비는 위치를 저장하지 않아요."), Android `ACCESS_COARSE_LOCATION`뿐이다(SPEC-PLACE-001 REQ-016~REQ-018)
- iOS 배포 빌드: geolocator_apple 2.4.3은 `BYPASS_PERMISSION_LOCATION_ALWAYS` 환경 변수가 `1`이 아니면 바이너리에 `requestAlwaysAuthorization` 호출을 남겨 App Store 제출 때 ITMS-90683("항상" 위치 목적 문구) 경고가 날 수 있다. 이 값은 SwiftPM 패키지 매니페스트가 읽는 환경 변수로만 먹고 xcconfig·`project.pbxproj` 빌드 설정으로는 닿지 않으며, 증분 빌드에서는 다시 컴파일되지 않는다(SPEC-PLACE-001 `design.md` D11, 실행으로 확인). 그래서 배포 빌드는 깨끗한 상태에서 `cd app && flutter clean && BYPASS_PERMISSION_LOCATION_ALWAYS=1 flutter build ipa`로 만들고, 만든 바이너리에서 `strings -a <Runner 바이너리> | grep -c requestAlwaysAuthorization`가 0인지 확인한다(README 「iOS 배포 빌드」). 자동화는 배포 파이프라인 작업으로 남았고, 첫 배포 빌드의 확인은 소유자 확인으로 남았다
- 반복 알림(SPEC-ROUTINE-001)은 푸시가 아니라 기기 로컬 알림이다. 서버는 정의만 두고(`/v1/routines`, `routines.json`, 10개 한도), 앱이 켤 때·목록이 바뀔 때·실시간 반복 이벤트·재연결 때 `kolbi_core` `alarmPlanFor`(반복 하나에 많아야 6개, 전체 60개 이하 — iOS 64개 한도 안. SPEC-SCHED-001부터 56개 이하, 나머지 8개 자리는 예약 전화 알림)로 계획을 만들고 예약을 통째로 바꾼다. 반복 쪽 바꾸기는 예약만 지우는 `cancelAllPendingNotifications()` 뒤 반복 계획과 마지막 예약 전화 알림 계획을 함께 다시 걸기라 이미 떠 있는 알림은 건드리지 않는다(`cancelAll()`·`cancel(id)`는 떠 있는 알림까지 지움, 플러그인 소스 확인). 예약 전화 알림(id 10000부터, 한 번 울림)은 아직 뜨지 않은 예약 항목만 id별로 지우고 다시 건다(`AlarmRanges`, SPEC-SCHED-001 sync 감사 1 M1) 시간대는 서울 고정이고 매월 29~31일은 짧은 달에 말일(OD-6)
- 알림 문구는 잠금 화면에 보여도 되는 것만: 제목 "{가린 제목} 시간이에요", 본문 "눌러서 바로 열고, 처리는 직접 해 주세요."(`reminderTextFor`, 금액 꼴과 숫자 4개 이상의 사슬을 지움, 비면 "반복 알림"). 주소·전화번호·금액은 넣지 않는다. Android 채널 `routine_deadline`("마감 알림", 기본 중요도)
- 누르면 여는 주소는 `https://` 사이트와 거절 목록에 없는 `scheme://` 앱 주소만(OD-5, 서버 `routines/openUrl.ts`와 `kolbi_core` `openUrlCheck`가 같은 29줄 표). 앱은 알림 내용(payload)의 주소를 쓰지 않고 늘 반복 목록의 값을 다시 검사해 연다. 목록이 2초 안에 확인되지 않거나, 지워졌거나, 멈춘 반복이면 열지 않고 반복 상세(T07)를 연다
- 서버 반복 모듈은 제목·주소를 로그에 쓰지 않는다. 로그 호출은 건너뛴 항목 수 `{skipped}`와 쓰기 실패 `{path, code}`뿐이고 기동 로그에는 개수 `routines`만 남는다(SPEC-ROUTINE-001 REQ-008)
- 알림 권한은 첫 반복을 저장할 때 목적 안내(CMP-23) 뒤 한 번만 OS에 묻고, 물었다는 사실은 `SharedPreferences` `routines.notificationAsked`에 둔다(다시 묻지 않음, `permission_handler`는 쓰지 않음). OS에서는 켜짐 여부만 읽는다(Android `areNotificationsEnabled`, iOS `checkPermissions().isEnabled`). 22.3.3에는 앱 알림 설정을 여는 API가 없어 안내 문장만 보인다
- Android: 부정확 알람(`AndroidScheduleMode.inexactAllowWhileIdle`)만 쓰고 정확한 알람 권한(`SCHEDULE_EXACT_ALARM`·`USE_EXACT_ALARM`)은 선언하지 않는다(OD-2). 정한 시각보다 늦게 올 수 있다(공식 문서상 대개 1시간 안). `AndroidManifest.xml`에 `RECEIVE_BOOT_COMPLETED`와 플러그인 수신기 둘(예약·재부팅), `build.gradle.kts`에 디슈가링(`desugar_jdk_libs` 2.1.4). `compileSdk`는 Flutter 기본 36 그대로
- Android debug 빌드는 지금 실패한다: 이 SPEC 전부터 있던 `permission_handler_android`가 `compileSdk` 37을 요구하는데 설치된 SDK는 35·36이다(SPEC-ROUTINE-001 M6에서 확인, 새 패키지 셋은 원인 아님). SDK 37 설치와 `permission_handler` 판 조정 가운데 고르는 일은 소유자 결정으로 남았다
- iOS: `AppDelegate.swift`의 `didFinishLaunchingWithOptions`에서 알림 센터 위임을 둔다(앱이 열려 있을 때의 표시·누름). UIScene 앱의 누름과 알림으로 켜짐, 기기 시간대가 서울이 아닐 때의 반복 시각은 소스로만 확인했다(실기기 확인 대기). `Info.plist`는 바꾸지 않았다
- 웹과 iOS·Android 밖의 플랫폼에서는 로컬 알림을 걸 수 없다(`unsupported`). 반복은 만들고 고칠 수 있고 "이 기기에서는 알림을 받을 수 없어요" 줄이 보인다
- 예약 전화(SPEC-SCHED-001)는 서버가 건다(15초마다 확인하는 `ScheduleRunner`, 늦은 창 10분, 1분~30일, 걸지 않은 예약 20개). 업무 저장소에 파일 잠금이 없어 `DATA_FILE` 하나에 서버 하나만 띄워야 한다(둘이면 같은 예약을 둘 다 검). 예약 업무는 재시작 뒤에도 남는다. 기기에는 거는 시각의 정보 알림만 건다(이른 8개, id 10000부터, 반복 알림과 따로 맞춤, 알림 권한은 묻지 않음)
- 기기 연락처(SPEC-SCHED-001 REQ-020~022): 번호 없는 사람 상대일 때만 앱의 허락 시트 뒤 OS 권한을 묻고, 연락처를 읽어 메모리에서 맞춘 뒤 버린다(저장·로그·전송 없음). 고른 번호 하나만 업무 만들기 요청에 실린다. 찾을 이름은 서버 AI의 `contactQueries`이고 기기 비교는 얕다(공백 빼고 소문자, 같음·포함). 권한 선언은 iOS `NSContactsUsageDescription`("전화할 분의 번호를 찾을 때만 써요. 연락처는 이 기기 밖으로 나가지 않아요."), Android `READ_CONTACTS`. iOS는 Swift 패키지 빌드라 `permission_handler_apple`이 `Info.plist` 키로 연락처 권한을 켠다(Xcode.app 빌드는 `PERMISSION_HANDLER_INFO_PLIST`가 필요할 수 있다는 패키지 주석, 실기기 확인 전). 웹은 연락처가 없어 번호를 묻는다
- 연결 서비스(SPEC-INTG-001): 기기 캘린더·Google 캘린더 일정은 기기 안에서만 읽는다. 밖으로 나가는 것은 새 업체 통화의 바쁜 구간 시작·끝뿐이다(`POST /v1/tasks` `busyTimes`, 걸 시각부터 14일, 30개, 제목 없음, `/v1/config` `features`의 `busy_times`가 있을 때만, 사람 상대·검토 모드·스위치 꺼짐이면 없음. 사람 상대는 대화의 계획 카드·[다시 걸기]에서도 `PlanDraft.targetKind`로 이어짐). 기기 캘린더는 "쓸 캘린더"로 고른 id만 `calendarIds`로 넘겨 읽고(처음 연결 때 기본값은 `readOnly`·`hidden`이 아닌 캘린더, 패키지에 "구독" 속성은 따로 없어 `readOnly`로 판단, `hidden`은 Android만 의미가 있음), 하나도 고르지 않으면 읽지 않는다. 서버는 모양만 400 `invalid_busy_times`로 거절하고 시계에 기대는 처리는 조용히 버리며, 구간은 업무 저장 파일에만 두고 끝나거나 지나면 `persist`에서 지운다. 로그는 `busyCount`만. Google은 `calendarList`를 부를 수 없는 범위라 `primary` 하나만 쓴다. 권한 선언은 iOS `NSCalendarsUsageDescription`·`NSCalendarsFullAccessUsageDescription`, Android `READ_CALENDAR`·`WRITE_CALENDAR`. Google URL 스킴은 소유자가 클라이언트 ID를 정한 뒤 넣는다. 웹은 기기 연락처·캘린더와 Google 캘린더가 없다
- 연결 서비스 2단계(SPEC-INTG-002): 대화에서 물을 때만 기기가 Gmail·Outlook 메일함을 검색하고, 고른 메일 최대 5통의 일부(통당 4,000자, 합 16,000자, 13자리 이상 숫자 가림)를 `POST /v1/mail/read`로 보낸다. 서버는 저장하지 않고 로그에 수치만 남긴다. 토큰은 기기에만 있다. 앱은 `features`에 `mail_read`가 있는 서버에만 `/v1/intake`의 `mailConnected`를 보낸다. 한계: 종일 항목은 24시간짜리 시각 일정으로 들어가고, 다음 해석용 요약 줄에서 한국어 도로명 주소는 지우지 않는다. 웹은 안내만 있다. 실제 계정·실기기로는 확인하지 않았다
- 부탁의 목적 판단과 대화 안 알아보기(SPEC-INTENT-001): 새 의존 없음. `/v1/config` `features`에 `intent`(늘)와 `lookup`(검색 경로나 `LOOKUP_PRACTICE_FAKE`가 있을 때)을 알린다. `/v1/intake`는 선택 맥락(`history`·`pending`·`tasks`)을 받아 `intent`·확신도·되묻기 등을 더해 돌려주고, `POST /v1/lookup`은 모델 내장 웹 검색 → 정리 두 단계로 답·후보·출처·안내·후속 칩을 돌려준다. 검색으로는 가린 한 문장과 `KR`·`Asia/Seoul`만 나간다. 출처는 제공자 인용 메타데이터의 `https` URL만, 후보 번호는 출처가 있고 번호 검사를 지난 것만. 서버 로그에는 문장·검색어·답·URL이 없다. 앱 제한 시간은 이 경로만 50초. 답 블록은 대화 기록 항목 `lookupAnswer`로 기기에 저장한다(카드 번호 가림, 출처 URL의 `utm_` 값 지움). 기기 낱말 규칙은 정확한 취소 9·걸기 2·끊기 3과 승인 안내만 남았다. 실제 모델 품질은 병합 전 소유자 `npm --prefix server run eval -- --live --task intent`로 확인한다. 기본 모델은 SPEC-SRV-002에서 `gpt-6-luna`로 바뀌었다(아래)
- 통화 중 지시·승인 중 문장·첨부 읽기(SPEC-SRV-002): 새 의존 없음. `/v1/config` `features`에 `call_guidance`·`approval_reply`(늘)와 `attachment_read`(비전 경로나 `ATTACHMENT_PRACTICE_FAKE`가 있을 때)를 알린다. 통화 중 지시 `POST /v1/tasks/:id/guidance`는 가린 글(1~300자, 세션마다 5개)을 Realtime 세션에 `conversation.item.create`(system)로만 넣고 응답을 새로 만들게 하지 않는다(`response.create` 없음). 승인·거절·끊기는 하지 않는다. 첨부 읽기는 기기 저장 → 처음 한 번 동의 시트("내 정보"의 "AI가 사진·PDF 읽기" 스위치) → `POST /v1/attachments/read`(그림 4개·PDF 1개, 그림 4MB·PDF 10MB·합 12MB, 앞 바이트로 형식 판정, 정지 GIF만, 경로 본문 한도 18MB) 순서다. 첨부 원본은 서버에 저장되지 않고 제공자 요청 본문으로만 나간다(파일 API 없음). 읽은 요약은 기기 대화 기록 `attachmentReading`으로 저장하며(번호·카드 번호 가림), 서버 로그에는 `op`·제공자·모델·시간·개수·바이트·결과만 남는다. 첨부에서 읽은 번호(`phoneSource: "attachment"`)는 자동 진행 조건이 아니며, 첨부 흐름에서는 카운트다운·장소 자동 고르기가 없다. 승인 카드 위 문장은 정해진 승인 말·취소·끊기만 기기에서 처리하고 나머지는 서버 `approval_reply`로 판단하되, 돈 종류·금액·개인 정보 승인과 확신도 기준(승인 0.85, 거절 0.8)은 기기 관문(`approvalReplyActionFor`)이 정한다. 기본 모델은 `gpt-6-luna`·`gpt-realtime-2.1`이며 품질은 병합 전 소유자 `--live --task intent`·`--live --task vision`과 KAT 실제 통화 한 번으로 확인한다
- AI 지시문 파일과 고정 안전 규칙(SPEC-PROMPT-001): 새 의존 없음. 모델 지시문의 튜닝 부분은 `server/prompts/*.md` 14개이고 기동 때 한 번 읽어 검증한다(틀리면 exit 1, 기동 로그 "Prompts loaded"에 파일별 `<id>@<version>#<hash8>`와 `fixed8`·`set8`). 안전 규칙·출력 계약·Realtime 도구 정의는 코드(`brain/promptSafety.ts`, `domain/realtimeTools.ts`)에 고정되어 늘 맨 뒤에 붙는다. `/v1`은 업무 `plan.doneWhen` 선택 필드만 더했고, 업무 내부 필드 `promptTags`·`openingLineReplaced`는 `publicTask`가 내보내지 않는다. 평가에 `--prompts`·`--compare`·`--check-prompts`·`--offline --recorded`와 작업 `plan`·`call`(텍스트 모델 통화 시뮬레이션, `SIM_VERSION` 3, grader 4)을 더했다. 앱은 바뀌지 않았다.
- 대화 중심 비서 3단계(SPEC-CHAT-003): 새 의존 없음. 서버는 요약 결과에 선택 필드 `nextActions`(최대 3개, 종류 `add_calendar`·`call_again`·`call_again_changed`·`set_reminder`·`share_result`·`open_map`)를 더하고 `/v1/config` `features`에 `next_actions`를 알린다. 요약 모델이 같은 호출에서 고르고 `domain/nextActions.ts`가 항목마다 검사해 틀린 항목만 버린다(`set_reminder`는 반복 일정이 있어야 함). 규칙 해석기(키 없음)는 내지 않아 앱은 구조 대체 칩만 보인다. 로그는 종류별 개수만. 앱은 결과 글을 읽어 칩을 고르지 않으며(`architecture_test`가 `follow_up_chips.dart`·`task_result_block.dart`의 글 규칙을 막음), 낱말표 셋(`chat_commands.dart`·`chat_approval.dart`·`reminder_intent.dart`)은 바뀌지 않았다. 공유 글은 하이픈 있는 전화번호 꼴만 가린다(하이픈 없는 번호는 남는 위험). 하단 시트는 모두 루트 Navigator(`useRootNavigator: true`)로 열고, 루트 화면이 대화 칸을 가리면 `RootCoverObserver`·`isRouteShown`으로 카운트다운·말 승인 타이머·장소 자동 고르기를 멈춘다. 대화 칸은 앱의 첫 화면이라 안드로이드 시스템 뒤로는 앱을 배경으로 보낸다(기기 확인 전)
- 전화 거는 방식(SPEC-AUTOPILOT-001): `SharedPreferences` 키 `callStartMode`(`auto` | `confirm`). 값이 없으면 `auto`로 읽고 저장하지 않으며(사용자가 고를 때만 저장), 모르는 값은 `confirm`으로 읽는다. 새 패키지 의존은 없고 서버·`/v1`도 바뀌지 않았다
- 자동 진행의 카운트다운은 5초(`autoDialCountdown`)이며 화면이 끝나기 전에 사라지면 아무것도 만들지 않는다. 화면 낭독기(`MediaQuery.accessibleNavigationOf`)가 켜져 있으면 세지 않고, 앱이 `resumed` 밖으로 가면 멈춘 뒤 다시 세지 않는다
- 대화 중심 비서(SPEC-CHAT-001): SCR-A02 화면을 지우고 카운트다운을 대화 카드로 옮겼다. 규칙은 같다(5초, 0초 전에는 만들지 않음, 화면 낭독기·앱 벗어남이면 멈춤). 더해서 입력칸에 글을 쓰거나 마이크를 누르거나 다른 창이 카드를 덮으면 멈추고, 멈춘 뒤에는 "걸어"·[지금 걸기]로만 이어 간다. 대화에서 만드는 작업은 모두 `startCallFromChat` 하나를 지나며(신뢰 안내 확인, 카드마다 한 요청, 저절로 다시 보내지 않음), 응답이 없거나 20초를 넘긴 실패(`network`)는 "전화가 걸렸을 수도 있어요" 안내와 작업 목록 한 번 새로 읽기만 한다
- 대화 기록(SPEC-CHAT-001): 저장 항목은 스키마 버전 1의 JSON 꼴(`createdAt`은 UTC)이지만 이 SPEC의 저장소는 앱 메모리(`MemoryConversationStore`)뿐이라 앱을 다시 켜면 비어 있다. 기기 저장·지우기·보존 기간은 SPEC-CHAT-004. 대기 카드에 대한 글·음성 명령인지는 기기 안 고정 규칙표(`chatCommandFor`)로 판단하며, 명령이 아닌 문장만 새 부탁으로 `/v1/intake`에 보낸다. 새 패키지 의존은 없고 서버·`/v1`도 바뀌지 않았다
- 대화 기록 기기 저장(SPEC-CHAT-004): 기존 `SharedPreferences`에 기기 사용자 ID(`localProfileId`, 32자 16진)마다 레코드 하나(키 `chatHistory.<localProfileId>`, 값 `{schemaVersion: 1, profileId, entries}` JSON)를 둔다. 웹에서는 `localStorage`의 `flutter.chatHistory.*`이며 어디서든 암호화하지 않는다(OD-2, Phase 0 계정 때 다시). 저장하기 전에만 13자리 이상 숫자(구분 기호·전각 숫자 포함, 상한 없음)를 `••••`로 가리고(`maskForStorage`, 서버로 가는 요청은 가리지 않음), 가린 뒤 문자열마다 2,000자(코드 포인트)로 자르며, 레코드는 항목 1,000개·256KB(UTF-8)를 넘으면 오래된 것부터 버린다. 깨진 레코드는 빈 대화로 읽고 다음 쓰기에 버전 1로 다시 쓰며, 높은 버전 레코드는 숨기고 덮어쓰지 않는다(그동안 새 대화는 메모리에만, 모두 지우기로만 풀림). 보존 기간은 `SharedPreferences` 키 `chatRetention`(`7d` | `30d` | `90d` | `forever`, 값이 없거나 모르면 30일, 사용자가 고를 때만 저장)이고 날짜 경계는 서울 시각(`chatDayOf`)이다. 앱 시작(첫 프레임 뒤 `startChatHistory`), 비서 열기, 보존 기간 바꾸기 때 지난 항목을 지운다. 새 패키지 의존은 없고 서버·`/v1`도 바뀌지 않았다
- 대화 안 승인(SPEC-CHAT-002): 서버·`/v1`·의존은 바뀌지 않았다. 기존 작업 스냅숏의 `transcript`·`approvals`와 기존 `decide`·`cancel`만 쓴다. 승인 규칙은 `kolbi_core` `chat/chat_approval.dart`의 순수 함수다: 대기열(초점 → 요청 시각 → 만료 시각 → 작업 ID), 승인 말 규칙(선택 동의 접두 + 승인 줄기 + 선택 공손 꼬리, 문장 전체 일치, 물음표가 있으면 승인하지 않음), 말 승인 조건(대화 승인 하나, 머리 승인이 비서 화면·앱 앞에서 2초 보임, 보내는 중 아님, 입력 시작 때의 머리와 같음), 금액 읽기(확신할 때만 값). 대화 카드의 "부탁할 일"·조건 읽기 표시는 `maskCardNumbersForDisplay`로 가리고(전화번호·날짜 꼴 조각을 뺀 13자리 이상) 서버로는 원문을 보낸다(OD-9 (A)). 저장 가리기 정규식의 구분 기호에 밑줄을 더했다(OD-10 (B)). 새 요약 틀 넷(`approvalApproved`·`approvalRejected`·`approvalExpired`·`hungUp`)은 옛 앱이 읽지 못해 버린다(SPEC-CHAT-004의 모르는 종류 건너뛰기). 동작 단추가 있는 `SnackBar`는 현재 Flutter에서 저절로 닫히지 않으므로 띠는 승인 ID별 컨트롤러로 닫는다
- 서버 고도화 1단계(SPEC-SRV-001): 새 패키지 없음. 글 작업 다섯(`intake`·`plan`·`summarize`·`entities`·`relevance`)을 `ModelRouter`가 경로 차례로 부르고, 실패는 종류(`timeout`·`http_status`·`invalid_json`·`schema_mismatch`·`empty_content`·`network`)만 로그에 남긴다(요청·응답 글과 키는 남기지 않음, `.moai/state/verify/SPEC-SRV-001/final/key-logging-grep.txt` 0건). `POST /v1/tasks`의 `Idempotency-Key`는 업무에 내부 필드(키·본문 지문)로 저장되어 재시작 뒤에도 24시간 지키고 응답에는 나가지 않는다. `/v1/config`에 `mode`(`live`·`practice`)와 `features` 목록이 더해져 앱은 목록에 있는 기능만 켠다. 커버리지 도구는 여전히 없다(새 의존 금지로 `@vitest/coverage-v8`을 더하지 않음)
- 대화 화면 디자인(SPEC-CHAT-005): 서버·`/v1`은 바뀌지 않았다. 새 의존은 위 표의 셋이다(`architecture_test.dart`가 고르기 패키지와 `path_provider`의 가져오기 경계, 플랫폼 문구와 Android 권한 빼는 줄을 지킴). 첨부는 기기 안에만 있다: 파일은 앱 캐시 폴더(백업 안 됨, OS가 비울 수 있음), 기록에는 저장 종류 `userAttachment`(스키마 1, 메타데이터만)만 남고 서버로 보내지 않는다(AI 읽기는 SPEC-SRV-002). Android 매니페스트는 `CAMERA`·`READ_MEDIA_IMAGES`·`READ_MEDIA_VIDEO`·`READ_EXTERNAL_STORAGE`를 `tools:node="remove"`로 빼고, iOS `Info.plist`에 `NSPhotoLibraryUsageDescription`·`NSCameraUsageDescription`을 더했다. 칩은 소유자 원칙(2026-12-01, AI가 잘하는 개체 추출은 AI 모델에 맡김)에 따라 기기 안 규칙 찾기 없이 구조화 개체 구간(`ChatEntity`)으로만 그린다. `flutter build apk`는 위의 compileSdk 37 문제로 여전히 실패한다
- 연습 서버 판단은 SPEC-SRV-001부터 `/v1/config`의 `mode`가 있으면 `mode == "practice"`, 없는 옛 서버면 `provider == "simulated"`이고 `realCalls`가 거짓일 때다(`kolbi_core` `isPracticeServer`, `ServerInfo.mode`·`provider`). 연습 서버에서는 대상·번호가 정해진 부탁만 자동 진행하고 장소 자동 고르기는 끈다. `provider`가 없는 옛 서버·읽기 실패·시간 초과는 "모름"이며 자동 고르기를 하지 않는다. 비서는 휴리스틱 해석일 때만 서버 정보를 최대 2초 기다린다
- iOS 플러그인은 SwiftPM으로 받는다(CocoaPods `Podfile` 없음). speech_to_text가 SwiftPM 원격 의존 `CwlCatchException` 2.2.1을 끌어와 `flutter build ios`가 `Runner.xcworkspace`·`project.xcworkspace`의 `xcshareddata/swiftpm/Package.resolved`를 만든다(아직 커밋하지 않음)

## 알려진 문서 불일치

- (해소) SPEC-SRV-001의 새 변수 이름(`ANTHROPIC_API_KEY`, `GEMINI_API_KEY`, `AI_ROUTE_*`, `AI_TIMEOUT_*_MS`)은 `28ef9cc`에서 `server/.env.example`에 들어갔고, SPEC-SCHED-001의 `SCHEDULER_ENABLED`도 주석으로 들어갔다.
- `server/.env.example`에 `DATA_FILE`, `SIMULATION_SPEED`가 빠져 있다. 두 변수 모두 `config.ts`가 읽는다. `KAT_API_BASE_URL`은 예시 파일에 주석 처리(`#`)된 상태로 들어 있다.
- `README.md`의 기술 스택 줄은 "Flutter (iOS · Android)"로 web을 빠뜨렸지만, 같은 README가 `CORS_ORIGINS` 설정과 `flutter run -d chrome --web-port`를 이용한 web 실행 방법을 안내하며 `app/web/` 타깃도 존재한다.
- `docs/`의 8개 문서 중 현재 코드를 설명하는 것은 `ARCHITECTURE.md`, `IMPLEMENTATION_BASELINE.md`뿐이다. `01`~`05`와 `PRODUCT_ROADMAP.md`는 대부분 구현되지 않은 제안이다. 예외로 `01_REVIEW_AND_IMPLEMENTATION_PLAN.md`(「A1 | 승인 코멘트와 서버 정책」, 「Phase A1: 승인 코멘트」)와 `03_CURSOR_IMPLEMENTATION_REQUEST.md`(「Step A1 — 승인 코멘트」)가 정의한 Step A1은 구현되었다(`IMPLEMENTATION_BASELINE.md`에 "Step A1 완료 (2026-11-20)", `http/schemas.ts`의 `MAX_APPROVAL_COMMENT_CHARS`=500, 커밋 a7b5244).
- KAT + OpenAI Realtime 실제 통화 경로는 환경 의존적이며 실운영 검증 사실은 확인되지 않았다.

## 목표 기술 방향(미구현)

소유자가 허브 인증·라우팅에 쓰겠다고 밝힌 표준이다. 아래 다섯 가지 모두 `server/package.json`, `app/pubspec.yaml`, `server/src`, `app/lib`에 나오지 않는다(의존성·코드에 없음).

| 표준 | 설명 |
|---|---|
| A2A | 에이전트 간 통신 프로토콜(Agent2Agent) |
| MCP | Model Context Protocol. 모델과 외부 도구·데이터를 잇는 프로토콜 |
| OAuth | 권한 위임 표준(OAuth 2.0) |
| JWT | JSON Web Token. 서명된 토큰 형식 |
| Ory Hydra | OAuth 2.0 / OpenID Connect 서버 |

SPEC-AUTH-001(2026-12-26)부터 콜비 앱 사용자의 계정은 있다: 카카오·Apple·Google ID 토큰(JWT)을 `jose`로 확인하고, 서버가 주는 토큰은 저장소에 해시만 두는 무작위 토큰이다. `Principal`에 `tenantId`·`appId`가 있으나 지금은 하나씩만 쓴다. 허브용 A2A·MCP·자체 OAuth 서버·Ory Hydra는 여전히 없고, 어떻게 조합할지는 미확인이다.

---

Generated by /moai project on 2026-11-20; based on repository state at commit c95953f. Updated by /moai sync on 2026-11-27 for SPEC-FOLLOWUP-001 (share_plus; state at 8ad8239). Updated by /moai sync on 2026-11-27 for SPEC-DESIGN-001 (Pretendard font asset; state at 5ee6eef). Updated by /moai sync on 2026-11-28 for SPEC-ASSIST-001 (speech_to_text, permission_handler; state at 477dac5). Updated by /moai sync on 2026-11-28 for SPEC-PLACE-001 (geolocator, KAKAO_REST_API_KEY, iOS release build procedure; state at 2d84a91). Updated by /moai sync on 2026-11-29 for SPEC-ROUTINE-001 (flutter_local_notifications, timezone, url_launcher, ROUTINES_FILE, Android desugaring and boot receivers; state at 36d8f33). Updated by /moai sync on 2026-11-29 for SPEC-AUTOPILOT-001 (callStartMode key, countdown and practice-server rules, no new dependencies; state at 6aa880d). Updated by /moai sync on 2026-11-29 for SPEC-CHAT-001 (chat countdown rules, in-memory conversation store, no new dependencies; state at 6edb151). Updated by /moai sync on 2026-11-30 for SPEC-CHAT-004 (chat history on device via shared_preferences, chatRetention key, masking and caps, no new dependencies; state at 1d0e01f). Updated by /moai sync on 2026-11-30 for SPEC-CHAT-002 (in-chat approval rules, display masking, underscore separator, no new dependencies; state at 8026b9e). Updated by /moai sync on 2026-12-01 for SPEC-CHAT-005 (image_picker, file_picker, path_provider; attachment storage; state at c56319d). Updated by /moai sync on 2026-12-02 for SPEC-SRV-001 (no new packages; OpenAI, Anthropic and Gemini text models via fetch; AI_ROUTE_* and AI_TIMEOUT_* env names; eval script; state at 3d60b6c). Updated by /moai sync on 2026-12-02 for SPEC-SCHED-001 (flutter_contacts 2.6.0; SCHEDULER_ENABLED env name; scheduled calls run on the server, one server per DATA_FILE; contacts stay on the device; routine alarm cap 56; state at d069bc2). Updated by /moai sync on 2026-12-03 for SPEC-INTG-001 (device_calendar_plus 0.12.0, google_sign_in 7.2.0; KOLBI_GOOGLE_IOS_CLIENT_ID, KOLBI_GOOGLE_SERVER_CLIENT_ID, KOLBI_FAKE_CONNECTIONS dart-define names; features busy_times; calendar data stays on the device, tokens on the device only; state at 70cee21). Updated by /moai sync on 2026-12-03 for SPEC-CHAT-003 (features next_actions, no new dependency; state at 0be63fb). Updated by /moai sync on 2026-12-04 for SPEC-INTENT-001 (features intent and lookup, AI_ROUTE_LOOKUP, AI_TIMEOUT_LOOKUP_MS, LOOKUP_DAILY_LIMIT, LOOKUP_PRACTICE_FAKE, no new dependency; state at 2b59266). Updated by /moai sync on 2026-12-05 for SPEC-SRV-002 (features call_guidance, approval_reply, attachment_read; OPENAI_REASONING_EFFORT, AI_ROUTE_VISION, ATTACHMENT_DAILY_LIMIT, ATTACHMENT_PRACTICE_FAKE; default models gpt-6-luna and gpt-realtime-2.1; no new dependency; state at f1347c3). Updated by /moai sync on 2026-12-05 for SPEC-PROMPT-001 (server/prompts tuning files, fixed safety block, PROMPTS_DIR, plan.doneWhen, eval --prompts/--compare/--check-prompts/--offline --recorded and tasks plan and call; no new dependency; state at 0da8322). Updated by /moai sync on 2026-12-16 for SPEC-INTG-002 (msal_auth, iOS 16, AI_ROUTE_MAIL, MAIL_READ_DAILY_LIMIT, Gmail API and Microsoft Graph from the device; state at f8b5894). Updated by /moai sync on 2026-12-26 for SPEC-AUTH-001 (jose, node:sqlite and Node 22.13/24.15, flutter_secure_storage, kakao_flutter_sdk_user, sign_in_with_apple, AUTH_MODE and account variables, move-records, release build defines; state at 1d29e70).
