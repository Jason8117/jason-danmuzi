# SPEC-CHAT-002 구현 계획 (0.1.3)

0.1.3: plan-audit 2(`.moai/reports/plan-audit/SPEC-CHAT-002-review-2.md`)를 반영했다. 금액 읽기의 "원" 뒤 경계에 "공백"을 되돌렸고(M1, 예시 표 26줄 실측 일치), 말 승인의 2초 타이머는 머리 승인 카드가 실제로 보이는 동안만 흐르며(S1), 승인 카드에 가려진 동안 생긴 장소 후보 카드도 첫 표시를 미리 소비하고(S2), 대화 승인 카드가 시계를 주입받는다(S3). 알림 띠는 승인 ID별 컨트롤러로 그 띠만 닫는다(N2). 파일은 27개 그대로다.

0.1.2: plan-audit 1(`.moai/reports/plan-audit/SPEC-CHAT-002-review-1.md`)을 반영했다. 되읽기 줄을 그리려고 `chat_thread.dart`를 고칠 파일에 더했고(선택 인자 하나, 나머지는 PRESERVE), 초점을 (작업 ID, 승인 ID) 쌍으로, 2초 조건을 `Timer`로, 승인 말을 규칙으로, 대화 카드 표시 가림을 카드 번호 꼴로 바꿨다. 파일은 27개다.

0.1.1: 2026-11-30 소유자 결정을 반영했다. OD-1 (C) 말 승인, OD-8 (B) 금액 칩(대화 카드만), OD-9 (A) 화면만 가림, 나머지 OD는 권장 기본값. 서버로 가는 값을 가리는 파일 셋(`approval_comment.dart`, `chat_call_start.dart`, `chat_storage_test.dart`)이 빠지고, 금액 읽기와 말 승인 규칙이 `chat_approval.dart`에 더해졌다.

검토 순서 안내: 바뀔 가능성이 큰 결정(승인 대기열이 사는 곳과 어떤 승인이 대화에 오는지, 대기 자리의 우선순위, 승인 카드가 있을 때의 문장 처리, 알림 띠와 업무 탭의 이동)을 앞에 두고, 통화 글 묶음·가리기 같은 비교적 기계적인 작업을 뒤에 둔다. 줄 번호는 모두 `ef52458` 기준이며 읽어서 확인했다(`research.md`).

## A. 접근 방식

### A.0 순서를 이렇게 정한 이유

이 SPEC의 위험은 셋이다. (1) 대화에 승인 카드가 끼어들면서 SPEC-CHAT-001의 "사용자가 보지 못한 채 전화가 걸리는 일"을 막던 규칙(카운트다운은 자리를 떠나면 멈춤, 한 번만 보냄)이 깨지는 것. (2) 말로 하는 승인·거절이 잘못 해석되어 돈이 드는 승인이 확정되는 것(소유자가 말 승인을 골랐으므로(OD-1 (C)) 없앨 수는 없고 줄여야 함). (3) 알림 띠·업무 탭의 이동이 바뀌며 기존 셸·통화 중 화면 시험의 회귀를 놓치는 것. 그래서 순서는 다음과 같다.

1. `kolbi_core`에 승인 대기열 순서, 승인 카드용 명령 규칙(승인 말 규칙과 조건 판정 `spokenApproveGate`), 질문 문장의 금액 읽기를 순수 함수로 두고 예시 표로 먼저 고정한다(RED). 이 층에서 "승인 말 규칙 밖의 문장(동의 말, 조건·부정 문장, 물음표가 든 문장)은 승인 동작을 돌려주지 않음"을 값으로 고정한다.
2. 셸의 대기열 provider와 대화 승인 카드를 붙이고, "승인 카드가 오면 카운트다운이 멈추고 요청 0개", "승인 카드가 사라진 뒤 카운트다운은 멈춘 채로 돌아옴"을 위젯 시험으로 먼저 고정한다.
3. 통화 글 묶음과 [통화 끊기]를 붙인다.
4. 알림 띠와 업무 탭의 이동을 바꾸고, 바뀌는 기존 시험(`acceptance.md` AC-018 표)을 고친다.
5. 금액 칩, 카드 번호 표시 가림(OD-9 (A), 카드 번호 꼴만)·밑줄(OD-10 (B)), 접근성, 전체 회귀.

서버는 바꾸지 않는다. 대화는 기존 `/v1`과 WebSocket 스냅숏만 쓴다.

### A.1 어떤 승인이 대화에 오는가와 상태가 사는 곳 (REQ-001, REQ-010~REQ-012, OD-4·OD-5)

- 승인은 대화 기록에 저장하지 않으므로 대화 제어기의 상태가 아니라 작업 스냅숏에서 매번 계산한다. 원천은 기존 `pendingApprovalsProvider`(`app/lib/features/calls/application/calls_controller.dart:126-132`)다. 이 provider는 작업 지도(`Map`)의 순서를 따르므로 "먼저 온 것부터"를 보장하지 않는다. 순서는 `kolbi_core`의 순수 함수가 정한다.
- `kolbi_core` `lib/src/chat/chat_approval.dart`(새 파일): `chatApprovalQueue(tasks, {chatTaskIds, ({String taskId, String approvalId})? focus})` — 끝나지 않은 작업의 `pendingApproval` 가운데 `chatTaskIds`에 들었거나 (작업 ID, 승인 ID)가 `focus`와 둘 다 같은 것만 골라 초점 먼저, 그다음 `requestedAt`·`expiresAt`·작업 ID 순으로 늘어놓는다. 결과 항목은 `(taskId, targetName, approval)`.
- 셸 `app/lib/shell/chat_approvals.dart`(새 파일):
  - `chatApprovalFocusProvider`(`Notifier<({String taskId, String approvalId})?>`). 알림 띠·업무 탭이 `openApprovalInChat`으로 정한다. 비우는 주체는 없다: 대기열은 승인 ID까지 비교하므로 끝난 초점 승인은 저절로 빠지고, 같은 작업의 새 승인은 초점이 아니다(`design.md` §2.1). 다음 `openApprovalInChat`이 덮어쓴다. 정할 때 그 승인이 `pendingApprovalsProvider`에 없으면 한 번 쓰는 표시(`takeEndedNotice()`)를 남긴다.
  - `chatApprovalQueueProvider` — `conversationProvider`의 저장 항목에서 `ChatTaskStatus.taskId`를 모으고(`select`로 ID 집합만 지켜봄), `pendingApprovalsProvider`와 초점을 지켜봐 `chatApprovalQueue`를 부른다. 대화 제어기는 이 provider를 지켜보지 않으므로 순환 의존이 없다.
  - `chatLiveCallProvider`(`Provider<bool>`) — 대화 작업 가운데 `status.isLiveCall`인 것이 있는지. 비서 화면이 `chatCommandFor(..., liveCall:)`에 넘긴다(S7).
  - `openApprovalInChat(WidgetRef ref, GoRouter router, String taskId, String approvalId)` — 초점을 정하고 `openAssistantForApproval(router)`(navigation.dart)를 부른다. 업무 탭(`inbox` 기능)과 알림 띠(`calls` 기능)가 이 함수만 부른다. 기능끼리 서로 가져오지 않는다(`architecture_test.dart:75`). 셸이 기능을 가져오는 것은 이미 있는 구조다(`app/lib/shell/chat_cards.dart:5-8`, `app/lib/shell/app_router.dart:5`).
- `isChatApproval(ref, taskId, approvalId)` — 알림 띠가 "대화 승인인지"를 묻는 셸 함수(대화 작업이거나 그 쌍이 초점).

### A.2 대기 자리의 우선순위 (REQ-002)

- 비서 화면 `_chatMode`(`app/lib/features/assistant/assistant_screen.dart:468-536`)에서 `chatApprovalQueueProvider`의 머리가 있으면 그 승인 카드를, 없으면 지금처럼 대기 카드를 `ChatThread.pendingCard`로 넘긴다. `ChatThread`의 자리 배치(`chat_thread.dart:143-167`)는 바꾸지 않는다(자리는 하나, 무엇을 그릴지는 화면이 정함). `ChatThread`의 유일한 고침은 §A.3의 `afterEntry` 선택 인자다.
- 대기 카드는 제어기에 그대로 있고 위젯만 그리지 않으므로 카운트다운 위젯은 `dispose`되어 타이머가 멈추고(`countdown_card.dart:84-90`), 승인 카드가 사라져 다시 그려지면 `claimFirstPresentation()`이 거짓이라 멈춘 상태로 시작한다(`countdown_card.dart:63-73`). 이 SPEC은 카운트다운 코드를 바꾸지 않고 이 기존 규칙에 기댄다.
- 승인 카드가 자리를 가진 동안 생긴 대기 카드(한 번도 그려지지 않음, 1차 S4·2차 S2): `_chatMode`가 승인 카드를 자리에 넘길 때 `chat.pending`이 있으면 종류와 상관없이 `_chat.claimFirstPresentation(pending.id)`(`conversation.dart:241`, 집합에 더하기라 여러 번 불러도 같음)를 먼저 불러 "처음 표시"를 소비한다. 카운트다운은 나중에 처음 그려질 때 멈춘 상태로 시작하고(`countdown_card.dart:65-66`), 자동 진행의 장소 후보 카드(`PlacesPrompt(autoPick: true)`, `assistant_screen.dart:316-323`)는 검색을 시작하지 않고 결과 없는 [다시 찾기]로 시작하며 자동 선택을 하지 않는다(`place_candidates_card.dart:63-69`: 처음 표시가 아니면 `begin()` 대신 `_autoPicked = true`. 이 처리가 없으면 `:105-126`의 자동 선택이 `:129` `_choose`로 카운트다운을 바로 연다). 확인 카드·이름 양식은 반환값을 쓰지 않는다(`confirm_card.dart:82`, `profile_card.dart:39`). 대기 카드의 보내는 중 표시(`conversation.dart:170-174`)와 늦은 결과 반영(`:178-234`)도 그대로다(REQ-002).
- 대화가 비어 있을 때의 판정: `build`(`assistant_screen.dart:445`)의 `!chat.isEmpty`를 `!chat.isEmpty || approvalHead != null`로 넓힌다. 대화 메뉴(`:435`)도 같은 조건. `ConversationState.isEmpty`(`conversation.dart:29`)는 바꾸지 않는다.
- 대기 카드 손잡이(`_handle`)는 승인 카드가 자리에 있을 때 대기 카드가 그려지지 않으므로 비어 있다. 승인 카드는 별도 손잡이(`ChatApprovalHandle`: `approve()`, `reject()`, `appendCondition(String)`, `busy`)를 `attach`/`detach`한다.

### A.3 승인 카드가 있을 때의 문장 처리 (REQ-005~REQ-007, OD-1·OD-7)

`_submit`(`assistant_screen.dart:210-273`)의 맨 앞, `chat.said`(`:215`)보다 먼저 승인 갈래를 둔다.

```
approvalHead != null 이면:
  seenHead = _seenApprovalId                // said보다 먼저 읽음(:214의 seen과 같음)
  c = chatApprovalCommandFor(text)          // kolbi_core, 순수 함수
  ApprovalApprove     → said(text)
                         g = spokenApproveGate(
                               queueLength: queue.length,
                               settled: head.id == _settledApprovalId,      // 2초 Timer(M2)
                               sameAsSeen: seenHead == head.id,              // 입력 시작 때의 머리(S2)
                               busy: approvalHandle.busy)                    // kolbi_core, OD-1 (C)
                         allowed → _spokenEcho = 되읽기 문장; approvalHandle.approve()   // [승인]과 같은 길, 성공 시 요약 + 되읽기 줄(메모리)
                         tooMany → say("승인 요청이 여러 개예요. 카드의 [승인]을 눌러 주세요")
                         changed → say("새 승인 요청이 왔어요. 카드를 확인하고 다시 말해 주세요")
                         tooSoon → say("방금 온 승인 요청이에요. 카드를 확인하고 다시 말해 주세요")
                         busy    → say("이미 답을 보내고 있어요")
  ApprovalReject      → said(text); approvalHandle.reject() 또는 "이미 답을 보내고 있어요"
  ApprovalNeedsButton → said(text); say("승인하려면 '승인'이라고 말하거나 카드의 [승인]을 눌러 주세요")
  ApprovalAskBack     → said(text); say("승인 요청에는 [거절]이나 [승인]으로 답해 주세요")
  ApprovalHangUpAsk   → said(text); say("통화를 끊으려면 [통화 끊기]를 눌러 주세요") // OD-11
  NotApprovalCommand  → said 하지 않음; approvalHandle.appendCondition(text)
                         성공: say("조건 칸에 옮겼어요. [승인]이나 [거절]을 눌러 주세요"), 입력칸 비움
                         실패(가득 참): say("조건 칸이 가득 찼어요"), 입력칸에 되돌림   // OD-7
  모든 갈래: _clearInput()(입력 시작 때의 머리도 지움) 뒤 _finish(spoken:), 가득 참만 restore
  return
```

- 2초 조건(M2): 비서 화면은 자리에 그리는 머리 승인 ID가 바뀔 때마다(비서를 열어 처음 그릴 때 포함) 앞 `Timer`를 끊고 `_settledApprovalId = null`, `Timer(const Duration(seconds: 2), () => setState(() => _settledApprovalId = id))`를 건다. 머리가 없어지거나 `dispose`되면 끊는다. 위젯 시험의 가짜 시간은 `Timer`를 `tester.pump(Duration)`으로 움직이므로 AC-005가 그대로 재현된다. `DateTime.now()` 차이나 `clockProvider`로 재지 않는다(`design.md` §5.2).
- 2초 타이머는 보일 때만(2차 S1): 타이머는 비서 경로가 지금 화면(`ModalRoute.of(context)?.isCurrent`, 카운트다운의 `_covered` `countdown_card.dart:92`와 같은 판정)이고 앱이 `resumed`일 때만 흐른다. 자식 경로(`navigation.dart:67-84`)·시트가 덮거나 앱이 `resumed`가 아니게 되면 타이머를 끊고 `_settledApprovalId = null`, 다시 보이면 그때의 머리에 새로 2초를 건다(이어 세지 않음). 덮임 변화는 `didChangeDependencies`에서 `isCurrent`를 앞 값과 비교해 알고, 앱 수명은 기존 `didChangeAppLifecycleState`(`assistant_screen.dart:44-45`, `:148`)에서 본다. 규칙은 `design.md` §5.2.
- 입력 시작 때의 머리(S2): `_inputChanged`(`assistant_screen.dart:338-344`)에서 입력칸이 빈 칸에서 글자가 생길 때, `_mic`(`:347-366`)와 `_onState`(`:159`)에서 phase가 `listening`이 될 때, 그때의 머리 승인 ID(없으면 "없음")를 `_seenApprovalId`에 한 번 적는다(`_seenGeneration`과 같은 방식, `:341`, `:356`). `_clearInput`(`:191-194`)에서 지운다. 적힌 것이 없으면 같지 않은 것으로 본다(안전한 쪽).
- 되읽기 줄(M1): 승인 카드의 `onDecided(approve)`는 비서 화면의 한 곳으로 온다. 비서 화면은 말 승인 직전에 적어 둔 `_spokenEcho`("말로 승인했어요: {곳} — {질문}( · 조건: …)", 조건은 그때의 조건 칸 값)를 꺼내 대화 제어기의 `approvalAnswered(approve, spokenEcho: echo)`를 부르고 비운다. 버튼으로 답하면 `_spokenEcho`가 없어 요약만 남고, 실패하면(`onDecided`가 불리지 않음) 비운다. 제어기는 요약 항목을 더하는 같은 `_emit`에서 `ConversationState.spokenEchoes[요약 ID] = 문장`을 메모리에 둔다(저장소에 쓰지 않음). 대화 목록은 `ChatThread`의 새 선택 인자 `afterEntry`(`Widget? Function(StoredChatEntry entry)?`, 기본 `null`)로 그 요약 항목 바로 아래에 이 줄(`KolbiChatNote`, 키 `chat-spoken-echo-<요약 ID>`)을 그린다. `ChatThread`의 고침은 이 인자 하나와 항목 그리기 줄(`chat_thread.dart:122-135`) 뒤에 `afterEntry?.call(entry)`를 두는 것뿐이다. 인자를 주지 않으면 지금과 같다. 요약 항목을 지우면(`onDelete`) 항목이 목록에서 빠지므로 되읽기 줄도 함께 사라진다. 알림은 `Assertiveness.assertive`로 한 번.
  - 다른 안(되읽기 줄을 입력줄 위 `bottom` 쪽에 몇 초 보임)은 `chat_thread.dart`를 고치지 않지만 REQ-005의 "요약 바로 아래"를 바꾸고, 몇 초 뒤 사라지는 타이머와 그 시험이 더 든다. 선택 인자 하나가 더 작은 변경이고 기존 동작을 그대로 두므로 이쪽을 골랐다.
- 승인 카드가 없을 때는 SPEC-CHAT-001 그대로 `chatCommandFor`로 간다. 승인 답 문장만 "지금 기다리는 승인 요청이 없어요"로 바꾸고(`chat_commands.dart:153-155`), 시그니처에 선택 인자 `{bool liveCall = false}`를 더해 짧은 "끊어"류를 새 `ChatAskReason.hangUp`으로 답한다(`liveCall` 참: "통화를 끊으려면 [통화 끊기]를 눌러 주세요", 거짓: "지금 진행 중인 통화가 없어요"). 비서 화면은 `ref.read(chatLiveCallProvider)`를 넘긴다(S7). 기존 호출과 시험(`assistant_screen.dart:229`, `chat_commands_test.dart:126` 등)은 기본값으로 그대로다. 비서 화면의 `ChatAskReason` 처리(`:242-248`)는 `sending`만 특별히 보므로 새 값에 고칠 곳이 없다.
- 듣기 중 받아쓰기 마지막 문장(`onFinal: _submit`, `:78`)도 같은 길을 지난다.
- 접수 중(`_sending`, `:219-223`)에 승인 카드가 오면 승인 갈래가 먼저다(승인 카드가 있으면 접수 중 문장 규칙보다 앞섬).

### A.4 대화 승인 카드 (REQ-001, REQ-003, REQ-004, REQ-017)

- 통화 기능 `app/lib/features/calls/presentation/chat/chat_approval_card.dart`(새 파일) `ChatApprovalCard`: 비서 화면이 `ValueKey('chat-approval-${approval.id}')`로 만들고, 안의 `ApprovalCard`는 기존 두 화면처럼 `ValueKey(approval.id)`를 받는다(`call_detail_screen.dart:176`, `live_call_screen.dart:179`). 머리가 바뀌면 상태 객체가 새로 만들어져 앞 승인의 조건 칸 값·`_lastSeconds`가 넘어가지 않는다(S1). 시험이 찾는 `chat-approval` 키는 카드 안 첫 위젯에 둔다. 머리줄("{곳} 통화", [자세히 보기] → `openTask`), 대기열 줄("다른 승인 요청 N개가 기다려요"), 그 아래 기존 `ApprovalCard`를 통화 중 화면처럼 밝은 테마로 감싸 넣는다(`live_call_screen.dart:265-303`의 `_PinnedApproval`과 같은 이유: 승인 카드는 밝은 테마에서 설계·시험됨). 카드 몸통은 자리 안에서 스크롤된다.
- 시계(2차 S3): `ChatApprovalCard`는 선택 인자 `DateTime Function() now`(기본 `DateTime.now`)를 받아 `ApprovalCard(now:)`로 넘긴다. `ApprovalCard`는 이미 이 인자를 받는다(`approval_card.dart:14`, `:19-20`, 남은 초 `:41-44`). 비서 화면은 넘기지 않는다. AC-004 (2)는 대화 승인 카드를 직접 그려 가짜 시계를 옮긴다(`accessibility_test.dart:528`, `:536-539`와 같은 방식).
- 기존 `ApprovalCard`(`widgets/approval_card.dart`)에는 **선택 인자만** 더한다. 기본값이면 지금과 같다.
  - `liveRegion`(기본 `true`) — 대화에서는 `false`로 주어 살아 있는 영역 알림을 끄고 대화 카드가 단호한 알림을 한 번 낸다(`:115-118`).
  - `handle`(기본 `null`) — 상태 객체가 붙이는 `approve()`·`reject()`(지금 `_decide(true/false)`와 같은 길, `:78-91`)와 `appendCondition()`(지금 `_addQuickReply`와 같은 규칙, `:94-101`), `busy`.
  - `leadingQuickReply`(기본 `null`) — `(label, text)` 한 쌍. 있으면 칩 줄 맨 앞에 칩 하나를 더 그리고, 누르면 `text`를 `withQuickReply`로 덧붙인다(OD-8 (B)). 대화 승인 카드만 `approvalAmountFor(question)`이 값을 줄 때 넘긴다. 업무 상세·통화 중 화면은 넘기지 않으므로 지금과 같다.
  - 성공 콜백 `onDecided(bool approve)`(기본 `null`) — 대화가 요약을 남기는 데 쓴다. `_decide`의 `ok`(`:82-88`) 뒤에 부른다.
- 단호한 알림: 승인 카드 자리가 새 승인 ID로 바뀔 때 비서 화면의 `_announceChat`(`assistant_screen.dart:99-123`)과 같은 곳에서 `Assertiveness.assertive`로 한 번. 이미 알린 승인 ID는 기억한다(비서를 다시 열면 지금 자리의 승인은 알린 것으로 시작, `:84-85`와 같은 방식). 다만 초점 승인으로 열린 때(초점 쌍이 머리와 같음)는 처음 그릴 때 한 번 알린다(N6).
- 요약: 성공한 결정은 `onDecided`로 `ConversationController.approvalAnswered(approve)`. 만료: 비서 화면이 `chatApprovalQueueProvider`를 `ref.listen`하여 앞 회차에 자리에 있던 승인 ID가 사라졌고 그 승인의 최종 상태가 `expired`이면(`taskProvider`로 확인하는 셸 함수 `approvalStatusOf`) `approvalExpired()`를 한 번. 같은 승인 ID에 요약은 한 번만(제어기가 ID 집합을 기억, 메모리만).

### A.5 요약 틀 (REQ-003, REQ-004, REQ-009, REQ-014)

- `chat_entries.dart` `SummaryKind`(`:143-153`)에 `approvalApproved`·`approvalRejected`·`approvalExpired`·`hungUp` 넷을 더하고 `text`(`:178-186`)에 문장을 더한다. 곳 이름이 없으므로 `Summary(kind:)` 생성자를 그대로 쓰고 `sanitizeForStorage`의 `Summary() => entry`(`chat_retention.dart:69`) 갈래를 지난다(가릴 문자열이 없음).
- 스키마 버전은 1 그대로다. 옛 앱이 새 틀 이름을 읽으면 `fromJson`이 `null`을 돌려(`chat_entries.dart:65-68`) 그 항목만 버린다(SPEC-CHAT-004 REQ-005). 잔여 위험으로 적는다.
- `ConversationController`에 `approvalAnswered(bool approve, {String? spokenEcho})`, `approvalExpired(String approvalId)`, `hungUp()`을 더한다. 모두 `_add` + `_emit()`(`conversation.dart:104-121`). `ConversationState`에 메모리 필드 `spokenEchoes`(`Map<String, String>`, 기본 빈 지도)를 더하고 `_emit`이 이어받는다. `isEmpty`(`:29`)는 바꾸지 않는다.
- 잔여 위험(N11): 옛 앱은 새 틀 이름을 읽지 못해 그 항목을 버리고(`conversation_store.dart:141`), 옛 앱이 그 뒤 기록을 다시 쓰면 그 항목은 영영 사라진다.

### A.6 통화 글 묶음과 [통화 끊기] (REQ-008, REQ-009, OD-2·OD-11)

- 통화 기능 `chat/chat_call_transcript.dart`(새 파일) `ChatCallTranscript(task)`: 통화 중이면 기존 `TranscriptView`(`kolbi_ui`)로 마지막 3줄 또는 전체, [전체 보기]/[접기]. 통화가 끝났으면 "통화 글 보기 (N줄)" 접힘 단추(0줄이면 그리지 않음). 계획 중이면 그리지 않음. 새 줄이 와도 알리지 않는다. 키: `chat-live-<taskId>`, `chat-live-toggle-<taskId>`.
- `task_status_card.dart`(`:58-83`)는 카드 아래에 `ChatCallTranscript`를 붙이고, 통화 중이면 [통화 끊기](`chat-hangup-<taskId>`, `CallsController.cancel`, 보내는 중 비활성, `runWithFeedback`)를 둔다. 카드 안의 기존 문구(곳·상태 칩·지금 단계)는 그대로이고 새 묶음에 상태 칩 문구를 다시 쓰지 않는다(`chat_test.dart:698-704`가 카드 안에서 상태 문구를 하나만 찾음).
- 끊기 성공 요약: 등록부의 `taskStatus` 빌더(`chat_cards.dart:133`, `:171-172`)에 콜백 하나(`onHungUp`)를 더해 대화 제어기의 `hungUp()`으로 잇는다. 시험은 이 빌더를 직접 부르지 않는다(확인함).

### A.7 알림 띠와 업무 탭 (REQ-010~REQ-012)

- `navigation.dart`: `assistantLocation(router)`(비교용, `:108-114`와 같은 꼴)와 `openAssistantForApproval(router)` — 지금 위치가 비서의 자식 경로면 비서까지 `pop`, 비서 자체면 아무것도 안 함, 그 밖이면 `openTask`(`:20-27`)처럼 열린 화면을 모두 닫은 뒤 글 방식으로 비서를 `pushNamed`(`:50-55`).
- `approval_listener.dart`(`:25-44`): 건너뛰기 조건에 "지금 위치가 비서(`assistantLocation`)이고 `isChatApproval(ref, task.id, approval.id)`"를 더한다. 이 건너뛰기는 `_announced`에 넣지 않는다(지금의 `:27`은 경로 검사 전에 넣으므로 순서를 바꿔, 대화 승인 건너뛰기만 넣기 전에 판정). 업무 상세·통화 중 화면 건너뛰기는 지금처럼 알린 것으로 친다. [답하기]는 `openTask` 대신 `openApprovalInChat(ref, router, task.id, approval.id)`.
- 띠 수명(1차 S6, 2차 N2): 띠를 띄울 때 `showSnackBar`가 돌려주는 컨트롤러를 승인 ID별로 `_banners`에 두고(`closed`가 끝나면 지움), 띠의 `onVisible`에서 `_visibleBanner`를 적는다. `initState`에서 `router.routerDelegate.addListener`(`dispose`에서 뗌)로 위치 변화를 지켜보고, `ref.listen(chatApprovalQueueProvider)`로 머리 변화를 지켜본다. 둘 중 하나가 바뀌면 (1) 지금 위치가 비서이고 `_visibleBanner`가 머리 승인 ID이면 그 컨트롤러의 `close()`, (2) 지금의 `pendingApprovalsProvider` 목록으로 `_onPendingChanged`를 다시 돌린다(이미 알린 ID는 건너뛰므로 겹치지 않음). 줄에서 기다리던 띠는 보이게 될 때(`onVisible`) 같은 판정으로 닫는다(Flutter의 `close()`는 지금 띠에만 쓸 수 있음). `hideCurrentSnackBar()`는 쓰지 않는다(다른 띠를 닫을 수 있음). 그래서 비서가 닫힐 때 생략했던 대화 승인의 띠가 한 번 뜬다. 규칙은 `design.md` §6.
- 앱 시작 때의 대화 제어기(2차 N3): `ApprovalListener`는 앱 맨 위에 있고(`app.dart:23`) 이제 `chatApprovalQueueProvider`를 들으므로, 자동 해제하지 않는 `conversationProvider`(`conversation.dart:264-268`)가 비서를 열기 전 앱 시작 때 만들어지고 그때 보존 기간 지우기(`conversation.dart:59-60`)가 돈다. 실제 앱은 `main()`의 `startChatHistory`가 이미 앱 시작 때 지우므로 동작 차이는 작지만, 위젯 시험에서는 모든 앱 시험에서 대화 제어기 생성이 앞당겨진다. run M1 기준선에서 CHAT-004 보존 시험(`chat_storage_test.dart:786-881`)이 그대로 통과하는지 확인한다.
- `inbox_screen.dart`(`:71-75`, `:115-118`): "승인 요청" 묶음의 행만 `task.pendingApproval != null && !task.status.isTerminal`이면 `openApprovalInChat(ref, router, task.id, task.pendingApproval!.id)`, 아니면 지금처럼 `openTask`. 다른 묶음은 그대로. 오늘 화면(`home_screen.dart:325-326`)은 바꾸지 않는다(OD-6).
- 초점 승인이 그사이 끝났으면 비서 화면이 `takeEndedNotice()`로 표시를 받아 "그 승인 요청은 이미 끝났어요"를 한 번 말한다(초점 정할 때 `pendingApprovalsProvider`에 그 승인 ID가 없음을 셸이 기록). 초점 쌍은 그대로 두어도 아무것에도 맞지 않는다.

### A.8 카드 번호와 밑줄 (REQ-015, REQ-016, OD-9 (A)·OD-10 (B))

- 표시 가림만: `kolbi_core` `chat_retention.dart`에 `maskCardNumbersForDisplay(String) → String`을 새로 둔다(규칙과 예시 표는 `design.md` §3.4: 13자리 이상 숫자 사슬에서 전화번호 꼴·날짜 꼴 조각을 빼고 남는 13자리 이상 구간만 `••••`). `countdown_card.dart`(`:304`, `:306`)와 `confirm_card.dart`(`:297`의 읽기 표시, 조건 표시)는 이 함수로 가려 보이고, 결과가 원문과 다를 때만 "카드 번호처럼 보이는 숫자는 화면에서만 가렸어요. 전화로는 그대로 전해질 수 있어요" 한 줄. `maskForStorage`를 표시에 쓰지 않는 까닭: 날짜 범위와 전화번호 둘까지 가려(`chat_store_test.dart:22`, `:30`) 전화 걸기 직전 확인 카드에서 날짜·번호를 볼 수 없다(S5). 확인 카드의 고치기 칸(`TextField`)은 원문.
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
| `packages/kolbi_core/lib/src/chat/chat_approval.dart` | 새 파일. `ChatApprovalItem`, `chatApprovalQueue`(초점 쌍), `ChatApprovalCommand`(승인·거절·버튼 필요·되묻기·끊기 되묻기·아님), `chatApprovalCommandFor`, 승인 말 규칙 상수(접두 5·줄기 5·꼬리 3), `SpokenApproveGate`·`spokenApproveGate`(`settled`·`sameAsSeen`), `approvalAmountFor`, `approvalAmountLabel` |
| `packages/kolbi_core/lib/src/chat/chat_entries.dart` | `SummaryKind` 넷과 문장 |
| `packages/kolbi_core/lib/src/chat/chat_commands.dart` | 승인 답 문장(`:154`) 고침, 선택 인자 `liveCall`과 `ChatAskReason.hangUp`("끊어"류 답) |
| `packages/kolbi_core/lib/src/chat/chat_retention.dart` | (OD-10 (B)) 구분 기호에 `_`, (OD-9 (A)) `maskCardNumbersForDisplay` |
| `packages/kolbi_core/lib/kolbi_core.dart` | 내보내기(`chat_approval.dart`, `show` 목록에 `maskCardNumbersForDisplay`) |
| `packages/kolbi_core/test/chat_approval_rules_test.dart` | 새 파일. 대기열 순서 표(초점 쌍 포함), 승인 명령 예시 표(`design.md` §5.3), 승인 말 규칙 상수의 원소 수, `spokenApproveGate` 예시 여섯, 금액 읽기 예시 표(`design.md` §3.3)와 문구 |
| `packages/kolbi_core/test/chat_commands_test.dart` | `:139-141` 문장, 새 요약 틀 문장 단언, "끊어"류 줄(`liveCall` 참·거짓, 대기 카드 있음·없음) |
| `packages/kolbi_core/test/chat_store_test.dart` | (OD-10 (B)) 예시 표(`:13-33`)에 밑줄 한 줄, (OD-9 (A)) `maskCardNumbersForDisplay` 예시 표(`design.md` §3.4) 새 묶음 |

### B.2 앱 — 셸 (3)

| 파일 | 변경 |
|---|---|
| `app/lib/shell/chat_approvals.dart` | 새 파일. 초점(쌍)·대기열·`chatLiveCallProvider`, `openApprovalInChat`, `takeEndedNotice`, `isChatApproval`, `approvalStatusOf` |
| `app/lib/shell/chat_cards.dart` | 승인 카드 빌더 자리(`approval`), `taskStatus` 빌더에 `onHungUp` |
| `app/lib/shell/navigation.dart` | `assistantLocation`, `openAssistantForApproval` |

### B.3 앱 — 통화 기능 (7)

| 파일 | 변경 |
|---|---|
| `app/lib/features/calls/presentation/chat/chat_approval_card.dart` | 새 파일. 대화 승인 카드, 금액 칩 넘김, 시계 주입(`now`)을 `ApprovalCard`로 넘김 |
| `app/lib/features/calls/presentation/chat/chat_call_transcript.dart` | 새 파일. 통화 글 묶음 |
| `app/lib/features/calls/presentation/chat/task_status_card.dart` | 통화 글 묶음, [통화 끊기] |
| `app/lib/features/calls/presentation/widgets/approval_card.dart` | 선택 인자 `liveRegion`·`handle`·`onDecided`·`leadingQuickReply`(기본값이면 지금과 같음) |
| `app/lib/features/calls/presentation/approval_listener.dart` | 대화에서 띠 끄기(생략은 알린 것으로 치지 않음), 비서가 열리면 자리 승인의 띠만 닫기(승인 ID별 컨트롤러), [답하기] → 대화, 앱 시작 때 대화 승인 대기열을 들음 |
| `app/lib/features/calls/presentation/chat/countdown_card.dart` | (OD-9 (A)) "부탁할 일" 표시 가림과 안내 줄 |
| `app/lib/features/calls/presentation/chat/confirm_card.dart` | (OD-9 (A)) 읽기 표시 가림과 안내 줄 |

### B.4 앱 — 업무 탭·비서 기능 (4)

| 파일 | 변경 |
|---|---|
| `app/lib/features/inbox/inbox_screen.dart` | 승인 요청 행 → 대화 |
| `app/lib/features/assistant/assistant_screen.dart` | 자리 우선, 가려진 대기 카드(카운트다운·장소 후보)의 첫 표시 소비, 승인 갈래(말 승인 포함), 머리 승인 2초 `Timer`(보일 때만 흐름), 입력 시작 때의 머리 승인 ID, `liveCall` 넘김, 단호한 알림, 만료 요약, `afterEntry`로 되읽기 줄 넘김 |
| `app/lib/features/assistant/conversation.dart` | `approvalAnswered(approve, {spokenEcho})`·`approvalExpired`·`hungUp`, `ConversationState.spokenEchoes`(메모리) |
| `app/lib/features/assistant/chat_thread.dart` | 선택 인자 `afterEntry` 하나와 항목 뒤 한 줄(`:122-135` 뒤). 기본 `null`이면 지금과 같음. 나머지(날짜 머리, 항목 `switch`, 자리·입력줄 85% 배치 `:143-167`, 스크롤 `:59-92`)는 그대로 |

### B.5 앱 시험 (5)

| 파일 | 변경 |
|---|---|
| `app/test/chat_approval_test.dart` | 새 파일. 승인 카드 자리·우선·명령(말 승인 포함)·금액 칩·이동·띠·저장·카드 번호 표시·접근성 |
| `app/test/chat_call_test.dart` | 새 파일. 통화 글 묶음·끊기·접근성 |
| `app/test/live_call_test.dart` | `:166-209`의 (4)·(5) (AC-018 표) |
| `app/test/shell_test.dart` | `:279-283` (5) (AC-018 표) |
| `app/test/chat_test.dart` | `:603` 문장 (AC-018 표) |

합계 27개(새 파일 7, 고침 20). 0.1.2에서 `chat_thread.dart`가 더해졌다(M1). OD-9 (A)로 서버 목표 가림 파일 셋(`packages/kolbi_core/lib/src/approval_comment.dart`, `app/lib/features/calls/presentation/chat/chat_call_start.dart`, `app/test/chat_storage_test.dart`)과 비서 화면의 접수 전 가림이 빠졌다. OD-8 (B)·OD-1 (C)는 새 파일 없이 `chat_approval.dart`·`approval_card.dart`·`chat_approval_card.dart`·`assistant_screen.dart`·`conversation.dart`의 변경으로 들어간다. Tier L(도메인 셋, 파일 15개 초과).

### B.6 손대지 않는 것 (PRESERVE)

`server/` 전체, `pubspec.yaml` 전부, `packages/kolbi_ui/**`(기존 `TranscriptView`·`KolbiChatCard` 재사용), `app/lib/features/calls/application/calls_controller.dart`(`decide`·`cancel`·`pendingApprovalsProvider` 그대로), `app/lib/features/calls/presentation/live_call_screen.dart`, `call_detail_screen.dart`, `home_screen.dart`(OD-6 (A)), `plan_card_screen.dart`, `new_call_screen.dart`, `app/lib/features/assistant/chat_thread.dart`의 `afterEntry` 밖 전부(생성자의 기존 인자, 날짜 머리, 항목 `switch`, 자리 배치, 스크롤), `profile_card.dart`, `assistant_controller.dart`, `speech/`, `app/lib/core/chat/**`(CHAT-004 저장소·바뀜 신호), `app/lib/core/widgets/trust_notice.dart`, `app/lib/shell/request_intake.dart`, `app/lib/features/calls/presentation/chat/chat_call_start.dart`(OD-9 (A)), `packages/kolbi_core/lib/src/approval_comment.dart`(`kApprovalQuickReplies` 셋 그대로), `app/test/chat_storage_test.dart`, `app/test/unit_test.dart`, `app/test/font_overflow_test.dart`, `app_router.dart`, `routes.dart`, `packages/kolbi_core/lib/src/chat/conversation_store.dart`, `packages/kolbi_core/lib/src/models/call_models.dart`, `packages/kolbi_core/lib/src/tasks/**`, `app/test/architecture_test.dart`, `approval_card_test.dart`, `approval_flow_test.dart`, `accessibility_test.dart`, `assistant_test.dart`, `today_test.dart`, `inbox_test.dart`. 다른 이가 소유한 `.moai/harness/usage-log.jsonl`, `.moai/lessons-inbox.jsonl`, `.moai/reports/session-*.md`, `.moai/state/**`.

## C. 마일스톤 (우선순위 순, 하나씩 순서대로)

### M1 — 기준선과 규칙(`kolbi_core`) (Priority High)

run 시작 전 `cd app && flutter --suppress-analytics test`, `cd packages/kolbi_core && dart test`, `cd packages/kolbi_ui && flutter --suppress-analytics test`, `cd app && flutter --suppress-analytics analyze`의 기준선을 `progress.md` §E.2에 적는다. AC-018 표의 "바뀜" 시험과 "그대로 통과 예상" 시험(`chat_storage_test.dart:599`, `chat_test.dart:657`, `chat_storage_test.dart:786-881`)을 실행으로 확인한다. 그다음 `chat_approval.dart`(대기열, 명령 규칙과 승인 말 규칙, `spokenApproveGate`, 금액 읽기), `SummaryKind`, 승인 답 문장과 "끊어"류(`liveCall`), 밑줄 정규식, `maskCardNumbersForDisplay`를 예시 표 시험으로 RED → GREEN.

### M2 — 대화 승인 카드와 자리 우선 (Priority High)

`chat_approval_test.dart`의 자리·우선·카운트다운 멈춤·[승인]/[거절]·요약·명령(말 승인과 조건, 되읽기)·금액 칩 시험을 먼저 쓰고(RED), `chat_approvals.dart`, `chat_cards.dart`, `chat_approval_card.dart`, `approval_card.dart` 선택 인자, `assistant_screen.dart`의 자리·승인 갈래·2초 타이머·입력 시작 머리·단호한 알림, `conversation.dart` 요약·되읽기, `chat_thread.dart`의 `afterEntry`로 통과시킨다. `chat_test.dart:603`과 `chat_commands_test.dart:139-141`을 고친다.

### M3 — 통화 글과 통화 끊기 (Priority High)

`chat_call_test.dart`(RED) → `chat_call_transcript.dart`, `task_status_card.dart`, 등록부 `onHungUp`.

### M4 — 알림 띠와 업무 탭 (Priority High)

`navigation.dart`, `approval_listener.dart`(띠 수명 포함), `inbox_screen.dart`, 초점 쌍·"이미 끝났어요". `live_call_test.dart:166-209`, `shell_test.dart:279-283`을 고친다.

### M5 — 카드 번호·밑줄·접근성·회귀 (Priority Medium)

OD-9 (A) 표시 가림(카운트다운·확인 카드, 카드 번호 꼴만, 서버로 가는 값은 그대로이며 `chat_storage_test.dart:631`이 수정 없이 통과함을 확인), OD-10 (B) 정규식. 접근성 시험(대화 승인 카드·통화 글·끊기, 네 지침, 360×640·2.0, 단호한 알림 횟수). 전체 회귀와 변경 범위 확인(AC-018).

## D. 시험 계획

- 모든 위젯 시험은 `CountingCallsRepository`(`app/test/support/shell_support.dart:130`)·`FakeCallsRepository`(`fakes.dart:77`)와 가짜 실시간 채널(`app.calls.live.emit`), `tester.pump(Duration)`만 쓴다. 승인 만료 시각은 `pendingApproval(seconds:)`(`shell_support.dart:24-34`, 실제 시계 기준)로 만든다. 말 승인의 2초 조건은 비서 화면의 `Timer`라 `tester.pump(Duration)`으로 흐른다(실제 시간과 무관). 카운트다운이 끼는 시험은 `pumpAndSettle`을 쓰지 않는다.
- 안전 단언(빠지면 안 됨):
  1. 세는 중인 카운트다운이 있을 때 승인이 오면 4.9초·5.0초·10초 뒤에도 `createRequests`가 0개, 승인에 답한 뒤 카운트다운은 "잠시 멈췄어요"로 돌아오고 저절로 세지 않음.
  2. 승인 카드가 있을 때 동의 말("좋아"·"진행해"·"그래"·"오케이"는 글과 `SpeechFinal`, 한 글자 "네"·"응"은 `SpeechFinal`), 물음표가 든 문장("승인?"·"승인?!"·"승인？"), 조건·부정 문장("승인 안 해"·"승인하되 1만 원까지만")은 `decisions`가 0개. 승인 말 규칙의 문장도 대기열 둘·머리로 2초 미만·입력 시작 때의 머리와 다름·보내는 중이면 0개. 조건을 모두 만족한 "승인"은 정확히 하나.
  3. "거절"(글·음성)은 `decisions`가 정확히 하나(`approve: false`, 조건 칸 값), 두 번 보내도 하나.
  4. 승인 카드가 있을 때 보낸 다른 문장은 `intakeCalls`에 없고 대화 저장 값(`chatHistory.*`)에도 없음.
  5. 저장 값에 질문·조건·통화 글 문장이 없음(`chat_storage_test.dart:599-621`과 같은 방식).
  6. 대화가 열려 있고 대화 승인이면 `SnackBar` 0개, [답하기]·업무 탭 행은 `detailOf(id)` 0개.
  7. 말 승인의 되읽기 줄(질문 포함)과 금액 칩 문구가 저장 값에 없음.
  8. 업무 상세·통화 중 화면의 승인 카드에는 금액 칩이 없음.
  9. 머리가 A에서 B로 바뀌면 B의 조건 칸은 비어 있고, B는 머리로 2초가 지나기 전과 A를 보며 시작한 말로는 승인되지 않음.
  10. 승인 카드가 자리를 가진 동안 생긴 카운트다운은 승인 카드가 사라진 뒤 10초가 지나도 요청 0개.
  11. 승인 카드가 자리를 가진 동안 생긴 자동 진행의 장소 후보 카드는 승인 카드가 사라진 뒤 [다시 찾기]로 시작하고 10초가 지나도 장소 검색(`FakePlacesRepository.searchCalls`, `app/test/support/fake_places_repository.dart:64`) 0개·요청 0개.
  12. 비서 위에 자식 경로가 덮인 동안 머리가 된 승인은 덮임이 걷힌 뒤 2초가 지나기 전 "승인"으로 응답 0개.
- 접근성: 네 지침 + 360×640·2.0 넘침 없음 + 승인 카드 단호한 알림 횟수(승인마다 1, `SemanticsService` 알림 기록) + 통화 글 새 줄 알림 0.

## E. 위험 요소

| 위험 | 영향 | 대응 |
|---|---|---|
| 승인 카드가 자리를 차지한 사이 카운트다운이 0초 | 보지 못한 채 발신 | 자리를 떠난 카드는 위젯이 사라져 타이머가 멈추는 기존 규칙에 기댐, 시험 D 1, 카운트다운 코드는 바꾸지 않음 |
| 받아쓰기가 다른 말을 "승인"으로 알아들음(OD-1 (C)) | 돈이 드는 승인 확정(소유자가 알고 고른 잔여 위험) | 승인 말 규칙과 전체 일치만, 동의 말·조건·부정·물음표가 든 문장은 승인하지 않음, 대화 승인 하나·머리로 2초 이상·입력 시작 때의 머리와 같음·보내는 중 아님, 되읽기 줄과 단호한 알림. 예시 표와 시험 D 2 |
| 사용자가 고르지 않은 새 승인이 초점으로 대화에 옴(감사 M3) | 열지 않은 승인이 말로 확정 | 초점을 (작업 ID, 승인 ID) 쌍으로 비교, 같은 스냅숏에서 A 만료·B 도착 시험(AC-010), B는 2초 타이머를 새로 셈 |
| 앞 승인의 조건 칸 값이 다음 승인으로 넘어감(감사 S1) | 다른 승인에 엉뚱한 조건 전달 | 승인 ID로 키를 줌, AC-001 시험 |
| 승인 카드에 가려진 동안 생긴 카운트다운이 나중에 저절로 셈(감사 S4) | 몇십 초 전 부탁이 보지 못한 채 발신 | 첫 표시를 미리 소비, AC-002 시험, 시험 D 10 |
| 승인 카드에 가려진 동안 생긴 장소 후보 카드가 저절로 골라 카운트다운으로 감(2차 S2) | 몇십 초 전 부탁이 보지 못한 채 발신 | 대기 카드 종류와 상관없이 첫 표시를 미리 소비, 장소 카드는 [다시 찾기]로 시작, AC-002 시험, 시험 D 11 |
| 비서가 덮인 동안 2초 타이머가 흐름(2차 S1) | 한 번도 보지 않은 승인이 말로 확정 | 보일 때(`isCurrent`, 앱이 앞에 있음: 처음 값·`resumed`·`inactive`)만 흐르고 가려지면 다시 셈, AC-005 시험, 시험 D 12 |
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

- Tier L: 파일 27개(새 파일 7), 도메인 셋(`kolbi_core` 순수 함수, 앱 기능 넷 — 비서·통화·업무 탭·셸), REQ 19개, AC 19개(상한 25).
- 서버 변경 없음, 새 의존 없음. 실행 방식은 순서대로 하나씩(serial)을 권한다(코드 중심, 파일 간 의존이 큼).

## G. sync-phase 문서 항목

- `docs/planning/04_DESIGN_PLAN.md`: SCR-T08·SCR-T02에 "통화 중 승인은 대화 승인 카드로, 두 화면은 [자세히 보기] 뒤" 개정 메모, 대화 승인 카드·통화 글 묶음을 대화 카드 목록에 더함.
- `docs/planning/03_SERVICE_FEATURE_PLAN.md`: F-APPR 구현 주석(대화 안 승인 카드, 말로 거절과 정해진 말의 승인, 대화 카드의 금액 칩), §5.1 개정 메모에 "2단계(CHAT-002) 완료" 한 줄.
- `.moai/specs/EPIC-KOLBI-APP/overview.md` §2 표와 §4.6: CHAT-002 완료.
- `.moai/specs/SPEC-CHAT-001/spec.md`·`SPEC-CHAT-004/spec.md`는 completed이므로 본문을 고치지 않는다. 바뀐 문장(REQ-017 끝 문장, OD-4 "서버로 가는 부탁")은 이 SPEC의 §6 표가 기록한다.
