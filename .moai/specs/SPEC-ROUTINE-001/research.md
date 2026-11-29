# SPEC-ROUTINE-001 조사 기록 (0.1.2)

계획 단계(2026-11-29, base `7ba82e1`)에서 확인한 사실과 근거다. 외부 사실은 실제로 연 주소만 적고, 열지 못했거나 문서에 없던 것은 "확인 못 함"으로 둔다. 코드 줄 번호는 `7ba82e1` 기준이다.

## R1. 로컬 알림 패키지 후보 (가정 A-4)

### R1.1 `flutter_local_notifications`

확인한 주소:

- 패키지 정보: https://pub.dev/api/packages/flutter_local_notifications (메타데이터 JSON, `curl`로 읽음)
- 설명서: https://pub.dev/packages/flutter_local_notifications
- 변경 기록: https://pub.dev/packages/flutter_local_notifications/changelog (앞쪽 100,000자만 읽음)
- API: https://pub.dev/documentation/flutter_local_notifications/latest/flutter_local_notifications/DateTimeComponents.html, https://pub.dev/documentation/flutter_local_notifications/latest/flutter_local_notifications/AndroidScheduleMode.html
- SwiftPM 매니페스트: https://raw.githubusercontent.com/MaikuB/flutter_local_notifications/master/flutter_local_notifications/ios/flutter_local_notifications/Package.swift (`master` 가지. 22.3.3 태그의 파일과 같은지는 확인 못 함)

| 항목 | 확인한 사실 |
|---|---|
| 최신판 | 23.0.4, 2026-11-23 게시(계획일 기준 6일 전). 환경 `sdk ^3.12.0`, `flutter >=3.44.0`, 의존 `timezone`, `clock`, 플랫폼별 구현(웹 포함) |
| 23.0.0 깨지는 변경 | `compileSdk` 37, AGP 9.1.1, Flutter 3.44.0 / Dart 3.12.0 이상(변경 기록 23.0.0) |
| 22.x 마지막 | 22.3.3, 2026-10-25 게시. 환경 `sdk ^3.10.0`, `flutter >=3.38.1`, `timezone ^0.11.0`. `compileSdk` 36은 21.0.0에서 올린 값(변경 기록 21.0.0) |
| 최소 플랫폼 | iOS 13(21.0.0, SwiftPM 매니페스트 수정 22.2.0), Android 7.0 / API 24(21.0.0) |
| SwiftPM | 19.0.0에서 "Swift Package Manager support" 추가, 22.1.0에서 예제 앱을 SwiftPM으로 옮김. 매니페스트에 `.iOS("13.0")` |
| 웹 | 22.0.0에서 웹 지원 추가. 설명서: "Browsers don't support scheduled or repeating notifications." 즉시 보이기만 됨 |
| Android 권한 | 플러그인이 `POST_NOTIFICATIONS`·`VIBRATE`만 선언. Android 13 이상은 `requestNotificationsPermission()`으로 실행 중 요청 |
| 정확한 알람 | `SCHEDULE_EXACT_ALARM`(사용자가 허용, `requestExactAlarmsPermission()`) 또는 `USE_EXACT_ALARM`(묻지 않지만 "approval and auditing by the app store(s)" 대상) |
| 예약 방식 | `AndroidScheduleMode`: `alarmClock`(SCHEDULE_EXACT_ALARM 필요), `exact`, `exactAllowWhileIdle`, `inexact`, `inexactAllowWhileIdle`("roughly specified time", 절전 중에도 실행) |
| 재부팅 | `RECEIVE_BOOT_COMPLETED`와 `ScheduledNotificationReceiver`·`ScheduledNotificationBootReceiver`를 `<application>` 안에 선언(재부팅·앱 교체 뒤 다시 예약) |
| 디슈가링 | `coreLibraryDesugaringEnabled`와 `com.android.tools:desugar_jdk_libs:2.1.4`. 예약 알림을 쓰지 않아도 필요(19.1.0) |
| 반복 일치 | `zonedSchedule`의 `matchDateTimeComponents`: `time`, `dayOfWeekAndTime`, `dayOfMonthAndTime`, `dateAndTime`. 29~31일이 없는 달의 동작은 문서에 없음(확인 못 함) |
| 시간대 | `tz.initializeTimeZones()` 뒤 `tz.setLocalLocation(tz.getLocation(name))`. 기기 시간대 이름은 `timezone` 패키지로 못 얻고 `flutter_timezone`을 권함 |
| iOS 한도 | iOS 10 이상은 "the 64 notifications that were last set"만 유지 |
| iOS 앱 위임 | `didFinishLaunchingWithOptions`에서 `UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate`. UIScene 생명주기 앱(`didInitializeImplicitFlutterEngine`)은 백그라운드 동작 등록 방법이 다름 |
| 누름 처리 | `onDidReceiveNotificationResponse`(앱이 떠 있을 때, `payload` 전달. 앱을 띄운 경우에는 쓸 수 없음), `getNotificationAppLaunchDetails()`(알림으로 앱이 켜진 경우), `onDidReceiveBackgroundNotificationResponse`(별도 isolate) |
| 취소·조회 | `cancel(id:)`, `cancelAll()`, `pendingNotificationRequests()` |
| 제조사 절전 | 설명서: 일부 제조사(샤오미·화웨이 등)에서 예약 알림이 오지 않을 수 있음, 삼성은 알람 500개 한도 |

### R1.2 그 밖의 후보와 보조 패키지

| 패키지 | 확인한 사실(주소) | 판단 |
|---|---|---|
| `timezone` | 0.11.2, 2026-10-12 게시, `sdk ^3.10.0`(https://pub.dev/api/packages/timezone) | `flutter_local_notifications`가 이미 의존. `TZDateTime`을 쓰려면 앱 직접 의존으로 더함 |
| `flutter_timezone` | 5.1.1, 2026-10-03 게시(https://pub.dev/api/packages/flutter_timezone) | 기기 시간대가 필요할 때만. 아시아/서울 고정(OD-6)이면 필요 없음 |
| `url_launcher` | 6.3.3, 2026-10-02 게시, `flutter >=3.41.0`(https://pub.dev/api/packages/url_launcher, https://pub.dev/packages/url_launcher). iOS `LSApplicationQueriesSchemes`와 Android `<queries>`는 `canLaunchUrl`에 필요하다고만 적힘. `launchUrl`은 `bool`을 돌려줌. 웹은 브라우저가 사용자 동작을 요구할 수 있음. SwiftPM 언급 없음 | 알림 누름 뒤 사이트·앱을 여는 데 필요(새 직접 의존). `canLaunchUrl`을 쓰지 않으면 선언이 필요 없음(문서 기준, 실기기 확인 못 함) |
| `awesome_notifications` | 0.12.1, 2026-07-01 게시(https://pub.dev/api/packages/awesome_notifications) | 설명서를 열지 않았다. 예약·SwiftPM 지원은 확인 못 함. 대안으로만 기록 |

### R1.3 이 저장소와의 맞물림

| 확인 | 값 | 근거 |
|---|---|---|
| Flutter | 3.50.1 stable, Dart 3.14.0 | `flutter --version`(PLACE progress와 같음) |
| 앱 `compileSdk` | `flutter.compileSdkVersion` = 36, `minSdk` 24, `targetSdk` 36 | `app/android/app/build.gradle.kts:9`, Flutter SDK `packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt:23,26,34` |
| 설치된 Android SDK | `android-35`, `android-36`만 있음(37 없음) | `ls ~/Library/Android/sdk/platforms` |
| AGP | 9.3.1 | `app/android/settings.gradle.kts:22` |
| Java | 17, 디슈가링 설정 없음 | `app/android/app/build.gradle.kts:12-15` |
| iOS 배포 대상 | 15.0(패키지 최소 13 이상) | `app/ios/Runner.xcodeproj/project.pbxproj:363` |
| iOS 통합 | SwiftPM(`Podfile` 없음, `Runner.xcworkspace/xcshareddata/swiftpm/Package.resolved` 있음), UIScene 생명주기(`AppDelegate.swift`가 `FlutterImplicitEngineDelegate`, `SceneDelegate.swift` 있음) | `app/ios/` |
| 앱 의존 | `url_launcher`·`flutter_local_notifications`·`timezone` 없음. `url_launcher_linux`·`_web`·`_windows`·`_platform_interface`는 `share_plus` 경유로 이미 잠금 파일에 있음 | `app/pubspec.yaml`, `pubspec.lock:909-937` |

결론(OD-1 권장의 근거): 23.x는 `compileSdk` 37을 요구하는데 이 기기에는 SDK 37이 없고 Flutter 기본값도 36이다. 또 23.0.4는 게시 6일째다. 22.3.3의 요구 조건(`compileSdk` 36·Flutter 3.38.1 이상)은 지금 설정과 맞고 게시 한 달이 지났다. 다만 AGP 9.3.1 위에서 실제로 빌드되는지, UIScene 앱에서 누름 처리가 되는지는 빌드해 보지 않았다(R7, M6 첫 작업).

## R2. Android 알람 정책

확인한 주소: https://developer.android.com/develop/background-work/services/alarms/schedule

- 부정확 알람(`set`, `setInexactRepeating`, `setAndAllowWhileIdle`)은 정한 시각보다 먼저 울리지 않고, Android 12 이상에서는 절전 제한이 없으면 "within one hour of the supplied trigger time" 안에 울린다. 권한이 필요 없다.
- 사용자가 정한 시각의 동작은 "Use an inexact alarm. Specifically, call `setAndAllowWhileIdle()`"(절전 상태 포함).
- 정확한 알람은 Android 12 이상에서 "Alarms & reminders" 권한 선언이 필요하다. `SCHEDULE_EXACT_ALARM`은 Android 13 이상을 목표로 하는 새 설치에 미리 허용되지 않고 사용자·시스템이 거둘 수 있다. `USE_EXACT_ALARM`은 자동 허용·회수 불가이며 Google Play 정책과 "Limited use cases"(알람 시계·캘린더 앱) 대상이다.
- 기기가 꺼지면 모든 알람이 지워지며, `RECEIVE_BOOT_COMPLETED` 수신기로 다시 맞춰야 한다(앱을 한 번 이상 실행한 뒤에만 받음).

## R3. 서버 코드 사실

| 사실 | 근거 |
|---|---|
| `/v1` 경로는 `GET /v1/config`, `GET·POST /v1/tasks`, `GET /v1/tasks/:id`, `POST /v1/intake`, `POST /v1/places/search`, `POST /v1/tasks/:id/approve-plan`·`/cancel`·`/approvals/:approvalId`, `DELETE /v1/tasks/:id`, `GET /v1/stream`뿐이다. `/v1/routines`는 없다 | `server/src/http/app.ts:171-237` |
| CORS 허용 메서드는 `GET`, `POST`, `DELETE`뿐이다(웹에서 화면 검토할 때 `PATCH`·`PUT`은 막힘) | `server/src/http/app.ts:129-134`(`:132`) |
| `/v1/` 토큰 검사는 `onRequest` 훅 한 곳 | `server/src/http/app.ts:162-167` |
| 오류 처리: `ZodError` → 400 `invalid_request`(이슈 경로·메시지를 본문에), `ServiceError` → 그 상태, 그 밖 500 + `request.log.error(error)` | `server/src/http/app.ts:136-160` |
| 스트림은 연결 때 `{type: "snapshot", tasks}`를 보내고 버스 이벤트를 그대로 보낸다 | `server/src/http/app.ts:226-237`(`:230`) |
| 버스 이벤트 타입은 `task.updated`(작업 전체), `task.deleted`(`taskId`) 둘 | `server/src/events/eventBus.ts:8-10` |
| 작업 저장소는 `DATA_FILE`(기본 `data/tasks.json`)에 `CallTask[]` 배열 하나를 300ms 늦춰 원자적으로 씀. 종료 때 `finalFlush` | `server/src/config.ts:25`, `server/src/store/taskStore.ts:98-107`, `:179-194`, `server/src/index.ts:9`, `:35-42` |
| `CallTask`에 `kind` 필드가 없다 | `server/src/domain/types.ts:94-116` |
| 조립은 `createContainer(config, store, log)` 한 곳, `Container`는 `calls`, `bus`, `providerRoutes`, `realCalls`, `places` | `server/src/container.ts:16-25`, `:28-81` |
| `createContainer`를 세 인자로 직접 부르는 기존 시험이 하나 있다. 시험 파일은 타입 검사에서 빠지므로 필수 인자를 더하면 실행 중에 `undefined`가 된다(그래서 넷째 인자는 선택값) | `server/src/places/placeSearch.test.ts:194` |
| `app.ts`에는 따로 둔 404 처리기(`setNotFoundHandler`)가 없어, 등록하지 않은 경로는 Fastify 기본 404다 | `grep -n "NotFound" server/src/http/app.ts` 결과 없음 |
| `DATA_FILE` 기본값 `data/tasks.json`. 설정 시험 `config.test.ts`가 이미 있다(이 SPEC은 고치지 않음) | `server/src/config.ts:25`, `server/src/config.test.ts` |
| `buildApp`에 넘기는 값 | `server/src/index.ts:10`, `:14` |
| 구조 시험은 소스 글자 대조(131줄), 장소 묶음 `:72-131` | `server/src/architecture.test.ts` |
| `/v1/config` 응답을 `toEqual`로 고정 | `server/src/http/app.test.ts:455-490` |
| 스트림 시험은 첫 메시지 `type`과 `tasks`의 id, 메시지 종류 집합 `{snapshot, task.updated}`를 단언 | `server/src/http/app.test.ts:331-354` |
| `/v1/intake` 응답 키 고정(`placeQuery` 포함 6개) | `server/src/http/app.test.ts:691-700` |

## R4. `kolbi_core`·앱 코드 사실

| 사실 | 근거 |
|---|---|
| 실시간 이벤트 해석은 `snapshot`·`task.updated`·`task.deleted` 밖의 모든 값을 `null`로 버린다(옛 앱이 `routine.updated`를 무시하는 근거) | `packages/kolbi_core/lib/src/data/calls_repository.dart:76-85`(`:83` `_ => null`) |
| 앱 컨트롤러는 `null` 이벤트를 적용하지 않는다 | `app/lib/features/calls/application/calls_controller.dart:32-35` |
| `ApiClient`는 `get`·`post`·`delete`만 있다 | `packages/kolbi_core/lib/src/network/api_client.dart:48-54` |
| 작업 종류 서술자는 `CallTask`를 받는다. 등록부는 없는 값을 `call`, 모르는 값을 `UnknownTaskKind`로 읽는다 | `packages/kolbi_core/lib/src/kinds/task_kind.dart:6-18`, `:50-67` |
| 셸은 `call` 서술자·표시자만 등록 | `app/lib/shell/kind_registration.dart:11-18` |
| `TaskGroups.routines`는 늘 빈 `List<CallTask>` | `packages/kolbi_core/lib/src/tasks/task_groups.dart:21-22`, 시험 `packages/kolbi_core/test/task_groups_test.dart:45-49` |
| 서울 시간 오프셋 상수 `seoulOffset = Duration(hours: 9)` | `packages/kolbi_core/lib/src/follow_up.dart:8` |
| 업무 탭 "반복" 묶음은 머리글 + 고정 문장 한 줄 | `app/lib/features/inbox/inbox_screen.dart:120-126` |
| 작업이 하나도 없으면 업무 탭 전체가 빈 상태("아직 맡긴 일이 없어요")로 바뀌어 반복 묶음이 보이지 않는다 | `app/lib/features/inbox/inbox_screen.dart:27-37` |
| 비서의 보내기는 프로필 확인 → `/v1/intake` → 장소 선택 또는 계획 카드 | `app/lib/features/assistant/assistant_screen.dart:124-148`(프로필 `:127-132`) |
| 경로 이름은 `RouteNames`, 업무 갈래는 `/inbox`·`/calls/:id`, 비서 자식 경로는 `plan`·`places`·`settings`·`new` | `app/lib/shell/routes.dart:2-23`, `app/lib/shell/app_router.dart:65-79`, `:114-150` |
| 시험은 `CallMateApp`을 띄우고 `main.dart`를 거치지 않는다 | `app/test/support/shell_support.dart:185`, `app/test/assistant_test.dart:79`, `app/lib/main.dart:10-21` |
| 시험 도우미가 각자 `ProviderScope`를 만들고 `callsRepositoryProvider`만 바꾼다(`ProviderScope(`가 13줄, `accessibility_test`에 두 곳. 0.1.0의 "12곳"을 고침) | `grep -rn "ProviderScope(" app/test` |
| 기능 간 import 금지(허용 목록 빔), 기능 안 경로 글자 금지 | `app/test/architecture_test.dart:8`, `:75-101`, `:163-187` |
| `permission_handler`는 `lib/features/assistant/speech/` 안에서만 | `app/test/architecture_test.dart:190-206` |
| 앱은 이미 `SharedPreferences`를 쓴다(알림 "물었음" 값을 둘 곳) | `app/lib/core/config/app_settings.dart:6`, `app/lib/main.dart:13`, `app/pubspec.yaml`의 `shared_preferences` |
| Riverpod 3.5를 쓰며, 실패한 로드를 스스로 다시 시도한다는 전제가 업무 탭 주석에 있다 | `app/pubspec.yaml:14`(`flutter_riverpod: ^3.5.0`), `app/lib/features/inbox/inbox_screen.dart:25` |
| 시험 지원 `pumpShell`은 기존 시험 지원 파일에 있다(이 SPEC은 고치지 않음) | `app/test/support/shell_support.dart:149` |
| `/v1/config`에는 기능 목록이 없고 시험이 값 전체를 고정하므로, 앱은 `GET /v1/routines`의 404로 옛 서버를 알아본다 | R3, `server/src/http/app.test.ts:455-490` |

## R5. 기존 시험 중 이 SPEC과 닿는 곳 (grep 결과)

`grep -rn -e "반복" -e "tasks-group-routines" -e "routine" app/test packages/kolbi_core/test packages/kolbi_ui/test server/src`:

- `app/test/inbox_test.dart:69`(블록 "tasks tab groups approvals, ongoing and routines"), `:112`, `:122`, `:126`, `:135`, `:136`(`'반복할 일을 만들면 여기에 모여요'` `findsOneWidget`), `:151`
- `packages/kolbi_core/test/task_groups_test.dart:45`, `:49`(`groups.routines` 빔)
- 서버 시험에는 없음

이 시험들은 이 SPEC 뒤에도 고치지 않고 통과해야 한다(`acceptance.md` AC-024 표, 설계 `design.md` D8.3).

## R6. 기준선 (이 계획 작업에서 실행, `7ba82e1`)

- `npm --prefix server test` → `Test Files  19 passed (19)` / `Tests  449 passed (449)`
- `cd packages/kolbi_core && dart test` → `00:00 +33: All tests passed!`
- `cd app && flutter --suppress-analytics test` → `00:14 +165: All tests passed!`

## R7. 확인하지 못한 것 (run 첫 작업이나 실기기에서 확인)

- `flutter_local_notifications` 22.3.3 태그의 SwiftPM 매니페스트와, 이 앱(UIScene·SwiftPM)에서 빌드·권한 요청·예약이 되는지. 특히 UIScene 앱에서 `onDidReceiveNotificationResponse`·`getNotificationAppLaunchDetails`가 오는지(M6 첫 작업).
- AGP 9.3.1(`app/android/settings.gradle.kts:22`) 위에서 22.3.3이 빌드되는지(M6 첫 작업의 `flutter build apk --debug`).
- Android에서 `cancelAll()`이 예약만 지우는지, 이미 알림 창에 떠 있는 알림까지 지우는지(M6 첫 작업, 지우면 id별 `cancel`, `design.md` D5).
- Android 알림 API가 "아직 안 물음"과 "거부"를 구별해 주는지(구별하지 못한다고 보고 앱 값으로 설계함, `design.md` D9.3). 22.3.3의 켜짐 확인 API 이름(M6 첫 작업).
- 29~31일에 `dayOfMonthAndTime`이 짧은 달에 어떻게 도는지(설계는 이 경우 반복 일치를 쓰지 않아 영향이 없게 함, `design.md` D5).
- 22.3.3에서 Android 알림 설정 화면을 여는 API가 있는지. 없으면 안내 문장만 둔다(`design.md` D9).
- `launchUrl`이 설치되지 않은 앱 주소(사용자 정의 scheme)에 `false`를 주는지 예외를 내는지, iOS에서 `LSApplicationQueriesSchemes` 없이 열리는지(실기기).
- iOS에서 `telprompt:` 등이 실제로 전화 확인 창을 띄우는지(실기기 확인 못 함. 설계는 확인과 무관하게 막음, `design.md` D7).
- 위젯 시험 환경(`flutter_test`의 HTTP 400 대역)에서 반복 목록 읽기가 실패로 끝나고 남은 타이머가 없는지, Riverpod 3.5의 `retry` API 모양(`design.md` D8.1·D8.3, run M4 첫 작업).
- 부정확 알람이 실제로 몇 분 늦는지(제조사·절전에 따라 다름).
- 기기 시간대가 서울이 아닐 때 iOS 반복 알림(`zonedSchedule` + `matchDateTimeComponents`, `UNCalendarNotificationTrigger`의 날짜 성분)이 서울 시각에 울리는지(M6 첫 작업, 시뮬레이터 시간대 변경).
- iOS `facetime-prompt`·`facetime-audio-prompt`가 통화 확인 창을 띄우는지(실기기 확인 못 함. 설계는 확인과 무관하게 막음).
