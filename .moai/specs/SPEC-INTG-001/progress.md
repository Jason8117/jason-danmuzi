# SPEC-INTG-001 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_audit: review-1 FAIL 0.84 → 0.1.1; review-2 PASS 0.89, conditions applied → 0.1.2
spec_version: "0.1.2"
plan_complete_at: 2026-12-02
base_sha: d1c2344   # main, Merge pull request #13 (SCHED-001 completed)
branch: feat/SPEC-INTG-001
worktree: wt-intg-001
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 25
ac_count: 25   # AC 번호 = REQ 번호. 연습 서버·가짜 모드 끝까지 확인은 plan §D 완료 확인(번호 없음)
milestones: 6   # M1 kolbi_core 순수 계산, M2 서버 바쁜 구간, M3 앱 포트·어댑터·관문, M4 연결 화면, M5 첫 쓰임, M6 회귀·개인 정보·검토
planned_files:
  kolbi_core_new: 8       # 소스 4 + 시험 4
  kolbi_core_changed: 3
  server_new: 3           # 소스 1 + 시험 2
  server_changed: 8       # + features 단언 시험 여러 개(plan §B.4), 0.1.1: schedule.ts 더함
  app_new: 15             # 소스 11(가짜 띠 더함) + 시험 4
  app_changed: 19         # 예상, plan §B.6(0.1.1: chat_call_start·plan_card_screen·place_search_screen·app.dart 더함, calls_repository 뺌)
scope_split: INTG-001 (연결 화면·기기·Google 캘린더·지도·첫 쓰임) / INTG-002 (Gmail 읽기·Outlook 메일·캘린더) — OD-1 (A), 결정 대기
server_change: additive (POST /v1/tasks busyTimes, 지시문 칸, features busy_times)
token_location: device (OD-2 (A), 결정 대기) — 서버 토큰 보관 없음
new_dependency: app device_calendar_plus(OD-5), google_sign_in — 판은 run M3 §A.3에서 확인·고정. 서버 없음
open_decisions: 11   # OD-1~OD-11 모두 권장값 (A), 소유자 결정 대기
dev_server_coordination: required (D-11) — run은 따로 띄운 연습 서버만, 병합 뒤 새 앱 + 캘린더 연결 시 업체 통화 지시문이 바뀜
owner_setup_before_real_google_check: Google Cloud 프로젝트·동의 화면(테스트)·iOS/Android 클라이언트 ID (plan §A.4)
committed: true
```

- 작성: manager-spec, 2026-12-02. 작업 트리 `wt-intg-001`(브랜치 `feat/SPEC-INTG-001`, base `d1c2344`).
- 입력: `docs/product/12_IMPLEMENTATION_PLAN.md` §1.2, §2.12, §2.13, §2.17, §4(R-16·R-19·R-20), §5; `docs/product/10_PRODUCT_PLAN.md` §3.2·§3.7(F-INTG-01~09, F-SET-03); 에픽 overview(CHAT-005 행과 §4.6, 실행 순서, D-1·D-6·D-11); SCHED-001 spec·plan·acceptance·design·progress(모양과 연락처 포트); 앱 `chat_menus.dart`·`chat_cards.dart`·`me_screen.dart`·`contacts/*`·`follow_up_actions.dart`·`architecture_test.dart`·`pubspec.yaml`; kolbi_core `follow_up.dart`·`place_models.dart`·`call_models.dart`·`calls_repository.dart`; 서버 `app.ts`·`schemas.ts`·`config.ts`·`prompts.ts`·`schedule.ts`·`types.ts`.
- 소유자 의도(오케스트레이터가 전달): "기기 설정 메일, 캘린더, 연락처, 구글캘린더, gmail, 위치, 지도, 구글맵 등 연결가능한 서비스 연결", 결정 4(메일·캘린더는 Google·Outlook·기기 함께), AI 우선, 서버 변경 허용, 실제 OAuth는 시험에 쓰지 않음(D-6), 확인은 따로 띄운 연습 서버로만(D-11).
- 확인한 것: research.md R1의 줄 번호·이름(이 작업 트리에서 직접 읽음), research.md R2~R6의 외부 페이지(2026-12-02 WebFetch로 읽음), 2026-12-05가 토요일(`date`).
- 확인하지 못한 것: 시험 실행(기준선은 run에서 잼), 캘린더 범위의 민감도 분류, 테스트 상태 OAuth의 갱신 토큰 만료, `google_sign_in`의 `disconnect()`가 권한을 거두는지, Google Calendar API 주소·매개 변수 원문, `device_calendar_plus` 빌드 요구, Apple 지도·`geo:` 링크 꼴, Microsoft `Mail.Read` 동의 요구와 계정 유형 설정, 기기 메일 읽기 API가 없다는 것의 문서 근거.
- 하지 않은 것: `server/.env` 읽기, 서버 시작, 패키지 받기(`pub get`·`npm install`), `.moai/config/gate.yaml` 수정, 기본 체크아웃 접근.

## plan-audit 1회차 반영 (2026-12-02, spec 0.1.1)

보고서: `.moai/reports/plan-audit/SPEC-INTG-001-audit-1.md`(FAIL 0.84, MP-S 실패). 코디네이터 지시대로 모두 반영했다. 새 OD는 두지 않았다(구간 오류 처리·예약 창·가짜와 실제 서버는 지시에 따라 요구사항에서 바로 정함).

| 지적 | 반영 |
|---|---|
| M1 끝나 가는 구간 하나로 400 | 400은 모양 오류만(REQ-019, design §7.2 `busyTimesShapeOk`), 시계 처리는 같은 키 찾기 뒤 `create` 안에서 조용히 버림(`keepBusyTimes`), 앱은 400이면 구간 없이 새 키로 한 번(REQ-018, design §7.1), AC-019 표에 "보내는 사이 끝난 구간 → 201·저장 없음", "같은 키 재전송 → 200 재생" 행, AC-018에 400 다시 보내기 행 |
| M2 가짜 일정이 실제 지시문에 | 가짜 캘린더는 바쁜 구간을 만들지 않음, 가짜 넣기는 메모리만, 앱 바탕에 늘 띠(REQ-024, design §9, AC-024 행 넷, plan §D 3·3b) |
| S1 다시 보내기와 같은 키 | 키 붙이기 전 한 번 계산, 같은 객체 재전송, `withIdempotencyKey`·`toJson` 복사(REQ-018, design §7.1, plan §B.2·§B.6, AC-018 행) |
| S2 재시작 복구 경로 | 지우기를 `persist` 한 곳으로, 끝난 구간도 저장 때 뺌(REQ-019, design §7.2, AC-019 지우기 행) |
| S3 예약 통화 창 | 창 기준은 걸 시각(`callAt ?? 지금`), 서버 버리기도 같은 기준, 지시문은 만드는 시각에 끝난 구간 뺌(REQ-018·019·020, AC-018·019·020 행) |
| S4 범위·반복·중복 | `calendarList` 가능 여부 run 첫 확인·`primary` 대안(REQ-015, design §4.2, plan §A.3-5, OD-4 대가), 반복 회차 펼치기 계약(REQ-009, plan §A.3-6, AC-009), 기기·Google 중복 합치기(REQ-017, `dedupeEvents`, AC-017) |
| S5 끊기·`needsReauth` | 기기 → `off`, Google → `notConnected`(REQ-001·004, design §3.1 표 둘, AC-004), `lastCheck`로 `needsReauth`(REQ-014, AC-014), 목록은 네트워크 없음, REQ-004의 해제는 "시도"로 낮춤 |
| S6 로드맵 | 12 §1 표 INTG-001 행 고침·INTG-002 예정 행·MSG-001 앞선 조건, §2.17, 실행 순서 줄, overview 행·MSG-001·실행 순서(모두 OD-1 결정 대기 표시), spec §2.1 문장 |
| S7 행선지 | 동의 시트·REQ-003·REQ-023에 서버·외부 AI 통화 모델 제공자·상대 업체, `consentVersion`(REQ-003, AC-003·023), 위험 I-11 |
| S8 파일 목록 | 셸 `openCalendarAddSheet`, `PlaceDetailSheet.show` 출처 인자와 호출처 둘, `chat_call_start.dart`, `plan_card_screen.dart`, `app.dart`, 가짜 띠 파일(plan §B.5·§B.6·§B.7, design §2·§3.3) |
| N1 병합 시점 | plan §A.1, spec §4 |
| N2 가짜 배선 | AC-024 배선 행(provider 하나, grep) |
| N3 `targetKind` 없음 | REQ-018 "없는 요청도 업체", OD-11 대가, AC-018 행 |
| N4 서울 고정 종일 | spec §4 시각 줄, design §3.2, AC-018 행 |
| N5 순환 import | design §2에 의도로 적음 |
| N6 기기 지도 링크 | design §3.3, plan M5 끝나는 조건 |

처리하지 않은 것: 없음. 감사의 "보관 기간 상한(예: 15일)" 검토 제안은 별도 상한 대신 `persist` 때 끝난 구간을 빼는 규칙으로 대신했다(구간은 걸 시각 + 15일 안에서만 저장되므로 남는 기간이 그만큼으로 묶임).

## 계획 감사 2회차 PASS 0.89, 조건 반영 (2026-12-02, spec 0.1.2)

보고서: `.moai/reports/plan-audit/SPEC-INTG-001-audit-2.md`(PASS 0.89). 남은 지적을 모두 반영했다.

| 지적 | 반영 |
|---|---|
| S1 업무 화면 직접 만들기 | `new_call_screen.dart:57-76`도 `createWithOneResend`를 거쳐 바쁜 구간을 보냄(같은 키 한 번 다시 보내기도 얻음). REQ-018, design §7.1(코드에 맞게 고침), plan §B.6·§B.7, AC-018 행 |
| S2 시간 바꾸기 | `reschedule`(`callService.ts:385`)이 `busyTimes`를 지움. REQ-019, design §7.2, plan §B.4, AC-019 행 |
| S3 오프라인과 `needsReauth` | `lastCheck`는 권한 실패(null·401·403)일 때만 `failed`, 네트워크·시간 초과·5xx는 그대로. REQ-014, design §3.1·§4.2, plan §A.3-2(오프라인 `authorizationForScopes` 동작 확인), AC-014 (d) 행 |
| N1 종일 일정 합치기 차례 | 서울 날짜로 바꾼 뒤 합침. REQ-017, design §3.2, AC-017 행 |
| N2 `persist` 시계 | `this.clock()` 기준. REQ-019, design §7.2 |
| N3 모양 검사 자리 | 같은 키 찾기 뒤 `create` 안 맨 앞. REQ-019, design §7.2, plan §B.4, AC-019 문장과 행 |
| N4 끊기 때 `lastCheck` | 지움. REQ-004, design §4.2, AC-004 |

## 소유자 결정

2026-12-02: OD-1~OD-11 모두 권장값 (A). spec 0.1.3 HISTORY와 §5 표에 적음. 상태 draft → in-progress.

| OD | 결정 |
|---|---|
| OD-1 | (A) 둘로 나눔. 이 SPEC = 연결 화면 + 기기(연락처·캘린더·위치·지도) + Google 캘린더 + 지도 + 첫 쓰임. Gmail·Outlook은 INTG-002 |
| OD-2 | (A) 토큰은 기기에만(`google_sign_in`이 관리, 서버로 보내지 않음) |
| OD-3 | (A) 일정 넣기 미리 보기 → [추가], 겹침, 업체 통화에 바쁜 구간, 지도 열기, 연결 화면 |
| OD-4 | (A) `calendar.events.owned` 하나 |
| OD-5 | (A) `device_calendar_plus` |
| OD-6 | (A) 웹은 Google 캘린더 없음 |
| OD-7 | (A) 연결 때 동의 한 번, 넣기는 매번 [추가] |
| OD-8 | (A) 지도 앱 고르기, 기본 카카오맵 |
| OD-9 | (A) 기기 끊기는 앱 안 스위치 + [설정 열기] |
| OD-10 | (A) 가짜 검토 모드(`KOLBI_FAKE_CONNECTIONS`, 릴리스 아닐 때만, 모든 화면에 띠, 바쁜 구간 절대 만들지 않음) |
| OD-11 | (A) 바쁜 구간은 업체 통화만, 걸 시각부터 14일, 30개, 제목 없이 |

## §E.2 Run-phase Evidence

작성: manager-develop(TDD), 2026-12-02~03. 작업 트리 `wt-intg-001`, 브랜치 `feat/SPEC-INTG-001`, base `d1c2344`. push하지 않음.

### 진행 표

| M | 상태 | 커밋 |
|---|---|---|
| 결정 기록 | 끝남 | `ffa24d5` |
| M1 kolbi_core 순수 계산 | 끝남 | `38e6aec` |
| M2 서버 바쁜 구간 | 끝남 | `2c29ca7` |
| M3 앱 포트·어댑터·관문 | 끝남 | `d7d3d89` |
| M4 연결 화면 | 끝남 | `a19f363` |
| M5 첫 쓰임 | 끝남 | `ea20903` |
| M6 회귀·개인 정보·검토 | 끝남 | `799abfb` |
| AC-009 시험 행 둘 | 끝남 | `0f77566` |

### 첫 확인(plan §A.3) 결과

자세한 근거는 `research.md` R9·R9.1. 요약:

| 항목 | 결과 |
|---|---|
| 1 기기 캘린더 판 | `device_calendar_plus` 0.12.0 고정. Android minSdk 24·compile 35, iOS 13 이상 요구. 이 앱은 Flutter 3.50.1 기본 minSdk 24·compileSdk 36, iOS 15.0 → 맞음 |
| 2a `disconnect()` | 문서상 Google 쪽 권한을 거둠("revoking previous authorization"). Android 구현은 이번 실행에서 본 계정만 거두므로 어댑터가 끊기 전에 조용한 확인으로 계정을 채움. 해제가 예외를 던질 때만 "Google 계정 설정에서도 콜비 권한을 지울 수 있어요"를 보임 |
| 2b 오프라인 `authorizationForScopes` | 권한 없음은 null, 그 밖의 실패는 예외. 단 iOS는 계정 id 없이 부르면 오프라인 복원 실패도 null이 될 수 있음 → 어댑터가 `attemptLightweightAuthentication()`으로 계정을 먼저 얻고(오프라인이면 예외) 그 계정으로 권한을 받음. 그래도 null이면 토큰 없이 Google에 한 번 닿아 보고(응답 → 권한 실패, 예외·시간 초과 → 네트워크) 구분. blocker 아님 |
| 2c·2d 플랫폼 설정 | iOS `GIDClientID`(또는 `initialize(clientId:)`)와 `CFBundleURLTypes` 되돌린 클라이언트 ID 스킴, Android `serverClientId`(웹 클라이언트 ID) 필수. 값은 `--dart-define=KOLBI_GOOGLE_IOS_CLIENT_ID`·`KOLBI_GOOGLE_SERVER_CLIENT_ID`로 받음. 값이 없으면 구글 캘린더 줄은 "이 빌드에는 Google 연결 설정이 없어요" |
| 3 받기 | 작업 트리에서만 `flutter pub get`. 루트 `pubspec.lock`에 열 개 항목이 더해졌고 기존 항목의 판 변경 0 |
| 4 API 주소 | events list·insert 공식 문서로 확인(`fields` 매개 변수는 문서에 없어 쓰지 않음) |
| 5 `calendarList` | `calendar.events.owned`로 부를 수 **없음**(허용 범위 넷에 없음). 계획의 대안대로 목록 없이 `primary` 하나만 읽고 넣음. 범위는 넓히지 않음(OD-4 재결정 불필요) |
| 6 반복 회차 | `listEvents`가 회차를 펼침(문서 원문). blocker 아님 |

### RED 증거(`.moai/state/verify/SPEC-INTG-001/red/`, 로컬, gitignore)

| 파일 | 내용 |
|---|---|
| `m1-kolbi-core.txt` | 새 core 시험 넷이 컴파일 오류로 실패(`PermissionView` 등 없음), exit 1 |
| `m2-server.txt` | 서버 새 시험 19개 실패(모듈 없음, 400·저장·지시문 칸 없음) |
| `m3-contacts-gate.txt` | 관문 줄을 잠시 지운 상태에서 `contacts_test` "(f) contacts off" 실패(다시 넣고 통과) |
| `m4-connections-screen.txt` | `connections_test.dart` 컴파일 실패(화면·포트 없음) |
| `m5-busy-send.txt` | `createWithOneResend`에 `busy` 인자 없음으로 컴파일 실패 |
| `m5-calendar-add.txt` | `calendar_add_test.dart` 7개 중 6개 실패([캘린더에 추가] 없음) |
| `m5-map-open.txt` | `places_test` "[지도에서 보기] on the detail sheet" 실패 |
| `m6-review-structure.txt` | 띠 없음(가짜 모드 시험 실패), 구조 시험은 띠 파일 없음으로 실패 |

### 계획과 다른 점

1. 결정 기록 때 spec 본문 §5 표의 상태 칸과 머리말 한 줄을 "결정됨"으로 고침(SCHED-001과 같은 방식). 요구사항·인수 기준 본문은 그대로.
2. core 이름: 설계의 `ConnectionState`는 Flutter의 `ConnectionState`(widgets)와 이름이 겹쳐 `ConnectionStatus`로 함. Google 상태는 `connectionStateFor`에 넣지 않고 따로 `googleCalendarStateFor(supported, linked, lastCheck)`로 둠(design §3.1 표 둘을 함수 둘로).
3. `busyRangesFor`가 합친 뒤 24시간을 넘는 구간을 24시간 단위로 나눔. 서버 모양 검사가 24시간 초과를 400으로 거절하므로(REQ-019), 여러 날 종일 일정 하나 때문에 구간 전체가 빠지는 일을 막으려는 것. 나눈 조각도 30개 한도에 셈.
4. `server/src/domain/idempotency.ts`는 고치지 않음. 지문이 이미 파싱된 본문 전체(`busyTimes` 포함)로 계산되어 같은 키 + 다른 `busyTimes`가 422가 됨(시험으로 확인).
5. `app.ts`의 400 응답 꼴은 새로 만들지 않음. 서비스의 `ServiceError(400, "invalid_busy_times")`가 기존 오류 처리기로 그대로 나감.
6. `validCallAt`의 꼴·달력 왕복 검사를 `zonedInstant`(시계 없음)로 뽑아 바쁜 구간과 같이 씀. 지울 때 쓰는 `unexpiredBusyTimes`도 `busyTimes.ts`에 둠(계획에 없던 이름). 지시문의 서울 시각 줄은 `prompts.ts` 안 작은 함수로 만듦.
7. AC-015의 "목록 호출이 403이면 primary" 행은 첫 확인 결과에 따라 "목록을 부르지 않고 `primary` 하나를 요청 없이 돌려줌"으로 확정(`google_calendar_adapter_test` 첫 시험).
8. Google 끊기: 해제 전에 조용한 확인으로 계정을 채움(Android). 안내 줄은 해제가 예외를 던질 때만 보임(문서상 해제가 권한을 거두므로 성공 때는 보이지 않음).
9. 오프라인 구분: `PlatformGoogleAuth.silentToken`이 `GoogleSignInException`을 `GoogleNetworkException`으로 바꾸고, 어댑터는 null 토큰일 때 토큰 없는 요청 한 번으로 온라인 여부를 봄(위 첫 확인 2b).
10. 지도 열기는 새 `url_launcher` 가져오기를 만들지 않고 ROUTINE-001의 `UrlOpener`(url_launcher를 가져오는 유일한 파일, 기존 구조 시험)를 씀. 그래서 웹에서도 `LaunchMode.externalApplication`(새 탭)으로 열리며, AC-022의 `platformDefault` 문구와 다름. 앱 링크가 열리지 않으면 Google 지도 웹 링크로 한 번 더 엶.
11. 위치 `off`: 셸 `GatedLocationReader`가 `unavailable`을 돌려 장소 찾기는 좌표 없이 동네를 묻는 기존 흐름(`PlaceAskArea`)으로 감. OS 권한은 건드리지 않음.
12. 사용 스위치 기본값: 연락처·위치는 켜짐(이 SPEC 전부터 쓰던 흐름 유지), 캘린더는 꺼짐(연결해야 켜짐). 동의 판은 연락처·위치에도 기록(기존 동의 시트를 연결 화면에서 띄운 뒤).
13. [연결]은 기기 연결에서 늘 OS `request()`를 부름(이미 허용이면 바로 돌아옴). AC-003의 "다시 연결하면 바로 `request()`"를 그대로 만족.
14. `device_calendar_plus`의 `writeOnly`는 읽기가 안 되므로 `notAsked`로 봄(연결됨이 아님).
15. AC-024 가드: 실제 어댑터(`DeviceCalendarAdapter`, `PlatformGoogleAuth`) 생성자가 `FLUTTER_TEST` 환경에서 `StateError`를 던지고, 셸의 권한 읽기는 `Error`를 숨기지 않음. 그래서 연결 목록을 여는 기존 시험(`chat_design_test`, `shell_test`)에 `connectionFakes()`를 더함.
16. 시험 파일: 계획 밖으로 `connections_gate_test.dart`(셸 규칙), `review_mode_test.dart`(띠)를 만들고, 지도 위젯 시험은 `places_test.dart`에 더함. `ChatLocationPort`·`chatLocationPortProvider`(셸)는 시트가 더 쓰지 않지만 범위 밖이라 남김.
17. TDD 순서: M3 어댑터·셸 코드는 시험보다 먼저 씀(관문 하나만 줄을 지워 RED 확인). M5 대화 후보 지도 시험과 `0f77566`의 AC-009 행 둘은 코드 뒤에 써서 처음부터 통과. 나머지(M1·M2·M4·M5 대부분·M6)는 RED 뒤 GREEN.
18. 업무 화면 직접 만들기(`new_call_screen.dart`)는 `createWithOneResend` 앞에서 서버 정보를 최대 2초 기다림(`serverInfoWithin`). 기능 목록이 있어야 키·바쁜 구간을 붙일 수 있기 때문.
19. 미리 보기의 겹침 읽기 구간은 일정 앞뒤 하루씩 넓혀 그날 종일 일정도 받음(계산은 `overlapping`이 함).
20. 문장 하나 더함: Google 로그인 자체가 실패하면 "Google 연결을 마치지 못했어요"(거절 문장과 구분).
21. 서식: 고친 파일만 `dart format`. 그중 `follow_up_actions.dart`·`chat_attachment_test.dart`는 원래 서식이 안 맞아 파일 전체가 다시 정렬됨(+63/-17, +60/-60).
22. 연습 서버: 지시대로 포트 8899, `env -i PATH HOME CALL_PROVIDER=simulated PORT HOST DATA_FILE`만 씀(계획의 8898·`SCHEDULER_ENABLED=false`와 다름). plan §D 1~5의 가짜 모드 웹(Chrome) 확인은 하지 않음(오케스트레이터·소유자 검토 몫).
23. iOS `Info.plist`에는 캘린더 권한 문장 둘만 넣음(`NSCalendarsUsageDescription`, `NSCalendarsFullAccessUsageDescription`). Google URL 스킴은 클라이언트 ID가 정해진 뒤 소유자가 넣음(plan §A.4).

### 연습 서버 확인(8899, `env -i`, `DATA_FILE` 스크래치, 2026-12-02 23:57~)

원문: `.moai/state/verify/SPEC-INTG-001/final/practice-server-check.txt`.

- `/v1/config` `features`에 `busy_times`.
- 앞으로의 구간 하나 + 이미 끝난 구간 하나 → 201, 응답·`GET`에 `busyTimes` 없음, 저장 파일에는 앞으로의 구간만(`awaiting_approval [{'start': '2026-12-03T14:59:48Z', ...}]`).
- 오프셋 없는 구간 → `{"error":"invalid_busy_times","message":"바쁜 시간 형식이 맞지 않아요"} 400`.
- 시뮬레이터 통화 끝 → 저장 파일 `completed None`. 취소 → `canceled None`.
- 통화 중(`in_progress`) 서버 강제 종료(이 작업 트리 8899 프로세스만, 명령 경로 확인) 뒤 저장 파일은 `ringing`과 구간, 다시 켜면 `failed interrupted`, `busyTimes` 없음.
- 로그: `"msg":"Busy times received",...,"busyCount":1`, 구간 날짜 문자열 0건.
- 확인 뒤 8899를 끔(`8899 closed`). 8787·8797·8790은 쓰지 않음.

### 측정(이 작업 트리)

| 확인 | 기준(run 시작) | 끝(HEAD `0f77566`) |
|---|---|---|
| 서버 vitest | 761 통과(40 파일) | 801 통과(42 파일), 두 번 모두 |
| `tsc --noEmit` | — | exit 0 |
| `npm run eval -- --offline` | — | exit 0, intake 17/19(기존 `callAt` 오탐 1·놓침 1), contactQueries 4/4 |
| kolbi_core `dart test` | +355 | +409, `dart analyze` 문제 없음 |
| kolbi_ui `flutter test` | +95 | +95 |
| 앱 `flutter test` | +519(새 의존을 pubspec에 넣은 뒤 잼) | +587 |
| 루트 `flutter analyze` | info 1(`app/test/support/fakes.dart:67:5`) | 같은 info 1건만(exit 1은 info 때문) |
| 의존 | — | 앱 `device_calendar_plus: 0.12.0`, `google_sign_in: 7.2.0` 두 줄, lock 새 항목 10, 기존 판 변경 0, 서버 의존 변경 없음 |

### AC 결과표

| AC | 결과 | 시험(파일: 이름) |
|---|---|---|
| AC-001 | PASS | core `connection_state_test.dart`: 상태 표 10행, Google 표 7행, ConnectionInfo 넷, status words, lastUsedLabel |
| AC-002 | PASS | `connections_test.dart`: "AC-002: groups, status words, last use, soon folded as (3)…"; `chat_attachment_test.dart`: "the connections list, location read but never asked, nothing stored" |
| AC-003 | PASS | `connections_test.dart`: calendar consent (AC-003) 두 시험 |
| AC-004 | PASS | `connections_test.dart`: disconnect (AC-004) 세 시험(기기, Google 성공·예외) |
| AC-005 | PASS | (a) `calendar_add_test.dart` "no connected calendar or no appointment"; (b) `connections_gate_test.dart` "no busy ranges for the calendar off (AC-005 b)"(읽기·권한 0번); (c) `contacts_test.dart` "(f) contacts off in the connections" |
| AC-006 | PASS(일부) | `connections_gate_test.dart` "device records use the connections. prefix…"; `calendar_add_test.dart` 성공 때 `lastUsedAt`, 실패 때 그대로. 지도 열기의 `lastUsedAt`은 코드(`openPlaceInMap`)로만 확인 |
| AC-007 | PASS | `connections_test.dart` "AC-007"; `architecture_test.dart` "only the contacts adapter imports flutter_contacts" |
| AC-008 | PASS(일부) | `connections_test.dart` "AC-008"; `connections_gate_test.dart` location gate. 위치 `off`에서 실제 검색 요청 본문을 보는 위젯 시험은 없음(관문이 좌표를 내지 않음을 단위 시험으로 확인) |
| AC-009 | PASS(기기 확인 전) | `connections_test.dart` "AC-009"; `calendar_add_test.dart` "AC-009: the calendar chosen…"; `connections_gate_test.dart` "a weekly event expanded by the port…"; `architecture_test.dart` "platform files declare the calendar permissions". 실기기 권한 창·캘린더 앱 확인은 병합 뒤 소유자 |
| AC-010 | PASS | `connections_test.dart` "AC-010" |
| AC-011 | PASS | core `map_links_test.dart`; `places_test.dart` "[지도에서 보기] on the detail sheet", "[지도에서 보기] on a chat candidate; a simulated result searches by name" |
| AC-012 | PASS(일부) | `connections_test.dart` "AC-012". 고른 뒤 넘긴 링크가 Google 꼴인지는 core `map_links_test`와 `openPlaceInMap` 코드로 확인 |
| AC-013 | PASS | `connections_test.dart` Google connect (AC-013) 세 시험 |
| AC-014 | PASS(일부) | `google_calendar_adapter_test.dart`(Bearer·쓸 때마다 토큰, 401·403 → failed, 5xx·예외·10초 → 그대로, null 토큰 온라인/오프라인); `connections_gate_test.dart` "Google needsReauth comes from the stored check only"; `connections_test.dart` "needsReauth detail…". 앱 로그 수집기로 토큰이 없음을 보는 시험은 없음(앱은 토큰을 로그에 쓰지 않음, grep) |
| AC-015 | PASS | `google_calendar_adapter_test.dart` 전체 |
| AC-016 | PASS | `calendar_add_test.dart` AC-016 네 시험; 기존 `follow_up_test.dart` 통과 |
| AC-017 | PASS | core `busy_times_test.dart` dedupe/overlapping; `calendar_add_test.dart` "AC-017" 둘 |
| AC-018 | PASS | core `busy_times_test.dart`; `connections_gate_test.dart` busy ranges 그룹; `busy_times_send_test.dart` 여섯 시험(업무 화면 포함) |
| AC-019 | PASS | server `src/domain/busyTimes.test.ts`, `src/http/busyTimes.test.ts`(표·같은 키·지우기·재시작·`awaiting_approval`) + 연습 서버 |
| AC-020 | PASS | server `src/brain/prompts.test.ts` "busy times section (SPEC-INTG-001 AC-020)" |
| AC-021 | PASS | server `src/http/busyTimes.test.ts` "features and logs"; 앱 `connections_gate_test.dart` "no busy ranges for a server without busy_times" |
| AC-022 | PASS(차이 있음) | `connections_test.dart` "AC-022"; `connections_gate_test.dart` 웹 상태. 지도는 `platformDefault`가 아니라 기존 UrlOpener의 externalApplication(다른 점 10) |
| AC-023 | PASS | `architecture_test.dart` "connection packages, the token and the review flag stay in their one place"; `prompts.test.ts` 해석·계획·요약 프롬프트 검사; `final/grep-privacy.txt` |
| AC-024 | PASS | `connections_gate_test.dart` useFakeConnections·가짜 모드 live 서버; `review_mode_test.dart` 둘; `calendar_add_test.dart` "AC-024"; `architecture_test.dart` 플래그 위치; 실제 어댑터 생성자 가드 |
| AC-025 | PASS | core `calendar_draft_test.dart`; `calendar_add_test.dart` "AC-016/025"; `architecture_test.dart` RegExp 검사 |

### 확인하지 못한 것과 남은 위험

- 실기기: iOS·Android 캘린더 권한 창, 실제 기기 캘린더 읽기·넣기, 종일 일정의 기기 `DateTime` 표현, 기기 지도 링크 두 꼴(`maps.apple.com`, `geo:`)이 열리는지(plan M5 수동 확인 — 시뮬레이터·에뮬레이터를 띄우지 않음).
- 실제 Google: 로그인·권한·`disconnect()` 효과, 오프라인 Android `getCredential` 결과, 테스트 상태 OAuth의 갱신 만료. 소유자 준비(plan §A.4)와 `--dart-define` 두 값, iOS URL 스킴이 필요.
- 가짜 모드 웹 끝까지 확인(plan §D 1~5)은 하지 않음.
- 병합 뒤 소유자 서버에 새 앱을 붙이고 캘린더를 연결하면 업체 통화 지시문에 바쁜 시간 칸이 들어감(spec §7 I-5). 서버 변경이 main에 병합되면 소유자 `tsx watch`가 다시 시작됨.

## §E.3 Run-phase Audit-Ready Signal

```yaml
run_status: audit-ready
run_complete_at: 2026-12-03
head_sha: 0f77566
ac_pass: 25/25   # 일부 행은 코드·단위 시험으로만 확인(AC-006·008·012·014), AC-009는 기기 확인 전, AC-022는 지도 열기 모드 차이
deviations: 23   # §E.2 "계획과 다른 점"
blockers: none
evidence: .moai/state/verify/SPEC-INTG-001/{red,final}/ (로컬)
```

## §E.4 Sync-phase Audit-Ready Signal

```yaml
sync_complete_at: 2026-12-03
sync_commit_sha: d9e8912
sync_status: completed
sync_audit: "audit-2 PASS 0.90 → completed"
spec_version: 0.1.4
run_start_sha: d1c2344   # 코드 기준선(main, SCHED-001 completed 병합). 계획 커밋은 ea62973까지
run_commit_sha: 70cee21   # run 증거 기록. 이 sync 커밋 직전 HEAD
milestone_commits: [ffa24d5 (소유자 결정), 38e6aec (M1), 2c29ca7 (M2), d7d3d89 (M3), a19f363 (M4), ea20903 (M5), 799abfb (M6), 0f77566 (AC-009 시험 행 둘), 70cee21 (run 증거)]
route: B   # 작업 폴더 /Users/jason/Documents/Jason-Danmuzi/wt-intg-001의 feat/SPEC-INTG-001, PR은 아직(병합은 소유자)
pushed_state: not-pushed
measured_by: "run 단계 기록에서 옮김. manager-docs는 시험을 다시 돌리지 않았고 .moai/state/verify/SPEC-INTG-001/final/(head.txt = 0f77566)의 출력 끝줄, git diff, grep만 직접 읽음. 0f77566 뒤 커밋 70cee21은 progress.md만 바꿈. sync는 문서만 바꿈"
server_tests_at_sync: "npx vitest run -> Test Files 42 passed (42), Tests 801 passed (801), exit 0, 두 번(final/server-test-1.txt, server-test-2.txt, 기준 761)"
server_typecheck_at_sync: "tsc --noEmit -> exit 0 (final/server-tsc.txt)"
server_eval_offline_at_sync: "npm run eval -- --offline -> exit 0 (final/server-eval.txt). intake 17/19(SRV-001부터 recorded/synthetic에 일부러 넣은 callAt 오탐 1·놓침 1), intake: contactQueries first: 4/4"
app_tests_at_sync: "flutter test -> 00:33 +587: All tests passed!, exit 0 (final/app-test.txt, 기준 +519는 새 의존을 pubspec에 넣은 뒤 잼)"
app_analyze_at_sync: "루트 flutter analyze -> 1 issue found, exit 1 (기준선 info app/test/support/fakes.dart:67:5 use_null_aware_elements 그대로, 새 문제 0; final/root-analyze.txt)"
kolbi_core_tests_at_sync: "dart test -> 00:00 +409: All tests passed!, exit 0 (final/core-test.txt, 기준 +355). dart analyze -> No issues found!, exit 0 (final/core-analyze.txt)"
kolbi_ui_tests_at_sync: "flutter test -> 00:01 +95: All tests passed!, exit 0 (final/ui-test.txt, 기준 +95). kolbi_ui 변경 없음"
acceptance_distinct_ac_ids: 25   # AC-001~AC-025, REQ/AC 25/25
ac_result: "25 / 25 PASS (§E.2 AC 결과표). AC-006·008·012·014 일부 행은 코드·단위 시험으로만, AC-009는 기기 확인 전, AC-022는 지도 열기 모드 차이(계획과 다른 점 10)"
coverage: "재지 않음. 서버에 coverage 패키지가 없고 Dart 쪽도 없음(SRV-001·SCHED-001과 같음). 새 소스마다 전용 시험 파일이 있음(§E.2 AC 표)"
frontmatter_status_transitions:
  spec.md: in-progress -> implemented   # version 0.1.3 -> 0.1.4, updated 2026-12-03, HISTORY 0.1.4 행
spec_body_annotation:   # sync 커밋은 본문 요구사항·인수 기준을 바꾸지 않음
  spec.md: "HISTORY 0.1.4 행만(sync 기록, AC 결과, 측정, 의존, 커밋, 계획과 다른 점 23개 요약, 웹 검토, 알려진 한계)"
  acceptance.md: "끝에 sync 주석 8줄(AC 결과, 부분 확인, AC-015 primary, AC-022 지도 모드, AC-019 수동 짝, 계획과 다른 점, 웹 검토로 본 AC, 알려진 한계)"
changelog_entry_position: not-applicable   # 저장소에 CHANGELOG.md 없음. 사용자에게 보이는 변화는 README「연결 앱과 캘린더」에 적음
mx_scan: skipped   # 문서만 바꾼 sync. run이 단 @MX 표지(connection.dart connectionStateFor의 @MX:ANCHOR, shell/connections.dart fakeConnectionsEnabledProvider·busyTimesFor의 @MX:ANCHOR, busyTimes.ts·callService.ts persist·prompts.ts unavailableSection의 @MX:NOTE 등)는 그대로
divergence:
  changed_files: "git diff --name-status d1c2344..70cee21 (.moai 제외) -> 68개(추가 29, 고침 39), 5978 더함·300 뺌. 영역별: server/src 15, packages/kolbi_core 11, packages/kolbi_ui 0, app/lib 24, app/test 13, app/ios 1, app/android 1, app/pubspec.yaml 1, pubspec.lock 1, docs 1(12 §1 표·§2.12·§2.17·개정 이력, 계획 커밋 2848a1b·42fc2d6에서 바뀜). .moai 포함 75개, 7228 더함·303 뺌"
  protected_paths: "final/deps.txt(git diff d1c2344 -- app/pubspec.yaml pubspec.lock server/package.json server/package-lock.json packages/*/pubspec.yaml) -> app/pubspec.yaml에 device_calendar_plus: 0.12.0·google_sign_in: 7.2.0 두 줄, 루트 pubspec.lock에 새 항목 10개(device_calendar_plus·_android·_ios·_platform_interface, google_identity_services_web, google_sign_in·_android·_ios·_platform_interface·_web), 기존 항목의 판 변경 0. server/package.json·package-lock.json·packages/*/pubspec.yaml 변경 0"
  new_dependency_note: "두 패키지 판은 M3 첫 확인(plan §A.3, research.md R9·R9.1)에서 정하고 작업 트리에서만 flutter pub get. device_calendar_plus는 Android minSdk 24·compileSdk 35, iOS 13 이상 요구(앱은 minSdk 24·compileSdk 36, iOS 15.0)"
  plan_deviations: 23   # 전문은 §E.2 "계획과 다른 점" 1~23
  test_notes:
    - "M1·M2·M4·M5 대부분·M6 RED는 §E.2 'RED 증거'. M3 어댑터·셸 코드는 시험보다 먼저 씀(관문 하나만 줄을 지워 RED 확인), M5 대화 후보 지도 시험과 0f77566의 AC-009 행 둘은 코드 뒤라 처음부터 통과"
    - "실제 어댑터(DeviceCalendarAdapter, PlatformGoogleAuth) 생성자는 FLUTTER_TEST 환경에서 StateError를 던짐(forbidRealAdapterInTests). 그래서 연결 목록을 여는 기존 시험(chat_design_test, shell_test)에 connectionFakes()를 더함"
owner_decisions:
  - "OD-1~OD-11: 2026-12-02 소유자 결정, 모두 권장값 (A)(spec HISTORY 0.1.3)"
  - "plan-audit: 1회차 FAIL 0.84 -> 0.1.1, 2회차 PASS 0.89(조건 반영) -> 0.1.2"
  - "웹 검토(2026-12-03): 소유자 \"이어서 진행\", 고칠 것 없음"
  - "서버 다루기: run·sync는 server/.env를 읽지 않음. sync는 서버를 띄우거나 멈추지 않음. 검토용 연습 서버(8797)와 웹 앱(8790)은 오케스트레이터가 다룸. 소유자 개발 서버 8787은 건드리지 않음"
owner_screen_review:   # 2026-12-03, AI 키 없는 연습 서버 + --dart-define=KOLBI_FAKE_CONNECTIONS=true 디버그 웹 빌드, Chrome. 화면 내용은 오케스트레이터가 확인해 전함
  - note: "모든 화면 위에 '검토용 가짜 연결' 띠"
    decision: "확인(REQ-024, AC-024)"
  - note: "내 정보 -> 연결 앱 · 스킬 목록에 기기(연락처·캘린더·위치·지도·메일)와 Google(구글 캘린더·구글 지도). 웹에서는 연락처·위치·메일이 '휴대폰 앱에서만 쓸 수 있어요'"
    decision: "확인(REQ-002·022, AC-002·AC-022)"
  - note: "구글 캘린더(가짜) 상세 -> 동의 시트(읽는 것·쓰는 것·밖으로 보내는 것·보내지 않는 것) -> 연결됨, 쓸 캘린더 '검토용 캘린더', 바쁜 시간 스위치, [연결 끊기]"
    decision: "확인(REQ-003·004·013, AC-003·AC-004·AC-013)"
  - note: "가짜 모드에서 업체 통화를 걸었을 때 저장 파일에 busyTimes 없음, 서버 로그에 busyCount 0건"
    decision: "확인(REQ-024 가짜 모드는 바쁜 구간을 만들지 않음, M2 서버 경로)"
  - note: "장소 후보 카드의 지도 아이콘 -> 새 탭에서 카카오맵 검색 링크(연습 장소라 카카오 장소 ID 없음)"
    decision: "확인(REQ-011, AC-011). 새 탭은 계획과 다른 점 10(externalApplication)"
  - note: "[캘린더에 추가]는 연습 서버에 AI 요약(appointment)이 없어 화면에서 확인하지 못함. 업무 갱신이 실시간 스트림이라 SCHED-001 때 쓴 탭 안 대체도 쓸 수 없었음"
    decision: "위젯 시험으로만 확인(AC-016·AC-017·AC-025). 소유자 확인 항목으로 넘김"
known_limits:
  - "실기기 캘린더 권한 창·읽기·넣기(iOS·Android), 종일 일정의 기기 DateTime 표현(AC-009·AC-016 수동)"
  - "실제 Google 로그인·권한·disconnect() 효과, 오프라인 Android getCredential 결과"
  - "기기 지도 링크 두 꼴(maps.apple.com, geo:)이 열리는지(research R5 미확인)"
  - "테스트 상태 OAuth의 갱신 토큰 만료(Google 동의 화면이 테스트 상태면 갱신 토큰이 짧게 끝날 수 있음, 확인 전)"
  - "소유자 준비: Google Cloud OAuth 클라이언트 ID(iOS·웹), --dart-define=KOLBI_GOOGLE_IOS_CLIENT_ID·KOLBI_GOOGLE_SERVER_CLIENT_ID, iOS Info.plist URL 스킴(되돌린 클라이언트 ID). 값이 없으면 구글 캘린더 줄은 '이 빌드에는 Google 연결 설정이 없어요'"
  - "병합 뒤 소유자 서버(8787)에 새 서버·새 앱을 붙이고 캘린더를 연결하면 실제 업체 통화 지시문에 '# User is unavailable (Asia/Seoul)' 칸이 들어감(바쁜 시간 스위치로 끔)"
  - "서버 변경이 main에 병합되면 소유자 tsx watch가 다시 시작됨"
  - "calendar.events.owned로는 calendarList를 부를 수 없어 Google은 primary 캘린더 하나만 읽고 넣음"
  - "커버리지 수치 없음"
debt_carried:
  - "웹 앱으로 [캘린더에 추가] 미리 보기·겹침을 화면으로 본 적 없음(AI 요약 appointment가 있는 서버 필요)"
handoff:
  - "SPEC-INTG-002: Gmail 읽기·Outlook 메일·캘린더를 같은 연결 화면(ConnectionsList)·CalendarPort 위에. ConnectionId의 gmail·outlookMail·outlookCalendar는 지금 '준비 중'"
  - "SPEC-CHAT-003: 결과 뒤 후속 행동(캘린더에 넣기, 지도 열기)을 대화 안에서. openCalendarAddSheet·openPlaceInMap(셸)을 씀"
  - "소유자: 실기기 캘린더·Google 확인, OAuth 클라이언트 준비, 병합 때 바쁜 시간 기본값(켜짐) 확인"
owner_checks_pending: ["실기기 캘린더 권한·읽기·넣기", "실제 Google 로그인·권한·해제", "기기 지도 링크", "테스트 상태 OAuth 갱신 토큰 만료", "OAuth 클라이언트 ID·dart-define·iOS URL 스킴 준비", "병합 뒤 업체 통화 지시문의 바쁜 시간 칸", "서버 병합 때 tsx watch 재시작"]
docs_updated: [".moai/project/structure.md", ".moai/project/tech.md", ".moai/project/codemaps/{modules,dependencies,data-flow,entry-points}.md", ".moai/specs/EPIC-KOLBI-APP/overview.md", "docs/product/10_PRODUCT_PLAN.md", "docs/product/11_ARCHITECTURE.md", "docs/product/12_IMPLEMENTATION_PLAN.md", "README.md"]
```

### sync 감사 1차 후속 (2026-12-03, manager-develop)

보고서 `.moai/reports/sync-audit/SPEC-INTG-001-audit-1.md`(FAIL 0.84, Functionality 0.80). HEAD `02b3a0a`에서 시험을 먼저 쓰고 고쳤다. 고친 커밋은 `d374f42`, 이 기록은 그 뒤 문서 커밋이다. push하지 않았다.

| 지적 | 고친 것 | 시험 |
|---|---|---|
| M1 기기 캘린더를 모든 캘린더(숨긴·구독 캘린더 포함)에서 읽음 | 기기 캘린더 상세에 "쓸 캘린더"(여러 개 고르기)를 두고 `connections.deviceCalendar.readIds`에 기록. 처음 연결할 때 기본값은 패키지 속성 `readOnly`·`hidden`이 아닌 캘린더(`defaultReadCalendarIds`). 바쁜 구간·미리 보기 겹침은 `ConnectedCalendar.read`로 고른 id만 `calendarIds`로 넘기고, 고른 것이 없으면 읽지 않는다(상세 "읽을 캘린더를 고르지 않아 일정을 읽지 않아요", 미리 보기 "읽을 캘린더를 고르지 않아 겹치는 일정은 보지 않았어요", 넣기는 됨). 기록이 없는 기존 연결은 읽을 때 같은 기본값을 씀(기록하지 않음). 동의·상세 문장 "읽는 것"을 실제 동작으로 고침(판 1 그대로: 밖으로 보내는 것은 바뀌지 않음) | `connections_gate_test` "chosen device calendars (audit 1 M1)" 넷, `calendar_add_test` "audit 1 M1…", `connections_test` "audit 1 M1: connecting stores the default…" |
| M1 판단할 수 없는 속성 | `device_calendar_plus` 0.12.0에는 "구독" 속성이 따로 없다. 문서상 `readOnly`가 "subscribed/shared calendars, server-managed feeds"를 덮으므로 그것으로 판단한다. `hidden`은 Android만 값을 주고 iOS는 늘 거짓이다(패키지 `calendar.dart` 문서). 실기기에서 공휴일·생일 캘린더가 실제로 `readOnly`로 오는지는 확인하지 못했다 | — |
| S1 계획 카드 경로가 `targetKind`를 잃음 | `PlanDraft.targetKind`를 더하고 `fromTask`([다시 걸기])·대화 확인 카드 `_currentDraft`([자세히 보기])·`draftWithContactNumber`가 이어받으며, 계획 카드 요청이 `targetKind`를 싣는다. 사람 상대면 바쁜 구간이 없고 서버로 `targetKind: person`이 가서 SCHED-001 사람 지시문도 유지된다 | core `busy_times_test` "PlanDraft.fromTask keeps targetKind", `busy_times_send_test` "plan card with targetKind person/business", `contacts_test` "(g) [자세히 보기] → plan card keeps targetKind person" |
| S2 문서 | README「연결 앱과 캘린더」(쓸 캘린더, 계획 카드·다시 걸기도 사람 상대 이어받음), `.moai/project/tech.md`(키 목록·바쁜 구간 문장), `docs/product/11_ARCHITECTURE.md` §4.8(키·포트·바쁜 구간)과 CHAT-005 줄, design §3.5 키 표와 §5 그림 문장, 코드맵 `data-flow.md`·`modules.md`·`structure.md`의 `ChatLocationPort` 줄 | — |
| N1 연락처·위치 동의에 캘린더 판 | `contactsConsentVersion`·`locationConsentVersion`·`consentVersionFor(id)`. 대화의 연락처 동의 시트에서 허락하면 `connections.deviceContacts.consentVersion`도 기록해 연결 화면에서 다시 묻지 않음 | core "consent versions per connection", `connections_test` "audit 1 N1" |
| N2 권한 확인이 2초 밖 | 연결 확인·권한·목록·읽기 전체를 `busyReadLimit` 안에서 | `connections_gate_test` "a slow permission check also gives up within 2 seconds" |
| N3 초로 자르면 `start == end` | `busyRangesFor`가 합친 뒤 초 단위로 길이가 0인 구간을 뺌 | core "a range that collapses when cut to seconds is not sent" |
| N4 403을 모두 권한 실패로 | spec REQ-014 그대로 둠. Google의 사용량 제한(`rateLimitExceeded`)도 403이라 "다시 연결해 주세요"가 뜰 수 있음 → 다음 SPEC에서 오류 이유를 볼지 정할 일로 남김 | — |
| N5 쓰지 않는 `chatLocationPortProvider` | `ChatLocationPort`·`ChatLocationState`·`chatLocationPortProvider`를 `shell/chat_cards.dart`에서 지움(쓰는 곳 0, grep) | `audit1-fix/grep-checks.txt` |

RED 기록(`.moai/state/verify/SPEC-INTG-001/red/`, 로컬):
- `audit1-core.txt`, `audit1-app.txt`: 새 이름이 없어 컴파일 실패.
- 이름만 먼저 둔 뒤 `audit1-core-behaviour.txt`: 2개 실패(`PlanDraft.fromTask keeps targetKind`, 초로 자른 구간). `audit1-app-behaviour.txt`: 10개 실패(계획 카드 둘, 미리 보기 M1, 2초 권한, 기본 선택·고른 id·빈 선택, 연결 화면 쓸 캘린더, N1 등).
- 그 뒤 GREEN.

계획과 다른 점(이번 후속):
1. spec 본문(REQ-009)은 고치지 않았다. 문구 "연결 화면에서 고른 캘린더들의 일정"이 이제 코드와 맞기 때문이다. 본문은 manager-spec 소유라 손대지 않았다.
2. 새 기기 기록 키 `connections.deviceCalendar.readIds`를 design §3.5 표에 더했다.
3. `pumpChat`(`chat_test.dart`)에 `overrides` 인자, `connectionFakes`에 `withContacts` 인자를 더했다(시험 도우미).
4. 실수로 `dart format lib/shell`이 손대지 않은 `task_feed.dart`까지 다시 정렬해 `git restore`로 되돌렸다.

확인(`.moai/state/verify/SPEC-INTG-001/audit1-fix/`, 고친 커밋 `d374f42` 트리):
- 서버 vitest 두 번: 둘 다 `Test Files 42 passed (42)`, `Tests 801 passed (801)`, exit 0.
- `tsc --noEmit`: exit 0.
- kolbi_core: `+412: All tests passed!`(앞 +409), `dart analyze` `No issues found!`.
- kolbi_ui: `+95: All tests passed!`.
- 앱: `00:33 +598: All tests passed!`(앞 +587).
- 루트 `flutter analyze`: info 1건 `app/test/support/fakes.dart:67:5`만(exit 1, 기준선 그대로).
- 서버 코드는 이번에 바꾸지 않았고, 연습 서버는 띄우지 않았다.

확인하지 못한 것: 실기기의 공휴일·생일 구독 캘린더가 `readOnly`로 오는지, 쓸 캘린더 화면의 실기기 모습, 웹 검토 재확인.

### sync 감사 2차 후속과 완료 (2026-12-03, manager-develop)

보고서 `.moai/reports/sync-audit/SPEC-INTG-001-audit-2.md`(PASS 0.90). 남은 사소한 점 R1·R2를 시험 먼저 쓰고 고쳤다(`020ab48`). R3(구독 캘린더가 실기기에서 `readOnly`로 오는지)은 확인 전 그대로 남는다.

| 지적 | 고친 것 | 시험 |
|---|---|---|
| R1 목록 읽기 실패 + 저장값 없음에 "고르지 않아" 문장 | `_deviceReadIds`가 목록 실패를 `listFailed`로 알림. 상세는 "캘린더 목록을 읽지 못했어요", 미리 보기는 "캘린더 목록을 읽지 못해 겹치는 일정은 보지 않았어요"를 보이고 "고르지 않아" 문장은 보이지 않음 | `connections_test` "audit 2 R1…", `calendar_add_test` "audit 2 R1…" |
| R2 기기에서 사라진 id가 `calendarIds`에 남음 | 읽을 때 지금 목록에 없는 id를 뺌(저장값은 고치지 않음), 상세에서도 보이지 않음. 목록을 못 읽으면 저장값을 그대로 씀 | `connections_gate_test` "stale calendar ids (audit 2 R2)" 둘, `connections_test` "audit 2 R2…" |

RED 기록: `.moai/state/verify/SPEC-INTG-001/red/audit2-app.txt`(3개 실패: 미리 보기 R1, 사라진 id 읽기, 상세 R1). 상세 R2 행과 "목록 실패 때 저장값 그대로" 행은 기존 동작으로 처음부터 통과했다. M1 시험 "busy ranges read only the stored ids"는 가짜 기기 목록에 `work`가 없어 R2 뒤 실패했으므로 목록을 그 시험에 맞게 넣었다.

확인(`.moai/state/verify/SPEC-INTG-001/audit2-fix/`, `020ab48` 트리): 앱 `00:33 +603: All tests passed!`, kolbi_core `+412: All tests passed!`·`No issues found!`, 루트 `flutter analyze` info 1건(기준선)만, 서버 `Tests 801 passed (801)`.

상태: spec 0.1.5 `completed`, EPIC overview 6.12 행·12 §1 표 6.12 행·§2.12 상태 줄을 completed로 고침. push하지 않음(PR은 오케스트레이터).

