---
id: SPEC-SRV-001
title: "서버 고도화 1단계 — 모델 계층, 중복 없는 생성, 해석·승인·개체·실패 이유"
version: "0.1.5"
status: completed
created: 2026-12-01
updated: 2026-12-02
author: jason
priority: High
phase: "v0.9.0 target"
module: "server/src (brain, domain, http, services, providers), server/eval, packages/kolbi_core, app/lib/features/assistant, app/lib/features/calls, app/lib/features/places, app/lib/shell"
lifecycle: spec-anchored
tags: "server, ai-first, model-layer, openai, anthropic, gemini, idempotency, intake, approval, entities, failure-code, config-features, eval, flutter"
tier: L
depends_on: [SPEC-CHAT-005]
related_specs: [SPEC-CHAT-002, SPEC-CHAT-005, SPEC-AUTOPILOT-001, SPEC-PLACE-001, SPEC-INTAKE-001, SPEC-APPROVAL-001, SPEC-OUTCOME-001, SPEC-ARCH-001, SPEC-SCHED-001, SPEC-SRV-002]
---

# SPEC-SRV-001: 서버 고도화 1단계 — 모델 계층, 중복 없는 생성, 해석·승인·개체·실패 이유

## HISTORY

| 버전 | 날짜 | 작성 | 변경 |
|------|------|------|------|
| 0.1.0 | 2026-12-01 | jason (manager-spec) | 처음 작성. 근거: `docs/product/12_IMPLEMENTATION_PLAN.md` §1.2(AI 우선 원칙과 "AI로 옮길 직접 구현 규칙" 표, 2026-12-01 소유자 결정), §2.10, §4 R-21, §5, `10_PRODUCT_PLAN.md` P-9, 서버 검토(12 §2.10에 반영된 내용). base `3e75e5c`(main, CHAT-005 completed). 요구사항 25개, 인수 기준 25개, 열린 결정 9개(모두 권장 기본값을 적고 소유자 결정 대기). 새 의존 패키지 없음(세 제공자 모두 `fetch`) |
| 0.1.1 | 2026-12-01 | jason (manager-spec) | 소유자 결정 반영(2026-12-01): OD-1~OD-9 모두 권장값으로 결정. OD-1 (B) 돈 종류(`payment`·`fee`·`contract`) 승인은 버튼만, 말 승인 안내 줄 "돈이 걸린 승인은 [승인] 버튼으로 확정해 주세요"(CHAT-002 OD-1 (C)를 좁힘). OD-2 (A)·OD-3 (B)·OD-4 (A)·OD-5 (A)·OD-6 (A)·OD-7 (A)·OD-8 (A)·OD-9 (A). §5 표를 결정됨으로 바꾸고 REQ-008·012·017·019, §6 표, AC-008·017·019의 "권장값/결정 대기" 표현을 결정값으로 고침 |
| 0.1.2 | 2026-12-01 | jason (manager-spec) | plan-audit 1회차(`.moai/reports/plan-audit/SPEC-SRV-001-review-1.md`, FAIL 0.79) 반영. M1: 기존 시험 변경표를 코드 대조로 다시 씀(plan §D, 서버 스물한 행(바뀜 14)·kolbi_core 여섯 행·앱 열 행), 해석 새 필드는 해석기가 값이 있을 때만 내고 기본값은 서비스가 채움, 작업 이름을 로그 `op`와 같게(`summarize`). M2: 승인 인자를 필드마다 따로 관대하게 읽음(REQ-015, AC-015 (f)(g)). M3: `callAtRequested` 신호, `PlaceSearchStart`로 걸 시각 전달과 장소 직접 고르기 뒤 확인 카드, 걸 시각이 모든 자동 시작보다 앞섬(REQ-009·011·012). M4: 키 찾기와 만들기를 한 동기 구간에, 자동 시작은 저장을 끝까지 쓴 뒤 발신(REQ-004·008, AC-004). S1~S12와 N1~N8·N10~N12 반영(검사 차례·지문 기준, KAT 순서와 `dial_failed`, `failureCode`는 `failed`에만, 막힌 자동 시작의 계획 교체, 모르는 `kind`는 버튼만, 시뮬레이터 승인 세부, 새 서버의 문장 규칙 건너뛰기, 재전송의 같은 요청 객체, 조건 화면 표시, `brain` 뜻 유지와 `intakeRoute`, 확인 서버의 환경 비우기, 머리 정보 시험과 가짜 저장소, 예시 구간·행 수·평가 실행기 위치·금액 경계). N9(OD-1을 `amountWon`까지 넓히기)는 바꾸지 않고 소유자 확인 사항으로 남김 |
| 0.1.3 | 2026-12-01 | jason (manager-spec) | plan-audit 2회차(`.moai/reports/plan-audit/SPEC-SRV-001-review-2.md`, PASS 0.87)의 권고 반영. S-1: 해석 프롬프트의 `callAt` 규칙 문장 고정(이 전화를 걸 때만, 부탁할 일의 시각은 null, design §2.3), 평가 세트 두 방향 행과 오탐·놓침 따로 채점(design §9), AC-009·AC-024 행. S-2: 터널 점검 단서가 KAT `answered`/`in-progress` 알림에 기댄다는 의존을 적고(design §8.2, research R9·R11), 받지 않은 `completed`+미디어 없음은 터널 단서를 남긴 안전한 문장 `DIAL_UNCONFIRMED`로 끝냄(AC-022 (d), plan §D.1), 실제 통화 확인 항목(plan R2·R13, §5 소유자 확인 사항). S-3: 금액 경계 규칙에 앞 글자 `.`·`천`·`백`·`억`과 "꼴 바로 뒤가 `원`/`won`"을 더해 뒤 단위·소수점·금액 아닌 숫자를 막음(design §4.3, node로 확인), AC-015 행. S-4: 시뮬레이터 요금제 승인을 월 청구액 44,000원(`contract`, 44000)으로(design §8.3, AC-015). S-5: plan §D.2에 `autopilot_test.dart:520-528` 행과 정지 규칙. S-6: plan §D.1 "계획 중 취소" 행 정정(`flush` 전 취소라 그대로 통과, 강한 단언 유지), design §7, AC-008 행. N-1 `callService.ts:616`→`:612`, N-2 plan §E 번호 차례, N-3 키·지문을 빼야 할 출구 여덟(design §2.2, AC-004), N-4 `flush`와 `dialing` 저장 사이 창(design §2.2, plan R11), N-5 앱은 `intakeRoute`를 읽지 않음, N-6·N-7·N-8. REQ 25 / AC 25 그대로 |
| 0.1.4 | 2026-12-02 | jason (manager-docs) | sync. 상태 in-progress → implemented. run 결과: AC 25/25 PASS(`progress.md` §E.2 AC 결과표·§E.3). 서버 vitest 648 통과(37 파일, 기준 469), `tsc --noEmit` exit 0, `npm run eval -- --offline` exit 0(해석 13/15는 일부러 넣은 `callAt` 오탐 1·놓침 1, 나머지 만점), 앱 `flutter test` +458(기준 +441), `flutter analyze` 기준선 info 1건만(`test/support/fakes.dart:67:5`), `kolbi_core` +320(기준 +324, 지운 규칙 표 행이 빠짐)·`dart analyze` 문제 없음, `kolbi_ui` +95(기준 +92, 웹 검토 수정의 시험 더함). 의존: pubspec 변경 없음, `server/package.json`은 `eval` 스크립트 줄만, 새 패키지 없음(세 제공자 모두 `fetch`). 로그 호출의 키 기록 grep 0건. 커밋: `b643add` M1, `46c5e6d` M2, `e7c0c8d` M3, `b6b63d5` M4, `b43b36e` M5, `093c17f` M6, `7eb562a` run 증거, `a0db2fb` 웹 검토 수정(사용자 말풍선 칩), `3d60b6c` 그 기록. 계획과 다르게 한 점 10개(`progress.md` §E.2 "계획과 다른 점"): `openaiBrain.test.ts` `:281`도 고침, M5 커밋에 앱 파일 둘(커밋 전 검사 때문), plan에 없는 파일(`seoulTime.ts`, 시험 파일 이름, `chat_entries.dart`·`chat_bubble.dart`·`chat_thread.dart`), 고치지 않아도 통과한 기존 시험, `/v1/config`를 모를 때도 `judgeFirst`를 보냄, `chat_countdown_test.dart`의 관련성 행, 확인 카드 요청을 `newCallRequestFor`로, 고친 Dart 파일만 서식, 평가 `approval`은 eval 전용 프롬프트, 텍스트 모델의 선택 `onUsage`. 소유자 웹 검토(2026-12-02, AI 키 없는 연습 서버, Chrome 1456×839, 오케스트레이터 확인): 통화 중 승인 "1인당 예약금 1만 원을 결제할까요?"의 첫 칩 "1만 원까지만", 글로 쓴 "승인"에 "돈이 걸린 승인은 [승인] 버튼으로 확정해 주세요"로 답하고 승인하지 않음, 끝 번호 0486 업무 카드 "실패 · 통화 중"·"상대가 통화 중이었어요"·[다시 걸기], 연습 요약은 키가 없어 "자동 요약(검증되지 않음)" 그대로. 사용자 말풍선의 번호 칩이 Periwinkle 위 Periwinkle로 보이지 않던 문제는 `a0db2fb`에서 말풍선 글자색과 밑줄의 글 안 칩으로 고치고 다시 확인함(누를 곳은 글자 높이, 글 흐름을 위해 받아들인 맞바꿈, 도우미 말풍선 칩은 48px 그대로). 소유자는 "확인했어", 바꿀 것 없음. 알려진 한계(병합 뒤 실제 통화에서 소유자 확인): KAT `answered`/`in-progress` 알림, 미디어 소켓 시점, `task.id`로 하는 KAT 중복 차단, 받지 않은 통화의 터널 문장, `--live` 평가로 `callAt` 오탐과 작업별 기본 모델(OD-2), 설정을 모를 때 보내는 `judgeFirst`(추가 호출 3초 이하), 커버리지 수치 없음(커버리지 패키지 없음). 요구사항·인수 기준 본문은 바꾸지 않음 |
| 0.1.5 | 2026-12-02 | jason (orchestrator) | sync 감사 1차 PASS-with-debt(조화 평균 0.887, 반드시 고칠 것 없음, 기본 체크아웃 `.moai/reports/sync-audit/SPEC-SRV-001-audit-1.md`). S1(서버 정보를 모를 때 걸 시각 신호가 무시되어 자동 발신) `c638e8b`에서 고침, N1(`원` 경계)·N2·N4 처리, N3은 기록. 서버 660·앱 460 통과. 상태 implemented → completed. 요구사항·AC 그대로 |

## 1. 배경과 목적

서버는 지금 한 줄 부탁 해석·계획·요약을 OpenAI 한 곳(`server/src/brain/openaiBrain.ts:212-252`, `gpt-4.1-mini` 기본 `server/src/config.ts:32`)에 맡기고, 키가 없거나 실패하면 규칙 해석기(`heuristicBrain.ts:22-85`)로 내려간다. 모델은 하나이고 작업마다 고를 수 없다(`brain/types.ts:4-13`, `name: "openai" | "heuristic"`).

앱 쪽에는 서버가 주지 않는 값을 메우려고 직접 만든 규칙이 쌓였다: 승인 질문의 금액 읽기(`packages/kolbi_core/lib/src/chat/chat_approval.dart:192-290`), 장소 자동 고르기의 지역 낱말·관련성 규칙(`autopilot.dart:82-196`), 연습 서버 판정(`autopilot.dart:50-51`). 대화의 자유 글 칩은 서버의 개체 구간을 기다리며 비어 있다(`app/lib/shell/chat_cards.dart:315-322`).

서버에도 구멍이 있다. 같은 부탁을 다시 보내면 업무가 두 번 만들어질 수 있어 앱은 응답이 없을 때 "전화가 걸렸을 수도 있어요"라고만 말한다(`app/lib/features/calls/presentation/chat/chat_call_start.dart:13`, `:43-50`). 통화 에이전트는 오늘 날짜를 모르고(`server/src/brain/prompts.ts:13-56`), 조건은 부탁할 일 끝에 붙은 글로만 간다(`intake_models.dart:101-103`). 실패 이유는 한국어 문장(`task.error`)뿐이라 앱이 구분하지 못하고, 실제 전화 제공자에서는 통화 중·안 받음이 미디어 문제 문장으로 바뀔 수 있다(`server/src/providers/kat/katProvider.ts:258-266`, `research.md` R-9).

소유자 원칙(2026-12-01, 12 §1.2 원문): "AI 모델(Open AI, Claude, Google 등)을 사용하여 필요한 task 수행(의도확인, 엔티티 추출, 이미지/사진 확인 등)하고 최대한 AI가 잘하는 건 AI 모델을 사용하여 서비스 구성. 불필요한 복잡한 기능을 직접 구현하는 건 지양할 것", "기존 구현된 기능도 AI 모델로 대체 가능한 건 대체할 것".

### 1.1 이 SPEC이 하는 일

- 제공자에 묶이지 않는 모델 계층: 작업(해석·계획·요약·개체 추출·장소 관련성)마다 OpenAI·Anthropic Claude·Google Gemini 가운데 모델을 설정으로 고르고, 작업마다 제한 시간과 대신 쓸 제공자를 둔다. 규칙 해석기는 모든 제공자가 실패하거나 키가 없을 때와 가짜만 쓰는 시험에서만 쓴다. 통화 모델은 지금처럼 OpenAI 실시간 모델이다.
- `POST /v1/tasks`의 `Idempotency-Key`(24시간, 재시작 뒤에도 유지)와 앱의 같은 키 한 번 다시 보내기.
- 통화 에이전트 지시문의 오늘 날짜·시각(서울)과 따로 받는 `conditions`.
- 해석 응답의 `targetKind`·`placeQuerySource`·`nearby`·`callAt`·`callAtRequested`·`entities`와 앱의 사용: 사람 상대이고 번호가 없으면 장소 검색 대신 번호를 묻기, 걸 시각을 말했으면(서버가 읽지 못했어도) 어떤 경로로도 자동으로 걸지 않고 안내.
- 장소 첫 결과의 관련성을 서버 AI가 판단하고, 앱의 지역 낱말·관련성 규칙을 지움.
- 승인 도구 인자 `kind`·`amountWon`·`options`(서버 검사), 앱의 금액 칩과 조건 칩, 돈 종류의 말 승인 제한(OD-1 (B) 결정).
- 개체 구간: 해석 글·결과 요약·통화 글 줄의 전화번호·시각·금액 구간을 서버가 붙이고, 앱의 `chatEntitySourceProvider`가 그것만 칩으로 그림.
- `/v1/config`의 `mode`·`features`, 업무의 `failureCode`와 앱의 실패 이유 줄.
- 자동 진행의 빠른 계획(OD-4 (A) 결정).
- 작업별 작은 평가 세트(기록된 응답으로 오프라인 실행)와 소유자가 실제 제공자로 돌리는 스크립트.

## 2. 범위

- **서버**: `server/src/brain/`(모델 계층·제공자 셋·경로 설정·AI 해석기), `domain/`(개체 구간, 승인 세부 검사, 같은 요청 판별, 서울 시각), `http/`(`/v1/config`, `POST /v1/tasks`, `/v1/intake`, `/v1/places/search` 더하기), `services/callService.ts`, `providers/`(승인 도구 인자, 실패 코드, KAT 상태 순서, 시뮬레이터 실패 번호), `config.ts`, `container.ts`, `server/eval/`, 평가 실행기 `server/src/brain/models/evalCli.ts`, `domain/scenario.ts`(시뮬레이터 승인 세부).
- **kolbi_core**: 모델(`ServerInfo`·`CallTask`·`ApprovalRequest`·`CallOutcome`·`TranscriptEntry`·`IntakeResult`·`PlaceSearchResult`·`NewCallRequest`), `ApiClient`의 머리 정보, 저장소의 키·조건·관련성 요청, `autopilot.dart`·`chat_approval.dart`·`chat_layout.dart`·`place_intent.dart`.
- **app**: 대화 출입구(`chat_call_start.dart`)의 같은 키 다시 보내기, 비서 해석 분기(`assistant_screen.dart`), 장소 후보 카드 자동 고르기와 걸 시각이 있을 때의 확인 카드, 승인 카드의 금액·조건 칩, 업무 카드의 실패 이유, 개체 원천(`chat_cards.dart`), 계획 카드 시작, 업무 목적을 보이는 화면 넷의 조건 표시.

### 2.1 제외 범위 (Out of Scope)

- 정한 시각에 거는 전화와 예약 실행, 기기 연락처(SPEC-SCHED-001). 이 SPEC은 `callAt`·`targetKind`를 돌려주고 앱이 안전한 쪽으로만 쓴다.
- 대화 맥락 해석(`intent`·`edits`), 통화 중 지시 `POST /v1/tasks/:id/guidance`, 첨부 올리기·이미지 읽기, 대화 명령·승인 문장·반복 알림 낱말표 대체(SPEC-SRV-002, 12 §1.2 표의 SRV-002 행).
- 계정·푸시·사용자별 저장소(Phase 0), 카드 번호 서버 가림(12 §5 "미룸, 소유자 결정 대기"), 응답 조각 흘려보내기(stream delta).
- 통화 모델 제공자 바꾸기. 통화는 OpenAI 실시간(`OPENAI_REALTIME_MODEL`, `container.ts:58-62`)과 받아쓰기 모델(`realtimeBridge.ts:168`) 그대로다.
- 작업별 기본 모델 확정. 평가 세트를 소유자가 돌린 뒤 정한다(OD-2 (A) 결정). 그 전에는 모든 작업이 지금 값(`OPENAI_MODEL`)이다.

### 2.2 지키는 것 (바꾸지 않는 범위)

- 결정적으로 남기는 관문(12 §1.2): 번호 가리기와 규칙으로 찾는 사용자 번호(`intake.ts:31`, `:44`, `callService.ts:277-281`), 승인 의견 정리(`approvalComment.ts:19`), 서버의 돈·약정 승인과 만료 = 거절, 말 승인 관문 `spokenApproveGate`(`chat_approval.dart:179-190`), 5초 카운트다운(`autopilot.dart:27`), 자동 걸기 조건 `autoDialReady`(`autopilot.dart:63-80`), 대화의 하나뿐인 출입구(`.create(`는 `presentation/chat/` 안에서 `chat_call_start.dart`에만, `app/test/chat_test.dart:806-816`), 대화 기록의 저장 가리기(`chat_retention.dart:45`, `:98`).
- `/v1` 경로·응답의 기존 필드와 WebSocket 스냅숏 병합 규칙(에픽 D-1). 모든 변경은 더하기다.

## 3. 요구사항 (EARS)

줄 번호는 모두 base `3e75e5c` 기준이다(`research.md`). 필드 모양과 예시는 `design.md`가 기준이다.

### 3.1 모델 계층

- **REQ-001** [Ubiquitous] 서버는 글 작업 다섯(`intake`·`plan`·`summarize`·`entities`·`relevance`)을 하나의 모델 계층(`TextModel` 포트와 `ModelRouter`)으로 실행해야 하며(**shall**), 작업마다 설정 키 `AI_ROUTE_<TASK>`(`AI_ROUTE_INTAKE`·`_PLAN`·`_SUMMARIZE`·`_ENTITIES`·`_RELEVANCE`, 값 예 `openai:gpt-4.1-mini,anthropic:<모델>`)로 첫 제공자와 대신 쓸 제공자 차례를 정한다. 작업 이름은 설정 키 꼬리·로그의 `op`·평가 `--task` 값에 똑같이 쓴다(지금 로그 `op` 값 `intake`·`plan`·`summarize`를 그대로 이어 씀, `openaiBrain.test.ts:106`·`:143`·`:189`·`:247`·`:497`). 제공자는 `openai`·`anthropic`·`gemini` 셋이고 키는 `OPENAI_API_KEY`·`ANTHROPIC_API_KEY`·`GEMINI_API_KEY`(이름만, 값은 기록·응답·로그에 나오지 않음)이며, 키가 없는 제공자는 경로에서 빠진다. `AI_ROUTE_<TASK>`가 없으면 그 작업은 `openai:${OPENAI_MODEL}`이다(지금과 같은 동작, OD-2 (A) 결정). 세 제공자 모두 새 SDK 없이 `fetch`로 부른다(OD-8 (A) 결정). `CallBrain`(`brain/types.ts:4-13`)은 계층 위의 얇은 겉면으로 남고 `name`은 `"ai" | "openai" | "heuristic"`이 된다.
- **REQ-002** [Event-driven] **When** 한 제공자의 호출이 제한 시간·HTTP 오류·JSON 아님·스키마 불일치·빈 내용·네트워크 오류로 실패하면, 계층은 그 작업의 다음 제공자로 넘어가야 하며(**shall**), 작업마다 시도 하나의 제한 시간과 전체 예산(해석은 앱의 20초 요청 제한 아래인 15초, `openaiBrain.ts:97-98`)을 지킨다. 모든 제공자가 실패하거나 쓸 제공자가 없으면 해석·계획·요약은 규칙 해석기로, 개체·관련성은 "없음"(구간 없음, `unknown`)으로 끝난다. 로그에는 작업(`op`)·제공자·모델·실패 종류·HTTP 상태만 남기고 요청 글·응답 글·키는 남기지 않는다(`openaiBrain.ts:109-110`, `:210-211`의 규칙 그대로). 마지막 실패 로그는 지금 모양(`{op, reason[, status][, taskId]}`, "LLM call failed, using heuristic fallback")을 그대로 쓰고 제공자·모델 필드를 더하지 않는다(`openaiBrain.test.ts:174`·`:247`·`:258`·`:344`·`:363`이 `toEqual`로 봄).
- **REQ-003** [Ubiquitous] 실시간 통화 모델은 이 SPEC에서 OpenAI 실시간 모델 그대로여야 하며(**shall**)(`realtimeBridge.ts:269-284`), 실제 전화 설정의 `OPENAI_API_KEY` 필수 조건(`config.ts:65-78`)도 그대로다. `/v1/config`의 `brain`은 뜻을 바꾸지 않는다: 해석 작업에 쓸 AI 제공자가 하나라도 있으면 지금처럼 `"openai"`("AI를 씀"의 옛 값 이름, 옛 앱 설정 화면 `settings_screen.dart:84`가 이 값만 "AI 계획"으로 읽음), 없으면 `"heuristic"`이다. 실제로 쓰는 경로는 새 필드 `intakeRoute`(`"provider:model"` 문자열 목록, 해석 경로 차례 그대로, 없으면 빈 목록)로 따로 알린다.

### 3.2 업무 만들기

- **REQ-004** [Event-driven] **When** `POST /v1/tasks`가 `Idempotency-Key` 머리 정보(보이는 ASCII 1~128자)를 받으면, 서버는 같은 키로 24시간 안에 만든 업무가 있고 요청 지문이 같으면 새 업무를 만들지 않고 그 업무의 지금 스냅숏을 200과 `Idempotent-Replayed: true`로 돌려줘야 하며(**shall**), 지문이 다르면 422 `idempotency_key_reused`로 거절한다. 검사 차례는 하나로 고정한다: (1) 종료 중 503 (2) 키 꼴 400 `invalid_idempotency_key` (3) 본문 검사 400(지금 `CreateTaskBody`) (4) 같은 키 찾기 → 200 재생 또는 422 (5) 지금의 번호 규칙과 만들기(`callService.ts:240-264`) → 201. 지문은 zod를 거친 본문(다듬기·기본값을 채운 뒤, `conditions` 꼬리 떼기 전)을 키 순서로 정렬한 JSON의 SHA-256이며 `node:crypto.createHash`로 동기 계산한다. (4)와 (5)의 업무 만들기는 `await` 없는 한 동기 구간에서 해서 같은 키로 동시에 온 두 요청이 업무 둘을 만들 수 없게 한다. 키와 지문은 업무에 저장되어(`DATA_FILE`) 서버를 다시 켜도 남고, 24시간이 지난 키는 다시 쓸 수 있다(OD-5 (A) 결정). 키가 있든 없든 자동 시작 업무는 저장을 끝까지 쓴 뒤(`store.flush()`를 기다림)에만 발신하고, 저장이 실패하면 걸지 않고 `autoStartBlocked`(`store_unavailable`)로 남긴다(REQ-008). 키가 없는 요청은 지금과 같다(`app.ts:192-197`). KAT 쪽 중복 방지는 지금처럼 `task.id`를 쓴다(`katProvider.ts:136-139`).
- **REQ-005** [Event-driven] **When** 서버가 `features`에 `idempotency`를 알리고 대화 출입구(`startCallFromChat`) 또는 계획 카드의 [이대로 시작]이 업무를 만들 때 네트워크 오류(응답 없음·20초 제한, `api_client.dart:66-74`)를 받으면, 앱은 처음 만든 `NewCallRequest` 객체(같은 키·같은 본문)를 딱 한 번 다시 보내야 하며(**shall**), 요청을 다시 만들지 않는다(설정이 그사이 바뀌어도 지문이 같게). 다시 보낸 것이 성공하면 처음부터 성공한 것과 똑같이 끝낸다. 다시 보낸 것도 네트워크 오류면 대화는 지금처럼 "전화가 걸렸을 수도 있어요" 줄과 목록 한 번 읽기로, 계획 카드는 지금처럼 "서버에 연결할 수 없어요…" 스낵바(`plan_card_test.dart:249-256`)로 끝낸다. 422 `idempotency_key_reused`를 받으면 다시 보내지 않고 "같은 시작 요청이 이미 처리됐어요. 업무 탭에서 확인해 주세요"를 보인다(대화는 비서 줄, 계획 카드는 스낵바). 다시 보내기도 같은 20초 제한을 쓴다. 키는 시작 누름 한 번마다 새로 만든 UUID v4다. `idempotency`가 없는 서버에는 키를 보내지 않고 다시 보내지도 않는다(지금 동작 그대로). `.create(` 출입구 규칙은 그대로다.
- **REQ-006** [Ubiquitous] `CreateTaskBody`는 선택 필드 `conditions`(문자열 0~5개, 각 1~200자)를 받아야 하며(**shall**), 서버는 그것을 업무에 저장하고 계획 입력과 통화 지시문의 "Conditions" 칸에 넣는다. 앱은 `NewCallRequest`에 조건 목록을 따로 실어 보내되(조건이 있을 때만 키를 실음) `goal`은 지금처럼 끝에 `\n조건: a / b`를 붙여 보낸다(`goalWithConditions`). 서버는 `conditions`가 있고 `goal`이 정확히 그 꼴로 끝나면 그 꼬리를 떼어 저장한다. 옛 서버는 모르는 필드를 버리므로(zod 객체 기본) 조건은 `goal` 안에 남아 지금처럼 동작하고, 옛 앱의 조건 붙은 `goal`도 그대로 동작한다. 꼬리를 뗀 업무에서도 조건이 사라지지 않도록 앱은 업무의 목적을 보이는 곳(`call_detail_screen.dart:451`, `live_call_screen.dart:251`, `call_task_tile.dart:55`, 다시 걸기 `new_call_screen.dart:30`)에서 `CallTask.displayGoal`(= `goalWithConditions(goal, conditions)`)을 쓴다.
- **REQ-007** [Ubiquitous] 서버는 통화 지시문(`buildAgentInstructions`)에 "Today" 칸(지시문을 만드는 때의 서울 날짜·요일·시각, 예 "2026-12-01 (Tue) 14:05, Asia/Seoul")을, 계획과 해석 입력에 `now`(오프셋이 있는 ISO)와 `timezone: "Asia/Seoul"`을 넣어야 한다(**shall**). 시각은 주입할 수 있는 시계로 계산해 시험이 고정된 때를 쓴다(`buildAgentInstructions(task, now)`, 해석기 옵션 `clock`).
- **REQ-008** [Event-driven] **When** 자동 시작 업무(`autoStart: true`)가 만들어지면, 서버는 빠른 계획 방식(OD-4 (A) 결정)으로 통화를 시작해야 한다(**shall**): 규칙 계획(`HeuristicBrain.createPlan`, 지금의 실패 대체와 같은 틀)을 바로 넣어 `awaiting_approval`을 거치고, 저장을 끝까지 쓴 뒤(REQ-004) 지금의 자동 시작 길(`callService.ts:391-435`, 같은 확인 차례)로 건다. AI 계획은 뒤에서 만들어, 업무가 `dialing`·`ringing`이거나 자동 시작이 막혀 `awaiting_approval`에 남아 있고(`autoStartBlocked`) 아직 통화 지시문을 만들지 않았으면 `plan`의 `steps`·`questionsToAsk`·`approvalPoints`·`fallback`만 바꾼다(`openingLine`은 자동 시작 틀 그대로, OD-7 of INTAKE). 통화 지시문은 미디어가 연결될 때 그때의 업무로 만들어지므로(`callService.ts:490`, `realtimeBridge.ts:77`) 울리는 동안 끝난 AI 계획은 통화에 쓰인다(KAT가 미디어 소켓을 받은 뒤 연다는 가정, `research.md` R11 미확인). 직접 확인 업무(`autoStart` 없음)는 지금처럼 AI 계획을 기다린다.

### 3.3 해석

- **REQ-009** [Ubiquitous] `POST /v1/intake` 응답은 필드 `targetKind`(`business`·`person`·`unknown`), `placeQuerySource`(`llm`·`rule`, `placeQuery`가 null이면 null), `nearby`(불), `callAt`(오프셋이 있는 ISO 또는 null), `callAtRequested`(불), `entities`(REQ-018)를 늘 더해야 하며(**shall**), 기본값(`unknown`·false·null·false·빈 목록)은 서비스(`CallService.draftIntake`)가 채운다. 해석기(`AiBrain`·`HeuristicBrain`)는 모델이 올바른 값을 준 필드만 돌려주고 없거나 틀린 필드는 내지 않는다(지금 `placeQuery` 방식, `openaiBrain.test.ts:511-530`). `callAt`은 사용자가 "언제 걸지"를 말했을 때만이다("내일 오전 10시에 엄마한테 전화해 줘"는 `callAt`, "내일 10시 예약해 줘"의 10시는 부탁할 일의 시각이라 `goal`에 남음). 모델이 `callAt`에 비지 않은 문자열을 주면 서버는 그 값을 읽지 못해도 `callAtRequested: true`로 하고, `callAt`은 지금보다 1분 이상 뒤이고 366일 안이며 오프셋이 있는 것만 남기고 나머지는 null로 한다(지난 시각·꼴이 틀린 시각도 `callAtRequested`는 참). 규칙 해석기 경로는 `targetKind: "unknown"`, `nearby: false`, `callAt: null`, `callAtRequested: false`, `placeQuerySource: "rule"`(규칙 검색어가 있을 때)이다.
- **REQ-010** [State-driven] **While** 해석이 AI 모델에서 왔으면(`source: "llm"`), 서버는 모델의 `placeQuery`를 정리한 값(`cleanPlaceQuery`)만 써야 하며(**shall**) 비면 null로 두고, 문장 규칙 `placeQueryFor`(`placeQuery.ts:116`, 사용처 `callService.ts:303`)는 규칙 해석기 경로에서만 쓴다(12 §1.2 표). 앱의 문장 규칙(`place_intent.dart:183`, `:234-238`)은 옛 서버용으로만 남는다: 해석 응답에 `placeQuerySource` 키가 있으면(새 서버) `placeSearchStartFor`는 서버 검색어 → 이름까지만 쓰고 문장 규칙을 건너뛰며, 둘 다 없으면 장소 찾기 대신 확인 카드를 연다(null). 앱은 서버가 `nearby`를 주면 자기 규칙(`place_intent.dart:169-180`) 대신 그 값을 쓴다.
- **REQ-011** [Event-driven] **When** 서버가 `features`에 `intake_target`을 알리고 해석 결과가 `targetKind: "person"`이며 번호가 없고 막힌 번호도 아니면, 앱은 장소 찾기(`placeSearchStartFor`, `assistant_screen.dart:675`)를 열지 않고 비서 줄 "{이름}의 전화번호를 알려 주세요"(이름이 없으면 "전화할 분의 번호를 알려 주세요")와 번호 칸이 비어 있고 포커스가 간 확인 카드를 열어야 한다(**shall**). 같은 결과에 걸 시각 신호(REQ-012)도 있으면 같은 확인 카드에 REQ-012 안내 줄을 먼저, 번호 묻는 줄을 그 뒤에 보인다(화면은 확인 카드 하나). 기기 연락처 찾기는 SCHED-001이다.
- **REQ-012** [Event-driven] **When** 서버가 `intake_target`을 알리고 해석 결과에 `callAt`이 있거나 `callAtRequested`가 참이면, 앱은 설정이 자동 진행이어도 이 부탁에서 어떤 자동 시작도 하지 않아야 한다(**shall**)(OD-6 (A) 결정): 카운트다운을 열지 않고, 장소 자동 고르기를 하지 않으며, 장소 목록에서 사용자가 직접 고른 장소도 카운트다운이 아니라 확인 카드로 넘긴다. 이를 위해 `PlaceSearchStart`는 걸 시각 신호(`scheduled`)를 싣고, 장소 후보 카드(`place_candidates_card.dart:105-149`)는 신호가 있으면 `autoPick: false`로 열리고 `_choose`가 확인 카드를 연다. 비서 줄은 "정한 시각에 거는 전화는 아직 못 해요. 지금 걸려면 확인하고 시작해 주세요"이고, 번호가 있으면 확인 카드, 사람이고 번호가 없으면 REQ-011의 확인 카드, 그 밖에 번호가 없으면 장소 찾기(자동 고르기 없음)를 연다. 걸 시각 신호는 REQ-011을 포함한 모든 분기보다 앞서 자동 시작을 막는다.

### 3.4 장소

- **REQ-013** [Event-driven] **When** `POST /v1/places/search`가 선택 필드 `judgeFirst: true`를 받고 서버가 `place_relevance`를 알리면, 서버는 첫 걸 수 있는 곳(검색 순서 그대로)이 검색어와 맞고 찾은 범위가 분명한지(위치를 썼거나 검색어에 지역이 있음)를 `relevance` 작업으로 판단해 `firstRelevance`(`relevant`·`not_relevant`·`unknown`)를 더해 돌려줘야 하며(**shall**), 모델이 실패하거나 시간을 넘으면 `unknown`이다. 판단에는 검색어, 위치 사용 여부, 첫 곳의 이름·업종·주소만 보낸다. 결과·검색어·판단은 저장·사건·로그에 남기지 않는다(SPEC-PLACE-001 REQ-004 그대로). `judgeFirst`가 없으면 모델을 부르지 않는다.
- **REQ-014** [Ubiquitous] 앱의 `autoPickFor`는 관문 규칙만 남겨야 하며(**shall**): 실제 통화 서버(0), AI 해석(1), 문장 규칙이 아닌 검색어(2), 카카오 결과(5), 서버 순서의 첫 걸 수 있는 곳(6), "근처" 부탁이면 위치를 썼을 것, 걸 시각 신호 없음(REQ-012), 그리고 서버의 `firstRelevance == relevant`와 `targetKind != person`. 지역 낱말 규칙(`autopilot.dart:82-146`, `isRegionWord`)과 3·4·7번 규칙(`:163-175`, `:180-195`)은 지운다. `firstRelevance`가 없으면(옛 서버) 자동으로 고르지 않고 목록을 보인다(12 §1.2 표 "없음"). 장소 후보 카드는 자동 진행 방식의 첫 자동 검색이고 서버가 `realCalls: true`이며 `place_relevance`를 알릴 때만 `judgeFirst: true`를 보낸다(연습 서버에서는 어차피 고르지 않으므로 비용을 쓰지 않음).

### 3.5 승인

- **REQ-015** [Event-driven] **When** 통화 모델이 `request_user_approval`을 부르면, 서버는 인자를 필드마다 따로 읽어야 한다(**shall**): `question`은 지금처럼 쓰고 문자열이 아니거나 없을 때만 기본 질문 "진행해도 될까요?"(`realtimeBridge.ts:50`)를 쓴다. `kind`(`payment`·`fee`·`contract`·`booking_confirm`·`personal_info`·`other`), `amountWon`(정수), `options`(짧은 조건 말 0~3개)는 각각 따로 검사해 틀린 필드 하나만 버리고 다른 필드와 `question`에는 영향을 주지 않는다(다리는 객체 전체 스키마가 아니라 필드별 `.catch(undefined)`로 읽음). 검사 규칙: 여섯 값 밖의 `kind`는 버림, `amountWon`은 1 이상 1억 미만의 정수이고 그 금액이 질문 글 안에 숫자 꼴(쉼표 있거나 없거나) 또는 만·천 꼴("3만", "1만 5천")로 있을 때만 남김(`design.md` §4.3의 경계 규칙), `options`는 문자열 배열일 때만 `sanitizeApprovalComment`로 정리한 뒤 1~30자인 것을 최대 3개 남김. 검사는 서비스 층(`CallService.requestApproval`, `callService.ts:519-547`)에서 모든 제공자에 똑같이 하고, 결과는 `ApprovalRequest`의 선택 필드 `kind`·`amountWon`·`options`로 저장한다. 남은 세부가 없으면 `requestApproval(question)` 인자 하나로 부르고 승인 기록도 지금과 같다(`realtimeBridge.ts:126-137`).
- **REQ-016** [State-driven] **While** 승인에 `amountWon`이 있으면, 앱은 금액 칩("{금액}까지만", 키 `chat-approval-amount`, 문구 `approvalAmountLabel` 그대로)을 그 값으로 보여야 하며(**shall**), 없으면 금액 칩을 보이지 않는다. `options`가 있으면 그 말들(최대 3개)을 금액 칩 뒤, 고정 빠른 답(`kApprovalQuickReplies`) 앞의 칩으로 보이고(OD-9 (A) 결정) 누르면 조건 칸에 더한다(지금 칩과 같은 규칙). 앱의 금액 읽기(`approvalAmountFor`와 그 꼴·단서 목록, `chat_approval.dart:192-290`)는 지운다(12 §1.2 표, 대체 경로 없음).
- **REQ-017** [Event-driven] **When** 사용자가 정해진 승인 말로 승인하려 할 때(`ApprovalApprove`, `assistant_screen.dart:368-386`) 그 승인의 `kind`가 돈 종류(`payment`·`fee`·`contract`, OD-1 (B) 결정)이거나 앱이 모르는 값(뒤에 서버가 더한 종류)이면, 앱은 `spokenApproveGate`의 새 결과 `needsButton`(비서 줄 "돈이 걸린 승인은 [승인] 버튼으로 확정해 주세요")으로 말 승인을 막아야 한다(**shall**)(모르는 값은 돈 쪽으로 닫힘). 이 결정은 SPEC-CHAT-002 OD-1 (C)(모든 승인 말 승인 허용)를 돈 종류에서만 좁힌다. `kind`가 없거나 `other`·`booking_confirm`·`personal_info`이면 지금 규칙(대기열 하나·2초·되읽기, OD-1 (C) of CHAT-002) 그대로다.

### 3.6 개체 구간

- **REQ-018** [Ubiquitous] 서버는 해석 응답과 `outcome`에 개체 구간 `entities`(`{kind: "phone"|"time"|"amount", start, end, value}`, 위치는 UTF-16 단위로 그 글 안)를 붙여야 하며(**shall**): 해석 글의 전화번호는 지금 규칙(`DOMESTIC`, `intake.ts:11`)의 위치로 찾고(값은 E.164, 막힌 번호는 구간 없음), 시각·금액은 모델이 같은 해석 호출에서 돌려준 "글에 나온 그대로의 말 + 값"을 서버가 원문에서 찾아 위치를 정한다. 결과 요약의 구간은 같은 요약 호출에서 같은 방식으로 받는다(추가 호출 없음). 원문에서 찾지 못하거나 겹치거나 글 밖인 구간은 버린다. 규칙 해석기 결과에는 전화번호 구간만 있다. `outcome.entities`는 구간이 하나 이상일 때만 붙인다(해석 응답의 `entities`는 늘 있음, REQ-009).
- **REQ-019** [Event-driven] **When** 통화가 끝나 요약까지 마치면, 서버는 통화 글 줄의 구간을 붙여야 한다(**shall**)(OD-3 (B) 결정): 통화 하나에 `entities` 작업 한 번(모든 줄을 번호와 함께 보냄)으로 각 `TranscriptEntry`에 선택 필드 `entities`를 더하고 업무를 한 번 저장한다. 실패하면 구간 없이 둔다. 통화 중에는 줄 구간을 만들지 않는다.
- **REQ-020** [Ubiquitous] 앱의 `chatEntitySourceProvider`(`chat_cards.dart:315-322`)는 서버가 준 구간만 돌려줘야 하며(**shall**): 받은 글이 해석 원문, 업무의 `outcome.summary`, 통화 글 줄 가운데 하나와 정확히 같을 때만 그 구간을 주고, 화면 가리기(`maskCardNumbersForDisplay`)로 글이 바뀌었거나 구간이 없으면 빈 목록이다. `chatEntitiesFor`(`chat_entities.dart:42-54`)의 다듬기는 그대로 거친다. 앱은 글에서 개체를 스스로 찾지 않는다.

### 3.7 서버 정보와 실패 이유

- **REQ-021** [Ubiquitous] `GET /v1/config`는 기존 `provider`·`brain`·`realCalls`에 더해 `intakeRoute`(REQ-003), `mode`(`live`는 실제 전화, 아니면 `practice`)와 `features`(이 서버가 지원하는 새 동작 이름 목록: `idempotency`, `task_conditions`, `intake_target`, `approval_details`, `entities`, `failure_code`, `place_relevance`)를 돌려줘야 하며(**shall**), 앱은 이 SPEC의 새 동작 가운데 서버 지원이 있어야 안전한 것(다시 보내기, 사람·걸 시각 분기, 관련성 요청)을 `features`로만 켠다. `isPracticeServer`(`autopilot.dart:50-51`)는 `mode`가 있으면 `mode == practice`로, 없으면 지금 규칙으로 판정한다.
- **REQ-022** [Event-driven] **When** 통화가 `failed`로 끝나면, 서버는 업무에 `failureCode`(`busy`·`no_answer`·`rejected`·`dial_failed`·`media_failed`·`ai_failed`·`no_conversation`·`interrupted`)를 남겨야 하며(**shall**), `error` 문장은 둔다. 대화가 있어 `completed`로 끝난 업무에는 그 사이에 정해진 코드가 있어도 `failureCode`를 남기지 않는다(`callService.ts:612`의 판정 그대로, 이유 줄은 실패에만). KAT 상태 알림은 `busy`·`no-answer`·`rejected` → 상대가 받았는데(`connectedAt` 있음) 미디어가 붙지 않음 → `canceled`·`failed` → `completed` 차례로 판단한다: 받은 뒤 미디어 없음만 "받았지만 음성이 연결되지 않음" 문장(`katProvider.ts:261-265`)과 `media_failed`를 쓰고, 받지 않은 채 미디어 없이 온 `completed`는 정상 끝으로 넘겨 요약의 "통화가 연결되지 않았습니다."(`callService.ts:604-605`)와 `dial_failed`가 된다. 시뮬레이터는 끝 네 자리가 `0486`·`0487`·`0488`인 연습 번호로 각각 `busy`·`no_answer`·`rejected`를 낸다(OD-7 (A) 결정, `design.md` §8.3).
- **REQ-023** [State-driven] **While** 끝난 업무에 `failureCode`가 있으면, 앱은 대화 업무 카드에 그 이유 줄(예 `busy` "상대가 통화 중이었어요")을 결과 표지 아래에 보여야 하며(**shall**), 모르는 값은 "전화를 마치지 못했어요"로 읽는다. 결과 요약 말풍선과 실패 틀 문장(`chat_layout.dart:256-260`)은 그대로다.

### 3.8 평가와 지운 규칙

- **REQ-024** [Ubiquitous] 저장소는 작업별 작은 평가 세트(`server/eval/fixtures/{intake,entities,relevance,approval,summarize}.jsonl`, 입력과 기대 출력)와 실행기(`server/src/brain/models/evalCli.ts`, 채점·실행 논리는 `brain/models/eval.ts`, 둘 다 `npm run typecheck` 범위 안)를 두어야 하며(**shall**): `npm run eval -- --offline`은 기록된 응답(`server/eval/recorded/`)을 실제 파서·후처리에 넣어 점수(작업별 맞은 수, 필드별 틀린 수)를 내고 네트워크를 쓰지 않으며, vitest가 같은 오프라인 실행을 시험한다. `npm run eval -- --live --task <작업> --route <제공자:모델,…>`은 소유자가 환경 변수의 키로 실제 제공자를 불러 점수·지연(p50·p95)·토큰 수를 내고 응답을 `recorded/`에 저장하며, 키와 요청 원문을 화면·파일에 쓰지 않는다. 예시 행은 기존 규칙의 시험 표(장소 검색어 표, 승인 금액 26행 표 `chat_approval_rules_test.dart:317-370`, 자동 고르기 표)를 옮겨 만든다.
- **REQ-025** [Unwanted] **If** run이 끝난 트리에 12 §1.2 표의 SRV-001 행에서 지우기로 한 직접 규칙(앱 `approvalAmountFor`와 그 꼴·단서 목록, `autoPickFor`의 지역·관련성 규칙과 `isRegionWord`, 서버 `placeQueryFor`의 AI 경로 사용)이 남아 있으면, **then** 이 SPEC의 run은 완료로 판정되어서는 안 된다(**shall not**). 남길 것은 앱 문장 규칙 장소 검색어(옛 서버용), 규칙 해석기(모든 제공자 실패·키 없음·시험), 사용자 번호 규칙과 가리기다. 결정적 관문(§2.2)은 바꾸지 않는다.

## 4. 비기능 제약

- 시험은 가짜 제공자(`fetch` 바꿔치기)·가짜 저장소·시뮬레이터만 쓴다. 실제 발신·실제 모델 호출·실제 카카오는 시험에 없다(에픽 D-6). 실제 제공자 호출은 소유자가 직접 돌리는 `--live` 평가뿐이다.
- 개발 서버 협의(에픽 D-11, 12 R-11): 소유자의 개발 서버(`tsx watch`, 기본 체크아웃)는 실제 통화에 쓰이므로 건드리지 않는다. run의 모든 확인은 작업 트리에서 따로 띄운 시뮬레이터 서버(`CALL_PROVIDER=simulated`, 다른 `PORT`·`DATA_FILE`, `--env-file` 없이, 셸 환경의 키를 물려받지 않도록 `env -i`로 비운 환경에서, `plan.md` §A.1)로 한다. `server/.env`는 읽지 않는다. 기본 체크아웃으로 병합하는 때는 `tsx watch`가 다시 켜지므로 소유자와 맞춘다(`plan.md` R1).
- 비용: 해석·요약·개체(해석 글·요약)는 기존 호출 안에서 받아 추가 호출이 없다. 새 호출은 자동 진행의 첫 장소 검색 관련성 한 번(`judgeFirst`일 때만, 짧은 제한 시간)과 OD-3 (B)의 통화 하나당 개체 한 번, 대신 쓸 제공자로 넘어갈 때의 재시도뿐이다(`plan.md` §E R3).
- 로그: 작업 이름·제공자·모델·지연·실패 종류·결과 종류만 남기고 글은 남기지 않는다(12 R-21, SPEC-INTAKE-001 REQ-009 그대로).
- 서식은 이 SPEC이 만들거나 고친 파일에만(`dart format`, 저장소 전체 금지). 서버는 기존 코드 꼴을 따른다.

## 5. Open Decisions

소유자가 2026-12-01에 아홉 개 모두 권장값으로 결정했다(v0.1.1). 아래 표의 "고를 수 있는 것"과 "이유"는 결정 근거로 남긴다.

| ID | 결정 사항 | 상태 | 고를 수 있는 것 | 결정값과 이유 | 바뀌는 곳 |
|----|-----------|------|-----------------|---------------|-----------|
| OD-1 | 돈 종류 승인의 말 승인 | **결정됨 2026-12-01: (B)** | (A) 지금 그대로: 모든 종류 말 승인 허용(CHAT-002 OD-1 (C)) (B) `payment`·`fee`·`contract`는 말 승인 막고 버튼만 (C) 금액(`amountWon`)이 있는 승인만 막음 | **(B)**. 소유자가 CHAT-002에서 허용한 말 승인을 돈 종류에서만 좁힌다. 종류를 이제 통화 모델이 알려 주므로 돈이 걸린 승인을 잘못 들은 한 마디로 보내는 위험을 없앤다. 종류를 잘못 분류해 `other`가 되면 지금 규칙과 같아 더 나빠지지 않는다. (C)는 금액이 빠진 수수료·약정을 놓친다. 말 승인을 막을 때 비서 줄은 "돈이 걸린 승인은 [승인] 버튼으로 확정해 주세요" | REQ-017, AC-017 |
| OD-2 | 평가 전 작업별 기본 제공자 | **결정됨 2026-12-01: (A)** | (A) 평가 전까지 모든 작업 OpenAI `OPENAI_MODEL`, 계층만 준비 (B) 지금 바로 작업별로 다른 제공자 기본값 | **(A)**. 평가 없이 바꾸면 R-21(결과 흔들림)을 확인할 길이 없다. 소유자가 `--live` 평가를 돌린 뒤 `AI_ROUTE_*`만 바꾸면 된다(코드 변경 없음) | REQ-001, §2.1 |
| OD-3 | 통화 글 줄의 개체 구간 | **결정됨 2026-12-01: (B)** | (A) 만들지 않음(해석 글·요약만) (B) 통화가 끝난 뒤 통화 하나에 한 번 몰아서 (C) 줄이 올 때마다 바로(통화 중 칩) | **(B)**. 통화 글 칩은 통화가 끝난 뒤 다시 볼 때 쓸모가 크고, 비용은 통화당 싼 모델 한 번으로 묶인다. (C)는 줄 수(보통 10~40)만큼 호출이 늘고 통화 중 화면에서 칩을 누를 일이 드물다 | REQ-019, AC-019 |
| OD-4 | 자동 진행의 빠른 계획 | **결정됨 2026-12-01: (A)** | (A) 규칙 계획으로 바로 걸고 AI 계획은 뒤에서, 울리는 동안 끝나면 바꿔 씀 (B) 빠른 모델·짧은 제한 시간(예 5초)으로 계획한 뒤 걸고, 넘으면 규칙 계획 (C) 자동 진행은 늘 규칙 계획만 | **(A)**. 사용자는 자동 진행에서 계획을 보지 않고(인사말은 이미 틀, `callService.ts:420-421`), 지시문은 상대가 받을 때 만들어져(`realtimeBridge.ts:77`) 울리는 몇 초가 AI 계획 시간을 덮는다. 걸기까지의 기다림이 사라진다. (B)는 여전히 몇 초 기다리고, (C)는 AI 계획 품질을 버린다 | REQ-008, AC-008 |
| OD-5 | `Idempotency-Key` 보관 | **결정됨 2026-12-01: (A)** | (A) 업무에 키·지문을 저장, 24시간 (B) 따로 키 파일, 24시간(업무를 지워도 남음) (C) 메모리만(재시작하면 잊음) | **(A)**. 저장 파일이 이미 업무를 원자적으로 쓰므로(`taskStore.ts:67-69`) 새 저장소가 없다. 업무를 지운 뒤 같은 키가 다시 오면 새 업무가 생기지만, 지우기는 끝난 업무에만 되고(`callService.ts:382-389`) 앱의 다시 보내기는 몇 초 안이라 겹치지 않는다. (C)는 소유자 범위(재시작 뒤 유지)와 맞지 않는다 | REQ-004, AC-004 |
| OD-6 | `callAt`이 있을 때 | **결정됨 2026-12-01: (A)** | (A) 자동 시작(카운트다운·자동 고르기)을 막고 안내 줄 + 확인 카드 (B) 안내 줄만 보이고 자동 진행은 그대로 (C) 업무를 만들지 않음(SCHED-001까지 거절) | **(A)**. 지금은 "내일 오전 10시에 … 전화해 줘"가 바로 걸린다(12 §2.11). (B)는 그 문제를 그대로 두고, (C)는 사용자가 지금 걸고 싶을 때 막힌다 | REQ-012, AC-012 |
| OD-7 | 시뮬레이터 실패 재현 방식 | **결정됨 2026-12-01: (A)** | (A) 정해진 연습 번호 셋(끝 네 자리 `0486`·`0487`·`0488`)으로 실패 상태 (B) 설정 키로 다음 통화를 실패시킴 (C) 시뮬레이터는 실패 안 함(시험은 가짜로만) | **(A)**. 연습 서버에서 소유자가 앱 화면으로 실패 이유를 바로 볼 수 있고 설정을 바꿀 필요가 없다. 연습 서버는 실제로 걸지 않으므로 번호가 실제 번호와 겹쳐도 해가 없다 | REQ-022, AC-022 |
| OD-8 | 제공자 호출 방식 | **결정됨 2026-12-01: (A)** | (A) 셋 모두 `fetch`(지금 OpenAI와 같음) (B) 공식 SDK `openai`·`@anthropic-ai/sdk`·`@google/genai` | **(A)**. 지금 OpenAI 경로가 이미 `fetch`라(`openaiBrain.ts:215`) 시험이 `fetch` 바꿔치기 하나로 세 제공자를 덮고, 의존 셋과 그 갱신 부담이 없다. JSON 한 번 받기만 쓰므로 SDK의 이점(흘려보내기·도구 반복)이 필요 없다 | REQ-001, `plan.md` §C |
| OD-9 | 승인 `options`를 어디에 | **결정됨 2026-12-01: (A)** | (A) 금액 칩 뒤, 고정 빠른 답 앞의 칩(최대 3) (B) 고정 빠른 답을 대신함 (C) 보이지 않음(저장만) | **(A)**. 고정 빠른 답(SPEC-APPROVAL-001)의 시험과 습관을 지키면서 통화 맥락의 조건을 한 번에 고를 수 있게 한다 | REQ-016, AC-016 |

소유자 확인 사항(결정을 바꾸지 않음, plan-audit 1회차 N9): OD-1 (B)는 `kind`만 본다. 통화 모델이 예약금 결제를 `booking_confirm`으로 잘못 분류하고 `amountWon`을 주면 말 승인이 허용된다. "`kind`가 돈 종류이거나 `amountWon`이 있으면 버튼만"으로 넓힐지는 소유자가 정한다. 이 SPEC은 결정값 (B) 그대로 구현한다.

소유자 확인 사항(plan-audit 2회차 S-2, 병합 뒤 첫 실제 통화): KAT가 상대가 받은 전화에 `media_stream.call.answered` 또는 `in-progress` 알림을 보내는지 확인한다. 보내지 않으면 터널 고장으로 음성이 붙지 않은 통화가 `media_failed`로 구분되지 않으므로, 그동안 받지 않은 `completed`의 문장에 터널 단서를 남긴다(design §8.2). 같은 확인에서 KAT 미디어 소켓 시점(R13)도 본다.

## 6. 기획 원칙에서 달라지는 점

문서 고치기는 sync 일이다(`plan.md` §G).

| 문서 | 지금 원칙 | 바뀐 뒤 |
|---|---|---|
| SPEC-CHAT-001 REQ-010(`maybeCalledLine`) | 응답이 없으면 다시 보내지 않고 "걸렸을 수도" | 서버가 `idempotency`를 알리면 같은 키로 한 번 다시 보내고, 그래도 없으면 지금 문장 |
| SPEC-CHAT-002 OD-8 (B)·REQ-019 | 금액 칩은 앱이 질문에서 읽은 값(`approvalAmountFor`) | 통화 모델의 `amountWon`(서버 검사)만, 없으면 칩 없음 |
| SPEC-CHAT-002 OD-1 (C) | 모든 승인 말 승인 허용 | 돈 종류(`payment`·`fee`·`contract`)는 버튼만(OD-1 (B) 결정) |
| SPEC-AUTOPILOT-001 plan §A.3 규칙 3·4·7, §A.2 연습 서버 | 지역 낱말·관련성 규칙, `provider == simulated && !realCalls` | 서버 `firstRelevance`·`targetKind`·`nearby`, `mode` |
| SPEC-PLACE-001 D10·REQ-023 | 모델 검색어가 비면 문장 규칙 | AI 경로는 모델 값만, 규칙은 규칙 해석기 경로에서만 |
| SPEC-INTAKE-001 REQ-013~016 | 자동 시작은 AI 계획을 기다림 | 규칙 계획으로 바로 걸고 AI 계획은 뒤에서(OD-4 (A) 결정) |
| 12 §1.2 표 | SRV-001 행 다섯 | 이 SPEC으로 처리됨 표시(sync) |

## 7. 추적성

| REQ | AC | 마일스톤 | 12 §2.10 / §1.2 항목 |
|---|---|---|---|
| REQ-001~003 | AC-001~003 | M1 | 모델 계층, 규칙 해석기 행 |
| REQ-004·005 | AC-004·005 | M2, M5·M6 | `Idempotency-Key` |
| REQ-006·007 | AC-006·007 | M2, M5 | 오늘 날짜, `conditions` |
| REQ-008 | AC-008 | M2 | 빠른 계획 |
| REQ-009~012 | AC-009~012 | M3, M6 | `targetKind`·`placeQuerySource`·`nearby`·`callAt`, 장소 검색어 행 |
| REQ-013·014 | AC-013·014 | M3, M5·M6 | 자동 고르기 행 |
| REQ-015~017 | AC-015~017 | M3, M5·M6 | 승인 `kind`·`amountWon`·`options`, 금액 읽기 행 |
| REQ-018~020 | AC-018~020 | M3, M5·M6 | 엔티티 추출, 칩 행 |
| REQ-021 | AC-021 | M3, M5 | `/v1/config` `mode`·`features` |
| REQ-022·023 | AC-022·023 | M2, M5·M6 | `failureCode` |
| REQ-024 | AC-024 | M4 | 평가 세트(12 §5) |
| REQ-025 | AC-025 | M5·M6 | §1.2 표 SRV-001 행 지우기 |

## 8. 다른 SPEC으로 넘기는 것

- SPEC-SCHED-001: `callAt`·`targetKind`로 예약 실행과 기기 연락처 찾기. 이 SPEC의 안내 줄(REQ-012)과 번호 묻기(REQ-011)를 그 SPEC이 대신한다.
- SPEC-SRV-002: 대화 맥락 해석의 `intent`, 승인 중 문장 뜻 가르기·명령 낱말표·반복 알림 낱말표 대체, 이미지 읽기 작업(모델 계층에 작업 하나를 더함).
- SPEC-AGENT-001: 승인 `kind`를 R0~R3 등급 표시의 바탕으로 씀.
