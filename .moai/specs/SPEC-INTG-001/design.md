# SPEC-INTG-001 설계

spec 0.1.2 기준(plan-audit 1·2회차 반영). OD는 모두 권장값 (A)를 전제로 그렸다. OD-2를 (B)로 정하면 §4.3의 서버 보관 안을 본 설계로 올린다.

## 1. 전체 모양

```
[연결 화면(features/connections)] ──읽음──▶ [셸 connections.dart: 연결 목록 provider]
        │                                         │ 모음(셸은 기능을 가져올 수 있음)
        │                                         ├─ ContactsPort (features/assistant/contacts, SCHED-001)
        │                                         ├─ LocationReader (features/places/location, PLACE-001)
        │                                         ├─ CalendarPort ─┬─ DeviceCalendarAdapter (device_calendar_plus)
        │                                         │                └─ GoogleCalendarAdapter (google_sign_in + http)
        │                                         └─ MapLauncher (url_launcher)
        ▼
[연결 관문 ConnectionGate] ── 모든 쓰임이 거침 ──▶ 일정 넣기(features/calls follow-up), 바쁜 구간(셸 → 업무 만들기),
                                                    지도 열기(features/places), 연락처 찾기(features/assistant)
[kolbi_core connections/]: 모델·상태 계산·바쁜 구간 합치기·겹침·지도 링크·일정 초안 (순수)
[서버]: POST /v1/tasks busyTimes → 업무(비공개 칸) → buildAgentInstructions "# User is unavailable"
```

## 2. 파일 자리와 기능 간 import 규칙

`app/test/architecture_test.dart:8`의 `allowedCrossFeature`는 비어 있다. 기능이 셸을 가져오는 일은 이미 있다(`app/lib/features/calls/presentation/approval_listener.dart:7-8`), 셸이 기능을 가져오는 일도 있다(`app/lib/shell/chat_cards.dart:15`가 `place_search.dart`를, `place_search.dart:16`이 위치 읽기 provider를 둠).

- 새 기능 `app/lib/features/connections/`: 연결 화면, 상세, 동의 시트, 일정 미리 보기 시트. 셸만 가져온다.
- 셸 `app/lib/shell/connections.dart`: 연결 목록 provider, `ConnectionGate`, 쓰임 provider(일정 넣기·바쁜 구간·지도 열기). 셸이 `features/assistant/contacts`·`features/places/location`·캘린더 어댑터를 모은다.
- 캘린더 어댑터 자리: `app/lib/features/connections/calendar/`(포트·기기 어댑터·Google 어댑터·가짜). 일정 넣기 단추가 있는 `features/calls`는 셸로만 닿는다: 셸 `connections.dart`의 `openCalendarAddSheet(BuildContext, CallTask)`가 `features/connections/calendar_add_sheet.dart`의 시트를 연다(셸은 기능을 가져올 수 있음). `follow_up_actions.dart`는 이 셸 함수와 "연결된 캘린더가 있나" provider만 가져온다.
- 셸 ↔ `features/connections` 사이의 서로 가져오기(셸이 어댑터·시트를, 기능이 셸 provider를)는 의도다. `architecture_test.dart`는 기능↔기능만 막으며, 지금도 셸과 기능은 서로 가져온다(위 두 예). 다트는 라이브러리 순환 import를 허용한다.
- CHAT-005의 `showChatConnectionsSheet`(`chat_menus.dart:226`)는 셸의 공용 목록 위젯을 시트로 감싸게 바꾼다. 목록 위젯은 `features/connections`가 아니라 셸에 두어 `features/assistant`가 가져올 수 있게 한다(`app/lib/shell/connections_list.dart`).

## 3. 데이터

### 3.1 kolbi_core `connections/connection.dart` (새)

```dart
enum ConnectionId { deviceContacts, deviceCalendar, location, maps, deviceMail,
                    googleCalendar, gmail, outlookMail, outlookCalendar }
enum ConnectionGroup { device, google, soon }
enum ConnectionState { connected, notConnected, denied, off, needsReauth, unsupported, soon, infoOnly }

/// OS 권한·앱 스위치·동의를 하나의 상태로(REQ-001). 표 시험 대상.
ConnectionState connectionStateFor({
  required PermissionView permission,   // granted | notAsked | denied | permanentlyDenied | unsupported
  required bool enabled,                // 앱 안 사용 스위치
  bool needsReauth = false,
});

class ConnectionInfo {
  final ConnectionId id; final ConnectionGroup group; final ConnectionState state;
  final String title;          // "캘린더", "구글 캘린더"
  final List<String> reads;    // "일정의 시작·끝·제목(기기 안에서만)"
  final List<String> writes;   // "콜비가 만든 일정 하나(누를 때만)"
  final List<String> sends;    // "바쁜 시간(시작·끝만)을 콜비 서버로"
  final DateTime? lastUsedAt;
}
```

상태 표(AC-001):

기기 연결(연락처·캘린더·위치):

| permission | enabled | 결과 |
|---|---|---|
| granted | true | connected |
| granted | false | off(끊기의 결과) |
| notAsked / denied | true·false | notConnected |
| permanentlyDenied | — | denied |
| unsupported | — | unsupported |

Google 캘린더(입력: `linked`, `lastCheck` = ok·failed·none, 플랫폼·설정):

| 웹 또는 클라이언트 ID 없음 | linked | lastCheck | 결과 |
|---|---|---|---|
| 예 | — | — | unsupported |
| 아니오 | false | — | notConnected(끊기의 결과, 거절의 결과) |
| 아니오 | true | ok·none | connected |
| 아니오 | true | failed | needsReauth |

`lastCheck`는 조용한 권한 확인(`authorizationForScopes`)이나 API 호출이 끝날 때마다 기기 안에 남긴다(성공 → ok, 권한 실패 = 조용한 확인 null·API 401·403 → failed). 네트워크 오류·제한 시간 초과·5xx는 `lastCheck`를 바꾸지 않는다(오프라인이 `needsReauth`로 보이지 않게). 오프라인에서 `authorizationForScopes`가 null을 주는지 예외를 던지는지는 run M3 첫 확인(plan §A.3-2)이며, 예외면 네트워크 오류로 본다. 목록은 이 값만 읽고 네트워크를 쓰지 않는다. 구글 캘린더 상세를 열 때 한 번 확인한다. `gmail`·`outlook*`은 늘 `soon`, `deviceMail`은 늘 `infoOnly`.

### 3.2 kolbi_core `connections/busy_times.dart` (새)

```dart
class TimeRange { final DateTime start; final DateTime end; }   // UTC
class CalendarEventView { final DateTime start; final DateTime end; final bool allDay; final String title; }

/// REQ-018: [callTime](예약은 callAt, 아니면 지금)부터 [window] 안. 종일 일정은 서울 날짜의 00:00~24:00(+09:00 고정,
/// 기기 시간대와 상관없음). 겹치거나 닿는 구간 합침, callTime보다 먼저 시작한 구간은 callTime으로 자름, 앞에서 [max]개.
List<TimeRange> busyRangesFor(List<CalendarEventView> events,
    {required DateTime callTime, Duration window = const Duration(days: 14), int max = 30});

/// REQ-017: 기기·Google에서 온 같은 일정(시작·끝 분 단위 + 앞뒤 공백 뺀 제목이 같음)을 하나로.
/// 차례: 각 어댑터가 종일 일정을 서울 날짜 00:00~24:00(+09:00) 구간으로 바꾼 **뒤** 합친다
/// (Android는 UTC 자정, Google은 date만 주는 등 표현이 달라도 같은 값이 됨, 플랫폼 표현은 확인하지 못함).
List<CalendarEventView> dedupeEvents(List<CalendarEventView> events);

/// REQ-017: 일정 시각과 겹치는 일정(dedupe 뒤), 시작 순, 최대 3개.
List<CalendarEventView> overlapping(List<CalendarEventView> events, TimeRange appointment, {int max = 3});
```

### 3.3 kolbi_core `connections/map_links.dart` (새)

```dart
enum MapApp { kakao, google, device }
/// REQ-011. placeId는 카카오에서 온 장소일 때만.
Uri mapLinkFor(MapApp app, {required String name, String? address, String? kakaoPlaceId, required bool isIos});
```

| app | 조건 | 링크 |
|---|---|---|
| kakao | kakaoPlaceId 있음 | `https://map.kakao.com/link/map/{id}` |
| kakao | 없음 | `https://map.kakao.com/link/search/{인코딩(이름 주소)}` |
| google | — | `https://www.google.com/maps/search/?api=1&query={인코딩(이름 주소)}` |
| device | iOS | `https://maps.apple.com/?q={인코딩(이름 주소)}` (확인하지 못한 꼴, research R5) |
| device | Android | `geo:0,0?q={인코딩(이름 주소)}` (확인하지 못한 꼴, research R5) |

카카오 장소 ID 판단: 출처는 `Place`가 아니라 `PlaceSearchResult.source`(`packages/kolbi_core/lib/src/models/place_models.dart:112`)에 있다. 그래서 `PlaceDetailSheet.show(context, place)`(`app/lib/features/places/place_detail_sheet.dart:15`)를 `show(context, place, {required PlaceSearchSource source})`로 바꾸고 호출처 두 곳(`place_search_screen.dart:101`, `place_candidates_card.dart:184`)이 지금 결과의 출처를 넘긴다. 후보 카드 안 줄의 [지도에서 보기]도 같은 출처를 쓴다. 출처가 `kakao`일 때만 `Place.id`(`:51`, "Provider id")를 카카오 장소 ID로 쓰고, `simulated`·`unknown`이면 검색 링크.

기기 지도 링크 두 꼴은 run M5에서 iOS 시뮬레이터·Android 에뮬레이터로 열어 보고 결과를 progress에 적는다(열리지 않으면 Google 지도 웹 링크로 바꿈).

### 3.4 kolbi_core `connections/calendar_draft.dart` (새)

```dart
class CalendarEventDraft { final String title; final DateTime start; final DateTime end; final String note; final String taskId; }
/// REQ-016·025: offersCalendarDraft가 참일 때만. buildCalendarDraft(follow_up.dart:45)와 같은 규칙
/// (제목이 비면 "{상대} 일정", 끝이 없으면 60분)을 공용 도우미로 뽑아 둘이 같이 쓴다.
CalendarEventDraft calendarEventDraftFor(CallTask task);
```

### 3.5 기기 안 기록(`shared_preferences`, 키 접두사 `connections.`)

| 키 | 값 |
|---|---|
| `connections.<id>.enabled` | bool |
| `connections.<id>.consentVersion` | int(동의한 문장 판, 없으면 동의 안 함. 지금 판과 다르면 다시 물음, REQ-003) |
| `connections.<id>.lastUsedAt` | ISO 문자열 |
| `connections.calendar.target` | `device:<캘린더 id>` 또는 `google:primary` |
| `connections.deviceCalendar.readIds` | 쓸 캘린더(읽을 기기 캘린더 id 목록). 처음 연결 때 `readOnly`·`hidden`이 아닌 캘린더로 기록, 빈 목록이면 읽지 않음(sync 감사 1차 M1) |
| `connections.calendar.busyTimes` | bool(기본 true) |
| `connections.maps.app` | `kakao`·`google`·`device` |
| `connections.calendar.addedTaskIds` | 넣은 업무 id 목록(최근 50개, REQ-016) |
| `connections.google.linked` | bool(연결 기록, 토큰 아님) |
| `connections.google.lastCheck` | `ok`·`failed`(마지막 조용한 확인, 없으면 none) |

## 4. 연결 흐름

### 4.1 기기 연결(연락처·캘린더·위치)

```
[연결] → consentVersion == 지금 판? ─아니오→ 동의 시트(REQ-003) ─[연결하기]→ consentVersion=지금 판
        └예────────────────────────────────────────┐
        OS 권한 상태 → notAsked면 request() → granted면 enabled=true → 상태 다시 계산
        permanentlyDenied → "휴대폰 설정에서 허용해 주세요" + [설정 열기]
[연결 끊기] → 확인 → enabled=false (OS 권한 그대로, [설정 열기] 안내, OD-9)
```

연락처·위치의 동의 시트는 기존 것(`contacts_consent_sheet.dart`, `location_consent_sheet.dart`)을 그대로 띄우고, 캘린더 동의 시트만 새로 만든다.

### 4.2 Google 캘린더(OD-2 (A))

```
[연결] → 동의 시트 → GoogleSignIn.instance.authenticate()          (사용자 화면)
      → user.authorizationClient.authorizeScopes([calendar.events.owned])
      → 성공: google.linked=true, lastCheck=ok → 캘린더 목록(또는 primary) 읽어 확인
      → 거절/취소: linked=false → notConnected, 문장 "권한을 주지 않아 연결하지 않았어요"
쓸 때마다 → authorizationForScopes(scopes) (조용히) → accessToken → HTTP(Authorization: Bearer)
      → 성공 → lastCheck=ok / null·401·403 → lastCheck=failed → needsReauth (REQ-014), 자동 권한 화면 없음
      → 네트워크·시간 초과·5xx → lastCheck 그대로, "지금은 Google 캘린더에 닿지 않아요"
상세 열기 → 조용한 확인 한 번 → lastCheck 갱신 (목록 열기는 네트워크 없음)
[연결 끊기] → GoogleSignIn.instance.disconnect() 시도 → (결과와 상관없이) google.linked=false, lastCheck 지움 → notConnected
             동의 기록(consentVersion)은 남김
```

`disconnect()`가 Google 쪽 권한을 거두는지는 패키지 문서에서 확인하지 못했다(research R4). REQ-004는 "해제를 시도한다"로만 약속한다. run M3 첫 확인에서 확인하고, 거두지 않으면 끊기 뒤 "Google 계정 설정에서도 콜비 권한을 지울 수 있어요" 안내 줄과 링크(`https://myaccount.google.com/permissions`, 확인하지 못함)를 보인다.

캘린더 목록: `calendar.events.owned` 범위로 `calendarList`를 부를 수 있는지 확인하지 못했다(research R3은 범위 설명만 읽음). run M3 첫 확인에서 가짜가 아닌 문서로 확인하고, 안 되면 목록을 부르지 않고 `calendars/primary/events`만 읽고 넣는다(넣을 곳 고르기는 "구글 캘린더 · 기본" 하나). 범위를 넓혀야만 한다면 OD-4를 다시 결정한다.

반복 일정: Google 읽기는 `singleEvents=true`로 회차를 펼친다. 기기 어댑터도 구간 안의 회차를 돌려줘야 한다(`CalendarPort` 계약, REQ-009). `device_calendar_plus`가 회차를 펼쳐 주는지는 run M3 첫 확인이다(웹 검색 요약에 "recurring instances" 언급이 있었으나 원문은 읽지 않음, research R2). 펼쳐 주지 않으면 blocker 보고.

기기·Google 중복: 기기 캘린더에 같은 Google 계정이 동기화되어 있으면 같은 일정이 두 어댑터에서 온다. 겹침 표시는 `dedupeEvents`(design §3.2)로 하나로 합치고, 바쁜 구간은 합치기로 이미 하나가 된다.

Google Calendar API(쓰는 것만):

| 일 | 요청 |
|---|---|
| 캘린더 목록 | `GET https://www.googleapis.com/calendar/v3/users/me/calendarList?minAccessRole=owner` |
| 일정 읽기 | `GET .../calendars/{id}/events?timeMin=&timeMax=&singleEvents=true&orderBy=startTime&fields=items(start,end,summary)` |
| 일정 넣기 | `POST .../calendars/primary/events` 본문 `{summary, description, start:{dateTime}, end:{dateTime}}` |

주소·매개 변수 이름은 공개 API 문서의 일반 꼴이며 이 계획에서 문서를 다시 읽지 않았다(research R4, run M3에서 확인).

### 4.3 대안: 서버 보관(OD-2 (B)을 고를 때만)

- 앱: `authorizeServer(scopes)` → 서버 인증 코드 → `POST /v1/connections/google/exchange`.
- 서버: `GOOGLE_OAUTH_CLIENT_ID`·`GOOGLE_OAUTH_CLIENT_SECRET`로 교환, 갱신 토큰을 `INTEGRATION_TOKEN_KEY`(32바이트, base64)로 AES-256-GCM 암호화해 `CONNECTIONS_FILE`(기본 `DATA_FILE` 옆 `connections.json`)에 둠. 키가 없으면 기능을 켜지 않음(`features`에 없음).
- 서버 경로: `GET /v1/connections`, `DELETE /v1/connections/google`(Google 해지 끝점 호출 뒤 파일에서 지움), 일정 넣기·읽기 경로.
- 남는 문제: 사용자 구분이 `API_TOKEN` 하나뿐(R-19), 대행 검토 소유자 결정 1 재확인, 가짜 Google 서버(시험용 `GOOGLE_API_BASE_URL`).

## 5. 연결 화면(글 그림)

```
┌ 연결 앱 · 스킬 ─────────────────────────┐
│ (가짜 모드면 앱 맨 위에 늘 "검토용 가짜 연결" 띠, §9) │
│ 기기                                       │
│  👤 연락처        연결됨 · 오늘 오후 3:10에 씀 > │
│  📅 캘린더        연결 안 됨                  > │
│  📍 위치          권한 거부                   > │
│  🗺 지도          카카오맵으로 열어요          > │
│  ✉ 메일          읽기 없음                    > │
│ Google                                     │
│  📅 구글 캘린더    다시 연결해 주세요           > │
│  🗺 구글 지도      지도 앱 고르기에서 써요       > │
│ 곧 연결할 수 있어요 (3) ▾                    │
│  Gmail · Outlook 메일 · Outlook 캘린더  준비 중 │
│ 연결하지 않은 앱의 정보는 읽지 않아요            │
└────────────────────────────────────────────┘

┌ 캘린더 ─────────────────────────────────┐
│ 상태: 연결됨                                │
│ 읽는 것: "쓸 캘린더"로 고른 캘린더 일정의 시작·끝·제목(기기 안에서만) │
│ 쓰는 것: [추가]를 누른 일정 하나               │
│ 밖으로 보내는 것: 업체에 전화할 때 바쁜 시간대(시작·끝만, │
│   제목 없음)를 콜비 서버와 통화를 거는 AI(외부 AI 통화   │
│   모델 제공자)에게 알려요. 상대 업체에는 그 시간이 어렵다고 │
│   만 말해요                                  │
│ 보내지 않는 것: 일정 제목·장소·참석자            │
│ 넣을 캘린더: [개인 ▾]                         │
│ 통화할 때 바쁜 시간 알려 주기  [● 켜짐]          │
│ [연결 끊기]   [설정 열기]                      │
└────────────────────────────────────────────┘
```

일정 미리 보기 시트:

```
┌ 캘린더에 추가 ─────────────────────────────┐
│ 강남 미용실 커트                              │
│ 12월 5일 (토) 오후 2:00 ~ 오후 3:00            │
│ 넣을 곳: [구글 캘린더 · 기본 ▾]                 │
│ ⚠ 그 시간에 '팀 회의' 일정이 있어요              │
│ AI 비서가 통화에서 확인한 내용으로 만든 일정이에요   │
│ [취소]                              [추가]   │
└────────────────────────────────────────────┘
```

접근성: 줄마다 `Semantics(label: "{이름}, {상태 글}")`, 상태는 글자로도 보임(색만으로 구분하지 않음), 글자 배율 1.5에서 360 폭 넘침 없음(기존 `font_overflow_test.dart` 방식).

## 6. 지도 열기

- 단추 자리: 장소 상세 시트(`app/lib/features/places/place_detail_sheet.dart`)와 대화 장소 후보 카드(`app/lib/features/places/chat/place_candidates_card.dart`)의 각 장소 줄 오른쪽 아이콘 [지도에서 보기].
- `MapLauncher.open(Uri)`: `launchUrl(uri, mode: LaunchMode.externalApplication)` → false면 `launchUrl(webFallback, mode: LaunchMode.platformDefault)`. `geo:`·Apple 지도 링크가 실패하면 Google 지도 웹 링크로.
- 열 때 `connections.maps.lastUsedAt`을 바꾼다. 위치는 보내지 않는다.

## 7. 바쁜 구간

### 7.1 앱

- 붙이는 자리: 대화(`startCallFromChat`, `chat_call_start.dart:72`)와 계획 카드(`plan_card_screen.dart:103`)는 `createWithOneResend`(`chat_call_start.dart:32`)를 부른다. 업무 화면 직접 만들기(`new_call_screen.dart:57-76`, 라우터 `app_router.dart:46`·`:161`에서 열림)는 지금 `callsControllerProvider.notifier.create`를 바로 부르고 키·재전송이 없다. 이 SPEC에서 이 경로도 `createWithOneResend`를 거치게 바꿔 출입구를 하나로 만든다(바쁜 구간과 함께 같은 키 한 번 다시 보내기도 얻음). run M5에서 grep으로 `calls.create`의 다른 직접 호출이 없음을 확인한다. `kolbi_core` 저장소(`calls_repository.dart:44`)는 앱 셸 provider를 부를 수 없으므로 저장소에서 붙이지 않는다.
- 차례(한 번만 계산, S1):
  ```
  createWithOneResend(calls, request, server, busy):
    withBusy = request.withBusyTimes(await busy(request))   // 키 붙이기 전, 한 번
    keyed    = withBusy.withIdempotencyKey(newKey())        // busyTimes를 그대로 복사
    try create(keyed) / 네트워크 오류 → create(keyed)        // 같은 객체, 다시 계산하지 않음
    on ApiException(code: invalid_busy_times) → create(request.withBusyTimes(null).withIdempotencyKey(newKey()))  // 한 번만
  ```
  `busy`는 셸 `busyTimesForNewTask`(features/calls가 셸을 가져오는 것은 허용). 조건(REQ-018)이 맞지 않으면 `null`. `idempotency` 기능이 없는 옛 서버는 키·다시 보내기가 없지만 `busy_times`도 없으므로 구간을 싣지 않는다.
- `NewCallRequest`(`call_models.dart:463`)에 `busyTimes`(`List<TimeRange>?`), `withBusyTimes`, `withIdempotencyKey`(`:504` 부근, 필드를 하나씩 복사하므로 `busyTimes` 줄을 더함), `toJson`(`null`이면 키 없음).
- 읽기: 실제 캘린더(기기·Google 둘 다면 둘 다, 가짜 모드면 읽지 않음) → `busyRangesFor(callTime: request.callAt ?? now)` → 2초 제한(`Future.timeout`), 실패·초과면 `null`.
- 요청 본문: `"busyTimes": [{"start":"2026-12-05T05:00:00Z","end":"2026-12-05T06:00:00Z"}]`.
- 예약 업무(SCHED-001 `callAt`)도 만들 때 한 번, `callAt` 기준 창으로 보낸다. 거는 시각에 다시 읽지 않는다(서버는 기기 캘린더에 닿지 않음). 그 사이 바뀐 일정은 반영되지 않는다(OD-11 대가).

### 7.2 서버

`server/src/http/schemas.ts:6` `CreateTaskBody`:

```ts
busyTimes: z.array(z.object({ start: z.string().max(40), end: z.string().max(40) })).max(30).optional(),
```

- `server/src/domain/busyTimes.ts`(새), 두 함수로 나눔(M1):
  - `busyTimesShapeOk(list)`: 시계와 상관없음. `create` 안 맨 앞, 같은 키 찾기 뒤(`invalid_call_at` 검사 옆)에서 부른다. 같은 키 재전송이 먼저 재생되므로, 소유자 서버가 다시 켜지는 사이 판이 섞여도 업무가 둘이 되지 않는다. 오프셋 있는 ISO + 달력 왕복(SCHED-001 `validCallAt`의 꼴 검사 부분을 시계 없이 쓰도록 뽑아 같이 씀, `server/src/domain/schedule.ts:39`), `start < end`, 길이 ≤ 24시간. 어긋나면 400 `invalid_busy_times`("바쁜 시간 형식이 맞지 않아요"), 업무 없음.
  - `keepBusyTimes(list, callTime)`: 시계에 기댐. `end > callTime`이고 `start < callTime + 15일`인 구간만 남김(나머지는 조용히 버림, 거절 없음). `callTime` = `callAt ?? now`. `create` 안, 같은 키 찾기 뒤에서 부른다(`callService.ts:341-345`의 `invalid_call_at` 검사와 같은 자리). 남는 것이 없으면 저장하지 않음.
- 같은 키 재전송은 `createOnce`의 찾기가 먼저라 이미 만든 업무를 200으로 다시 준다(그 사이 구간이 끝나도). 지문(`server/src/domain/idempotency.ts:29`, 파싱된 본문 전체)에 `busyTimes`가 들어가며 업무에 저장된 지문과 비교하므로 뒤에 구간을 지워도 재생은 그대로다.
- `CallTask.busyTimes?: { start: string; end: string }[]`(`server/src/domain/types.ts`), `publicTask`(`app.ts:62`)에서 뺌.
- 지우기(S2): `persist`(`callService.ts:975`) 한 곳에서. 저장 직전에 업무가 `TERMINAL_STATUSES`면 `busyTimes`를 지우고, 아니면 주입 시계 `this.clock()` 기준 `end ≤ 지금`인 구간을 빼며 비면 지운다(지금 `persist`는 `updatedAt`에 전역 `now()`를 쓰므로(`callService.ts:977`) 구간 판단만은 `this.clock()`을 쓰게 한다). 예약 시간 바꾸기 `reschedule`(`:385`)은 `callAt`을 바꾼 뒤 `busyTimes`를 지우고 저장한다(창이 새 시각과 맞지 않음). 재시작 복구 `markInterrupted`(`:220-227`)는 `transition`을 거치지 않고 `status = "failed"`를 넣은 뒤 `persist`를 부르므로(`:226`) 같이 지워진다. 오래 `awaiting_approval`에 있는 업무도 구간이 지나는 대로 줄어든다.
- `buildAgentInstructions(task, now)`(`prompts.ts:30`, 이미 `now`를 받음)의 `# Conditions` 다음(`:46` 근처)에, `now`(예약 업무는 거는 시각) 이전에 끝난 구간을 뺀 뒤 남은 것만(없으면 칸 없음):

```
# User is unavailable (Asia/Seoul)
- 12월 5일(토) 14:00~15:00
...
Do not confirm a time that overlaps these ranges. Ask for another time. If no non-overlapping time is offered, ask the user with request_user_approval. Only say that the time is difficult; do not invent a reason.
```

- `features`: `"busy_times"`(늘, 서버가 이 칸을 알면). 로그: `{taskId, busyCount}`.
- 규칙 해석기 경로(키 없음)도 같은 지시문을 쓴다(지시문은 해석기와 상관없음).

## 8. 웹

| 연결 | 웹 상태 |
|---|---|
| 연락처·캘린더·메일(기기) | `unsupported` "휴대폰 앱에서만 쓸 수 있어요" |
| 구글 캘린더 | `unsupported` "휴대폰 앱에서 연결해 주세요" |
| 위치 | 지금처럼 브라우저 권한 |
| 지도 | 새 탭(`LaunchMode.platformDefault`), 기기 지도는 Google 지도 웹으로 |

가짜 모드(OD-10)에서는 웹에서도 캘린더·구글 캘린더가 가짜로 `connected`가 될 수 있다(검토용).

## 9. 가짜와 검토 모드

- 시험: `CalendarPort`·`GoogleAuth`(작은 포트: `authenticate`, `authorize`, `silentToken`, `disconnect`)·`MapLauncher`·`ConnectionPrefs`의 가짜를 Riverpod override로. Google HTTP는 `http` `MockClient`(패키지 `http/testing.dart`, 이미 쓰는 의존)로 요청 꼴과 401 처리를 본다.
- 검토 모드: 판단은 셸 `fakeConnectionsEnabledProvider` 하나이며 기본 구현은 `useFakeConnections(flag: const bool.fromEnvironment('KOLBI_FAKE_CONNECTIONS'), release: kReleaseMode)`다. 참이면 셸 provider가 메모리 가짜 캘린더(오늘부터 사흘 동안 일정 셋, 제목 "팀 회의"·"치과"·"점심")와 가짜 Google 인증(늘 성공)을 쓴다.
- 가짜 모드의 안전장치(M2): (1) `busyTimesForNewTask`는 가짜 모드면 캘린더를 읽지 않고 늘 `null`을 준다. 앱이 어느 서버(연습·실제 `mode: live`)에 붙어 있어도 지어낸 일정이 통화 지시문에 들어가지 않는다. (2) 가짜 [추가]는 가짜 캘린더의 메모리 목록에만 들어간다. (3) 앱 바탕(`app/lib/app.dart:24`의 `MaterialApp.router` `builder`, 지금 `ScheduledCallAlarms`로 감싸는 자리)에서 모든 화면 위에 "검토용 가짜 연결" 띠를 늘 보인다(연결 화면만이 아님).
- 서버 가짜: 바쁜 구간은 서버가 외부에 닿지 않으므로 시뮬레이터 통화 + 지시문 문자열 단언으로 충분하다.

## 10. 개인 정보 정리

| 데이터 | 기기 안 | 서버 | AI 모델 | 로그 |
|---|---|---|---|---|
| 일정 제목 | 메모리(미리 보기·겹침) | 없음 | 없음 | 없음 |
| 일정 시작·끝 | 메모리 | 바쁜 구간(업무 끝나면 지움) | 통화 모델 지시문(구간만) | 개수만 |
| Google 토큰 | 메모리(쓸 때만) | 없음 | 없음 | 없음 |
| 연락처 | SCHED-001 규칙 그대로 | 고른 번호 하나 | 없음 | 없음 |
| 위치 | 지금 장소 검색 경로 | 검색 요청의 좌표(PLACE-001) | 없음 | 없음 |
| 연결 상태·마지막 사용 | `shared_preferences` | 없음 | 없음 | 없음 |

## 11. INTG-002로 넘기는 연결 지점

- `ConnectionId.gmail`·`outlookMail`·`outlookCalendar`는 모델에 이미 있고 `soon`이다. INTG-002는 상태 계산과 상세만 더한다.
- `CalendarPort`에 `OutlookCalendarAdapter`(Microsoft Graph)를 더하면 일정 넣기·겹침·바쁜 구간이 그대로 돈다.
- 메일은 새 `MailReadPort`(INTG-002)와 서버 AI 요약 경로(메일 글은 데이터로만, R-20)가 필요하다.
