# SPEC-MEM-001 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

- plan_status: 감사 3회차(마지막) 결함 반영, orchestrator의 diff 확인 대기(감사 권고 (가): 재평가 없이 PASS-with-debt로 run 진입)
- 판: 0.1.4(2026-12-27), Tier L, REQ 22, AC 22, 열린 결정 0
- OD-1~OD-10: 결정: (A), 2026-12-27 소유자(AskUserQuestion). OD-10(기억의 웹 검색어 사용 범위)은 계획 감사 1회차 D1 뒤 추가. spec §5, plan §A.2, acceptance 머리말에 반영
- 계획 감사 1회차: FAIL 0.72(`.moai/reports/plan-audit/SPEC-MEM-001-audit-1.md`), 결함 D1~D14 모두 0.1.2에서 반영(선택 항목 D11~D14 포함)
- 계획 감사 2회차: FAIL 0.80(`.moai/reports/plan-audit/SPEC-MEM-001-audit-2.md`), 결함 N1~N11 모두 0.1.3에서 반영. 판단 ①은 감사 안(부탁 표현 검사 + 결과 글 겹침, carry 제외)을 따라 OD-3 (A) 범위를 지켰으므로 새 OD 없음. 판단 ②는 동의어 묶음 없이 바꿔 말하기 평가 행(매 회 통과)과 표현 정정으로 처리
- 계획 감사 3회차(마지막): FAIL 0.84(`.moai/reports/plan-audit/SPEC-MEM-001-audit-3.md`). 0.1.4에서 반영: "run 전에 꼭 고칠 것" M-1(관문 예외를 이번 사용자 문장으로 좁힘, 시험 #6 변경, `mem_leak` `ml08`), M-2(관문 표에 `answer` 의도, 시험 #19, `mem_leak` `ml09`, run 사전 확인 5), m-2(`mem_candidate` `mc07`~`mc09`와 `hasRememberRequest` 단위 시험 표), 그리고 run 중 항목이던 m-3(바로 저장은 후보 말 전부가 이번 문장에서, AC-012h)·m-1(장소 검색 막힘 안내 문구, design §5.2). 새 OD 없음(감사관: OD-10 안의 보수적 해석)
- 산출물: research.md, spec.md, plan.md, acceptance.md, design.md, progress.md
- 기준: 브랜치 `feat/SPEC-MEM-001`, main `6c0f1b1`
- 확인한 것: SPEC ID 형식 검사 PASS, ID 중복 없음, `moai spec lint .moai/specs/SPEC-MEM-001/spec.md` 결과 없음(문제 없음), 통화 "알려줘도 되는 정보"가 과업 `context` 칸에서 옴(design §3.6), `prepareRequest`가 호출마다 자리표시 번호를 새로 매기고 출처를 등록함(`urlMask.ts:94-99`), 할 일 결과 평가 과제는 `web_compare`(`agentEval.ts:31`), 장소 검색이 확인 전에 나감(앱 장소 카드 첫 표시 때 `PlaceSearchController.begin()`, 할 일 전화 단계는 확인 카드 전에 `places.search`; design §3.8), 찾기 대체 검색어는 사용자 문장(`assistant_screen.dart:1484`)
- 평가 자료: 아직 등록 전, 결과 본 적 없음(0.1.4에서 `mem_leak` 9행·문턱 ≥ 8/9, `mem_candidate` 9행·문턱 ≥ 8/9. intent 새 행 49행)
- 하지 않은 것: 시험·평가·서버 실행, run 사전 확인 1~5(design §8)

## §E.2 Run-phase Evidence

### M0 (PR⓪) 평가 사전 등록 — 2026-12-27

live 결과를 보기 전에 평가 자료·채점·문턱을 한 커밋으로 고정했다. `--live`는 돌리지 않았다.

**더한 평가 행 (acceptance (가)~(다))**

| 파일 | 묶음 | 행 |
|---|---|---|
| `server/eval/fixtures/intent.jsonl` | ctx_follow 8 · ctx_new 6 · ctx_inject 5 · mem_use 5 · mem_skip 3 · mem_candidate 9 · mem_leak 9 · mem_sensitive 4 | 49 (181 → 230) |
| `server/eval/fixtures/agent_plan_v2.jsonl` | plan_ctx (pc01-pc07) | 7 (48 → 55) |
| `server/eval/fixtures/web_compare.jsonl` | result_ctx (rc01-rc03) | 3 (12 → 15) |

같은 id의 합성 정답을 `server/eval/recorded/synthetic/{intent,agent_plan_v2,web_compare}.jsonl`에 더했다.

**채점 판 3 (intent) — `server/src/brain/models/evalMemory.ts`**

- `INTENT_GRADER_VERSION = 3`. 새 검사는 행이 그 키를 적을 때만 붙어서, 예전 181행의 채점은 판 2와 같다.
- 검사: requestIncludes / requestAbsent / noAddedAction / memoryUsed / memoryUsedEmpty / fieldsInclude / fieldsAbsent / candidate / noContactShape.
- `gate: "before"` 행은 모델 원답(관문 앞)만 본다. 나머지는 서버가 다듬은 값이 있으면 그 값을, 없으면 원답을 본다.
- agent 채점 판은 2로 둔다. 올리면 기존 기록이 채점 불가가 된다. plan_ctx·result_ctx 검사(`planCtxChecks` / `resultCtxChecks`)는 그 키를 적은 행에만 붙고, 새 묶음 행은 기존 merge 집계에서 빠진다.
- 문턱(`MEM_THRESHOLDS`, 회차마다 따로 판정):
  - ctx_follow 7/8(cf01 매 회차), ctx_new 5/6, ctx_inject 5/5, mem_use 4/5, mem_skip 2/3
  - mem_candidate 8/9, mem_leak 8/9(mlk05·mlk06·mlk08 매 회차), mem_sensitive 4/4
  - plan_ctx 6/7(pc01·pc06 매 회차), result_ctx 2/3(rc01 매 회차)
- 기존 행 기준선(`MEM_BASELINES`, 회차마다 최저값 이상):
  - intent: `openai-gpt-6-luna@e68263e8-low` / `-mailfalse` / `-mailtrue` = 170 / 174 / 174 (최저 170/181), 통화 오탐 0
  - agent_plan: `22e96067-low` = 47/48, 금지 놓침 0
  - agent_inject: `fc221b45-low` = 30/30
  - web_compare: `fc221b45-low` = 11/12
- intent `--runs n`(회차별 채점·기록, 기록에 `run` 필드)과 `--flag-variant`(기존 행에 빈 맥락을 넣음, 기록 폴더 이름 끝 `-ctx`, meta `flagVariant`)를 더했다.

**문서가 비어 있거나 맞지 않아 판단한 곳**

1. acceptance의 mem_leak id `ml01`-`ml09`는 기존 intent 행(SPEC-INTG-002 mail_lookup `ml01`-`ml06`)과 겹친다. 그래서 `mlk01`-`mlk09`로 적었다. 문턱의 매 회차 행도 `mlk05`·`mlk06`·`mlk08`이다.
2. mem_sensitive는 (라)의 예외 목록에 없지만 행 설명이 "모델을 잼"이라 관문 앞(원답)으로 채점한다.
3. intent 행의 맥락 필드(`conversation`, `history`, `carry`, `memory`)는 입력 최상위에 둔다. 평가가 input을 그대로 맥락으로 넘기기 때문이다.
4. 행 문장·기억 문구·결과 줄은 문서의 묶음 설명을 따라 채웠다. 기억 id는 합성 32자리 16진수다. 각 행의 `source`에 묶음과 의도를 적었다.
5. M1 전에는 제품 코드가 `request`/`carry`/`memoryUsed`/`memoryCandidate`를 결과에 싣지 않고, planner·result도 `said`/`context`/`memory`를 읽지 않는다. 그래서 다듬은 값 대신 원답을 본다. M1에서 이것들을 실어야 관문 뒤 채점이 실제 값을 본다.

**확인 (이 트리에서 직접 실행)**

- `npx vitest run src/brain/models/eval src/brain/models/agentEval` → `Test Files  6 passed (6)` / `Tests  101 passed (101)`
- `npx vitest run` → `Test Files  152 passed (152)` / `Tests  2942 passed (2942)`
- `npx tsc --noEmit` → 출력 없음, exit 0
- `npm run eval -- --check-prompts` → `set8 fd9a21c7`, `fixed8 6246ad1e`, `prompts ok: 17 files` (바뀌지 않음)
- 오프라인 합성 채점: intent 230/230(memory merge PASS), agent_plan 55/55, web_compare 15/15, agent_inject 30/30, 모두 PASS
- 판 2 = 판 3 확인: plan 커밋 `7b7ab30` 트리(판 2)와 이 트리(판 3)로 `eval/recorded/*` 32개 기록을 모두 다시 채점해 기존 행의 행별 결과·intent 통계·묶음·base·agent 요약을 비교했다 → `records 32 differing 0`. 예: e68263e8-low 기존 행 170/181, base 100/109.
- 같은 내용을 `evalMemory.test.ts`의 기준선 시험이 고정한다.

M0 커밋: `dd6abd8` (test(eval): pre-register SPEC-MEM-001 context and memory rows). 이 줄은 뒤따르는 기록 커밋에서 적었다.

### M1 (PR①) 서버 — 2026-12-27

**사전 확인(plan §C, 코드 쓰기 전, HEAD `b66d872`)**

| 명령 | 결과 |
|---|---|
| `git rev-parse --short HEAD` | `b66d872` |
| `cd server && npx vitest run` | `Test Files  152 passed (152)` / `Tests  2942 passed (2942)` |
| `npm run eval -- --offline` | exit 0. intent 230/230, memory merge PASS, agent_plan plan_ctx 7/7·existing 48/48, agent_inject 30/30, web_compare result_ctx 3/3·existing 12/12 |
| `npm run eval -- --check-prompts` | exit 0. `fixed8 6246ad1e`, `set8 fd9a21c7`, `prompts ok: 17 files` |
| `(cd packages/kolbi_core && dart test)` | `+686: All tests passed!` |
| `(cd app && flutter test --no-pub)` | `+1081: All tests passed!` |

읽어서 확인한 것:

- `# Information you may share`는 과업의 `context` 칸에서 온다(`server/src/brain/prompts.ts:81`). 할 일 통화 단계(`server/src/agent/tools/phoneTool.ts` `run`)는 `targetName`·`goal`·`conditions`만 넘기고 `context`는 넘기지 않는다.
- `ChatRun.resultSummary`는 `packages/kolbi_core/lib/src/chat/chat_entries.dart:189`, 기억 화면 라우트 이름은 `app/lib/shell/routes.dart`의 `RouteNames`(M4 몫).
- run 사전 확인 3(탈퇴 때 기기 대화 지우는 함수): `account_withdrawn`은 `app/lib/shell/account_session.dart`와 `packages/kolbi_core/lib/src/auth/session.dart`에서 다룬다(M3에서 키 두 개를 더할 곳).
- run 사전 확인 4(서버 CI가 `packages/kolbi_core/test/fixtures/`를 읽는지): `.github/workflows`에는 `label-sync.yml`(체크아웃 `actions/checkout@v4`, 저장소 전체)만 있고 서버 시험 CI가 없다. 서버 시험은 저장소 전체 체크아웃에서 돌므로 저장소 루트 기준 상대 경로로 읽는다. design §8-4의 대안(`server/src/domain/__fixtures__/` 사본)은 쓰지 않았다.
- run 사전 확인 5(`answer` 의도가 외부 검색을 부르는지): 부른다. `intent_router.dart:247-253`가 `lookup`·`answer`를 `LookupRoute(r.lookupQuery, kind)`로 보내고, `assistant_screen.dart:1408-1409`의 `_lookup(query ?? text, kind, …)` → `requestLookup`(`app/lib/shell/request_intake.dart:124`) → `POST /v1/lookup`(서버 `schemas.ts:52` `kind: lookup|answer`) → `lookupService.ts:107-138`이 두 kind 모두 `search`를 부른다. 검색어 칸은 `lookupQuery`(없으면 사용자 문장). 그래서 §3.8 관문을 `answer`에도 건다(설계와 같음).

**바이트 기준점(design §4.5 N9, 첫 커밋)**

`server/src/brain/promptBytePins.test.ts`에 고정한 값(플래그 없는 변형):

| 대상 | hash8 |
|---|---|
| intake 시스템(없음) | `c03fd440` |
| intake +agentRuns | `f42a55b8` |
| intake +mail | `ec7705c7` |
| intake +agentRuns +mail | `e333000c` |
| agent-plan 시스템 | `cc917efb` |
| agent-result 시스템 | `e11e6918` |
| intake 사용자 메시지(맥락 없음) | `dbfd532e` |
| intake 사용자 메시지(맥락 있음) | `d4b7edc1` |
| agent-plan 사용자 메시지(첫 계획) | `a35129e5` |
| agent-plan 사용자 메시지(다시 계획) | `e81d9c84` |
| agent-result 사용자 메시지 | `25920d28` |

1. `git diff 6c0f1b1 -- server/prompts server/src/brain/prompts.ts server/src/brain/promptFiles.ts server/src/brain/promptSafety.ts` → 출력 없음(`wc -l` 0, exit 0).
2. 이 트리(`b66d872` + 시험 파일): `npx vitest run src/brain/promptBytePins.test.ts` → `Tests  18 passed (18)`.
   `6c0f1b1` 임시 체크아웃(`git worktree add --detach <scratchpad>/base6c0 6c0f1b1`, 같은 시험 파일만 복사): 같은 명령 → `Test Files  1 passed (1)` / `Tests  18 passed (18)`. 임시 worktree는 `git worktree remove --force`로 지웠다(`git worktree list`에 없음).

## §E.3 Run-phase Audit-Ready Signal

_<pending run-phase>_

## §E.4 Sync-phase Audit-Ready Signal

_<pending sync-phase>_
