# Sync 감사 보고서 — SPEC-ROUTINE-001 (1차)

- 감사 대상: 워크트리 `/Users/jason/Documents/Jason-Danmuzi/wt-routine-001`, 브랜치 `feat/SPEC-ROUTINE-001`, HEAD `e8d8eeb`(sync 커밋). 코드 기준선 `7ba82e1`(origin/main), 계획 커밋 `bb081a8`, 마지막 구현 커밋 `36d8f33`
- 등급: 24 REQ / 24 AC, spec `version: "0.1.3"`, `status: implemented`. 변경 73개 파일, +8083/−92
- 형식: 선례 `SPEC-PLACE-001-audit-1.md`와 같은 네 차원(Functionality 40%, Security 25%, Craft 20%, Consistency 15%). 필수 통과 차원은 Functionality와 Security. 집계는 비가중 조화 평균이고, 참고로 가중 조화 평균도 적는다.
- 감사 방식: 읽기 전용. 아래 명령은 이번 감사에서 HEAD `e8d8eeb` 트리에 직접 실행했다. `server/.env`는 읽지 않았고 `npm run dev`/`npm start`는 실행하지 않았다(D-11). 서버 프로세스는 띄우지 않았다(경로 실험은 `buildApp` + `app.inject`로 메모리 안에서만 함). 소유자의 검토 서버(8797)와 웹 서버(8790)는 건드리지 않았다. 실험 스크립트와 임시 파일은 모두 세션 scratchpad에 두었다(`kolbi_core`를 path 의존으로 가져오는 별도 패키지). 저장소에 쓴 파일은 이 보고서 하나다(`git status` 깨끗함 확인, `app/coverage/`는 무시 대상).
- 상태: 완료

## 1. 판정 요약

| 차원 | 점수 | 판정 | 근거 요약 |
|------|------|------|-----------|
| Functionality (40%) | 90 | PASS | 명령을 모두 다시 실행했고 기대 결과가 나왔다(서버 469, 앱 +178, kolbi_core +46, kolbi_ui +72, 루트 +2, typecheck 0, 분석은 기준선 info 1건뿐). AC 24개 모두 이름이 맞는 시험에 연결되고 본문이 Then 조건을 확인한다. 서버와 `kolbi_core`의 여는 주소 표 30입력(29줄)과 거절 목록 44개가 프로그램 비교에서 똑같았다. 감점: 맞추기(`replaceAll`)가 직렬화되지 않아 두 맞추기가 겹치면 지운·멈춘 반복의 예약이 남을 수 있다(S1). 표 밖 입력 4개에서 두 구현 판정이 갈린다(서버가 더 엄격, S3) |
| Security (25%) | 88 | PASS | 반복 제목·주소가 로그·오류 응답에 나오지 않는다(직접 실험: 거절 72건, 응답 본문 반향 0, 붙잡은 로그 224줄에 표식 0). 권한은 `RECEIVE_BOOT_COMPLETED`만 더했고 정확한 알람 권한 없음. 판은 정확히 고정(OD-1). diff에 비밀 없음. Critical/High 없음. 감점: 잠금 화면 가리기가 전각 숫자 전화번호, 쉼표로 묶은 숫자(`1,234,567`), `5만 3천원`의 `5만`을 놓친다(S2) |
| Craft (20%) | 84 | PASS | 앱 반복 화면·컨트롤러 커버리지 93~100%(`routines_controller.dart` 100%, `routine_group.dart` 100%, `routine_sheet.dart` 93.3%, `routine_detail_screen.dart` 95.1%). `@MX` 주석과 "입력을 담지 않는 오류" 설계가 일관된다. 감점: 플랫폼 어댑터 0%/25%(플러그인 없는 시험 환경 한계), 서버 `routines/` 커버리지 측정 불가(공급자 없음), S1의 겹침 방어 없음 |
| Consistency (15%) | 90 | PASS | 기존 시험 변경이 AC-024 표의 두 행(더하기만, 빼기 0)뿐이다. 보호 경로 diff 빈 출력. `shell_support.dart`·`fakes.dart` 무변경. 구조 규칙(기능 간 import 없음, `permission_handler`는 speech만, 알림·`timezone`·`url_launcher`는 어댑터 파일 하나씩, `kolbi_core` 새 의존 없음) 통과. 동기화 문서의 경로·함수·동작 서술이 코드와 맞고, EPIC의 MODULE·DESIGN·SHELL `completed` 정정이 각 spec frontmatter와 일치한다. 감점: `progress.md` §E.3 YAML 키 중복과 낡은 `spec_version`(S4) |
| **조화 평균** | **87.9** (가중 88.2) | | |

**최종 판정: PASS-with-debt.** 두 필수 차원 모두 통과했고 반드시 고칠 결함은 없다. 빚: AC-005(조립 전체 시험 없음, run이 기록함), 실기기 확인 대기(알림 울림·잠금 화면·UIScene 누름·Android 빌드), 아래 S1~S4.

## 2. 기준 측정 (이번 감사, HEAD `e8d8eeb`)

```
$ npm --prefix server test
 Test Files  23 passed (23)
      Tests  469 passed (469)
EXIT 0

$ npm --prefix server run typecheck
> tsc -p tsconfig.json --noEmit
EXIT 0

$ cd packages/kolbi_core && dart test
00:00 +46: All tests passed!
$ dart analyze
No issues found!

$ cd packages/kolbi_ui && flutter --suppress-analytics test
00:01 +72: All tests passed!

$ dart test            (저장소 루트)
00:00 +2: All tests passed!

$ cd app && flutter --suppress-analytics test --coverage
00:22 +178: All tests passed!

$ cd app && flutter --suppress-analytics analyze
   info • Use the null-aware marker '?' rather than a null check via an 'if'. Try using '?' • test/support/fakes.dart:54:5 • use_null_aware_elements
1 issue found.        (기준선 info 1건뿐. exit 1은 이 info 때문)
```

기준선(서버 449, 앱 +165, kolbi_core +33)보다 줄어든 수가 없고, `progress.md` §E.2의 수와 같다.

커버리지(앱 `coverage/lcov.info`, 이번 실행):

| 파일 | 줄 |
|---|---|
| `features/routines/routines_controller.dart` | 87/87 100% |
| `features/routines/routine_group.dart` | 50/50 100% |
| `features/routines/notification_consent_sheet.dart` | 51/51 100% |
| `features/routines/routine_detail_screen.dart` | 116/122 95.1% |
| `features/routines/routine_sheet.dart` | 152/163 93.3% |
| `shell/routine_feed.dart` | 40/50 80.0% |
| `shell/kind_registration.dart` | 42/47 89.4% |
| `features/inbox/inbox_screen.dart` | 70/72 97.2% |
| `features/assistant/assistant_screen.dart` | 180/183 98.4% |
| `features/routines/alarms/platform_notification_scheduler.dart` | 0/76 0% (플러그인 필요) |
| `features/routines/alarms/platform_url_opener.dart` | 1/4 25% (플러그인 필요) |

## 3. Functionality — 90, PASS

### 3.1 AC → 증거 (직접 본 것)

| AC | 시험 | 이번 감사에서 확인한 것 |
|---|---|---|
| AC-001 | routineService.test "routine input is validated and normalized" | `schemas.ts`의 `RoutineTitle`(다듬은 뒤 1~40 코드 포인트), `time` 정규식, `tz: z.literal("Asia/Seoul").default`, 다른 `freq`의 칸 버림, 요일 정렬·중복 제거 |
| AC-002 | routines.test "routine routes follow the documented contract" | `app.ts`는 `deps.routines`가 있을 때만 여섯 경로 등록, `GET`·`POST`·`DELETE`뿐. `RoutineParams`는 uuid. 빈 patch는 `refine`으로 400 |
| AC-003 | "version moves only on real changes" | `change()`가 `edit`이 `undefined`면 같은 값을 돌려주고 판·이벤트 없음 |
| AC-004 | "routine changes reach the stream without touching the snapshot" | 이벤트는 `commit()` 성공 뒤에만 `publish`. 스냅숏 코드 무변경 |
| AC-005 | routineStore.test 넷, routines.test "a failed write…", routineService.test "mutations run one at a time" | 임시 파일 + `rename`, 실패하면 메모리 교체 전 예외(500), 사슬은 `run.catch(() => {})`로 끊기지 않음. `loadConfig`가 기본 경로까지 `resolve` 비교(`DATA_FILE=…/routines.json` 거절 포함), 메시지에 경로 없음. **빚**: (1)의 "조립해서"는 `createContainer`·`buildApp` 전체가 아니라 config → store → service로 시험(run이 기록한 대로) |
| AC-006 | openUrl.test, routines.test "disallowed open urls…", kolbi_core "open url vectors shared with the server" | 3.2 참고 |
| AC-007 | "at most ten routines", "concurrent creates cannot pass the limit", "…over http…" | 한도 검사가 `serial()` 안에 있음. `Promise.all` 둘 → 201 하나·409 하나 |
| AC-008 | architecture.test 셋, routines.test "routine titles and urls never reach the logs" | 반복 모듈의 로그 호출은 `{ skipped }`(`routineStore.ts:92`)와 `{ path, code }`(`:109`) 둘뿐. 기동 로그는 개수 `routines`만 |
| AC-009 | "existing /v1 answers are unchanged by routines" | `createContainer`의 넷째 인자는 기본값이 있어 세 인자 호출 유지. `CallTask`에 `kind` 없음 |
| AC-010 | "next occurrence vectors" | 벽시계 +09:00 계산, 매주 0~7일 여덟 날, 매월 `min(day, 말일)` |
| AC-011 | "alarm plan from routines" | 3.4 참고 |
| AC-012 | "reminder text keeps amounts and numbers off the lock screen" | 표 아홉 줄과 고정 입력 스무 줄 통과. 표 밖 입력은 4.2(S2) |
| AC-013 | "routine json and events", "old clients ignore routine events" | `calls_repository.dart` diff 빈 출력. `RoutinesRepository.parseEvent`는 반복 둘만 |
| AC-014 | kolbi_core "reminder kind descriptor", 앱 "reminder tasks get their own row" | 등록부 `[call, reminder]` |
| AC-015 | "the tasks tab lists routines", "schedule label vectors", "routine group order" | 404 → `null` → 문장만. 작업 없음 + 반복 있음이면 묶음 화면(`hasRoutinesProvider`) |
| AC-016 | "routine sheet saves a reminder" | (3)은 "요일을 하나 이상 골라 주세요" 쪽. AC가 "비활성 또는 메시지"를 둘 다 허용하므로 편차가 아니다 |
| AC-017 | reminder_intent_test "reminder request vectors", 앱 "the assistant opens the routine sheet…" | `assistant_screen.dart`의 분기가 프로필 확인·접수보다 앞 |
| AC-018 | "routine detail pauses, edits and deletes" | 실패 때 스위치 되돌림, 확인 시트 뒤 `delete` |
| AC-019 | "notifications follow the server list", architecture_test "scheduling stays inexact" | 판 병합(`_newer`), 재연결 때 `refresh()`. 겹침은 S1 |
| AC-020 | "notification permission is asked with a purpose first" | "물었음"은 `SharedPreferences` `routines.notificationAsked`, `permission_handler` 미사용 |
| AC-021 | "tapping a reminder opens its target" | 3.3 참고 |
| AC-022 | "devices without local notifications still manage routines" | 어댑터가 `kIsWeb`·`MissingPluginException`·기타 예외를 모두 삼켜 `unsupported`/무동작 |
| AC-023 | architecture_test 둘 | import 경계는 아래 3.5에서 grep으로 다시 확인 |
| AC-024 | "routine screens meet the accessibility guidelines" + diff | 3.5 참고 |

### 3.2 여는 주소 규칙 — 프로그램 비교와 적대적 입력

공유 표: `openUrl.test.ts`의 `OPEN_URL_VECTORS`와 `routines_test.dart`의 `openUrlVectors`를 정규식으로 뽑아 비교했다. 결과 `30 30 True`(2,041자 줄과 `null`↔`none` 대응 포함). 거절 목록은 시험 둘과 구현 둘 모두 44개로 같았다(`44 True`).

적대적 입력 108개를 두 구현에 같이 넣었다(scratchpad 스크립트, 서버는 `npx tsx`, 앱은 `kolbi_core` path 의존 패키지). 104개가 같은 판정이었다. 주요 결과:

- 대소문자: `HTTPS://`, `JAVASCRIPT://x`, `INTENT://x`, `TelPrompt://112`, `FILE://x`, `Market://details` → 허용은 `HTTPS://…`뿐, 나머지 거절(양쪽 같음).
- 공백·제어 문자: 앞뒤 탭·개행·`\r`·NBSP·BOM·` `은 `trim()`으로 떨어져 허용, 가운데 공백·탭(`java\tscript:`, `https:// a.com`, `https://　a.com`)은 거절. 앞의 `​`는 거절, 끝의 `​`는 허용되어 저장값에 남는다(정보).
- `javascript:` 변형: `javascript://%0aalert(1)`, `&#58;`, `&#x09;` 모두 거절.
- 사용자 정보: `https://user@host`, `https://user:pw@host`, `https://@host`, `https://a.com\@b.com` 거절. 경로·질의·조각의 `@`(`/@x`, `?u=@x`, `#@b`)는 허용(의도대로).
- 그 밖: `intent://`, `telprompt://`, `tel:`, `sms://`, `mailto://`, `itms-services://`, `shortcuts://`, `prefs://`, `wss://` 거절. 2,049자 이상과 3,000자 앱 주소 거절. 전각 `ｈttps`, `ⓗttps`, `https：//` 거절.
- 허용되는 주의 사례(정보): 키릴 문자 `https://аpple.com`, `https://.com`, `https://-a.com`, `https://a..com`, 32자 scheme, `googlechrome://`(잔여 위험에 이미 있음).
- **판정이 갈린 4개(S3)**: `https://a.com:99999/`, `https://a%20b.com`, `https://a%00.com`, `https://ex%2Fample.com`. 모두 서버가 거절하고 `kolbi_core`가 허용한다. 서버가 저장 전에 막으므로 실제 위험은 손으로 고친 파일뿐이고 방향도 안전 쪽이지만, design D7 "두 판정이 갈리지 않게"와 잔여 위험 문장("갈리면 둘 다 거절 쪽이 되도록 표에 줄을 더한다")대로 표에 넣어 앱도 거절하게 하는 것이 맞다.

반향 실험: 같은 108개 입력 뒤에 표식(`zq7mark`)을 붙여 `POST /v1/routines`로 보냈다(표식 제목 `표식출석-7c7c`, Fastify `logger: {stream}`). 결과 `{201: 10, 400: 72, 409: 26}`(유효 입력은 한도 10 이후 409), 응답 본문 반향 0건, 로그 224줄 중 표식이 든 줄은 내가 경로에 넣은 잘못된 id(`/v1/routines/zq7mark`)의 요청 로그 1줄뿐(주소·제목 아님). 형식이 틀린 JSON 본문은 `"Body is not valid JSON…"`(입력 없음), 틀린 타입은 고정 문구(`Invalid option`, `time must be HH:mm`, `openUrl: Invalid input`)였다. 오류 처리기가 `ZodError`·`RoutineError`를 `request.log.error`보다 먼저 잡는다.

### 3.3 알림 누름 — 지움·멈춤은 열지 않음, 2초 규칙 (AC-021)

`shell/routine_feed.dart` `handleReminderTap`: payload에서 `routineId`만 읽고, 주소는 늘 목록 값에 `openUrlCheck`를 다시 건다. 목록 상태가 값이 있고 로딩 중이 아니면 그 값을, 아니면 `routinesControllerProvider.future.timeout(2s)`를 기다리며, 실패·시간 초과·오류(502)면 `null` → T07. `routine == null || !enabled || !allowed`면 열지 않는다. 열기 예외·`false`면 T07과 스낵바. 시험 (7)은 1.5초에 아직 `/`, 2.1초에 `/routines/r1`, 목록이 늦게 와도 `opened` 빔을 확인하고, (9)는 payload 주소(`payload-only.example.com`)가 아니라 목록 주소가 열림을 확인한다. 옛 서버(404)는 목록 `null`이라 열지 않는다.

### 3.4 알림 계획과 다음 시각

`alarmPlanFor`: 켜진 반복만, 매주 7요일은 `daily` 하나, 29~31일은 `once` 둘. 60개 초과는 ① 첫 울림 ② `createdAt` ③ `id` ④ 반복 안 순서로 정렬해 자른 뒤, 생성 순으로 다시 정렬해 id 1부터 매긴다(D5 규칙 3·4와 같음). 시험 (c) 60개, (e) 11개 → 60개·이른 순, 두 번 불러 같은 결과. `nextOccurrence`는 `DateTime.utc` 정규화로 월말·연말 넘김을 처리하고 표 16줄을 UTC·로컬 두 꼴로 확인한다.

### 3.5 시험 변경 규율과 구조 규칙 (AC-024, AC-023)

- `git diff --stat 7ba82e1..HEAD -- server/src/store server/src/shutdown.ts server/src/services server/src/brain server/src/domain server/src/providers server/src/places packages/kolbi_ui packages/kolbi_core/lib/src/data/calls_repository.dart packages/kolbi_core/lib/src/tasks packages/kolbi_core/lib/src/kinds/task_kind.dart` → 빈 출력.
- `git diff --stat 7ba82e1..HEAD -- app/test/ server/src/http/app.test.ts server/src/architecture.test.ts packages/kolbi_core/test/task_groups_test.dart packages/kolbi_core/test/task_kind_test.dart server/src/config.test.ts` → 기존 파일은 `app/test/architecture_test.dart | 77 ++`, `server/src/architecture.test.ts | 53 +`뿐이고 `^-` 줄 0. 나머지는 새 파일(`routines_test.dart`, `support/fake_*.dart` 셋). `shell_support.dart`·`fakes.dart` 무변경.
- import 경계(grep): `package:permission_handler`는 `features/assistant/speech/platform_speech_recognizer.dart`뿐. `flutter_local_notifications`·`package:timezone`은 `platform_notification_scheduler.dart`, `url_launcher`는 `platform_url_opener.dart`(나머지 일치는 주석·구조 시험 글자). `packages/`에는 없음. `kolbi_core`에 새 import 없음(순수 Dart 유지). 기능 간 import 0(반복 기능은 `shell/routine_feed.dart`만 거침).
- 기존 앱 코드 변경: `calls_controller.dart`는 실시간 메시지를 다시 내보내는 `liveMessagesProvider`와 구독 하나만 더했고 작업 이벤트 처리는 그대로다(구조상 더하기).

## 4. Security — 88, PASS

### 4.1 확인한 것

- 로그: 반복 모듈의 로그 호출 둘은 개수와 `{path, code}`만. `grep -rnE "(log|logger)\.(info|warn|error|debug)\(" server/src/routines server/src/http/app.ts | grep -E "title|openUrl|schedule"` → 빈 출력. 3.2 반향 실험에서 로그·본문 누출 0.
- 알림 문구: 본문 고정 문장, 제목은 가린 제목 + "시간이에요". payload에는 `openUrl`이 들어가지만 OS 알림 화면에 보이지 않고 누름 처리기는 쓰지 않는다.
- 권한: AndroidManifest에 `RECEIVE_BOOT_COMPLETED`와 `exported="false"` 수신기 둘. `SCHEDULE_EXACT_ALARM`·`USE_EXACT_ALARM` 없음. 플러그인 매니페스트(pub cache 22.3.3)가 `POST_NOTIFICATIONS`와 `VIBRATE`를 합친다. `VIBRATE`는 일반 권한이라 문제는 없지만 매니페스트 주석은 `POST_NOTIFICATIONS`만 말한다(정보). Info.plist 무변경, iOS는 `AppDelegate.swift` 위임 한 줄, 초기화 때 권한을 묻지 않음(`request*Permission: false`).
- 의존: `flutter_local_notifications: 22.3.3`, `timezone: 0.11.2`, `url_launcher: 6.3.3` 정확히 고정(OD-1). `pubspec.lock` +80/−0, 기존 판 변화 없음. 서버 새 의존 없음.
- 비밀: diff의 더한 줄에서 `sk-…`, `KakaoAK …`, 긴 키 리터럴, 개인 키, `password=`를 찾았고 0건. `.env.example`은 주석 처리한 `ROUTINES_FILE`만 더함.
- D-11: 저장 경로가 `DATA_FILE` 옆이라 임시 `DATA_FILE` 서버는 개발 서버 `data/`에 쓰지 않는다(`loadConfig({}).routinesFile === "data/routines.json"` 시험).

### 4.2 감점 근거

- **S2 잠금 화면 가리기의 빈틈**(`packages/kolbi_core/lib/src/routines/reminder_text.dart:27-28`). 표 밖 입력 실험 결과:

  | 제목 | 알림 제목 |
  |---|---|
  | `０１０-１２３４-５６７８ 출석` | `０１０-１２３４-５６７８ 출석 시간이에요` (전각 숫자 전화번호가 그대로) |
  | `회비 1,234,567 납부` | `회비 1,234,567 납부 시간이에요` (쉼표가 사슬 구분자가 아니라 7자리가 남음) |
  | `쿠폰 30,000 사용` | 그대로(원 없는 금액) |
  | `5만 3천원 결제` | `5만 결제 시간이에요` (앞 금액 일부가 남음) |
  | `010–1234–5678 출석` | `010– – 출석 시간이에요` (en dash, 일부 남음) |
  | `$300 결제`, `300달러` | 그대로 |

  AC-012의 고정 입력과 검사 정규식은 모두 통과하므로 AC 위반은 아니지만, REQ-012 "전화번호 꼴, 숫자 넷 이상의 사슬, 금액이 있어서는 안 된다"의 뜻으로는 첫 둘이 빈틈이다. 제목은 공유 `API_TOKEN`을 가진 사람이 직접 쓰는 값이라 위험은 낮다.
- 정보: 깨진 `routines.json`으로 기동이 실패하면 `JSON.parse` 예외 메시지에 파일 앞부분이 실린다(`routineStore.ts:84`). 실험: `Unexpected token 'i', "title: 표식출석"... is not valid JSON`. 작업 저장소와 같은 태도(design D2)이고 손으로 망가뜨린 파일에서만 생기지만, REQ-008의 "로그에 제목 없음"과 엄밀히는 어긋난다. 고정 메시지로 감싸 다시 던지면 된다.

## 5. Craft — 84, PASS

- 좋은 점: 서비스의 직렬 구간(`serial`)과 "저장 성공 뒤 메모리 교체"가 단순하고 시험으로 고정됐다. 입력을 담지 않는 `RoutineError`와 `parses()`가 예외를 그 자리에서 삼키는 구조가 명확하다. Riverpod 재시도 끔(`_noRetry`)과 그 이유를 `@MX`로 남겼다. 어댑터는 어떤 예외도 화면으로 내보내지 않는다.
- **S1 맞추기 겹침**(`app/lib/features/routines/alarms/platform_notification_scheduler.dart:124-160`, 호출 `routines_controller.dart:135`). `replaceAll`은 `cancelAllPendingNotifications()` 뒤 요청마다 `await zonedSchedule`를 하는데, 두 맞추기를 한 줄로 세우는 장치가 컨트롤러에도 어댑터에도 없다. 예: 스위치를 빠르게 끔 → 켬, 또는 앱의 변경과 다른 기기의 `routine.updated`가 겹치면 A가 일부 걸고 → B가 모두 지우고 전부 걸고 → A가 남은 id를 다시 거는 순서가 가능하다. id는 계획 순번이라 남은 A의 요청이 지워졌거나 멈춘 반복의 알림이거나, 다른 반복 알림을 덮을 수 있다(REQ-019 "멈춘 반복과 지운 반복의 예약은 남지 않는다"). 가짜 예약기는 `replaceAll`을 한 번에 바꾸므로 시험이 이 경우를 보지 못한다. 고침: 어댑터(또는 `_reconcileWith`)에 Future 사슬을 두어 앞 `replaceAll`이 끝난 뒤 다음을 시작하고, 기다리는 동안 들어온 계획은 마지막 것만 쓰기. 가짜 예약기에 `hold`를 두어 겹침 시험 하나를 더한다.
- 커버리지: 반복 화면·컨트롤러는 높다(2장 표). 플랫폼 어댑터는 0%/25%로 실기기 확인에 기댄다(에픽 D-6, run이 기록함). 서버 `routines/` 커버리지는 vitest 커버리지 공급자가 없어 재지 못했다(run 기록과 같음, Gap).
- 정보: `JsonFileRoutineStore.open`은 배열이 아닌 JSON(`{}`)을 조용히 빈 목록으로 보고, 다음 쓰기에서 덮어쓴다. 작업 저장소와 태도를 맞추려면 기동 실패가 더 일관된다.

## 6. Consistency — 90, PASS

### 6.1 문서 대조

- `structure.md`: `/v1/routines` 여섯 행, 오류 코드 셋(409/404/500), WebSocket 이벤트 둘, `routines/` 다섯 파일 서술, `/routines/:id` 경로, "어디를 고쳐야 하는가" 4행이 코드와 맞다.
- `tech.md`: 판 셋, 전이 의존 7개(lock의 새 항목 10개 − 직접 3개), Android 디슈가링·수신기·부정확 알람, `compileSdk` 37 빌드 실패, iOS 위임, `ROUTINES_FILE` — 코드·`pubspec.lock`과 맞다.
- codemaps: `data-flow.md` "반복 알림" 절의 다섯 단계(만들기 → 권한 → 맞추기 → 울림 → 누름)가 `routine_feed.dart`·`routines_controller.dart`·`routineService.ts`와 맞다. `modules.md`·`entry-points.md`·`dependencies.md`의 식별자 420개를 HEAD 코드에서 찾아봤고, 찾지 못한 것은 파일 이름·과거 이력 문장뿐이었다.
- `11_ARCHITECTURE.md` §2.5·§3.4(OD-9 개정)·§3.5·§4.4·S-9: 실제 경로 모양, 404 처리, 저장, 이벤트, 구조 규칙이 코드와 맞다.
- 10/03/04: 구현 주석 한 줄씩과 개정 이력만 더했고 본문은 그대로(plan §G의 "소유자 판단" 지시와 같음).
- README「반복 알림」과「웹 검토 주의」: 동작 서술이 코드와 맞다. 다만 "[반복 알림 만들기]는 업무 탭 '반복' 묶음에" 있다고만 적었는데, 작업도 반복도 없는 첫 사용자는 빈 화면("아직 맡긴 일이 없어요")이라 버튼이 보이지 않는다(AC-015 (7)이 정한 동작). 문서 오류는 아니지만 소유자 화면 검토 항목으로 남길 만하다(정보).
- EPIC overview: MODULE-001(0.2.2)·DESIGN-001(0.2.1)·SHELL-001(0.3.2)의 spec frontmatter가 모두 `status: completed`임을 확인했다. ROUTINE-001 `implemented(0.1.3)`, "나머지 두 SPEC(HUB·SDK)은 요약만"도 맞다.

### 6.2 기록된 편차 판단

| 편차 | 판단 |
|---|---|
| D5 "모두 지우기"를 `cancelAllPendingNotifications()`로 구현 | 받아들임. D5가 막으려던 것(떠 있는 알림 지우기)을 더 단순하게 막고 포트 뜻은 같다. design D5가 이 경우를 M6 결정으로 열어 두었다. 다만 S1의 겹침은 이 구현과 별개로 남는다 |
| `schemas.ts`·`config.ts`를 M3 대신 M2에서 | 받아들임. 시험 순서 때문이고 파일 목록은 plan §B 그대로 |
| 시각 선택을 `routineTimePickerProvider` 뒤에 둠 | 받아들임. 기본은 OS `showTimePicker`, 시험만 대역. 화면 동작 변화 없음 |
| AC-016 (3) 비활성 대신 메시지 | 편차 아님. AC가 둘 중 하나를 허용 |
| AC-005 PASS-with-debt | 받아들임. 실제 기동 경로(`index.ts`)는 세 줄 조립이고 각 고리(`loadConfig`, `JsonFileRoutineStore.open`, `createContainer` 넷째 인자, `buildApp` `routines`)가 따로 시험된다. 빚으로 남기는 판단이 맞다 |
| [설정 열기] 없이 안내 문장만 | 받아들임. D9.3이 허용한 경우 |
| `main.dart`를 `UncontrolledProviderScope`로 | 받아들임. 시험은 `CallMateApp`을 직접 띄우므로 영향 없음 |

### 6.3 문서 언어

이번 sync가 만든·고친 문서(README, `.moai/project/*`, codemaps 넷, docs 넷, EPIC, SPEC 6개)의 본문은 한국어이고 식별자·명령만 영어다. 각 codemap·tech 끝의 "Generated by / Updated by /moai sync…" 줄은 이전 SPEC들과 같은 관례다.

### 6.4 감점 근거

- **S4** `progress.md` §E.3 YAML 블록에 `run_commit_sha`(195·236행)와 `milestone_commits`(196·237행)가 두 번 있고(중복 키라 YAML로 읽으면 앞 값이 사라짐), `spec_version: 0.1.2`(197행)가 sync 뒤 0.1.3과 다르다.
- 정보: acceptance·design·plan 제목의 버전이 0.1.2다(본문을 바꾸지 않은 sync라 문제는 아님, PLACE-001 감사 I5와 같은 유형).

## 7. 반드시 고칠 것 (must-fix)

없음.

## 8. 고치기를 권하는 것 (should-fix)

| ID | 위치 | 왜 | 고침 |
|---|---|---|---|
| S1 | `app/lib/features/routines/alarms/platform_notification_scheduler.dart:124-160`, `app/lib/features/routines/routines_controller.dart:135` | `replaceAll`이 겹치면 지운·멈춘 반복의 예약이 남거나 다른 알림을 덮을 수 있음(REQ-019). 가짜 예약기로는 드러나지 않음 | 맞추기를 Future 사슬로 한 줄로 세우고 마지막 계획만 적용. 가짜에 `hold`를 두어 겹침 시험 추가 |
| S2 | `packages/kolbi_core/lib/src/routines/reminder_text.dart:27-28` | 전각·다른 문자 체계 숫자, 쉼표로 묶은 숫자, `5만 3천원`의 앞부분이 잠금 화면에 남음(REQ-012 취지) | 숫자를 ASCII로 정규화(전각 `０-９` 등)하거나 `\p{Nd}` 사용, 사슬 구분자에 `,` 추가, `\d+\s*(천|만|억)`도 금액으로 봄. D6 표에 줄 추가 |
| S3 | `packages/kolbi_core/lib/src/routines/open_url.dart:85-92` | 표 밖 4개 입력(`:99999` 포트, 호스트 안 `%20`·`%00`·`%2F`)에서 서버 거절·앱 허용으로 갈림 | 공유 표에 네 줄을 더하고 앱도 거절하게 함(포트 범위, 호스트의 `%` 검사). 잔여 위험 문장이 이미 이 방법을 정해 두었음 |
| S4 | `.moai/specs/SPEC-ROUTINE-001/progress.md:195-198, 236-237` | YAML 키 중복, 낡은 `spec_version` | 앞 블록의 중복 키를 지우고 `spec_version: 0.1.3` |

정보(고치지 않아도 됨): 깨진 반복 파일의 기동 오류 메시지에 파일 앞부분이 실림(`routineStore.ts:84`), 배열이 아닌 JSON을 빈 목록으로 봄, 플러그인이 `VIBRATE`도 합침(매니페스트 주석), 작업·반복이 모두 없을 때 [반복 알림 만들기]가 보이지 않음(AC-015 (7)), 끝에 붙은 `​`와 동형 문자 `https` 주소 허용.

## 9. 실행한 명령

```
npm --prefix server test                                  -> Tests  469 passed (469), EXIT 0
npm --prefix server run typecheck                         -> EXIT 0
(cd packages/kolbi_core && dart test)                     -> +46: All tests passed!
(cd packages/kolbi_core && dart analyze)                  -> No issues found!
(cd packages/kolbi_ui && flutter --suppress-analytics test) -> +72: All tests passed!
dart test (루트)                                           -> +2: All tests passed!
(cd app && flutter --suppress-analytics test --coverage)  -> +178: All tests passed!
(cd app && flutter --suppress-analytics analyze)          -> 1 issue found (fakes.dart:54:5 info, 기준선)
git diff --stat 7ba82e1..HEAD -- <보호 경로>               -> 빈 출력
git diff --stat 7ba82e1..HEAD -- <기존 시험 경로>          -> architecture_test.dart +77, architecture.test.ts +53 (빼기 0)
python3: 공유 표·거절 목록 비교                             -> 30 30 True / 44 True
dart run + npx tsx: 적대적 입력 108개                      -> diffs 4 (모두 서버 거절·앱 허용)
npx tsx: buildApp + inject 반향 실험                       -> {201:10, 400:72, 409:26}, bodyLeaks 0, 로그 표식 0(잘못된 id 경로 1줄 제외)
dart run: reminderTextFor 표 밖 입력 27개                  -> 4.2 표
npx tsx: 깨진 routines.json 열기                           -> "Unexpected token 'i', \"title: 표식출석\"... is not valid JSON"
grep: 로그 호출·import 경계·비밀 값·frontmatter status      -> 본문 각 절
```
