# SPEC-PROMPT-001 진행 기록

판 0.1.3(approved, OD-1~OD-16 모두 (A)). 작업 트리 `wt-prompt-001`, 브랜치 `feat/SPEC-PROMPT-001`, 시작 HEAD `907e6b3`. 이 문서는 run 에이전트(manager-develop)가 마일스톤마다 적는다. 검증 출력 원문은 `.moai/state/verify/SPEC-PROMPT-001/<m0|m1|m2>/`에 있다(로컬, git 밖).

## §A.3 run 첫 확인

1. **지시문 위치 재확인**: `grep -rlE "You are|Return JSON|You (read|plan|summarize|mark|judge|look up|turn|classify)" server/src | grep -v .test.ts` → `src/brain/models/eval.ts`, `src/brain/prompts.ts` 두 파일뿐. research R1 목록(prompts.ts·guidance.ts·realtimeBridge.ts·eval.ts·aiBrain.ts 칸 머리)과 맞다. 새로 찾은 지시문 없음.
2. **dist 경로**: `npm run build`(exit 0) 뒤 `node -e 'import("./dist/brain/promptFiles.js")…'` 출력 `…/wt-prompt-001/server/prompts/`, `14 4bdccc30`(판 표시 14개, set8). `new URL("../../prompts/", import.meta.url)`가 dist에서도 `server/prompts/`를 가리킨다. 확인 뒤 `dist/`는 지웠다.
3. **tsx watch**: 연습 서버에서 `.md` 저장이 재시작을 부르는지는 확인하지 않았다(지시된 연습 서버 명령이 `npx tsx src/index.ts`라 watch 모드가 아님). 설계대로 `--include`는 쓰지 않았다. M6 연습 서버 확인으로 넘긴다.
4. **golden과 허용 차이**: 상수를 지우기 전에 옛 `prompts.ts`로 `server/src/brain/__fixtures__/v1-golden/`을 만들었다(아래 M1). "같은 줄 집합" 비교는 섞인 줄을 나눠도 "같은 낱말 차례" 비교 없이 성립했다. 나눈 줄은 ALLOWED_DIFF 목록에 그대로 적었다(INTAKE의 `intent: one of` 한 줄, lookup-search 첫 줄, lookup-organize 둘째 줄, plan·summary 마지막 줄, PERSON_SECTION 금지 줄).
5. **기준값(m0)**: `npm --prefix server test` → `Test Files 54 passed (54)`, `Tests 978 passed (978)`. `npm --prefix server run eval -- --offline` → exit 0, intake 17/19(callAt=2), entities 10/10, relevance 10/10, approval 13/13, summarize 13/13, intent 109/109, lookup 7/7, vision 9/9.

## M1 뜻 그대로 옮기기

### 한 일

- golden: `server/src/brain/__fixtures__/v1-golden/` — `tasks.json`(대표 업무 넷: 업체·사람·바쁜 시간·계획 없음(영어), 시각 2026-12-01T05:05Z), 통화 지시문 4개(`call-*.txt`), JSON 지시문 8개, 첫 말 4개, `tools.json`(옮기기 전 `TOOLS`를 원문 그대로 평가한 값). 생성 스크립트는 작업 트리 밖(scratchpad)에서 옛 `prompts.ts`를 import해 돌렸다.
- `server/prompts/*.md` 14개 판 1(머리 `id`·`version: 1`·`description`, 한국어 주석 허용).
- `server/src/brain/promptSafety.ts`: 통화 안전 블록 `CALL_SAFETY`(S1~S8), `PERSON_SAFETY_LINE`(P1), JSON 지시문 8개의 `CONTRACTS`·`SAFETY`, `fixedText()`.
- `server/src/brain/promptFiles.ts`: 목록(manifest)·머리 해석·주석 지우기·한 번 치환 `fill`·값 정규화·판 표시·`fixed8`·`setHash8`·동결 `PromptSet`·`loadPromptSet`·`bundledPromptSet`/`testPromptSet`. M1 검증은 최소(파일 없음·`id` 불일치·`version`).
- `server/src/brain/prompts.ts`: 상수 삭제, `openingLine(set, input)`, `composeSystemPrompt(set, id)`, `buildAgentInstructions(set, task, now)` — ① 튜닝 본문(call-agent, 사람이면 call-person) → ② 데이터 칸(`# Today`·`# Who you are calling`·`# Goal`·`# Conditions`·`# Approval points`·`# User is unavailable`·`# Information you may share`·`# Plan`) → ④ 상수 안전 블록.
- `TOOLS`와 `APPROVAL_TOOL_KINDS`를 `server/src/domain/realtimeTools.ts`로 글 그대로 옮김. `realtimeBridge.ts`는 import, `realtimeEvents.ts`는 import 후 re-export.
- `PromptSet` 주입: `AiBrain`(options.prompts), `HeuristicBrain`(생성자), `LookupService`·`VisionService`(options.prompts), `CallService`(options.prompts, 모듈 상수 `INTAKE_RULES` 대신 같은 묶음의 `this.rules`), `container.ts`(`loadPromptSet()`로 만들어 모두에 넘기고 `Container.prompts`로 내보냄).

### ALLOWED_DIFF 확정 목록

`server/src/brain/__fixtures__/v1-golden/ALLOWED_DIFF.md`가 원본이다. 비교 규칙: 줄 앞뒤 공백·빈 줄 무시, 규칙 번호 접두(`1.`~`8.`, `S1.`~`S8.`, `P1.`) 걷음. 시험은 목록 밖 차이를 실패로, 쓰이지 않는 목록 줄도 실패로 본다.

| golden | 빠진 줄(-) | 더한 줄(+) |
|---|---|---|
| `call-*` | `# Hard rules`, `Approval points for this call:`, 옛 rule 5 첫 줄("Apart from rule 4, …"), 옛 rule 7 첫 줄("… within rules 2 and 3.") | 안전 블록 머리, `# Approval points`, S2 고정 문장("This covers every item under # Approval points …"), rule 5 첫 줄의 S4 참조판, S5 첫 줄("… within S2 and S3."), S7, S8 두 줄 |
| `call-person` | PERSON_SECTION의 섞인 두 줄("Do not book … End the call politely" / "once the message is delivered or they ask you to stop.") | P1 줄, "End the call politely once the message is delivered." |
| `plan` | "fallback (string). Write all strings in the requested language. Do not invent personal data." | 앞 두 문장 줄, "Do not invent personal data.", 안전 블록 머리 |
| `intake` | "intent: one of" | "Decide intent as one of these values:", 값 목록 계약 줄, 안전 블록 머리 |
| `summary` | "Write in the requested language. Only use facts from the transcript." | 두 문장을 나눈 두 줄, 안전 블록 머리 |
| `entities`·`vision` | — | 안전 블록 머리 |
| `relevance` | — | 안전 블록 머리, "When you are not sure, answer false."(design §3.2 "확실하지 않으면 뺌") |
| `lookup-search` | "Search at most 3 times. Answer briefly …" | 말투 줄, "Search at most 3 times.", 안전 블록 머리 |
| `lookup-organize` | "and "sources" (…). Return JSON with exactly these keys:" | 두 줄로 나눔, 안전 블록 머리 |
| `opening-*` 넷 | — | — (글자 그대로 같음) |

### 바뀐 시험(무엇을 지켰나)

| 시험 | 바뀜 | 지킨 것 |
|---|---|---|
| `prompts.test.ts` | SHA-256 고정 3곳 삭제 → "업체·미지정이 같은 지시문", "바쁜 시간 없음이면 같은 지시문"; `\n7. `·"rules 2 and 3" → `\nS5. `·"S2 and S3"; "hard rules 1-7" → 사람 상대 끝 = `CALL_PERSON_SAFETY`; 지시 규칙 "마지막 hard rule" → "안전 블록 안 한 번" | 끊는 기준·잡음·되읽기·user_comment 문구 검사(조립 결과에 그대로), 사람 상대 칸, 바쁜 시간 칸, 캘린더 낱말 없음, nextActions 문구 |
| `aiBrain.test.ts` | `not.toContain("# Conditions")` → `"\n# Conditions\n"`(S7·S8 문장 안에 `# Conditions`가 나와서) | 조건 칸이 있을 때만 붙음 |
| `srvIntake.test.ts`·`inCallIntent.test.ts`·`openaiBrain.test.ts` | `INTAKE_SYSTEM_PROMPT` → `composeSystemPrompt(testPromptSet(), "intake")` | 같은 문구 검사(callAt 규칙, contactQueries, Call context 규칙, placeQuery) |
| `callService.test.ts`·`fastPlan.test.ts`·`busyTimes.test.ts` | `testPromptSet()`을 넘김 | 세션 지시문 = 조립 결과, 규칙 첫 말, 바쁜 시간 칸 없음 |

새 시험: `promptFiles.test.ts`(묶음 로드, golden 줄 집합 16개 + 목록 사용, 주석·빈칸·적대적 값, 조립 차례, `TOOLS` 깊은 비교, 구조 시험 REQ-009), `promptSafety.test.ts`(안전 블록 상수, `# Approval points`, S1~S8, S6 한 번, P1).

### 검증(m1)

- `npm --prefix server test` → exit 0, `Test Files 56 passed (56)`, `Tests 1014 passed (1014)`(기존 978 + 새 36).
- `npx --prefix server tsc --noEmit -p server` → exit 0, 출력 없음.
- `npm --prefix server run eval -- --offline` → exit 0, 기준값과 같은 점수(intake 17/19 … vision 9/9). offline은 지시문을 보지 않으므로 회귀 근거가 아니다(plan M1 끝 조건).

### 계획과 다른 점

- 첫 말 넷(`opening-*`)은 한 줄 값이라 안전 블록을 붙이지 않는다. 이 줄은 통화 지시문 `# Plan` 안에 들어가고, 그 통화 지시문의 끝이 안전 블록이다. "조립 끝 = 안전 블록"은 통화 2종 + JSON 8종에 건다.
- intake의 "approve only for a clear yes …"와 lookupQuery의 "never a person's name …"은 키 정의 줄 안에 있어 안전 블록이 아니라 고정 계약에 두었다(둘 다 코드 고정이라 튜닝으로 바뀌지 않음).
- `PromptSet`은 생성자·옵션의 선택 인자이고 생략하면 저장소 묶음(`bundledPromptSet()`)을 쓴다. 운영 경로(container)는 늘 명시적으로 넘긴다. 시험·평가 코드 변경을 줄이려는 선택이다.
- `buildAgentInstructions`·`openingLine`은 첫 인자로 `PromptSet`을 받는다(design §1·§7과 같음).

### 커밋

- M1: (커밋 후 아래에 적음)
