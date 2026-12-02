# SPEC-INTG-001 실행 계획

순수 계산(M1)과 서버(M2)를 먼저 끝내고, 앱 포트·어댑터(M3), 연결 화면(M4), 쓰임(M5), 회귀·개인 정보·검토(M6) 차례로 한다. 서버 변경은 더하기라 서버만 들어간 상태에서도 지금 앱이 그대로 돈다(`busyTimes`를 보내지 않음). 시간 예측은 쓰지 않는다. 방법은 TDD(RED → GREEN → REFACTOR)이며 각 마일스톤은 실패하는 시험을 먼저 쓴다. OD는 모두 권장값 (A)를 전제로 한다. spec 0.1.1(plan-audit 1회차 반영)에 맞춘 판이다.

## §A 마일스톤

| M | 이름 | 범위(REQ) | 끝나는 조건 |
|---|---|---|---|
| M1 | kolbi_core 순수 계산 | REQ-001, REQ-011·017·018·025의 순수 부분 | `connectionStateFor` 상태 표, `ConnectionInfo` 문장, `busyRangesFor`(걸 시각 기준 14일·30개·종일 서울 고정·합치기·앞끝 자르기), `dedupeEvents`, `overlapping`, `mapLinkFor`(세 앱·인코딩·카카오 ID), `calendarEventDraftFor`(기존 `buildCalendarDraft`와 같은 규칙을 공용 도우미로), `NewCallRequest.busyTimes`·`withBusyTimes`·`withIdempotencyKey` 복사·`toJson` |
| M2 | 서버 바쁜 구간 | REQ-019·020·021 | `CreateTaskBody.busyTimes`, `busyTimesShapeOk`(모양만, 400 `invalid_busy_times`) / `keepBusyTimes`(같은 키 찾기 뒤 `create` 안, 지난·15일 밖 구간 조용히 버림), 같은 키 재전송 200 재생, 업무 비공개 칸, `persist` 한 곳에서 지우기(재시작 복구 포함), 같은 키 지문, 지시문 칸(만드는 시각에 끝난 구간 뺌), `features` `busy_times`, 로그 개수만 |
| M3 | 앱 포트·어댑터·관문 | REQ-005·006·007·009·013·014·015·024 | §A.3 첫 확인, 새 의존 둘 고정, `CalendarPort`·기기 어댑터·Google 어댑터(`GoogleAuth` 포트 + `http`)·가짜, `ConnectionPrefs`, 셸 `connections.dart`(목록·`ConnectionGate`), 연락처 `off`이면 SCHED-001 흐름이 번호를 물음, 검토 모드 provider(`fakeConnectionsEnabledProvider` 하나, 가짜면 바쁜 구간 없음), Google `lastCheck` 기록, 셸 `openCalendarAddSheet`, iOS·Android 권한 글 |
| M4 | 연결 화면 | REQ-002·003·004·008·010·012·022 | 셸 공용 목록 위젯, `features/connections` 화면·상세·캘린더 동의 시트, "내 정보" 항목 연결, [+] 시트 교체(CHAT-005 시험 고침), 끊기, 지도 앱 고르기, 기기 메일 안내, 웹 상태 |
| M5 | 첫 쓰임 | REQ-011·016·017·018 | [지도에서 보기](장소 상세·후보 카드), [캘린더에 추가] 미리 보기·겹침·[추가]·실패 시 `.ics`, 넣은 업무 기록, `createWithOneResend`의 `busyTimes`(키 전에 한 번, 다시 보내기는 같은 객체, 400 `invalid_busy_times`면 빼고 새 키로 한 번), `PlaceDetailSheet.show` 출처 인자, 기기 지도 링크 수동 확인 |
| M6 | 회귀·개인 정보·검토 | REQ-023·024·025 | 구조 시험(어댑터 밖 import 없음, 기능 간 import 없음), 개인 정보 grep, 릴리스에서 가짜 모드 꺼짐 시험, 앱 바탕의 가짜 띠, 앱·core·서버 전체 시험·분석, §D 완료 확인(연습 서버 + 가짜 모드 웹) |

차례: M1 → M2 → M3 → M4 → M5 → M6. M2는 M1과 독립이지만 앱이 쓰는 요청 모양(M1 `NewCallRequest.busyTimes`)과 맞추려고 뒤에 둔다. M5는 M3·M4 위에 선다.

### §A.1 서버 확인 방법(에픽 D-11)

- 소유자 개발 서버(기본 체크아웃 `tsx watch`)는 실제 통화에 쓰인다. 건드리지 않고 시작·종료도 하지 않는다. 리뷰 서버 8797/8790도 건드리지 않는다.
- run의 서버 확인은 작업 트리에서 셸 환경을 비우고 따로 띄운, 자기만의 `DATA_FILE`을 쓰는 연습 서버로만 한다:
  `cd /Users/jason/Documents/Jason-Danmuzi/wt-intg-001/server && env -i PATH="$PATH" HOME="$HOME" PORT=8898 HOST=127.0.0.1 CALL_PROVIDER=simulated SCHEDULER_ENABLED=false DATA_FILE=<스크래치>/intg-tasks.json npx tsx src/index.ts`
  `env -i`는 셸 프로필의 모델 키·KAT 설정을 물려받지 않게 한다. `--env-file`을 쓰지 않고 `server/.env`를 읽지 않는다.
- 연습 서버에서 볼 것: `/v1/config` `features`에 `busy_times`, `busyTimes`를 실은 `POST /v1/tasks`가 201이고 `GET /v1/tasks/:id`에 `busyTimes`가 없음, 모양이 틀린 구간이 400, 이미 끝난 구간은 201이고 저장되지 않음, 시뮬레이터 통화가 끝나면 저장 파일에서 `busyTimes`가 지워짐, 통화 중 서버를 끄고 다시 켜면(재시작 복구) 그 업무의 `busyTimes`가 저장 파일에 없음.
- 시험(vitest)은 `app.inject`와 주입 시계로 하고, 지시문은 `buildAgentInstructions` 문자열 단언으로 본다.
- 병합: 병합만으로 바뀌는 통화는 없다(지금 앱은 `busyTimes`를 보내지 않음). 새 앱을 소유자 서버에 붙이고 캘린더를 연결한 뒤부터 업체 통화 지시문에 바쁜 시간이 들어간다. 그 전에 소유자에게 알린다(spec §7 I-5). 다만 서버 변경이 main에 병합되면 소유자 체크아웃의 `tsx watch`가 다시 시작되어 진행 중 통화가 `interrupted`로 끝난다(SRV-001 때와 같음). 병합은 통화가 없는 때에, 소유자에게 알린 뒤 한다. 검토용 가짜 모드 빌드는 어느 서버에 붙여도 `busyTimes`를 보내지 않는다(spec REQ-024).

### §A.2 결정 기본값

OD-1~OD-11은 결정 대기다. run은 소유자 결정 뒤 시작하며, 결정이 권장값과 다르면 manager-spec이 spec·design·acceptance를 먼저 고친다. 특히 OD-1 (B)·(C), OD-2 (B)는 범위가 크게 바뀐다.

### §A.3 M3 첫 확인(코드를 쓰기 전, 결과를 progress에 적음)

계획 단계에서는 패키지를 받지 않았다. pub.dev 페이지만 읽었다(research R2·R4).

1. 기기 캘린더 패키지(OD-5 (A) `device_calendar_plus`): 안정판을 정확한 값으로 고정하고, Android `minSdk`·Gradle 요구, iOS 최소 판, iOS 17 권한 키(`NSCalendarsFullAccessUsageDescription` 등) 이름을 패키지 README에서 확인한다. 지금 빌드와 맞지 않으면 blocker 보고(OD-5 (B)·(C) 검토).
2. `google_sign_in`: 7.x 안정판 고정, iOS 설정(`GIDClientID`, 되돌아올 URL 스킴), Android 설정(OAuth 클라이언트의 패키지 이름·SHA-1, `serverClientId` 필요 여부), `disconnect()`가 Google 쪽 권한을 거두는지, 오프라인에서 `authorizationForScopes`가 null을 주는지 예외를 던지는지(spec REQ-014: 예외면 네트워크 오류로 보고 `lastCheck`를 바꾸지 않음, null이면 권한 실패와 구분할 방법을 찾고 없으면 blocker) README·API 문서로 확인. 거두지 않으면 design §4.2의 안내 줄을 넣는다.
3. 두 패키지를 받는 것은 이때(run M3)다. `flutter pub get`은 작업 트리에서만 하고, 루트 `pubspec.lock`의 바뀐 항목이 이 두 패키지(와 그 하위 의존)뿐인지 diff로 확인한다.
4. Google Calendar API 주소·매개 변수(design §4.2 표)를 공식 문서에서 확인해 progress에 출처와 함께 적는다.
5. `calendar.events.owned` 범위로 `calendarList`를 부를 수 있는지 문서로 확인한다. 안 되면 목록 없이 `primary`만 읽고 넣는 대안(spec REQ-015, design §4.2)으로 가고, 범위를 넓혀야만 하면 blocker로 보고해 OD-4를 다시 결정한다.
6. 기기 캘린더 패키지가 구간 읽기에서 반복 일정의 회차를 펼쳐 돌려주는지 README·API로 확인한다(spec REQ-009 계약). 펼치지 않으면 blocker.

### §A.4 소유자 준비(실제 Google 연결 확인 전, run이 하지 않음)

- Google Cloud 프로젝트, Calendar API 켜기, OAuth 동의 화면(사용자 유형 외부·게시 상태 테스트, 테스트 사용자에 소유자 계정), iOS·Android OAuth 클라이언트 ID.
- 클라이언트 ID를 앱에 넣는 자리: `--dart-define=KOLBI_GOOGLE_IOS_CLIENT_ID=...` 등 빌드 값(저장소에 넣지 않음, 권장) 또는 `Info.plist`(저장소에 넣음). 소유자가 정한다. 값이 없으면 Google 캘린더 줄은 "이 빌드에는 Google 연결 설정이 없어요"(`unsupported`).
- 실제 흐름 확인(병합 뒤, 소유자 기기): 연결 → 미리 보기 → [추가] → Google 캘린더에 일정 확인 → 끊기 → 다시 연결. 결과는 sync 단계에서 progress에 적는다.

## §B 파일 목록

### §B.1 kolbi_core — 새 파일 (소스 4, 시험 4)

| 파일 | 내용 |
|---|---|
| `packages/kolbi_core/lib/src/connections/connection.dart` | `ConnectionId`·`ConnectionGroup`·`ConnectionState`·`PermissionView`·`ConnectionInfo`, `connectionStateFor`, 연결별 문장 |
| `packages/kolbi_core/lib/src/connections/busy_times.dart` | `TimeRange`, `CalendarEventView`, `busyRangesFor`, `dedupeEvents`, `overlapping` |
| `packages/kolbi_core/lib/src/connections/map_links.dart` | `MapApp`, `mapLinkFor` |
| `packages/kolbi_core/lib/src/connections/calendar_draft.dart` | `CalendarEventDraft`, `calendarEventDraftFor` |
| `packages/kolbi_core/test/connection_state_test.dart` | 상태 표(design §3.1), soon·infoOnly |
| `packages/kolbi_core/test/busy_times_test.dart` | 합치기·닿음·종일(서울 날짜, 기기 시간대가 달라도)·걸 시각 기준 14일 경계(지금·`callAt`)·앞끝 자르기·30개·중복 합치기·겹침 3개 |
| `packages/kolbi_core/test/map_links_test.dart` | 세 앱 × 카카오 ID 유무 × 한글·공백·`&`·`#` 인코딩 |
| `packages/kolbi_core/test/calendar_draft_test.dart` | 제목 없음·끝 없음·`offersCalendarDraft` 거짓이면 쓰지 않음, `.ics`와 같은 값 |

### §B.2 kolbi_core — 고치는 파일 (3)

| 파일 | 바꿈 |
|---|---|
| `packages/kolbi_core/lib/kolbi_core.dart` | 새 이름 내보내기 |
| `packages/kolbi_core/lib/src/follow_up.dart` | 제목·끝 기본값을 공용 도우미로 뽑아 `buildCalendarDraft`와 `calendarEventDraftFor`가 같이 씀(동작 그대로) |
| `packages/kolbi_core/lib/src/models/call_models.dart`(`NewCallRequest`, `:463`) | `NewCallRequest.busyTimes`(null이면 본문에 없음), `withBusyTimes`, `withIdempotencyKey`(`:504`, 필드를 하나씩 복사하므로 `busyTimes` 줄을 더함), `toJson` |

### §B.3 서버 — 새 파일 (소스 1, 시험 2)

| 파일 | 내용 |
|---|---|
| `server/src/domain/busyTimes.ts` | `busyTimesShapeOk`(모양만, `validCallAt`의 꼴 검사 부분 다시 씀), `keepBusyTimes`(걸 시각 기준 버리기), 한도 상수 |
| `server/src/domain/busyTimes.test.ts` | 꼴·없는 날짜·순서·24시간 경계 표(모양), 지남·15일·`callAt` 기준 버리기 표(시계) |
| `server/src/http/busyTimes.test.ts` | `app.inject`: AC-019 표·같은 키 재전송 200 재생·422·`publicTask`에 없음·끝나면 지움·재시작 복구 지움·`features`·로그 개수만 |

### §B.4 서버 — 고치는 파일 (8)

| 파일 | 바꿈 |
|---|---|
| `server/src/domain/schedule.ts` | `validCallAt`(`:39`)의 꼴·달력 왕복 검사를 시계 없는 도우미로 뽑아 바쁜 구간과 같이 씀(동작 그대로, 기존 시험 통과) |
| `server/src/http/schemas.ts` | `CreateTaskBody.busyTimes` |
| `server/src/domain/types.ts` | `CallTask.busyTimes`, 입력 타입 |
| `server/src/http/app.ts` | 400 `invalid_busy_times` 응답 꼴(검사는 서비스의 `create` 안), `publicTask`에서 뺌, `features` `busy_times` |
| `server/src/services/callService.ts` | `create` 안 맨 앞(같은 키 찾기 뒤) `busyTimesShapeOk`·`keepBusyTimes`, `persist`(`:975`)에서 지우기·`this.clock()` 기준 지난 구간 빼기, `reschedule`(`:385`)에서 지우기, 로그 `busyCount` |
| `server/src/domain/idempotency.ts` | 지문에 `busyTimes` |
| `server/src/brain/prompts.ts` | `# User is unavailable` 칸 |
| `server/src/brain/prompts.test.ts` | 칸 있음·없음, 서울 시각 표기 |

바뀌는 기존 서버 시험(예상, M2에서 확정): `features` 목록을 통째로 단언하는 시험(`server/src/http/app.test.ts:469·480·498`, `places.test.ts:291`, `routines.test.ts:326`, `srvIntake.test.ts:320·325`, `schedule.test.ts` §AC-010)에 `busy_times`를 더한다.

### §B.5 앱 — 새 파일 (소스 10, 시험 4)

| 파일 | 내용 |
|---|---|
| `app/lib/features/connections/calendar/calendar_port.dart` | `CalendarPort`, `CalendarFailure`, `WritableCalendar` |
| `app/lib/features/connections/calendar/device_calendar_adapter.dart` | 기기 캘린더 패키지를 가져오는 유일한 파일 |
| `app/lib/features/connections/calendar/google_calendar_adapter.dart` | `google_sign_in`을 가져오는 유일한 파일(`GoogleAuth` 구현 포함), `http` 호출 |
| `app/lib/features/connections/calendar/fake_calendar.dart` | 검토 모드·시험용 메모리 가짜 |
| `app/lib/features/connections/connections_screen.dart` | 연결 화면(셸 목록 위젯 사용) |
| `app/lib/features/connections/connection_detail_sheet.dart` | 상세·[연결]·[연결 끊기]·[설정 열기]·캘린더 고르기·바쁜 시간 스위치·지도 앱 고르기 |
| `app/lib/features/connections/calendar_consent_sheet.dart` | 캘린더·구글 캘린더 동의 시트 |
| `app/lib/features/connections/calendar_add_sheet.dart` | 일정 미리 보기 시트 |
| `app/lib/shell/connections.dart` | `ConnectionPrefs`, 연결 목록 provider, `ConnectionGate`, `busyTimesForNewTask`(가짜 모드면 늘 null), `MapLauncher`, `fakeConnectionsEnabledProvider`·`useFakeConnections`, `openCalendarAddSheet(BuildContext, CallTask)`(features/calls가 features/connections의 시트를 여는 셸 길), "연결된 캘린더가 있나" provider |
| `app/lib/shell/fake_connections_banner.dart` | 앱 바탕의 "검토용 가짜 연결" 띠 |
| `app/lib/shell/connections_list.dart` | 공용 목록 위젯(화면과 [+] 시트가 같이 씀) |
| `app/test/connections_test.dart` | 목록·상태 글·동의·끊기·needsReauth·웹·가짜 모드 띠 |
| `app/test/calendar_add_test.dart` | [캘린더에 추가] 보임 조건·미리 보기·겹침·[추가]만 넣음·실패와 `.ics`·두 번째 넣기 |
| `app/test/google_calendar_adapter_test.dart` | `MockClient`로 요청 꼴·401 → needsReauth·10초 제한·토큰이 로그·저장에 없음 |
| `app/test/busy_times_send_test.dart` | 조건 표(사람 상대·기능 없음·스위치 꺼짐·끊김·가짜 모드 → 없음), 2초 초과 → 없음, 본문에 제목 없음, 네트워크 오류 뒤 재전송 본문이 첫 본문과 같음(다시 읽기 0번), 400 `invalid_busy_times` → 구간 없이 새 키로 한 번 |

### §B.6 앱 — 고치는 파일 (19, 예상)

| 파일 | 바꿈 |
|---|---|
| `app/pubspec.yaml` | 새 의존 둘(정확한 판) |
| `pubspec.lock`(루트) | 그 항목들 |
| `app/lib/features/me/me_screen.dart` | "연결 앱 · 스킬" → 연결 화면 |
| `app/lib/shell/routes.dart`·`app/lib/shell/app_router.dart` | 연결 화면 경로 |
| `app/lib/features/assistant/chat_menus.dart` | `showChatConnectionsSheet`가 공용 목록 위젯을 씀(위치 줄 규칙 유지) |
| `app/lib/features/assistant/assistant_screen.dart` | 연락처 찾기 전에 `ConnectionGate`(연락처 `off`면 번호 묻기) |
| `app/lib/features/calls/presentation/widgets/follow_up_actions.dart` | [캘린더에 추가] → 셸 `openCalendarAddSheet`(features/connections를 직접 가져오지 않음) |
| `app/lib/features/places/place_detail_sheet.dart` | `show(context, place, {required PlaceSearchSource source})`로 바뀜(`:15`), [지도에서 보기] |
| `app/lib/features/places/place_search_screen.dart` | `PlaceDetailSheet.show` 호출(`:101`)에 지금 결과의 출처를 넘김 |
| `app/lib/features/places/chat/place_candidates_card.dart` | `PlaceDetailSheet.show` 호출(`:184`)에 출처, 줄마다 [지도에서 보기] |
| `app/lib/features/calls/presentation/chat/chat_call_start.dart` | `createWithOneResend`(`:32`): 키 전에 `busyTimesForNewTask` 한 번, 같은 객체 다시 보내기, `invalid_busy_times`면 구간 없이 새 키로 한 번 |
| `app/lib/features/calls/presentation/plan_card_screen.dart` | `createWithOneResend` 호출(`:103`)의 새 인자(필요하면) |
| `app/lib/features/calls/presentation/new_call_screen.dart` | `_submit`(`:57-76`)이 `calls.create` 대신 `createWithOneResend`를 거침(바쁜 구간·같은 키 한 번 다시 보내기) |
| `app/lib/app.dart` | `builder`(`:24`)에 가짜 띠 |
| `app/ios/Runner/Info.plist` | 캘린더 권한 문장(§A.3에서 키 확인), Google URL 스킴(소유자 결정에 따라) |
| `app/android/app/src/main/AndroidManifest.xml` | `READ_CALENDAR`·`WRITE_CALENDAR` |

### §B.7 바뀌는 기존 앱 시험(예상, M4에서 확정)

- `app/test/chat_design_test.dart`·`app/test/chat_attachment_test.dart`(grep `chat-connection`으로 확인)의 CHAT-005 연결 시트 단언("곧 연결할 수 있어요 (7)", `chat-connection-*` 키): 새 목록에 맞춰 고친다. 위치 줄이 열 때 묻지 않는다는 단언은 그대로 통과해야 한다.
- `app/test/shell_test.dart`의 "내 정보" 항목이 눌리지 않는다는 단언(있다면): "연결 앱 · 스킬"만 바뀜.
- `app/test/follow_up_test.dart`: 캘린더 연결이 없을 때는 지금 그대로(회귀 확인).
- `app/test/contacts_test.dart`: 연락처 `off` 행 추가.
- `new_call_screen`을 단언하는 기존 시험(M5에서 grep으로 확정): `createWithOneResend`를 거치며 `idempotency` 기능이 있으면 키가 붙음.
- `app/test/places_test.dart`(또는 `PlaceDetailSheet.show`를 부르는 시험): 출처 인자 추가.
- `createWithOneResend`를 단언하는 기존 시험(`chat_call_test.dart`·`srv_features_test.dart` 등, M5에서 grep으로 확정): 새 인자.

## §C TDD 차례(마일스톤 안)

1. 표 시험 먼저(상태 표, 바쁜 구간, 지도 링크, 서버 구간 검사) → RED 출력 기록 → 최소 구현 → 리팩터.
2. 어댑터는 포트 시험(가짜) 먼저, 실제 어댑터는 `MockClient`·플랫폼 채널 없이 되는 부분만 시험하고 나머지는 §D 기기 확인으로.
3. 화면은 위젯 시험(가짜 override)으로 RED → GREEN. 문구는 spec 문장 그대로 단언.
4. 각 마일스톤 끝에 그 범위의 시험·분석을 돌리고 progress §E.2에 명령과 출력을 남긴다.

## §D 검증 명령과 완료 확인

```bash
cd /Users/jason/Documents/Jason-Danmuzi/wt-intg-001
npm --prefix server test                      # 기준선은 M2 시작 전에 잼
npm --prefix server run typecheck
(cd packages/kolbi_core && dart test)
(cd app && flutter test)
flutter analyze                               # 루트, 기준선 info 1건(SCHED-001 sync 기록)과 비교
# 개인 정보·구조(AC-023)
grep -rn "device_calendar_plus\|google_sign_in" app/lib | grep -v "features/connections/calendar/"   # 결과 없음
grep -rn "accessToken" app/lib | grep -v "google_calendar_adapter.dart"                            # 결과 없음
grep -rn "busyTimes" server/src --include=*.ts | grep -i "log\." | grep -v busyCount               # 결과 없음
grep -rln "KOLBI_FAKE_CONNECTIONS" app/lib                                                       # app/lib/shell/connections.dart 하나(AC-024)
```

완료 확인(M6, 연습 서버 + 가짜 모드, D-11):

1. §A.1의 연습 서버(8898)를 띄우고, 앱을 `flutter run -d chrome --dart-define=KOLBI_FAKE_CONNECTIONS=true`로 그 서버에 붙인다.
2. 모든 화면 위에 "검토용 가짜 연결" 띠. 내 정보 → 연결 앱 · 스킬: 묶음 셋, 웹이므로 기기 줄은 "휴대폰 앱에서만 쓸 수 있어요"(가짜 모드에서 캘린더는 연결 가능).
3. 캘린더 연결 → 동의 시트(밖으로 보내는 것에 AI 통화 모델 제공자·상대 업체 문장) → 연결됨. 업체 통화 부탁 → 시뮬레이터 통화 → 서버 저장 파일의 그 업무에 `busyTimes`가 **없음**(가짜 모드는 보내지 않음, spec REQ-024).
3b. 서버 쪽 바쁜 구간 경로는 같은 연습 서버에 `curl`로 확인: `busyTimes`(앞으로의 구간 하나 + 이미 끝난 구간 하나)를 실은 업무 → 201, 저장 파일에는 앞으로의 구간만, `GET`에는 없음 → 통화가 끝나면 저장 파일에서 없음. 모양이 틀린 구간 → 400 `invalid_busy_times`.
4. 결과의 [캘린더에 추가] → 미리 보기에 가짜 일정과 겹침 줄 → [추가] → "…에 넣었어요".
5. 장소 찾기 → [지도에서 보기] → 새 탭에 카카오맵 링크.
6. 소유자 웹 검토(오케스트레이터가 진행). 실제 기기 확인(§A.4)은 병합 뒤 소유자.

## §E 위험(실행)

| 위험 | 대응 |
|---|---|
| 새 의존이 지금 빌드(Gradle·iOS 판)와 맞지 않음 | §A.3에서 먼저 확인, 안 맞으면 blocker |
| CHAT-005 연결 시트 시험이 많이 깨짐 | §B.7에 미리 적음, 위치 줄 규칙 단언은 유지 |
| 업무 만들기 출입구가 여러 곳이라 `busyTimes`가 빠짐 | `createWithOneResend` 한 곳에서 붙이고(저장소는 셸 provider를 부를 수 없음), M5에서 grep으로 `calls.create`의 다른 호출이 없음을 확인 |
| 가짜 모드가 릴리스로 새어 나감 | `kReleaseMode` 조건 + AC-024 시험 |
| Google 실제 흐름은 시험으로 못 봄(D-6) | 병합 뒤 소유자 기기 확인을 sync 조건으로 남김 |
