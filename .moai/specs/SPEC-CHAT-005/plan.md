# SPEC-CHAT-005 구현 계획 (0.1.1)

검토 순서 안내: 바뀔 가능성이 큰 결정(열린 결정 OD-1~OD-10, 화면 틀과 입력 막대가 기존 키를 어떻게 지키는지, 업무 카드 생애와 CHAT-003의 경계, 바뀌는 기존 시험)을 앞에 두고, 칩 규칙·넓은 화면·접근성 같은 비교적 기계적인 작업을 뒤에 둔다. 줄 번호는 모두 `f5c997b` 기준이며 읽어서 확인했다(`research.md` R1, R8). OD는 2026-11-30에 모두 정했다(`spec.md` §5). 0.1.1에서 소유자가 바꾼 OD-3에 따라 첨부(§A.8)와 연결 시트(§A.9), 새 의존 셋, 마일스톤 M5를 더했다.

## A. 접근 방식

### A.0 순서를 이렇게 정한 이유

규칙(`kolbi_core` 순수 함수) → 부품(`kolbi_ui`) → 화면 틀과 스크롤·메뉴(기존 시험이 바뀌는 곳) → 업무 카드 → 첨부·연결 시트(새 의존과 플랫폼 설정) → 칩·넓은 화면·접근성·회귀 순이다. 첨부는 새 의존을 더하는 유일한 마일스톤이라 화면 틀이 굳은 뒤 따로 두어, 의존 추가가 앞 마일스톤의 회귀와 섞이지 않게 한다. 기존 시험을 바꾸는 일(메뉴·작업 줄)은 M3 한 곳에 모아, 그 마일스톤 끝에서 전체 회귀를 한 번 확인한다. 업무 카드(M4)는 CHAT-002의 통화 글·승인 시험이 가장 많이 걸리는 곳이라 틀이 안정된 뒤에 한다.

### A.1 화면 틀과 기존 키 (REQ-001, REQ-002, OD-2, OD-8)

- 대화 모드에서만 `Scaffold.appBar`를 비우고 `ChatThread` 안 `Stack`에 위 막대를 그린다. 닫기(`assistant-close`)·메뉴(`chat-menu`)·Orb(`assistant-orb`)·상태 칩(`assistant-status-chip`) 키를 위 막대로 옮겨 하나씩만 있게 한다. 첫 화면(음성·글)은 지금 앱 막대 그대로.
- `ChatThread`에 위 막대를 넘기는 인자 `topBar`(Widget)를 더한다. 목록 위쪽 여백은 위 막대 높이를 `LayoutBuilder`/`MediaQuery.paddingOf(context).top`으로 더한 값.
- 입력 막대는 `ChatInputArea` 이름과 입력칸·마이크·보내기 키를 그대로 두고 모양만 알약으로 바꾼다. Orb·상태 칩 인자(`statusLabel`, `orb`)는 위 막대로 옮기므로 `ChatInputArea`에서 뺀다(이 위젯을 직접 만드는 곳은 `assistant_screen.dart:801-842` 하나). 새 인자 `onPlus`, `onCall`(null이면 전화 단추 꺼짐).
- 끝 단추: `input.text.isNotEmpty || sending`이면 보내기, 아니면 전화. 보내기의 켜짐 조건(`_canSend`, 두 글자부터)은 그대로.
- 전화 단추와 칩의 [콜비에게 전화 부탁], [다시 걸기]는 대화 제어기의 새 함수 `openConfirm(PlanDraft draft)`(안에서 `show((id, at) => ConfirmPrompt(...))`, `null`이면 "지금은 다른 전화를 거는 중이에요"를 `say`)로 모은다. 사용자 말(`UserSaid`)은 남기지 않는다(누른 것이지 말한 것이 아님).

### A.2 말풍선·묶음·작업 줄 (REQ-005~REQ-007, OD-5)

- `kolbi_core`에 `chatThreadItems`(design §3.4)를 두고 `ChatThread`가 그 목록을 그린다. 하루 머리줄 키(`chat-day-…`)와 항목 키(`chat-entry-{ID}`)는 그대로.
- `KolbiChatBubble`에 선택 인자 `group`(alone/first/middle/last, 기본 alone), `time`(String?, 기본 null)을 더하고, 어두운 테마의 사용자 채움을 Periwinkle/Midnight로 바꾼다. 밝은 테마는 지금 값. 너비는 `LayoutBuilder` 기준 `min(maxWidth × 0.82, 560)`.
- `KolbiChatBubble.working`은 점 세 개(`KolbiTypingDots`)를 그리고 `text`를 화면 낭독기 이름으로 쓴다. 키 `chat-typing`은 `ChatThread`가 붙인다.
- `Summary.started`는 `ChatThread`가 비서 말풍선으로 그린다(`KolbiChatBubble.assistant(entry.text)`). 문구는 `Summary.text` 그대로.

### A.3 메뉴 (REQ-008)

- `ChatHistoryItem`: ⋮ `IconButton`을 없애고, `GestureDetector(onLongPress)` + `MouseRegion`/`Focus`로 올림·초점일 때만 ⋯ 작은 단추(키 `chat-entry-menu-{ID}`, 48)를 항목 오른쪽 위에 겹쳐 보인다. 메뉴 시트는 [복사](키 `chat-entry-copy`, 말풍선·요약만) + [이 메시지 지우기](키 `chat-entry-delete`). 업무 카드 항목은 [이 메시지 지우기]만(지우면 "업무는 업무 탭에 그대로 있어요", 지금 그대로).
- `ChatDayHeader`: ⋮을 없애고 같은 방식(길게 누르기·올림 단추 `chat-day-menu-{날}`).
- 사용자 동작에 "복사"를 더한다. 복사는 `Clipboard.setData` 뒤 `SnackBar("복사했어요")`.

### A.4 스크롤 (REQ-009, REQ-010)

- `_ChatThreadState`에 `_atBottom`(스크롤 알림으로 갱신), `_unread`. `didUpdateWidget`의 지금 조건(`chat_thread.dart:64-74`)을 design §5 규칙으로 바꾼다: 새 항목 중 마지막이 `UserSaid`면 무조건 맨 아래, 아니면 `_atBottom`일 때만. 내용 높이 변화는 `NotificationListener<ScrollMetricsNotification>`로 직전 `_atBottom`이면 맨 아래.
- 맨 아래 단추는 `KolbiJumpButton(count:)`, `Stack`의 오른쪽 아래(열 기준).

### A.5 업무 카드 (REQ-011~REQ-017, OD-4, OD-6)

- `kolbi_core`에 `chatTaskCardOf(task, now)`(design §4.1). 카드는 이 모델만 읽는다.
- `ChatTaskStatusCard`: 머리줄(아이콘 칸, 제목, 번호, `StatusChip`, 통화 중 파형·지난 시간), 단계 한 줄(준비 중), 결과 줄(끝남), 카드 안 통화 글 창(`ChatCallTranscript`를 카드 `Card` 안으로 옮김 — 키 `chat-live-{ID}`는 그대로이지만 이제 `chat-task-{ID}`의 자손), 단추 줄([전체 보기]·[통화 끊기] / [승인하러 가기] / [다시 걸기]·[자세히 보기]). 카드 아래 결과 말풍선.
- 1초 시계는 `live`이고 `connectedAt`이 있을 때만 `Timer.periodic`, 아니면 없음(시험의 `pumpAndSettle`이 끝나지 않는 일을 막음 — 기존 시험이 통화 중 카드에서 `settle`을 쓰는지 M4 시작 때 확인하고, 쓰면 시계를 `TickerMode`/`AnimationController` 기반으로 바꿈, 위험 표 R3).
- 등록부 `ChatCardRegistry.taskStatus`의 서명을 `(context, entry, ChatTaskActions actions)`로 넓히고, `ChatTaskActions`는 셸이 만든다: `redial(PlanDraft)`(대화 제어기 `openConfirm`), `goToApproval(taskId, approvalId)`(초점 + 강조), `onToken(ChatToken)`(칩 시트), `isChatApproval(taskId)`(대화 승인 대기열에 있는지), `onHungUp`(지금 것).
- 승인 카드 머리줄 누름: `ChatApprovalCard`에 선택 인자 `onShowTask`(기본 null이면 지금과 같음). 셸이 업무 카드의 `GlobalKey`를 찾아 `ensureVisible`. 업무 카드 위치는 `ChatThread`가 `chat-task-{ID}` 항목마다 `GlobalObjectKey(taskId)`로 기억한다.
- 통화 끝 알림: `_AssistantScreenState`가 `callsControllerProvider`를 듣고, 대화 업무(`ChatTaskStatus` 항목의 업무 ID) 가운데 이전 스냅숏에서 `live`이던 것이 끝나면 한 번 알림. 처음 열 때 이미 끝난 업무 ID는 미리 넣는다.

### A.6 칩 (REQ-018, REQ-019, OD-7)

- `kolbi_core`의 `chatTokensFor`(design §6). 금액은 `approvalAmountFor`의 단일 금액 판정을 조각 단위로 돌려 쓰도록 내부 함수를 나눈다(공개 함수 `approvalAmountFor`의 결과는 그대로, CHAT-002 예시 표 26줄 그대로 통과).
- `KolbiLinkedText(text, tokens, onTap)`. 비서 말풍선·결과 말풍선·카드 안 통화 글(`TranscriptView(lineBuilder:)`)에 쓴다. 사용자 말풍선과 가운데 요약에는 쓰지 않는다.
- 칩 시트는 비서 기능의 새 파일 `chat_menus.dart`(항목 메뉴·[+] 시트·메뉴 알약 시트·칩 시트·연결 시트를 한 곳에).

### A.7 넓은 화면·접근성 (REQ-021, REQ-022)

- 넓은 화면은 `ResponsiveBody` 그대로 + 말풍선 상한 560 + 위 막대 전체 너비.
- 읽는 순서는 `Semantics(sortKey:)`. 고대비면 흐림 없음.

### A.8 첨부 (REQ-004, REQ-020, REQ-024, OD-3, OD-11)

- **의존**: `image_picker`(사진·동영상·카메라), `file_picker`(파일), `path_provider`(앱 캐시 폴더, 지금 간접 의존 2.1.6 → 직접 의존). M5 시작 때 `flutter pub add`로 그날의 안정판을 확인하고, 각 패키지의 웹 지원·플랫폼 설정 안내(README)를 다시 읽은 뒤 정확한 버전으로 고정한다(이 저장소는 `url_launcher: 6.3.3`처럼 정확히 고정한 예가 있음). 이 계획 단계에서는 `pubspec.yaml`을 바꾸지 않는다. 고정한 버전과 읽은 README 내용은 `progress.md`에 적는다.
- **경계**: `image_picker`·`file_picker`는 `app/lib/features/assistant/attachments/` 한 폴더에서만, `path_provider`는 `app/lib/core/chat/attachment_files.dart` 한 파일에서만 가져온다. `architecture_test.dart`에 위치·장소 패키지 시험과 같은 꼴로 두 시험을 더한다.
- **고르기 포트**: `AttachmentPicker`(`pickMedia()`, `takePhotoOrVideo()`, `pickFiles()`, `bool get canUseCamera`) → `PickedAttachment{kind, name, size, mime, bytes 또는 경로}` 목록 또는 실패(거절·취소·너무 큼). 플랫폼 어댑터는 `PlatformLocationReader`처럼 쓸 수 없는 곳에서 플러그인을 부르지 않는다. 그림은 `maxWidth/maxHeight: 2048`, `imageQuality: 85`. 웹에서 `canUseCamera`는 거짓이고(시트에서 [카메라]를 숨김), `file_picker`는 `withData: true`로 바이트를 받는다. 시험은 가짜 고르기만 쓴다.
- **파일 저장소 포트**: `AttachmentFileStore`(`save(entryId, picked) → fileNames`, `exists(name)`, `open(name)`, `sweep(referenced, cap)`, `clearAll()`), `attachmentFileStoreProvider`. iOS·Android 어댑터는 `getApplicationCacheDirectory()/chat_attachments/{항목 ID}-{순번}.{확장자}`에 복사한다(앱만 읽음, iCloud·Android 자동 백업 대상 아님). 웹·데스크톱·위젯 시험 호스트는 메모리 어댑터(세션 동안만, 다시 열면 없음). 모든 플러그인 호출은 실패를 삼키고 "파일이 이 기기에 없어요" 상태로 내려간다.
- **기록 항목**: `kolbi_core`에 `UserAttachment`(kind `userAttachment`, 스키마 1, payload `{items: [{kind, name, size, mime, file}]}`, `file`은 웹이면 `null`). `sanitizeForStorage`가 이름에 기존 가리기·자르기를 그대로 건다. 읽는 쪽은 모르는 종류를 건너뛰므로(`packages/kolbi_core/lib/src/chat/conversation_store.dart:113`, `:139-142`) 같은 스키마 안에서 더해도 기존 레코드 읽기가 깨지지 않는다.
- **보내기**: `_AssistantScreenState`가 고른 첨부 목록(화면 상태, 최대 10개)을 들고 입력 막대 미리보기 줄에 넘긴다. 보내기를 누르면 대화 제어기의 새 함수 `addAttachments(picked)`가 항목 ID를 만들고 → 파일 저장소 `save` → `UserAttachment`를 `_store.add` → 파일 정리 순으로 한다. 글이 함께 있으면 그 뒤 지금의 `_submit` 흐름을 그대로 탄다(첨부는 접수 문장에 넣지 않음).
- **지우기**: 앱 코어 `ChatHistory`(`app/lib/core/chat/conversation_store.dart:46-84`)의 `remove`·`purge`·`start` 뒤와 대화 제어기의 첨부 `add` 뒤에 `sweep(지금 기록이 가리키는 파일 이름, 500MB)`을 부르고, `clearAll`은 폴더 전체를 지운다. 새 버전 레코드가 숨겨져 있으면(`hiddenNewerRecord`) 가리키는 파일을 알 수 없으므로 `clearAll` 밖의 정리는 건너뛴다. 설정의 "대화 모두 지우기"(`settings_screen.dart:246`)는 이미 `ChatHistory.clearAll`을 지나므로 고치지 않는다.
- **말풍선**: `ChatThread`가 `UserAttachment`를 오른쪽 첨부 말풍선(`KolbiAttachmentTile` 묶음)으로 그리고 아래에 안내 한 줄을 둔다. 그림은 파일에서 `cacheWidth: 240`으로, 동영상은 재생 표시 타일(첫 장면 그림은 새 의존이 더 필요해 하지 않음, R13), 파일은 아이콘·이름·크기. 누르면 지금은 아무것도 열지 않는다(열기·공유는 SRV-002 또는 후속). 길게 누르면 [이 메시지 지우기]만(복사할 글이 없음).

### A.9 연결 시트 (REQ-025, OD-3)

- [+] 시트의 [앱·서비스 연결]이 `chat_menus.dart`의 연결 시트를 연다. 줄 여덟은 고정 목록(이름, 묶음, 아이콘, 상태)이다: 기기 `contacts`·`calendar`·`mail`·`location`·`maps`, Google `google-calendar`·`gmail`·`google-maps`.
- 위치 줄만 실제 상태다. 셸의 `locationReaderProvider`(`app/lib/shell/place_search.dart:16-18`)의 `access()`를 시트가 열릴 때 한 번 읽는다(`request()`는 부르지 않음, 장소 찾기의 목적 안내 → 운영체제 창 흐름을 지킴). 비서 기능은 이미 셸을 가져오므로 기능끼리 가져오기가 생기지 않는다.
- 나머지 일곱 줄은 꺼진 줄(`enabled: false`, 오른쪽 "준비 중")이고, 화면 낭독기 이름은 "{이름}, 준비 중"이다. 눌러도 아무 호출이 없다.
- 새 권한·새 패키지 없음. 연결 시트는 저장하지 않는다.

## B. 변경 파일 (`f5c997b` 기준으로 확인)

0.1.0의 합계 "24개(새 9 + 고침 15)"는 새 파일을 하나 덜 센 것이었다(실제 새 10 + 고침 15 = 25). 0.1.1은 첨부·연결로 13개를 더해 38개다.

### B.1 `kolbi_core` (10)

| 파일 | 새/고침 | 무엇 |
|---|---|---|
| `packages/kolbi_core/lib/src/chat/chat_layout.dart` | 새 | `chatThreadItems`, `ChatThreadItem` 종류, `chatTaskCardOf`, `ChatTaskCard` |
| `packages/kolbi_core/lib/src/chat/chat_tokens.dart` | 새 | `chatTokensFor`, `ChatToken`, `ChatTokenKind` |
| `packages/kolbi_core/lib/src/chat/chat_attachments.dart` | 새 | `ChatAttachment`, `AttachmentKind`, 종류 판정, 크기 한도, 크기 글자("3.4MB"), 남길 파일·지울 파일 계산(500MB, 오래된 것부터) |
| `packages/kolbi_core/lib/src/chat/chat_entries.dart` | 고침 | 저장 종류 `UserAttachment`(kind `userAttachment`, 스키마 1)와 읽기 |
| `packages/kolbi_core/lib/src/chat/chat_retention.dart` | 고침 | `sanitizeForStorage`의 `UserAttachment` 경우(이름 가리기·자르기) |
| `packages/kolbi_core/lib/src/chat/chat_approval.dart` | 고침 | 금액 판정 내부를 조각 단위로 나눔(공개 동작 그대로) |
| `packages/kolbi_core/lib/kolbi_core.dart` | 고침 | 내보내기 셋 |
| `packages/kolbi_core/test/chat_layout_test.dart` | 새 | design §3.4 표 10줄, §4.1 모델 표 |
| `packages/kolbi_core/test/chat_tokens_test.dart` | 새 | design §6.2 표 13줄 |
| `packages/kolbi_core/test/chat_attachments_test.dart` | 새 | design §11.4 표, `UserAttachment` 왕복·가리기, 모르는 종류 건너뛰기 그대로 |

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

### B.6 앱 — 통화 기능 (3)

| 파일 | 무엇 |
|---|---|
| `app/lib/features/calls/presentation/chat/task_status_card.dart` | 카드 생애, 결과 말풍선, `ChatTaskActions` 받기 |
| `app/lib/features/calls/presentation/chat/chat_call_transcript.dart` | 카드 안 창(바탕·위쪽 흐림·`lineBuilder`), 규칙 그대로 |
| `app/lib/features/calls/presentation/chat/chat_approval_card.dart` | 머리줄 누름(`onShowTask`), 강조 받기 |

### B.7 플랫폼·의존 (3)

| 파일 | 무엇 |
|---|---|
| `app/pubspec.yaml` | `image_picker`, `file_picker`, `path_provider`를 정확한 버전으로(M5에서 고정) |
| `pubspec.lock`(작업 공간 뿌리) | 위 의존과 그 플랫폼 패키지 |
| `app/ios/Runner/Info.plist` | `NSPhotoLibraryUsageDescription` "대화에 사진·동영상을 붙일 때만 써요. 붙인 파일은 이 기기에만 남아요.", `NSCameraUsageDescription` "대화에 붙일 사진·동영상을 찍을 때만 써요." (동영상 녹음에 필요한 `NSMicrophoneUsageDescription`은 이미 있음) |

`app/android/app/src/main/AndroidManifest.xml`은 고치지 않는 계획이다(사진 선택기·문서 선택기·카메라 인텐트는 권한이 필요 없음). M5에서 병합된 매니페스트(`build/app/intermediates/merged_manifest`)에 플러그인이 `CAMERA`·`READ_EXTERNAL_STORAGE`·`READ_MEDIA_*`를 더하는지 확인하고, 더하면 `tools:node="remove"`로 빼는 줄을 이 표에 더한다(R12). iOS 플러그인이 Swift 패키지로 들어와 `app/ios/Runner.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`·`app/ios/Runner.xcworkspace/xcshareddata/swiftpm/Package.resolved`가 바뀌면 함께 커밋하고 이 표에 더한다.

### B.8 앱 시험 (7)

| 파일 | 새/고침 | 무엇 |
|---|---|---|
| `app/test/chat_design_test.dart` | 새 | 위 막대·입력 막대·묶음·스크롤·메뉴·칩·넓은 화면·배치 단언(1456×839, 390×844, 360×640 글자 2배)·지침 |
| `app/test/chat_task_card_test.dart` | 새 | 카드 생애·지난 시간·승인 연결·끝남·다시 걸기·결과 말풍선·통화 끝 알림·저장 안 함 |
| `app/test/chat_attachment_test.dart` | 새 | [+] 시트, 고르기·미리보기·빼기·보내기, 첨부 말풍선과 안내, 저장 값, 지우기 길마다 파일 정리, 한도·거절, 카메라 숨김, 연결 시트(가짜 위치 포트) |
| `app/test/chat_storage_test.dart` | 고침 | 도우미 둘(`:319-327`) |
| `app/test/chat_approval_test.dart` | 고침 | `:788-791` 한 곳 |
| `app/test/chat_test.dart` | 고침 | `:277`, `:286` |
| `app/test/architecture_test.dart` | 고침 | 시험 둘 더함(고르기 패키지는 `features/assistant/attachments/`에만, `path_provider`는 `core/chat/attachment_files.dart`에만), 플랫폼 문구 시험 하나 더함(`Info.plist` 두 키, 매니페스트에 `CAMERA`·`READ_MEDIA_` 없음). 기존 시험은 고치지 않음 |

합계: 새 16개, 고친 22개, 모두 38개(+ 이 SPEC 문서). 서버·`package.json`·`packages/*/pubspec.yaml` 변경 없음.

### B.9 손대지 않는 것 (PRESERVE)

- `server/` 전부, `packages/kolbi_core/pubspec.yaml`, `packages/kolbi_ui/pubspec.yaml`, 작업 공간 뿌리 `pubspec.yaml`.
- `app/android/app/src/main/AndroidManifest.xml`(R12의 확인 결과로만 고침).
- `app/lib/features/calls/presentation/chat/chat_call_start.dart`(하나뿐인 출입구), `confirm_card.dart`, `countdown_card.dart`, `place_candidates_card.dart`.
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

기준선을 잰다: `cd app && flutter --suppress-analytics test`, `cd packages/kolbi_ui && flutter --suppress-analytics test`, `cd packages/kolbi_core && dart test`, `flutter analyze` 경고 수. `chat_layout.dart`·`chat_tokens.dart`와 시험(RED 먼저), 금액 판정 나누기(CHAT-002 금액 예시 표 그대로 통과). AC-005(규칙 부분)·AC-006(순서 규칙)·AC-018(규칙 부분)·AC-011(모델 부분).

### M2 — 부품(`kolbi_ui`) (Priority High)

`chat_chrome.dart`, `chat_text.dart`, 말풍선·`TranscriptView` 선택 인자, 새 시험. 칩 글자 대비를 재고(design §7) 기준 미만이면 그 자리에서 대체 색으로. 기존 `chat_widgets_test.dart`가 그대로 통과. AC-005·AC-007(부품 부분), AC-021(부품 지침).

### M3 — 화면 틀·스크롤·메뉴 (Priority High)

위 막대, 알약 입력 막대, 끝 단추, [+] 시트(부탁 도우미 두 항목까지, 첨부·연결 항목은 M5)·메뉴 시트, `openConfirm`, 묶음·시각·시간 구분선·시작 요약 자리, 점 세 개, 길게 누르기·올림 메뉴와 [복사], 똑똑한 스크롤과 맨 아래 단추. 바뀌는 기존 시험 넷을 이 마일스톤에서 고치고 전체 앱 회귀를 돌린다. AC-001~AC-003, AC-004(부탁 도우미 부분), AC-005~AC-010.

### M4 — 업무 카드 (Priority High)

`ChatTaskActions`, 카드 생애, 카드 안 창, 승인 연결(양방향), 끝남·[다시 걸기]·결과 말풍선, 통화 끝 알림, 저장 안 함 확인. AC-011~AC-017, AC-020.

### M5 — 첨부와 연결 시트 (Priority High)

먼저 의존 셋을 더하고(`flutter pub add` 뒤 정확한 버전으로 고정, 각 README의 웹 지원·iOS·Android 설정 확인, `progress.md`에 기록) 앱·`kolbi_ui`·`kolbi_core` 전체 시험이 그대로 통과하는지 본다. 그 다음 `chat_attachments.dart`(`kolbi_core`)와 시험(RED 먼저), `UserAttachment`·가리기, 첨부 타일·미리보기 줄, 고르기 포트·어댑터, 파일 저장소 포트·어댑터, `ChatHistory` 정리, [+] 시트의 첨부·연결 항목, 첨부 말풍선과 안내, 연결 시트, `Info.plist` 두 키, `architecture_test.dart` 시험 셋. 병합된 Android 매니페스트의 권한 확인(R12). 실제 기기(iOS·Android 한 대씩)와 웹 Chrome에서 사진·파일 하나씩 고르기를 손으로 확인하고 결과를 `progress.md`에 적는다(시험은 가짜만 씀). AC-004(첨부·연결 항목), AC-020(첨부 부분), AC-024, AC-025.

### M6 — 칩·넓은 화면·접근성·회귀 (Priority Medium)

칩 시트와 칩 접근성, 넓은 화면 배치, 읽는 순서, 고대비, 1456×839·390×844·360×640(글자 2배) 배치 단언과 지침, 전체 회귀와 경계 확인(`.create(`·`openTask` 시험, 서버 diff, 의존 diff가 셋뿐인지). AC-018, AC-019, AC-021~AC-023.

## D. 시험 계획

| # | 시험 | 파일 | AC |
|---|---|---|---|
| 1 | 표시 항목 예시 표 10줄 | `kolbi_core/test/chat_layout_test.dart` | AC-005, AC-006 |
| 2 | 업무 카드 모델(단계·지난 시간·통화 시간·결과 표지·결과 문장) | 같은 파일 | AC-011, AC-014, AC-016 |
| 3 | 칩 찾기 예시 표 13줄, CHAT-002 금액 표 그대로 | `chat_tokens_test.dart`, 기존 `chat_approval_rules_test.dart` | AC-018 |
| 4 | 새 부품: 위 막대 고대비/일반, 점·파형 동작 줄이기, 맨 아래 단추 이름, 대비 | `kolbi_ui/test/chat_chrome_test.dart` | AC-001, AC-007, AC-021 |
| 5 | 위 막대 키·알약 상태, 첫 화면 앱 막대 그대로 | `app/test/chat_design_test.dart` | AC-001 |
| 6 | 끝 단추 전환, 전화 단추 → 빈 확인 카드, 요청 0개, 보내는 중 거절 | 같은 파일 | AC-002, AC-003 |
| 7 | [+] 시트: 예시는 입력칸에만, 반복 알림 시트 열림, 카운트다운 멈춤 | 같은 파일 | AC-004 |
| 8 | 묶음·시각·시간 구분선·시작 요약 자리 | 같은 파일 | AC-005, AC-006 |
| 9 | 점 세 개 키·이름·동작 줄이기 | 같은 파일 | AC-007 |
| 10 | 길게 누르기·올림 단추 메뉴, 복사, ⋮ 없음 | 같은 파일 | AC-008 |
| 11 | 스크롤: 맨 아래 따라감, 위에 있을 때 그대로 + 새 메시지 N, 보낸 말은 맨 아래, 통화 글 늘어남 | 같은 파일 | AC-009, AC-010 |
| 12 | 카드 생애·파형·지난 시간(`tester.pump(Duration(seconds: 1))`) | `app/test/chat_task_card_test.dart` | AC-011, AC-012 |
| 13 | 승인 연결 양방향 | 같은 파일 | AC-013 |
| 14 | 끝남·다시 걸기·결과 말풍선·결과 없는 실패 | 같은 파일 | AC-014~AC-016 |
| 15 | 통화 끝 알림 한 번, 열 때 끝난 업무는 없음 | 같은 파일 | AC-017 |
| 16 | 칩 시트, 번호 → 확인 카드, 복사 | `chat_design_test.dart` | AC-019 |
| 17 | 저장 값에 결과·칩·시각 없음 | `chat_task_card_test.dart` | AC-020 |
| 18 | 1456×839·390×844·360×640(×2) 배치·넘침·지침 | `chat_design_test.dart` | AC-021, AC-022 |
| 19 | 전체 회귀, 출입구 시험, diff | 명령 | AC-023 |
| 20 | 첨부 규칙 표(종류·한도·크기 글자·남길 파일·500MB 정리), `UserAttachment` 왕복·가리기 | `kolbi_core/test/chat_attachments_test.dart` | AC-020, AC-024 |
| 21 | 첨부 타일·미리보기 줄 지침, [빼기] 이름 | `kolbi_ui/test/chat_chrome_test.dart` | AC-021, AC-024 |
| 22 | [+] 시트 항목·카메라 숨김, 고르기→미리보기→빼기→보내기, 첨부만 보내기, 글과 함께, 안내 문구, 접수·요청 0, 한도·거절·취소, 지우기 길마다 파일 정리, 파일 없는 말풍선 | `app/test/chat_attachment_test.dart` | AC-004, AC-020, AC-024 |
| 23 | 연결 시트 여덟 줄·묶음, 위치 상태 다섯 경우, `request()` 0회, [설정 열기], "준비 중" 줄 누름에 호출 없음 | 같은 파일 | AC-025 |
| 24 | 의존 경계 둘, `Info.plist` 두 키, 매니페스트 권한 없음 | `app/test/architecture_test.dart` | AC-023 |

모양 확인은 그림 비교가 아닌 배치 단언이다(OD-10 (A)): `tester.getRect`로 위 막대가 목록 위에 겹치는지, 입력 막대가 화면 아래에 붙는지, 자리와 입력 사이 틈, 말풍선 너비 상한, 맨 아래 단추가 열 오른쪽 끝인지, `tester.takeException()`이 `null`인지.

## E. 위험 요소

| # | 위험 | 대응 |
|---|---|---|
| R1 | 위 막대가 `Stack`에서 목록 뒤에 와도 `find.byType(Scrollable).first`가 목록이어야 함(`chat_test.dart:752-757`) | 목록을 `Stack`의 첫 자식으로, 위 막대에 스크롤 부품을 두지 않음 |
| R2 | 반투명 흐림 위 글자의 `textContrastGuideline` 판정이 흔들림 | 알약은 불투명 바탕(`surfaceContainerHigh`)에 글자, 흐림은 막대 바탕에만. 고대비 경우도 시험 |
| R3 | 1초 시계·파형·점 반복 움직임이 `pumpAndSettle`/`settle`을 끝나지 않게 함 | 시계는 통화 중 + `connectedAt` 있을 때만. 반복 움직임은 `TickerMode`에 따라 멈추고, `chat_call_test.dart`·`chat_test.dart`·`chat_approval_test.dart`에는 `pumpAndSettle`이 없음(계획 단계 검색, 0건). 다른 시험 파일은 M4 시작 때 같은 검색으로 확인(`settle`은 고정 시간 펌프라 영향 없음, `app/test/support/shell_support.dart:193-197`) |
| R4 | 카드 안으로 통화 글을 옮기며 `find.descendant(of: chat-task-…, matching: find.text('통화 중'))`이 둘을 찾음 | 통화 글 줄에는 상태 글자가 없음(시험 줄은 "줄 N"). 카드 안 다른 글에 상태 글자를 쓰지 않음(design §4.2) |
| R5 | 스크롤 규칙 변경으로 "보낸 뒤 맨 아래" 시험과 기존 대기 카드 시험이 흔들림 | 사용자 말은 무조건 맨 아래, 그 밖은 직전 `_atBottom`. 처음 열 때 맨 아래(지금 그대로) |
| R6 | `ChatCardRegistry.taskStatus` 서명 변경이 다른 곳을 깸 | 이 빌더를 부르는 곳은 `assistant_screen.dart:791-792` 하나이고, `ChatCardRegistry(`·`ChatThread(`·`ChatInputArea(`를 직접 만드는 시험은 없음(계획 단계에서 `app/lib`·`app/test` 검색으로 확인, 만드는 곳은 `chat_cards.dart:217`, `assistant_screen.dart:785`, `:801`뿐) |
| R7 | 칩 찾기의 잘못된 번호(차량번호·연락처 뒷자리) | 규칙을 좁게(design §6.1), 예시 표에 아닌 꼴을 고정 |
| R8 | 결과 요약 말풍선이 매우 김 | 지금은 다 보임(엣지 케이스에 적음). 소유자 웹 검토에서 접기가 필요하면 후속 |
| R9 | 웹에서 `BackdropFilter` 비용 | 막대 높이만큼의 영역에만, 고대비면 없음. 소유자 웹 검토에서 확인 |
| R10 | CHAT-002가 sync 감사 중이라 그 브랜치가 더 바뀔 수 있음 | run 시작 전에 `feat/SPEC-CHAT-002`(또는 병합된 `main`)와의 차이를 보고 base를 다시 맞춤. 그 사이 바뀐 줄 번호는 run M1에서 다시 확인 |
| R11 | 권한(iOS): 사진·카메라 문구가 없으면 앱이 멈추고, 거절 뒤에는 다시 묻지 않음 | `Info.plist` 두 키를 더하고 `architecture_test.dart`로 고정. 거절은 안내 문구로만 답함(설정 앱 열기 단추는 `permission_handler`가 비서 받아쓰기 폴더에만 있어 쓰지 않음) |
| R12 | 권한(Android): 플러그인이 병합 매니페스트에 `CAMERA`·`READ_EXTERNAL_STORAGE`·`READ_MEDIA_*`를 더할 수 있음. `CAMERA`가 선언되면 카메라 인텐트도 권한을 요구함 | M5에서 병합 매니페스트를 확인, 더해지면 `tools:node="remove"`로 빼고 시험으로 고정. 사진 선택기(Android 13+)·문서 선택기는 권한이 필요 없음 |
| R13 | 웹 지원: 카메라는 브라우저마다 다르고, 파일 경로가 없으며, 앱 캐시 폴더가 없음 | 웹은 [카메라]를 숨김(`canUseCamera` 거짓), `file_picker`는 바이트로 받음, 파일은 세션 메모리만(다시 열면 "파일이 이 기기에 없어요"). 동영상 첫 장면 그림은 새 의존(웹 미지원 포함)이 더 필요해 하지 않고 재생 표시 타일로 둠 |
| R14 | 저장 공간: 동영상이 크고 기록은 최대 1,000개라 파일이 쌓임 | 동영상 100MB·파일 20MB·한 번 10개, 그림은 2048·품질 85로 줄임, 합계 500MB를 넘으면 오래된 파일부터 지움, 보존 기간(기본 30일)과 모든 지우기 길이 파일을 함께 지움 |
| R15 | 개인 정보: 첨부 이름·그림에 개인 정보가 있을 수 있음 | 기록에는 이름(가리기·자르기)·크기·종류만, 파일은 앱만 읽는 캐시 폴더(백업 대상 아님), 서버·접수로 보내지 않음(시험으로 접수 문장·요청 수 확인). 운영체제의 캐시 비우기로 사라질 수 있음은 대가로 받아들임(OD-11) |
| R16 | 새 의존 추가가 기존 시험·분석을 흔듦(플러그인 등록, 웹 빌드) | M5 첫 단계에서 의존만 더하고 전체 회귀·`flutter analyze`·`flutter build web` 한 번. 위젯 시험 호스트에서는 어댑터가 플러그인을 부르지 않음 |

## F. 하네스·복잡도 지표

Tier L(새 16 + 고침 22 = 38개 파일, 세 층과 플랫폼 설정, UI 대부분 교체, 새 의존 셋). 하네스 `standard` 권장(서버 없음, 보안 경계 변경 없음). 저장은 스키마 1 안에서 종류 하나를 더하고 기기 파일을 새로 다루므로, run의 M5 끝에 저장·지우기 경로만 따로 검토(evaluator 한 번)를 권한다. 마일스톤 6개, 파일 10개 이상이라 run은 `manager-lead` 또는 마일스톤별 순차 위임이 맞다.

## G. sync-phase 문서 항목

- `spec.md` §6의 원칙 변경을 해당 SPEC·06 디자인 결정에 반영(CHAT-004 REQ-011·012의 ⋮, CHAT-001 REQ-022의 스크롤, 06 §3 사용자 말풍선 색).
- 에픽 개요 `.moai/specs/EPIC-KOLBI-APP/overview.md` §2 행과 §4.6 문단 갱신.
- SPEC-CHAT-003 요약 문서에 넘긴 것(떠 있는 알약 탭 모양, 쟁점·후속·일정, "다시 걸어")을 메모로.
- SPEC-CHAT-004 문서에 첨부 저장 종류와 파일 정리 규칙(OD-11)을 메모로.
- SPEC-SRV-002·SPEC-INTG-001 요약을 에픽 개요에 쓴다(이 계획 커밋에서 순서 메모만 먼저 둠). `docs/product/12_IMPLEMENTATION_PLAN.md` §2.8 "이번 범위 밖" 표의 "기기 캘린더, 지도 딥링크, 연락처 선택"과 Phase 2의 "메일·캘린더 OAuth"가 INTG-001·SCHED-001로 옮겨졌음을 적는다.
