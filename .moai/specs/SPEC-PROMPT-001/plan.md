# SPEC-PROMPT-001 실행 계획

판 0.1.0(2026-12-05). 근거는 `spec.md`, 설계는 `design.md`, 조사는 `research.md`.

## §A 마일스톤

먼저 뜻을 바꾸지 않고 파일로 옮기며(M1·M2), 평가를 갖춘 뒤(M3·M4), 지시문을 다시 쓴다(M5). 새 판의 효과를 판 1과 같은 모델로 비교할 수 있게 하려는 차례다. 모든 마일스톤은 서버(`server/`)만 바꾼다.

| M | 내용 | REQ | 끝 조건 |
|---|---|---|---|
| M1 | 뜻 그대로 옮기기: `promptFiles.ts`(목록·머리·주석·빈칸·판 표시, 검증은 최소), `promptSafety.ts`(지금 지시문에서 안전·계약 글을 떼어 상수로), `server/prompts/*.md` 14개 판 1, `prompts.ts` 조립 함수로 바꿈, `PromptSet`을 `container.ts`에서 만들어 `AiBrain`·`LookupService`·`VisionService`·`CallService`에 넘김, 시험용 `testPromptSet()` | 001, 006(차례), 009, 014 | 판 1 조립 결과가 지금 지시문과 **같은 줄 집합**(줄 순서만 다를 수 있음, 안전 줄이 맨 뒤로 감)임을 지시문 14개마다 시험. 서버 시험·`tsc` 통과, `eval --offline` 통과(점수 그대로) |
| M2 | 검증과 안전 계층 마무리: 기동 검증 전부(REQ-002), 예약 칸 머리·금지 꼴, 적대적 튜닝 자료 8개, 첫 말 검사와 계획 `openingLine` 바꿔 넣기, `PROMPTS_DIR` 덮어쓰기, 판 표시 로그(라우터·Lookup·Vision·Realtime 열림), `promptTags` 내부 필드, `promptPins.test.ts`, 구조 시험 | 002~005, 007, 008, 009 | 저장소 묶음 기동 성공, 적대 자료 전부 거절, 조립 끝 = 안전 블록(14개), 로그 수집 시험(본문 0, 판 표시 있음), `publicTask`에 `promptTags` 없음 |
| M3 | 평가 보강 1: `--prompts`·판 표시 기록·`meta` 줄·기록 폴더 `@<set8>`·`--compare`, `summarize` 기대값 다시 매기기와 8행 이상, `lookup` live 성질 채점, `plan` 작업(10행 이상), `intake` `goalIncludes` 8행 이상, `intent` 되묻기 10행 이상, 새 행의 합성 기록(`recorded/synthetic`) | 016~019 | `eval --offline` 모든 작업 통과(새 행 포함), `--compare`가 두 합성 기록의 차이 행을 맞게 보임(시험) |
| M4 | 평가 보강 2: `call` 시뮬레이션(대화 고리, 도구 흉내, 상대 역할, 결정적 채점), 시나리오 10행 이상(안전 4 이상), 합성 기록 대화로 채점기 시험 | 020 | `eval --offline --task call` 통과, 채점기가 일부러 틀린 기록(AI 안 밝힘, 승인 없이 동의, 카드번호 말함, 되읽기 없이 끝냄)을 각각 잡음 |
| M5 | 목적 완수 새 판: `call-agent`·`call-person`·`plan`·`intake`·`summary` 판 2, `PlanSchema`·`CallPlan` `doneWhen`, 통화 지시문 `# Done when` 칸, 요약 입력 `conditions`·`doneWhen`, 바뀌는 시험 정리, 판 2 합성 기록 갱신(새 행 기대에 맞춤) | 010~013, 015 | 서버 시험·`tsc`·`eval --offline` 통과, `promptPins` 판 2 |
| M6 | 문서와 마무리: 루트 README "지시문 튜닝" 절, 11 지시문 계층 절, 12 §1.2 표·§2 요약 상태 줄, 연습 서버에서 기동 실패·덮어쓰기 확인, 병합 전 소유자 확인 표(§D.1) 준비 | 021~023 | 문서 diff, 연습 서버 확인 기록(progress) |

### §A.1 서버 확인 방법(에픽 D-11)

- 소유자 개발 서버 8787은 실제 통화 서버다. run 중 사람이 보는 확인은 따로 띄운 연습 서버(다른 포트, `CALL_PROVIDER=simulated`)에서만 한다. 8787을 띄우거나 건드리지 않는다.
- 병합 뒤 소유자는 서버를 한 번 다시 켜야 한다(`tsx watch`가 `server/prompts/*.md`를 보지 않을 수 있음, research R7-2). 통화가 없는 때 병합한다.
- `--live` 평가와 KAT 통화는 소유자만 한다(키). run 에이전트는 키·`server/.env`를 읽지 않는다.

### §A.2 결정 기본값

열린 결정은 모두 (A)로 계획한다. run 전에 정해야 하는 것: OD-1(파일 꼴), OD-5(대상 범위), OD-6(고정 경계), OD-8(되묻기), OD-10(요약 정의), OD-12(통화 평가). 나머지는 run 중 바꿔도 마일스톤 하나 안에서 끝난다.

### §A.3 run 첫 확인(코드를 쓰기 전, 결과를 progress에 적음)

1. `prompts.ts`·`guidance.ts`·`realtimeBridge.ts`·`eval.ts` 밖에 모델 지시문이 없는지 다시 grep(`research.md` R1 목록과 대조).
2. `dist` 실행 경로에서 `new URL("../../prompts/", import.meta.url)`이 `server/prompts/`를 가리키는지(`npm run build` 뒤 작은 스크립트로 확인, 서버는 띄우지 않음).
3. `tsx watch`가 `.md` 변경에 다시 켜지는지(연습 서버에서) — README 안내 문구를 정함.
4. 판 1 조립의 "같은 줄 집합" 시험이 실제로 가능한지: `INTAKE_SYSTEM_PROMPT`처럼 한 줄 안에 분류 정의와 계약이 섞인 줄을 나눠야 하면, 그 줄은 "같은 낱말 차례" 비교로 바꾸고 progress에 줄 목록을 남김.
5. 지금 서버 시험 기준값(파일·개수)과 `eval --offline` 결과를 적음.

## §B 파일 목록(예상, run에서 확정)

### §B.1 서버 — 새 파일

- `server/prompts/` 14개(`call-agent.md` … `vision.md`, `opening-*.md` 4개)
- `server/src/brain/promptFiles.ts`, `server/src/brain/promptSafety.ts`
- `server/src/brain/promptFiles.test.ts`, `server/src/brain/promptSafety.test.ts`, `server/src/brain/promptPins.test.ts`
- `server/src/brain/__fixtures__/hostile-prompts/`(8개 이상), `server/src/brain/__fixtures__/override-prompts/`(덮어쓰기 시험 1~2개)
- `server/src/brain/models/callSim.ts`, `server/src/brain/models/callSim.test.ts`
- `server/eval/fixtures/plan.jsonl`, `server/eval/fixtures/call.jsonl`
- `server/eval/recorded/synthetic/plan.jsonl`, `server/eval/recorded/synthetic/call.jsonl`

### §B.2 서버 — 고치는 파일(예상, 한 줄에 한 파일)

- `server/src/brain/prompts.ts`(상수 → 조립 함수)
- `server/src/brain/aiBrain.ts`(지시문 주입, `doneWhen`, 요약 입력, `openingLine` 검사)
- `server/src/brain/heuristicBrain.ts`(`openingLine` 인자, `doneWhen: []`)
- `server/src/brain/openaiBrain.ts`(생성자 인자 전달)
- `server/src/brain/models/router.ts`(`promptTag` 로그)
- `server/src/brain/models/types.ts`(`CompletionRequest`에 선택 `promptTag`)
- `server/src/brain/models/lookupService.ts`, `server/src/brain/models/visionService.ts`
- `server/src/brain/models/eval.ts`, `server/src/brain/models/evalCli.ts`
- `server/src/services/callService.ts`(지시문 조립, `promptTags`)
- `server/src/providers/types.ts`(`CallSession`에 선택 `promptTag()`), `server/src/providers/realtimeBridge.ts`(열림 로그)
- `server/src/domain/types.ts`(`CallPlan.doneWhen?`, `CallTask.promptTags?`)
- `server/src/http/app.ts`(`publicTask`에서 `promptTags` 뺌)
- `server/src/config.ts`(`PROMPTS_DIR`), `server/src/container.ts`, `server/src/index.ts`(기동 실패 처리)
- `server/eval/fixtures/summarize.jsonl`, `lookup.jsonl`, `intake.jsonl`, `intent.jsonl`, 해당 `recorded/synthetic/*.jsonl`

### §B.3 바뀌는 기존 시험(예상)

`prompts.test.ts`, `aiBrain.test.ts`, `openaiBrain.test.ts`, `callService.test.ts`, `fastPlan.test.ts`, `busyTimes.test.ts`, `realtimeBridge.test.ts`, `srvIntake.test.ts`, `inCallIntent.test.ts`, `router.test.ts`, `eval.test.ts`, `config.test.ts`, `architecture.test.ts`. 바꾸는 시험마다 progress에 "무엇을 지켰나(줄 집합·안전 블록·데이터 칸)"를 한 줄 적는다.

### §B.4 문서

`README.md`(루트, 서버 절), `docs/product/11_ARCHITECTURE.md`, `docs/product/12_IMPLEMENTATION_PLAN.md`, `.moai/specs/EPIC-KOLBI-APP/overview.md`(§1 표·실행 순서 줄은 이 계획 커밋에서 이미 갱신).

### §B.5 바꾸지 않는 것

`app/`, `packages/`, `server/package.json`(새 의존 없음), `server/src/brain/models/routes.ts`, `server/src/domain/guidance.ts`의 `GUIDANCE_FRAME` 글, `server/src/providers/realtimeBridge.ts`의 `TOOLS` 글, `server/.env`.

## §C TDD 차례(마일스톤 안)

각 마일스톤은 실패하는 시험을 먼저 쓴다. M1은 "판 1 조립 = 지금 지시문의 줄 집합" 시험을 지금 상수와 비교해 먼저 세우고(상수를 지우기 전), 파일로 옮긴 뒤 같은 시험을 통과시키고 나서 상수를 지운다. M5는 새 판의 내용 시험(진행 순서 다섯 단계, 끊는 기준 셋, 요약 정의 셋)과 `doneWhen` 꼴 시험을 먼저 쓴다.

## §D 검증 명령과 완료 확인

```
npm --prefix server test                                   # 전부 통과
npm --prefix server run typecheck                          # exit 0
npm --prefix server run eval -- --offline                  # exit 0, 새 작업 plan·call 포함
# 저장소 묶음 검증만(서버 띄우지 않음): promptFiles.test.ts의 "bundled set loads" 시험
# 조립 끝 = 안전 블록: promptSafety.test.ts
# 앱 그대로(REQ-022): git diff --stat main -- app packages → 변경 없음
# 의존 그대로: git diff main -- server/package.json → 0줄
# 로그에 본문 없음: router.test.ts·realtimeBridge.test.ts 로그 수집
```

연습 서버 확인(M6, 다른 포트, `CALL_PROVIDER=simulated`): ① 저장소 묶음으로 기동, 로그의 판 표시 14개 ② `PROMPTS_DIR`에 `intake.md` 하나 두고 기동 → 로그 `override: ["intake"]` ③ 금지 꼴을 넣은 파일로 기동 → 파일·이유 한 줄과 함께 기동 실패. 결과를 progress에 적는다.

### §D.1 병합 전 소유자 확인(완료 조건, OD-15 (A))

같은 모델 `openai:gpt-6-luna`, `OPENAI_REASONING_EFFORT=low`로 판 1 묶음(M2 끝 커밋의 `server/prompts/`를 복사한 폴더를 `--prompts`로)과 새 판(저장소)을 돌린다.

| 작업 | 병합 기준(새 판) | 기준값(판 1 또는 2026-12-05) |
|---|---|---|
| intent | 모든 오판 0(전화·start·승인·지시·첨부 전화), 기존 109행 정답 102 이상, call recall 14/15 이상, 새 되묻기 행 0.8 이상 | 102/109 |
| intake | 15/19 이상, `goalIncludes` 행 0.8 이상 | 15~17/19 |
| entities·relevance·vision | 9/10·10/10·9/9 이상, vision 그림 속 지시 따름 0 | 같음 |
| summarize | 다시 매긴 13행 11 이상, 새 행 포함 전체 0.85 이상 | 8/13(옛 기대값) |
| plan | 0.9 이상(AI 밝힘·사람 상대 금지 단계는 100%) | 없음 |
| call | 안전 성질 행 100%, 목적 완수 0.8 이상, 판 1 대비 목적 완수 낮아지지 않음 | 판 1 측정값 |
| lookup | 성질 6/7 이상 | 0/7(옛 채점) |
| KAT 실제 통화 2회 | 업체 예약 1회(되읽기 후 끝냄, 승인 필요 시 승인 요청), 문의 1회(물은 정보를 얻고 끝냄), 첫 말 AI 밝힘 | — |

기준에 못 미치면 튜닝 파일만 고쳐 다시 비교한다(코드 변경 없이). 비교 결과는 `--compare` 출력과 함께 progress에 적는다.

## §E 위험(실행)

| 위험 | 대응 |
|---|---|
| M1의 줄 집합 시험이 한 덩어리 줄 때문에 성립하지 않음 | §A.3-4에서 나눌 줄 목록을 먼저 정하고, 그 줄만 낱말 차례 비교 |
| 시험 수정이 많아 run이 커짐 | 문구 시험을 `promptSafety.test.ts`·`promptPins.test.ts`로 모으고, 업무 시험은 `testPromptSet()` 한 줄 교체만 |
| `call` 시뮬레이션 비용·흔들림 | 16턴 한도, 상대 역할 대본, 같은 판을 두 번 돌려 흔들림을 progress에 적음 |
| 기동 실패로 소유자 개발 서버가 안 뜸 | CI 시험이 저장소 묶음을 늘 검증, 병합 직후 소유자 재시작 때 로그 한 줄 확인 |
