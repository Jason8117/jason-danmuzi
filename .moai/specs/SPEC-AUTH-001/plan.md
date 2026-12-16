# SPEC-AUTH-001 실행 계획

판 0.1.0(2026-12-16). 우선순위와 순서만 적고 시간은 예측하지 않는다.

## §A Context

### §A.0 PR 나누기와 병합 순서

| PR | 내용 | 이것만 병합됐을 때 |
|---|---|---|
| ⓪ 인증 우회 막기 | `app.ts`의 판단 기준을 라우터가 고른 경로로. 실패하는 시험 먼저 | 지금과 같고 우회만 막힘. 다른 PR과 상관없이 바로 병합할 수 있음 |
| ① 사용자별 분리(서버) | `Principal`, 주인 칸, 서비스의 `userId` 인자, 이벤트, 멱등 키, 지난 기록 찾기, 사용자별 한도 틀, 두 사용자 시험 | 방식은 `static` 하나. 사용자가 `owner`뿐이라 응답이 같음 |
| ② 계정(서버) | SQLite, 제공자 검증, 토큰, 계정 경로, 탈퇴, 제공자 알림, 옮기기 명령 | 기본이 `static`이라 지금과 같음. `accounts`는 연습 서버에서만 시험 |
| ③ 앱 | `AuthTokenProvider`, 보안 저장소, 소개·로그인·계정 화면, 기기 자료 정리, 출시 빌드 숨기기, 문구 | 개발 빌드는 `static` 서버에 지금처럼 붙음. 출시 빌드는 `accounts` 서버가 있어야 함 |
| ④ 휴대폰 번호 | 문자 포트·업체 어댑터, 번호 확인 화면, 실제 전화 막기 | `accounts`에서 번호 확인이 필요해짐. `static`은 그대로 |

⓪ → ① → ② → ③ → ④로 병합한다. ②·③만 병합된 상태에서는 실제 통화 제공자와 `accounts`를 함께 켜면 시작을 거부한다(번호 확인이 없기 때문). ④가 이 거부를 걷어 낸다.

③이 커서 검토가 어려우면 ③a(토큰·화면)와 ③b(출시 빌드·문구)로 나눈다.

### §A.1 서버 확인 방법

- 소유자의 8787 서버를 건드리지 않는다. `server/.env`를 읽거나 출력하지 않는다.
- 연습 서버: `env -i PATH="$PATH" HOME="$HOME" PORT=<8787이 아닌 빈 포트> CALL_PROVIDER=simulated AUTH_MODE=accounts FAKE_LOGIN=true DATABASE_FILE=<scratch 경로> npx tsx src/index.ts`.
- 시험은 포트를 열지 않는 `app.inject`·`injectWS`로 한다.

### §A.2 결정 기본값

spec §5의 권장값으로 썼다. 소유자가 다른 값을 고르면 "바뀌는 곳" 칸의 REQ·AC·절을 고친 뒤 실행한다.

### §A.3 새 설정 이름(값은 저장소에 넣지 않음)

- 서버: `AUTH_MODE`, `DATABASE_FILE`, `AUTH_SECRET`(HMAC·Apple 갱신 토큰 암호화), `KAKAO_NATIVE_APP_KEY`, `KAKAO_ADMIN_KEY`, `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY`, `APPLE_CLIENT_ID`, `GOOGLE_CLIENT_IDS`, 문자 업체 키, `TRUST_PROXY`, `FAKE_LOGIN`, design §5의 `USER_*`.
- 앱 빌드 값: `CALLMATE_SERVER_URL`(있음), `KOLBI_KAKAO_NATIVE_APP_KEY`, `KOLBI_GOOGLE_*`(있음), `KOLBI_FAKE_LOGIN`, `KOLBI_DEV_SETTINGS`.

### §A.4 소유자가 할 외부 등록

시험은 이 등록 없이 모두 돈다. 실제 로그인과 출시에 필요하다.

| 순서 | 어디 | 할 일 | 막는 것 |
|---|---|---|---|
| 1 | Apple Developer | App ID `com.callmate.callmate`에 Sign in with Apple 켜기, 키(.p8) 만들기, 서버 알림 주소 넣기 | iPhone 로그인, 탈퇴 때 폐기 |
| 2 | 카카오 디벨로퍼스 | 앱 만들기, iOS 번들 ID·Android 패키지와 키 해시, 카카오 로그인·OpenID Connect 켜기, 연결 해제 웹훅 주소 | 카카오 로그인 |
| 3 | Google Cloud(INTG-001 프로젝트) | 로그인은 기본 범위(`openid`)만. 동의 화면 이름 "콜비"·로고·도메인, 게시 상태 "프로덕션", 출시 서명의 SHA-1 등록 | Google 로그인 |
| 4 | 문자 업체 | 계약, 발신번호 등록, API 키 | PR④의 실제 문자 |
| 5 | 출시 서버 | Node 24.15 이상, HTTPS 주소 | `accounts` 운영(REL-001과 함께) |
| 6 | Google Play Console | 탈퇴 안내 웹 주소와 데이터 보안 양식의 삭제 항목 | Android 출시(REL-001) |
| 7 | Google 앱 검증, Microsoft 게시자 확인 | INTG-002 OD-4에서 넘어온 신청. 메일·캘린더 연결을 켤 때 필요. 로그인과는 별개 | 메일·캘린더 공개 |
| 8 | 법률 검토 | 탈퇴 뒤 남겨야 하는 기록, 동의 문구, 통화 상대 정보 | 출시(REL-001) |

6의 웹 페이지에 적을 것: 앱 이름 콜비, 앱 안의 탈퇴 길(나 → 계정 → 탈퇴하기), 앱을 지운 사람이 요청하는 방법, 지우는 자료와 남는 자료(design §7).

## §B Known Issues

- 인증 우회가 지금 `main`에 있다(research §2). 실제 전화가 켜진 서버에서도 토큰 없이 취소·삭제·조회가 된다.
- `createOnce`·`fireScheduled`·`create`는 중간에 기다리면 안 된다(@MX:WARN). 한도 검사와 번호 확인 검사를 동기로 한다.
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

1. `request.routeOptions.url`이 `onRequest`와 WebSocket 경로에서 값을 주는가(PR⓪의 시험이 답함).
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
npm --prefix server test                                        # HTTP 시험 무변경, 서비스 직접 호출 시험은 userId 인자만
git diff --stat <base> -- server/prompts server/eval            # 0줄
# 전체 조회를 부르는 곳
grep -rn "listAll()" server/src --include='*.ts' | grep -v test # architecture.test.ts 허용 목록과 같음
# PR②: 제공자 접근 토큰을 다루지 않음
grep -rn "kakaoAccessToken\|googleAccessToken" server/src       # 0줄
# PR③: 토큰을 평문 저장소에 쓰지 않음
grep -rn "setString" app/lib | grep -i "token"                  # 기존 app_settings.dart(개발 설정) 1줄만
grep -rn "서버 주소\|API 토큰" app/lib packages/*/lib            # 개발 설정 화면과 개발 빌드 문구만
```

## §E Self-Verification

- PR마다 AC별 명령과 출력을 progress §E.2에 적는다.
- PR⓪은 고치기 전 실패 출력을 먼저 남긴다.
- PR①은 거르기를 하나씩 일부러 빼고 시험이 실패하는지 세 곳 이상에서 확인한다(목록, 이벤트, 멱등 키).
- PR②·④는 로그를 파일로 받아 정해 둔 값으로 찾는다(AC-025 a).
- PR③은 로그인·계정·탈퇴 화면을 글자 1배·2배로 찍어 progress에 남긴다.

## §F Milestones

먼저 정하면 뒤가 바뀌는 것부터 둔다.

| M | 이름 | 우선순위 | REQ | PR | 끝나는 조건 |
|---|---|---|---|---|---|
| M0 | 인증 우회 막기 | High | 001 | ⓪ | AC-001 a·b·d |
| M1 | 주인과 분리 | High | 002(포트), 008~012, 014(기존 동작) | ① | 두 사용자 시험 전부, 기존 시험 무변경 통과 |
| M2 | 저장소 | High | 012(저장), 013, 014(옮기기) | ② | 기존 저장소 시험을 두 저장소에 돌려 통과 |
| M3 | 로그인·토큰·탈퇴 | High | 002~007, 017, 018, 025 | ② | 가짜 제공자로 로그인부터 탈퇴까지 연습 서버에서 확인 |
| M4 | 앱 토큰과 로그인 상태 | High | 019, 020, 024 | ③ | 갱신·만료·통화 중 시험, Google 분리 시험 |
| M5 | 앱 화면과 출시 빌드 | High | 021~023 | ③ | 큰 글자·화면 읽기 시험, 출시 조건 시험 |
| M6 | 휴대폰 번호 | Medium | 015, 016, 025 | ④ | 가짜 문자로 전체 흐름. 실제 문자는 소유자 확인 |

### §F.1 주요 파일(예상)

- ⓪ `server/src/http/app.ts`, `server/src/http/app.test.ts`.
- ① `server/src/auth/{principal,authenticator,staticToken}.ts`, `http/app.ts`, `services/{callService,runCallStarter,runEvents,scheduler}.ts`, `agent/{runService,runStore,runView}.ts`, `routines/{routineService,routineStore}.ts`, `store/taskStore.ts`, `events/eventBus.ts`, `domain/types.ts`, `architecture.test.ts`, 새 `http/isolation.test.ts`.
- ② `server/src/auth/{session,withdrawal}.ts`, `auth/identity/*`, `store/sqlite/*`, `config.ts`, `container.ts`, `index.ts`, `http/authRoutes.ts`, 옮기기 명령, `.env.example`.
- ③ `packages/kolbi_core/lib/src/network/{auth_token_provider,api_client,live_channel}.dart`, `app/lib/features/account/**`, `app/lib/shell/{session,app_router,connections}.dart`, `core/config/app_settings.dart`, `core/chat/device_conversation_store.dart`, `features/settings/settings_screen.dart`, `me_screen.dart`, iOS·Android 설정 파일.
- ④ `server/src/auth/phone/*`, `services/callService.ts`, 앱 번호 확인 화면.

## §G Anti-Patterns

- 서비스 한 곳에서 `userId`를 선택 인자로 두기. 빠뜨린 곳이 조용히 전체를 보여 준다.
- 남의 기록에 403 주기. 기록이 있다는 사실을 알려 준다.
- 이메일이 같다고 계정 합치기.
- 갱신 실패를 모두 로그아웃으로 다루기. 지하철에서 로그인이 풀린다.
- 출시 서버에 "비상용" 공용 토큰 남기기.
- 탈퇴를 "비활성화"로 처리하기.
- 번호 확인을 앱 화면에서만 막기. 서버가 막아야 한다.

## §H Cross-References

- `docs/planning/03_SERVICE_FEATURE_PLAN.md`, `docs/planning/04_DESIGN_PLAN.md` §7.18, `docs/product/11_ARCHITECTURE.md` §6, `docs/product/12_IMPLEMENTATION_PLAN.md` §1·§2.8·§4(R-19)·§5.
- SPEC-INTG-002(Google·Microsoft 연결, OD-4), SPEC-CHAT-004(기기 대화 기록), SPEC-STORE-001(저장 규칙), SPEC-SRV-001(멱등 키), SPEC-AGENT-001(증거 파일).
- 넘기는 일: PUSH-001(로그아웃·탈퇴 때 푸시 토큰 지우기), SAFE-001(사용량 화면은 `usage`를 읽음), REL-001(여러 서버, 전체 한도, 처리방침, 웹 탈퇴 안내, 법률 검토), HUB-001·SDK-001(남은 `Authenticator`·`AuthTokenProvider` 구현).
- sync 때 고칠 문서: 11 §6(토큰 방식), 12 §4 R-19, 03 흐름 5.
