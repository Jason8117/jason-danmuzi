# SPEC-SCHED-001 실행 계획

서버를 먼저 끝내고(M1~M3), 그다음 kolbi_core(M4), 앱 연락처(M5), 앱 예약 화면(M6)을 한다. 서버 변경은 더하기라 서버만 들어간 상태에서도 지금 앱이 그대로 돈다(새 앱만 `callAt`을 보냄). 시간 예측은 쓰지 않는다. 방법은 TDD(RED → GREEN → REFACTOR)이고, 각 마일스톤은 실패하는 시험을 먼저 쓴다.

## §A 마일스톤

| M | 이름 | 범위(REQ) | 끝나는 조건 |
|---|---|---|---|
| M1 | 서버 도메인 | REQ-001, REQ-002·006의 순수 규칙 | `scheduled` 전이, `validCallAt`·`dueDecision`(서울 시각 경계 표 포함), `FailureCode` `missed`, 재시작 복구가 `scheduled`를 건너뜀 |
| M2 | 서버 서비스·HTTP·실행기 | REQ-002~010 | `POST /v1/tasks` `callAt`, 한도, 같은 키, `reschedule`, 취소, `ScheduleRunner`(가짜 시계), 늦은 창, 재시작 유지(저장 파일 다시 열기), 종료 시 멈춤, `features` |
| M3 | 서버 AI | REQ-011·012 | `contactQueries`(프롬프트·`AiBrain` 검사·서비스 기본값·규칙 해석기), 사람 상대 지시문·첫 말·규칙 계획, 평가 세트 행, `npm run eval -- --offline` |
| M4 | kolbi_core | REQ-013, REQ-017·019·024의 순수 부분 | `TaskStatus.scheduled`, 모델 필드, `reschedule`, 서울 표시·조용한 시간, `groupTasks` 예정, `matchContacts`, `alarmPlanFor`의 예약 알림 |
| M5 | 앱 연락처 | REQ-020·021·022 | `flutter_contacts` 고정 버전, 포트·어댑터·가짜, 허락 시트, 고르기 카드, iOS·Android 권한 글, 웹 대체, 구조 시험, 개인 정보 grep |
| M6 | 앱 예약 화면과 회귀 | REQ-014~019, REQ-023 | 예약 모드 확인 카드, [예약하기] 출입구, 업무 카드 예약 상태·시간 시트, 업무 탭 "예정", 알림 연결, SRV-001 문장 분기 정리, 앱 전체 시험·분석, 연습 서버 웹 확인(AC-025) |

차례: M1 → M2 → M3 → M4 → M5 → M6. M4는 M2·M3의 응답 모양에 기댄다. M6은 M4·M5 위에 선다.

### §A.1 서버 확인 방법(에픽 D-11)

- 소유자의 개발 서버(기본 체크아웃 `tsx watch`)는 실제 통화에 쓰인다. 건드리지 않고 시작·종료도 하지 않는다.
- run의 서버 확인은 작업 트리에서 셸 환경을 비우고 따로 띄운 시뮬레이터 서버로만 한다:
  `cd /Users/jason/Documents/Jason-Danmuzi/wt-sched-001/server && env -i PATH="$PATH" HOME="$HOME" PORT=8896 HOST=127.0.0.1 CALL_PROVIDER=simulated DATA_FILE=<스크래치>/tasks.json npx tsx src/index.ts`
  `env -i`는 셸 프로필이 내보낸 모델 키·KAT 설정을 물려받지 않게 한다(키가 없으면 규칙 해석기, `callAt`은 늘 null이므로 예약 시험은 HTTP로 `callAt`을 직접 넣는다). `--env-file`을 쓰지 않고 `server/.env`를 읽지 않는다.
- 재시작 유지 확인(AC-007의 수동 짝): 같은 `DATA_FILE`로 위 서버를 띄워 3분 뒤 예약을 만들고, 프로세스를 끈 뒤 다시 띄워 `GET /v1/tasks`에서 `scheduled`가 남았는지, 시각이 되면 시뮬레이터 통화로 넘어가는지 본다. 이 확인은 시뮬레이터 서버에서만 한다.
- 시험(vitest)은 가짜 시계와 `ScheduleRunner.tick()` 직접 호출로 하고 실제 타이머를 기다리지 않는다.
- 병합: 기본 체크아웃으로 병합하면 `tsx watch`가 다시 켜지고 그때부터 예약이 실제로 걸린다. 병합 시각과 남은 시험 예약이 없는지를 소유자와 맞춘다(spec §7 S-1).

### §A.2 결정 기본값

OD-1~OD-9는 결정 대기다. run은 소유자 결정 뒤 시작하며, 결정이 권장값과 다르면 manager-spec이 spec·design·acceptance를 먼저 고친다.

## §B 파일 목록

### §B.1 서버 — 새 파일 (소스 2, 시험 3)

| 파일 | 내용 |
|---|---|
| `server/src/domain/schedule.ts` | 상수(1분·30일·10분·20개·15초), `validCallAt`, `dueDecision` |
| `server/src/services/scheduler.ts` | `ScheduleRunner`(start/stop/tick) |
| `server/src/domain/schedule.test.ts` | 시각 경계 표(서울 자정 넘김, `Z`·`+09:00`·오프셋 없음, 1분·30일 경계, 늦은 창 경계) |
| `server/src/services/scheduler.test.ts` | 가짜 시계 tick: fire·wait·missed·동시 한도 미룸·하루 한도·예외 격리·stop |
| `server/src/http/schedule.test.ts` | `app.inject`: 만들기·400·429·같은 키·reschedule·cancel·delete 409·features·재시작(저장 파일 다시 열기) |

### §B.2 서버 — 고치는 파일 (13)

| 파일 | 바꿈 |
|---|---|
| `server/src/domain/types.ts` | `scheduled`, `callAt`, `targetKind`, `FailureCode` `missed`, `IntakeResult.contactQueries`, `IntakeContent.contactQueries` |
| `server/src/domain/stateMachine.ts` | `scheduled` 행 |
| `server/src/domain/seoulTime.ts` | `ZONED` 내보내기(복사 없이 같이 씀) |
| `server/src/http/schemas.ts` | `CreateTaskBody.callAt`·`targetKind`, `RescheduleBody` |
| `server/src/http/app.ts` | `reschedule` 경로, `features` `scheduled_calls` |
| `server/src/services/callService.ts` | `create`의 예약 분기, `createOnce` 차례, `reschedule`, `listScheduled`·`fireScheduled`·`markMissed`, 재시작 복구 거름, `draftIntake` `contactQueries` 기본값·거름 |
| `server/src/brain/prompts.ts` | 해석 프롬프트 `contactQueries` 줄, 사람 상대 칸, `openingLine(targetKind)`, 계획 입력 |
| `server/src/brain/aiBrain.ts` | `contactQueries` 읽기·검사 |
| `server/src/brain/heuristicBrain.ts` | 사람 상대 규칙 계획 단계 셋 |
| `server/src/brain/models/eval.ts` | `contactQueries` 첫 값 채점 |
| `server/eval/fixtures/intake.jsonl`, `server/eval/recorded/synthetic/intake.jsonl` | 사람 상대 행 넷 |
| `server/src/index.ts` | `ScheduleRunner` 만들고 `start()` |
| `server/src/shutdown.ts` | 단계 0에서 `stop()` |

`container.ts`는 실행기가 `calls`와 시계만 쓰므로 바꾸지 않는 것을 기본으로 하고, 시계 주입이 컨테이너에 있으면 그 자리에 더한다(run M2 처음 확인).

### §B.3 서버 — 바뀌는 기존 시험(예상, run M1에서 코드 대조로 확정)

| 시험 | 이유 |
|---|---|
| `server/src/domain/domain.test.ts`(전이 표가 있으면) | `scheduled` 행 |
| `server/src/services/callService.test.ts` 재시작 복구 묶음 | `scheduled` 건너뜀 행 더하기(기존 행은 그대로) |
| `server/src/http/app.test.ts` `/v1/config` | `features`에 `scheduled_calls` |
| `server/src/brain/prompts.test.ts` | 사람 상대 칸·첫 말(업체 지시문은 바이트 그대로) |
| `server/src/http/srvIntake.test.ts` | 응답에 `contactQueries` |
| `server/src/shutdown.test.ts` | 실행기 멈춤 확인 |

### §B.4 kolbi_core — 새 파일 (소스 2, 시험 3)

| 파일 | 내용 |
|---|---|
| `packages/kolbi_core/lib/src/format/seoul_time.dart` | `toSeoul`, `scheduledLabel`, `isQuietHour`, `seoulToUtc` |
| `packages/kolbi_core/lib/src/contacts/contact_match.dart` | `DeviceContact`, `ContactCandidate`, `matchContacts`, `maskPhoneMiddle` |
| `packages/kolbi_core/test/seoul_time_test.dart` | 기기 시간대 셋(UTC·Asia/Seoul·America/Los_Angeles 흉내: UTC `DateTime` 입력)에서 같은 글, 자정 경계, 조용한 시간 경계 |
| `packages/kolbi_core/test/contact_match_test.dart` | 같음 먼저·포함·한 글자·공백·대소문자·중복 번호·5개 한도·010 먼저 |
| `packages/kolbi_core/test/schedule_models_test.dart` | `scheduled` 파싱·라벨·`isOngoing` 아님, `callAt`·`targetKind`·`contactQueries` JSON, `groupTasks` 예정, 예약 알림 계획 |

### §B.5 kolbi_core — 고치는 파일 (8)

`models/call_models.dart`(상태·`CallTask.callAt`·`targetKind`·`NewCallRequest`·`failureCode missed` 문구), `models/intake_models.dart`(`contactQueries`), `data/calls_repository.dart`(`reschedule`), `tasks/task_groups.dart`(예정), `chat/chat_entries.dart`(`ConfirmPrompt.callAt`·`scheduleMode`, `ContactPickPrompt`), `routines/alarm_plan.dart`(`ScheduledCallNotice`), `places/place_intent.dart`(필요하면 `scheduled` 전달만), `lib/kolbi_core.dart`(내보내기).

### §B.6 앱 — 새 파일 (소스 5, 시험 2)

| 파일 | 내용 |
|---|---|
| `app/lib/features/assistant/contacts/contacts_port.dart` | `ContactsPort`, `ContactsPermission`(granted·denied·permanentlyDenied·unsupported), 공급자 |
| `app/lib/features/assistant/contacts/platform_contacts.dart` | `flutter_contacts`·`permission_handler`(`Permission.contacts`) 어댑터, `kIsWeb`·`MissingPluginException` → unsupported |
| `app/lib/features/assistant/contacts/contacts_consent_sheet.dart` | 허락 시트 |
| `app/lib/features/assistant/contacts/contact_pick_card.dart` | 고르기 카드 |
| `app/lib/features/calls/presentation/chat/schedule_time_sheet.dart` | 시간 시트(칩·날짜·시각, 조용한 시간 줄) |
| `app/test/schedule_test.dart` | 예약 모드 카드·[예약하기]·오류 문구·업무 카드 예약 상태·취소·시간 바꾸기·업무 탭 예정·`missed` 이유 줄·옛 서버 분기 |
| `app/test/contacts_test.dart` | 가짜 연락처: 하나·여럿·없음·거부·영구 거부·웹·플러그인 없음·[번호 직접 입력]·걸 시각과 함께 |

### §B.7 앱 — 고치는 파일 (13)

`app/pubspec.yaml`(`flutter_contacts` 정확한 버전), `app/ios/Runner/Info.plist`(`NSContactsUsageDescription` "전화할 분의 번호를 찾을 때만 써요. 연락처는 이 기기 밖으로 나가지 않아요."), `app/android/app/src/main/AndroidManifest.xml`(`READ_CONTACTS`), `app/lib/features/assistant/assistant_screen.dart`(분기), `app/lib/features/calls/presentation/chat/confirm_card.dart`(예약 모드), `app/lib/features/calls/presentation/chat/chat_call_start.dart`(오류 코드 둘), `app/lib/features/calls/presentation/chat/task_status_card.dart`(예약 상태), `app/lib/features/inbox/inbox_screen.dart`(예정 묶음), `app/lib/shell/chat_cards.dart`(고르기 카드 그리기), `app/lib/shell/task_feed.dart`(예약 알림 공급자), `app/lib/features/routines/routines_controller.dart`(알림 계획 입력), `app/test/support/fakes.dart`(가짜 연락처·`reschedule`·서버 정보), `app/test/architecture_test.dart`(연락처 패키지는 어댑터 한 곳).

### §B.8 바뀌는 기존 앱 시험(예상, run M6에서 확정)

| 시험 | 이유 |
|---|---|
| `app/test/srv_features_test.dart`의 걸 시각 행 | 서버 정보에 `scheduled_calls`가 없을 때는 그대로, 있을 때 행을 새 파일에 따로 둠(기존 행은 바꾸지 않는 것이 목표) |
| `app/test/inbox_test.dart` | 묶음 차례에 "예정"(예약이 없으면 안 보이므로 기존 행은 그대로일 가능성이 큼) |
| `app/test/architecture_test.dart` | 연락처 패키지 행 더하기 |

합계(예상): 새 19(소스 9·시험 8·평가 자료 2는 고침으로 셈) + 고침 34 안팎. 정확한 수는 run 끝에 progress에 적는다.

## §C TDD 차례(마일스톤 안)

- M1: `schedule.test.ts` 경계 표 RED → `schedule.ts` GREEN → 전이 시험 RED → `stateMachine.ts` → 재시작 복구 시험(`scheduled` 남음) RED → 거름 한 줄.
- M2: `schedule.test.ts`(http) 만들기 201/400/429 RED → 서비스·스키마 → 같은 키 RED → 차례 → reschedule/cancel/delete RED → 경로 → `scheduler.test.ts` RED → 실행기 → 재시작(저장 파일 다시 열기) RED → 연결. 마지막에 서버 전체 `npm test`·`npm run typecheck`.
- M3: `srvIntake.test.ts`·`aiBrain.test.ts`에 `contactQueries` 행 RED → 프롬프트·검사 → `prompts.test.ts` 사람 상대 RED → 지시문 → 평가 세트 → `npm run eval -- --offline`.
- M4: 모델 JSON 시험 RED → 모델 → 서울 표시 RED → 함수 → 묶음 RED → `groupTasks` → 맞추기 RED → 함수 → 알림 계획 RED → `alarmPlanFor`.
- M5: 구조 시험 RED(어댑터 한 곳) → 포트·가짜 → 위젯 시험 하나씩(하나·여럿·없음·거부·웹) RED → 분기.
- M6: 위젯 시험(예약 모드 카드) RED → 카드 → 출입구 → 업무 카드 → 시간 시트 → 업무 탭 → 알림 연결 → 앱 전체 `flutter test`·`flutter analyze` → 연습 서버 웹 확인.

## §D 검증 명령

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
```

## §E 위험(실행)

| ID | 위험 | 대응 |
|---|---|---|
| R1 | 병합 순간 개발 서버가 예약을 실제로 건다 | §A.1 병합 협의, 연습 서버에서만 시험 예약 |
| R2 | `flutter_contacts` 버전·플랫폼 설정(Android Gradle·iOS 최소 판)이 지금 빌드와 맞지 않음 | M5 처음에 pub.dev에서 안정판·요구 사항을 확인하고, 맞지 않으면 blocker로 보고(OD-7 (C) 검토) |
| R3 | 알림 계획을 기능 간 import 없이 합치기(spec S-4) | M6 처음에 구조 시험으로 확인, 안 되면 맞추기를 셸로 옮김 |
| R4 | `createOnce`의 동기 구간에 시각·한도 검사를 넣다가 `await`이 끼어듦 | 동시 요청 시험(같은 키 두 요청 `Promise.all`)을 예약 본문으로 한 행 더함 |
| R5 | `isOngoing` 정의 변경이 다른 화면(오늘 탭 칸 수·알림 띠)을 흔듦 | `scheduled`를 별도 조건으로 빼고 `isOngoing` 뜻은 "걸기 시작한 뒤"로 문서화, 기존 시험 그대로 통과 확인 |
