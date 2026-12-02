---
id: SPEC-SCHED-001
title: "예약 전화와 사람 상대 — 서버 예약 실행, 기기 연락처 찾기"
version: "0.1.0"
status: draft
created: 2026-12-02
updated: 2026-12-02
author: jason
priority: High
phase: "v0.10.0 target"
module: "server/src (domain, services, http, brain), server/eval, packages/kolbi_core, app/lib/features/assistant, app/lib/features/calls, app/lib/features/inbox, app/lib/features/routines, app/lib/shell, app/ios, app/android"
lifecycle: spec-anchored
tags: "server, scheduler, scheduled-call, callAt, contacts, person-target, privacy, ai-first, flutter, local-notification"
tier: L
depends_on: [SPEC-SRV-001]
related_specs: [SPEC-SRV-001, SPEC-CHAT-001, SPEC-CHAT-002, SPEC-CHAT-005, SPEC-AUTOPILOT-001, SPEC-ROUTINE-001, SPEC-INTAKE-001, SPEC-LIFECYCLE-001, SPEC-POLICY-001, SPEC-INTG-001, SPEC-SRV-002]
---

# SPEC-SCHED-001: 예약 전화와 사람 상대 — 서버 예약 실행, 기기 연락처 찾기

## HISTORY

| 버전 | 날짜 | 작성 | 변경 |
|------|------|------|------|
| 0.1.0 | 2026-12-02 | jason (manager-spec) | 처음 작성. 근거: `docs/product/12_IMPLEMENTATION_PLAN.md` §2.11, §1.2(AI 우선 원칙), §5(SCHED-001 "예약 실행 위치"), `11_ARCHITECTURE.md` §4.6(SRV-001 결과), `.moai/specs/SPEC-SRV-001/spec.md` §8(넘긴 일), 에픽 overview §4.6(CHAT-002의 넘긴 일 "내일 오전 10시에 단무지에게 모닝콜"). base `44f4e64`(main, SRV-001 completed 병합). 요구사항 24개, 인수 기준 25개, 열린 결정 9개(모두 권장값을 적고 소유자 결정 대기). 새 의존 패키지 하나(앱 연락처 읽기, OD-7) |

## 1. 배경과 목적

SRV-001이 해석 응답에 `targetKind`·`callAt`·`callAtRequested`를 더했고(SRV-001 REQ-009), 앱은 걸 시각 신호가 있으면 자동으로 걸지 않고 "정한 시각에 거는 전화는 아직 못 해요. 지금 걸려면 확인하고 시작해 주세요"라고 말한 뒤 확인 카드를 연다(SRV-001 REQ-012, `app/lib/features/assistant/assistant_screen.dart:722-723`). 사람 상대인데 번호가 없으면 "{이름}의 전화번호를 알려 주세요"로 번호를 묻는다(SRV-001 REQ-011, `assistant_screen.dart:763-766`). 즉 지금은 정한 시각에 걸 방법이 없고, 사람 상대의 번호는 늘 손으로 넣어야 한다.

이 SPEC은 두 가지를 한다.

1. **예약 전화(F-CALL-08)**: 걸 시각이 있는 부탁은 확인 뒤 서버에 `scheduled` 업무로 남고, 서버가 그 시각(서울 시각)에 지금의 자동 시작 경로로 건다. 앱은 예약을 보여 주고 취소·시간 바꾸기를 한다.
2. **사람 상대(F-INTG-05)**: 소유자 결정 "휴대폰 주소록을 찾거나 없으면 전화번호를 물어봐". 번호가 없는 사람 상대는 기기 연락처에서 찾고(권한 R1, 한 번 허락), 없거나 찾을 수 없으면 지금처럼 번호를 묻는다. 연락처는 기기 밖으로 나가지 않고, 고른 번호 하나만 지금처럼 업무 만들기 요청에 실린다.

### 1.1 이 SPEC이 하는 일

- 서버: 업무 상태 `scheduled`, `POST /v1/tasks`의 선택 필드 `callAt`, 예약 시각 바꾸기 경로, 서버 안 예약 실행기(재시작해도 남음, 늦은 창), 실패 이유 `missed`, `/v1/config` 기능 `scheduled_calls`, 해석의 연락처 검색 이름 `contactQueries`(AI), 사람 상대 통화 지시문.
- kolbi_core: `TaskStatus.scheduled`, 업무·요청 모델의 `callAt`·`targetKind`, 서울 시각 표시, 업무 묶음 "예정", 연락처 맞추기 순수 함수, 예약 알림 계획.
- 앱: 확인 카드의 예약 모드와 [예약하기], 대화 업무 카드의 예약 상태([취소]/[시간 바꾸기]), 업무 탭 "예정" 묶음, 연락처 허락·찾기·고르기, 거는 시각의 기기 알림.

## 2. 범위

이 SPEC은 서버와 앱을 함께 바꾼다(소유자 결정 "서버 수정이 필요하면 서버도 수정해야지"). 서버 변경은 모두 더하기다(에픽 D-1). 단, 새 상태 값 `scheduled`를 옛 앱이 실패로 읽는 문제는 OD-9로 다룬다.

### 2.1 제외 범위 (Out of Scope)

- 반복 예약 전화(매일 아침 모닝콜). 반복은 ROUTINE-002 이후 별도 SPEC. 이 SPEC의 예약은 한 번뿐이다.
- 못 받은 사람 상대 통화의 자동 다시 걸기. 한 번만 건다(`no_answer`로 끝남).
- "11시로 바꿔 줘" 같은 말로 예약 고치기. 대화 맥락 해석은 SPEC-SRV-002의 `intent`·`edits`다. 이 SPEC은 카드의 [시간 바꾸기]만 한다.
- 연결 시트(CHAT-005)의 "기기 연락처" 줄을 실제 연결 상태로 바꾸는 일과 연결 해제 관리. SPEC-INTG-001이 이 SPEC의 연락처 포트를 이어 쓴다.
- 푸시 알림(서버 → 기기). 서버가 건 결과는 앱이 열려 있을 때의 스트림과 다시 열 때의 목록 읽기로 받는다. 기기 알림은 앱이 미리 걸어 둔 로컬 알림뿐이다(REQ-023).
- 웹의 연락처. 웹은 연락처를 읽지 않고 번호를 묻는다(REQ-021).
- 사용자별 저장소(Phase 0). 예약은 지금처럼 서버 하나의 `DATA_FILE`에 있다.

### 2.2 지키는 것 (바꾸지 않는 범위)

- 통화 규칙: 계획 확인(대화 확인 카드), 통화 중 돈·약정 승인은 버튼(SRV-001 OD-1 (B)), 5초 카운트다운과 단일 출입구 `startCallFromChat`(`app/lib/features/calls/presentation/chat/chat_call_start.dart:46`), 번호 정책 `checkTargetNumber`(SPEC-POLICY-001), 동시 통화·하루 통화 한도(`server/src/services/callService.ts:589-599`).
- 걸 시각은 서버 모델의 `callAt`에서만 온다. 앱은 문장에서 시각을 읽는 규칙을 만들지 않는다(12 §1.2).
- 지금 바로 거는 부탁의 흐름(자동 진행·카운트다운·장소 자동 고르기)은 그대로다.

## 3. 요구사항 (EARS)

### 3.1 서버 — 예약 업무

- **REQ-001** [Ubiquitous] 서버의 업무 상태는 `scheduled`를 더해야 하며(**shall**), 허용 전이는 `scheduled → planning`(거는 시각), `scheduled → canceled`(취소), `scheduled → failed`(늦은 창을 넘김, REQ-006)뿐이다(`server/src/domain/stateMachine.ts`의 `TRANSITIONS`). 업무는 선택 필드 `callAt`(오프셋이 있는 ISO, 예약한 시각)과 `targetKind`(`business`·`person`·`unknown`, REQ-012)를 가진다. `scheduled`는 통화 중(`ACTIVE_CALL_STATUSES`)도 끝난 상태(`TERMINAL_STATUSES`)도 아니다.
- **REQ-002** [Event-driven] **When** `POST /v1/tasks`가 선택 필드 `callAt`을 받으면, 서버는 번호 정책을 지금처럼 검사한 뒤 `callAt`이 오프셋이 있고 지금보다 1분 이상 뒤이며 30일(OD-4) 안이면 계획도 발신도 하지 않고 `status: "scheduled"` 업무를 201로 만들어야 하며(**shall**), 그 밖의 `callAt`은 400 `invalid_call_at`("예약 시각은 지금부터 30일 안에서 골라 주세요")으로 거절한다. `callAt`이 있으면 `autoStart` 값과 상관없이 거는 시각에 자동 시작한다.
- **REQ-003** [Unwanted] **If** 아직 걸지 않은 `scheduled` 업무가 이미 20개(OD-4)이면, 서버는 새 예약을 429 `too_many_scheduled`로 거절해야 한다(**shall**).
- **REQ-004** [Event-driven] **When** `Idempotency-Key`가 있는 예약 요청이 다시 오면, 서버는 SRV-001 REQ-004 규칙 그대로 처리해야 하며(**shall**): 본문 지문에 `callAt`이 들어가므로 같은 키·같은 시각이면 같은 예약을 200으로 다시 주고, 같은 키·다른 시각이면 422 `idempotency_key_reused`이다. 예약은 하나만 생긴다.

### 3.2 서버 — 예약 실행

- **REQ-005** [Event-driven] **When** 예약 실행기의 확인(15초마다, 서버 시작 직후 한 번)에서 `scheduled` 업무의 `callAt`이 지났고 지난 시간이 늦은 창 10분(OD-2) 이하이면, 서버는 그 업무를 `planning`·`autoStart: true`로 바꾸고 지금의 자동 시작 경로(빠른 계획, SRV-001 REQ-008 → `approvePlan`)로 걸어야 한다(**shall**). 거는 그 순간 동시 통화 한도가 차 있으면 업무를 `scheduled`로 둔 채 다음 확인에서 다시 시도한다. 시각 계산은 절대 시각(UTC 밀리초)으로 하고, 표시와 지시문만 서울 시각이다.
- **REQ-006** [Unwanted] **If** 확인 시점에 `callAt`에서 늦은 창보다 오래 지났거나(서버가 꺼져 있었음, 한도가 끝내 풀리지 않음) 하루 통화 한도에 걸리면, 서버는 그 업무를 걸지 않고 `failed`·`failureCode: "missed"`·`error: "정한 시각에 걸지 못했어요"`로 끝내야 한다(**shall**).
- **REQ-007** [State-driven] **While** 서버가 다시 시작되면, `scheduled` 업무는 저장 파일(`DATA_FILE`)에서 그대로 읽혀 남아야 하며(**shall**), 재시작 복구(`recoverInterruptedTasks`, `callService.ts:132`)는 `scheduled`를 건드리지 않는다. 종료 절차(`beginShutdown`) 뒤에는 실행기가 새로 걸지 않고, `scheduled` 업무는 `scheduled`로 남는다.
- **REQ-008** [Event-driven] **When** `scheduled` 업무에 `POST /v1/tasks/:id/cancel`이 오면, 서버는 제공자를 부르지 않고 `canceled`로 끝내야 한다(**shall**). 거는 시각이 지나 이미 `planning` 이후로 넘어간 업무는 지금의 취소 규칙 그대로다. `DELETE /v1/tasks/:id`는 `scheduled`를 409로 거절한다(먼저 취소, 지금 규칙과 같음).
- **REQ-009** [Event-driven] **When** `POST /v1/tasks/:id/reschedule`이 `{callAt}`을 받으면, 서버는 업무가 `scheduled`일 때만 REQ-002의 시각 검사를 거쳐 `callAt`을 바꾸고 업무를 돌려줘야 하며(**shall**)(`version` 하나 올림, `task.updated` 알림), `scheduled`가 아니면 409 `invalid_state`, 시각이 틀리면 400 `invalid_call_at`이다.
- **REQ-010** [Ubiquitous] `GET /v1/config`의 `features`는 `scheduled_calls`를 늘 더해야 하며(**shall**), `GET /v1/tasks`·`GET /v1/tasks/:id`·스트림은 `scheduled` 업무와 `callAt`·`targetKind`를 그대로 내보낸다(내부 필드는 지금처럼 `publicTask`가 뺌).

### 3.3 서버 — 사람 상대와 AI

- **REQ-011** [Ubiquitous] `POST /v1/intake` 응답은 필드 `contactQueries`(문자열 0~4개, 각 1~20자)를 늘 더해야 하며(**shall**): AI 해석이면 해석 모델이 `targetKind: "person"`일 때 기기 연락처에서 찾을 이름(부탁에 쓴 이름과 흔히 저장하는 다른 이름, 예 "엄마" → "엄마"·"어머니")을 주고, 모델이 주지 않거나 사람이 아니면 빈 목록이다. 서비스는 이름에서 전화번호 꼴·가림 표시(`[전화번호]`)가 든 값을 버린다. 규칙 해석기 경로는 `targetName`이 있으면 그 하나, 없으면 빈 목록이다. 서버는 연락처를 받지도 보지도 않는다.
- **REQ-012** [State-driven] **While** 업무의 `targetKind`가 `person`이면(`CreateTaskBody`의 선택 필드로 받음, 없으면 지금 지시문), 서버는 통화 지시문(`buildAgentInstructions`, `server/src/brain/prompts.ts:14`)에 사람 상대 칸을 넣어야 하며(**shall**)(OD-8 (A)): 아는 사람에게 부탁한 사람의 말을 전하는 전화이고, 예약·결제·약정·정보 수집을 하지 않으며, 목적(예 모닝콜이면 인사하고 깨우고 전할 말을 전함)을 마치면 짧게 끝낸다. 첫 문장에서 AI임을 밝히는 규칙과 승인 도구 규칙은 그대로다. 사람 상대의 기본 첫 말은 "안녕하세요, {요청자}님 부탁으로 전화드린 AI 비서예요."이다.

### 3.4 kolbi_core와 앱 — 예약

- **REQ-013** [Ubiquitous] kolbi_core는 `TaskStatus.scheduled`(라벨 "예약됨", 통화 중·진행 중·끝남이 아님)와 `CallTask.callAt`·`targetKind`, `NewCallRequest.callAt`·`targetKind`, 저장소의 `reschedule(id, callAt)`를 가져야 하며(**shall**), 예약 시각 표시(`scheduledLabel`, 예 "내일 오전 10:00", "12월 5일(토) 오후 3:30")는 기기 시간대와 상관없이 서울 시각(+09:00 고정, 서머타임 없음)으로 만든다. 앱은 이를 위해 `timezone` 패키지를 새로 들이지 않는다(그 패키지는 알림 스케줄러 파일만 씀, `app/test/architecture_test.dart:284-292`).
- **REQ-014** [Event-driven] **When** 서버가 `scheduled_calls`를 알리고 해석 결과에 걸 시각 신호(`callAt` 또는 `callAtRequested`)가 있으면, 앱은 자동 시작을 하지 않고(SRV-001 REQ-012의 관문 그대로) 비서 줄 "{표시 시각}에 걸게요. 확인하고 예약해 주세요"(시각을 읽지 못했으면 "언제 걸지 골라 주세요")와 예약 모드 확인 카드를 열어야 한다(**shall**): 카드에 "걸 시각" 줄(키 `plan-call-at`, 누르면 시각 고르기)이 있고 첫 단추는 [예약하기](키 `chat-confirm-schedule`, 시각이 없거나 1분 안이면 꺼짐), 둘째 단추는 [지금 걸기](지금의 시작 경로)다. 번호가 없으면 지금처럼 장소 찾기(자동 고르기 없음)나 사람 상대 흐름(REQ-020)을 먼저 거친 뒤 이 카드로 온다. 서버가 `scheduled_calls`를 알리지 않으면 SRV-001 동작 그대로다.
- **REQ-015** [Event-driven] **When** 사용자가 [예약하기]를 누르면, 앱은 단일 출입구 `startCallFromChat`(신뢰 안내, 요청 하나, `Idempotency-Key`와 한 번 다시 보내기)으로 `callAt`·`targetKind`를 실은 요청을 보내야 하며(**shall**), 성공하면 대화 업무 카드가 예약 상태로 남는다. 400 `invalid_call_at`이면 "예약 시각은 지금부터 30일 안에서 골라 주세요", 429 `too_many_scheduled`이면 "예약은 20개까지 할 수 있어요"를 말하고 카드는 다시 고를 수 있게 남는다.
- **REQ-016** [State-driven] **While** 대화 업무 카드의 업무가 `scheduled`이면, 카드는 "{표시 시각}에 걸 예정" 줄과 [취소](키 `chat-task-cancel-schedule`)·[시간 바꾸기](키 `chat-task-reschedule`)를 보여야 하며(**shall**), [취소]는 확인 한 번 뒤 취소 요청을, [시간 바꾸기]는 시각 시트(빠른 칩 "+10분"·"+1시간"·"내일 같은 시각"과 날짜·시각 고르기, 1분 안이나 30일 밖은 꺼짐)를 연 뒤 `reschedule`을 보낸다. 거는 시각이 되어 상태가 바뀌면 카드는 지금의 업무 카드 생애(진행·통화 글·결과)를 그대로 잇는다. `failureCode: "missed"`면 이유 줄 "정한 시각에 걸지 못했어요"를 보인다.
- **REQ-017** [Ubiquitous] 업무 탭은 "예정" 묶음(키 `tasks-group-scheduled`)을 "승인 요청" 아래, "진행 중" 위에 두어야 하며(**shall**), `scheduled` 업무를 `callAt`이 이른 차례로 "{이름} · {표시 시각}"로 보인다. `scheduled` 업무는 "진행 중" 칸 수와 기록 탭의 끝난 목록에 세지 않는다.
- **REQ-018** [Event-driven] **When** 예약 시각(서울)이 22:00~07:00 사이이면, 앱은 예약 모드 확인 카드와 시각 시트에 안내 줄 "늦은/이른 시각이에요. 상대가 불편할 수 있어요"(키 `chat-quiet-hours`)를 보여야 하며(**shall**)(OD-5 (A)), 예약을 막지는 않는다.
- **REQ-019** [Event-driven] **When** 기기 알림 권한이 이미 켜진 iOS·Android에서 앱이 `scheduled` 업무를 알면, 앱은 그 `callAt`에 로컬 알림 "콜비가 지금 {이름}에게 전화를 걸어요"(정보 알림, 승인이 아님)를 걸어 두어야 하며(**shall**)(OD-3 (A)), 알림을 누르면 비서 대화로 간다. 예약이 취소·변경·실행되면 다음 맞추기에서 그 알림을 바꾸거나 뺀다. 반복 알림과 같은 계획(`alarmPlanFor`, 한 번에 모두 바꿈, iOS 64개 한도)에 들어가며, 알림 권한을 이 기능 때문에 새로 묻지 않는다. 웹은 알림이 없다.

### 3.5 앱 — 사람 상대와 연락처

- **REQ-020** [Event-driven] **When** 서버가 `intake_target`을 알리고 해석 결과가 `targetKind: "person"`이며 번호가 없고 막힌 번호도 아니면, 앱은 iOS·Android에서 기기 연락처 찾기를 해야 한다(**shall**): 처음이면 허락 시트("연락처는 이 기기 안에서만 찾아요. 고른 번호만 전화에 써요", [허락하기]/[번호 직접 입력])를 보인 뒤 OS 권한을 묻고(R1, 한 번), 허락되면 `contactQueries`와 `targetName`으로 연락처 이름을 찾는다(REQ-024의 맞추기). 하나면 그 번호를 채운 확인 카드와 줄 "연락처에서 {연락처 이름}을 찾았어요"를, 둘 이상이면 고르기 카드(키 `chat-contact-pick`, 이름과 가운데를 가린 번호, 최대 5개, [번호 직접 입력])를, 없으면 SRV-001의 번호 묻기 줄과 번호 칸에 포커스가 간 확인 카드를 연다. 걸 시각 신호가 있으면 번호가 정해진 뒤 REQ-014의 예약 모드 카드다.
- **REQ-021** [Unwanted] **If** 웹이거나, 플러그인이 없거나(`MissingPluginException`), 사용자가 허락 시트에서 [번호 직접 입력]을 고르거나, OS 권한이 거부되면, 앱은 예외 없이 SRV-001의 번호 묻기 흐름으로 가야 하며(**shall**), 다시 묻지 않는 거부(영구 거부)면 그 줄 아래 [설정 열기] 칩을 더한다. 허락 시트는 사용자가 [번호 직접 입력]을 고른 뒤 같은 앱 실행 동안 다시 띄우지 않는다.
- **REQ-022** [Unwanted] **If** 코드가 연락처 이름·번호 목록을 서버로 보내거나, 기기에 저장하거나(대화 기록·`shared_preferences`), 로그에 남기려 하면, 그것은 이 SPEC 위반이어야 한다(**shall**): 연락처는 찾는 동안 메모리에만 있고, 서버로 가는 것은 사용자가 고른 번호 하나(지금의 `phoneNumber` 필드)뿐이다. 연락처 플러그인을 가져오는 파일은 어댑터 한 곳뿐이다(구조 시험).

### 3.6 AI 우선 원칙과 지운 것

- **REQ-023** [Ubiquitous] 서버가 `scheduled_calls`를 알리면 앱은 SRV-001 REQ-012의 "정한 시각에 거는 전화는 아직 못 해요…" 줄과 그 분기를 쓰지 않아야 하며(**shall**)(옛 서버용으로만 남음), 걸 시각은 서버의 `callAt`에서만 얻는다. 앱에 문장에서 시각·이름을 읽는 새 규칙을 만들지 않는다.
- **REQ-024** [Ubiquitous] 연락처 맞추기(`matchContacts`, kolbi_core 순수 함수)는 결정적인 얕은 비교만 해야 하며(**shall**): 찾을 이름과 연락처 표시 이름을 공백 제거·소문자로 바꾼 뒤 같거나 한쪽이 다른 쪽을 포함하면 후보, 같은 것이 먼저, 최대 5개. 다른 이름 짓기(호칭·별명 풀이)는 서버 AI의 `contactQueries`가 하고, 앱에 낱말표·편집 거리 같은 직접 규칙을 두지 않는다(12 §1.2).

## 4. 비기능 제약

- 시험은 가짜 시계·가짜 저장소·시뮬레이터·가짜 연락처만 쓴다(에픽 D-6). 실제 발신·실제 모델·실제 기기 연락처는 시험에 없다.
- 개발 서버 협의(에픽 D-11): 소유자 개발 서버(기본 체크아웃 `tsx watch`)는 실제 통화에 쓰이므로 건드리지 않는다. run의 서버 확인은 작업 트리에서 `env -i`로 비운 환경, `CALL_PROVIDER=simulated`, 다른 `PORT`·`DATA_FILE`로 따로 띄운 시뮬레이터 서버로만 한다(plan §A.1). `server/.env`는 읽지 않는다. 병합하면 개발 서버가 다시 켜지고, 이때부터 예약이 **실제로 걸린다**는 점을 소유자에게 알리고 병합 시각을 맞춘다.
- 시각: 서버·앱 모두 절대 시각으로 비교하고, 서울 표시는 +09:00 고정 계산이다(`server/src/domain/seoulTime.ts:1`의 근거 그대로).
- 로그: 실행기는 `{taskId, event, lateMs}`만 남기고 목적·이름·번호·`contactQueries`는 남기지 않는다(12 R-21). 앱은 연락처를 로그에 남기지 않는다.
- 서식은 이 SPEC이 만들거나 고친 파일에만(`dart format <파일>`). 저장소 전체 서식 금지.

## 5. Open Decisions

아홉 개 모두 권장값을 적었고 소유자 결정을 기다린다. run은 결정이 난 뒤 시작한다(결정 전 기본은 권장값).

| ID | 결정 사항 | 상태 | 고를 수 있는 것 | 권장값과 이유 | 바뀌는 곳 |
|----|-----------|------|-----------------|---------------|-----------|
| OD-1 | 예약을 어디서 실행하나(12 §5) | 결정 대기 | (A) 서버 예약 실행기: 서버가 `scheduled` 업무를 저장 파일에 두고 서울 시각에 맞춰 건다. 앱은 보이고 취소만 (B) 기기 깨우기: 앱이 OS 알림·백그라운드 작업으로 깨어나 그 시각에 `POST /v1/tasks`를 보냄 (C) 둘 다(서버 실행 + 기기가 깨어나 확인) | **(A)**. 통화는 어차피 서버가 걸고, 앱이 닫혀 있거나 휴대폰이 꺼져 있어도 걸린다. iOS는 정한 시각에 앱 코드를 돌려 주지 않고(알림만 됨), 웹은 깨울 방법이 없다. 대가: 서버가 그 시각에 꺼져 있으면 못 건다(OD-2 늦은 창으로 `missed`). (B)는 서버가 단순하지만 iOS·웹에서 믿을 수 없다. (C)는 두 곳이 같은 업무를 두 번 걸 위험만 늘린다 | REQ-001~010 |
| OD-2 | 늦은 창 | 결정 대기 | (A) 10분 (B) 5분 (C) 30분 (D) 늦어도 건다 | **(A)**. 15초 확인 간격과 재시작(수십 초)을 넉넉히 덮고, 모닝콜이 30분 늦게 오는 것은 쓸모가 없다. 대가: 서버가 11분 늦게 켜지면 그 예약은 `missed`. (D)는 한밤에 갑자기 걸리는 위험 | REQ-005·006 |
| OD-3 | 걸기 전 확인과 알림 | 결정 대기 | (A) 예약할 때 확인 한 번(확인 카드) + 거는 시각의 기기 알림(정보만, iOS·Android, 권한이 이미 있을 때) (B) N분 전 알림을 보내고 사용자가 확인해야 건다 (C) 알림 없음 | **(A)**. 모닝콜처럼 사용자가 자는 동안 걸어야 하는 예약은 (B)로는 걸리지 않는다. 통화 규칙(계획 확인·돈 승인 버튼)은 그대로다. 대가: 걸기 직전 마지막 취소 기회는 없다(카드에서 언제든 취소 가능). 알림은 반복 알림과 한 계획을 써서 새 권한 질문이 없다 | REQ-019 |
| OD-4 | 한도 | 결정 대기 | (A) 지금부터 1분~30일, 걸지 않은 예약 20개 (B) 1분~7일, 10개 (C) 1분~366일(SRV-001 `usableCallAt` 범위), 한도 없음 | **(A)**. 한 달 안의 약속 전화를 덮고, 잊힌 예약이 몇 달 뒤 걸리는 일을 막는다. 하루 통화 한도(`MAX_CALLS_PER_DAY`)는 거는 시각에 지금처럼 센다. 해석의 `callAt`(366일까지)이 30일 밖이면 확인 카드에서 고치게 한다 | REQ-002·003 |
| OD-5 | 늦은 밤·이른 아침 | 결정 대기 | (A) 22:00~07:00이면 안내 줄만 (B) 사람 상대는 22:00~07:00을 막고 다시 확인해야 함 (C) 아무것도 안 함 | **(A)**. "6시에 깨워 줘"(SRV-001 해석 프롬프트의 예)처럼 이른 시각이 목적인 예약이 있다. 막으면 모닝콜이 안 되고, 안 알리면 실수로 새벽에 걸 수 있다 | REQ-018 |
| OD-6 | 이름을 연락처에 맞추는 법 | 결정 대기 | (A) 서버 AI가 찾을 이름 몇 개(`contactQueries`)를 주고 기기에서 얕은 비교 (B) 기기에서 `targetName`과 정확히 같은 이름만 (C) 연락처 이름 목록을 서버 AI로 보내 고르게 함 (D) 찾지 않고 늘 OS 연락처 고르기 화면 | **(A)**. 호칭 풀이("엄마"↔"어머니")는 AI가 하고 연락처는 기기 밖으로 나가지 않는다. (B)는 호칭이 다르면 못 찾는다. (C)는 주소록 전체를 서버·모델 제공자에게 보내므로 개인 정보 원칙에 어긋난다. (D)는 매번 손이 간다 | REQ-011·020·024 |
| OD-7 | 연락처 패키지 | 결정 대기 | (A) `flutter_contacts`(읽기) + 권한 상태는 이미 쓰는 `permission_handler`의 `Permission.contacts` (B) `flutter_contacts`만(자체 권한 요청) (C) `fast_contacts` 등 다른 패키지 | **(A)**. `flutter_contacts`는 iOS·Android 읽기를 지원하는 널리 쓰는 패키지이고, 영구 거부와 설정 열기는 앱이 이미 쓰는 `permission_handler`(`app/pubspec.yaml`, 받아쓰기에서 씀)가 다룬다. 버전은 run M5에서 pub.dev 안정판을 확인해 다른 의존처럼 정확한 값으로 고정한다(이 계획에서 확인하지 않음). `contacts_service`는 쓰지 않는다 | REQ-020·021, `app/pubspec.yaml` |
| OD-8 | 사람 상대 통화 내용 | 결정 대기 | (A) 사람 상대 지시문 칸과 첫 말, AI임을 밝히는 지금 규칙 유지, 녹음 안내는 넣지 않음 (B) (A) + 첫 말에 "통화 내용은 요약을 위해 글로 남아요" (C) 지금 지시문 그대로 | **(A)**. 가족·지인 전화에서 업무용 질문·예약 단계를 빼야 대화가 자연스럽다. 콜비는 음성을 저장하지 않고 글 기록만 남기며 업체 통화도 안내하지 않으므로 같은 규칙을 둔다. 대가: 녹음·기록 고지에 관한 법 해석은 확인하지 않았다(§7 위험) | REQ-012 |
| OD-9 | 옛 앱이 `scheduled`를 실패로 읽음 | 결정 대기 | (A) 받아들임: 앱과 서버를 함께 내보내고 사용자는 소유자 한 명 (B) `GET /v1/tasks`·스트림에서 `scheduled`는 요청한 클라이언트(`?include=scheduled`)에게만 | **(A)**. 옛 앱의 `TaskStatus.parse`는 모르는 값을 `failed`로 읽는다(`packages/kolbi_core/lib/src/models/call_models.dart:48`). 지금 클라이언트는 이 저장소의 앱 하나라 영향이 없고, (B)는 스트림·목록 두 곳에 거름을 더해 D-1 이상의 복잡함을 만든다. 대가: 옛 앱 판에서는 예약이 "실패"로 보인다 | REQ-010 |

## 6. 기획 원칙에서 달라지는 점

| 근거 | 지금 | 바뀜 |
|---|---|---|
| SPEC-SRV-001 REQ-012 | 걸 시각 신호가 있으면 "정한 시각에 거는 전화는 아직 못 해요…" + 확인 카드(지금 걸기만) | `scheduled_calls`가 있으면 예약 모드 확인 카드와 [예약하기]. 옛 서버만 지금 문장 |
| SPEC-SRV-001 REQ-011 | 사람 상대·번호 없음이면 늘 번호를 물음 | iOS·Android는 기기 연락처를 먼저 찾고, 못 찾거나 웹·거부면 번호를 물음 |
| SPEC-LIFECYCLE-001(재시작 복구) | 끝나지 않은 업무는 `awaiting_approval` 말고 모두 `interrupted` | `scheduled`도 그대로 둠 |
| SPEC-ROUTINE-001 D5(알림 계획) | 계획은 반복 알림만 | 예약 전화 알림이 같은 계획에 들어감(64개 한도 공유) |

## 7. 위험

| ID | 위험 | 대응 |
|---|---|---|
| S-1 | 병합 순간부터 소유자 개발 서버가 예약을 **실제로** 건다 | 병합 전 소유자에게 알림, 시험 예약이 남지 않았는지 연습 서버에서만 확인(D-11) |
| S-2 | 서버가 꺼져 있으면 예약이 지나감 | 늦은 창 뒤 `missed` 이유 줄(REQ-006·016), 소유자 서버 운영 상황은 이 SPEC 밖 |
| S-3 | 녹음·기록 고지와 사람 상대 AI 전화의 법 해석 | 확인하지 않음. 소유자·법률 검토 항목으로 남김(OD-8) |
| S-4 | 알림 계획을 반복 알림 기능(routines)과 대화 업무(calls)가 함께 써야 하는데 기능 간 import는 금지(`app/test/architecture_test.dart:8` `allowedCrossFeature` 비어 있음) | 계획 입력을 kolbi_core에 두고, 두 목록을 합치는 자리는 셸 층에 둔다(design §7). run M6 처음에 연결 자리를 확인 |
| S-5 | `contactQueries`를 모델이 잘못 주면 다른 사람을 찾음 | 하나만 찾아도 번호를 채운 확인 카드로 보여 주고 사용자가 확인해야 건다(자동으로 걸지 않음) |

## 8. 추적성

| REQ | AC | 마일스톤 | 비고 |
|---|---|---|---|
| REQ-001 | AC-001 | M1 | 상태·전이 |
| REQ-002·003·004 | AC-002·003·004 | M2 | 만들기·한도·같은 키 |
| REQ-005·006·007 | AC-005·006·007 | M2 | 실행기·늦은 창·재시작 |
| REQ-008·009·010 | AC-008·009·010 | M2 | 취소·시간 바꾸기·기능 알림 |
| REQ-011·012 | AC-011·012 | M3 | AI 찾을 이름, 사람 상대 지시문 |
| REQ-013 | AC-013 | M4 | 모델·서울 표시 |
| REQ-014~019 | AC-014~019 | M6 | 예약 화면·업무 탭·알림 |
| REQ-020~022 | AC-020~022 | M5 | 연락처 |
| REQ-023·024 | AC-023·024 | M4·M6 | §1.2 원칙 |
| (전체) | AC-025 | M6 | 연습 서버 끝까지 확인(D-11) |
