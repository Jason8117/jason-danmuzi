# SPEC-AUTH-001 sync 감사 1차

- 감사 대상: `feat/SPEC-AUTH-001-sync` HEAD `a8673cc`(base origin/main `1d29e70`). 커밋 `d86f21a`(제품 문서·README·`.moai/project`·에픽·progress §G), `c308fc4`(SPEC 본문 0.2.3), `a8673cc`(`server/.env.example` 주석)
- 감사일: 2026-12-26. 평가 프로필: `default`(spec 머리말에 `evaluator_profile` 없음)
- 방법: `git diff 1d29e70..a8673cc`를 모두 읽고, 문서에 적힌 사실을 표본으로 뽑아 `1d29e70` 코드에서 grep·read로 대조했다. 새 AC 하위 항목은 시험 이름과 단언을 직접 찾았고, 서버 전체 시험·형 검사와 앱 계정 시험을 다시 돌렸다. `server/.env`, `server/data`, 8787 서버, 외부 네트워크는 쓰지 않았다. `sync..HEAD` 사이에 `server/src`·`app`·`packages` 변경은 0줄이다(`git diff --stat 1d29e70..HEAD -- server/src app packages` 출력 없음).

## 판정: PASS (87점)

| 차원 | 비중 | 점수 | 근거 |
|---|---|---|---|
| Functionality | 40% | 90 | REQ 25·AC 25가 1:1이고 progress §E.2에 AC-001~AC-025가 모두 나온다. 새 하위 항목 9개 모두 실제 시험이 있다. FAIL인 AC 없음 |
| Security | 25% | 92 | Critical·High 없음. diff에 실제 키·이메일·`/Users/` 경로 없음. `.env.example`의 새 값은 모두 빈 칸 |
| Craft | 20% | 82 | 서버 151파일 2,923개, 앱 `account_test.dart` 105개 통과, `tsc --noEmit` 문제 없음. 커버리지는 이번에도 못 잼 |
| Consistency | 15% | 80 | 코드와 맞지 않는 사실은 찾지 못함. 다만 sync 커밋끼리 어긋난 곳(판 0.2.2 표기, progress §G 첫 문단)과 같은 행 안의 모순 하나가 있음 |

Must 0, Should 5, Nit 7. 병합을 막는 지적은 없다. S-1과 S-2는 이 브랜치에서 문서 몇 줄만 고치면 되므로 status를 `completed`로 올리기 전에 고치기를 권한다.

## 지적

### Should

**S-1. SPEC 판이 0.2.3으로 올랐는데 제품 문서는 아직 0.2.2라고 적는다** (`docs/product/12_IMPLEMENTATION_PLAN.md:222`, `.moai/specs/EPIC-KOLBI-APP/overview.md:3`, optional)
- 근거: `d86f21a`이 "spec frontmatter는 감사 뒤에 바꾸므로 아직 `in-progress` 0.2.2다"라고 쓴 뒤 `c308fc4`가 `spec.md` 머리말을 `version: "0.2.3"`, `updated: 2026-12-26`으로 바꿨다. 두 커밋의 순서 때문에 생긴 어긋남이다.
- 고칠 방향: 두 곳을 "0.2.3"으로 고친다. status를 `completed`로 올릴 때 같은 줄과 §2 표(에픽 88행, 12 §1 표 71행)의 "sync 감사 대기"도 함께 바꾼다.

**S-2. AC-002에 `e.`가 둘 있다** (`.moai/specs/SPEC-AUTH-001/acceptance.md:33-34`, optional)
- 근거: 새로 넣은 "e. [④] 솔라피 설정 없음…"이 기존 "e. PR④ 뒤 `accounts` + `kat`은…" 앞에 들어가 같은 기호가 두 번이다. progress §G와 spec HISTORY가 "AC-002 e"를 근거로 적어 어느 항목인지 갈린다.
- 고칠 방향: 새 항목을 `g`로 붙이거나 뒤 항목을 차례로 밀고, progress §G의 "AC-002 e(새로, 넓힘)"를 같은 기호로 맞춘다.

**S-3. 10의 Phase 0 행이 같은 행 안에서 모순된다** (`docs/product/10_PRODUCT_PLAN.md:298`, optional)
- 근거: "이번에 만드는 것" 칸에 "2026-12-26 SPEC-AUTH-001로 계정·로그인(F-ACCT-01), 사용자별 저장소, 탈퇴, 번호 확인, 개발용 설정 숨김을 만들었다"를 더했는데, "뒤로 미루는 것" 칸에는 같은 항목(계정·로그인 F-ACCT-01·06, 사용자별 저장소, 개발용 설정 숨김)이 그대로 남았다.
- 고칠 방향: "뒤로 미루는 것"에서 구현된 항목을 빼고 푸시(F-NOTI-01), 법률 고지(F-TRUST-02·03), 다중 인스턴스 저장소만 남긴다.

**S-4. README의 `FAKE_SMS` 행이 시작 거절 조건 일부만 적는다** (`README.md:365`, optional)
- 근거: README는 "실제 전화나 솔라피 설정과 함께 쓰면 서버가 켜지지 않습니다"까지만 적는다. 코드(`server/src/config.ts:254-263`)는 `NODE_ENV=production`, 루프백이 아닌 `HOST`, `PUBLIC_BASE_URL`과 함께여도 거절한다. design §8, AC-002 e(새), 11 §8 S-13("이 컴퓨터의 연습 서버에서만")은 맞게 적었다. 바로 위 `FAKE_LOGIN` 행은 다섯 조건을 다 적어 두 행의 무게가 다르다.
- 고칠 방향: `FAKE_LOGIN` 행처럼 "운영(`NODE_ENV=production`), `PUBLIC_BASE_URL`과 함께 쓰거나 `HOST`가 이 컴퓨터 주소가 아니어도 켜지지 않습니다"를 더한다.

**S-5. 제품 문서의 회신 번호·소유자 몫 요약이 2026-12-26 결정의 핵심 조건을 빠뜨린다** (`docs/product/11_ARCHITECTURE.md:926`, `docs/product/12_IMPLEMENTATION_PLAN.md:228`·`:240-245`, optional)
- 근거 ①: 소유자 결정 (2)는 "실제 전화 서버에서는 **거는 순간의** 확인된 번호를 쓰고 **저장하지 않음**, 연습 서버는 **입력값 그대로**"다. spec REQ-016·design §8·AC-016 e·f는 이를 정확히 적었고 코드(`callService.ts:1052-1055`의 `withConfirmedCallback`은 `requirePhone`일 때만 채움, `:699-700`은 건 뒤에만 작업에 남김)와 시험(`phoneGate.test.ts`의 'PR④ re-review S-B' 둘, 'a practice accounts server takes a number nobody confirmed, and fills in none')도 맞다. 그러나 11 §4.16은 "앱이 회신 번호를 보내지 않으면 확인된 번호로 채우고"만, 12 §2.8a는 "회신 번호는 확인된 번호로 자동으로 채운다"만 적는다. 연습 서버 예외와 "저장하지 않아 승인 대기·예약 중 번호를 바꾸면 새 번호로 걸림"이 빠졌다. 12 §2.8a는 이 줄을 "소유자 결정 2026-12-26"으로 밝혀 적으므로 결정의 조건까지 담는 편이 맞다. (에픽 §4, 10 F-ACCT-06 행은 한 줄 요약이라 그대로 둬도 된다.)
- 근거 ②: 12 §2.8a의 "소유자 몫"(1~5)에는 제공자 콘솔 **등록**과 문자 업체 계약은 있으나, 등록 뒤 실제 토큰으로 로그인·탈퇴·제공자 알림을 확인하는 일과 실기기 글꼴·글자 크기 확인은 "남은 위험"에만 있다. 에픽 §5의 "AUTH-001에서 넘긴 일" ①·③은 이 둘을 소유자 확인으로 적어, 두 문서가 소유자 몫의 범위를 다르게 적는다.
- 고칠 방향: 11 §4.16과 12 §2.8a의 회신 번호 문장에 "거는 순간의 번호, 작업에 저장하지 않음. 연습 서버는 입력한 번호 그대로"를 더한다. 12 §2.8a 소유자 몫에 "6. 등록 뒤 실제 계정으로 로그인·탈퇴·제공자 알림 확인(REL-001 전)", "7. 실기기에서 로그인·번호 확인 화면 확인"을 더한다.

### Nit

- **N-1** `progress.md:1057`(§G 첫 문단)은 "문서만 고친 커밋 하나를 더했다. spec·plan·acceptance·design 본문과 spec 머리말(`status`·`version`)은 고치지 않았다"인데, 같은 절 아래 "SPEC 본문 0.2.3 반영"과 커밋 `c308fc4`는 본문과 `version`을 고쳤다. 첫 문단을 "커밋 셋"으로 고치고 `status`만 안 고쳤다고 적는다. §E.4의 `sync_commit_sha: pending-backfill`도 채운다(`d86f21a`·`c308fc4`·`a8673cc`).
- **N-2** README 235행과 tech.md·12 §2.8a는 연습 서버 하한을 "Node.js 22.13 이상"이라 적는다. `nodeVersion.ts:11`은 23줄에서 23.0~23.3을 거절한다(주석 "23.4 on the 23 line"). "22.13 이상(23줄은 23.4 이상)"으로 적는다.
- **N-3** `11_ARCHITECTURE.md:1095` "`http/app.ts`의 `onRequest` 훅(`:140`)" — 지금 `onRequest`는 `app.ts:328`이다. 이번 sync가 같은 절(§6.2)을 고쳤으므로 줄 번호를 빼거나 맞춘다.
- **N-4** `.moai/specs/SPEC-SRV-002/spec.md:113`(REQ-017 "동의는 기기 설정에 저장")에 AUTH-001 REQ-022가 이를 대체했다는 표시가 없다. AUTH 쪽(spec §1.1, REQ-022, design §9.4)에는 적혀 있다. completed SPEC이라 본문은 그대로 두되 HISTORY 한 줄이나 각주로 가리키면 찾기 쉽다.
- **N-5** `codemaps/modules.md`의 `shell/phone_check.dart` 행은 `PhoneCheckButton`·`phoneVerificationLine`만 적고, 회신 번호 규칙의 실제 자리인 `callbackNumberToSend`·`confirmedNumberIsCallback`(design §8이 이름을 듦)이 없다.
- **N-6** `server/.env.example:124` 한 줄이 166자로, 주변 주석(약 120자 줄바꿈)보다 길다. 줄을 나눈다.
- **N-7** `plan.md:14`의 ②b 행 "`accounts`는 **연습 통화에서만** 켜짐"은 그 PR 시점의 상태라 틀린 말은 아니다. 다만 부탁받은 "accounts는 연습 전화만" 꼴의 문장은 이 한 곳이 남았다. 행 끝에 "(④부터 문자 업체가 있으면 실제 통화도)"를 붙이면 오해가 없다. `server/.env.example`의 해당 주석은 `a8673cc`에서 고쳐졌고 코드(`config.ts:265`)와 맞는다.

## 문서 사실 대조(표본)

모두 `1d29e70` 코드와 맞았다. 틀린 사실은 위 S-4(빠뜨림)와 N-2·N-3뿐이다.

| 문서의 사실 | 확인한 곳 | 결과 |
|---|---|---|
| 환경 변수 `AUTH_MODE`·`AUTH_SECRET`·`KAKAO_*`·`APPLE_*`·`GOOGLE_CLIENT_IDS`·`FAKE_LOGIN`·`FAKE_SMS`·`SOLAPI_API_KEY`·`SOLAPI_API_SECRET`·`SMS_FROM_NUMBER`·`TERMS_VERSION`·`PRIVACY_VERSION`·`TRUST_PROXY`·`ACCESS_TOKEN_TTL_SEC`(1800)·`REFRESH_IDLE_DAYS`(90)·`AUTH_IP_PER_MINUTE`(120)·`AUTH_REFRESH_PER_MINUTE`(10)·`DATABASE_FILE`(기본 `kolbi.db`)·`USER_*` 11개 | `server/src/config.ts:37-105, 180, 391` | 맞음 |
| 사용자 한도 기본값(동시 1, 예약 5, 통화 10·작업 30·실행 20·조회 30·첨부 20·메일 20·웹 50·요청 해석 200·장소 100) | `server/src/domain/userQuota.ts:27-29` | 맞음 |
| `FAKE_LOGIN` 거절 5조건, `FAKE_SMS` 거절 조건, 솔라피 일부·없음 거절, `accounts`+`API_TOKEN` 거절 | `config.ts:244-285` | 맞음(README는 S-4) |
| `accounts` + 실제 전화는 문자 업체 없으면 시작 거절 | `config.ts:265` | 맞음 |
| Node 22.13 / 24.15 | `store/sqlite/nodeVersion.ts:9-12` | 대체로 맞음(N-2) |
| REST 경로 `/v1/auth/config`·`challenge`·`login`·`refresh`·`logout`, `/v1/account`·`consents`·`phone/start`·`phone/verify`·`withdraw`, `/webhooks/apple`, `/webhooks/kakao/account` | `http/authRoutes.ts:39-103`, `http/noticeRoutes.ts:29,39` | 맞음 |
| 오류 코드 `phone_verification_required` 403, `callback_not_verified` 400 | `services/callService.ts:152-153` | 맞음 |
| `invalid_phone`·`code_mismatch`·`code_expired`·`sms_failed` 502·`too_many_requests` 429 + `Retry-After` | `accountsPhone.test.ts:162,175,185,224,257-258` | 맞음 |
| `consent_outdated` 409, 동의 본문 `over14: true`, 스트림 종료 4401, 종료 이유 3가지 | `auth/accounts.ts:163`, `http/authRoutes.ts:30`, `http/app.ts:192`, `auth/sessionStreams.ts:2` | 맞음 |
| `Principal.via` `static-token` \| `user-session` | `auth/principal.ts:9` | 맞음 |
| 스키마 4판, `phones`·`phone_codes`·`token_pairs` 등 표 | `store/sqlite/database.ts:13-131`, `phones.test.ts:22` | 맞음(design §6 표에는 원래부터 `token_pairs`가 없음) |
| 증거 폴더 `run-evidence` / `accounts-run-evidence` | `config.ts:336` | 맞음 |
| 연습 사용자 `practice-<이름>` | `auth/identity/providers.ts:69` | 맞음 |
| `move-records` 명령과 `-- --apply --user` | `server/package.json:18`, `moveRecordsCli.ts:37-40` | 맞음 |
| 의존성 `jose` 6.3.1, `flutter_secure_storage` 11.2.0, `kakao_flutter_sdk_user` 2.1.0, `sign_in_with_apple` 8.2.0, `xml` 7.1.0 → 7.0.1, `compileSdk` 37 | `server/package.json:25`, `app/pubspec.yaml:19,26,34`, `pubspec.lock`(현재 7.0.1, `31fcc50` 7.1.0), `app/android/app/build.gradle.kts:10` | 맞음 |
| 앱 빌드 값 `CALLMATE_SERVER_URL`·`KOLBI_DEV_SETTINGS`, Android `-PKOLBI_KAKAO_NATIVE_APP_KEY`, iOS `Kakao.xcconfig`는 추적 안 함 | `app/lib/core/config/build_mode.dart:5-27`, `build.gradle.kts:37-39`, `app/ios/.gitignore:22` | 맞음 |
| 출시 빌드는 `/v1/auth/config`를 묻지 않음(`accountsOnly`) | `app/lib/shell/account_session.dart:231-235` | 맞음 |
| 기기 키 `auth.phoneLater.<계정>`, `attachmentReadConsent.<계정>`(로그인 전은 `attachmentReadConsent`) | `account_session.dart:54`, `core/chat/attachment_read_consent.dart:25-29` | 맞음 |
| 회신 번호를 보내지 않는 조건(번호 확인 서버이면서 연습 서버가 아님) | `app/lib/shell/phone_check.dart:33-40` | 맞음 |
| `SessionTokenProvider`가 `SessionTokens`(`AuthTokenProvider`) 구현 | `packages/kolbi_core/lib/src/auth/session.dart:100`, `auth_token_provider.dart:12` | 맞음 |
| 2026-12-17 결정: 제공자 알림 탈퇴는 그 제공자를 부르지 않음 | `store/sqlite/notices.test.ts:189` "a withdrawal a notice started does not call that provider (AC-018 k)" | 맞음 |

## REQ·AC 추적

- `spec.md`의 REQ 굵은 머리 25개, `acceptance.md`의 AC 굵은 머리 25개(각각 `grep … | sort -u | wc -l` → `25`). progress §E.2(16~1044행)에 AC-001~AC-025가 모두 나온다.
- 새로 더한 하위 항목의 시험:

| AC | 시험(이름 그대로) | 결과 |
|---|---|---|
| AC-002 e(새) | `config.phone.test.ts` "refuses %s, naming the setting and not the value"(5행: real calls without a sender, the vendor without its secret, … ), "PR④ review S1: refuses %s, like the practice login"(production, public address, beyond this machine), "a real-call accounts server starts with the vendor's three settings and no API_TOKEN" | 있음 |
| AC-015 e | `accountsPhone.test.ts` "only Korean mobile numbers are taken…", "is right within 3 minutes…", "five wrong tries throw the code away…", "a code that could not be sent is not kept…", "a number gets one message a minute and five a day…" | 있음 |
| AC-015 f | `accountsPhone.test.ts` "S1: a number confirmed with the practice codes does not count where codes go through the vendor", `phones.test.ts` "a practice-code number counts only where practice codes are sent…" | 있음 |
| AC-016 b | `phoneGate.test.ts` "another number is 400 callback_not_verified; the confirmed one, in any spelling, is taken" | 있음 |
| AC-016 e | `phoneGate.test.ts` "owner decision 2026-12-26: without a callback number the plan and the call get the confirmed one; nothing stale is stored", "PR④ re-review S-B: a plan waiting for approval…", "PR④ re-review S-B: a schedule calls at its time…", "a run's call says the confirmed number", "a number the user sent is still compared after a change…", "a practice accounts server takes a number nobody confirmed, and fills in none" | 있음 |
| AC-016 f | `account_test.dart` 그룹 "PR④ review M1: one callback rule on every way to start a call"(경우: 확인 카드 [예약하기], 카운트다운, 새 전화 화면, 계획 카드 등 × "$name: no typed callback number to a real-call server that confirms numbers" / "$name: the typed one to a practice server…"), 설정 안내 "owner decision 2026-12-26: the settings say the confirmed number is the callback number only with real calls…" | 있음 |
| AC-021 i | `account_test.dart` 그룹 "owner decision 2026-12-26: [나중에 할게요] is remembered per account"(the app started again does not ask again, another account on the phone is still asked, logging in again asks again, a logout that wipes and a withdrawal take it away), [번호 확인하기]는 "a chat start refused with phone_verification_required offers [번호 확인하기]", "AC-016 b, design §9.5: the plan card…offers [번호 확인하기]", "PR④ review S5: a run that stopped for an unconfirmed number offers [번호 확인하기] on its card" | 있음 |
| AC-022 n | `account_test.dart` 그룹 "attachment-read consent per account"(A agrees → B … is asked again; A back keeps A's; the device's old value goes to no account / withdrawal and a logout that wipes the records take the account's consent too(`wipeKeptRecords` 포함) / the development server keeps the device's old value) | 있음 |

## status를 completed로 바꿔도 되는가

**된다.** 근거:
- FAIL·미확인 AC가 없고, 새 하위 항목 9개 모두 이름으로 찾을 수 있는 시험이 있으며 이번에 다시 돌려 통과했다.
- 남은 일(실제 제공자 등록과 실계정 확인, 솔라피 계약과 실제 문자, 실기기 확인, 여러 서버 운영)은 모두 AC가 가짜 제공자로 정한 범위 밖이고, 에픽 §5와 12 §2.8a에 소유자 몫·REL-001 몫으로 남아 있다(S-5의 보강 권장).
- 1차 출시 순서 PUSH-001 → MSG-001 → SAFE-001 → REL-001이 12 §1 실행 순서 줄·§2.8a, 에픽 상태 줄("다음은 PUSH-001")·실행 순서 줄, spec §1.1에서 같다.
- 권장 순서: S-1·S-2(몇 줄)를 고친 뒤 `spec.md` 머리말을 `completed`로, 에픽 상태 줄·§2 표·§4, 12 §1 표·§2.8a의 "implemented, sync 감사 대기"를 같은 커밋에서 함께 바꾼다. S-3~S-5와 Nit은 같은 커밋에 넣거나 다음으로 미뤄도 병합을 막지 않는다.

## 보안·개인 정보

- `git diff 1d29e70..a8673cc`의 더한 줄에 `/Users/`, 이메일 꼴, `sk-` 키, `BEGIN PRIVATE`, 저장소 계정 이름이 없다(grep 결과 0줄).
- `server/.env.example`의 새 변수(`AUTH_SECRET`, `KAKAO_ADMIN_KEY`, `APPLE_PRIVATE_KEY`, `SOLAPI_*`, `SMS_FROM_NUMBER`, `FAKE_*`)는 모두 주석 처리된 빈 값이다.
- README의 `--dart-define`·Gradle 예시는 `<키>` 자리표시만 쓴다. `author: jason`은 기존 SPEC 머리말 관례로, 새로 생긴 것이 아니다.

## 돌린 명령

| 명령 | 결과 |
|---|---|
| `cd server && env -i PATH="$PATH" HOME="$HOME" npx vitest run src/config.phone.test.ts src/accountsPhone.test.ts src/services/phoneGate.test.ts src/store/sqlite/phones.test.ts src/architecture.test.ts` | exit 0, `Test Files 5 passed (5)`, `Tests 72 passed (72)` |
| `cd server && env -i PATH="$PATH" HOME="$HOME" npx vitest run` | exit 0, `Test Files 151 passed (151)`, `Tests 2923 passed (2923)` |
| `cd server && env -i PATH="$PATH" HOME="$HOME" npx tsc --noEmit` | exit 0, 출력 없음 |
| `cd app && flutter test --no-pub test/account_test.dart` | exit 0, `+105: All tests passed!` |
| `git diff --stat 1d29e70..HEAD -- server/src app packages` | 출력 없음(코드 변경 0) |

출력 원문은 `/private/tmp/claude-501/s/646338418165/scratchpad/`의 `vitest-phone.txt`·`vitest-all.txt`·`tsc.txt`·`flutter-account.txt`에 두었다(세션이 끝나면 지워질 수 있음).

## 미확인

- 서버 커버리지(품질 기준 85%)는 재지 않았다. 서버에 커버리지 패키지가 없다.
- 앱 전체 시험(1,080), `kolbi_core`(686)·`kolbi_ui`(131), `flutter analyze`·`dart analyze`는 다시 돌리지 않았다. progress §E.2 값이다. 코드 변경이 0줄이라 바뀔 이유는 없다.
- 실제 제공자·솔라피·실기기는 이 감사에서 확인할 수 없다(소유자 몫).
