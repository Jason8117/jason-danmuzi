# SPEC-CHAT-005 설계 (0.1.1)

모든 값은 `packages/kolbi_ui/lib/src/theme/tokens.dart`의 토큰 이름으로 적는다. 비서 화면은 언제나 몰입형 어두운 테마다(`KolbiTheme.immersive()` = `AppTheme.dark()`, `packages/kolbi_ui/lib/src/theme/immersive_theme.dart:9`). 아래 그림의 글자는 실제 문구다. OD는 2026-11-30 결정값으로 그렸다(`spec.md` §5). 첨부는 §11, 연결 시트는 §12.

## 1. 구조

### 1.1 어디에 무엇을 두는가

| 층 | 파일 | 하는 일 |
|---|---|---|
| `kolbi_core` | `src/chat/chat_layout.dart`(새) | `chatThreadItems(entries)`: 하루 머리줄·시간 구분선·묶음 자리(첫·가운데·끝)·시각 표시 여부·시작 요약의 화면 자리를 계산한 표시 항목 목록. `chatTaskCardOf(task, now)`: 업무 카드 모델(단계, 제목, 번호, 지난 시간, 통화 시간, 결과 표지, 결과 문장) |
| `kolbi_core` | `src/chat/chat_tokens.dart`(새) | `chatTokensFor(text)`: 전화번호·시각·금액 조각(시작·끝 위치, 종류, 보인 글자, 번호면 숫자만) |
| `kolbi_core` | `src/chat/chat_attachments.dart`(새), `chat_entries.dart`·`chat_retention.dart`(고침) | 첨부 값과 규칙(§11.4), 저장 종류 `UserAttachment`와 그 가리기 |
| `kolbi_ui` | `src/widgets/chat_attachments.dart`(새) | `KolbiAttachmentTile`, `KolbiAttachmentStrip` |
| `kolbi_ui` | `src/widgets/chat_chrome.dart`(새) | `KolbiChatTopBar`, `KolbiTypingDots`, `KolbiCallWave`, `KolbiJumpButton` |
| `kolbi_ui` | `src/widgets/chat_text.dart`(새) | `KolbiLinkedText`: 글과 조각 목록을 받아 칩 글자로 그리고 누름을 알림 |
| `kolbi_ui` | `src/widgets/chat_bubble.dart`(고침) | 묶음 모양·시각·밝은 사용자 채움·점 세 개, 너비는 열 기준 |
| `kolbi_ui` | `src/widgets/transcript_view.dart`(고침) | 선택 인자 `lineBuilder` 하나(없으면 지금과 같음) |
| 앱 셸 | `app/lib/shell/chat_cards.dart`(고침) | 업무 카드 빌더에 `ChatTaskActions`(다시 걸기, 승인으로 가기, 칩 누름) 손잡이 |
| 앱 비서 | `assistant_screen.dart`, `chat_thread.dart`, `conversation.dart`(고침), `chat_menus.dart`(새) | 틀, 스크롤, 메뉴, [+]·칩 시트, 통화 끝 알림, `openConfirm(PlanDraft)` |
| 앱 통화 | `task_status_card.dart`, `chat_call_transcript.dart`, `chat_approval_card.dart`(고침) | 업무 카드 생애, 카드 안 창, 승인 카드 머리줄 누름 |
| 앱 코어 | `app/lib/core/chat/attachment_files.dart`(새), `conversation_store.dart`(고침) | 첨부 파일 저장소 포트·어댑터, 기록 변화 뒤 파일 정리 |
| 앱 비서 | `attachments/attachment_picker.dart`(새) | 고르기 포트와 플러그인 어댑터 |

`app/lib/features/calls/presentation/chat/` 안에는 새 파일을 두지 않는다. 그 폴더는 `.create(`가 `chat_call_start.dart`에만, `openTask`가 `task_status_card.dart`에만 있어야 한다(`app/test/chat_test.dart:806-825`). 다시 걸기는 셸 손잡이로 대화 제어기의 `show`를 부르고, 상세 열기는 지금처럼 `task_status_card.dart`의 `openTask`만 쓴다.

### 1.2 상태가 사는 곳

| 상태 | 사는 곳 | 수명 |
|---|---|---|
| 맨 아래 여부, 안 읽은 수 | `_ChatThreadState` | 화면 |
| 통화 지난 시간 1초 시계 | 업무 카드 위젯 상태(`Timer.periodic`, 통화 중에만) | 카드 |
| 끝을 알린 업무 ID | `_AssistantScreenState`(열 때 이미 끝난 업무를 미리 넣음) | 화면 |
| 승인 카드 강조 한 번 | `ChatApprovalLink`에 `highlight()` 신호(새 메서드, 기존 메서드 그대로) | 화면 |
| 기록·대기 카드·보내는 중 | 대화 제어기(바꾸지 않음) | 앱 |
| 고른 첨부(보내기 전) | `_AssistantScreenState` | 화면(닫으면 버림, 파일은 아직 복사하지 않음) |
| 첨부 파일 | 앱 캐시 폴더 `chat_attachments/`(웹은 세션 메모리) | 가리키는 기록 항목과 같음 |
| 위치 상태(연결 시트) | 시트 위젯 상태, 열 때 `access()` 한 번 | 시트 |

## 2. 화면 배치

### 2.1 휴대폰 390×844 (대화 중, 통화 중)

```
┌──────────────────────────────────────┐
│ (✕)            ◉ Orb          (⋯ 메뉴)│ ← 떠 있는 상단 막대, 반투명 흐림
│               [ 콜비 ]               │   (뒤로 기록이 흐리게 지나감)
│                                      │
│          11월 30일 월요일             │ ← 하루 머리줄(⋮ 없음)
│                                      │
│        ┌──────────────────────────┐  │
│        │ 070-4413-9566 전화해서    │  │ ← 사용자: Periwinkle 바탕,
│        │ 사고접수 해 줘 …          │  │   Midnight 글자
│        └──────────────────────────┘  │
│                         오후 2:23    │ ← 묶음 끝에만 시각
│ ┌────────────────────────────┐       │
│ │ DB손해보험에 전화를 시작했어요│      │ ← 시작 요약(비서 말풍선, 카드 위로)
│ └────────────────────────────┘       │
│ ┌──────────────────────────────────┐ │
│ │ [☎] DB손해보험 통화   (●통화 중) │ │ ← 업무 카드 머리줄
│ │     070-4413-9566     ılıl 1:46  │ │   파형 + 지난 시간
│ │ ┌──────────────────────────────┐ │ │
│ │ │░░░ (위쪽 흐림) ░░░░░░░░░░░░░░│ │ │ ← 카드 안 통화 글 창
│ │ │ DB손해보험                    │ │ │   (TranscriptView 그대로)
│ │ │ [222가 7611로 확인되었습니다.] │ │ │
│ │ │                      콜비     │ │ │
│ │ │    [222가7611입니다. 다시 …]  │ │ │
│ │ └──────────────────────────────┘ │ │
│ │ [전체 보기]          [☎ 통화 끊기]│ │
│ └──────────────────────────────────┘ │
│                                 (⌄)  │ ← 맨 아래 단추(맨 아래가 아닐 때)
│ ┌──────────────────────────────────┐ │
│ │ (+)  콜비에게 부탁하기   (🎤)  (☎)│ │ ← 알약 입력 막대, 끝 단추 = 전화
│ └──────────────────────────────────┘ │
└──────────────────────────────────────┘
```

### 2.2 넓은 화면 1456×839

상단 막대는 화면 너비 전체, 기록·자리·입력 막대는 가운데 720 열이다(`ResponsiveBody` 기본 `maxWidth: 720`, `packages/kolbi_ui/lib/src/widgets/common.dart:9`). 말풍선 최대 너비는 min(720×0.82, 560) = 560이다. 지금은 화면 너비 기준(`chat_bubble.dart:41`)이라 1456 화면에서 1194까지 늘어날 수 있었는데, 열 안에서 쓰이므로 `LayoutBuilder`의 너비로 바꾼다. 맨 아래 단추는 열 오른쪽 끝(열 오른쪽 가장자리에서 `AppSpace.lg` 안쪽)이다. 웹에서 마우스를 항목에 올리면 항목 오른쪽에 작은 ⋯ 단추(키 `chat-entry-menu-{ID}`)가 나타난다.

```
┌────────────────────────────────────────────────────────────────────────────┐
│ (✕)                                ◉ Orb                          (⋯ 메뉴)  │
│                                   [ 콜비 ]                                  │
├──────────────────────┬──────────────────────────────┬──────────────────────┤
│                      │        11월 30일 월요일       │                      │
│                      │          ┌───────────────┐ ⋯ │ ← 마우스를 올렸을 때  │
│                      │          │ 라 파스타 …    │   │                      │
│                      │ ┌──────────────────────┐    │                      │
│                      │ │ [☎] 라 파스타 통화 …  │    │                      │
│                      │ └──────────────────────┘    │                      │
│                      │                       (⌄)   │                      │
│                      │ ┌ 지금 할 일 자리(카드) ┐    │                      │
│                      │ ( + │ 콜비에게 부탁하기 │🎤│☎)│                      │
└──────────────────────┴──────────────────────────────┴──────────────────────┘
```

### 2.3 쌓는 순서와 지킬 배치 규칙

```
Column(key: chat-thread)
 ├─ Expanded
 │   └─ Stack
 │       ├─ ListView(기록)          ← 첫 Scrollable이어야 함(chat_test.dart:752-757)
 │       ├─ 위 막대(Positioned top)  ← 목록 위쪽 여백 = 막대 높이 + 위 안전 영역
 │       ├─ 아래 흐림 띠(16, 입력 막대 쪽)
 │       └─ 맨 아래 단추(Positioned bottom-right)
 └─ ConstrainedBox(maxHeight: 85%)  ← 지금 그대로(chat_thread.dart:149-176)
     ├─ Flexible(key: chat-pending-slot) 자리 카드
     └─ ChatInputArea(알약 입력 막대)
```

- 입력 막대는 겹쳐 띄우지 않고 지금처럼 열의 맨 아래에 둔다. 그래야 "자리와 입력이 높이 85% 이하", "자리 = 카드 높이", "카드와 입력 사이 틈 1 미만" 시험(`chat_approval_test.dart:540-563`)이 그대로 성립한다. 참고 화면의 "떠 있는" 느낌은 알약 모양, 그 바깥 투명 배경, 목록 끝의 16 높이 흐림 띠로 낸다.
- 상단 막대는 목록 위에 겹친다. 흐림은 `BackdropFilter`(시그마 16) + `surface` 72% 불투명. `MediaQuery.highContrastOf`가 참이면 흐림 없이 `surface` 100%.
- 첫 화면(음성·글 모드)은 지금의 `Scaffold.appBar`를 쓰고, 대화 모드에서만 `appBar`를 비우고 위 막대를 그린다(`assistant_screen.dart:687-711`).

## 3. 부품

### 3.1 상단 막대 `KolbiChatTopBar`

| 자리 | 내용 | 키 | 이름(화면 낭독기) | 크기 |
|---|---|---|---|---|
| 왼쪽 | 둥근 닫기(✕), `surfaceContainerHigh` 원 | `assistant-close` | "닫기"(`CloseButton` 기본) | 48 |
| 가운데 | Orb 40 + 그 아래 알약 | `assistant-orb`, 알약 `chat-topbar-name` 또는 `assistant-status-chip` | 알약 글자(Orb는 장식, `ExcludeSemantics` 그대로) | 알약 높이 28 이상, 글자 `labelLarge` |
| 오른쪽 | 알약 단추 "⋯" | `chat-menu` | "대화 메뉴" | 48 |

오른쪽 메뉴 시트: [비서 설정](경로 `assistant-settings`, 키 `chat-open-settings`) + [대화 모두 지우기](키 `chat-clear-all`, 지금 동작 그대로, `assistant_screen.dart:622-641`). 알약은 `_chipLabel`이 `null`이면 "콜비", 아니면 그 문구를 `Chip`(키 `assistant-status-chip`)으로 그린다. 그래서 "기다리는 중에는 칩 없음"(`chat_approval_test.dart:567-600`)이 그대로다. 글자 2배에서 알약은 한 줄 말줄임.

### 3.2 입력 막대 `ChatInputArea`(고침)

```
( + ) [ 콜비에게 부탁하기 ……………… ] (🎤) (● 끝 단추)
  48        Expanded, 최대 4줄          48     48 원
```

- 바탕: `surfaceContainerHigh`, 모서리 `AppRadius.pill`, 바깥 여백 `AppSpace.md`. 입력칸은 테두리 없음(`InputBorder.none`).
- 미리보기 줄: 고른 첨부가 있으면 입력 막대 바로 위(받아쓰는 말·알림 줄 아래)에 `KolbiAttachmentStrip`(§11.2).
- 끝 단추: 글이 있거나 고른 첨부가 있거나 보내는 중이면 `IconButton.filled`(키 `assistant-intake-send` 감싼 `home-intake-send`, 툴팁 "보내기", 지금 회전 표시 그대로), 아니면 흰 원(`AppColors.white` 바탕, `AppColors.midnight` 아이콘, 키 `chat-call`, 툴팁 "전화 부탁하기"). 흰 원 위 Midnight 아이콘 대비 약 17:1.
- Orb·상태 칩 줄(`chat_thread.dart:362-374`)은 없앤다(상단 막대로 옮김). 받아쓰는 말과 알림 줄은 막대 위에 그대로.

### 3.3 말풍선

| 종류 | 정렬 | 바탕 | 글자 | 모서리 | 비고 |
|---|---|---|---|---|---|
| 사용자 | 오른쪽 | `AppColors.periwinkle` (OD-5 (A)) | `AppColors.midnight` | `AppRadius.lg`, 묶음 가운데는 오른쪽 위·아래 `AppSpace.xs` | 말로 보낸 것은 마이크 아이콘(지금 그대로) |
| 비서 | 왼쪽 | `surfaceContainerHigh` | `onSurface` | `AppRadius.lg`, 묶음 가운데는 왼쪽 `AppSpace.xs` | 칩 글자 |
| 요약(시작 외) | 가운데 | 없음 | `onSurfaceVariant`, `bodyMedium` | — | 지금 `KolbiChatNote` 그대로 |
| 점 세 개 | 왼쪽 | `surfaceContainerHigh` | 점 `onSurfaceVariant` | `AppRadius.lg` | 키 `chat-typing`, 450ms 주기 차례로 위로 2, 동작 줄이기면 멈춤 |
| 결과 요약 | 왼쪽 | `surfaceContainerHigh` | `onSurface` | `AppRadius.lg` | 키 `chat-task-result-{ID}`, 카드 바로 아래 |

밝은 테마(위젯 묶음 시험 `chat_widgets_test.dart`의 `dark: false`)에서는 사용자 말풍선을 지금처럼 `primaryContainer`/`onPrimaryContainer`로 둔다. 비서 화면은 늘 어둡기 때문에 Periwinkle은 어두운 테마에서만 쓰인다.

간격: 다른 쪽으로 바뀌거나 묶음이 끝나면 위 `AppSpace.md`, 묶음 안은 `AppSpace.xs / 2`(= 2). 시각 글자: `labelSmall`, `onSurfaceVariant`, 사용자는 오른쪽·비서는 왼쪽 정렬, "오전/오후 h:mm"(서울 시간, `intl` `a h:mm` ko).

### 3.4 목록 표시 항목 `chatThreadItems`

입력: 저장된 항목 목록(오래된 것이 앞, 시각은 UTC). 출력: 표시 항목 목록. 규칙(서울 시간 기준):

1. 서울 날이 앞 항목과 다르면 `DayHeader`(지금 규칙 그대로).
2. 같은 날 안에서 앞 항목과 60분 이상 벌어지면 `TimeDivider("오후 2:23")`.
3. 쪽(side): 사용자 말·첨부 = 오른쪽, 비서 말·시작 요약 = 왼쪽, 다른 요약 = 가운데, 업무 카드 = 왼쪽 카드.
4. 묶음: 같은 쪽(오른쪽 또는 왼쪽 말풍선)이고 앞 항목과 60초 안이며 사이에 머리줄·구분선이 없으면 같은 묶음. 업무 카드와 가운데 요약은 묶음을 끊는다. 각 말풍선에 `groupPosition` ∈ {alone, first, middle, last}, `showTime` = alone 또는 last.
5. 시작 요약의 자리: `Summary(started)`가 바로 앞 항목 `ChatTaskStatus`와 `targetName`이 같고 10초 안이면, 두 항목의 표시 순서를 바꾼다(요약 → 카드). 저장 순서는 그대로다.

예시 표(시험 고정값, `kolbi_core` 시험):

| # | 입력(종류@서울 시각) | 기대 |
|---|---|---|
| 1 | 사용자@14:23:00, 사용자@14:23:40 | 한 묶음(first, last), 시각은 둘째만 |
| 2 | 사용자@14:23:00, 사용자@14:24:01 | 두 묶음(alone, alone) |
| 3 | 사용자@14:23, 비서@14:23 | 쪽이 달라 둘 다 alone |
| 4 | 비서@14:23, 요약(취소)@14:23, 비서@14:23 | 가운데 요약이 끊음: alone, 요약, alone |
| 5 | 업무카드(라 파스타)@14:23:00, 시작요약(라 파스타)@14:23:00 | 표시: 시작요약, 업무카드 |
| 6 | 업무카드(라 파스타)@14:23, 시작요약(파스타 하우스)@14:23 | 순서 그대로 |
| 7 | 비서@10:00, 비서@11:30(같은 날) | 사이에 `TimeDivider("오전 11:30")` |
| 8 | 비서@23:59(29일), 비서@00:01(30일) | `DayHeader(30일)`만, 시간 구분선 없음 |
| 9 | 빈 목록 | 빈 목록 |
| 10 | 첨부@14:23:00, 사용자@14:23:00 | 같은 오른쪽 묶음(first, last), 시각은 둘째만 |

## 4. 업무 카드

### 4.1 모델 `chatTaskCardOf(CallTask task, DateTime now)`

| 필드 | 값 |
|---|---|
| `phase` | `preparing`(planning·awaitingApproval) / `live`(dialing·ringing·inProgress) / `wrapping`(summarizing) / `ended`(completed·failed·canceled) |
| `title` | "{targetName} 통화" |
| `subtitle` | `formatPhone(phoneNumber)` |
| `elapsed` | `live`이고 `connectedAt`이 있으면 `now - connectedAt`(음수면 0), "m:ss" |
| `duration` | `wrapping`/`ended`이고 `connectedAt`·`endedAt`이 둘 다 있으면 "통화 N분 N초"(1분 미만은 "통화 N초") |
| `resultLabel` | `outcome?.result.label` |
| `resultTone` | success → positive, partial → neutral, failed → critical, unverified → neutral(D-13) |
| `resultText` | `outcome.summary`가 비지 않으면 그것, 아니면 `failed`일 때 "{곳} 통화를 마치지 못했어요. [다시 걸기]로 다시 해 볼 수 있어요", 그 밖에는 `null` |
| `canRedial` | `ended` |

SRV-001이 오면 같은 모델에 `approvalKind`·`approvalAmount`(승인 칩 옆 표지), `failureReason`(`failureCode`로 고른 정해진 문장, `resultText` 대신), `targetKind`(머리줄 아이콘: 전화·가게·병원)를 더한다. 이 SPEC은 그 자리를 두지 않고(쓰지 않는 필드를 미리 만들지 않음) 모델 함수 하나에서만 고치면 되도록 카드가 모델만 읽게 한다.

### 4.2 상태별 모습

```
준비(preparing)
┌──────────────────────────────────────┐
│ [☎] 라 파스타 통화         (◌ 계획 세우는 중)│
│     02-1234-5678                     │
│     전화 준비 · 통화 계획을 세우고 있어요  │ ← 지금 단계 한 줄 그대로
│                          [자세히 보기] │
└──────────────────────────────────────┘

통화 중(live) — §2.1 그림. 머리줄 오른쪽: 상태 칩 + 파형 + "1:46".

승인 대기(live + 대화 승인 있음)
┌══════════════════════════════════════┐ ← 테두리 attention accent 2px
║ [☎] 라 파스타 통화        (✋ 승인 대기) ║ ← StatusChip(needsApproval) 그대로
║     02-1234-5678          ılıl 0:52  ║
║ ┌ 통화 글 창 ┐                         ║
║ [승인하러 가기 ↓]        [☎ 통화 끊기] ║ ← 키 chat-task-approval-task-1
└══════════════════════════════════════┘

끝남(ended)
┌──────────────────────────────────────┐
│ [☎] 라 파스타 통화            (✓ 완료) │
│     02-1234-5678                     │
│ (목표 달성)  통화 1분 46초             │ ← 결과 표지(tone 색) + 시간
│ [통화 글 보기 (14줄)]                  │
│              [다시 걸기] [자세히 보기] │
└──────────────────────────────────────┘
┌────────────────────────────────────┐
│ 금요일 7시 2명으로 예약했어요. …      │ ← 결과 요약 말풍선
└────────────────────────────────────┘
```

카드 안에서 상태 칩의 글자(`TaskStatus.label`)는 한 번만 나온다. 결과 표지·시간·단계 문장에 "통화 중"·"완료" 같은 상태 글자를 다시 쓰지 않는다(`chat_test.dart:1094-1099`, `chat_call_test.dart:204-210`가 `findsOneWidget`으로 셈).

### 4.3 카드 안 통화 글 창

- 바탕 `AppColors.darkBackground`(카드 `surfaceContainerLowest` = `darkSurface`보다 한 단 어두움), 모서리 `AppRadius.md`, 안쪽 여백 `AppSpace.sm`.
- 위쪽 24 높이에 `ShaderMask` 흐림(바탕색 → 투명). 3줄 이하면 흐림 없음.
- 안의 규칙·키·문구는 CHAT-002 그대로(`chat_call_transcript.dart:20-93`). [전체 보기]로 펼치면 창은 늘어나고 따로 스크롤하지 않는다(목록 하나만 스크롤).
- 줄 글자는 `TranscriptView(lineBuilder:)`로 `KolbiLinkedText`를 써서 칩을 보인다. 업무 상세·통화 중 화면은 `lineBuilder`를 넘기지 않으므로 지금과 같다.

### 4.4 파형 `KolbiCallWave`

막대 5개(폭 2, 간격 2, 높이 6~16), `live.accent` 색. 1100ms(`AppMotion.pulse`) 주기로 높이가 차례로 바뀜. 동작 줄이기면 고정 높이. `ExcludeSemantics`(장식). 지난 시간은 `Semantics(label: "통화 시간 1분 46초")`, `liveRegion` 아님.

### 4.5 승인 연결

- [승인하러 가기]: `ref.read(chatApprovalFocusProvider.notifier).set((taskId, approvalId))` → 대기열이 그 승인을 머리로(OD-5 (A), `chat_approvals.dart`). 그 뒤 `ChatApprovalLink.highlight()` → 자리의 승인 카드가 `AppMotion.slow` 동안 attention 테두리를 한 번 밝혔다 돌아옴(동작 줄이기면 생략), 그리고 `SemanticsService`가 아닌 `FocusNode.requestFocus`로 카드 첫 단추([거절])에 초점. `set`은 단호한 알림 한 번을 다시 부를 수 있다(`takeAnnounce`, `assistant_screen.dart:118-132`): 이미 알린 승인은 `_announcedApprovals`에 있어 다시 알리지 않는다.
- 승인 카드 머리줄 "{곳} 통화"를 `InkWell`(키 `chat-approval-task`)로: 누르면 `Scrollable.ensureVisible(업무 카드 context, alignment: 0.3)`. 대화 기록에 그 업무 카드가 없으면(다른 업무) 누름 없음.

## 5. 스크롤

```
상태: atBottom(끝에서 48 안), unread(int)

새 항목 들어옴:
  마지막 새 항목이 UserSaid      → 맨 아래로, unread = 0
  atBottom                      → 맨 아래로(다음 프레임)
  그 밖                          → unread += 새 항목 중 UserSaid가 아닌 수
작업 줄·대기 카드가 바뀜:
  atBottom → 맨 아래로 / 그 밖 → 그대로
목록 내용 높이 변화(통화 글 늘어남 등, ScrollMetricsNotification):
  변하기 직전 atBottom이었으면 → 맨 아래로
사용자가 맨 아래까지 스크롤     → unread = 0
맨 아래 단추: !atBottom && (끝에서 viewport/2 이상 || unread > 0) 일 때 보임
```

움직임: `AppMotion.medium`, `Curves.easeOut`, 동작 줄이기면 `jumpTo`(지금 `_toBottom`과 같음, `chat_thread.dart:83-97`). 처음 열 때는 맨 아래(지금 그대로).

## 6. 칩 `chatTokensFor`

### 6.1 규칙

| 종류 | 꼴 | 예 | 아님 |
|---|---|---|---|
| 전화번호 | 0으로 시작, 하이픈·공백·점 구분 2~3묶음, 숫자 9~11자리(02 지역번호 포함), 또는 1588·1577·1644·1600·1661·1899 + 4자리 | 010-1234-5678, 02-123-4567, 070 4413 9566, 1588-1234, 01012345678 | 13자리 이상 숫자 사슬(카드 번호 꼴), 날짜 2026-11-30, 금액 |
| 시각 | (오전·오후·저녁·아침·밤)? + 1~12시 + (N분 또는 반)? / HH:MM(00~23:00~59) | 오후 2시 30분, 7시 반, 19:30 | "3시간", "12시간째" (뒤에 "간"), 1~2자리만 있고 "시"가 없는 수 |
| 금액 | SPEC-CHAT-002의 금액 꼴(`approvalAmountFor`의 단일 금액 규칙)을 위치와 함께 모두 찾음 | 1만 원, 35,000원, 2만 5천 원 | 범위("1~2만 원"), 대략("약 1만 원"), 단위당("인당 1만 원") |

겹치면 앞에서 먼저 찾은 것, 같은 자리면 전화번호 > 금액 > 시각. 화면에 표시 가림된 카드 번호(`••••`)는 칩이 아니다.

### 6.2 예시 표(시험 고정값)

| # | 글 | 조각 |
|---|---|---|
| 1 | 070-4413-9566으로 전화할게요 | 번호 "070-4413-9566"(숫자 07044139566) |
| 2 | 02-123-4567 | 번호 |
| 3 | 연락처 뒷자리(2936)까지는 | 없음 |
| 4 | 1588-1234 고객센터 | 번호 |
| 5 | 금요일 오후 7시 반에 2명 | 시각 "오후 7시 반" |
| 6 | 19:30에 만나요 | 시각 "19:30" |
| 7 | 3시간 기다렸어요 | 없음 |
| 8 | 예약금 1만 원 결제가 필요합니다 | 금액 "1만 원" |
| 9 | 1~2만 원 정도예요 | 없음 |
| 10 | 4111 1111 1111 1111 | 없음 |
| 11 | 2026-11-30 오전 10시 | 시각 "오전 10시"(날짜는 아님) |
| 12 | 010-1234-5678, 02-987-6543 | 번호 둘 |
| 13 | 차량번호 222가7611 | 없음 |

### 6.3 모양과 누름

칩 글자: 같은 글꼴, `primary`(Periwinkle) 색, 밑줄 점선 1, 누를 곳은 글자 줄 높이에 위아래 여백을 더해 48 이상(`GestureRecognizer`가 아닌 `WidgetSpan` + `InkWell`). 화면 낭독기: "전화번호 070-4413-9566, 누르면 메뉴" / "시각 오후 7시 반, 누르면 메뉴" / "금액 1만 원, 누르면 메뉴".

시트(아래 시트, 키 `chat-token-sheet`):

| 종류 | 항목 |
|---|---|
| 전화번호 | [복사](키 `chat-token-copy`) · [콜비에게 이 번호로 전화 부탁](키 `chat-token-call`) |
| 시각·금액 | [복사] |

[콜비에게 이 번호로 전화 부탁]: `PlanDraft(goal: '', phoneNumber: <보인 번호 그대로>)`로 확인 카드를 연다. `phoneNumber`가 `+82`로 시작하지 않으면 `formatPhone`은 그대로 보이고(`formatters.dart:13`), 서버가 접수할 때 정규화한다(확인 카드가 사용자가 친 번호를 다루는 방식과 같음, `confirm_card.dart:61-63`). 곳·부탁할 일은 비어 있어 카드가 편집 상태로 열리고 [이대로 시작]은 채우기 전까지 꺼져 있다(`confirm_card.dart:68-74`).

## 7. 색과 대비

| 짝 | 값 | 대비(WCAG, 계산) | 기준 |
|---|---|---|---|
| 사용자 글자 / 사용자 바탕 | `#171B2E` / `#A6ACFF` | 약 8.0:1 | 4.5 |
| 칩 글자 / 비서 바탕 | `#A6ACFF` / `surfaceContainerHigh`(어두운 테마, `fromSeed` 값) | run M2에서 `contrastRatio`로 재고 4.5 미만이면 `onSurface` + 밑줄로 바꿈 | 4.5 |
| 전화 단추 아이콘 / 흰 원 | `#171B2E` / `#FFFFFF` | 약 17:1 | 3 |
| 시각 글자 / 배경 | `#A3A8C3` / `#11131F` | 약 8:1(DESIGN-001 `darkMutedText`) | 4.5 |
| 위 막대 알약 글자 / 막대 | `onSurface` / `surface` 72% 위 기록 | 시험은 고대비 모드(불투명)와 일반 모드 둘 다 `textContrastGuideline` | 4.5 |

새 색 토큰은 없다(OD-5 (A)). OD-5 (B)를 고르면 `AppColors.mint`·`AppColors.onMint`를 더하고 `tokens_contrast_test.dart`에 짝 하나를 더한다.

## 8. 움직임

| 무엇 | 길이 | 동작 줄이기 |
|---|---|---|
| 점 세 개 | 450ms 반복 | 멈춘 점 |
| 파형 | `AppMotion.pulse` 반복 | 고정 |
| 새 말풍선 나타남 | `AppMotion.fast` 투명도 + 위로 4 | 없음 |
| 맨 아래로 | `AppMotion.medium` | 바로 |
| 맨 아래 단추 나타남 | `AppMotion.fast` 크기 0.8→1 | 바로 |
| 승인 카드 강조 | `AppMotion.slow` 한 번 | 없음 |
| 끝 단추 바뀜(전화↔보내기) | `AppMotion.fast` `AnimatedSwitcher` | 바로 |

모두 `motionDuration(context, token)`(`tokens.dart:63-64`)을 지난다.

## 9. 접근성

- 읽는 순서: 위 막대(닫기 → 이름 알약 → 메뉴) → 기록 → 맨 아래 단추 → 자리 → 입력 막대([+] → 입력칸 → 마이크 → 끝 단추). `Semantics(sortKey: OrdinalSortKey)`로 고정한다(위 막대가 `Stack`에서 목록 뒤에 그려져도).
- 기록 항목: 사용자 동작 "복사"(말풍선·요약), "이 메시지 지우기"(그대로). 하루 머리줄: "이 날짜 지우기"(그대로), `header: true` 그대로.
- 알림: 통화 끝 공손 알림(REQ-017) 하나를 더한다. 새 비서 말·요약·대기 카드 머리말 알림(`assistant_screen.dart:320-344`)과 승인 단호 알림은 그대로. 통화 글 새 줄, 지난 시간, 안 읽은 수는 알리지 않는다.
- 글자 2배(360×640): 위 막대 알약 한 줄 말줄임, 입력 막대 아이콘 그대로, 업무 카드 머리줄은 상태 칩이 다음 줄로 내려감(`Wrap`), 넘침 없음.
- 고대비: 위 막대 불투명, 흐림 띠 없음.

## 10. 문구

| 자리 | 문구 |
|---|---|
| 이름 알약 | 콜비 |
| 입력 안내 | 콜비에게 부탁하기 |
| 전화 단추 툴팁 | 전화 부탁하기 |
| [+] 툴팁 / 시트 | 더 보기 / 사진·동영상, 카메라, 파일, 앱·서비스 연결, 부탁 예시, 반복 알림 만들기 |
| 첨부 안내 | AI는 아직 첨부를 읽지 못해요 |
| 첨부 [빼기] 이름 | {이름} 빼기 |
| 첨부 너무 큼 / 개수 | {이름}은 너무 커서 붙이지 못했어요 (최대 N MB) / 한 번에 10개까지 붙일 수 있어요 |
| 첨부 접근 거절 | 설정 앱에서 콜비의 사진 접근을 켜 주세요 / 설정 앱에서 콜비의 카메라 접근을 켜 주세요 |
| 파일 없음 / 웹 | 파일이 이 기기에 없어요 |
| 연결 시트 제목 / 묶음 | 앱·서비스 연결 / 기기, Google |
| 연결 상태 | 준비 중 / 켜짐 · 근처 가게 찾기에 써요 / 근처 가게를 찾을 때 물어봐요 / 꺼짐 [설정 열기] / 이 기기에서 쓸 수 없어요 |
| 연결 시트 아래 | 연결하지 않은 앱의 정보는 읽지 않아요 |
| 메뉴 알약 툴팁 / 시트 | 대화 메뉴 / 비서 설정, 대화 모두 지우기 |
| 보내는 중에 전화 단추·다시 걸기 | 지금은 다른 전화를 거는 중이에요 |
| 맨 아래 단추 | 맨 아래로 / 새 메시지 N개 보기(보이는 글: 새 메시지 N) |
| 메뉴 | 복사, 이 메시지 지우기 / 이 날짜 지우기 |
| 복사 알림 | 복사했어요 |
| 승인으로 가기 | 승인하러 가기 |
| 결과 없는 실패 | {곳} 통화를 마치지 못했어요. [다시 걸기]로 다시 해 볼 수 있어요 |
| 통화 끝 알림 | {곳} 통화가 끝났어요. {결과 표지} |
| 칩 시트 | 복사, 콜비에게 이 번호로 전화 부탁 |

## 11. 첨부 (OD-3, OD-11)

### 11.1 흐름

```
[+] ─► [사진·동영상] ─┐
       [카메라](웹 없음)├─► AttachmentPicker ─► 고른 첨부(화면 상태, 최대 10)
       [파일] ─────────┘          │ 거절 → 안내 문구, 취소 → 그대로, 너무 큼 → 그 항목만 빼고 안내
                                   ▼
                     입력 막대 위 미리보기 줄 + "AI는 아직 첨부를 읽지 못해요"
                                   │ [빼기]로 하나씩 뺌
                                   ▼ [보내기]
  addAttachments: 항목 ID → AttachmentFileStore.save(복사) → store.add(UserAttachment) → sweep
                                   │ 글이 있으면 그 뒤 지금의 _submit(사용자 말 + 접수, 첨부는 넣지 않음)
                                   ▼
                     오른쪽 첨부 말풍선 + 아래 안내 한 줄
```

### 11.2 모양

```
입력 막대 위 미리보기 줄(가로 스크롤 없음, 넘치면 줄바꿈 Wrap)
┌──────┐ ┌──────┐ ┌─────────────────────┐
│ 그림 ⓧ│ │ ▶  ⓧ │ │ 📄 견적서.pdf 3.4MB ⓧ│     ⓧ = [빼기] 48×48 누를 곳, 이름 "{이름} 빼기"
└──────┘ └──────┘ └─────────────────────┘
AI는 아직 첨부를 읽지 못해요                       ← labelSmall, onSurfaceVariant

기록의 첨부 말풍선(오른쪽, 사용자 쪽)
                  ┌──────┐ ┌──────┐
                  │ 그림 │ │ 그림 │                ← 그림: 64×64, 모서리 AppRadius.md, cacheWidth 240
                  └──────┘ └──────┘
                  ┌─────────────────────┐
                  │ 📄 견적서.pdf · 3.4MB │         ← 파일: Periwinkle 채움 + Midnight 글자(사용자 말풍선과 같은 짝)
                  └─────────────────────┘
                     AI는 아직 첨부를 읽지 못해요   ← 오른쪽 정렬, labelSmall
                                     오후 2:23
```

- 동영상은 첫 장면 그림 없이 `surfaceContainerHigh` 타일에 재생 표시와 크기(R13).
- 파일이 없으면(캐시가 비워짐, 웹을 다시 엶, 받아들인 기록) 그림 자리에 아이콘과 이름·크기, 아래에 "파일이 이 기기에 없어요".
- 화면 낭독기: 말풍선 이름 "첨부 N개: 사진 2개, 견적서.pdf 3.4MB. AI는 아직 첨부를 읽지 못해요". 사용자 동작은 "이 메시지 지우기"만(복사할 글이 없음).
- 누르기: 이 SPEC에서는 열지 않는다(열기·공유는 후속). 길게 누르면 메뉴([이 메시지 지우기]).

### 11.3 저장 항목 `UserAttachment`

```json
{
  "schemaVersion": 1,
  "id": "e-…",
  "createdAt": "2026-11-30T05:23:00Z",
  "kind": "userAttachment",
  "payload": {
    "items": [
      {"kind": "image", "name": "IMG_0412.jpg", "size": 1250000, "mime": "image/jpeg", "file": "e-…-0.jpg"},
      {"kind": "file", "name": "견적서.pdf", "size": 3400000, "mime": "application/pdf", "file": "e-…-1.pdf"}
    ]
  }
}
```

- `file`은 웹이면 `null`. 파일 내용·작은 그림·경로 전체는 넣지 않는다(폴더는 어댑터가 앎).
- `sanitizeForStorage`가 `name`에 기존 13자리 숫자 가리기와 2,000자 자르기를 건다. 레코드 256KB·1,000개 한도와 보존 기간은 다른 항목과 같다.
- 지금 버전의 읽기는 모르는 종류를 건너뛰므로, 이 종류를 모르는 빌드는 첨부 항목만 안 보이고 나머지는 그대로 읽는다(그 빌드가 다시 쓰면 첨부 항목이 빠지고, 다음 정리에서 파일도 지워짐).

### 11.4 규칙 `chat_attachments.dart`(예시 표, 시험 고정값)

| # | 입력 | 기대 |
|---|---|---|
| 1 | `image/jpeg`, "a.jpg" | 그림 |
| 2 | `video/mp4`, "b.mp4" | 동영상 |
| 3 | `application/pdf`, "견적서.pdf" | 파일 |
| 4 | MIME 없음, "c.HEIC" | 그림(확장자로) |
| 5 | 크기 3,400,000 | "3.4MB" |
| 6 | 크기 980 | "980B" |
| 7 | 크기 15,300 | "15KB" |
| 8 | 동영상 104,857,601바이트 | 너무 큼(최대 100MB) |
| 9 | 파일 20,971,520바이트 | 붙임(한도와 같음) |
| 10 | 기록이 가리키는 파일 {a, b}, 폴더 {a, b, c} | 지울 것 {c} |
| 11 | 가리키는 파일 {a(1월 1일, 300MB), b(1월 2일, 300MB)}, 한도 500MB | 지울 것 {a}(오래된 것부터, 남은 합계가 한도 이하가 될 때까지) |
| 12 | 숨겨진 새 버전 레코드 | 정리하지 않음(모두 지우기 밖) |

한도: 한 번 10개, 동영상 100MB, 파일 20MB, 그림은 줄여 받은 뒤 20MB, 폴더 합계 500MB. MB는 1,048,576바이트.

### 11.5 지우기 길과 파일

| 길 | 기록 | 파일 |
|---|---|---|
| 메시지 하나 지우기 | 그 항목 | 가리키는 항목이 없어진 파일 |
| 날짜 지우기 | 그 날 항목 | 같음 |
| 대화 모두 지우기(비서 메뉴·설정) | 모든 `chatHistory.*` | `chat_attachments/` 전체 |
| 보존 기간 지남(앱 시작·설정 바꿈) | 기간 밖 항목 | 가리키는 항목이 없어진 파일 |
| 1,000개·256KB 한도로 밀려남 | 가장 오래된 항목 | 첨부 `add` 뒤 정리에서 |
| 다른 프로필 정리(앱 시작) | 다른 프로필 레코드 | 지금 프로필이 가리키지 않는 파일 |
| 합계 500MB 넘음 | 그대로(말풍선은 "파일이 이 기기에 없어요") | 오래된 파일부터 |
| 운영체제의 캐시 비우기 | 그대로 | 운영체제가 지움 |

## 12. 연결 시트 (OD-3)

```
┌──────────────────────────────────────┐
│ 앱·서비스 연결                         │
│ 기기                                  │
│  👤 연락처                     준비 중 │
│  📅 캘린더                     준비 중 │
│  ✉ 메일                       준비 중 │
│  📍 위치        켜짐 · 근처 가게 찾기에 써요 │ ← 실제 상태(access())
│  🗺 지도                       준비 중 │
│ Google                                │
│  📅 구글 캘린더                 준비 중 │
│  ✉ Gmail                      준비 중 │
│  🗺 구글 지도                   준비 중 │
│ 연결하지 않은 앱의 정보는 읽지 않아요     │
└──────────────────────────────────────┘
```

| 줄 키 | 이름 | 이 SPEC의 상태 | 여는 SPEC |
|---|---|---|---|
| `chat-connection-contacts` | 연락처 | 준비 중 | SPEC-SCHED-001(먼저), SPEC-INTG-001 |
| `chat-connection-calendar` | 캘린더 | 준비 중 | SPEC-INTG-001 |
| `chat-connection-mail` | 메일 | 준비 중 | SPEC-INTG-001 |
| `chat-connection-location` | 위치 | `LocationAccess`에 따라(아래) | 이미 있음(SPEC-PLACE-001) |
| `chat-connection-maps` | 지도 | 준비 중 | SPEC-INTG-001 |
| `chat-connection-google-calendar` | 구글 캘린더 | 준비 중 | SPEC-INTG-001(Google OAuth) |
| `chat-connection-gmail` | Gmail | 준비 중 | SPEC-INTG-001(Google OAuth) |
| `chat-connection-google-maps` | 구글 지도 | 준비 중 | SPEC-INTG-001 |

위치 상태(`app/lib/features/places/location/location_reader.dart:2-8`의 다섯 값):

| `LocationAccess` | 보이는 글 | 단추 |
|---|---|---|
| `granted` | 켜짐 · 근처 가게 찾기에 써요 | 없음 |
| `notDetermined`, `denied` | 근처 가게를 찾을 때 물어봐요 | 없음(묻기는 장소 찾기의 목적 안내 뒤에만) |
| `deniedForever` | 꺼짐 | [설정 열기](`openSettings`) |
| `unavailable`(웹·데스크톱·위치 서비스 꺼짐) | 이 기기에서 쓸 수 없어요 | 없음 |
| 읽는 중 | (글 없음, 작은 회전 표시) | 없음 |

- "준비 중" 줄은 꺼진 `ListTile`(`enabled: false`)이고 이름은 "{이름}, 준비 중"이다. 누를 곳이 아니므로 48 지침은 켜진 줄과 [설정 열기]에만 걸린다.
- 이 시트는 저장하지 않으며 네트워크·권한 요청을 하지 않는다.
