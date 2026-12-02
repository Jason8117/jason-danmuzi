# SPEC-INTG-001 인수 기준

모든 기준은 가짜 어댑터·가짜 Google 인증·`http` `MockClient`·시뮬레이터 서버로 확인한다(에픽 D-6). 실제 Google 로그인·실제 기기 캘린더·실제 지도 앱은 쓰지 않는다. "core 시험"은 `packages/kolbi_core`의 `dart test`, "서버 계약 시험"은 vitest(`app.inject` 포함), "위젯 시험"은 Flutter `testWidgets`다. AC 번호는 REQ 번호와 같다(AC-001~AC-025). 연습 서버·가짜 모드로 처음부터 끝까지 보는 확인은 plan §D의 "완료 확인"이다. 시각 예시의 "지금"은 주입 시계 `2026-12-02T10:00:00+09:00`(수요일)이다.

## 연결 목록과 상태

**AC-001** (REQ-001) — core 시험
- Given design §3.1의 상태 표 입력 행 전부,
- When `connectionStateFor`를 부르면,
- Then 표의 결과와 같다. `gmail`·`outlookMail`·`outlookCalendar`의 `ConnectionInfo.state`는 늘 `soon`, `deviceMail`은 `infoOnly`다. 연결 아홉 개가 모두 `reads`·`writes`·`sends` 문장(빈 목록 허용)과 묶음을 가진다.

**AC-002** (REQ-002) — 위젯 시험
- Given 가짜 상태(연락처 connected·lastUsedAt 오늘 15:10, 캘린더 notConnected, 위치 denied, 구글 캘린더 needsReauth),
- When "내 정보"의 "연결 앱 · 스킬"을 누르고, 따로 대화 [+] → "앱·서비스 연결"을 열면,
- Then 두 곳 모두 같은 키의 목록(`connections-list`)이 보이고, 묶음 "기기"·"Google"·"곧 연결할 수 있어요 (3)"이 있으며, 줄 글은 "연결됨 · 오늘 오후 3:10에 씀"·"연결 안 됨"·"권한 거부"·"다시 연결해 주세요"다. 줄을 누르면 상세 시트가 열린다. "곧 연결할 수 있어요 (7)" 글은 어디에도 없다.

**AC-003** (REQ-003) — 위젯 시험
- Given 캘린더 notConnected, 동의 기록 없음, 가짜 `CalendarPort`의 권한 notAsked,
- When 상세의 [연결]을 누르면,
- Then 캘린더 동의 시트가 먼저 뜨고 가짜 포트의 `request()` 호출은 0번이다. 시트에 "읽는 것"·"쓰는 것"·"밖으로 보내는 것"·"보내지 않는 것" 네 줄이 있고, "밖으로 보내는 것"에 "콜비 서버와 통화를 거는 AI(외부 AI 통화 모델 제공자)"와 "상대 업체에는 그 시간이 어렵다고만 말해요"가 있다. [나중에]면 상태 그대로·`request()` 0번. [연결하기]면 `request()` 1번 → granted → 상태 connected, `connections.deviceCalendar.consentVersion`이 지금 판. 끊은 뒤 다시 [연결]하면 시트 없이 바로 `request()`로 간다. 기록된 판을 지금 판보다 1 작게 바꿔 두면 다시 [연결]할 때 시트가 다시 뜬다.

**AC-004** (REQ-004) — 위젯 시험
- Given 캘린더 connected, 구글 캘린더 connected,
- When 각 상세에서 [연결 끊기] → 확인을 누르면,
- Then 캘린더는 `off`("쓰지 않음")가 되고 [설정 열기]가 보이며 OS 권한(가짜)은 그대로 granted다. 구글 캘린더는 가짜 `GoogleAuth.disconnect()`가 1번 불리고 `connections.google.linked`가 false, 상태 `notConnected`("연결 안 됨")이며 `connections.google.lastCheck` 키가 없고 동의 기록(`consentVersion`)은 남는다. 가짜 `disconnect()`가 예외를 던져도 결과는 같다(해제는 시도일 뿐). 확인 창에서 [취소]면 아무것도 바뀌지 않는다. (기기 → `off`, Google → `notConnected`가 spec REQ-001·004, design §3.1과 같은 정의다.)

**AC-005** (REQ-005) — 위젯 시험 + core 시험
- Given 캘린더 `off`, 연락처 `off`,
- When (a) 완료된 업무 상세를 열고 (b) 업체 통화를 만들고 (c) "엄마에게 전화해 줘"(가짜 해석: 사람 상대, 번호 없음, `contactQueries: ["엄마"]`)를 보내면,
- Then (a) [캘린더에 추가]가 없고 가짜 캘린더 읽기 0번, (b) 요청 본문에 `busyTimes`가 없고 읽기 0번, (c) 가짜 `ContactsPort.readAll()` 0번이고 "엄마의 전화번호를 알려 주세요" 흐름(SCHED-001 REQ-021의 번호 묻기)으로 간다.

**AC-006** (REQ-006) — 위젯 시험
- Given 가짜 `SharedPreferences`,
- When 캘린더 연결 → 일정 하나 넣기 → 지도 열기를 하면,
- Then 저장된 키는 design §3.5 표의 키뿐이다(`connections.` 접두사, 일정 제목·시각·토큰·메일 주소 문자열이 값에 없음, 값 전체를 문자열로 모아 "팀 회의"·"Bearer"·"@"가 없음을 단언). 캘린더·지도의 `lastUsedAt`이 주입 시계 값으로 바뀐다. 넣기가 실패하면 `lastUsedAt`은 바뀌지 않는다.

## 기기 연결

**AC-007** (REQ-007) — 위젯 시험 + 구조 시험
- Given 가짜 `ContactsPort`(SCHED-001 포트),
- When 연락처 줄의 상태를 권한 granted·permanentlyDenied·unsupported로 바꿔 보면,
- Then 각각 "연결됨"·"권한 거부"·"이 기기에서는 쓸 수 없어요"이고, [연결]은 기존 `contacts_consent_sheet.dart`의 시트를 띄운다. `app/lib`에서 `flutter_contacts`를 가져오는 파일은 `platform_contacts.dart` 하나뿐이다(새 연락처 어댑터 없음).

**AC-008** (REQ-008) — 위젯 시험
- Given 가짜 `LocationReader`(notDetermined),
- When 연결 목록을 열면,
- Then `request` 호출은 0번이고 위치 줄은 "연결 안 됨"이다. 상세의 [연결] → 기존 위치 동의 시트 → [허용] 뒤에만 `request` 1번이다. 위치 `off`이면 "근처 미용실" 장소 검색 요청 본문에 좌표가 없다.

**AC-009** (REQ-009) — 위젯 시험 + 수동(기기)
- Given 가짜 `CalendarPort`(캘린더 둘: "개인" 기본, "회사"),
- When 캘린더 상세에서 넣을 캘린더를 "회사"로 고르고 일정 하나를 넣으면,
- Then 가짜 포트의 `insert` 인자의 캘린더 id가 "회사"이고 `connections.calendar.target`이 `device:<회사 id>`다. 수동(소유자 기기, 병합 뒤): iOS·Android에서 권한 창 문장, 일정이 기기 캘린더 앱에 보임. `Info.plist`·`AndroidManifest.xml`에 캘린더 권한 항목이 있다(grep). 계약 시험: 가짜 `CalendarPort`가 매주 반복 일정의 회차를 펼쳐 돌려주는 꼴(구간 2주 → 회차 둘)로 겹침·바쁜 구간에 둘 다 들어간다. 실제 기기 어댑터가 회차를 펼치는지는 plan §A.3-6의 확인 결과를 progress에 적는다.

**AC-010** (REQ-010) — 위젯 시험
- Given 기기 메일 줄,
- When 줄을 누르면,
- Then 상세에 [연결] 단추가 없고 "휴대폰 메일 앱의 메일은 다른 앱이 읽을 수 없어요. 메일 보내기가 생기면 메일 앱의 작성 화면을 열어 드려요"가 보이며, 목록의 상태 글은 "읽기 없음"이다.

## 지도

**AC-011** (REQ-011) — core 시험 + 위젯 시험
- Given 장소 "강남 미용실 & 네일", 주소 "서울 강남구 테헤란로 1", 카카오 ID "26338954",
- When `mapLinkFor`를 앱·ID 조합으로 부르면,
- Then kakao+ID → `https://map.kakao.com/link/map/26338954`, kakao+ID 없음 → `https://map.kakao.com/link/search/` + 퍼센트 인코딩된 "강남 미용실 & 네일 서울 강남구 테헤란로 1"(`&`는 `%26`), google → `https://www.google.com/maps/search/?api=1&query=`+같은 인코딩. 위젯: 장소 상세와 후보 카드의 [지도에서 보기]가 가짜 `MapLauncher.open`에 이 링크를 넘기고, 가짜가 false를 주면 웹 대체 링크로 한 번 더 부른다. 출처가 시뮬레이션인 장소는 카카오 ID를 쓰지 않는다.

**AC-012** (REQ-012) — 위젯 시험
- Given 지도 상세,
- When 처음 열면 "카카오맵"이 골라져 있고, "Google 지도"로 바꾼 뒤 [지도에서 보기]를 누르면,
- Then 넘긴 링크가 Google 꼴이고 `connections.maps.app`이 `google`이다. Google 묶음의 "구글 지도" 줄을 누르면 같은 지도 고르기 상세가 열리고 "Google 지도는 계정 연결 없이 링크로 열어요"가 보인다.

## Google 캘린더

**AC-013** (REQ-013) — 위젯 시험
- Given 가짜 `GoogleAuth`,
- When 구글 캘린더 [연결] → 동의 시트 [연결하기]를 누르면,
- Then `authenticate` 1번, `authorize`가 범위 정확히 `["https://www.googleapis.com/auth/calendar.events.owned"]`로 1번 불린다(다른 범위 없음). 가짜가 권한 거절을 주면 상태 notConnected와 "권한을 주지 않아 연결하지 않았어요"가 보이고 `linked`는 false다.

**AC-014** (REQ-014) — 위젯 시험 + 어댑터 시험
- Given 연결된 구글 캘린더, `MockClient`,
- When (a) 일정 넣기를 두 번 하고 (b) `silentToken`이 null을 주고 (c) API가 401을 주면,
- Then (a) 넣기마다 `silentToken`이 불리고 요청 머리에 `Authorization: Bearer <가짜 토큰>`이 있으며, 가짜 `SharedPreferences`의 값과 앱 로그 기록(시험용 로그 수집기)에 그 토큰 문자열이 없다. (b)·(c) `connections.google.lastCheck`가 `failed`, 목록을 다시 열면(네트워크 호출 0번) 상태가 needsReauth, 시트에 "Google 캘린더를 다시 연결해 주세요", `authenticate`·`authorize` 추가 호출 0번. 서버로 가는 어떤 요청 본문에도 토큰이 없다(가짜 API 클라이언트 기록). 그 뒤 넣기가 성공하면 `lastCheck`가 `ok`, 목록은 "연결됨"이다. (d) `lastCheck` = `ok`에서 `MockClient`가 네트워크 예외를 던지거나 10초를 넘기거나 503을 주면 `lastCheck`는 `ok` 그대로, 목록은 "연결됨"(네트워크 호출 없이 다시 계산), 그 쓰임은 "지금은 Google 캘린더에 닿지 않아요"로 끝나고 "다시 연결해 주세요"는 어디에도 없다. 403은 (c)처럼 `failed`다.

**AC-015** (REQ-015) — 어댑터 시험(`MockClient`)
- Given Google 어댑터,
- When 캘린더 목록·구간 읽기·넣기를 부르면,
- Then 요청 주소·매개 변수가 design §4.2 표의 꼴(run M3에서 확인한 값)이고, 응답의 종일 일정(`date`만 있음)은 서울 날짜 00:00~24:00으로 읽힌다. 10초 안에 답이 없으면 `CalendarFailure.network`, 403은 `permission`, 500은 `server`다. 목록 호출이 403이면(범위로 목록을 못 부르는 경우의 가짜) 어댑터는 `primary` 하나만 쓸 수 있는 캘린더로 돌려주고 상태는 connected로 남는다(run M3 확인 결과에 따라 이 행을 확정).

## 첫 쓰임

**AC-016** (REQ-016) — 위젯 시험
- Given `offersCalendarDraft`가 참인 완료 업무(약속 `2026-12-05T14:00+09:00`, 끝 없음, 제목 "강남 미용실 커트"), 연결된 가짜 캘린더,
- When 업무 상세를 열면,
- Then [캘린더에 추가]와 기존 [캘린더 파일] 단추가 둘 다 있다. [캘린더에 추가] → 미리 보기에 "12월 5일 (토) 오후 2:00 ~ 오후 3:00"과 설명 문장 → 이때 `insert` 호출 0번 → [추가] → `insert` 1번, "개인에 넣었어요". 가짜가 실패하면 이유 문장과 [.ics 파일로 받기]. 같은 업무로 다시 누르면 "이미 넣은 일정이에요"와 [그래도 넣기]가 보인다. 캘린더 연결이 없거나 `offersCalendarDraft`가 거짓이면 [캘린더에 추가]가 없다(기존 `follow_up_test.dart` 통과).

**AC-017** (REQ-017) — core 시험 + 위젯 시험
- Given 가짜 일정: "팀 회의" 13:30~14:30, "점심" 12:00~13:00, "휴가"(12월 5일 종일), "저녁" 15:00~16:00(닿기만 함),
- When 14:00~15:00 일정의 미리 보기를 열면,
- Then "그 시간에 '팀 회의' 일정이 있어요"·"그 시간에 '휴가' 일정이 있어요"만 보이고 "점심"·"저녁"은 없다. 겹치는 일정이 다섯이면 셋만 보인다. 이 동안 서버로 가는 요청은 0번이다. 기기 캘린더와 구글 캘린더 가짜가 같은 "팀 회의"(같은 시작·끝, 제목 앞뒤 공백만 다름)를 둘 다 주면 줄은 하나만 보인다. 같은 종일 일정 "휴가"를 기기 가짜는 UTC 자정(`2026-12-05T00:00:00Z`~`2026-12-06T00:00:00Z`, 종일 표시)으로, Google 가짜는 `date: 2026-12-05`로 주면 둘 다 서울 날짜 00:00~24:00으로 바뀐 뒤 합쳐져 한 줄이다.

## 바쁜 구간

**AC-018** (REQ-018) — core 시험 + 위젯 시험
- Given 가짜 일정 40개(14일 안 35개, 15일 뒤 5개, 서로 겹치는 쌍 포함, 지금 진행 중인 일정 하나), `features`에 `busy_times`·`idempotency`, 실제(가짜 모드 아님) 캘린더 연결 override, 스위치 켜짐,
- When 업체 통화 업무를 `createWithOneResend`로 만들면,
- Then 아래와 같다.
  - 요청 본문 `busyTimes`는 합친 구간이 시작 순으로 최대 30개이고, 진행 중 일정의 구간은 지금으로 잘려 시작하며, 각 항목의 키는 `start`·`end`뿐이고 본문 어디에도 일정 제목 문자열이 없다. 종일 일정은 서울 날짜의 00:00~24:00 구간이다(가짜 기기 시간대를 UTC로 바꿔도 같다).
  - `targetKind`가 없는 요청도 업체로 보아 `busyTimes`가 있다. 업무 화면 직접 만들기(`NewCallScreen`의 [만들기])로 만든 요청도 `createWithOneResend`를 거쳐 본문에 `busyTimes`가 있고, `idempotency` 기능이 있으면 `Idempotency-Key`가 붙는다.
  - 예약 요청(`callAt` = 지금 + 20일)이면 창이 `callAt`부터 14일이다: 지금 + 3일의 일정은 없고 `callAt` + 2일의 일정은 있다.
  - 가짜 API가 첫 요청에 네트워크 오류를 주면 두 번째 요청의 본문(`busyTimes` 포함)과 `Idempotency-Key`가 첫 요청과 같고, 캘린더 읽기는 1번뿐이다.
  - 가짜 API가 400 `invalid_busy_times`를 주면 앱은 `busyTimes` 키가 없는 본문을 다른 `Idempotency-Key`로 1번 더 보내고 업무가 만들어진다. 사용자에게 보이는 오류 문장은 없다. 두 번째도 실패하면 지금의 실패 처리 그대로다.
  - 아래 각 경우에는 `busyTimes`가 없다: 사람 상대, `features`에 `busy_times` 없음, 스위치 꺼짐, 캘린더 `off`, 가짜 읽기가 2초를 넘김(가짜 시계, 업무는 그대로 만들어짐), 읽기 실패, 가짜 모드(AC-024).

## 서버

**AC-019** (REQ-019) — 서버 계약 시험
- Given 주입 시계 "지금",
- When `POST /v1/tasks`에 `busyTimes`를 넣어 보내면,
- Then 아래 표대로다. 201이면 `GET /v1/tasks/:id`·`GET /v1/tasks`·스트림 스냅샷에 `busyTimes` 키가 없고, 저장 파일에는 "저장" 열의 구간만 있다. 400이면 업무가 없다. 모양 검사(400)와 시계에 기대는 버리기는 둘 다 같은 키 찾기 뒤 `create` 안이다(모양 검사가 먼저).

| `busyTimes` | 결과 | 저장 |
|---|---|---|
| `[{start:"2026-12-05T14:00:00+09:00", end:"2026-12-05T15:00:00+09:00"}]` | 201 | 그 구간 |
| 같은 순간의 `Z` 표기 | 201 | 그 구간 |
| 30개 | 201 | 30개 |
| 31개 | 400(zod) | — |
| `start == end` | 400 `invalid_busy_times` | — |
| 25시간 구간 | 400 `invalid_busy_times` | — |
| 오프셋 없음 | 400 `invalid_busy_times` | — |
| 없는 날짜(`2026-12-32T10:00:00+09:00`) | 400 `invalid_busy_times` | — |
| 이미 끝난 구간 하나 + 앞으로의 구간 하나 | 201 | 앞으로의 구간만(끝난 것은 조용히 버림) |
| 보내는 사이 끝난 구간만(앱 시계 기준 `end` = 지금 + 1초, 서버 주입 시계는 지금 + 3초) | 201 | 없음(`busyTimes` 키 없음) |
| 16일 뒤 시작 | 201 | 없음 |
| `callAt` = 지금 + 20일, 구간 = `callAt` + 2일 | 201 | 그 구간(창이 `callAt` 기준) |
| `callAt` = 지금 + 20일, 구간 = 지금 + 1일 | 201 | 없음(걸 시각 전에 끝남) |
| 없음 | 201(지금과 같음) | — |

같은 키 행:
- 같은 `Idempotency-Key`·같은 본문을 두 번 보내되, 두 번째 전에 주입 시계를 구간이 끝난 뒤로 옮기면 두 번째는 200이고 첫 업무를 그대로 다시 준다(새 업무 없음, 400 없음).
- 같은 키에 `busyTimes`만 다른 본문은 422 `idempotency_key_reused`다.

지우기 행:
- 시뮬레이터 통화가 `completed`·`failed`·`canceled`가 되면 저장 파일에서 `busyTimes`가 사라진다.
- 예약 시간 바꾸기: `busyTimes`가 있는 `scheduled` 업무에 `POST /v1/tasks/:id/reschedule`을 보내면 200이고 저장 파일의 그 업무에 `busyTimes`가 없으며, 거는 시각의 지시문에 `# User is unavailable` 칸이 없다.
- 같은 키·같은 본문이고 모양이 틀린 `busyTimes`라도, 첫 요청이 (옛 판 서버에서) 업무를 이미 만든 상태를 가짜 저장소로 꾸미면 두 번째는 400이 아니라 200 재생이다(모양 검사가 같은 키 찾기 뒤).
- 재시작 복구: 진행 중(`in_progress`) 업무가 `busyTimes`와 함께 저장된 파일로 서비스를 새로 만들면(`recoverInterruptedTasks`), 그 업무는 `failed`이고 저장 파일에 `busyTimes`가 없다.
- `awaiting_approval`에 머문 업무: 주입 시계를 한 구간이 끝난 뒤로 옮기고 그 업무가 다시 저장되면 그 구간이 빠지고, 모두 끝나면 키가 없다.

**AC-020** (REQ-020) — 서버 계약 시험
- Given `busyTimes` 둘(12월 5일 14:00~15:00, 12월 6일 종일 00:00~24:00, 서울)이 있는 업무와 없는 업무,
- When `buildAgentInstructions(task, now)`를 `now` = 12월 2일로 부르면,
- Then 있는 업무의 지시문에 `# User is unavailable (Asia/Seoul)` 칸과 "12월 5일(토) 14:00~15:00", "12월 6일(일) 00:00~24:00"(design §7.2 꼴), 겹치면 확정하지 않고 다시 묻고 없으면 `request_user_approval`로 묻는다는 문장, 이유를 지어내지 않는다는 문장이 있다. 같은 업무를 `now` = 12월 5일 16:00으로 부르면(예약 업무가 거는 시각) 12월 5일 줄은 없고 12월 6일 줄만 있다. `now` = 12월 7일이면 칸 자체가 없다. 없는 업무의 지시문은 이 SPEC 전과 글자 하나 다르지 않다(기존 지시문 시험 통과).

**AC-021** (REQ-021) — 서버 계약 시험
- Given 시뮬레이터 서버와 로그 수집기,
- When `/v1/config`를 읽고 `busyTimes` 셋이 있는 업무를 만들면,
- Then `features`에 `busy_times`가 있고, 로그 줄에 `busyCount: 3`이 있으며 어떤 로그 줄에도 구간 시각 문자열("2026-12-05")이 없다. 앱: `features`에 `busy_times`가 없는 가짜 설정이면 `busyTimes`를 보내지 않는다(AC-018과 같은 행).

## 웹, 개인 정보, 가짜, AI 우선

**AC-022** (REQ-022) — 위젯 시험(플랫폼 가짜 = 웹)
- Given 웹 플랫폼 플래그, 가짜 모드 아님,
- When 연결 목록을 열면,
- Then 연락처·캘린더·메일(기기)은 "휴대폰 앱에서만 쓸 수 있어요", 구글 캘린더는 "휴대폰 앱에서 연결해 주세요"이고 [연결]이 없다. 위치 줄은 지금 규칙, 지도는 [지도에서 보기]가 `LaunchMode.platformDefault`로 웹 링크를 연다.

**AC-023** (REQ-023) — 구조 시험 + grep
- Given 저장소,
- When plan §D의 grep 셋과 `architecture_test.dart`를 돌리면,
- Then 기기 캘린더 패키지·`google_sign_in`을 가져오는 파일은 `app/lib/features/connections/calendar/` 안의 각 어댑터뿐이고, `accessToken`은 Google 어댑터 밖에 없으며, 서버 로그에 `busyTimes` 시각이 없다. `allowedCrossFeature`는 여전히 비어 있다. 서버 해석·요약 프롬프트(`prompts.ts`의 해석·계획·요약 함수)에 캘린더 관련 칸이 없다(통화 지시문만). 캘린더 동의 시트의 "밖으로 보내는 것" 문장이 spec REQ-003·REQ-023의 세 행선지(콜비 서버, 외부 AI 통화 모델 제공자, 상대 업체에 일부)를 모두 말한다(AC-003과 같은 단언).

**AC-024** (REQ-024) — 위젯 시험 + 단위 시험
- Given 검토 모드 선택 함수 `useFakeConnections({required bool flag, required bool release})`,
- When `(true,false)`·`(true,true)`·`(false,false)`로 부르면,
- Then 차례로 참·거짓·거짓이다. 그리고:
  - 배선: `fakeConnectionsEnabledProvider`의 기본 구현이 `useFakeConnections(flag: const bool.fromEnvironment('KOLBI_FAKE_CONNECTIONS'), release: kReleaseMode)` 한 곳이고, 다른 파일이 `KOLBI_FAKE_CONNECTIONS`를 읽지 않는다(grep: 그 문자열은 `app/lib/shell/connections.dart`에만).
  - `fakeConnectionsEnabledProvider`를 참으로 override하면 앱의 모든 화면(대화·업무 탭·내 정보·연결 화면)의 바탕에 "검토용 가짜 연결" 띠가 보이고(앱 `builder`), 캘린더 provider가 메모리 가짜(일정 셋)를 준다. 거짓이면 띠가 어디에도 없다.
  - 가짜 모드 + 서버 설정 `mode: "live"`, `features`에 `busy_times`, 가짜 캘린더 connected, 스위치 켜짐에서 업체 통화를 만들면 요청 본문에 `busyTimes` 키가 없고 가짜 캘린더 읽기는 0번이다. `mode: "practice"`여도 같다.
  - 가짜 모드에서 [캘린더에 추가] → [추가]는 가짜 캘린더의 메모리 목록에만 들어가고 실제 어댑터(기기·Google) 호출은 0번이다.
  - 모든 위젯 시험은 실제 어댑터를 만들지 않는다(실제 어댑터 생성자가 시험에서 불리면 실패하는 가드).

**AC-025** (REQ-025) — 위젯 시험 + grep
- Given `outcome.summary`에 "12월 9일 오후 4시로 바꿨어요"가 있고 `outcome.appointment`는 12월 5일 14:00인 업무,
- When 미리 보기를 열면,
- Then 시각은 12월 5일 오후 2:00(서버 AI 값)이다. `app/lib`·`packages/kolbi_core/lib`의 새 파일에 날짜·시각 낱말을 찾는 정규식(`시`, `오후`, `월`, `일`을 문장에서 찾는 패턴)이 없다(grep: `RegExp(` 를 새 파일에서 찾아 지도 인코딩 외에는 없음).

sync 주석(2026-12-03, 본문 기준은 바꾸지 않음):

- AC-001~AC-025 25/25 PASS. 시험 이름 대응 표와 명령 출력은 `progress.md` §E.2(출력 전문 `.moai/state/verify/SPEC-INTG-001/final/`, RED 원문 `red/`).
- 부분 확인: AC-006의 지도 열기 `lastUsedAt`은 코드(`openPlaceInMap`)로만, AC-008의 위치 `off`는 관문 단위 시험으로만(실제 검색 요청 본문을 보는 위젯 시험 없음), AC-012의 고른 뒤 링크 꼴은 `kolbi_core` `map_links_test`와 코드로만, AC-014의 앱 로그에 토큰이 없음은 grep으로만 확인했다. AC-009는 위젯·구조 시험으로만 통과했고 iOS·Android 기기 확인은 하지 못했다.
- AC-015: run 첫 확인에서 `calendarList`를 `calendar.events.owned`로 부를 수 없음이 드러나, "목록 호출이 403이면 primary" 행은 "목록을 부르지 않고 `primary` 하나를 돌려줌"으로 확인했다(범위는 넓히지 않음).
- AC-022: 지도는 `LaunchMode.platformDefault`가 아니라 기존 `UrlOpener`(url_launcher를 가져오는 유일한 파일)의 `externalApplication`으로 열린다. 웹에서는 새 탭이다. 판정의 나머지(웹 문구, [연결] 없음)는 그대로 통과.
- AC-019 수동 짝: 연습 서버(8899, 스크래치 `DATA_FILE`)에서 앞으로의 구간과 끝난 구간 → 201·앞으로의 구간만 저장, 오프셋 없는 구간 → 400 `invalid_busy_times`, 끝·취소·재시작(`failed interrupted`) 뒤 `busyTimes` 없음, 로그는 `busyCount`만(`final/practice-server-check.txt`).
- 계획과 다르게 한 점 23개는 `progress.md` §E.2 "계획과 다른 점"에 있다. 판정 기준을 바꾼 것은 없다.
- 오케스트레이터 확인과 소유자 웹 검토(2026-12-03, AI 키 없는 연습 서버 + `--dart-define=KOLBI_FAKE_CONNECTIONS=true` 디버그 웹 빌드, Chrome): 화면으로 본 AC는 AC-024(모든 화면 위 "검토용 가짜 연결" 띠, 가짜 모드에서 업체 통화를 걸어도 저장 파일에 `busyTimes` 없음·서버 로그 `busyCount` 0건), AC-002(내 정보 → 연결 앱 · 스킬의 기기·Google 묶음), AC-022(웹에서 연락처·위치·메일 "휴대폰 앱에서만 쓸 수 있어요"), AC-003·AC-013(구글 캘린더(가짜) 동의 시트의 읽는 것·쓰는 것·밖으로 보내는 것·보내지 않는 것 → 연결됨), AC-009·AC-018의 상세 설정(쓸 캘린더 "검토용 캘린더", 바쁜 시간 스위치), AC-004([연결 끊기]), AC-011(장소 후보 카드 지도 아이콘 → 새 탭의 카카오맵 검색 링크, 연습 장소라 장소 ID 없음). AC-016·AC-017([캘린더에 추가] 미리 보기·겹침)은 연습 서버에 AI 요약 `appointment`가 없고 업무 갱신이 실시간 스트림이라 탭 안 대체도 쓸 수 없어 화면으로 보지 못했고 위젯 시험으로만 확인했다. 소유자는 "이어서 진행"으로 답했고 고칠 것을 요청하지 않았다.
- 알려진 한계(병합 뒤 소유자 확인): 실기기 캘린더 권한·읽기·넣기(AC-009·AC-016), 실제 Google 로그인·권한·해제(AC-013·AC-004), 기기 지도 링크 두 꼴, 테스트 상태 OAuth 갱신 토큰 만료, 소유자 준비(OAuth 클라이언트 ID, `KOLBI_GOOGLE_IOS_CLIENT_ID`·`KOLBI_GOOGLE_SERVER_CLIENT_ID`, iOS URL 스킴), 병합 뒤 캘린더를 연결하면 실제 업체 통화 지시문에 바쁜 시간 칸이 들어감(AC-020), Gmail·Outlook은 SPEC-INTG-002.
