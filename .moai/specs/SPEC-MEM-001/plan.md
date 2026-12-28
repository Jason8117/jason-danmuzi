# SPEC-MEM-001 실행 계획

기준: 브랜치 `feat/SPEC-MEM-001`, main `6c0f1b1`. 소유자가 2026-12-27 spec §5의 OD-1~OD-10을 모두 (A)로 정했다(§A.2). 판 0.1.2는 계획 감사 1회차 결함 D1~D14를, 판 0.1.3은 2회차 결함 N1~N11을, 판 0.1.4는 3회차 결함 M-1·M-2·m-1·m-2·m-3을 반영했다. 판 0.1.5(sync, 2026-12-27)는 구현 결과(지시문 최종 판, 민감 정보 날짜·금액 허용, 같은 요청 키 409, 평가 빚)를 본문에 맞췄다.

## §A Context

### §A.0 산출물과 다음 문서

- 이번 plan 단계: `research.md`, `spec.md`, `plan.md`, `acceptance.md`, `progress.md`(뼈대).
- Tier L 산출물 `design.md`는 OD 확정 뒤 작성했고(v0.1.1), 계획 감사 1회차 뒤 웹 검색어 관문(§3.8)·출처 규칙·토큰화 규칙·바이트 기준점을 더했고(v0.1.2), 2회차 뒤 웹 관문 대상(장소 검색어·carry·찾기 요청문), 바로 저장 낮추기 조건, 요청문 자리표시 맞춤, 기준점 확인 절차를 확정했다(v0.1.3). 3회차 뒤 관문 예외를 이번 사용자 문장으로 좁히고 `answer` 의도를 더했다(v0.1.4). 자료 모양, 새 칸과 기능 이름, 지시문 추가 줄, 민감 정보 검사 규칙, 사용자 흐름, run 사전 확인 항목을 고정한다. 계획 감사는 `design.md`까지 넣고 받는다.

### §A.1 결정 순서(되돌리기 어려운 것부터)

1. **자료 모양**: 기억 한 개의 칸(REQ-008), 저장 위치(OD-1), 실행에 붙는 맥락의 보관(OD-6). 한번 저장되면 옮기기 어렵다.
2. **새 칸과 기능 이름**: intake 답의 새 키(요청문, 이어지는 일 한 줄, 기억 후보), `POST /v1/runs`의 새 칸(사용자 문장, 맥락, 기억), `/v1/features`의 새 이름 두 개(대화 맥락, 기억). 앱과 서버가 서로 기대므로 한 번 정하면 바꾸기 어렵다. 이름은 `design.md` §3에 고정했다(`conversation_context`, `memory`).
3. **사용자 흐름**: 되읽기 줄·제안 줄(OD-3), 기억 화면(OD-5), 카드의 "기억" 출처 줄(OD-8).
4. **기계적인 일**: 지시문 판 올리기, 고정 시험 값, 문서 갱신.

### §A.2 확정한 결정(2026-12-27 소유자, 모두 (A))

| OD | 결정 | 반영하는 곳 |
|---|---|---|
| OD-1 | 결정: (A), 2026-12-27 소유자. 기억은 휴대폰에만, 계정별로 둔다. 서버에 기억 표 없음 | M3 기기 저장소, design §2.4·§5.4 |
| OD-2 | 결정: (A), 2026-12-27 소유자. 최근 10개 + 결과 줄 + 이어지는 일 한 줄(200자) | M1 intake 칸, M2 맥락 창, design §2.1~2.3 |
| OD-3 | 결정: (A), 2026-12-27 소유자. 직접 부탁은 바로 저장하고 되읽기 줄을 보이며, 알아챈 사실은 제안 줄을 한 번 눌러야 저장 | M3·M4 흐름, design §5.2 |
| OD-4 | 결정: (A), 2026-12-27 소유자. 범주 넷, 번호형 기억 제외 | M3 검사기, M4 화면, design §2.4·§2.5 |
| OD-5 | 결정: (A), 2026-12-27 소유자. 켜기·끄기와 모두 지우기만, 일시정지 없음 | M4 화면, design §5.3 |
| OD-6 | 결정: (A), 2026-12-27 소유자. 할 일에 붙인 맥락은 실행 기록에 가려 두고, 실행 삭제·탈퇴 때 함께 지움 | M1 실행 저장, design §3.4 |
| OD-7 | 결정: (A), 2026-12-27 소유자. 메일 줄 규칙(번호·주소·링크 지우고 대상·가격·사이트 이름만) | M2 줄 만들기, design §2.2 |
| OD-8 | 결정: (A), 2026-12-27 소유자. 시작 전 카드에 "기억"으로 보인 것만 통화 상대에게 | M1 통화 경로, M4 카드, design §3.6 |
| OD-9 | 결정: (A), 2026-12-27 소유자. 순서 문서는 run 첫 PR(PR①)에서 고침 | §G |
| OD-10 | 결정: (A), 2026-12-27 소유자. 자주 가는 곳·말투와 선호 기억만 확인 없이 나가는 검색어(찾기 검색어, 할 일 웹 검색 단계, 확인 전 장소 검색어)와 그 재료(찾기 요청문, 이어지는 일 한 줄)에 쓰고, 나에 대해·사람 호칭은 코드 관문으로 막으며, 기억을 쓴 결과에 "기억" 줄 | M1 서버 관문(`memoryWebGate`·`memoryStepGate`), M4 결과 카드 줄, design §3.8 |

### §A.3 PR 나누기

| PR | 마일스톤 | 내용 |
|---|---|---|
| PR⓪ | M0 | 평가 자료·채점·문턱 사전 등록. 평가 전용 채점 코드(`server/src/brain/models/eval*.ts`·`agentEval*.ts`)를 포함하고 제품 동작은 바꾸지 않음. 커밋 해시를 progress에 적음 |
| PR① | M1 + 문서(OD-9) | 서버: 기능 이름, intake 새 키, 실행의 새 칸, 계획·결과 지시문 변형, 안전 줄, 민감 정보 검사기(서버 쪽), 고정 시험. 12 §1 표와 에픽 개요의 순서 갱신 |
| PR② | M2 | kolbi_core·앱: 결과 줄, 요청문으로 할 일 만들기, 이어지는 일 한 줄 저장·삭제. 재현 사례가 여기서 고쳐진다 |
| PR③ | M3 + M4 | 기억 저장소(계정별), 민감 정보 검사기(앱 쪽), 되읽기·제안 줄, 기억 화면, 카드의 "기억" 줄, 통화 알려 줄 정보 |
| (병합 전) | M5 | live 평가 판정, 연습 서버 화면 확인, 소유자 KAT 회귀 통화 |

PR①은 기능 이름을 알릴 뿐 앱이 아직 새 칸을 보내지 않으므로 단독으로 병합해도 동작이 바뀌지 않는다. PR②는 PR① 뒤, PR③은 PR② 뒤에 병합한다.

## §B Known Issues(구현 때 주의)

1. **할 일 결과·찾기 결과가 `history`에 없다**(research §1, §8-1). `_historyOf`(`packages/kolbi_core/lib/src/chat/chat_context.dart:201-213`)에 `ChatRun`·`LookupAnswer` 줄을 더한다. `attachmentFlowFor`(`:220-238`)가 같은 창을 쓰므로 창 크기를 바꾸면 첨부 흐름 시험이 영향을 받는다. 첨부 흐름 창은 6개로 두고 맥락 창만 늘리는 방법을 `design.md`에서 정한다.
2. **바이트 고정**: `promptBytePins.test.ts`는 지금 통화 4종과 플래그 없는 intake·lookup만 고정한다. intake의 나머지 세 조합, agent-plan·agent-result, 사용자 메시지는 고정돼 있지 않으므로 M1 첫 커밋에서 `6c0f1b1` 값으로 먼저 고정한다(design §4.5). 새 줄은 플래그 변형에만 넣는다. `PROMPT_FLAGS`(`server/src/brain/promptFiles.ts:69`)에 새 플래그를 더하고, 플래그 없는 해시는 그대로 둔다.
3. **번호·링크·도메인 출처**: 실행의 전화번호와 요청 출처(링크·맨 도메인)는 사용자가 입력한 문장에서만 꺼낸다(`requestNumbers`, `runService.ts:342`; `prepareRequest`, `urlMask.ts:94-99`). `prepareRequest`는 호출마다 `[전화번호1]`부터 다시 번호를 매기고 링크·도메인을 출처로 등록하므로 요청문에는 부르지 않는다. 요청문은 `alignRequestText`로 사용자 문장의 자리표시에 맞춘다(design §3.4).
4. **같은 요청 키**: 본문 지문이 맥락까지 포함한다(`app.ts:625`). 지문은 기능 관문을 거친 본문으로 낸다(design §3.1). 앱은 재시도 때 같은 본문을 보내야 한다. 맥락이 다르면 지금처럼 409 `idempotency_key_reused`다(`runService.ts` `createOnce`, sync에서 422를 실제 값으로 고침).
5. **길이**: `CreateRunBody.text`는 500자. 요청문·사용자 문장 각각 500자 상한을 둔다.
6. **기기 저장 가림**: `maskForStorage`는 13자리 이상만 가린다. 민감 정보 검사기는 그보다 넓다(카드 형식, 주민번호 형식, 인증 코드 문맥, 비밀번호 문맥). 같은 판정을 앱(Dart)과 서버(TS)에 두 번 구현하므로 같은 시험 자료(JSON)를 양쪽 시험이 읽게 한다.
7. **주입 표면**: 결과 줄은 결과 요약 글을 옮기지 않고 칸(찾은 대상, 가격, 사이트 이름 수)에서 코드가 만든다. 결과 요약 글 자체는 모델 출력이라 지시가 섞일 수 있다.
8. **계정별 기기 자료**: 기억 키는 대화 기록 키 규칙(`chatHistory.<계정 ID>`, `device_conversation_store.dart:9-17`)과 같은 꼴로 두고, `account_withdrawn` 처리와 "다른 계정 로그인" 처리에 함께 묶는다.
9. **예약·반복 통화**: 서버 예약 작업은 앱이 없을 때 걸린다. 기억은 만들 때만 목표에 반영되고, 걸 때 다시 읽지 않는다(spec §2.1).
10. **평가 분포**: intent 181행의 기준선은 지금 `history` 모양으로 잰 값이다. 새 변형(새 플래그)에서 기존 행을 다시 잰다(acceptance §평가 사전 등록 (마)).
11. **웹으로 나가는 기억**: 찾기 검색어와 할 일 `web.search`는 R0이라 확인 없이 바로 실행된다(`registry.ts:93-100`, `planGate.ts:130`). 장소 검색도 확인 전에 나간다: 앱 장소 카드는 처음 그려질 때 스스로 찾고(`place_candidates_card.dart:59-73`), 할 일 전화 단계는 확인 카드 전에 `places.search`를 부른다(`runService.ts:835-845`). 기억 범주 관문은 확인 카드가 아니라 코드로 두고, 대상 값은 design §3.8 표로 한정한다(OD-10). 찾기 검색어의 대체는 지금처럼 사용자 문장이고 요청문이 아니다(`assistant_screen.dart:1484`).
12. **바로 저장 낮추기**: 조건은 "사용자 문장에 기억 부탁 표현 없음"과 "후보 말이 결과·메일·첨부 줄과 겹침" 둘뿐이다(design §3.3-4). 맥락에 결과 줄이 있다는 사실만으로 낮추지 않는다(OD-3 (A)).

## §C Pre-flight(run 첫 확인, 코드 쓰기 전, 결과를 progress에 적음)

```bash
git rev-parse --short HEAD
npm --prefix server test -- --run 2>&1 | tail -5
npm --prefix server run eval -- --offline 2>&1 | tail -5
npm --prefix server run eval -- --check-prompts 2>&1 | tail -5
(cd packages/kolbi_core && dart test 2>&1 | tail -3)
(cd app && flutter test 2>&1 | tail -3)
```

추가로 읽어 확인할 것: `call-agent.md`·`call-person.md`의 `# Information you may share` 칸이 어디서 채워지는지(`server/src/brain/prompts.ts`), 실행의 통화 단계(`call.start`)가 목표를 만드는 곳, `ChatRun.resultSummary`와 `RunResult`의 칸, 기억 화면이 놓일 라우트(`RouteNames`), `answer` 의도의 `LookupRoute`(`LookupKind.answer`, `intent_router.dart:247-253`)가 실제로 외부 검색을 부르는지와 그 검색어 칸(design §8 사전 확인 5).

## §D Constraints

- `server/.env` 읽기·출력 금지, API 키 출력 금지. 8787 서버 건드리기, `npm run dev`·`npm start` 금지. live 평가는 소유자 허락 범위(`--env-file=.env`, 평가 프로세스만)에서만.
- 소유자의 `server/data` 읽기·복사 금지. 시험은 임시 DB만.
- 새 의존성 금지. 기기 저장은 이미 쓰는 `shared_preferences`.
- 프로젝트 전체 `dart format` 금지. 고친 파일만 포맷.
- `.moai/config/gate.yaml` 수정 금지.
- 지시문을 고치면 판을 올리고 고정 시험 줄을 바꾼다(`prompts/*.md` 머리말 규칙).
- 기억 글·대화 맥락 원문을 로그·`prompt records`·오류 보고에 쓰지 않는다(REQ-017). 시험으로 고정한다.

## §E Self-Verification(완료 보고에 넣을 것)

| 항목 | 명령 또는 확인 |
|---|---|
| 서버 시험 | `npm --prefix server test -- --run` 전부 통과, `tsc` 0 |
| 지시문 | `npm --prefix server run eval -- --check-prompts` 통과, 플래그 없는 해시가 기준과 같음 |
| 평가 offline | `npm --prefix server run eval -- --offline` 통과(채점기 회귀) |
| 앱·패키지 | `kolbi_core`·`kolbi_ui`·`app` 시험 통과, 고친 파일 `dart format`·`dart analyze` 0 |
| 바이트 같음 | 새 칸 없는 요청의 intake·agent-plan·agent-result·통화 지시문 해시 비교 시험 |
| 기록 누출 | 기억·맥락 글이 로그·기록에 없는지 확인하는 시험 |
| live | acceptance §평가 사전 등록의 문턱, 회차와 지시문 판을 progress §E.2에 적음 |

## §F Milestones(우선순위 순, 시간 추정 없음)

| M | 우선순위 | 내용 | 끝나는 조건 |
|---|---|---|---|
| M0 | High | 평가 사전 등록: 새 자료(acceptance (가)~(다)), 채점 판 3과 평가 전용 채점 코드, 문턱을 한 커밋으로. live 측정 전에 병합 | 커밋 해시가 progress에 있음. 새 채점기의 offline 단위 시험(합성 답으로 새 칸 채점) 통과. 판 3으로 기존 기준선 기록을 다시 채점한 값이 판 2와 같음 |
| M1 | High | **첫 커밋(동작 변경 전)**: intake 네 조합·agent-plan·agent-result 시스템 지시문과 대표 사용자 메시지 해시를 `6c0f1b1` 값으로 `promptBytePins.test.ts`에 고정(design §4.5). 이 커밋은 (가) `git diff 6c0f1b1 -- server/prompts server/src/brain/prompts.ts server/src/brain/promptFiles.ts server/src/brain/promptSafety.ts`가 비어 있음을 progress §E.2에 적고, (나) 고정 값을 `6c0f1b1` 임시 체크아웃에서 다시 재 같음을 적어야 끝난다. 그다음 서버: 기능 이름 2개와 끄기 설정, intake 플래그 표지(`context.conversation`, `context.memory`), intake 새 키(요청문·이어지는 일 한 줄·기억 후보), `POST /v1/runs` 새 칸(사용자 문장·맥락·기억)의 검사와 가림, 계획·다시 계획·결과 지시문 변형과 고정 안전 줄, 통화 목표 채우기, 기억 후보 출처 검사·바로 저장 낮추기와 민감 정보 검사기(서버), 기억 웹 관문(찾기 검색어·찾기 요청문·장소 검색어·carry·할 일 웹 검색·전화 단계 장소 검색)과 미신고 보정(OD-10), 사용자 문장 기준 번호·링크·도메인 출처와 `alignRequestText`, 기록 누출 방지 | 첫 커밋의 (가)·(나) 기록이 progress에 있음. AC-002·003·004·005·006·012(b·d·e·f·g·h)·013(서버)·015(a·c·d)·016·017·019·020 시험 통과 |
| M2 | High | kolbi_core·앱 맥락: 결과 줄, 맥락 창(OD-2), 이어지는 일 한 줄 저장·삭제, 요청문으로 할 일 만들기(`startRun` 경로), 오래된 서버에서 지금처럼 | AC-001·007, 재현 사례 앱 시험, AC-019(앱) |
| M3 | High | 기억 저장소: 포트(`kolbi_core`)와 기기 어댑터(계정별), 상한, 민감 정보 검사기(앱), 되읽기·제안 줄, 계정 전환·로그아웃·탈퇴 처리 | AC-008~013·018 |
| M4 | Medium | 기억 화면(내 정보 > 기억, 범주별 검색 사용 안내), 계획 카드·확인 카드·찾기 답·할 일 결과의 기억마다 "기억" 줄, `placeSearchHold` 처리(자동 장소 검색 없이 확인 카드, 안내 한 줄 "기억한 내용은 장소 검색에 쓰지 않아서 장소를 찾지 않았어요"), 문구·접근성 | AC-010·014·015(b·e·f) |
| M5 | Medium | live 평가 판정(acceptance 문턱), 연습 서버 화면 확인(재현 사례 포함, 기억을 넣은 찾기·통화·할 일 몇 건 포함), 소유자 KAT 회귀 통화 1회: 기능을 끈(`CONTEXT_MEMORY=off`) 실제 통화 서버에서 지금과 같은 동작 | AC-021·022, 화면 확인 기록, 연습 서버 로그의 기억 관문 막은 수(값 종류별)·보정 수와 그중 과잉 차단으로 본 수가 progress에 있음(design §3.8-7). 과잉 차단이 있으면 소유자에게 올림 |

### §F.1 주요 파일(예상, run에서 확정)

- 서버: `server/src/domain/intent.ts`(문맥 읽기, 새 키), `server/src/http/schemas.ts`·`app.ts`(실행 본문, 기능 이름), `server/src/agent/runService.ts`·`planner.ts`·`modelPlanner.ts`(맥락 전달), `server/src/brain/promptSafety.ts`·`promptFiles.ts`·`aiBrain.ts`(플래그·안전 줄), `server/prompts/intake.md`·`agent-plan.md`·`agent-result.md`(판 올림), 새 `server/src/domain/sensitiveMemory.ts`(이름 예), `server/eval/fixtures/*`, `server/src/brain/models/eval*.ts`(채점 판).
- kolbi_core: `lib/src/chat/chat_context.dart`, 새 `lib/src/memory/`(포트·검사기·모델).
- 앱: `app/lib/features/assistant/assistant_screen.dart`·`intent_router.dart`·`runs/chat_runs.dart`, `app/lib/core/chat/device_conversation_store.dart`(키 규칙 공유), 새 `app/lib/features/me/memory_screen.dart`(이름 예), `me_screen.dart`.

## §G 문서 갱신(OD-9 (A): run의 PR①에서)

- `docs/product/12_IMPLEMENTATION_PLAN.md` §1 표: "출시 1"(AUTH-001)과 "출시 2"(PUSH-001) 사이에 MEM-001 행을 넣고, 뒤 행 번호를 하나씩 민다(출시 2 MEM-001, 출시 3 PUSH-001, 출시 4 MSG-001, 출시 5 SAFE-001, 출시 6 REL-001). 실행 순서 문단(`:85`)을 AUTH-001 → MEM-001 → PUSH-001 → …로 고치고 2026-12-27 소유자 결정 줄을 개정 기록에 더한다. §2.8a "1차 출시까지 남은 SPEC"(`:248`) 줄도 같은 순서로.
- `.moai/specs/EPIC-KOLBI-APP/overview.md`: 상태 줄의 "다음은 PUSH-001"을 MEM-001로, §2 표에 MEM-001 행, 실행 순서 문단(`:92`) 갱신, 개정 기록 줄.
- sync에서 고칠 것(이번에는 아님): `docs/planning/03_SERVICE_FEATURE_PLAN.md` F-MEM-01~04의 단계(Phase 2 → 1차 출시)와 OD-4·OD-5 결과, `04_DESIGN_PLAN.md` §7.16, `11_ARCHITECTURE.md`에 맥락·기억 흐름 절.

## §G.1 Anti-Patterns

- 기억할지·무엇을 이어 갈지를 키워드 규칙으로 정하기(AI 우선 위반). 코드는 민감 정보·출처·등급 관문만.
- 결과 요약 글을 그대로 `history`에 넣기(주입 표면).
- 요청문에서 전화번호나 주소를 꺼내 쓰기.
- 기억 저장을 위해 심부름 확인 단계를 하나 더 만들기.
- 플래그 없는 지시문을 고치기(바이트 고정 깨짐).
- 평가 결과를 본 뒤 자료·문턱을 바꾸기.

## §H Cross-References와 넘기는 것

- SPEC-AUTH-001: `userOf`, 계정별 기기 자료, `account_withdrawn`, 탈퇴 5단계(실행 기록에 붙은 `said`·`context`·`memoryUsed`가 `runs` 행과 함께 지워짐).
- SPEC-AGENT-001: REQ-021(할 일로 보내는 문장), 계획 관문, R3 확인.
- SPEC-INTG-002: 메일 줄 규칙(REQ-020), `stripContactLike`.
- SPEC-WEB-001: 요청 링크 자리표시 `[주소n]`(`urlMask.ts:11`)과 맨 도메인 출처, 결과 모델이 보는 도구 글.
- SPEC-CHAT-004: 대화 기록 삭제·보관 기간·내보내기(기억 내보내기는 이번 범위 밖, design §2.4).
- REL-001로 넘김: 개인정보처리방침에 기억(무엇을, 어디에, 얼마나 두는지), 대화 맥락이 할 일과 함께 서버에 남는 범위(OD-6, 휴대폰에서 대화를 지워도 실행 기록을 지울 때까지 남음), 자주 가는 곳·말투와 선호 기억이 검색 서비스로 나갈 수 있음(OD-10) 적기.
- PUSH-001로 넘김: 없음(기억은 알림과 독립).
- 출시 전 SPEC 후보로 넘김(M5 소유자 결정, 2026-12-27): 한 번만 울리는 알림·모닝콜. 지금 알림은 매일·매주·매월뿐이라 평가 `mem_skip`의 `ms01`·`ms03`(과 `ctx_new` `cn04`)이 되묻기로 답한다. 이 SPEC은 그 미달을 알려진 빚으로 두고 마무리한다(progress "M5 마무리" D-1~D-3).
