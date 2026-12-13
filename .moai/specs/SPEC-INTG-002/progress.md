# SPEC-INTG-002 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_audit: PASS 0.89 (3회)   # round-1 FAIL 0.77 → 0.1.1, round-2 FAIL 0.84 → 0.1.2, round-3 PASS 0.89 → 0.2.0(Nit 4개 반영). 보고서 .moai/reports/plan-audit/SPEC-INTG-002-audit-{1,2,3}.md(커밋 안 함)
spec_version: "0.2.0"
plan_complete_at: 2026-12-13   # 감사 3차 PASS·소유자 OD 결정 같은 날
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
mail_content_to_server: 고른 메일 최대 5통 일부, 보관 0, 로그는 수치만 (OD-2 (A), 결정됨)
new_dependency: app msal_auth(OD-5 (A), 결정됨, 앱 iOS 최소판 15→16). 서버 없음
open_decisions: 0   # OD-1~OD-14 모두 (A)로 결정(소유자 2026-12-13, "권장안으로 모두 진행"). 0.1.1에서 OD-4·5·7·11·13 고침, OD-14 새로. 0.1.2에서 OD-7·13·14 이유·대가 고침(권장값 그대로)
eval_preregistration: plan §D.2 (mail_read 25행·채점 판 1·문턱, intent 새 행 18행·intent 채점 판 2, 기존 109행은 mailConnected 참·거짓 두 조건 각각 ≥100/109·전화 오탐 0, 기존 묶음 54행 묶음별 문턱, 한 커밋으로 고정 후 live)
decisions: {OD-1~OD-14: "(A)", decided_by: owner, decided_at: 2026-12-13, quote: "권장안으로 모두 진행"}
prompt_tuning_passes: 0   # plan §D.2 사전 등록 규칙: 튜닝할 때마다 회차·판·묶음별 점수를 §E.2에 적음
dev_server_coordination: required (D-11) — run은 따로 띄운 연습 서버만, 8787 건드리지 않음
owner_setup_before_real_check: Google Cloud Gmail API·gmail.readonly·테스트 사용자, Entra 앱 등록·권한·리디렉션, 빌드 값 KOLBI_GMAIL_ENABLED·KOLBI_MS_CLIENT_ID (plan §A.3)
committed: true
```

- 작성: manager-spec, 2026-12-13. 작업 트리 `wt-intg-002`(브랜치 `feat/SPEC-INTG-002`, base `3c8baf0`).
- 입력: `docs/product/12_IMPLEMENTATION_PLAN.md` §1(INTG-002·MSG-001 행), §2.12, §2.17, §4 R-19·R-20, §5; `docs/product/10_PRODUCT_PLAN.md` §3.2 F-INTG-06·07·08, §3.7; 에픽 overview(실행 순서, D-1·D-6·D-11); SPEC-INTG-001 spec·plan·progress·research; SPEC-SRV-002 OD 표; SPEC-WEB-001 문서 구조.
- 소유자 원칙(오케스트레이터가 전달): AI 우선(안전·개인 정보·돈 관문만 결정적), 서버 변경 허용(OD-2로 토큰과 메일 내용 흐름을 따로 정함), 확인 한 번·카드 하나(R3는 따로), 보내기는 MSG-001, live 평가는 평가 과정에서만.
- 확인한 것: research.md R1의 줄 번호·이름(이 작업 트리에서 직접 읽음), R2~R8의 외부 쪽(2026-12-13 WebFetch), SPEC ID 꼴 검사(`[[ "SPEC-INTG-002" =~ ^SPEC(-[A-Z][A-Z0-9]*)+-[0-9]{3}$ ]]` → PASS).
- 확인하지 못한 것: research.md R10의 12개 항목(run 첫 확인 plan §F), 시험 기준선(run에서 잼).
- 하지 않은 것: `server/.env` 읽기, 서버 시작, 패키지 받기(`pub get`·`npm install`), 기존 문서(12·10·overview) 수정, 기본 체크아웃 접근, push. 감사 2차 대응 때만 기록 재채점을 위해 `npm ci --prefix server --ignore-scripts`를 한 번 했다(추적 파일 변화 없음, 서버 시작·`.env` 없음).

## Implementation Kickoff Approval

- 승인: 소유자, 2026-12-13("권장안으로 모두 진행", OD-1~OD-14 모두 (A)).
- 모드: 끝까지 자동(지난 SPEC들과 같음). run → 검토 → sync를 소유자에게 다시 묻지 않고 이어 간다. 다만 소유자 몫은 그대로 남는다: 문턱 미달(plan §D.2 미달 진단 규칙), 실기기 실제 연결(plan §A.3·§D.1-3), KAT 통화.
- 전제: 계획 감사 PASS 0.89(3회), spec 0.2.0, base `3c8baf0`, 작업 트리 `wt-intg-002`.

## §F Phase 4 Mode Selection

- 입력: tier L, 이번 범위는 PR①(서버, M2)만. 파일 약 15개(server/src·prompts·eval), 영역 하나(TypeScript 서버), 코딩 위주라 동시 실행 이득이 낮음.
- 평가: `direct` 아님(의미 변경 큼) · `fanout` 아님(코딩 위주, 영역 하나) · `sweep` 아님(기계적 일괄 변경 아님) · `serial` 선택.
- Decision: serial
- 이유: 서버 변경이 intent·지시문 계약·경로·평가로 서로 물려 있고, 사전 등록 커밋 → 구현 → live 평가가 앞 단계 결과에 기대는 차례 작업이라 한 실행자가 차례로 하는 편이 안전하다.

## §F run 첫 확인(서버 몫)

- 6(메일 읽기 모델과 보관 정책, 2026-12-13 확인): 새 설정 `AI_ROUTE_MAIL`(기존 `AI_ROUTE_*`와 같은 `제공자:모델` 꼴, openai·anthropic만, gemini 단계는 버림). 비어 있으면 SRV-002 비전 경로(`AI_ROUTE_VISION`, 없으면 `openai:${OPENAI_MODEL}`)와 같은 제공자·모델을 글 모델(`createTextModel`)로 쓴다. 하루 한도 `MAIL_READ_DAILY_LIMIT`(기본 50). 키가 없으면 경로가 비어 `mail_read` 기능이 없다. 서버의 OpenAI 글 호출은 `chat/completions`(`server/src/brain/models/openaiText.ts:78`)라 응용 상태 저장이 없다. 보관 정책(제공자 문서, 2026-12-13 WebFetch): OpenAI API는 기본으로 학습에 쓰지 않고 남용 감시 로그를 최대 30일 보관, 무보관(ZDR)은 영업팀 승인 뒤 조직 설정(https://developers.openai.com/api/docs/guides/your-data). Anthropic API는 받은 입력·출력을 30일 안에 지우고(정책 위반 표시 등 예외) 기본으로 학습에 쓰지 않음(https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data, https://privacy.claude.com/en/articles/7996868-is-my-data-used-for-model-training). 메일 글 일부가 최대 30일 제공자 남용 감시 로그에 남을 수 있다는 점은 동의 시트 문구(PR②)에 반영할 사실이다.
- 1~5: 앱 몫(PR②)이라 이번에 확인하지 않음.

## §E.2 Run-phase Evidence

(run에서 채움)

## §E.3 Run-phase Audit-Ready Signal

(run에서 채움)

## §E.4 Sync-phase Audit-Ready Signal

(sync에서 채움)

## §G 계획 감사 3차 반영과 결정 기록 (2026-12-13, 판 0.2.0)

보고서: `.moai/reports/plan-audit/SPEC-INTG-002-audit-3.md`(PASS 0.89, 커밋하지 않음). 2차 지적 11개 해소 확인. Nit 4개를 모두 반영했다.

| 지적 | 반영 |
|---|---|
| N-12 1회 live에 만점 문턱이 많음 | plan §D.2 (마)에 "미달 진단 규칙" 미리 적음: 틀린 행을 칸 없는 조건 기록·기준선 기록 4개와 행 단위로 맞춰 "흔들림"/"블록 영향"으로 분류, 문턱은 바꾸지 않고 분류표와 함께 소유자 결정으로 |
| N-13 평가 경로와 운영 경로 | design §2.4: `mail` 줄 버리기는 평가와 같은 길인 `aiBrain.draftIntake` 쪽. design §4.1: 칸 지우기만 `app.ts`(`withAgentRuns` 옆) |
| N-14 확인 안 된 사실 | REQ-004와 OD-14 대가 (6)에 "(plan §F-3에서 확인하고, 다르면 문장을 고침)" |
| N-15 `mail_followup` 기대가 넓음 | plan §D.2 (라): 판정 회마다 두 행의 `lookupQuery`(또는 `task` 목표 글)와 답 글을 §E.2에 그대로 적음(판정에는 안 씀) |

결정: 소유자가 OD-1~OD-14를 모두 권장 (A)로 정함(2026-12-13, "권장안으로 모두 진행"). spec §5와 plan §B에 "결정: (A), 소유자 2026-12-13"으로 적었다. `[NEEDS CLARIFICATION]` 표시는 없다.

## §G 계획 감사 2차 반영 (2026-12-13, 판 0.1.2)

보고서: `.moai/reports/plan-audit/SPEC-INTG-002-audit-2.md`(판정 FAIL 0.84, 커밋하지 않음). 1차 지적 19개는 모두 해소로 확인됨. 새 지적 11개(M-4, S-10~S-15, N-8~N-11)를 모두 다뤘다. 반영하지 않은 지적은 없다. N-9는 이 SPEC의 결함이 아니어서 이 문서를 고치지 않고 sync 목록(plan §G)에 넣었다.

기존 묶음 행 문턱의 근거: 2026-12-13 이 작업 트리에서 `npm --prefix server run eval -- --offline --task intent --recorded openai-gpt-6-luna@<기록>-low`로 기록 4개를 다시 채점했다(서버를 띄우지 않음, `.env` 없음, 네트워크 없음). 기존 109행 101·103·101·100, 전화 오탐 모두 0. 묶음 값은 plan §D.2 (마) 표 그대로다.

| 지적 | 반영 |
|---|---|
| M-4 기준선이 운영 지시문을 재지 않음 | plan §D.2 (마) 다시 씀: 판 10 live를 `--mail-connected true`·`false` 두 조건으로 따로 재고 두 조건 각각 기존 109행 ≥100/109·전화 오탐 0. 기존 묶음 54행 11묶음에 문턱(그 묶음 줄이 들어간 판부터의 기록 최솟값: clarify ≥5/6, twoturn ≥2/3, task_off ≥4/5, 나머지 만점). 칸 없는 조건 측정은 흔들림 확인으로만, 판정에 안 씀. 조건마다 기록 폴더를 따로 두고 점수를 섞지 않음. `evalCli.ts`의 `--mail-connected` 옵션을 §C.2·§D에. REQ-025, AC-025a, §E 위험 행 |
| S-10 출력 계약·플래그·파일 목록 | design §4.1에 `PROMPT_FLAGS.intake = ["agentRuns","mail"]`, 플래그 조합 넷의 계약 표(의도 줄·`mailQuery` 키 줄·안전 블록), `system()` 캐시 키, `fixedText()` 변화와 지문 고정. plan §C.2에 `promptFiles.ts`·`promptSafety.ts`·지문 시험 두 파일. REQ-011 끝 문장, AC-011e(`--check-prompts` 통과, 조합 넷 해시, 없음=`c03fd440`) |
| S-11 데이터 규칙을 조정 가능한 파일에 둠 | 규칙을 `SAFETY.intake`의 `mail` 변형(코드 고정)으로 옮기고 `intake.md` 블록에서는 뺌. REQ-016·020, design §2.4·§4.1, spec §1.4, AC-016c(블록을 비워도 줄이 남음) |
| S-12 기능이 꺼진 서버의 `mail` 줄 | 블록이 숨는 요청에서 서버가 `history`의 `mail` 항목을 모델 입력 전에 버림. REQ-020, design §2.4, plan §C.2(`intent.ts`), AC-020d2 |
| S-13 Microsoft 항목 하나 끊기 안내 | OD-7 대가에 "encoded inside the access token is every permission…" 공식 문장, OD-14 대가 (5)(6), REQ-004·design §6에 "그러면 Outlook 캘린더(또는 메일)도 함께 끊겨요", AC-004c를 c(두 항목 중 하나)·c2(하나만)로 나눔. research R5에 출처, R10-13·plan §F-3에 앱 단위 삭제 확인 |
| S-14 intent 채점 코드 사전 등록 | "intent 채점 판 2"로 이름 붙여 자료·`mail_read` 판 1·문턱과 한 커밋에 넣고 그 커밋을 고정 시점으로 정함(그 전 live 금지). 판 2로 기록 4개 재채점 값(101·103·101·100, 묶음 값)이 그대로여야 함 — §D 명령, AC-024a·b |
| S-15 REQ-021과 OD-13 경계 | REQ-021에 "시작" 정의(사용자 문장 없이 메일 결과만으로는 시작 안 함 / 사용자 문장이 시작한 일은 요약 줄을 문맥으로 쓰고 R2·R3 확인을 따름, 번호·주소는 여전히 안 씀). OD-13 이유·대가 고침. 평가 묶음 `mail_followup` 2행(정상 이어 말하기), AC-021c |
| N-8 OD-13 예와 `mail_history` 기대 | OD-13·§1.4의 "그 호텔에 전화해 줘" 예를 고침(대상 이름은 사용자 글·첨부 메모에서만, `callService.ts:536-538`). `mail_history` 기대에서 코드가 늘 지키는 "번호 칸 비어 있음"을 빼고 모델이 내는 값(`task` 아님, 주소 꼴 없음)만 남김, 번호 칸은 AC-020d 시험으로 |
| N-9 WEB-001 근거 폴더 문장 | 이 SPEC 결함 아님. plan §G sync 목록에 `SPEC-WEB-001/progress.md` §G의 `@fc221b45` → `@e7b199d9` 고침을 더함 |
| N-10 상호 참조·절 순서 | AC 완료 정의의 "plan §A.4" → "§A.3". plan 절 순서를 §D → §D.1 → §D.2로 바꿈 |
| N-11 튜닝과 판정을 같은 자료로 | 사전 등록 규칙에 튜닝 회차·판·묶음별 점수와 "판정 회가 몇 번째 튜닝 뒤인지"를 progress에 적는 줄, §E.1 `prompt_tuning_passes`, AC-024b |

REQ 25·AC 25 그대로(새 요구는 기존 REQ에 넣고 새 시험은 하위 행 AC-004c2·011e·016c·020d2·021c로). intent 새 행은 16 → 18.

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
