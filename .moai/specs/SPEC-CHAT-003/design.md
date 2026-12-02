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

- `isChatOnTop(router)`(새, `navigation.dart`): 고른 가지가 대화이고 그 가지에 쌓인 화면이 없으면 참. 경로 문자열(`/assistant`, `/`)을 비교하지 않는다. 쓰는 곳: 승인 알림 띠(`approval_listener.dart:45` `_assistantOnTop`, `:75`의 건너뛰기 판정), `openAssistantForApproval`, 새 결과 점(§5.4). 같은 경로 접두 판정을 쓰는 `openSettings`(`navigation.dart:110-114`)는 "고른 가지 = 대화"로 바꾼다. `assistantLocation`(`navigation.dart:131-132`)은 이 판정에 쓰지 않으며, 옛 주소 넘김 시험에서만 남는다.
- `openAssistant(router, {text, fill})`(OD-12 (A)): 대화 칸을 고른 뒤 대화 칸 가지에 쌓인 화면만 닫는다(상한 32, `openTask`와 같은 방식). 다른 가지에 쌓인 화면(업무 상세 등)은 그대로 둔다. 그다음 `fill`·`text`를 `pendingChatFillProvider`에 넣는다. 대화 칸은 그 값을 한 번 읽고 비운다. 옛 주소 넘김이 `extra`를 잃어도 같은 길이라 동작이 같다(plan §A.3-2).
- `openAssistantForApproval`: `isChatOnTop`이 참이면 아무것도 하지 않고(지금 `:62`의 "비서가 맨 위" 분기), 대화 칸 가지에 화면이 쌓여 있으면 그것들을 닫고(지금 `:63-72`의 "비서 아래 경로에서 되돌아감" 분기), 다른 칸이면 대화 칸을 고른다. 초점 승인 장치는 그대로. 셋째 분기에서 다른 가지의 쌓인 화면은 닫지 않는다(OD-12 (A)).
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
- 배치: 지금 `TabScaffold`는 `Column` 안 `Expanded`라서 위 칸에 탭 막대를 뺀 높이를 넘긴다(`tab_scaffold.dart:107-127`). 알약을 내용 위에 띄우면(`Stack`) 그 높이는 화면 전체가 되므로, 셸이 알약 높이 + 아래 안전 영역을 모든 칸의 `MediaQuery.padding.bottom`으로 넘긴다(지금의 `removePadding(removeBottom: true)` 대신). 각 칸의 목록은 그 여백만큼 아래에 빈자리를 두어 마지막 줄·아래 단추가 가리지 않는다(`ListView`·`SafeArea`가 이미 `padding.bottom`을 쓰는 곳은 바꿀 것이 없고, 쓰지 않는 곳은 plan §B.6에 적음). "지금 할 일" 자리 85% 상한(`chat_thread.dart:335`)은 `height − padding.bottom`으로 잰다.
- 스낵바: 셸 바탕의 `ScaffoldMessenger`가 띄우는 스낵바(승인 알림 띠 포함, `SnackBarBehavior.floating`)는 각 칸 `Scaffold`의 아래 여백 위에 뜨므로 알약 위에 놓인다. 키보드가 올라와 알약이 숨으면 키보드 위에 뜬다.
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
 │ [📅 12월 5일 캘린더에 넣기] [🔔 하루 전 알림] │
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
| 앱이 꺼진 상태의 알림 탭(`startReminderTaps` 첫 값) | 대화 | 업무 목록(`callsControllerProvider`)과 대화 기록(CHAT-004 불러오기)을 `reminderListWait`(2초)까지 기다린 뒤 위 줄 규칙. 스크롤은 셸 provider `pendingChatScrollProvider`에 업무 ID로 넣고, 대화 칸이 그려진 뒤(`ChatScroller`가 붙은 뒤) 한 번 실행하고 비움. 2초 안에 준비되지 않으면 업무 상세 |
| 승인 알림 띠 [답하기] | 대화 | 초점 승인(CHAT-002) |
| 반복 알림 탭 | 지금 그대로 | 정한 곳 열기, 못 열면 반복 상세 |
| 띠 누르기 | 대화 | §4.3 |

### 5.6 긴 대화의 비용

각 업무 카드는 `taskProvider(taskId)`를 지켜본다(지금 CHAT-005와 같음). 카드는 화면에 그려진 것만 만들어지고(목록이 지연 생성), 대화 기록은 보존 기간(기본 30일, 최대 "지울 때까지")으로 줄어든다. 이 SPEC은 카드마다 지켜보는 것을 더하지 않는다(결과 블록·칩은 같은 `taskProvider` 값을 읽음). 알림 카드는 `routinesControllerProvider` 하나를 함께 읽는다.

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
    {"kind": "set_reminder", "label": "하루 전 알림", "followUp": 1,
     "reminder": {"title": "강남치과 예약 확인"}},
    {"kind": "share_result", "label": "결과 공유"}
  ]
}
```

- `kind`: `add_calendar` | `call_again` | `call_again_changed` | `set_reminder` | `share_result` | `open_map`.
- `label`: 1~24자, 전화번호 가림(`maskPhoneNumbers`). `followUp`: `followUps`의 0부터 번호(선택). `reminder`: `set_reminder`에만, `{title: 1~40자, schedule?: RoutineScheduleBody}`.
- 없으면 필드가 없다(빈 배열을 보내지 않음). `features`에 `next_actions`.

### 6.2 만드는 곳

- `SUMMARY_SYSTEM_PROMPT`(`server/src/brain/prompts.ts:130`)에 더할 문장(영어, 지금 지시문 말투):
  `nextActions (0-3 objects {kind, label, followUp?, reminder?}): next steps the user can take right now in the app, only when the transcript supports them. kind is one of add_calendar (only with an appointment), call_again, call_again_changed (call again with different conditions), set_reminder (with reminder {title, schedule?}), share_result, open_map (visit a business). label is a short button text in the requested language (max 24 characters). followUp is the index of the followUps item this action covers. Never invent details.`
- 스키마(`aiBrain.ts:45-52`): `nextActions: z.unknown().optional()`. 꼴 검사는 `sanitizeNextActions`가 하며 틀린 항목만 버린다(`appointment`의 `confirmedAppointment`와 같은 방식, `aiBrain.ts:71-72`).
- 순서: `appointment` 확정(`aiBrain.ts:221`) 뒤 `sanitizeNextActions(raw, {result, hasAppointment: appointment != null, followUpCount: rest.followUps.length})`.
- 로그: `AiBrain`에는 로거가 없다(`brain/` 아래 로그는 `models/router.ts`뿐). 그래서 요약을 저장하는 `callService.ts:937`(`task.outcome = await this.brain.summarize(task)`) 바로 뒤, 지금 쓰는 `this.log`로 `nextActions`가 하나 이상일 때만 `this.log.info({ taskId, nextActions: {add_calendar: 1, share_result: 1} }, "Next actions suggested")` 한 줄을 남긴다. `label`·`title`은 남기지 않는다.
- 반복 일정 검사: `RoutineScheduleBody`는 지금 `server/src/http/schemas.ts:101`에 내보내지 않은 상수로 있다. `domain/nextActions.ts`가 `http`에 기대지 않도록 이 스키마를 `server/src/routines/schedule.ts`(새)로 옮겨 내보내고, `http/schemas.ts`와 `domain/nextActions.ts`가 함께 가져간다(동작 그대로, 기존 반복 알림 시험이 지킴).
- 같은 요약 호출 안이므로 모델 호출 수·제한 시간은 바뀌지 않는다(SRV-001 `TASK_TIMEOUTS`).

### 6.3 호환

- 옛 앱: 모르는 필드라 무시(D-1).
- 옛 서버·규칙 해석기·AI 실패: 필드 없음 → 앱 구조 대체(§5.2-3).

## 6.4 공유 글(REQ-016, OD-11 (B))

`buildShareText(task)`(`packages/kolbi_core/lib/src/follow_up.dart:20-42`)를 고친다. 상세 화면 [공유]와 대화 [결과 공유]가 같은 함수를 쓰므로 둘 다 바뀐다.

1. 지금처럼 줄을 모은다(결과 표지·상대·시각·요약·알아낸 내용·해야 할 일).
2. 상대가 업체(`targetKind`가 `person`이 아님)이면 상대 줄 다음에 "전화 {phoneNumber}" 한 줄.
3. 글 전체에 전화번호 꼴 가림: 업체면 상대 번호(숫자만 비교)와 같은 것은 남기고 나머지를 "[전화번호]"로, 사람이면 모두 가림. 꼴은 서버 `maskPhoneNumbers`(`server/src/domain/intake.ts:31`)와 같은 규칙을 kolbi_core에 둔다(개인 정보 관문, 12 §1.2).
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
