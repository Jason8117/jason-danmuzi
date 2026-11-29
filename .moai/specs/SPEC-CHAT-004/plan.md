# SPEC-CHAT-004 구현 계획 (0.1.3)

검토 순서 안내: 바뀔 가능성이 큰 결정(누가 원본을 들고 언제 쓰는지, 무엇을 저장하는지, 가리기 규칙, 보존 기간)을 앞에 두고, 설정 칸·메뉴 같은 화면 작업을 뒤에 둔다. 줄 번호는 `5a008d0` 기준이며, SPEC-CHAT-001이 만드는 파일은 그 SPEC의 `plan.md` §B 이름으로 적는다.

## A. 접근 방식

### A.0 자료 흐름 (REQ-001, REQ-002, REQ-008~REQ-010)

1. **원본은 저장소 하나.** 기기 어댑터 `DeviceConversationStore`는 생성할 때 `SharedPreferences`와 `localProfileId`를 받는다. `entries`는 `getString('chatHistory.<id>')`(메모리 캐시라 동기)를 읽어 고친 뒤 돌려주고, 고치는 함수(`add`, `remove`, `removeMany`, `clear`, `purge`)는 캐시 값을 동기로 읽고 고친 다음 `setString`/`remove`를 부른다. 읽기와 고치기 사이에 `await`가 없다.
2. **원인을 담은 바뀜 신호.** 앱 core `conversation_store.dart`(CHAT-001 파일)에 `chatStoreChangeProvider = NotifierProvider<ChatStoreChangeNotifier, ChatStoreChange>`를 둔다. `ChatStoreChange { int revision; bool cleared; }`. Riverpod 3에서 `StateProvider`는 legacy이므로 쓰지 않는다(지금 코드에도 `StateProvider`가 없다). 저장소를 바꾸는 쪽은 바꾼 뒤 `notify(cleared: …)`를 부른다: 모두 지우기는 `cleared: true`, 보존 기간 줄임·시작 때 지우기·비서의 하나·날짜별 지우기는 `cleared: false`.
3. **제어기는 항목 하나씩 쓰고 신호를 듣는다.** `ConversationController`(CHAT-001)는 `build`에서 신호를 `watch`하지 않고 `ref.listen`으로 받는다(`watch`하면 `build`가 다시 돌아 대기 항목과 보내는 중 표시가 사라짐). 신호가 오면 기록 목록만 저장소에서 다시 읽는다. `cleared`일 때만 대기 항목을 비우되, 그 항목이 이미 보내는 중이면 SPEC-CHAT-001 `design.md` §2.3의 늦은 결과 규칙대로 응답이 빈 레코드에 진행 상태와 시작 요약만 더한다. 자기가 보낸 신호(하나·날짜별 지우기)는 목록만 다시 읽어도 결과가 같다. 목록 전체를 쓰는 함수는 없으므로 지운 항목이 되살아나지 않는다.
4. **불러오기 = 지우기 + 읽기.** 제어기가 처음 읽을 때와 비서 화면을 열 때 저장소의 `purge(now, retention)`를 먼저 부른다. 그래서 시작 때 지우기와 첫 읽기의 순서에 상관없이 맞고, 며칠 동안 켜 둔 앱에서도 보존 기간이 지켜진다.
5. **시작 때 지우기는 부를 수 있는 함수.** core `device_conversation_store.dart`에 `startChatHistory(ProviderContainer)`(안에서 `localProfileId`가 없으면 만들고, `purge`와 "다른 사용자 ID의 `chatHistory.*` 지우기"를 한 번 부르고 `cleared: false` 신호)를 둔다. `main.dart`는 첫 프레임 뒤(`app/lib/main.dart:27`의 `startRoutines` 옆) 이 함수만 부른다. 위젯 시험은 `main()`을 거치지 않으므로(`startRoutines`를 부르는 시험도 없음) "앱을 시작"은 이 함수를 부르는 것이다(`acceptance.md` 머리말).
6. **해석 결과 기억.** 어댑터는 마지막으로 해석한 원문 문자열과 그 목록을 기억해 두고, `getString` 값이 같으면 다시 해석하지 않는다(최대 256KB JSON을 다시 읽을 때마다 해석하지 않게).

### A.1 레코드 꼴 (REQ-001, REQ-005, REQ-006)

```json
{
  "schemaVersion": 1,
  "profileId": "c1f0…(32자 16진)",
  "entries": [
    {"id": "e-…", "createdAt": "2026-11-29T01:00:00.000Z", "kind": "userSaid", "payload": {"text": "…", "spoken": false}},
    {"id": "e-…", "createdAt": "2026-11-29T01:00:07.000Z", "kind": "taskStatus", "payload": {"taskId": "…", "targetName": "라 파스타"}}
  ]
}
```

- 항목 꼴과 종류(`userSaid`·`assistantSaid`·`summary`·`taskStatus`)는 SPEC-CHAT-001의 `StoredChatEntry`(`packages/kolbi_core/lib/src/chat/chat_entries.dart`)를 그대로 쓴다. 이 SPEC은 그 파일을 고치지 않는다(REQ-015). 포트가 `StoredChatEntry`만 받으므로 대기 카드·`Working`은 형으로 막혀 들어갈 수 없다.
- 키: `chatHistory.<profileId>`. 사용자 ID 키: `localProfileId`(`Random.secure()` 16바이트 16진). 보존 기간 키: `chatRetention`(`7d`·`30d`·`90d`·`forever`, 없으면 30일, 기본값은 저장하지 않음).
- 읽기 규칙(REQ-005): JSON이 아님, `schemaVersion`이 없음·정수가 아님(문자열 `"1"` 포함)·0 이하 → 깨진 레코드(빈 목록, 다음 쓰기에서 버전 1로 다시 씀). 2 이상 → 숨김(OD-6 소유자 결정): 빈 목록으로 보이되 덮어쓰지 않음. 어댑터는 "읽기 전용" 상태가 되어 `add`·`remove`는 메모리 목록에만 반영하고 저장하지 않으며, `purge`도 그 레코드에 적용하지 않는다. 설정 화면은 어댑터의 `hiddenNewerRecord` 값으로 안내 한 줄을 보인다. `clear()`만 그 레코드를 지우고, 지운 뒤에는 보통 상태로 돌아간다. 버전 1 안의 모르는 `kind`나 빠진 필드는 건너뛰고, 다음 쓰기에서 버려진다.
- 상한(REQ-006): 쓰기 직전에 가린 뒤(A.3) 문자열 2,000자(넘으면 자름), 항목 수 1,000개, 레코드 256KB(`utf8.encode` 길이)를 보고 넘으면 오래된 것부터 지운다. 가리기를 먼저 하는 이유: 먼저 자르면 경계에 걸린 카드 번호의 앞부분이 12자리 이하로 남아 가려지지 않을 수 있다.
- 시각: `createdAt`은 `toUtc().toIso8601String()`. 미래 시각(지금보다 뒤)은 `purge`에서 지우지 않는다.

### A.2 무엇을 저장하지 않는가와 그 이유 (REQ-003)

| 저장하지 않음 | 이유 |
|---|---|
| 통화 대화 글 | 서버에 이미 있고 상세 화면에서 지울 수 있다(신뢰 안내 3번 문장, `app/lib/core/widgets/trust_notice.dart:12`). 기기에 복사하면 서버에서 지워도 기기에 남는다 |
| 승인 요청 질문·금액·코멘트 | 돈·약정 정보다. CHAT-002가 대화에 남기는 것은 "승인 요청에 답했어요(승인/거절)" 같은 정해진 틀의 요약뿐 |
| 장소 후보 목록, 고르지 않은 후보, 고르기만 하고 걸지 않은 곳, 주소·번호·위치 | 카카오 결과 저장 금지(D-8), 위치는 요청에만 쓰고 남기지 않음(PLACE-001 REQ-017). CHAT-001이 요약 틀에 곳 이름을 `started`일 때만 넣으므로 구조로 막힘 |
| 실제로 건 곳의 이름은 저장함 | 소유자 결정(OD-5). 만들어진 작업의 상대 이름은 서버 작업에도 있는 작업 정보이며, PLACE-001 OD-3의 최근 장소와 같은 근거다. 이 해석은 sync 때 03 §8에도 적는다 |
| 음성 | 음성은 서버로도 보내지 않는다(ASSIST-001) |
| 대기 카드, 고치는 중인 칸 값 | 다시 켠 뒤 저절로 이어지면 안 된다(발신 안전). 저장용 꼴이 없어 형으로 막힘 |
| 서버 주소·토큰 | 설정에 있고 대화와 무관 |

### A.3 가리기 (REQ-004)

`kolbi_core` `chat_retention.dart`의 `maskForStorage(String)`:

```dart
final _longDigits = RegExp(r'(?<![0-9０-９])[0-9０-９](?:[\s\-./–—−－·]*[0-9０-９]){12,}');
String maskForStorage(String s) => s.replaceAll(_longDigits, '••••');
```

어댑터는 `add`와 `importAll`에서 저장용 항목의 모든 문자열 칸(사용자 말·비서 말의 `text`, 요약의 곳 이름, 진행 상태의 `targetName`)에 적용한 뒤 2,000자로 자른 사본을 저장한다. 제어기는 바꿀 때마다 저장소에서 다시 읽으므로 보낸 직후부터 화면에도 가린 값·자른 값이 보인다(원본은 하나, 소유자 결정 2026-11-29). 쉼표·`_`는 구분 기호로 넣지 않는다(쉼표로 나눈 전화번호 둘이 가려지지 않게).

### A.4 보존 기간과 지우기 (REQ-007~REQ-013)

- `ChatRetention { days7, days30, days90, forever }`, `parse(String?)`(없음·모름 → 30일), `entriesToKeep(entries, now, retention)`(순수 함수, 미래 항목 유지).
- 서울 날짜: `chatDayOf(createdAt)`는 `packages/kolbi_core/lib/src/tasks/task_groups.dart:42-45`의 `_seoulDay`와 같은 계산(`toUtc().add(seoulOffset)` 뒤 UTC 자정, `seoulOffset`은 `packages/kolbi_core/lib/src/follow_up.dart:8`). `entriesOnDay(entries, day)`. 날짜 머리줄 문구는 `intl`의 `ko` 형식(`main.dart:14`에서 이미 초기화)으로 "M월 d일 EEEE", 올해가 아니면 "y년 M월 d일 EEEE".
- 포트 넓히기(REQ-015): `removeMany(ids)`, `clear()`(이 어댑터에서는 `chatHistory.` 접두 키 전부), `purge(now, retention)`, `purgeOtherProfiles()`, `exportAll()`, `importAll(archive) → bool`. 사용자 ID는 어댑터 생성자에 있으므로 포트 함수는 ID를 받지 않는다. `MemoryConversationStore`와 CHAT-001 시험의 가짜 저장소도 같은 함수를 갖는다.
- 모두 지우기: `clear()` + 번호 올림(A.0 3). 하나 지우기: `remove(id)` + 번호. 날짜별: `removeMany(그날 ID)` + 번호. 보존 기간을 줄이면: `setChatRetention` 뒤 `purge` + 번호.

### A.5 화면 (REQ-007, REQ-010~REQ-012)

- 설정 화면(`app/lib/features/settings/settings_screen.dart`): "AI 비서와 기록" 칸(`:205-209`)과 [저장](`:211`) 아래에 "대화 기록" 칸을 더한다. 보존 기간 단일 선택(바로 저장)과 [대화 기록 모두 지우기](확인 창). [저장] 아래에 두는 이유: 이 칸의 동작은 [저장]과 무관하고, 위에 두면 작은 화면에서 [저장]의 위치가 바뀌어 기존 시험에 닿을 수 있다. [저장]은 저장 뒤 화면을 닫으므로(`:87`) 이 칸의 동작을 [저장]에 묶지 않는다.
- 대화 화면(`assistant_screen.dart`의 대화 배치 앱 막대): 메뉴 [대화 모두 지우기](확인 창).
- 대화 기록 항목(`chat_thread.dart`): 항목마다 더보기 단추(⋮, 48dp 누름 영역)와 길게 누르기로 같은 메뉴 [이 메시지 지우기]. 말풍선 글 선택은 쓰지 않으므로 길게 누르기와 겹치지 않는다. 화면 낭독기에서는 `customSemanticsActions`로 같은 동작. 진행 상태 카드를 지우면 스낵바 "업무는 업무 탭에 그대로 있어요"(저장하지 않음).
- 날짜 머리줄(`chat_thread.dart`): 앞 항목과 서울 날짜가 다를 때만 단다. 메뉴와 맞춤 동작 [이 날짜 지우기], 확인 창에 그날 항목 수. 확인 창은 경로라서 떠 있는 동안 카운트다운이 멈춘다(CHAT-001 REQ-010, `ModalRoute.isCurrent`).

### A.6 계정 확장 자리 (REQ-014, 설계만)

- `ChatArchive { schemaVersion, profileId, entries }`. `exportAll()`은 이 어댑터의 사용자 ID 항목 전부. `importAll`은 REQ-014 규칙(버전 1만, ID 다시 묶기, 모르는 종류·같은 ID 건너뛰기, 만든 시각 순 합치기, 가리기·상한·보존 기간 적용).
- 나중의 흐름(만들지 않음): 로그인 → 서버 어댑터로 바꿈 → 기기 어댑터의 `exportAll()`을 서버 어댑터의 `importAll`로 넘김 → 기기 레코드 지움. 로그아웃 → 서버 어댑터의 `clear()`. 옮기는 중인 레코드를 시작 때 지우기(REQ-009)에서 남겨야 하면 그때 예외를 정한다.
- 설정 초기화·프로필 초기화 기능은 지금 앱에 없다(설정 화면은 [저장]만, `settings_screen.dart:211`). 이 SPEC은 초기화를 만들지 않으며, 이름을 지우고 저장해도 대화 기록은 지우지 않는다(REQ-013). 나중에 "이 기기 초기화"·로그아웃을 만들 때 `clear()`를 부르도록 포트 주석과 `progress.md`에 남긴다.

## B. 변경 파일 (`5a008d0` + SPEC-CHAT-001 기준)

| 파일 | 변경 |
|---|---|
| `packages/kolbi_core/lib/src/chat/conversation_store.dart` | (CHAT-001 파일) 포트 넓히기(`removeMany`·`clear`·`purge`·`purgeOtherProfiles`·`exportAll`·`importAll`), `ChatArchive`, 메모리 어댑터도 따름 |
| `packages/kolbi_core/lib/src/chat/chat_retention.dart` | 새 파일. 보존 기간 값, `entriesToKeep`, `chatDayOf`·`entriesOnDay`, `maskForStorage`, 상한 상수 |
| `packages/kolbi_core/lib/kolbi_core.dart` | 내보내기 한 줄 |
| `packages/kolbi_core/test/chat_store_test.dart` | 새 파일. 가리기 예시 표, 보존 기간·서울 날짜 경계, 상한, 읽기 규칙, 내보내기·받아들이기 |
| `app/lib/core/chat/device_conversation_store.dart` | 새 파일. `SharedPreferences` 어댑터(해석 결과 기억, 읽기 전용 상태), 사용자 ID, 다른 ID 지우기, 시작 함수 `startChatHistory` |
| `app/lib/core/chat/conversation_store.dart` | (CHAT-001 파일) 기본 어댑터를 기기 어댑터로, `chatStoreChangeProvider`(`Notifier<ChatStoreChange>`) |
| `app/lib/core/config/app_settings.dart` | `chatRetention` 값과 `setChatRetention`(바로 저장, `setCallStartMode` `:89-92`와 같은 방식), `save`(`:100-117`)가 이 값을 그대로 보존(`:107-108`과 같은 방식) |
| `app/lib/main.dart` | 첫 프레임 뒤 `startChatHistory(container)` 한 줄(`:27` 옆) |
| `app/lib/features/assistant/conversation.dart` | (CHAT-001 파일) 바뀜 신호를 `ref.listen`으로 받기, 불러오기 때 `purge`, 하나·날짜별 지우기 |
| `app/lib/features/assistant/chat_thread.dart` | (CHAT-001 파일) 더보기 단추·길게 누르기·맞춤 동작, 날짜 머리줄 |
| `app/lib/features/assistant/assistant_screen.dart` | 대화 배치 앱 막대 메뉴 |
| `app/lib/features/settings/settings_screen.dart` | "대화 기록" 칸(높은 버전 레코드가 숨겨져 있으면 안내 한 줄) |
| `app/test/chat_storage_test.dart` | 새 파일. 다시 켜기, 저장하지 않는 것, 지우기 셋, 바뀜 반영, 보존 기간, 다른 ID, 깨진 레코드, 접근성 |
| `app/test/chat_test.dart` | (CHAT-001 파일) AC-001의 키 목록 단언을 "대화 키 밖" 꼴로 |
| `app/test/chat_countdown_test.dart` | (CHAT-001 파일) `autopilot_test.dart`에서 옮겨 온 키 목록 단언(원래 `:1082`, `:1104`, `:1201`)을 "대화 키 밖" 꼴로 |
| `app/test/places_test.dart` | `:500` 시험의 저장 값 검사(`:530-545`)를 "대화 키 밖의 값 + 대화 키 안의 제약" 꼴로 |

합계 16개(새 파일 4, 고침 12, 그중 SPEC-CHAT-001이 만드는 파일 6: core 포트, 앱 core provider, `conversation.dart`, `chat_thread.dart`, `chat_test.dart`, `chat_countdown_test.dart`). 예상 900~1,300줄. Tier M.

손대지 않는 것: `server/`, `pubspec.yaml`, `packages/kolbi_core/lib/src/chat/chat_entries.dart`(CHAT-001의 항목 꼴), CHAT-001의 카드·출입구·명령 파일, `trust_notice.dart`, 그 밖의 시험 파일.

## C. 마일스톤

- **M1 (Priority High)** 기준선 기록, `kolbi_core` 가리기·보존 기간·서울 날짜·상한·읽기 규칙 순수 함수와 예시 표(RED → GREEN), 포트 넓히기와 메모리 어댑터·가짜 저장소 따라가기.
- **M2 (Priority High)** 기기 어댑터와 사용자 ID, 자료 흐름(원인을 담은 바뀜 신호, 불러오기 때 지우기, 시작 함수), 다시 켜기, 저장하지 않는 것, 기존 시험의 키 목록 단언 고치기.
- **M3 (Priority High)** 보존 기간 설정, 시작 때 지우기(다른 ID 포함).
- **M4 (Priority Medium)** 모두 지우기·하나 지우기·날짜별 지우기 화면, 접근성, 전체 회귀.

## D. 위험 요소

| 위험 | 대응 |
|---|---|
| 저장하지 말아야 할 것이 새어 들어감(나중 SPEC이 항목 종류를 더할 때) | 포트가 `StoredChatEntry`만 받고, 새 종류는 CHAT-001 파일을 고쳐야만 생김. 시험이 모든 `ChatEntry` 값을 넣어 본 결과를 단언(AC-003) |
| 다른 화면에서 지웠는데 비서에 남음, 지운 항목이 되살아남, 지울 때마다 대기 카드가 사라짐 | 저장소가 원본, 제어기는 항목 하나씩 쓰고 원인을 담은 신호를 `ref.listen`으로 받아 목록만 다시 읽음, `cleared`일 때만 대기 항목을 비움(A.0) |
| 다시 켰을 때 예전 카운트다운이 이어져 발신 | 대기 카드는 저장 대상이 아님(형으로 막힘). 시험: 카운트다운 중 앱을 다시 만든 뒤 10초 요청 0개 |
| 카드 번호가 다른 숫자와 붙어 가리기를 피함 | 상한 없는 13자리 이상 규칙, 구분 기호 여럿·전각 숫자 포함(REQ-004) |
| 보이지도 지워지지도 않는 레코드가 남음 | 시작 때 다른 ID 지우기, 모두 지우기는 접두 키 전부(REQ-009, REQ-010) |
| `SharedPreferences` 값이 커짐 | 1,000개·2,000자·256KB 상한, 기본 30일 |
| 기존 시험의 저장 값 검사(`places_test.dart:530-545`, 옮겨 온 키 목록 단언) | AC-016 표대로 "대화 키 밖" 꼴로 바꾸고, 대화 키 안에는 후보·주소·번호·좌표가 없다는 단언을 더함 |
| 웹에서 `localStorage`에 남음 | 웹은 개발 검토용임을 §4에 적음, 256KB 상한 |

## E. sync-phase 문서 항목

- `docs/planning/03_SERVICE_FEATURE_PLAN.md`: 개인 정보·보관 원칙이 있는 §8과 §5.1 개정 메모에 "대화 기록은 기기에 보존 기간(기본 30일) 동안, 통화 글·승인 내용·장소 후보·주소·번호·위치는 저장하지 않음, 실제로 건 곳의 이름만 남음(최근 장소와 같은 근거)" 한 줄.
- `docs/planning/04_DESIGN_PLAN.md` §7.15 SCR-M01 설정: "대화 기록" 칸. §17.4 SCR-A01: 날짜 머리줄과 메시지 메뉴.
- 신뢰 안내 문장은 바꾸지 않는다(대화 기록은 기기에만 있고 서버로 가지 않으므로 6개 문장이 그대로 참). sync에서 이 판단을 다시 확인한다.
