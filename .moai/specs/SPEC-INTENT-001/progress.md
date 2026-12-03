# SPEC-INTENT-001 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_audit: review-1 FAIL 0.80 → 0.1.1 전부 반영; review-2 조건부 PASS 0.87 (C1·C2, N-A~N-E) → 0.1.2 반영
spec_version: "0.1.3"   # run 시작: 소유자 결정 기록
plan_complete_at: 2026-12-03
base_sha: 98ea493   # origin/feat/SPEC-CHAT-003 끝(CHAT-003 PR #15 병합 대기)
branch: feat/SPEC-INTENT-001
worktree: wt-intent-001
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 25   # Tier L 상한과 같음
ac_count: 25    # AC 번호 = REQ 번호. 연습 서버·웹 검토는 plan §D 완료 확인(번호 없음)
milestones: 6   # M1 서버 목적 판단, M2 서버 알아보기, M3 kolbi_core, M4 앱 갈래, M5 답 블록, M6 낱말 규칙 지우기·회귀·문서
planned_files:  # 예상, run에서 확정
  server_new: 8 + 평가 자료 3
  server_changed: 12
  core_new: 5
  core_changed: 6
  app_new: 6
  app_changed: 8
scope_split: 한 SPEC 권장(OD-1 (A)). OD-1이 (B)면 INTENT-001 / INTENT-002로 나눔
server_change: additive (/v1/intake 선택 필드·응답 필드, POST /v1/lookup, 모델 작업 lookup, features intent·lookup)
new_dependency: none
open_decisions: 10   # OD-1~OD-10, 모두 권장 (A), 소유자 결정 대기
run_blockers: []   # OD-1 (A) 결정(2026-12-03)으로 풀림. OD-6 기본 모델은 run 첫 확인에서 정함
merge_gate: 소유자 --live --task intent 통과(plan §D.1). 오케스트레이터·run 에이전트는 키를 다루지 않음
dev_server_coordination: required (D-11) — run은 따로 띄운 연습 서버만, 병합 때 소유자 tsx watch 재시작
```

## 작성 기록

- 2026-12-03: 앞선 작성자가 `spec.md`만 쓰고 멈춤. 이어받아 spec을 보완(OD-10 Gemini 검색 추천, 위험 I-11, OD-4·OD-6 문서 근거와 비용 계산 고침, REQ-014 OpenAI Responses 새 호출 명시, REQ-018 제공자 표시 요구, REQ-010 줄 번호)하고 나머지 다섯 문서를 썼다. 제공자 웹 검색 문서는 research R2에 출처 URL과 함께 적었다.
- 로드맵: EPIC-KOLBI-APP overview 표·실행 순서와 12 §1 표·§1.2 표·§2.13a·§2.14·개정 이력을 고쳤다.

## 계획 감사 1회차 반영(0.1.1, 2026-12-03)

보고서 `.moai/reports/plan-audit/SPEC-INTENT-001-audit-1.md`(FAIL 0.80, 기본 체크아웃 쪽).

| 지적 | 반영 |
|---|---|
| M1 AI `start`가 통화를 엶 | REQ-006·011: AI `start`는 카운트다운을 5초부터 (다시) 열기까지만, 통화 시작은 사람 단추·정확한 명령·카운트다운 만료뿐. AC-006c(그 순간 `create` 0, 멈춘 카운트다운은 처음부터), AC-011 표 시험(모든 intent×cardAction×카드에서 `create`·승인 0) |
| M2 앱 20초 < 예산 40초 | REQ-012: `/v1/lookup`만 50초, "찾는 중이에요"·10초 뒤 "조금 더 걸리고 있어요"·[그만 찾기]. REQ-016·021: 끊기면 서버가 `AbortSignal`로 멈추고 요청 수에 넣지 않음, 검색 수만 기록. plan §B.4 `api_client.dart`, AC-012b·016b·021 |
| M3 검색으로 나가는 맥락 | REQ-001: `history`는 말풍선 글만, 저장 가리기를 지남, 목적 판단 호출에만. REQ-002 `lookupQuery`. REQ-017: 검색 호출은 가린 `query` 한 문장 + 나라·시간대, `person` 이름이 들면 버림. design §2.5 호출별 표. AC-017a~c(요청 본문 전체 확인). research R4 고침 |
| M4 실제 모델 확인 | plan §D.1: 병합 전 소유자 `--live --task intent`, 40행 이상(소유자 두 문장·대표 20개 이상·갈래당 3·부정 3), 통과 기준(소유자 문장 `call` 아님, 전화 오판 0, 정답률 0.85, `call` 재현율 0.9), OD-7 기준값을 결과로 다시 정함, 키는 소유자만. REQ-025·AC-025 |
| S1 | `intentSource: fallback`과 "지금 AI가 답하지 않아요"+[다시 시도](REQ-022, AC-022b) |
| S2 | 규칙 해석기는 가린 글의 `[전화번호]` 자리표시, `call` 확신도 0.7, 자동 진행 없음(REQ-022, design §2.4) |
| S3 | 옛 서버에서 줄어드는 동작 표(design §7.1), REQ-009, AC-009b |
| S4 | 출처 셋까지 접지 않은 링크, 후보 줄에 첫 출처(REQ-018·024, AC-018) |
| S5 | OD-1을 run 전 결정 필수로(spec §5, plan §A.2·A.3-6, 위 `run_blockers`), REQ-010 지울 목록에 `_approval`·`_start` 축소·꼬리 집합, AC-010 맞춤 |
| S6 | `pending.lookupCandidates`·`candidateIndex`(REQ-001·002, AC-015b) |
| S7 | 근처 되묻기는 `lookup`+`clarify`(칩 없음), 다음 문장은 `history`로(REQ-002·004, AC-004b) |
| S8 | OD-6에 검색 결과 토큰 청구와 기본 모델 미확인, 결정 때 함께 알림 |
| S9 | 두 단계와 라우터: `runSearch`, 정리 실패는 검색 다시 안 함, 검색 수는 모두 기록(design §4, AC-014b) |
| N1 | AC를 하위 행 a·b·c·d로 나눔(REQ 수는 25 그대로) |
| N2 | `architecture_test.dart` `RegExp(` 금지 목록에 새 파일 넷(plan §B.7) |
| N3 | spec §1.2 `_intake` 호출 `:760`·정의 `:764` |
| N4 | 저장 출처 URL의 `utm_` 값만 지움(REQ-024, design §5.3) |
| N5 | 평가 세트 40행·갈래당 3행·부정 표현 3행(REQ-025) |
| N6 | "전화 좀 하지 마" 행(AC-022a, 알려진 한계) |

REQ 25·AC 25 그대로(상한 안). 새 OD 없음. OD-6·7·8 문구를 고침.

## 계획 감사 2회차 조건부 PASS 0.87, C1·C2 반영(0.1.2, 2026-12-03)

보고서 `.moai/reports/plan-audit/SPEC-INTENT-001-audit-2.md`(기본 체크아웃 쪽).

| 지적 | 반영 |
|---|---|
| C1 끊기와 비용 | 하루 한도는 시작한 알아보기 수(끊겨도 셈)(REQ-021, AC-021). 끊긴 호출은 제공자 청구가 이미 났을 수 있고 사용량을 받지 못함 → 검색 수 "알 수 없음, 추정 3"(REQ-016, design §3.2-2a·2b·§4, 위험 I-6·I-12). 끊김 감지는 `reply.raw` `close` + `!writableFinished`(Node 문서 근거 research R2.5). AC-016b |
| C2 이름 검사 자리 | `/v1/intake`가 `person` 상대 이름이 든 `lookupQuery`를 `null`로, 앱은 지금 문장을 보냄, `/v1/lookup`은 가림만(REQ-017, design §2.1·§2.5, AC-017b). 지난 말에만 나온 이름은 남은 위험(I-4) |
| N-A | AI가 다시 연 카운트다운은 "응 걸어"와 같은 길 `fromCommand: true`(코디네이터 권장, REQ-006, AC-006c). 감사 보고서의 다른 권장(화면 읽기면 세지 않음)은 따르지 않음: 같은 문장 의도를 명령과 다르게 다루면 행동이 갈리고, 카운트다운은 보이고 취소할 수 있음 |
| N-B | 카운트다운 중 문장 3행 이상, `start` 오판 0건(REQ-025, plan §D.1, AC-025a) |
| N-C | `call` 기대 10행 이상(같은 곳) |
| N-D | REQ-012: 앱은 지금 문장을 그대로, 가림은 서버 |
| N-E | 끊지 못하면 결과만 버림(plan §A.3-5, research R7-8) |

REQ 25·AC 25 그대로. 새 OD 없음.

## 소유자 결정 반영(0.1.3, run 시작, 2026-12-03)

- OD-1~OD-10 모두 (A), N-A는 `fromCommand: true`. spec §5.1 표에 기록하고 spec status를 in-progress로.
- OD-1 (A)에 맞춘 문구 조정: REQ-009(옛 서버에서 지운 명령 목록의 "승인 안내" → "확인 안내"), REQ-010(지울 목록에서 `_approval` 집합을 빼고, 승인 카드가 없을 때의 "승인해" 안내는 기기에 그대로, `chatApprovalCommandFor`와 함께 SRV-002가 맡음), AC-010a(남는 기기 명령 = 취소 9·걸기 2·끊기 3 + 승인 안내 4, grep 0 목록에서 `_approval` 뺌), AC-010b("승인해"는 서버로 가지 않음), design §7.1 표의 "승인해" 행.

## §E.2 Run-phase Evidence

### 실행 기록(2026-12-03, manager-develop, TDD)

| 커밋 | 내용 |
|---|---|
| `0fd65b1` | 소유자 결정 기록(spec 0.1.3, §5.1), OD-1 (A)에 맞춘 REQ-009·REQ-010·AC-010·design §7.1 문구 |
| `d1e054d` | run 첫 확인(research R8: 기본 모델, 요청·응답 꼴, 끊기, 기준선, 호출 곳) |
| `1c44191` | M1 서버 목적 판단(`/v1/intake` 맥락·`intent` 필드, 규칙 해석기 최소 규칙, `features` `intent`, 평가 `intent` 46행) |
| `75539f5` | M2 서버 알아보기(검색 모델 둘, `LookupService`, `POST /v1/lookup`, 끊김 감지, 한도, `AI_ROUTE_LOOKUP`, 연습 가짜 답, 평가 `lookup` 6행) |
| `a39bbe9` | M3 `kolbi_core`(`IntakeResult` 새 필드, `LookupResult`, `lookupAnswer` 저장, `intakeContextFor`, `exactChatCommandFor`, 요청별 제한 시간·끊기) |
| `b996ce3` | M4 앱 갈래(`intent_router.dart`, 되묻기·실패·AI 없음 줄과 칩, 카드 동작, 업무 이동, 알아보기 흐름) |
| `ebd1988` | M5 답 블록(`lookup_answer_block.dart`, 칩 동작, 질문 저장) |
| `bfaba4f` | M6 낱말 규칙 지우기, 바뀐 시험 정리, 12 §1.2·11 §4.10 |
| `dc5349a` | M6 연습 서버 검토용: `lookup`이 있으면 AI 없음 줄에도 [검색으로 알아보기] |

RED 증거(`.moai/state/verify/SPEC-INTENT-001/red/`): `m1-intent.txt`(모듈 없음), `m3-core.txt`(새 API 없음 30종), `m4-router.txt`(라우터 없음), `m5-block.txt`(블록 없음), `m6-frozen.txt`(`const _edit` 남음). 최종 확인 원문: `.moai/state/verify/SPEC-INTENT-001/final/`.

### 측정값

| 항목 | 기준선(HEAD 0fd65b1 전) | 끝(HEAD dc5349a) |
|---|---|---|
| `npm --prefix server test` | 43 files, 823 | 47 files, 869 (두 번 모두 통과) |
| `npm --prefix server run eval -- --offline` | intake 17/19 외 모두 통과 | 같음 + intent 46/46(정답률 1.00, 전화 오판 0, `start` 오판 0, 재현율 11/11, 소유자 o1=unclear@0.45 o2=lookup@0.85), lookup 6/6 |
| `cd packages/kolbi_core && dart test` | +446 | +459 |
| `cd packages/kolbi_ui && flutter test` | +95 | +95 |
| `cd app && flutter test` | +694 | +786 |
| 루트 `flutter analyze` | info 1(`fakes.dart:67:5`) | info 1(같은 경고, import 한 줄이 늘어 `fakes.dart:68:5`) |
| 의존 변경(ad4d219 대비 `pubspec*`·`package*.json`) | — | 없음(0줄) |

`평가 intent`의 수치는 녹음된 합성 답(`recorded/synthetic/intent.jsonl`, run이 기대값에 맞춰 쓴 것)이라 파이프라인 검사일 뿐 실제 모델 판단이 아니다. 실제 판단은 plan §D.1 소유자 `--live`가 본다.

### 계획과 다른 점

1. **기본 알아보기 모델 `gpt-5-nano`**(OD-6 (A) 결정 규칙). 공식 모델 문서로 Responses `web_search` 지원이 확인된 모델 가운데 가장 싸다(research R8.1). 그래서 `AI_ROUTE_LOOKUP`이 비면 `openai:${OPENAI_MODEL}`가 아니라 `openai:gpt-5-nano`다(AC-014a 문구와 다름). `gpt-5` 계열은 문서대로 `reasoning: { effort: "low" }`를 싣는다. 정리 단계도 같은 모델(`chat/completions`)을 쓴다. 두 후보 모두 Deprecated 표시.
2. **`LookupService` 위치**: plan은 `server/src/services/lookupService.ts`였지만 `server/src/brain/models/lookupService.ts`에 두었다. 평가(`brain/models/eval.ts`)가 같은 경로로 채점해야 하는데 `architecture.test.ts`가 `brain/models/`의 `services` import를 막기 때문이다. 연습 가짜 답만 `services/practiceLookup.ts`.
3. **하루 한도는 메모리만**: design §3.2-1의 "메모리 + 저장 파일"과 달리 서버 재시작 때 그날 수가 0으로 돌아간다. 서버 하나·하루 200회 기준에서 재시작은 드물다고 보았다.
4. **시험 파일 묶음**: `kolbi_core`의 `lookup_models_test`·`chat_context_test`·`exact_chat_commands_test`를 `intent_core_test.dart` 하나로, 앱 `clarify_chips_test`를 `intent_routing_test.dart`·`intent_flow_test.dart`로 묶었다. 앱 시험 파일은 `intent_routing_test`·`intent_flow_test`·`intent_card_actions_test`·`lookup_answer_block_test`·`lookup_flow_test`.
5. **화면 파일 위치**: `clarify_chips.dart`·`lookup_answer_block.dart`를 `app/lib/features/calls/presentation/chat/`이 아니라 `app/lib/features/assistant/`에 두고, 대화 목록(`chat_thread.dart`)이 셸 카드 등록부 없이 직접 그린다. 칩 동작이 모두 비서 화면의 콜백이라 기능 간 import 없이 끝난다. 새 파일 넷은 `architecture_test.dart`의 글 규칙 금지 시험에 넣었다(새 시험, 기존 AC-023 시험은 그대로).
6. **RED를 늦게 쓴 곳**: M2 서버 시험(`search.test.ts`·`lookupService.test.ts`·`lookup.test.ts`)과 M4 화면 흐름 시험은 구현을 먼저 쓰고 바로 뒤에 썼다(RED 출력 없음). RED 증거는 M1·M3·M4 라우터·M5 블록·M6 낱말 집합에만 있다.
7. **AC-011 표 시험 크기**: 카드 셋(없음·확인·카운트다운) × `intent` 열 개(카드 동작은 돌아가며 하나) + 카드 셋 × `card_action` 다섯 = 45행. 장소 후보·이름 양식 카드는 위젯 표에 넣지 않고 `commandForCard` 순수 시험(AC-006d)으로 본다.
8. **카드 유지 조건**: `intent` 서버(`/v1/config`를 이미 읽어 `intent`가 있음)일 때만 보낸 뒤에도 카드를 두고 카운트다운을 멈춘다. 설정을 아직 못 읽었으면 지금처럼 새 부탁이 카드를 닫는다(그때 온 `card_action`은 바꿀 카드가 없어 아무것도 하지 않음).
9. **되묻기 줄과 맥락**: 되묻기 줄은 화면 메모리에만 두고(REQ-024), 다음 해석 요청의 `history` 끝에 도우미 줄로 붙인다(AC-004b와 REQ-024를 함께 지킴).
10. **서버 선택지 칩**: `clarify.choices` 칩을 누르면 그 글을 새 문장으로 보낸다(설계에 동작이 적혀 있지 않았음).
11. **AI 없음 줄의 검색 칩**: `/v1/config`에 `lookup`이 있으면 규칙 해석기·AI 실패 줄에도 [검색으로 알아보기]를 더한다. 키 없는 실제 서버에는 `lookup`이 없으므로 연습 서버 가짜 답(`LOOKUP_PRACTICE_FAKE`)에서만 보인다(웹 검토용).
12. **OpenAI 검색 수 제한**: 요청에 `max_tool_calls`를 넣지 않았다(run 중 공식 문서로 확인하지 않음). 지시문으로 3회를 요구하고 응답의 `web_search_call` 수를 세어 넘으면 로그에 `over`를 남긴다(REQ-021 문구 그대로).
13. **이름 양식 관문**: 이름이 없는 사용자는 알아보기 문장도 지금처럼 이름 양식을 먼저 거친다(바꾸지 않음).
14. **명령 낱말 정리 범위**: `ChatAskReason`의 `filler`·`trustNotice`·`outOfRange` 등과 `ChatPrompt`의 후보 필드는 공개 API라 남겼다. 확인·카운트다운 카드의 잘못된 카드 안내 문구는 이제 나오지 않는다.

### 바뀐 기존 시험(지운 시험 없음)

- `packages/kolbi_core/test/chat_commands_test.dart`: 지운 낱말 42행의 기대를 `none`(서버 해석으로 감)으로 바꾸고 행마다 주석. "every ask" 시험에서 지운 답 셋을 빼고 장소 카드의 "걸어" 안내를 넣음.
- `chat_rules_frozen_test.dart`: 남은 집합(취소 9·걸기 2·끊기 3·승인 안내 4)과 지운 표 이름 grep 시험을 더함.
- `schedule_models_test.dart`: 맞장구 "네"가 이제 요청임을 봄.
- `server` `app.test.ts`·`schedule.test.ts`·`srvIntake.test.ts`·`places.test.ts`·`routines.test.ts`: `features`에 `intent`, 응답 키 목록에 `intent` 필드. `heuristicBrain.test.ts`·`openaiBrain.test.ts`: 내용에 `intent`가 더해짐(대체 경로는 `fallback`). `routes.test.ts`: `lookup` 기본 모델.
- `app/test/chat_test.dart`: "저장" 낱말 대신 저장 단추가 꺼져 있음을 봄, 맞장구·"확인했어요"가 요청이 됨, 연습 대본의 "두 번째 거"·"수정"을 단추 누르기로.
- `chat_countdown_test.dart`: "2번"·"두 번째 거"를 단추로, "확인했어요"는 요청이 되고 여전히 안내를 확인하지 않음(말로 한 경우 수 세기는 `isNotEmpty`로 약해짐).
- `schedule_test.dart`: "좋아"에 예약 안내가 나오지 않음.

### 인수 기준 표(25행)

| AC | 결과 | 시험 |
|---|---|---|
| AC-001 | PASS | a·b `server/src/http/intent.test.ts` "intake context (AC-001)" 3건, c `packages/kolbi_core/test/intent_core_test.dart` "intake context (AC-001c)" 2건, 앱 `intent_flow_test.dart` "the intake request carries the context" |
| AC-002 | PASS | `intent.test.ts` "intent fields (AC-002)" 6건, `intent_core_test.dart` "IntakeResult intent fields (AC-002)" 2건 |
| AC-003 | PASS | `intent_flow_test.dart` "branches (AC-003)" 5건, `intent_routing_test.dart` "call at or above 0.7…" |
| AC-004 | PASS | `intent_flow_test.dart` "[전화로 알아보기] opens the same draft…(AC-004a)", "the \"근처\" ask-back…(AC-004b)", `intent_routing_test.dart` unclear·lookup 행 |
| AC-005 | PASS | `intent_flow_test.dart` "reminder opens the form…(AC-005, AC-010b)", `intent.test.ts` reminder 검사 |
| AC-006 | PASS | `intent_card_actions_test.dart` a·b·c·d, `intent_routing_test.dart` "a card action reaches only the card it belongs to (AC-006d)" |
| AC-007 | PASS | `intent_flow_test.dart` "a task sentence with a known task…", "without a taskId…" |
| AC-008 | PASS | `intent_flow_test.dart` "chitchat says the server's reply…", `intent_routing_test.dart` 기본 문장 |
| AC-009 | PASS | `intent_flow_test.dart` "older server and network errors" a·c, `intent_card_actions_test.dart` "older server: \"응 걸어\"…(AC-009b)" |
| AC-010 | PASS | a `chat_rules_frozen_test.dart` "only the exact commands and the approval notice are left", `intent_core_test.dart` "exact commands", b `intent_flow_test.dart` 알림 규칙 호출 0, 12 §1.2 표 |
| AC-011 | PASS | `intent_card_actions_test.dart` "AC-011" 45건, `final/boundary.txt`(`chat_approval.dart` 변경 없음) |
| AC-012 | PASS | a `lookup_flow_test.dart` "a: the working line…", b `intent_core_test.dart` "ApiClient per-request timeout and abort" 4건 + 10초 줄, c `lookupService.test.ts` "c. more searches…", `search.test.ts` `max_uses` 3 |
| AC-013 | PASS | `lookupService.test.ts` "lookup answer checks" 2건, `intent_core_test.dart` "LookupResult (AC-013)" |
| AC-014 | PASS | a `lookupService.test.ts` "a. a failing search…", `lookup.test.ts` "wiring (AC-014a…)" 3건, b `lookupService.test.ts` "b." 2건 |
| AC-015 | PASS | `lookup_flow_test.dart` "chips (AC-015a)" 3건, "\"첫 번째 치과에 전화해 줘\"…(AC-015b)" |
| AC-016 | PASS | a `lookup_flow_test.dart` 그만 찾기·서버 실패·한도·기능 없음 4건, b `lookup.test.ts` 끊김 2건, `lookupService.test.ts` "daily limit and aborts" |
| AC-017 | PASS | a·c `lookupService.test.ts` "what leaves the server", b `intent.test.ts` "person names never go to search" 3건 |
| AC-018 | PASS | `lookupService.test.ts` 출처·표지, `lookup_answer_block_test.dart` 링크 셋·더 보기·표지 |
| AC-019 | PASS | `lookup_answer_block_test.dart` "the notice line…", 평가 `lookup` lk02 |
| AC-020 | PASS | `lookupService.test.ts`(주입 번호·`dial_now` 없음), 평가 lk03, `lookup_flow_test.dart` "a page instruction…" |
| AC-021 | PASS | `lookupService.test.ts` "counts started lookups, aborted ones included…" |
| AC-022 | PASS | a `intent.test.ts` "no AI key and AI failure (AC-022a)" 9건, b `intent_flow_test.dart` 키 없음·대체·다시 시도 3건 |
| AC-023 | PASS | `intent.test.ts` "/v1/config lists intent", `lookup.test.ts` 기능 목록, `intent_flow_test.dart` 검색 칩 숨김 |
| AC-024 | PASS | `lookup_answer_block_test.dart` 칩 48·이름, `intent_core_test.dart` 저장·`utm_`·깨진 행, `lookup_flow_test.dart` "a stored block draws again after a restart" |
| AC-025 | PASS(오프라인) | a `eval.test.ts` "intent eval set (AC-025a)", b "lookup eval set (AC-025b)" 2건, `final/eval.txt`. 병합 전 `--live`는 소유자 몫(미실행) |

### 연습 서버 확인(2026-12-03, 포트 8902, 끝난 뒤 끔)

- 키 없음(`env -i … CALL_PROVIDER=simulated PORT=8902 HOST=127.0.0.1 DATA_FILE=<스크래치>/data.json npx tsx src/index.ts`): `features`에 `intent`가 있고 `lookup`은 없음. "마곡역 치과 확인해줘"·"전화는 아니고 …알려줘" → `unclear`·0·`heuristic`, "치과에 전화해서 예약해 줘" → `call`·0.7. `POST /v1/lookup` → 503 `lookup_unavailable`.
- 같은 서버 + `LOOKUP_PRACTICE_FAKE=true`: `features`에 `lookup`, `/v1/lookup`이 "연습 서버의 가짜 답이에요…" 답·후보 둘·`example.com`/`example.org` 출처·의료 안내·칩 셋을 돌려줌. 서버 로그에 검색어 글자가 없음(grep 0).

### 병합 전 소유자 확인(plan §D.1, 미실행)

`npm --prefix server run eval -- --live --task intent --route openai:gpt-4.1-mini`(지금 intake 기본 모델; 다른 경로면 그 값). 알아보기 품질은 `--live --task lookup --route openai:gpt-5-nano`. 통과 기준은 plan §D.1 다섯 줄. 출력 꼴은 `final/eval.txt`의 `intent:` 줄과 같다.

## §E.3 Run-phase Audit-Ready Signal

```yaml
run_status: audit-ready
run_complete_at: 2026-12-03
head_sha: dc5349a
ac_pass: 25/25   # AC-025는 오프라인만, --live는 소유자
deviations: 14   # §E.2 "계획과 다른 점"
deleted_tests: 0
new_dependency: none
merge_gate: 소유자 --live --task intent(plan §D.1), 병합은 통화 없는 때(D-11)
```

## 오케스트레이터 웹 검토 반영(2026-12-03, `52cb073`)

연습 서버(가짜 알아보기)에서 오케스트레이터가 웹으로 본 결과: 소유자 두 문장 모두 확인 카드 없이 AI 없음 줄과 칩이 뜨고, [검색으로 알아보기]가 가짜 답 블록을 그리며, 번호 없는 후보의 [전화로 물어보기]는 장소 찾기로 간다(자동 통화 없음). 고친 것:

1. **기록이 사라져 보이던 화면 버그**: 원인은 저장이 아니라 그리기였다. `ChatIntentLine`(되묻기·AI 없음·처리 줄)의 `Column`이 기본값 `MainAxisSize.max`라, 카드 자리(대화 높이의 85%까지)를 다 차지해 위의 기록 칸이 거의 남지 않았다. `mainAxisSize: MainAxisSize.min`으로 줄과 칩 높이만 쓰게 했다. 시험 `app/test/intent_review_test.dart` "every earlier entry stays in the list under the no-AI line": 390×844에서 기록 넷(사용자 말·도우미 말·답 블록·"취소했어요")을 위로 굴려 화면에 보이는지(hit-testable) 본다. 같은 굴림의 대조 시험(줄 없음)도 둠. RED `red/review-1.txt`(고치기 전 "이전에 보낸 말"이 화면에 0개).
2. **문구 모순**: `/v1/config`에 `lookup`이 있으면 AI 없음 줄을 "이 서버에는 AI가 연결되지 않아 부탁의 뜻을 판단하지 못했어요. 전화로 맡기거나 검색으로 알아볼 수 있어요."로(`noAiWithLookupText`), 없으면 예전 문구 그대로. AI 실패(`fallback`) 줄은 바꾸지 않았다(검색 칩이 함께 보일 수 있으나 이번 지적 범위 밖).
3. **되묻기·AI 없음·처리 줄은 화면 메모리에만**: 새로 고침하면 사라지는 것이 REQ-024 의도("고르기 칩·되묻기 줄·처리 줄은 화면 메모리에만 둔다")이므로 그대로 둔다. 사용자 말풍선과 답 블록은 저장되어 다시 보인다.

확인(`.moai/state/verify/SPEC-INTENT-001/review-fix/`): 앱 `flutter test` +789 통과, `kolbi_core` `dart test` +459 통과, 루트 `flutter analyze` info 1(기준선과 같은 `fakes.dart:68:5`), 서버 `npm --prefix server test` 47 files 869 통과.
- 2026-12-04: AI 실패(`fallback`) 줄도 `lookup`이 있으면 "지금 AI가 답하지 않아 부탁의 뜻을 판단하지 못했어요. 다시 시도하거나, 전화로 맡기거나 검색으로 알아볼 수 있어요."(`aiDownWithLookupText`), 없으면 예전 문구. RED `red/review-2.txt`, 확인 `review-fix-2/`(앱 +790 통과, 루트 analyze 기준선 info 1).

## 오케스트레이터 확인과 소유자 웹 검토(2026-12-03~04)

AI 키 없는 연습 서버(`CALL_PROVIDER=simulated`) + `LOOKUP_PRACTICE_FAKE=true`, 웹 앱, Chrome. 서버와 웹 앱은 오케스트레이터가 띄우고 다뤘다. 화면 내용은 오케스트레이터가 확인해 전했다.

| 본 것 | 결과 |
|---|---|
| 소유자 두 문장 "마곡역 치과 확인해줘", "전화는 아니고 마곡역 치과에서 라미네이트 전문 치과가 있는지 알려줘" | 둘 다 확인 카드 없이 AI 없음 줄과 [전화로 맡기기]·[검색으로 알아보기] |
| [검색으로 알아보기] | 가짜 답 블록: 후보 둘(연습 A치과·연습 B치과), `example.com`·`example.org` 출처, 의료 안내 줄, 칩 셋 |
| [연습 A치과 전화로 물어보기] | 번호가 없어 장소 찾기로 감(자동 통화 없음) |
| 검토에서 찾아 고친 것 | AI 없음 줄이 이전 기록을 가리던 그리기 버그(`ChatIntentLine` `MainAxisSize.min`, `52cb073`), AI 없음 줄 문구가 칩과 어긋남(`noAiWithLookupText`, `52cb073`), AI 실패 줄 문구가 칩과 어긋남(`aiDownWithLookupText`, `700ad30`) |
| "근처 약국 어디 있어?" | 고친 뒤 이전 기록이 그대로 보임을 다시 확인 |
| 소유자 답 | "이어서 진행"(더 고칠 것 없음) |

## §E.4 Sync-phase Audit-Ready Signal

```yaml
sync_complete_at: 2026-12-04
sync_commit_sha: d5a6330
sync_status: completed
sync_audit: "audit-1 PASS 0.867 → completed"
merge_gate: owner --live intent pending   # plan §D.1, 소유자만 키를 다룸
spec_version: 0.1.5   # 0.1.4(sync) → 0.1.5(sync 감사 1차 후속, completed)
run_start_sha: ad4d219   # 코드 기준선(main, CHAT-003 PR #15 병합). 계획 문서는 98ea493 위에서 썼고 ad4d219로 옮김
run_commit_sha: 2b59266   # 웹 검토 고침 기록 뒤. 이 sync 커밋 직전 HEAD
milestone_commits: [0fd65b1 (소유자 결정), d1e054d (첫 확인), 1c44191 (M1), 75539f5 (M2), a39bbe9 (M3), b996ce3 (M4), ebd1988 (M5), bfaba4f (M6), dc5349a (M6 검색 칩), 131e224 (run 증거), 52cb073 (웹 검토 고침 1), 8503882 (고침 기록), 700ad30 (웹 검토 고침 2), 2b59266 (고침 기록)]
route: B   # 작업 폴더 /Users/jason/Documents/Jason-Danmuzi/wt-intent-001의 feat/SPEC-INTENT-001, push·PR은 아직(병합은 소유자)
pushed_state: not-pushed
measured_by: "run 단계 기록에서 옮김. manager-docs는 시험을 다시 돌리지 않았고 .moai/state/verify/SPEC-INTENT-001/final/(head.txt = dc5349a)·review-fix/(52cb073 작업 트리)·review-fix-2/(700ad30 작업 트리)의 출력 끝줄, git diff, grep만 직접 읽음. 700ad30은 app/lib·app/test만 바꿔 서버·kolbi_core·kolbi_ui 값은 review-fix/·final/ 그대로. sync는 문서만 바꿈"
server_tests_at_sync: "npx vitest -> Tests 869 passed (869) (review-fix/server-test.txt; final/server-test-1·2.txt도 869 두 번, 기준 823)"
server_typecheck_at_sync: "tsc --noEmit -> 오류 0(final/tsc.txt 0바이트, exit 값은 파일에 적히지 않음)"
server_eval_offline_at_sync: "npm run eval -- --offline -> exit 0(run 기록). final/eval.txt: intent 46/46(accuracy 1.00, call false positives 0, start false positives 0, call recall 11/11, owner o1=unclear@0.45 o2=lookup@0.85), lookup 6/6, intake 17/19(SRV-001부터 recorded/synthetic에 일부러 넣은 callAt 오탐 1·놓침 1), contactQueries first 4/4. 녹음된 합성 답이라 실제 모델 판단이 아님"
app_tests_at_sync: "flutter test -> 00:40 +790: All tests passed! (review-fix-2/app-test.txt; review-fix/ +789, final/ +786, 기준 +694)"
app_analyze_at_sync: "루트 flutter analyze -> 1 issue found(기준선 info app/test/support/fakes.dart use_null_aware_elements, import 한 줄이 늘어 67:5 -> 68:5, 새 문제 0; review-fix-2/root-analyze.txt)"
kolbi_core_tests_at_sync: "dart test -> +459: All tests passed! (review-fix/core-test.txt, final/ 같음, 기준 +446). dart analyze -> No issues found! (final/core-analyze.txt)"
kolbi_ui_tests_at_sync: "flutter test -> +95: All tests passed! (final/ui-test.txt, 기준 +95). kolbi_ui 변경 없음"
acceptance_distinct_ac_ids: 25   # AC-001~AC-025, REQ/AC 25/25
ac_result: "25 / 25 PASS (§E.2 인수 기준 표). AC-025는 오프라인(합성 녹음)만, 소유자 --live가 병합 조건. acceptance.md 끝 sync 주석"
coverage: "재지 않음. 서버·Dart 모두 coverage 패키지 없음(앞선 SPEC과 같음). 새 소스마다 전용 시험 파일이 있음(§E.2 AC 표)"
frontmatter_status_transitions:
  spec.md: in-progress -> implemented   # version 0.1.3 -> 0.1.4, updated 2026-12-04, HISTORY 0.1.4 행
spec_body_annotation:   # sync 커밋은 본문 요구사항·인수 기준을 바꾸지 않음
  spec.md: "HISTORY 0.1.4 행만(AC 결과, 커밋, 측정, 계획과 다른 점 요약, 웹 검토 반영, 웹 검토)"
  acceptance.md: "끝에 sync 주석(AC 결과, AC-025 오프라인만과 병합 조건, AC-014a 기본 모델, AC-021 재시작, AC-012c max_tool_calls, AC-022a 한계, 웹 검토로 본 AC)"
changelog_entry_position: not-applicable   # 저장소에 CHANGELOG.md 없음. 사용자에게 보이는 변화는 README에 적음
mx_scan: skipped   # 문서만 바꾼 sync. run이 단 @MX 표지(shapeLookupAnswer ANCHOR, LookupService WARN, routeFor 등)는 그대로
divergence:
  changed_files: "git diff --name-status ad4d219..2b59266 (.moai 제외) -> 72개(추가 25, 지움 0, 고침 47), 6023 더함·328 뺌. 영역별: server/src 32, server/eval 4, packages/kolbi_core 15, packages/kolbi_ui 0, app/lib 8, app/test 11, docs 2(11·12, run M6에서 고침). .moai 포함 79개, 7086 더함·330 뺌"
  protected_paths: "git diff ad4d219..2b59266 -- app/pubspec.yaml pubspec.lock server/package.json server/package-lock.json packages/*/pubspec.yaml -> 0 바이트(새 의존 없음, final/deps-diff.txt 0바이트와 같음)"
  approval_gate: "git diff ad4d219 -- packages/kolbi_core/lib/src/chat/chat_approval.dart -> 0(final/boundary.txt). 승인 문장은 SRV-002(OD-1 (A))"
  plan_deviations: 14   # 전문은 §E.2 "계획과 다른 점" 1~14. 웹 검토 고침 셋은 위 "오케스트레이터 웹 검토 반영"
  notable_deviations:
    - "기본 알아보기 모델 gpt-5-nano(AI_ROUTE_LOOKUP이 비면 openai:${OPENAI_MODEL}가 아님, AC-014a 문구와 다름)"
    - "하루 한도는 메모리 집계(재시작하면 0, design §3.2-1의 저장 파일 없음)"
    - "OpenAI 요청에 max_tool_calls 미사용(지시문 3회 + web_search_call 수를 세어 over 로그)"
  test_notes:
    - "M2 서버 시험과 M4 화면 흐름 시험은 구현 바로 뒤에 씀(RED 출력 없음). RED 증거는 M1·M3·M4 라우터·M5·M6·웹 검토 고침 둘(red/)"
    - "바뀐 기존 시험은 §E.2 목록, 지운 시험 0"
owner_decisions:
  - "OD-1~OD-10 모두 (A), N-A fromCommand: true(2026-12-03, spec §5.1)"
  - "plan-audit: 1회차 FAIL 0.80 -> 0.1.1, 2회차 조건부 PASS 0.87 -> 0.1.2"
  - "웹 검토(2026-12-03~04): 고친 셋 반영 뒤 소유자 \"이어서 진행\""
  - "서버 다루기: run·sync는 server/.env를 읽지 않음. sync는 서버를 띄우거나 멈추지 않음. 검토용 연습 서버(8797)와 웹 앱(8790)은 오케스트레이터가 다룸. 소유자 개발 서버 8787은 건드리지 않음"
known_limits:
  - "실제 모델의 목적 판단·알아보기 품질은 확인 전(오프라인 평가는 합성 녹음). 병합 전 소유자 --live"
  - "gpt-5-nano·gpt-4.1-mini 모두 공식 문서에 Deprecated 표시. 종료되면 AI_ROUTE_LOOKUP(와 intake 경로)을 바꿈"
  - "하루 알아보기 한도는 서버를 다시 켜면 0. 끊긴 알아보기의 검색 수는 알 수 없어 3회로 추정해 기록"
  - "열린 업무의 사람 상대가 아닌 사람의 이름(지난 말에만 나온 이름, 업무가 없는 사람)은 지시문에 기댐(위험 I-4, 0.1.5에서 넓힘). 결정적 가림은 tasks·personNames의 사람 이름만"
  - "키 없는 서버에서 \"전화 좀 하지 마\"가 call(0.7)로 읽힘(확인 카드까지만, 자동 진행 없음)"
  - "승인 중 문장 뜻 가르기는 SRV-002(OD-1 (A)). 승인 카드가 없을 때의 \"승인해\" 안내는 기기 규칙 그대로"
  - "Gemini는 알아보기 경로에서 뺌(OD-10, 기동 때 경고)"
  - "되묻기·AI 없음·처리 줄은 화면 메모리에만(REQ-024). 앱을 다시 켜면 사라지고 사용자 말풍선·답 블록만 남음"
  - "서버 변경이 main에 병합되면 소유자 tsx watch가 다시 시작됨"
  - "간헐 서버 시험(router.test.ts 시간 예산 등). final/ 두 번은 모두 통과"
  - "커버리지 수치 없음"
handoff:
  - "소유자(병합 전): npm --prefix server run eval -- --live --task intent --route openai:gpt-4.1-mini(plan §D.1 통과 기준), 그 결과로 intent_router.dart의 0.7·0.6 기준값 다시 정함, npm --prefix server run eval -- --live --task lookup --route openai:gpt-5-nano"
  - "소유자(병합 뒤): 서버 tsx watch 재시작, 실제 키 서버에서 알아보기 화면 확인"
  - "SPEC-SRV-002: 승인 중 문장 뜻 가르기(chat_approval.dart), 통화 중 지시"
owner_checks_pending: ["--live --task intent (병합 조건)", "0.7·0.6 기준값 재조정", "--live --task lookup", "서버 병합 때 tsx watch 재시작", "실제 키 서버에서 알아보기 답 블록"]
docs_updated: [".moai/project/structure.md", ".moai/project/tech.md", ".moai/project/codemaps/{modules,dependencies,data-flow,entry-points}.md", ".moai/specs/EPIC-KOLBI-APP/overview.md", "docs/product/10_PRODUCT_PLAN.md", "docs/product/11_ARCHITECTURE.md", "docs/product/12_IMPLEMENTATION_PLAN.md", "server/.env.example", "README.md"]
```

### sync 감사 1차 후속(2026-12-04)

보고서 `/Users/jason/Documents/Jason-Danmuzi/Jason-Danmuzi/.moai/reports/sync-audit/SPEC-INTENT-001-audit-1.md`: PASS(조화 평균 0.867, M 없음, S1~S3·N1~N4). 병합 전에 모두 고쳤다(`dc0b64b`). 시험을 먼저 썼고, 고치기 전 실패 출력은 `red/audit1-server.txt`(새 시험 5건 실패)·`red/audit1-core.txt`(새 API 없음)·`red/audit1-app.txt`(새 API·문구 없음)에 있다.

| 지적 | 고친 것 | 시험 |
|---|---|---|
| S1 사람 이름 | `/v1/intake`: `lookupQuery`의 `person` 상대 이름(글자 사이 띄어쓰기 허용)을 "그분"으로 바꾸고, 남는 내용이 없으면 `lookupQuery: null`·`lookupQueryDropped: "person_name"`. `/v1/lookup`: 선택 필드 `personNames`(최대 10개, 2~80자, 꼴이 틀리면 버림)를 받아 검색 전에 가림(번호 가림보다 먼저). 앱: 표지가 오면 지금 문장으로 대체하지 않고 "누구 이름이 들어간 내용은 검색하지 않아요. 무엇을 찾을지 다시 말해 주세요"(되묻기 칩 경로 포함), 알아보기 요청에 열린 업무의 사람 상대 이름(`personNamesFor`)을 실음. 이름은 우리 서버까지만 가고 검색 제공자로는 가지 않는다. 평가에 이름이 든 알아보기 행(intent n01, lookup lk07)을 더함 | `server/src/http/audit1.test.ts` S1 3건, `intent.test.ts` AC-017b, `intent_core_test.dart` "sync audit 1 S1" 3건, `app/test/intent_review_test.dart` "sync audit 1" S1 2건 |
| S2 AC-011 범위 | 표 시험의 카드를 다섯 종류(없음·확인·카운트다운·장소 후보·이름 양식)로. 장소 후보는 자동 모드에서 AI `pick`이 카운트다운까지만 가고 `create`가 0인지 따로 봄 | `intent_card_actions_test.dart` AC-011 75건, "sync audit 1 S2" |
| S3 예산 | `AI_TIMEOUT_LOOKUP_MS`가 `LookupService` 예산을 정함(기본·최대 40초, 큰 값은 40초로 묶음). 앱 대기 50초 = 예산 + 10초. `server/.env.example`·README·tech 설명을 맞춤 | `audit1.test.ts` S3 |
| N1 | `index.ts` 시작 로그 주석이 실제 값(`"off"` 또는 `["openai:practice-fake"]` 같은 `provider:model` 목록)을 적음 | — |
| N2 | 검색 지시문이 마지막 줄에 `FIELD: medical|legal|financial|none`을 쓰게 하고, 서버가 그 줄을 떼어 정리 단계가 실패했을 때만 안내로 씀(정리가 성공하면 정리 단계 값) | `audit1.test.ts` N2 |
| N3 | `/v1/config`의 `brain`이 `openai`(AI 서버)인데 `lookup`만 없으면 "이 서버에서는 검색으로 알아보기를 쓸 수 없어요. 전화로 알아볼 수 있어요." | `intent_review_test.dart` N3, `lookup_flow_test.dart` 기능 없음 행(문구 바꿈) |
| N4 | 12 §2.13a "열린 결정 요지"의 OD-6을 `openai:gpt-5-nano`로 | — |

바뀐 기존 시험(지운 시험 없음): `intent.test.ts`의 AC-017b 행(이름을 버림 → "그분"으로 바꿈), `app.test.ts` 응답 키 목록에 `lookupQueryDropped`, `lookup_flow_test.dart`의 기능 없음 행 문구.

확인(`.moai/state/verify/SPEC-INTENT-001/audit1-fix/`): 서버 `npm --prefix server test` 두 번 48 files 874 통과, `npx tsc --noEmit` 출력 없음, `npm --prefix server run eval -- --offline` intent 47/47·lookup 7/7, 앱 `flutter test` +824 통과, `kolbi_core` `dart test` +462 통과, 루트 `flutter analyze` info 1(기준선 `fakes.dart:68:5`). 병합 조건(소유자 `--live --task intent`)은 그대로 남는다.
