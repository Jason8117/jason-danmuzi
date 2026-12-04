# SPEC-INTENT-001 실행 계획

판 0.1.2(2026-12-03, 계획 감사 2회차 조건 반영). 근거는 `spec.md`, 설계는 `design.md`, 조사는 `research.md`.

## §A 마일스톤

서버를 먼저 만들고(M1·M2), 그 결과 꼴에 맞춰 `kolbi_core`(M3)와 앱(M4·M5)을 붙인 뒤, 낱말 규칙을 지우고 회귀를 본다(M6). 각 마일스톤은 앞 마일스톤이 끝난 뒤 시작한다.

| M | 내용 | REQ | 끝 조건 |
|---|---|---|---|
| M1 | 서버 목적 판단: `/v1/intake` 선택 입력(`history`·`pending`·`tasks`)과 가리기, `IntakeSchema`·`INTAKE_SYSTEM_PROMPT`에 `intent`·`intentConfidence`·`clarify`·갈래별 필드, 규칙 해석기의 최소 전화 판단(REQ-022), `features` `intent`, 평가 작업 `intent`와 기대값 40행 이상 | 001·002·005(서버 쪽)·022·023·025 | 서버 시험 통과, `npm --prefix server run eval -- --offline --task intent` 통과 |
| M2 | 서버 알아보기: 모델 작업 `lookup`과 `AI_ROUTE_LOOKUP`, 검색 모델(OpenAI Responses `web_search`, Anthropic `web_search_20250305`; Gemini는 OD-10), 정리 단계, `POST /v1/lookup`, 출처 검사·번호 검사·안내 분류, 하루 한도, 로그 규칙, `features` `lookup`, 평가 작업 `lookup`(기록된 응답) | 012~014·016(서버 쪽)·017~021·023·025 | 서버 시험 통과, `--offline --task lookup` 통과, 로그에 글·URL이 없음을 시험으로 봄 |
| M3 | `kolbi_core`: `IntakeResult`의 새 필드와 관대한 읽기, `LookupResult` 모델과 `CallsRepository.lookup`, `ApiClient`의 요청별 제한 시간(`lookup` 50초)과 끊기, 대화 기록 새 종류 `lookupAnswer`(CHAT-004 규칙), 남길 정확한 명령 함수(`exactChatCommandFor`), 해석 요청의 `history`·`pending`·`tasks` 만들기(순수 함수) | 001·006·009·012(제한 시간)·024(모델·저장) | `kolbi_core` 시험 통과 |
| M4 | 앱 갈래: 대화 화면의 보내기 흐름을 `intent`로 나눔(전화·되묻기 칩·알림 양식·카드 동작·업무 이동·잡담·키 없는 서버 안내), 옛 서버·네트워크 오류 대체 경로 | 003~011·022 | 앱 위젯 시험(가짜 저장소) 통과 |
| M5 | 앱 알아보기: "알아보는 중" 줄, 답 블록(답·후보·출처·안내·표지·후속 칩), 칩 동작([전화로 물어보기]·[지도]·[예약 전화]), 실패·한도·기능 없음 문장, 저장과 다시 읽기 | 012·015·016·018·019·024 | 앱 위젯 시험 통과, 접근성 이름·48px 시험 |
| M6 | 지우기와 회귀(소유자 `--live` 확인은 §D.1): `chatCommandFor`의 낱말 집합·갈래 지우기, 새 서버 경로에서 `reminderDraftFor` 호출 지우기, `chat_rules_frozen_test.dart`를 "남긴 정확한 명령 집합" 시험으로 바꿈, 바뀌는 시험 정리(§B.7), 12 §1.2 표와 11 문서 갱신, 연습 서버 + 웹 검토 | 010·011·025, 전체 | §D 완료 확인 전부 |

### §A.1 서버 확인 방법(에픽 D-11)

- 소유자 개발 서버 8787은 실제 통화 서버다. run 중 사람이 보는 확인은 따로 띄운 연습 서버(다른 포트, 키 없음 또는 가짜 제공자)에서만 한다.
- 자동 시험은 가짜 `TextModel`·가짜 검색 모델과 `server/eval/recorded/`의 기록된 응답만 쓴다(D-6). 네트워크를 쓰는 `--live`는 소유자만 돌린다.
- 서버 변경이 main에 들어가면 소유자 `tsx watch`가 재시작된다. 병합은 통화가 없는 때로 소유자와 맞춘다(I-10).

### §A.2 결정 기본값

열린 결정 10개(spec §5)는 소유자 결정 대기다. 소유자가 다르게 정하기 전까지 계획은 모든 OD를 권장값 (A)로 둔다. 영향이 큰 것만 적는다.

- **OD-1은 run 시작 전 소유자 결정 필수다**(progress의 blocker). (A)면 `chat_approval.dart`는 고치지 않는다. (B)로 정해지면 이 SPEC을 INTENT-001(목적·알아보기)과 INTENT-002(명령·승인 낱말표)로 나누고, M6의 지우기 일부가 INTENT-002로 간다.
- OD-2 (A): `/v1/intake` 더하기 + `POST /v1/lookup`.
- OD-4 (A): 검색 호출과 정리 호출 두 단계.
- OD-10 (A): Gemini 검색 모델은 만들지 않는다. 경로에 있으면 경고하고 뺀다.

### §A.3 run 첫 확인(코드를 쓰기 전, 결과를 progress에 적음)

1. 기준선: `npm --prefix server test`, `npm --prefix server run eval -- --offline`, `cd packages/kolbi_core && dart test`, `cd app && flutter test`의 통과 수를 적는다.
2. OpenAI Responses API와 Anthropic `web_search` 응답 예시를 공식 문서에서 다시 읽고(research R2 URL), 기록된 응답 파일의 꼴이 문서와 같은지 본다. 문서가 바뀌었으면 progress에 적고 design §6을 맞춘다.
3. `OPENAI_MODEL` 기본값(`gpt-4.1-mini`)이 Responses `web_search`를 받는지 공식 모델 문서로 확인한다(research R7-1). 이 미확인은 OD-6을 소유자에게 물을 때 함께 알리므로, 소유자가 다른 모델을 정했으면 그 모델로 확인한다. 받지 않으면 blocker로 올린다.
5. `package:http`(`^1.6.0`)에서 진행 중 요청을 끊는 방법(요청별 `Client`를 닫기, 또는 판이 지원하면 끊을 수 있는 요청)을 확인해 [그만 찾기] 구현을 정한다. 끊을 수 없으면 [그만 찾기]는 앱에서 결과만 버리고 서버는 끝까지 검색한다(한도는 시작한 수로 세므로 계산은 같음). 서버 쪽 끊김 감지는 `reply.raw`의 `close` + `!writableFinished`로 하고(design §3.2-2b), Fastify에서 그 이벤트가 정상 종료와 구분되는지 시험으로 확인한다.
6. OD-1 결정이 progress에 적혀 있는지 본다. 없으면 시작하지 않고 blocker로 올린다.
4. `chatCommandFor`·`reminderDraftFor`의 호출 곳을 grep으로 다시 세고(research R1.4) §B.7 목록을 확정한다.

## §B 파일 목록

경로는 이 작업 트리 기준이다. "예상"은 M 안에서 확정해 progress에 적는다.

### §B.1 서버 — 새 파일 (소스 5, 시험 3, 평가 자료 3)

- `server/src/brain/models/search.ts` — `SearchModel` 계약(글 + 인용 목록 + 검색 횟수), 실패 종류
- `server/src/brain/models/openaiSearch.ts` — Responses API `web_search`
- `server/src/brain/models/anthropicSearch.ts` — Messages API `web_search_20250305`, `max_uses`
- `server/src/services/lookupService.ts` — 한도, 검색 → 정리, 출처·번호 검사, 안내 분류, 로그
- `server/src/domain/lookup.ts` — 응답 꼴(zod), 출처 URL 검사, 후보 번호 검사(순수)
- 시험: `server/src/brain/models/search.test.ts`, `server/src/services/lookupService.test.ts`, `server/src/http/lookup.test.ts`
- 평가: `server/eval/fixtures/intent.jsonl`(40행 이상, §D.1), `server/eval/fixtures/lookup.jsonl`, `server/eval/recorded/synthetic/lookup.jsonl`(제공자 응답 기록, 페이지 속 지시 행 포함)

### §B.2 서버 — 고치는 파일 (예상 12)

- `server/src/brain/prompts.ts` — `INTAKE_SYSTEM_PROMPT`에 목적 판단, `LOOKUP_SYSTEM_PROMPT`·`LOOKUP_ORGANIZE_PROMPT` 더함
- `server/src/brain/aiBrain.ts` — `IntakeSchema` 필드 더함, 맥락 입력을 사용자 글에 붙임
- `server/src/brain/heuristicBrain.ts` — REQ-022 최소 규칙
- `server/src/brain/models/types.ts` — `MODEL_TASKS`에 `lookup`
- `server/src/brain/models/routes.ts`·`router.ts` — 작업 `lookup`의 경로와 검색 모델 만들기(OD-10 (A)의 `gemini:` 제외)
- `server/src/config.ts` — `AI_ROUTE_LOOKUP`, `LOOKUP_DAILY_LIMIT`
- `server/src/container.ts` — `LookupService` 연결
- `server/src/domain/intake.ts` — 맥락 입력 가리기·자르기
- `server/src/http/schemas.ts`·`app.ts` — `/v1/intake` 선택 필드, `POST /v1/lookup`, `features`
- `server/src/brain/models/eval.ts`·`evalCli.ts` — 작업 `intent`·`lookup`

### §B.3 kolbi_core — 새 파일 (소스 2, 시험 3)

- `packages/kolbi_core/lib/src/models/lookup_models.dart` — `LookupResult`·`LookupCandidate`·`LookupSource`·`LookupNextAction`
- `packages/kolbi_core/lib/src/chat/chat_context.dart` — 해석 요청의 `history`·`pending`·`tasks` 만들기(순수)
- 시험: `lookup_models_test.dart`, `chat_context_test.dart`, `exact_chat_commands_test.dart`

### §B.4 kolbi_core — 고치는 파일 (예상 6)

- `lib/src/models/intake_models.dart` — `IntakeResult`에 `intent` 등
- `lib/src/data/calls_repository.dart` — `intake`에 맥락 인자, `lookup`
- `lib/src/network/api_client.dart` — `:41`의 고정 20초 `_timeout`을 요청별 값으로(기본 20초, `lookup` 50초), 끊을 수 있는 `lookup` 요청
- `lib/src/chat/chat_commands.dart` — 정확한 명령만 남김(M6에서 지움)
- `lib/src/chat/chat_entries.dart` — `LookupAnswer` 종류
- `lib/src/routines/reminder_intent.dart` — 대체 경로 전용임을 주석과 이름으로 표시(동작 그대로)
- `lib/kolbi_core.dart` — 내보내기

### §B.5 앱 — 새 파일 (소스 3, 시험 3)

- `app/lib/features/calls/presentation/chat/lookup_answer_block.dart` — 답 블록
- `app/lib/features/calls/presentation/chat/clarify_chips.dart` — 되묻기 줄과 고르기 칩
- `app/lib/features/assistant/intent_router.dart` — `intent` 갈래 나누기(화면 밖 순수 결정 + 화면 동작 호출)
- 시험: `app/test/lookup_answer_block_test.dart`, `app/test/intent_routing_test.dart`, `app/test/clarify_chips_test.dart`

### §B.6 앱 — 고치는 파일 (예상 8)

- `app/lib/features/assistant/assistant_screen.dart` — 보내기 흐름(`:707` 명령, `:743` 알림, `:760` 해석)을 갈래 함수로
- `app/lib/features/calls/presentation/chat/confirm_card.dart` — 알아보기 칩에서 열 때 목표·상대 채우기(자동 진행 없음)
- 대화 목록 그리기 파일(셸 카드 등록부를 거쳐 `LookupAnswer`를 그림, 예상 `app/lib/shell/` 한 파일)
- 저장 읽기(`conversation_store` 사용처), 접근성 이름 문자열, 빈 대화 예문(알아보기 예문 하나 더함)

### §B.7 바뀌는 기존 시험(예상, §A.3-4에서 확정)

- `packages/kolbi_core/test/chat_commands_test.dart` — 지운 낱말 갈래의 행은 평가 세트(`intent.jsonl`)로 옮기고 정확한 명령 행만 남김
- `packages/kolbi_core/test/chat_rules_frozen_test.dart` — "남긴 정확한 명령 집합이 이것뿐"
- `packages/kolbi_core/test/reminder_intent_test.dart` — 그대로(대체 경로), 예시 문장은 평가 세트로도 복사
- 앱의 대화 보내기 시험(명령·알림·해석 갈래를 기대하는 것) — 새 서버면 `intent`로 가는 것으로 기대를 바꿈
- `server/src/http/app.test.ts:469` — `features` 목록에 `intent`(늘)·`lookup`(경로 있을 때)
- `packages/kolbi_core/test/chat_approval_rules_test.dart` — 바뀌지 않음(OD-1 (A))
- `app/test/architecture_test.dart:581-591` — `RegExp(` 금지 파일 목록에 `intent_router.dart`·`lookup_answer_block.dart`·`clarify_chips.dart`·`chat_context.dart`를 더함(AI 우선 원칙을 기계로 지킴)

## §C TDD 차례(마일스톤 안)

각 마일스톤은 RED(실패하는 시험) → GREEN(가장 단순한 구현) → REFACTOR 순서다. 서버는 계약 시험(가짜 제공자 응답 → 파서 → 결과 꼴)부터, 앱은 갈래 결정 순수 함수 시험부터 쓴다. RED 출력 원문은 progress §E.2에 남긴다.

## §D 검증 명령과 완료 확인

```bash
cd /Users/jason/Documents/Jason-Danmuzi/wt-intent-001
npm --prefix server run typecheck && npm --prefix server test
npm --prefix server run eval -- --offline
(cd packages/kolbi_core && dart analyze && dart test)
(cd app && flutter analyze && flutter test)
# 로그에 글·검색어·URL이 없음(AC-017): lookupService.test.ts의 로그 수집 시험
# 남긴 정확한 명령(AC-010): chat_rules_frozen_test.dart
# 돈 관문 그대로(AC-011): git diff --stat main -- packages/kolbi_core/lib/src/chat/chat_approval.dart → 변경 없음
```

완료 확인(번호 없음): 연습 서버(키 없음)와 가짜 제공자 연습 서버에서 소유자 두 문장(§1.1)을 보내 확인 카드가 뜨지 않음을 웹에서 본다. 소유자 웹 검토 한 번.

### §D.1 병합 전 소유자 실제 모델 확인(완료 조건)

소유자 지적은 "AI가 판단하지 않는다"였으므로, 가짜 모델 시험만으로는 이 SPEC을 끝내지 않는다.

- **누가**: 소유자. 이 명령은 소유자 키(`server/.env`)가 있어야 돈다. 오케스트레이터와 run 에이전트는 키·`.env`를 읽거나 다루지 않으며 `--live`를 돌리지 않는다. run은 명령과 기대 출력 꼴만 progress에 적어 넘긴다.
- **명령**: `npm --prefix server run eval -- --live --task intent`(기본 경로 모델, OD-6 결정 모델). 알아보기 품질은 `--live --task lookup`(선택).
- **평가 세트**: `server/eval/fixtures/intent.jsonl` 40행 이상. 소유자 두 문장, 대표 문장 20개 이상(전화 부탁·알아보기·질문·알림·업무 바꾸기·잡담·애매함), 갈래마다 3행 이상, `call` 기대 10행 이상(재현율 판정이 한 행에 크게 흔들리지 않게), 전화 부정 표현 3행 이상, 카운트다운 중 문장("잠깐만", "응 걸어", "아니 그 집 말고", `pending.card: countdown`) 3행 이상.
- **통과 기준**:
  1. 소유자 두 문장이 `call`·0.7 이상으로 나오지 않는다.
  2. 전화 오판(기대가 `call`이 아닌데 `call`·0.7 이상) 0건.
  3. 전체 갈래 정답률 0.85 이상.
  4. 기대가 `call`인 행(10행 이상)의 `call` 재현율 0.9 이상.
  5. `start` 오판(기대가 `card_action: start`가 아닌데 `start`) 0건.
- **결과 쓰기**: 소유자가 채점 출력(숫자만, 문장 원문 없이)을 progress §E.2에 남기거나 run에 전해 남긴다. 기준값 0.7·0.6(OD-7)은 이 결과의 확신도 분포로 다시 정해 progress에 적는다. 기준을 못 넘으면 지시문·예시를 고쳐 다시 돌린다(병합하지 않음). 소유자가 원하면 실제 응답을 `server/eval/recorded/<provider>-<model>/intent.jsonl`로 남겨 이후 `--offline`이 실제 응답도 채점하게 한다.

포맷은 고친 파일만 한다(`dart format <파일>`, 프로젝트 전체 포맷 금지).

## §E 위험(실행)

| 위험 | 대응 |
|---|---|
| 해석 지시문이 길어져 전화 부탁의 지연이 늚 | 맥락은 6턴·300자로 자름, 평가로 지연을 봄 |
| 제공자 API 꼴이 문서와 다름 | 기록된 응답 계약 시험, `schema_mismatch`로 다음 제공자, §A.3-2 |
| 소유자 `--live` 확인이 늦어 병합이 밀림 | run 끝에 명령·기대 꼴을 먼저 넘기고, 다른 확인과 나란히 기다림 |
| `assistant_screen.dart`가 커서 갈래 바꾸기가 회귀를 낳음 | 갈래 결정을 `intent_router.dart` 순수 함수로 빼고 표 시험 |
| 낱말 규칙 지우기가 오프라인 취소를 깸 | 정확한 명령은 서버 답보다 먼저(REQ-006), 오프라인 시험 |
