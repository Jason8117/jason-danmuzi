# SPEC-CHAT-002 조사 (0.1.3)

모든 줄 번호는 `ef52458`(SPEC-CHAT-004 병합 직후 main) 작업 트리에서 직접 읽어 맞췄다. 서버 코드는 참고로만 읽었고 바꾸지 않는다. `server/.env`는 읽지 않았다.

## R1. 지금의 승인 흐름

- 승인 알림 띠: `ApprovalListener`가 `pendingApprovalsProvider`를 `ref.listen`하고(`app/lib/features/calls/presentation/approval_listener.dart:48`), 새 승인 ID마다(`:26-27`) 그 업무의 상세·통화 중 화면이 아니면(`:31-32`) 12초 떠 있는 띠 "{곳} 통화: {질문}"을 띄운다(`:35-41`). 버튼 이름은 [답하기]이고 `openTask`로 간다(`:40`). 띠를 띄우지 않은 승인도 `_announced`에 들어가 다시 띄우지 않는다(`:27`).
- `openTask`는 열린 화면을 모두 닫고(비서 포함) 업무 탭을 고른 뒤 상세를 연다(`app/lib/shell/navigation.dart:20-27`). 그래서 비서에서 [답하기]를 누르면 대화가 닫힌다(소유자 검토 §1.1, `app/test/live_call_test.dart:191-208`이 이 동작을 고정).
- 업무 탭: "승인 요청" 묶음과 다른 묶음 모두 같은 `row()`로 `openTask`(`app/lib/features/inbox/inbox_screen.dart:71-75`, `:115-118`). "승인 요청" 묶음은 `groupTasks`의 `approvals`로, 계획 승인 대기(`awaiting_approval`)와 통화 중 승인(`pendingApproval`)을 함께 담는다(`packages/kolbi_core/lib/src/tasks/task_groups.dart:50-53`, `:73-80`).
- 오늘 화면 "확인이 필요해요"도 같은 `_row` → `openTask`(`app/lib/features/calls/presentation/home_screen.dart:224-233`, `:325-326`).
- 승인 카드 `ApprovalCard`(`app/lib/features/calls/presentation/widgets/approval_card.dart`): 남은 초는 `expiresAt - now`(`:41-44`), 30초·10초를 지날 때 한 번씩 알림(`:46-61`), 1초 타이머(`:67`), 처음 그릴 때 강한 진동(`:66`), [승인]/[거절]은 `decide`에 조건을 500 코드 포인트로 잘라 보냄(`:78-91`), 실패해도 조건 유지(`:89`), 빠른 칩은 칸에 덧붙이기만(`:93-101`), 카드 전체가 살아 있는 영역 "승인 요청: {질문}"(`:115-118`), 제목 "상대방이 기다리고 있어요"(`:122`), "응답이 없으면 진행하지 않는 것으로 처리돼요."(`:157`), 칩 줄(`:162-172`), 조건 칸과 도움말 "카드번호·비밀번호·주민번호는 적지 마세요."(`:174-190`), 카드 번호 같은 숫자 경고(`:191-205`).
- 빠른 답 셋: "금액이 더 나오면 거절해 주세요", "다른 날짜·시간도 물어봐 주세요", "조건을 자세히 듣고 다시 물어봐 주세요"(`packages/kolbi_core/lib/src/approval_comment.dart:10-14`). 덧붙이기 규칙(`:34-39`). 숫자 경고 판정 `hasSensitiveDigits`는 서버 규칙의 거울이며 앱은 경고만 한다(`:46-63`).
- 통화 중 화면: 어두운 몰입 테마, [통화 끊기]는 확인 창 없이 `cancel`(`app/lib/features/calls/presentation/live_call_screen.dart:67-74`, `:103-118`), 자막은 `TranscriptView`(AI 이름 "콜비", `:129-133`), 승인은 아래에 밝은 테마로 고정(`:176-185`, `_PinnedApproval` `:265-303`, 글자를 키우면 화면 절반까지).

## R2. 쓸 수 있는 자료와 경로

- 승인 모델: `ApprovalRequest`는 `id`·`question`·`status`·`requestedAt`·`expiresAt`·`userComment`뿐이다(`packages/kolbi_core/lib/src/models/call_models.dart:115-144`). 서버 타입도 같다(`server/src/domain/types.ts:43-52`). 승인 종류(돈·약정·확정·개인 정보)나 금액 필드는 없다 → OD-1은 모든 승인에 같게, OD-8 (B)는 질문 문장 해석이 필요. 2026-11-30 소유자가 OD-1 (C)·OD-8 (B)를 골라, 말 승인 규칙과 금액 읽기를 `kolbi_core` 순수 함수로 둔다(`design.md` §3.3, §5).
- 시험 작업의 승인 질문은 "예약금 1만 원 결제가 필요합니다. 진행할까요?"이다(`app/test/support/fakes.dart:50`). 금액이 있으므로 금액 칩을 모든 승인 카드에 넣으면 업무 상세·통화 중 화면 시험에도 칩이 생긴다. 칩을 세는 기존 단언은 `approval_card_test.dart:67-90`(칩 셋을 글로 찾음)과 `unit_test.dart:139`(`kApprovalQuickReplies` 셋)이다.
- 기다리는 승인: `CallTask.pendingApproval`(`call_models.dart:289-294`), 앱 전체 목록 `pendingApprovalsProvider`(`app/lib/features/calls/application/calls_controller.dart`, typedef `:124`, provider `:126-132`, 작업 지도 순서 그대로 — 먼저 온 순서가 아님).
- 승인 응답 `decide`(`calls_controller.dart:97-103`), 끊기 `cancel`(`:95`), 작업 하나 `taskProvider`(`:120-122`).
- 통화 글: `CallTask.transcript`(`call_models.dart:245-247`, `TranscriptEntry` `:73-88`, 화자 `agent`·`callee`·`system`).
- 상태: `isLiveCall`(`dialing`·`ringing`·`inProgress`), `isTerminal`(`call_models.dart:42-44`).
- 만료: 서버 기본 90초(`server/src/config.ts:43`), `expiresAt = requestedAt + timeout`(`server/src/services/callService.ts:530`). 만료 = 거절은 서버가 처리.
- 서버 코멘트 가리기: `sanitizeApprovalComment`(`server/src/domain/approvalComment.ts:19-27`) → `maskSensitiveDigits`(`:33-54`), 자리 표시 "[민감정보 삭제]"(`:2`), 승인 응답에서만 적용(`callService.ts:377`). 통화 지시문은 코멘트의 자리 표시만 다룬다(`server/src/brain/prompts.ts:55`). 통화 목표는 지시문에 그대로 들어간다(`prompts.ts:25`). 접수 문장의 통화 목표는 전화번호만 뗀다(`callService.ts:295`).

## R3. SPEC-CHAT-001·004가 남긴 대화 구조

- 대화 제어기 `ConversationController`(`app/lib/features/assistant/conversation.dart:45-262`): 저장소가 원본(`:46`, `:59-61`), 대기 카드 하나(`:24`), 보내는 중 표시(`:170-174`), 늦은 결과 반영(`:178-234`), 요약 더하기(`:118-121`), 비어 있음 판정(`:29`), 처음 그린 위젯 판정(`:241`). 저장소 바뀜 신호는 `ref.listen`(`:57`).
- "지금 할 일" 자리: `ChatThread`가 대화 기록 스크롤 밖, 입력줄 바로 위에 `pendingCard` 하나를 그린다(`app/lib/features/assistant/chat_thread.dart:143-167`). 자리와 입력줄이 높이의 85%를 나눠 씀(`:143-148`).
- 비서 화면: 대기 카드와 손잡이(`app/lib/features/assistant/assistant_screen.dart:468-494`), 문장 처리 `_submit`(`:210-273`)은 먼저 `said`(`:215`), 그다음 명령 규칙(`:229-255`), 새 부탁(`:256-272`). 알림은 비서 말·요약·대기 카드 머리 문장을 공손하게 한 번(`:99-123`). 빈 대화면 SCR-A01(`:445-449`).
- 카운트다운 카드: 다시 그려지면 멈춘 상태로 시작(`app/lib/features/calls/presentation/chat/countdown_card.dart:64-66`), `dispose`에서 타이머 멈춤(`:84-90`), 비서 위에 다른 경로가 뜨면 멈춤(`:92`, `:121`). "부탁할 일" 표시는 `_draft.goal` 원문(`:299-308`).
- 확인 카드: 부탁 칸 원문 표시(`app/lib/features/calls/presentation/chat/confirm_card.dart:287-297`), 보내는 통화 목표(`:128`).
- 출입구: `startCallFromChat`(`app/lib/features/calls/presentation/chat/chat_call_start.dart:21-62`), 만들기(`:38`).
- 진행 상태 카드: 곳·상태 칩·지금 단계·[자세히 보기]만(`app/lib/features/calls/presentation/chat/task_status_card.dart:10-11`, `:26-50`, `:73-78`).
- 등록부: 대기 카드 넷과 진행 상태 카드 빌더(`app/lib/shell/chat_cards.dart:122-174`), `taskStatus` 빌더는 `(context, entry)`(`:133`). 시험은 이 빌더를 직접 부르지 않는다(`grep '\.taskStatus\|taskStatus:' app/test` 결과 없음).
- 명령 규칙: 승인 말 `_approval = {'승인','승인해','거절','거절해'}`(`packages/kolbi_core/lib/src/chat/chat_commands.dart:75`), 짧으면 어느 카드에서든 "승인 요청은 업무 화면에서 답할 수 있어요"(`:152-155`).
- 요약 틀: `SummaryKind` 일곱(`packages/kolbi_core/lib/src/chat/chat_entries.dart:143-153`), 문장(`:178-186`), 모르는 틀 이름은 읽을 때 `null`(`:64-68`).
- 저장 가리기: `maskForStorage` 정규식(`packages/kolbi_core/lib/src/chat/chat_retention.dart:40-45`), 쉼표와 밑줄은 일부러 잇지 않는다는 주석(`:36-38`), 곳 이름 없는 요약은 그대로 저장(`:69`). 모든 어댑터가 `add`에서 이를 지난다(`packages/kolbi_core/lib/src/chat/conversation_store.dart:22-23`, 메모리 어댑터 `:226-227`).
- 앱 core 저장소 provider와 바뀜 신호(`app/lib/core/chat/conversation_store.dart:11-38`). 더하기는 신호를 보내지 않는다(`:34`).

### R3.1 plan-audit 1 뒤 다시 확인한 것(0.1.2)

- 대화 목록 `ChatThread`는 항목을 봉인된 `switch`로 직접 그리고(`app/lib/features/assistant/chat_thread.dart:122-135`) 항목 아래에 끼울 자리가 없다. `ConversationState`(`conversation.dart:13-38`)에도 되읽기 자리가 없다 → `afterEntry` 선택 인자 하나와 `spokenEchoes` 메모리 필드(감사 M1).
- `package:clock`·`fake_async`는 앱과 `kolbi_core`의 의존에 없다(`grep clock app/pubspec.yaml packages/kolbi_core/pubspec.yaml` 결과 없음). `testWidgets`의 가짜 시간은 `Timer`와 `pump`만 움직인다. 기존 `ApprovalCard`는 시계를 주입받는다(`approval_card.dart:14-20`). 앱에는 `clockProvider`가 있으나(`assistant_screen.dart:497`에서 읽음) 시험이 옮기지 않으면 `pump`로 흐르지 않는다 → 2초 조건은 `Timer`로(감사 M2).
- 후보 목록의 "입력을 시작할 때의 세대" 장치 `_seenGeneration`(`assistant_screen.dart:54`, 적기 `:341`, `:356`, 읽기 `:214`, 지우기 `:193`)이 있다 → 같은 방식으로 `_seenApprovalId`(감사 S2).
- 보내기 단추는 두 글자부터다(`_canSend`, `assistant_screen.dart:60`). 한 글자 "네"·"응"은 글로 보낼 수 없고 받아쓰기로만 들어온다 → AC-005의 한 글자 문장은 `SpeechFinal`로만.
- SPEC-CHAT-001의 정규화 `_forms`(`chat_commands.dart:100-109`)는 끝 문장부호 `[.!?~。]+$`만 떼어 전각 "？"를 남기고, "승인?!"은 "승인"이 된다 → 승인 카드 갈래는 자기 정규화와 물음표 규칙(감사 S3).
- `chatCommandFor(String sentence, ChatPrompt? prompt)`(`chat_commands.dart:143`)는 통화 정보를 받지 않고, "끊어"는 대기 카드가 없으면 `NotACommand`라 새 부탁으로 접수된다. `ChatAskReason`을 특별히 보는 곳은 비서 화면의 `sending` 하나다(`assistant_screen.dart:246`) → 선택 인자 `liveCall`과 `ChatAskReason.hangUp`(감사 S7).
- 카운트다운의 "처음 표시"는 `claimFirstPresentation`(`conversation.dart:241`, 집합 더하기)이고 카드 `initState`가 부른다(`countdown_card.dart:63-73`) → 가려진 동안 생긴 카드는 비서 화면이 미리 소비(감사 S4).
- 기존 두 화면의 승인 카드는 `ValueKey(approval.id)`를 쓴다(`call_detail_screen.dart:176`, `live_call_screen.dart:179`) → 대화 카드도 같게(감사 S1).
- 알림 띠는 경로 검사 전에 `_announced`에 넣는다(`approval_listener.dart:27`). 띠를 닫는 코드는 없다 → 띠 수명 규칙(감사 S6).
- 저장 가리기 예시 표가 날짜 범위와 전화번호 둘을 가린다(`chat_store_test.dart:22`, `:30`). 서버 코멘트 규칙의 거울 `hasSensitiveDigits`는 전화번호 조각에서 셈을 다시 시작한다(`approval_comment.dart:46-63`) → 표시 가림은 전화번호·날짜 꼴 조각을 빼는 좁은 규칙(감사 S5).

### R3.2 plan-audit 2 뒤 다시 확인한 것(0.1.3)

- 금액 읽기 규칙을 design §3.3 문구 그대로 Dart로 옮겨 예시 표 26줄을 돌렸다. 0.1.2 문구("원" 뒤 공백을 건너뛴 다음 글자)는 22/26, 0.1.3 문구("원" 바로 뒤가 끝·공백·문장부호·조사)는 26/26이다(감사 M1).
- 카운트다운의 덮임 판정은 `_covered => !(ModalRoute.of(context)?.isCurrent ?? true)`다(`countdown_card.dart:92`). 비서 화면은 이미 `WidgetsBindingObserver`이고(`assistant_screen.dart:44-45`) `didChangeAppLifecycleState`가 있다(`:148`). 대화 목록도 `build`에서 `isCurrent`를 읽는다(`chat_thread.dart:330`) → 2초 타이머의 "보임" 판정(감사 S1).
- 장소 후보 카드는 `initState`에서 `claimFirstPresentation()`이 참이면 검색을 시작하고, 거짓이면 `_autoPicked = true`로 자동 선택을 끈다(`place_candidates_card.dart:63-69`). 자동 선택(`:105-126`)의 덮임 검사(`:116`)는 경로만 보고, 고르면 `_choose`(`:129`)가 자동 진행에서 카운트다운을 연다. 자동 선택 카드는 번호 없는 부탁의 접수 뒤 생긴다(`assistant_screen.dart:316-323`) → 미리 소비를 대기 카드 전부로(감사 S2).
- `ApprovalCard`는 이미 `now`를 받는다(`approval_card.dart:14`, `:19-20`, 남은 초 `:41-44`). 기존 접근성 시험이 이를 주입해 1초씩 옮긴다(`accessibility_test.dart:528`, `:536-539`) → 대화 카드는 넘기기만(감사 S3).
- 알림 띠는 `showSnackBar`의 반환값을 버린다(`approval_listener.dart:35-41`). Flutter의 `ScaffoldFeatureController.close()`는 지금 보이는 띠에만 쓸 수 있고(`scaffold.dart`의 `assert(_snackBars.first == controller)`), `SnackBar.onVisible`이 띠가 보이게 될 때 한 번 불린다 → 승인 ID별 컨트롤러와 `onVisible` 판정(감사 N2). 같은 메신저를 쓰는 다른 띠가 있다(`routine_feed.dart:114`).
- 시험 도우미 `settle`은 0.8초를 흘린다(`shell_support.dart:193-197`) → AC-005의 2초 경계 시험은 `settle`을 끼우지 않음(감사 N4). 가짜 장소 저장소는 검색을 `searchCalls`로 센다(`app/test/support/fake_places_repository.dart:64`).

## R4. 지켜야 하는 경계

- 기능끼리 가져오기 금지(`app/test/architecture_test.dart:75`), core는 기능·셸을 가져오지 않음(`:131-161`), 기능 파일에 `go(`·`goNamed(`·경로 문자열 금지(`:163-187`). 셸이 기능을 가져오는 것은 이미 있다(`chat_cards.dart:5-8`, `app_router.dart:5`).
- 비서는 탭 셸 밖 경로이고, 비서 위에 탭 경로를 올리면 go_router가 단언 오류를 낸다 → 비서가 여는 것은 자식 경로뿐(`navigation.dart:67-68`). 그래서 승인으로 비서를 열 때는 열린 화면을 닫고 비서를 push한다(`openTask`와 같은 방식).
- 저장 금지: SPEC-CHAT-004 REQ-003(통화 글, 승인 질문·금액·코멘트).

## R5. 기존 시험 영향(읽기로 판정)

| 시험 | 판정 | 이유 |
|---|---|---|
| `live_call_test.dart:166-209` (4)(5) | 바뀜 | [답하기]가 상세 대신 대화로 |
| `shell_test.dart:279-283` (5) | 바뀜 | 같음 |
| `chat_test.dart:603`, `chat_commands_test.dart:139-141` | 바뀜 | 승인 답 문장. `chat_commands_test.dart` 예시 표에는 "끊어"류 줄만 더함(0.1.2, 기존 줄 그대로) |
| `chat_storage_test.dart:631` | 그대로 | OD-9 (A) 결정: 서버로는 원문 |
| `chat_store_test.dart:13-33` | 줄 추가 | OD-10 (B) 결정: 밑줄 |
| `approval_card_test.dart:67-90`, `unit_test.dart:139` | 그대로 | OD-8 (B)의 금액 칩은 대화 승인 카드에만, `kApprovalQuickReplies`는 셋 그대로 |
| `shell_test.dart:310-345` | 그대로 | `mixedTasks`의 `a`는 대화 작업이 아님(OD-4 (A)), 비서를 열어도 승인 카드 없음 |
| `assistant_test.dart`의 `withRecentPlace` 시험(`:564`, `:792`, `:867`, `:890`) | 그대로 | 같은 이유. OD-4 (B)면 바뀜 |
| `shell_test.dart:238-241` (1), `approval_flow_test.dart:45-74` | 그대로 | 오늘 화면 행은 그대로(OD-6 (A)). (B)면 바뀜 |
| `shell_test.dart:243-253` (2) | 그대로 | `c`는 통화 중 승인 없음 |
| `inbox_test.dart` | 그대로 | 승인 행을 누르는 시험 없음(`:61`은 모르는 종류 행) |
| `chat_storage_test.dart:599-621` | 그대로(실행 확인 필요) | 다시 켠 뒤 승인 카드가 자리에 뜨지만 단언은 진행 상태 카드와 저장 값 |
| `chat_test.dart:657-709` | 그대로(실행 확인 필요) | 카드 안 상태 문구를 하나만 찾음, 묶음은 상태 문구를 쓰지 않음. 시험 작업은 통화 글 두 줄을 가짐(`app/test/support/fakes.dart:34-37`) |
| `approval_card_test.dart`, `accessibility_test.dart:628-639` | 그대로 | `ApprovalCard` 선택 인자 기본값이면 같은 동작 |
| `chat_commands_test.dart:227-263` | 그대로 | 새 틀도 곳 이름이 없어 같은 단언을 지남 |

## R6. 검토한 다른 안

- 승인을 대기 카드 다섯째 종류(`PendingEntry`)로 넣기: 대기 카드는 제어기가 하나만 들고 새 카드가 앞 카드를 "새 부탁으로 넘어갔어요"로 닫는다(`conversation.dart:132-145`). 승인이 오면 카운트다운이 닫혀 사라지고, 승인은 스냅숏이 원본이라 제어기 상태와 어긋난다. → 자리에서만 앞서게 하고 제어기는 그대로 둠.
- 새 대화 전용 승인 카드를 처음부터 만들기: 30초·10초 알림, 코멘트 상한, 숫자 경고, 실패 시 유지 같은 승인 규칙을 두 벌로 갖게 된다. → 기존 카드를 감싸고 선택 인자만 더함.
- 모든 업무의 승인을 대화에(OD-4 (B)): 기존 비서·셸 시험 여러 개가 바뀌고 대화와 상관없는 승인이 끼어듦. → 권장은 (A).
- 말 "승인"을 돈과 상관없는 승인에서만 허용(OD-1 (B)): 서버가 종류를 보내지 않아 판정할 근거가 없음.
- OD-1 (C) 안에서 동의 말("네"·"좋아")까지 승인으로 받기: 받아쓰기에서 짧은 동의 말은 맞장구나 잘못 들은 소리로 나오기 쉬워 뺐다. 승인 말은 "동의 접두(선택) + 승인 줄기 + 공손 꼬리(선택)" 규칙에 전체 일치하는 짧은 문장뿐이다(0.1.2, `design.md` §5.1).
- OD-1 (C) 안에서 부정 낱말("안"·"말고")이 든 문장을 되묻기로 보내기: "1만 원 넘으면 승인하지 마" 같은 조건 문장까지 되묻게 되어, 전체 일치만 승인하고 나머지는 조건 칸으로 보내는 쪽을 골랐다.
- 금액 칩을 모든 승인 카드에(OD-8 (B) 넓게): 기존 시험 결과를 다시 확인해야 해서(R2) 대화 카드에만 둠.
- (0.1.0에서 검토, OD-9 (A) 결정으로 쓰지 않음) 저장 가리기 정규식으로 접수 문장도 가리기: "2026.11.29 - 2026.12.01", "010-1234-5678 02-123-4567"까지 가려져(`packages/kolbi_core/test/chat_store_test.dart:22`, `:30`) 접수가 날짜·번호를 잃는다. → 서버로 가는 값은 승인 코멘트 규칙(좁음)으로.

## R7. 확인하지 못한 것

- 기존 시험 판정의 실행 확인(계획 단계라 시험을 돌리지 않음, run M1에서 확인).
- 통화 AI가 통화 목표에 든 카드 번호를 통화 상대에게 실제로 말하는지(OD-9 (A) 잔여 위험, 연습 서버 시연 필요).
- 서버 통화 AI가 만드는 실제 승인 질문의 금액 표현 꼴(금액 읽기 표는 예상 꼴로 만들었음, 시연에서 확인).
- 실기기 받아쓰기가 "승인"류를 다른 말로, 다른 말을 "승인"으로 알아듣는 빈도.
- 밝은 승인 카드가 어두운 대화 위에서 보이는 모양(소유자 웹 검토 필요).
- 실기기의 단호한 알림 동작.
