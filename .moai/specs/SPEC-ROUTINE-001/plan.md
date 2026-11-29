# SPEC-ROUTINE-001 구현 계획 (0.1.2)

검토 순서 안내: 바뀔 가능성이 큰 결정(서버 계약과 저장, 실시간 호환, 알림 예약 계획과 문구, 알림 패키지와 권한 흐름)을 앞에 두고, 화면 문구·플랫폼 선언·등록 한 줄 같은 기계적 작업을 뒤에 둔다. 계약과 표는 `design.md`, 근거와 줄 번호는 `research.md`다.

## A. 접근 방식

### A.0 순서를 이렇게 정한 이유

앱의 화면·예약·시험이 모두 서버 응답 모양(`design.md` D1)과 두 순수 함수(다음 알림 시각 D4, 알림 계획 D5)에 기댄다. "멈춤·삭제는 예약을 남기지 않는다", "잠금 화면 글에 민감 정보가 없다"는 나중에 덧붙이기 어려운 성질이라, 순수 함수와 그 예시 표부터 시험으로 고정하고(RED) 화면은 그 위에 얹는다. 로컬 알림 패키지는 실제 기기 동작을 시험으로 볼 수 없으므로 포트 뒤에 두고, 패키지 추가·플랫폼 설정은 화면이 가짜 예약기로 다 돈 뒤에 한다.

### A.1 서버 `routines` 모듈 (REQ-001~REQ-009)

- 장소 모듈(`server/src/places/`)과 같은 모양: 타입·규칙·저장소·서비스를 모듈 폴더에 두고, 경로는 `app.ts`에서 검증 → 서비스 호출만 한다. 조립은 `container.ts` 한 곳.
- 검증은 `schemas.ts`의 zod 스키마(`RoutineInputBody`, `RoutinePatchBody`, `RoutineParams`). `superRefine` 메시지는 고정 문구라 입력 값이 오류 응답에 나오지 않는다(`app.ts:145-147`은 이슈 경로·메시지만 싣는다).
- `RoutineError(status, code, message)`를 오류 처리기에서 `ServiceError`와 같은 줄에 더해 상태로 바꾼다(`app.ts:148-150` 옆).
- 저장은 즉시 저장이고, 변경 연산 전체(읽기 → 검사 → 새 목록 → 저장 → 메모리 바꿈 → 발행)를 저장소당 Promise 사슬 하나로 직렬화한다. 메모리는 저장 성공 뒤에만 바뀐다(`design.md` D2). 한도 검사도 이 구간 안이다. `JsonFileRoutineStore`는 작업 저장소를 상속하지 않고 같은 원자적 쓰기 방식만 따른다. 그래서 `store/taskStore.ts`·`shutdown.ts`·그 시험이 바뀌지 않는다.
- 이벤트는 기존 `EventBus`의 유니온 타입만 넓힌다. 스트림 경로(`app.ts:226-237`)는 그대로 버스 이벤트를 보내므로 코드 변경이 없다.
- 메서드는 `GET`·`POST`·`DELETE`만 써서 CORS 목록(`app.ts:132`)과 앱 `ApiClient`를 고치지 않는다.
- `AppDeps.routines`는 선택값이고, 없으면 경로를 등록하지 않는다(404, 옛 서버와 같음). `createContainer`의 반복 저장소 인자도 선택값(기본 `InMemoryRoutineStore`)이라 세 인자로 부르는 `places/placeSearch.test.ts:194`가 그대로다(`design.md` D1).
- `loadConfig`가 실제 반복 파일 경로(`routinesFile` = `ROUTINES_FILE` 또는 `dirname(DATA_FILE)/routines.json`)를 계산해 config에 싣고, 그 경로가 `DATA_FILE`과 `path.resolve`로 같으면 기동을 거절한다(기본 경로 충돌 포함, `design.md` D2).

### A.2 `kolbi_core` (REQ-010~REQ-014)

- 순수 함수 다섯(`nextOccurrence(s)`, `alarmPlanFor`, `reminderTextFor`, `openUrlCheck`, `reminderDraftFor`)은 예시 표를 먼저 시험으로 쓴다. 서울 시각은 `seoulOffset` 고정 오프셋으로 계산해 `timezone` 의존을 `kolbi_core`에 들이지 않는다.
- `openUrlCheck`는 서버 `checkOpenUrl`과 같은 규칙(허용 목록 방식: `https://` 글자 접두 + 호스트, 또는 거절 목록 밖의 `scheme://`)과 같은 예시 표(`design.md` D7, 스물아홉 줄)를 두 언어 시험이 같이 고정한다(PLACE-001 D6 공유 표와 같은 방식). 해석기(`new URL`·`Uri.parse`)의 차이는 글자 검사를 먼저 하고 표로 고정해 막는다.
- 일정 글자 `scheduleLabel`은 `design.md` D6.1 표로 고정하고 카드·T07·의미 라벨이 함께 쓴다.
- `RoutinesRepository`는 `ApiClient`의 `get`·`post`·`delete`만 쓴다. `parseEvent`는 반복 이벤트 둘만 읽는다.
- `CallsRepository.parseEvent`는 고치지 않고, 반복 이벤트에 `null`을 주는 시험만 더한다(옛 앱 증명).

### A.3 앱 화면 (REQ-015~REQ-018, REQ-024)

- 기능 간 import 금지 때문에 업무 탭과 비서는 `shell/routine_feed.dart`를 거쳐 반복 기능을 연다(장소 기능의 `shell/place_search.dart`와 같은 다리).
- 업무 탭은 반복 묶음 자리(`inbox_screen.dart:120-126`)에 `RoutineGroup` 위젯을 둔다. 빈 상태 분기(`:27-37`)는 "작업도 반복도 없을 때"로 좁힌다. 목록을 받지 못한 모든 경우 지금 문장을 그대로 보여 기존 시험을 지킨다(`design.md` D8.3).
- H06은 모달 시트, T07은 업무 갈래의 새 경로 `/routines/:id`. 비서에서 여는 H06은 비서 화면 위의 시트다(경로를 더하지 않음).
- 비서 분기는 `_submit`(`assistant_screen.dart:124-148`)의 맨 앞, 프로필 확인(`:127-132`)보다 먼저 `reminderDraftFor(text)`를 본다. 값이 있으면 서버를 부르지 않는다.

### A.4 알림 예약과 누름 (REQ-019~REQ-023)

- 포트 `NotificationScheduler`(권한 상태·요청·`replaceAll`·누름 스트림·시작 누름)와 `UrlOpener`(`open`)를 앱 안에 두고, 실제 구현은 `alarms/` 폴더의 두 파일만 패키지를 가져온다. 시험은 `FakeNotificationScheduler`(현재 걸린 목록·`replaceAll` 호출 기록·권한 상태 조절·누름 흘리기)와 `FakeUrlOpener`(연 주소 기록·성공 여부 조절).
- 반복 컨트롤러 공급자는 Riverpod 자동 재시도를 끈다(`retry`가 늘 `null`, `design.md` D8.1).
- 알림 권한의 "물었음"은 `SharedPreferences` 키 `routines.notificationAsked`이고, OS에서는 켜짐·꺼짐만 읽는다. `permission_handler`를 쓰지 않는다(`design.md` D9.3).
- 알림으로 앱이 켜졌는데 목록을 2초 안에 확인하지 못하면 주소를 열지 않고 T07을 연다(`design.md` D9.5).
- 맞추기는 반복 컨트롤러의 한 메서드(`reconcile`)이고, 목록이 바뀌는 모든 곳(요청 성공, 이벤트, 다시 읽기)에서 부른다. 같은 계획이면 예약기 호출을 생략해도 되지만, 이번에는 단순하게 늘 다시 건다.
- 작업 컨트롤러에 원문 메시지 방송(`liveMessages`)만 더해 반복 다리가 같은 WebSocket을 듣는다(`design.md` D8.2). 작업 처리 코드(`calls_controller.dart:32-35`, `:55-66`)는 바꾸지 않는다.
- 시작 맞추기·누름 처리 등록은 `main.dart`에서만(`design.md` D8.3). `main.dart`는 `ProviderContainer`를 만들어 `UncontrolledProviderScope`로 넘기는 모양으로 바꾼다.
- 웹·플러그인 없음은 플랫폼 예약기가 `unsupported`로 알린다(`kIsWeb`, `MissingPluginException`).

## B. 변경 파일 (`7ba82e1` 기준으로 확인)

### B.1 서버

| 파일 | 변경 | 이유 |
|------|------|------|
| `server/src/routines/types.ts` | 새 파일 | `Routine`, `RoutineSchedule`, `RoutineInput`, `RoutinePatch`, `RoutineError`(REQ-001) |
| `server/src/routines/openUrl.ts` | 새 파일 | `checkOpenUrl`(REQ-006, D7) |
| `server/src/routines/routineStore.ts` | 새 파일 | `RoutineStore` 포트, `InMemoryRoutineStore`, `JsonFileRoutineStore`(즉시 원자적 쓰기, REQ-005) |
| `server/src/routines/routineService.ts` | 새 파일 | 목록·만들기·고치기·멈추기·다시 켜기·지우기, 판, 한도, 직렬 구간(실패 시 메모리 불변), 이벤트(REQ-002~005, 007) |
| `server/src/routines/openUrl.test.ts` | 새 파일 | D7 공유 예시 표 |
| `server/src/routines/routineStore.test.ts` | 새 파일 | 원자적 쓰기, 다시 읽기, 깨진 파일, 쓰기 실패(가짜 fs) |
| `server/src/routines/routineService.test.ts` | 새 파일 | 판·멈춤 반복·한도·실패 시 메모리 불변·이벤트 수 |
| `server/src/http/routines.test.ts` | 새 파일 | 경로 계약(401·400·404·409·500), 스트림 이벤트, 로그 금지, `/v1` 불변(AC-002, 004, 008, 009) |
| `server/src/http/app.ts` | 수정 | `AppDeps.routines`(`:25-37`), 오류 처리기에 `RoutineError`(`:148-150` 옆), 경로 여섯(`:202` 뒤) |
| `server/src/http/schemas.ts` | 수정(더하기) | `RoutineInputBody`, `RoutinePatchBody`, `RoutineParams`(`:74` 뒤) |
| `server/src/events/eventBus.ts` | 수정(더하기) | `ServerEvent`에 `routine.updated`·`routine.deleted`(`:8-10`) |
| `server/src/container.ts` | 수정 | `RoutineService` 조립, `Container.routines`(`:16-25`, `:80`). 반복 저장소는 넷째 선택 인자(기본 `InMemoryRoutineStore`, `:28`의 세 인자 호출 유지) |
| `server/src/config.ts` | 수정(더하기) | `ROUTINES_FILE` 선택값(`:19-51`), 실제 반복 경로 `routinesFile` 계산, 그 경로가 `DATA_FILE`(`:25`)과 같으면 거절하는 검사 |
| `server/src/index.ts` | 수정 | 반복 저장소 열기(`:9` 옆, 경로는 `config.routinesFile`만 씀), `buildApp`에 넘김(`:14`), 기동 로그에 `routines: <개수>`(제목 없음) |
| `server/src/architecture.test.ts` | 수정(더하기만) | D2 구조 규칙 셋(파일 끝 `:131` 뒤) |
| `server/.env.example` | 수정(더하기) | `# ROUTINES_FILE=` 주석 한 줄과 기본값 설명 |

서버 16개(새 8, 수정 8).

### B.2 `kolbi_core`

| 파일 | 변경 | 이유 |
|------|------|------|
| `packages/kolbi_core/lib/src/models/routine_models.dart` | 새 파일 | `Routine`, `RoutineSchedule`, `RoutineFreq`, `RoutineDraft`, JSON 해석(REQ-013) |
| `packages/kolbi_core/lib/src/data/routines_repository.dart` | 새 파일 | 경로 여섯, `parseEvent`, 이벤트 타입(REQ-013) |
| `packages/kolbi_core/lib/src/routines/next_occurrence.dart` | 새 파일 | `nextOccurrence`, `nextOccurrences`(REQ-010) |
| `packages/kolbi_core/lib/src/routines/alarm_plan.dart` | 새 파일 | `AlarmRequest`, `AlarmRepeat`, `alarmPlanFor`, `routineGroupOrder`(REQ-011, REQ-015) |
| `packages/kolbi_core/lib/src/routines/reminder_text.dart` | 새 파일 | `ReminderText`, `reminderTextFor`, 일정 글자 `scheduleLabel`(REQ-012) |
| `packages/kolbi_core/lib/src/routines/open_url.dart` | 새 파일 | `openUrlCheck`(REQ-006 앱 쪽, D7) |
| `packages/kolbi_core/lib/src/routines/reminder_intent.dart` | 새 파일 | `reminderDraftFor`(REQ-017, D10) |
| `packages/kolbi_core/lib/src/kinds/reminder_kind.dart` | 새 파일 | `ReminderTaskKind`, `kReminderKindId`(REQ-014) |
| `packages/kolbi_core/lib/kolbi_core.dart` | 수정 | 새 공개 이름(`:13-69`) |
| `packages/kolbi_core/test/routines_test.dart` | 새 파일 | D4·D5·D6·D7 표, JSON, 이벤트 해석, 옛 `CallsRepository.parseEvent`의 `null` |
| `packages/kolbi_core/test/reminder_intent_test.dart` | 새 파일 | D10 예시 표 |

`kolbi_core` 11개(새 10, 수정 1). `task_groups.dart`·`calls_repository.dart`·`task_kind.dart`는 바꾸지 않는다.

### B.3 앱

| 파일 | 변경 | 이유 |
|------|------|------|
| `app/lib/features/routines/routines_controller.dart` | 새 파일 | 목록 상태, 판 병합, 요청, `reconcile`(REQ-015, 019) |
| `app/lib/features/routines/routine_group.dart` | 새 파일 | 업무 탭 "반복" 묶음 몸통과 CMP-24 카드(REQ-015) |
| `app/lib/features/routines/routine_sheet.dart` | 새 파일 | SCR-H06·CMP-25(REQ-016) |
| `app/lib/features/routines/routine_detail_screen.dart` | 새 파일 | SCR-T07(REQ-018) |
| `app/lib/features/routines/notification_consent_sheet.dart` | 새 파일 | CMP-23 알림(REQ-020) |
| `app/lib/features/routines/alarms/notification_scheduler.dart` | 새 파일 | 예약기 포트 |
| `app/lib/features/routines/alarms/platform_notification_scheduler.dart` | 새 파일 | 로컬 알림 패키지 + `timezone`(REQ-019, 022, 023) |
| `app/lib/features/routines/alarms/url_opener.dart` | 새 파일 | 주소 열기 포트 |
| `app/lib/features/routines/alarms/platform_url_opener.dart` | 새 파일 | `url_launcher`(REQ-021, 023) |
| `app/lib/shell/routine_feed.dart` | 새 파일 | 공급자 셋, `showRoutineSheet`, 실시간 다리, 누름 처리(D8.1·D8.2·D9.5) |
| `app/lib/shell/routes.dart` | 수정 | `RouteNames.routine`(`:2-23`) |
| `app/lib/shell/app_router.dart` | 수정 | `/routines/:id`를 업무 갈래에(`:65-79`) |
| `app/lib/shell/navigation.dart` | 수정 | `openRoutine(router, id)`(`:20-27`의 `openTask`와 같은 방식) |
| `app/lib/shell/kind_registration.dart` | 수정 | `ReminderTaskKind`·`ReminderKindPresenter` 등록(`:11-18`) |
| `app/lib/features/inbox/inbox_screen.dart` | 수정 | 빈 상태 조건(`:27-37`), 반복 묶음 자리(`:120-126`) |
| `app/lib/features/assistant/assistant_screen.dart` | 수정 | `_submit` 맨 앞 분기(`:124-132`) |
| `app/lib/features/calls/application/calls_controller.dart` | 수정(더하기) | `liveMessages` 방송(`:32-35` 옆, 처리 코드 무변경) |
| `app/lib/main.dart` | 수정 | `ProviderContainer`, 시작 맞추기, 누름 처리 등록(`:10-21`) |
| `app/pubspec.yaml` | 수정 | 의존 셋(OD-1) |
| `pubspec.lock`(저장소 루트) | 갱신 | 위 의존 |
| `app/android/app/src/main/AndroidManifest.xml` | 수정 | `RECEIVE_BOOT_COMPLETED`(`:2-6` 옆), 수신기 둘(`:38` `</application>` 앞) |
| `app/android/app/build.gradle.kts` | 수정 | 디슈가링(`:12-15`, 의존 블록 추가) |
| `app/ios/Runner/AppDelegate.swift` | 수정 | 알림 센터 위임 한 줄 |
| `app/ios/Runner.xcodeproj/project.pbxproj`, 두 `Package.resolved` | 도구가 갱신(허용) | SwiftPM 통합이 고칠 수 있는 추적 파일. 손으로 고치지 않고 diff를 `progress.md`에 기록 |
| `app/test/support/fake_routines_repository.dart` | 새 파일 | 응답·오류·보류·호출 기록. 반복 시험용 `ProviderScope` 도우미도 여기나 `routines_test.dart`에 둠(`shell_support.dart`는 고치지 않음) |
| `app/test/support/fake_notification_scheduler.dart` | 새 파일 | 걸린 목록·권한·누름 |
| `app/test/support/fake_url_opener.dart` | 새 파일 | 연 주소·성공 여부 |
| `app/test/routines_test.dart` | 새 파일 | 묶음·H06·T07·비서 분기·맞추기·권한·누름·웹·접근성 |
| `app/test/architecture_test.dart` | 수정(더하기만) | 패키지 경계, 정확한 알람 권한 없음(파일 끝 `:269` 앞) |

앱 28개(새 14, 수정 13, 잠금 파일 1) + 도구가 갱신하는 iOS SwiftPM 파일 최대 3개.

합계: 서버 16 + `kolbi_core` 11 + 앱 28 = 55개 파일(+ 도구 갱신 최대 3개).

### B.4 손대지 않는 것

`server/src/store/**`, `server/src/shutdown.ts`, `server/src/services/**`, `server/src/brain/**`, `server/src/domain/**`, `server/src/providers/**`, `server/src/places/**`, `/v1/intake`·`/v1/config`·스냅숏, `packages/kolbi_core/lib/src/data/calls_repository.dart`·`tasks/task_groups.dart`·`kinds/task_kind.dart`, `packages/kolbi_ui/**`, `app/lib/features/calls/presentation/**`(오늘 화면 포함), `app/lib/features/places/**`, `app/lib/features/assistant/speech/**`, 기존 시험 파일(AC-024 표의 "더하기만" 두 파일 밖. 시험 지원 파일 `app/test/support/shell_support.dart`와 `server/src/config.test.ts`도 포함), 다른 SPEC 디렉터리, `.moai/harness/*`·`.moai/state/*`, `server/.env`(읽지도 않음).

## C. 마일스톤 (우선순위 순, 하나씩 순서대로)

### M1 — 순수 함수와 예시 표 (Priority High)

`kolbi_core` 시험 두 파일을 먼저 쓴다(RED): D4 열여섯 줄 + `nextOccurrences`, D5 규칙(60개 자르기 기준 포함), D6 아홉 줄 + 고정 입력 스무 줄, D6.1 `scheduleLabel` 아홉 줄, D7 스물아홉 줄 + 거절 목록, D10 열여섯 줄, JSON·이벤트 해석, 옛 `CallsRepository.parseEvent`의 `null`. 그다음 모델·함수·`ReminderTaskKind`. AC-010~AC-014(AC-014는 서술자까지).

### M2 — 서버 모듈과 저장 (Priority High)

`openUrl.test.ts`(D7 같은 표), `routineStore.test.ts`(같은 파일 경로 거절 포함), `routineService.test.ts`(직렬 구간·동시 만들기 포함)를 먼저 쓰고(RED) 타입·규칙·저장소·서비스를 만든다. 구조 규칙. AC-001, AC-003, AC-005~AC-008의 모듈 부분.

### M3 — 경로·이벤트·조립과 `/v1` 불변 (Priority High)

`http/routines.test.ts`를 먼저(RED): 경로 계약, 스트림의 두 이벤트, 스냅숏 키 그대로, 작업 응답 키 그대로, 로그 금지. 그다음 `schemas.ts`·`app.ts`·`eventBus.ts`·`container.ts`·`config.ts`·`index.ts`·`.env.example`. AC-002, AC-004, AC-008(로그), AC-009.

### M4 — 앱 화면과 가짜 예약기 (Priority High)

첫 작업: 반복 컨트롤러와 공급자(자동 재시도 끔)만 만들어 업무 탭에 붙인 상태에서 기존 전체 위젯 시험(`flutter --suppress-analytics test`)을 돌려, 대체 저장소 없이도 업무 탭이 지금 문장을 보이고 남은 타이머·재시도 타이머가 없는지 확인해 `progress.md`에 기록한다(R7). Riverpod 3.5의 `retry` API 모양도 이때 소스로 확인한다. 깨지면 고치기 전에 소유자 확인을 받아 AC-024 표에 더한다. 그다음 가짜 셋과 `routines_test.dart`의 묶음·H06·T07·비서 분기 블록을 먼저(RED). 그다음 컨트롤러·묶음·시트·상세·경로·다리·업무 탭·비서·등록. 이 단계는 예약기 포트까지만 쓰고 패키지를 더하지 않는다. AC-014(표시자), AC-015~AC-018.

### M5 — 맞추기·권한·누름 (Priority High)

`routines_test.dart`의 맞추기·권한·누름·웹 블록을 먼저(RED). 그다음 `reconcile`, `liveMessages` 다리, 사전 안내와 `routines.notificationAsked`, 누름 처리(2초 안에 목록을 확인하지 못하면 열지 않음), `unsupported`. AC-019~AC-022.

### M6 — 패키지와 플랫폼 (Priority Medium)

첫 작업(결과를 모두 `progress.md`에 기록): (1) OD-1 패키지의 판·라이선스·SwiftPM 매니페스트·최소 iOS·Android `compileSdk` 요구를 pub cache에서 확인 (2) 패키지를 더한 직후 AGP 9.3.1(`app/android/settings.gradle.kts:22`) 위에서 `flutter build apk --debug`가 되는지 확인. 안 되면 블로커 보고 (3) UIScene 앱(`AppDelegate.swift`의 `FlutterImplicitEngineDelegate`)에서 `onDidReceiveNotificationResponse`·`getNotificationAppLaunchDetails`가 오는지 시뮬레이터로 가능한 범위까지 확인 (4) Android에서 `cancelAll()`이 이미 떠 있는 알림까지 지우는지 소스·문서로 확인하고, 지우면 `pendingNotificationRequests()` + id별 `cancel`로 `replaceAll`을 구현(`design.md` D5) (5) 기기 시간대를 서울이 아닌 곳으로 바꾼 iOS 시뮬레이터에서 매일·매주 반복 알림(`matchDateTimeComponents`)이 서울 시각에 걸리는지 확인(`pendingNotificationRequests`의 트리거 시각 또는 실제 울림). 어긋나면 블로커 보고 (6) 알림 켜짐을 읽는 API 이름(Android `areNotificationsEnabled` 계열, iOS 권한 확인)과 알림 설정 열기 API 유무 확인. 그다음 `pubspec.yaml`, 플랫폼 예약기·주소 열기, `main.dart`, Android 선언·디슈가링, iOS 위임, 구조 시험. `flutter build apk --debug`와 iOS 시뮬레이터 빌드가 되는지 확인(가능한 범위, 실기기 확인은 소유자). AC-023.

### M7 — 접근성·회귀·범위 (Priority Medium)

지침 네 개, 큰 글자, 채운 버튼 수, 전체 회귀와 변경 범위 확인. AC-024.

## D. 위험 요소

| 위험 | 대응 |
|---|---|
| Android 부정확 알람이 정한 시각보다 늦게 옴(공식 문서상 대개 1시간 안, 절전 중 더) | OD-2로 소유자에게 먼저 알림. 정시가 필요하면 `SCHEDULE_EXACT_ALARM` + 사용자 허용 흐름을 별도 개정으로. iOS는 정시 |
| 제조사 절전(샤오미·화웨이 등)이 예약 알림을 막음 | 설명서에 있는 알려진 한계(R1.1). 앱 시작마다 다시 걸어 피해를 줄임. 안내 문구는 이번 범위 밖 |
| iOS 64개 한도 | 반복 10개 한도 + 반복당 최대 6요청 = 60(D5). 시험으로 상한 고정 |
| 29~31일 반복의 짧은 달 | 반복 일치 대신 한 번 알림 둘로 예약(D5). 앱을 두 달 넘게 안 열면 그다음 회차가 빠질 수 있음 — 잔여 위험 |
| 다른 기기에서 지운 반복이 앱이 꺼진 동안 한 번 더 울림 | 누르면 목록으로 다시 확인해 열지 않고 "지워졌어요"(D9.5). 앱을 열면 맞춤 |
| 알림 누름 뒤 열 주소가 악성 scheme | 서버·앱 두 번 검사(D7), 같은 예시 표로 두 언어 고정 |
| 잠금 화면에 사용자가 적은 번호·금액이 보임 | 제목 가리기(D6), 고정 입력 스무 줄 검사 |
| 기존 위젯 시험이 반복 목록 읽기 때문에 깨짐(남은 타이머, 화면 구성) | 시작 맞추기는 `main.dart`에만. 업무 탭은 목록을 못 받으면 지금 문장. 자동 재시도 끔. M4 첫 작업에서 전체 시험으로 확인. 그래도 깨지면 고치기 전에 소유자 확인을 받아 AC-024 표에 더함(D-2) |
| 23.x를 고르면 SDK 37 내려받기·Flutter 기준 상향 | OD-1 권장 22.3.3. 23.x로 바꾸려면 별도 결정 |
| SwiftPM + UIScene 앱에서 플러그인 등록·위임이 문서 예시와 다름 | M6 첫 작업에서 매니페스트 확인, 빌드로 확인. 안 되면 블로커 보고 |
| AGP 9.3.1 위에서 22.3.3이 빌드되지 않음(확인 안 함) | M6 첫 작업의 debug 빌드로 확인. 안 되면 블로커 보고(패키지 판 바꾸기는 소유자 결정) |
| Android `cancelAll`이 떠 있는 알림까지 지움(확인 안 함) | M6 첫 작업에서 확인, 지우면 걸린 예약 id만 `cancel`(`design.md` D5) |
| 동시 요청이 저장·한도를 어긋나게 함 | 변경 연산 전체를 직렬화하고 메모리는 저장 성공 뒤에만 바꿈(`design.md` D2), 동시 만들기 시험(AC-007) |
| `ROUTINES_FILE`을 `DATA_FILE`과 같게 설정해 작업 기록을 잃음 | 기동 거절(`design.md` D2, AC-005) |
| 여는 주소 거절 목록이 전화·문자 계열을 놓침 | 허용 목록 방식(`https://` 접두 또는 `scheme://`)과 넓힌 거절 목록, 서버·앱 공유 표(`design.md` D7) |
| Riverpod 자동 재시도가 시험에 타이머를 남기거나 옛 서버를 거듭 부름 | 반복 컨트롤러 공급자에서 재시도를 끔, M4 첫 작업에서 확인(`design.md` D8.1) |
| 웹 화면 검토에서 알림이 안 됨 | 의도된 동작(R1.1). H06·T07에 안내 한 줄 |
| 개발 서버가 실제 통화에 쓰임(D-11) | run은 그 서버를 건드리지 않음. 따로 띄우는 서버는 임시 `DATA_FILE`이라 반복 파일도 임시 폴더에 생김(D2) |
| PLACE와 업무 탭 파일 겹침(12 R-5) | PLACE는 병합 완료(`7ba82e1`). 겹침 없음 |
| 비서의 앱 규칙이 알림 부탁을 놓침 | 업무 탭 [반복 알림 만들기]가 늘 있음. 화면 검토 뒤 서버 AI 판단으로 개정 가능(OD-3) |

## E. 하네스·복잡도 지표

| 지표 | 값 |
|---|---|
| Tier | L — 서버 새 모듈·저장 파일·경로 여섯·이벤트 둘, `kolbi_core` 순수 함수 다섯, 앱 새 기능(화면 둘·시트 둘·포트 둘), 새 앱 의존 셋과 플랫폼 설정, 55개 파일(+ 도구 갱신 최대 3개), 1,000줄 이상 예상. 에픽 표의 예상(M)보다 크다(PLACE-001과 같은 이유) |
| REQ / AC | 24 / 24 (Tier L 상한 25 / 25) |
| 산출물 | spec.md, plan.md, acceptance.md, design.md, research.md, progress.md |
| 권장 하네스 | standard(외부 앱 열기·잠금 화면 개인정보 경계가 있어 thorough도 고려) |
| 방법론 | TDD(순수 함수·서버 서비스·경로·컨트롤러는 시험 먼저) |
| 모드 | serial(서버·`kolbi_core`·앱 세 영역이지만 앱이 서버 계약과 순수 함수에 기대는 순차 작업. 마일스톤 7개·파일 10개 이상이라 `manager-lead`도 고려 대상) |

## F. 자체 검증

run 완료 보고는 다음을 원문 출력과 함께 담는다: AC별 PASS/FAIL 표와 명령, `npm --prefix server test` 마지막 줄들, `npm --prefix server run typecheck`, `cd packages/kolbi_core && dart test`·`dart analyze`, `cd app && flutter --suppress-analytics test` 마지막 줄, `flutter analyze`, `git diff --stat <run_start_sha> -- server/src/store server/src/shutdown.ts server/src/services server/src/brain server/src/domain server/src/providers server/src/places packages/kolbi_ui packages/kolbi_core/lib/src/data/calls_repository.dart packages/kolbi_core/lib/src/tasks packages/kolbi_core/lib/src/kinds/task_kind.dart`(빈 출력, `acceptance.md` 공통 검증과 같은 명령), `git diff <run_start_sha> -- app/test/ server/src/**/*.test.ts`(AC-024 표의 더하기만), M4 첫 작업 기록, M6 첫 작업 기록(패키지·AGP 9 빌드·UIScene·`cancelAll`·권한 API), 권한 선언 diff, 도구가 갱신한 iOS SwiftPM 파일 diff, `grep`으로 서버 로그 호출에 `title`·`openUrl`이 없음, 서식을 적용한 파일 목록.

## G. sync-phase 문서 항목

- `.moai/project/structure.md`: 서버 `routines/` 행과 `/v1/routines` 경로 여섯, 실시간 이벤트 둘, 반복 저장 파일. 앱 `features/routines`, 경로 `/routines/:id`, `shell/routine_feed.dart`. `kolbi_core`의 반복 모델·`RoutinesRepository`·순수 함수 다섯.
- `.moai/project/tech.md`: 앱 의존 셋(판·라이선스), Android 디슈가링·재부팅 수신기, 부정확 알람(OD-2), 웹에서 알림 없음, 서버 `ROUTINES_FILE`.
- `.moai/project/codemaps/`(`modules.md`, `data-flow.md`, `entry-points.md`): 서버 모듈 그림에 `routines`, 알림 예약 흐름.
- `docs/product/11_ARCHITECTURE.md` §3.4 `kind` 행: "서버 필드는 회차 작업이 생기는 SPEC(F-ROUT-04)으로 미룸, 앱 등록부에는 `reminder` 등록됨"(OD-9). §3.5 반복 행: "`Routine` 목록, 다음 알림 시각 순, 멈춘 것 뒤". §4.4: 실제 경로 모양(`POST`로 고치기·멈추기), 저장 파일, 개수 한도, `routine.deleted`. §2(경로 표) `routine` 행 구현됨.
- `docs/product/10_PRODUCT_PLAN.md` 가정 A-4: 확인 결과(패키지·판, 부정확 알람, iOS 64개).
- `docs/planning/03_SERVICE_FEATURE_PLAN.md` F-ROUT-01 "푸시(F-NOTI-01)" 의존을 "Phase 1은 기기 로컬 알림"으로, 흐름 3의 2단계 "서버가 해석"을 "앱 규칙이 알아봄(OD-3)"으로 한 줄씩(소유자 판단).
- `docs/planning/04_DESIGN_PLAN.md` §9.1 반복 마감 행 본문을 "눌러서 바로 열고, 처리는 직접 해 주세요."로 일반화했다는 한 줄(소유자 판단).
- `.moai/specs/EPIC-KOLBI-APP/overview.md` §2 표: ROUTINE-001 상태·Tier(L)·문서 목록.
- `README.md`: 반복 알림 한 단락, 알림 권한, 웹에서는 알림이 없다는 점, `ROUTINES_FILE`.
- `server/.env.example`은 run에서 이미 바뀜(B.1).
