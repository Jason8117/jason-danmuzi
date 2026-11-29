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

### M5 — 맞추기·권한·누름

- RED(시험 먼저): `routines_test.dart`에 "notifications follow the server list", "notification permission is asked with a purpose first", "tapping a reminder opens its target", "devices without local notifications still manage routines"를 더하고 실행 → 컴파일 실패 `Method not found: 'startReminderTaps'`(원문 `red/m5_app_red.txt`). 이어서 빈 `startReminderTaps`만 두고 다시 실행 → `+5 -4`, 넷 모두 단언 실패(`Expected: an object with length of <4>`(실시간 이벤트 뒤 맞추기 없음), `Found 0 widgets with key [<'notification-consent'>]`, `Actual: []`(열린 주소 없음), 웹 안내 줄 없음). 원문 `red/m5_app_red2.txt`.
- 정직하게 밝힘: AC-019의 (1) 첫 목록·(2) 멈춤·(3) 지우기 뒤 맞추기는 M4의 컨트롤러에 이미 있었다(M4 설계 판단 (3)·(4)). 그래서 M5 RED에서 이 세 단계는 통과했고 (4) 실시간 이벤트에서 처음 실패했다. 이 세 단계는 시험이 구현보다 늦은 test-after다.
- GREEN: `calls_controller.dart`에 원문 메시지 방송 `liveMessagesProvider`와 그것을 채우는 구독 하나만 더함(작업 이벤트 처리 코드 무변경). `shell/routine_feed.dart`에 `routineLiveEventsProvider`·`routineLiveStatusProvider`, `handleReminderTap`(목록이 없으면 `routinesControllerProvider.future`를 `reminderListWait` 2초까지 기다림, 실패·시간 초과·404면 주소를 열지 않고 T07, 주소는 늘 목록의 값을 `openUrlCheck`로 다시 봄, 열기 실패면 T07 + "정한 곳을 열지 못했어요"), `startReminderTaps`, `startRoutines`. 컨트롤러는 실시간 반복 이벤트를 받아 판 병합 뒤 맞추고, `disconnected` 뒤 `connected`면 목록을 다시 읽는다. `notification_consent_sheet.dart`(CMP-23, `afterRoutineCreated`, `NotificationStateLine`), "물었음"은 `notificationAskedProvider`(`SharedPreferences` 키 `routines.notificationAsked`). T07은 열릴 때 OS 상태와 목록을 다시 읽고 맞춘다. `main.dart`는 `ProviderContainer` + `UncontrolledProviderScope`로 바꾸고 첫 프레임 뒤 `startRoutines`(시작 맞추기·누름 등록)를 부른다.
- 시험 쪽 수정: AC-020 (4)는 업무 탭을 열 때 빈 목록의 첫 맞추기가 이미 한 번 일어나므로 "저장 뒤 하나 늘어남"으로 셌다(설계와 같은 뜻). 실시간 재연결은 고칠 수 없는 `FakeLiveConnection` 대신 `liveStatusProvider`를 `disconnected` → `connected`로 바꿔 흉내 냈다.
- 결과: `flutter --suppress-analytics test` → `+174: All tests passed!`, `flutter analyze` → 기존 info 1건만. `main.dart`는 기준에서 서식이 맞지 않던 파일이라 `dart format`을 돌리지 않았다.

### M6 — 패키지와 플랫폼

#### M6 첫 작업 기록

- (1) 패키지(`flutter pub add flutter_local_notifications:22.3.3 timezone:0.11.2 url_launcher:6.3.3`, 판은 정확히 고정): 새로 들어온 것 `flutter_local_notifications 22.3.3`, `_linux 8.0.2`, `_platform_interface 12.2.0`, `_web 1.0.0`, `_windows 3.1.1`, `timezone 0.11.2`, `url_launcher 6.3.3`, `url_launcher_android 6.3.35`, `url_launcher_ios 6.4.2`, `url_launcher_macos 3.2.6`("Changed 10 dependencies"). `pubspec.lock` diff는 80줄 더하기·0줄 빼기로 기존 의존의 판은 바뀌지 않았다. 라이선스(pub cache `LICENSE` 첫 줄): `flutter_local_notifications` BSD 계열("Copyright 2018 Michael Bui. All rights reserved. Redistribution and use…"), `timezone` BSD 계열("Copyright (c) 2014, timezone project authors."), `url_launcher` BSD 계열("Copyright 2013 The Flutter Authors"). 22.3.3 `pubspec.yaml` 환경 `sdk: ^3.10.0`, `flutter: ">=3.38.1"`. SwiftPM 매니페스트 `ios/flutter_local_notifications/Package.swift`: `swift-tools-version: 5.9`, `.iOS("13.0")`, 의존은 `FlutterFramework`뿐(앱 배포 대상 15.0과 맞음). Android `android/build.gradle`: `compileSdk 36`, `minSdkVersion 24`, `coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'`.
- (2) `flutter build apk --debug`(한 번, AGP 9.3.1) → **실패**(원문 `final/android_build.txt`): `Execution failed for task ':app:checkDebugAarMetadata'` / `Dependency ':permission_handler_android' requires libraries and applications that depend on it to compile against version 37 or later of the Android APIs. :app is currently compiled against android-36.` 실패를 낸 것은 이 SPEC 전부터 있던 `permission_handler_android`이고, 새 패키지 셋은 AAR 메타데이터 검사에 걸리지 않았다. 설치된 SDK는 `android-35`, `android-36`뿐이고 지시대로 SDK 37을 내려받지 않았다. 그래서 Android 빌드 성공은 확인하지 못했다(빈칸으로 기록, 소유자 결정 사항: SDK 37 설치 또는 `permission_handler` 판 조정 — 둘 다 이 SPEC 범위 밖). 이 빌드는 추적 파일을 바꾸지 않았다(`git status` 확인).
- (3) UIScene 앱에서의 누름(`onDidReceiveNotificationResponse`)과 시작 누름(`getNotificationAppLaunchDetails`): 소스로만 확인했다. 플러그인은 `didInitializeImplicitFlutterEngine`의 `GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)`로 등록되고, 22.3.3 설명서(README 551·562·603행)의 UIScene 안내는 배경 동작 콜백(`setPluginRegistrantCallback`)에 관한 것이라 이 SPEC(배경 동작 없음)에는 해당하지 않는다. 알림 센터 위임 한 줄은 `didFinishLaunchingWithOptions`에 넣었다. 시뮬레이터에서 실제로 알림을 띄우고 누르는 확인은 하지 못했다(화면 자동 조작 수단 없음) → 소유자 실기기 확인 항목.
- (4) `cancelAll()`: Android `FlutterLocalNotificationsPlugin.java:1881-1901`이 `notificationManager.cancelAll()`로 **이미 떠 있는 알림까지 지우고**, iOS `cancelAll:`도 `removeAllDeliveredNotifications`를 부른다. 설계가 대안으로 적은 id별 `cancel`도 Android `cancelNotification`(`:1867-1879`)이 `notificationManager.cancel(id)`로 떠 있는 알림을 지운다. 반면 `cancelAllPendingNotifications()`(Android `:1903-1922`는 `AlarmManager` 예약만 취소, iOS는 `removeAllPendingNotificationRequests`만)는 예약만 지운다. 그래서 `replaceAll`은 `cancelAllPendingNotifications()` 뒤 계획 전부 걸기로 구현했다. 설계 D5가 적은 구체 방법(`pendingNotificationRequests()` + id별 `cancel`)과 다르지만, D5가 정한 뜻("떠 있는 알림은 건드리지 않음", 포트의 뜻 불변)을 더 정확히 지키는 방법이라 고른 것이다 — 계획과 다른 점으로 밝힌다.
- (5) 기기 시간대가 서울이 아닐 때 iOS 반복: 소스로 확인했다. `tz_datetime_mapper.dart:25`가 `timeZoneName: location.name`을 넘기고, iOS `buildUserNotificationCalendarTrigger:`가 `[NSTimeZone timeZoneWithName:timeZoneName]`을 `calendar.timeZone`에 두고 날짜 성분에 `NSCalendarUnitTimeZone`을 넣는다. 그래서 `Asia/Seoul` 위치의 `TZDateTime`으로 건 반복은 서울 시각 성분으로 등록된다. 시뮬레이터 시간대를 바꿔 `pendingNotificationRequests`나 실제 울림을 보는 확인은 하지 못했다 → 소유자 확인 항목(블로커 아님: 소스상 어긋남 없음).
- (6) 알림 켜짐 API: Android `AndroidFlutterLocalNotificationsPlugin.areNotificationsEnabled()`(`platform_flutter_local_notifications.dart:624`), 요청 `requestNotificationsPermission()`(`:205`); iOS `IOSFlutterLocalNotificationsPlugin.checkPermissions()`의 `isEnabled`(`:780`), 요청 `requestPermissions(alert:, sound:)`(`:759`). 앱 알림 설정 화면을 여는 API는 22.3.3에 없다(`openNotificationSettings`·`openAppSettings` grep 0건) → [설정 열기] 버튼을 두지 않고 안내 문장만 둔다(design.md D9.3이 허용한 경우).

#### M6 본 작업

- RED(시험 먼저): `architecture_test.dart` 끝에 "notification packages stay behind the routines ports", "scheduling stays inexact", "platform files declare boot rescheduling without exact alarms"를 더하고 실행 → `+10 -3`(`Expected: non-empty / Actual: []`, `Expected: contains 'android.permission.RECEIVE_BOOT_COMPLETED'`). 원문 `red/m6_app_red.txt`.
- GREEN: `alarms/platform_notification_scheduler.dart`(웹·지원하지 않는 플랫폼·`MissingPluginException`은 `unsupported`, `tz.getLocation('Asia/Seoul')`의 `TZDateTime`, 매일 `time`·매주 `dayOfWeekAndTime`·매월 `dayOfMonthAndTime`·한 번은 반복 없음, `AndroidScheduleMode.inexactAllowWhileIdle`, 채널 `routine_deadline`/"마감 알림"/기본 중요도, iOS 권한은 초기화 때 묻지 않음), `alarms/platform_url_opener.dart`(`launchUrl(..., mode: LaunchMode.externalApplication)`, 예외는 `false`, `canLaunchUrl` 안 씀), `routine_feed.dart` 기본 공급자를 플랫폼 구현으로 바꿈(M4·M5의 임시 no-op 구현은 지움), `AndroidManifest.xml`(`RECEIVE_BOOT_COMPLETED`, 수신기 둘, 정확한 알람 권한 없음), `build.gradle.kts`(`isCoreLibraryDesugaringEnabled = true`, `desugar_jdk_libs:2.1.4`, `compileSdk`는 그대로), `AppDelegate.swift`(위임 한 줄). `Info.plist`는 바꾸지 않았다.
- 결과: `flutter --suppress-analytics test` → `00:17 +177: All tests passed!`(기존 위젯 시험은 플러그인이 없어 `unsupported`로 끝남, "pending"/"MissingPlugin" 출력 0건), `flutter analyze` → 기존 info 1건만. `flutter build ios --simulator --debug` → `✓ Built build/ios/iphonesimulator/Runner.app`(원문 `final/ios_build.txt`). SwiftPM 추적 파일(`project.pbxproj`, `Package.resolved` 둘)은 바뀌지 않았다(`git status`에 없음).

### M7 — 접근성·회귀·범위

- RED(시험 먼저): `routines_test.dart`에 "routine screens meet the accessibility guidelines"(업무 탭·H06(매주)·T07(①)·사전 안내의 네 지침, 화면마다 `FilledButton` 하나 이하, 반복 칩 단일 선택 그룹, 요일 칩 선택 상태, 360×640·글자 2.0 넘침 없음과 [저장] 누름)를 더하고 실행 → 네 지침은 모두 통과했고, 반복 칩에서 `Expected: true / Actual: <false>`(`isInMutuallyExclusiveGroup`이 칩 노드에 없음 — 감싼 `Semantics`가 칩 노드와 따로 놀았다). 원문 `red/m7_app_red.txt`. `MergeSemantics`로 묶어 보니 이번에는 선택 상태가 빠져(`SemanticsNode … flags: [isInMutuallyExclusiveGroup]`) 다시 실패했다.
- GREEN: H06의 반복 칩과 요일 칩을 칩마다 하나의 의미 노드(`Semantics(container, button, selected, inMutuallyExclusiveGroup(반복 칩만), label, excludeSemantics, onTap)`)로 바꿨다. 요일 칩은 "월요일"처럼 읽힌다. 화면 동작은 같다.
- 시험 쪽 조정: 작은 화면에서는 목록이 지연 생성되므로 `scrollUntilVisible`로 카드·버튼까지 내려가고, 글자 2.0의 시트에서는 끌기 손잡이가 위 가장자리를 덮어 칩을 가운데로 맞춘 뒤 누른다(`Scrollable.ensureVisible(alignment: 0.5)`).
- 커버리지를 위해 `kolbi_core` 값 객체(같음 비교·`toJson`·`copyWith`·남은 JSON 거절 분기) 시험 "routine values compare by value and round-trip through json"을 GREEN 뒤에 더했다(test-after, 동작 변경 없음).

### 최종 확인 (HEAD 36d8f33, 2026-11-29)

증거 원문은 `.moai/state/verify/SPEC-ROUTINE-001/final/`. 앱·서버 실행은 M7 구현 커밋과 같은 트리에서 했고, 그 뒤 바뀐 것은 `kolbi_core` 시험 파일(다시 실행함)과 이 기록뿐이다.

```
npm --prefix server test                          -> Test Files  23 passed (23) / Tests  469 passed (469)   (server_test.txt, 기준 449)
npm --prefix server run typecheck                 -> exit 0                                          (server_typecheck.txt)
cd app && flutter --suppress-analytics test       -> 00:18 +178: All tests passed!                   (app_test.txt, --coverage, 기준 +165)
cd app && flutter --suppress-analytics analyze    -> 1 issue found. (기존 info test/support/fakes.dart:54:5)  (app_analyze.txt)
cd packages/kolbi_core && dart test               -> 00:00 +46: All tests passed!                    (core_test.txt, 기준 +33)
cd packages/kolbi_core && dart analyze            -> No issues found!                                (core_analyze.txt)
cd packages/kolbi_ui && flutter test              -> 00:01 +72: All tests passed!                    (ui_test.txt, 변경 없음)
dart test (저장소 루트)                             -> 00:00 +2: All tests passed!                     (root_test.txt)
cd app && flutter build ios --simulator --debug   -> ✓ Built build/ios/iphonesimulator/Runner.app   (ios_build.txt, HEAD 36d8f33)
cd app && flutter build apk --debug               -> BUILD FAILED: ':permission_handler_android' requires compileSdk 37 (android_build.txt, M6에서 한 번)
```

#### AC 표 (모두 위 실행에 포함)

| AC | 결과 | 시험 |
|---|---|---|
| AC-001 | PASS | `server/src/routines/routineService.test.ts` "routine input is validated and normalized" |
| AC-002 | PASS | `server/src/http/routines.test.ts` "routine routes follow the documented contract" |
| AC-003 | PASS | `routineService.test.ts` "version moves only on real changes" |
| AC-004 | PASS | `routines.test.ts` "routine changes reach the stream without touching the snapshot" |
| AC-005 | PASS-WITH-DEBT | `routineStore.test.ts` "routines are written through atomically beside the task file", "a broken file fails the start; malformed entries are skipped by count only", "a failed write logs only the path and code", "the routines file must differ from the task file"; `routines.test.ts` "a failed write leaves memory unchanged"; `routineService.test.ts` "mutations run one at a time". 빚: (1)의 "조립해서"는 `createContainer`·`buildApp` 전체가 아니라 `loadConfig` → `JsonFileRoutineStore.open(config.routinesFile)` → `RoutineService`로 시험했다(실제 기동 경로는 M3의 격리 서버 1회 실행으로 확인) |
| AC-006 | PASS | `server/src/routines/openUrl.test.ts` "open url vectors shared with the app"; `routines.test.ts` "disallowed open urls are rejected without echo"; `packages/kolbi_core/test/routines_test.dart` "open url vectors shared with the server" |
| AC-007 | PASS | `routineService.test.ts` "at most ten routines", "concurrent creates cannot pass the limit"; `routines.test.ts` "concurrent creates over http cannot pass the limit" |
| AC-008 | PASS | `server/src/architecture.test.ts` "routines module stays out of providers, brain, services and places", "http layer does not know the concrete routine store", "no any for routine data"; `routines.test.ts` "routine titles and urls never reach the logs"; grep 빈 출력(`final/boundary.txt`) |
| AC-009 | PASS | `routines.test.ts` "existing /v1 answers are unchanged by routines"; `app.test.ts`·`places/placeSearch.test.ts`(세 인자 `createContainer`) 무수정 통과 |
| AC-010 | PASS | `routines_test.dart` "next occurrence vectors" |
| AC-011 | PASS | `routines_test.dart` "alarm plan from routines" |
| AC-012 | PASS | `routines_test.dart` "reminder text keeps amounts and numbers off the lock screen" |
| AC-013 | PASS | `routines_test.dart` "routine json and events", "old clients ignore routine events" |
| AC-014 | PASS | `kolbi_core` "reminder kind descriptor"; `app/test/routines_test.dart` "reminder tasks get their own row" |
| AC-015 | PASS | `app/test/routines_test.dart` "the tasks tab lists routines"; `kolbi_core` "schedule label vectors", "routine group order" |
| AC-016 | PASS | "routine sheet saves a reminder" ((3)은 "요일을 하나 이상 골라 주세요" 쪽을 골랐다) |
| AC-017 | PASS | `packages/kolbi_core/test/reminder_intent_test.dart` "reminder request vectors"; app "the assistant opens the routine sheet for reminder requests" |
| AC-018 | PASS | "routine detail pauses, edits and deletes" |
| AC-019 | PASS | "notifications follow the server list"; `app/test/architecture_test.dart` "scheduling stays inexact" |
| AC-020 | PASS | "notification permission is asked with a purpose first"; 기존 `architecture_test.dart` "speech and permission packages stay inside the assistant feature" 무수정 통과 |
| AC-021 | PASS | "tapping a reminder opens its target" |
| AC-022 | PASS | "devices without local notifications still manage routines"; `architecture_test.dart` "notification packages stay behind the routines ports"(`kIsWeb`·`MissingPluginException` 글자 검사) |
| AC-023 | PASS | `architecture_test.dart` "notification packages stay behind the routines ports", "platform files declare boot rescheduling without exact alarms" |
| AC-024 | PASS | "routine screens meet the accessibility guidelines"; 범위 diff 아래 |

#### 변경 범위·경계 (원문 `final/boundary.txt`)

- `git diff --stat 7ba82e1 -- server/src/store server/src/shutdown.ts server/src/services server/src/brain server/src/domain server/src/providers server/src/places packages/kolbi_ui packages/kolbi_core/lib/src/data/calls_repository.dart packages/kolbi_core/lib/src/tasks packages/kolbi_core/lib/src/kinds/task_kind.dart` → 빈 출력.
- `git diff --stat 7ba82e1 -- app/test/ server/src/http/app.test.ts server/src/architecture.test.ts packages/kolbi_core/test/task_groups_test.dart packages/kolbi_core/test/task_kind_test.dart server/src/config.test.ts app/test/support/shell_support.dart app/test/support/fakes.dart` → 기존 파일은 `app/test/architecture_test.dart | 77 ++`, `server/src/architecture.test.ts | 53 +`뿐(둘 다 더하기만, 빼기 0, AC-024 표의 두 행). 나머지 줄은 새 파일(`routines_test.dart`, `support/fake_*.dart` 셋).
- 서버 로그 grep `grep -rnE "(log|logger)\.(info|warn|error|debug)\(" server/src/routines server/src/http/app.ts | grep -E "title|openUrl|schedule"` → 빈 출력. 반복 모듈의 로그 호출은 `{ skipped }`와 `{ path, code }` 둘뿐.
- `package:permission_handler` import는 `app/lib/features/assistant/speech/platform_speech_recognizer.dart` 하나뿐. `flutter_local_notifications`·`timezone`은 `platform_notification_scheduler.dart`, `url_launcher`는 `platform_url_opener.dart`에서만(`kolbi_core`·`kolbi_ui`·위젯 시험에는 없음).
- 기능 간 import 허용 목록은 빈 채로 통과(`architecture_test.dart` "features do not import each other").
- 권한 선언 diff: `AndroidManifest.xml`에 `RECEIVE_BOOT_COMPLETED`와 수신기 둘만 더함, `build.gradle.kts`에 디슈가링 두 줄, `AppDelegate.swift`에 위임 한 줄. `Info.plist` 무변경. SwiftPM 추적 파일(`project.pbxproj`, `Package.resolved` 둘)은 iOS 빌드 두 번 뒤에도 바뀌지 않음.

#### 커버리지 (원문 `final/coverage.txt`, lcov 줄 기준)

- 앱 `features/routines/**` + `shell/routine_feed.dart`: 497/603 = 82.4%. 플랫폼 어댑터 둘(`platform_notification_scheduler.dart` 0/76, `platform_url_opener.dart` 1/4)을 빼면 496/523 = 94.8%. 어댑터는 실제 플러그인이 있어야 도는 코드라 위젯 시험에서 재지 못했다(에픽 D-6: 실제 OS 알림을 띄우는 자동 시험 없음).
- `kolbi_core` 반복 파일: 383/388 = 98.7%(`routine_models.dart` 100%, `alarm_plan.dart` 95.5%, `open_url.dart`·`reminder_intent.dart`·`reminder_text.dart`·`routines_repository.dart`·`reminder_kind.dart` 100%, `next_occurrence.dart` 96.9%).
- 서버 `routines/` 모듈: 재지 못함. `server/node_modules/@vitest/`에 `mocker`·`spy`만 있고 coverage 공급자가 없다(새 패키지 설치는 이번 허가 밖).

#### 분석 (E5)

- 앱 `flutter analyze`: 기준과 같은 info 1건(`test/support/fakes.dart:54:5`). 새 경고·오류 0.
- `kolbi_core` `dart analyze`: `No issues found!`(기준과 같음). 서버 typecheck exit 0.

#### 남은 확인과 잔여 위험

- Android debug 빌드 실패(기존 `permission_handler_android`가 compileSdk 37 요구, SDK 37 미설치). 이 SPEC의 새 패키지는 원인이 아니지만, 그래서 이 SPEC의 Android 동작(수신기·디슈가링·부정확 알람)은 빌드로 확인하지 못했다. 기준 커밋(`7ba82e1`)에서도 같은 실패인지는 재 보지 않았다.
- UIScene 앱에서 앞에서 누름·알림으로 켜짐, iOS 기기 시간대가 서울이 아닐 때의 반복 시각은 소스로만 확인했다(M6 첫 작업 (3)·(5)).
- 소유자 확인(acceptance 완료 정의): 실기기에서 2분 뒤 매일 반복을 만들어 알림이 오는지, 잠금 화면 글이 "{제목} 시간이에요"인지, 누르면 https 주소가 열리는지, 멈춘 뒤 다음 회차가 오지 않는지, Android면 몇 분 늦는지.
- 화면 검토: H06·T07·업무 탭 반복 묶음과 사전 안내의 실제 모양(목업 대비), 비서에서 연 H06이 비서의 어두운 테마 위에 뜨는 모양.

## §E.3 Run-phase Audit-Ready Signal

```yaml
run_complete_at: 2026-11-29
run_start_sha: bb081a8
code_base_sha: 7ba82e1
# run_commit_sha·milestone_commits는 §E.4 블록에 한 번만 둠(sync 감사 1차 S4: 키 중복 정리)
spec_version: 0.1.3
pushed: false
run_status: complete
ac_pass_count: 24                # AC-005는 PASS-WITH-DEBT(조립 전체가 아닌 config→store→service로 시험)
ac_fail_count: 0
server_tests: "469 통과 (기준 449)"
server_typecheck: "exit 0"
app_tests: "+178 통과 (기준 +165)"
app_analyze: "info 1건 (기존 fakes.dart:54)"
kolbi_core_tests: "+46 (기준 +33)"
kolbi_core_analyze: "No issues found!"
kolbi_ui_tests: "+72 (변경 없음)"
root_workspace_test: "+2"
cross_platform_build:
  ios_simulator: "✓ Built Runner.app (HEAD 36d8f33)"
  android_debug: "FAILED — :permission_handler_android requires compileSdk 37; SDK 37 not installed, not installed by this run"
coverage_app_routines: "82.4% (497/603); 94.8% (496/523) without the two platform adapters"
coverage_core_routines: "98.7% (383/388)"
coverage_server_routines: "not measured — no vitest coverage provider installed"
new_dependencies: "flutter_local_notifications 22.3.3, timezone 0.11.2, url_launcher 6.3.3 (BSD licences) + 7 transitive; no existing dependency changed"
existing_test_changes: "AC-024 표 두 행만(app/test/architecture_test.dart +77, server/src/architecture.test.ts +53, 더하기만)"
red_evidence: ".moai/state/verify/SPEC-ROUTINE-001/red/{m1_core,m2_server,m3_server,m4_app,m5_app,m5_app2,m6_app,m7_app}_red.txt; test-after: AC-019 (1)-(3) (M4 컨트롤러), kolbi_core 값 객체 시험(M7)"
m4_first_task: "retry API = Duration? Function(int, Object), AsyncNotifierProvider(..., retry:); 기존 +165 통과, HTTP 400 → AsyncError, 재시도·남은 타이머 없음"
m6_first_task: "cancelAll·cancel(id)는 떠 있는 알림도 지움 → cancelAllPendingNotifications로 구현; 켜짐 API areNotificationsEnabled / checkPermissions().isEnabled; 설정 열기 API 없음; iOS 반복은 timeZoneName으로 서울 성분(소스 확인); UIScene 누름은 소스 확인만"
title_url_log_grep: "0"
new_warnings_or_lints_introduced: 0
d11: "server/.env 읽지 않음, npm run dev/start 안 씀; 격리 서버 1회(CALL_PROVIDER=simulated, PORT=18791, 임시 DATA_FILE) 뒤 종료 확인"
total_run_phase_files: "서버 16, kolbi_core 11, 앱 27 + 루트 pubspec.lock = 55 (계획 §B와 같음, SwiftPM 추적 파일 변경 0)"
m1_to_mN_commit_strategy: "마일스톤마다 커밋 1개, pre-commit moai gate 통과, --no-verify 없음"
owner_checks_pending: ["실기기 알림 1건(잠금 화면 글·https 열기·멈춤 뒤 안 옴·Android 지연)", "Android 빌드: SDK 37 설치 또는 permission_handler 판 결정", "UIScene 누름·시작 누름 실기기 확인", "iOS 기기 시간대 변경 시 서울 시각 확인", "H06·T07·반복 묶음 화면 검토"]
```

## §E.4 Sync-phase Audit-Ready Signal

```yaml
sync_complete_at: 2026-11-29
sync_commit_sha: e8d8eeb   # sync 커밋(감사 1차 후속에서 채움)
sync_status: completed   # 2026-11-29 sync 감사 1차 PASS-with-debt 88.2와 S1~S4 후속 수정 뒤 오케스트레이터가 올림(소유자 규칙)
run_start_sha: bb081a8   # bb081a876e38f4e4e3497e45c888b3a0e0e3a163, 계획 커밋. 코드 기준선은 부모 7ba82e1
run_commit_sha: 36d8f33   # 마지막 구현 커밋(M7). 그 뒤 c63149f는 run 증거 기록 커밋이며 이 sync 커밋 직전 HEAD
milestone_commits: [5477bc9 (M1), 35f4a2e (M2), d55c9f2 (M3), 18b6ccd (M4), 4c1abfa (M5), 04d909a (M6), 36d8f33 (M7), c63149f (run 증거)]
route: B   # 작업 폴더 /Users/jason/Documents/Jason-Danmuzi/wt-routine-001의 feat/SPEC-ROUTINE-001, PR은 아직(병합은 소유자)
pushed_state: not-pushed
measured_by: "run 단계 기록에서 옮김(§E.2 최종 확인, HEAD 36d8f33 트리). manager-docs는 시험을 다시 돌리지 않음. sync는 문서만 바꿈. 이 커밋의 pre-commit 게이트 결과는 아래 pre_commit_hook_note"
server_tests_at_sync: "npm --prefix server test -> Test Files 23 passed (23) / Tests 469 passed (469) (기준 449)"
server_typecheck_at_sync: "npm --prefix server run typecheck -> exit 0"
app_tests_at_sync: "cd app && flutter --suppress-analytics test -> 00:18 +178: All tests passed! (기준 +165)"
app_analyze_at_sync: "flutter analyze -> 1 issue found. (기존 info test/support/fakes.dart:54:5)"
kolbi_core_tests_at_sync: "dart test -> +46: All tests passed! (기준 +33)"
kolbi_core_analyze_at_sync: "dart analyze -> No issues found!"
kolbi_ui_tests_at_sync: "flutter test -> +72 (변경 없음)"
root_workspace_test_at_sync: "dart test -> +2"
ios_simulator_build_at_sync: "flutter build ios --simulator --debug -> ✓ Built Runner.app (HEAD 36d8f33)"
android_debug_build_at_sync: "FAILED — 기존 :permission_handler_android가 compileSdk 37 요구, SDK 37 미설치(M6에서 한 번). pubspec.lock diff는 +80/-0이고 permission_handler 줄 변경 0"
acceptance_distinct_ac_ids: 24   # grep -oE 'AC-[0-9]+' .moai/specs/SPEC-ROUTINE-001/acceptance.md | sort -u | wc -l -> 24 (AC-001..AC-024). REQ/AC 24/24
ac_result: "24 / 24 PASS (§E.2 AC 표). AC-005는 PASS-with-debt(기동 경로를 config -> store -> service 시험과 격리 서버 1회 실행으로 확인). AC-019 (1)~(3)은 test-after"
frontmatter_status_transitions:
  spec.md: in-progress -> implemented   # version 0.1.2 -> 0.1.3, updated 2026-11-29, HISTORY 0.1.3 행
spec_body_annotation:   # 본문 요구사항·인수 기준은 바꾸지 않음
  spec.md: "HISTORY 0.1.3 행만(sync 기록, AC 결과, cancelAllPendingNotifications 편차, 화면 검토 메모와 후속 SPEC 위치)"
  acceptance.md: "잔여 위험에 sync 주석 5줄(cancelAll 항목 정리, Android 빌드 SDK 37, UIScene·기기 시간대 소스 확인만, 서버 커버리지 미측정, 연습 모드 계획 문장의 시각 누락); 완료 정의 뒤 sync 주석(AC 24/24, AC-005 빚, RED 원문, 기존 시험 변경 두 행, 남은 소유자 확인)"
changelog_entry_position: not-applicable   # 저장소에 CHANGELOG.md 없음. 사용자에게 보이는 변화는 README「반복 알림」에 적음
mx_scan: skipped   # 문서만 바꾼 sync. run이 단 @MX:ANCHOR(handleReminderTap)는 그대로
coverage: "앱 features/routines + shell/routine_feed.dart 82.4% (497/603), 플랫폼 어댑터 둘 제외 94.8% (496/523). kolbi_core 반복 파일 98.7% (383/388). 서버 routines/ 측정 못 함(vitest 커버리지 공급자 없음)"
divergence:
  planned_vs_changed_files: "git diff --name-only 7ba82e1..c63149f (.moai/specs 제외) -> 55개 = plan §B와 같음(서버 16, kolbi_core 11, 앱 27, 루트 pubspec.lock). 계획 밖 파일 0. iOS SwiftPM 산출 파일 3개는 도구가 바꾸지 않아 diff 없음"
  protected_paths: "git diff --stat 7ba82e1 -- server/src/store server/src/shutdown.ts server/src/services server/src/brain server/src/domain server/src/providers server/src/places packages/kolbi_ui packages/kolbi_core/lib/src/data/calls_repository.dart packages/kolbi_core/lib/src/tasks packages/kolbi_core/lib/src/kinds/task_kind.dart -> 출력 없음"
  plan_deviations:
    - "D5 맞추기 구현: 설계는 pendingNotificationRequests() + id별 cancel을 대안으로 적었으나, 소스 확인에서 cancelAll()과 cancel(id) 모두 떠 있는 알림까지 지움을 확인해 예약만 지우는 cancelAllPendingNotifications() 뒤 계획 전부 걸기로 구현(D5의 뜻 '떠 있는 알림은 건드리지 않음'과 포트 뜻은 같음)"
    - "schemas.ts 반복 스키마와 config.ts 변경을 M3가 아니라 M2에서 함(AC-001·AC-005 (6) 시험이 부르므로). 파일 목록은 plan §B 그대로"
    - "22.3.3에 앱 알림 설정을 여는 API가 없어 [설정 열기] 버튼 없이 안내 문장만 둠(design.md D9.3이 허용한 경우)"
    - "main.dart를 ProviderContainer + UncontrolledProviderScope로 바꾸고 첫 프레임 뒤 startRoutines를 부름(시작 맞추기·누름 등록을 위젯 트리 밖에서 하기 위함)"
owner_decisions:
  - "OD-1~OD-12 모두 결정(2026-11-29 소유자, 권장값 그대로). OD-1 flutter_local_notifications 22.3.3 + timezone 0.11.2 + url_launcher 6.3.3, OD-2 부정확 알람, OD-3 업무 탭과 비서의 앱 규칙 두 길(문장은 서버로 안 감), OD-4 routines.json + 앱 맞추기, OD-5 https와 앱 주소만(거절 목록 design.md D7), OD-6 서울 고정·짧은 달은 말일, OD-7 첫 저장 때 목적 안내 뒤 한 번만 묻기, OD-8 '{제목} 시간이에요' + 가리기, OD-9 서버 CallTask에 kind를 더하지 않고 앱 등록부에만 reminder, OD-10 routine.updated·routine.deleted(스냅숏 불변), OD-11 10개(멈춘 것 포함), OD-12 T07은 일정·켜짐·다음 알림·바꾸기·지우기만"
  - "plan-audit: review-1 FAIL 0.84 -> 0.1.1에서 D1~D16·S7 반영 -> review-2 PASS-with-debt 0.91 -> 0.1.2에서 N1~N10 반영"
  - "D-11: 개발 서버는 실제 통화(KAT)에 쓰임. run·sync는 그 서버를 멈추거나 다시 띄우거나 데이터·설정을 건드리지 않고 server/.env를 읽지 않음. 로컬 확인은 CALL_PROVIDER=simulated·임시 DATA_FILE·다른 포트로 따로 띄운 서버만(M3에서 1회, 18791). 소유자가 검토용으로 띄운 서버(8797)와 웹 서버(8790)는 sync가 건드리지 않음"
owner_screen_review:   # 2026-11-29, 소유자가 웹 빌드와 시뮬레이션 서버로 화면을 봄
  - note: "연습 모드(휴리스틱 두뇌)의 비서 계획 문장이 요청한 시각 없이 '요청한 날짜와 시간에'로만 나옴"
    decision: "고치지 않음(소유자). 연습 모드에만 해당하고, 실제 통화는 목표 문장을 받는 OpenAI 두뇌가 계획을 씀. 이 SPEC 범위 밖"
  - note: "부탁에서 통화까지 누르는 단계가 많음"
    decision: "이 PR 뒤 후속 SPEC으로 함(가칭 SPEC-AUTOPILOT-001, 아직 쓰지 않음). 방향: 계획 카드 확인과 장소 선택을 짧은 카운트다운 + [취소]/[수정]으로 바꾸고, 통화 중 돈·약정 승인(에픽 D-7)은 그대로 둠. 에픽 개요 §2에 예정 행으로 적음"
  - note: "웹 검토 함정: 브라우저 localStorage에 저장된 serverUrl(실제 개발 서버 127.0.0.1:8787)이 빌드 정의 CALLMATE_SERVER_URL보다 앞서, 시뮬레이션 서버로 보려던 웹 빌드가 실제 서버에 붙을 수 있음"
    decision: "README「빠르게 실행하기」에 웹 검토 전 저장된 서버 주소를 지우는 안내를 더함(코드 변경 없음)"
known_limits:
  - "Android 부정확 알람은 늦게 올 수 있음(OD-2), 제조사 절전이 막을 수 있음. 실기기 지연 미측정"
  - "29~31일 반복은 다음 두 회차만 예약되어 앱을 두 달 넘게 열지 않으면 그 뒤 회차가 빠질 수 있음"
  - "앱이 꺼진 동안 다른 기기에서 지운 반복이 한 번 더 울릴 수 있음(누르면 열지 않고 T07)"
  - "비서의 알림 부탁 판단은 고정 낱말 규칙(OD-3). 놓치면 업무 탭에서 직접 만듦"
  - "여는 주소 규칙은 서버(WHATWG URL)와 앱(Dart Uri) 해석기가 달라 공유 표(29줄, 감사 1차 S3 뒤 33줄) 밖의 특이 입력에서 갈릴 수 있음. 브라우저 앱 주소(googlechrome:// 등)는 허용되어 http 거절을 돌 수 있음(소유자 판단 항목)"
  - "ROUTINES_FILE과 DATA_FILE 같은 경로 검사는 path.resolve 비교라 심볼릭 링크는 막지 못함"
  - "웹은 로컬 알림을 걸 수 없음(반복 관리만 되고 안내 줄이 보임)"
  - "알림으로 켜졌을 때 목록이 2초 안에 오지 않으면 주소를 열지 않고 T07만 엶"
debt_carried:
  - "AC-005 PASS-with-debt(조립 전체 시험 없음)"
  - "서버 routines/ 커버리지 측정 안 됨(커버리지 공급자 없음)"
  - "AC-019 (1)~(3)과 kolbi_core 값 객체 시험은 test-after"
  - "Android 빌드 성공 미확인(SDK 37)"
  - "docs/planning/03 F-ROUT-01·흐름 3, 04 §9.1은 plan §G가 '소유자 판단'으로 둔 항목이라 본문은 고치지 않고 개정 이력과 해당 자리에 구현 주석 한 줄씩만 더함"
owner_checks_pending:
  - "실기기 알림 1건: 매일 반복을 2분 뒤로 만들어 알림이 오는지, 잠금 화면 글이 '{제목} 시간이에요'인지, 누르면 https 주소가 열리는지, 멈춘 뒤 다음 회차가 오지 않는지, Android면 몇 분 늦는지"
  - "Android 빌드: SDK 37 설치 또는 permission_handler 판 조정 가운데 결정(이 SPEC 범위 밖)"
  - "UIScene 앱에서 앞에서 누름과 알림으로 켜짐(냉시작) 실기기 확인"
  - "iOS 기기 시간대를 서울이 아닌 곳으로 바꿨을 때 서울 시각에 울리는지"
  - "H06·T07·반복 묶음·사전 안내의 화면 재검토(비서 위 H06 포함)"
  - "후속 SPEC-AUTOPILOT-001 계획 시작(이 PR 병합 뒤)"
simulator_check: done   # run 단계: iOS 시뮬레이터 debug 빌드 성공(§E.2). 화면 검토는 소유자가 따로 띄운 시뮬레이션 서버와 웹 빌드로 함(D-11)
device_check: pending   # 소유자: 실기기 알림, UIScene 누름, iOS 기기 시간대
untracked_handling: "git ls-files --others --exclude-standard -> 출력 없음. iOS SwiftPM Package.resolved·project.pbxproj 변경 없음"
pre_commit_hook_note: "이 sync 커밋은 pre-commit 훅(moai gate)을 정상 실행함. --no-verify·SKIP_MOAI_PRECOMMIT 쓰지 않음"
plan_g_items:
  .moai/project/structure.md: "최상위 트리 kolbi_core, 서버 routines/ 다섯 행과 config·container·eventBus·http 행 보강, 계층 그림에 routines, 반복 저장 파일과 같은 경로 거절, 앱 features/routines 트리와 shell/routine_feed.dart, /routines/:id 경로, REST 표에 /v1/routines 여섯 행과 routine_limit(409)·routine_not_found(404)·routine_save_failed(500), WebSocket 이벤트 둘, architecture_test 행, 어디를 고쳐야 하는가 4행"
  .moai/project/tech.md: "앱 패키지 셋(판 고정·BSD), Android 디슈가링·재부팅 수신기·부정확 알람(OD-2)·compileSdk 37 빌드 실패, iOS 알림 위임, 웹 알림 없음, 환경 변수 ROUTINES_FILE, 제약(잠금 화면 문구·여는 주소 규칙·로그 금지)"
  codemaps: "modules.md(서버 routines/ 절, eventBus·http·config·container 행, 앱 features/routines 표, shell routine_feed·routes·navigation·kind_registration, kolbi_core 반복 추가분, 시험 목록); entry-points.md(기동 단계의 routinesFile·JsonFileRoutineStore, 오류 처리기 RoutineError, /v1/routines 핸들러, main.dart의 ProviderContainer·startRoutines, /routines/:id 진입); dependencies.md(앱 새 패키지 셋 사용 파일, mermaid 두 그림에 routines 노드); data-flow.md(반복 알림 흐름 절)"
  docs/product/11_ARCHITECTURE.md: "§2.5 구현 표에 /routines/:id와 SPEC-ROUTINE-001 구현 문단, §3.4 kind 행(서버 필드는 F-ROUT-04 SPEC으로 미룸, 앱 등록부에 reminder, OD-9), §3.5 반복 행, §4.4 실제 경로 모양·저장 파일·한도·routine.deleted, S-9, 개정 이력"
  docs/product/10_PRODUCT_PLAN.md: "가정 A-4에 문서 확인 결과(패키지·판, 부정확 알람, iOS 64개, 웹 불가)와 실기기 확인 대기"
  docs/planning/03_SERVICE_FEATURE_PLAN.md: "F-ROUT-01 의존 칸과 흐름 3 2단계에 구현 주석 한 줄씩(Phase 1은 기기 로컬 알림, 앱 규칙이 알아봄 OD-3), 개정 이력"
  docs/planning/04_DESIGN_PLAN.md: "§9.1 표 아래에 반복 마감 본문을 '눌러서 바로 열고, 처리는 직접 해 주세요.'로 일반화했다는 구현 주석 한 줄, 개정 이력"
  .moai/specs/EPIC-KOLBI-APP/overview.md: "머리 상태 줄과 §2 표: ROUTINE-001 implemented(0.1.3), 문서 6개, Tier L(이유). 늦게 갱신된 MODULE·DESIGN·SHELL 행을 spec frontmatter대로 completed로 고침. 후속 SPEC-AUTOPILOT-001 예정 행(요약 없음)"
  README.md: "「반복 알림」(만드는 길 둘, 잠금 화면 문구, 여는 주소, 알림 권한, 웹, Android 지연, 저장 파일과 ROUTINES_FILE), 화면 구성의 반복 묶음, 웹 검토 때 저장된 서버 주소 지우기, 폴더 트리"
  server/.env.example: "run에서 이미 바뀜(B.1): 주석 처리한 ROUTINES_FILE과 기본값·같은 경로 거절 설명. sync 변경 없음"
project_docs_synced: [README.md, .moai/project/structure.md, .moai/project/tech.md, .moai/project/codemaps/modules.md, .moai/project/codemaps/entry-points.md, .moai/project/codemaps/dependencies.md, .moai/project/codemaps/data-flow.md, docs/product/11_ARCHITECTURE.md, docs/product/10_PRODUCT_PLAN.md, docs/planning/03_SERVICE_FEATURE_PLAN.md, docs/planning/04_DESIGN_PLAN.md, .moai/specs/EPIC-KOLBI-APP/overview.md]
sync_audit: "1차 PASS-with-debt 88.2"   # .moai/reports/sync-audit/SPEC-ROUTINE-001-audit-1.md (비가중 87.9, 가중 88.2). S1~S4는 아래 후속 기록
```

### §E.4 후속 — sync 감사 1차 (2026-11-29)

감사 1차(`.moai/reports/sync-audit/SPEC-ROUTINE-001-audit-1.md`) 결과는 PASS-with-debt, 가중 조화 평균 88.2(비가중 87.9)다. 반드시 고칠 것은 없었고, 소유자 결정("전부 고치고 PR")에 따라 고치기를 권한 S1~S4를 모두 고쳤다. REQ·AC 본문과 spec `status`는 바꾸지 않았다(완료 표시는 오케스트레이터가 함).

| ID | 고친 것 | RED 증거 | 커밋 |
|---|---|---|---|
| S1 | 맞추기를 `RoutinesController` 안에서 한 줄로 세움. 앞 맞추기가 끝나기 전에 들어온 목록은 기다리고, 기다리는 동안 더 새 목록이 오면 마지막 것만 적용(밀려난 계획은 건너뜀). 가짜 예약기에 더하기만 한 `hold` 문(한 번에 하나씩 거는 어댑터 흉내)과 시험 "overlapping reconciles leave only the latest plan" | 고치기 전: 지운 `r2`의 요청 3개가 예약에 남음(`Expected: []`) — `red/audit1_s1_reconcile_overlap.txt` | `134b928` |
| S2 | `reminderTextFor`가 전각 숫자(`０`~`９`)를 숫자로 보고, 숫자 사슬 구분자에 `,`·전각 하이픈을 더하고, `원` 없는 `5만`·`3천`·`1억` 꼴도 금액으로 지움. D6 표에 네 줄 추가 | 고치기 전 네 입력 모두 숫자가 남음(`5만 3천원 결제` → `5만 결제 시간이에요` 등) — `red/audit1_s2_reminder_masking.txt` | `e73d1b8` |
| S3 | 서버와 `kolbi_core` 둘 다 `https` 권한 부분의 `%`와 65535를 넘는 포트를 해석 전 글자 검사로 거절. 네 입력을 두 공유 표에 같이 더함(33줄, 입력 34개). 서버 판정은 네 입력 모두 그대로 거절. 부수 효과: `https://a%41.com`도 두 쪽 모두 거절로 같아짐 | 고치기 전 `kolbi_core`는 네 입력 모두 `allowed`, 서버는 모두 거절 — `red/audit1_s3_open_url_core.txt`, `red/audit1_s3_open_url_server.txt` | `61e0a3d` |
| S4 | §E.3 블록의 중복 키 `run_commit_sha`·`milestone_commits`를 지우고(§E.4에 한 번만), `spec_version`을 0.1.3으로. §E.4의 `sync_commit_sha`를 `e8d8eeb`로 채우고 `sync_audit`을 기록. design.md D6·D7 예시 표에 새 줄과 주석 | 해당 없음(문서) | 이 문서 커밋 |

RED 원문 경로는 모두 `.moai/state/verify/SPEC-ROUTINE-001/red/` 아래다(`.moai/state`는 git 무시 대상이라 저장소에 올라가지 않음).

후속 뒤 확인(HEAD `61e0a3d` 트리):

```
npm --prefix server test            -> Test Files 23 passed (23) / Tests 469 passed (469)
npm --prefix server run typecheck   -> exit 0
cd app && flutter test              -> 00:19 +179: All tests passed!   (+1: S1 겹침 시험)
cd app && flutter analyze           -> 1 issue found. (기준선 info test/support/fakes.dart:54:5)
cd packages/kolbi_core && dart test -> 00:00 +46: All tests passed!  (표 줄은 기존 시험 안에 더함)
cd packages/kolbi_core && dart analyze -> No issues found!
cd packages/kolbi_ui && flutter test -> 00:01 +72: All tests passed!
dart test (루트)                     -> 00:00 +2: All tests passed!
```

남은 정보 항목(감사가 "고치지 않아도 됨"으로 둔 것)은 그대로다: 깨진 `routines.json` 기동 오류에 파일 앞부분이 실림, 배열이 아닌 JSON을 빈 목록으로 봄, 플러그인이 합치는 `VIBRATE`, 작업·반복이 모두 없을 때 [반복 알림 만들기]가 보이지 않음, 끝에 붙은 `​`·동형 문자 주소 허용.
