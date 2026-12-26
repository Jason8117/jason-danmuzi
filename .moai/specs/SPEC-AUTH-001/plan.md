# SPEC-AUTH-001 실행 계획

판 0.2.1(2026-12-17). 우선순위와 순서만 적고 시간은 예측하지 않는다.

## §A Context

### §A.0 PR 나누기와 병합 순서

| PR | 내용 | 이것만 병합됐을 때 |
|---|---|---|
| ⓪ 인증 우회 막기 | `app.ts`의 판단 기준을 라우터가 고른 경로로. PR #27로 main에 병합됨(`be59d91`, 2026-12-16) | 지금과 같고 우회만 막힘. 다른 PR과 상관없이 바로 병합할 수 있음 |
| ① 사용자별 분리(서버) | `Principal`, 주인 칸, 서비스의 `userId` 인자, 이벤트, 멱등 키, 지난 기록 찾기, `publicRoutine`, 사용자별 한도 틀, 두 사용자 시험 | 방식은 `static` 하나. 사용자가 `owner`뿐이라 응답이 같음 |
| ②a 저장소 | SQLite 저장소, 하루 사용량 저장, 한 서버만 쓰는 잠금, 옮기기 명령 | 켜는 설정이 없어 쓰이지 않음. 시험으로만 돎. `accounts`는 여전히 시작 거부 |
| ②b 로그인·토큰 | 제공자 검증, 토큰, 공개 경로, 계정 조회·동의, 로그아웃, 가짜 로그인 | 기본이 `static`이라 지금과 같음. `accounts`는 **연습 통화에서만** 켜짐(그 PR 시점. ④부터 문자 업체가 있으면 실제 통화도). 탈퇴가 아직 없어 실제 사용자를 받지 않음 |
| ②c 탈퇴·제공자 알림 | 탈퇴 단계, 저장 계층의 거부, 폐기와 재시도, Apple·카카오 알림, 끊기 실패 처리, 동의 없는 계정 지우기, 탈퇴를 다른 휴대폰에 알리는 응답 | `accounts` 연습 서버에 탈퇴가 더해짐. `static`은 그대로 |
| ③ 앱 | `AuthTokenProvider`, 보안 저장소, 소개·로그인·계정 화면, 기기 자료 정리, 출시 빌드 숨기기, 문구 | 개발 빌드는 `static` 서버에 지금처럼 붙음. 출시 빌드는 `accounts` 서버가 있어야 함. 서버가 번호 확인 기능을 알리지 않으므로 그 단계는 건너뜀 |
| ④ 휴대폰 번호 | 문자 포트·업체 어댑터, 번호 확인 화면, 실제 전화 막기 | 서버가 번호 확인 기능을 알리고 앱에 그 단계가 보임. `accounts`의 실제 전화에 번호 확인이 필요해지고, `accounts` + 실제 통화는 문자 업체 설정이 있어야 시작함. `static`은 그대로 |

⓪ → ① → ②a → ②b → ②c → ③ → ④로 병합한다. 앞에서부터 어디까지 병합해도 깨지지 않는다(design §12). ④ 전에는 실제 통화 제공자와 `accounts`를 함께 켜면 시작을 거부한다(번호 확인이 없기 때문). ④가 이 거부를 걷어 내고 대신 `accounts` + 실제 통화인데 문자 업체 설정이 없으면 시작을 거부한다(번호를 확인할 길이 없음). 또 `config.ts`의 "`kat`이면 `API_TOKEN` 필수"를 `static`에만 남긴다. 두 조건이 함께 남으면 `accounts` + `kat`은 켤 수 없다.

③이 커서 검토가 어려우면 ③a(토큰·화면)와 ③b(출시 빌드·문구)로 나눈다.

### §A.1 서버 확인 방법

- 소유자의 8787 서버를 건드리지 않는다. `server/.env`를 읽거나 출력하지 않는다.
- 연습 서버: `env -i PATH="$PATH" HOME="$HOME" PORT=<8787이 아닌 빈 포트> CALL_PROVIDER=simulated AUTH_MODE=accounts AUTH_SECRET="$(openssl rand -base64 32)" FAKE_LOGIN=true DATABASE_FILE=<scratch 경로> npx tsx src/index.ts`.
- 시험은 포트를 열지 않는 `app.inject`·`injectWS`로 한다.

### §A.2 결정 기본값

spec §5의 권장값으로 썼다. 소유자가 다른 값을 고르면 "바뀌는 곳" 칸의 REQ·AC·절을 고친 뒤 실행한다.

### §A.3 새 설정 이름(값은 저장소에 넣지 않음)

- 서버: `AUTH_MODE`, `DATABASE_FILE`, `AUTH_SECRET`(HMAC·Apple 갱신 토큰 암호화. base64로 적은 32바이트 이상의 무작위 값, `accounts`에서 없거나 짧으면 시작 거부), `KAKAO_NATIVE_APP_KEY`, `KAKAO_REST_API_KEY`(알림의 `aud` 확인), `KAKAO_ADMIN_KEY`, `KAKAO_APP_ID`, `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY`, `APPLE_CLIENT_ID`, `GOOGLE_CLIENT_IDS`, 문자 업체 키(솔라피: `SOLAPI_API_KEY`, `SOLAPI_API_SECRET`, `SMS_FROM_NUMBER`), `TRUST_PROXY`, `FAKE_LOGIN`, `FAKE_SMS`, `TERMS_VERSION`·`PRIVACY_VERSION`(동의 판), design §5의 `USER_*`(`USER_TASK_CREATE_PER_DAY`, `USER_RUN_CREATE_PER_DAY` 포함).
- 앱 빌드 값: `CALLMATE_SERVER_URL`(있음), `KOLBI_KAKAO_NATIVE_APP_KEY`, `KOLBI_GOOGLE_*`(있음), `KOLBI_FAKE_LOGIN`, `KOLBI_DEV_SETTINGS`.

### §A.4 소유자가 할 외부 등록

시험은 이 등록 없이 모두 돈다. 실제 로그인과 출시에 필요하다.

| 순서 | 어디 | 할 일 | 막는 것 |
|---|---|---|---|
| 1 | Apple Developer | App ID `com.callmate.callmate`에 Sign in with Apple 켜기, 키(.p8) 만들기, 서버 알림 주소 넣기 | iPhone 로그인, 탈퇴 때 폐기 |
| 2 | 카카오 디벨로퍼스 | 앱 만들기, iOS 번들 ID·Android 패키지와 키 해시, 카카오 로그인·OpenID Connect 켜기, **계정 상태 변경 웹훅** 주소 넣기(연결 해제 웹훅은 비워 둠). 보낸 알림이 계속 실패하면 카카오가 웹훅을 끌 수 있어 상태를 가끔 확인 | 카카오 로그인 |
| 3 | Google Cloud(INTG-001 프로젝트) | 로그인은 기본 범위(`openid`)만. 동의 화면 이름 "콜비"·로고·도메인, 게시 상태 "프로덕션", 출시 서명의 SHA-1 등록 | Google 로그인 |
| 4 | 문자 업체 | 계약, 발신번호 등록, API 키. 어댑터는 솔라피로 만들었고 계약 전이라 실제 문자는 미확인 | PR④의 실제 문자 |
| 5 | 출시 서버 | Node 24.15 이상, HTTPS 주소, 사라지지 않는 디스크와 백업, 옛 서버를 끈 뒤 새 서버를 켜는 배포 | `accounts` 운영(REL-001과 함께) |
| 6 | Google Play Console | 탈퇴 안내 웹 주소와 데이터 보안 양식의 삭제 항목 | Android 출시(REL-001) |
| 7 | Google 앱 검증, Microsoft 게시자 확인 | INTG-002 OD-4에서 넘어온 신청. 메일·캘린더 연결을 켤 때 필요. 로그인과는 별개 | 메일·캘린더 공개 |
| 8 | 법률 검토 | 탈퇴 뒤 남겨야 하는 기록, 동의 문구, 통화 상대 정보. **만 14세 이상을 직접 확인만으로 받아도 되는지(OD-13)**, 거짓으로 확인한 것을 알게 됐을 때 할 일, 탈퇴 뒤 남기는 값(하루의 익명 값, 90일의 토큰 해시, design §7)의 성격, 카카오 연결 끊기를 탈퇴로 볼 때의 안내(OD-9) | 출시(REL-001) |

6의 웹 페이지에 적을 것: 앱 이름 콜비, 앱 안의 탈퇴 길(나 → 계정 → 탈퇴하기), 앱을 지운 사람이 요청하는 방법, 지우는 자료와 남는 자료(design §7).

## §B Known Issues

- 인증 우회(research §2)는 PR⓪으로 `main`에서 막혔다(`be59d91`). 그 전부터 켜져 있던 서버는 다시 켜야 적용된다.
- `createOnce`·`fireScheduled`·`create`는 중간에 기다리면 안 된다(@MX:WARN). 한도 검사와 번호 확인 검사를 동기로 한다.
- `summarize`는 AI를 기다린 뒤 처음에 잡은 작업을 다시 확인하지 않고 저장한다. `evidence.addText`는 지운 폴더를 다시 만든다. 탈퇴가 되돌려지는 길이므로 저장 계층에서 막는다(design §7.1).
- 서버 시험 파일은 `tsconfig.json`의 형 검사에서 빠져 있다. 시험에서 빠뜨린 `userId`는 실행해야 드러난다.
- 기기 대화 기록의 `clear()`와 `purgeOtherProfiles()`는 다른 프로필까지 지운다. 계정별 보관과 맞지 않아 고친다(design §9.4).
- 저장소는 살아 있는 객체를 돌려준다. 사본을 돌려주게 바꾸면 통화 중 갱신이 사라진다.
- `routineStore`의 zod 모양은 모르는 칸을 버린다. 주인 칸을 모양에 먼저 더한다.
- 반복 알림·실행·작업의 저장 모양에 칸을 더해도 예전 서버가 읽을 수 있어야 한다(되돌리기).
- 서버 시험은 드물게 흔들린 기록이 있다(재현 못 함). 새 실패와 구분해 적는다.
- 앱 전체가 `dart format`에 맞지 않는다. 고친 파일만 서식한다.
- `google_sign_in`의 `initialize`는 한 번만 부를 수 있다(design §9.6).

## §C Pre-flight

```bash
git rev-parse --short HEAD && git status --short
node -v
npm --prefix server test && npm --prefix server run typecheck
(cd app && flutter analyze && flutter test)
(cd packages/kolbi_core && flutter test)
```

실행 전에 문서로 다시 확인할 것:

1. 실제 카카오 ID 토큰의 `aud`가 네이티브 앱 키인지 REST API 키인지(소유자 등록 뒤 실제 토큰으로).
2. iOS에서 Google ID 토큰의 `aud`가 서버 클라이언트 ID인지 iOS 클라이언트 ID인지.
3. 카카오 iOS·Android 설정(주소 스킴, 키 해시)과 MSAL·Google 주소 스킴의 충돌 여부.
4. `flutter_secure_storage`의 iOS Keychain 설정과 MSAL Keychain 묶음(`Runner.entitlements`)이 함께 되는가.
5. 문자 업체의 발신번호 등록 조건과 최신 단가.

## §D Constraints

- 바꾸지 않는 것: `server/prompts/**`, `server/src/brain/**`의 지시문과 모델 경로, 에이전트 등록부, `app/lib/features/connections/mail/**`의 동작, 앱 식별자.
- 새 의존성은 design §10의 넷뿐이다.
- 비밀 값·토큰을 커밋하지 않는다. Apple 키와 관리자 키는 서버 환경 값으로만 받는다.

판정식:

```bash
# PR①: static 응답 회귀
npm --prefix server test                                        # 서비스 직접 호출 시험은 userId 인자만. 기대값 예외는 AC-014 a의 넷
git diff <base> -- server/src/agentWiring.test.ts server/src/agent/runService.test.ts server/src/routines/routineService.test.ts server/src/http/runs.test.ts
git diff --stat <base> -- server/prompts server/eval            # 0줄
# 전체 조회를 부르는 곳
grep -rn "listAll()" server/src --include='*.ts' | grep -v test # architecture.test.ts 허용 목록과 같음
# PR②b: 제공자 접근 토큰을 다루지 않음
grep -rn "kakaoAccessToken\|googleAccessToken" server/src       # 0줄
# PR③: 토큰을 평문 저장소에 쓰지 않음
grep -rn "setString" app/lib | grep -i "token"                  # 기존 app_settings.dart(개발 설정) 1줄만
grep -rn "서버 주소\|API 토큰" app/lib packages/*/lib            # 개발 설정 화면과 개발 빌드 문구만
# PR③: 출시 결과물에 가짜 로그인이 없음(AC-023 e). Android arm64 기준
(cd app && flutter build apk --release --dart-define=KOLBI_FAKE_LOGIN=true)
unzip -p app/build/app/outputs/flutter-apk/app-release.apk lib/arm64-v8a/libapp.so | grep -a -c "kolbi-fake-login"   # 0
(cd app && flutter build apk --debug --dart-define=KOLBI_FAKE_LOGIN=true)
unzip -p app/build/app/outputs/flutter-apk/app-debug.apk assets/flutter_assets/kernel_blob.bin | grep -a -c "kolbi-fake-login"   # 1 이상
```

마지막 두 확인은 짝이다. 개발 빌드에서 찾아지지 않으면 찾는 방법이 틀린 것이므로 출시 빌드의 0을 믿지 않는다. 결과물 안의 파일 위치는 PR③에서 실제 빌드로 다시 확인한다.

## §E Self-Verification

- PR마다 AC별 명령과 출력을 progress §E.2에 적는다.
- PR⓪은 고치기 전 실패 출력을 먼저 남긴다.
- PR①은 거르기를 하나씩 일부러 빼고 시험이 실패하는지 세 곳 이상에서 확인한다(목록, 이벤트, 멱등 키).
- PR②a~②c는 각각 앞 PR만 병합된 상태에서 `static` 시험 전체와 시작 거부 시험(AC-002)을 돌린다.
- PR②c는 저장소의 거부를 일부러 빼고 AC-017 f가 실패하는지, 알림에 먼저 답하게 바꾸고 AC-018 i가 실패하는지 확인한다.
- PR②b는 만료를 재사용보다 먼저 보게 바꾸고 AC-006 g가 실패하는지 확인한다.
- PR③은 지울 계정을 "지금 로그인한 계정"으로 바꾸고 AC-022 l이 실패하는지 확인한다.
- PR②b·④는 로그를 파일로 받아 정해 둔 값으로 찾는다(AC-025 a).
- PR③은 로그인·계정·탈퇴 화면을 글자 1배·2배로 찍어 progress에 남긴다.

## §F Milestones

먼저 정하면 뒤가 바뀌는 것부터 둔다.

| M | 이름 | 우선순위 | REQ | PR | 끝나는 조건 |
|---|---|---|---|---|---|
| M0 | 인증 우회 막기 | High | 001 | ⓪ | AC-001 a·b·d·e |
| M1 | 주인과 분리 | High | 002(포트), 008~012, 014(기존 동작) | ① | 두 사용자 시험 전부, 기존 시험은 AC-014 a의 범위에서만 고쳐 통과 |
| M2 | 저장소 | High | 012(저장), 013, 014(옮기기) | ②a | 기존 저장소 시험을 두 저장소에 돌려 통과. `createContainer`로 만든 서버에서 길마다 사용자별 한도가 걸리는 시험(§F.2) 통과 |
| M3 | 로그인·토큰 | High | 001(공개 목록), 002~007, 025 | ②b | 가짜 제공자로 로그인·갱신·로그아웃을 연습 서버에서 확인. `AUTH_MODE`가 `static`이 아니면 `buildApp`은 인증 객체가 없을 때 시작을 거부함(시험으로 확인). ②a에서 넘긴 일은 §F.3 |
| M4 | 탈퇴·제공자 알림 | High | 004(동의 없는 계정), 007(탈퇴), 011(탈퇴 중), 017, 018 | ②c | 늦은 저장·재시작·늦은 알림·재가입·탈퇴 알리기 시험. ②a에서 넘긴 일은 §F.3 |
| M5 | 앱 토큰과 로그인 상태 | High | 019, 020, 024 | ③ | 갱신·만료·통화 중 시험, Google 분리 시험 |
| M6 | 앱 화면과 출시 빌드 | High | 021~023 | ③ | 큰 글자·화면 읽기 시험, 기기 기록 보관과 탈퇴 알림 시험, 출시 조건과 결과물 시험 |
| M7 | 휴대폰 번호 | Medium | 012(번호), 015, 016, 021·022(번호 화면), 025 | ④ | 가짜 문자로 전체 흐름. 실제 문자는 소유자 확인 |

### §F.1 주요 파일(예상)

- ⓪ `server/src/http/app.ts`, `server/src/http/app.test.ts`.
- ① `server/src/auth/{principal,authenticator,staticToken}.ts`, `http/app.ts`, `services/{callService,runCallStarter,runEvents,scheduler}.ts`, `agent/{runService,runStore,runView}.ts`, `routines/{routineService,routineStore}.ts`, `store/taskStore.ts`, `events/eventBus.ts`, `domain/types.ts`, `architecture.test.ts`, 새 `http/isolation.test.ts`.
- ②a `server/src/store/sqlite/*`, `config.ts`, `container.ts`, `services/callService.ts`(하루 통화 수), 옮기기 명령.
- ②b `server/src/auth/session.ts`, `auth/identity/*`, `http/authRoutes.ts`, `http/app.ts`, `config.ts`, `index.ts`, `.env.example`.
- ②c `server/src/auth/withdrawal.ts`, 제공자 알림 경로, `services/callService.ts`, `agent/{runService,evidenceStore}.ts`, `store/*`(거부), `providers/kat/katProvider.ts`(끊기 실패 돌려주기).
- ③ `packages/kolbi_core/lib/src/network/{auth_token_provider,api_client,live_channel}.dart`, `app/lib/features/account/**`, `app/lib/shell/{session,app_router,connections}.dart`, `core/config/app_settings.dart`, `core/chat/device_conversation_store.dart`, `features/settings/settings_screen.dart`, `me_screen.dart`, iOS·Android 설정 파일.
- ④ `server/src/auth/phone/*`, `services/callService.ts`, 앱 번호 확인 화면.

### §F.2 ②a에서 한도를 연결할 자리

PR①은 사용자별 한도를 선택 인자 `quota`(`domain/userQuota.ts`의 `UserQuota`)로만 만들었다. 넣지 않아도 형 검사와 서버 시작이 통과하므로, 한 자리를 빠뜨리면 그 길의 한도만 조용히 없어진다. ②a는 사용량 표를 쓰는 구현을 만들어 `container.ts`에서 아래 다섯 자리에 같은 객체를 넣는다.

| 자리 | 세는 것 |
|---|---|
| `CallService`의 `quota` | 통화 하루·동시, 예약 대기, 작업 만들기, `intake` |
| `RunService`의 `quota` | 실행 만들기, 실행 안의 장소 검색 |
| `WebReadTool`의 `quota` | 실행 안의 웹 읽기(캐시 포함) |
| `WebSearchTool`의 `quota` | 실행 안의 웹 검색 |
| `buildApp`의 `quota` | 조회, 첨부, 메일, 장소 검색 경로 |

- `services/callService.ts`의 `callsInLastDay`(서버 전체 하루 통화)는 저장된 작업에서 세므로 작업을 지우면 줄어든다. 한도 객체가 있을 때는 사용량 표로 센다. `static`은 지금 계산을 유지한다.
- 끝나는 조건: `createContainer`로 만든 서버에서 표의 길마다 한도를 채우면 걸린다. 다섯 자리 중 하나의 연결을 빼면 시험이 실패한다. ②a에서 `accounts`는 아직 시작을 거부하므로 시험은 한도 객체를 넣어 만든 컨테이너로 한다. `static` 컨테이너에는 한도 객체가 없음도 확인한다.

### §F.3 앞 PR이 넘긴 일(M3~M6의 끝나는 조건)

②b(M3):

- `index.ts`는 `accounts`에서 `openAccountsStorage`를 열어 `createContainer`의 마지막 인자로 넣는다. 이때 JSON 저장소(`JsonFileTaskStore`·`JsonFileRunStore`·`JsonFileRoutineStore`)는 열지 않는다. `static`은 지금처럼 SQLite를 불러오지 않는다.
- 종료 처리의 `store`에는 작업 저장소가 아니라 `openAccountsStorage`가 돌려준 객체를 넣는다. 그래야 사용량의 마지막 쓰기가 빠지지 않는다.
- `architecture.test.ts`의 "`store/sqlite` 밖에서는 불러오지 않는다" 규칙을 `index.ts`가 `accounts`일 때만 동적으로 불러오는 것을 허용하도록 바꾼다. `container.ts`와 `static` 경로의 금지는 남긴다.
- 동의 판(`TERMS_VERSION`·`PRIVACY_VERSION`)이 생기면 옮기기 명령이 어느 판의 동의를 요구할지 정하고 시험한다. (②b에서 정함: 지금 판의 약관과 개인정보에 모두 동의한 계정에만 옮긴다.)

②c(M4):

- 탈퇴의 지우기는 `eraseUserRecords`(줄 지우기, `VACUUM`, WAL 비우기)를 쓴다. 파일을 새로 쓰지 못해 오류가 나면 탈퇴를 끝난 것으로 적지 않고 다시 부른다.
- 계정 쪽 줄(계정, 로그인, 동의)과 사용량의 사용자 ID도 `VACUUM` 전에 지우거나 익명 값으로 바꾼다.
- 지운 사용자의 늦은 저장을 거부하고, 반복 알림 서비스의 메모리와 증거 파일을 비운다(design §7.1).
- `moved_records`는 지우지 않는다(design §7).
- 갱신 표의 첫 줄: `auth/session.ts`의 `refresh`가 `withdrawn_tokens`를 가장 먼저 보고 401 `account_withdrawn`을 준다. 표는 스키마 3판으로 더한다(1·2판은 고치지 않음).
- 로그인 응답의 `previousLogin: "withdrawn"`과 409 `withdrawal_in_progress`(design §3.1, §3.3).
- 동의하지 않은 계정의 24시간 청소는 `identities.last_login_at`으로 잰다. 예전 판에라도 동의한 계정은 대상이 아니다(AC-004 f).
- 탈퇴가 시작되면 그 사용자의 로그인을 모두 폐기하고, 로그인마다 `SessionStreams.endSession`을 부른다. 빠뜨리면 열린 실시간 연결이 토큰 만료까지 남는다(AC-007 b).
- Apple 폐기용 토큰은 `identities.provider_token`에 암호화돼 있다. `unseal(deriveKey(AUTH_SECRET, "provider-token"), 값, providerTokenContext("apple", sub))`로 푼다. 값이 없거나 `undefined`가 나오면 폐기용 토큰이 없는 것으로 다룬다(design §3.2).
- 옮기기 명령이 증거 파일도 복사하게 한다. `static`의 증거는 `RUNS_FILE` 옆 `run-evidence`, `accounts`의 증거는 `DATABASE_FILE` 옆 `accounts-run-evidence`에 있고 지금은 줄만 옮긴다. 그래서 **옮긴 실행의 기록은 보이지만 그림과 글 사본은 404다.** 원본 파일은 그대로 남아 있으므로 나중에 복사해도 된다. 복사는 옮긴 실행의 것만, 0600으로 하고, 되풀이해도 같은 결과여야 한다.

③(M5·M6), ②b의 서버가 정한 것:

- 로그인이 실패하거나 503을 받으면 `challenge`부터 다시 한다. 한 번 보낸 `challenge`는 결과와 상관없이 쓴 것이다.
- 교체된 접근 토큰에는 만료와 같은 401 `token_expired`가 온다. 앱은 같은 길로 다룬다: 저장된 토큰이 이미 바뀌었으면 그것으로, 아니면 갱신하고 다시 보낸다(design §9.1).
- 서버가 닫은 실시간 연결의 코드는 4401이고 이유는 `token_expired` 또는 `session_revoked`다. 앞은 갱신하고 다시 잇고, 뒤는 로그인 화면으로 간다.
- 동의는 `POST /v1/account/consents`에 `{termsVersion, privacyVersion, over14: true}`. 판은 계정 응답의 `consent`에서 읽는다. 409 `consent_outdated`면 계정을 다시 읽고 새 문서를 보여 준다.
- 동의 전에는 계정 경로 말고는 모두 403이다. `/v1/config`도 그렇다.
- `next`의 `name`은 늘 온다. 기기에 이름이 있으면 건너뛴다.
- 시험 사용자 버튼은 `challenge`에 `practiceUser`를 보내고 응답의 `idToken`으로 로그인한다(design §11).
- 가짜 로그인의 연습 서버는 루프백에서만 켜진다. iOS 시뮬레이터는 `127.0.0.1`로, Android 에뮬레이터는 `10.0.2.2`나 `adb reverse tcp:<포트> tcp:<포트>`로, USB로 이은 Android 휴대폰은 `adb reverse`로 확인한다. 실제 iPhone은 실제 제공자 로그인으로만 확인할 수 있다(소유자 등록 뒤).

## §G Anti-Patterns

- 서비스 한 곳에서 `userId`를 선택 인자로 두기. 빠뜨린 곳이 조용히 전체를 보여 준다.
- 남의 기록에 403 주기. 기록이 있다는 사실을 알려 준다.
- 이메일이 같다고 계정 합치기.
- 쓴 ID 토큰을 전체 글자의 해시로 기억하기. 서명의 끝 글자만 바꾸면 빠져나간다.
- 갱신 토큰의 도난을 지난 시간으로 판정하기. 응답을 잃은 사람이 로그아웃된다.
- 갱신 토큰의 만료를 재사용보다 먼저 보기. 오래 자리를 비운 사용자가 돌아와도 훔친 사람의 로그인이 끊기지 않는다.
- 제공자 알림에 먼저 답하고 나중에 저장하기. 그사이 서버가 꺼지면 탈퇴가 사라진다.
- `account_withdrawn`을 받고 지금 로그인한 계정의 자료를 지우기. 지울 것은 보낸 토큰의 계정 자료다.
- 탈퇴에서 계정을 먼저 잠그고 통화를 나중에 확인하기. 거절했는데 계정이 잠긴다.
- 사건 시각 없이 제공자 알림을 믿고 지우기. 다시 가입한 계정이 지워진다.
- 다른 계정으로 로그인했다고 앞 계정의 기기 기록을 지우기. 되살릴 수 없다.
- 갱신 실패를 모두 로그아웃으로 다루기. 지하철에서 로그인이 풀린다.
- 출시 서버에 "비상용" 공용 토큰 남기기.
- 탈퇴를 "비활성화"로 처리하기.
- 번호 확인을 앱 화면에서만 막기. 서버가 막아야 한다.

## §H Cross-References

- `docs/planning/03_SERVICE_FEATURE_PLAN.md`, `docs/planning/04_DESIGN_PLAN.md` §7.18, `docs/product/11_ARCHITECTURE.md` §6, `docs/product/12_IMPLEMENTATION_PLAN.md` §1·§2.8·§4(R-19)·§5.
- SPEC-INTG-002(Google·Microsoft 연결, OD-4), SPEC-CHAT-004(기기 대화 기록), SPEC-STORE-001(저장 규칙), SPEC-SRV-001(멱등 키), SPEC-AGENT-001(증거 파일).
- 넘기는 일: PUSH-001(로그아웃·탈퇴 때 푸시 토큰 지우기), SAFE-001(사용량 화면은 `usage`를 읽음), REL-001(여러 서버, 전체 한도, 처리방침, 웹 탈퇴 안내, 법률 검토), HUB-001·SDK-001(남은 `Authenticator`·`AuthTokenProvider` 구현).
- sync 때 고칠 문서: 11 §6(토큰 방식), 12 §4 R-19, 03 흐름 5.
