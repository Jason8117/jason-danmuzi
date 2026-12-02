# SPEC-SCHED-001 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_audit: review-1 FAIL 0.81 → 0.1.1; review-2 PASS 0.87, conditions applied → 0.1.2
spec_version: "0.1.2"
plan_complete_at: 2026-12-02
base_sha: 44f4e64   # main, Merge pull request #12 (SRV-001 completed)
branch: feat/SPEC-SCHED-001
worktree: wt-sched-001
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 25
ac_count: 25   # AC 번호 = REQ 번호. 연습 서버 전체 확인은 plan §D 완료 확인(번호 없음)
milestones: 6   # M1 서버 도메인, M2 서버 서비스·HTTP·실행기, M3 서버 AI, M4 kolbi_core, M5 앱 연락처, M6 앱 예약 화면과 회귀
planned_files:
  server_new: 5        # 소스 2 + 시험 3
  server_changed: 15   # 평가 자료 2, config.ts 포함
  kolbi_core_new: 5    # 소스 2 + 시험 3
  kolbi_core_ui_changed: 13   # kolbi_ui status_chip, autopilot.dart 포함
  app_new: 7           # 소스 5 + 시험 2
  app_changed: 18      # iOS 권한 빌드 설정 파일은 plan §A.3 결과에 따라
server_change: additive (/v1 더하기, 새 상태 값 scheduled는 OD-9)
new_dependency: flutter_contacts (앱, 버전은 run M5에서 확인·고정, OD-7)
open_decisions: 0   # OD-1~OD-10 모두 2026-12-02 소유자가 권장값 (A)로 결정
dev_server_coordination: required (D-11) — run은 따로 띄운 시뮬레이터 서버만, 병합하면 예약이 실제로 걸림
committed: true
```

- 작성: manager-spec, 2026-12-02. 작업 트리 `wt-sched-001`(브랜치 `feat/SPEC-SCHED-001`, base `44f4e64`).
- 입력: `docs/product/12_IMPLEMENTATION_PLAN.md` §1.2, §2.11, §5; `11_ARCHITECTURE.md` §4.6; `.moai/specs/SPEC-SRV-001/{spec,design,progress}.md`; 에픽 overview §4.6(CHAT-002의 넘긴 일); 서버 `callService.ts`·`stateMachine.ts`·`types.ts`·`seoulTime.ts`·`prompts.ts`·`app.ts`·`schemas.ts`·`index.ts`·`routines/*`; 앱 `assistant_screen.dart`·`chat_call_start.dart`·`confirm_card.dart`·`inbox_screen.dart`·`routines/alarms/*`·`architecture_test.dart`; kolbi_core `call_models.dart`·`intake_models.dart`·`alarm_plan.dart`·`task_groups.dart`.
- 소유자 결정(오케스트레이터가 전달, 2026-12-02 이전): 사람 상대는 "휴대폰 주소록을 찾거나 없으면 전화번호를 물어봐", 서버 수정 허용, AI 우선(걸 시각은 서버 모델 `callAt`), 연락처 읽기는 R1, 통화 규칙은 그대로, 확인은 따로 띄운 시뮬레이터 서버로만(D-11).
- 확인한 것: research.md R1~R8의 줄 번호와 함수 이름(base에서 직접 읽음). 2026-12-03은 목요일(`date`로 확인, 예시 요일에 씀).
- 확인하지 못한 것: 시험 실행(기준선은 run M1에서 잼), `flutter_contacts` 최신 판·플랫폼 요구(네트워크 조회 안 함), Node 긴 타이머 동작(문서 지식, 실행 안 함), 기능 간 import 규칙 아래 알림 계획 합치기 자리(S-4), 사람 상대 AI 전화의 기록 고지 법 해석(S-3).
- 읽지 않은 것: `server/.env`. 개발 서버는 건드리지 않음. 서버를 띄우지 않음.

## 소유자 결정 (2026-12-02, 모두 권장값 (A))

| OD | 결정 |
|---|---|
| OD-1 실행 위치 | (A) 서버 예약 실행기 |
| OD-2 늦은 창 | (A) 10분, 넘으면 `missed` |
| OD-3 걸기 전 확인·알림 | (A) 예약할 때 확인 한 번 + 거는 시각 기기 알림(정보만) |
| OD-4 한도 | (A) 1분~30일, 걸지 않은 예약 20개 |
| OD-5 늦은 밤·이른 아침 | (A) 22~07시 안내 줄만, 막지 않음 |
| OD-6 연락처 맞추기 | (A) 서버 AI `contactQueries` + 기기 얕은 비교, 주소록은 기기 밖으로 나가지 않음 |
| OD-7 패키지 | (A) `flutter_contacts` + 기존 `permission_handler` |
| OD-8 사람 상대 통화 내용 | (A) 말 전하기만, AI임을 밝힘, 녹음 안내 없음 |
| OD-9 옛 앱 호환 | (A) 옛 앱이 `scheduled`를 실패로 읽는 것을 받아들임 |
| OD-10 거는 시각의 시작 실패 | (A) 자리 없음은 늦은 창 안에서 다시 봄, 그 밖의 실패는 `failed`·`schedule_blocked`와 이유 문장 |

spec 0.1.3에 기록(§5 상태 "결정됨", HISTORY 행), 상태 draft → in-progress.

## plan-audit 1회차 반영 (2026-12-02, spec 0.1.1)

- 보고서: `/Users/jason/Documents/Jason-Danmuzi/Jason-Danmuzi/.moai/reports/plan-audit/SPEC-SCHED-001-audit-1.md`(FAIL 0.81, must-pass MP-S 실패).
- M1: 시각·예약 한도 검사를 같은 키 찾기 뒤(`create` 안, 번호 검사 다음)로 옮김. REQ-002·003·004, design §3.1 차례를 코드(`app.ts:220-241`, `callService.ts:262-296`)에 맞춤. AC-004 4행(1분 5초 예약 → 10초 뒤 같은 키 재전송 → 200 재생)·5행.
- M2: OD-10 더함. REQ-005 자리 확인(발신 전 자동 시작 업무 포함), REQ-025·AC-025(시작 실패 다섯 경우, `awaiting_approval`에 남지 않음). `awaiting_approval → failed` 전이를 예약에서 온 업무만 씀.
- S1: REQ-015 (2)(3), AC-015 (a)(e)(h). `callAt` 요청은 `autoStart` 없음, `scheduled_calls`가 있을 때만 `callAt`, 응답이 `scheduled`가 아니면 취소.
- S2: REQ-005·006·008·009·016, design §4(한 번에 하나, id 다시 읽기, 한 동기 구간), AC-005 (e)(f)(g), AC-008·009 실행기가 먼저 건 행, AC-016 409·네트워크 문구.
- S3: REQ-015 (1), AC-015 (f)(g), AC-012 끝 문장. 지금 바로 거는 사람 상대 통화에도 `targetKind`.
- S4: REQ-011 한 규칙, REQ-020 옛 서버 앱 기본값, design §3.4, AC-011 표.
- S5: REQ-019 맞추기 계기, design §7(`AlarmRequest.taskId`, `scheduledCallNoticesProvider`, `routine_feed.dart` `_taskIdOf`), AC-019 취소·바꾸기 뒤 다시 맞춤, spec §7 S-4 고침(`approval_listener.dart:7-8`).
- S6: plan §B.5·§B.7·§B.8에 `chat_layout`·`task_steps`·`chat_approval`(바뀌지 않음 확인)·`status_chip`·`call_detail_screen`·`history_screen`·`home_screen`(감사가 짚은 `:112`는 `LiveStatus` `switch`라 바뀌지 않을 것으로 봄), design §6.5, REQ-017, AC-017.
- S7: REQ-007 `SCHEDULER_ENABLED`·시작 로그, spec §4 "`DATA_FILE` 하나에 서버 하나", S-1 서술 고침, AC-007·010.
- S8: REQ-014 범위 밖이면 [예약하기] 꺼짐과 안내 줄, AC-014 (d)(e).
- S9: plan §A.3 M5 첫 확인(버전, iOS 권한 빌드 설정, 기기 수동 확인), spec §7 S-7. 사실로 적지 않고 가설로 둠.
- S10: REQ-025·design §4, `assertWithinLimits` 하루 한도를 `this.clock()`으로, AC-025 (e).
- 사소: EARS 라벨(REQ-007 Event-driven, REQ-018 State-driven, REQ-022 Ubiquitous "shall not"), 달력 왕복 검사(AC-002 행 둘), 예약 만들기·취소·바꾸기 응답 전 `flush()`(spec §4·S-6, AC-002·008·009), 서울 도우미 다시 씀(REQ-013, plan §B.4, grep), 짧은·긴 표시 두 꼴(REQ-013, AC-013 표), 알림 문장 "…전화를 걸 시각이에요"(REQ-019, OD-3 대가).
- 옛 AC-025(연습 서버 전체 확인)는 plan §D 완료 확인으로 옮기고 AC-025는 REQ-025에 씀.
- 이번에도 시험·서버는 돌리지 않았다. 새로 확인한 것: 인용 줄(`autopilot.dart:112-127`, `approval_listener.dart:7-8`, `routine_feed.dart:64`, `taskStore.ts:91`, `callService.ts:508-515`·`:594`, `routines_controller.dart:174-181`, `follow_up.dart:8`, `reminder_text.dart:71`·`:76`, `chat_layout.dart:58`·`:213`, `task_steps.dart:68`, `call_detail_screen.dart:193`·`:281`, `history_screen.dart:14`, `status_chip.dart:32-40`, `home_screen.dart:112`), `app/ios` 목록, 2027-01-01 금요일(`date`).

## plan-audit 2회차 (2026-12-02, spec 0.1.2)

- plan audit 2 PASS 0.87, conditions applied. 보고서 `/Users/jason/Documents/Jason-Danmuzi/Jason-Danmuzi/.moai/reports/plan-audit/SPEC-SCHED-001-audit-2.md`.
- S-A: 자리 세기 = 통화 중 업무 + 이 프로세스의 메모리 `starting` 집합(실행기가 `planning`으로 바꿀 때 넣고 `dialing`·끝남·막힘·되돌림 때 뺌). 오래 남은 `awaiting_approval`·`autoStartBlocked`·재시작 전 업무는 세지 않음(REQ-005, design §4, AC-005 (h)(i)).
- S-B: REQ-002 달력 왕복 검사를 "원문의 오프셋으로"로 고침(`Z`는 오프셋 0, `…T01:00:00Z` 유효).
- 사소: 예약 알림은 따로 맞추는 길(`replaceCallNotices`, id 10000 이상, 8개), 반복 알림은 자기 범위·56개로(REQ-019, design §7, AC-019). `scheduled_calls`는 `SCHEDULER_ENABLED`일 때만 알리고, 앱은 꺼진 서버의 예약 카드에 "이 서버는 지금 예약 전화를 걸지 않아요"(REQ-010·016, AC-010·016). 종료 중 503과 재시작 때 발신 전 예약 업무는 `scheduled`로 되돌림(REQ-007·025, AC-007). 예약 분기 전용 전이 세 개의 사용처 시험(AC-025 (f)).
- 시험·서버는 돌리지 않았다.

## §E.2 Run-phase Evidence

### 사전 확인과 기준선(2026-12-02, HEAD `df29c17`, 계획 기준 `44f4e64`)

- 작업 폴더 `wt-sched-001`, 브랜치 `feat/SPEC-SCHED-001`. 출력 전문 `.moai/state/verify/SPEC-SCHED-001/baseline/`(로컬, gitignore).
- 서버 vitest 660 통과(37 파일), `tsc --noEmit` exit 0. kolbi_core `dart test` +320, `dart analyze` 문제 없음. kolbi_ui `flutter test` +95. 앱 `flutter test` +460. 저장소 루트 `flutter analyze` 정보 1건(`app/test/support/fakes.dart:67:5 use_null_aware_elements`, exit 1).
- `server/.env`는 읽지 않음. 소유자 개발 서버(8787)는 건드리지 않음. `npm run dev`/`npm start`는 쓰지 않음.

### 마일스톤과 커밋(푸시하지 않음)

| M | 커밋 | 내용 |
|---|---|---|
| (문서) | `188a38b` | 소유자 결정 OD-1~OD-10 기록, spec 0.1.3, status draft → in-progress |
| M1 | `7e533a0` | `scheduled` 상태·전이, `validCallAt`(달력 왕복)·`dueDecision`, `callAt`·`targetKind`·`missed`·`schedule_blocked`, 재시작 복구 거름 |
| M2 | `fe6718a` | `callAt` 만들기(같은 키 뒤 검사)·`flush`, `reschedule`, 취소 `flush`, `ScheduleRunner`, 자리 세기(`starting` 집합), 늦은 창, `schedule_blocked`, 주입 시계 하루 한도, `SCHEDULER_ENABLED`, 시작 로그, 종료 단계 0 |
| M3 | `4d525f8` | `contactQueries`(프롬프트·AiBrain·한 규칙), 사람 상대 지시문·첫 말·규칙 계획, 평가 행 넷과 채점 줄 |
| M4 | `ca8b366` | kolbi_core 모델·서울 표시·조용한 시간·범위·예정 묶음·단계·대화 단계·이유 줄·`matchContacts`·알림 계획, kolbi_ui 상태 칩, 앱 컴파일용 `switch` |
| M5 | `cac8981` | `flutter_contacts` 2.6.0, 연락처 포트·어댑터·허락 시트·고르기 카드, 번호 묻기 대체, 플랫폼 선언, 구조 시험 |
| M6 | `554444b` | 예약 모드 확인 카드·시간 시트, 출입구 규칙, 대화 업무 카드 예약 상태, 업무 탭 예정·상세·기록 칩, 예약 알림 맞추기·누름 |

### M5 첫 확인(plan §A.3)

1. `flutter_contacts`: 로컬 pub 캐시에 없어 plan §A.3 1번대로 pub.dev API(`/api/packages/flutter_contacts`)를 읽음. 최신 안정판 2.6.0(2026-10-03 게시), 요구 Dart `^3.12.0`·Flutter `>=3.44.0`(지금 3.50.1), Android `minSdk 24`·`compileSdk 36`(앱은 `flutter.minSdkVersion` = 24), iOS 13.0(앱 15.0), 플랫폼 iOS·Android·macOS(웹 없음), Swift 패키지 지원. `app/pubspec.yaml`에 `2.6.0`으로 고정, `flutter pub get`이 이 패키지 하나만 내려받음(pubspec.lock에 그 항목만 더해짐). 오프라인으로는 받을 수 없었음(캐시에 없음) — 계획의 확인 단계라 네트워크로 받음.
2. iOS 권한 빌드 설정: 이 앱은 CocoaPods가 아니라 Swift 패키지(`FlutterGeneratedPluginSwiftPackage`)로 빌드한다. `permission_handler_apple` 9.6.5의 `Package.swift`는 `PERMISSION_CONTACTS`를 앱 `Info.plist`에 `NSContactsUsageDescription`가 있으면 켠다(환경 변수로도 가능, Xcode.app 빌드는 `PERMISSION_HANDLER_INFO_PLIST`가 필요하다는 주석). 그래서 따로 둘 빌드 설정 파일은 없고 `Info.plist` 키 하나로 충분하다(지금 받아쓰기 권한과 같은 방식). 실기기로 확인하지는 않음(아래 3).
3. 기기 수동 확인(허락 시트 → OS 권한 → 연락처 하나 찾기): **하지 못함**. 이 run에는 iOS 시뮬레이터·실기기 조작 수단을 쓰지 않았다. 남은 확인 항목.

### RED 증거(`.moai/state/verify/SPEC-SCHED-001/red/`, 로컬)

| 파일 | 내용 |
|---|---|
| `M1-server-red.txt` | `schedule.ts` 모듈 없음 + 재시작 복구 행 실패 |
| `M2-server-red.txt` | `scheduler.ts` 없음(두 시험 파일 로드 실패) + `SCHEDULER_ENABLED`·종료 단계 시험 실패 |
| `M3-server-red.txt` | 14 실패(`contactQueries`·사람 상대 지시문·첫 말·규칙 계획) |
| `M3-eval-red.txt` | 평가 `contactQueries` 행·채점 줄 시험 실패 |
| `M4-kolbi_core-red.txt` | 새 시험 셋이 새 API 없음으로 로드 실패 |
| `M5-app-red.txt` | `contacts_test.dart` 로드 실패(포트 없음) + 구조 시험 두 행 실패 |
| `M6-app-schedule_test-on-M5-tree.txt` | **시험을 코드 뒤에 씀(정직하게 적음)**. M5 커밋(`cac8981`)을 임시 작업 트리로 꺼내 `schedule_test.dart`와 고친 가짜를 넣어 돌림: +7 -24 실패. 임시 트리는 지움 |

### AC 결과표(HEAD `554444b`)

| AC | 결과 | 시험 |
|---|---|---|
| AC-001 | PASS | `server/src/domain/schedule.test.ts` "scheduled state machine" 셋; 기존 `domain.test.ts` 그대로 |
| AC-002 | PASS | `server/src/http/schedule.test.ts` "POST /v1/tasks with callAt" 표 12행·번호 먼저·`autoStart:false` 무시·저장 파일 원문; `domain/schedule.test.ts` `validCallAt` 16행 |
| AC-003 | PASS | `http/schedule.test.ts` "pending schedule limit" |
| AC-004 | PASS | `http/schedule.test.ts` "Idempotency-Key with callAt" 1~5 |
| AC-005 | PASS | `services/scheduler.test.ts` (a)~(i) |
| AC-006 | PASS | `services/scheduler.test.ts` "late window" (a)(b)(c); `domain/schedule.test.ts` `dueDecision` |
| AC-007 | PASS | `scheduler.test.ts` "restart, shutdown and SCHEDULER_ENABLED" 다섯; `callService.test.ts` "restart recovery keeps schedules"; `config.test.ts` SCHEDULER_ENABLED; `shutdown.test.ts` 실행기 먼저 멈춤; 수동 짝은 아래 "완료 확인" |
| AC-008 | PASS | `http/schedule.test.ts` "cancel and delete a schedule" 둘 |
| AC-009 | PASS | `http/schedule.test.ts` "POST /v1/tasks/:id/reschedule" (a)~(f)·503 |
| AC-010 | PASS | `http/schedule.test.ts` "features and task output" 셋 |
| AC-011 | PASS | `http/srvIntake.test.ts` "contactQueries" (a)~(g)·프롬프트·규칙 해석기; `brain/models/eval.test.ts` "contactQueries rows"; `npm run eval -- --offline` exit 0, `intake: contactQueries first: 4/4` |
| AC-012 | PASS | `brain/prompts.test.ts` "person calls" 다섯(업체·없음 지시문 SHA-256 base와 같음) |
| AC-013 | PASS | `kolbi_core/test/seoul_time_test.dart` 표 8행(UTC·지역 입력), `schedule_models_test.dart` 모델·요청 JSON; grep: `Duration(hours: 9)`는 `follow_up.dart:8` 하나, `package:timezone`은 스케줄러 하나 |
| AC-014 | PASS(부분, 아래 다른 점 9) | `app/test/schedule_test.dart` "the schedule card" (a)(b)(c)(d)(e)·옛 서버 |
| AC-015 | PASS | `schedule_test.dart` "[예약하기] and [지금 걸기]" (a)~(h); core `schedule_models_test.dart` NewCallRequest |
| AC-016 | PASS | `schedule_test.dart` "the schedule in the chat card" 일곱 |
| AC-017 | PASS(부분, 다른 점 10) | `schedule_test.dart` "the tasks tab and the detail screen" 둘; core `groupTasks 예정`; kolbi_ui `status_chip_test.dart` 표 행 |
| AC-018 | PASS | `schedule_test.dart` "quiet hours" (a)~(d)(카드와 시트); core `seoul_time_test.dart` |
| AC-019 | PASS | `schedule_test.dart` "call notices" 넷; core `schedule_models_test.dart` "call notices"; `kolbi_core/test/routines_test.dart` 56개 행(바꿈) |
| AC-020 | PASS(시험), 기기 수동 확인 못 함 | `app/test/contacts_test.dart` "found in the contacts" (a)~(d)·[번호 직접 입력] |
| AC-021 | PASS | `contacts_test.dart` "falls back to asking for the number" (a)~(e)·`intake_target` 없음 |
| AC-022 | PASS | `architecture_test.dart` "only the contacts adapter imports flutter_contacts"; `contacts_test.dart` (b)의 요청 본문·저장 기록 확인; `final/grep-checks.txt` 0줄 셋 |
| AC-023 | PASS | `schedule_test.dart` (a) 옛 문장 없음; `final/grep-checks.txt`: 더한 `RegExp(`는 연락처 맞추기의 공백·숫자 정리 둘뿐, 옛 문장은 옛 서버 분기 한 곳 |
| AC-024 | PASS | `kolbi_core/test/contact_match_test.dart` 여덟 |
| AC-025 | PASS | `scheduler.test.ts` "start failures at the scheduled time" (a)~(f); grep: `returnToSchedule`·`failSchedule` 호출은 `callAt` 확인 뒤뿐(`final/grep-checks.txt`) |

### 완료 확인(plan §D, 시뮬레이터 서버 8896, 스크래치 `DATA_FILE`)

- 명령: `env -i PATH HOME CALL_PROVIDER=simulated PORT=8896 HOST=127.0.0.1 DATA_FILE=<scratchpad>/sched-run/data.json npx tsx src/index.ts`(server/에서). 로그 사본 `final/sim-server{1,2,3}.log`.
- 1차: 시작 로그 `"scheduler":"on","scheduledTasks":0`, `/v1/config` features에 `scheduled_calls`. `POST /v1/tasks`(`callAt` = 80초 뒤, `Idempotency-Key`) → `scheduled`·`autoStart: true`, 저장 파일에 `scheduled`.
- 서버를 끄고 같은 `DATA_FILE`로 다시 켬(AC-007 수동 짝): 시작 로그 `"scheduledTasks":1`, `GET /v1/tasks`에 `scheduled` 그대로. 시각이 되자 로그 `"event":"fire","lateMs":3847`, 상태 `scheduled → in_progress → completed`(시뮬레이터 통화).
- `SCHEDULER_ENABLED=false`로 다시 켬: 시작 로그 `"scheduler":"off"`, features에 `scheduled_calls` 없음, 65초 뒤로 만든 예약이 시각 25초 지나도 `scheduled` 그대로.
- 서버는 확인 뒤 끔(8896 닫힘 확인). 8787은 건드리지 않음.
- **하지 못한 것**: 이 서버를 가리키는 웹 앱에서 확인 카드로 3분 뒤를 골라 [예약하기]를 누르는 화면 끝까지 확인(브라우저 조작 없음). 앱 쪽은 위젯 시험으로만 확인.

### 최종 측정(`final/`, HEAD `554444b`)

- 서버 vitest 759 통과(40 파일, 기준 660), `tsc --noEmit` exit 0, `npm run eval -- --offline` exit 0(해석 17/19 — 기존의 일부러 넣은 `callAt` 오탐 1·놓침 1, `contactQueries first: 4/4`).
- kolbi_core `dart test` +351(기준 +320), `dart analyze` 문제 없음. kolbi_ui `flutter test` +95(기준 +95, 표에 행만 더함). 앱 `flutter test` +503(기준 +460). 루트 `flutter analyze` 기준선 정보 1건 그대로(exit 1).
- 의존(`final/deps-diff.txt`): `app/pubspec.yaml`에 `flutter_contacts: 2.6.0` 한 줄, `pubspec.lock`에 그 항목 하나. 서버 `package.json`·lock 변경 없음.
- 변경 규모: `44f4e64..554444b` 96 파일, +6079 / -83(문서 포함).

### 계획과 다른 점

1. 첫 문서 커밋에서 spec.md 본문(§5 상태 열·머리말)과 HISTORY를 고침: 오케스트레이터 지시(소유자 결정 기록). 요구사항·인수 기준 본문은 그대로.
2. `contactQueriesFor`(REQ-011 한 규칙)를 `callService.ts` 대신 `domain/intake.ts`에 둠: 평가(`eval.ts`)가 같은 규칙으로 채점하려고. 규칙은 한 곳.
3. M3에서 `http/app.test.ts`의 해석 응답 키 목록에 `contactQueries`를 더함(plan §B.3에 없던 행).
4. 서버 `CreateTaskOptions.callAt`으로 시각을 넘김(design은 본문 필드만 적음). 지문은 zod 본문 전체라 `callAt`이 들어감.
5. 예약 실행기 로그: 실행기가 정한 결과는 실행기가, 발신 경로에서 난 `schedule_blocked`는 서비스가 `{taskId, event: "blocked", code}`로 남김.
6. M4 커밋에 앱 파일 셋(`chat_thread.dart`·`chat_cards.dart`·`call_detail_screen.dart`)과 `unit_test.dart` 라벨 표를 넣음: 새 enum 값으로 앱이 컴파일되지 않아 커밋 전 검사가 막기 때문. 상세 화면의 예약 표시·[예약 취소]도 이때 넣음.
7. kolbi_core에 계획에 없던 것: `withObjectParticleKo`(연락처 한 개 찾은 줄의 을/를), `AutoDialStart.targetKind`, `PlaceSearchStart.scheduleMode`·`callAt`·`forSchedule`, `ContactPickPrompt`·`ChatPromptKind.contactPick`과 그 안내 문구, `maskedForLockScreen`(알림 이름의 숫자 가림). places의 `withObjectParticle`은 그대로 둠(기능 간 import 금지).
8. 앱 `ChatTaskActions.say`, `isChatTask`(shell), `ScheduledCallAlarms` 위젯을 `app.dart` builder에 끼움(위젯 시험에서도 맞추기가 돌게). 알림 공급자는 design대로 `task_feed.dart`.
9. AC-014 (c)는 장소 후보 카드가 자동 고르기 없이 열리는 것까지만 위젯 시험으로 봄. 장소를 고른 뒤 예약 모드 카드가 열리는 것은 코드(`place_candidates_card.dart` `_choose`가 `scheduleMode`·`callAt`을 넘김)로만 확인.
10. AC-017의 "대화에 있으면 그 업무 카드로" 분기는 코드에 있으나(`isChatTask` → 비서 화면) 시험은 대화에 없는 경우(상세로)만 봄. "진행 중 칸 수 1"도 약하게 확인.
11. 시험 도우미를 고침: `chat_test.dart` `pumpChat(contacts:)`, `shell_support.dart` `pumpShell(overrides:)`, `fakes.dart` `reschedule`·`cancelErrors`, 가짜 알림 스케줄러의 범위 교체. `architecture_test.dart`의 기존 "speech and permission packages" 규칙에 연락처 어댑터 한 파일을 허용.
12. M6 위젯 시험은 코드 뒤에 씀(RED는 M5 트리에서 돌린 결과로 대신, 위 표).
13. 서식: 새 파일과 서식 차이가 늘지 않는 고친 파일만 `dart format`. `calls_controller.dart`·`call_detail_screen.dart`·`task_status_card.dart`·kolbi_ui `status_chip.dart`는 서식이 기존 줄을 크게 바꿔 서식 없이 둠.
14. `task_steps_test.dart`·`history_test.dart`·`live_call_test.dart` 등은 고치지 않아도 통과(plan §B.8 예상보다 적게 바뀜).

### 남은 위험·확인 못 한 것

- iOS·Android 실기기의 연락처 권한·찾기(AC-020 수동). Xcode.app으로 빌드할 때 `permission_handler`가 `Info.plist`를 못 찾으면 연락처 권한이 늘 거부로 읽힐 수 있음(패키지 주석) — CLI 빌드는 자동.
- 웹 앱으로 처음부터 끝까지 예약(plan §D 화면 부분).
- 예약 알림의 실제 OS 표시(플랫폼 어댑터의 id 범위 지우기는 가짜로만 확인).
- 병합 후 소유자 서버에 새 앱을 붙이면 예약이 실제로 걸림(S-1). 필요하면 `SCHEDULER_ENABLED=false`.
- 커버리지 수치 없음(커버리지 도구 없음, SRV-001과 같음).

### 오케스트레이터 브라우저 검토 반영(2026-12-02, 커밋 `5ba931d`)

검토 환경은 오케스트레이터의 연습 서버 8797과 웹 8790이다(이 run은 그 포트를 쓰지 않음). 예약 자체(예약 모드 카드, [예약하기], +1시간 바꾸기, 시각에 걸림 `lateMs 7641`)는 문제가 없었고, 아래를 고쳤다. RED 기록은 `.moai/state/verify/SPEC-SCHED-001/red/review-app-wording.txt`(+31 -5), `review-app-sending-line.txt`(1 실패)에 있다.

1. 예약 모드 확인 카드의 번호 칸 안내를 "번호만 알려 주시면 정한 시각에 걸게요."로 바꿨다. 지금 걸기 카드는 "…바로 걸게요." 그대로다.
2. [예약하기] 뒤의 대화 줄은 이제 "전화를 시작했어요"가 아니라 "{짧은 표시}에 {이름}에게 걸도록 예약했어요"(사람)나 "…{이름}에 걸도록 예약했어요"(장소)다. 저장 템플릿(`Summary.started`)은 바꾸지 않고, 예약일 때만 비서 말(`AssistantSaid`)로 남긴다. 지금 거는 전화는 기존 문장 그대로다. 에/에게는 받침과 상관없는 조사라 기존 을/를·이/가 도우미 대신 대상 종류(`targetKind`)로 고른다.
3. 같은 경로의 다른 문장도 맞췄다.
   - 보내는 동안의 카드 상태 줄: 예약은 "{이름} 예약을 보내고 있어요"다. 이전에는 "…전화를 걸고 있어요"였다.
   - 예약 업무 [취소] 성공: "예약을 취소했어요. 전화는 걸지 않아요"다.
   - [시간 바꾸기] 성공: "{짧은 표시}에 걸도록 바꿨어요"다.
   - 남은 것: 확인 카드 머리말 "이렇게 전화할게요"와 명령 안내 "시작하려면 [이대로 시작]을 누르거나 '걸어'라고 말해 주세요"는 예약 모드에서도 그대로다. 예약 모드에는 [이대로 시작] 단추가 없어서 안내와 단추가 다르다. 말 명령 "걸어"는 [지금 걸기]와 같다.
4. 서버 시험의 시각 의존을 없앴다.
   - 대상: `scheduler.test.ts`·`http/schedule.test.ts`·`prompts.test.ts`의 새 행.
   - 바꾼 것: `vi.waitFor`(기본 1초 제한)와 `setTimeout` 대기를 지웠다. 대신 정해진 횟수만큼 이벤트 루프를 돌며(`setImmediate`, 시계 제한 없음) 조건을 본다.
   - 재시작 시험은 끝날 때 파일 저장소를 닫는다(`finalFlush`). 지운 폴더에 늦게 쓰는 일을 없애기 위해서다.
   - 결과: 서버 시험을 5번 연속 돌려 모두 759 통과(`review-fix/server-run1..5.txt`). 앱 `flutter test`를 함께 돌리며 4번 더 돌려도 모두 759 통과(`server-load-run1..4.txt`).
   - 실패한 1건은 다시 일으키지 못해 원인을 확정하지 못했다. 후보는 SCHED-001 전부터 있던 실제 시계 단언이다: `places/placeSearch.test.ts:134`·`places/kakaoLocalPlaceSearch.test.ts:175`(< 100ms), `services/callService.test.ts:425`·`providers/kat/katProvider.test.ts:170`(< 550ms, `waitFor` 500ms), `http/srvIntake.test.ts:372`(< 4000ms). 부하 중에 이 한도를 넘을 수 있다. 이 SPEC 범위 밖이라 고치지 않았다.
5. 확인(`review-fix/`): 앱 +509, kolbi_core +351, `dart analyze` 문제 없음, 서버 `tsc --noEmit` exit 0, 루트 `flutter analyze` 기준선 info 1건 그대로.

## §E.3 Run-phase Audit-Ready Signal

```yaml
run_status: audit-ready
run_complete_at: 2026-12-02
head_sha: 554444b
commits: [188a38b, 7e533a0, fe6718a, 4d525f8, ca8b366, cac8981, 554444b]
ac_pass: 25   # AC-014·017 일부 행과 AC-020 기기 확인은 위 "다른 점"·"남은 위험"
server_tests: 759
kolbi_core_tests: 351
kolbi_ui_tests: 95
app_tests: 503
analyze_baseline_unchanged: true
new_dependency: flutter_contacts 2.6.0
pushed: false
```

## §E.4 Sync-phase Audit-Ready Signal

```yaml
sync_complete_at: 2026-12-02
sync_commit_sha: 17e7c16
sync_status: completed   # sync 감사 2차 PASS 0.887 뒤(spec 0.1.5)
sync_audit: "audit-2 PASS 0.887 → completed"   # audit-1 FAIL 0.836 → M1·S1·S2·N1-N3·N5 고침(4c7ffc0) → audit-2 PASS 0.887, S-A·S-B·N-2 고침(4398888)   # 아래 'sync 감사 1차 후속'
spec_version: 0.1.4
run_start_sha: 44f4e64   # 코드 기준선(main, SRV-001 completed 병합). 계획 커밋은 df29c17까지
run_commit_sha: d069bc2   # 예약 모드 머리말·명령 안내 수정. 이 sync 커밋 직전 HEAD
milestone_commits: [188a38b (소유자 결정), 7e533a0 (M1), fe6718a (M2), 4d525f8 (M3), ca8b366 (M4), cac8981 (M5), 554444b (M6), a2082eb (run 증거), 5ba931d (검토 수정: 예약 문구·결정적 서버 시험), d4b5b91 (수정 기록), d069bc2 (검토 수정: 예약 모드 머리말·명령 안내)]
route: B   # 작업 폴더 /Users/jason/Documents/Jason-Danmuzi/wt-sched-001의 feat/SPEC-SCHED-001, PR은 아직(병합은 소유자)
pushed_state: not-pushed
measured_by: "run 단계 기록에서 옮김. manager-docs는 시험을 다시 돌리지 않았고 .moai/state/verify/SPEC-SCHED-001/final/(HEAD 554444b)과 review-fix/(5ba931d·d069bc2 뒤)의 출력 끝줄, git diff, grep만 직접 읽음. 예외 하나: review-fix/kolbi_core-analyze.txt가 d069bc2 앞(20:15)이라 sync 때 packages/kolbi_core에서 dart analyze를 한 번 돌림 -> No issues found!, exit 0. sync는 문서만 바꿈"
server_tests_at_sync: "npx vitest run -> Test Files 40 passed (40), Tests 759 passed (759), exit 0 (final/server-test.txt, 기준 660). 5ba931d 뒤 review-fix/server-run1..5.txt 다섯 번과 앱 시험과 함께 돌린 server-load-run1..4.txt 네 번 모두 759 통과. d069bc2는 서버를 바꾸지 않음"
server_typecheck_at_sync: "tsc --noEmit -> exit 0 (final/server-tsc.txt, review-fix/server-tsc.txt)"
server_eval_offline_at_sync: "npm run eval -- --offline -> exit 0 (final/server-eval-offline.txt). intake 17/19(SRV-001부터 recorded/synthetic에 일부러 넣은 callAt 오탐 1·놓침 1), intake: contactQueries first: 4/4"
app_tests_at_sync: "flutter test -> 00:40 +510: All tests passed! (review-fix/hint-app-test.txt, d069bc2 뒤. final +503 -> 5ba931d 뒤 +509 -> +510, 기준 +460)"
app_analyze_at_sync: "루트 flutter analyze -> 1 issue found, exit 1 (기준선 info app/test/support/fakes.dart:67:5 use_null_aware_elements 그대로, 새 문제 0; review-fix/hint-flutter-analyze.txt)"
kolbi_core_tests_at_sync: "dart test -> 00:01 +353: All tests passed! (review-fix/hint-kolbi_core-test.txt, d069bc2 뒤. final +351, 기준 +320). dart analyze -> No issues found! (sync 때 다시 돌림, 위 measured_by)"
kolbi_ui_tests_at_sync: "flutter test -> 00:01 +95: All tests passed! (final/kolbi_ui-test.txt, 기준 +95, status_chip_test 표에 행만 더함). 554444b 뒤 kolbi_ui 변경 없음"
acceptance_distinct_ac_ids: 25   # AC-001~AC-025, REQ/AC 25/25
ac_result: "25 / 25 PASS (§E.2 AC 결과표). AC-014 (c)·AC-017 일부 분기는 코드로만, AC-020은 기기 확인 전"
coverage: "재지 않음. 서버에 coverage 패키지가 없고 Dart 쪽도 없음(SRV-001과 같음). 새 소스마다 전용 시험 파일이 있음(§E.2 AC 표)"
frontmatter_status_transitions:
  spec.md: in-progress -> implemented   # version 0.1.3 -> 0.1.4, updated 2026-12-02, HISTORY 0.1.4 행
spec_body_annotation:   # sync 커밋은 본문 요구사항·인수 기준을 바꾸지 않음
  spec.md: "HISTORY 0.1.4 행만(sync 기록, AC 결과, 측정, 의존, 커밋, 계획과 다른 점 14개 요약, 웹 검토, 알려진 한계)"
  acceptance.md: "끝에 sync 주석 6줄(AC 결과, 부분 확인, AC-007 수동 짝, 계획과 다른 점, 웹 검토로 본 AC, 알려진 한계)"
changelog_entry_position: not-applicable   # 저장소에 CHANGELOG.md 없음. 사용자에게 보이는 변화는 README「대화로 부탁하기」·「예약 전화와 연락처」에 적음
mx_scan: skipped   # 문서만 바꾼 sync. run이 단 @MX 표지(scheduler.ts·callService.ts fireScheduled의 @MX:WARN, contact_match.dart·scheduled_call_alarms.dart의 @MX:NOTE 등)는 그대로
divergence:
  changed_files: "git diff --name-status 44f4e64..d069bc2 (.moai 제외) -> 89개(추가 19, 고침 70), 5189 더함·99 뺌. 영역별: server/src 26, server/eval 2, packages/kolbi_core 20, packages/kolbi_ui 2, app/lib 25, app/test 9, app/ios 1, app/android 1, app/pubspec.yaml 1, pubspec.lock 1, docs 1(12 §2.11 plan 상태 줄). .moai 포함 96개, 6514 더함·100 뺌"
  protected_paths: "final/deps-diff.txt(git diff 44f4e64 -- app/pubspec.yaml server/package.json server/package-lock.json packages/*/pubspec.yaml pubspec.lock) -> app/pubspec.yaml에 flutter_contacts: 2.6.0 한 줄, 루트 pubspec.lock에 flutter_contacts 2.6.0 항목 하나(hosted, pub.dev). server/package.json·package-lock.json·packages/*/pubspec.yaml 변경 0"
  new_dependency_note: "flutter_contacts 2.6.0은 로컬 pub 캐시에 없어 M5 첫 확인(plan §A.3 1번)에서 pub.dev API로 판을 확인하고 flutter pub get으로 내려받음(§E.2 'M5 첫 확인'). 다른 패키지는 받지 않음. 연락처 권한은 기존 permission_handler"
  plan_deviations: 14   # 전문은 §E.2 "계획과 다른 점" 1~14
  test_notes:
    - "M1~M5 RED는 §E.2 'RED 증거'. M6 위젯 시험은 코드 뒤에 쓰고, M5 트리에서 돌린 실패(+7 -24)로 RED를 대신함"
    - "검토 수정 5ba931d의 RED는 red/review-app-wording.txt(+31 -5)·red/review-app-sending-line.txt(1 실패). d069bc2는 시험 둘(app schedule_test.dart, kolbi_core schedule_models_test.dart)을 코드와 같은 커밋에 더함"
    - "서버 시험 실패 1건(오케스트레이터 집계 13번 중 1번, 부하 중)은 다시 일으키지 못함. 후보는 SCHED-001 전부터 있던 실제 시계 단언: places/placeSearch.test.ts:134, places/kakaoLocalPlaceSearch.test.ts:175, services/callService.test.ts:425, providers/kat/katProvider.test.ts:170, http/srvIntake.test.ts:372. 이 SPEC 범위 밖이라 고치지 않음"
owner_decisions:
  - "OD-1~OD-10: 2026-12-02 소유자 결정, 모두 권장값 (A)(spec HISTORY 0.1.3)"
  - "plan-audit: 1회차 FAIL 0.81 -> 0.1.1, 2회차 PASS 0.87(조건 둘) -> 0.1.2"
  - "웹 검토(2026-12-02): 소유자 \"이어서 진행\", 바꿀 것 없음"
  - "서버 다루기: run·sync는 server/.env를 읽지 않음. sync는 서버를 띄우거나 멈추지 않음. 검토용 연습 서버(8797)와 웹 앱(8790)은 오케스트레이터가 다룸. 소유자 개발 서버 8787은 건드리지 않음"
owner_screen_review:   # 2026-12-02, AI 키 없는 연습 서버, Chrome. 화면 내용은 오케스트레이터가 확인해 전함
  - note: "검토 방법: 키 없는 규칙 해석기는 callAt을 내지 않아, 오케스트레이터가 검토용으로만 탭 안에서 /v1/intake 응답에 callAt·targetKind·contactQueries를 넣는 가로채기를 씀"
    decision: "제품 코드는 바꾸지 않음. 서버 예약 실행·취소·시간 바꾸기·발신은 실제 연습 서버 경로"
  - note: "예약 모드 확인 카드 머리 '이렇게 예약할게요', 웹은 연락처가 없어 번호를 물음"
    decision: "확인(REQ-014·021, AC-014·AC-021). 머리말과 명령 안내는 d069bc2에서 예약 모드용으로 고친 뒤 다시 봄"
  - note: "[예약하기] 뒤 카드 '예약됨 · 내일 오전 10:00에 걸 예정', '앱을 닫아도 정한 시각에 걸려요', 줄 '내일 오전 10:00에 단무지에게 걸도록 예약했어요'"
    decision: "확인(REQ-015·016, AC-015·AC-016). 예약 줄은 5ba931d에서 '전화를 시작했어요'를 바꾼 것"
  - note: "[시간 바꾸기] +1시간 -> 11:00, [취소] -> '취소됨'과 '예약을 취소했어요. 전화는 걸지 않아요'"
    decision: "확인(REQ-008·009·016, AC-008·AC-009·AC-016)"
  - note: "20:09로 예약한 업체 통화가 저절로 걸림, 로그 \"event\":\"fire\",\"lateMs\":7641, in_progress"
    decision: "확인(REQ-005, AC-005)"
  - note: "업무 탭 '예정' 묶음에 예약이 보임"
    decision: "확인(REQ-017, AC-017)"
known_limits:
  - "iOS·Android 실기기의 연락처 권한과 찾기(AC-020 수동). Xcode.app 빌드에서 permission_handler가 Info.plist를 못 찾으면 연락처 권한이 늘 거부로 읽힐 수 있음(패키지 주석, CLI 빌드는 자동)"
  - "예약 알림의 실제 OS 표시와 누름(가짜 스케줄러로만 확인)"
  - "AI 키 없는 연습 서버는 callAt을 내지 못함. 실제 해석의 callAt 오탐·놓침은 --live 평가 전(SRV-001과 같음)"
  - "병합 뒤 소유자 서버(8787)에 새 서버와 새 앱을 붙이면 예약이 정한 시각에 실제로 걸림. 멈추려면 SCHEDULER_ENABLED=false(예약은 받고 걸지 않음)"
  - "DATA_FILE 하나에 서버 하나: 같은 파일을 쓰는 서버 둘은 같은 예약을 둘 다 검(scheduler.ts @MX:WARN)"
  - "부하 중 한 번 난 서버 시험 실패(다시 일으키지 못함, 위 test_notes)"
  - "예약 모드에서 말 '예약해'는 명령이 아님(AI 우선 원칙으로 낱말 규칙을 더하지 않음). [예약하기] 버튼만, '걸어'는 [지금 걸기]"
  - "사람 상대 통화에서 녹음 안내를 하지 않는 것(OD-8 (A))의 법률 질문은 확인 전"
  - "옛 앱은 scheduled 업무를 실패처럼 읽음(OD-9, 받아들인 일)"
  - "커버리지 수치 없음"
debt_carried:
  - "웹 앱으로 처음부터 끝까지 예약(진짜 AI 해석 포함)은 키가 있는 서버에서 아직 보지 않음"
handoff:
  - "SPEC-INTG-001: 연결 서비스. 연락처 어댑터(contacts_port.dart·platform_contacts.dart)와 허락 시트를 연결 관리 화면과 맞춤"
  - "SPEC-SRV-002: 대화 맥락 해석(intent)이 생기면 예약 모드의 '예약해' 같은 말을 AI 의도로 받을지 정함"
  - "소유자: 실기기 연락처·알림 확인, --live 평가(callAt), 병합 때 SCHEDULER_ENABLED 값 결정"
owner_checks_pending: ["실기기 연락처 권한·찾기(iOS·Android)", "실제 OS 예약 알림", "병합 뒤 실제 예약 발신(SCHEDULER_ENABLED)", "--live 평가의 callAt", "녹음 안내 법률 질문"]
docs_updated: [".moai/project/structure.md", ".moai/project/tech.md", ".moai/project/codemaps/{modules,dependencies,data-flow,entry-points}.md", ".moai/specs/EPIC-KOLBI-APP/overview.md", "docs/product/10_PRODUCT_PLAN.md", "docs/product/11_ARCHITECTURE.md", "docs/product/12_IMPLEMENTATION_PLAN.md", "README.md", "server/.env.example"]
```

### sync 감사 1차 후속 (2026-12-02, 커밋 `4c7ffc0`)

감사 보고서는 기본 체크아웃의 `.moai/reports/sync-audit/SPEC-SCHED-001-audit-1.md`다(FAIL 0.836, Functionality 0.78). 고칠 때마다 시험을 먼저 썼다. RED 기록은 `red/audit1-m1-ranges.txt`(새 모듈이 없어 로드 실패), `red/audit1-app-s1-n1-n2.txt`(+35 -3), `red/audit1-server-n3-n5.txt`(2 실패)에 있다.

- **M1(떠 있는 반복 알림이 지워짐)**: 맞추기 규칙을 `app/lib/features/routines/alarms/alarm_ranges.dart`(`AlarmRanges`)로 옮겼다.
  - 반복 쪽은 예약만 지우는 `cancelAllPendingNotifications()` 뒤 반복 계획과 이 프로세스가 마지막으로 받은 예약 전화 알림 계획을 함께 다시 건다.
  - 예약 전화 알림 쪽은 id 10000 이상의 예약된 항목만 id별 `cancel`로 지운다. 이 알림은 한 번 울리는 알림이라, 예약 목록에 남아 있다는 것은 아직 뜬 적이 없다는 뜻이다. 그래서 반복 알림을 건드리지 않고, 반복 목록을 못 읽어도 따로 맞춰진다(plan-audit 2의 성질 유지).
  - 반복 계획은 기억하지 않는다. 예약 전화 쪽이 반복 알림을 지우지 않으므로 다시 걸 필요가 없다.
  - 회귀 시험 `app/test/notification_ranges_test.dart`는 가짜 백엔드로 "떠 있음"과 "예약됨"을 나눠 흉내 낸다: `cancel(id)`는 둘 다 지우고, `cancelAllPending`은 예약만 지운다.
  - `@MX:WARN`은 `alarm_ranges.dart`와 플러그인 `cancel` 어댑터에 실제 규칙대로 적었다.
- **S1(취소가 늦었을 때의 거짓 안내)**: [취소] 뒤 서버가 돌려준 업무를 읽는다. `startedAt`이 있으면 "이미 전화를 걸기 시작해서 통화를 끊었어요", 없으면 "예약을 취소했어요. 전화는 걸지 않아요"라고 말한다.
  - 서버 동작은 코드에서 확인했다. `cancel`은 `dialing`·`ringing`이면 제공자에게 끊기를 요청하고 `canceled`로 끝내며, `in_progress`면 끊고 요약까지 간다. `startedAt`은 발신할 때 정해진다.
  - kolbi_core `CallTask.startedAt`을 더했다. 시험은 두 결과 모두 있다(기존 취소 시험과 새 S1 시험).
- **S2(문서가 코드와 다름)**: `docs/product/11_ARCHITECTURE.md` §4.5(상한 56개 정리 포함), `.moai/project/tech.md`, `.moai/project/codemaps/data-flow.md`, `@MX:WARN`을 최종 동작에 맞췄다.
- **N1**: 예약 알림 맞추기는 교체가 성공했을 때만 "적용됨"으로 기록한다. 권한이 없거나 실패하면 다음 목록 변화 때 다시 한다(시험 있음).
- **N2**: [예약하기]가 네트워크 오류로 두 번 끝나면 "예약이 만들어졌을 수도 있어요. 업무 탭에서 먼저 확인해 주세요"라고 말한다.
- **N3**: `startedAt`도 주입 시계(`this.clock()`)를 쓴다. 하루 한도와 같은 시계다.
- **N5**: 실행기가 건 업무는 계획 단계가 끝나면(성공이든 실패든) `finally`에서 자리(`starting`)를 비운다. 규칙 계획이 예외를 던지면 `schedule_blocked`로 끝낸다(시험 있음).
- **N4**: 감사 기록대로 고치지 않고 남겼다. 고른 연락처 한 사람의 표시 이름이 비서 줄로 대화 기록에 남는다.
- **남은 위험(1차 후속 때 적은 것, 2차 후속에서 고침)**: (a) 업무 목록을 읽기 전·읽기 실패 때 예약 알림 맞추기가 빈 목록으로 기기의 예약 알림을 지울 수 있었다. 반복 맞추기가 먼저 돌 때도 이전 실행의 예약 알림이 지워졌다. 2차 후속(S-A)에서 목록을 모르는 동안은 맞추지 않게 했다. 반복 맞추기가 먼저 돌아 예약 알림이 지워지는 경우는 목록을 읽은 뒤 다시 걸린다(오프라인이면 그때까지 빔). (b) 계획 차례로 정하던 예약 알림 id는 2차 후속(S-B)에서 업무 id로 정하는 고정 id로 바꿨다.
- **확인**(`audit1-fix/`):
  - 서버 시험 3번 모두 `Tests 761 passed (761)`, exit 0. `tsc --noEmit` exit 0.
  - 앱 +517, kolbi_core +353·`dart analyze` 문제 없음, kolbi_ui +95.
  - 루트 `flutter analyze`는 기준선 info 1건 그대로.

### sync 감사 2차 후속 (2026-12-02, 커밋 `4398888`, 감사 PASS 0.887)

감사 보고서는 기본 체크아웃의 `.moai/reports/sync-audit/SPEC-SCHED-001-audit-2.md`이고, 탐침 결과는 `audit2/probe-notice-id-reuse.txt`다. 고칠 때마다 시험을 먼저 썼다. RED 기록은 `red/audit2-core-ids.txt`·`red/audit2-app.txt`(`callNoticeIdFor`가 없어 로드 실패)다.

- **S-A**: `scheduledCallNoticesProvider`가 업무 목록에 값이 없으면(읽는 중, 또는 앞선 목록 없이 실패) `null`을 내고, `ScheduledCallAlarms`는 그때 맞추지 않는다. 그래서 앱 시작이나 오프라인 때 예약 알림을 빈 목록으로 지우지 않는다. 시험은 읽는 중·실패 때 기존 알림이 그대로이고, 값이 오면 맞추는 것을 본다.
- **S-B**: `callNoticeIdFor(taskId)`를 더했다.
  - 업무 id에서 정해지는 고정 id다(31배 누적, 범위 안 나머지, 2^53 아래 정수 계산이라 웹에서도 같은 값).
  - 범위는 10000~1009999다. 한 계획 안에서 겹치면 다음 빈 id로 옮긴다.
  - 반복 알림 id는 1~56이라 겹치지 않는다(`alarm_plan.dart` 머리 주석에 범위를 적음).
  - N-1: 회귀 시험은 이제 실제 `callNoticePlanFor` 결과를 쓴다(`sublist` 없음). a의 알림이 뜬 뒤 b만 남은 계획으로 바꿔도 a의 떠 있는 알림은 지워지지 않는다.
- **N-2**: [취소] 결과가 `completed`·`failed`면 "이미 통화가 끝났어요"라고 말한다.
- **N-3**: 감사의 판단대로 그대로 두었다(해가 없음).
- **확인**(`audit2-fix/`):
  - 서버 `Tests 761 passed (761)`, `tsc` exit 0.
  - 앱 +519, kolbi_core +355·`dart analyze` 문제 없음, kolbi_ui +95.
  - 루트 `flutter analyze`는 기준선 info 1건 그대로.
- **상태**: implemented → completed(spec 0.1.5).

