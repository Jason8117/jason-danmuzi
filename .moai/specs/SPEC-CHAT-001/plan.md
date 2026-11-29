# SPEC-CHAT-001 구현 계획 (0.1.3)

검토 순서 안내: 바뀔 가능성이 큰 결정(대화 모델과 상태가 사는 곳, 카드 등록부의 약속, 명령 규칙표, 카운트다운이 언제 멈추는지)을 앞에 두고, 경로 삭제·내보내기 한 줄 같은 기계적 작업을 뒤에 둔다. 줄 번호는 모두 `5a008d0` 기준이고, 시험 파일의 줄 번호는 읽어서 확인했다.

## A. 접근 방식

### A.0 순서를 이렇게 정한 이유

이 SPEC의 위험은 둘이다. (1) 대화로 옮기면서 "사용자가 보지 못한 채 전화가 걸리는 일"을 막던 규칙(카운트다운 전 만들지 않음, 첫 통화 안내, 낭독기·수명 주기 멈춤)이 빠지는 것. (2) 비서·자동 진행·장소 시험이 크게 바뀌면서 회귀를 놓치는 것. 그래서 순서는 다음과 같다.

1. `kolbi_core`의 명령 규칙표를 예시 표로 먼저 고정한다(RED). 명령이 작업을 바로 만들지 못한다는 것도 이 층에서 "시작 명령은 카운트다운 시작"이라는 값으로 고정한다.
2. 작업 만들기 출입구와 대화 제어기의 "보내는 중" 표시를 만들고, 출입구를 지나는 모든 길에서 "안내 전 요청 0개"와 "카드가 사라져도 요청 1개·진행 상태 1개"를 시험으로 먼저 고정한다.
3. SCR-A02의 시험을 대화판으로 옮겨(실패하는 상태로) 두고, 카운트다운 카드를 옮겨 와 통과시킨다. 이식 표(`acceptance.md` AC-023)로 빠진 단언이 없는지 센다.
4. 그 뒤에 확인 카드, 장소 후보 카드, 이름 양식, 진행 상태 카드를 붙이고, 마지막에 SCR-A02 화면·경로를 지운다.

서버는 바꾸지 않는다. 대화는 기존 `/v1`만 쓴다.

### A.1 대화 모델과 상태가 사는 곳 (REQ-001~REQ-003)

- `kolbi_core` `lib/src/chat/chat_entries.dart`: `ChatEntry` 봉인 타입 아홉 종류(`design.md` §3.1). 저장용 네 종류(`UserSaid`·`AssistantSaid`·`Summary`·`TaskStatus`)는 `StoredChatEntry`를 이루고 `toJson`/`fromJson`(스키마 버전 1, `id`, `createdAt`은 `toUtc().toIso8601String()`의 `Z` 꼴, `kind`, `payload`)을 가진다. `TaskStatus`는 `taskId`와 `targetName`을 담는다. `Summary`는 틀 종류와(만든 작업일 때만) 곳 이름을 담는다. 대기 카드 네 종류와 `Working`에는 JSON 변환이 없다.
- `kolbi_core` `lib/src/chat/conversation_store.dart`: 포트 `ConversationStore`(동기 읽기 `entries`, `add(StoredChatEntry)`, `remove(id)`)와 `MemoryConversationStore`. 포트가 `StoredChatEntry`만 받으므로 대기 카드는 형으로 막혀 저장소에 들어갈 수 없다. 여럿 지우기·모두 지우기·오래된 것 지우기·내보내기·받아들이기·바뀜 알림은 SPEC-CHAT-004가 더한다.
- 앱 core `app/lib/core/chat/conversation_store.dart`: `conversationStoreProvider`(기본 `MemoryConversationStore`). core에 두어 SPEC-CHAT-004의 기기 어댑터와 설정 화면의 지우기가 기능 간 가져오기 없이 같은 저장소를 쓰게 한다(core는 기능을 가져오지 않음, `app/test/architecture_test.dart:131`).
- 앱 `features/assistant/conversation.dart`: `ConversationController extends Notifier<ConversationState>`(자동 해제 안 함). `ConversationState`는 저장소에서 읽은 기록 목록, 처리 중 표시 여부, 대기 항목(많아야 하나)과 그 진행 상태(`waiting`/`sending`/실패 메시지), 대기 항목별 "처음 띄움" 기록이다. 메서드: `said(text, spoken)`, `assistant(text)`, `summary(kind, [name])`, `working()`/`doneWorking()`, `prompt(entry)`(앞 대기 항목이 `waiting`이면 `movedOn` 요약을 남기고 바꿈, `sending`이면 바꾸지 않음), `beginStart(promptId) → bool`(동기, `waiting`일 때만 `sending`으로 바꾸고 참), `finishStart(promptId, result)`(위젯과 무관하게 진행 상태 항목 또는 실패 처리), `claimFirstPresentation(promptId) → bool`, `resolve(...)`. 저장용 항목을 바꿀 때마다 저장소의 `add`/`remove`를 부르고 목록은 저장소에서 다시 읽는다.
- 대기 카드 위젯은 대기 자리(스크롤 밖)에 그린다. 비서 화면이 해제되면 함께 해제되지만 대기 항목은 제어기에 남는다(`design.md` §3.2). 다시 열어 그린 위젯은 `claimFirstPresentation`이 거짓이므로 카운트다운은 멈춤, 장소 후보는 결과 없이 [다시 찾기]로 시작한다. 대기 항목이 `sending`이면 어느 카드든 "전화를 걸고 있어요"와 비활성 버튼만 그린다.

### A.2 셸 등록부 (REQ-003)

- 셸 `lib/shell/chat_cards.dart`: `ChatCardHandle`(추상: `apply(ChatCommand) → String?`, `pause()`, `userActed()`), `ChatCardCallbacks`(제어기를 붙잡은 함수 묶음: `beginStart`, `finishStart`, `cancelled`, `edit`, `picked`, `handOff`(자세히 보기·크게 보기), `startCountdown(draft)`(확인 카드의 "걸어"), `attach(handle)`, `claimFirstPresentation`, `promptState`), `chatCardRegistryProvider`(카드 종류별 그리기 함수). 셸은 통화·장소 기능의 카드 위젯을 가져와 등록한다. 비서 기능은 이 파일만 가져온다.
- 이 방식은 작업 종류 등록부(`app/lib/shell/kind_registration.dart:12-36`)와 같다. 기능끼리 가져오지 않는다는 검사(`app/test/architecture_test.dart:75`)는 바꾸지 않는다.

### A.3 보내기와 갈래 (REQ-004~REQ-006)

`AssistantScreen._submit`(`app/lib/features/assistant/assistant_screen.dart:134-180`)을 다음처럼 바꾼다.

1. `conversation.said(text, spoken)` 뒤 입력칸을 비운다. 지금은 글로 보내도 값을 그대로 두고(`_sendTyped`, `:182-185`), 음성은 처리 뒤 `keepAsText(text)`로 문장을 입력칸에 넣는다(`:139`, `:145`, `:164`, `assistant_controller.dart:277`). 대화 배치에서는 음성도 `keepAsText('')`(글 방식으로 바꾸되 빈 입력)로 바꾼다. 문장을 되돌리는 곳은 접수 실패, 알림 시트 닫힘(`routines_test.dart:411`의 "Closing the sheet leaves the sentence in the assistant." 단언이 그대로 지켜짐), 보내는 중의 문장뿐이다.
2. 대기 항목이 `sending`이면 `assistant("전화를 거는 중이에요…")`, 문장을 입력칸에 되돌리고 끝.
3. 대기 항목이 있으면 `chatCommandFor(text, prompt)`. 명령이면 손잡이의 `apply`(되물을 문장이 오면 `assistant(문장)`)하고 끝. 되묻기면 `assistant(문장)`하고 끝. 명령 아님이면 4로(대기 항목은 6의 `prompt`가 닫음). 장소 카드가 있으면 명령이든 아니든 `userActed()`를 먼저 부른다.
4. 알림 부탁(`:138-142`)은 그대로 시트를 열고 `assistant("반복 알림 설정 창을 열었어요")`, 시트가 닫히면 문장을 입력칸에 되돌린다.
5. 이름 없음(`:143-148`): `openAssistantSettings` 대신 `prompt(ProfilePrompt(text))`.
6. 접수와 2초 대기(`:149-162`)는 그대로, 앞뒤로 `working()`/`doneWorking()`. 접수는 셸의 새 함수 `requestIntakeResult(ref, text)`(`app/lib/shell/request_intake.dart`에 더함, 스낵바 없이 결과 또는 오류 문장을 돌려줌. 기존 `requestIntake`(`:30-49`)는 이 함수를 감싸 지금처럼 스낵바를 띄우므로 다른 호출자는 그대로)로 한다.
7. 갈래(`:166-179`): `openAssistantDial` → `prompt(CountdownPrompt(AutoDialStart(origin: intake)))`, `openAssistantPlaces` → `prompt(PlacesPrompt(start, autoPick: mode == auto))`, `openAssistantPlan` → `prompt(ConfirmPrompt(draft))`.
8. 접수 실패: `assistant(오류 문장)`(스낵바 없음, REQ-006), 문장을 입력칸에 되돌린다.

빈 대화 판정(REQ-002)은 "기록 목록과 대기 항목이 모두 비었음"이다. 비어 있으면 지금의 `_voiceMode`/`_textMode`(`:228-403`)를 그대로 그리고, 비어 있지 않으면 대화 배치(`chat_thread.dart`)를 그린다. 대화 배치의 입력줄은 지금 입력칸의 키(`assistant-intake-field`/`home-intake-field`, `assistant-intake-send`/`home-intake-send`, `request_box.dart:49-77`)를 그대로 쓴다. 입력칸의 `onChanged`는 값이 바뀔 때마다 대기 카드 손잡이의 `pause()`와 `userActed()`를 부르고, 마이크 단추는 듣기를 시작할 때 `pause()`를 부른다.

### A.4 카운트다운 카드 (REQ-009~REQ-012)

`auto_dial_screen.dart`의 `_AutoDialScreenState`(`:30-350`)를 `features/calls/presentation/chat/countdown_card.dart`로 옮긴다. 바꾸는 점만 적는다.

- `Scaffold`·앱 막대·하단 고정 버튼 → `KolbiChatCard` 틀(제목 "곧 전화할게요", 본문 같은 행, 버튼 줄 [지금 걸기]·[수정]·[취소]).
- `_startCall`(`:126-160`) → 출입구 `startCallFromChat`(A.6). `_done`(`:37`)으로 막던 "한 번만"은 `beginStart`로 바꾼다. 응답 처리에서 `mounted`를 보지 않는다(`:152-155`와 다름). 결과는 `finishStart`로만.
- `editAutoDial`/`cancelAutoDial` 이동(`:288-304`) → `callbacks.edit(...)`/`callbacks.cancelled()`. 장소에서 온 [수정]은 같은 `PlaceSearchStart`(같은 검색어)로 `PlacesPrompt(autoPick: false)`.
- 시작 규칙: counting에 들어가려는 순간 `promptState`가 "입력칸에 글 있음" 또는 "듣는 중"이면 paused로 들어간다(REQ-011). 대화 쪽이 이 두 값을 콜백으로 알려 준다.
- 가려짐: 매 틱에서 초를 줄이기 전과 0초에 보내기 직전에 `ModalRoute.of(context)?.isCurrent`가 거짓이면 paused(REQ-010, `design.md` §5). `place_search_screen.dart:114`가 자동 고르기 앞에서 쓰는 것과 같은 판정이다.
- 새 손잡이: `pause()`는 counting이면 paused로, `apply(start)`는 paused/ready이면 `_left = 5`로 counting(시작 규칙 적용, REQ-017), counting이면 무시, `apply(cancel|edit)`는 버튼과 같음.
- 처음 띄운 위젯이 아니면(`claimFirstPresentation` 거짓) notice/counting 대신 paused로 시작한다.
- 낭독기 판정: 열릴 때의 판정(`:67`)은 그대로, `didChangeDependencies`(`:99-110`)는 마지막으로 본 값을 기억해 꺼짐→켜짐으로 바뀔 때만 준비 상태로(REQ-012, `design.md` §5). 수명 주기(`:113-121`), 알림(`:91-96`), 원형 표시(`:316-347`)는 그대로.
- 실패: 제어기가 항목을 `waiting`으로 되돌리고, 다음 요청은 사용자가 다시 눌러야만. `network` 코드(`packages/kolbi_core/lib/src/network/api_client.dart:69-73`, 시간 초과 포함)면 "전화가 걸렸을 수도 있어요…" 비서 말과 작업 목록 한 번 새로 읽기(셸 `refreshTasks`, `app/lib/shell/task_feed.dart:33-34`). 목록에서 작업을 찾아 잇는 일은 하지 않는다(출입구 설계 그대로).

### A.5 장소 후보 카드 (REQ-018~REQ-019)

`features/places/chat/place_candidates_card.dart`: `PlaceSearchController`(바꾸지 않음)를 카드 `State`에 두고 장소 선택 화면의 검색 시작·위치 안내·동네 입력·[다시 찾기]를 같은 순서로 그린다. 후보는 `PlaceCard`에 번호 머리표를 붙여 보인다. 자동 고르기는 지금 `_maybeAutoPick`(`app/lib/features/places/place_search_screen.dart:98-132`)을 옮기고, `openAssistantDial` 대신 `callbacks.picked(AutoDialStart(origin: place, placeAddress))`를 부른다. 사용자 행동 가드(`_userActs`, `:47-49`, 늘리는 곳 `:139`, `:145`, `:151`, `:280`, 비교 `:103`, `:112`)도 함께 옮기되, 카드의 후보 누르기·검색어 고침에 더해 손잡이의 `userActed()`(대화 입력칸 고침, 명령 보내기)도 행동으로 센다. 자동 고르기 앞의 `ModalRoute.isCurrent` 판정(`:114`)도 그대로 둔다. 후보 목록이 바뀔 때마다 세대 번호를 올려 `ChatPrompt`에 넘긴다(명령표의 "목록 바뀜" 되묻기, `design.md` §4.2).

그 뒤 장소 선택 화면에서는 자동 고르기 전체를 지운다: `_autoPicked`(`:45`), `_userActs`와 그 주석·증가·비교(`:47-49`, `:103`, `:112`, `:139`, `:145`, `:151`, `:280`의 `onPointerDown`), 호출(`:94`), `_maybeAutoPick`(`:98-132`), 쓰지 않게 되는 import(`:8` `app_settings.dart`, `:11` `server_info.dart`)를 지운다(REQ-019). 장소 선택 화면의 고르기(`:144-148`)와 [직접 입력](`:342`)은 지금처럼 계획 카드를 연다.

손으로 고름: 방식이 `auto`면 `callbacks.picked(AutoDialStart(origin: place, placeAddress))`, `confirm`이면 `callbacks.picked(draft)`(확인 카드, OD-11). 요약은 이름 없이 `chosePlace`.

### A.6 작업 만들기 출입구 (REQ-013~REQ-015)

`features/calls/presentation/chat/chat_call_start.dart`의 `startCallFromChat`(`design.md` §2.3: 안내 확인 → `beginStart` → `create` 한 번 → `mounted`와 무관하게 `finishStart`, 이동 없음). 확인 카드와 카운트다운 카드만 부른다. 이름 양식 저장은 `settingsProvider.notifier.save(현재 설정.copyWith(requesterName, callbackNumber))`로 하며(`app/lib/core/config/app_settings.dart:100-117`, 안내 확인 값은 `save`가 그대로 보존 `:107`), 안내 확인 값에 손대지 않는다.

### A.7 확인 카드와 진행 상태 카드 (REQ-007, REQ-008, REQ-017, REQ-020)

- 확인 카드 `features/calls/presentation/chat/confirm_card.dart`: 계획 카드(`plan_card_screen.dart:29-121`)의 칸 규칙(번호 칸 맨 위, `_phoneValue`(`:49`, 고치지 않았으면 초안의 E.164, 고쳤으면 적은 값을 서버가 정규화), `_canStart`(`:55-60`), 조건 더하기)을 작은 양식으로 옮긴다. 칸 키는 계획 카드와 같은 `plan-target-field`·`plan-phone-field`를 쓰고, 휴리스틱 초안이면 계획 카드처럼 "AI 없이 간단히 정리했어요. 내용을 확인해 주세요."를 보인다. "걸어" 명령은 지금 칸 값으로 `PlanDraft`를 만들어 `startCountdown(draft)`를 부른다(번호는 `_phoneValue`와 같은 규칙). 언어·상대에게 알려도 되는 정보는 [자세히 보기](셸 `openAssistantPlan(router, 지금 값의 초안)`)로만. 시작은 출입구로.
- 진행 상태 카드 `features/calls/presentation/chat/task_status_card.dart`: `taskProvider(id)`(`calls_controller.dart:120-122`)와 `callsControllerProvider`의 읽기 상태를 보고, "불러오는 중"·"상태를 불러오지 못했어요"·"{곳} — 지워진 업무예요"를 나누며, 상태 칩과 `taskSteps(task)`의 진행 중 단계 문장, [자세히 보기](`openTask`)를 그린다.

## B. 변경 파일 (`5a008d0` 기준으로 확인)

### B.1 `kolbi_core` (5)

| 파일 | 변경 |
|---|---|
| `packages/kolbi_core/lib/src/chat/chat_entries.dart` | 새 파일. `ChatEntry` 9종(저장용 4종은 `StoredChatEntry`, JSON 스키마 버전 1), `ChatPrompt`(대기 카드 종류, 보내는 중, 후보 이름·고를 수 있음·세대) |
| `packages/kolbi_core/lib/src/chat/chat_commands.dart` | 새 파일. `ChatCommand`, `chatCommandFor`(정규화·규칙표, `design.md` §4) |
| `packages/kolbi_core/lib/src/chat/conversation_store.dart` | 새 파일. 저장소 포트(`entries`·`add`·`remove`, `StoredChatEntry`만 받음), 메모리 어댑터 |
| `packages/kolbi_core/lib/kolbi_core.dart` | 내보내기 세 줄 |
| `packages/kolbi_core/test/chat_commands_test.dart` | 새 파일. 예시 표 40줄 이상, 15자 경계, 꼬리 떼기, 저장용 4종의 직렬화 왕복과 UTC 시각, 요약 틀에 곳 이름이 `started`일 때만 들어감 |

### B.2 `kolbi_ui` (4)

| 파일 | 변경 |
|---|---|
| `packages/kolbi_ui/lib/src/widgets/chat_bubble.dart` | 새 파일. `KolbiChatBubble`(사용자·비서·처리 중) |
| `packages/kolbi_ui/lib/src/widgets/chat_card.dart` | 새 파일. `KolbiChatCard`(제목·본문·버튼 줄, 본문만 스크롤) |
| `packages/kolbi_ui/lib/kolbi_ui.dart` | 내보내기 두 줄 |
| `packages/kolbi_ui/test/chat_widgets_test.dart` | 새 파일. 대비·누름 크기·2.0 배율 |

### B.3 앱 — core와 비서 기능 (5)

| 파일 | 변경 |
|---|---|
| `app/lib/features/assistant/assistant_screen.dart` | `_submit`(`:134-180`)을 A.3대로, `build`(`:193-215`)에서 빈 대화면 지금 화면, 아니면 대화 배치. `_onState`/`_announce`(`:101-123`)는 그대로, 마이크 시작 시 대기 카드 `pause()` |
| `app/lib/core/chat/conversation_store.dart` | 새 파일. `conversationStoreProvider`(기본 `MemoryConversationStore`) |
| `app/lib/features/assistant/conversation.dart` | 새 파일. `ConversationController`, 비서 말 알림 |
| `app/lib/features/assistant/chat_thread.dart` | 새 파일. 기록 목록·대기 자리·입력줄, 맨 아래로 옮기기(움직임 줄이기면 `jumpTo`), 입력 시작 시 `pause()` |
| `app/lib/features/assistant/profile_card.dart` | 새 파일. 이름 양식 카드 |

### B.4 앱 — 통화 기능 (5)

| 파일 | 변경 |
|---|---|
| `app/lib/features/calls/presentation/chat/chat_call_start.dart` | 새 파일. 출입구 |
| `app/lib/features/calls/presentation/chat/confirm_card.dart` | 새 파일. 확인 카드 |
| `app/lib/features/calls/presentation/chat/countdown_card.dart` | 새 파일. `auto_dial_screen.dart`에서 옮김 |
| `app/lib/features/calls/presentation/chat/task_status_card.dart` | 새 파일. 진행 상태 카드 |
| `app/lib/features/calls/presentation/auto_dial_screen.dart` | 삭제(382줄) |

### B.5 앱 — 장소 기능 (2)

| 파일 | 변경 |
|---|---|
| `app/lib/features/places/chat/place_candidates_card.dart` | 새 파일. 장소 후보 카드 |
| `app/lib/features/places/place_search_screen.dart` | 자동 고르기 전체 삭제(`:45`, `:47-49`, `:94`, `:98-132`, `:103`·`:112`·`:139`·`:145`·`:151`·`:280`의 `_userActs`, import `:8`·`:11` 중 쓰지 않게 되는 것) |

### B.6 앱 — 셸 (5)

| 파일 | 변경 |
|---|---|
| `app/lib/shell/chat_cards.dart` | 새 파일. 등록부·손잡이·콜백 |
| `app/lib/shell/request_intake.dart` | `requestIntakeResult(ref, text)`를 더함(스낵바 없이 결과·오류 문장), 기존 `requestIntake`(`:30-49`)는 그것을 감싸 지금과 같은 동작 |
| `app/lib/shell/navigation.dart` | SCR-A02 이동 함수 넷 삭제(`:78-108`) |
| `app/lib/shell/app_router.dart` | `assistant-dial` 경로(`:147-155`)의 화면을 지우고 늘 `/assistant`로 보내는 redirect만 남김, import(`:6`) 삭제 |
| `app/lib/shell/routes.dart` | `assistantDial`(`:24-25`) 주석을 "옛 주소, `/assistant`로 보냄"으로 고침 |

### B.7 앱 시험 (7)

| 파일 | 변경 |
|---|---|
| `app/test/chat_test.dart` | 새 파일. 대화 흐름·명령·기억·이름 양식·장소 후보·진행 상태·접근성 |
| `app/test/chat_countdown_test.dart` | 새 파일. `autopilot_test.dart` M3·M4·M5의 SCR-A02 단언 이식. 도우미(`pumpAutopilotApp`·`readyJson`·`sendText`·`wait` 등 `:30-267`)는 이 파일 안에 복사하고(`app/test/support/`로 옮기지 않음, N5 결정: `autopilot_test.dart`의 남는 시험이 쓰는 도우미를 건드리지 않고 파일 수 33 유지), `dialNow`·`dialEdit`·`dialCancel`·`tapNow`·`dialScreen`(`:193-195`, `:217`, `:225`)은 카드 키로 바꿈 + 보내는 중 + 입력·마이크·가려짐 멈춤 + 출입구 안내(글·음성) |
| `app/test/autopilot_test.dart` | M3(`:385-1075`, `:1065` 제외)·M4(`:1076-1388`)와 M5의 SCR-A02 부분 삭제(이식 표대로). M2의 `:269`는 그대로, `:307`은 끝 단락(`:369-377`)만 카운트다운 카드로. `:1065`는 `dialScreen`(`:225`) 대신 카운트다운 카드 키를 보도록. 도우미 `:190-226` 정리, import `:11` 삭제 |
| `app/test/assistant_test.dart` | AC-023 표의 8개 시험 |
| `app/test/intake_flow_test.dart` | `:73`·`:96`·`:166` 세 시험(계획 카드·설정 화면 대신 확인 카드·이름 양식) |
| `app/test/places_test.dart` | 도우미 `openPlaces`(`:129-150`)를 경로 직접 열기로, `:161`·`:235` 두 시험을 대화 후보 카드로, `:500`의 두 번째 단락(`:521-528`, 비서에서 다시 보내기)을 경로 직접 열기로 |
| `app/test/shell_test.dart` | `:310` 시험의 (2)(`:326-337`)를 대화 확인 카드로 |

합계 33개(새 파일 19, 고침 13, 삭제 1). 예상 1,800~2,600줄(옮기는 줄 포함). Tier L.

### B.8 손대지 않는 것

`server/` 전체, `packages/kolbi_core/lib/src/autopilot/autopilot.dart`(판단 함수 그대로), `app/lib/core/widgets/trust_notice.dart`, `app/lib/core/config/app_settings.dart`, `app/lib/features/assistant/assistant_controller.dart`, `request_box.dart`, `mic_consent_sheet.dart`, `speech/`, `app/lib/features/calls/presentation/plan_card_screen.dart`, `approval_listener.dart`, `call_detail_screen.dart`, `live_call_screen.dart`, `widgets/approval_card.dart`, `app/lib/features/places/place_search_controller.dart`, `place_card.dart`, `place_detail_sheet.dart`, `location_consent_sheet.dart`, `app/lib/features/settings/settings_screen.dart`, `app/lib/shell/server_info.dart`, `place_search.dart`, `tab_scaffold.dart`, `kind_registration.dart`, `app/test/architecture_test.dart`, `pubspec.yaml` 전부. 다른 이가 소유한 `.moai/harness/usage-log.jsonl`, `.moai/lessons-inbox.jsonl`, `.moai/reports/session-*.md`, `.moai/reports/sync-audit/FIVE-SPECS-audit-1.md`, `app/ios/Runner/Base.lproj/Main.storyboard`.

## C. 마일스톤 (우선순위 순, 하나씩 순서대로)

### M1 — 기준선과 명령 규칙표 (Priority High)

run 시작 전에 `cd app && flutter --suppress-analytics test`, `cd packages/kolbi_core && dart test`, `cd packages/kolbi_ui && flutter --suppress-analytics test`의 기준선을 `progress.md` §E.2에 적는다. AC-023 표의 "바뀜" 시험 목록이 맞는지 먼저 확인한다(바꾸기 전 이름 목록과 줄 번호 기록). 그다음 `chat_entries.dart`·`chat_commands.dart`와 예시 표 시험(RED → GREEN).

### M2 — 출입구와 카운트다운 카드 (Priority High)

`chat_countdown_test.dart`에 이식 표의 단언을 먼저 옮겨(RED), `chat_cards.dart`(등록부), `conversation.dart`(최소), `chat_call_start.dart`, `countdown_card.dart`를 만들어 통과시킨다. 이 단계에서는 SCR-A02를 아직 지우지 않는다(두 길이 함께 있음).

### M3 — 대화 화면과 보내기 갈래 (Priority High)

`chat_thread.dart`, `assistant_screen.dart` 갈래(입력칸 비우기·되돌리기 규칙 포함), `request_intake.dart`의 `requestIntakeResult`, `profile_card.dart`, `confirm_card.dart`, `task_status_card.dart`, `KolbiChatBubble`·`KolbiChatCard`. `assistant_test.dart`·`intake_flow_test.dart`·`shell_test.dart`의 바뀌는 시험을 고친다.

### M4 — 장소 후보 카드 (Priority High)

`place_candidates_card.dart`, 장소 선택 화면 자동 고르기 삭제, `places_test.dart` 도우미와 세 시험(`:161`, `:235`, `:500`의 두 번째 단락).

### M5 — SCR-A02 삭제와 회귀·접근성 (Priority Medium)

`auto_dial_screen.dart`·이동 함수 삭제, 옛 경로는 redirect만, `autopilot_test.dart` 정리, 접근성 시험(대화 화면·카드 4종, 360×640·2.0), 전체 회귀와 변경 범위 확인(AC-021, AC-023).

## D. 시험 계획

- 모든 위젯 시험은 `FakeCallsRepository`/`CountingCallsRepository`(`app/test/support/shell_support.dart:130`), `FakePlacesRepository`, `FakeSpeechRecognizer`, `FakeLocationReader`만 쓴다. 실제 발신·외부 API 없음(D-6).
- 카운트다운은 `tester.pump(Duration(milliseconds: 100))`을 49번 돌려 4.9초까지 `createRequests`가 비었음을 보고, 5.0초에 하나임을 본다. `pumpAndSettle`을 쓰지 않는다.
- 안전 단언(빠지면 안 됨):
  1. 0초·[지금 걸기] 전에는 요청 0개(입력 고침(빈 값에서·비지 않은 값에서 각각), 마이크, 수명 주기, 새 부탁, 비서 닫기, 비서 위에 시트·확인 창이 뜸(시험에서 `showDialog`·`showModalBottomSheet`로 띄움), 시스템 뒤로 가기 각각). 카운트다운이 열릴 때 입력칸에 글이 있거나 듣는 중이면 멈춤으로 시작.
  1a. 보내는 중 카드가 사라짐: [지금 걸기]·0초·확인 카드 [이대로 시작] 각각 뒤 응답 전에 비서를 닫고 응답을 보낸 다음 다시 열면 진행 상태 카드 1개, [지금 걸기] 없음, 요청 1개. 보내는 중에 새 부탁을 보내면 요청 1개, 진행 상태 카드 1개, "새 부탁으로 넘어갔어요" 없음, 문장은 입력칸에.
  2. 첫 통화 안내를 확인하지 않은 기기에서: 확인 카드 [이대로 시작], 카운트다운 0초, [지금 걸기], 안내 닫은 뒤의 [지금 걸기], "걸어" 명령(글·음성 `SpeechFinal('걸어')`) 뒤 0초, "확인했어요"를 글·음성으로 보낸 뒤의 [지금 걸기] — 모두 안내 시트가 뜨고 [확인했어요] 전 요청 0개, 확인 저장은 시트 버튼에서만.
  3. 글·음성 명령만으로는 요청 0개("걸어" 뒤 4.9초까지 0개, 음성 "걸어" 뒤 입력칸은 비어 있고 카운트다운이 멈추지 않음).
  4. 대화에서 `decide`(승인 응답)를 부르지 않음(`CountingCallsRepository`의 응답 기록이 비었음).
  5. 대화 기록과 장소 결과가 `SharedPreferences`에 없음(시험 전후 키 목록이 같음. SPEC-CHAT-004 뒤에는 "대화 키 밖의 키 목록이 같음"으로 바뀜).
- 접근성: 네 가지 지침 + 360×640·2.0 넘침 없음 + 비서 말·요약·대기 카드 머리 문장 알림 횟수(`SemanticsService` 알림 기록) + 낭독기 켜면 세지 않음 + 움직임 줄이기에서 새 항목 그 프레임에 맨 아래.

## E. 위험 요소

| 위험 | 영향 | 대응 |
|---|---|---|
| SCR-A02 규칙이 카드로 옮겨지며 빠짐 | 모르는 사이 발신 | 이식 표로 단언을 하나씩 대응(AC-023), 출입구 하나에서 안내 검사, M2에서 SCR-A02를 지우기 전에 카드 시험을 먼저 통과 |
| 첫 통화 안내 우회(AUTOPILOT sync-audit M1 재발) | 안내 미확인 발신 | 출입구에서만 검사, 모든 길을 시험(D 2) |
| 카운트다운 중 사용자가 "아니 거기 말고"를 쓰는 사이 발신 | 잘못된 곳 발신 | 보내면 입력칸을 비우고, 세는 중 입력을 고칠 때마다·마이크 시작이 멈추며, 입력이 있거나 듣는 중에 열리면 멈춤으로 시작(REQ-004, REQ-011) |
| 보내는 중 카드가 사라져 같은 곳에 두 번 발신 | 중복 발신 | "보내는 중"·결과를 제어기가 들고 위젯 수명과 무관하게 반영(REQ-010), 보내는 중 보낸 문장은 대기 카드를 닫지 않음(REQ-004) |
| 대화 위에 시트·확인 창이 뜬 채 0초 | 보지 못한 채 발신 | 틱마다 `ModalRoute.isCurrent` 확인 뒤 줄임(REQ-010) |
| 규칙표가 너무 좁아 말로 못 함 | 불편 | 되묻기 문장으로 버튼을 안내, 자주 막히는 말은 다음 SPEC에서 표에 더함(OD-5) |
| 규칙표가 너무 넓어 새 부탁을 명령으로 오해 | 엉뚱한 취소·고르기 | 문장 전체 일치·15자 상한, 시작 명령은 늘 카운트다운 |
| 비서 시험·자동 진행 시험의 큰 변경 | 회귀 놓침 | 빈 대화 화면을 지금과 같게 두어 비서 시험 변경을 8개로 줄임, 장소 화면은 남겨 도우미와 세 시험만 고침, 표 1을 읽기로 다시 맞춤(plan-audit 1차 M3) |
| 대화 위로 계획 카드를 연 뒤 돌아왔을 때 대기 카드 상태 | 같은 초안으로 두 번 만듦, 카운트다운이 다시 셈 | 계획 카드는 확인 카드에서만 열리고 열기 전에 확인 카드를 요약으로 닫음(카운트다운 카드에는 [자세히 보기] 없음), 다시 그려진 카운트다운은 멈춤으로 시작(A.1) |
| 승인 알림 띠의 [답하기]가 대화를 닫음 | 대화가 끊긴 듯 보임, 세는 중이면 멈춤 | 대화 기록은 남아 다시 열면 이어짐(카운트다운은 멈춤으로 다시 그림). 대화 속 승인은 CHAT-002 |
| 다시 찾기로 목록이 바뀐 뒤의 "두 번째" | 다른 곳 고름 | 말하기·쓰기 시작 때의 목록 세대와 다르면 되묻기, 고른 뒤 카운트다운·확인 카드에 이름·번호가 보여 바로잡을 수 있음 |
| 기능끼리 가져오기 검사 위반 | 시험 실패 | 등록부로만 연결, `architecture_test.dart`는 고치지 않음 |

## F. 하네스·복잡도 지표

- Tier L: 파일 33개, 새 파일 19, 예상 1,800~2,600줄, 도메인 셋(`kolbi_core` 순수 함수, `kolbi_ui` 위젯, 앱 기능 셋 + 셸). REQ 23개, AC 23개(상한 25).
- 서버 변경 없음, 새 의존 없음. 실행 방식은 순서대로 하나씩(serial)을 권한다(코드 중심, 파일 간 의존이 큼).

## G. sync-phase 문서 항목

- `docs/planning/03_SERVICE_FEATURE_PLAN.md` §5.1(`:385-404`): 개정 메모에 "1단계(CHAT-001) 완료: 대기 자리 고정·카드 등록부·세 SPEC 나누기로 B안의 약점에 대응" 한 줄. 첫 화면 확정은 CHAT-003에서. F-REQ-02(`:145`)·F-REQ-06(`:149`)에 "대화 속 확인 카드로 모음" 구현 주석. 흐름 1 구현 주석(`:558`)에 대화판 한 줄.
- `docs/planning/04_DESIGN_PLAN.md`: §17.4 SCR-A01(`:1448-1456`)에 대화 배치(기록·대기 자리·입력줄)와 빈 대화일 때 지금 모습. §17.10 SCR-A02(`:1520`~)에 "대화 속 카운트다운 카드로 바뀜(화면은 없앰), 입력·마이크로도 멈춤" 개정 메모. §7.2(`:434-438`)·§7.4(`:506-510`)에 "대화의 [목록 크게 보기]·[자세히 보기]로 열림, 장소 선택 화면은 자동으로 고르지 않음". §6 트리(`:334`)의 SCR-A02 행 정리. 새 컴포넌트 ID(대화 말풍선, 대화 카드 틀)를 §17.3(`:1436`)에 더함.
- `docs/planning/06_DESIGN_DECISIONS.md`: DR-4(`:39`) 옆에 "CHAT-001부터 부탁 흐름은 대화 안 카드로(DR-4 개정)" 메모, §4 화면 표(`:151`) SCR-A01 행에 대화 배치.
- `.moai/specs/EPIC-KOLBI-APP/overview.md` §2 표와 §4.6: CHAT-001 완료, CHAT-002·003 요약 위치.
- `.moai/specs/SPEC-AUTOPILOT-001/spec.md`는 completed이므로 본문을 고치지 않는다. 03·04의 AUTOPILOT 구현 주석 옆에 "SCR-A02는 CHAT-001에서 대화 카드로 바뀜"만 더한다.
