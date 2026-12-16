# SPEC-AUTH-001 조사 기록

조사 날짜 2026-12-16. 코드는 `a3dc402` 기준이다. "확인"은 문서 원문이나 실행 결과를 본 것이고, 보지 못한 것은 "미확인"으로 적는다.

## 1. 지금 코드

| 항목 | 사실 | 근거 |
|---|---|---|
| 인증 | 공유 토큰 하나. 없으면 검사 안 함 | `server/src/http/app.ts:239`, `config.ts:179` |
| 주인 칸 | 작업·실행·반복 알림 모두 없음 | `domain/types.ts`, `agent/types.ts` |
| 작업 멱등 키 | 작업에 저장, 모든 작업에서 찾음 | `callService.ts` `createOnce` |
| 실행 멱등 키 | 메모리 `Map`, 키만으로 찾음 | `agent/runService.ts` `createOnce` |
| 지난 기록 찾기 | `intake`가 모든 작업의 이름·번호를 봄 | `callService.ts:538` |
| 통화 한도 | 저장된 작업에서 최근 24시간을 셈. 지우면 줄어듦 | `callService.ts` `callsInLastDay`, `:860` |
| 조회·첨부·메일·웹 한도 | 메모리, 서울 날짜 | `lookupService`·`visionService`·`mailReadService`·`hostGate.ts` |
| `intake`·장소 검색 | 하루 한도 없음 | `app.ts`, 429를 주는 곳 검색 |
| 예약 20·반복 알림 10·실행 목록 50 | 서버 전체 값 | `callService.ts:380`, `routineService.ts`, `runService.ts` `list` |
| 증거 파일 | `<root>/<runId>/<evidenceId>`, 주인 정보 없음 | `agent/evidenceStore.ts` |
| 이벤트 | 주인 정보 없음. 삭제 이벤트는 ID만 | `events/eventBus.ts` |
| 앱 토큰 | `shared_preferences` 평문, 실시간 연결은 주소에 붙임 | `app_settings.dart:86`, `api_client.dart` `webSocketUri` |
| 실시간 연결 | 주소가 고정이라 토큰이 바뀌면 다시 이을 수 없음 | `live_channel.dart` |
| 평가 | HTTP와 `API_TOKEN`을 쓰지 않음 | `brain/models/evalCli.ts` |
| Android 백업 | `allowBackup` 설정 없음(기본 켜짐) | `AndroidManifest.xml` |
| Android 출시 서명 | 아직 디버그 키 | `app/android/app/build.gradle.kts:42` |

## 2. 인증 우회 확인

임시 스크립트로 `buildApp`을 만들어 포트를 열지 않고 불렀다. 서비스는 가짜이고 `API_TOKEN`을 설정했으며 요청에는 토큰을 넣지 않았다.

| 요청 | 결과 |
|---|---|
| `GET /v1/tasks` | 401 |
| `GET /%761/tasks`, `GET /v%31/tasks` | **200, 작업 목록** |
| `POST /v1/tasks/:id/cancel` | 401 |
| `POST /%761/tasks/:id/cancel` | **200, 취소 실행됨** |
| `DELETE /%761/tasks/:id` | **204, 삭제 실행됨** |
| `GET http://x/v1/tasks`(전체 주소 꼴) | **200, 작업 목록**. 실시간 연결도 열림. 감사 1차가 확인 |
| 실시간 연결 `/v1/stream` | 401 |
| 실시간 연결 `/%761/stream` | **열림** |
| `//v1/tasks`, `/V1/tasks`, `/v1%2Ftasks` | 404 |

원인: 훅은 풀지 않은 `request.url`을 보고 라우터는 푼 주소로 찾는다. 앞단 프록시가 주소를 바로잡는 환경에서의 결과는 미확인. 새 전화 만들기(`POST /%761/tasks`)는 직접 시험하지 않았지만 같은 훅을 쓴다.

고친 것: `fix/auth-route-check`의 `089615c`(수정)와 `124b8e1`(전체 주소 꼴 시험). 코드와 시험을 읽어 확인했고, 감사 1차는 남은 우회를 찾지 못했다. 아직 `main`에 없다.

## 3. 마켓 정책

### 3.1 Apple

출처: App Review Guidelines <https://developer.apple.com/app-store/review/guidelines/>, 계정 삭제 <https://developer.apple.com/support/offering-account-deletion-in-your-app/> (2026-12-16 확인)

- **4.8**: 제3자·소셜 로그인으로 주 계정을 만들면, 이름·이메일만 받고 이메일을 숨길 수 있으며 동의 없이 광고용으로 쓰지 않는 다른 로그인도 제공해야 한다. Sign in with Apple을 꼭 집어 요구하지는 않지만 이 조건에 맞는 선택지다. 카카오·Google을 쓰므로 필요하다.
- **5.1.1(v)**: 계정을 만들 수 있으면 앱 안에서 삭제도 시작할 수 있어야 한다. 핵심 기능에 직접 필요하지 않은 개인정보를 요구할 수 없다. 앱 안에서 소셜 연결을 끊을 수 있어야 한다. **소셜 네트워크의 토큰을 기기 밖에 저장할 수 없다.** 같은 조항의 첫 문장은 계정 기능이 중요하지 않으면 로그인 없이 쓰게 하라고 한다(OD-12).
- 삭제는 찾기 쉬운 곳에 있어야 하고 비활성화만으로는 안 된다. 전화·메일을 요구할 수 없다(강한 규제 업종 제외). 법으로 남겨야 하는 것 말고는 지운다. 확인 단계는 둘 수 있다.
- Sign in with Apple을 쓰면 삭제 때 토큰을 폐기한다.
- 한국 개발자는 **새 Services ID를 등록할 때** 서버 알림 주소를 넣어야 한다. iOS 앱만 쓸 때(OD-1 (A))도 필요한지는 미확인. 이 SPEC은 어느 쪽이든 알림 주소를 만든다.

### 3.2 Google Play

출처: <https://support.google.com/googleplay/android-developer/answer/13327111?hl=en> (2026-12-16 확인)

- 앱 안의 눈에 띄는 삭제 길과, 앱 밖에서 요청할 수 있는 **웹 주소**가 모두 필요하다. 웹 주소는 데이터 보안 양식에 적는다.
- 계정을 지우면 관련 자료도 지운다. 보안·사기 방지 때문에 남기는 것은 알려야 한다.

## 4. 로그인 제공자

### 4.1 Apple

출처: Verifying a user <https://developer.apple.com/documentation/signinwithapple/verifying-a-user>, TN3194 <https://developer.apple.com/documentation/technotes/tn3194-handling-account-deletions-and-revoking-tokens-for-sign-in-with-apple>, 알림 <https://developer.apple.com/documentation/signinwithapple/processing-changes-for-sign-in-with-apple-accounts>, <https://appleid.apple.com/.well-known/openid-configuration> (2026-12-16 확인)

- 서명·`nonce`·`iss`·`aud`·`exp`를 서버가 확인한다. 공개 설정의 서명 방식은 RS256이다.
- 인가 코드를 `auth/token`에 보내 갱신 토큰을 받고 안전하게 보관한다. `auth/revoke`에는 갱신 토큰이나 접근 토큰이 필요하다.
- 토큰이 없어도 탈퇴는 해 주어야 한다. 그때는 사용자에게 Apple 계정 설정에서 끊는 법을 안내한다.
- `consent-revoked` 알림을 받으면 사용자 자료를 모두 지우라고 한다(OD-9의 근거). `account-deleted`도 온다.
- 알림 본문은 `iss`, `aud`, `iat`, `jti`, `events`(`type`, `sub`, `event_time`)다. `event_time`의 예시는 초 단위 값이다. 실제로도 초인지는 미확인이라 크기로 가린다. 우리가 부른 폐기에도 알림이 오는지는 TN3194의 설명으로는 온다고 보이나 실제 확인은 못 했다.
- 인가 코드의 유효 시간은 원문에서 보지 못했다(미확인). 로그인 요청에서 바로 바꾸므로 영향이 작다.

### 4.2 카카오

출처: 활용 <https://developers.kakao.com/docs/ko/kakaologin/utilize>, 이해 <https://developers.kakao.com/docs/ko/kakaologin/common>, REST API <https://developers.kakao.com/docs/en/kakaologin/rest-api>, 웹훅 <https://developers.kakao.com/docs/ko/kakaologin/callback>, 설정 <https://developers.kakao.com/docs/ko/kakaologin/prerequisite>, <https://kauth.kakao.com/.well-known/openid-configuration> (2026-12-16 확인)

- `iss`, `aud`(앱 키), `exp`, `nonce`, RS256 서명을 확인한다. 공개키를 캐시하라고 하며 너무 잦은 요청은 막을 수 있다.
- `sub`는 회원번호다. 이메일은 바뀔 수 있어 사용자 구분에 쓰지 말라고 한다.
- 탈퇴할 때 반드시 연결 끊기를 함께 하라고 한다. `POST https://kapi.kakao.com/v1/user/unlink`를 관리자 키와 회원번호로 부를 수 있다. 사용자 토큰을 서버에 둘 필요가 없다.
- **연결 해제 웹훅**: 본문이 `app_id`, `user_id`, `referrer_type`뿐이고 **사건 시각이 없다.** 관리자 키로 확인, 3초 안에 200. 우리가 부른 연결 끊기에는 오지 않는다. 늦게 온 것을 가릴 수 없어 쓰지 않는다.
- **계정 상태 변경 웹훅**: 서명된 SET. `iss`=`https://kauth.kakao.com`, `aud`=대표 REST API 키, `sub`=회원번호, `toe`=사건 시각, `jti`, `app_id`. `OAUTH` 종류의 `User Unlinked`가 연결 해제를 알리고 `reason`에 `UNLINK_FROM_SERVICE`(서비스가 부름), `UNLINK_FROM_APPS`(사용자가 연결 해제), `ACCOUNT_DELETE`(카카오계정 탈퇴), `FORCED_ACCOUNT_DELETE`(강제 탈퇴) 등이 있다. 성공은 202, 검증 실패는 400, 3초 제한. 계속 실패하면 웹훅이 꺼질 수 있다. 추가 동의가 필요한 종류는 `CAEP`·`RISC`다.
- 카카오 로그인으로만 로그인하는 서비스는 연결 해제를 탈퇴로 처리하라고 권한다(OD-9).
- 간편가입 설정에 "만 14세 이상 연령 동의" 항목이 있다. 이 SPEC은 모든 로그인 방법에 같은 화면을 쓰므로 이것에 기대지 않는다.
- 개인정보 동의항목에는 비즈 앱 전환과 심사가 필요하다. 이 SPEC은 전화번호·이메일을 카카오에서 받지 않으므로 필요 없다. 전화번호 항목의 자세한 조건은 미확인.

### 4.3 Google

출처: <https://developers.google.com/identity/sign-in/web/backend-auth>, <https://accounts.google.com/.well-known/openid-configuration> (2026-12-16 확인)

- 서명·`aud`·`iss`·`exp`를 확인하고 `sub`를 계정 키로 쓴다. 이메일을 주 식별자로 쓰지 말라고 한다. `tokeninfo`는 디버깅용이다.
- 로그인용 Cloud 프로젝트를 메일 연결용과 나눌 수 있는지(같은 패키지와 서명을 두 프로젝트에 등록)는 미확인. 그래서 같은 프로젝트를 쓴다.

## 5. 토큰

출처: RFC 9700 §4.14.2 <https://www.rfc-editor.org/rfc/rfc9700.txt> (2026-12-16 확인)

- 공개 클라이언트의 갱신 토큰은 보낸 쪽에 묶거나 매번 교체해야 한다. 교체된 토큰이 다시 오면 누가 훔쳤는지 모르므로 살아 있는 토큰을 폐기한다. 오래 쓰지 않으면 만료시킨다.
- "새 쌍이 쓰였는가"로 도난을 판정하는 것은 RFC에 없는 우리 결정이다. 휴대폰에서 응답을 잃는 경우를 위한 것이고, 남는 위험은 design §3.2에 적었다.
- JWT 전체의 해시는 쓴 토큰을 기억하는 값으로 쓸 수 없다. 감사 1차가 Node 23.7.0에서 RS256 서명의 끝 글자를 바꾼 토큰이 그대로 검증되는 것을 확인했다. `jose`에서도 같은지는 미확인이며 AC-003 c가 확인한다.

## 6. 저장소

출처: Node 22 문서 <https://nodejs.org/docs/latest-v22.x/api/sqlite.md>, Node 24 <https://nodejs.org/docs/latest-v24.x/api/sqlite.md>, 최신 <https://nodejs.org/api/sqlite.html> (2026-12-16 확인)

- Node 22: 1.1 개발 중. 24.15.0 이상: 1.2 출시 후보. 최신(26.15.0) 문서도 1.2. 동기 API다.
- 로컬 Node 23.7.0에서 불러와지고 실험 기능 경고가 나온다(SQLite 3.47.2).
- 서버 `engines`는 `>=22`다. `static`은 SQLite를 불러오지 않으므로 소유자의 지금 환경이 그대로 돈다.

## 7. 앱 패키지

pub.dev·npm 등록부에서 확인(2026-12-16). 로컬 Flutter 3.50.1·Dart 3.14.0.

| 패키지 | 판 | 요구 | 확인한 것 |
|---|---|---|---|
| `flutter_secure_storage` | 11.2.0 | Flutter 3.19 이상 | — |
| `sign_in_with_apple` | 8.2.0 | Flutter 3.44 이상 | `nonce` 인자. Android는 Services ID와 콜백 필요 |
| `kakao_flutter_sdk_user` | 2.1.0 | Flutter 3.38 이상 | 카카오톡·카카오계정 로그인에 `nonce` 인자 |
| `google_sign_in` | 7.2.0(이미 씀) | — | `initialize`는 한 번만, `nonce`는 거기에만 |
| `jose` | 6.3.1 | — | 딸린 의존성 없음, MIT |

함께 설치해 빌드해 보지는 않았다(미확인, plan §C).

Android 자동 백업: 기본이 켜짐이고 `shared_preferences`가 들어간다. 출처 <https://developer.android.com/identity/data/autobackup> (2026-12-16 확인).

## 8. 휴대폰 번호 확인

| | 문자 인증번호 | 본인확인서비스 |
|---|---|---|
| 아는 것 | 그 번호를 지금 가지고 있음 | 이름·생년월일·통신사 명의까지 |
| 받는 정보 | 번호 | 이름·생년월일·성별, CI/DI 등 |
| 업체 | 문자 업체 하나 | 본인확인 대행사 계약 |
| 비용 | 솔라피 SMS 18원/건, 부가세 별도 | 휴대폰 본인확인 단가 미확인 |

출처: 솔라피 요금 <https://solapi.com/pricing> (2026-12-16 확인). 포트원 글 <https://blog.portone.io/authorization-payment-2>에는 다른 상품인 KG이니시스 통합본인인증이 건당 40원이라는 2024년 안내만 있다(업체 공식 요금표가 아닌 2차 자료).

- 발신번호 사전 등록 조건과 필요한 서류: 미확인. 업체에 물어야 한다.
- 이 서비스가 법으로 본인확인을 해야 하는지: 미확인. 법률 검토 항목이다.

## 9. 만 14세 미만

출처: 개인정보 보호법 제22조의2(2023-03-14 신설) <https://elaw.klri.re.kr/kor_service/lawViewMultiContent.do?hseq=62389>, 시행령 제17조의2 <https://www.law.go.kr/LSW/lsLinkCommonInfo.do?lspttninfSeq=182193> (2026-12-16 확인)

- 법 제22조의2 ①: 만 14세 미만 아동의 개인정보를 처리하려고 이 법에 따른 동의를 받아야 할 때는 법정대리인의 동의를 받아야 하고, 법정대리인이 동의했는지 확인해야 한다.
- ②: 동의를 받는 데 필요한 최소한의 정보는 법정대리인의 동의 없이 아동에게서 직접 받을 수 있다. 시행령은 이것을 법정대리인의 성명과 연락처로 정한다.
- 시행령 제17조의2 ①: 동의 확인 방법은 법정대리인의 휴대전화 문자 알림, 카드 정보, 휴대전화 본인인증, 서면, 전자우편, 전화 등이다.
- 조문은 가입하는 사람의 나이를 어떻게 확인하라고 정하지 않는다. **"만 14세 이상이에요"를 직접 누르게 하는 것으로 충분한지는 조문만으로 알 수 없다. 법률 검토가 필요하다(OD-13).**
- 법 원문은 법제연구원 법령 사이트에서 읽었다. 그 뒤의 개정 여부는 확인하지 못했다.

## 10. 확인하지 못한 것

1. 탈퇴 뒤에도 남겨야 하는 기록이 있는지(법률).
2. 휴대폰 본인확인 단가, 문자 발신번호 등록 조건.
3. 새 앱 패키지 셋과 기존 `msal_auth`·`google_sign_in`을 함께 넣은 실제 빌드.
4. iOS Google ID 토큰의 `aud` 값.
5. 한국 개발자가 iOS 앱만으로 Apple 로그인을 쓸 때 서버 알림 주소가 필수인지.
6. 전화사와 AI 제공자가 통화 기록을 얼마나 두는지, 탈퇴 때 지워 달라고 할 수 있는지.
7. 만 14세 이상 직접 확인만으로 충분한지, 로그인을 먼저 요구하는 것을 Apple 심사가 받아들이는지, 서버가 ID 토큰을 검증만 하는 것을 5.1.1(v)의 "토큰 저장"으로 보지 않는지.
8. 실제 카카오 ID 토큰의 `aud` 값, Apple `event_time`의 실제 단위, 우리가 부른 폐기 뒤 Apple 알림이 오는 때.
9. `jose`에서 서명 끝 글자를 바꾼 토큰이 통과하는지.
10. Apple이 서버 알림에 실패 응답을 받으면 다시 보내는지, 카카오의 재전송 횟수와 웹훅이 꺼지는 기준(카카오 문서는 다시 보낸다고만 하고 숫자가 없음).
11. iPhone 백업에 `shared_preferences`의 대화 기록이 들어가는지(실제 기기).
12. 빌드 결과물에서 시험 버튼 문자열을 찾는 명령(plan §D)이 실제 빌드에서 맞는지.
13. 카카오 설정에서 연결을 끊은 것을 법에서 동의 철회로 보는지.
