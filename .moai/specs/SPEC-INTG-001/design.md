# SPEC-INTG-001 설계

spec 0.1.0 기준. OD는 모두 권장값 (A)를 전제로 그렸다. OD-2를 (B)로 정하면 §4.3의 서버 보관 안을 본 설계로 올린다.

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
- 캘린더 어댑터 자리: `app/lib/features/connections/calendar/`(포트·기기 어댑터·Google 어댑터·가짜). 일정 넣기 단추가 있는 `features/calls`는 셸의 provider로만 닿는다.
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

| permission | enabled | needsReauth | 결과 |
|---|---|---|---|
| granted | true | false | connected |
| granted | true | true | needsReauth |
| granted | false | — | off |
| notAsked / denied | true·false | — | notConnected |
| permanentlyDenied | — | — | denied |
| unsupported | — | — | unsupported |

`gmail`·`outlook*`은 늘 `soon`, `deviceMail`은 늘 `infoOnly`. Google 캘린더의 `permission`은 "기기 안 연결 기록이 있고 조용한 권한 확인이 됨" = granted, 기록 없음 = notAsked, 웹 = unsupported.

### 3.2 kolbi_core `connections/busy_times.dart` (새)

```dart
class TimeRange { final DateTime start; final DateTime end; }   // UTC
class CalendarEventView { final DateTime start; final DateTime end; final bool allDay; final String title; }

/// REQ-018: 지금부터 [window] 안, 종일 일정은 서울 날짜의 00:00~24:00, 겹치거나 닿는 구간 합침, 앞에서 [max]개.
List<TimeRange> busyRangesFor(List<CalendarEventView> events,
    {required DateTime now, Duration window = const Duration(days: 14), int max = 30});

/// REQ-017: 일정 시각과 겹치는 일정, 시작 순, 최대 3개.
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

카카오 장소 ID 판단: 장소 검색 결과의 출처가 카카오일 때(`PlaceSearchSource`)의 `Place.id`(`packages/kolbi_core/lib/src/models/place_models.dart:51`, "Provider id"). 시뮬레이션 출처면 검색 링크.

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
| `connections.<id>.consented` | bool(동의 시트를 지남) |
| `connections.<id>.lastUsedAt` | ISO 문자열 |
| `connections.calendar.target` | `device:<캘린더 id>` 또는 `google:primary` |
| `connections.calendar.busyTimes` | bool(기본 true) |
| `connections.maps.app` | `kakao`·`google`·`device` |
| `connections.calendar.addedTaskIds` | 넣은 업무 id 목록(최근 50개, REQ-016) |
| `connections.google.linked` | bool(연결 기록, 토큰 아님) |

## 4. 연결 흐름

### 4.1 기기 연결(연락처·캘린더·위치)

```
[연결] → consented? ─아니오→ 동의 시트(REQ-003) ─[연결하기]→ consented=true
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
      → 성공: google.linked=true, enabled=true → 캘린더 목록 읽어 확인
      → 거절/취소: 상태 notConnected, 문장 "권한을 주지 않아 연결하지 않았어요"
쓸 때마다 → authorizationForScopes(scopes) (조용히) → accessToken → HTTP(Authorization: Bearer)
      → null 또는 401 → needsReauth (REQ-014), 자동 권한 화면 없음
[연결 끊기] → GoogleSignIn.instance.disconnect() → google.linked=false, enabled=false
```

`disconnect()`가 Google 쪽 권한을 거두는지는 패키지 문서에서 확인하지 못했다(research R4). run M3 첫 확인에서 확인하고, 거두지 못하면 "Google 계정 설정에서 콜비 권한을 지울 수 있어요" 안내 줄과 링크(`https://myaccount.google.com/permissions`, 확인하지 못함)를 더한다.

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
│ [검토용 가짜 연결]  ← 가짜 모드일 때만       │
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
│ 읽는 것: 고른 캘린더 일정의 시작·끝·제목(기기 안에서만) │
│ 쓰는 것: [추가]를 누른 일정 하나               │
│ 서버로 보내는 것: 업체 통화 때 바쁜 시간(시작·끝만) │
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

- 업무 만들기 출입구(대화 `startCallFromChat` 경로와 업무 화면 경로가 모두 쓰는 저장소 함수)에서 셸 provider `busyTimesForNewTask(targetKind)`를 부른다. 조건(REQ-018)이 맞지 않으면 `null`.
- 읽기: 연결된 캘린더(기기·Google 둘 다면 둘 다) → `busyRangesFor` → 2초 제한(`Future.timeout`), 실패·초과면 `null`.
- 요청 본문: `"busyTimes": [{"start":"2026-12-05T05:00:00Z","end":"2026-12-05T06:00:00Z"}]`.
- 예약 업무(SCHED-001 `callAt`)도 만들 때 한 번 보낸다. 거는 시각에 다시 읽지 않는다(서버는 기기 캘린더에 닿지 않음).

### 7.2 서버

`server/src/http/schemas.ts:6` `CreateTaskBody`:

```ts
busyTimes: z.array(z.object({ start: z.string().max(40), end: z.string().max(40) })).max(30).optional(),
```

- `server/src/domain/busyTimes.ts`(새): `validBusyTimes(list, now)` — 오프셋 있는 ISO(SCHED-001 `validCallAt`의 꼴·달력 왕복 검사 재사용, `server/src/domain/schedule.ts`), `start < end`, 길이 ≤ 24시간, `end > now`이고 `start < now + 15일`. 하나라도 어긋나면 400 `invalid_busy_times`(메시지 "바쁜 시간 형식이 맞지 않아요").
- `CallTask.busyTimes?: { start: string; end: string }[]`(`server/src/domain/types.ts`), `publicTask`에서 뺌, 끝난 상태로 바뀔 때 지움(`callService` 전이 한 곳).
- 같은 키 지문(`server/src/domain/idempotency.ts`)에 `busyTimes` 포함.
- `buildAgentInstructions`(`prompts.ts:30`)의 `# Conditions` 다음(`:46` 근처)에:

```
# User is unavailable (Asia/Seoul)
- 12월 5일(토) 14:00~15:00
...
Do not confirm a time that overlaps these ranges. Ask for another time. If no non-overlapping time is offered, ask the user with request_user_approval.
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
- 검토 모드: `const bool.fromEnvironment('KOLBI_FAKE_CONNECTIONS') && !kReleaseMode`일 때 셸 provider가 메모리 가짜 캘린더(오늘부터 사흘 동안 일정 셋, 제목 "팀 회의"·"치과"·"점심")와 가짜 Google 인증(늘 성공)을 쓴다.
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
