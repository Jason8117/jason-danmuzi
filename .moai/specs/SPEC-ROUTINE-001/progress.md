# SPEC-ROUTINE-001 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

- plan_status: audit-ready
- plan_complete_at: 2026-11-29
- spec_version: 0.1.2 (draft)
- base_sha: 7ba82e1 (SPEC-PLACE-001 병합 직후 `main`. 계획 문서는 아직 커밋 전. run_start_sha는 run에서 기록)
- tier: L (서버 새 모듈·저장 파일·경로 여섯·이벤트 둘 + `kolbi_core` 순수 함수 다섯 + 앱 새 기능·새 의존 셋·플랫폼 설정, 55개 파일(+ 도구가 갱신하는 iOS SwiftPM 산출 파일 최대 3개), 1,000줄 이상 예상. 에픽 개요 §2 표의 예상 M보다 큼 — 에픽 표는 sync에서 갱신하는 관례라 계획 단계에서는 고치지 않음), harness: standard (권장, 외부 앱 열기·잠금 화면 개인정보 경계로 thorough도 고려), methodology: tdd, mode: serial (마일스톤 7개·파일 10개 이상이라 `manager-lead` 진입 조건도 충족 — 오케스트레이터 판단)
- artifacts: spec.md, plan.md, acceptance.md, design.md, research.md, progress.md
- counts: 24 REQ / 24 AC (Tier L 상한 25 / 25, 0.1.1·0.1.2에서 바뀌지 않음). 고정 예시 표: D4 16줄, D6 9줄 + 고정 입력 20줄, D6.1 9줄, D7 29줄, D10 16줄
- depends_on: SPEC-SHELL-001 (`.moai/specs/SPEC-SHELL-001/spec.md` frontmatter `status: completed`. 에픽 개요 §2 표는 아직 `implemented`로 적혀 있음 — 표가 늦게 갱신된 것). 실행 순서는 SPEC-PLACE-001(`completed` 0.2.1) 다음(에픽 §2, 12 R-5)
- open_decisions: OD-1~OD-12 모두 **결정(2026-11-29 소유자, 권장값 그대로)** — `spec.md` §5. 0.1.1에서 OD-5 거절 목록을 소유자 의도 안에서 넓힘(`design.md` D7)
- intended test changes: `acceptance.md` AC-024 표(두 구조 시험 파일에 더하기만). 그 밖의 기존 시험은 고치지 않음(특히 `app/test/inbox_test.dart`, `packages/kolbi_core/test/task_groups_test.dart`, `server/src/http/app.test.ts`)
- external facts verified at plan time (2026-11-29, `research.md` R1·R2):
  - `flutter_local_notifications` 최신 23.0.4(2026-11-23, `compileSdk` 37·AGP 9.1.1·Flutter 3.44), 22.x 마지막 22.3.3(2026-10-25, `flutter >=3.38.1`, `compileSdk` 36), iOS 13+, Android API 24+, SwiftPM 지원(19.0.0~), 웹은 예약·반복 불가, `AndroidScheduleMode` 다섯 값, 재부팅 수신기 둘, 디슈가링 2.1.4, iOS 64개 한도, `DateTimeComponents` 넷 — https://pub.dev/api/packages/flutter_local_notifications, https://pub.dev/packages/flutter_local_notifications, https://pub.dev/packages/flutter_local_notifications/changelog, https://pub.dev/documentation/flutter_local_notifications/latest/flutter_local_notifications/DateTimeComponents.html, https://pub.dev/documentation/flutter_local_notifications/latest/flutter_local_notifications/AndroidScheduleMode.html
  - SwiftPM 매니페스트 `.iOS("13.0")`(`master` 가지) — https://raw.githubusercontent.com/MaikuB/flutter_local_notifications/master/flutter_local_notifications/ios/flutter_local_notifications/Package.swift
  - `timezone` 0.11.2, `flutter_timezone` 5.1.1, `url_launcher` 6.3.3(`canLaunchUrl`에만 `LSApplicationQueriesSchemes`·`<queries>` 필요), `awesome_notifications` 0.12.1(메타데이터만) — https://pub.dev/api/packages/timezone, https://pub.dev/api/packages/flutter_timezone, https://pub.dev/api/packages/url_launcher, https://pub.dev/packages/url_launcher, https://pub.dev/api/packages/awesome_notifications
  - Android 부정확 알람은 Android 12+에서 대개 1시간 안, `SCHEDULE_EXACT_ALARM`은 13+ 새 설치에 미리 허용 안 됨, `USE_EXACT_ALARM`은 알람·캘린더 앱 한정 정책, 재부팅 때 알람 지워짐 — https://developer.android.com/develop/background-work/services/alarms/schedule
- not verified (R7): 22.3.3 태그의 SwiftPM 매니페스트, 이 앱(AGP 9.3.1·UIScene·SwiftPM)에서의 빌드·예약·누름 동작, Android `cancelAll`이 떠 있는 알림을 지우는지, 알림 켜짐 확인 API 이름, Riverpod 3.5 `retry` API 모양, 29~31일 `dayOfMonthAndTime`의 짧은 달 동작(설계로 피함), 22.3.3의 알림 설정 열기 API, `launchUrl`의 미설치 앱 주소 동작, 위젯 시험의 HTTP 대역에서 반복 목록 읽기가 남은 타이머 없이 끝나는지, 부정확 알람의 실제 지연, `awesome_notifications` 설명서
- plan-audit: review-1(`.moai/reports/plan-audit/SPEC-ROUTINE-001-review-1.md`) FAIL 0.84(Tier L 기준 0.85 미달). 0.1.1에서 must-fix D1~D4와 should-fix D5~D16·S7을 모두 반영함: D1 OD 상태 문장·HISTORY 0.1.1·이 기록, D2 여는 주소 허용 목록 방식·거절 목록 확대·해석 예외 거절·공유 표 스물여덟 줄(`design.md` D7), D3 "물었음"은 `SharedPreferences` 값·OS는 켜짐 여부만·`permission_handler` 안 씀(D9.3, REQ-020, AC-020), D4 일정 글자 통일과 `scheduleLabel` 표(D6.1, AC-015), D5 변경 연산 직렬화·동시 만들기 시험(D2, AC-005·AC-007), D6 Riverpod 재시도 끔(D8.1), D7 위젯 시험 확인을 M4 첫 작업으로, D8 매주 여덟 날 창·60개 자르기 기준(D4·D5), D9 요일 묶음·조사·12시 규칙과 예시 열네 줄(D10), D10 목록 확인 실패 때 열지 않음(REQ-021, D9.5, AC-021), D11 `routines` 없으면 경로 미등록·`createContainer` 넷째 인자 선택값(D1, AC-009), D12 같은 파일 경로 기동 거절(D2, AC-005), D13 빈 `openUrl`은 `null`(D1.1, AC-002·AC-016), D14 `cancelAll` 확인과 대안(D5, M6), D15 OD-1 빌드 주장 정정(spec §4·§5, M6), D16 가리기 정규식 수정과 예시 두 줄(D6, AC-012), S7 새 시험은 자기 도우미·`shell_support.dart` 무변경. review-2(`.moai/reports/plan-audit/SPEC-ROUTINE-001-review-2.md`) PASS-with-debt 0.91. 0.1.2에서 N1~N10을 모두 반영함: N1 D7 거절 목록에서 `https` 뺌, N2 REQ-017 예시 줄 수, N3 `loadConfig`가 실제 반복 경로를 계산해 기본 경로 충돌도 거절(AC-005 (6)), N4 `facetime-prompt`·`facetime-audio-prompt` 거절과 브라우저 앱 주소 잔여 위험, N5 iOS 반복의 기기 시간대 확인(R7, M6 (5)), N6 날 말(`N일`)을 제목에서 지움, N7 독립 낱말 `반`과 예시 두 줄(D10 16줄), N8 알림으로 켜진 정상 경로(AC-021 (9)), N9 "되돌리기" 낱말과 시험 이름 정리, N10 plan §F 명령에 `task_kind.dart`, D9.2 빈 시트 기본 09:00
- verified at plan time (코드, `7ba82e1`): 서버에 `/v1/routines` 없음(`server/src/http/app.ts:171-237`), CORS 메서드 `GET`·`POST`·`DELETE`(`app.ts:132`), 스냅숏 `{type, tasks}`(`app.ts:230`), 이벤트 둘(`events/eventBus.ts:8-10`), `CallTask`에 `kind` 없음(`domain/types.ts:94-116`), 작업 저장소 `CallTask[]` 배열·종료 때 `finalFlush`(`store/taskStore.ts:98-107`, `index.ts:35-42`), `/v1/config` `toEqual` 고정(`http/app.test.ts:455-490`), 접수 키 고정(`:691-700`), 스트림 시험(`:331-354`), 앱 `ApiClient`는 `get`·`post`·`delete`만(`kolbi_core/lib/src/network/api_client.dart:48-54`), `CallsRepository.parseEvent`의 `_ => null`(`calls_repository.dart:83`), `TaskGroups.routines` 늘 빔(`task_groups.dart:21-22`, 시험 `task_groups_test.dart:45-49`), 등록부 `call`만(`app/lib/shell/kind_registration.dart:11-18`), 업무 탭 반복 묶음 고정 문장(`inbox_screen.dart:120-126`, 시험 `inbox_test.dart:136`), 작업 없음이면 반복 묶음 안 보임(`inbox_screen.dart:27-37`), 비서 보내기는 프로필 확인 → 접수(`assistant_screen.dart:124-148`), 시험은 `CallMateApp`만 띄움(`shell_support.dart:185`, `assistant_test.dart:79`), `ProviderScope(` 13줄(`grep -rn "ProviderScope(" app/test`), 기능 간 import 허용 목록 빔(`architecture_test.dart:8`), 앱에 로컬 알림·`timezone`·`url_launcher` 의존 없음(`app/pubspec.yaml`), 앱 `compileSdk` = Flutter 기본 36(`build.gradle.kts:9`, Flutter SDK `FlutterExtension.kt:23`), 설치된 Android SDK 35·36, AGP 9.3.1(`settings.gradle.kts:22`), 디슈가링 없음, iOS 배포 대상 15.0, UIScene(`AppDelegate.swift`의 `FlutterImplicitEngineDelegate`), 기존 시험의 "알려·알림" 문장은 비서 분기를 타지 않음(`grep -rn "알려\|알림" app/test/*.dart`, acceptance AC-024)
- baseline (이 계획 작업에서 실행, `7ba82e1`): `npm --prefix server test` → `Test Files  19 passed (19)` / `Tests  449 passed (449)`; `cd packages/kolbi_core && dart test` → `00:00 +33: All tests passed!`; `cd app && flutter --suppress-analytics test` → `00:14 +165: All tests passed!`; `flutter --version` → `Flutter 3.50.1 • channel stable`
- run preconditions: SPEC-SHELL-001 `completed`(충족, frontmatter 기준), 소유자 OD 결정(충족, 2026-11-29 권장값 그대로), plan-audit PASS(대기, Tier L 기준 0.85), Implementation Kickoff Approval(대기), D-11 확인(대기)
- D-11 (에픽 공통 결정, PLACE-001 소유자 답변 2026-11-28과 같은 규칙): run 단계는 실제 통화에 쓰이는 개발 서버를 멈추거나 다시 시작하거나 그 데이터 파일·설정을 건드리지 않는다. 로컬 확인은 `CALL_PROVIDER=simulated`, 임시 `DATA_FILE`, 다른 포트를 명령에 직접 준 서버로만 하며 `server/.env`는 읽거나 불러오지 않는다. 반복 파일은 `DATA_FILE` 옆에 생기므로 임시 `DATA_FILE`이면 개발 서버 `data/`에 쓰이지 않는다. `npm --prefix server test`는 서버를 띄우지 않으므로 그대로 쓴다
- note: 서버·`kolbi_core`·앱이 바뀜. `kolbi_ui`, 서버 `store`·`services`·`brain`·`domain`·`providers`·`places`·`shutdown.ts`는 바뀌지 않음
- note (계획 작업 범위): 이 작업은 `.moai/specs/SPEC-ROUTINE-001/` 아래 여섯 파일만 만들었고 커밋하지 않았다. 패키지를 내려받거나 `pub get`·`npm install`을 실행하지 않았다(pub.dev는 메타데이터 API와 설명서만 읽음)

## §E.2 Run-phase Evidence

증거 파일(gitignore, 감사용으로 보관): `.moai/state/verify/SPEC-ROUTINE-001/{pre,red,final}/`.

### 사전 점검 (run 시작 시점, 어떤 변경보다 먼저 기록, 2026-11-29)

- `git -C <wt> rev-parse HEAD` → `bb081a876e38f4e4e3497e45c888b3a0e0e3a163` (run_start_sha, 계획 커밋. 코드 기준선은 그 부모 `7ba82e1`이며 `bb081a8`은 `.moai/specs/SPEC-ROUTINE-001/`만 더함)
- `git -C <wt> status --short` → (빈 출력)
- 서버 `npm --prefix server test` → `Test Files  19 passed (19)` / `Tests  449 passed (449)`, `npm --prefix server run typecheck` → exit 0
- 앱 `flutter --suppress-analytics test` → `00:14 +165: All tests passed!`, `flutter analyze` → `1 issue found.` (기존 info `test/support/fakes.dart:54:5 • use_null_aware_elements`)
- kolbi_core `dart test` → `00:00 +33: All tests passed!`, `dart analyze` → `No issues found!`
- kolbi_ui `flutter test` → `00:01 +72: All tests passed!`
- 루트 `dart test` → `00:00 +2: All tests passed!`
- `flutter --version` → `Flutter 3.50.1 • channel stable` / `Tools • Dart 3.14.0`
- D-11: 이 run은 `server/.env`를 읽지 않고 `npm run dev`·`npm start`를 쓰지 않는다. 서버 확인은 `app.inject` 시험으로 한다. 직접 띄우는 확인이 필요하면 명령에 `CALL_PROVIDER=simulated`·임시 `DATA_FILE`·8787이 아닌 포트를 직접 주고 끝나면 멈춘다.
- 원문: `.moai/state/verify/SPEC-ROUTINE-001/pre/{server_test,tc,app_test,app_an,core_test,core_an,ui_test,root_test}.txt`

### M1 — 순수 함수와 예시 표 (`kolbi_core`)

- RED(시험 먼저): `packages/kolbi_core/test/routines_test.dart`(D4 열여섯 줄 + `nextOccurrences`, D5 규칙 (a)~(e), D6 아홉 줄 + 고정 입력 스무 줄, D6.1 아홉 줄, `routineGroupOrder`, D7 스물아홉 줄(마지막 줄은 입력 둘이라 30개) + 거절 목록 전체 + 예외 없음, JSON·이벤트 해석, 옛 `CallsRepository.parseEvent`의 `null`, 저장소 요청 모양, `ReminderTaskKind`)와 `reminder_intent_test.dart`(D10 열여섯 줄 + 40자·빈 제목)를 먼저 쓰고 실행 → 컴파일 실패 `Error: Type 'RoutineSchedule' not found.`, `'OpenUrlVerdict' isn't a type.` 등. 원문 `red/m1_core_red.txt`. 새 모듈이라 RED는 단언 실패가 아니라 이름 없음으로 나타났다.
- GREEN: `models/routine_models.dart`(`RoutineFreq`, `RoutineSchedule`(요일 정렬·중복 제거, `tryFromJson`은 예외 없음), `Routine.tryFromJson`/`listFromJson`, `RoutineDraft`, `RoutinePatch`(`clearOpenUrl`이면 `openUrl: null`)), `data/routines_repository.dart`(경로 여섯, `parseEvent`는 반복 이벤트 둘만), `routines/next_occurrence.dart`(서울 +09:00 벽시계 계산, `timezone` 없음), `routines/alarm_plan.dart`(`AlarmRepeat`·`AlarmRequest`·`alarmPlanFor`·`routineGroupOrder`, 60개 자르기 기준 D5 ③), `routines/reminder_text.dart`(가리기는 안정될 때까지 되풀이, `scheduleLabel`, `clockLabel`), `routines/open_url.dart`(글자 검사 먼저, 해석은 `Uri.tryParse`), `routines/reminder_intent.dart`(D10), `kinds/reminder_kind.dart`. `kolbi_core.dart`에 공개 이름만 더함.
- 첫 GREEN 실행에서 저장소 요청 시험 하나가 시험 쪽 문제(`http.Response`가 한글 본문을 Latin-1로 인코딩하려다 실패)로 실패해 `http.Response.bytes(utf8.encode(...))`로 고쳤다. 구현 코드 문제가 아니었다.
- 결과: `dart test` → `00:00 +45: All tests passed!`(기준 +33 + 새 12), `dart analyze` → `No issues found!`. 앱 `flutter analyze`는 기준과 같은 info 1건.
- 서식: 새 파일과 `kolbi_core.dart`에만 `dart format` 적용.

### M2 — 서버 모듈과 저장

- RED(시험 먼저): `server/src/routines/{openUrl,routineStore,routineService}.test.ts`와 `architecture.test.ts` 끝의 규칙 셋을 먼저 쓰고 `npx vitest run src/routines src/architecture.test.ts` → 새 파일 셋은 `Cannot find module './openUrl.js'`·`'./routineStore.js'`, 구조 규칙 둘은 `AssertionError: expected [] to include 'routines/routineService.ts'`·`expected 0 to be greater than 0`. 원문 `red/m2_server_red.txt`. "http layer does not know the concrete routine store"는 `app.ts`가 아직 반복을 모르므로 RED에서도 통과했다(빈 집합 위의 규칙, 정직하게 밝힘).
- GREEN: `routines/types.ts`(`Routine`·`RoutineError`·`MAX_ROUTINES`), `routines/openUrl.ts`(`checkOpenUrl`: 글자 검사 → `new URL`은 `try` 안, 예외 객체를 밖으로 내지 않음), `routines/routineStore.ts`(`InMemoryRoutineStore`, `JsonFileRoutineStore.open/save`: 임시 파일 + `rename`, 깨진 JSON은 기동 실패, 모양 틀린 항목은 `{skipped}`만 경고, 쓰기 실패는 `{path, code}`만 로그), `routines/routineService.ts`(Promise 사슬 하나로 변경 연산 직렬화, 한도 검사도 사슬 안, 저장 성공 뒤에만 메모리 교체·발행, 멈춤·다시 켜기는 바뀐 것이 없으면 판·이벤트 없음). `events/eventBus.ts`에 유니온 둘, `http/schemas.ts`에 `RoutineInputBody`·`RoutinePatchBody`·`RoutineParams`(고정 문구만, 거절 주소는 "openUrl is not allowed"), `config.ts`에 `ROUTINES_FILE`과 `routinesFile` 계산·같은 경로 거절(메시지에 경로 없음).
- 계획과 다른 점: `schemas.ts`의 반복 스키마와 `config.ts` 변경을 M3가 아니라 M2에서 했다. AC-001 시험("routine input is validated and normalized")이 `RoutineInputBody`를, AC-005 (6) 시험이 `loadConfig`를 부르기 때문이다. 파일 목록은 plan §B 그대로다.
- 결과: `npm --prefix server test` → `Test Files  22 passed (22)` / `Tests  462 passed (462)`(기준 449 + 새 13), `npm --prefix server run typecheck` → exit 0. 서버에는 서식 도구 설정이 없어 기존 파일 모양에 맞춰 손으로 썼다.

### M3 — 경로·이벤트·조립과 `/v1` 불변

- RED(시험 먼저): `server/src/http/routines.test.ts` 일곱 시험을 먼저 쓰고 실행 → `Tests  6 failed | 1 passed (7)`, 실패 원인은 모두 경로 미등록 `AssertionError: expected 404 to be 201`(또는 500·400). 통과한 하나는 "existing /v1 answers are unchanged by routines"로, 반복 기능이 없는 지금도 `/v1` 응답이 같고 반복 경로가 404라는 성질이라 RED 단계에서도 참이다(정직하게 밝힘). 원문 `red/m3_server_red.txt`.
- GREEN: `http/app.ts`(`AppDeps.routines` 선택값, 있을 때만 경로 여섯 등록, 오류 처리기에서 `RoutineError`를 `request.log.error`보다 먼저 상태로 바꿈), `container.ts`(넷째 선택 인자 `routineStore` 기본 `InMemoryRoutineStore`, `Container.routines`), `index.ts`(`config.routinesFile`만 써서 `JsonFileRoutineStore.open`, 기동 로그에 `routines: <개수>`), `.env.example`에 `# ROUTINES_FILE=` 주석과 기본값·거절 설명. 스트림 경로는 바꾸지 않았다(버스 이벤트를 그대로 보냄).
- D-11 지킨 로컬 확인 1회: `env -i PATH="$PATH" HOME="$HOME" CALL_PROVIDER=simulated PORT=18791 HOST=127.0.0.1 DATA_FILE=<scratchpad>/srv.zlk2/data.json API_TOKEN=t npx tsx src/index.ts` → `POST /v1/routines` 201, `GET` 목록 1개, 반복 파일은 `<scratchpad>/srv.zlk2/routines.json`에 생김(개발 서버 `data/` 아님), 기동 로그 `"routines":0`, 로그에 제목 `테스트` 0회. 확인 뒤 프로세스를 멈추고 `lsof -ti tcp:18791` 빈 출력으로 확인. `server/.env`는 읽지 않았다.
- 결과: `npm --prefix server test` → `Tests  469 passed (469)`(기준 449 + 새 20), typecheck exit 0. 기존 `app.test.ts`·`places/placeSearch.test.ts:194`(세 인자 `createContainer`)·`config.test.ts`는 고치지 않고 통과.

### M4 — 앱 화면과 가짜 예약기

#### M4 첫 작업 기록 (R7, design.md D8.1·D8.3)

- Riverpod 3.5 `retry` API 모양(소스 확인): `~/.pub-cache/hosted/pub.dev/riverpod-3.5.0/lib/src/core/provider_container.dart:325` `typedef Retry = Duration? Function(int retryCount, Object error);`, `lib/src/providers/async_notifier/orphan.dart:59-65` `AsyncNotifierProvider(this._createNotifier, {super.name, super.dependencies, super.isAutoDispose = false, super.retry})`. 그래서 반복 공급자 둘은 `AsyncNotifierProvider(..., retry: _noRetry)`(늘 `null`)로 재시도를 끈다. 기존 `pumpShell`도 `ProviderScope(retry: (retryCount, error) => null)`을 쓴다(`app/test/support/shell_support.dart:179`).
- 반복 컨트롤러·공급자만 만들고 업무 탭 반복 자리에 지금 문장만 그리는 `RoutineGroup`을 붙인 상태에서 `flutter --suppress-analytics test` → `00:14 +165: All tests passed!`(원문 `pre/m4_first_task_app_test.txt`). "Timer is still pending" 류 출력 0건(`grep -c` 0).
- 같은 상태에서 버려지는 탐색 시험 하나(`pumpShell` + 업무 탭 열기 + 컨트롤러 상태 출력, 실행 뒤 삭제)로 대체 저장소 없이 반복 목록 읽기가 어떻게 끝나는지 확인 → `STATE AsyncError<Map<String, Routine>?> ApiException(http_400, 400): 요청을 처리하지 못했어요. retrying=false`. 즉 `flutter_test`의 HTTP 대역이 400을 주고, 오류 상태로 끝나며, 재시도하지 않는다. 업무 탭은 지금 문장을 그대로 보인다. AC-024 표에 더할 기존 시험 변경은 없었다.

#### M4 본 작업

- RED(시험 먼저): `app/test/support/{fake_routines_repository,fake_notification_scheduler,fake_url_opener}.dart`와 `app/test/routines_test.dart`의 다섯 블록("the tasks tab lists routines", "routine sheet saves a reminder", "the assistant opens the routine sheet for reminder requests", "routine detail pauses, edits and deletes", "reminder tasks get their own row") → 컴파일 실패 `Error when reading 'lib/features/routines/routine_sheet.dart': No such file or directory`, `Undefined name 'routineTimePickerProvider'`. 원문 `red/m4_app_red.txt`.
- GREEN: `features/routines/{routines_controller,routine_group,routine_sheet,routine_detail_screen}.dart`, `alarms/{notification_scheduler,url_opener}.dart`(포트와 아무것도 하지 않는 기본 구현), `shell/routine_feed.dart`(공급자 셋, `RoutineGroup`·`showRoutineSheet` 다시 내보내기, `hasRoutinesProvider`), `routes.dart`(`RouteNames.routine`), `app_router.dart`(업무 갈래 `/routines/:id`), `navigation.dart`(`openRoutine`), `kind_registration.dart`(`ReminderTaskKind`·`ReminderKindPresenter`), `inbox_screen.dart`(빈 상태는 작업도 반복도 없을 때만, 반복 자리는 `RoutineGroup`), `assistant_screen.dart`(`_submit` 맨 앞 `reminderDraftFor` 분기, 프로필 확인·접수 호출보다 먼저).
- 설계 판단: (1) 시각 선택은 `routineTimePickerProvider`(기본 OS `showTimePicker`) 뒤에 두어 시험이 대역으로 시각을 준다. OS 시계판은 위젯 시험에서 안정적으로 다루기 어렵기 때문이다. (2) T07의 [시각 바꾸기]는 시각 선택기를 바로 열고 고른 시각으로 `POST /v1/routines/:id`를 보낸다. [반복 바꾸기]·[여는 곳 바꾸기]는 그 반복 값으로 채운 H06을 연다. (3) 새 반복 저장 뒤의 맞추기는 컨트롤러가 아니라 저장 뒤 권한 흐름(M5)이 맡는다. AC-020 (1)·(4)의 `replaceAllCalls` 수가 그렇게 정해져 있다. (4) T07을 열면 목록을 다시 읽고 맞춘다(D8.1).
- 시험 쪽 발견: "섞음" 작업 a의 통화 중 승인 스낵바가 먼저 떠 있으면 저장 토스트가 줄을 서서 보이지 않는다. 그래서 시트·상세 시험은 a를 뺀 작업(`quietTasks`)을 쓴다. 앱 동작 문제가 아니다.
- 결과: `flutter --suppress-analytics test` → `00:15 +170: All tests passed!`(기준 +165 + 새 5), `flutter analyze` → 기존 info 1건만. 서식: 새 파일, `shell/` 수정 파일, `inbox_screen.dart`(기준에서 서식이 맞던 파일)에 `dart format`. `assistant_screen.dart`는 바꾼 뒤에도 서식이 맞다.
