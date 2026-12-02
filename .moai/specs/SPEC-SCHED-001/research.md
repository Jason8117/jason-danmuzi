# SPEC-SCHED-001 조사 기록

base `44f4e64`(main, SRV-001 병합) 작업 트리 `wt-sched-001`에서 직접 읽어 맞춘 사실만 적는다. 줄 번호는 이 base 기준이다.

## R1. 서버 업무 상태와 전이

- 상태 값은 아홉 개(`server/src/domain/types.ts:3-12`), 전이 표는 `server/src/domain/stateMachine.ts`의 `TRANSITIONS`. `scheduled`는 없다.
- `ACTIVE_CALL_STATUSES = dialing·ringing·in_progress`, `TERMINAL_STATUSES = completed·failed·canceled`(`types.ts:244-245`).
- 취소(`callService.ts:421-435`): 통화 중이 아니면 `finishWithoutCall(task, "canceled")`. 삭제(`:453-461`): 끝났거나 `awaiting_approval`만, 아니면 409.
- 재시작 복구(`callService.ts:132`): 끝났거나 `awaiting_approval`이 아니면 모두 `interrupted`로 끝냄. `scheduled`를 더하면 이 거름을 고쳐야 한다.

## R2. 자동 시작 경로(예약 실행이 다시 쓰는 것)

- `create`(`:285`) → `plan`(`:463`) → `autoStart`가 참이면 `planForAutoStart`(`:491`, 규칙 계획을 바로 넣음, SRV-001 OD-4 (A)) → `autoStart`(`:546`) → `approvePlan`(`:392`, 번호 재검사 `:401`, 한도 `assertWithinLimits` `:589-599`).
- `autoStart` 실패는 `autoStartBlocked`로 남고 업무는 `awaiting_approval`에 머문다(`:546-563`). 동시 한도는 `dialing·ringing·in_progress`만 세므로(`:590-592`) 같은 확인에서 건 `planning` 업무는 자리로 세지 않는다. 그래서 거는 시각의 확인만으로는 `approvePlan`의 429를 막지 못한다(plan-audit 1회차 M2). spec 0.1.1은 자리 확인에 발신 전 자동 시작 업무를 함께 세고, 그 뒤의 실패는 예약에서 온 업무만 `schedule_blocked`로 끝낸다(REQ-025, OD-10).
- 하루 한도는 `Date.now()`로 센다(`:594`). 주입 시계로 바꾼다(REQ-025).
- 저장은 300ms 모아 쓰기(`server/src/store/taskStore.ts:91`), `planForAutoStart`는 발신 전에 `flush()`를 기다린다(`callService.ts:508-515`).
- 한도: `MAX_CONCURRENT_CALLS` 기본 2, `MAX_CALLS_PER_DAY` 기본 30(`server/src/config.ts:58-59`).

## R3. 시각

- `server/src/domain/seoulTime.ts`: 서울은 1988년 뒤 서머타임 없는 +09:00이라 덧셈으로 정확하다(`:1`), `seoulIso`·`seoulTodayLine`, `ZONED` 꼴(`:30`, `Z`도 허용), `usableCallAt`(1분~366일).
- 해석 프롬프트의 `callAt` 규칙(`server/src/brain/prompts.ts:78`): 이 전화를 걸 시각일 때만, 부탁할 일의 시각은 `goal`.
- Node `setTimeout`의 지연은 2^31-1 ms(약 24.8일)를 넘으면 1 ms로 바뀐다(Node 문서의 알려진 동작, 이 계획에서 실행해 확인하지 않음). 30일 범위라 긴 타이머 하나 대신 짧은 간격 확인을 쓴다.

## R4. 반복 알림(ROUTINE-001)과 다시 쓸 수 있는 것

- 서버 `routines`는 정의만 저장한다(`server/src/routines/types.ts`, `JsonFileRoutineStore`). 서버에서 시각에 맞춰 무엇을 실행하는 코드는 없다(`server/src`에 스케줄러 없음).
- 울림은 기기 로컬 알림이다: 포트 `NotificationScheduler`(`app/lib/features/routines/alarms/notification_scheduler.dart`), `replaceAll`이 모든 대기 알림을 바꾼다. 계획은 kolbi_core `alarmPlanFor`(`packages/kolbi_core/lib/src/routines/alarm_plan.dart:156`, iOS 64개 한도), 맞추기 자리는 `app/lib/features/routines/routines_controller.dart:179`.
- 구조 시험: `flutter_local_notifications`·`timezone`은 스케줄러 파일 하나만(`app/test/architecture_test.dart:284-292`), routines 기능은 `permission_handler`를 쓰지 않음(`:308-313`), 기능 간 import 허용 목록은 비어 있음(`:8`).
- 결론: 예약 실행에는 서버 쪽에 다시 쓸 스케줄러가 없으므로 새로 만든다. 기기 알림 계획은 다시 쓴다(REQ-019).

## R5. 앱의 해석 분기(SRV-001)

- `assistant_screen.dart:640-700` `_submit`, `:701-760` `_targetBranch`: 막힌 번호 → 걸 시각 신호(`result.scheduled`, `:722`, 문장 `:723`) → 사람·번호 없음(`:716-720`, 번호 묻기 줄 `:763-766`).
- `IntakeResult.scheduled => callAt != null || callAtRequested`(`packages/kolbi_core/lib/src/models/intake_models.dart:161`), `PlaceSearchStart.scheduled`(`place_models.dart:133`), `autopilot.dart:103`에서 자동 고르기를 막음.
- 단일 출입구 `startCallFromChat`(`app/lib/features/calls/presentation/chat/chat_call_start.dart:46`), 한 번 다시 보내기 `createWithOneResend`(`:24`).
- 확인 카드 키: `chat-confirm-start`(`confirm_card.dart:373`), 번호 칸 `plan-phone-field`(`:197`), `focusNumber`(`:200`).

## R6. 앱 상태 모델과 옛 앱

- `TaskStatus.parse`는 모르는 값을 `failed`로 읽는다(`packages/kolbi_core/lib/src/models/call_models.dart:48`). `isOngoing => !isTerminal && this != awaitingApproval`(`:54` 부근)이라 `scheduled`를 더하면 따로 빼야 한다.
- 업무 묶음 `groupTasks`(`packages/kolbi_core/lib/src/tasks/task_groups.dart:58`), 업무 탭 묶음 머리(`app/lib/features/inbox/inbox_screen.dart:127-135`).

## R6b. 새 상태가 닿는 `switch`와 화면(plan-audit 1회차 S6, grep으로 확인)

- `packages/kolbi_core/lib/src/chat/chat_layout.dart:213` `_phaseOf`, `tasks/task_steps.dart:68`, `app/lib/features/calls/presentation/call_detail_screen.dart:193`·`:281`, `app/lib/features/history/history_screen.dart:14` `historyChipOf`, `packages/kolbi_ui/lib/src/widgets/status_chip.dart:32-40`.
- `chat/chat_approval.dart:40`은 `!isTerminal`로 거르지만 예약 업무에는 승인이 없다.
- `app/lib/features/calls/presentation/home_screen.dart:112`는 `LiveStatus`의 `switch`이고 파일에 `TaskStatus` 사용이 없다.
- 서울 시각 도우미가 이미 있다: `seoulOffset`(`packages/kolbi_core/lib/src/follow_up.dart:8`), `chatClockLabel`(`chat/chat_layout.dart:58`), `clockLabel`(`routines/reminder_text.dart:76`), 요일 이름(`reminder_text.dart:71`).
- 기능이 셸을 가져오는 일은 이미 있다(`app/lib/features/calls/presentation/approval_listener.dart:7-8`). 알림 누름은 `app/lib/shell/routine_feed.dart:64` `_routineIdOf`, `AlarmRequest.routineId`는 필수 필드다(`alarm_plan.dart:69-97`).
- 대화 요청은 `newCallRequestFor`가 늘 `autoStart: true`로 만든다(`packages/kolbi_core/lib/src/autopilot/autopilot.dart:112-127`). `CreateTaskBody`는 `.strict()`가 아니라 옛 서버는 모르는 `callAt`을 버린다(`schemas.ts:6`).

## R7. 연락처 관련 지금 상태

- 앱 의존에 연락처 패키지가 없다(`app/pubspec.yaml`). `permission_handler: ^13.0.2`는 있고 받아쓰기 어댑터가 쓴다(`app/lib/features/assistant/speech/platform_speech_recognizer.dart:6`).
- iOS `Info.plist`에 `NSContactsUsageDescription`이 없고, Android 매니페스트에 `READ_CONTACTS`가 없다.
- CHAT-005 연결 시트의 "연락처" 줄은 준비 중 표시뿐이다(`app/lib/features/assistant/chat_menus.dart:212`).
- `flutter_contacts`의 최신 판·플랫폼 요구는 이 계획에서 확인하지 않았다(네트워크 조회 없음). run M5 처음에 확인한다(plan §A.3).
- `app/ios`에는 `Podfile`이 없다(`Flutter`, `Runner`, `Runner.xcodeproj`, `Runner.xcworkspace`, `RunnerTests`). `permission_handler`가 iOS에서 권한별 빌드 설정을 요구하는지는 확인하지 않은 가설이다(plan §A.3 2번).

## R8. `/v1/config` 기능 알림

- `features`는 `server/src/http/app.ts:205-213`. 앱은 `ServerInfo.has`로 이름이 있을 때만 새 동작을 켠다(SRV-001 REQ-021).
