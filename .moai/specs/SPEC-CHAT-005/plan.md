# SPEC-CHAT-005 구현 계획 (0.1.3)

검토 순서 안내: 바뀔 가능성이 큰 결정(열린 결정 OD-1~OD-10, 화면 틀과 입력 막대가 기존 키를 어떻게 지키는지, 업무 카드 생애와 CHAT-003의 경계, 바뀌는 기존 시험)을 앞에 두고, 칩 규칙·넓은 화면·접근성 같은 비교적 기계적인 작업을 뒤에 둔다. 줄 번호는 모두 병합 커밋 `a5f3e15`(`feat/SPEC-CHAT-002` 후속 `6c1ba05`·`d80b255`·`478303c`를 이 브랜치에 병합한 커밋) 기준이며 읽어서 확인했다(`research.md` R1, R8). OD는 2026-11-30에 모두 정했다(`spec.md` §5). 0.1.1에서 소유자가 바꾼 OD-3에 따라 첨부(§A.8)와 연결 시트(§A.9), 새 의존 셋, 마일스톤 M5를 더했다. 0.1.2는 plan 감사 1차(FAIL 0.849)의 M1, S1~S12, N1~N10과 오케스트레이터 결정 Q1·Q2를 반영했다. 0.1.3은 plan 감사 2차(FAIL 0.856)의 M2, S1~S6, N1~N8을 반영했다.

## A. 접근 방식

### A.0 순서를 이렇게 정한 이유

규칙(`kolbi_core` 순수 함수) → 부품(`kolbi_ui`) → 화면 틀과 스크롤·메뉴(기존 시험이 바뀌는 곳) → 업무 카드 → 첨부·연결 시트(새 의존과 플랫폼 설정) → 칩·넓은 화면·접근성·회귀 순이다. 첨부는 새 의존을 더하는 유일한 마일스톤이라 화면 틀이 굳은 뒤 따로 두어, 의존 추가가 앞 마일스톤의 회귀와 섞이지 않게 한다. 기존 시험을 바꾸는 일(메뉴·작업 줄)은 M3 한 곳에 모아, 그 마일스톤 끝에서 전체 회귀를 한 번 확인한다. 업무 카드(M4)는 CHAT-002의 통화 글·승인 시험이 가장 많이 걸리는 곳이라 틀이 안정된 뒤에 한다.

### A.1 화면 틀과 기존 키 (REQ-001, REQ-002, OD-2, OD-8)

- 대화 모드에서만 `Scaffold.appBar`를 비우고 `ChatThread` 안 `Stack`에 위 막대를 그린다. 닫기(`assistant-close`)·메뉴(`chat-menu`)·Orb(`assistant-orb`)·상태 칩(`assistant-status-chip`) 키를 위 막대로 옮겨 하나씩만 있게 한다. 첫 화면(음성·글)은 지금 앱 막대 그대로.
- `ChatThread`에 위 막대를 넘기는 인자 `topBar`(Widget)를 더한다. 위 막대는 한 줄 높이 56으로 고정이고, 막대 안은 `MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3)`(탭 막대 `tab_scaffold.dart:191`과 같은 방식)으로 글자 배율을 묶으며, 이름 알약·상태 칩은 높이 32 고정 알약이다(`Chip`을 쓰지 않음, 키와 글자는 그대로). `ChatThread`가 `LayoutBuilder`로 기록 영역 높이를 재어 160 미만이면 `KolbiChatTopBar(compact: true)`(Orb 숨김)로 그린다(design §3.1 높이 예산). 자리·입력 상한은 `min(0.85 × maxHeight, maxHeight − 96)`(`chat_thread.dart:153`의 식 하나)이라 키보드가 열려도 기록 영역이 96 이상이고, 그 상한이 320 미만이면 입력칸 `maxLines`를 4에서 2로 줄인다. 몸통이 `SafeArea` 안이므로 목록 위쪽 여백은 56이다(감사 2차 N1). 막대에서 누름을 받는 것은 닫기·메뉴 단추 둘뿐이다: Orb·알약은 `IgnorePointer`, 막대 바탕은 길게 누르기만 받는 `GestureDetector(behavior: HitTestBehavior.translucent, onLongPress: () {})`라 짧은 누름·끌기는 그 밑 목록으로 가고, 막대 위 길게 누르기는 가려진 행의 메뉴를 열지 않는다(design §2.3, 감사 2차 S2).
- 입력 막대는 `ChatInputArea` 이름과 입력칸·마이크·보내기 키를 그대로 두고 모양만 알약으로 바꾼다. Orb·상태 칩 인자(`statusLabel`, `orb`)는 위 막대로 옮기므로 `ChatInputArea`에서 뺀다(이 위젯을 직접 만드는 곳은 `assistant_screen.dart:812-843` 하나). 새 인자 `onPlus`, `onCall`(null이면 전화 단추 꺼짐).
- 끝 단추: `input.text.isNotEmpty || sending`이면 보내기, 아니면 전화. 보내기의 켜짐 조건(`_canSend`, 두 글자부터)은 그대로.
- 확인 카드(`confirm_card.dart:51-53`)의 `_editing` 초기값에 `if (_draft.goal.isEmpty) _Field.goal` 한 줄을 더해, 빈 카드에서 부탁할 일 칸도 바로 입력칸이 되게 한다(감사 S8). 접수에서 온 카드는 부탁할 일이 있으므로 그대로다.
- 전화 단추와 칩의 [콜비에게 전화 부탁], [다시 걸기]는 대화 제어기의 새 함수 `openConfirm(PlanDraft draft)`(안에서 `show((id, at) => ConfirmPrompt(...))`, `null`이면 "지금은 다른 전화를 거는 중이에요"를 `say`)로 모은다. 사용자 말(`UserSaid`)은 남기지 않는다(누른 것이지 말한 것이 아님).

### A.2 말풍선·묶음·작업 줄 (REQ-005~REQ-007, OD-5)

- `kolbi_core`에 `chatThreadItems`(design §3.4)를 두고 `ChatThread`가 그 목록을 그린다. 하루 머리줄 키(`chat-day-…`)와 항목 키(`chat-entry-{ID}`)는 그대로.
- `KolbiChatBubble`에 선택 인자 `group`(alone/first/middle/last, 기본 alone), `time`(String?, 기본 null)을 더하고, 어두운 테마의 사용자 채움을 Periwinkle/Midnight로 바꾼다. 밝은 테마는 지금 값. 너비는 `LayoutBuilder` 기준 `min(maxWidth × 0.82, 560)`.
- `KolbiChatBubble.working`은 점 세 개(`KolbiTypingDots`)를 그리고 `text`를 화면 낭독기 이름으로 쓴다. 키 `chat-typing`은 `ChatThread`가 붙인다.
- `Summary.started`는 `ChatThread`가 비서 말풍선으로 그린다(`KolbiChatBubble.assistant(entry.text)`). 문구는 `Summary.text` 그대로.

### A.3 메뉴 (REQ-008)

- `ChatHistoryItem`: ⋮ `IconButton`을 없애고, `GestureDetector(behavior: HitTestBehavior.opaque, onLongPress)`(지금 `chat_thread.dart:230-232`는 `behavior`가 없어 말풍선 밖 빈 곳이 빗나감, 감사 S2 — 행 전체를 누를 곳으로) + `MouseRegion`/`Focus`로 올림·초점일 때만 ⋯ 작은 단추(키 `chat-entry-menu-{ID}`, 48)를 항목 오른쪽 위에 겹쳐 보인다. 메뉴 시트는 [복사](키 `chat-entry-copy`, 말풍선·요약만) + [이 메시지 지우기](키 `chat-entry-delete`). 업무 카드 항목은 [이 메시지 지우기]만(지우면 "업무는 업무 탭에 그대로 있어요", 지금 그대로).
- `ChatDayHeader`: ⋮을 없애고 같은 방식(행 전체 길게 누르기·올림 단추 `chat-day-menu-{날}`). 올림 단추와 메뉴 알약의 아이콘은 `Icons.more_horiz` 하나로 정한다(감사 N2).
- 사용자 동작에 "복사"를 더한다. 복사는 `Clipboard.setData` 뒤 `SnackBar("복사했어요")`.

### A.4 스크롤 (REQ-009, REQ-010)

- `_ChatThreadState`에 `_atBottom`(스크롤 알림으로 갱신), `_unread`. `didUpdateWidget`의 지금 조건(`chat_thread.dart:64-74`)을 design §5 규칙으로 바꾼다: 새 항목 가운데 사용자 쪽(`UserSaid` 또는 `UserAttachment`)이 있으면 무조건 맨 아래·안 읽은 수 0, 아니면 `_atBottom`일 때만 따라가고, 안 읽은 수에는 비서 쪽(`AssistantSaid`·`Summary`·`ChatTaskStatus`)만 더한다(감사 S4). 내용 높이 변화는 `NotificationListener<ScrollMetricsNotification>`로 직전 `_atBottom`이면 맨 아래.
- 맨 아래 단추는 `KolbiJumpButton(count:)`, `Stack`의 오른쪽 아래(열 기준).

### A.5 업무 카드 (REQ-011~REQ-017, OD-4, OD-6)

- `kolbi_core`에 `chatTaskCardOf(task, now)`(design §4.1). 카드는 이 모델만 읽는다.
- `ChatTaskStatusCard`: 머리줄(아이콘 칸, 제목, 번호, `StatusChip`, 통화 중 파형·지난 시간), 단계 한 줄(준비 중), 결과 줄(끝남), 카드 안 통화 글 창(`ChatCallTranscript`를 카드 `Card` 안으로 옮김 — 키 `chat-live-{ID}`는 그대로이지만 이제 `chat-task-{ID}`의 자손), 단추 줄([전체 보기]·[통화 끊기] / [승인하러 가기] / [다시 걸기]·[자세히 보기]). 카드 아래 결과 말풍선.
- 1초 시계는 `live`이고 `connectedAt`이 있을 때만 `Timer.periodic`이고, 매 틱에 `clockProvider`를 다시 읽어 지난 시간을 계산한다(새 시험은 흐르는 시계를 넘김, 감사 N5), 아니면 없음(시험의 `pumpAndSettle`이 끝나지 않는 일을 막음 — 기존 시험이 통화 중 카드에서 `settle`을 쓰는지 M4 시작 때 확인하고, 쓰면 시계를 `TickerMode`/`AnimationController` 기반으로 바꿈, 위험 표 R3).
- 등록부 `ChatCardRegistry.taskStatus`의 서명을 `(context, entry, ChatTaskActions actions)`로 넓히고, `ChatTaskActions`는 셸이 만든다: `redial(PlanDraft)`(대화 제어기 `openConfirm`), `goToApproval(taskId, approvalId)`(초점 + 강조), `onEntity(ChatEntity)`(칩 시트), `entitiesFor(text)`(구간 원천 `chatEntitySourceProvider`), `isChatApproval(taskId)`(대화 승인 대기열에 있는지), `onHungUp`(지금 것).
- 승인 카드 머리줄 누름: `ChatApprovalCard`에 선택 인자 `onShowTask`(기본 null이면 지금과 같음). 업무 카드 위치는 `ChatThread`가 업무 ID → `GlobalKey` 지도로 기억한다(`GlobalObjectKey`는 같은 글자의 새 문자열을 못 찾으므로 쓰지 않음). 키의 `currentContext`가 있으면 `ensureVisible`, 없으면(지연 생성으로 화면 밖 카드가 아직 없음) 표시 순번 비율로 대략 위치에 `jumpTo`한 뒤 다음 프레임에 `ensureVisible`(감사 N4).
- [승인하러 가기]의 초점: `ChatApprovalCard`가 자기 바깥 묶음을 `Focus(key: chat-approval-focus)`로 감싸고 `ChatApprovalLink.highlight()`가 그 노드에 `requestFocus()`. 지키는 `approval_card.dart` 안 단추에는 초점을 주지 않는다. 화면 낭독기에는 지금의 `_onQueue` 단호 알림(머리가 바뀌고 아직 알리지 않은 승인이면 한 번)을 그대로 쓴다(감사 S9). 머리가 바뀌면 `build`의 `_syncSettle()`(`assistant_screen.dart:686-690`, `:162-179`)이 2초 시계를 새 머리로 다시 시작한다. 다만 말 승인은 대기열이 하나일 때만 되므로(`spokenApproveGate`의 첫 조건, `chat_approval.dart:186`, CHAT-002 그대로) 승인이 둘인 동안은 몇 초 뒤든 `tooMany`이고, 2초 문이 실제로 드러나는 것은 다른 승인이 끝나 대기열이 하나가 된 경우다. 그때 2초는 누른 때부터 세며, 대기열이 줄어도 머리가 그대로면 다시 시작하지 않는다(감사 2차 M2, 시험 §D 13행).
- 통화 끝 알림: `_AssistantScreenState`가 `callsControllerProvider`를 듣고, 대화 업무(`ChatTaskStatus` 항목의 업무 ID) 가운데 이전 스냅숏에서 `live`이던 것이 끝나면 한 번 알림. 처음 열 때 이미 끝난 업무 ID는 미리 넣는다.

### A.6 칩 (REQ-018, REQ-019, OD-7)

- (0.1.5 고침, 소유자 원칙 2026-12-01) 기기 안 찾기 함수는 두지 않는다. `kolbi_core`에 구조화된 개체 구간 `ChatEntity{kind, start, end, value}`와 구간 다듬기 `chatEntitiesFor`(design §6)를 둔다. `chat_approval.dart`는 고치지 않는다(CHAT-002 예시 표 26줄 그대로 통과).
- 구간의 원천은 셸의 `chatEntitySourceProvider`(지금은 빈 목록, 자유 글 구간은 SPEC-SRV-001의 서버 AI 추출). 업무 카드의 번호는 앱이 가진 필드라 번호 글 전체를 구간으로 넘긴다.
- `KolbiLinkedText(text, entities:, onTap:)`. 비서 말풍선·결과 말풍선·카드 안 통화 글(`TranscriptView(lineBuilder:)`)에 쓴다. 사용자 말풍선과 가운데 요약에는 쓰지 않는다.
- 칩 시트는 비서 기능의 새 파일 `chat_menus.dart`(항목 메뉴·[+] 시트·메뉴 알약 시트·칩 시트·연결 시트를 한 곳에).

### A.7 넓은 화면·접근성 (REQ-021, REQ-022)

- 넓은 화면은 `ResponsiveBody` 그대로 + 말풍선 상한 560 + 위 막대 전체 너비.
- 읽는 순서는 `Semantics(sortKey:)`. 고대비면 흐림 없음.

### A.8 첨부 (REQ-004, REQ-020, REQ-024, OD-3, OD-11)

- **의존**: `image_picker`(사진·동영상·카메라), `file_picker`(파일), `path_provider`(앱 캐시 폴더, 지금 간접 의존 2.1.6 → 직접 의존). M5 시작 때 `flutter pub add`로 그날의 안정판을 확인하고, 각 패키지의 웹 지원·플랫폼 설정 안내(README)를 다시 읽은 뒤 정확한 버전으로 고정한다(이 저장소는 `url_launcher: 6.3.3`처럼 정확히 고정한 예가 있음). 이 계획 단계에서는 `pubspec.yaml`을 바꾸지 않는다. 고정한 버전과 읽은 README 내용은 `progress.md`에 적는다.
- **경계**: `image_picker`·`file_picker`는 `app/lib/features/assistant/attachments/` 한 폴더에서만, `path_provider`는 `app/lib/core/chat/attachment_files.dart` 한 파일에서만 가져온다. `architecture_test.dart`에 위치·장소 패키지 시험과 같은 꼴로 두 시험을 더한다.
- **고르기 포트**: `AttachmentPicker`(`pickMedia()`, `takePhoto()`, `pickFiles()`, `clearTemporaryFiles()`, `bool get canUseCamera`) → `PickedAttachment{kind, name, size, mime, bytes 또는 임시 경로}` 목록 또는 실패(거절·취소·너무 큼). [카메라]는 `pickImage(source: ImageSource.camera)`로 사진만 찍는다(동영상 촬영은 iOS 마이크 사용 문구와 맞지 않아 범위 밖, 감사 S10). `clearTemporaryFiles()`는 휴대폰에서 `FilePicker.platform.clearTemporaryFiles()`를 부른다(이름과 동작은 M5에서 README로 확인). 플랫폼 어댑터는 `PlatformLocationReader`처럼 쓸 수 없는 곳에서 플러그인을 부르지 않는다. 그림은 `maxWidth/maxHeight: 2048`, `imageQuality: 85`. 웹에서 `canUseCamera`는 거짓이고(시트에서 [카메라]를 숨김), `file_picker`는 `withData: true`로 바이트를 받는다. 시험은 가짜 고르기만 쓴다.
- **파일 저장소 포트**: `AttachmentFileStore`(`save(entryId, picked) → fileNames`, `exists(name)`, `open(name)`, `sweep(Future<Set<String>> Function() referenced, cap)`, `clearAll()`, `discardPicked(picked)`, `protect(entryId)`/`release(entryId)`, `Future<void> whenIdle()`, `bool get persistent`), `attachmentFileStoreProvider`. `save`·`sweep`·`release`·`clearAll`은 저장소 안의 비동기 줄 하나로 차례로 돌고, 한 일이 실패하면 그 실패를 삼키고 다음 일을 돈다. `sweep`은 줄에서 차례가 왔을 때 `referenced()`를 불러 그때의 기록이 가리키는 파일을 계산하며(감사 2차 S3), 보호 중인 항목 ID에 `-`를 붙인 접두어(`{항목 ID}-`)로 시작하는 파일과 가장 새 첨부 항목(`createdAt`이 가장 늦은 `UserAttachment`)의 파일은 지우지 않는다(감사 S5, 2차 N2). `whenIdle()`은 부른 때까지 줄에 들어온 일이 모두 끝나면 끝난다. `discardPicked`는 고르기 플러그인의 임시 사본이 앱 임시·캐시 폴더 안(그리고 `chat_attachments/` 밖)일 때만 지운다. 판정은 두 경로를 `resolveSymbolicLinks()`로 실제 경로로 푼 뒤 폴더 경로에 구분자를 붙인 접두어로 비교한다(iOS의 `/private/var`와 `/var`, `path` 패키지는 직접 의존이 아니어서 들이지 않음, 감사 S7, 2차 N4, 폴더 판정에 `path_provider`가 필요해 이 파일에 둠). 이름에 경로 구분자가 있으면 열지 않는다. iOS·Android 어댑터는 `getApplicationCacheDirectory()/chat_attachments/{항목 ID}-{순번}.{확장자}`에 복사한다(앱만 읽음, iCloud·Android 자동 백업 대상 아님). 웹·데스크톱·위젯 시험 호스트는 메모리 어댑터(같은 파일 이름을 열쇠로 세션 동안만, 다시 열면 없음, 감사 S6). 웹 어댑터는 `persistent: false`(다시 열면 비어 있음)지만 `sweep`·`clearAll`은 휴대폰과 같이 돌아, 지운 메시지의 바이트가 세션 동안 남지 않고 500MB 상한도 메모리에 걸린다(감사 2차 N3). 시험용 메모리 어댑터는 `persistent`를 고를 수 있고, 복사 완료를 미룰 수 있으며(정리 경합 시험), 버린 임시 경로를 기록한다. 모든 플러그인 호출은 실패를 삼키고 "파일이 이 기기에 없어요" 상태로 내려간다.
- **기록 항목**: `kolbi_core`에 `UserAttachment`(kind `userAttachment`, 스키마 1, payload `{items: [{kind, name, size, mime, file}]}`, `file`은 어디서나 `{항목 ID}-{순번}.{확장자}`, 확장자는 쓰는 쪽에서 고른 이름의 마지막 `.` 뒤를 소문자로 바꾼 값이 `[a-z0-9]{1,8}`이면 그 값, 아니면(확장자 없음·9자 이상·다른 글자) `bin`, 감사 2차 S4). `fromJson`은 `file`이 상대 이름 꼴(`^[A-Za-z0-9_-]{1,80}\.[A-Za-z0-9]{1,8}$`)이 아니거나 `kind`가 image·video·file 밖이거나 `size`가 0 이상 정수가 아니면 저장 항목 하나 전체를 버린다(감사 S11, 받아들이기 `importForStorage`도 같은 `fromJson`을 지남. 쓰는 쪽이 언제나 꼴을 지키므로 걸리는 것은 손으로 고친 받아들이기 파일뿐이라 안전 쪽을 택함). `sanitizeForStorage`가 이름에 기존 가리기·자르기를 그대로 건다. 읽는 쪽은 모르는 종류를 건너뛰므로(`packages/kolbi_core/lib/src/chat/conversation_store.dart:113`, `:139-142`) 같은 스키마 안에서 더해도 기존 레코드 읽기가 깨지지 않는다.
- **보내기**: `_AssistantScreenState`가 고른 첨부 목록(화면 상태, 최대 10개)을 들고 입력 막대 미리보기 줄에 넘긴다. 고를 때 개수(10)와 합계(200MB)를 넘는 항목은 붙이지 않고 임시 사본을 버린다. 보내기를 누르면 대화 제어기의 새 함수 `addAttachments(picked)`가 항목 ID를 만들고 → `protect(항목 ID)` → `save`(줄에서 차례로) → `discardPicked` → `UserAttachment`를 `_store.add`하고 그 쓰기가 끝나면 → `release`(줄에 넣음) → `sweep`(줄 끝에, 웹 메모리 저장소도) 순으로 한다. 보내기를 시작할 때 `ChatHistory`의 모두 지우기 세대 번호(새 필드, `clearAll`마다 하나 늘림)를 기억해 두고, `_store.add` 직전에 바뀌었으면 기록을 쓰지 않는다(그 사이 [대화 모두 지우기]가 폴더를 비웠으므로 빈 첨부 말풍선을 남기지 않음, 감사 2차 N7). [빼기]와 화면 닫기 때도 `discardPicked`이고, 화면 닫기 때는 파일 저장소의 `whenIdle()`을 기다린 뒤 `clearTemporaryFiles()`를 한 번 부른다(진행 중인 복사의 원본을 지우지 않음, 감사 2차 S5). 글이 함께 있으면 그 뒤 지금의 `_submit` 흐름을 그대로 탄다(첨부는 접수 문장에 넣지 않음).
- **지우기**: 앱 코어 `ChatHistory`(`app/lib/core/chat/conversation_store.dart:46-84`)의 `remove`·`purge`·`start` 뒤와 대화 제어기의 첨부 `add`가 끝난 뒤에 `sweep(지금 기록이 가리키는 파일 이름을 읽는 함수, 500MB)`을 부르고(웹 메모리 저장소도 같음), `clearAll`은 폴더 전체를 지운다. 새 버전 레코드가 숨겨져 있으면(`hiddenNewerRecord`) 가리키는 파일을 알 수 없으므로 `clearAll` 밖의 정리는 건너뛴다. 설정의 "대화 모두 지우기"(`settings_screen.dart:246`)는 이미 `ChatHistory.clearAll`을 지나므로 고치지 않는다.
- **말풍선**: `ChatThread`가 `UserAttachment`를 오른쪽 첨부 말풍선(`KolbiAttachmentTile` 묶음)으로 그리고 아래에 안내 한 줄을 둔다. 그림은 파일에서 `cacheWidth: 240`으로, 동영상은 재생 표시 타일(첫 장면 그림은 새 의존이 더 필요해 하지 않음, R13), 파일은 아이콘·이름·크기. 누르면 지금은 아무것도 열지 않는다(열기·공유는 SRV-002 또는 후속). 길게 누르면 [이 메시지 지우기]만(복사할 글이 없음).

### A.9 연결 시트 (REQ-025, OD-3)

- [+] 시트의 [앱·서비스 연결]이 `chat_menus.dart`의 연결 시트를 연다. 줄 여덟은 고정 목록(이름, 묶음, 아이콘, 상태)이다. 맨 위에 `location`, 그 아래 접힌 묶음 머리 "곧 연결할 수 있어요 (7)"(`chat-connections-soon`)가 있고, 펼치면 기기 `contacts`·`calendar`·`mail`·`maps`, Google `google-calendar`·`gmail`·`google-maps`가 나온다(감사 Q2, 오케스트레이터 결정, 소유자 웹 검토에서 확인). `unavailable`의 글은 "지금은 쓸 수 없어요"(감사 N10).
- 위치 줄만 실제 상태다. 셸의 `locationReaderProvider`(`app/lib/shell/place_search.dart:16-18`)의 `access()`를 시트가 열릴 때 한 번 읽는다(`request()`는 부르지 않음, 장소 찾기의 목적 안내 → 운영체제 창 흐름을 지킴). 비서 기능은 이미 셸을 가져오므로 기능끼리 가져오기가 생기지 않는다.
- 나머지 일곱 줄은 꺼진 줄(`enabled: false`, 오른쪽 "준비 중")이고, 화면 낭독기 이름은 "{이름}, 준비 중"이다. 눌러도 아무 호출이 없다.
- 새 권한·새 패키지 없음. 연결 시트는 저장하지 않는다.

## B. 변경 파일 (`a5f3e15` 기준으로 확인)

0.1.0의 합계 "24개(새 9 + 고침 15)"는 새 파일을 하나 덜 센 것이었다(실제 새 10 + 고침 15 = 25). 0.1.1은 첨부·연결로 13개를 더해 38개였다. 0.1.2는 고칠 파일 셋을 더해 41개다: `app/test/chat_countdown_test.dart`(감사 M1), `confirm_card.dart`(감사 S8), `AndroidManifest.xml`(감사 S10).

0.1.5(소유자 원칙 2026-12-01)는 `chat_tokens.dart`·`chat_tokens_test.dart`를 `chat_entities.dart`·`chat_entities_test.dart`로 바꾸고 `chat_approval.dart`를 범위에서 빼 40개다.

### B.1 `kolbi_core` (9)

| 파일 | 새/고침 | 무엇 |
|---|---|---|
| `packages/kolbi_core/lib/src/chat/chat_layout.dart` | 새 | `chatThreadItems`, `ChatThreadItem` 종류, `chatTaskCardOf`, `ChatTaskCard` |
| `packages/kolbi_core/lib/src/chat/chat_entities.dart` | 새 | `ChatEntity`, `ChatEntityKind`, `chatEntitiesFor`(구간 다듬기, 찾지 않음) |
| `packages/kolbi_core/lib/src/chat/chat_attachments.dart` | 새 | `ChatAttachment`, `AttachmentKind`, 종류 판정, 크기 한도(한 개·한 번 합계 200MB), 크기 글자("3.4MB"), 남길 파일·지울 파일 계산(보호 집합·가장 새 첨부 항목 제외, 500MB, 오래된 것부터), 파일 이름 꼴 검사, 쓰는 쪽 확장자 다듬기 |
| `packages/kolbi_core/lib/src/chat/chat_entries.dart` | 고침 | 저장 종류 `UserAttachment`(kind `userAttachment`, 스키마 1)와 읽기(`file`·`kind`·`size` 검사, 어긋나면 항목 버림) |
| `packages/kolbi_core/lib/src/chat/chat_retention.dart` | 고침 | `sanitizeForStorage`의 `UserAttachment` 경우(이름 가리기·자르기) |
| `packages/kolbi_core/lib/kolbi_core.dart` | 고침 | 내보내기 셋 |
| `packages/kolbi_core/test/chat_layout_test.dart` | 새 | design §3.4 표 10줄, §4.1 모델 표 |
| `packages/kolbi_core/test/chat_entities_test.dart` | 새 | 구간 다듬기(순서, 글 밖·빈 구간·겹침, 가린 카드 번호, 빈 목록) |
| `packages/kolbi_core/test/chat_attachments_test.dart` | 새 | design §11.4 표 20줄, `UserAttachment` 왕복·가리기·읽을 때 검사, 모르는 종류 건너뛰기 그대로 |

### B.2 `kolbi_ui` (7)

| 파일 | 새/고침 | 무엇 |
|---|---|---|
| `packages/kolbi_ui/lib/src/widgets/chat_chrome.dart` | 새 | `KolbiChatTopBar`, `KolbiTypingDots`, `KolbiCallWave`, `KolbiJumpButton` |
| `packages/kolbi_ui/lib/src/widgets/chat_text.dart` | 새 | `KolbiLinkedText` |
| `packages/kolbi_ui/lib/src/widgets/chat_attachments.dart` | 새 | `KolbiAttachmentTile`(그림·동영상 표지·파일), `KolbiAttachmentStrip`(미리보기 줄과 [빼기]) |
| `packages/kolbi_ui/lib/src/widgets/chat_bubble.dart` | 고침 | `group`·`time` 선택 인자, 어두운 테마 사용자 채움, 열 기준 너비, 점 세 개 |
| `packages/kolbi_ui/lib/src/widgets/transcript_view.dart` | 고침 | 선택 인자 `lineBuilder` |
| `packages/kolbi_ui/lib/kolbi_ui.dart` | 고침 | 내보내기 셋 |
| `packages/kolbi_ui/test/chat_chrome_test.dart` | 새 | 새 부품의 지침·동작 줄이기·대비(Periwinkle/Midnight 짝 포함), 첨부 타일·미리보기 줄 |

### B.3 앱 — 셸 (1)

| 파일 | 무엇 |
|---|---|
| `app/lib/shell/chat_cards.dart` | `ChatTaskActions`, `taskStatus` 빌더 서명, 승인 카드 `onShowTask` 연결 |

### B.4 앱 — 코어 (2)

| 파일 | 새/고침 | 무엇 |
|---|---|---|
| `app/lib/core/chat/attachment_files.dart` | 새 | `AttachmentFileStore` 포트, `attachmentFileStoreProvider`, 기기 어댑터(`path_provider`를 가져오는 유일한 파일)와 메모리 어댑터 |
| `app/lib/core/chat/conversation_store.dart` | 고침 | `ChatHistory`의 `remove`·`purge`·`start` 뒤 파일 정리, `clearAll`에서 폴더 전체 지우기 |

### B.5 앱 — 비서 기능 (5)

| 파일 | 새/고침 | 무엇 |
|---|---|---|
| `app/lib/features/assistant/assistant_screen.dart` | 고침 | 대화 모드 위 막대, 입력 막대 인자, [+]·메뉴 시트, 전화 단추, 고른 첨부 상태와 보내기, 통화 끝 알림, `ChatTaskActions` 만들기 |
| `app/lib/features/assistant/chat_thread.dart` | 고침 | `Stack` 배치, `chatThreadItems`, 스크롤·맨 아래 단추, 메뉴, 알약 입력 막대와 미리보기 줄, 첨부 말풍선, 작업 줄 키 |
| `app/lib/features/assistant/conversation.dart` | 고침 | `openConfirm(PlanDraft)`, `addAttachments(picked)` |
| `app/lib/features/assistant/chat_menus.dart` | 새 | 항목·하루·[+]·메뉴 알약·칩·연결 시트 |
| `app/lib/features/assistant/attachments/attachment_picker.dart` | 새 | `AttachmentPicker` 포트, `attachmentPickerProvider`, 플랫폼 어댑터(`image_picker`·`file_picker`를 가져오는 유일한 폴더) |

### B.6 앱 — 통화 기능 (4)

| 파일 | 무엇 |
|---|---|
| `app/lib/features/calls/presentation/chat/task_status_card.dart` | 카드 생애, 결과 말풍선, `ChatTaskActions` 받기 |
| `app/lib/features/calls/presentation/chat/chat_call_transcript.dart` | 카드 안 창(바탕·위쪽 흐림·`lineBuilder`), 규칙 그대로 |
| `app/lib/features/calls/presentation/chat/chat_approval_card.dart` | 머리줄 누름(`onShowTask`), 강조 받기, 바깥 묶음 `Focus(key: chat-approval-focus)` |
| `app/lib/features/calls/presentation/chat/confirm_card.dart` | `_editing` 초기값에 `if (_draft.goal.isEmpty) _Field.goal` 한 줄(`:51-53`). 다른 줄은 고치지 않음 |

이 폴더의 파일에 새로 쓰는 코드·주석에는 `openTask`·`.create(`라는 글자를 쓰지 않는다(`task_status_card.dart`의 지금 `openTask` 밖). 출입구 시험(`chat_test.dart:806-825`)이 폴더의 글자를 그대로 찾기 때문이다(감사 N9).

### B.7 플랫폼·의존 (4)

| 파일 | 무엇 |
|---|---|
| `app/pubspec.yaml` | `image_picker`, `file_picker`, `path_provider`를 정확한 버전으로(M5에서 고정) |
| `pubspec.lock`(작업 공간 뿌리) | 위 의존과 그 플랫폼 패키지 |
| `app/ios/Runner/Info.plist` | `NSPhotoLibraryUsageDescription` "대화에 사진·동영상을 붙일 때만 써요. 붙인 파일은 이 기기에만 남아요.", `NSCameraUsageDescription` "대화에 붙일 사진을 찍을 때만 써요." ([카메라]는 사진만 찍으므로 기존 `NSMicrophoneUsageDescription` 문구 "말로 부탁하면 … 음성을 저장하지 않아요"는 그대로 맞음) |
| `app/android/app/src/main/AndroidManifest.xml` | 뿌리 요소에 `xmlns:tools="http://schemas.android.com/tools"`, 그리고 `<uses-permission android:name="android.permission.{CAMERA, READ_MEDIA_IMAGES, READ_MEDIA_VIDEO}" tools:node="remove"/>` 세 줄과 `READ_EXTERNAL_STORAGE` 한 줄. 앱은 `CAMERA`·`READ_MEDIA_*`를 쓰지 않고(사진 선택기·카메라 인텐트는 권한이 필요 없음, `CAMERA`가 병합 매니페스트에 있으면 카메라 인텐트도 권한을 요구함), 플러그인이 더해도 빠지게 한다. `READ_EXTERNAL_STORAGE`는 M5가 고정한 `file_picker`의 README와 그 버전의 Android 소스를 읽어 정한다: Android 12 이하에서 권한 없이 시스템 문서 선택기(SAF)로 고르면 꼴 A(`tools:node="remove"`), 고르기 전에 권한을 확인·요청하면 꼴 B(`android:maxSdkVersion="32"`로 남겨 13 이상에는 선언되지 않음). 시험은 정한 꼴 하나를 고정하고, M5에서 빌드 뒤 병합 매니페스트(`build/app/intermediates/merged_manifest/…/AndroidManifest.xml`)를 확인해 원문을 `progress.md`에 적는다(감사 S10, 2차 S6, R12) | iOS 플러그인이 Swift 패키지로 들어와 `app/ios/Runner.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`·`app/ios/Runner.xcworkspace/xcshareddata/swiftpm/Package.resolved`가 바뀌면 함께 커밋하고 이 표에 더한다.

### B.8 앱 시험 (8)

| 파일 | 새/고침 | 무엇 |
|---|---|---|
| `app/test/chat_design_test.dart` | 새 | 위 막대·입력 막대·묶음·스크롤·메뉴·칩·넓은 화면·배치 단언(1456×839, 390×844, 360×640 글자 2배)·지침 |
| `app/test/chat_task_card_test.dart` | 새 | 카드 생애·지난 시간·승인 연결·끝남·다시 걸기·결과 말풍선·통화 끝 알림·저장 안 함 |
| `app/test/chat_attachment_test.dart` | 새 | [+] 시트, 고르기·미리보기·빼기·보내기, 첨부 말풍선과 안내, 저장 값, 지우기 길마다 파일 정리, 한도·거절, 카메라 숨김, 연결 시트(가짜 위치 포트) |
| `app/test/chat_storage_test.dart` | 고침 | 도우미 둘(`:319-327`) |
| `app/test/chat_approval_test.dart` | 고침 | `:878-881` 한 곳 |
| `app/test/chat_countdown_test.dart` | 고침 | `:110-115` 봉인 클래스 나열 `switch`에 `UserAttachment() => 'attachment'` 한 갈래(감사 M1) |
| `app/test/chat_test.dart` | 고침 | `:277`, `:286` |
| `app/test/architecture_test.dart` | 고침 | 시험 둘 더함(고르기 패키지는 `features/assistant/attachments/`에만, `path_provider`는 `core/chat/attachment_files.dart`에만), 플랫폼 시험 하나 더함(`Info.plist` 두 키, 매니페스트의 `<uses-permission` 가운데 이름에 `CAMERA`·`READ_MEDIA_`가 든 것은 모두 `tools:node="remove"`이고 세 이름의 빼는 줄이 각각 있으며, `READ_EXTERNAL_STORAGE`는 M5가 정한 꼴 A(빼는 줄 하나) 또는 꼴 B(`maxSdkVersion="32"` 줄 하나)와 정확히 같음). 기존 시험은 고치지 않음 |

합계: 새 16개, 고친 25개, 모두 41개(+ 이 SPEC 문서와 에픽 개요). 바뀌는 기존 시험은 네 파일 여섯 곳(`chat_storage_test.dart` 둘, `chat_approval_test.dart` 하나, `chat_test.dart` 둘, `chat_countdown_test.dart` 하나)과 `architecture_test.dart` 시험 더하기다. 서버·`package.json`·`packages/*/pubspec.yaml` 변경 없음.

### B.9 손대지 않는 것 (PRESERVE)

- `server/` 전부, `packages/kolbi_core/pubspec.yaml`, `packages/kolbi_ui/pubspec.yaml`, 작업 공간 뿌리 `pubspec.yaml`.
- `app/lib/features/calls/presentation/chat/chat_call_start.dart`(하나뿐인 출입구), `countdown_card.dart`, `place_candidates_card.dart`. `confirm_card.dart`는 B.6의 한 줄 밖에서 고치지 않는다.
- `app/lib/features/calls/presentation/widgets/approval_card.dart`, `approval_listener.dart`, `live_call_screen.dart`, `task_detail_screen.dart`, `follow_up_actions.dart`.
- `app/lib/features/places/` 전부(위치 포트·어댑터·목적 안내 시트), `app/lib/shell/place_search.dart`(연결 시트는 읽기만).
- `app/lib/features/settings/settings_screen.dart`(모두 지우기는 `ChatHistory.clearAll`을 지나므로 그대로).
- `app/lib/core/chat/device_conversation_store.dart`, `chat_delete_dialog.dart`.
- `app/lib/shell/chat_approvals.dart`(대기열·초점 규칙), `navigation.dart`, `app_router.dart`, `routes.dart`, `tab_scaffold.dart`.
- `packages/kolbi_core/lib/src/chat/conversation_store.dart`(포트·레코드 읽기·자르기), `chat_commands.dart`(명령표), `models/*`. `chat_entries.dart`·`chat_retention.dart`는 첨부 종류 하나만 더하고 기존 넷의 형식·요약 틀·가리기 규칙은 그대로.
- `packages/kolbi_ui/lib/src/theme/tokens.dart`, `app_theme.dart`, `orb.dart`, `status_chip.dart`.
- `assistant_screen.dart`의 문장 처리(`_submit`, `_intake`, `_approvalSentence`), 말 승인 2초 타이머(`_syncSettle`), 승인 알림(`_onQueue`), 대화 알림(`_announceChat`), 받아쓰기 흐름은 바꾸지 않는다.
- 위 B.8 밖의 시험 파일과 `app/test/support/`(새 시험은 자기 `ProviderScope`에서 가짜를 넘김).

## C. 마일스톤 (우선순위 순, 하나씩 순서대로)

### M1 — 기준선과 규칙(`kolbi_core`) (Priority High)

첫 단계: base가 `a5f3e15`(CHAT-002 후속 병합 커밋)인지 확인하고, 그 뒤 `feat/SPEC-CHAT-002`가 더 바뀌었으면 다시 병합해 이 계획의 줄 번호를 확인한다(감사 S12, 계획 0.1.2에서 한 번 함). 기준선을 잰다: `cd app && flutter --suppress-analytics test`, `cd packages/kolbi_ui && flutter --suppress-analytics test`, `cd packages/kolbi_core && dart test`, `flutter analyze` 경고 수. `chat_layout.dart`·`chat_tokens.dart`와 시험(RED 먼저), 금액 판정 나누기(CHAT-002 금액 예시 표 그대로 통과). AC-005(규칙 부분)·AC-006(순서 규칙)·AC-018(규칙 부분)·AC-011(모델 부분).

### M2 — 부품(`kolbi_ui`) (Priority High)

`chat_chrome.dart`, `chat_text.dart`, 말풍선·`TranscriptView` 선택 인자, 새 시험. 칩 글자 대비를 재고(design §7) 기준 미만이면 그 자리에서 대체 색으로. 기존 `chat_widgets_test.dart`가 그대로 통과. AC-005·AC-007(부품 부분), AC-021(부품 지침).

### M3 — 화면 틀·스크롤·메뉴 (Priority High)

위 막대(한 줄 56, 좁은 꼴), 알약 입력 막대, 끝 단추, [+] 시트의 틀(항목 넷은 M5에서 채움, 부탁 예시·반복 알림 항목 없음)·메뉴 시트, `openConfirm`과 확인 카드 한 줄, 묶음·시각·시간 구분선·시작 요약 자리, 점 세 개, 길게 누르기·올림 메뉴와 [복사], 똑똑한 스크롤과 맨 아래 단추. 바뀌는 기존 시험 가운데 세 파일 다섯 곳(`chat_storage_test.dart` 둘, `chat_approval_test.dart` 하나, `chat_test.dart` 둘)을 이 마일스톤에서 고치고 전체 앱 회귀를 돌린다. 회귀 때 기록 안 단추를 `tapAndSettle`(`shell_support.dart:199-200`)·`tapNow`로 누르는 시험(`chat_call_test.dart`의 [전체 보기]·[접기] 등)을 본다: `tester.ensureVisible`(정렬 0)은 항목을 목록 맨 위, 곧 위 막대 밑으로 옮기지만 막대 바탕은 짧은 누름을 목록으로 넘기므로, 누름 점이 닫기·메뉴 단추 사각형(왼쪽·오른쪽 끝에서 `AppSpace.sm` + 48) 안에 들 때만 빗나간다. 빗나가는 시험이 있으면 그 시험을 고치지 않고 blocker로 보고한다(감사 2차 S2, R1). AC-001~AC-003, AC-005~AC-010.

### M4 — 업무 카드 (Priority High)

`ChatTaskActions`, 카드 생애, 카드 안 창, 승인 연결(양방향), 끝남·[다시 걸기]·결과 말풍선, 통화 끝 알림, 저장 안 함 확인. AC-011~AC-017, AC-020.

### M5 — 첨부와 연결 시트 (Priority High)

먼저 의존 셋을 더하고(`flutter pub add` 뒤 정확한 버전으로 고정, 각 README의 웹 지원·iOS·Android 설정 확인, `progress.md`에 기록. 이때 `file_picker`가 Android 12 이하에서 `READ_EXTERNAL_STORAGE` 없이 시스템 문서 선택기로 고르는지를 README와 그 버전의 Android 소스(고르기 전에 권한을 확인하는 경로가 있는지)로 확인해 매니페스트 꼴 A·B를 정하고 근거를 함께 적는다, 감사 2차 S6) 앱·`kolbi_ui`·`kolbi_core` 전체 시험이 그대로 통과하는지 본다. 그 다음 `chat_attachments.dart`(`kolbi_core`)와 시험(RED 먼저), `UserAttachment`·가리기·읽을 때 검사(`UserAttachment`를 더한 즉시 `chat_countdown_test.dart:110-115`에 한 갈래를 더하고 `flutter analyze`로 다른 나열 `switch`가 없는지 확인, 감사 M1), 첨부 타일·미리보기 줄, 고르기 포트·어댑터, 파일 저장소 포트·어댑터, `ChatHistory` 정리, [+] 시트의 첨부·연결 항목, 첨부 말풍선과 안내, 연결 시트, `Info.plist` 두 키, `architecture_test.dart` 시험 셋. Android 매니페스트의 빼는 줄 넷과 빌드 뒤 병합 매니페스트 확인(R12). 실제 기기(iOS·Android 한 대씩)와 웹 Chrome에서 사진·파일 하나씩 고르기와 카메라 사진 찍기를, Android 12 이하(API 32 이하) 에뮬레이터 하나에서 [파일] 고르기를 손으로 확인하고, 고른 뒤 보내지 않고 닫았을 때 앱 캐시·임시 폴더에 플러그인 사본이 남지 않는지(감사 S7), 웹에서 보낸 첨부가 같은 세션에서 보이는지(감사 S6) 보고 결과를 `progress.md`에 적는다(시험은 가짜만 씀). AC-004(첨부·연결 항목), AC-020(첨부 부분), AC-024, AC-025.

### M6 — 칩·넓은 화면·접근성·회귀 (Priority Medium)

칩 시트와 칩 접근성, 넓은 화면 배치, 읽는 순서, 고대비, 1456×839·390×844·360×640(글자 2배) 배치 단언과 지침, 전체 회귀와 경계 확인(`.create(`·`openTask` 시험, 서버 diff, 의존 diff가 셋뿐인지). AC-018, AC-019, AC-021~AC-023.

## D. 시험 계획

| # | 시험 | 파일 | AC |
|---|---|---|---|
| 1 | 표시 항목 예시 표 10줄 | `kolbi_core/test/chat_layout_test.dart` | AC-005, AC-006 |
| 2 | 업무 카드 모델(단계·지난 시간·통화 시간·결과 표지·결과 문장) | 같은 파일 | AC-011, AC-014, AC-016 |
| 3 | 칩 구간 다듬기, CHAT-002 금액 표 그대로 | `chat_entities_test.dart`, 기존 `chat_approval_rules_test.dart` | AC-018 |
| 4 | 새 부품: 위 막대 고대비/일반, 점·파형 동작 줄이기, 맨 아래 단추 이름, 대비 | `kolbi_ui/test/chat_chrome_test.dart` | AC-001, AC-007, AC-021 |
| 5 | 위 막대 키·알약 상태, 첫 화면 앱 막대 그대로 | `app/test/chat_design_test.dart` | AC-001 |
| 6 | 끝 단추 전환, 전화 단추 → 빈 확인 카드, 요청 0개, 보내는 중 거절 | 같은 파일 | AC-002, AC-003 |
| 7 | [+] 시트: 항목 넷(예시·반복 알림 없음), 첫 화면 예시 칩 그대로, 카운트다운 멈춤 | 같은 파일 | AC-004 |
| 8 | 묶음·시각·시간 구분선·시작 요약 자리 | 같은 파일 | AC-005, AC-006 |
| 9 | 점 세 개 키·이름·동작 줄이기 | 같은 파일 | AC-007 |
| 10 | 길게 누르기(행 빈 곳 포함)·올림 단추 메뉴, 복사, ⋮·⋯ 아이콘 없음 | 같은 파일 | AC-008 |
| 11 | 스크롤: 맨 아래 따라감, 위에 있을 때 그대로 + 새 메시지 N, 보낸 말·첨부만 보내기는 맨 아래, 통화 글 늘어남 | 같은 파일 | AC-009, AC-010 |
| 12 | 카드 생애·파형·지난 시간(흐르는 시계 + `tester.pump(Duration(seconds: 1))`) | `app/test/chat_task_card_test.dart` | AC-011, AC-012 |
| 13 | 승인 연결 양방향(키보드 초점 `chat-approval-focus`, 단호 알림 한 번, 화면 세 배 기록에서 화면 밖 카드로 이동). 말 승인: (a) 승인이 둘이면 [승인하러 가기] 뒤 1초·2.1초 `sendText('승인')` 모두 결정 0개 + `tooMany` 문구, (b) task-1 승인 만료로 대기열이 하나가 되면 누른 때부터 1초 → 결정 0개 + `tooSoon` 문구, 2.1초 → 결정 1개(task-2 승인) | 같은 파일 | AC-013 |
| 14 | 끝남·다시 걸기·결과 말풍선·결과 없는 실패 | 같은 파일 | AC-014~AC-016 |
| 15 | 통화 끝 알림 한 번, 열 때 끝난 업무는 없음 | 같은 파일 | AC-017 |
| 16 | 칩 시트, 번호 → 확인 카드, 복사 | `chat_design_test.dart` | AC-019 |
| 17 | 저장 값에 결과·칩·시각 없음 | `chat_task_card_test.dart` | AC-020 |
| 18 | 1456×839·390×844·360×640(×2) 배치·넘침·지침, 승인 카드가 있는 360×640(×2)의 위 막대 높이 예산·좁은 꼴, 같은 화면에 키보드 280이 열린 경우의 기록 영역 96 이상, 막대 글자 배율 1.3 이하, 막대 가운데 누름(기록으로 지나감)·길게 누르기(메뉴 없음), 미리보기 10개 | `chat_design_test.dart` | AC-021, AC-022 |
| 19 | 전체 회귀, 출입구 시험, diff | 명령 | AC-023 |
| 20 | 첨부 규칙 표(종류·한도·크기 글자·남길 파일·500MB 정리), `UserAttachment` 왕복·가리기 | `kolbi_core/test/chat_attachments_test.dart` | AC-020, AC-024 |
| 21 | 첨부 타일·미리보기 줄 지침, [빼기] 이름 | `kolbi_ui/test/chat_chrome_test.dart` | AC-021, AC-024 |
| 22 | [+] 시트 항목 넷·카메라 숨김, 고르기→미리보기→빼기→보내기, 첨부만 보내기, 글과 함께, 안내 문구, 접수·요청 0 | `app/test/chat_attachment_test.dart` | AC-004, AC-024 |
| 22a | 한도(10개·200MB·크기)·거절·취소, 임시 사본 버리기(보낸 것·뺀 것·너무 큰 것·닫을 때)와 `clearTemporaryFiles` 1회(진행 중인 복사가 끝난 뒤) | 같은 파일 | AC-024 |
| 22b | 지우기 길 하나씩: 메시지 하나, 날짜, 모두 지우기(0개), 보존 기간 31일, 다른 프로필 정리 — 각 길 뒤 파일 저장소가 가리키는 파일만 남김 | 같은 파일 | AC-020, AC-024 |
| 22c | 정리 경합: 복사 완료를 미룬 저장소에서 보내는 동안 다른 메시지 지우기 → 새 파일 남음, 500MB를 넘는 보내기 → 가장 새 첨부 항목 남고 오래된 것부터, 보내기 둘 사이의 지우기 → A·B 모두 남음, 줄의 실패 뒤에도 다음 일, 보내는 중 모두 지우기 → 말풍선 없고 파일 0개 | 같은 파일 | AC-024 |
| 22d | 웹 꼴 저장소(`persistent: false`): 같은 세션 말풍선 그림, 지운 메시지의 파일이 메모리에서도 사라짐, 새 저장소로 다시 그리면 "파일이 이 기기에 없어요" | 같은 파일 | AC-020, AC-024 |
| 23 | 연결 시트: 위치 줄 맨 위, 접힌 묶음 펼치기·접기와 일곱 줄 순서, 위치 상태 다섯 경우, `request()` 0회, [설정 열기], "준비 중" 줄 누름에 호출 없음 | 같은 파일 | AC-025 |
| 24 | 의존 경계 둘, `Info.plist` 두 키, 매니페스트의 권한 빼는 줄 셋(`tools:node="remove"`)과 `READ_EXTERNAL_STORAGE`의 정한 꼴(A 또는 B) | `app/test/architecture_test.dart` | AC-023 |
| 25 | `UserAttachment` 읽을 때 검사(`file` 꼴·`kind`·`size`), 500MB 정리의 보호·가장 새 첨부 항목(§11.4 13~17줄), 쓰는 쪽 확장자 다듬기(§11.4 18~20줄) | `kolbi_core/test/chat_attachments_test.dart` | AC-020, AC-024 |

모양 확인은 그림 비교가 아닌 배치 단언이다(OD-10 (A)): `tester.getRect`로 위 막대가 목록 위에 겹치는지, 입력 막대가 화면 아래에 붙는지, 자리와 입력 사이 틈, 말풍선 너비 상한, 맨 아래 단추가 열 오른쪽 끝인지, `tester.takeException()`이 `null`인지.

## E. 위험 요소

| # | 위험 | 대응 |
|---|---|---|
| R1 | 위 막대가 `Stack`에서 목록 뒤에 와도 `find.byType(Scrollable).first`가 목록이어야 함(`chat_test.dart:752-757`). 또 위 막대가 기록 위에 겹치므로 `tapAndSettle`·`tapNow`로 기록 안 단추를 누를 때 그 단추가 막대 밑에 있으면 누름이 막대로 감(감사 N1) | 목록을 `Stack`의 첫 자식으로, 위 막대에 스크롤 부품을 두지 않음. 막대에서 누름을 받는 것은 단추 둘뿐(Orb·알약은 `IgnorePointer`, 바탕은 길게 누르기만 받아 버리는 `translucent` 인식기라 짧은 누름·끌기는 목록으로). 목록 위쪽 여백은 `ensureVisible`로 옮긴 항목에는 효과가 없으므로 대응으로 쓰지 않는다. 길게 누르는 도우미 셋은 항목을 목록 가운데로 옮긴 뒤 누른다(AC-023 표). M3 끝 회귀에서 기록 안 단추를 누르는 시험의 누름 점이 단추 둘 사각형과 겹치지 않는지 확인하고, 겹치면 blocker로 보고(감사 2차 S2) |
| R2 | 반투명 흐림 위 글자의 `textContrastGuideline` 판정이 흔들림 | 알약은 불투명 바탕(`surfaceContainerHigh`)에 글자, 흐림은 막대 바탕에만. 고대비 경우도 시험 |
| R3 | 1초 시계·파형·점 반복 움직임이 `pumpAndSettle`/`settle`을 끝나지 않게 함 | 시계는 통화 중 + `connectedAt` 있을 때만. 반복 움직임은 `TickerMode`에 따라 멈추고, `chat_call_test.dart`·`chat_test.dart`·`chat_approval_test.dart`에는 `pumpAndSettle`이 없음(계획 단계 검색, 0건). 다른 시험 파일은 M4 시작 때 같은 검색으로 확인(`settle`은 고정 시간 펌프라 영향 없음, `app/test/support/shell_support.dart:193-197`) |
| R4 | 카드 안으로 통화 글을 옮기며 `find.descendant(of: chat-task-…, matching: find.text('통화 중'))`이 둘을 찾음 | 통화 글 줄에는 상태 글자가 없음(시험 줄은 "줄 N"). 카드 안 다른 글에 상태 글자를 쓰지 않음(design §4.2) |
| R5 | 스크롤 규칙 변경으로 "보낸 뒤 맨 아래" 시험과 기존 대기 카드 시험이 흔들림 | 사용자 말은 무조건 맨 아래, 그 밖은 직전 `_atBottom`. 처음 열 때 맨 아래(지금 그대로) |
| R6 | `ChatCardRegistry.taskStatus` 서명 변경이 다른 곳을 깸 | 이 빌더를 부르는 곳은 `assistant_screen.dart:802-803` 하나이고, `ChatCardRegistry(`·`ChatThread(`·`ChatInputArea(`를 직접 만드는 시험은 없음(계획 단계에서 `app/lib`·`app/test` 검색으로 확인, 만드는 곳은 `chat_cards.dart:217`, `assistant_screen.dart:796`, `:812`뿐) |
| R7 | 자유 글의 칩이 SRV-001 전에는 없음 | 소유자 원칙(2026-12-01)에 따른 선택. 기기 안 찾기가 없으므로 잘못된 칩(차량번호·연락처 뒷자리)도 없음. 구간 원천 하나만 바꾸면 되게 둠 |
| R8 | 결과 요약 말풍선이 매우 김 | 지금은 다 보임(엣지 케이스에 적음). 소유자 웹 검토에서 접기가 필요하면 후속 |
| R9 | 웹에서 `BackdropFilter` 비용 | 막대 높이만큼의 영역에만, 고대비면 없음. 소유자 웹 검토에서 확인 |
| R10 | CHAT-002 후속 커밋이 이 계획 뒤에 생김 | 0.1.2에서 `feat/SPEC-CHAT-002`의 `478303c`까지를 병합(`a5f3e15`)하고 줄 번호와 diff 기준을 그 커밋으로 다시 맞춤. 병합한 `6c1ba05`의 `closeWhileSending` 시험은 `assistant-close`를 누르므로 위 막대로 옮겨도 키가 같아 통과해야 하고, `_onApprovalDecided`는 이 계획이 고치지 않는 곳. 그 뒤 또 바뀌면 run M1 첫 단계에서 다시 병합 |
| R11 | 권한(iOS): 사진·카메라 문구가 없으면 앱이 멈추고, 거절 뒤에는 다시 묻지 않음 | `Info.plist` 두 키를 더하고 `architecture_test.dart`로 고정. 거절은 안내 문구로만 답함(설정 앱 열기 단추는 `permission_handler`가 비서 받아쓰기 폴더에만 있어 쓰지 않음) |
| R12 | 권한(Android): 플러그인이 병합 매니페스트에 `CAMERA`·`READ_EXTERNAL_STORAGE`·`READ_MEDIA_*`를 더할 수 있음. `CAMERA`가 선언되면 카메라 인텐트도 권한을 요구함 | 앱 매니페스트에 처음부터 `CAMERA`·`READ_MEDIA_IMAGES`·`READ_MEDIA_VIDEO`의 `tools:node="remove"` 세 줄을 두고, `READ_EXTERNAL_STORAGE`는 M5에서 고정한 `file_picker`를 확인해 꼴 A(빼기) 또는 꼴 B(`maxSdkVersion="32"`)로 정하며 시험이 정한 꼴을 고정(감사 S10, 2차 S6). M5에서 빌드 뒤 병합 매니페스트를 확인해 원문을 남기고, Android 12 이하 에뮬레이터에서 [파일]을 손으로 확인. 사진 선택기(Android 13+)는 권한이 필요 없음 |
| R13 | 웹 지원: 카메라는 브라우저마다 다르고, 파일 경로가 없으며, 앱 캐시 폴더가 없음 | 웹은 [카메라]를 숨김(`canUseCamera` 거짓), `file_picker`는 바이트로 받음, 파일은 세션 메모리만(다시 열면 "파일이 이 기기에 없어요"). 동영상 첫 장면 그림은 새 의존(웹 미지원 포함)이 더 필요해 하지 않고 재생 표시 타일로 둠 |
| R14 | 저장 공간: 동영상이 크고 기록은 최대 1,000개라 파일이 쌓임 | 동영상 100MB·파일 20MB·한 번 10개·한 번 합계 200MB, 그림은 2048·품질 85로 줄임, 합계 500MB를 넘으면 가장 새 첨부 항목을 빼고 오래된 파일부터 지움, 보존 기간(기본 30일)과 모든 지우기 길이 파일을 함께 지움, 플러그인 임시 사본도 지움 |
| R17 | 정리와 보내기의 경합: 복사 직후·기록 쓰기 전에 다른 길의 정리가 돌면 새 파일을 지울 수 있음(감사 S5) | 저장소가 복사·정리·보호 해제·모두 지우기를 한 줄로 세우고(실패는 삼키고 줄을 이음), 정리는 차례가 왔을 때 기록을 다시 읽으며(감사 2차 S3), 보내는 항목 ID를 보호 집합에 두고, 보내기 뒤 정리는 기록 쓰기가 끝난 뒤. 화면 닫기의 플러그인 임시 파일 정리는 줄이 빈 뒤(감사 2차 S5). 시험 §D 22a, 22c |
| R18 | 키보드가 열린 작은 화면에서 자리·입력이 기록 영역을 거의 다 차지해 위 막대가 잘림(감사 2차 S1) | 상한을 `min(0.85 × H, H − 96)`으로 좁혀 기록 영역 96을 지킴. H ≥ 640이면 0.85 × H와 같아 CHAT-001·002의 85% 시험(`chat_approval_test.dart:533-563`, `:1913` 근처 360×640 글자 2배)의 화면과 기대값이 그대로다. 상한이 320 미만이면 입력칸 최대 2줄. 위 막대 글자는 1.3배까지. AC-021 (7) 키보드 경우 |
| R15 | 개인 정보: 첨부 이름·그림에 개인 정보가 있을 수 있음 | 기록에는 이름(가리기·자르기)·크기·종류만, 파일은 앱만 읽는 캐시 폴더(백업 대상 아님), 서버·접수로 보내지 않음(시험으로 접수 문장·요청 수 확인). 운영체제의 캐시 비우기로 사라질 수 있음은 대가로 받아들임(OD-11) |
| R16 | 새 의존 추가가 기존 시험·분석을 흔듦(플러그인 등록, 웹 빌드) | M5 첫 단계에서 의존만 더하고 전체 회귀·`flutter analyze`·`flutter build web` 한 번. 위젯 시험 호스트에서는 어댑터가 플러그인을 부르지 않음 |

## F. 하네스·복잡도 지표

Tier L(새 16 + 고침 25 = 41개 파일, 세 층과 플랫폼 설정, UI 대부분 교체, 새 의존 셋). 하네스 `standard` 권장(서버 없음, 보안 경계 변경 없음). 저장은 스키마 1 안에서 종류 하나를 더하고 기기 파일을 새로 다루므로, run의 M5 끝에 저장·지우기 경로만 따로 검토(evaluator 한 번)를 권한다. 마일스톤 6개, 파일 10개 이상이라 run은 `manager-lead` 또는 마일스톤별 순차 위임이 맞다.

## G. sync-phase 문서 항목

- `spec.md` §6의 원칙 변경을 해당 SPEC·06 디자인 결정에 반영(CHAT-004 REQ-011·012의 ⋮, CHAT-001 REQ-022의 스크롤, 06 §3 사용자 말풍선 색).
- 에픽 개요 `.moai/specs/EPIC-KOLBI-APP/overview.md` §2 행과 §4.6 문단 갱신.
- SPEC-CHAT-003 요약 문서에 넘긴 것(떠 있는 알약 탭 모양, 쟁점·후속·일정, "다시 걸어")을 메모로.
- SPEC-CHAT-004 문서에 첨부 저장 종류와 파일 정리 규칙(OD-11)을 메모로.
- SPEC-SRV-002·SPEC-INTG-001 요약을 에픽 개요에 쓴다(이 계획 커밋에서 순서 메모만 먼저 둠). `docs/product/12_IMPLEMENTATION_PLAN.md` §2.8 "이번 범위 밖" 표의 "기기 캘린더, 지도 딥링크, 연락처 선택"과 Phase 2의 "메일·캘린더 OAuth"가 INTG-001·SCHED-001로 옮겨졌음을 적는다.
