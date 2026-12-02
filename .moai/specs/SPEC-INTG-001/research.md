# SPEC-INTG-001 조사 기록

base `d1c2344`. 코드 사실은 이 작업 트리에서 직접 읽거나 grep으로 확인했다. 외부 사실은 2026-12-02에 아래 주소를 읽은 결과이며, 읽지 않고 알고 있던 것은 "확인하지 못함"으로 표시한다. 패키지는 받지 않았다(pub.dev 페이지만 읽음, 로컬 pub 캐시 목록만 봄).

## R1. 코드에서 확인한 지금 상태

| 사실 | 위치 |
|---|---|
| [+] 연결 시트: 위치 한 줄 실제, 일곱 줄 "준비 중", "곧 연결할 수 있어요 (7)" | `app/lib/features/assistant/chat_menus.dart:209-221`, `:226-350` |
| 위치 줄은 읽기만(`request` 없음) | `app/lib/shell/chat_cards.dart:376-397` `ChatLocationPort` |
| "내 정보"의 "연결 앱 · 스킬"은 눌리지 않음(서버 연결만 눌림) | `app/lib/features/me/me_screen.dart:22-26`, `:53-58` |
| 연락처 포트·어댑터·동의 시트·고르기 카드 | `app/lib/features/assistant/contacts/`(`contacts_port.dart`, `platform_contacts.dart`, `contacts_consent_sheet.dart`, `contact_pick_card.dart`) |
| 기능 간 import 허용 목록이 비어 있음 | `app/test/architecture_test.dart:8` |
| 셸이 기능의 위치 provider를 가져옴 | `app/lib/shell/chat_cards.dart:15`, `app/lib/shell/place_search.dart:16` |
| `.ics` 공유와 조건 | `app/lib/features/calls/presentation/widgets/follow_up_actions.dart:109`, `:143-146`; `packages/kolbi_core/lib/src/follow_up.dart:37-45` |
| 약속 정보는 서버 AI 요약의 `outcome.appointment`(`title`, `startsAt`, `endsAt`) | `packages/kolbi_core/lib/src/follow_up.dart:44-49` |
| 장소 모델에 좌표 없음, `id`는 제공자 id, 출처 enum | `packages/kolbi_core/lib/src/models/place_models.dart:9`, `:50-64` |
| 서버 카카오 응답의 `place_url` 예시 | `server/src/places/kakaoLocalPlaceSearch.test.ts:48` |
| 앱 의존에 이미 `geolocator`·`url_launcher` 6.3.3·`permission_handler`·`share_plus`·`shared_preferences`·`http`·`flutter_contacts` 2.6.0 | `app/pubspec.yaml:11-33` |
| 서버 의존: fastify·zod 등, OAuth 관련 없음 | `server/package.json` |
| `CreateTaskBody`, `publicTask`, `features` 목록 | `server/src/http/schemas.ts:6`, `server/src/http/app.ts:62`, `:201-218` |
| 통화 지시문 함수와 조건 칸 | `server/src/brain/prompts.ts:30`, `:46` |
| 예약 시각 검사(재사용 후보) | `server/src/domain/schedule.ts:39` `validCallAt` |
| 끝난 상태 목록 | `server/src/domain/types.ts:261` |
| 업무 만들기 저장소 함수, 요청 모델 | `packages/kolbi_core/lib/src/data/calls_repository.dart:44`, `packages/kolbi_core/lib/src/models/call_models.dart:463` |
| 서버 설정은 zod 환경 변수, 비밀 키 값은 로그·오류에 쓰지 않는 관례 | `server/src/config.ts:66-70`(카카오 키 주석) |
| `features` 목록을 통째로 단언하는 시험 | `server/src/http/app.test.ts:469·480·498`, `places.test.ts:291`, `routines.test.ts:326`, `srvIntake.test.ts:320·325` |
| 연결 시트 키를 단언하는 시험 | `app/test/chat_design_test.dart`, `app/test/chat_attachment_test.dart`(grep `chat-connection`) |
| 업무 만들기 출입구와 같은 키 다시 보내기(같은 객체) | `app/lib/features/calls/presentation/chat/chat_call_start.dart:32-45`, 호출처 `:72`, `plan_card_screen.dart:103`; 요청을 만드는 곳 `new_call_screen.dart:67`, `plan_card_screen.dart:105`, `kolbi_core/lib/src/autopilot/autopilot.dart:123` |
| `NewCallRequest.withIdempotencyKey`는 필드를 하나씩 복사 | `packages/kolbi_core/lib/src/models/call_models.dart:504` |
| `ApiException`에 서버 오류 `code` | `packages/kolbi_core/lib/src/network/api_client.dart:9` |
| 재시작 복구 `markInterrupted`는 `transition` 없이 `status = "failed"` 후 `persist` | `server/src/services/callService.ts:220-227`, `persist` `:975-980` |
| 시계에 기대는 예약 시각 검사는 같은 키 찾기 뒤 `create` 안 | `server/src/services/callService.ts:341-345`(plan-audit 1회차 인용) |
| 장소 출처는 `PlaceSearchResult.source`, 상세 시트는 출처를 받지 않음 | `packages/kolbi_core/lib/src/models/place_models.dart:112`, `app/lib/features/places/place_detail_sheet.dart:15`, 호출처 `place_search_screen.dart:101`, `place_candidates_card.dart:184` |
| 앱 바탕 `MaterialApp.router`의 `builder` | `app/lib/app.dart:14`, `:24` |
| 로컬 pub 캐시에 `google_sign_in`·`device_calendar*`·`flutter_appauth`·`flutter_secure_storage` 없음(`geolocator`·`url_launcher`만) | `ls ~/.pub-cache/hosted/pub.dev` 목록 |

## R2. 기기 캘린더 패키지

- `device_calendar` (https://pub.dev/packages/device_calendar, 읽음): 4.3.3, 게시자 builttoroam.com, Android·iOS, 마지막 판이 "약 2년 전". 중단 표시는 없음.
- `device_calendar_plus` (https://pub.dev/packages/device_calendar_plus, 읽음): 0.12.0, "43일 전", 게시자 bullet.to(확인된 게시자), Android·iOS, MIT. iOS 17 이상의 전체 접근·쓰기 전용 권한을 나눠 지원. 스스로 "A replacement for the unmaintained device calendar plugin"이라고 밝힘.
- 검색(WebSearch "device_calendar_plus") 결과 요약에 0.8.0 API 문서와 2026-06-15 변경 기록 언급이 있었음(검색 요약이며 원문은 읽지 않음).
- 확인하지 못함: `device_calendar_plus`의 Android `minSdk`·iOS 최소 판, 정확한 권한 키 이름, 구간 읽기·넣기 메서드 이름, 반복 일정 회차를 펼쳐 주는지(검색 요약의 "recurring instances" 언급만 있음). run M3 §A.3에서 확인한다.

## R3. Google OAuth 범위와 검증

- Gmail 범위 민감도 (https://developers.google.com/workspace/gmail/api/auth/scopes, 읽음): `gmail.readonly` Restricted, `gmail.metadata` Restricted, `gmail.send` Sensitive, `gmail.compose` Restricted.
- Calendar 범위 설명 (https://developers.google.com/workspace/calendar/api/auth, 읽음): `calendar.events.owned` = "See, create, change, and delete events on Google calendars you own", `calendar.events` = "View and edit events on all your calendars", `calendar.events.readonly`, `calendar.readonly`, `calendar.freebusy`, `calendar.app.created`. 이 페이지 내용에서 민감도 분류는 찾지 못함 → **캘린더 범위의 민감도는 확인하지 못함**. `calendar.events.owned` 범위로 `calendarList`(캘린더 목록)를 부를 수 있는지도 **확인하지 못함**(plan §A.3-5, 안 되면 `primary`만).
- 제한 범위 요구 (https://support.google.com/cloud/answer/13464321, 읽음): 제한 범위 앱은 "an annual security assessment from a Google empanelled group of security assessors", 적절한 용도, 시연 영상, 가장 좁은 범위, 데이터 사용 제한.
- 검증이 필요 없는 경우 (https://support.google.com/cloud/answer/13464323, 읽음): 개인 모드(만든 사람 계정만, 다른 유형으로 못 바꿈), 사용자 100명 미만, 개발·테스트·스테이징 앱("the 100-user cap will be in effect when an app is in development/testing/staging"), 내부용 등.
- 민감하지 않은 범위만 쓰면 검증이 필수가 아님 (https://support.google.com/cloud/answer/13463073, 읽음).
- 확인하지 못함: 테스트 상태 앱의 갱신 토큰 만료 기간(흔히 7일로 알려짐, 이 계획에서 읽은 페이지에는 없음) → spec §7 I-2.

## R4. Google 로그인 패키지와 대안

- `google_sign_in` (https://pub.dev/packages/google_sign_in, 읽음): 7.2.0, flutter.dev, Android·iOS·macOS·웹. 인증(`authenticate`, `attemptLightweightAuthentication`)과 권한(`authorizationClient.authorizeScopes`, `authorizationForScopes` — 이미 준 권한은 조용히 돌려줌)이 나뉨. `authorizeServer(scopes)`는 서버 인증 코드를 주지만 "not always available on all platforms", 첫 로그인 직후에만 될 수 있음. 웹은 SDK가 그린 단추로만 로그인, 접근 토큰이 갱신되지 않음(3600초). **연결 해제·권한 거두기는 이 페이지에 없음 → 확인하지 못함**.
- `flutter_appauth` (https://pub.dev/packages/flutter_appauth, 읽음): 13.1.0, dexterx.dev, Android·iOS·macOS(웹 없음), PKCE 지원, Android `appAuthRedirectScheme`·iOS `CFBundleURLTypes` 설정, 토큰을 저장하지 않음(앱이 보관해야 함). INTG-002의 Microsoft 연결 후보.
- 확인하지 못함: `flutter_secure_storage` 현재 판, Google Calendar API v3의 정확한 주소·매개 변수(design §4.2 표는 일반 지식 꼴), RFC 8252(모바일 앱의 OAuth: 외부 사용자 에이전트 + PKCE) 원문.

## R5. 지도 링크

- Google Maps URLs (https://developers.google.com/maps/documentation/urls/get-started, 읽음): 검색 `https://www.google.com/maps/search/?api=1&query=…&query_place_id=…`, 길찾기 `https://www.google.com/maps/dir/?api=1&origin=…&destination=…`. "You don't need a Google API key to use Maps URLs."
- 카카오맵 링크 (https://apis.map.kakao.com/web/guide/#routeurl, 읽음): `https://map.kakao.com/link/map/{장소ID}`, `/link/map/이름,위도,경도`, `/link/to/{장소ID}`, `/link/search/{검색어}`. 장소 ID는 카카오 키워드·카테고리 장소 검색 API에서 얻음.
- 확인하지 못함: Apple 지도 링크 `https://maps.apple.com/?q=`, Android `geo:0,0?q=` 꼴(일반 지식), 카카오맵 앱이 설치되어 있을 때 웹 링크가 앱으로 열리는지.

## R6. Microsoft(INTG-002 입력)

- Microsoft Graph 권한 (https://learn.microsoft.com/en-us/graph/permissions-reference, 앞부분만 읽음): 위임 권한 `Calendars.Read`·`Calendars.ReadWrite`는 `AdminConsentRequired: No`.
- 확인하지 못함: `Mail.Read`·`offline_access`·`User.Read`의 관리자 동의 여부(페이지 뒷부분을 읽지 않음), 개인 Microsoft 계정(outlook.com)을 받으려면 앱 등록의 "지원되는 계정 유형"을 무엇으로 해야 하는지, 모바일 리디렉션 URI 꼴, MSAL Flutter 패키지 상태.

## R7. 기기 메일

- iOS·Android 모두 다른 앱의 메일함을 읽는 공개 API가 없다는 것은 일반 지식이며 이 계획에서 문서로 확인하지 않았다. 할 수 있는 것은 `mailto:` 링크나 공유 시트로 작성 화면을 여는 것뿐이다(`url_launcher`는 이미 의존에 있음). spec REQ-010은 이 사실을 사용자에게 그대로 말한다.

## R8. 결정과 계획 문서

- 12 §2.12(범위), §2.13(CHAT-003이 이 연결을 씀, 캘린더 쓰기 R1), §2.17(MSG-001이 메일 발송에 이 연결을 씀), §4 R-19("각 SPEC 계획 단계에서 토큰을 기기에 둘 수 있는지 먼저 보고"), §5(INTG-001 확인 항목).
- 대행 검토 소유자 결정: 1(서버가 사용자 계정에 로그인하는 것은 자동 출석뿐, 12 §2.16·§2.19), 2(결제 버튼은 사용자가, 10 §3.7), 3(문자는 기기에서, 12 §2.17), 4(메일·캘린더는 Google·Outlook·기기 함께, 10 §3.7·12 §2.12).
- 10 §3.2: F-INTG-01 구현됨, F-INTG-02(P0)·03(P1)·04(P0)·06(P1)·08(P2→결정 4로 당김)·09(P1), F-SET-03(P1). 10 §3.7: F-INTG-02·03·04·06·09, F-SET-03 → INTG-001.

## R9. run M3 첫 확인 — 받기 전 판과 플랫폼 요구 (2026-12-02, manager-develop)

받기 전에 pub.dev 페이지를 다시 읽어 적는다(WebFetch, 2026-12-02).

| 패키지 | 고정할 판 | 플랫폼 요구(pub.dev) | 이 앱 |
|---|---|---|---|
| `device_calendar_plus` | `0.12.0`("Published 43 days ago") | Android minSdk 24+, target/compile 35, iOS 13+. 권한 키 `NSCalendarsUsageDescription`(iOS 10-16), `NSCalendarsFullAccessUsageDescription`·`NSCalendarsWriteOnlyAccessUsageDescription`(iOS 17+), Android `READ_CALENDAR`·`WRITE_CALENDAR`. "ProGuard / R8 rules are applied automatically" | Flutter 3.50.1 기본 minSdk 24·compileSdk 36(`/opt/homebrew/share/flutter/packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt:23·26`), iOS 15.0(`project.pbxproj`) → 맞음 |
| `google_sign_in` | `7.2.0` | Android SDK 21+, iOS 12.0+, macOS 10.15+, Web | 맞음 |

pub.dev 페이지에 없는 것(받은 뒤 패키지 원문으로 확인): `device_calendar_plus`의 캘린더 목록 메서드 이름, `listEvents`가 반복 일정을 회차로 펼치는지, `google_sign_in`의 `disconnect()` 효과, `authorizationForScopes`의 오프라인 동작, iOS `GIDClientID`·URL 스킴, Android `serverClientId` 필요 여부.

### R9.1 받은 뒤 확인(패키지 원문 `~/.pub-cache/hosted/pub.dev/…`, Google 문서 WebFetch 2026-12-02)

`flutter pub get`(작업 트리) 뒤 루트 `pubspec.lock`에 더해진 항목은 `device_calendar_plus`·`_android`(0.11.0)·`_ios`(0.11.0)·`_platform_interface`(0.10.0), `google_sign_in`·`_android`(7.2.20)·`_ios`(6.4.0)·`_platform_interface`(3.1.0)·`_web`(1.1.3), `google_identity_services_web` 열 개뿐이고 기존 항목의 판은 하나도 바뀌지 않았다(`diff` 지운 줄 0).

| plan §A.3 | 결과 | 근거 |
|---|---|---|
| 1 기기 캘린더 판·요구 | `device_calendar_plus` 0.12.0 고정. 앱 빌드와 맞음(R9 표) | pub.dev, `FlutterExtension.kt` |
| 2a `disconnect()` | Google 쪽 권한을 **거둠**(문서). 단 Android는 이번 실행에서 인증·권한을 받은 계정만 거둠 → 어댑터가 끊기 전에 조용한 인증·권한 확인을 한 번 해 계정을 채운 뒤 부름 | `google_sign_in-7.2.0/lib/google_sign_in.dart` "Disconnects any currently authorized users from the app, revoking previous authorization."; `google_sign_in_android-7.2.20/lib/google_sign_in_android.dart:112-131`(`_cachedAccounts`를 돌며 `revokeAccess`), `:224`·`:279`(캐시 채우는 곳); iOS `GIDSignIn.disconnect`(`GoogleSignInWrappers.swift:52`) |
| 2b 오프라인 `authorizationForScopes` | 권한이 없으면 null, 그 밖의 실패는 `GoogleSignInException`을 던짐. iOS는 계정 id 없이 부르면 `restorePreviousSignIn` 실패를 null로 바꾸므로(`google_sign_in_ios.dart:156-170`) 오프라인도 null이 될 수 있음 → 어댑터는 먼저 `attemptLightweightAuthentication()`(iOS: 열쇠고리에 없으면 null, 다른 실패는 던짐 `:57-76`)으로 계정을 얻고 그 계정의 `authorizationClient.authorizationForScopes`(계정 id가 있으면 `getRefreshedAuthorizationTokens`, 열쇠고리 없음만 null `:174-187`)를 부름. Android는 `unauthorized`만 null, `apiException` 등은 던짐(`google_sign_in_android.dart:243-262`). 그래도 null이 오프라인 때문일 가능성을 막으려고, null이면 토큰 없이 Google API에 한 번 닿아 보고(응답이 오면 온라인 → 권한 실패, 예외·시간 초과면 네트워크 오류로 보고 `lastCheck`를 바꾸지 않음) 구분함 | 패키지 원문 |
| 2c iOS 설정 | `GIDClientID`(또는 `initialize(clientId:)`), `CFBundleURLTypes`에 되돌린 클라이언트 ID 스킴 | `google_sign_in_ios-6.4.0/README.md:24-70` |
| 2d Android 설정 | `serverClientId`(웹 클라이언트 ID)가 없으면 "serverClientId must be provided on Android" 예외 → 빌드 값이 없으면 구글 캘린더 `unsupported` | `google_sign_in_android.dart` `missingServerClientId`, README:28·57 |
| 4 API 주소 | 읽기 `GET https://www.googleapis.com/calendar/v3/calendars/{calendarId}/events`(`timeMin`은 끝의 하한, `timeMax`는 시작의 상한, 둘 다 배타, `singleEvents` "expand recurring events into instances", `orderBy=startTime`은 단일 일정에서만, `maxResults` 기본 250·최대 2500). `fields`는 그 페이지에 없음 → 쓰지 않음. 넣기 `POST …/calendars/{calendarId}/events`, `start`·`end` 필수, `dateTime`은 오프셋 필요, 종일은 `date`(yyyy-mm-dd) | https://developers.google.com/workspace/calendar/api/v3/reference/events/list , …/events/insert |
| 5 `calendarList` | **부를 수 없음.** 허용 범위는 `calendar.readonly`·`calendar`·`calendar.calendarlist`·`calendar.calendarlist.readonly`뿐이고 `calendar.events.owned`는 없음. events list·insert는 `calendar.events.owned` 허용 → spec REQ-015의 대안대로 목록을 부르지 않고 `primary` 하나만 읽고 넣음("구글 캘린더 · 기본") | https://developers.google.com/workspace/calendar/api/v3/reference/calendarList/list |
| 6 반복 회차 | **펼침.** "Recurring events are expanded into one [Event] per occurrence — each shares the series' [Event.eventId] but carries a distinct [Event.instanceId]". 구간은 반열림 `[start, end)` | `device_calendar_plus-0.12.0/lib/device_calendar_plus.dart` `listEvents` 문서 |

그 밖에 원문에서 본 것: `listCalendars()`(전체 접근 필요), `Calendar.readOnly`·`isPrimary`, `createEvent({calendarId, title, startDate, endDate, description})`(calendarId null이면 기본 캘린더), `hasPermissions()`·`requestPermissions()`의 `CalendarPermissionStatus {granted, denied, writeOnly, restricted, notDetermined}`(`hasPermissions`의 `denied`는 영구 거부), 종일 일정의 `startDate`·`endDate`는 "floating date(timezone-independent)"이고 끝은 반열림. 확인하지 못함: 실제 기기에서 종일 일정의 `DateTime`이 기기 지역 자정으로 오는지(어댑터는 지역 날짜 필드만 써서 서울 날짜로 바꿈), 오프라인 Android `getCredential` 결과.
