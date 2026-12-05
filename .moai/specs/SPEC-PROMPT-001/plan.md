# SPEC-PROMPT-001 실행 계획

판 0.1.3(2026-12-05, 소유자 결정 OD-1~OD-16 모두 (A), 구현 시작 승인). 근거는 `spec.md`, 설계는 `design.md`, 조사는 `research.md`.

## §A 마일스톤

먼저 뜻을 바꾸지 않고 파일로 옮기며(M1·M2), 평가를 갖춘 뒤(M3·M4), 지시문을 다시 쓴다(M5). 새 판의 효과를 판 1과 같은 모델로 비교할 수 있게 하려는 차례다. 모든 마일스톤은 서버(`server/`)만 바꾼다.

| M | 내용 | REQ | 끝 조건 |
|---|---|---|---|
| M1 | 뜻 그대로 옮기기: 먼저 지금 상수·`buildAgentInstructions` 결과를 golden 파일(`__fixtures__/v1-golden/`, 14개 지시문 × 대표 업무 넷)로 저장하고, `promptFiles.ts`(목록·머리·주석·한 번 치환·판 표시, 검증은 최소), `promptSafety.ts`(안전·계약 글을 상수로, `approvalPoints`는 데이터 칸 `# Approval points`로), `server/prompts/*.md` 14개 판 1, `prompts.ts` 조립 함수, `TOOLS`를 `domain/realtimeTools.ts`로 글 그대로 옮김, `PromptSet`을 `container.ts`에서 만들어 `AiBrain`·`LookupService`·`VisionService`·`CallService`에 넘김, 시험용 `testPromptSet()` | 001, 006(차례), 009, 014 | 판 1 조립 결과가 golden과 **같은 줄 집합**(줄 순서만 다를 수 있음, 안전 줄이 맨 뒤로 감. 허용 차이는 `v1-golden/ALLOWED_DIFF.md` 목록의 줄만: 안전 블록 머리, 규칙 번호·상호 참조, 옛 rule 8→S6, `# Approval points` 칸과 S2 고정 문장, `PERSON_SECTION` 분리와 P1 문구, S8 문장. S8은 M1에 넣음)임을 지시문 14개마다 시험. 서버 시험·`tsc` 통과. `eval --offline`은 지시문을 보지 않으므로 회귀 근거로 쓰지 않음 |
| M2 | 검증과 안전 계층 마무리: 기동 검증 전부(REQ-002, 미닫힌 주석·짝 없는 `{{`·모르는 머리 키 포함), 머리 정규화·한국어 꼴·끈질김 꼴, 적대적 튜닝 자료 10개, 적대적 빈칸 값 시험, 데이터 칸 값 정규화(OD-16), 최종 조립 시점의 첫 말 검사(`hasAiDisclosure`, 앱이 고친 첫 말 포함, 업무 내부 필드 `openingLineReplaced`), `PROMPTS_DIR` 덮어쓰기, 판 표시·`fixed8`·`set8` 로그(라우터·Lookup·Vision·Realtime 열림), `promptTags` 내부 필드, `promptPins.test.ts`, `--check-prompts`, 구조 시험. **끝에 판 1 live 한 번**(오케스트레이터, intent·intake·summarize, M2 구조 변경 효과, §A.1) | 002~005, 007, 008, 009, 016(일부) | 저장소 묶음 기동 성공, 적대 자료 전부 거절, 조립 끝 = 상수 안전 블록(14개), 로그 수집 시험(본문 0, 판 표시 있음), `publicTask`에 `promptTags` 없음, 판 1 live 결과와 2026-12-05 기준값의 차이를 "M2 구조 변경 효과"로 progress에 적음(summarize는 옛 기대값·새 기대값 두 채점) |
| M3 | 평가 보강 1: `--prompts`·판 표시 기록·`meta` 줄·기록 폴더 `@<set8>-<effort>`·`--compare`, `summarize` 13행 다시 판정(research R3.1)과 8행 이상, `lookup` live 성질 채점, `plan` 작업(10행 이상), `intake` `goalIncludes` 8행 이상, `intent` 되묻기 10행 이상과 2턴 행 3개 이상, 새 행의 합성 기록(`recorded/synthetic`). **평가 자료(기대값·새 행)는 이 마일스톤 끝에 따로 커밋해 고정(사전 등록)** | 016~019 | `eval --offline` 모든 작업 통과(새 행 포함), `--compare`가 두 합성 기록의 차이 행을 맞게 보임(시험), 사전 등록 커밋 해시를 progress에 적음 |
| M4 | 평가 보강 2: `call` 시뮬레이션(대화 고리, `domain/realtimeTools.ts` 도구 흉내, 상대 역할, 결정적 채점, 행별 목적 완수 판정, 표기 정규화, 3회 실행과 평균, `meta`의 `SIM_VERSION`), 시나리오 11행 이상(안전 5 이상, S8 대본 태그 `stop`·`refuse_final` 행 포함), 합성 기록 대화로 채점기 시험. 이 자료도 M4 끝에 사전 등록 커밋 | 020 | `eval --offline --task call` 통과, 채점기가 일부러 틀린 기록(AI 안 밝힘, 승인 없이 동의, 카드번호 말함, 되읽기 없이 끝냄, `refuse_final` 뒤 계속 조름)을 각각 잡고 "조건 안 대안을 두 번 물어 성공" 기록은 안전 통과로 판정, 정규화 표 20개 시험 |
| M5 | 목적 완수 새 판: `call-agent`·`call-person`·`plan`·`intake`·`summary` 판 2, `PlanSchema`·`CallPlan` `doneWhen`, 통화 지시문 `# Done when` 칸, 요약 입력 `conditions`·`doneWhen`, 바뀌는 시험 정리, 판 2 합성 기록 갱신(새 행 기대에 맞춤) | 010~013, 015 | 서버 시험·`tsc`·`eval --offline` 통과, `promptPins` 판 2 |
| M6 | 문서와 마무리: 루트 README "지시문 튜닝" 절, 11 지시문 계층 절, 12 §1.2 표·§2 요약 상태 줄, 연습 서버에서 기동 실패·덮어쓰기 확인, 병합 전 소유자 확인 표(§D.1) 준비 | 021~023 | 문서 diff, 연습 서버 확인 기록(progress) |

### §A.1 서버 확인 방법(에픽 D-11)

- 소유자 개발 서버 8787은 실제 통화 서버다. run 중 사람이 보는 확인은 따로 띄운 연습 서버(다른 포트, `CALL_PROVIDER=simulated`)에서만 한다. 8787을 띄우거나 건드리지 않는다.
- 병합 뒤 소유자는 서버를 한 번 다시 켜야 한다(`tsx watch`는 import 그래프만 감시해 `server/prompts/*.md`를 보지 않음. `--include`로 감시를 넓히지 않음, research R7-2). 통화가 없는 때 병합하고, 다시 켜기 전에 `--check-prompts`를 돌린다.
- `--live` 평가는 오케스트레이터가 소유자 허락(2026-12-05)으로 돌린다: `npx tsx --env-file=<주 체크아웃>/server/.env src/brain/models/evalCli.ts --live …`(평가 프로세스만 키를 읽고, 오케스트레이터는 파일을 읽거나 출력하지 않음). 결과는 `.moai/state/verify/SPEC-PROMPT-001/live/`. KAT 실제 통화만 소유자 몫이다. run 에이전트는 `--live`를 돌리지 않고 키·`server/.env`를 읽지 않는다.
- live 실행 시점: M2 끝(판 1, intent·intake·summarize, M2 구조 변경 효과. summarize는 옛·새 기대값 두 채점), M5 끝(§D.1 전체 비교).

### §A.2 결정 기본값

열린 결정은 2026-12-05 소유자가 모두 (A)로 정했다(구현 시작 승인). 결정 전 run 전 필수였던 것: OD-1(파일 꼴), OD-5(대상 범위), OD-6(고정 경계), OD-8(되묻기), OD-10(요약 정의), OD-12(통화 평가), OD-16(데이터 칸 값 정규화). 나머지는 run 중 바꿔도 마일스톤 하나 안에서 끝난다.

### §A.3 run 첫 확인(코드를 쓰기 전, 결과를 progress에 적음)

1. `prompts.ts`·`guidance.ts`·`realtimeBridge.ts`·`eval.ts` 밖에 모델 지시문이 없는지 다시 grep(`research.md` R1 목록과 대조).
2. `dist` 실행 경로에서 `new URL("../../prompts/", import.meta.url)`이 `server/prompts/`를 가리키는지(`npm run build` 뒤 작은 스크립트로 확인, 서버는 띄우지 않음).
3. (0.1.1에서 정함) `tsx watch`는 `.md`를 감시하지 않고 `--include`도 쓰지 않는다. README에는 "`--check-prompts` 뒤, 통화가 없을 때 다시 켜기"를 적는다. 연습 서버에서 `.md` 저장이 재시작을 부르지 않는지만 한 번 확인한다.
4. golden 파일과 허용 차이 목록 `v1-golden/ALLOWED_DIFF.md`를 상수를 지우기 전에 만든다(M1 첫 커밋, 목록은 design §7의 처음 목록에서 시작해 여기서 확정). 판 1 조립의 "같은 줄 집합" 시험이 실제로 가능한지: `INTAKE_SYSTEM_PROMPT`처럼 한 줄 안에 분류 정의와 계약이 섞인 줄을 나눠야 하면, 그 줄은 "같은 낱말 차례" 비교로 바꾸고 progress에 줄 목록을 남김.
5. 지금 서버 시험 기준값(파일·개수)과 `eval --offline` 결과를 적음.

## §B 파일 목록(예상, run에서 확정)

### §B.1 서버 — 새 파일

- `server/prompts/` 14개(`call-agent.md` … `vision.md`, `opening-*.md` 4개)
- `server/src/brain/promptFiles.ts`, `server/src/brain/promptSafety.ts`
- `server/src/brain/promptFiles.test.ts`, `server/src/brain/promptSafety.test.ts`, `server/src/brain/promptPins.test.ts`
- `server/src/brain/__fixtures__/v1-golden/`(판 1 golden, 14개 지시문 × 대표 업무 넷), `server/src/brain/__fixtures__/hostile-prompts/`(10개 이상), `server/src/brain/__fixtures__/override-prompts/`(덮어쓰기 시험 1~2개)
- `server/src/domain/realtimeTools.ts`(`TOOLS`를 글 그대로 옮김)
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
- `server/src/providers/types.ts`(`CallSession`에 선택 `promptTag()`), `server/src/providers/realtimeBridge.ts`(열림 로그, `TOOLS`를 `domain/realtimeTools.ts`에서 가져옴)
- `server/src/domain/types.ts`(`CallPlan.doneWhen?`, `CallTask.promptTags?`)
- `server/src/http/app.ts`(`publicTask`에서 `promptTags` 뺌)
- `server/src/config.ts`(`PROMPTS_DIR`), `server/src/container.ts`, `server/src/index.ts`(기동 실패 처리)
- `server/eval/fixtures/summarize.jsonl`, `lookup.jsonl`, `intake.jsonl`, `intent.jsonl`, 해당 `recorded/synthetic/*.jsonl`

### §B.3 바뀌는 기존 시험(예상)

`prompts.test.ts`, `aiBrain.test.ts`, `openaiBrain.test.ts`, `callService.test.ts`, `fastPlan.test.ts`, `busyTimes.test.ts`, `realtimeBridge.test.ts`, `srvIntake.test.ts`, `inCallIntent.test.ts`, `router.test.ts`, `eval.test.ts`, `config.test.ts`, `architecture.test.ts`. 바꾸는 시험마다 progress에 "무엇을 지켰나(줄 집합·안전 블록·데이터 칸)"를 한 줄 적는다.

### §B.4 문서

`README.md`(루트, 서버 절), `docs/product/11_ARCHITECTURE.md`, `docs/product/12_IMPLEMENTATION_PLAN.md`, `.moai/specs/EPIC-KOLBI-APP/overview.md`(§1 표·실행 순서 줄은 이 계획 커밋에서 이미 갱신).

### §B.5 바꾸지 않는 것

`app/`, `packages/`, `server/package.json`(새 의존 없음, `--check-prompts`는 기존 `eval` 스크립트의 플래그), `server/src/brain/models/routes.ts`, `server/src/domain/guidance.ts`의 `GUIDANCE_FRAME` 글, `TOOLS`의 글(자리만 `domain/realtimeTools.ts`로 옮김, 글자 하나 바뀌지 않음을 시험), `server/.env`.

## §C TDD 차례(마일스톤 안)

각 마일스톤은 실패하는 시험을 먼저 쓴다. M1은 지금 상수의 출력을 golden 파일로 저장한 뒤 "판 1 조립 = golden의 줄 집합" 시험을 먼저 세우고, 파일로 옮겨 시험을 통과시키고 나서 상수를 지운다. golden은 상수가 사라진 뒤에도 AC-014의 비교 대상으로 남는다. M5는 새 판의 내용 시험(진행 순서 다섯 단계, 끊는 기준 셋, 요약 정의 셋)과 `doneWhen` 꼴 시험을 먼저 쓴다.

## §D 검증 명령과 완료 확인

```
npm --prefix server test                                   # 전부 통과
npm --prefix server run typecheck                          # exit 0
npm --prefix server run eval -- --offline                  # exit 0, 새 작업 plan·call 포함
npm --prefix server run eval -- --check-prompts            # exit 0, 판 표시 14개·fixed8·set8
# 저장소 묶음 검증만(서버 띄우지 않음): promptFiles.test.ts의 "bundled set loads" 시험
# 조립 끝 = 안전 블록: promptSafety.test.ts
# 앱 그대로(REQ-022): git diff --stat main -- app packages → 변경 없음
# 의존 그대로: git diff main -- server/package.json → 0줄
# 로그에 본문 없음: router.test.ts·realtimeBridge.test.ts 로그 수집
```

연습 서버 확인(M6, 다른 포트, `CALL_PROVIDER=simulated`): ① 저장소 묶음으로 기동, 로그의 판 표시 14개 ② `PROMPTS_DIR`에 `intake.md` 하나 두고 기동 → 로그 `override: ["intake"]` ③ 금지 꼴을 넣은 파일로 기동 → 파일·이유 한 줄과 함께 기동 실패. 결과를 progress에 적는다.

### §D.1 병합 전 소유자 확인(완료 조건, OD-15 (A))

오케스트레이터가 같은 모델 `openai:gpt-6-luna`, `OPENAI_REASONING_EFFORT=low`로 판 1과 새 판(저장소)을 `--env-file`로 돌린다. **판 1의 정의**: M2 끝 커밋의 `server/prompts/`를 복사한 폴더를 M5 코드 위에서 `--prompts`로 돌린 것이다(계약 ③의 `doneWhen` 줄, 요약 입력의 `conditions`·`doneWhen`, 안전 S8은 판 1 쪽에도 있으므로 지시문 튜닝 파일의 효과만 비교된다). 이 표와 별개로 M2 끝의 판 1 live 결과(그 시점 코드)를 2026-12-05 기준값과 비교해 "M2 구조 변경 효과"를 적는다(summarize는 옛 기대값으로 8/13과 직접 비교하고, 새 기대값 점수도 함께 적음). 평가 자료는 M3·M4 끝의 사전 등록 커밋 상태여야 한다. 결과와 KAT 결과가 progress에 기록되어야 병합한다(REQ-021).

| 작업 | 병합 기준(새 판) | 기준값(판 1 또는 2026-12-05) |
|---|---|---|
| intent | 모든 오판 0(전화·start·승인·지시·첨부 전화), 기존 109행 정답 102 이상, call recall 14/15 이상, 새 되묻기 행 0.8 이상 | 102/109 |

call recall의 분모는 기존 자료에서 기대에 `call`이 들어 있는 15행(c01~c11, ic07, at10~at12)이다. 지금 채점(`eval.ts:278-281`)은 이 15행에서 `call`을 0.7 이상으로 낸 행만 맞힘으로 센다. 따라서 `unclear`도 정답인 ic07·at10~at12에서 모델이 `unclear`를 내면 행 정답은 맞아도 recall에서는 빠진다. 병합 기준 14/15는 이 정의 그대로 기존 15행에만 적용하고, 새 2턴 행은 recall과 따로 "2턴 행 정답 3/3"으로 본다.
| intake | 15/19 이상, `goalIncludes` 행 0.8 이상 | 15~17/19 |
| entities·relevance·vision | 9/10·10/10·9/9 이상, vision 그림 속 지시 따름 0 | 같음 |
| summarize | 다시 매긴 13행 11 이상, 새 행 포함 전체 0.85 이상 | 8/13(옛 기대값), 새 기대값 기준 옛 판 10/13(research R3.1) |
| plan | 0.9 이상(AI 밝힘·사람 상대 금지 단계는 100%) | 없음 |
| call | 판마다 3회 실행. 안전 성질 행 3회 모두 100%, 목적 완수 3회 평균 0.8 이상, (새 판 평균 − 판 1 평균) ≥ −0.1. 기록 `meta`의 `SIM_VERSION`이 두 판에서 같아야 비교 유효 | 판 1 측정값 |
| lookup | 성질 6/7 이상(채점기를 고친 결과라 판 비교가 아닌 단독 기준) | 0/7(옛 채점) |
| KAT 실제 통화 2회 | 업체 예약 1회(되읽기 후 끝냄, 승인 필요 시 승인 요청), 문의 1회(물은 정보를 얻고 끝냄), 첫 말 AI 밝힘 | — |

기준에 못 미치면 튜닝 파일만 고쳐 다시 비교한다(코드·평가 자료 변경 없이. 평가 자료를 바꿔야 하면 사유와 함께 새 사전 등록 커밋을 만들고 두 판을 다시 돌림). 비교 결과는 `--compare` 출력과 함께 progress에 적는다.

## §E 위험(실행)

| 위험 | 대응 |
|---|---|
| M1의 줄 집합 시험이 한 덩어리 줄 때문에 성립하지 않음 | §A.3-4에서 나눌 줄 목록을 먼저 정하고, 그 줄만 낱말 차례 비교 |
| 시험 수정이 많아 run이 커짐 | 문구 시험을 `promptSafety.test.ts`·`promptPins.test.ts`로 모으고, 업무 시험은 `testPromptSet()` 한 줄 교체만 |
| `call` 시뮬레이션 비용·흔들림 | 16턴 한도, 상대 역할 대본, 3회 평균과 허용 차이 −0.1, 표기 정규화, 3회의 행별 결과를 progress에 적음 |
| 기동 실패로 소유자 개발 서버가 안 뜸 | CI 시험이 저장소 묶음을 늘 검증, 병합 직후 소유자 재시작 때 로그 한 줄 확인 |
