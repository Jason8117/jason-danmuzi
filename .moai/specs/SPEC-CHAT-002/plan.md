# SPEC-CHAT-002 구현 계획 (0.1.1)

0.1.1: 2026-11-30 소유자 결정을 반영했다. OD-1 (C) 말 승인, OD-8 (B) 금액 칩(대화 카드만), OD-9 (A) 화면만 가림, 나머지 OD는 권장 기본값. 서버로 가는 값을 가리는 파일 셋(`approval_comment.dart`, `chat_call_start.dart`, `chat_storage_test.dart`)이 빠지고, 금액 읽기와 말 승인 규칙이 `chat_approval.dart`에 더해졌다.

검토 순서 안내: 바뀔 가능성이 큰 결정(승인 대기열이 사는 곳과 어떤 승인이 대화에 오는지, 대기 자리의 우선순위, 승인 카드가 있을 때의 문장 처리, 알림 띠와 업무 탭의 이동)을 앞에 두고, 통화 글 묶음·가리기 같은 비교적 기계적인 작업을 뒤에 둔다. 줄 번호는 모두 `ef52458` 기준이며 읽어서 확인했다(`research.md`).

## A. 접근 방식

### A.0 순서를 이렇게 정한 이유

이 SPEC의 위험은 셋이다. (1) 대화에 승인 카드가 끼어들면서 SPEC-CHAT-001의 "사용자가 보지 못한 채 전화가 걸리는 일"을 막던 규칙(카운트다운은 자리를 떠나면 멈춤, 한 번만 보냄)이 깨지는 것. (2) 말로 하는 승인·거절이 잘못 해석되어 돈이 드는 승인이 확정되는 것(소유자가 말 승인을 골랐으므로(OD-1 (C)) 없앨 수는 없고 줄여야 함). (3) 알림 띠·업무 탭의 이동이 바뀌며 기존 셸·통화 중 화면 시험의 회귀를 놓치는 것. 그래서 순서는 다음과 같다.

1. `kolbi_core`에 승인 대기열 순서, 승인 카드용 명령 규칙(고정된 승인 말 표 여덟과 조건 판정 `spokenApproveGate`), 질문 문장의 금액 읽기를 순수 함수로 두고 예시 표로 먼저 고정한다(RED). 이 층에서 "승인 말 표 밖의 문장(동의 말, 조건·부정·물음표 문장)은 승인 동작을 돌려주지 않음"을 값으로 고정한다.
2. 셸의 대기열 provider와 대화 승인 카드를 붙이고, "승인 카드가 오면 카운트다운이 멈추고 요청 0개", "승인 카드가 사라진 뒤 카운트다운은 멈춘 채로 돌아옴"을 위젯 시험으로 먼저 고정한다.
3. 통화 글 묶음과 [통화 끊기]를 붙인다.
4. 알림 띠와 업무 탭의 이동을 바꾸고, 바뀌는 기존 시험(`acceptance.md` AC-018 표)을 고친다.
5. 금액 칩, 카드 번호 표시 가림(OD-9 (A))·밑줄(OD-10 (B)), 접근성, 전체 회귀.

서버는 바꾸지 않는다. 대화는 기존 `/v1`과 WebSocket 스냅숏만 쓴다.

### A.1 어떤 승인이 대화에 오는가와 상태가 사는 곳 (REQ-001, REQ-010~REQ-012, OD-4·OD-5)

- 승인은 대화 기록에 저장하지 않으므로 대화 제어기의 상태가 아니라 작업 스냅숏에서 매번 계산한다. 원천은 기존 `pendingApprovalsProvider`(`app/lib/features/calls/application/calls_controller.dart:126-132`)다. 이 provider는 작업 지도(`Map`)의 순서를 따르므로 "먼저 온 것부터"를 보장하지 않는다. 순서는 `kolbi_core`의 순수 함수가 정한다.
- `kolbi_core` `lib/src/chat/chat_approval.dart`(새 파일): `chatApprovalQueue(tasks, {chatTaskIds, focusTaskId})` — 끝나지 않은 작업의 `pendingApproval` 가운데 `chatTaskIds`에 들었거나 `focusTaskId`인 것만 골라 초점 먼저, 그다음 `requestedAt`·`expiresAt`·작업 ID 순으로 늘어놓는다. 결과 항목은 `(taskId, targetName, approval)`.
- 셸 `app/lib/shell/chat_approvals.dart`(새 파일):
  - `chatApprovalFocusProvider`(`Notifier<String?>`, 작업 ID). 알림 띠·업무 탭이 정하고, 그 승인이 대기열에서 사라지면 셸이 비운다.
  - `chatApprovalQueueProvider` — `conversationProvider`의 저장 항목에서 `ChatTaskStatus.taskId`를 모으고(`select`로 ID 집합만 지켜봄), `pendingApprovalsProvider`와 초점을 지켜봐 `chatApprovalQueue`를 부른다. 대화 제어기는 이 provider를 지켜보지 않으므로 순환 의존이 없다.
  - `openApprovalInChat(WidgetRef ref, GoRouter router, String taskId)` — 초점을 정하고 `openAssistantForApproval(router)`(navigation.dart)를 부른다. 업무 탭(`inbox` 기능)과 알림 띠(`calls` 기능)가 이 함수만 부른다. 기능끼리 서로 가져오지 않는다(`architecture_test.dart:75`). 셸이 기능을 가져오는 것은 이미 있는 구조다(`app/lib/shell/chat_cards.dart:5-8`, `app/lib/shell/app_router.dart:5`).
- `isChatApproval(ref, taskId)` — 알림 띠가 "대화 승인인지"를 묻는 셸 함수(대화 작업이거나 초점 작업).

### A.2 대기 자리의 우선순위 (REQ-002)

- 비서 화면 `_chatMode`(`app/lib/features/assistant/assistant_screen.dart:468-536`)에서 `chatApprovalQueueProvider`의 머리가 있으면 그 승인 카드를, 없으면 지금처럼 대기 카드를 `ChatThread.pendingCard`로 넘긴다. `ChatThread`(`chat_thread.dart:143-167`)는 바꾸지 않는다(자리는 하나, 무엇을 그릴지는 화면이 정함).
- 대기 카드는 제어기에 그대로 있고 위젯만 그리지 않으므로 카운트다운 위젯은 `dispose`되어 타이머가 멈추고(`countdown_card.dart:84-90`), 승인 카드가 사라져 다시 그려지면 `claimFirstPresentation()`이 거짓이라 멈춘 상태로 시작한다(`countdown_card.dart:64-66`). 이 SPEC은 카운트다운 코드를 바꾸지 않고 이 기존 규칙에 기댄다. 대기 카드의 보내는 중 표시(`conversation.dart:170-174`)와 늦은 결과 반영(`:178-234`)도 그대로다.
- 대화가 비어 있을 때의 판정: `build`(`assistant_screen.dart:445`)의 `!chat.isEmpty`를 `!chat.isEmpty || approvalHead != null`로 넓힌다. 대화 메뉴(`:435`)도 같은 조건. `ConversationState.isEmpty`(`conversation.dart:29`)는 바꾸지 않는다.
- 대기 카드 손잡이(`_handle`)는 승인 카드가 자리에 있을 때 대기 카드가 그려지지 않으므로 비어 있다. 승인 카드는 별도 손잡이(`ChatApprovalHandle`: `reject()`, `appendCondition(String)`, `busy`)를 `attach`/`detach`한다.

### A.3 승인 카드가 있을 때의 문장 처리 (REQ-005~REQ-007, OD-1·OD-7)

`_submit`(`assistant_screen.dart:210-273`)의 맨 앞, `chat.said`(`:215`)보다 먼저 승인 갈래를 둔다.

```
approvalHead != null 이면:
  c = chatApprovalCommandFor(text)          // kolbi_core, 순수 함수
  ApprovalApprove     → said(text)
                         g = spokenApproveGate(queueLength, now - headShownAt, handle.busy)   // kolbi_core, OD-1 (C)
                         allowed → handle.approve()   // [승인]과 같은 길, 성공 시 요약 + 되읽기 줄(메모리)
                         tooMany → say("승인 요청이 여러 개예요. 카드의 [승인]을 눌러 주세요")
                         tooSoon → say("방금 온 승인 요청이에요. 카드를 확인하고 다시 말해 주세요")
                         busy    → say("이미 답을 보내고 있어요")
  ApprovalReject      → said(text); handle.reject() 또는 "이미 답을 보내고 있어요"
  ApprovalNeedsButton → said(text); say("승인하려면 '승인'이라고 말하거나 카드의 [승인]을 눌러 주세요")
  ApprovalAskBack     → said(text); say("승인 요청에는 [거절]이나 [승인]으로 답해 주세요")
  ApprovalHangUpAsk   → said(text); say("통화를 끊으려면 [통화 끊기]를 눌러 주세요") // OD-11
  NotApprovalCommand  → said 하지 않음; handle.appendCondition(text)
                         성공: say("조건 칸에 옮겼어요. [승인]이나 [거절]을 눌러 주세요"), 입력칸 비움
                         실패(가득 참): say("조건 칸이 가득 찼어요"), 입력칸에 되돌림   // OD-7
  return
```

- `headShownAt`은 비서 화면이 자리의 머리 승인 ID가 바뀔 때마다 적는 메모리 시각이다(2초 조건). 판정은 순수 함수라 예시 표로 시험한다.
- 말 승인이 성공하면 `onDecided(true)`로 요약을 남기고, 대화 제어기의 메모리 되읽기(`spokenApprovalEcho(summaryId, text)`)에 "말로 승인했어요: {곳} — {질문}( · 조건: …)"을 붙인다. 저장소에 쓰지 않으며, 대화 목록은 그 요약 항목 아래에 이 줄을 그린다. 알림은 `Assertiveness.assertive`로 한 번.
- 승인 카드가 없을 때는 SPEC-CHAT-001 그대로 `chatCommandFor`로 간다. 그 안의 승인 답 문장만 "지금 기다리는 승인 요청이 없어요"로 바꾼다(`chat_commands.dart:153-155`). "끊어"류는 `chatCommandFor`에도 짧은 문장일 때 되묻기 한 줄을 더한다(진행 중 통화가 없으면 "지금 진행 중인 통화가 없어요").
- 듣기 중 받아쓰기 마지막 문장(`onFinal: _submit`, `:78`)도 같은 길을 지난다.
- 접수 중(`_sending`, `:219-223`)에 승인 카드가 오면 승인 갈래가 먼저다(승인 카드가 있으면 접수 중 문장 규칙보다 앞섬).

### A.4 대화 승인 카드 (REQ-001, REQ-003, REQ-004, REQ-017)

- 통화 기능 `app/lib/features/calls/presentation/chat/chat_approval_card.dart`(새 파일) `ChatApprovalCard`: 머리줄("{곳} 통화", [자세히 보기] → `openTask`), 대기열 줄("다른 승인 요청 N개가 기다려요"), 그 아래 기존 `ApprovalCard`를 통화 중 화면처럼 밝은 테마로 감싸 넣는다(`live_call_screen.dart:265-303`의 `_PinnedApproval`과 같은 이유: 승인 카드는 밝은 테마에서 설계·시험됨). 카드 몸통은 자리 안에서 스크롤된다.
- 기존 `ApprovalCard`(`widgets/approval_card.dart`)에는 **선택 인자만** 더한다. 기본값이면 지금과 같다.
  - `liveRegion`(기본 `true`) — 대화에서는 `false`로 주어 살아 있는 영역 알림을 끄고 대화 카드가 단호한 알림을 한 번 낸다(`:115-118`).
  - `handle`(기본 `null`) — 상태 객체가 붙이는 `approve()`·`reject()`(지금 `_decide(true/false)`와 같은 길, `:78-91`)와 `appendCondition()`(지금 `_addQuickReply`와 같은 규칙, `:94-101`), `busy`.
  - `leadingQuickReply`(기본 `null`) — `(label, text)` 한 쌍. 있으면 칩 줄 맨 앞에 칩 하나를 더 그리고, 누르면 `text`를 `withQuickReply`로 덧붙인다(OD-8 (B)). 대화 승인 카드만 `approvalAmountFor(question)`이 값을 줄 때 넘긴다. 업무 상세·통화 중 화면은 넘기지 않으므로 지금과 같다.
  - 성공 콜백 `onDecided(bool approve)`(기본 `null`) — 대화가 요약을 남기는 데 쓴다. `_decide`의 `ok`(`:82-88`) 뒤에 부른다.
- 단호한 알림: 승인 카드 자리가 새 승인 ID로 바뀔 때 비서 화면의 `_announceChat`(`assistant_screen.dart:99-123`)과 같은 곳에서 `Assertiveness.assertive`로 한 번. 이미 알린 승인 ID는 기억한다(비서를 다시 열면 지금 자리의 승인은 알린 것으로 시작, `:84-85`와 같은 방식).
- 요약: 성공한 결정은 `onDecided`로 `ConversationController.approvalAnswered(approve)`. 만료: 비서 화면이 `chatApprovalQueueProvider`를 `ref.listen`하여 앞 회차에 자리에 있던 승인 ID가 사라졌고 그 승인의 최종 상태가 `expired`이면(`taskProvider`로 확인하는 셸 함수 `approvalStatusOf`) `approvalExpired()`를 한 번. 같은 승인 ID에 요약은 한 번만(제어기가 ID 집합을 기억, 메모리만).

### A.5 요약 틀 (REQ-003, REQ-004, REQ-009, REQ-014)

- `chat_entries.dart` `SummaryKind`(`:143-153`)에 `approvalApproved`·`approvalRejected`·`approvalExpired`·`hungUp` 넷을 더하고 `text`(`:178-186`)에 문장을 더한다. 곳 이름이 없으므로 `Summary(kind:)` 생성자를 그대로 쓰고 `sanitizeForStorage`의 `Summary() => entry`(`chat_retention.dart:69`) 갈래를 지난다(가릴 문자열이 없음).
- 스키마 버전은 1 그대로다. 옛 앱이 새 틀 이름을 읽으면 `fromJson`이 `null`을 돌려(`chat_entries.dart:65-68`) 그 항목만 버린다(SPEC-CHAT-004 REQ-005). 잔여 위험으로 적는다.
- `ConversationController`에 `approvalAnswered(bool)`, `approvalExpired(String approvalId)`, `hungUp()`을 더한다. 모두 `_add` + `_emit()`(`conversation.dart:104-121`).

### A.6 통화 글 묶음과 [통화 끊기] (REQ-008, REQ-009, OD-2·OD-11)

- 통화 기능 `chat/chat_call_transcript.dart`(새 파일) `ChatCallTranscript(task)`: 통화 중이면 기존 `TranscriptView`(`kolbi_ui`)로 마지막 3줄 또는 전체, [전체 보기]/[접기]. 통화가 끝났으면 "통화 글 보기 (N줄)" 접힘 단추. 계획 중이면 그리지 않음. 새 줄이 와도 알리지 않는다. 키: `chat-live-<taskId>`, `chat-live-toggle-<taskId>`.
- `task_status_card.dart`(`:58-83`)는 카드 아래에 `ChatCallTranscript`를 붙이고, 통화 중이면 [통화 끊기](`chat-hangup-<taskId>`, `CallsController.cancel`, 보내는 중 비활성, `runWithFeedback`)를 둔다. 카드 안의 기존 문구(곳·상태 칩·지금 단계)는 그대로이고 새 묶음에 상태 칩 문구를 다시 쓰지 않는다(`chat_test.dart:698-704`가 카드 안에서 상태 문구를 하나만 찾음).
- 끊기 성공 요약: 등록부의 `taskStatus` 빌더(`chat_cards.dart:133`, `:171-172`)에 콜백 하나(`onHungUp`)를 더해 대화 제어기의 `hungUp()`으로 잇는다. 시험은 이 빌더를 직접 부르지 않는다(확인함).

### A.7 알림 띠와 업무 탭 (REQ-010~REQ-012)

- `navigation.dart`: `assistantLocation(router)`(비교용, `:108-114`와 같은 꼴)와 `openAssistantForApproval(router)` — 지금 위치가 비서의 자식 경로면 비서까지 `pop`, 비서 자체면 아무것도 안 함, 그 밖이면 `openTask`(`:20-27`)처럼 열린 화면을 모두 닫은 뒤 글 방식으로 비서를 `pushNamed`(`:50-55`).
- `approval_listener.dart`(`:25-44`): 건너뛰기 조건에 "지금 위치가 비서(`assistantLocation`)이고 `isChatApproval(ref, task.id)`"를 더한다. [답하기]는 `openTask` 대신 `openApprovalInChat(ref, router, task.id)`.
- `inbox_screen.dart`(`:71-75`, `:115-118`): "승인 요청" 묶음의 행만 `task.pendingApproval != null && !task.status.isTerminal`이면 `openApprovalInChat`, 아니면 지금처럼 `openTask`. 다른 묶음은 그대로. 오늘 화면(`home_screen.dart:325-326`)은 바꾸지 않는다(OD-6).
- 초점 승인이 그사이 끝났으면 셸이 초점을 비우고 비서 화면이 "그 승인 요청은 이미 끝났어요"를 한 번 말한다(초점 정할 때 대기열에 없음을 셸이 기록).

### A.8 카드 번호와 밑줄 (REQ-015, REQ-016, OD-9 (A)·OD-10 (B))

- 표시 가림만: `countdown_card.dart`(`:304`, `:306`)와 `confirm_card.dart`(`:297`의 읽기 표시, 조건 표시)에서 `maskForStorage`로 가려 보이고, 가린 부분이 있으면(가린 글이 원문과 다르면) "카드 번호처럼 보이는 숫자는 화면에서만 가렸어요. 전화로는 그대로 전해질 수 있어요" 한 줄. 확인 카드의 고치기 칸(`TextField`)은 원문.
- 서버로 가는 값은 바꾸지 않는다: 비서 화면 `_intake`(`:276-280`)와 `chat_call_start.dart`(`:24`, `:38`)는 그대로다(SPEC-CHAT-004 OD-4 그대로, `chat_storage_test.dart:631` 그대로). 승인 코멘트 규칙의 앱 쪽 가리기 함수는 만들지 않는다.
- 밑줄: `chat_retention.dart:40-42`의 구분 기호 묶음에 `_`를 더하고 주석(`:36-38`)을 고친다. 이미 저장된 기록은 다시 가리지 않는다(저장소를 읽을 때 가리기를 다시 돌리지 않음).

### A.9 금액 칩 (REQ-019, OD-8 (B))

- `kolbi_core` `chat_approval.dart`에 `approvalAmountFor(String question) → int?`와 `approvalAmountLabel(int won) → String`을 둔다. 규칙과 예시 표 26줄은 `design.md` §3.3이 원본이다. 정규식과 표지 목록은 상수로 두고, 확신이 없으면 `null`.
- `ChatApprovalCard`는 `approvalAmountFor(approval.question)`이 값을 주면 `ApprovalCard(leadingQuickReply: ('{문구}까지만', '{문구}까지만 진행해 주세요'))`로 넘긴다. 키 `chat-approval-amount`.
- 업무 상세·통화 중 화면은 바꾸지 않는다. 바꾸면 시험 작업의 질문(`app/test/support/fakes.dart:50`, "예약금 1만 원")에 칩이 생겨 `approval_card_test.dart`·`accessibility_test.dart`·`font_overflow_test.dart` 결과를 다시 확인해야 한다.

## B. 변경 파일 (`ef52458` 기준으로 확인)

### B.1 `kolbi_core` (8)

| 파일 | 변경 |
|---|---|
| `packages/kolbi_core/lib/src/chat/chat_approval.dart` | 새 파일. `ChatApprovalItem`, `chatApprovalQueue`, `ChatApprovalCommand`(승인·거절·버튼 필요·되묻기·끊기 되묻기·아님), `chatApprovalCommandFor`, 승인 말 표 상수, `spokenApproveGate`, `approvalAmountFor`, `approvalAmountLabel` |
| `packages/kolbi_core/lib/src/chat/chat_entries.dart` | `SummaryKind` 넷과 문장 |
| `packages/kolbi_core/lib/src/chat/chat_commands.dart` | 승인 답 문장(`:154`) 고침, "끊어"류 되묻기 |
| `packages/kolbi_core/lib/src/chat/chat_retention.dart` | (OD-10 (B)) 구분 기호에 `_` |
| `packages/kolbi_core/lib/kolbi_core.dart` | 내보내기 한 줄 |
| `packages/kolbi_core/test/chat_approval_rules_test.dart` | 새 파일. 대기열 순서 표, 승인 명령 예시 표(`design.md` §5.3), 승인 말 표 원소 수, `spokenApproveGate` 예시, 금액 읽기 예시 표(`design.md` §3.3)와 문구 |
| `packages/kolbi_core/test/chat_commands_test.dart` | `:139-141` 문장, 새 요약 틀 문장 단언 |
| `packages/kolbi_core/test/chat_store_test.dart` | (OD-10 (B)) 예시 표(`:13-33`)에 밑줄 한 줄 |

### B.2 앱 — 셸 (3)

| 파일 | 변경 |
|---|---|
| `app/lib/shell/chat_approvals.dart` | 새 파일. 초점·대기열 provider, `openApprovalInChat`, `isChatApproval`, `approvalStatusOf` |
| `app/lib/shell/chat_cards.dart` | 승인 카드 빌더 자리(`approval`), `taskStatus` 빌더에 `onHungUp` |
| `app/lib/shell/navigation.dart` | `assistantLocation`, `openAssistantForApproval` |

### B.3 앱 — 통화 기능 (7)

| 파일 | 변경 |
|---|---|
| `app/lib/features/calls/presentation/chat/chat_approval_card.dart` | 새 파일. 대화 승인 카드, 금액 칩 넘김 |
| `app/lib/features/calls/presentation/chat/chat_call_transcript.dart` | 새 파일. 통화 글 묶음 |
| `app/lib/features/calls/presentation/chat/task_status_card.dart` | 통화 글 묶음, [통화 끊기] |
| `app/lib/features/calls/presentation/widgets/approval_card.dart` | 선택 인자 `liveRegion`·`handle`·`onDecided`·`leadingQuickReply`(기본값이면 지금과 같음) |
| `app/lib/features/calls/presentation/approval_listener.dart` | 대화에서 띠 끄기, [답하기] → 대화 |
| `app/lib/features/calls/presentation/chat/countdown_card.dart` | (OD-9 (A)) "부탁할 일" 표시 가림과 안내 줄 |
| `app/lib/features/calls/presentation/chat/confirm_card.dart` | (OD-9 (A)) 읽기 표시 가림과 안내 줄 |

### B.4 앱 — 업무 탭·비서 기능 (3)

| 파일 | 변경 |
|---|---|
| `app/lib/features/inbox/inbox_screen.dart` | 승인 요청 행 → 대화 |
| `app/lib/features/assistant/assistant_screen.dart` | 자리 우선, 승인 갈래(말 승인 포함), 머리 승인이 보인 시각, 단호한 알림, 만료 요약, 되읽기 줄 그리기 |
| `app/lib/features/assistant/conversation.dart` | `approvalAnswered`·`approvalExpired`·`hungUp`, 메모리 되읽기 `spokenApprovalEcho` |

### B.5 앱 시험 (5)

| 파일 | 변경 |
|---|---|
| `app/test/chat_approval_test.dart` | 새 파일. 승인 카드 자리·우선·명령(말 승인 포함)·금액 칩·이동·띠·저장·카드 번호 표시·접근성 |
| `app/test/chat_call_test.dart` | 새 파일. 통화 글 묶음·끊기·접근성 |
| `app/test/live_call_test.dart` | `:166-209`의 (4)·(5) (AC-018 표) |
| `app/test/shell_test.dart` | `:279-283` (5) (AC-018 표) |
| `app/test/chat_test.dart` | `:603` 문장 (AC-018 표) |

합계 26개(새 파일 7, 고침 19). OD-9 (A)로 서버 목표 가림 파일 셋(`packages/kolbi_core/lib/src/approval_comment.dart`, `app/lib/features/calls/presentation/chat/chat_call_start.dart`, `app/test/chat_storage_test.dart`)과 비서 화면의 접수 전 가림이 빠졌다. OD-8 (B)·OD-1 (C)는 새 파일 없이 `chat_approval.dart`·`approval_card.dart`·`chat_approval_card.dart`·`assistant_screen.dart`·`conversation.dart`의 변경으로 들어간다. Tier L(도메인 셋, 파일 15개 초과).

### B.6 손대지 않는 것 (PRESERVE)

`server/` 전체, `pubspec.yaml` 전부, `packages/kolbi_ui/**`(기존 `TranscriptView`·`KolbiChatCard` 재사용), `app/lib/features/calls/application/calls_controller.dart`(`decide`·`cancel`·`pendingApprovalsProvider` 그대로), `app/lib/features/calls/presentation/live_call_screen.dart`, `call_detail_screen.dart`, `home_screen.dart`(OD-6 (A)), `plan_card_screen.dart`, `new_call_screen.dart`, `app/lib/features/assistant/chat_thread.dart`, `profile_card.dart`, `assistant_controller.dart`, `speech/`, `app/lib/core/chat/**`(CHAT-004 저장소·바뀜 신호), `app/lib/core/widgets/trust_notice.dart`, `app/lib/shell/request_intake.dart`, `app/lib/features/calls/presentation/chat/chat_call_start.dart`(OD-9 (A)), `packages/kolbi_core/lib/src/approval_comment.dart`(`kApprovalQuickReplies` 셋 그대로), `app/test/chat_storage_test.dart`, `app/test/unit_test.dart`, `app/test/font_overflow_test.dart`, `app_router.dart`, `routes.dart`, `packages/kolbi_core/lib/src/chat/conversation_store.dart`, `packages/kolbi_core/lib/src/models/call_models.dart`, `packages/kolbi_core/lib/src/tasks/**`, `app/test/architecture_test.dart`, `approval_card_test.dart`, `approval_flow_test.dart`, `accessibility_test.dart`, `assistant_test.dart`, `today_test.dart`, `inbox_test.dart`. 다른 이가 소유한 `.moai/harness/usage-log.jsonl`, `.moai/lessons-inbox.jsonl`, `.moai/reports/session-*.md`, `.moai/state/**`.

## C. 마일스톤 (우선순위 순, 하나씩 순서대로)

### M1 — 기준선과 규칙(`kolbi_core`) (Priority High)

run 시작 전 `cd app && flutter --suppress-analytics test`, `cd packages/kolbi_core && dart test`, `cd packages/kolbi_ui && flutter --suppress-analytics test`, `cd app && flutter --suppress-analytics analyze`의 기준선을 `progress.md` §E.2에 적는다. AC-018 표의 "바뀜" 시험과 "그대로 통과 예상" 시험(`chat_storage_test.dart:599`, `chat_test.dart:657`)을 실행으로 확인한다. 그다음 `chat_approval.dart`(대기열, 명령 규칙과 승인 말 표, `spokenApproveGate`, 금액 읽기), `SummaryKind`, 승인 답 문장, 밑줄 정규식을 예시 표 시험으로 RED → GREEN.

### M2 — 대화 승인 카드와 자리 우선 (Priority High)

`chat_approval_test.dart`의 자리·우선·카운트다운 멈춤·[승인]/[거절]·요약·명령(말 승인과 조건, 되읽기)·금액 칩 시험을 먼저 쓰고(RED), `chat_approvals.dart`, `chat_cards.dart`, `chat_approval_card.dart`, `approval_card.dart` 선택 인자, `assistant_screen.dart`의 자리·승인 갈래·단호한 알림, `conversation.dart` 요약·되읽기로 통과시킨다. `chat_test.dart:603`과 `chat_commands_test.dart:139-141`을 고친다.

### M3 — 통화 글과 통화 끊기 (Priority High)

`chat_call_test.dart`(RED) → `chat_call_transcript.dart`, `task_status_card.dart`, 등록부 `onHungUp`.

### M4 — 알림 띠와 업무 탭 (Priority High)

`navigation.dart`, `approval_listener.dart`, `inbox_screen.dart`, 초점·"이미 끝났어요". `live_call_test.dart:166-209`, `shell_test.dart:279-283`을 고친다.

### M5 — 카드 번호·밑줄·접근성·회귀 (Priority Medium)

OD-9 (A) 표시 가림(카운트다운·확인 카드, 서버로 가는 값은 그대로이며 `chat_storage_test.dart:631`이 수정 없이 통과함을 확인), OD-10 (B) 정규식. 접근성 시험(대화 승인 카드·통화 글·끊기, 네 지침, 360×640·2.0, 단호한 알림 횟수). 전체 회귀와 변경 범위 확인(AC-018).

## D. 시험 계획

- 모든 위젯 시험은 `CountingCallsRepository`(`app/test/support/shell_support.dart:130`)·`FakeCallsRepository`(`fakes.dart:77`)와 가짜 실시간 채널(`app.calls.live.emit`), `tester.pump(Duration)`만 쓴다. 승인 만료 시각은 `pendingApproval(seconds:)`(`shell_support.dart:24-34`, 실제 시계 기준)로 만든다. 카운트다운이 끼는 시험은 `pumpAndSettle`을 쓰지 않는다.
- 안전 단언(빠지면 안 됨):
  1. 세는 중인 카운트다운이 있을 때 승인이 오면 4.9초·5.0초·10초 뒤에도 `createRequests`가 0개, 승인에 답한 뒤 카운트다운은 "잠시 멈췄어요"로 돌아오고 저절로 세지 않음.
  2. 승인 카드가 있을 때 동의 말("네"·"좋아"·"진행해"·"그래"·"오케이"), 물음표 문장("승인?"), 조건·부정 문장("승인 안 해"·"승인하되 1만 원까지만")은 글과 `SpeechFinal` 각각 `decisions`가 0개. 승인 말 표의 문장도 대기열 둘·카드 2초 미만·보내는 중이면 0개. 조건을 모두 만족한 "승인"은 정확히 하나.
  3. "거절"(글·음성)은 `decisions`가 정확히 하나(`approve: false`, 조건 칸 값), 두 번 보내도 하나.
  4. 승인 카드가 있을 때 보낸 다른 문장은 `intakeCalls`에 없고 대화 저장 값(`chatHistory.*`)에도 없음.
  5. 저장 값에 질문·조건·통화 글 문장이 없음(`chat_storage_test.dart:599-621`과 같은 방식).
  6. 대화가 열려 있고 대화 승인이면 `SnackBar` 0개, [답하기]·업무 탭 행은 `detailOf(id)` 0개.
  7. 말 승인의 되읽기 줄(질문 포함)과 금액 칩 문구가 저장 값에 없음.
  8. 업무 상세·통화 중 화면의 승인 카드에는 금액 칩이 없음.
- 접근성: 네 지침 + 360×640·2.0 넘침 없음 + 승인 카드 단호한 알림 횟수(승인마다 1, `SemanticsService` 알림 기록) + 통화 글 새 줄 알림 0.

## E. 위험 요소

| 위험 | 영향 | 대응 |
|---|---|---|
| 승인 카드가 자리를 차지한 사이 카운트다운이 0초 | 보지 못한 채 발신 | 자리를 떠난 카드는 위젯이 사라져 타이머가 멈추는 기존 규칙에 기댐, 시험 D 1, 카운트다운 코드는 바꾸지 않음 |
| 받아쓰기가 다른 말을 "승인"으로 알아들음(OD-1 (C)) | 돈이 드는 승인 확정(소유자가 알고 고른 잔여 위험) | 승인 말 표 여덟과 전체 일치만, 동의 말·조건·부정·물음표 문장은 승인하지 않음, 대화 승인 하나·카드 2초 이상·보내는 중 아님, 되읽기 줄과 단호한 알림. 예시 표와 시험 D 2 |
| 금액을 잘못 읽음(OD-8 (B)) | 틀린 금액 칩 | 둘 이상·범위·대략·단위당·억·꼴 밖이면 `null`(칩 없음), 칩은 조건 칸에 넣기만 하고 보내지 않음, 예시 표 26줄 |
| 서버로 원문 카드 번호가 감(OD-9 (A)) | 통화 AI가 상대에게 카드 번호를 말할 수 있음 | 소유자 결정으로 서버 값은 원문, 카드에 "화면에서만 가렸어요" 안내. 잔여 위험으로 적음 |
| 조건으로 쓴 문장이 대화 기록에 저장 | 승인 내용 저장 금지 위반 | 승인 갈래를 `said`보다 앞에 둠(OD-7), 시험 D 4 |
| 알림 띠·업무 탭 이동 변경으로 셸 시험 회귀 | 회귀 놓침 | 바뀌는 시험을 AC-018 표로 줄 번호까지 고정, 오늘 화면은 그대로(OD-6), 대화 작업만 저절로(OD-4)로 비서 시험 변경 없음 |
| `ApprovalCard` 선택 인자 추가가 기존 동작을 바꿈 | 승인 카드 회귀 | 기본값이면 지금과 같은 경로, `approval_card_test.dart`·`approval_flow_test.dart`·`accessibility_test.dart`는 손대지 않고 통과해야 함 |
| 같은 승인을 대화와 업무 상세에서 동시에 답함 | 두 번째 응답 409 | 기존 동작(`runWithFeedback`가 오류를 보이고 조건 칸 유지), 스냅숏이 오면 카드가 사라짐 |
| 새 요약 틀을 옛 앱이 읽음 | 그 요약 항목만 사라짐 | SPEC-CHAT-004 REQ-005의 "모르는 항목은 버림"과 같음, 잔여 위험으로 적음 |
| 대화 승인 카드가 360×640·2.0에서 자리를 거의 다 씀 | 입력줄이 밀림 | 자리와 입력줄이 높이의 85%를 나눠 쓰는 기존 배치(`chat_thread.dart:143-148`), 카드 몸통 스크롤 |
| 밝은 테마 카드가 어두운 대화 위에 뜸 | 대비·어색함 | 통화 중 화면과 같은 방식(`live_call_screen.dart:265-303`), 대비 시험 |

## F. 하네스·복잡도 지표

- Tier L: 파일 26개(새 파일 7), 도메인 셋(`kolbi_core` 순수 함수, 앱 기능 넷 — 비서·통화·업무 탭·셸), REQ 19개, AC 19개(상한 25).
- 서버 변경 없음, 새 의존 없음. 실행 방식은 순서대로 하나씩(serial)을 권한다(코드 중심, 파일 간 의존이 큼).

## G. sync-phase 문서 항목

- `docs/planning/04_DESIGN_PLAN.md`: SCR-T08·SCR-T02에 "통화 중 승인은 대화 승인 카드로, 두 화면은 [자세히 보기] 뒤" 개정 메모, 대화 승인 카드·통화 글 묶음을 대화 카드 목록에 더함.
- `docs/planning/03_SERVICE_FEATURE_PLAN.md`: F-APPR 구현 주석(대화 안 승인 카드, 말로 거절과 정해진 말의 승인, 대화 카드의 금액 칩), §5.1 개정 메모에 "2단계(CHAT-002) 완료" 한 줄.
- `.moai/specs/EPIC-KOLBI-APP/overview.md` §2 표와 §4.6: CHAT-002 완료.
- `.moai/specs/SPEC-CHAT-001/spec.md`·`SPEC-CHAT-004/spec.md`는 completed이므로 본문을 고치지 않는다. 바뀐 문장(REQ-017 끝 문장, OD-4 "서버로 가는 부탁")은 이 SPEC의 §6 표가 기록한다.
