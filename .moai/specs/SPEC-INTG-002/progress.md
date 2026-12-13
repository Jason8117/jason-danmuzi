# SPEC-INTG-002 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_audit: round-1 FAIL 0.77 → 0.1.1 반영, 2회차 대기   # 보고서 .moai/reports/plan-audit/SPEC-INTG-002-audit-1.md(커밋 안 함)
spec_version: "0.1.1"
plan_complete_at: 2026-12-13
base_sha: 3c8baf0   # main, Merge pull request #21 (WEB-001)
branch: feat/SPEC-INTG-002
worktree: wt-intg-002
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 25
ac_count: 25   # AC 번호 = REQ 번호
milestones: 6   # M1 kolbi_core 순수 계산, M2 서버 메일 읽기, M3 앱 포트·어댑터·인증, M4 연결 화면, M5 채팅 첫 쓰임, M6 회귀·개인 정보·평가·검토
pr_split: PR① 서버(M2, 사전 등록 live 평가 포함) → PR②a 앱 공통·Gmail(M1, M3·M4 Gmail 몫, M5) → PR②b 앱 Microsoft(msal_auth, 플랫폼 설정, iOS 16). M6 회귀는 PR마다
server_change: additive (intent mail_lookup + context.mailConnected(없음/거짓/참 구분), intake 판 10 [mail] 블록, history 역할 mail, POST /v1/mail/read, prompts/mail-read.md, features mail_read, eval task mail_read)
token_location: device (INTG-001 OD-2 유지) — Google은 google_sign_in, Microsoft는 msal_auth(OD-5 (A)) 기기 저장소
mail_content_to_server: 고른 메일 최대 5통 일부, 보관 0, 로그는 수치만 (OD-2 (A), 결정 대기)
new_dependency: app msal_auth(OD-5 (A), 결정 대기, 앱 iOS 최소판 15→16). 서버 없음
open_decisions: 14   # OD-1~OD-14 모두 권장값 (A), 소유자 결정 대기. 0.1.1에서 OD-4·5·7·11·13 고침, OD-14 새로
eval_preregistration: plan §D.2 (mail_read 25행·채점 판 1·문턱, intent 새 행 16행, 기존 행 기준선 100~103/109 = 후보 판 밖 live 기록 4개)
dev_server_coordination: required (D-11) — run은 따로 띄운 연습 서버만, 8787 건드리지 않음
owner_setup_before_real_check: Google Cloud Gmail API·gmail.readonly·테스트 사용자, Entra 앱 등록·권한·리디렉션, 빌드 값 KOLBI_GMAIL_ENABLED·KOLBI_MS_CLIENT_ID (plan §A.3)
committed: true
```

- 작성: manager-spec, 2026-12-13. 작업 트리 `wt-intg-002`(브랜치 `feat/SPEC-INTG-002`, base `3c8baf0`).
- 입력: `docs/product/12_IMPLEMENTATION_PLAN.md` §1(INTG-002·MSG-001 행), §2.12, §2.17, §4 R-19·R-20, §5; `docs/product/10_PRODUCT_PLAN.md` §3.2 F-INTG-06·07·08, §3.7; 에픽 overview(실행 순서, D-1·D-6·D-11); SPEC-INTG-001 spec·plan·progress·research; SPEC-SRV-002 OD 표; SPEC-WEB-001 문서 구조.
- 소유자 원칙(오케스트레이터가 전달): AI 우선(안전·개인 정보·돈 관문만 결정적), 서버 변경 허용(OD-2로 토큰과 메일 내용 흐름을 따로 정함), 확인 한 번·카드 하나(R3는 따로), 보내기는 MSG-001, live 평가는 평가 과정에서만.
- 확인한 것: research.md R1의 줄 번호·이름(이 작업 트리에서 직접 읽음), R2~R8의 외부 쪽(2026-12-13 WebFetch), SPEC ID 꼴 검사(`[[ "SPEC-INTG-002" =~ ^SPEC(-[A-Z][A-Z0-9]*)+-[0-9]{3}$ ]]` → PASS).
- 확인하지 못한 것: research.md R10의 12개 항목(run 첫 확인 plan §F), 시험 기준선(run에서 잼).
- 하지 않은 것: `server/.env` 읽기, 서버 시작, 패키지 받기(`pub get`·`npm install`), 기존 문서(12·10·overview) 수정, 기본 체크아웃 접근, push.

## §E.2 Run-phase Evidence

(run에서 채움)

## §E.3 Run-phase Audit-Ready Signal

(run에서 채움)

## §E.4 Sync-phase Audit-Ready Signal

(sync에서 채움)

## §G 계획 감사 1차 반영 (2026-12-13, 판 0.1.1)

보고서: `.moai/reports/plan-audit/SPEC-INTG-002-audit-1.md`(판정 FAIL 0.77, 커밋하지 않음). 지적 19개를 모두 반영했다. 반영하지 않은 지적은 없다. 일부만 남긴 것은 아래 "남긴 것"에 적었다.

| 지적 | 반영 |
|---|---|
| M-1 평가 사전 등록 | plan §D.2 새 절: `mail_read` 25행 묶음·채점 판 1(모양 검사 전 모델 출력 채점)·문턱(live 3회 각각 inject 0/6, booking ≥12/14, ad+none ≥4/5), intent 새 행 16행 문턱, 결과 뒤 변경 금지 규칙(WEB-001 plan §D.1 꼴), `--offline`은 채점기 회귀 확인으로 목적 고침, 지시문 효과는 live로만. 기존 행 기준선은 후보 판 밖 기록 4개(`@e7b199d9` 101, `@45ac20f5` 103, `@22e96067` 101, `@1102194d` 100)의 범위 100~103/109, 통과 = 판 10 live ≥100/109, 미달이면 문턱을 바꾸지 않고 소유자 결정. REQ-024·025, AC-024·025a 고침. live는 M2(PR① 병합 전)로 옮김 |
| M-2 메일 결과의 다음 intake 경로 | REQ-020: 새 기록 종류 저장, `history`에는 코드가 만든 요약 한 줄(역할 `mail`, 120자, 번호·주소 꼴 앱·서버 둘 다 지움)만. OD-13 다시 씀(저장 + 다음 문장 입력). AC-020 c·d·e(intake 요청 JSON 단언, 서버 재지우기, 평가 `mail_history`), 대표 예 "다음 문장" 행. §1.4 위협 모형 고침, 위험 I-10. design §2.4 |
| M-3 끊기의 실제 의미 | 새 OD-14(아래 전문). REQ-004·REQ-005·I-7·AC-004·AC-005a 고침, research R3에 문서 문장, plan §F-1을 "거둔 뒤 다시 받기"로 |
| S-1 Outlook 권한 | OD-7을 다시 비교: (A) 항목별 권한(점진 동의), (B) 네 권한 한꺼번에 + 시트에 넷 모두. 권장 (A), 근거로 Microsoft 동적 동의 문장(research R5). REQ-003·AC-003a·b·AC-005c·design §3.3·§6 시트 문구 맞춤. `msal_auth` 호출은 plan §F-3 |
| S-2 캘린더 시트 진입점 | design §5.3: `openCalendarAddSheetFor(context, draft)` 새 진입점, 기존 `CallTask` 진입점은 그것을 부름, `taskId` 선택 값, 메일 항목은 `addedTaskIds`에 안 적음. REQ-018, AC-018d, AC-025b(통화 후속 시험 무변경) |
| S-3 앱 경계와 파일 목록 | design §5.1: 대화 기능 → shell `runMailLookup`(`app/lib/shell/mail_lookup.dart`) → 연결 기능, `allowedCrossFeature` 빈 집합 유지. plan §C.1·§C.3에 `assistant_screen.dart`, `intent_router.dart`, `chat_context.dart`, `intake_models.dart`, `chat_entries.dart`, `conversation.dart`, `calendar_draft.dart`, `shell/request_intake.dart` 경로 바로잡음. spec §2.2에 경계 줄 |
| S-4 iOS 최소판 | OD-5 대가에 15.0→16(파일·줄 근거), (B) `flutter_appauth`는 쪽에 최소판 없음. research R1·R8, R10-11 닫음, plan §A.3-4, 위험 I-11 |
| S-5 관련성은 AI 몫 | REQ-022를 "모양 밖은 코드가 버림 / 관련성은 지시문과 평가 문턱"으로 나눔. AC-022 a~d, design §4.2(관련성 문장을 코드 고정 문구에서 `mail-read.md`로 옮김, `shapeMailReading` 입력에 요청 글 없음) |
| S-6 `limitReached` | REQ-019에 한도 카드 문구, AC-019c. OD-11·spec §4에 "전체 합계, 재시작하면 0, 사용자별은 AUTH-001 뒤" |
| S-7 클라이언트 ID 없음·Outlook 출시 관문 | REQ-001·AC-001c·e, OD-4를 Gmail·Outlook 출시 조건으로 넓힘(`KOLBI_OUTLOOK_ENABLED`, 까닭: 게시자 미확인 회사 계정 막힘) |
| S-8 PR①만 병합된 동안 | `mailConnected` 없음(판 9와 바이트 같음, 메일 처리 없음)과 거짓(`answer` + `mailNotConnected`, 웹 문구 따로)을 나눔. REQ-011, AC-011 b·b2, spec §4, plan §A.0, design §4.1 표, 가장자리 표 |
| S-9 경계 grep | plan §D: `git diff --stat 3c8baf0 -- server/src/agent` 0줄, 토큰 grep 허용 줄 두 개(기존 1, 새 1) 밖 0줄, 저장 grep 판정식 |
| N-1 GEARS 꼴 | REQ-019 Event-driven(shall만), REQ-021·022 Ubiquitous(shall/shall not 하나씩). 빈 메일 안 보냄은 REQ-008로 옮김 |
| N-2 Graph `$search` | research R6에 정렬·한도·기본 속성, R10-4 좁힘, design §2.2. 구절 일치는 plan §F-4에 남김 |
| N-3 64KB 한도 | 경로 본문 한도 96KB로 올림(OD-11·REQ-012·AC-012a·design §4.2) |
| N-4 가장자리 행 | 부분 실패 줄은 REQ-019·AC-019d, 확인·변경 메일 둘은 평가 `booking` 변경 쌍 2행(plan §D.2)으로 |
| N-5 AC-023a 꼴 | "가짜 포트가 6통을 돌려주고 서버로는 5통"으로 고침 |
| N-6 PR 크기·live 시점 | PR②를 ②a(공통·Gmail)·②b(Microsoft)로 나눔, live 평가를 M2·PR①로 옮김 |
| N-7 `User.Read` | research R5에 확인 결과, R10-5 닫음 |

남긴 것(run 첫 확인, 근거가 문서에 없음): `msal_auth`의 점진 동의 호출과 앱 권한 화면 주소(plan §F-3), `google_sign_in` 거둔 뒤 한 범위 다시 받기(§F-1), Graph `$search` 한국어 구절 일치(§F-4), `flutter_appauth` iOS 최소판.

### OD-14 전문

- **질문:** "연결 끊기"가 실제로 무엇을 끊는가.
- **고를 수 있는 것:** (A) Google: Gmail이나 Google 캘린더를 끊으면 Google 허가 전체를 거둔다(`disconnect`). 다른 Google 항목이 연결돼 있었으면 확인 시트에서 "함께 끊겨요"를 먼저 알리고, 끊은 뒤 그 항목만 [다시 연결]을 권한다. Microsoft: 항목 하나 끊기는 앱 상태·화면 캐시만, 둘 다 끄면 기기 로그인 캐시 지우기(`signOut`). 계정에 남는 동의는 앱이 지울 수 없으므로 시트에 "Microsoft 계정의 앱 권한 화면에서 Kolbi를 지워야 완전히 끊어져요" + 그 화면 열기. (B) Google·Microsoft 모두 앱 상태만 끄고 "계정 권한 화면에서 지워야 완전히 끊어져요" + 열기. (C) Gmail 끊기 = Google 전체 끊기, 다시 연결 안내 없음.
- **권장:** (A).
- **이유:** Google 문서는 "Revocation removes all OAuth 2.0 scopes previously granted to a project"라고 적고 범위 하나만 거두는 방법을 적지 않았다. (B)처럼 앱 상태만 바꾸면 "연결 끊기"를 눌러도 `gmail.readonly` 허가와 갱신 토큰이 Google 계정에 남아 앱 코드가 언제든 다시 메일을 읽을 수 있다. 제한 범위인 메일은 실제로 거두는 편이 "끊기"라는 말에 맞다. Microsoft는 앱이 사용자 동의를 거두는 길이 없어 정직한 안내가 최선이다. (C)는 사용자가 캘린더가 함께 끊긴 줄 모르게 된다.
- **대가:** (1) Gmail만 끄려는 사람도 Google 캘린더를 [다시 연결]해야 하고(동의 화면 한 번), 하지 않으면 바쁜 시간 전달이 멈춘다. (2) 지금 INTG-001의 Google 캘린더 끊기도 이미 전체를 거두므로 Gmail까지 함께 끊긴다 — 같은 시트 문장을 쓴다. (3) 거둔 뒤 같은 계정에 한 범위만 다시 받는 흐름이 `google_sign_in` 7.2.0에서 막힘없이 되는지는 run 첫 확인. (4) Microsoft는 계정 화면에서 지우지 않으면 동의가 남는다(앱은 토큰 캐시를 지워 스스로는 더 부르지 않음). 계정 권한 화면 주소는 run 첫 확인.
- **바뀌는 곳:** REQ-004·005, 위험 I-7, AC-004·005.
