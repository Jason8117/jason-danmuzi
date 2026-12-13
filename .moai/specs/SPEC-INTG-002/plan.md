# SPEC-INTG-002 실행 계획

판 0.1.0(2026-12-13). 우선순위만 적고 시간 예측은 하지 않는다.

## §A.0 PR 경계

- **PR① 서버**(되돌리기 쉬움, 더하기만): `mail_lookup` 의도, `POST /v1/mail/read`, `server/prompts/mail-read.md`, `features` `mail_read`, 평가 묶음. 기존 앱은 `mailConnected`를 보내지 않으므로 영향 없음.
- **PR② 앱**(PR① 위에 쌓음): kolbi_core 순수 계산, 포트·어댑터, 연결 화면, 채팅 카드, 가짜 연결, 플랫폼 설정(iOS URL 스킴·Android 리디렉션).
- PR②는 PR① 병합 뒤 병합한다. WEB-001과 같은 쌓기 방식이다.

## §A 마일스톤

되돌리기 쉬운 것부터 차례로 한다.

| M | 이름 | 우선순위 | 범위(REQ) | 끝나는 조건 |
|---|---|---|---|---|
| M1 | kolbi_core 순수 계산 | High | 001, 004, 008 | 상태 함수(Gmail·Outlook), `ConnectionGroup.microsoft`, 동의 판, `MailQuery`·`clampMailQuery`·`prepareMailBatch`, 메일 결과 모양 파서 — 단위 시험 통과 |
| M2 | 서버 메일 읽기 | High | 011~016, 021, 022, 024 | intake `mail_lookup`·`mailQuery`, `/v1/mail/read` 검사·한도·모양 검사, 지시문 파일, `features`, 평가 묶음(가짜 모델) 통과, 연습 서버 확인(§A.1) |
| M3 | 앱 포트·어댑터·인증 | High | 002, 003, 004, 006, 007, 008, 009, 010, 023 | `MailPort`, `GmailMailAdapter`, `GraphMailAdapter`, `OutlookCalendarAdapter`, `MicrosoftAuth`(OD-5), 가짜 메일·가짜 Outlook, 실제 어댑터 시험 금지 — 가짜 HTTP 시험 통과. §F run 첫 확인 결과 기록 |
| M4 | 연결 화면 | Medium | 001~005, 023 | 세 항목 실제 행, 동의 시트 둘, 상세 시트, Gmail 출시 조건(OD-4), 위젯 시험 |
| M5 | 채팅 첫 쓰임 | Medium | 010, 017~021, 023 | `mail_lookup` 카드 하나, [캘린더에 추가] → 기존 시트, 실패 상태, 저장, 바쁜 시간에 Outlook — 위젯·흐름 시험 |
| M6 | 회귀·개인 정보·평가·검토 | Medium | 024, 025 | 전체 시험, intake 기준선, live 평가 1회, 개인 정보 grep, 기기 확인 목록, progress §E.2 |

### §A.1 서버 확인 방법(에픽 D-11)

- 소유자의 8787 개발 서버는 건드리지 않는다. `npm run dev`·`npm start`를 쓰지 않는다. `server/.env`를 읽거나 출력하지 않는다.
- 연습 서버: `env -i PATH="$PATH" HOME="$HOME" PORT=<8787이 아닌 빈 포트> CALL_PROVIDER=simulated DATA_FILE=<scratch 경로> npx tsx src/index.ts`. 메일 모델이 없으면 `mail_read`가 없는 것을 확인하고, 가짜 모델 주입 시험(`app.inject`)으로 경로를 확인한다.
- live 평가는 평가 과정에서만 `--live --env-file=.env`로 돌린다(키 출력 없음, 소유자 허락 범위).

### §A.2 결정 기본값

OD-1~OD-13이 결정되기 전에는 run을 시작하지 않는다. 소유자가 (A)를 고르면 이 계획 그대로다. (B)를 고른 OD가 있으면 spec을 고친 뒤 시작한다.

### §A.3 소유자 설정(실제 연결 확인 전)

시험과 가짜 모드는 이 설정 없이 돈다. 소유자 기기에서 실제로 확인하려면 필요하다.

1. **Google Cloud**(INTG-001 프로젝트 그대로)
   - Gmail API 사용 설정.
   - OAuth 동의 화면 데이터 접근에 `https://www.googleapis.com/auth/gmail.readonly` 추가.
   - 게시 상태는 "테스트" 유지, 테스트 사용자에 소유자 계정 추가(100명 한도, 갱신 토큰 7일 만료 가능).
2. **Microsoft Entra 앱 등록**
   - 지원 계정 종류: "모든 조직 디렉터리의 계정과 개인 Microsoft 계정"(OD-6 (A)).
   - 플랫폼: iOS/macOS(번들 ID), Android(패키지 이름 + 서명 해시). 리디렉션 URI 꼴은 run 첫 확인에서 패키지 문서대로 정한다.
   - API 권한(위임): `Mail.Read`, `Calendars.ReadWrite`, `offline_access`, `User.Read`.
   - 클라이언트 ID를 빌드 값 `KOLBI_MS_CLIENT_ID`로 넘긴다(비밀 아님, 클라이언트 비밀은 쓰지 않음).
   - 게시자 확인은 출시 계획에서 한다(Entra 회사 계정 테넌트와 Partner 계정 필요).
3. **빌드 값**: `KOLBI_GMAIL_ENABLED=true`(소유자 빌드만), `KOLBI_MS_CLIENT_ID`.

## §B 결정 기록

| OD | 상태 | 권장 |
|---|---|---|
| OD-1 첫 쓰임 | 결정 대기 | (A) 채팅에서 물을 때만 |
| OD-2 메일 글을 서버 AI에 | 결정 대기 | (A) 토큰은 기기, 고른 메일 일부만 서버 AI로, 보관 0 |
| OD-3 Gmail 범위 | 결정 대기 | (A) `gmail.readonly` |
| OD-4 Gmail 출시 조건 | 결정 대기 | (A) 출시 빌드 기본 꺼짐, 검증은 AUTH-001·출시 계획 |
| OD-5 Microsoft 로그인 패키지 | 결정 대기 | (A) `msal_auth` |
| OD-6 계정 종류 | 결정 대기 | (A) 회사·학교 + 개인 |
| OD-7 Microsoft 권한 | 결정 대기 | (A) `Mail.Read`, `Calendars.ReadWrite`, `offline_access`, `User.Read` |
| OD-8 Outlook 캘린더 폭 | 결정 대기 | (A) 기본 캘린더 읽기·넣기, 바쁜 시간 포함 |
| OD-9 찾을 메일 | 결정 대기 | (A) intake AI가 `mailQuery`, 코드가 범위 제한 |
| OD-10 경로 꼴 | 결정 대기 | (A) `POST /v1/mail/read`, 등록부 그대로 |
| OD-11 서버 한도 | 결정 대기 | (A) 5통·통당 4,000자·합 20,000자·하루 50회 |
| OD-12 메일 속 전화번호 | 결정 대기 | (A) 쓰지 않음 |
| OD-13 기기 저장 | 결정 대기 | (A) 가린 결과만 |

## §C 파일 목록(예상, run에서 확정)

### §C.1 kolbi_core

- 고침: `packages/kolbi_core/lib/src/connections/connection.dart`(묶음 `microsoft`, 세 항목 정보·상태 함수, 동의 판)
- 새로: `packages/kolbi_core/lib/src/connections/mail_query.dart`, `mail_batch.dart`, `mail_reading.dart`(결과 모양 파서) + 시험 셋
- 고침: `packages/kolbi_core/lib/kolbi_core.dart`(내보내기)

### §C.2 서버(PR①)

- 새로: `server/src/domain/mailRead.ts`(검사·모양 검사·가림), `server/src/brain/mailReader.ts`(모델 호출, 데이터 칸), `server/prompts/mail-read.md`, `server/src/http/mailRead.test.ts`, `server/src/domain/mailRead.test.ts`, `server/eval/fixtures`·`server/eval/recorded`의 메일 읽기 행(20행 이상), `server/src/brain/models/eval.ts`(`EVAL_TASKS`에 `mail_read`)
- 고침: `server/src/http/app.ts`(경로, `features`, 413 처리), `server/src/domain/intent.ts`(`mail_lookup`, `mailQuery`, `IntakeContext.mailConnected`), `server/prompts/intake.md`, intake 평가 행, 설정 읽기(메일 모델·하루 한도), `features` 단언 시험

### §C.3 앱(PR②)

- 새로: `app/lib/features/connections/mail/mail_port.dart`, `gmail_mail_adapter.dart`, `graph_mail_adapter.dart`, `fake_mail.dart`, `html_text.dart`; `app/lib/features/connections/calendar/outlook_calendar_adapter.dart`; `app/lib/features/connections/microsoft_auth.dart`; `app/lib/features/connections/mail_consent_sheet.dart`; `app/lib/features/assistant/mail/mail_lookup_card.dart`, `mail_lookup_flow.dart` + 시험
- 고침: `app/lib/shell/connections.dart`, `connections_list.dart`, `fake_connections_banner.dart`(필요하면), `request_intake.dart`(`mailConnected`, `mail_lookup` 분기), `chat_cards.dart`, `app/lib/features/connections/connection_detail_sheet.dart`, `calendar_add_sheet.dart`(Outlook 캘린더 고르기, 메모 채우기), 바쁜 시간 모으는 곳, `app/pubspec.yaml`(`msal_auth`), `app/ios/Runner/Info.plist`, `app/android/app/build.gradle`·`AndroidManifest.xml`(리디렉션)

### §C.4 바꾸지 않는 것

- `server/src/agent/**`(등록부·실행기), 통화 경로, SRV-002 첨부 경로, Google 캘린더 어댑터의 범위, 기존 `features` 값, `docs/product/*`(sync 때 고침, §G).

## §D 검증 명령과 완료 확인

```bash
# 서버(작업 트리, 서버를 띄우지 않음)
git -C <wt> rev-parse --short HEAD
cd server && npm test && npx tsc --noEmit
npm run eval -- --offline --task mail_read     # 새 평가 과제, 기록된 답 채점
npm run eval -- --offline --task intent        # 기존 행 기준선 + mail_lookup 행
npm run eval -- --check-prompts                # mail-read.md 포함
# live(평가 과정만, 키 출력 없음)
npx tsx --env-file=.env src/brain/models/evalCli.ts --live --task mail_read --route <provider:model>

# 앱(고친 파일만 서식)
cd app && flutter analyze && flutter test
cd packages/kolbi_core && flutter test

# 경계
grep -rn "accessToken\|refreshToken" app/lib | grep -v _test   # 토큰 저장 없음(읽기 전달만 허용 목록으로 확인)
grep -rn "mail" server/src/agent                                # 등록부 무변경
```

평가 과제 이름 `mail_read`는 `server/src/brain/models/eval.ts`의 `EVAL_TASKS`에 더한다. 의도 행은 기존 `intent` 과제에 더한다.

### §D.1 병합 전 확인

1. 연습 서버(§A.1)에서 `GET /v1/config`의 `mail_read` 있음·없음 두 경우.
2. 앱 가짜 모드로 대표 시험 예 6행을 손으로 한 번(화면 사진은 progress에).
3. 소유자 기기 실제 연결(§A.3 뒤, 소유자 확인 항목).

## §E 위험(실행)

| 위험 | 대응 |
|---|---|
| `msal_auth` 설정(iOS 키체인 그룹·Android 리디렉션)이 빌드를 깨뜨림 | M3 첫 확인에서 빈 앱 빌드부터. 안 되면 OD-5 (B)로 바꾸는 blocker 보고 |
| Gmail `q` 문법에 AI 키워드가 섞여 엉뚱한 검색 | `clampMailQuery`가 연산자 제거·따옴표 처리, 시험 표 |
| intake 지시문 변경이 기존 분류를 흔듦 | 기존 intake 행 기준선 비교(M6), 바뀐 행은 progress에 |
| HTML 메일 글 바꾸기 품질 | 순수 함수 시험(표·숨은 글·스타일), 평가 행 |

## §F run 첫 확인(코드를 쓰기 전, 결과를 progress에 적음)

1. `google_sign_in` 7.2.0에서 이미 받은 캘린더 범위에 `gmail.readonly`를 더 받는 호출(`authorizationForScopes`/`authorizeScopes`)과, Gmail 범위만 거두는 방법이 있는지.
2. Google 테스트 상태 갱신 토큰 7일 만료가 모바일 `google_sign_in` 흐름에도 걸리는지(문서·실기기).
3. `msal_auth` 최신판의 개인 Microsoft 계정 로그인, iOS·Android 리디렉션 URI 꼴, 조용한 토큰 받기, 로그아웃.
4. Graph `$search`가 개인 계정 메일함에서 되는지, `$search`와 `$filter`를 함께 못 쓰는 제한.
5. Gmail `messages.get` `format` 값(`full`·`metadata`·`minimal`·`raw`)의 실제 응답 꼴.
6. 메일 읽기 모델로 쓸 제공자·모델(SRV-002 비전 모델 설정 재사용 여부)과 그 제공자의 입력 보관 정책.

## §G sync 때 고칠 문서(이번에는 고치지 않음)

- `docs/product/12_IMPLEMENTATION_PLAN.md`
  - §1 표 "예정 SPEC-INTG-002" 행: 차수 번호, 상태, 범위를 OD 결정대로(물을 때만 읽기, Outlook 캘린더 포함, 출시 조건).
  - §1 "예정 SPEC-MSG-001" 행과 §2.17: INTG-002가 준 `MailPort`·Microsoft 인증을 보내기에 이어 쓴다는 문장, 보내기 범위(`gmail.send` 민감 범위, `Mail.Send`) 메모.
  - §2.12 INTG-001 절의 Gmail·Outlook 넘김 문장에 INTG-002 결과 연결.
  - §4 R-19(토큰 보관: 기기 보관으로 확인한 결과), R-20(메일 지시 대응과 평가 묶음).
  - §5 INTG-001·MSG-001 행: Gmail 제한 범위 검증·보안 평가, Microsoft 게시자 확인을 출시 확인 항목으로.
  - 실행 순서 줄(INTG-002 완료 표시).
- `docs/product/10_PRODUCT_PLAN.md` §3.2 F-INTG-06·08 상태, §3.7 대응표 행.
- `.moai/specs/EPIC-KOLBI-APP/overview.md` 행 70(INTG-002 상태), MSG-001 행의 앞선 조건 메모, 실행 순서.
- `docs/product/11_ARCHITECTURE.md`(있으면): 기기 → Gmail/Graph 직접 호출, 서버 `/v1/mail/read` 데이터 흐름 그림.
- `.moai/project/*`의 연결 서비스 설명(있으면).

## §H AUTH-001·출시 계획에 넘기는 것

- Google 앱 검증(브랜드 + 제한 범위), 해마다 보안 평가(CASA), 개인정보처리방침의 Gmail 데이터 사용 문구(Limited Use).
- Microsoft 게시자 확인(Partner 계정, Entra 회사 계정으로 등록한 앱, 게시자 도메인).
- 사용자별 로그인 뒤에도 메일 토큰을 기기에 둘지 다시 판단.
