# SPEC-AUTH-001 설계

판 0.1.0(2026-12-16). 권장안(spec §5)을 기준으로 쓴다. 코드 줄 번호는 `a3dc402` 기준이다.

## 1. 구조

```
server/src/
├── auth/
│   ├── principal.ts         Principal, OWNER_USER_ID = "owner"
│   ├── authenticator.ts     Authenticator 포트
│   ├── staticToken.ts       지금의 API_TOKEN 검사를 옮김
│   ├── session.ts           접근·갱신 토큰 발급, 교체, 재사용 탐지
│   ├── identity/            IdentityProvider 포트, kakao·apple·google·fake
│   ├── phone/               PhoneCodeSender 포트, 문자 업체·fake
│   └── withdrawal.ts        탈퇴 단계
├── store/
│   ├── taskStore.ts …       지금의 JSON 저장소(static 전용으로 남음)
│   └── sqlite/              AccountStore, TaskStore, RunStore, RoutineStore, UsageStore
packages/kolbi_core/lib/src/network/auth_token_provider.dart
app/lib/features/account/    소개, 로그인, 동의, 번호 확인, 계정, 탈퇴
app/lib/shell/session.dart   로그인 상태, 라우터 문지기, 기기 자료 정리
```

`auth`는 `domain`만 import한다(11 §4.2). 저장소와 통화 취소는 포트로 받아 `container.ts`가 잇는다.

```ts
export interface Principal {
  tenantId: string;            // "first-party"
  appId: string;               // "kolbi-app"
  userId: string;              // static: "owner", accounts: 계정 UUID
  scopes: readonly string[];
  via: "static-token" | "user-session";
}
export interface Authenticator {
  authenticate(request: { headers: Record<string, string | string[] | undefined>; url: string }): Promise<Principal | null>;
}
```

11 §6.2의 모양을 따르고, 쓰지 않는 `sdk-session`·`hub` 값은 그 SPEC에서 더한다.

## 2. 인증을 거는 자리 (REQ-001)

지금은 `request.url.startsWith("/v1/")`로 판단한다. 라우터가 고른 경로가 아니라 들어온 글자를 보는 것이 문제의 원인이다.

- 고친 뒤: `/v1` 경로를 모두 한 플러그인 묶음에 등록하고 그 묶음에 `onRequest`를 단다. 라우터가 그 묶음의 경로를 고르면 주소 꼴과 상관없이 인증이 돈다.
- 공개 경로는 경로 설정 `config: { public: true }`로 표시한다. 시험은 등록된 경로를 모두 모아 공개 표시가 REQ-001의 넷과 같은지 본다.
- PR⓪은 묶음으로 옮기지 않고 판단 기준만 `request.routeOptions.url`(라우터가 고른 경로)로 바꾼다. 맞는 경로가 없으면 지금처럼 404다. `/v1/`로 시작하는 없는 경로는 지금 토큰 없이 401이므로, 원래 주소 검사도 함께 남겨 이 응답을 지킨다.
- 제공자 콜백 경로는 지금처럼 `/v1` 밖에 있고 자기 인증을 쓴다.

## 3. 로그인과 토큰

### 3.1 흐름

```
앱  → POST /v1/auth/challenge {provider}            → {challengeId, nonce}          10분, 한 번
앱  → 제공자 SDK 로그인(nonce)                        → idToken (Apple은 authorizationCode도)
앱  → POST /v1/auth/login {provider, challengeId, idToken, authorizationCode?}
서버: 공개키로 검증 → 쓴 토큰인지 확인 → (provider, sub) 계정 찾기/만들기
     Apple이면 authorizationCode를 auth/token에 보내 갱신 토큰을 받아 암호화 저장
서버 → {accessToken, accessExpiresAt, refreshToken, account, next: ["consent","phone","name"]}
```

| 제공자 | `iss` | `aud` | 공개키 | `nonce` | 서버가 두는 값 |
|---|---|---|---|---|---|
| 카카오 | `https://kauth.kakao.com` | 네이티브 앱 키 | `https://kauth.kakao.com/.well-known/jwks.json` | 필수 | `sub`(회원번호) |
| Apple | `https://appleid.apple.com` | 번들 ID | `https://appleid.apple.com/auth/keys` | 필수 | `sub`, 암호화한 갱신 토큰 |
| Google | `accounts.google.com` 또는 `https://accounts.google.com` | 서버·iOS 클라이언트 ID | `https://www.googleapis.com/oauth2/v3/certs` | 없음(아래) | `sub` |

- 세 제공자 모두 RS256만 받는다. 공개키는 라이브러리의 캐시를 쓴다(카카오는 너무 잦은 요청을 막을 수 있다고 안내한다).
- **Google의 `nonce`.** `google_sign_in` 7.2.0은 `initialize`에서만 `nonce`를 받고 `initialize`는 앱 실행마다 한 번만 부를 수 있다. 로그인마다 다른 값을 줄 수 없다. 그래서 모든 제공자에 공통으로 "쓴 ID 토큰의 해시를 만료까지 기억해 다시 받지 않음"과 "발급 10분 이내"를 건다.
- **이메일·이름.** 요청하지 않는다(Apple 이름 포함). 이름은 O03 화면에서 받는다. 이메일이 없어도 되므로 카카오 개인정보 동의항목 심사가 필요 없다.
- Apple 코드 교환이 실패해도 ID 토큰이 맞으면 로그인은 된다. 폐기용 토큰이 없다고 적어 두고 다음 Apple 로그인 때 다시 받는다.

### 3.2 콜비 토큰

- 접근·갱신 토큰은 각각 `randomBytes(32)`의 base64url. 저장은 SHA-256 해시. 값이 충분히 길어 느린 해시가 필요 없다.
- 접근 30분. 갱신 90일(쓸 때마다 연장). 자주 쓰지 않는 사용자가 다시 로그인하는 일을 줄이려는 값이며 설정(`ACCESS_TOKEN_TTL_SEC`, `REFRESH_IDLE_DAYS`)으로 바꾼다.
- **교체와 재사용(RFC 9700 §4.14.2).** 갱신할 때마다 새 토큰을 주고 앞 토큰과의 관계를 남긴다.

| 온 토큰 | 처리 |
|---|---|
| 지금 쓰는 갱신 토큰 | 새 쌍 발급, 앞 것 무효 |
| 바로 앞 토큰, 교체 60초 안, 새 토큰 미사용 | 쓰이지 않은 새 토큰을 버리고 다시 발급 |
| 그 밖의 무효 토큰 | 그 로그인(family) 전체 폐기, 401 `session_revoked` |
| 모르는 토큰·만료 | 401 `session_expired` |

- 시도 제한(추정값, 설정으로 바꿈): 로그인·`challenge`는 IP당 1분 10회, 갱신은 IP당 1분 60회. 통신사는 여러 사람이 IP 하나를 함께 쓰므로 갱신을 넉넉히 둔다. 프록시 뒤에서는 `TRUST_PROXY`로 지정한 프록시의 전달 주소만 믿는다.
- 교체는 한 트랜잭션이다. 접근 토큰이 폐기되면 그 로그인의 실시간 연결을 닫는다.

### 3.3 경로

| 경로 | 인증 | 하는 일 |
|---|---|---|
| `GET /v1/auth/config` | 공개 | `{mode, providers}`. 개발 빌드가 서버 방식을 알아볼 때만 쓴다 |
| `POST /v1/auth/challenge` | 공개 | `nonce` 발급 |
| `POST /v1/auth/login` | 공개 | 로그인 |
| `POST /v1/auth/refresh` | 공개(갱신 토큰) | 교체 |
| `POST /v1/auth/logout` | 필요 | 이 로그인 폐기 |
| `GET /v1/account` | 필요 | 로그인 방법, 가린 번호, 남은 단계 |
| `POST /v1/account/consents` | 필요 | 약관·개인정보 판과 시각 |
| `POST /v1/account/phone/start`, `/phone/verify` | 필요 | 번호 확인(PR④) |
| `POST /v1/account/withdraw` | 필요 | 탈퇴. `{confirm: true, hangUp: boolean}` |
| `POST /webhooks/apple`, `/webhooks/kakao/unlink` | 제공자 서명·키 | REQ-018. `/v1` 밖 |

`static`에서는 계정 경로를 등록하지 않는다(404). `GET /v1/auth/config`만 `{"mode":"static"}`을 준다.

## 4. 경로별 분리 (REQ-008~012)

규칙은 하나다. **남의 기록은 없는 기록과 같다.** 403을 쓰지 않는다.

| 경로 | 지금 남의 자료에 닿는 길 | 고친 뒤 | 시험 |
|---|---|---|---|
| `GET /v1/config` | 없음(공용 값) | 그대로 | AC-008 |
| `GET /v1/tasks` | 전체 목록 | 내 것만 | AC-008 |
| `POST /v1/tasks` | 멱등 키를 모든 작업에서 찾음 → 남의 작업이 돌아옴 | (사용자, 키)로 찾음 | AC-010 |
| `GET·DELETE /v1/tasks/:id` | ID만 맞으면 됨 | 주인 확인, 아니면 404 | AC-008 |
| `POST /v1/tasks/:id/approve-plan·cancel·reschedule·guidance` | 같음 | 404 | AC-008 |
| `POST /v1/tasks/:id/approvals/:approvalId` | 같음(남의 통화 승인) | 404 | AC-008 |
| `POST /v1/intake` | 모든 통화 기록에서 이름·번호를 찾음 | 내 기록만 | AC-010 |
| `POST /v1/lookup`, `/attachments/read`, `/mail/read`, `/places/search` | 자료는 없음. 한도를 함께 씀 | 사용자별 한도 + 전체 한도 | AC-012 |
| `GET·POST /v1/routines`, `POST·DELETE /v1/routines/:id`, `/pause`, `/resume` | 전체 목록, 10개 한도를 함께 씀 | 내 것만, 10개는 사용자별 | AC-008, 012 |
| `GET·POST /v1/runs` | 전체 최근 50개, 공용 멱등 키 | 내 것 중 50개, (사용자, 키) | AC-008, 010 |
| `GET·DELETE /v1/runs/:id`, `/approve-plan`, `/handoff-done`, `/cancel`, `/steps/:stepId/confirm` | ID만 맞으면 됨 | 404 | AC-008 |
| `GET /v1/runs/:id/evidence/:evidenceId` | 같음 | 실행 주인 확인 뒤 파일 읽기 | AC-011 |
| `GET /v1/stream` | 모든 기록과 이벤트 | 내 것만 | AC-009 |
| `/v1/account/*`, `/v1/auth/logout` | 새 경로 | 토큰의 주인만. 요청에 사용자 ID를 받지 않음 | AC-007, 017 |
| 전화사 콜백(`/v1` 밖) | 통화 ID로 찾음. 사용자 요청이 아님 | 그대로. 이벤트는 작업의 주인에게만 | AC-009 |

### 4.1 빠뜨리지 않게 하는 방법

- `CallService`·`RunService`·`RoutineService`의 바깥 메서드는 첫 인자로 `userId`를 받는다. 빼먹으면 형 검사에서 실패한다. 요청마다 값을 숨겨 나르는 방식(`AsyncLocalStorage`)은 빠진 곳을 조용히 넘기므로 쓰지 않는다.
- 저장소는 `listByUser(userId)`·`getOwned(userId, id)`와 배경 작업용 `listAll()`을 나눈다. `listAll()`은 스케줄러·복구·전체 한도·탈퇴만 부르고, `architecture.test.ts`가 부르는 파일을 확인한다.
- 이벤트 형에 `userId`를 필수로 넣는다. 보낼 때는 뺀다.
- 주인 칸은 응답에서 뺀다(`publicTask`·`publicRun`). 지금 응답과 바이트까지 같아야 하기 때문이다.
- 분리 시험은 등록된 경로 목록에서 표를 만든다. 새 경로를 더하고 표에 적지 않으면 시험이 실패한다.

### 4.2 배경 작업

- 예약 전화는 주인 칸이 작업에 있으므로 따로 나를 값이 없다. 예약 시각에 주인이 탈퇴 중이거나 번호가 미확인이면 걸지 않는다.
- 실행이 만드는 통화(`runCallStarter`)는 실행의 주인을 `calls.create`에 넘기고, 찾을 때도 그 주인 안에서 찾는다.
- 반복 알림은 기기가 울린다. 서버에는 주인 칸만 더한다. 로그아웃하면 기기의 알림 예약을 모두 지우고 다시 로그인하면 서버 목록으로 다시 만든다.
- 증거 파일 경로(`<root>/<runId>/…`)는 그대로 둔다. 실행 ID는 추측할 수 없는 UUID이고, 파일은 실행 주인을 확인한 뒤에만 읽는다.

## 5. 한도 (REQ-012)

| 항목 | 지금(서버 전체) | 사용자별(권장 OD-6) | 설정 이름 |
|---|---|---|---|
| 통화 하루 | 30, 최근 24시간, 저장된 작업에서 계산 | 10 | `USER_CALLS_PER_DAY` |
| 동시 통화 | 2 | 1 | `USER_CONCURRENT_CALLS` |
| 예약 대기 | 20 | 5 | `USER_PENDING_SCHEDULED` |
| 반복 알림 | 10 | 10 | 코드 상수 유지 |
| 조회 | 200, 메모리 | 30 | `USER_LOOKUP_PER_DAY` |
| 첨부 | 100, 메모리 | 20 | `USER_ATTACHMENT_PER_DAY` |
| 메일 | 50, 메모리 | 20 | `USER_MAIL_READ_PER_DAY` |
| 웹 | 500, 메모리 | 50 | `USER_WEB_PER_DAY` |
| 요청 해석(`intake`) | 없음 | 200 | `USER_INTAKE_PER_DAY` |
| 장소 검색 | 없음 | 100 | `USER_PLACE_SEARCH_PER_DAY` |

- `accounts`에서 하루는 서울 날짜로 세고 `usage(user_id, day, kind, count)`에 남긴다. 통화는 시작할 때 센다. 사용자 한도를 먼저, 전체 한도를 나중에 본다. 오류 코드는 지금의 `daily_limit` 등을 그대로 쓰고 전체 한도에 걸리면 `service_busy`다.
- `static`은 지금의 계산을 그대로 쓴다.
- 전체 한도 30·2는 지금 개발용 값이다. 출시 값은 REL-001이 전화사 회선 수를 보고 정한다.

## 6. 저장소 (OD-4)

| | (A) `node:sqlite` | (B) PostgreSQL | (C) JSON 유지 |
|---|---|---|---|
| 새 의존성 | 없음 | `pg`, DB 서버 운영 | 없음 |
| 공식 상태 | Node 22: 개발 중(1.1), 24.15 이상: 출시 후보(1.2) | 안정 | — |
| 지금 서버의 동기 규칙 | 맞음(동기 API) | 맞지 않음. 메모리 사본이나 서비스 고침 필요 | 맞음 |
| 사용자 하나 지우기 | 트랜잭션 하나 | 트랜잭션 하나 | 파일 전체 다시 쓰기 |
| 갱신 토큰 교체의 원자성 | 됨 | 됨 | 직접 만들어야 함 |
| 서버 여러 대 | 안 됨 | 됨 | 안 됨 |
| 소유자가 준비할 것 | Node 판 올리기(지금 로컬 23.7.0) | DB 만들기·백업·연결 정보 | 없음 |

**권장 (A).** 쓰는 방식:

- 표: `accounts`, `identities(provider, sub)`, `sessions`, `used_id_tokens`, `challenges`, `phone_codes`, `consents`, `usage`, `withdrawals`, `tasks(id, user_id, idempotency_key, updated_at, json)`, `runs(…)`, `routines(…)`. 기록 본문은 지금의 JSON 모양 그대로 한 줄에 하나씩 넣는다. 도메인 형을 표로 풀지 않는다.
- 기록 저장소는 지금처럼 메모리에 올려 두고 바뀐 줄만 쓴다. `TaskStore` 등 기존 포트를 구현하므로 서비스의 동기 규칙이 그대로다. 300ms 모아 쓰기와 종료 때 마지막 쓰기도 유지한다.
- 계정 쪽 포트(`AccountStore`·`UsageStore`)는 `Promise`를 돌려준다. 나중에 PostgreSQL로 바꿔도 부르는 쪽이 그대로다. 단, 통화 시작의 한도 검사는 동기 구간이라 메모리에 올린 사용량을 본다.
- 파일 권한 0600, WAL, 외래 키 켬. 스키마 판은 `PRAGMA user_version`.

**여러 서버로 갈 때 다시 갈아엎는가.** 저장소 어댑터와 별개로 세 가지가 남는다. ① 통화 세션과 승인 대기가 메모리에 있어 그 통화를 가진 서버로 보내야 한다. ② 이벤트를 서버 사이에 전해야 한다. ③ 스케줄러가 한 대에서만 돌아야 한다. 이 셋은 PostgreSQL을 지금 골라도 남는 일이다. 이 SPEC이 만드는 주인 칸·사용자별 조회·포트·계정 스키마는 그대로 쓴다. 다시 만드는 것은 SQLite 어댑터와 기록 저장소의 메모리 사본이다.

## 7. 지우는 것 (REQ-017, 018, 022)

| 자료 | 어디 | 로그아웃 | 탈퇴 |
|---|---|---|---|
| 접근·갱신 토큰 | 서버, 기기 보안 저장소 | 이 기기 로그인만 폐기 | 모든 로그인 폐기 |
| 계정, 제공자 `sub`, 동의 기록, 확인된 번호 | 서버 | 남음 | 지움 |
| 통화 작업(대화 글, 승인, 결과, 상대 번호) | 서버 | 남음 | 지움 |
| 실행 기록과 증거 파일 | 서버 | 남음 | 지움(파일 폴더까지) |
| 반복 알림 | 서버 | 남음 | 지움 |
| 예약 전화 | 서버 | **그대로 걸림**(로그아웃 창에서 알림) | 취소 |
| 진행 중인 통화 | 서버, 전화사 | 이어짐(창에서 알림) | 끊은 뒤 지움 |
| 오늘 사용량 | 서버 | 남음 | 익명 값으로 그날 끝까지, 뒤에 지움 |
| 대화 기록 `chatHistory.*` | 기기 | 남기고 숨김, 고르면 지움(OD-10) | 지움 |
| 이름·회신 번호·동의·연결 설정 | 기기 | 지움 | 지움 |
| 기기 알림(반복·예약) | 기기 | 취소 | 취소 |
| 첨부·화면 캐시 | 기기 | 지움 | 지움 |
| 메일·캘린더 연결 | 기기 | 기기에서 로그아웃만 | Google은 허가 거두기, Microsoft는 로그아웃 + 계정 권한 화면 안내 |
| Apple 로그인 허가 | Apple | 그대로 | 서버가 `auth/revoke` |
| 카카오 연결 | 카카오 | 그대로 | 서버가 관리자 키로 연결 끊기 |
| Google 로그인 허가 | Google | 기기에서 로그아웃 | 앱이 허가 거두기(되면) |

콜비가 지울 수 없는 것도 탈퇴 화면에 적는다: 휴대폰 캘린더에 넣은 일정, 전화로 이미 잡은 예약, 전화사와 AI 제공자가 자기 정책대로 두는 기록(내용은 REL-001의 처리방침과 맞춤).

### 7.1 탈퇴 순서

1. `withdrawals`에 줄을 만들고 계정을 `withdrawing`으로 바꾼다. 이때부터 계정 경로 밖의 요청은 401.
2. 예약 전화 취소, 실행 취소, 진행 중 통화 끊기. `hangUp: false`인데 통화 중이면 아무것도 바꾸지 않고 409 `call_in_progress`.
3. 끊김을 기다린다(최대 15초). 넘으면 끊김으로 보고 간다. 뒤늦게 온 콜백은 없는 작업으로 처리된다.
4. 증거 파일을 지우고 한 트랜잭션으로 줄을 모두 지운다. 메모리 사본과 이벤트 구독도 지운다.
5. Apple 갱신 토큰·카카오 `sub`만 `withdrawals`에 남겨 폐기를 부른다. 성공하면 지우고, 실패하면 간격을 늘려 다시 한다. 7일 뒤에는 실패해도 지운다.

서버가 꺼지면 시작할 때 `withdrawals`를 보고 이어서 한다. 앱은 1단계 뒤 바로 기기 자료를 지우고 "탈퇴했어요"를 보인다. 같은 제공자로 다시 로그인하면 새 계정이다.

재가입으로 한도를 되돌리지 못하게, 오늘 사용량은 `HMAC(서버 비밀, provider + sub)`에 붙여 서울 날짜가 바뀔 때까지만 둔다. 탈퇴 화면에 "오늘 사용 횟수만 하루 동안 남아요"라고 적는다.

### 7.2 제공자 알림 (OD-9 (A))

- Apple: `consent-revoked`·`account-deleted`를 받으면 서명·`iss`·`aud`를 확인하고 탈퇴를 시작한다. 이메일 알림은 무시한다.
- 카카오: 연결 해제 웹훅의 `Authorization` 관리자 키를 일정 시간 비교로 확인한다. 3초 안에 200을 줘야 하므로 탈퇴는 뒤에서 한다. 모르는 사용자여도 200이다.
- 탈퇴 중 우리가 부른 폐기 때문에 온 알림은 이미 없는 계정이므로 아무 일도 하지 않는다.
- 이 알림에는 [확인]을 받을 화면이 없다. 진행 중인 통화는 끊는다.

## 8. 휴대폰 번호 (REQ-015, 016)

- 한국 휴대폰 번호(`010`)만 받는다. `E.164`로 저장하고 화면에는 `010-****-1234`로 보인다.
- 인증번호는 `randomInt`로 6자리. 저장은 서버 비밀을 넣은 HMAC(숫자 6자리는 단순 해시로 풀 수 있음). 3분, 5회.
- 제한: 번호당 하루 5통·1분에 1통, 계정당 하루 5통, IP당 하루 20통, 서버 전체 하루 500통.
- 응답은 그 번호가 다른 계정에 있는지 말하지 않는다.
- 번호는 주인이 바뀔 수 있다. 새 계정이 같은 번호를 확인하면 앞 계정의 번호 확인만 풀린다. 기록은 옮기지 않는다.
- 회신 번호: `accounts`에서는 앱이 보낸 `callbackNumber`가 확인된 번호와 다르면 400. 앱은 확인된 번호를 보여 주고 바꾸려면 확인 절차로 보낸다.
- 막는 자리는 통화 시작과 예약이다(`approvePlan`, `autoStart`, 예약 만들기, 실행이 거는 통화). 계획 카드까지는 만들 수 있다. 연습 서버(`simulated`)에서는 막지 않는다.
- `PhoneCodeSender` 포트 뒤에 문자 업체 하나와 가짜 발송기를 둔다. 가짜 발송기는 정해진 값 `000000`을 쓰고 실제 통화 서버에서는 켤 수 없다.

## 9. 앱

### 9.1 토큰 (REQ-019)

```dart
abstract interface class AuthTokenProvider {
  Future<String?> token();
  Future<void> invalidate();
}
```

- `StaticTokenProvider`는 지금 헤더와 같다. `SessionTokenProvider`는 만료 1분 전이면 먼저 갱신한다. 갱신은 하나만 돌고 나머지는 같은 결과를 기다린다.
- `ApiClient`는 401이면 `invalidate()` 뒤 한 번만 다시 보낸다. 멱등 키가 있는 요청은 같은 키로 보낸다. 401은 처리 전에 나므로 다른 쓰기 요청도 다시 보내도 된다.
- `LiveChannel`은 고정 주소 대신 연결할 때마다 주소와 헤더를 만드는 함수를 받는다. `accounts`에서는 `Authorization` 헤더를 쓰고 `?token=`은 서버가 거부한다. `static`과 웹은 지금처럼 주소에 붙인다.
- 보관: iOS Keychain(`first_unlock_this_device`), Android Keystore로 암호화한 저장소. 접근 토큰은 메모리에만 둔다.
- 새로 설치: iOS Keychain은 앱을 지워도 남을 수 있다. `shared_preferences`에 설치 표시가 없으면 Keychain 토큰을 지우고 시작한다.
- Android 자동 백업은 기본이 켜짐이고 `shared_preferences`도 백업한다. 보안 저장소 파일과 대화 기록을 백업에서 뺀다(`fullBackupContent`, `dataExtractionRules`).

### 9.2 만료와 실패 (REQ-020)

| 상황 | 앱 |
|---|---|
| 접근 토큰 만료 | 사용자 모르게 갱신하고 다시 보냄 |
| 갱신 중 통신 실패 | 로그인 유지. "잠시 연결이 안 돼요. 다시 시도해 주세요." |
| `session_expired`·`session_revoked` | 로그인 화면. "다시 로그인해 주세요. 기록은 그대로 있어요." |
| 위 상황에서 통화 중 | 같은 화면에 "전화는 계속되고 있어요. 로그인하면 이어서 볼 수 있어요." |
| 통화 중 승인 버튼을 눌렀는데 만료 | 갱신 뒤 같은 승인을 다시 보냄. 로그인까지 필요하면 로그인 뒤 승인 카드로 돌아감. 그사이 제한 시간이 지나면 지금 규칙대로 처리 |
| 다시 로그인했는데 다른 계정 | 앞 계정의 기기 자료를 지우고 홈으로 |

통화는 서버에서 돌아가므로 앱의 로그인 상태와 상관없이 이어진다.

### 9.3 화면 (REQ-021, 022)

- 순서: O01 소개 → O02 약속 → O04 로그인 → 동의 → 번호 확인([나중에 할게요]) → O03 이름 → 홈. 권한은 묻지 않는다.
- 로그인 화면: 공식 버튼 모양과 순서 카카오, Apple(iPhone), Google. 이 기기에서 마지막으로 쓴 방법이 있으면 버튼 위에 "지난번에는 카카오로 로그인했어요". 취소하면 조용히 돌아오고, 실패하면 "로그인하지 못했어요. 다른 방법으로 해 주세요".
- 라우터 문지기 하나가 로그인 전의 모든 주소를 로그인으로 보내고 끝나면 원래 주소로 돌려보낸다.
- 큰 글자: 화면은 스크롤되고 버튼은 글자에 따라 높이가 늘어난다. 고정 높이를 쓰지 않는다. 화면 읽기: 제목은 머리글, 소개는 "2장 중 1장", 인증번호 칸은 한 칸 입력이고 문자 자동 채우기를 쓴다, 남은 시간은 30초마다만 읽는다.
- 계정 화면: 로그인 방법, 확인된 번호와 [번호 바꾸기], [로그아웃], [탈퇴하기].
- 탈퇴: 지울 것·남는 것 목록 → 예약·통화가 있으면 그 줄을 맨 위에 → 확인란 "모두 지워지는 것을 이해했어요" → 빨간 버튼 [탈퇴하고 모두 지우기]. 글자를 따라 치게 하지 않는다.

### 9.4 기기 자료의 주인

- 지금의 `localProfileId`를 계정 ID로 바꾼다. 대화 기록은 `chatHistory.<계정 ID>`에 쌓인다.
- 처음 로그인한 계정 한 번만 기존 `chatHistory.<기기 프로필>`을 이어받는다. 이어받았다는 표시를 남긴다.
- 시작할 때 다른 프로필을 지우는 지금 동작(`purgeOtherProfiles`)은 로그인된 뒤에만 돌린다. 로그아웃 상태에서 돌면 남겨 둔 기록이 지워지기 때문이다.

### 9.5 출시 빌드 (REQ-023)

- 개발 설정은 `!kReleaseMode || KOLBI_DEV_SETTINGS=true`일 때만 보인다. 소유자가 자기 휴대폰에서 출시 모드로 개발할 때만 이 값을 준다.
- 출시 빌드는 `CALLMATE_SERVER_URL`만 쓴다. 비었거나 `https`가 아니면 시작 화면에 "앱을 최신 버전으로 업데이트해 주세요"를 보이고 서버를 부르지 않는다. 저장된 서버 주소와 토큰은 지운다. `CALLMATE_API_TOKEN`은 읽지 않는다.

| 코드 | 지금 문구 | 바꿀 문구 |
|---|---|---|
| `network` | 서버에 연결할 수 없어요. 설정에서 서버 주소를 확인해 주세요. | 잠시 연결이 안 돼요. 다시 시도해 주세요. |
| `unauthorized` | API 토큰이 올바르지 않아요. 설정에서 확인해 주세요. | 다시 로그인해 주세요. |
| `daily_limit`(사용자) | 지금 문구 유지 | 오늘 쓸 수 있는 횟수를 다 썼어요. 내일 다시 해 주세요. |
| `service_busy` | — | 지금은 이용하는 분이 많아요. 잠시 뒤 다시 해 주세요. |
| `phone_verification_required` | — | 전화를 걸려면 휴대폰 번호를 먼저 확인해 주세요. [번호 확인하기] |

개발 빌드는 지금 문구를 유지한다.

### 9.6 Google 로그인과 메일 연결 (REQ-024)

`GoogleSignIn.instance`는 앱에 하나뿐이고 지금 `PlatformGoogleAuth`가 혼자 쓴다.

- 초기화와 호출을 `GoogleSignInGate` 하나로 모으고, 로그인과 연결이 각각 얇은 어댑터로 쓴다. 로그인은 `authenticate()`의 ID 토큰만 쓴다.
- 연결할 때 Google 계정 ID를 기기에 적는다. 조용한 로그인이 다른 계정을 돌려주면 그 토큰을 쓰지 않고 "다시 연결"로 바꾼다. 로그인 A, 메일 B인 사람이 A의 메일을 읽게 되는 일을 막는다.
- 연결 끊기(`disconnect`)는 콜비에 준 Google 허가 전체를 거둔다. 콜비 로그인은 우리 토큰으로 이어지므로 그대로다. 다음 Google 로그인 때 동의 화면이 다시 보일 수 있다.

## 10. 새 의존성

| 패키지 | 이유 | 대안과 고르지 않은 이유 |
|---|---|---|
| `jose` 6.3.1 (서버, MIT, 딸린 의존성 0) | 세 제공자의 공개키 가져오기·캐시·검증, Apple용 ES256 서명 | `google-auth-library`: Google만 되고 딸린 패키지 6개. `node:crypto`로 직접: 검증 순서를 직접 만들어야 함 |
| `flutter_secure_storage` 11.2.0 | 갱신 토큰을 Keychain·Keystore에 둠 | `shared_preferences`: 평문. 직접 만든 플랫폼 코드: 두 플랫폼을 따로 관리 |
| `kakao_flutter_sdk_user` 2.1.0 | 카카오톡 앱 로그인, `nonce` 지원 | 브라우저 방식만 쓰기: 카카오톡이 있는 휴대폰에서도 계정을 쳐야 함 |
| `sign_in_with_apple` 8.2.0 | iOS 시스템 로그인과 `nonce` | Swift로 직접: 가능하지만 시험·관리 코드가 늘어남 |

이미 있는 `google_sign_in` 7.2.0을 로그인에도 쓴다. 요청 횟수 제한은 새 패키지 없이 만든다(문자 제한은 어차피 저장소에 세야 함).

## 11. 가짜 제공자

- 서버 `FAKE_LOGIN=true`: `fake` 제공자를 켠다. 토큰은 시험용 키로 서명한 진짜 ID 토큰이라 검증 코드를 그대로 지난다. `kat`과 함께면 시작 거부.
- 앱 `KOLBI_FAKE_LOGIN=true`: 로그인 화면에 시험 사용자 A·B 버튼. 출시 빌드에서는 컴파일 조건으로 빠진다.
