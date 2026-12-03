# SPEC-CHAT-003 설계

요구사항은 `spec.md`, 파일과 순서는 `plan.md`에 있다. 이 문서는 화면 구성(글 그림), 경로, 상태 흐름, 서버 필드를 정한다. 권장값(OD 모두 (A))을 전제로 쓴다.

## 1. 전체 모양

```
앱 열기 ──▶ [대화 칸 /]  ◀── openAssistant*, /assistant/*, 예약 통화 알림, [답하기]
              │  위 막대(Orb·이름·메뉴, 연습 서버 알약)
              │  고정 상태 띠(할 일 있을 때만)
              │  대화 목록 ── 업무 카드 ── 결과 블록 ── 후속 칩 줄
              │                └ 알림 카드
              │  "지금 할 일" 자리(확인·카운트다운·장소·승인·알림 양식)
              │  알약 입력 막대
              └ 떠 있는 알약 탭 막대 [대화][업무][기록][내 정보]
```

- 대화 칸은 지금의 `AssistantScreen`을 칸 방식으로 쓴다(닫기 없음). 비서 화면이 따로 있지 않다.
- 기능 간 import 금지를 지키기 위해 대화 칸이 다른 기능의 것을 그릴 때는 셸 등록부(`chat_cards.dart`)를 거친다. 새 셸 파일 `chat_tab.dart`·`chat_pinned_bar.dart`가 업무 목록·대화 제어기·반복 목록을 잇는다.

## 2. 경로

| 경로 | 가지 | 화면 | 비고 |
|---|---|---|---|
| `/` | 0(대화) | `AssistantScreen(embedded)` | 이름 `chat`(옛 `today` 대신) |
| `/plan` | 0 | `PlanCardScreen` | 지금 있음. 옛 `/assistant/plan`이 여기로 |
| `/places` | 0 | `PlaceSearchScreen` | 새. 옛 `/assistant/places` |
| `/calls/new` | 0 | `NewCallScreen` | 지금 있음. 옛 `/assistant/new` |
| `/chat/settings` | 0 | `SettingsScreen` | 새(`/settings`는 내 정보 가지에 있음). 옛 `/assistant/settings` |
| `/assistant`, `/assistant/dial` | — | 넘김 → `/` | `mode=text`는 `pendingChatFillProvider`로 |
| `/inbox`, `/calls/:id`, `/routines/:id` | 1(업무) | 지금 그대로 | |
| `/history` | 2(기록) | 지금 그대로 | |
| `/me`, `/settings`, `/connections` | 3(내 정보) | 지금 그대로 | |
| `/calls/:id/live` | 셸 밖 | 지금 그대로 | |

- `isChatOnTop(router)`(새, `navigation.dart`): 셸에 등록된 고른 가지(`_shells[router].currentIndex`)가 대화이고 `router.state.uri.path == '/'`이면 참. 경로 하나와 같은지만 보며 접두(`startsWith`)로 가르지 않는다. `router.canPop()`은 쓰지 않는다(`GoRouterDelegate.canPop`은 하단 시트·대화 상자 같은 팝업 경로도 세므로 대화 칸에서 메뉴 시트만 열어도 거짓이 되어 자리의 승인과 같은 띠·진동이 뜨고, 시트가 열리고 닫히는 것은 `routerDelegate` 변화 신호를 내지 않아 재확인도 어긋남). 하단 시트·대화 상자는 따지지 않는다(시트가 열려도 대화 칸이 보이는 것으로 봄, 지금 `/assistant` 판정과 같은 동작). `/`는 대화 가지 첫 화면에만 쓰이므로 대화 칸 위에 쌓인 `/plan`·`/places`·`/calls/new`·`/chat/settings`와 셸 밖 `/calls/:id/live`를 정확히 가른다. 셸이 아직 등록되지 않았으면(시작 직후) 위치 비교만 한다. 쓰는 곳: 승인 알림 띠(`approval_listener.dart:45` `_assistantOnTop`, `:75`의 건너뛰기 판정), `openAssistantForApproval`, 새 결과 점(§5.4). 재확인은 지금처럼 `routerDelegate` 변화에 걸고(`approval_listener.dart:36`), 가지 바꾸기도 위치가 바뀌므로 같은 신호로 온다. 같은 경로 접두 판정을 쓰는 `openSettings`(`navigation.dart:110-114`)는 "고른 가지 = 대화"로 바꾼다. `assistantLocation`(`navigation.dart:131-132`)은 이 판정에 쓰지 않으며, 옛 주소 넘김 시험에서만 남는다.
- `openAssistant(router, {text, fill})`(OD-12 (A)): 셸 `goBranch(chatIndex, initialLocation: true)`(지금 `tab_scaffold.dart:91`에서 쓰는 방식)로 대화 가지만 첫 화면 `/`로 되돌리며 고른다. 다른 가지의 쌓인 화면(업무 상세 등)은 건드리지 않는다. `router.pop()`을 되풀이하지 않는다: `goBranch`는 다음 프레임에 위치를 바꾸므로 같은 함수 안의 `pop`은 아직 바뀌지 않은 현재 가지(예: 업무 상세)나 루트의 시트를 닫아 OD-12와 반대가 된다(`go_router` `delegate.dart:100-107`, `route.dart:1599-1607`). 셸이 아직 등록되지 않았으면(앱 시작 직후) `router.go('/')`로 대신한다. 루트 Navigator에 떠 있는 시트·대화 상자는 닫지 않는다(루트에서 열렸으므로 사용자가 닫음, 알림·[답하기] 경로는 시트가 없는 상태에서 오는 것이 보통). 그다음 `fill`·`text`를 `pendingChatFillProvider`에 넣는다. 대화 칸은 그 값을 한 번 읽고 비운다. 옛 주소 넘김이 `extra`를 잃어도 같은 길이라 동작이 같다(plan §A.3-2).
- 통화 화면 위에서: 통화 화면(`/calls/:id/live`, 셸 밖)에 있는 동안 예약 통화 알림 등으로 `openAssistant`가 불리면 `goBranch(initialLocation: true)`의 위치 이동이 통화 화면을 닫는다. 이것은 의도다. 통화는 서버에서 계속되고, 대화 칸의 그 업무 카드(통화 중 파형·지난 시간·카드 안 통화 글·[통화 끊기], CHAT-005)에서 통화를 계속 볼 수 있으며, 카드의 [자세히 보기] → 업무 상세에서 통화 화면을 다시 연다.
- `openAssistantForApproval`: `isChatOnTop`이 참이면 아무것도 하지 않고(지금 `:62`의 "비서가 맨 위" 분기), 그 밖에는 `openAssistant`와 같이 `goBranch(chatIndex, initialLocation: true)`로 대화 가지를 첫 화면으로 되돌린다(대화 칸 위의 계획 카드가 닫히는 것이 지금 `:63-72`의 "비서 아래 경로에서 되돌아감"에 해당). 초점 승인 장치는 그대로. 다른 가지의 쌓인 화면은 닫지 않는다(OD-12 (A)).
- `closeAssistant`: 쓰는 곳이 대화 칸의 닫기뿐이므로 없앤다(계획 카드 등은 `pop`).
- 탭 이동 규칙은 지금처럼 `navigation.dart`에만 있다(SHELL-001 AC-018).

## 3. 탭 막대

```
                 ╭────────────────────────────────────────╮
                 │  💬대화•   📋업무②   🕘기록   👤내 정보 │   ← 떠 있는 알약, 아래 여백 + SafeArea
                 ╰────────────────────────────────────────╯
```

- 높이·글자 배율 상한·키는 지금 그대로(`_maxLabelScale` 1.3, `tab-{name}`). `tab-today` 대신 `tab-chat`.
- 배지: 업무 칸은 승인 대기 수(지금). 대화 칸은 점(REQ-010, 숫자 없음).
- 대화 칸이 골라져 있으면 `KolbiTheme.immersive()`의 색으로, 아니면 앱 테마로 그린다.
- 키보드가 올라오면(`MediaQuery.viewInsetsOf(context).bottom > 0`) 그리지 않는다. 입력 막대가 키보드 바로 위에 붙는다.
- 탭 다시 누르기: 대화 칸은 맨 아래로(대화의 "최근"은 아래), 다른 칸은 지금처럼 첫 화면·맨 위로.
- 배치: 지금 `TabScaffold`는 `Column` 안 `Expanded`라서 위 칸에 탭 막대를 뺀 높이를 넘긴다(`tab_scaffold.dart:107-127`). 알약을 내용 위에 띄우면(`Stack`) 그 높이는 화면 전체가 되므로, 알약이 보이는 동안 셸이 알약 높이 + 아래 안전 영역을 모든 칸의 `MediaQuery.padding.bottom`으로 넘기고, 키보드로 알약이 숨은 동안에는 기기 값 그대로 넘긴다(키보드 위에 알약 높이만큼 빈칸이 생기거나 자리 상한이 필요 없이 줄지 않게)(지금의 `removePadding(removeBottom: true)` 대신). 각 칸의 목록은 그 여백만큼 아래에 빈자리를 두어 마지막 줄·아래 단추가 가리지 않는다(`ListView`·`SafeArea`가 이미 `padding.bottom`을 쓰는 곳은 바꿀 것이 없고, 쓰지 않는 곳은 plan §B.6에 적음). "지금 할 일" 자리 85% 상한(`chat_thread.dart:335`)은 `height − padding.bottom`으로 잰다.
- 스낵바: 셸 바탕의 `ScaffoldMessenger`가 띄우는 스낵바(승인 알림 띠 포함, `SnackBarBehavior.floating`)는 각 칸 `Scaffold`의 아래 여백 위에 뜨므로 알약 위에 놓인다. 키보드가 올라와 알약이 숨으면 키보드 위에 뜬다.
- 하단 시트·대화 상자(REQ-001 (g), 감사 2회차 M1′): 알약을 셸 `Stack`의 마지막 자식으로 두면 가지 Navigator에 뜬 시트와 그 막이 알약 밑에 깔려 시트 아래 단추가 가리고, 시트가 열린 채 알약을 눌러 칸을 바꿀 수 있다(시트는 숨은 가지에 남음). `showModalBottomSheet`의 `useSafeArea` 기본값이 거짓이라 넘긴 여백도 시트 몸통에 적용되지 않는다. 그래서 **모든 하단 시트를 루트 Navigator로 연다**(`useRootNavigator: true`). 루트 Navigator의 오버레이는 셸(`StatefulShellRoute` 화면, 알약 포함) 위에 있으므로 시트와 막이 알약을 덮고, 시트가 열린 동안 알약은 눌리지 않는다. 대화 상자는 `showDialog`·`showDatePicker`·`showTimePicker`의 기본값이 이미 루트(`useRootNavigator = true`)이므로 그대로 두되 `false`로 바꾸지 않는다.
  - 지금 앱의 하단 시트 17곳 가운데 루트로 여는 곳은 3곳(`routine_sheet.dart:37-40`, `routine_detail_screen.dart:115-117`, `notification_consent_sheet.dart:88-90`)이고, 가지 Navigator로 뜨는 14곳을 고친다: `chat_menus.dart:23`·`:49`·`:76`·`:130`·`:182`·`:211`, `contacts_consent_sheet.dart:9`, `schedule_time_sheet.dart:13`, `place_detail_sheet.dart:29`, `connection_detail_sheet.dart:21`, `calendar_consent_sheet.dart:11`, `trust_notice.dart:29`, `connections.dart:579`·`:742`. 이 SPEC이 새로 만드는 시트(띠 목록 시트, 캘린더 없음 시트)도 같은 규칙이다.
  - 구조 시험(`app/test/architecture_test.dart`에 더함): `app/lib` 아래에서 `showModalBottomSheet(`를 부르는 모든 곳의 인자에 `useRootNavigator: true`가 있고, `showDialog(` 등에 `useRootNavigator: false`가 없으며, 가지의 `Scaffold`에 붙는 `showBottomSheet(`(모달 아님)는 쓰지 않음을 파일 글로 검사한다.
  - 시트 밖 가지 쪽 오버레이: 이 SPEC에서 생기는 것은 대화 칸 알림 양식 카드(`routine_form_fields.dart`)의 날짜 `DropdownButton`(지금 `routine_sheet.dart:282`) 하나다. 대화 칸의 "지금 할 일" 자리는 가지 Navigator 안이라 드롭다운 목록이 알약 밑에 깔릴 수 있다. run M6에서 둘 중 하나로 정한다: 날짜 고르기를 루트 오버레이에 띄우는 방식(루트로 여는 선택 시트, 다른 시트와 같은 규칙) 또는 목록이 아래로 펼쳐지지 않는 고르기(`SegmentedButton`·칩 등). AC-021에 "목록이 알약에 가리지 않음" 행이 있다.
  - 루트로 띄운 시트의 `context`는 루트 Navigator 아래라 가지 안의 `ScaffoldMessenger`·`InheritedWidget`(예: `TabScrollScope`)을 찾지 못한다. Riverpod provider는 앱 전체 `ProviderScope` 아래라 그대로 읽힌다. 시트 안에서 부른 화면의 `context`로 스낵바·이동을 하는 곳이 있는지 run 첫 확인(plan §A.3-4)에서 본다. 앱의 스낵바는 대부분 `scaffoldMessengerKey`(루트)를 쓴다.
  - 고르지 않은 대안: (가) 가지 Navigator에 `NavigatorObserver`를 달아 팝업 경로가 떠 있는 동안 알약을 숨김. 고칠 곳이 셸 하나지만 시트가 알약 자리까지 내려오지 않아 위치가 칸마다 다르고, 관찰자를 가지마다 달아야 함. (다) 알약을 각 칸 `Scaffold`의 `bottomNavigationBar`처럼 Navigator 아래층에 두고 투명 배경·여백으로 떠 보이게 함. 시트 위치 문제가 지금처럼 생기지 않지만, 칸마다 알약을 다시 그려 칸을 바꿀 때 알약이 함께 움직이고 대화 칸의 "지금 할 일" 자리·입력 막대 배치를 다시 짜야 함.
- 넓은 화면: 600 폭 이상이면 알약은 가로 가운데에 최대 480 폭으로 놓인다(내용 폭 `ResponsiveBody`와 같은 기준).
- 읽기 순서: 셸 `Stack`에서 알약을 마지막 자식으로 두어 화면 읽기 프로그램이 내용 다음에 탭 막대를 읽는다.

## 4. 대화 칸 화면(글 그림)

### 4.1 빈 대화 첫 모습

```
 ✕없음   (Orb) 콜비   [연습 서버]   ⋯
 ───────────────────────────────────────
  승인 대기 1 · 진행 중 1            ›      ← 띠(있을 때만)
 ───────────────────────────────────────
  12월 3일 수요일
  좋은 아침이에요, 지은 님.
  무엇을 대신해 드릴까요?

  [강남치과] [해피동물병원] [○○세탁]        ← 최근 장소 칩(누르면 입력칸 채움)
  예시: "내일 오후 3시 강남치과 예약 잡아 줘"  ← 지금의 예시 칩

  ┌ 먼저 내 이름을 알려주세요 ─ [내 정보 입력] ┐  ← 이름이 없을 때만
 ───────────────────────────────────────
  (+)  메시지 보내기              🎤  (☎)
```

- 음성 방식(마이크가 큰 모습)과 글 방식은 지금 SCR-A01 그대로이고, 위 내용은 그 위에 얹는다.

### 4.2 대화가 있을 때

```
 (Orb) 콜비   [연습 서버]   ⋯
  진행 중 1 · 내일 오전 10:00 예정        ›
 ──────────────── 12월 3일 ────────────────
                     강남치과에 예약 잡아 줘 ▌
 ▌강남치과에 전화를 시작했어요
 ┌───────────────────────────────────────┐
 │ ☎ 강남치과 통화      [목표 달성] 1:46 │
 │ 통화 1분 46초                         │
 └───────────────────────────────────────┘
 ▌12월 5일 오후 3시로 예약했어요. 신분증을 챙겨 오래요.
 ┌ 결과 ─────────────────────────────────┐
 │ 약속 · 12월 5일 (금) 오후 3:00        │
 │ 알아낸 내용                           │
 │ • 진료비 약 3만 원                    │
 │ • 주차 2시간 무료                     │
 │ • 담당 김 선생님          +2개 더     │
 │ 해야 할 일                            │
 │ • 신분증 챙기기                       │
 │ [📅 12월 5일 캘린더에 넣기] [🔔 매달 정기 검진 알림] │
 │ [↗ 결과 공유]        [다시 걸기] [자세히 보기] │
 └───────────────────────────────────────┘
 ┌ 🔔 약 먹기 ───────────────── (켜짐 ●) ┐
 │ 매일 오전 7:00 · 다음 알림 12월 4일 (목) 오전 7:00 │
 │                              [고치기] │
 └───────────────────────────────────────┘
```

- 결과 블록은 업무 카드와 같은 카드 묶음이라 길게 눌러도 따로 지워지지 않는다(CHAT-005 REQ-016과 같음).
- 칩 글은 서버 `label`. "+2개 더"는 [자세히 보기]와 같은 상세를 연다.
- [다시 걸기]·[자세히 보기]는 늘 줄 끝.

### 4.3 고정 상태 띠

```
  승인 대기 1 · 진행 중 2 · 예정 1 · 오늘 오후 4:30 예정   ›
```

- 폭: 띠는 대화 목록과 같은 폭으로 가운데에 놓인다(`ResponsiveBody`, 최대 720, `shrinkHeight: true`). 좁은 화면에서는 대화 목록 폭과 같고, 넓은 화면에서 화면 전체로 늘어나지 않는다(소유자 웹 검토 2026-12-03, `chat_pinned_bar.dart`).
- 글 순서(REQ-006과 같음): 승인 대기(있으면 맨 앞, 강조색) → 진행 중 → 예정, 예정이 있으면 가장 이른 것의 "{시각} 예정"을 끝에 덧붙임. 사용자 차례인 일이 먼저 읽힌다.
- 숫자 계산은 kolbi_core `chatPinnedStatus`. 같은 업무를 두 번 세지 않는다.
- 누르면(REQ-007): 하나 → "그 업무로", 둘 이상 → 시트:

```
  ── 지금 맡긴 일 ──
  승인 대기
   ☎ ○○호텔 · "조식 포함 2만 원 추가 괜찮을까요?"   ›
  진행 중
   ☎ 강남치과 · 통화 중 1:12                      ›
  예정
   ☎ 엄마 · 내일 오전 10:00                        ›
```

### 4.4 반복 알림 양식 카드("지금 할 일" 자리)

```
 ┌ 반복 알림 ────────────────────────────┐
 │ 제목  [약 먹기                       ] │
 │ 반복  (매일) 매주  매달                │
 │ 시각  오전 7:00                    ›  │
 │ 열 곳 [선택                          ] │
 │ 누르면 콜비의 반복 화면이 열려요.      │
 │                   [취소]   [저장]     │
 └───────────────────────────────────────┘
```

- 칸·검사·문장은 `routine_form_fields.dart`로 뽑아 시트와 함께 쓴다.

## 5. 상태 흐름

### 5.1 업무 카드의 생애(이 SPEC이 더하는 끝 부분)

```
preparing → live → (approval) → summarizing → ended
                                              ├─ outcome 있음 → 결과 블록 + 칩 줄
                                              └─ outcome 없음 → 실패 문장(지금)
```

- 칩 줄은 `followUpChipsFor(task)`의 결과. 칩 하나의 상태: 보통 → 실행 중(눌린 동안 막힘) → 끝(캘린더만 "캘린더에 넣음"으로 남음, 근거는 INTG-001의 넣은 업무 기록).

### 5.2 후속 칩 고르기(`followUpChipsFor`)

```
입력: task 하나(outcome.nextActions·result·appointment, targetKind, status). 캘린더 연결 여부는 받지 않음
1. 끝난 상태가 아니거나 outcome 없음 → []
2. outcome.result == failed → add_calendar·share_result는 어느 경로든 빠짐
3. nextActions 있음(서버 next_actions):
     각 항목을 순서대로, 아래 조건을 만족하는 것만, 3개까지
       add_calendar       : offersCalendarDraft(outcome)   (연결 여부와 상관없이 칩. 누른 뒤 연결 있음 → 미리 보기, 없음 → 연결·파일 시트)
       call_again         : 줄 끝 [다시 걸기]와 같으므로 칩을 만들지 않음
       call_again_changed : 늘
       set_reminder       : reminderTitle 있음
       share_result       : result != failed
       open_map           : targetKind != person
4. nextActions 없음(구조 대체): [add_calendar (offersCalendarDraft일 때), share_result (result != failed)]
5. 칩 줄 밖, 줄 끝 고정: [다시 걸기](끝난 상태), [자세히 보기]
```

### 5.3 다른 곳에서 만든 업무(REQ-008)

```
NewCallScreen / PlanCardScreen ── createWithOneResend ──▶ task
        └── recordTaskInChat(ref, task)   (shell/chat_tab.dart)
              └── conversation.recordTask(task)
                    이미 taskStatus(taskId) 있음 → 아무것도 안 함
                    없음 → Summary.started(또는 예약 틀) + ChatTaskStatus
```

- 대화 안에서 만든 업무(`chat_call_start.dart:93` → `finishStart`)는 지금처럼 기록되고, 같은 업무가 계획 카드에서 다시 기록돼도 하나다.
- 기존 "새 메시지 N"의 `_unread`(`chat_thread.dart:190-206`)는 새로 더해진 항목만 센다. 업무가 끝나면 기존 카드가 바뀔 뿐 항목이 더해지지 않으므로 그대로 쓸 수 없고, 아래 §5.4처럼 따로 센다.

### 5.4 새 결과 점(REQ-010)

```
셸: isChatOnTop == false 이고 업무 X가 ended로 바뀜 이고 대화에 taskStatus(X) 있음
    → chatUnseenResults += X        (메모리)
X가 저장소에서 지워짐 / "대화 모두 지우기" → chatUnseenResults -= X
isChatOnTop이 참이 됨 → 점 지움
ChatThread(unseenTaskIds: chatUnseenResults)
    X 카드가 화면 밖 → "새 결과 N" 단추(모양은 "새 메시지 N"과 같음, 셈은 따로)
    X 카드가 보이게 됨(스크롤·단추) → chatUnseenResults -= X
```

### 5.5 도착 위치

| 들어옴 | 칸 | 다음 |
|---|---|---|
| 앱 시작·다시 켬 | 대화 | 맨 아래, 대화 승인이 있으면 자리에 |
| 예약 통화 알림 탭 | 대화 | `showTaskInChat(X)`: 승인 대기 → 초점 승인, 기록에 X → 스크롤·강조 1.2초, 없음 → 업무 상세 |
| 앱이 꺼진 상태의 알림 탭(`startReminderTaps` 첫 값) | 대화 | 대화 기록은 동기로 읽힌다(`conversation.dart:64-69`). 기록에 X 항목이 있으면 업무 목록을 기다리지 않고 셸 provider `pendingChatScrollProvider`에 X를 넣는다(대화 칸이 그려진 뒤 `ChatScroller`가 붙으면 한 번 실행하고 비움). 업무 목록은 "X가 승인 대기인가"를 가르는 데만 `reminderListWait`(2초)까지 기다려, 승인 대기면 초점 승인으로 바꾼다. 기록에 항목이 없으면 목록을 2초까지 기다려 승인 대기면 초점 승인, 아니면(시간 초과 포함) 업무 상세 |
| 승인 알림 띠 [답하기] | 대화 | 초점 승인(CHAT-002) |
| 반복 알림 탭 | 지금 그대로 | 정한 곳 열기, 못 열면 반복 상세 |
| 띠 누르기 | 대화 | §4.3 |

### 5.6 긴 대화의 비용

각 업무 카드는 `taskProvider(taskId)`를 지켜본다(지금 CHAT-005와 같음). 카드는 화면에 그려진 것만 만들어지고(목록이 지연 생성), 대화 기록은 보존 기간(기본 30일 `ChatRetention.days30`, `packages/kolbi_core/lib/src/chat/chat_retention.dart:11`·`:24`, 선택지 7·30·90일·지울 때까지)으로 줄어든다. 이 SPEC은 카드마다 지켜보는 것을 더하지 않는다(결과 블록·칩은 같은 `taskProvider` 값을 읽음). 알림 카드는 `routinesControllerProvider` 하나를 함께 읽는다.

## 6. 서버: `nextActions`

### 6.1 응답 모양(`CallOutcome`에 더함)

```json
{
  "result": "success",
  "source": "llm",
  "summary": "12월 5일 오후 3시로 예약했어요.",
  "keyFacts": ["진료비 약 3만 원"],
  "followUps": ["신분증 챙기기", "예약 하루 전 확인 전화"],
  "appointment": {"title": "강남치과 진료", "startsAt": "2026-12-05T15:00:00+09:00"},
  "nextActions": [
    {"kind": "add_calendar", "label": "12월 5일 캘린더에 넣기"},
    {"kind": "set_reminder", "label": "매달 정기 검진 알림", "followUp": 1,
     "reminder": {"title": "정기 검진 예약", "schedule": {"freq": "monthly", "dayOfMonth": 1, "time": "09:00"}}},
    {"kind": "share_result", "label": "결과 공유"}
  ]
}
```

- `kind`: `add_calendar` | `call_again` | `call_again_changed` | `set_reminder` | `share_result` | `open_map`.
- `label`: 1~24자, 전화번호 가림(`maskPhoneNumbers`). `followUp`: `followUps`의 0부터 번호(선택). `reminder`: `set_reminder`에만, `{title: 1~40자, schedule: RoutineScheduleBody}`(필수). `set_reminder`는 반복 알림(daily·weekly·monthly)에만 쓰고 약속 전 한 번 알림은 `add_calendar`로 간다(웹 검토 2026-12-03, 평가 `s13`). 일정이 없거나 검사를 통과하지 못하면 항목을 통째로 버린다.
- 없으면 필드가 없다(빈 배열을 보내지 않음). `features`에 `next_actions`.

### 6.2 만드는 곳

- `SUMMARY_SYSTEM_PROMPT`(`server/src/brain/prompts.ts:130`)에 더할 문장(영어, 지금 지시문 말투):
  `nextActions (0-3 objects {kind, label, followUp?, reminder?}): next steps the user can take right now in the app, only when the transcript supports them. kind is one of add_calendar (only with an appointment), call_again, call_again_changed (call again with different conditions), set_reminder (with reminder {title, schedule}; only for a REPEATING reminder, a one-time reminder before an appointment goes to add_calendar), share_result, open_map (visit a business). label is a short button text in the requested language (max 24 characters). followUp is the index of the followUps item this action covers. Never invent details.`
- 스키마(`aiBrain.ts:45-52`): `nextActions: z.unknown().optional()`. 꼴 검사는 `sanitizeNextActions`가 하며 틀린 항목만 버린다(`appointment`의 `confirmedAppointment`와 같은 방식, `aiBrain.ts:71-72`).
- 순서: `appointment` 확정(`aiBrain.ts:221`) 뒤 `sanitizeNextActions(raw, {result, hasAppointment: appointment != null, followUpCount: rest.followUps.length})`.
- 로그: `AiBrain`에는 로거가 없다(`brain/` 아래 로그는 `models/router.ts`뿐). 그래서 요약을 저장하는 `callService.ts:937`(`task.outcome = await this.brain.summarize(task)`) 바로 뒤, 지금 쓰는 `this.log`로 `nextActions`가 하나 이상일 때만 `this.log.info({ taskId, nextActions: {add_calendar: 1, share_result: 1} }, "Next actions suggested")` 한 줄을 남긴다. `label`·`title`은 남기지 않는다.
- 반복 일정 검사: `RoutineScheduleBody`는 지금 `server/src/http/schemas.ts:101`에 내보내지 않은 상수로 있다. `domain/nextActions.ts`가 `http`에 기대지 않도록 이 스키마를 `server/src/routines/schedule.ts`(새)로 옮겨 내보내고, `http/schemas.ts`와 `domain/nextActions.ts`가 함께 가져간다(동작 그대로, 기존 반복 알림 시험이 지킴).
- 같은 요약 호출 안이므로 모델 호출 수·제한 시간은 바뀌지 않는다(SRV-001 `TASK_TIMEOUTS`).

### 6.3 호환

- 옛 앱: 모르는 필드라 무시(D-1).
- 옛 서버·규칙 해석기·AI 실패: 필드 없음 → 앱 구조 대체(§5.2-3).

## 6.4 공유 글(REQ-016, OD-11 (B))

`buildShareText(task)`(`packages/kolbi_core/lib/src/follow_up.dart:20-42`)를 고친다. 상세 화면 [공유], 상세 화면 [요약 복사](`follow_up_actions.dart:163-166`, 클립보드), 대화 [결과 공유]가 같은 함수를 쓰므로 셋 다 바뀐다. [요약 복사]에도 가림이 걸리는 것은 의도다(클립보드도 다른 앱으로 붙여 넣어 밖으로 나가는 글이므로 공유와 같은 관문을 지남).

1. 지금처럼 줄을 모은다(결과 표지·상대·시각·요약·알아낸 내용·해야 할 일).
2. `targetKind == business`일 때만 상대 줄 다음에 "전화 {phoneNumber}" 한 줄. `person`·값 없음(`call_models.dart`의 `TargetKind?`)·`unknown`(`intake_models.dart:26-29`)이면 번호 줄 없음.
3. 글 전체에 전화번호 꼴 가림: 공백으로 나눈 조각 판정이 아니라 **글 안에서 번호 꼴을 찾아** 가린다. 꼴은 앞뒤가 숫자가 아니고 하이픈·공백·점 가운데 한 가지 구분자로 끝까지 나눈 번호(`(?<![0-9])0\d{1,2}([-. ])\d{3,4}\1\d{4}(?![0-9])`)다. 역참조로 구분자를 하나로 고정하므로 날짜 "2026.12.05"·시각은 잡지 않고, 카드 번호 조각("9012 3456 7890")은 앞이 숫자라 뒤보기에서 막힌다. 조사·괄호·문장 부호가 붙은 "010-9876-5432로", "02-555-1234에", "(02-555-1234)", "…5432.", 공백·점으로 나눈 "010 9876 5432", "02.555.1234"도 잡는다. `business`면 찾은 번호의 숫자가 상대 번호(숫자만 비교, 구분자가 달라도 같음)와 같으면 남기고 나머지를 "[전화번호]"로, 그 밖에는 모두 가린다. 이 "글 안에서 찾기"는 공유 글 전용으로 `follow_up.dart`에 둔다. 조각 판정은 kolbi_core에 이미 있는 같은 꼴 둘(`chat_retention.dart:47` `_phonePiece`, `approval_comment.dart:43` `_phoneToken`, 둘 다 `^0\d{1,2}-\d{3,4}-\d{4}$`)을 한 함수 `isPhoneToken`으로 모아 그대로 쓰며(기존 두 곳의 동작 그대로), 이 함수에는 "서버 `approvalComment.ts`·CHAT-004 저장·화면 가림과 짝, 넓히지 말 것" 주석을 단다. 구분자 없이 붙여 쓴 번호("01098765432")는 가리지 못하므로 남는 위험으로 둔다(서버가 모델 입력의 전화번호를 가리므로 요약·알아낸 내용에 남는 일은 드묾).
4. 글 전체에 `maskCardNumbersForDisplay`(`packages/kolbi_core/lib/src/chat/chat_retention.dart:56`). 3 다음에 하므로 전화번호 꼴은 이미 처리되어 있다(이 함수는 전화번호 꼴 조각을 가리지 않음).

## 7. 저장

| 항목 | 종류 | 저장 필드 | 비고 |
|---|---|---|---|
| 진행 상태 | `taskStatus` | `taskId`, `targetName` | 지금 그대로 |
| 알림 카드 | `routine`(새) | `routineId`, `title` | 제목은 사용자가 쓴 알림 제목(숫자 가림 규칙 적용) |
| 요약 | `summary` | `template` | 새 틀 `calendarAdded`("캘린더에 일정을 넣었어요") 하나. 알림 저장은 알림 카드 항목이 대신함 |
| 공유 안내 본 적 | `shared_preferences` 키 `chat.shareNoticeSeen` | bool | 대화 기록 밖. "대화 모두 지우기"(CHAT-004 REQ-010)가 함께 지움(AC-016) |

결과 글·알아낸 내용·`nextActions`는 어디에도 저장하지 않는다(REQ-012).

## 8. 차별화로 고른 작은 편의(소유자 요청 "세세한 편의성, 직관성")

| 편의 | 어디 |
|---|---|
| 할 일이 있을 때만 나타나는 한 줄 띠, 누르면 그 카드로 스크롤·강조 | REQ-006·007 |
| 다른 칸에 있을 때 끝난 결과는 대화 칸 점, 돌아오면 "새 결과 N" | REQ-010 |
| AI가 고른 칩이 무엇을 하는지 글로 말함("12월 5일 캘린더에 넣기") | REQ-013·019 |
| 칩이 대신한 "해야 할 일" 줄은 숨겨 같은 말을 두 번 보이지 않음(짝짓기는 서버 AI) | REQ-011·019 |
| [조건 바꿔 다시]는 부탁할 일 칸을 고치는 상태·커서 끝으로 엶 | REQ-015 |
| 캘린더 없을 때 막지 않고 [연결하기]·[파일 받기] 둘을 줌, 넣은 뒤 칩이 "넣음"으로 | REQ-014 |
| 알림 카드에 다음 알림 시각과 바로 끄기 | REQ-022 |
| 대화 칸 다시 누르면 맨 아래, 키보드가 올라오면 탭 막대 숨김 | REQ-001 |
| 연습 서버는 위 막대 알약 하나로 늘 보임 | REQ-004 |
| 공유 글에 업체 번호 한 줄, 다른 번호·카드 번호는 가림 | REQ-016 |
| 빈 대화에서 최근 장소 칩 한 번으로 부탁 시작(보내지는 않음) | REQ-003 |

## 9. SRV-002로 넘기는 연결 지점

- "다시 걸어", "조건 바꿔서 다시", "그 알림 꺼 줘", "내 알림 보여 줘": SRV-002 `intent`가 오면 각각 REQ-015의 확인 카드 열기, REQ-022의 `pause`, 업무 탭 반복 묶음 열기에 잇는다. 이 SPEC은 그 실행 함수를 칩·카드에서 부르는 모양으로 두어(`ChatTaskActions`·알림 카드 콜백) SRV-002가 같은 함수를 부르면 된다.
- `reminderDraftFor`가 SRV-002에서 바뀌어도 양식 카드는 `RoutineDraft`만 받으므로 바뀌지 않는다.
