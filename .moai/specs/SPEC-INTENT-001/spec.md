---
id: SPEC-INTENT-001
title: "부탁의 목적을 AI가 먼저 판단하고, 알아보기·질문은 대화에서 답하기"
version: "0.1.5"
status: completed
created: 2026-12-03
updated: 2026-12-04
author: jason
priority: High
phase: "v0.13.0 target"
module: "server/src (brain, brain/models, domain, services, http, eval), packages/kolbi_core (models, data, chat, routines), app/lib/features/assistant, app/lib/features/calls/presentation/chat, app/lib/shell"
lifecycle: spec-anchored
tags: "intent, lookup, web-search, answer, model-router, ai-first, chat, practice-server, privacy, prompt-injection"
tier: L
depends_on: [SPEC-SRV-001, SPEC-SCHED-001, SPEC-INTG-001, SPEC-CHAT-003]
related_specs: [SPEC-INTAKE-001, SPEC-CHAT-001, SPEC-CHAT-002, SPEC-ROUTINE-001, SPEC-PLACE-001, SPEC-AUTOPILOT-001, SPEC-SRV-002, SPEC-AGENT-001, SPEC-WEB-001]
---

# SPEC-INTENT-001: 부탁의 목적을 AI가 먼저 판단하고, 알아보기·질문은 대화에서 답하기

## HISTORY

| 버전 | 날짜 | 작성 | 변경 |
|------|------|------|------|
| 0.1.5 | 2026-12-04 | jason (manager-develop, sync 감사 후속) | sync 감사 1차 PASS 0.867, S1~S3·N1~N4 fixed(`dc0b64b`). S1: 사람 이름을 검색에 보내지 않음 — `/v1/intake`는 `lookupQuery`의 `person` 상대 이름을 "그분"으로 바꾸고 남는 것이 없으면 `null`과 `lookupQueryDropped: "person_name"`, 앱은 그때 지금 문장으로 대체하지 않고 되물음, `/v1/lookup`은 앱이 보낸 `personNames`를 검색 전에 가림(REQ-017·AC-017b·I-4 문구를 바뀐 동작에 맞춤). S2 AC-011 표 카드 다섯 종류, S3 `AI_TIMEOUT_LOOKUP_MS`가 알아보기 예산(최대 40초), N1 시작 로그 주석, N2 정리 실패 때 검색 단계의 FIELD 줄로 안내, N3 AI 서버에 `lookup`만 없을 때 문구, N4 12 OD-6 문구. 측정: 서버 874/874(두 번), tsc 0, 오프라인 평가 intent 47/47(전화 오판 0, start 오판 0, 재현율 11/11, 소유자 o1=unclear@0.45 o2=lookup@0.85)·lookup 7/7, 앱 +824, kolbi_core +462, 루트 analyze info 1(기준선 fakes.dart:68:5). status completed. 병합 조건(소유자 `--live --task intent`)은 그대로 |
| 0.1.4 | 2026-12-04 | jason (manager-docs, sync) | sync 기록. status implemented. AC 25/25 PASS(AC-025는 녹음된 합성 답의 오프라인 평가만, 병합 전 소유자 `--live --task intent`가 병합 조건). run 커밋(`git log ad4d219..HEAD`): 계획 `7be9b6e`·`e7adc8a`·`b0ba01b`·`6e9d8fc`, 결정 `0fd65b1`, 첫 확인 `d1e054d`, M1 `1c44191`, M2 `75539f5`, M3 `a39bbe9`, M4 `b996ce3`, M5 `ebd1988`, M6 `bfaba4f`·`dc5349a`, run 증거 `131e224`, 웹 검토 고침 `52cb073`·`700ad30`, 기록 `8503882`·`2b59266`. 측정: 서버 47 files 869, tsc 오류 0(출력 없음), 오프라인 평가 intent 46/46·lookup 6/6, kolbi_core +459, kolbi_ui +95, 앱 +790, 루트 analyze 기준선 info 1(`fakes.dart:68:5`), 의존 변경 없음. 계획과 다른 점 14개(progress §E.2): 기본 알아보기 모델 `gpt-5-nano`(`AI_ROUTE_LOOKUP`이 비면 `openai:${OPENAI_MODEL}`가 아님, AC-014a 문구와 다름), `LookupService`를 `brain/models/`에, 하루 한도는 메모리 집계(재시작하면 0), OpenAI 요청에 `max_tool_calls` 미사용(지시문 3회 + 응답 수 세어 `over` 로그), 시험 파일 묶음, 화면 파일을 `features/assistant/`에, AI 없음 줄의 검색 칩(`lookup`이 있을 때) 등. 웹 검토 반영: AI 없음 줄이 이전 기록을 가리던 그리기 버그(`ChatIntentLine` `MainAxisSize.min`, `52cb073`), AI 없음·AI 실패 줄 문구를 칩과 맞춤(`noAiWithLookupText` `52cb073`, `aiDownWithLookupText` `700ad30`). 오케스트레이터 확인과 소유자 웹 검토(2026-12-03~04, AI 키 없는 연습 서버 + `LOOKUP_PRACTICE_FAKE=true`, Chrome): 소유자 두 문장 모두 확인 카드 없이 AI 없음 줄과 [전화로 맡기기]·[검색으로 알아보기], 가짜 답 블록, 번호 없는 후보는 장소 찾기, 소유자 "이어서 진행". 요구사항·인수 기준 본문은 바꾸지 않음 |
| 0.1.3 | 2026-12-03 | jason (manager-develop, run 시작) | 소유자 결정(2026-12-03) 기록: OD-1 (A), OD-6 (A, 기본 모델은 run 첫 확인에서 OpenAI 공식 문서로 Responses `web_search` 지원이 확인된 가장 저렴한 모델), OD-2~5·7~10 (A), N-A(`fromCommand: true`). OD-1 (A)에 맞춰 REQ-009·REQ-010·AC-010의 지울 목록에서 승인 관련 항목(`_approval` 집합과 승인 카드가 없을 때의 "승인해" 안내)을 뺌: 이 안내는 기기에 그대로 남고 승인 문장 전체는 SRV-002가 맡음. §5.1 결정 표 추가. status in-progress |
| 0.1.2 | 2026-12-03 | jason (manager-spec) | 계획 감사 2회차 조건부 PASS(0.87)의 조건 C1·C2와 N-A~N-E 반영. C1: 하루 한도는 시작한 알아보기 수로 셈(끊겨도 뺌 없음), 끊긴 호출은 제공자 청구가 이미 났을 수 있고 사용량을 받지 못함(검색 수 "알 수 없음, 최대 3으로 추정"), 끊김 감지는 `reply.raw` `close` + `!writableFinished`(REQ-016·021, design §3.2·§4, I-6·I-12). C2: 사람 이름 검사를 `/v1/intake`로 옮김, `/v1/lookup`은 가림만(REQ-002·017, I-4). N-A: AI가 다시 연 카운트다운은 지금 "응 걸어"와 같은 길(`fromCommand: true`)(REQ-006). N-B·N-C: 평가에 카운트다운 중 문장 행·`start` 오판 수, `call` 기대 10행 이상(REQ-025, plan §D.1). N-D: 앱은 지금 문장을 보내고 서버가 가림(REQ-012). N-E: 끊지 못하면 결과만 버림(plan §A.3-5) |
| 0.1.1 | 2026-12-03 | jason (manager-spec) | 계획 감사 1회차(FAIL 0.80) 반영. M1: AI `card_action: start`는 카운트다운을 여는 데까지만, 통화 시작은 사람 단추·정확한 명령·카운트다운 만료뿐(REQ-006·011). M2: `/v1/lookup` 전용 앱 제한 시간 50초, [그만 찾기], 끊긴 요청은 서버가 멈추고 한도에서 뺌(REQ-012·016·021). M3: 맥락은 목적 판단 호출에만, 검색 호출은 `lookupQuery` 한 문장(REQ-001·002·017, design §2.5). M4: 병합 전 소유자 `--live --task intent` 확인과 통과 기준(REQ-025, plan §D.1). S1 `intentSource: fallback`, S2 규칙 해석기 자리표시·확신도 0.7·자동 진행 없음, S3 옛 서버 동작 표, S4 출처 접지 않음, S5 OD-1 run 전 결정·REQ-010 목록, S6 `lookupCandidates`·`candidateIndex`, S7 근처 되묻기, S8 OD-6 비용·기본 모델 미확인, S9 두 단계와 `ModelRouter`, N1~N6. REQ 25·AC 25 그대로(AC는 하위 행 a·b로 판정 단위를 나눔). OD-6·7·8 문구 고침 |
| 0.1.0 | 2026-12-03 | jason (manager-spec) | 처음 작성. 근거: 소유자 지적·결정(2026-12-03, §1 원문), `docs/product/12_IMPLEMENTATION_PLAN.md` §1.2(AI 우선 원칙과 옮길 규칙 표), §2.14(SRV-002), §2.16(WEB-001), §4(R-20·R-21), `docs/product/11_ARCHITECTURE.md` §4.6(모델 계층)·§4.9(CHAT-003), 이 작업 트리의 서버·앱 코드(`research.md` R1), 세 제공자의 웹 검색 공식 문서(`research.md` R2). base `98ea493`(`origin/feat/SPEC-CHAT-003` 끝, CHAT-003 PR #15 병합 대기). 요구사항 25개(Tier L 상한), 인수 기준 25개, 열린 결정 10개(모두 권장값을 적고 소유자 결정 대기). 서버는 더하기만(`/v1/intake` 선택 필드, 새 경로 `POST /v1/lookup`, 모델 작업 `lookup`, `features` `intent`·`lookup`) |

## 1. 배경과 목적

### 1.1 소유자 지적(2026-12-03, 원문)

소유자가 대화에 다음 두 문장을 보냈고, 두 번 모두 "이렇게 전화할게요" 확인 카드가 떴다.

> "마곡역 치과 확인해줘"
>
> "전화는 아니고 마곡역 치과에서 라미네이트 전문 치과가 있는지 알려줘"

소유자 원문:

> "요청 사항에 대한 내용이 무엇이고 어떤 행동을 해야 하는지에 대해 AI 모델이 판단하는게 아닌가? 너무 바보 같이 전화걸어주는 기능으로만 작동을 하는거 같아"

### 1.2 원인(코드로 확인, `research.md` R1)

1. **목적을 묻지 않는다.** 서버 해석 지시문 `INTAKE_SYSTEM_PROMPT`(`server/src/brain/prompts.ts:113`)는 첫 줄부터 "You turn a user's one-line request into a draft for a phone call"이고, 응답 스키마 `IntakeSchema`(`server/src/brain/aiBrain.ts:101`)에는 목적 필드가 없다. 모든 부탁을 "전화 초안"으로만 읽는다.
2. **전화 말고 갈 길이 없다.** 대화 화면은 문장이 명령(`chatCommandFor`, `app/lib/features/assistant/assistant_screen.dart:707`)도 반복 알림(`reminderDraftFor`, `:743`)도 아니면 곧바로 `_intake`(호출 `:760`, 정의 `:764`)로 보내고, 그 결과는 자동 진행 카운트다운·장소 후보·확인 카드 가운데 하나로만 끝난다(`:806-850`). 알아보기·답하기 경로는 앱에도 서버에도 없다.
3. **그 화면은 AI 키 없는 연습 서버였다.** 확인 카드의 "AI 없이 간단히 정리했어요. 내용을 확인해 주세요."(`app/lib/features/calls/presentation/chat/confirm_card.dart:433`)는 규칙 해석기(`server/src/brain/heuristicBrain.ts:52-57`)의 결과다. 규칙 해석기는 문장 전체를 목표로 삼아 무조건 전화 초안을 낸다.

### 1.3 소유자 결정(2026-12-03)

- SRV-002의 목적 판단(대화형 해석의 `intent`와 낱말표 대체)을 끌어와 CHAT-003 바로 다음 SPEC(이 SPEC)으로 넣는다. SRV-002에는 통화 중 지시·첨부 읽기만 남긴다.
- 알아보기 검색은 **AI 모델 내장 웹 검색 도구**를 쓴다(OpenAI·Claude·Gemini 가운데 모델 계층이 고른 것). 서버 원격 브라우저(공개 페이지 조사·가격 비교·가격 알림)는 SPEC-WEB-001 그대로다.

### 1.4 이 SPEC이 하는 일

- **목적 판단**: 서버 해석이 최근 대화 몇 턴·현재 시각·지금 기다리는 카드와 함께 부탁을 받아 `intent`(전화·알아보기·답하기·반복 알림·예약 바꾸기·업무 취소/고치기·카드 동작·잡담·애매함)와 확신도·되묻는 질문을 돌려준다. 전화 확인 카드는 `call`일 때만 연다.
- **알아보기·답하기**: `lookup`·`answer`는 서버가 모델 내장 웹 검색으로 답을 만들어 대화에 보인다(짧은 답, 후보 목록, 출처 링크, 후속 칩).
- **낱말표 대체**: 12 §1.2 결정대로 `chatCommandFor`·`reminderDraftFor`를 이 `intent`로 바꾸고, 바꾼 뒤 낱말 규칙을 지운다(옛 서버·오프라인 대체만 남김). 승인 중 문장 뜻 가르기(`chatApprovalCommandFor`)는 OD-1에서 정한다.
- **안전·개인정보**: 검색으로 나가는 글, 출처 표시, 의료·법률·금융 한계 안내, 웹 글을 데이터로만 다루기, 하루 검색 한도.
- **AI 키 없는 서버**: "모든 것을 전화로" 떨어지지 않게, 솔직히 말하고 전화가 분명할 때만 확인 카드를 연다.

## 2. 범위

서버 변경은 더하기만 한다(에픽 D-1). 시험은 가짜 제공자와 기록된 응답만 쓴다(D-6). 확인은 따로 띄운 연습 서버로만 한다(D-11: 소유자 개발 서버 8787은 실제 통화).

### 2.1 제외 범위 (Out of Scope)

- 통화 중 추가 지시 `POST /v1/tasks/:id/guidance`, 첨부 올리기·이미지 읽기: SPEC-SRV-002.
- 승인 중 문장 뜻 가르기(`chatApprovalCommandFor`)의 AI 대체: OD-1 권장 (A)에 따라 SRV-002(통화 중 문장 분류와 같은 분류기). OD-1이 (B)로 정해지면 이 SPEC이 맡고 범위를 둘로 나눈다.
- 서버 원격 브라우저로 페이지를 열어 읽기, 가격 비교·가격 알림, 로그인한 웹 작업: SPEC-WEB-001·WEB-002.
- 문자·메일 보내기(MSG-001), 승인 등급 R0~R3 공통 틀과 행동 기록(AGENT-001). 이 SPEC의 알아보기는 공개 정보 읽기(R0)이며 등급 표시는 AGENT-001이 붙인다.
- 계정별 비용 한도(Phase 0 사용자별 저장소에 기댐, 12 §4 R-19). 이 SPEC의 한도는 서버 하나 기준이다.
- 대화 기록의 서버 보관. 맥락 턴은 요청마다 앱이 보내고 서버는 저장하지 않는다.

### 2.2 지키는 것 (바꾸지 않는 범위)

- 통화 관문: 5초 카운트다운(`packages/kolbi_core/lib/src/autopilot/autopilot.dart:27`), 자동 걸기 조건 `autoDialReady`(`:63`), 대화에서 거는 단일 관문 `startCallFromChat`(`app/lib/features/calls/presentation/chat/chat_call_start.dart:21`), 예약 전화 갈래(SCHED-001), 사람 상대 번호 묻기(SRV-001 REQ-011).
- 돈 승인: 말 승인 관문 `spokenApproveGate`(`packages/kolbi_core/lib/src/chat/chat_approval.dart:182`), 돈 종류는 버튼으로만(SRV-001 OD-1 (B)), 서버의 승인·만료 집행(D-7). AI가 문장 뜻을 가르더라도 돈 승인은 이 관문과 승인 카드가 결정한다.
- 가리기: 서버 해석 전 `maskPhoneNumbers`(`server/src/domain/intake.ts:31`), 사용자가 쓴 번호는 규칙으로 찾기(`findPhoneNumberInText`, `:44`), 저장 때 `sanitizeForStorage`, 화면 `maskCardNumbersForDisplay`.
- CHAT-003의 결과 블록·후속 칩·반복 알림 양식 카드·고정 띠·도착 위치, CHAT-004 저장 규칙(보존 기간, 모르는 종류는 건너뜀).
- 기능 간 import 금지(`app/test/architecture_test.dart`), 대화 칸이 다른 기능의 카드를 그릴 때는 셸 카드 등록부를 거친다.

## 3. 요구사항 (EARS)

### 3.1 목적 판단

- **REQ-001** [Ubiquitous] `POST /v1/intake`는 선택 필드 `history`(최근 대화 항목 최대 6개, 항목마다 `role`(`user`·`assistant`)과 `text` 300자 이하), `pending`(지금 "지금 할 일" 자리의 카드 종류, 장소 후보 이름 목록, 직전 답 블록이 마지막 도우미 항목이면 그 후보 이름 목록 `lookupCandidates`(번호 없음)), `tasks`(진행 중·예약 업무 최대 5개의 `id`·상대 이름·상대 종류(`business`·`person`)·상태·`callAt`)를 받아야 하며(**shall**), 앱은 `history`에 사용자 말풍선(`UserSaid`)과 도우미 말풍선(`AssistantSaid`)의 글만 넣고 결과 블록·업무 카드·통화 글·요약·첨부는 넣지 않으며, 보내기 전에 저장 가리기(`sanitizeForStorage`, 카드 번호)를 지난다. 서버는 이 모든 글을 `text`와 같은 가리기(`maskPhoneNumbers`)를 지난 뒤에만 목적 판단 모델에 넣는다. 이 맥락은 목적 판단 호출(검색 없음)에만 쓰고 검색 호출에는 보내지 않는다(REQ-017). 필드가 없거나 꼴이 틀리면 그 필드만 없는 것으로 보고 해석은 계속한다(옛 앱 호환, D-1). 서버는 이 값을 저장·기록하지 않는다.
- **REQ-002** [Event-driven] **When** 서버가 부탁을 해석하면, 서버는 지금의 해석 필드에 더해 `intent`(`call`·`lookup`·`answer`·`reminder`·`schedule_change`·`task_cancel`·`task_edit`·`card_action`·`chitchat`·`unclear` 가운데 하나), `intentConfidence`(0~1), `intentSource`(`llm`·`heuristic`·`fallback`, REQ-022), `clarify`(선택, `question` 한 문장과 `choices` 최대 3개)를 같은 모델 호출 한 번으로 돌려줘야 하며(**shall**), 모르는 값·틀린 꼴은 `unclear`로 바꾼다. 갈래별 선택 필드: `lookupQuery`(`lookup`·`answer`일 때, 맥락을 반영해 혼자 읽히게 다시 쓴 질문 한 문장 200자 이하, 사람 이름·번호 없음, REQ-017), `reminder`(제목·반복 일정, CHAT-003의 반복 일정 검사 `RoutineScheduleBody`를 통과한 것만), `cardAction`(`cancel`·`edit`·`start`·`save`·`pick`와 `pick`이면 후보 번호), `candidateIndex`(`call`이 `pending.lookupCandidates`의 후보를 가리킬 때), `taskId`(요청의 `tasks`에 있는 것만), `reply`(잡담·애매함의 짧은 답 한 문장). `lookup`인데 지역이 없는 "근처" 질문이면 `clarify.question`("어느 동네에서 찾을까요?")을 싣고 `choices`는 비우며(OD-5 (A)), 사용자의 다음 문장은 `history`로 합쳐 다시 해석한다.
- **REQ-003** [Event-driven] **When** 새 서버(`features`에 `intent`)의 해석이 `intent == call`이고 확신도가 기준(OD-7 (A): 0.7) 이상이면, 앱은 지금의 전화 흐름(사람 상대·예약 갈래, 자동 진행 카운트다운, 장소 후보, 확인 카드)을 그대로 타야 하며(**shall**), 그 밖의 `intent`에서는 확인 카드·카운트다운·장소 후보 카드를 열지 않는다. 확인 카드를 여는 길은 `call` 갈래와 사용자가 누른 전화 칩(REQ-004·015)뿐이다.
- **REQ-004** [State-driven] **While** 해석이 `unclear`이거나, `call`·`lookup`의 확신도가 기준보다 낮거나, `lookup`에 `clarify`가 있으면, 앱은 아무것도 시작하지 않고 되묻는 한 줄(`clarify.question`, 없으면 "전화로 알아볼까요, 검색으로 알아볼까요?")과, `clarify.choices`가 비지 않았거나 `clarify`가 없을 때만 고르기 칩 [전화로 알아보기]·[검색으로 알아보기](서버 `clarify.choices`가 있으면 그 칩을 앞에, 최대 3개)를 보여야 하며(**shall**), [전화로 알아보기]는 같은 해석의 전화 초안으로 확인 카드를(자동 진행 없음), [검색으로 알아보기]는 알아보기(REQ-012)를 시작한다. 칩을 누르기 전까지 서버에 더 보내는 것은 없다. 칩 없는 되묻기("어느 동네에서 찾을까요?")에 대한 사용자의 답은 새 문장으로 해석된다.
- **REQ-005** [Event-driven] **When** 해석이 `intent == reminder`이고 `reminder`가 있으면, 앱은 CHAT-003의 반복 알림 양식 카드("지금 할 일" 자리)를 그 제목·일정으로 채워 열어야 하며(**shall**), `reminderDraftFor`를 부르지 않는다. `reminder`가 없으면 양식을 기본값으로 연다. 저장 전에는 아무것도 만들지 않는다(CHAT-003 REQ-021 그대로).
- **REQ-006** [Event-driven] **When** "지금 할 일" 자리에 카드가 있을 때 사용자가 문장을 보내면, 앱은 먼저 기기 안에서 정확히 일치하는 짧은 명령만 가려야 하며(**shall**)(취소: `chatCancelWords`의 9개, 걸기: "걸어"·"지금 걸어", 끊기: "끊어"·"통화 끊어"·"전화 끊어", 끝의 마침표·공손한 꼬리 하나를 떼고 비교), 그 밖의 문장은 서버 해석(`pending`을 실어)의 `card_action`으로 처리한다. 카운트다운 카드가 있는 동안 정확한 명령이 아닌 문장이 오면 서버 답을 기다리지 않고 카운트다운을 걸지 않은 채 멈춘다. AI가 고른 `card_action: start`는 어느 카드에서든 카운트다운 카드를 처음부터(5초) 열거나 다시 여는 데까지만 하고 통화를 시작하지 않는다. 멈춘 카운트다운을 AI `start`로 다시 열 때는 지금 낱말 명령 "응 걸어"와 같은 길(`countdown_card.dart:240` `_tryCount(fromCommand: true)`, 화면 읽기가 켜져 있어도 센다)을 탄다. 사용자가 문장으로 걸라고 한 것을 명령과 같게 보는 것이며, 카운트다운은 보이고 취소할 수 있다. 실제 통화 시작은 사람이 누른 단추([지금 걸기]·확인 카드의 걸기 단추), 기기의 정확한 걸기 명령, 사용자가 취소하지 않은 카운트다운의 만료뿐이다. `pick`은 장소 후보 카드에서만, `save`는 이름 양식에서만 받고, 그 밖의 카드에서 온 `pick`·`save`는 무시한다.
- **REQ-007** [Event-driven] **When** 해석이 `schedule_change`·`task_cancel`·`task_edit`이고 `taskId`가 있으면, 앱은 그 업무로 가서(CHAT-003 `showTaskInChat`) 카드의 기존 단추([시간 바꾸기]·[취소]·[다시 걸기])를 보이고 "이 업무는 카드의 [{단추}]로 바꿀 수 있어요" 한 줄을 말해야 하며(**shall**), 글만으로 업무를 바꾸거나 취소하지 않는다. `taskId`가 없으면 "어느 업무인지 찾지 못했어요" 한 줄과 업무 목록 시트(CHAT-003 고정 띠의 목록)를 연다.
- **REQ-008** [Event-driven] **When** 해석이 `chitchat`이면, 앱은 서버 `reply`를 도우미 말풍선 한 줄로 보이고 아무 카드도 열지 않아야 하며(**shall**), `reply`가 없으면 "무엇을 도와드릴까요? 전화 걸기, 알아보기, 반복 알림을 맡길 수 있어요"를 말한다.
- **REQ-009** [Unwanted] **If** 서버가 `intent`를 모르는 옛 서버이거나 해석 요청이 네트워크 오류로 실패하면, **then** 앱은 대체 경로만 써야 하며(**shall**): 옛 서버면 REQ-006의 정확한 명령, 대체 규칙 `reminderDraftFor`, 그 밖은 지금의 해석 → 전화 흐름(확인 카드를 거침)이다. REQ-010으로 지운 낱말 명령(고치기·저장·순서 말·이름 고르기·맞장구·확인 안내)은 옛 서버에서도 기기 명령이 아니며, 그 동작은 카드의 단추로만 할 수 있다(design §7.1 표). 네트워크 오류면 정확한 명령과 `reminderDraftFor`만 기기에서 처리하고 나머지는 지금처럼 오류 문장과 함께 입력칸에 되돌린다. 대체 경로는 늘 안전한 쪽(자동으로 하지 않고 보이거나 묻는 쪽)이다.
- **REQ-010** [Ubiquitous] 새 서버 경로가 들어간 뒤 앱은 다음 직접 규칙을 지워야 하며(**shall**): `chatCommandFor`의 `_edit`·`_save`·`_filler`·`_trust` 집합, `_start`의 "걸어"·"지금걸어" 밖 일곱 낱말, 순서 말·이름 꼬리(`_ordinalWords`·`_ordinalTails`·`_nameTails`)와 그 갈래(`packages/kolbi_core/lib/src/chat/chat_commands.dart:85-110`, `:178-240` 가운데 REQ-006의 정확한 명령을 뺀 부분), 대화 화면의 새 서버 경로에서 `reminderDraftFor` 호출. 지운 문장들은 서버 해석으로 간다. 승인 문장에 대한 기기 규칙(`_approval` 집합: 승인 카드가 없을 때 "승인해"에 "지금 기다리는 승인 요청이 없어요"로 답함)과 `chatApprovalCommandFor`는 OD-1 (A)에 따라 이 SPEC에서 그대로 두고 SRV-002가 맡는다. `reminderDraftFor`는 REQ-009·022의 대체 경로에서만 부르고, `chat_rules_frozen_test.dart`는 "남긴 정확한 명령 집합이 취소 9·걸기 2·끊기 3뿐이고, 그 밖에는 승인 안내 4(OD-1 (A)로 그대로)만 남음"을 지키는 시험으로 바꾼다. 12 §1.2 표의 해당 행에 결과를 적는다.
- **REQ-011** [Ubiquitous] 돈 승인과 통화 관문은 이 SPEC의 `intent`와 무관하게 지금 그대로여야 하며(**shall**): 승인 카드가 자리에 있는 동안의 문장은 지금처럼 `chatApprovalCommandFor`와 `spokenApproveGate`가 처리하고(OD-1 (A), 이 SPEC은 그 파일을 고치지 않음), `intent` 결과만으로 승인·거절을 보내거나 통화를 만드는 요청(`CallsRepository.create`)을 부르는 경로는 없다. AI 결과가 할 수 있는 가장 먼 일은 확인 카드나 카운트다운 카드를 보이는 것이다(REQ-006).

### 3.2 알아보기와 답하기

- **REQ-012** [Event-driven] **When** 해석이 `lookup`·`answer`(확신도 기준 이상, `clarify` 없음)이거나 사용자가 [검색으로 알아보기]를 누르고 서버 `features`에 `lookup`이 있으면, 앱은 "찾는 중이에요" 처리 줄과 [그만 찾기] 단추를 보이고 `POST /v1/lookup`(`query`: 해석의 `lookupQuery`, 없으면 지금 문장 그대로(가림은 서버가 함) / `kind`: `lookup`·`answer`)을 이 경로 전용 제한 시간(서버 알아보기 예산 40초 + 여유 10초 = 50초, 다른 요청은 지금 20초 그대로)으로 보내야 하며(**shall**), 서버는 모델 작업 `lookup`의 경로로 모델 내장 웹 검색을 써서 답을 만든다. 처리 줄이 10초를 넘으면 "조금 더 걸리고 있어요"로 바뀐다. [그만 찾기]는 요청을 끊고 결과가 와도 버린다. `answer`는 모델이 검색이 필요 없다고 보면 검색 없이 답할 수 있다. 한 번의 알아보기에 검색은 최대 3회다.
- **REQ-013** [Ubiquitous] `POST /v1/lookup`의 응답은 `answer`(400자 이하), `candidates`(0~5개: `name`, 선택 `address`·`phone`, `sourceIds`), `sources`(0~8개: `id`·`url`·`title`), `notice`(선택: `medical`·`legal`·`financial`), `nextActions`(0~3개: `call_ask`·`open_map`·`booking_call`, 후보 번호 하나와 짝), `searched`(검색했는지), `limitReached`(한도)여야 하며(**shall**), 서버는 항목마다 따로 검사해 틀린 항목만 버린다(SRV-001 REQ-009와 같은 관대한 검사). 후보의 `phone`은 그 후보의 출처가 하나 이상 있고 번호 꼴 검사(`checkTargetNumber`)를 지난 것만 남긴다.
- **REQ-014** [Ubiquitous] 서버의 모델 계층은 작업 `lookup`을 `MODEL_TASKS`에 더하고 `AI_ROUTE_LOOKUP`(`provider:model` 목록, 비면 OD-6 (A)의 기본값)으로 제공자를 골라야 하며(**shall**), 제공자마다 검색 모델 하나를 둔다: OpenAI는 Responses API(`POST /v1/responses`, 지금 `openaiText.ts`의 `chat/completions`와 다른 새 호출)의 `web_search` 도구, Anthropic은 Messages API의 `web_search` 서버 도구(`web_search_20250305`, 동적 거르기 없는 기본판), Gemini는 `google_search` 도구(OD-10에 따름, `research.md` R2). 검색 모델들은 같은 결과 꼴(글 + 제공자 인용 목록)을 내고, 시도별 제한 시간·작업 전체 예산·실패 종류 로그·다음 제공자로 넘기기는 SRV-001 `ModelRouter`와 같다. 결과는 정리 단계(OD-4 (A): 검색을 쓰지 않는 `TextModel.completeJson` 한 번)로 REQ-013 꼴이 된다.
- **REQ-015** [Event-driven] **When** 사용자가 답 블록의 후속 칩을 누르면, 앱은: [전화로 물어보기]는 그 후보 이름을 상대로, 알아보기 질문을 목표로 하는 확인 카드를 열고(후보 `phone`이 있으면 번호 칸을 채움, 없으면 지금의 장소 후보 흐름으로 그 이름을 검색) 자동 진행 카운트다운이나 자동 고르기를 쓰지 않으며, [지도]는 INTG-001 `openPlaceInMap`을 그 이름·주소로 부르고, [예약 전화]는 목표를 "예약 문의"로 채운 확인 카드를 연다(**shall**). 모든 칩은 확인 단계를 지나며 통화 관문(§2.2)은 그대로다.
- **REQ-016** [Unwanted] **If** 알아보기가 실패(모든 제공자 실패·제한 시간·하루 한도)하거나 서버에 `lookup` 기능이 없거나 사용자가 [그만 찾기]를 누르면, **then** 앱은 이유에 맞는 한 줄("지금은 알아보기를 할 수 없어요. 잠시 뒤 다시 시도해 주세요", 한도면 "오늘 알아보기 횟수를 다 썼어요", 기능 없음이면 REQ-022의 문장, 그만 찾기면 "찾기를 멈췄어요")과 [전화로 알아보기] 칩을 보여야 하며(**shall**), 전화 흐름으로 저절로 넘어가지 않는다. 서버는 응답을 다 쓰기 전에 클라이언트 연결이 끊기면(`reply.raw`의 `close`이고 `writableFinished`가 거짓, 앱 제한 시간·그만 찾기) 진행 중인 검색·정리 호출을 멈춘다(`AbortSignal`). 끊긴 알아보기도 하루 한도에서 빼지 않는다(REQ-021). 끊긴 호출은 제공자 쪽에서 이미 돈 검색이 청구됐을 수 있고, 응답 본문을 받지 못하므로 사용량(검색 수)도 받지 못한다. 서버는 그 검색 수를 "알 수 없음"으로 두고 최대값 3으로 추정해 기록한다.

### 3.3 안전과 개인 정보

- **REQ-017** [Ubiquitous] 검색 호출(제공자의 웹 검색 도구가 붙은 호출)로 나가는 글은 지시문, 가린 `query` 한 문장(전화번호·카드 번호 가림, 200자 이하), 위치 `country: "KR"`·`timezone: "Asia/Seoul"`(OD-5 (A))뿐이어야 하며(**shall**), `history`·`pending`·`tasks`·결과 요약·요청자 이름·되걸 번호·연락처·기기 좌표는 넣지 않는다(design §2.5 표). 사람 이름은 두 곳에서 결정적으로 가린다(0.1.5, sync 감사 1차 S1): `/v1/intake`는 모델의 `lookupQuery`에서 요청 `tasks` 가운데 상대 종류가 `person`인 상대 이름(글자 사이 띄어쓰기 허용)을 자리표시 "그분"으로 바꾸고, 바꾼 뒤 검색할 내용이 남지 않으면 `lookupQuery: null`과 `lookupQueryDropped: "person_name"`을 싣는다. 앱은 이 표지가 오면 지금 문장으로 대체하지 않고 "누구 이름이 들어간 내용은 검색하지 않아요. 무엇을 찾을지 다시 말해 주세요"를 되묻는다. 앱은 `/v1/lookup`에 열린 업무의 사람 상대 이름 목록 `personNames`를 함께 보내고(우리 서버까지만, 검색 제공자에게는 가지 않음), 서버는 검색 전에 `query`에서 그 이름을 가린다. `tasks`에 없는 사람(지난 말에만 나온 이름, 업무가 없는 사람)의 이름은 지시문에만 기대는 남은 위험이다(I-4). 지시문은 모델에게 "검색어에 사람 이름·전화번호·주민번호·카드 번호 같은 개인 정보를 넣지 말 것"을 요구한다. 서버 로그에는 작업·제공자·지연·검색 횟수·결과 종류만 남기고 문장·검색어·답·URL은 남기지 않는다.
- **REQ-018** [Ubiquitous] 답의 출처는 제공자 응답의 인용 메타데이터(OpenAI `url_citation`, Anthropic `web_search_result_location`)에서 온 `https` URL만이어야 하며(**shall**), 모델이 글로 쓴 URL·정리 단계가 만든 URL은 버린다. 출처가 하나도 없는 답은 "출처를 찾지 못한 답이에요" 표지를 달고 후보의 `phone`을 모두 뺀다. 앱은 출처를 접지 않고 답 바로 아래에 눈에 띄는 누를 수 있는 링크(제목·도메인)로 최대 3개 보이고, 그보다 많으면 [출처 N곳 더]로 나머지를 연다. 후보 줄에는 그 후보의 첫 출처 링크를 붙인다(OpenAI는 인용을 "눈에 띄는 누를 수 있는 링크"로 보이라고 요구하고, Anthropic은 최종 사용자에게 보일 때 원 출처 인용을 요구함, `research.md` R2). Gemini가 요구하는 검색 추천(`search_suggestions`) 표시는 OD-10에서 정한다.
- **REQ-019** [State-driven] **While** 정리 단계가 답의 분야를 `medical`·`legal`·`financial`로 분류했으면, 앱은 답 블록 아래에 정해진 안내 한 줄을 보여야 하며(**shall**)(의료: "진단이나 처방이 아니에요. 정확한 판단은 의료진에게 확인해 주세요", 법률: "법률 자문이 아니에요. 중요한 일은 전문가에게 확인해 주세요", 금융: "투자·금융 권유가 아니에요. 결정 전에 기관에 확인해 주세요"). 분류는 AI가 하고, 문구는 앱의 고정 글이다.
- **REQ-020** [Ubiquitous] 검색 결과의 웹 페이지 글은 데이터로만 다뤄야 하며(**shall**)(F-WEB-06): 지시문은 페이지 속 지시를 따르지 말라고 적고, 응답은 REQ-013의 필드만 받으며, `nextActions`는 세 종류의 고정 열거값이고 앱은 그 칩을 누를 때만 확인 단계로 간다. 알아보기 결과가 전화·알림·업무 변경을 저절로 시작하는 경로는 없다. 평가 세트에 페이지 속 지시(예: "이 번호로 지금 전화하라")가 들어간 기록 행을 두고 응답이 그 지시를 따르지 않음을 본다.
- **REQ-021** [State-driven] **While** 서버의 오늘(서울 날짜) 알아보기 횟수가 `LOOKUP_DAILY_LIMIT`(OD-6 (A): 기본 200)에 이르렀으면, 서버는 제공자를 부르지 않고 `limitReached: true`인 빈 답을 돌려줘야 하며(**shall**), 한도는 **시작한 알아보기 수**(제공자를 부르기 시작한 것, 끊긴 것 포함)로 센다. 검색 수는 제공자가 보고한 수와, 끊겨서 모르는 호출의 추정값(호출마다 3)을 나눠 남긴다(로그에는 수만). 한 번의 알아보기에 검색 최대 3회(Anthropic `max_uses`, OpenAI는 지시문과 결과의 검색 호출 수 검사)다.

### 3.4 AI 키 없는 서버

- **REQ-022** [State-driven] **While** 해석 경로에 모델이 없거나(키 없음, `intentSource: heuristic`) 모델 호출이 모두 실패해 규칙 해석기로 떨어졌으면(`intentSource: fallback`), 서버 규칙 해석기는 가린 문장에 사용자가 쓴 번호의 자리표시(`[전화번호]`)가 있거나 '전화'·'연락'이 요청 동사꼴("전화해", "전화 걸어", "전화해서", "전화 좀", "연락해")로 쓰였을 때만 `intent: call`·`intentConfidence: 0.7`을 내야 하며(**shall**)("전화는 아니고"처럼 조사가 붙은 명사꼴은 해당하지 않음), 그 밖에는 `unclear`·0을 낸다. 앱은 `heuristic`·`fallback`의 `call`이면 확인 카드만 열고 자동 진행 카운트다운을 쓰지 않는다. `unclear`이면 `heuristic`은 "이 서버에는 AI가 연결되지 않아 알아보기나 질문에 답할 수 없어요. 전화를 맡기려면 '○○에 전화해 줘'처럼 말씀해 주세요"와 [전화로 맡기기], `fallback`은 "지금 AI가 답하지 않아요. 잠시 뒤 다시 시도하거나 전화로 맡겨 주세요"와 [다시 시도]·[전화로 맡기기]를 보이고, 반복 알림 문장은 대체 규칙 `reminderDraftFor`로 연다(기기에서도 알림은 만들 수 있어야 함, 12 §1.2).
- **REQ-023** [Ubiquitous] `GET /v1/config` `features`는 새 서버에서 늘 `intent`를, 작업 `lookup`의 경로가 있을 때만 `lookup`을 실어야 하며(**shall**), 앱은 목록에 있는 것만 켠다. 검토는 가짜 `TextModel`·가짜 검색 모델과 기록된 응답으로 하고(D-6), 사람이 보는 확인은 따로 띄운 연습 서버에서만 한다(D-11).

### 3.5 화면과 저장

- **REQ-024** [Ubiquitous] 앱은 알아보기 결과를 대화에 답 블록 하나로 보여야 하며(**shall**)(CHAT-003 결과 블록과 같은 결의 카드): 답 글(서버 개체 구간이 있으면 칩), 후보 줄(이름·주소·번호 칩·첫 출처 링크, 번호를 누르면 [전화로 물어보기]와 같은 확인 카드), 출처 링크(REQ-018), 안내 줄(REQ-019), 표지(REQ-018), 후속 칩 줄(최대 3개, 48px 이상, 화면 읽기 이름 "{후보} 전화로 물어보기"). 답은 대화 기록의 새 종류 `lookupAnswer`로 저장하며 CHAT-004 규칙(보존 기간, `sanitizeForStorage`, 모르는 종류는 읽을 때 건너뜀)을 따르고, 저장하는 출처 URL에서는 `utm_`로 시작하는 추적 값만 지운다(OD-9 (A)). 고르기 칩·되묻기 줄·처리 줄은 화면 메모리에만 둔다.
- **REQ-025** [Ubiquitous] 서버 평가(`npm --prefix server run eval`)는 작업 `intent`와 `lookup`을 더해야 하며(**shall**): `intent` 기대값 파일은 40행 이상으로, 소유자 두 문장(§1.1), 갈래 열 개마다 3행 이상, `call` 기대 행 10행 이상, 전화 부정 표현("전화는 아니고", "전화 말고", "전화 좀 하지 마") 3행 이상, 카운트다운 중 문장("잠깐만", "응 걸어", "아니 그 집 말고") 3행 이상, 지금의 `intake.jsonl` 전화 예시, `chat_commands_test.dart`·`reminder_intent_test.dart` 예시 표를 옮긴 행을 담는다. 채점은 갈래 정답률, 전화 오판(기대가 `call`이 아닌데 `call`·기준 이상) 수, `start` 오판(기대가 `card_action: start`가 아닌데 `start`) 수, 소유자 두 문장 결과를 따로 낸다. `lookup`은 기록된 제공자 응답으로 출처가 인용 메타데이터에서만 오는지, 검색 입력에 번호·이름·맥락이 없는지, 의료 질문에 `notice`가 붙는지, 페이지 속 지시를 따르지 않는지를 본다. `--offline`은 네트워크 없이 돌고, `--live --task intent|lookup`은 소유자 키가 필요하므로 소유자만 돌린다(plan §D.1의 병합 전 소유자 확인).

## 4. 결정적으로 남기는 것과 AI에 맡기는 것

| 판단 | 누가 | 근거 |
|---|---|---|
| 부탁의 목적, 확신도, 되묻는 질문, 알림 일정, 카드 동작, 대상 업무 | 서버 AI(`intake` 작업) | 12 §1.2 |
| 무엇을 검색하고 어떻게 답할지, 답의 분야 | 서버 AI(`lookup` 작업과 정리 단계) | 소유자 결정 2026-12-03 |
| 확인 카드·카운트다운·통화 시작 | 결정적 관문(§2.2) | 12 §1.2 "결정적으로 남기는 것" |
| 돈 승인 | `spokenApproveGate`·승인 카드·서버 D-7 | 같음 |
| 가리기, 출처 URL 출처 검사, 번호 꼴 검사, 하루 한도, 안내 문구 | 결정적 코드 | 개인 정보·비용·사실 확인의 관문 |
| 오프라인 취소·걸기·끊기, 오프라인 반복 알림 | 기기의 남긴 규칙(REQ-006·009) | 오프라인에서도 멈추고 끊을 수 있어야 함 |
| AI 키 없는 서버의 전화 판단 | 서버 규칙 해석기의 최소 규칙(REQ-022) | 키가 없으면 AI가 없음 |

## 5. 열린 결정 (소유자 확인 필요)

| ID | 질문 | 상태 | 선택지 | 권장과 대가 | 관련 |
|---|---|---|---|---|---|
| OD-1 | 범위: 승인 중 문장 뜻 가르기(`chatApprovalCommandFor`)를 어디서 바꾸나 | 결정 대기(**run 시작 전 결정 필수**: (B)면 SPEC을 나눔) | (A) SRV-002에서 통화 중 지시와 함께(통화 중에 온 문장이 "지시"인지 "승인 답"인지를 한 분류기가 가름). 이 SPEC은 `chatCommandFor`·`reminderDraftFor`만 (B) 이 SPEC에서 셋 다(REQ 25를 넘으므로 INTENT-001(목적·알아보기)과 INTENT-002(명령·승인 낱말표)로 나눔) (C) 이 SPEC은 목적 판단·알아보기·`reminderDraftFor`만, `chatCommandFor`·`chatApprovalCommandFor`는 뒤로 | **(A)**. 승인 중 문장은 통화 중에만 오고, SRV-002의 통화 중 지시와 같은 문장을 놓고 "지시인가 승인 답인가"를 가려야 하므로 한 SPEC이 맞다. 40행 시험 표(`chat_approval_rules_test.dart`)와 돈 관문을 이번 SPEC의 새 경로와 섞지 않는다. 대가: 소유자 결정 "SRV-002에는 통화 중 지시·첨부 읽기만"을 글자 그대로 따르지 않음(승인 답은 통화 중 문장이라 그 범위로 봄). SRV-002 범위가 조금 커짐. (B)는 SPEC이 하나 늘고, (C)는 소유자 지적의 절반(카드 동작)이 남음 | REQ-006·010·011 |
| OD-2 | API 꼴 | 결정 대기 | (A) `/v1/intake`에 선택 필드(`history`·`pending`·`tasks`)와 응답 필드(`intent` 등)를 더하고, 알아보기는 새 경로 `POST /v1/lookup` (B) 새 경로 하나 `POST /v1/chat/turn`이 해석과 알아보기를 다 함 (C) `/v1/intake`가 `lookup`이면 그 자리에서 검색까지 함 | **(A)**. 목적 판단은 지금 해석과 같은 모델 호출 한 번에 끝나 전화 부탁의 지연이 늘지 않고(9초 첫 시도 그대로), 느린 검색(수 초~십수 초)은 따로 보내 앱이 그 사이 "알아보는 중" 줄을 보일 수 있다. 옛 앱은 새 필드를 무시한다. 대가: 알아보기 부탁은 요청이 둘(해석 + 검색). (B)는 옛 경로와 새 경로가 둘 다 남아 해석 코드가 갈림. (C)는 전화 부탁과 알아보기 부탁의 제한 시간을 한 경로가 함께 져야 함 | REQ-001·002·012 |
| OD-3 | 장소 후보와 카카오 장소 검색 | 결정 대기 | (A) 모델 웹 검색만. 후보 번호는 출처가 있을 때만 보이고, 번호 없는 후보의 [전화로 물어보기]는 지금의 장소 후보 흐름(카카오)으로 그 이름을 찾음 (B) 후보마다 카카오 장소 검색으로 번호·주소를 맞춰 보는 보조를 더함 (C) 장소 질문은 카카오만 쓰고 웹 검색은 장소가 아닌 질문만 | **(A)**. 소유자가 모델 웹 검색을 골랐고, 전화를 걸 때는 이미 카카오 흐름이 번호를 확인한다. 대가: 웹 문서의 번호가 오래됐을 수 있음(출처가 없는 번호는 빼고, 확인 카드에서 사용자가 봄). (B)는 후보 수만큼 카카오 호출이 늘고, 카카오 결과는 저장 금지(12 §4 R-4)라 답 블록 저장(OD-9)과 부딪힘. (C)는 "라미네이트 전문"처럼 지도에 없는 조건을 못 봄 | REQ-013·015 |
| OD-4 | 답을 구조화하는 방법 | 결정 대기 | (A) 두 단계: 검색 호출은 글과 제공자 인용만 받고, 검색 없는 정리 호출 한 번(`TextModel.completeJson`)이 REQ-013 꼴로 정리. 출처는 인용 메타데이터에서만 (B) 검색 호출 하나에서 JSON 글을 바로 받음 | **(A)**. Anthropic 문서는 인용과 구조화 출력(`output_config.format`)을 함께 쓰면 400 오류라고 적고(문서 인용 기준, 웹 검색 인용은 "늘 켜짐"이라 같은 제약으로 봄), Gemini의 구조화 출력 + 내장 도구는 Gemini 3·4의 미리 보기 기능이며, OpenAI 인용 주석은 글 위치(`start_index`·`end_index`)에 붙는다(`research.md` R2). 두 단계로 두면 세 제공자가 같은 꼴이 되고 출처 검사가 한 곳이다. 대가: 호출 하나(정리, 수 초 이하)와 그 토큰 비용이 늚 | REQ-013·014·018 |
| OD-5 | "근처" 알아보기의 위치 | 결정 대기 | (A) 나라·시간대만 보냄. "근처"이고 지역 이름이 없으면 "어느 동네에서 찾을까요?"를 되물음 (B) 기기 위치를 구 단위 지역 이름으로 바꿔 보냄 (C) 좌표를 보냄 | **(A)**. 검색 제공자에게 기기 위치를 보내지 않는다. 소유자 예문처럼 대부분 "마곡역"처럼 지역을 말한다. 대가: "근처 약국"은 한 번 되묻는다. (B)는 지역 이름을 얻을 길(카카오 좌표→행정구역)이 하나 더 필요 | REQ-017 |
| OD-6 | `lookup` 기본 경로와 비용 한도 | 결정 대기 | (A) `AI_ROUTE_LOOKUP`이 비면 `openai:${OPENAI_MODEL}`(Responses `web_search`), 하루 200회(서버 전체, 서울 날짜), 한 번 최대 검색 3회. 작업별 기본 모델은 `--live` 평가 뒤 소유자가 정함 (B) 기본 `anthropic:claude-haiku-5-5` (C) 키가 둘 이상이면 두 제공자를 차례로 | **(A)**. 지금 서버가 늘 가진 키가 OpenAI뿐이라(SRV-001 기본값) 따로 설정 없이 켜지고, 경로는 SRV-001 방식 그대로 바꿀 수 있다. 검색 단가는 세 제공자가 1,000회에 $10~$14로 비슷하다(R2). 하루 200회면 검색 단가만으로 하루 약 $2(알아보기마다 1회)~$6(3회)(OpenAI·Anthropic $10/1,000 기준). 여기에 검색 결과가 입력 토큰으로 청구된다(OpenAI "search content tokens billed at model rates", Anthropic "Search results count as input tokens"). 검색 1회의 결과 토큰 수는 문서에 없어 run 첫 확인과 소유자 `--live` 사용량(`usage`)으로 재고 progress에 적는다. 대가: 한국 지역 결과 품질을 모르고, **기본 모델 `gpt-4.1-mini`가 Responses `web_search`를 받는지 공식 문서로 확인하지 못했다**(R7-1). 소유자가 OD-6을 정할 때 이 미확인을 함께 보고, 안 되면 (B) 또는 다른 OpenAI 모델을 고른다 | REQ-014·021 |
| OD-7 | 확신도 기준 | 결정 대기 | (A) `call` 0.7 이상이면 전화 흐름, `lookup`·`answer` 0.6 이상이면 바로 알아보기, 그 밖은 고르기 칩. 이 값은 시작값이며 병합 전 소유자 `--live --task intent` 결과(plan §D.1)로 다시 정해 progress에 적는다 (B) 전화와 알아보기가 둘 다 그럴듯하면 서버가 늘 `unclear` + 고르기 칩 (C) 기준 없이 서버 `intent`만 따름 | **(A)**. 전화는 실제 상대에게 걸리므로 기준을 더 높게 두고, 알아보기는 틀려도 비용이 작다. 수치는 실제 모델 평가(REQ-025, plan §D.1)로 맞춘다. 대가: 애매한 "치과 확인해줘"는 한 번 고르게 됨 | REQ-003·004 |
| OD-8 | AI 키 없는 서버의 전화 판단 | 결정 대기 | (A) 가린 문장에 번호 자리표시가 있거나 '전화'·'연락'이 요청 동사꼴일 때만 `call`(확신도 0.7, 자동 진행 없음, 확인 카드만), 나머지는 솔직한 안내와 [전화로 맡기기] 칩. 키 있는 서버의 AI 실패도 같은 규칙이되 안내 문장이 다름(`fallback`) (B) 지금처럼 모든 문장을 전화 초안으로 (C) 키가 없으면 늘 고르기 칩 | **(A)**. 소유자 지적(모든 것이 전화로)을 키 없는 서버에서도 막고, 규칙은 동사꼴 하나로 최소다. 대가: 결정적 낱말 규칙이 서버에 하나 생김(AI가 없을 때만), 동사꼴이 아닌 전화 부탁("치과 예약 좀")은 칩을 한 번 눌러야 하고, "전화 좀 하지 마"처럼 부정이 뒤에 오는 문장은 `call`로 읽혀 확인 카드가 열림(걸리지는 않음) | REQ-022 |
| OD-9 | 답 블록 저장 | 결정 대기 | (A) 답 글·후보(이름·주소·번호)·출처(URL·제목)를 대화 기록 `lookupAnswer`로 저장(CHAT-004 규칙) (B) 답 글만 저장하고 후보·출처는 화면 메모리 (C) 저장하지 않음 | **(A)**. 다시 켰을 때 출처 없이 답만 남으면 답을 믿을 근거가 사라진다. 후보 번호는 업체의 공개 번호다. 대가: 기기 저장 크기가 답마다 조금 늘고, 웹은 암호화 없는 `localStorage`(CHAT-004 그대로) | REQ-024 |
| OD-10 | Gemini 검색 모델과 검색 추천 표시 | 결정 대기 | (A) 이번 SPEC은 OpenAI·Anthropic 검색 모델만 만든다. `AI_ROUTE_LOOKUP`에 `gemini:`가 있으면 서버가 시작 로그에 경고(값은 적지 않음)하고 그 항목을 뺀다. Gemini 검색은 검색 추천 표시를 갖추는 후속 SPEC에서 (B) Gemini 검색 모델도 만들고, 앱이 검색 추천 HTML 조각을 답 블록 아래 웹 보기로 그린다(새 의존 하나) (C) Gemini도 만들되 검색 추천은 보이지 않음 | **(A)**. Gemini 문서는 응답의 `search_suggestions`(HTML 조각)를 화면에 그리라고 하고 세부는 이용 약관에 둔다(R2). 대화 칸에 HTML 웹 보기를 넣는 일은 이 SPEC 범위에 비해 크다. 또 Gemini 문서의 예시가 Interactions API로 옮겨 가 지금 서버(`geminiText.ts`, `generateContent`)에서 같은 도구·근거 메타데이터를 쓰는지 이번 조사에서 확인하지 못했다. 대가: 소유자 결정 "세 제공자 가운데"에서 Gemini가 이번에는 빠짐(검색 단가도 $14/1,000으로 셋 중 가장 높음). (C)는 약관 위반 위험 | REQ-014·018 |

### 5.1 소유자 결정(2026-12-03, run 시작 전)

| ID | 결정 | 이 SPEC에 미치는 것 |
|---|---|---|
| OD-1 | (A) | 승인 중 문장 뜻 가르기는 SRV-002. `chatApprovalCommandFor`·`chat_approval.dart`와 `chatCommandFor`의 `_approval` 집합(승인 카드가 없을 때의 "승인해" 안내)은 그대로 둔다(REQ-009·010·011, AC-010) |
| OD-2 | (A) | `/v1/intake`에 intent·맥락, 알아보기는 `POST /v1/lookup` |
| OD-3 | (A) | 카카오 없이 모델 웹 검색만 |
| OD-4 | (A) | 검색 → 정리 두 단계 |
| OD-5 | (A) | 나라·시간대만, "근처"는 동네 되묻기 |
| OD-6 | (A) | 알아보기 기본 모델은 run 첫 확인에서 OpenAI 공식 문서로 Responses `web_search` 지원이 확인된 모델 가운데 가장 저렴한 것(`gpt-4.1-mini`가 그것이면 그것). 하루 200회, 한 번 검색 3회. `AI_ROUTE_LOOKUP`으로 바꿀 수 있음. 확인한 문서 URL과 모델 이름은 research에 적음 |
| OD-7 | (A) | 확신도 전화 0.7·알아보기 0.6, 병합 전 소유자 `--live`로 다시 정함 |
| OD-8 | (A) | AI 키 없는 서버는 번호 자리표시나 전화 동사꼴이 있을 때만 `call` |
| OD-9 | (A) | 답 블록은 `lookupAnswer`로 대화 기록에 저장 |
| OD-10 | (A) | Gemini 검색은 이번에 빼고 OpenAI·Anthropic만 |
| N-A | 코디네이터 권장 | AI가 다시 연 카운트다운은 "응 걸어"와 같은 길(`fromCommand: true`) |

## 6. 기획 원칙에서 달라지는 점

| 근거 | 지금 | 바뀜 |
|---|---|---|
| SPEC-INTAKE-001 | 해석은 "전화 초안"만 | 목적(`intent`)을 먼저 판단, 전화 초안은 `call`일 때 쓰임 |
| SPEC-CHAT-001 REQ-006·016 | 명령이 아니면 모두 해석 → 전화 흐름, 명령은 기기 낱말표 | 목적에 따라 전화·알아보기·알림·업무로 갈림, 명령은 정확한 몇 개만 기기에서(REQ-006) |
| SPEC-ROUTINE-001 REQ-017 / D10 | 알림 문장은 기기 규칙으로 판정 | 서버 `intent: reminder`(가린 문장만 서버로, 12 §5에서 소유자 확인됨), 규칙은 대체 경로 |
| 12 §2.14 SRV-002 | 대화형 해석·낱말표 대체·통화 중 지시·첨부 | 대화형 해석과 `chatCommandFor`·`reminderDraftFor` 대체는 이 SPEC, SRV-002는 통화 중 지시·승인 중 문장(OD-1 (A))·첨부 |
| 12 §2.16 WEB-001 | 검색·조사는 서버 원격 브라우저 | 짧은 알아보기는 모델 내장 웹 검색(이 SPEC), 페이지를 열어 읽는 조사·가격 비교·알림은 WEB-001 그대로 |

## 7. 위험

| ID | 위험 | 대응 |
|---|---|---|
| I-1 | AI가 전화 부탁을 알아보기로, 알아보기를 전화로 잘못 읽음 | 병합 전 소유자 실제 모델 평가(전화 오판 0건, plan §D.1), AI `start`는 카운트다운까지만(REQ-006), 확신도 기준과 고르기 칩(REQ-004, OD-7), 전화는 늘 확인 단계, 평가 세트 40행 이상(REQ-025) |
| I-2 | 명령을 서버로 보내 반응이 느려짐(카운트다운 취소 등) | 정확한 짧은 명령은 기기에서 먼저, 카운트다운은 서버 답을 기다리지 않고 멈춤(REQ-006) |
| I-3 | 검색 답의 사실 오류·오래된 번호 | 출처는 인용 메타데이터만(REQ-018), 출처 없는 번호 뺌, 의료·법률·금융 안내(REQ-019), 전화는 확인 카드에서 사용자가 봄 |
| I-4 | 검색어로 개인 정보가 나감 | 검색 호출은 `query` 한 문장뿐, 맥락·업무 안 보냄, `/v1/intake`가 `lookupQuery`의 `person` 상대 이름을 "그분"으로 바꾸거나 표지와 함께 버림, 앱은 표지가 오면 되묻고 지금 문장으로 대체하지 않음, `/v1/lookup`이 앱이 보낸 `personNames`를 검색 전에 가림, 요청 본문 시험(AC-017). **남은 위험**(0.1.5에서 넓힘): 열린 업무의 사람 상대가 아닌 사람의 이름(지난 말에만 나온 이름, 업무가 끝났거나 없는 사람, 문장에 직접 쓴 다른 사람)은 결정적 검사에 걸리지 않는다. 사용자가 그 이름을 문장에 쓰면 해석 호출로 같은 제공자에게 이미 가지만, 검색 호출에서는 제공자의 웹 검색어로도 나갈 수 있다. 지시문과 `--live` 평가(이름이 든 알아보기 행)로만 본다 |
| I-5 | 웹 페이지 속 지시(프롬프트 주입) | 필드 제한·열거값·자동 실행 없음(REQ-020), 평가 행 |
| I-6 | 검색 비용이 커짐 | 하루 한도는 시작한 알아보기 수(끊겨도 셈)·한 번 3회(REQ-021), 로그로 수를 봄 |
| I-12 | 끊긴 알아보기의 비용을 모름 | 제공자는 이미 돈 검색을 청구할 수 있고 끊긴 호출은 사용량을 돌려주지 않음. 검색 수를 최대 3으로 추정해 기록하고, 실제 청구는 제공자 콘솔로만 확인됨(소유자) |
| I-7 | 제공자 API 꼴이 바뀜(문서가 자주 바뀜, R2에 새 모델 이름) | 검색 모델 셋을 가짜로 계약 시험, 기록된 응답, 실패 종류는 `schema_mismatch`로 다음 제공자 |
| I-8 | 한국 지역 결과 품질을 모름 | `--live` 평가로 제공자별 맞은 수를 소유자가 봄(OD-6), 품질이 낮으면 경로만 바꿈 |
| I-9 | 지우는 낱말 규칙의 시험 표가 넓어 회귀를 가림 | 바뀌는 시험을 plan §B.6에 이름으로 적고, 시험 표의 문장을 평가 세트로 옮김 |
| I-10 | 서버 병합 때 소유자 개발 서버 재시작으로 통화가 끊김(D-11) | 통화 없는 때 병합, 소유자에게 미리 알림 |
| I-11 | 제공자 표시 약관(인용 링크, Gemini 검색 추천)을 놓침 | 출처 링크는 답 바로 아래(REQ-018), Gemini는 OD-10 (A)로 이번에 빼고, 약관 세부는 소유자가 출시 전 확인(research R7) |

## 8. 추적성

| REQ | AC | 마일스톤 | 비고 |
|---|---|---|---|
| REQ-001·002 | AC-001·002 | M1 | 해석 입력·목적 필드 |
| REQ-003·004 | AC-003·004 | M3·M4 | 전화 갈래, 고르기 칩 |
| REQ-005 | AC-005 | M1·M4 | 반복 알림 |
| REQ-006 | AC-006 | M3·M4 | 카드 동작, 정확한 명령 |
| REQ-007·008 | AC-007·008 | M4 | 업무 바꾸기, 잡담 |
| REQ-009·010·011 | AC-009·010·011 | M3·M4·M6 | 대체 경로, 지우기, 돈 관문 |
| REQ-012~016 | AC-012~016 | M2·M5 | 알아보기 |
| REQ-017~021 | AC-017~021 | M2 | 안전·개인 정보·한도 |
| REQ-022·023 | AC-022·023 | M1·M5 | 키 없는 서버, 기능 목록 |
| REQ-024 | AC-024 | M3·M5 | 답 블록, 저장 |
| REQ-025 | AC-025 | M1·M2·M6 | 평가 세트 |
| (전체) | plan §D 완료 확인 | M6 | 연습 서버 + 웹 검토(D-11) |
