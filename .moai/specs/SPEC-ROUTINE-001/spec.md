---
id: SPEC-ROUTINE-001
title: "반복 알림과 바로 열기 — 서버 반복 정의, 기기 로컬 알림, 누르면 앱·사이트 열기"
version: "0.1.3"
status: implemented
created: 2026-11-29
updated: 2026-11-29
author: jason
priority: Medium
phase: "v0.6.0 target"
module: "server/src/routines, server/src/http, server/src/events, packages/kolbi_core, app/lib/features/routines, app/lib/features/inbox, app/lib/features/assistant, app/lib/shell"
lifecycle: spec-anchored
tags: "routines, reminder, local-notifications, deep-link, open-url, lock-screen-privacy, realtime, flutter, fastify"
tier: L
depends_on: [SPEC-SHELL-001]
related_specs: [SPEC-PLACE-001, SPEC-ASSIST-001, SPEC-SHELL-001, SPEC-STORE-001, SPEC-HUB-001]
---

# SPEC-ROUTINE-001: 반복 알림과 바로 열기 — 서버 반복 정의, 기기 로컬 알림, 누르면 앱·사이트 열기

## HISTORY

| 버전 | 날짜 | 작성 | 변경 |
|------|------|------|------|
| 0.1.0 | 2026-11-29 | jason (manager-spec) | 최초 작성(draft). 에픽 EPIC-KOLBI-APP의 여섯째 SPEC. 에픽 개요 §4.2, 03 F-ROUT-01·02·SC-05·흐름 3·§7, 04 SCR-H06·T07·CMP-24·25·§9.1·§13.3, 10 가정 A-4, 설계서 §4.4·§3.4를 전체 문서로 씀. 로컬 알림 패키지는 공식 문서로 확인함(`research.md` R1). base `7ba82e1`(PLACE-001 병합 직후). 실행 순서는 PLACE-001 다음(에픽 §2, 12 R-5) |
| 0.1.1 | 2026-11-29 | jason (manager-spec) | 소유자가 OD-1~OD-12를 권장값 그대로 확정한 것을 반영(§5 상태 문장, `progress.md`). plan-audit 1차(FAIL 0.84) 지적 D1~D16·S7 반영: 여는 주소 규칙을 허용 목록 방식으로 바꾸고 거절 scheme을 넓힘(D7), 알림 권한 "물었음"을 앱 저장값으로 정함(D9.3), 일정 글자 형식 통일과 `scheduleLabel` 표(D6.1), 변경 연산 전체 직렬화(D2), Riverpod 자동 재시도 끄기(D8.1), 위젯 시험 확인을 M4 첫 작업으로, 매주 창·60개 자르기 기준(D4·D5), 비서 규칙의 요일 묶음·조사·12시(D10), 목록 확인 실패 때 열지 않음(REQ-021), `routines` 없는 조립은 경로 미등록(D1), 같은 파일 경로 기동 거절(D2), 빈 `openUrl`은 `null`(D1.1), `cancelAll` 확인(M6), OD-1 빌드 주장 정정, 가리기 정규식 수정(D6). REQ·AC 수 변화 없음(24/24) |
| 0.1.2 | 2026-11-29 | jason (manager-spec) | plan-audit 2차(PASS-with-debt 0.91) 지적 N1~N10 반영: 거절 목록에서 `https`를 빼고 `facetime-prompt`·`facetime-audio-prompt`를 더함(D7), 실제 반복 파일 경로를 `loadConfig`가 계산해 기본 경로 충돌도 거절(D2), 비서 규칙의 날 말·독립 낱말 `반`·예시 열여섯 줄(D10), 알림으로 켜진 정상 경로 시험(AC-021), iOS 반복과 기기 시간대 확인 항목(M6), 낱말·명령 정리. REQ·AC 수 변화 없음(24/24) |
| 0.1.3 | 2026-11-29 | jason (manager-docs) | sync 기록. run(M1~M7, `5477bc9`~`36d8f33`) 결과 AC 24/24 PASS(AC-005는 빚 있는 PASS: 조립 전체가 아니라 `loadConfig` → 저장소 → 서비스와 격리 서버 1회 실행으로 확인). 설계와 다른 점 하나: 맞추기의 "모두 지우기"는 `cancelAllPendingNotifications()` 뒤 다시 걸기로 구현(`cancelAll`·id별 `cancel`은 떠 있는 알림까지 지움, `design.md` D5의 뜻을 지키는 방법). 소유자 화면 검토(2026-11-29) 메모 셋과 후속 SPEC(가칭 AUTOPILOT-001) 결정은 `progress.md` §E.4. 남은 확인(Android 빌드의 SDK 37, 실기기 알림)은 `acceptance.md` 잔여 위험 sync 주석. 요구사항·인수 기준 본문은 바꾸지 않음 |

## 1. 배경과 목적

출석·이벤트·쿠폰 마감처럼 정해진 때에 챙길 일을 콜비에 맡길 수 없다. 업무 탭의 "반복" 묶음은 고정 문장 한 줄뿐이고(`app/lib/features/inbox/inbox_screen.dart:120-126`), 서버에는 반복 정의도 경로도 없다(`server/src/http/app.ts:171-237`). 앱에는 로컬 알림 패키지도, 주소를 여는 패키지도 없다(`app/pubspec.yaml`).

기획(03 F-ROUT-01·02, SC-05, 흐름 3)은 "정한 시각에 알리고, 누르면 대상 앱이나 사이트를 바로 연다. 처리는 사용자가 한다"로 정했다. 무인 자동 출석(F-ROUT-X1)은 네이버 약관과 법원 판단 때문에 하지 않는다(03 OD-2 ①). 푸시 기반(F-NOTI-01)은 계정이 필요한 Phase 0 일이라, 이번에는 기기 로컬 알림으로 예약한다(설계서 §4.4, 10 가정 A-4).

이 SPEC은 서버에 `routines` 모듈과 `/v1/routines`, 실시간 `routine.updated`·`routine.deleted`를 더하고(더하기만, 에픽 D-1), `kolbi_core`에 다음 알림 시각·알림 계획·알림 문구·주소 검사의 순수 함수를 두며, 앱에 반복 설정 시트(SCR-H06)·반복 상세(SCR-T07)·업무 탭 반복 카드(CMP-24)와 로컬 알림 예약·누름 처리를 더한다. 세부 계약은 `design.md`, 근거는 `research.md`, 변경 파일은 `plan.md` §B다.

## 2. 범위

- 서버: `server/src/routines/`(모델·검증·주소 규칙·저장소·서비스), `/v1/routines` 경로 여섯(목록·만들기·고치기·멈추기·다시 켜기·지우기), 실시간 이벤트 둘, 저장 파일(기본 `DATA_FILE` 옆 `routines.json`), 조립(`container.ts`), 구조 규칙(`architecture.test.ts`).
- 공유 패키지 `kolbi_core`: `Routine` 모델과 JSON 해석, `RoutinesRepository`(경로·이벤트 해석), `nextOccurrence`, `alarmPlanFor`, `reminderTextFor`, `openUrlCheck`, `reminderDraftFor`, 작업 종류 `ReminderTaskKind`.
- 앱: `features/routines`(SCR-H06·CMP-25, SCR-T07, CMP-24, CMP-23 알림 사전 안내, 알림 예약기·주소 열기 포트), 업무 탭 "반복" 묶음, 비서의 알림 부탁 분기, 경로 `/routines/:id`, 시작 시 맞추기와 알림 누름 처리(`main.dart`), 셸 다리(`shell/routine_feed.dart`), `reminder` 표시자 등록.
- 새 앱 의존: 로컬 알림 패키지(OD-1), `timezone`, `url_launcher`.
- 기기 설정: Android 재부팅 수신기·`RECEIVE_BOOT_COMPLETED`·디슈가링, iOS 알림 센터 위임.
- 화면 설계: 04 §7.7·§7.14·§9.1·§13.3, 승인된 목업 https://claude.ai/artifact/Cp7JpXX81GSaEKh5SVUQ7U(06 §4의 SCR-T07 "그대로").

### 2.1 제외 범위 (Out of Scope) — 기능

- 푸시 알림 기반과 기기 등록(F-NOTI-01, Phase 0). 이번 알림은 그 기기에서만 울린다.
- 서버 스케줄러가 회차마다 작업을 만드는 반복 전화(F-ROUT-04), 실행 전 확인(`run_confirm`), 건너뜀(`skipped`).
- 무인 자동 출석(F-ROUT-X1)과 지켜보는 한 번 실행(F-ROUT-03, Phase 2). 알림은 열기만 하고 콜비가 대상 앱·사이트에서 아무것도 하지 않는다.
- 계정·로그인·사용자별 반복 분리(F-ACCT-01·02). 지금처럼 공유 `API_TOKEN` 하나에 반복 목록 하나이며, 같은 서버를 쓰는 기기마다 모든 반복을 예약한다.
- T07의 지난 회차·연속 일수·3회 무반응 확인(04 §7.14, 가정 A-11, OD-12).
- 한 번만 울리는 알림("내일 오후 3시에 알려 줘"), 계획 카드의 [반복하거나 알림으로 받기](04 §7.6 → H06 진입).
- 알림 설정 화면의 채널별 켜기·끄기(F-SET-02), 알림 행동 버튼, 잠금 화면 진행 표시(F-NOTI-03).
- 오늘(SCR-H01) 화면 변경. 반복은 업무 탭에만 보인다.

### 2.2 제외 범위 (Out of Scope) — 서버와 데이터

- 기존 `/v1` 경로·요청·응답과 WebSocket 스냅숏의 변경. `CallTask`에 `kind`를 더하는 일(OD-9). `/v1/intake`·`/v1/config` 변경(OD-3, OD-10).
- 작업 저장소(`tasks.json`)의 형식 변경과 `server/src/store/**`·`shutdown.ts` 변경.
- 실제 OS 알림을 띄우거나 실제 앱·사이트를 여는 자동 시험(에픽 D-6).

## 3. 요구사항 (EARS)

### 3.1 서버 — 반복 정의

- **REQ-001** [Ubiquitous] 서버는 반복 정의 `Routine{id, kind: "reminder", title, schedule{freq, time, weekdays?, dayOfMonth?, tz}, openUrl, enabled, createdAt, updatedAt, version}`을 가져야 하며(**shall**), 제목은 공백 정리 뒤 1~40자, 시각은 `HH:mm`, 매주는 요일 하나 이상(ISO 1~7), 매월은 날짜 1~31, 시간대는 `Asia/Seoul`만 받는다. 규칙과 모양은 `design.md` D1이다.
- **REQ-002** [Event-driven] **When** 인증된 클라이언트가 `GET /v1/routines`, `POST /v1/routines`, `POST /v1/routines/:id`, `POST /v1/routines/:id/pause`, `POST /v1/routines/:id/resume`, `DELETE /v1/routines/:id`를 부르면, 서버는 `design.md` D1 표대로 답해야 하며(**shall**), 형식이 틀리면 400 `invalid_request`, 없는 반복은 404 `routine_not_found`, 토큰이 없거나 틀리면 지금 `/v1/` 규칙대로 401이다. 메서드는 `GET`·`POST`·`DELETE`만 쓴다.
- **REQ-003** [Ubiquitous] 서버는 반복이 실제로 바뀔 때마다 `version`을 1 올리고 `updatedAt`을 바꿔야 하며(**shall**), 이미 멈춘 반복의 멈추기·이미 켜진 반복의 다시 켜기는 값과 `version`을 바꾸지 않고 200으로 답한다.
- **REQ-004** [Event-driven] **When** 반복이 만들어지거나 바뀌거나 지워지고 저장이 끝나면, 서버는 실시간 채널로 `{type: "routine.updated", routine}`(전체 값) 또는 `{type: "routine.deleted", routineId}`를 한 번 보내야 하며(**shall**), 바뀐 것이 없거나 저장이 실패하면 보내지 않는다. 연결 때의 스냅숏 메시지는 지금 그대로 `{type, tasks}`다(`design.md` D3).
- **REQ-005** [Ubiquitous] 서버는 반복을 작업 저장소와 따로 된 JSON 파일(`ROUTINES_FILE`, 없으면 `DATA_FILE`과 같은 폴더의 `routines.json`)에 저장해야 하며(**shall**), 응답 전에 원자적으로(임시 파일 + 이름 바꾸기) 써 둔다. 쓰기가 실패하면 메모리 값은 그 요청 전 그대로이고 500 `routine_save_failed`로 답한다. 변경 연산 하나(읽기 → 검사 → 바꾸기 → 저장 → 발행)는 다른 변경 연산과 겹치지 않게 한 줄로 실행한다. `ROUTINES_FILE`이 `DATA_FILE`과 같은 경로로 풀리면 기동을 거절한다. 서버를 다시 띄우면 같은 목록이 읽힌다(`design.md` D2).
- **REQ-006** [Unwanted] 서버는 `design.md` D7 규칙을 지나지 않는 `openUrl`을 저장해서는 안 되며(**shall not**), 허용은 글자 그대로 `https://`로 시작하고 호스트가 있으며 사용자 정보가 없는 주소와, `scheme://` 꼴이면서 scheme이 거절 목록에 없는 앱 주소뿐이다. `http`, `javascript`, `data`, `file`, `intent`, 전화·문자·메일·영상 통화 계열(`tel`, `telprompt`, `sms`, `mms`, `mailto`, `facetime`, `sip`, `callto` 등), 앱 설치·설정·단축어 계열(`itms-services`, `itms-apps`, `market`, `shortcuts`, `prefs` 등)은 400이다. 주소 해석 중 예외도 거절로 처리한다. 오류 응답과 로그에 입력한 주소를 되풀이하지 않는다. 다듬은 뒤 빈 문자열은 주소 없음(`null`)으로 본다.
- **REQ-007** [Unwanted] 서버는 반복을 10개(켜짐·멈춤 합계)보다 많이 가져서는 안 되며(**shall not**), 11번째 만들기는 409 `routine_limit`이며, 동시에 들어온 만들기도 한도를 넘기지 못한다(OD-11). 이 한도는 iOS의 예약 알림 64개 한도 안에 알림 계획을 두기 위함이다(`design.md` D5).
- **REQ-008** [Unwanted] 반복 모듈은 `providers`·`brain`·`services`·`places`·작업 저장소를 가져와서는 안 되며(**shall not**), HTTP 계층은 구체 반복 저장소를 모르고, 반복 데이터에 `any`를 쓰지 않는다. 서버 로그(요청 로그 포함)에는 반복의 제목·주소·일정이 나오지 않는다. 이 규칙은 구조 시험과 로그를 붙잡는 시험으로 확인한다(`design.md` D2).
- **REQ-009** [Unwanted] 이 SPEC은 기존 `/v1` 경로·요청·응답(작업 목록·작업 하나·만들기·접수·장소 검색·설정)과 WebSocket 스냅숏의 키를 바꿔서는 안 되며(**shall not**, 에픽 D-1), `CallTask`에 `kind`를 더하지 않는다(OD-9). 기존 시험은 `acceptance.md` AC-024 표의 "더하기만" 행 밖에서는 수정 없이 통과해야 한다(에픽 D-2).

### 3.2 `kolbi_core` — 순수 계산과 호환

- **REQ-010** [Ubiquitous] `kolbi_core`의 `nextOccurrence(schedule, after)`는 서울 고정 +09:00 벽시계로 `after`보다 엄격히 뒤의 첫 회차를 UTC로 돌려줘야 하며(**shall**), 매월 29~31일은 짧은 달에 그 달 마지막 날로 옮긴다(OD-6). `design.md` D4 표의 열여섯 줄을 고정 기대값으로 시험한다.
- **REQ-011** [Ubiquitous] `kolbi_core`의 `alarmPlanFor(routines, now)`는 켜진 반복만으로 예약 요청 목록을 만들어야 하며(**shall**), 매일 1개, 매주는 요일마다 1개(7요일이면 1개), 매월 1~28일 1개, 매월 29~31일은 다음 두 회차를 한 번 알림으로 만든다. 결과는 60개를 넘지 않고, 같은 입력에 같은 결과다(`design.md` D5).
- **REQ-012** [Unwanted] 알림 문구 함수 `reminderTextFor`의 결과(제목·본문)에는 금액, 전화번호 꼴, 숫자 넷 이상의 사슬, 여는 주소, 작업 이름·대화 내용이 있어서는 안 된다(**shall not**). 제목은 "{가린 제목} 시간이에요", 본문은 고정 문장이다(04 §13.3 잠금 화면 문구 검사 방식, OD-8, `design.md` D6).
- **REQ-013** [Ubiquitous] `kolbi_core`는 반복 JSON을 예외 없이 읽고(모르는 `freq`·칸은 건너뜀), `RoutinesRepository.parseEvent`로 `routine.updated`·`routine.deleted`만 읽어야 하며(**shall**), 기존 `CallsRepository.parseEvent`는 반복 이벤트에 `null`을 돌려주는 지금 동작을 그대로 지킨다(옛 앱 호환 증명, `design.md` D3).
- **REQ-014** [Ubiquitous] 작업 종류 등록부에는 `call`과 함께 `reminder` 서술자와 표시자(종 아이콘)가 등록되어야 하며(**shall**), `kind`가 `reminder`인 작업은 "알 수 없는 작업" 대신 종 아이콘 행으로 보인다. `TaskGroups.routines`는 지금처럼 빈 목록으로 둔다(`design.md` D8.4).

### 3.3 앱 — 화면

- **REQ-015** [State-driven] **While** 업무 탭이 열려 있으면, 앱은 "반복" 묶음에 반복 카드(CMP-24: 종 아이콘·제목·일정 글자·"켜짐"/"일시정지", 켜진 것은 다음 알림 시각 순, 멈춘 것은 뒤)와 [반복 알림 만들기]를 보여야 하며(**shall**), 목록을 아직 받지 못했거나 비었거나 실패했거나 옛 서버(404)면 지금 문장 "반복할 일을 만들면 여기에 모여요"를 그대로 보인다. [반복 알림 만들기]는 목록을 받았을 때만 보인다. 작업이 없어도 반복이 있으면 빈 상태 대신 묶음 화면이다(`design.md` D8.3, D9.1).
- **REQ-016** [Event-driven] **When** 사용자가 [반복 알림 만들기]를 누르거나 비서가 알림 부탁을 알아보면, 앱은 반복 설정 시트(SCR-H06, CMP-25)를 열어 제목·반복(매일·매주 요일·매월 날짜)·시각·여는 곳(선택)·L0 안내("알림을 드리고, 처리는 직접 해 주세요…")·[저장]을 보여야 하며(**shall**), 저장하면 `POST /v1/routines` 뒤 시트를 닫고 "업무의 반복에 넣었어요"를 알린다. 여는 곳은 앱에서도 `design.md` D7로 먼저 확인한다. 문구 전체는 D9.2·D12다.
- **REQ-017** [Event-driven] **When** AI 비서에 보낸 문장이 `kolbi_core`의 `reminderDraftFor`로 알림 부탁으로 읽히면(알림 요청 말 + 반복 말, 전화 말 없음), 앱은 프로필 확인과 `/v1/intake` 호출 없이 그 값으로 채운 H06을 비서 위에 열어야 하며(**shall**), 그 밖의 문장은 지금 흐름(장소 선택 또는 계획 카드)을 그대로 탄다. 규칙과 예시 열여섯 줄은 `design.md` D10이다(OD-3).
- **REQ-018** [Event-driven] **When** 사용자가 반복 카드를 누르면, 앱은 반복 상세(SCR-T07, `/routines/:id`)를 열어 일정·켜짐 스위치·"다음 알림 …" 또는 "일시정지 중이에요"·여는 곳·[시각 바꾸기]·[반복 바꾸기]·[여는 곳 바꾸기]·[반복 작업 지우기]를 보여야 하며(**shall**), 스위치는 멈추기·다시 켜기를, 지우기는 확인 뒤 `DELETE`를 부른다. 실패하면 스위치를 되돌린다(`design.md` D9.4).

### 3.4 앱 — 알림 예약과 누름

- **REQ-019** [Event-driven] **When** 앱이 시작되거나, 앱이 반복을 바꾸는 요청이 성공하거나, `routine.updated`·`routine.deleted`를 받거나, 실시간 채널이 다시 이어져 목록을 새로 읽으면, 앱은 알림 예약기에 "모두 지우기 → `alarmPlanFor`의 목록 전부 걸기"를 해야 하며(**shall**), 그래서 멈춘 반복과 지운 반복의 예약은 남지 않는다. Android 예약 방식은 부정확(`inexactAllowWhileIdle`)이다(OD-2).
- **REQ-020** [Event-driven] **When** 반복 저장이 성공했을 때 OS 알림이 꺼져 있고 앱이 기억하는 "물었음" 값(`SharedPreferences`)이 아직 없으면, 앱은 OS 권한 창 전에 사전 안내(CMP-23: "정한 시각에 알려 드리려면 알림 허용이 필요해요. 알림에는 제목만 보이고 금액이나 번호는 보이지 않아요." + [계속])를 보여야 하며(**shall**), [계속]을 누르면 "물었음"을 기록한 뒤 OS 요청을 한다. 요청 뒤에도 꺼져 있거나 "물었음"이 이미 있으면 반복은 저장된 채로 두고 업무 탭 반복 묶음과 T07에 "알림이 꺼져 있어 알려 드릴 수 없어요. 설정에서 콜비 알림을 켜 주세요."를 보이며 다시 묻지 않는다(OD-7). OS에서는 켜짐·꺼짐만 읽고(`permission_handler`를 쓰지 않음), 앱 시작·T07 열기 때 켜짐으로 바뀌어 있으면 안내를 거두고 맞춘다(`design.md` D9.3).
- **REQ-021** [Event-driven] **When** 사용자가 반복 알림을 누르면, 앱은 그 반복이 있고 켜져 있으며 여는 곳이 `design.md` D7을 지나면 외부 앱·사이트로 열어야 하며(**shall**), 반복이 없거나 멈춤이거나 여는 곳이 없거나 거절이거나 열기에 실패하면 열지 않고 T07(없으면 "이 반복 알림은 지워졌어요")을 연다. 앱이 알림으로 켜진 경우도 같으며, 반복 목록을 2초 안에 받아 그 반복이 켜져 있음을 확인하지 못하면 페이로드의 주소를 열지 않고 그 반복의 T07을 연다(`design.md` D9.5).
- **REQ-022** [State-driven] **While** 이 기기에서 알림을 예약할 수 없으면(웹, 플러그인 없음), 앱은 반복 만들기·고치기·멈추기·지우기를 그대로 할 수 있게 하고 H06·T07에 "이 기기에서는 알림을 받을 수 없어요. 휴대폰 앱에서 받을 수 있어요."를 보여야 하며(**shall**), 예외를 내지 않는다.
- **REQ-023** [Ubiquitous] 로컬 알림 패키지와 `timezone`은 `app/lib/features/routines/alarms/`의 플랫폼 예약기 파일 하나에서만, `url_launcher`는 같은 폴더의 주소 열기 파일 하나에서만 가져와야 하며(**shall**), `kolbi_core`·`kolbi_ui`는 셋을 가져오지 않는다. Android 선언은 `RECEIVE_BOOT_COMPLETED`와 플러그인 수신기 둘을 더하고 `SCHEDULE_EXACT_ALARM`·`USE_EXACT_ALARM`은 넣지 않는다. 위젯 시험은 가짜 예약기·가짜 주소 열기만 쓰고 실제 OS 알림을 띄우지 않는다(에픽 D-6).

### 3.5 접근성

- **REQ-024** [Ubiquitous] H06·T07·업무 탭 반복 묶음·알림 사전 안내는 `androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`, `textContrastGuideline`을 통과하고 360×640·글자 크기 2.0에서 넘침 없이 그려져야 하며(**shall**), 반복 칩은 단일 선택 그룹, 요일 칩은 선택 상태를 읽고, 반복 카드는 "{제목} 알림, {일정}, {켜짐|일시정지}"를 하나로 읽으며, 화면마다 채운 버튼은 하나 이하다(04 DP-2·§13.3).

## 4. 비기능 제약

- 로컬 알림 패키지 사실(공식 문서로 확인, `research.md` R1): `zonedSchedule` + `matchDateTimeComponents`(`time`·`dayOfWeekAndTime`·`dayOfMonthAndTime`), Android `inexactAllowWhileIdle`, 재부팅 수신기, 디슈가링 2.1.4, iOS 64개 한도, 웹은 예약·반복 불가. 22.3.3은 `compileSdk` 36·Flutter 3.38.1 이상, 23.x는 `compileSdk` 37·Flutter 3.44 이상. 이 앱(AGP 9.3.1, UIScene)에서 22.3.3이 실제로 빌드되고 알림 누름·시작 누름이 오는지는 확인하지 않았고 M6에서 확인한다.
- 새 앱 의존 셋(OD-1): `flutter_local_notifications` 22.3.3, `timezone` 0.11.2, `url_launcher` 6.3.3. SwiftPM 빌드·권한 창·예약 동작은 run의 알림 마일스톤 첫 작업에서 확인하고 `progress.md`에 기록한다. 서버는 새 의존이 없다.
- 시험은 가짜 예약기·가짜 주소 열기·`InMemoryRoutineStore`·임시 디렉터리의 JSON 저장소만 쓴다(에픽 D-6). 사진 비교 시험을 쓰지 않는다.
- 문구는 해요체, 04 §2.2 금지 문구를 쓰지 않는다.
- 서식은 이 SPEC이 만들거나 고친 파일에만 적용한다(에픽 D-5). HEAD에서 이미 서식 밖인 파일은 전체 재배치를 피한다.
- 개발 서버는 실제 통화(KAT)에 쓰인다(에픽 D-11). run은 그 서버를 멈추거나 다시 시작하거나 그 데이터·설정을 건드리지 않는다. 로컬 확인은 따로 띄운 서버(`CALL_PROVIDER=simulated`, 임시 `DATA_FILE`, 다른 포트를 명령에 직접 줌)로만 하며 `server/.env`는 읽거나 불러오지 않는다. 반복 파일은 `DATA_FILE` 옆에 생기므로 임시 `DATA_FILE`이면 개발 서버의 `data/`에 쓰이지 않는다(OD-4).
- 개발 서버에 이 SPEC을 배포하면 같은 폴더에 `routines.json`이 새로 생긴다. 배포는 이 SPEC 밖(소유자 일)이다.

## 5. Open Decisions

모든 항목은 2026-11-29 소유자가 권장값 그대로 확정했다. 0.1.1에서 OD-5의 거절 목록을 소유자 의도("https와 앱 주소만, 전화·문자·메일 등은 막음") 안에서 넓혔다. 개발자가 아니어도 판단할 수 있게 "무엇이 달라지는지"를 함께 적었다.

| ID | 결정 사항 | 상태 | 권장 기본값과 고를 때 알아 둘 점 |
|----|-----------|------|-------------|
| OD-1 | 로컬 알림 패키지 | 결정(2026-11-29 소유자, 권장값) | `flutter_local_notifications` 22.3.3(+ `timezone` 0.11.2, 열기는 `url_launcher` 6.3.3). 가장 널리 쓰이고 iOS SwiftPM·웹을 지원한다. 최신 23.x는 Android 빌드 도구(SDK 37)를 새로 내려받아야 하고 나온 지 일주일이 안 됐다. 22.3.3의 요구 조건(`compileSdk` 36, Flutter 3.38.1 이상)은 지금 설정과 맞는다. 실제 빌드(AGP 9.3.1)와 UIScene 앱에서의 동작은 M6에서 확인한다. 대안 `awesome_notifications`는 확인하지 않았다 |
| OD-2 | 정시 알림(정확한 알람)을 쓸지 | 결정(2026-11-29 소유자, 권장값) | Android는 "대략 그 시각"(부정확) 예약. 추가 권한 창이 없고 구글 플레이 심사 걱정이 없다. 대신 Android에서는 정한 시각보다 늦게(공식 문서상 대개 1시간 안, 절전 중이면 더) 올 수 있다. iOS는 정시다. "정시에 꼭" 받으려면 사용자에게 "알람 및 리마인더" 권한을 따로 받아야 하고(새 설치는 기본 꺼짐), 이는 별도 개정으로 한다 |
| OD-3 | 반복 알림을 만드는 길 | 결정(2026-11-29 소유자, 권장값) | 두 길: 업무 탭 [반복 알림 만들기]와, 비서에 "매일 밤 9시에 ○○앱 출석 알려 줘"처럼 말하면 앱 규칙이 알아보고 채운 시트를 바로 엶. 이때 문장은 서버로 가지 않는다. 서버 AI 접수(`/v1/intake`)에 알림 판단을 더하는 안은 고르지 않음 — 장소 찾기에서는 앱 규칙이 부족해 나중에 서버 AI로 바꾼 일이 있으니, 화면 검토에서 놓치는 문장이 많으면 같은 방식으로 개정한다 |
| OD-4 | 반복을 어디에 두고 알림을 어떻게 맞출지 | 결정(2026-11-29 소유자, 권장값) | 서버의 별도 파일(작업 파일 옆 `routines.json`)에 두고, 앱은 켤 때·바뀔 때마다 서버 목록으로 기기 알림을 모두 다시 건다. 그래서 다른 기기에서 지우거나 멈춰도 다음에 앱을 열면 반영된다. 앱이 꺼져 있는 동안 다른 기기에서 지운 알림은 한 번 더 울릴 수 있고, 누르면 "지워졌어요"로 보인다 |
| OD-5 | 누르면 열 수 있는 주소 | 결정(2026-11-29 소유자, 권장값) | `https://` 사이트와 앱 주소(예: `kakaotalk://`)만. `http://`, `javascript:`, `file:`, `intent:`, 전화·문자·메일·영상 통화 주소(`tel:`, `telprompt:`, `sms:`, `mailto:`, `facetime:` 등)와 앱 설치·설정·단축어 주소(`itms-services:`, `market:`, `shortcuts:` 등)는 막는다(목록은 `design.md` D7). 서버가 저장 전에, 앱이 열기 직전에 같은 규칙으로 두 번 본다. 주소 없이 만들면 누를 때 콜비의 반복 화면이 열린다 |
| OD-6 | 시간대와 29~31일 | 결정(2026-11-29 소유자, 권장값) | 시간대는 한국 시간 고정(기기를 해외 시간대로 바꿔도 한국 시각에 울림). 매월 29~31일은 그 날이 없는 달에 말일에 울림(예: 31일 → 11월 30일), 시트에 "짧은 달은 마지막 날에 알려 드려요"를 보임. 다른 안: 그 달은 건너뛰기 |
| OD-7 | 알림 권한을 묻는 때와 거부했을 때 | 결정(2026-11-29 소유자, 권장값) | 처음 반복을 저장할 때 목적 문장을 먼저 보이고 OS 창을 띄운다(앱 시작 때 묻지 않음). 거부하면 반복은 저장되고 "알림이 꺼져 있어 알려 드릴 수 없어요…" 안내만 남으며 다시 묻지 않는다 |
| OD-8 | 잠금 화면에 보일 알림 글 | 결정(2026-11-29 소유자, 권장값) | 제목 "{반복 제목} 시간이에요", 본문 "눌러서 바로 열고, 처리는 직접 해 주세요." 제목 속 전화번호·금액·긴 숫자는 지워서 보인다. 더 조심하는 안: 제목 없이 늘 "콜비 반복 알림이에요"만 |
| OD-9 | 작업 종류 `reminder`를 서버 작업에 더할지 | 결정(2026-11-29 소유자, 권장값) | 서버 작업(`CallTask`)에는 더하지 않고, 앱 등록부에만 `reminder`를 등록한다. 기존 작업 응답이 한 글자도 바뀌지 않아 옛 앱 호환이 확실하다. 설계서 §3.4 행("서버 필드는 ROUTINE-001에서")은 sync에서 "회차 작업이 생기는 SPEC(F-ROUT-04)으로 미룸"으로 고친다 |
| OD-10 | 실시간 이벤트 모양 | 결정(2026-11-29 소유자, 권장값) | `routine.updated`(반복 전체 값)와 `routine.deleted`(id) 둘. 연결 때 스냅숏은 그대로 두고, 앱이 다시 이어질 때 목록을 새로 읽는다. 옛 앱은 모르는 이벤트를 버리므로 영향이 없다(시험으로 고정) |
| OD-11 | 반복 개수 한도 | 결정(2026-11-29 소유자, 권장값) | 10개(멈춘 것 포함). iOS는 예약 알림을 64개까지만 기억해서, 매주 여러 요일 반복이 많아도 넘치지 않게 한다. 11번째는 "반복 알림은 10개까지 만들 수 있어요" |
| OD-12 | 반복 상세(T07)의 범위 | 결정(2026-11-29 소유자, 권장값) | 일정·켜짐 스위치·다음 알림·바꾸기·지우기만. 04의 "지난 회차", "연속 5일 열었어요", "3회 무반응이면 계속 알려 드릴까요?"는 알림을 연 기록을 서버에 남겨야 해서 뒤로 미룬다 |

## 6. 추적성

| 요구사항 | 인수 기준 |
|----------|-----------|
| REQ-001 | AC-001 |
| REQ-002 | AC-002 |
| REQ-003 | AC-003 |
| REQ-004 | AC-004 |
| REQ-005 | AC-005 |
| REQ-006 | AC-006 |
| REQ-007 | AC-007 |
| REQ-008 | AC-008 |
| REQ-009 | AC-009 |
| REQ-010 | AC-010 |
| REQ-011 | AC-011 |
| REQ-012 | AC-012 |
| REQ-013 | AC-013 |
| REQ-014 | AC-014 |
| REQ-015 | AC-015 |
| REQ-016 | AC-016 |
| REQ-017 | AC-017 |
| REQ-018 | AC-018 |
| REQ-019 | AC-019 |
| REQ-020 | AC-020 |
| REQ-021 | AC-021 |
| REQ-022 | AC-022 |
| REQ-023 | AC-023 |
| REQ-024 | AC-024 |

`acceptance.md` AC-024는 접근성과 함께 기존 시험 변경 표·전체 회귀(REQ-009의 D-2 부분)를 담는다. REQ-009의 `/v1` 불변 부분은 AC-009가 맡는다.
