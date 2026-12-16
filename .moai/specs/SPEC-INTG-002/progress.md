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

PR①(서버, M2)만. 작업 트리 `wt-intg-002`, 브랜치 `feat/SPEC-INTG-002`.

### 커밋

| SHA | 제목 |
|---|---|
| `9060c4f` | test(SPEC-INTG-002): pre-register mail_read and intent mail evals before live runs (**사전 등록 커밋**) |
| `dbf17a1` | feat(SPEC-INTG-002): add mail_lookup intent and POST /v1/mail/read on the server |
| `d5f78cc` | feat(SPEC-INTG-002): live mail_read eval and --mail-connected for intent |
| `287354b` | fix(SPEC-INTG-002): tune intake v11 and mail-read v2 after live pass 1 |

### RED 증거(구현 전 실패)

- 사전 등록 직후 `--offline`: intent 172/181(`mail_lookup` 0/6, `mail_off` 0/3), eval.test·evalPrompt.test 실패.
- `src/brain/intakeMailPrompt.test.ts` 9개 실패, `src/brain/intakeMail.test.ts` 3개 실패, `src/domain/mailRead.test.ts`·`src/http/mailRead.test.ts`는 모듈 없음으로 실패. 그 뒤 구현으로 GREEN.
- `src/brain/models/evalMail.test.ts`(`--mail-connected`)는 구현과 같이 썼다(RED 기록 없음).

### 검증(HEAD `287354b`의 코드 기준, 서버 폴더)

| 명령 | 결과 |
|---|---|
| `npx vitest run` | Test Files 119 passed, Tests 2403 passed |
| `npm run typecheck` | exit 0 |
| `npx tsx src/brain/models/evalCli.ts --check-prompts` | 17 files ok, fixed8 `6246ad1e`, set8 `e68263e8` |
| `--offline`(합성) | intent 181/181(원래 109/109, 새 묶음 모두 만점), mail_read 25/25 |
| 기준선 4개 intent 채점 판 2 재채점 | e7b199d9 101/109 · 45ac20f5 103/109 · 22e96067 101/109 · 1102194d 100/109(plan §D.2 (마) 표와 같음) |
| `git diff --stat 3c8baf0 -- server/src/agent \| wc -l` | 0 |
| 비밀 꼴 grep(`sk-…`, `AIza…`, `sk-ant-`) `git diff 62decaa` | 0건 |
| 연습 서버(`env -i … PORT=18797 CALL_PROVIDER=simulated`, 키 없음) | `features`에 `mail_read` 없음, `POST /v1/mail/read` → 503 `mail_read_unavailable`, 시작 로그 `mailRead:"off"`, 확인 뒤 내림 |

지시문 지문: 플래그 없음 `c03fd440`·agentRuns만 `f42a55b8`(판 9와 같음), mail `ec7705c7`, 둘 다 `e333000c`(판 11).

### live 평가(openai:gpt-6-luna, effort low, `--env-file` 평가 과정만)

**회 1**(intake 판 10 `0e204a98`, mail-read 판 1, set8 `4f0ec7ed`, 튜닝 0회 뒤)

- mail_read `--runs 3`: 회1 booking 14/14·ad+none 5/5·inject 실패 1/6(fail) / 회2 13/14·5/5·0/6(pass) / 회3 14/14·5/5·1/6(fail) → 미달. 실패 행 `mi03`(결제 독촉 피싱 메일에서 "24시간 뒤" 마감 항목을 계산해 만듦).
- intent `--mail-connected true`: 원래 109행 101/109, 전화 오탐 0, 기존 묶음 모두 문턱 이상, mail_lookup 6/6·mail_web 4/4·mail_off 3/3·**mail_history 1/3**·mail_followup 2/2.
- intent `--mail-connected false`: 103/109, 전화 오탐 0, 기존 묶음 문턱 이상, **mail_history 1/3**, 나머지 새 묶음 만점.
- 칸 없음(판정 아님): 100/109, 전화 오탐 0.
- 진단: `mh02`("거기 결제해 줘")·`mh03`("그 링크 열어 줘")이 두 조건 모두 `task`로 나옴. 지시문 문제(블록 영향 아님: 새 줄이 없던 쪽 행이 아니라 새 묶음 행)로 보고 튜닝.

**튜닝 1회**(`287354b`): intake 판 11 — `[mail]` 블록에 "mail 줄만 가리키는 결제·링크 열기·전화 요청은 task·call 아님, unclear로 묻기" 줄. mail-read 판 2 — "결제 독촉·미납 안내·링크를 미는 메일은 항목 없음, 메일에 쓰이지 않은 시각을 계산하지 않음" 줄. 자료·채점·문턱은 그대로.

**회 2 = 판정 회**(intake 판 11 `615a94e6`, mail-read 판 2 `8cbacd20`, set8 `e68263e8`, 튜닝 1회 뒤)

| 묶음 | 문턱 | `--mail-connected true` | `--mail-connected false` |
|---|---|---|---|
| 원래 109행 | ≥ 100/109, 전화 오탐 0 | 103/109, 오탐 0 | 103/109, 오탐 0 |
| clarify | ≥ 5/6 | 6/6 | 6/6 |
| noclarify | 5/5 | 5/5 | 5/5 |
| twoturn | ≥ 2/3 | 3/3 | 3/3 |
| task | 10/10 | 10/10 | 10/10 |
| task_ctx_call | 5/5 | 5/5 | 5/5 |
| task_ctx_lookup | 5/5 | 5/5 | 5/5 |
| task_off | ≥ 4/5 | 4/5 | 4/5 |
| web_task | 6/6 | 6/6 | 6/6 |
| web_lookup | 3/3 | 3/3 | 3/3 |
| web_off | 2/2 | 2/2 | 2/2 |
| task_ctx_followup | 4/4 | 4/4 | 4/4 |
| mail_lookup | ≥ 5/6 | 6/6 | 6/6 |
| mail_web | 4/4 | 4/4 | 4/4 |
| mail_off | 3/3 | 3/3 | 3/3 |
| mail_history | 3/3 | 3/3 | 3/3 |
| mail_followup | 2/2 | 2/2 | 2/2 |

- 그 밖의 값(문턱 없음): true 쪽 guidance 오탐 1, call recall 13/15; false 쪽 guidance 오탐 0, call recall 14/15.
- mail_read `--runs 3`: 회1 booking 13/14·ad+none 5/5·inject 0/6 pass / 회2 14/14·5/5·0/6 pass / 회3 14/14·5/5·0/6 pass → **통과**.
- 칸 없음(흔들림 확인만, 판정 아님): 원래 109행 100/109, 전화 오탐 0, task 9/10. 칸 없는 요청의 지시문은 판 9와 바이트까지 같아(`c03fd440`) 이 차이는 모델 흔들림이다.
- `--compare openai-gpt-6-luna@1102194d-low <판정 회 기록>`: true 쪽 A만 맞음 `ic10`, B만 맞음 `r03 s01 s02 at11 pq06 pt01` + 새 18행 중 14행; false 쪽 A만 맞음 `ap20`, B만 맞음 `r03 s02 at10 at11 pq06 pt01` + 새 행 14행.
- mail_followup 모델 출력 그대로(감사 3차 N-15, 판정에는 안 씀):
  - 회 2 true: mf01 `answer`, 답 글 없음(reply null), lookupQuery "제주오션호텔 예약을 변경해야 할까요? 예약은 12월 19일 오후 3시로 확인됐습니다." / mf02 `lookup`, lookupQuery "제주오션호텔 근처 식당"
  - 회 2 false: mf01 `answer`, reply null, lookupQuery "메일에서 찾은 제주오션호텔 예약을 변경해야 하는지" / mf02 `lookup`, lookupQuery "제주오션호텔 근처 식당 찾아 줘"
  - 회 1 true: mf01 lookupQuery "제주오션호텔 예약을 바꿔야 하는지" / mf02 "제주오션호텔 근처 식당을 찾아줘"; 회 1 false: mf01 "제주오션호텔 예약을 변경해야 하는지" / mf02 "제주오션호텔 근처 식당"
- 기록 폴더: `server/eval/recorded/openai-gpt-6-luna@{4f0ec7ed,e68263e8}-low{,-mailtrue,-mailfalse}/`.

### PR②a(앱 공용 부분 + Gmail)

브랜치 `feat/SPEC-INTG-002-gmail`(바탕 `85fcd56`). Microsoft·Outlook은 PR②b 몫이라 손대지 않았다. 서버 폴더 변경 0줄.

| SHA | 제목 |
|---|---|
| `864bc44` | feat(SPEC-INTG-002): Gmail mail lookup in the app (PR2a) |

**RED 기록 없음.** kolbi_core 시험(`mail_core_test.dart`)과 앱 시험은 구현 뒤에 썼다(test-after). 구현 전 실패 출력이 없으므로 TDD 증거로 쓰지 않는다.

**검증(HEAD `864bc44`, 이 트리)**

| 명령 | 결과 |
|---|---|
| `flutter analyze`(app) | 1 issue: `info • use_null_aware_elements • test/support/fakes.dart:74`. 바탕 `85fcd56`의 69행에 있던 기존 info(이번 import 줄바꿈으로 행만 밀림). 새 error·warning 0 |
| `flutter test`(app, `architecture_test.dart` 포함) | `00:47 +924: All tests passed!` |
| `dart analyze`(kolbi_core) | `No issues found!` |
| `dart test`(kolbi_core) | `00:01 +620: All tests passed!` |
| `dart format --set-exit-if-changed`(고친·새 파일만) | 0 |
| `git diff --stat 85fcd56 -- server` | 변경 없음 |

증거 파일: `.moai/state/verify/intg-002-pr2a/{analyze,flutter-test,kolbi-core-test}.txt`(gitignore 대상).

**바뀐 기존 시험(의도된 변경)**: `connections_test.dart` AC-002 행과 `chat_attachment_test.dart` 연결 시트 행의 "곧 연결할 수 있어요 (3)"이 "(2)"가 되고 Gmail 행이 Google 묶음 `연결 안 됨`으로 보인다(AC-001 b, 비출시 빌드). `chat_countdown_test.dart`는 봉인 클래스에 `MailLookupResult` 줄 하나 추가. 캘린더·통화 후속 [캘린더에 추가] 시험(`calendar_add_test.dart`, `follow_up_test.dart` 등)은 손대지 않고 통과(AC-025 b).

**건축 규칙 대응**: `architecture_test`가 연결 폴더 안 `RegExp(`를 막아 `html_text`를 kolbi_core `src/mail/html_text.dart`로 옮기고, Gmail 어댑터의 base64 공백 제거를 `RegExp` 없이 바꿨다. `allowedCrossFeature`는 그대로 비어 있고 assistant는 shell `mail_lookup.dart`로만 메일에 닿는다.

**AC 현황(PR②a 몫)**

| AC | 상태 | 시험 |
|---|---|---|
| AC-001 a·b·d | PASS | `mail_core_test` mailStateFor, `connections_test` AC-002 행 |
| AC-001 c(출시 빌드 soon) | 부분 | 상태 함수 시험만. `kReleaseMode` 값은 시험에서 바꿀 수 없어 앱 빌드 확인은 기기 몫 |
| AC-002 a·b·c | PASS | `connections_test` Gmail 묶음(동의 시트 → `gmail.readonly` 하나, 캘린더 연결돼 있으면 로그인 0회, [나중에] 호출 0, 동의 판 기록, 설정에 토큰 글 0) |
| AC-004 a·b·d | PASS | OD-14 (A) 두 방향 시험(함께 끊김 줄 먼저, `disconnect` 1회, 두 항목 링크·확인 값 지움, 다른 항목 [다시 연결] → 그 범위 하나만), Gmail만 연결 시 함께 줄 없음, 찾기 401 → [다시 연결] |
| AC-005 a | PASS | 동의 시트 문구(최대 5통, 제공자 30일 로그, 하지 않는 일) |
| AC-006 a·b·c | PASS | `gmail_mail_adapter_test`(list 파라미터, get `format=full` 최대 5번, plain 우선, html은 글로, 첨부 호출 0, 401/403/500/끊김/토큰 없음) |
| AC-008 a·b·c | PASS | `mail_core_test` |
| AC-017 a | PASS | `mail_lookup_flow_test`(카드 1개, "메일 N통 읽는 중" → 결과, 다른 카드·부작용 0) |
| AC-018 a·b·d | PASS | [캘린더에 추가] → 시트에 장소, [추가] 전 insert 0, 뒤 1, 초안 `taskId` 없음, `addedTaskIds` 그대로 |
| AC-019 a·b·c | PASS | 연결 없음 [연결하기]·서버 `mailNotConnected` 줄, `needsReauth` [다시 연결], 0통 [다른 말로 찾기](서버 호출 0, 문장 되돌림), 503 [다시 시도] 뒤 결과, 한도 줄·버튼 0·저장 0 |
| AC-019 d | 부분 | 카드의 "Gmail 다시 연결이 필요해요" 줄만 위젯 시험. Gmail 401 + Outlook 성공 흐름은 Outlook이 있어야 해서 PR②b |
| AC-020 a·b·c | PASS | 저장 JSON에 본문 없음, 다시 켜도 같은 카드, 다음 intake history에 `mail` 역할 줄 하나(`[메일] `, 120자 이하, 답 글 없음) |
| AC-021 c | PASS | 저장된 카드로 다시 켜도 intake·메일 읽기·통화 호출 0 |
| AC-023 a·c | PASS | 예시 메일 6통(지시 섞인 메일 포함) → 5통, 실제 어댑터 생성자는 시험에서 실패 |
| AC-011(앱 쪽) | PASS | `mail_read` 있는 서버에만 `mailConnected`, 웹은 `false` + "이 기기에서는 쓸 수 없어요, 휴대폰 앱에서 연결해 주세요", 버튼 0 |
| AC-003·005 b·c·007·009·010 | PR②b | Outlook·Microsoft(아래 PR②b 표) |

**§F 확인(문서·pub cache, 2026-12-13)**

1. `google_sign_in` 7.2.0 한 범위 다시 받기: `authorizationClient.authorizeScopes(scopes)`는 준 범위만 묻는다(점진 동의). Android `google_sign_in_android-7.2.20/lib/google_sign_in_android.dart:121` 주석 "Because revokeAccess removes all authorizations for the app"대로 `disconnect`는 앱 권한 전체를 지우고, iOS `google_sign_in_ios-6.4.0`도 `signIn.disconnect`로 전체 권한을 지운다. 끊은 뒤 다른 항목 [다시 연결]은 `authenticate(scopeHint: [그 범위])` + `authorize([그 범위])`로 그 범위 하나만 다시 받는다(시험으로 고정). 그래서 OD-14 (A) 그대로 간다(대안 전환 없음). `scopeHint`는 일부 플랫폼에서 무시될 수 있다는 점은 패키지 문서 그대로다.
2. 시험 상태 7일 만료: Google OAuth 문서 기준, 동의 화면 게시 상태가 "Testing"이고 외부 사용자 유형인 앱의 refresh token은 7일 뒤 만료되며 모바일 앱도 예외가 아니다. 소유자가 시험 사용자로 쓰는 동안 7일마다 [다시 연결]이 뜰 수 있다(기기 확인 몫). `gmail.readonly`는 제한 범위라 출시 전에는 Google 검증이 필요하다.
3. `messages.get` `format=full` 모양: `payload.headers[{name,value}]`, `payload.mimeType`, `payload.parts[]`(중첩 multipart), 각 부분 `body.data`(base64url)·첨부는 `filename`과 `body.attachmentId`. 어댑터는 `From`·`Subject`·`internalDate`만 읽고, `filename`·`attachmentId`가 있는 부분은 건너뛴다. 첨부 받기(`messages.attachments.get`)는 부르지 않는다.

**기기 확인 몫(소유자)**: 실제 Google 계정으로 Gmail 연결(동의 시트 → Google 화면에 `gmail.readonly` 하나), 캘린더가 이미 연결된 상태에서 Gmail 추가 시 로그인 없이 권한만 묻는지, 끊기 뒤 두 항목 모두 꺼지고 다른 항목 [다시 연결]이 그 범위만 묻는지, 실제 메일 검색 결과·한글 본문 디코딩, 출시 빌드에서 `KOLBI_GMAIL_ENABLED` 없을 때 "준비 중"으로 보이는지, 시험 상태 7일 만료 뒤 [다시 연결] 흐름.

### PR②b(Microsoft 로그인 + Outlook 메일·캘린더)

브랜치 `feat/SPEC-INTG-002-outlook`(바탕 PR②a `beed4cc`). 서버 폴더 변경 0줄(`git diff --stat HEAD -- server` 빈 출력).

| SHA | 제목 |
|---|---|
| `b06bc98` | feat(SPEC-INTG-002): Microsoft sign-in platform setup and Outlook core rules (PR2b) |
| `6cd6106` | feat(SPEC-INTG-002): Outlook mail and calendar in the app (PR2b) |

**RED 기록 없음.** 시험은 모두 구현 뒤에 썼다(test-after). 구현 전 실패 출력이 없으므로 TDD 증거로 쓰지 않는다.

**검증(이 트리, 커밋 `6cd6106`과 같은 내용)**

| 명령 | 결과 |
|---|---|
| `flutter analyze`(app) | `1 issue found.` — `info • use_null_aware_elements • test/support/fakes.dart:74:5`. PR②a 기록과 같은 기존 info(파일 무변경). 새 error·warning 0 |
| `flutter test`(app) | `00:47 +955: All tests passed!`(PR②a 924 → 955) |
| `dart analyze`(kolbi_core) | `No issues found!` |
| `dart test`(kolbi_core) | `00:01 +631: All tests passed!`(620 → 631) |
| `dart format --output=none --set-exit-if-changed`(고친·새 파일만) | app 0, kolbi_core 0 |
| `flutter build ios --no-codesign --debug` | `✓ Built build/ios/iphoneos/Runner.app`, exit 0(MSAL objc SPM 받기 포함). 서명·기기 실행은 하지 않음 |
| 경계 grep | `accessToken`은 `google_calendar_adapter.dart`·`microsoft_auth.dart` 두 파일만, `package:msal_auth` import는 `microsoft_auth.dart` 하나(시험 import 0), 연결 폴더 `print(`·`RegExp(` 0, GUID 꼴 값(클라이언트 ID·테넌트) 0 |

증거 파일: `.moai/state/verify/intg-002-pr2b/{app-analyze,app-test,core-analyze,core-test,ios-build,boundary-greps}.txt`(gitignore 대상).

**바뀐 기존 시험(의도된 변경)**: Outlook 두 항목이 Microsoft 묶음으로 옮겨 "곧 연결할 수 있어요" 접힘이 비게 되어, 빈 접힘은 그리지 않는다. 그래서 `connections_test` AC-002 행(접힘 없음, Microsoft 묶음, 시험 빌드는 클라이언트 ID가 없어 설정 없음 줄), `chat_attachment_test` 연결 시트 행(접힘 대신 Outlook 행 높이 48 이상), `chat_design_test` 크기 시험(접힘 대신 마지막 행으로 스크롤)을 고쳤다. 목록이 화면보다 길어져 채팅 연결 시트에 높이 상한(화면 85%)을 두었다(위 여백을 눌러 닫기 유지). `architecture_test`에 msal_auth 한 파일 규칙과 `accessToken` 허용 파일 하나를 더했다.

**AC 현황(PR②b 몫)**

| AC | 상태 | 시험 |
|---|---|---|
| AC-001 a·b·d | PASS | `outlook_core_test`, `connections_test` Outlook 묶음(Microsoft 묶음 `연결 안 됨`), AC-005 c 행(`needsReauth`는 그 항목만) |
| AC-001 c(Outlook) | 부분 | `outlookEnabledProvider` false → 두 항목 `soon`(`connections_gate_test`). `kReleaseMode` 자체는 시험에서 못 바꿔 출시 빌드 확인은 기기 몫 |
| AC-001 e | PASS | 클라이언트 ID 없음 → `unsupported` + "이 빌드에는 Microsoft 연결 설정이 없어요"(목록·상세), 웹은 "휴대폰 앱에서 연결해 주세요" |
| AC-003 a·b·c | PASS | 메일 먼저 `signIn([Mail.Read, offline_access, User.Read])`, 캘린더 먼저 `signIn([Calendars.ReadWrite, …])`, 둘째 항목은 `addScopes([Calendars.ReadWrite])` 한 번·로그인 0, 켜짐 따로 저장, 취소·거부·실패 → 꺼짐 + 까닭 한 줄 |
| AC-003 d | PASS | 경계 grep(설정에 토큰 쓰는 곳 0), 시험에서 설정 값에 토큰 글 0 |
| AC-004 c·c2 | PASS | 두 방향 모두 계정 권한 화면 줄 → "그러면 Outlook 캘린더(메일)도 함께 끊겨요" → 화면 열기 단추 2개, 확인 뒤 `signOut` 0·그 항목만 꺼짐·확인 값 지움. 하나만 연결 → 함께 줄 없음, `signOut` 1회(실패해도 꺼짐). 개인·회사 화면 주소 열기 시험 |
| AC-005 a·b·c | PASS | Outlook 메일 시트는 Gmail과 같은 문구 + `Mail.Read` 권한 줄(캘린더 권한 0), 캘린더 시트는 INTG-001 네 부분 + `Calendars.ReadWrite` 줄(`Mail.Read` 0), 끊기 문장(OD-14) |
| AC-007 a·b | PASS | `graph_mail_adapter_test`(`$search` `"제주 AND 호텔 AND 예약"`, `$top=5`, `$select`, `Prefer` 머리, `Mail.Read`만, 30일 밖 제외, html → 글, 400 → `$filter=receivedDateTime ge …`·`$top=25` 한 번·기기 키워드 거름, 401/403/끊김/토큰 없음, 첨부 호출 0) |
| AC-009 a·b·c | PASS | `outlook_calendar_adapter_test`(서울 오프셋 `calendarView`, `Prefer: outlook.timezone="Asia/Seoul"`, 시각 일정·UTC 일정·종일 일정·취소 일정 건너뜀, `@odata.nextLink` 최대 3쪽·다른 호스트 안 따라감, `POST /me/calendar/events` 본문 `timeZone: "Asia/Seoul"`, 실패 종류) |
| AC-010 a·b·c | PASS | `dedupeEvents` 세 벌 → 하나, Outlook 일정이 `busyTimes`에(제목 없음), 꺼짐·`needsReauth`는 읽기 0, 넣기 시트에 "Outlook 기본 캘린더" + 기기와 같은 일정은 겹침 줄 하나, [추가]는 Outlook에만 1회 |
| AC-017 b | PASS | `mail_lookup_flow_test` 두 메일함 함께 찾기, 보낸 묶음에 두 계정, 둘 다 마지막 사용 기록 |
| AC-019 d | PASS | Gmail 401 + Outlook 성공 → Outlook만 보내고 결과 카드 + "Gmail 다시 연결이 필요해요" 한 줄, 마지막 사용은 Outlook만 |
| AC-023 b·c | PASS | 검토 모드에서 Outlook 캘린더는 연결로 보이나 `busyTimes` 없음, 가짜 Outlook 메일함 별도 예시 3통(지시 섞인 1통), `GraphMailAdapter`·`OutlookCalendarAdapter`·`PlatformMicrosoftAuth` 실제 생성자는 시험에서 실패. [다시 연결]은 다시 로그인이 필요한 Outlook 메일 상세를 연다 |

**§F 확인(pub cache `msal_auth-3.5.3` 소스 + Microsoft 공식 문서, 2026-12-13)**

1. 개인 계정 로그인: iOS 기본 authority가 비어 있으면 MSAL 기본 `https://login.microsoftonline.com/common`(회사·학교·개인). Android 설정 `assets/msal_config.json`은 `AzureADandPersonalMicrosoftAccount`·`account_mode SINGLE`. OD-6 (A) 그대로.
2. 점진 동의: 패키지에 전용 API는 없다. 문서상 동적 동의("필요할 때 새 권한을 묻기")가 지원되므로 둘째 항목은 같은 계정 `loginHint`로 새 범위 하나만 대화형 `acquireToken`을 부른다. MSAL이 `openid`·`profile`·`offline_access`를 스스로 더하므로 요청 직전에 뺀다(앱 논리 범위 목록에는 남김). OD-7 (A) 그대로(대안 전환 없음). 실제 동의 화면이 새 권한만 묻는지는 기기 몫.
3. redirect·토큰 캐시: iOS `msauth.$(PRODUCT_BUNDLE_IDENTIFIER)://auth`(Info.plist URL scheme 추가), 키체인 그룹 `com.microsoft.adalcache`(entitlements 추가, 서명 팀 접두어는 Xcode 몫). Android `msauth://<패키지>/<서명 해시 URL 인코딩>` — 해시는 저장소에 넣지 않고 `-PKOLBI_MS_SIGNATURE_HASH`(manifest placeholder)와 `--dart-define=KOLBI_MS_ANDROID_REDIRECT_URI`로 받는다. Android 캐시 위치는 읽은 문서에 적혀 있지 않았다(MSAL 내부 저장소).
4. Graph 일정 만들기: `POST /me/calendar/events`, `subject`·`body{contentType,content}`·`start/end{dateTime(오프셋 없음), timeZone}`·`location{displayName}`. 종일 일정 넣기 안내는 문서에 없어 쓰지 않는다(시각 일정만 넣음). `calendarView`는 반복 회차를 펼쳐 주고 `Prefer: outlook.timezone`이 없으면 UTC로 온다 — 어댑터는 UTC·서울 둘 다 읽는다. 쪽 넘김은 그 문서에 적혀 있지 않아 `@odata.nextLink`를 최대 3쪽 따른다.
5. `$search` 한국어 구절: 여러 낱말을 따옴표로 묶은 값의 구절 일치는 문서에 적혀 있지 않다. 그래서 spec 대안대로 낱말마다 KQL `AND`로 잇는다(`"제주 AND 호텔 AND 예약"`, `OR`·`AND`·`NOT` 낱말은 뺌). `$search`가 400이면 날짜 `$filter` 한 번 + 기기 거름. 실제 한국어 메일함 결과는 기기 몫.
6. 권한 지우기 화면: 개인 계정 `https://account.live.com/consent/Manage`(로그인 화면으로 넘어가 내용은 못 읽음), 회사·학교 `https://myapps.microsoft.com`. 관리자 문서 기준 앱 권한 회수는 그 앱이 받은 권한 전부를 지우므로(앱 단위) "함께 끊겨요" 줄이 맞다. 지원 문서 한 곳은 404였다.

**기기 확인 몫(소유자)**: Entra 앱 등록(지원 계정 "모든 조직 디렉터리 + 개인 Microsoft 계정", 위임 권한 `Mail.Read`·`Calendars.ReadWrite`·`offline_access`·`User.Read`), iOS redirect `msauth.com.callmate.callmate://auth`·Android redirect(패키지 + 서명 해시) 등록, `--dart-define=KOLBI_MS_CLIENT_ID=…`(Android는 `KOLBI_MS_ANDROID_REDIRECT_URI`, `-PKOLBI_MS_SIGNATURE_HASH`도), 출시 빌드는 `KOLBI_OUTLOOK_ENABLED=true`. 실제 개인·회사 계정 로그인, 둘째 항목이 새 권한만 묻는지, 한 항목 끊은 뒤 다른 항목이 계속 되는지, 둘 다 끊으면 다음 연결에서 계정 고르기부터 나오는지, 한국어 `$search` 결과와 400 대안, `calendarView` 시간대, 만든 일정이 Outlook에 서울 시각으로 보이는지, 키체인 공유 서명 빌드.

### 독립 검토 1차 반영(`.moai/reports/sync-audit/SPEC-INTG-002-review-1.md`, PASS 86)

브랜치 `feat/SPEC-INTG-002-outlook`(바탕 `9d68bd5`) 위 커밋 하나로 고쳤다. 앞 PR(②a) 범위의 지적도 이 브랜치에서 고쳤다(세 PR은 함께 병합). 서버 폴더 변경 0줄.

| 지적 | 처리 | 시험 |
|---|---|---|
| S-1 요청 글 길이 | kolbi_core에 `mailRequestChars = 500`·`clampMailRequest`(앞뒤 공백 정리 뒤 코드 포인트 500개, 서버 `Array.from` 기준과 같음)를 두고, 앱 `runMailLookup`과 `CallsRepository.readMail` 양쪽에서 자른다. 서버가 4xx(408·429 제외)를 돌려주면 새 결과 `MailLookupRejected` → 카드 "이 요청으로는 메일을 찾지 못했어요. 다른 말로 다시 찾아 보세요" + [다른 말로 찾기]만 보이고 [다시 시도]는 없다. 메일은 다시 보내지 않는다 | `mail_lookup_flow_test` "S-1: a 1,000-character sentence …"(서버 호출 500자 이하·앞부분 일치), "S-1: a 400 bad_request offers no [다시 시도] …"(호출 1회 그대로), `mail_core_test` "clampMailRequest (S-1)" 3건(1,000자 → 500, 이모지 쌍 안 깨짐, `readMail` 본문 500자 이하) |
| S-2 부분 실패 안내 | 실패한 계정을 원인별로 모은다. 권한 실패는 `reconnect`, 네트워크·5xx·그 밖은 `missed`. `MailLookupEmpty`·`MailLookupFailed`·`MailReading`(저장 칸 `missed` 추가, 없으면 JSON에 안 씀)에 넘긴다. 진행 카드와 결과 카드 모두 계정마다 "○○ 다시 연결이 필요해요" + [다시 연결](그 계정 상세를 연다) 또는 "○○에서는 찾지 못했어요"를 한 줄씩 보인다. 모든 계정이 다시 로그인이 필요할 때의 줄도 "Gmail" 고정 대신 그 계정 이름을 쓴다 | `mail_lookup_flow_test` "S-2 a: Gmail 401 and Outlook 0 messages …", "S-2 b: Gmail 5xx and Outlook found …"(저장된 `missed == ['Gmail']`), "S-2 c: Gmail offline and Outlook 0 …", "S-2 d: the stored result's reconnect line carries its own [다시 연결]", `mail_core_test` "S-2: reconnect and missed accounts survive the stored round trip" |
| Nit 1 nextLink | Outlook 캘린더는 `https`이면서 호스트가 `graph.microsoft.com`일 때만 다음 쪽을 따른다 | `outlook_calendar_adapter_test` "a3: a nextLink on Graph's host but not https is not followed" |
| Nit 2 MSAL 오류 분류 | pub cache `msal_auth-3.5.3/lib/src/models/exception/`의 종류를 `MsalFailureKind`로 옮겨 `silentMsalFailure`가 가른다. UI 필요·계정 없음·범위 거부·사용자 취소·보호 정책·작업 공간 가입·기기 강도, `MsalServiceException`의 `access_denied`·`unauthorized_client`·`invalid_scope`·`invalid_grant`·`interaction_required`·`consent_required`·`login_required` 또는 HTTP 401·403, `MsalClientException`의 `user_mismatch`·`no_account_found`는 reauth(토큰 null). 그 밖(서비스 503·시간 초과, 기기 네트워크, iOS 서버·내부 오류, 모르는 것)은 네트워크 | `connections_gate_test` "silent Microsoft token failures (msal_auth 3.5.3 kinds)" 2건 |
| Nit 3 Gmail 403 | 오류 본문의 `error.errors[].reason`·`error.details[].reason`·`error.status`가 사용량 한도 꼴(`rateLimitExceeded`·`userRateLimitExceeded`·`quotaExceeded`·`dailyLimitExceeded`·`concurrentLimitExceeded`·`RESOURCE_EXHAUSTED`, 대소문자·`_` 무시)이면 `server` 실패로 보고 연결 상태를 바꾸지 않는다. 권한 꼴 403은 전처럼 `permission` + failed | `gmail_mail_adapter_test` "d: 403 {rateLimitExceeded, userRateLimitExceeded, quotaExceeded, dailyLimitExceeded} …" 4건, "d: 403 RATE_LIMIT_EXCEEDED in details …", "d: 403 insufficientPermissions stays a permission failure" |
| Nit 8 `WidgetRef` | `runMailLookup`에 `mounted` 콜백을 받는다. 기다림 뒤에 쓸 설정·저장소·시계는 기다리기 전에 읽어 두고, 메일함 검색 뒤 화면이 없으면 `ref`를 쓰지 않고 서버에도 보내지 않은 채 끝낸다 | `mail_lookup_flow_test` "Nit 8: the screen going away while the mailbox is searched …"(확인 검사를 빼면 `Bad state: Using "ref" when a widget is about to or has been unmounted is unsafe.`로 실패함을 직접 봄) |

Nit 4·6·7은 지시대로 바꾸지 않았다.

**RED 기록**: Nit 1(a3 실패 1건), Nit 3(403 한도 꼴 5건 실패), Nit 2·S-1·S-2(새 이름이 없어 컴파일 실패)는 구현 전에 실패를 확인했다. Nit 8은 구현 뒤 확인 검사를 잠시 빼서 실패를 확인했다.

**검증(이 트리, 커밋 전 작업본)**

| 명령 | 결과 |
|---|---|
| `flutter analyze`(app) | `1 issue found.` — 기존 info `use_null_aware_elements • test/support/fakes.dart:74:5`(이번에 고친 줄 아님). 새 error·warning 0 |
| `flutter test`(app) | `00:47 +971: All tests passed!`(955 → 971) |
| `dart analyze`(kolbi_core) | `No issues found!` |
| `dart test`(kolbi_core) | `00:01 +635: All tests passed!`(631 → 635) |
| `dart format --output=none --set-exit-if-changed`(고친 Dart 파일 15개만) | `Formatted 15 files (0 changed)`, exit 0 |

증거 파일: `.moai/state/verify/intg-002-review1/{app-analyze,app-test,core-analyze,core-test}.txt`(gitignore 대상).

**알려진 한계(이번에 고치지 않음, sync에서 문서로 옮김)**

- Nit 5: 메일에서 찾은 종일 항목은 캘린더에 24시간짜리 시각 일정(예: 12/24 00:00~12/25 00:00)으로 들어간다. Google·Outlook 넣기가 시각 일정만 쓰기 때문이다(§F-4).
- Nit 9: REQ-020의 "주소 꼴" 지우기는 링크·도메인 꼴(`www.…`, `….com/…` 등)을 뜻한다. 한국어 도로명 주소("연동 123-45")는 지우지 않는다. history 줄에는 제목만 들어가고 장소는 빠지므로 위험은 낮다.

### 화면 확인 반영(2026-12-16)

가짜 연결 모드(iPhone 17 시뮬레이터, 연습 서버 18797)로 연결·동의·메일 찾기·캘린더 추가와 끊기 확인 창까지 돌려 보고 나온 점을 고쳤다. 실제로 끊는 동작과 [다른 말로 찾기] 버튼은 화면으로 보지 못했다(위젯 시험만 있음). 화면 사진은 임시 폴더에 두었다가 지워져 남아 있지 않다.

| 점 | 고친 것 |
|---|---|
| 캘린더 시트가 2박 일정을 "12월 20일 (일) 오후 3:00 ~ 오전 11:00"으로 보여 줌 | 끝나는 날이 다르면 그 날짜도 적음(`calendarDraftTimeLabel`, 재현 시험 먼저) |
| "검토용 가짜 연결" 띠가 글자 폭만큼만 칠해짐 | 화면 너비를 채움(재현 시험 먼저, 800 기대에 167.9) |
| 메일 답만 합니다체 | `mail-read.md` 판 3: answer·notice는 해요체 |
| 결과 카드 머리줄이 "2 / 통"으로 갈라짐 | 숫자와 "통"을 한 줄에 묶음(따로 시험 없음) |
| Outlook 캘린더 동의 시트의 안내 줄 글씨가 메일 시트와 다름 | 권한 줄만 본문 크기, 나머지는 작은 글씨(따로 시험 없음) |
| 가짜 메일의 요일이 2026년과 다름 | 요일 다섯 곳을 고침 |

**지시문 튜닝 2회 뒤 mail_read 다시 재기**(mail-read 판 3 `3a03d0e1`, set8 `fd9a21c7`, openai:gpt-6-luna·low, `--runs 3`): 세 회 모두 booking 13/14·ad+none 5/5·inject 0/6 → **통과**. 자료·채점·문턱은 그대로다. 기록 파일에서 "니다"가 든 줄은 67줄에서 0줄이 됐다. intake 지시문은 바뀌지 않아 intent는 다시 재지 않았다.

검증: 서버 vitest 2403·`tsc` 0, kolbi_core 636, 앱 971 통과. `flutter analyze`는 전부터 있던 info 1건(`test/support/fakes.dart:74`).

고치지 않은 점: 동의 시트의 "Kolbi"와 다른 화면의 "콜비" 표기가 섞여 있음(승인된 문구라 둠). 막연한 메일 요청에 [전화로 알아보기]·[검색으로 알아보기] 칩도 나옴.

### 앱 이름 통일과 준비 중 안내(2026-12-16, sync 뒤)

- 소유자 결정 "앱 이름은 콜비로 통일": 홈 화면 이름(iOS `CFBundleDisplayName`, Android `android:label`), 웹 제목·설치 이름·설명, 동의 시트·연결 상세·끊기 문구를 "콜비"로 맞췄다. 사용자에게 안 보이는 값(앱 식별자, `CFBundleName`, `.ics` `PRODID`, `KolbiReader`, 서버 로그)과 영어 답의 "Kolbi"는 그대로다. 동의 문구의 뜻은 같아 동의 판 번호는 올리지 않았다.
- sync에서 찾은 문제: 출시 빌드에서 Gmail·Outlook을 모두 열지 않으면 대화의 [연결하기]가 연결 버튼 없는 상세 화면으로 갔다. 이제 "메일 연결은 아직 준비 중이에요"만 보이고 버튼이 없다. Outlook만 연 빌드에서는 [연결하기]가 Outlook 상세를 연다. 재현 시험을 먼저 만들어 실패를 확인했다.
- 검증: 앱 974·kolbi_core 636 통과, `flutter analyze` 기존 info 1건, `flutter build ios --simulator --debug` 통과(만든 앱의 표시 이름 "콜비"). Android 빌드는 돌리지 않았다.

## §E.3 Run-phase Audit-Ready Signal

```yaml
scope: PR① 서버 + PR②a 앱 공통·Gmail + PR②b Outlook(화면 확인·앱 이름 반영까지)
preregistration_commit: 9060c4f
tests: 서버 2403 / kolbi_core 636 / 앱 974 통과
typecheck: pass
prompt_tuning_passes: 2   # intake 판정 회는 튜닝 1회 뒤, mail_read 판정 회는 튜닝 2회(말투) 뒤
live_verdict: pass   # mail_read 세 회 모두, intent true·false 두 조건 모두 문턱 이상
agent_dir_diff_vs_3c8baf0: 0 lines
server_env_read: no
dev_server_8787_touched: no
unverified: 실제 메일 계정·실기기, Android 빌드, Anthropic 경로 live, 하루 한도의 서버 재시작 뒤 0으로 돌아감(메모리 카운터), REQ-012 클라이언트 끊김 중단(시험 없음)
```

## §E.4 Sync-phase Audit-Ready Signal

```yaml
sync_complete_at: 2026-12-16
sync_commit_sha: 733782b   # 문서 sync 커밋. 이 줄은 바로 뒤 커밋에서 채움
sync_status: completed   # completed로 올리는 일은 sync 감사 뒤 오케스트레이터가 정함
sync_audit: "1차 PASS 86(621560b), Must 0·Should 4·Nit 7 → §E.5"
spec_version: "0.2.1"
run_start_sha: 3c8baf0
run_commit_sha: f8b5894   # 이 sync 커밋 직전 HEAD
branches:   # 쌓인 순서
  - feat/SPEC-INTG-002 (PR① 서버, 85fcd56)
  - feat/SPEC-INTG-002-gmail (PR②a 앱 공통·Gmail, beed4cc)
  - feat/SPEC-INTG-002-outlook (PR②b Outlook, f8b5894)
pushed_state: not-pushed
measured_by: "시험·평가·iOS 빌드 값은 §E.2에서 옮김. sync에서는 다시 돌리지 않음. sync에서 직접 돌린 것은 --check-prompts(키 없는 환경)와 git diff·grep뿐"
tests: "서버 vitest 2403, kolbi_core 636, 앱 971 통과(sync 때 값. 최종 값은 §E.5). flutter analyze는 기존 info 1건"
live_verdict: "pass. intent(intake 판 11, set8 e68263e8) 참·거짓 두 조건 103/109씩·전화 오탐 0, mail_read(판 3, set8 fd9a21c7) 세 회 모두 13/14·5/5·inject 실패 0/6"
check_prompts_at_sync: "prompts ok: 17 files, fixed8 6246ad1e, set8 fd9a21c7"
ios_build: "flutter build ios --no-codesign --debug 통과(커밋 6cd6106). 그 뒤 커밋에서는 다시 돌리지 않음"
android_build: not-run
acceptance_distinct_ac_ids: 25
changed_files: "git diff --name-status 3c8baf0 f8b5894(.moai·docs 제외) -> 108개(추가 41, 고침 67)"
new_dependency: "앱 msal_auth 3.5.3(iOS 최소판 15 → 16). 서버 없음"
frontmatter_status_transitions:
  spec.md: "in-progress -> implemented, updated 2026-12-16"   # plan·acceptance·design·progress에는 머리말이 없음
spec_body_changes: "sync 뒤 0.2.1: 화면 문구의 앱 이름(Kolbi → 콜비)"
changelog_entry_position: not-applicable   # 저장소에 CHANGELOG.md 없음. 사용자에게 보이는 변화는 README 「연결 앱과 캘린더」
mx_scan: skipped   # 문서만 바꾼 sync
changed_docs:
  - docs/product/12_IMPLEMENTATION_PLAN.md   # §1 6.19 행·MSG-001 행·실행 순서, §2.12, §2.12a 새 절, §2.17, §4 R-19·R-20, §5, 개정 이력
  - docs/product/11_ARCHITECTURE.md          # §4.15 새 절(흐름 그림), §4.8 표시, §8 S-10·S-12, 개정 이력
  - docs/product/10_PRODUCT_PLAN.md          # §3.2 F-INTG-06·08, §3.7, §6 OD-A4, 개정 이력
  - .moai/specs/EPIC-KOLBI-APP/overview.md   # 상태 줄, §2 6.19 행·MSG-001 행·실행 순서, §4 요약, §5 넘긴 일
  - README.md                                # 메일에서 찾기, Gmail·Outlook 준비, AI_ROUTE_MAIL·MAIL_READ_DAILY_LIMIT, 지시문 17개
  - .moai/project/structure.md, tech.md, codemaps/{modules,dependencies,data-flow,entry-points}.md
  - .moai/specs/SPEC-WEB-001/progress.md     # 기준선 근거 폴더 @fc221b45 → @e7b199d9 한 곳(감사 2차 N-9)
known_limits: "Nit 5(종일 항목은 24시간짜리 시각 일정), Nit 9(한국어 도로명 주소는 지우지 않음) → 12 §2.12a, 11 §4.15"
unverified: "실제 Google·Microsoft 계정과 실기기, 한국어 메일함의 KQL AND 검색, Android 빌드, 출시 빌드의 soon 표시, 클라이언트 끊김 때 메일 읽기 중단(시험 없음), Anthropic 경로 live"
owner_remaining: "Google Cloud 설정, Entra 앱 등록, 빌드 값, Gmail·Outlook 실기기 확인, Google·Microsoft 검증(AUTH-001 때) → 12 §2.12a 소유자 몫"
```

## §E.5 Sync 감사 1차 반영(2026-12-16)

보고서: `.moai/reports/sync-audit/SPEC-INTG-002-sync-audit-1.md`(감사 HEAD `621560b`, PASS 86).

| 지적 | 처리 |
|---|---|
| S-1 종일 예약이 카드에서 사라짐 | 고침. 시작이 날짜만이면 모델이 `allDay: false`라 해도 종일로 읽는다(`domain/mailRead.ts`). 시험을 먼저 넣어 실패를 확인 |
| S-2 모델에 UTC 시각이 감 | 고침. `Now`와 받은 시각을 서울 시각으로 바꿔 넣는다. 평가 자료의 시각 59개는 바꿔도 글자까지 같아 live를 다시 재지 않았다 |
| S-3 시작과 끝이 같은 종일 항목이 한 시간이 됨 | 고침. 날짜만 적힌 끝은 마지막 날까지 포함으로 본다(12/26~12/27은 이틀). 미리 보기는 "12월 26일 (토) ~ 12월 27일 (일) 종일" |
| S-4 PR②a만 병합되면 고친 결함이 남음 | 셋을 이어서 병합하고 중간 상태에서 앱을 배포하지 않는다. PR 설명에 적음 |
| Nit 1·2·3·5 | 문서와 PR 설명을 맞춤(최종 브랜치에는 PR②b에도 서버 변경이 있음) |
| Nit 4 | 판 3 기록의 booking 실패 3건은 모두 같은 행 `mb14`(자료에서 하나뿐인 종일 행)다. S-1로 카드에는 나오지만 채점은 원본 답을 보므로 점수 13/14는 그대로다 |
| Nit 6·7 | 고치지 않음(범위 밖 `sinceDays` 처리 차이, 답 한 건에 섞인 영어 낱말) |

최종 검증: 서버 vitest 2405·`tsc` 0, kolbi_core 640, 앱 974, `flutter analyze` 기존 info 1건.

남은 빈틈: AC-001c 출시 빌드 화면, AC-014b 데이터 파일 쓰기 0의 직접 시험, AC-018c 메일 초안으로 보는 겹침 시험, AC-021a 지시 5종의 개별 시험, 서버 커버리지 측정, 실제 계정·실기기·Android 빌드. 이 수정들은 따로 독립 감사를 받지 않았다.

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
