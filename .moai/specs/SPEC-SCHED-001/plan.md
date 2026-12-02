# SPEC-SCHED-001 실행 계획

서버를 먼저 끝내고(M1~M3), 그다음 kolbi_core(M4), 앱 연락처(M5), 앱 예약 화면(M6)을 한다. 서버 변경은 더하기라 서버만 들어간 상태에서도 지금 앱이 그대로 돈다(새 앱만 `callAt`을 보냄). 시간 예측은 쓰지 않는다. 방법은 TDD(RED → GREEN → REFACTOR)이고, 각 마일스톤은 실패하는 시험을 먼저 쓴다. spec 0.1.1(plan-audit 1회차 반영)에 맞춘 판이다.

## §A 마일스톤

| M | 이름 | 범위(REQ) | 끝나는 조건 |
|---|---|---|---|
| M1 | 서버 도메인 | REQ-001, REQ-002·006의 순수 규칙 | `scheduled` 전이(`awaiting_approval → failed` 포함), `validCallAt`(달력 왕복 검사)·`dueDecision`(서울 시각 경계 표), `FailureCode` `missed`·`schedule_blocked`, 재시작 복구가 `scheduled`를 건너뜀 |
| M2 | 서버 서비스·HTTP·실행기 | REQ-002~010, REQ-025 | `create` 안의 시각·예약 한도 검사(같은 키 찾기 뒤), 응답 전 `flush()`, `reschedule`, 취소, `ScheduleRunner`(한 번에 하나, id 다시 읽기, 한 동기 구간 전이, 자리 확인), 늦은 창, 시작 실패 `schedule_blocked`, 주입 시계 하루 한도, `SCHEDULER_ENABLED`, 재시작 유지, 종료 시 멈춤, `features` |
| M3 | 서버 AI | REQ-011·012 | `contactQueries`(프롬프트·`AiBrain` 검사·서비스 한 규칙), 사람 상대 지시문·첫 말·규칙 계획, 평가 세트 행, `npm run eval -- --offline` |
| M4 | kolbi_core·kolbi_ui | REQ-013, REQ-015·017·019·024의 순수 부분 | `TaskStatus.scheduled`와 닿는 `switch`들, 모델 필드(`callAt` 요청은 `autoStart` 없음), `reschedule`, 서울 표시 두 꼴(기존 도우미 다시 씀)·조용한 시간, `groupTasks` 예정, `matchContacts`, `AlarmRequest.taskId`·`alarmPlanFor` 예약 알림, 상태 칩 |
| M5 | 앱 연락처 | REQ-020·021·022 | §A.3 첫 확인, `flutter_contacts` 고정 버전, 포트·어댑터·가짜, 허락 시트, 고르기 카드, iOS·Android 권한 글, 웹 대체, 구조 시험, 개인 정보 grep |
| M6 | 앱 예약 화면과 회귀 | REQ-014~019, REQ-023 | 예약 모드 확인 카드(범위 안내), 출입구(`targetKind`·`callAt`·`autoStart` 규칙, `scheduled` 아님이면 취소), 업무 카드 예약 상태·시간 시트·실패 문구, 업무 탭 "예정"·업무 상세·기록 칩, 알림 맞추기 계기·누름, SRV-001 문장 분기 정리, 앱 전체 시험·분석, §D 완료 확인 |

차례: M1 → M2 → M3 → M4 → M5 → M6. M4는 M2·M3의 응답 모양에 기댄다. M6은 M4·M5 위에 선다.

### §A.1 서버 확인 방법(에픽 D-11)

- 소유자의 개발 서버(기본 체크아웃 `tsx watch`)는 실제 통화에 쓰인다. 건드리지 않고 시작·종료도 하지 않는다.
- run의 서버 확인은 작업 트리에서 셸 환경을 비우고 따로 띄운, **자기만의 `DATA_FILE`을 쓰는** 시뮬레이터 서버로만 한다:
  `cd /Users/jason/Documents/Jason-Danmuzi/wt-sched-001/server && env -i PATH="$PATH" HOME="$HOME" PORT=8896 HOST=127.0.0.1 CALL_PROVIDER=simulated DATA_FILE=<스크래치>/sched-tasks.json npx tsx src/index.ts`
  `env -i`는 셸 프로필이 내보낸 모델 키·KAT 설정을 물려받지 않게 한다(키가 없으면 규칙 해석기, `callAt`은 늘 null이므로 예약 시험은 HTTP나 앱의 시각 고르기로 `callAt`을 직접 넣는다). `--env-file`을 쓰지 않고 `server/.env`를 읽지 않는다. 저장소는 파일 잠금이 없으므로 이 `DATA_FILE`을 다른 서버(리뷰 서버 8797/8790 포함)와 같이 쓰지 않는다(spec §4).
- `SCHEDULER_ENABLED=false`면 `/v1/config`에 `scheduled_calls`가 없다. 앱이 예약 모드를 열지 않는지도 이 서버로 본다.
- 재시작 유지 확인(AC-007의 수동 짝): 같은 `DATA_FILE`로 위 서버를 띄워 3분 뒤 예약을 만들고, 프로세스를 끈 뒤 다시 띄워 `GET /v1/tasks`에서 `scheduled`가 남았는지, 시각이 되면 시뮬레이터 통화로 넘어가는지 본다. `SCHEDULER_ENABLED=false`로 띄우면 시각이 지나도 걸리지 않는지도 본다. 이 확인은 시뮬레이터 서버에서만 한다.
- 시험(vitest)은 가짜 시계와 `ScheduleRunner.tick()` 직접 호출로 하고 실제 타이머를 기다리지 않는다.
- 병합: 병합만으로 걸리는 예약은 없다(지금 앱은 `callAt`을 보내지 않음). 새 앱을 소유자 서버에 붙이는 때부터 예약이 실제로 걸린다. 그 전에 소유자에게 알리고, 원하면 소유자 서버를 `SCHEDULER_ENABLED=false`로 둔다(spec §7 S-1).

### §A.2 결정 기본값

OD-1~OD-10은 결정 대기다. run은 소유자 결정 뒤 시작하며, 결정이 권장값과 다르면 manager-spec이 spec·design·acceptance를 먼저 고친다.

### §A.3 M5 첫 확인(코드를 쓰기 전, 결과를 progress에 적음)

1. pub.dev에서 `flutter_contacts` 안정판과 요구 사항(Android `minSdk`·Gradle, iOS 최소 판, 웹 지원 여부)을 확인하고 정확한 값으로 고정한다. 지금 빌드와 맞지 않으면 blocker 보고(OD-7 (C) 검토).
2. iOS에서 `permission_handler`의 `Permission.contacts`가 켜지려면 빌드 설정(전처리 정의 같은 것)이 필요한지, 이 프로젝트에서 그 설정을 어디에 두는지 확인한다. `app/ios`에는 지금 `Podfile`이 없다(디렉터리 목록으로 확인: `Flutter`, `Runner`, `Runner.xcodeproj`, `Runner.xcworkspace`, `RunnerTests`). 필요 여부는 이 계획에서 확인하지 않았다(가설). 필요한데 둘 자리를 정할 수 없으면 blocker 보고. 대안은 권한 확인도 `flutter_contacts`의 것을 쓰는 OD-7 (B)다.
3. iOS 시뮬레이터 또는 실기기에서 허락 시트 → OS 권한 → 연락처 하나 찾기를 수동으로 확인한다(AC-020 기기 수동 확인).

## §B 파일 목록

### §B.1 서버 — 새 파일 (소스 2, 시험 3)

| 파일 | 내용 |
|---|---|
| `server/src/domain/schedule.ts` | 상수(1분·30일·10분·20개·15초), `validCallAt`(꼴 + 달력 왕복), `dueDecision` |
| `server/src/services/scheduler.ts` | `ScheduleRunner`(start/stop/tick, 한 번에 하나) |
| `server/src/domain/schedule.test.ts` | 시각 경계 표(서울 자정 넘김, `Z`·`+09:00`·오프셋 없음, 1분·30일 경계, 없는 날짜·`24:00`, 늦은 창 경계) |
| `server/src/services/scheduler.test.ts` | 가짜 시계 tick: fire·wait·missed·자리 미룸(같은 tick 둘)·겹친 tick·tick 중 취소·예외 격리·stop·시작 실패 `schedule_blocked` 다섯 경우·주입 시계 하루 한도 |
| `server/src/http/schedule.test.ts` | `app.inject`: 만들기·400·429·같은 키(재전송이 1분 경계를 넘는 행 포함)·`flush` 호출·reschedule·cancel·delete 409·features·`SCHEDULER_ENABLED`·재시작(저장 파일 다시 열기) |

### §B.2 서버 — 고치는 파일 (15)

| 파일 | 바꿈 |
|---|---|
| `server/src/domain/types.ts` | `scheduled`, `callAt`, `targetKind`, `FailureCode` `missed`·`schedule_blocked`, `IntakeResult.contactQueries`, `IntakeContent.contactQueries` |
| `server/src/domain/stateMachine.ts` | `scheduled` 행, `awaiting_approval` 행에 `failed` |
| `server/src/domain/seoulTime.ts` | `ZONED` 내보내기(복사 없이 같이 씀) |
| `server/src/config.ts` | `SCHEDULER_ENABLED`(기본 `true`, 틀린 값이면 키 이름만 든 오류) |
| `server/src/http/schemas.ts` | `CreateTaskBody.callAt`·`targetKind`, `RescheduleBody` |
| `server/src/http/app.ts` | `reschedule` 경로, 예약 만들기·취소·바꾸기 응답 전 `flush()`, `features` `scheduled_calls` |
| `server/src/services/callService.ts` | `create`의 예약 분기(번호 검사 다음 시각·한도), `reschedule`, `scheduledIds`·`fireScheduled`·`markMissedSync`(한 동기 구간), 자리 세기(통화 중 + 메모리 `starting` 집합), 종료 중 503·재시작 때 발신 전 예약 업무를 `scheduled`로 되돌림, `autoStart`·`planForAutoStart` 실패의 예약 분기(`schedule_blocked`), `assertWithinLimits`의 하루 한도를 `this.clock()`으로, 재시작 복구 거름, `draftIntake` `contactQueries` 한 규칙 |
| `server/src/brain/prompts.ts` | 해석 프롬프트 `contactQueries` 줄, 사람 상대 칸, `openingLine(targetKind)`, 계획 입력 |
| `server/src/brain/aiBrain.ts` | `contactQueries` 읽기(배열이 아니면 내지 않음) |
| `server/src/brain/heuristicBrain.ts` | 사람 상대 규칙 계획 단계 셋 |
| `server/src/brain/models/eval.ts` | `contactQueries` 첫 값 채점 |
| `server/eval/fixtures/intake.jsonl`, `server/eval/recorded/synthetic/intake.jsonl` | 사람 상대 행 넷 |
| `server/src/index.ts` | `SCHEDULER_ENABLED`이면 `ScheduleRunner` `start()`, 시작 로그 `scheduler`·`scheduledTasks` |
| `server/src/shutdown.ts` | 단계 0에서 `stop()` |

`container.ts`는 실행기가 `calls`·시계만 쓰므로 바꾸지 않는 것을 기본으로 하고, 시계 주입이 컨테이너에 있으면 그 자리에 더한다(run M2 처음 확인).

### §B.3 서버 — 바뀌는 기존 시험(예상, run M1에서 코드 대조로 확정)

| 시험 | 이유 |
|---|---|
| `server/src/domain/domain.test.ts`(전이 표가 있으면) | `scheduled` 행, `awaiting_approval → failed` |
| `server/src/services/callService.test.ts` 재시작 복구 묶음 | `scheduled` 건너뜀 행 더하기(기존 행은 그대로) |
| `server/src/services/callService.test.ts`·`fastPlan.test.ts` 자동 시작 실패 행 | `callAt` 없는 업무는 지금처럼 `autoStartBlocked`(바뀌지 않음 확인) |
| `server/src/services/callService.test.ts` 하루 한도 행 | `Date.now()` → 주입 시계. 고정 자료가 실제 시각을 가정하면 고침 |
| `server/src/http/app.test.ts` `/v1/config` | `features`에 `scheduled_calls` |
| `server/src/config.test.ts` | `SCHEDULER_ENABLED` 기본값·틀린 값 |
| `server/src/brain/prompts.test.ts` | 사람 상대 칸·첫 말(업체 지시문은 바이트 그대로) |
| `server/src/http/srvIntake.test.ts` | 응답에 `contactQueries` |
| `server/src/shutdown.test.ts` | 실행기 멈춤 확인 |

### §B.4 kolbi_core — 새 파일 (소스 2, 시험 3)

| 파일 | 내용 |
|---|---|
| `packages/kolbi_core/lib/src/format/seoul_time.dart` | `scheduledLabel`(짧은 표시), `scheduledLongLabel`(긴 표시), `quietHourOf`, `seoulToUtc`. `seoulOffset`(`follow_up.dart:8`)·`clockLabel`(`routines/reminder_text.dart:76`)·요일 이름을 다시 씀 |
| `packages/kolbi_core/lib/src/contacts/contact_match.dart` | `DeviceContact`, `ContactCandidate`, `matchContacts`, `maskPhoneMiddle` |
| `packages/kolbi_core/test/seoul_time_test.dart` | 두 꼴 표(AC-013), UTC·지역 `DateTime` 입력, 자정·해 넘김, 늦은·이른 경계 |
| `packages/kolbi_core/test/contact_match_test.dart` | 같음 먼저·포함·한 글자·공백·대소문자·중복 번호·5개 한도·010 먼저 |
| `packages/kolbi_core/test/schedule_models_test.dart` | `scheduled` 파싱·라벨·`isOngoing` 아님, `callAt`·`targetKind`·`contactQueries` JSON, `callAt` 요청에 `autoStart` 없음, `groupTasks` 예정, `AlarmRequest.taskId`·예약 알림 계획, 업무 단계·대화 단계 |

### §B.5 kolbi_core·kolbi_ui — 고치는 파일 (12)

| 파일 | 바꿈 |
|---|---|
| `packages/kolbi_core/lib/src/models/call_models.dart` | `TaskStatus.scheduled`(`'scheduled'` 대응, `isOngoing`에서 뺌), `CallTask.callAt`·`targetKind`, `NewCallRequest.callAt`·`targetKind`(`callAt`이 있으면 `toJson`에 `autoStart` 없음), 실패 이유 문구 `missed`·`schedule_blocked` |
| `packages/kolbi_core/lib/src/models/intake_models.dart` | `contactQueries`(키 없음과 빈 목록을 가름) |
| `packages/kolbi_core/lib/src/data/calls_repository.dart` | `reschedule` |
| `packages/kolbi_core/lib/src/tasks/task_groups.dart` | 예정 묶음, 진행 중·오늘 완료에서 뺌 |
| `packages/kolbi_core/lib/src/tasks/task_steps.dart` | `:68` `switch`에 `scheduled` → 모두 기다림 |
| `packages/kolbi_core/lib/src/chat/chat_layout.dart` | `:213` `_phaseOf`에 `ChatTaskPhase.scheduled` |
| `packages/kolbi_core/lib/src/chat/chat_approval.dart` | 바꾸지 않을 것으로 봄(`:40` `!isTerminal`이지만 예약 업무에는 승인이 없음). 시험 한 행으로 확인 |
| `packages/kolbi_core/lib/src/chat/chat_entries.dart` | `ConfirmPrompt.callAt`·`scheduleMode`, `ContactPickPrompt` |
| `packages/kolbi_core/lib/src/routines/alarm_plan.dart` | `AlarmRequest.routineId`를 선택으로·`taskId` 더함(`==`·`hashCode`·`toString`), `ScheduledCallNotice`, `alarmPlanFor(scheduledCalls:)` |
| `packages/kolbi_core/lib/src/routines/reminder_text.dart` | 요일 이름을 함께 쓰도록 내보내기(글은 그대로) |
| `packages/kolbi_core/lib/kolbi_core.dart` | 내보내기 |
| `packages/kolbi_ui/lib/src/widgets/status_chip.dart` | `:32-40`에 `scheduled` → `StatusCategory.waiting`, "예약됨" |

`places/place_intent.dart`는 `scheduled`를 이미 싣는다(`:251`). 바꿀 것이 생기면 M6에서 적는다.

### §B.6 앱 — 새 파일 (소스 5, 시험 2)

| 파일 | 내용 |
|---|---|
| `app/lib/features/assistant/contacts/contacts_port.dart` | `ContactsPort`, `ContactsPermission`(granted·denied·permanentlyDenied·notAsked·unsupported), 공급자 |
| `app/lib/features/assistant/contacts/platform_contacts.dart` | `flutter_contacts`(읽기)·`permission_handler`(상태·설정 열기) 어댑터, `kIsWeb`·`MissingPluginException` → unsupported |
| `app/lib/features/assistant/contacts/contacts_consent_sheet.dart` | 허락 시트 |
| `app/lib/features/assistant/contacts/contact_pick_card.dart` | 고르기 카드 |
| `app/lib/features/calls/presentation/chat/schedule_time_sheet.dart` | 시간 시트(칩·날짜·시각, 긴 표시, 조용한 시간·범위 안내) |
| `app/test/schedule_test.dart` | 예약 모드 카드(범위 안내)·[예약하기] 요청 모양·`scheduled` 아님이면 취소·오류 문구·업무 카드 예약 상태·실패 문구·업무 탭 예정·업무 상세·`missed`/`schedule_blocked` 이유 줄·옛 서버 분기·알림 맞추기 계기와 누름 |
| `app/test/contacts_test.dart` | 가짜 연락처: 하나·여럿·없음·옛 서버 기본값·거부·영구 거부·웹·플러그인 없음·[번호 직접 입력]·걸 시각과 함께 |

### §B.7 앱 — 고치는 파일 (18)

| 파일 | 바꿈 |
|---|---|
| `app/pubspec.yaml` | `flutter_contacts` 정확한 버전(§A.3) |
| `app/ios/Runner/Info.plist` | `NSContactsUsageDescription` "전화할 분의 번호를 찾을 때만 써요. 연락처는 이 기기 밖으로 나가지 않아요." |
| `app/android/app/src/main/AndroidManifest.xml` | `READ_CONTACTS` |
| (iOS 권한 빌드 설정 파일) | §A.3 2번 결과에 따라. 필요 없으면 없음 |
| `app/lib/features/assistant/assistant_screen.dart` | 분기(6.1), 연락처 흐름 |
| `app/lib/features/calls/presentation/chat/confirm_card.dart` | 예약 모드, [예약하기]·[지금 걸기], 범위 안내 |
| `app/lib/features/calls/presentation/chat/chat_call_start.dart` | 오류 코드 둘, 응답이 `scheduled`가 아니면 취소 한 번 |
| `app/lib/features/calls/presentation/chat/task_status_card.dart` | 예약 상태, [취소]·[시간 바꾸기], 409·네트워크 문구 |
| `app/lib/features/calls/presentation/call_detail_screen.dart` | `:193`·`:281` `switch`에 `scheduled`, 예약 표시와 [예약 취소] |
| `app/lib/features/history/history_screen.dart` | `:14` `historyChipOf`에 `scheduled` |
| `app/lib/features/inbox/inbox_screen.dart` | 예정 묶음 |
| `app/lib/features/calls/presentation/home_screen.dart` | 바꾸지 않을 것으로 봄(감사가 짚은 `:112`는 `LiveStatus` `switch`, 파일에 `TaskStatus` 사용 없음). M6에서 컴파일로 확인만 |
| `app/lib/shell/chat_cards.dart` | 고르기 카드 그리기 |
| `app/lib/shell/task_feed.dart` | `scheduledCallNoticesProvider` |
| `app/lib/shell/routine_feed.dart` | `:64` 옆 `_taskIdOf`, `taskId` 누름은 비서 대화로 |
| `app/lib/features/routines/routines_controller.dart` | 바꾸지 않음(상한은 kolbi_core에서 줄어듦). 예약 알림은 셸의 따로 맞추는 길(design §7) |
| `app/lib/features/routines/alarms/notification_scheduler.dart`, `platform_notification_scheduler.dart` | `replaceCallNotices` 더함, 두 메서드가 자기 id 범위만 지움 |
| `app/lib/shell/scheduled_call_alarms.dart`(새 소스) | `scheduledCallNoticesProvider`를 듣고 `replaceCallNotices`를 부르는 맞춤기 |
| `app/test/support/fakes.dart` | 가짜 연락처·`reschedule`·서버 정보·`flush` 없는 가짜 저장소 응답 |
| `app/test/architecture_test.dart` | 연락처 패키지는 어댑터 한 곳 |

`newCallRequestFor`(`packages/kolbi_core/lib/src/autopilot/autopilot.dart:112-127`)는 `targetKind`를 받도록 고친다(§B.5에 더해 kolbi_core 고침 13).

### §B.8 바뀌는 기존 앱 시험(예상, run M6에서 확정)

| 시험 | 이유 |
|---|---|
| `app/test/srv_features_test.dart`의 걸 시각 행 | 서버 정보에 `scheduled_calls`가 없을 때는 그대로. 있을 때 행은 새 파일에 따로 둠(기존 행은 바꾸지 않는 것이 목표) |
| `app/test/inbox_test.dart` | 묶음 차례에 "예정"(예약이 없으면 안 보이므로 기존 행은 그대로일 가능성이 큼) |
| `app/test/routines_test.dart` | `AlarmRequest` 비교에 `taskId`(반복 알림 행은 `routineId` 그대로 통과해야 함), 반복 알림 상한 64 → 56 행, `replaceAll`이 자기 id 범위만 지움 |
| `app/test/chat_call_test.dart`·`autopilot_test.dart` | 요청 JSON에 `targetKind`가 더해지는 행(값 비교가 전체 JSON이면 고침) |
| `app/test/history_test.dart`, `app/test/live_call_test.dart`(상세 화면) | `switch` 더함으로 바뀌지 않음 확인 |
| `packages/kolbi_core/test/task_steps_test.dart` | `scheduled` 행 더함 |
| `app/test/architecture_test.dart` | 연락처 패키지 행 더하기 |

합계(예상): 새 19(서버 5·core 5·앱 7·평가 자료는 고침으로 셈) + 고침 약 46(서버 15·core·ui 13·앱 18). 정확한 수는 run 끝에 progress에 적는다.

## §C TDD 차례(마일스톤 안)

- M1: `schedule.test.ts` 경계 표 RED → `schedule.ts` GREEN → 전이 시험 RED → `stateMachine.ts` → 재시작 복구 시험(`scheduled` 남음) RED → 거름 한 줄.
- M2: `schedule.test.ts`(http) 만들기 201/400/429 RED → 서비스·스키마 → 같은 키(경계 넘는 재전송) RED → 검사 차례 → reschedule/cancel/delete·`flush` RED → 경로 → `scheduler.test.ts` RED(같은 tick 둘, 겹친 tick, tick 중 취소) → 실행기 → 시작 실패 다섯 경우 RED → 예약 분기 → 주입 시계 하루 한도 RED → `this.clock()` → `SCHEDULER_ENABLED`·재시작 RED → 연결. 마지막에 서버 전체 `npm test`·`npm run typecheck`.
- M3: `srvIntake.test.ts`·`aiBrain.test.ts`에 `contactQueries` 표 RED → 프롬프트·검사·한 규칙 → `prompts.test.ts` 사람 상대 RED → 지시문 → 평가 세트 → `npm run eval -- --offline`.
- M4: 모델 JSON 시험 RED(`autoStart` 없음 포함) → 모델 → 서울 두 꼴 RED → 함수 → 묶음 RED → `groupTasks` → 단계 `switch` RED → 맞추기 RED → 함수 → `AlarmRequest`·알림 계획 RED → `alarmPlanFor` → 상태 칩.
- M5: §A.3 첫 확인 → 구조 시험 RED(어댑터 한 곳) → 포트·가짜 → 위젯 시험 하나씩(하나·여럿·없음·옛 서버·거부·웹) RED → 분기 → 기기 수동 확인.
- M6: 위젯 시험(예약 모드 카드·범위) RED → 카드 → 출입구 요청 모양 → 업무 카드·실패 문구 → 시간 시트 → 업무 탭·상세·기록 칩 → 알림 맞추기 계기·누름 → 앱 전체 `flutter test`·`flutter analyze` → §D 완료 확인.

## §D 검증 명령과 완료 확인

```bash
cd /Users/jason/Documents/Jason-Danmuzi/wt-sched-001
npm --prefix server test
npm --prefix server run typecheck
npm --prefix server run eval -- --offline
(cd packages/kolbi_core && dart test)
(cd app && flutter test && flutter analyze)
# 개인 정보 grep(AC-022): 어댑터 밖에서 연락처 패키지·연락처 목록을 쓰는 곳이 없어야 함
grep -rn "flutter_contacts" app/lib packages | grep -v "features/assistant/contacts/platform_contacts.dart"
grep -rn "DeviceContact\|ContactCandidate" app/lib/features/calls packages/kolbi_core/lib/src/data packages/kolbi_core/lib/src/chat/conversation_store.dart
grep -rn "contactQueries" server/src | grep -i "log\."
# 서울 도우미 중복 정의가 없어야 함(AC-013)
grep -rn "Duration(hours: 9)" packages/kolbi_core/lib
```

**완료 확인(번호 없는 전체 확인, D-11, 0.1.0의 AC-025를 옮김)**: §A.1처럼 따로 띄운 시뮬레이터 서버(포트 8896, 스크래치 `DATA_FILE`)와 그 서버를 가리키는 웹 앱에서, 확인 카드의 시각 고르기로 3분 뒤를 골라 [예약하기]를 누르고 기다리면 대화 카드가 "오늘 오후 …에 걸 예정" → 진행 → 결과로 바뀌고 업무 탭 예정 묶음에서 사라진다. 서버를 껐다 켜는 경우(AC-007 수동 짝)와 `SCHEDULER_ENABLED=false`도 progress에 명령·결과를 적는다. 소유자 개발 서버·`server/.env`는 쓰지 않는다. 위 명령이 모두 통과한다(`flutter analyze`는 기준선 info 그대로).

## §E 위험(실행)

| ID | 위험 | 대응 |
|---|---|---|
| R1 | 새 앱이 소유자 서버에 예약을 만들기 시작하면 실제로 걸린다 | §A.1 병합·연결 협의, `SCHEDULER_ENABLED=false` 수단, 연습 서버에서만 시험 예약 |
| R2 | `flutter_contacts` 버전·플랫폼 설정과 iOS 권한 빌드 설정이 지금 빌드와 맞지 않음 | §A.3 첫 확인, 맞지 않으면 blocker 보고(OD-7 (B)(C) 검토) |
| R3 | 알림 맞추기 연결(셸 공급자 → routines 기능) | 기능 → 셸 import는 이미 있음(`approval_listener.dart:7-8`), 구조 시험 그대로 통과 확인 |
| R4 | `createOnce` 동기 구간이나 실행기의 업무별 처리에 `await`이 끼어듦 | 동시 요청 행(AC-004 3), 겹친 tick·tick 중 취소 행(AC-005 (e)(f)), 코드에 `@MX:WARN` 유지 |
| R5 | `isOngoing` 뜻을 좁히는 것이 다른 화면(오늘 탭 칸 수·알림 띠)을 흔듦 | `scheduled`만 빼고 나머지는 그대로, 기존 시험 그대로 통과 확인 |
| R6 | `assertWithinLimits`를 주입 시계로 바꾸면 실제 시각을 가정한 기존 시험이 깨짐 | §B.3 행, 고정 자료를 주입 시계 기준으로 |
| R7 | 예약 분기 전용 전이(`awaiting_approval → failed`, `planning`·`awaiting_approval → scheduled`)가 다른 업무에 쓰임 | 서비스에서 예약에서 온 업무(`callAt` 있음)만 쓰고, AC-025 (f)로 시험·grep |
| R8 | 반복 알림 상한 64 → 56과 id 범위 나누기가 ROUTINE-001 시험을 흔듦 | §B.8 행, 플랫폼 어댑터의 id 범위 지우기를 가짜 스케줄러 시험으로 확인 |
