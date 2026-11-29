# SPEC-ROUTINE-001 인수 기준 (0.1.2)

## 공통 검증 명령

서버(저장소 루트):

```bash
npm --prefix server test
npm --prefix server run typecheck
```

공유 패키지와 앱:

```bash
(cd packages/kolbi_core && dart test && dart analyze)
(cd app && flutter --suppress-analytics test test/routines_test.dart test/architecture_test.dart)
(cd app && flutter --suppress-analytics test)
(cd app && flutter --suppress-analytics analyze)
```

변경 범위(저장소 루트):

```bash
git diff --stat <run_start_sha> -- server/src/store server/src/shutdown.ts server/src/services server/src/brain server/src/domain server/src/providers server/src/places packages/kolbi_ui packages/kolbi_core/lib/src/data/calls_repository.dart packages/kolbi_core/lib/src/tasks packages/kolbi_core/lib/src/kinds/task_kind.dart
git diff <run_start_sha> -- app/test/ server/src/http/app.test.ts server/src/architecture.test.ts packages/kolbi_core/test/task_groups_test.dart packages/kolbi_core/test/task_kind_test.dart
```

기준선(`7ba82e1`, `research.md` R6): 서버 `Tests  449 passed (449)`, 앱 `+165: All tests passed!`, `kolbi_core` `+33: All tests passed!`. run 시작 때 manager-develop이 `run_start_sha`와 위 명령 결과를 `progress.md` §E.2 첫 부분에 기록한다.

공통 준비:

- 서버 시험은 `InMemoryTaskStore`, `InMemoryRoutineStore` 또는 임시 디렉터리의 `JsonFileRoutineStore`, 가짜 fs(쓰기 실패), 이벤트를 세는 `EventBus` 구독, Fastify 로그 스트림 붙잡기(`AppDeps.logger: {stream}`, `app.ts:36`)를 쓴다.
- 앱 위젯 시험은 기존 방식(`FakeCallsRepository`, `SharedPreferences` 대역, `ProviderScope` 재정의, 고정 시계 `clockProvider`)에 `FakeRoutinesRepository`(목록·오류·404·`hold`·호출 기록), `FakeNotificationScheduler`(`pending` 현재 걸린 목록, `replaceAllCalls`, `permission` 상태와 `request` 결과, `supported`, `emitTap(payload)`, `launchPayload`), `FakeUrlOpener`(`opened` 목록, `result`)를 더한다. `FakeNotificationScheduler.permission`은 `enabled`/`disabled`/`unsupported` 셋이고 `request` 뒤의 값을 따로 정할 수 있다. 실제 OS 알림·실제 앱 열기는 쓰지 않는다. 새 시험은 자기 `ProviderScope` 도우미를 `routines_test.dart`나 새 `app/test/support/fake_*.dart`에 두고, 기존 `app/test/support/shell_support.dart`는 고치지 않는다.
- 고정 시계: 2026-11-29(일) 20:00 서울(= 11:00Z).
- 기본 반복 셋 `three`: ① "○○앱 출석", 매일 21:00, `https://m.example.com/attend`, 켜짐 ② "운동", 매주 월·수·금 07:30, 주소 없음, 켜짐 ③ "관리비 확인", 매월 25일 09:00, `myapp://bill`, 일시정지.

규칙: 사진 비교 시험을 쓰지 않는다. 시험 먼저(RED) → 구현(GREEN). 서식은 이 SPEC이 만들거나 고친 파일에만.

## AC-001 — 반복 모양과 검증 (REQ-001)

- **Given** `RoutineService`와 `RoutineInputBody`
- **When** (1) `{title: "  ○○앱 출석 ", schedule: {freq: "daily", time: "21:00"}}` (2) `weekly`, `weekdays: [5, 1, 3, 3]` (3) `weekly`, `weekdays: []` (4) `monthly` `dayOfMonth` 없음 (5) `monthly`, `dayOfMonth: 32` (6) `time: "24:00"` (7) `time: "9:00"` (8) `tz: "UTC"` (9) 제목 41자 (10) 제목 공백뿐 (11) `daily`에 `weekdays: [1]`, `dayOfMonth: 3` (12) 모르는 칸 `extra: 1`
- **Then** (1) 저장된 값의 `title`이 `○○앱 출석`, `schedule.tz`가 `Asia/Seoul`, `kind` `reminder`, `enabled` `true`, `version` 1, `openUrl` `null` (2) `weekdays`가 `[1, 3, 5]` (3)~(10) `ZodError`(경로에서는 400) (11) `weekdays`·`dayOfMonth`가 결과에 없음 (12) 결과에 `extra`가 없음
- 시험: `server/src/routines/routineService.test.ts` — "routine input is validated and normalized"

## AC-002 — 경로 계약 (REQ-002)

- **Given** 토큰 `test-token`으로 만든 앱(반복 서비스는 `InMemoryRoutineStore`)
- **When** (1) 토큰 없이 여섯 경로 각각 (2) `POST /v1/routines`에 AC-001 (1) (3) `GET /v1/routines` (4) `POST /v1/routines/:id`에 `{title: "출석체크"}` (5) 같은 경로에 `{openUrl: null}` (6) `POST /v1/routines/:id`에 `{}` (7) 없는 uuid로 고치기·멈추기·다시 켜기·지우기 (8) `id`가 `abc` (9) `DELETE /v1/routines/:id` 뒤 `GET`
- **Then** (1) 모두 401 `unauthorized` (2) 201, 본문 키가 정확히 `createdAt, enabled, id, kind, openUrl, schedule, title, updatedAt, version`. 같은 본문에 `openUrl: "   "`를 넣으면 201이고 `openUrl`이 `null` (3) 200, 키가 정확히 `routines`, 하나 (4) 200, `title` `출석체크`, `version` 2 (5) `openUrl` `null`, `version` 3. `{openUrl: ""}`도 같은 결과(주소 지우기) (6) 400 `invalid_request` (7) 모두 404 `routine_not_found` (8) 400 (9) 204 뒤 `routines`가 빔. `PATCH`·`PUT` 경로는 등록되지 않는다(`app.printRoutes()`에 `/v1/routines` 관련 `PATCH`·`PUT`이 없음)
- 시험: `server/src/http/routines.test.ts` — "routine routes follow the documented contract"

## AC-003 — 판과 멈춤 (REQ-003)

- **Given** 만든 반복 하나(`version` 1), 고정 시계를 주입한 서비스
- **When** 멈추기 → 멈추기 → 다시 켜기 → 다시 켜기 → 고치기(`schedule` 매주 금 18:00)
- **Then** `version`이 차례로 2, 2, 3, 3, 4이고, 두 번째 멈추기·두 번째 다시 켜기의 `updatedAt`이 바로 앞과 같으며 버스 이벤트 수가 3(멈춤·켬·고치기)이다. 고치기 뒤 `schedule`은 통째로 바뀐다(`weekdays: [5]`, `dayOfMonth` 없음)
- 시험: `routineService.test.ts` — "version moves only on real changes"

## AC-004 — 실시간 이벤트와 스냅숏 (REQ-004)

- **Given** 작업 하나와 반복 없음인 앱, `/v1/stream`에 붙은 클라이언트
- **When** 반복을 만들고, 고치고, 멈추고, 이미 멈춘 것을 다시 멈추고, 지우고, 저장이 실패하는 저장소로 하나 더 만들어 본다
- **Then** 첫 메시지 키가 정확히 `tasks, type`이고 `type`은 `snapshot`이다(반복을 만든 뒤 새로 붙어도 같음). 그 뒤 메시지는 차례로 `routine.updated`(키 `routine, type`, `routine.version` 1) → `routine.updated`(2) → `routine.updated`(3) → `routine.deleted`(키 `routineId, type`)이며, 다시 멈추기와 저장 실패에는 메시지가 없다. `task.*` 메시지는 생기지 않는다
- 시험: `routines.test.ts` — "routine changes reach the stream without touching the snapshot"

## AC-005 — 저장 (REQ-005)

- **Given** (1) 임시 디렉터리 `DATA_FILE=<tmp>/tasks.json`, `ROUTINES_FILE` 없음 (2) `ROUTINES_FILE=<tmp>/other/r.json` (3) 쓰기가 실패하는 가짜 fs (4) JSON이 깨진 반복 파일 (5) 모양이 틀린 항목 하나와 맞는 항목 하나가 든 파일 (6) `DATA_FILE=<tmp>/tasks.json`에 `ROUTINES_FILE`이 `<tmp>/tasks.json` 또는 `<tmp>/x/../tasks.json`, 그리고 `DATA_FILE=<tmp>/routines.json`에 `ROUTINES_FILE` 없음(기본 경로 충돌) (7) 첫 쓰기만 실패하는 가짜 fs에서 고치기 둘을 동시에 보냄
- **When** 조립해서 반복을 만들고 응답을 받은 직후 파일을 읽고, 저장소를 다시 열어 본다
- **Then** (1) 응답이 돌아온 시점에 `<tmp>/routines.json`이 있고 그 배열에 만든 반복이 있으며 `<tmp>/tasks.json`은 생기지 않았거나 바뀌지 않았다. 다시 연 저장소의 목록이 같다. 쓰기 중 임시 파일은 `rename`으로 바뀐다(가짜 fs 호출 순서 `writeFile(… .tmp)` → `rename`) (2) `<tmp>/other/r.json`에 쓰인다 (3) 500 `routine_save_failed`, 이어서 `GET`에 그 반복이 없고 이벤트 수 0 (4) 저장소 열기가 실패한다 (5) 목록에 맞는 항목 하나, 경고 로그 한 줄에 개수만 있고 제목이 없다 (6) 세 경우 모두 `loadConfig`가 예외를 내고(기동 거절), 메시지에 경로 값이 없다. 정상 설정에서는 `loadConfig` 결과의 `routinesFile`이 (1)·(2)의 경로와 같다 (7) 첫 요청 500·둘째 요청 200이고, 그 뒤 메모리(`GET`)·파일·버스 이벤트가 모두 둘째 변경만 반영한다(첫 변경의 값이 어디에도 없음)
- 시험: `server/src/routines/routineStore.test.ts` — "routines are written through atomically beside the task file", `routines.test.ts` — "a failed write leaves memory unchanged", `routineService.test.ts` — "mutations run one at a time", `routineStore.test.ts` — "the routines file must differ from the task file"(`loadConfig`를 부르는 새 시험. 기존 `server/src/config.test.ts`는 고치지 않음)

## AC-006 — 여는 주소 규칙 (REQ-006)

- **Given** `design.md` D7 예시 표 스물아홉 줄과 거절 목록 전체, 로그 스트림을 붙잡은 앱
- **When** `checkOpenUrl`로 각각 보고, 거절 목록의 scheme마다 `<scheme>://x`를 보고, 거절 줄을 `POST /v1/routines`의 `openUrl`로 보낸다
- **Then** 허용·거절·주소 없음이 표와 같고, 허용 줄은 다듬은 값이다. 거절 목록의 모든 `<scheme>://x`가 거절이다(`https`는 목록에 없고 `https://x`는 허용). `checkOpenUrl`은 어떤 줄에서도 예외를 밖으로 내지 않는다. 경로는 거절 줄마다 400 `invalid_request`(500 없음)이며 응답 본문 문자열과 붙잡은 로그 줄에 입력한 주소가 들어 있지 않다(`javascript:alert(1)`, `file:///etc/passwd`, `telprompt:112` 등이 `res.body`와 로그에 없음). 같은 표를 `kolbi_core` `openUrlCheck`도 같은 결과로 통과한다(AC-012와 같은 시험 파일)
- 시험: `server/src/routines/openUrl.test.ts` — "open url vectors shared with the app", `routines.test.ts` — "disallowed open urls are rejected without echo"; `packages/kolbi_core/test/routines_test.dart` — "open url vectors shared with the server"

## AC-007 — 개수 한도 (REQ-007)

- **Given** (1) 반복 10개(그 가운데 3개 멈춤) (2) 반복 9개
- **When** (1) 11번째를 만들고, 하나를 지운 뒤 다시 만든다 (2) 만들기 둘을 `Promise.all`로 동시에 보낸다(서비스 직접 호출과 `app.inject` 둘 다)
- **Then** (1) 11번째는 409 `routine_limit`이고 목록은 10개 그대로, 지운 뒤 만들기는 201 (2) 정확히 하나가 201, 하나가 409 `routine_limit`이고, 목록·파일의 개수가 10, `routine.updated` 이벤트가 1
- 시험: `routineService.test.ts` — "at most ten routines", "concurrent creates cannot pass the limit"

## AC-008 — 모듈 경계와 로그 (REQ-008)

- **Given** 이 SPEC의 변경 뒤, 표식 제목 `"표식출석-7c7c"`와 표식 주소 `"https://marker-7c7c.example.com/a"`
- **When** `architecture.test.ts`를 실행하고, 로그 스트림을 붙잡은 앱에서 표식 반복을 만들고·고치고·멈추고·지우고, 저장 실패 경우까지 실행한다
- **Then** `design.md` D2 구조 규칙 1~3이 통과하고(위반 목록 빈 배열), 규칙이 실제로 파일을 읽었다(`routines/routineService.ts`, `routines/routineStore.ts`가 검사 목록에 있음). 붙잡은 모든 로그 줄에 `표식출석-7c7c`·`marker-7c7c`가 없다. `grep -rnE "(log|logger)\.(info|warn|error|debug)\(" server/src/routines server/src/http/app.ts | grep -E "title|openUrl|schedule"` 출력이 없다
- 시험: `server/src/architecture.test.ts` — "routines module stays out of providers, brain, services and places", "http layer does not know the concrete routine store", "no any for routine data"; `routines.test.ts` — "routine titles and urls never reach the logs"

## AC-009 — `/v1` 불변 (REQ-009)

- **Given** 반복 둘이 있는 앱과 반복 기능이 없는 조립(`routines` 없음)을 같은 작업 둘로 만든다
- **When** 두 앱에 `GET /v1/tasks`, `GET /v1/tasks/:id`, `POST /v1/tasks`, `POST /v1/intake`, `GET /v1/config`를 보내고 스트림 첫 메시지를 받는다
- **Then** 두 앱의 응답 본문 키 집합이 같고, 작업 객체에 `kind` 키가 없으며, `/v1/config`가 `{provider, brain, realCalls}` 그대로이고, 스냅숏 키가 `tasks, type`이다. 반복이 없는 조립에서는 `GET /v1/routines`와 `POST /v1/routines`가 404다(경로 미등록, 옛 서버와 같음). 기존 `app.test.ts`와 `createContainer`를 세 인자로 부르는 `places/placeSearch.test.ts:194`는 수정 없이 통과한다
- 시험: `routines.test.ts` — "existing /v1 answers are unchanged by routines"

## AC-010 — 다음 알림 시각 (REQ-010)

- **Given** `design.md` D4 표 열여섯 줄과 `nextOccurrences` 한 줄
- **When** `nextOccurrence(schedule, after: <서울 시각을 UTC로>)`, `nextOccurrences(..., count: 3)`
- **Then** 결과가 표의 "기대(UTC)"와 같고 결과가 UTC(`isUtc`)이며, `nextOccurrences`가 2027-02-28T00:00Z, 2027-03-31T00:00Z, 2027-04-30T00:00Z다. 같은 입력을 기기 시간대와 무관하게(시험에서 `after`를 UTC·로컬 두 꼴로 줘도) 같은 값이다
- 시험: `packages/kolbi_core/test/routines_test.dart` — "next occurrence vectors"

## AC-011 — 알림 계획 (REQ-011)

- **Given** 고정 시계, 반복 (a) `three` (b) `three`에 ④ 매월 31일 09:00, 켜짐 (c) 매주 6요일 반복 10개 (d) 매주 7요일 반복 하나 (e) 반복 11개(옛 서버라 가정, 매주 6요일)
- **When** `alarmPlanFor`를 부른다
- **Then** (a) 요청 4개: ① `daily 21:00` 1개, ② `weekly` 월·수·금 3개, ③(멈춤) 없음, `id`가 1~4, `payload`가 `{"routineId": "<①>", "openUrl": "https://m.example.com/attend"}` 꼴 (b) 위에 ④의 `once` 2개(2026-11-30T00:00Z, 2026-12-31T00:00Z) (c) 60개 (d) `daily` 1개 (e) 60개이고 남은 것은 다음 시각이 이른 순. 같은 입력으로 두 번 부르면 결과가 같다
- 시험: `routines_test.dart` — "alarm plan from routines"

## AC-012 — 잠금 화면 문구 (REQ-012)

- **Given** `design.md` D6 표 아홉 줄과 고정 입력 스무 줄(전화번호 `010-1234-5678`·`02 555 0142`·`+82 10 1234 5678`, 금액 `5만원`·`30,000원`·`₩12,000`·`1억 원`, 회원번호 `1234 5678`, 짧은 숫자 `9시`·`3일`, 숫자 없는 `.원` 꼴 `확인.원두` 섞음)
- **When** `reminderTextFor`를 부른다
- **Then** 아홉 줄은 표와 같다(`확인.원두`는 그대로 남고, `+82 10 1234 5678 출석`은 `+`까지 지워져 `출석 시간이에요`). 스무 줄 모두 `title + body`에 정규식 `\d{2,4}[-. ]?\d{3,4}[-. ]?\d{4}`와 `\d[\d,]*\s*(만|천|억)?\s*원`과 `₩`와 `\+\d`가 맞지 않고, `body`는 늘 `눌러서 바로 열고, 처리는 직접 해 주세요.`이며, `title`은 `시간이에요`로 끝난다. `alarmPlanFor`가 만든 요청의 `text`에도 같은 검사가 통과하고 `openUrl` 글자가 없다
- 시험: `routines_test.dart` — "reminder text keeps amounts and numbers off the lock screen"

## AC-013 — 해석과 옛 앱 호환 (REQ-013)

- **Given** 반복 JSON (1) 정상 (2) `freq: "yearly"` (3) `weekdays: ["x"]` (4) 모르는 칸, 그리고 이벤트 `{type: "routine.updated", routine: …}`, `{type: "routine.deleted", routineId: "r1"}`, `{type: "task.updated", task: …}`
- **When** `Routine.tryFromJson`, `RoutinesRepository.parseEvent`, 기존 `CallsRepository.parseEvent`를 부른다
- **Then** (1) 값 (2)(3) `null`(예외 없음), 목록 해석은 그 항목만 건너뜀 (4) 무시. `RoutinesRepository.parseEvent`는 반복 둘을 `RoutineUpdated`·`RoutineDeleted`로, `task.updated`를 `null`로 준다. `CallsRepository.parseEvent`는 반복 이벤트 둘에 `null`이다(이 파일은 바뀌지 않음, 공통 검증의 diff로 확인)
- 시험: `routines_test.dart` — "routine json and events", "old clients ignore routine events"

## AC-014 — 작업 종류 `reminder` (REQ-014)

- **Given** 셸의 등록부, `kind: "reminder"`인 작업 하나와 `kind: "web"`인 작업 하나
- **When** 업무 탭을 연다
- **Then** 등록부의 `ids`가 `[call, reminder]`이고, `reminder` 작업은 `Key('kind-reminder-row')` 행(종 아이콘 `Icons.notifications_outlined`, 이름)으로, `web` 작업은 지금처럼 "이 앱에서 아직 볼 수 없는 작업이에요"로 보인다. `groupTasks(...).routines`는 빈 목록 그대로다
- 시험: `kolbi_core` `routines_test.dart` — "reminder kind descriptor", `app/test/routines_test.dart` — "reminder tasks get their own row"

## AC-015 — 업무 탭 "반복" 묶음 (REQ-015)

- **Given** 작업 "섞음"(`mixedTasks`)과 반복 (1) `three` (2) 빈 목록 (3) 404 (4) 502 오류 (5) `hold` (6) 작업 없음 + `three` (7) 작업 없음 + 빈 목록
- **When** 업무 탭을 연다
- **Then** (1) `Key('tasks-group-routines')` 아래에 카드 셋이 ①, ②, ③ 순(다음 시각: ① 오늘 21:00 < ② 내일 07:30, ③ 멈춤 뒤)이고 ① 카드에 "○○앱 출석", "매일 오후 9:00", "켜짐", ② 카드에 "매주 월·수·금 오전 7:30", ③에 "매월 25일 오전 9:00"과 "일시정지"가 있으며, [반복 알림 만들기](`OutlinedButton`)가 있다. ① 카드의 의미 라벨이 "○○앱 출석 알림, 매일 오후 9:00, 켜짐"을 담는다 (2) "반복할 일을 만들면 여기에 모여요"와 [반복 알림 만들기] (3)(4)(5) "반복할 일을 만들면 여기에 모여요"만 있고 [반복 알림 만들기]가 없다 (6) "아직 맡긴 일이 없어요" 대신 반복 묶음과 카드 셋 (7) "아직 맡긴 일이 없어요" 그대로. (1)(2)(3)(4)(5) 모두 승인 요청·진행 중 묶음의 순서와 내용은 지금과 같다
- 시험: `app/test/routines_test.dart` — "the tasks tab lists routines"; `packages/kolbi_core/test/routines_test.dart` — "schedule label vectors"(`design.md` D6.1 표 아홉 줄이 그대로 나옴)

## AC-016 — 반복 설정 시트 H06 (REQ-016)

- **Given** 업무 탭, 반복 빈 목록, 예약기 권한 허용됨
- **When** (1) [반복 알림 만들기] (2) 제목 "○○앱 출석", 매일, 시각 21:00, 여는 곳 `https://m.example.com/attend` 뒤 [저장] (3) 새로 띄워 매주를 고르고 요일 없이 [저장] (4) 매월 31일을 고름 (5) 여는 곳 `javascript:alert(1)`, 이어서 `telprompt:112` (5a) 여는 곳 칸에 공백만 넣고 저장 (6) 저장 응답 `hold` (7) 저장 응답 409 (8) 저장 응답 502
- **Then** (1) 시트에 제목 칸, 반복 칩 셋(매일 선택), 시각 "오전 9:00", 여는 곳 칸, L0 안내 "알림을 드리고, 처리는 직접 해 주세요. 누르면 콜비의 반복 화면이 열려요.", [저장](`FilledButton` 하나)이 위에서 아래 순 (2) 저장소가 받은 입력이 `{title: "○○앱 출석", schedule: {freq: daily, time: "21:00"}, openUrl: "https://m.example.com/attend"}`, 시트가 닫히고 "업무의 반복에 넣었어요", 묶음에 카드 하나. 여는 곳을 적은 뒤 L0 둘째 문장은 "누르면 정한 곳을 바로 열어요." (3) [저장] 비활성 또는 "요일을 하나 이상 골라 주세요"이고 저장소 호출 0 (4) "짧은 달은 마지막 날에 알려 드려요" (5) 두 경우 모두 "이 주소는 열 수 없어요", 저장소 호출 0 (5a) 저장소가 받은 `openUrl`이 `null`이고 L0 둘째 문장은 "누르면 콜비의 반복 화면이 열려요." (6) 저장 중 [저장] 비활성 (7) "반복 알림은 10개까지 만들 수 있어요", 시트 유지 (8) "저장하지 못했어요. 잠시 뒤 다시 시도해 주세요", 시트 유지
- 시험: `routines_test.dart` — "routine sheet saves a reminder"

## AC-017 — 비서의 알림 부탁 (REQ-017)

- **Given** `design.md` D10 예시 표 열여섯 줄, 앱은 프로필 없음(1)과 있음(2), 가짜 접수 저장소는 호출을 기록
- **When** `reminderDraftFor`를 부르고, 비서 글로 입력 모드에서 "○○앱 출석체크 매일 밤 9시에 알려 줘"와 "매달 25일에 관리사무소에 전화해서 관리비 물어봐 줘"를 보낸다
- **Then** 함수 결과가 표와 같다. 앱에서 첫 문장은 (1)(2) 모두 설정 화면 없이 H06이 비서 위에 열리고 제목 칸이 "○○앱 출석체크", 매일, "오후 9:00"이며 `FakeCallsRepository`의 접수 호출 수가 0이다. 시트를 닫으면 비서에 문장이 그대로 있다. 둘째 문장은 지금 흐름(프로필 없음이면 설정, 있으면 접수 호출 1)을 탄다
- 시험: `packages/kolbi_core/test/reminder_intent_test.dart` — "reminder request vectors", `routines_test.dart` — "the assistant opens the routine sheet for reminder requests"

## AC-018 — 반복 상세 T07 (REQ-018)

- **Given** 반복 `three`, 고정 시계
- **When** (1) ① 카드를 누름 (2) 스위치를 끔 (3) 다시 켬 (4) 멈추기가 502로 실패 (5) [반복 작업 지우기] → [지우기] (6) 지워진 id로 `/routines/<id>`를 엶 (7) [시각 바꾸기]로 22:00 저장
- **Then** (1) 현재 위치 `/routines/<①>`, "매일 오후 9:00", 스위치 켜짐(라벨 "○○앱 출석 알림, 켜짐"), "다음 알림 오늘 오후 9:00", 여는 곳 "m.example.com", 버튼 넷이 위에서 아래 순. 뒤로 가면 업무 탭 (2) 저장소 `pause` 호출 1, "일시정지 중이에요" (3) `resume` 1, "다음 알림 오늘 오후 9:00" (4) 스위치가 켜짐으로 돌아가고 스낵바 (5) 확인 시트 "이 반복 알림을 지울까요? 지우면 되돌릴 수 없어요." 뒤 `delete` 1, 업무 탭으로 돌아가 카드 둘 (6) "이 반복 알림은 지워졌어요" (7) 저장소 고치기 입력의 `schedule.time`이 `22:00`, "다음 알림 오늘 오후 10:00"
- 시험: `routines_test.dart` — "routine detail pauses, edits and deletes"

## AC-019 — 맞추기: 멈춤·삭제는 예약을 남기지 않음 (REQ-019)

- **Given** 반복 `three`, 권한 허용, `FakeNotificationScheduler`
- **When** (1) 반복 컨트롤러가 처음 목록을 받음 (2) ① 멈춤 (3) ② 지움 (4) 실시간으로 `routine.updated`(③ 다시 켜짐, `version` 올라감) (5) 실시간으로 `routine.deleted`(①) (6) 낮은 `version`의 `routine.updated`가 늦게 옴 (7) 실시간 채널이 끊겼다 다시 이어지고 서버 목록이 바뀌어 있음
- **Then** 매번 `replaceAllCalls`가 하나씩 늘고 `pending`이 그 순간의 `alarmPlanFor(목록, now)`와 같다. 특히 (2) 뒤 `pending`에 `routineId == ①`인 요청이 없다 (3) 뒤 ②의 요청이 없다 (5) 뒤 ①이 없다 (6) 값과 `pending`이 바뀌지 않는다 (7) `GET /v1/routines` 호출이 하나 늘고 `pending`이 새 목록 기준. 플랫폼 예약기는 `AndroidScheduleMode.inexactAllowWhileIdle`을 쓴다(소스 글자 검사)
- 시험: `routines_test.dart` — "notifications follow the server list", `architecture_test.dart` — "scheduling stays inexact"

## AC-020 — 알림 권한 (REQ-020)

- **Given** 앱 값 `routines.notificationAsked`(`SharedPreferences` 대역)와 가짜 OS 상태의 조합: (1) 앱 값 없음 + `disabled`, `request` 뒤 `enabled` (2) 앱 값 없음 + `disabled`, `request` 뒤 `disabled` (3) 앱 값 `true` + `disabled` (4) 앱 값 없음 + `enabled`(Android 12 이하나 이미 허용과 같음)
- **When** H06에서 저장한다(서버 저장 성공)
- **Then** (1) 저장 성공 뒤 사전 안내 "정한 시각에 알려 드리려면 알림 허용이 필요해요. 알림에는 제목만 보이고 금액이나 번호는 보이지 않아요."와 [계속]이 나오고, [계속] 전 `request` 0·앱 값 없음, 뒤 `request` 1·앱 값 `true`, 그 뒤 `replaceAllCalls` 1 (2) [계속] 뒤 앱 값 `true`, 반복은 저장되어 있고 업무 탭 묶음 위에 "알림이 꺼져 있어 알려 드릴 수 없어요. 설정에서 콜비 알림을 켜 주세요.", 두 번째 저장에서 사전 안내가 다시 나오지 않고 `request`가 1 그대로 (3) 사전 안내 없이 같은 안내 줄, `request` 0 (4) 사전 안내 없이 바로 맞추기(`replaceAllCalls` 1), `request` 0, 앱 값은 바뀌지 않음. (2) 뒤 가짜 OS 상태를 `enabled`로 바꾸고 T07을 열면 안내 줄이 사라지고 `replaceAllCalls`가 하나 는다. `app/lib`에 `package:permission_handler` import가 `features/assistant/speech/` 밖에 없다(기존 구조 시험 `architecture_test.dart:190-206`이 그대로 통과)
- 시험: `routines_test.dart` — "notification permission is asked with a purpose first"

## AC-021 — 알림을 누르면 (REQ-021)

- **Given** 반복 `three`, `FakeUrlOpener`
- **When** `emitTap` (1) ① 페이로드 (2) ② 페이로드(주소 없음) (3) ③ 페이로드(멈춤) (4) 지워진 id 페이로드 (5) ①인데 `FakeUrlOpener.result = false` (6) 목록의 ① 주소가 `javascript:alert(1)`로 바뀐 경우(손으로 고친 파일 가정) (7) 앱이 알림으로 켜짐(`launchPayload` = ①), 목록 응답 `hold` 3초 (8) 앱이 알림으로 켜짐(`launchPayload` = ③, 멈춘 반복), 목록 응답 502 (9) 앱이 알림으로 켜짐(`launchPayload` = ①), 목록 응답 지연 1초
- **Then** (1) `opened`가 `["https://m.example.com/attend"]`, 화면 이동 없음 (2) `opened` 빔, T07(②) (3) `opened` 빔, T07(③), `replaceAllCalls` 하나 늘어남 (4) "이 반복 알림은 지워졌어요" (5) T07(①)과 스낵바 "정한 곳을 열지 못했어요" (6) `opened` 빔, T07(①) (7) 2초가 지나도 `opened` 빔, 현재 위치 `/routines/<①>`. 목록이 온 뒤 T07에 ①의 일정과 여는 곳이 보이고, 그 뒤에도 `opened`는 빔(목록이 늦게 와도 자동으로 열지 않음) (8) `opened` 빔, 현재 위치 `/routines/<③>` (9) 목록이 온 직후 `opened`가 `["https://m.example.com/attend"]`(목록의 주소), 화면 이동 없음
- 시험: `routines_test.dart` — "tapping a reminder opens its target"

## AC-022 — 알림을 못 받는 기기 (REQ-022)

- **Given** `FakeNotificationScheduler.supported = false`(웹·플러그인 없음과 같은 상태)
- **When** H06을 열고 저장하고, T07을 열고 멈추고 지운다
- **Then** H06·T07에 "이 기기에서는 알림을 받을 수 없어요. 휴대폰 앱에서 받을 수 있어요."가 있고, 저장·멈춤·지우기 호출이 각각 1이며, 사전 안내가 나오지 않고, `tester.takeException()`이 `null`이다. 플랫폼 예약기 소스는 `kIsWeb`과 `MissingPluginException`을 다룬다(소스 글자 검사)
- 시험: `routines_test.dart` — "devices without local notifications still manage routines", `architecture_test.dart` — "notification packages stay behind the routines ports"

## AC-023 — 패키지 경계와 플랫폼 선언 (REQ-023)

- **Given** 이 SPEC의 변경 뒤
- **When** 구조 시험을 실행하고 플랫폼 파일을 읽는다
- **Then** `package:flutter_local_notifications`·`package:timezone` import가 `lib/features/routines/alarms/platform_notification_scheduler.dart` 하나에만, `package:url_launcher` import가 `lib/features/routines/alarms/platform_url_opener.dart` 하나에만 있고, `packages/kolbi_core/lib`·`packages/kolbi_ui/lib`에는 없다(검사 목록이 비어 있지 않음을 함께 단언). `AndroidManifest.xml`에 `android.permission.RECEIVE_BOOT_COMPLETED`, `ScheduledNotificationReceiver`, `ScheduledNotificationBootReceiver`가 있고 `SCHEDULE_EXACT_ALARM`·`USE_EXACT_ALARM`이 없다. 기존 마이크·위치 선언 검사는 그대로 통과한다. `app/build.gradle.kts`에 `isCoreLibraryDesugaringEnabled = true`가 있다. 위젯 시험 파일 어디에도 `package:flutter_local_notifications`·`package:url_launcher` import가 없다
- 시험: `architecture_test.dart` — "notification packages stay behind the routines ports", "platform files declare boot rescheduling without exact alarms"

## AC-024 — 접근성과 기존 시험 (REQ-024, REQ-009의 D-2)

- **Given** H06(매주 선택), T07(①), 업무 탭(반복 `three`), 알림 사전 안내
- **When** 네 지침을 검사하고 360×640·`TextScaler.linear(2.0)`으로 띄운 뒤, 전체 회귀와 변경 범위 명령을 실행한다
- **Then** 지침 검사가 모두 통과하고 넘침 오류가 없으며, 반복 칩이 단일 선택 그룹(선택된 칩 하나가 `isSelected`, 나머지 `isSelected: false`, 셋이 `isInMutuallyExclusiveGroup`)으로, 요일 칩이 각각 선택 상태를 읽고, 각 화면의 `FilledButton`은 하나 이하이며, 큰 글자에서 [저장]을 `ensureVisible` 뒤 누를 수 있다. 서버·앱·`kolbi_core` 시험 수가 기준선보다 줄지 않고, 공통 검증의 첫 `git diff --stat`이 비어 있으며, 기존 시험에서 바뀐 곳은 아래 표뿐이다:

  | 파일 | 블록 | 바뀌는 내용 |
  |---|---|---|
  | `server/src/architecture.test.ts` | 파일 끝(`7ba82e1`의 `:131` 뒤) | 더하기만: AC-008 시험 셋 |
  | `app/test/architecture_test.dart` | 파일 끝(`:269` 앞의 `main` 안) | 더하기만: AC-019·AC-022·AC-023 시험 |

  `app/test/support/shell_support.dart`를 포함해 그 밖의 기존 시험·시험 지원 파일은 바뀌지 않는다.

  다음 기존 시험은 바꾸지 않고 통과해야 한다(이 SPEC과 닿는 곳, `research.md` R5): `app/test/inbox_test.dart` 전체(특히 "tasks tab groups approvals, ongoing and routines" `:69-152`의 `'반복할 일을 만들면 여기에 모여요'` `:136`, "empty and error states"), `packages/kolbi_core/test/task_groups_test.dart:45-49`(`groups.routines` 빔), `packages/kolbi_core/test/task_kind_test.dart`, `app/test/shell_test.dart`(탭·경로·배지), `app/test/assistant_test.dart`·`intake_flow_test.dart`·`places_test.dart`(비서 흐름. 계획 단계 `grep -rn "알려\|알림" app/test/*.dart` 결과, 비서에 보내는 문장 가운데 알림 말과 반복 말을 함께 가진 것은 없음 — 나온 줄은 화면 문구 단언 `plan_card_test.dart:142,153,154`, `places_test.dart:647,660,681,728`, 메뉴 글자 `shell_test.dart:426`, 고지 문장 `trust_notice_test.dart:41`뿐이라 `reminderDraftFor` 분기를 타지 않음), `app/test/accessibility_test.dart`, `server/src/http/app.test.ts`(스트림 `:331-354`, `/v1/config` `:455-490`, 접수 키 `:691-700`), `server/src/store/taskStore.test.ts`, `server/src/shutdown*.test.ts`.

  표 밖에서 깨지는 블록이 있으면 고치기 전에 소유자 확인을 받아 이 표에 더한다
- 시험: `routines_test.dart` — "routine screens meet the accessibility guidelines"; 확인: 위 `git diff` 원문을 `progress.md`에 기록

## 엣지 케이스

- 시트를 연 채 저장 응답 전에 닫음: 늦게 온 응답이 와도 예외가 없고, 목록에는 서버 이벤트로 반영된다.
- 같은 제목의 반복 둘: `id`로 구별해 둘 다 보이고 각각 예약된다.
- 앱이 백그라운드인 동안 다른 기기에서 반복을 바꿈: 이벤트를 놓쳐도 다시 이어질 때 목록을 읽어 맞춘다.
- 기기 시간대가 한국이 아님: 알림은 한국 시각에 울리고, T07 "다음 알림"은 한국 시각으로 보인다(OD-6). 순수 함수는 서울 기준이지만, iOS 반복 알림(`matchDateTimeComponents`)이 기기 시간대를 바꿔도 서울 시각에 울리는지는 M6에서 확인한다.
- 요일 칩 7개를 모두 고름: 저장은 매주 7요일이고 예약은 매일 하나(D5).
- 기기 언어가 영어여도 문구는 한국어다(03 F-SET-04).

## 잔여 위험

- Android 부정확 알람은 정한 시각보다 늦게 올 수 있다(OD-2). 실기기에서 몇 분 늦는지는 확인하지 않았다.
- 제조사 절전 정책이 예약 알림을 막을 수 있다(R1.1).
- 29~31일 반복은 다음 두 회차만 예약되므로 앱을 두 달 넘게 열지 않으면 그 뒤 회차가 빠질 수 있다.
- 앱이 꺼진 동안 다른 기기에서 지운 반복이 한 번 더 울릴 수 있다(누르면 열지 않음).
- 비서의 알림 부탁 판단은 고정 낱말 규칙이라 낯선 말투를 놓칠 수 있다. 업무 탭에서 직접 만들 수 있다(OD-3).
- `launchUrl`이 설치 안 된 앱 주소에 어떻게 답하는지는 실기기에서만 확인할 수 있다(R7).
- SwiftPM·UIScene 앱에서의 플러그인 동작은 M6 빌드와 소유자 실기기 확인에 기댄다.
- 알림으로 앱을 켰을 때 반복 목록이 2초 안에 오지 않으면 주소를 열지 않고 T07만 연다(REQ-021). 망이 느리면 사용자가 한 번 더 눌러야 할 수 있다.
- 여는 주소 규칙은 서버(WHATWG `new URL`)와 앱(Dart `Uri`)이 다른 해석기를 쓴다. 글자 검사를 먼저 하고 공유 표로 고정했지만, 표에 없는 특이한 입력에서 두 판정이 갈릴 수 있다. 갈리면 둘 다 거절 쪽이 되도록 표에 줄을 더한다.
- 거절 목록 밖의 낯선 OS scheme이 앞으로 생기면 앱 주소로 허용된다. 새 scheme이 알려지면 목록에 더한다.
- 브라우저 앱 주소(예: `googlechrome://`)는 앱 주소로 허용되므로, `http` 거절을 돌아 평문 http 사이트가 열릴 수 있다. 막을지는 소유자가 정한다.
- `ROUTINES_FILE`과 `DATA_FILE`의 같은 경로 검사는 `path.resolve` 비교라 심볼릭 링크로 같은 파일을 가리키는 경우는 막지 못한다.
- Android `cancelAll`이 떠 있는 알림도 지운다면 M6에서 id별 `cancel`로 바꾼다. 바꾸기 전 빌드에서는 시작 맞추기가 아직 누르지 않은 알림을 지울 수 있다.
- (sync 주석 2026-11-29) 위 `cancelAll` 항목은 M6에서 정리됐다. 소스 확인 결과 `cancelAll()`과 id별 `cancel(id)`가 모두 이미 떠 있는 알림까지 지우므로, `replaceAll`은 예약만 지우는 `cancelAllPendingNotifications()` 뒤 계획 전부 걸기로 구현했다(`progress.md` §E.2 M6 첫 작업 (4)). 떠 있는 알림은 맞추기가 건드리지 않는다.
- (sync 주석 2026-11-29) Android debug 빌드(`flutter build apk --debug`)는 이 SPEC 전부터 있던 `permission_handler_android`가 `compileSdk` 37을 요구해 실패한다(설치된 SDK는 35·36). 새 패키지 셋은 원인이 아니고 `pubspec.lock`에서 그 패키지의 판은 `main`과 같다. 그래서 이 SPEC의 Android 쪽(재부팅 수신기·디슈가링·부정확 알람)은 빌드로 확인하지 못했다. SDK 37 설치와 `permission_handler` 판 조정 가운데 고르는 일은 소유자 결정으로 남는다.
- (sync 주석 2026-11-29) UIScene 앱에서 앞에서 누름·알림으로 켜짐, iOS 기기 시간대가 서울이 아닐 때의 반복 시각은 소스로만 확인했다(`progress.md` §E.2 M6 첫 작업 (3)·(5)). 실기기 확인으로 남는다.
- (sync 주석 2026-11-29) 서버 `routines/` 모듈의 커버리지는 재지 못했다(vitest 커버리지 공급자 없음). 앱 반복 기능은 82.4%(플랫폼 어댑터 둘을 빼면 94.8%), `kolbi_core` 반복 파일은 98.7%다.
- (sync 주석 2026-11-29) 연습 모드(휴리스틱 두뇌)에서 비서 계획 문장이 요청한 시각 없이 "요청한 날짜와 시간에"로만 나온다(소유자 화면 검토). 이 SPEC의 범위 밖이며 연습 모드에만 해당한다. 실제 통화는 목표 문장을 받는 OpenAI 두뇌가 계획을 쓰므로 소유자가 고치지 않기로 했다.

## 완료 정의 (Definition of Done)

- [ ] AC-001 ~ AC-024 모두 PASS, 명령 원문과 출력이 `progress.md` §E.2에 있음
- [ ] RED 원문이 `.moai/state/verify/SPEC-ROUTINE-001/red/`에 있음(M1~M5)
- [ ] 의도한 기존 시험 변경은 AC-024 표의 행뿐이고, 공통 검증의 첫 `git diff --stat`이 비어 있음
- [ ] M4 첫 작업 기록(반복 컨트롤러·공급자를 붙인 상태에서 기존 위젯 시험 전체가 통과하고, 반복 목록 읽기 실패가 문장 유지·남은 타이머 없음·재시도 타이머 없음으로 끝남)
- [ ] M6 첫 작업 기록(판·라이선스·SwiftPM 매니페스트·최소 iOS·`compileSdk`, AGP 9.3.1 위 `flutter build apk --debug` 결과, UIScene 앱에서 누름·시작 누름 확인 결과, `cancelAll`이 떠 있는 알림을 지우는지와 고른 지우기 방식, 권한 확인 API 이름), 권한 선언 diff, 도구가 갱신한 iOS SwiftPM 파일 diff
- [ ] 개발 서버가 실제 통화를 하지 않는지 run 시작 전 소유자와 확인한 기록(D-11), `server/.env`를 읽지 않음
- [ ] 소유자 확인 1건: 실기기(Android 또는 iOS 한 대)에서 매일 반복을 2분 뒤로 만들어 알림이 오고, 잠금 화면 글이 "{제목} 시간이에요"이며, 누르면 정한 https 주소가 열림. 멈춘 뒤 다음 회차가 오지 않음. Android면 몇 분 늦었는지 기록
- [ ] 서식은 변경 파일에만 적용
- [ ] sync-phase 문서 항목(`plan.md` §G)이 manager-docs에 넘겨짐

sync 주석(2026-11-29, 본문 기준은 바꾸지 않음):

- run 결과 AC-001 ~ AC-024 모두 PASS(`progress.md` §E.2 AC 표, §E.3). AC-005는 빚 있는 PASS다. (1)의 "조립해서"는 `createContainer`·`buildApp` 전체가 아니라 `loadConfig` → `JsonFileRoutineStore.open(config.routinesFile)` → `RoutineService`로 시험했고, 실제 기동 경로는 M3의 격리 서버 1회 실행(`CALL_PROVIDER=simulated`, 임시 `DATA_FILE`, 포트 18791)으로 확인했다.
- RED 원문은 M1~M7 모두 있다(`red/{m1_core,m2_server,m3_server,m4_app,m5_app,m5_app2,m6_app,m7_app}_red.txt`). AC-019 (1)~(3)과 `kolbi_core` 값 객체 시험은 test-after다.
- 기존 시험 변경은 AC-024 표의 두 행(`app/test/architecture_test.dart` +77, `server/src/architecture.test.ts` +53, 더하기만)뿐이다.
- 남은 소유자 확인: 실기기 알림 1건(잠금 화면 글, https 열기, 멈춘 뒤 안 옴, Android 지연), Android 빌드(SDK 37 또는 `permission_handler` 판), UIScene 누름·시작 누름, iOS 기기 시간대. 상태는 `progress.md` §E.4 `owner_checks_pending`에 있다.
