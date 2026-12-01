# SPEC-CHAT-005 조사 (0.1.3)

줄 번호는 모두 병합 커밋 `a5f3e15`(`feat/SPEC-CHAT-005`에 `feat/SPEC-CHAT-002` 후속 `6c1ba05`·`d80b255`·`478303c`를 병합한 커밋) 작업 트리 `wt-chat-005`에서 직접 읽어 맞췄다. 시험은 돌리지 않았다(읽기로 판정). 0.1.1에서 첨부·연결 시트를 위한 조사(R8)를 더했다. 0.1.2에서 병합으로 밀린 줄(`assistant_screen.dart`의 240행 뒤 6~11줄, `chat_approval_test.dart`의 659행 뒤 90줄)을 다시 읽어 고쳤다. 처음 조사의 기준은 `f5c997b`였다.

## R1. 지금의 대화 화면(코드 사실)

| 무엇 | 위치 | 사실 |
|---|---|---|
| 비서 화면 틀 | `app/lib/features/assistant/assistant_screen.dart:682-725` | 몰입형 어두운 테마(`KolbiTheme.immersive()`), `Scaffold` + `AppBar`(닫기 `assistant-close`, 제목 "AI 비서", 대화가 있으면 ⋮ `chat-menu`). 대화 모드 판정은 `!chat.isEmpty || queue.isNotEmpty`(`:692`) |
| 상태 칩 문구 | `assistant_screen.dart:730-736` | 듣는 중·처리 중·보내는 중에만 문구, 기다리는 중에는 `null`(CHAT-002 웹 검토 2026-11-30) |
| 해석 중 문장 | `assistant_screen.dart:93`, `chat_entries.dart:233-237` | 두 번째 문장은 "부탁을 살펴보고 있어요. 끝나면 다시 말씀해 주세요"를 비서 말로, 작업 줄 자체는 "부탁을 살펴보고 있어요" |
| 대화 배치 | `app/lib/features/assistant/chat_thread.dart:99-181` | `Column(key: chat-thread)` = `Expanded(ResponsiveBody(ListView))` + `ConstrainedBox(maxHeight: 85%)`(자리 `chat-pending-slot` + 입력) |
| 맨 아래로 | `chat_thread.dart:64-97` | 항목 수·작업 줄·대기 카드가 바뀌면 언제나 맨 아래로. 동작 줄이기면 `jumpTo` |
| 항목 메뉴 | `chat_thread.dart:206-247` | 항목마다 ⋮(`chat-entry-menu-{ID}`), 길게 누르기, 사용자 동작 "이 메시지 지우기". 메뉴는 항목 하나짜리 아래 시트(`:187-200`) |
| 하루 머리줄 | `chat_thread.dart:250-302` | "11월 29일 일요일" + ⋮(`chat-day-menu-{날}`), 사용자 동작 "이 날짜 지우기", 키 `chat-day-{날}` |
| 입력줄 | `chat_thread.dart:304-437` | 알림 줄, 받아쓰는 말, Orb 24 + 상태 칩 줄, 입력칸(안내 "무엇을 도와드릴까요?", 1000자, 4줄), 마이크(`chat-mic`), 보내기(`assistant-intake-send` 감싼 `home-intake-send`) |
| 말풍선 | `packages/kolbi_ui/lib/src/widgets/chat_bubble.dart:9-93` | 사용자 `primaryContainer`(어두운 테마 `#23264A`) + `onPrimaryContainer`(Periwinkle), 비서 `surfaceContainerHigh`, 모서리 `AppRadius.lg`, 최대 너비 = 화면 너비 × 0.82(`:41`), 작업 줄은 회전 표시(동작 줄이기면 …) |
| 업무 카드 | `app/lib/features/calls/presentation/chat/task_status_card.dart:14-103` | `Card(key: chat-task-{ID})` 안에 곳 이름 + `StatusChip` + 지금 단계 한 줄, [자세히 보기](`chat-task-detail-{ID}`, `openTask`). 카드 아래 `ChatCallTranscript` |
| 통화 글 묶음 | `chat_call_transcript.dart:20-93` | 통화 중 마지막 3줄 + [전체 보기]/[접기] + 끝 자리의 [통화 끊기], 끝나면 "통화 글 보기 (N줄)", 0줄이면 없음. `Semantics(key: chat-live-{ID}, label: '통화 글')` |
| 통화 끊기 | `task_status_card.dart:105-153` | `cancel` 한 번, 확인 창 없음, 키 `chat-hangup-{ID}` |
| 대화 승인 카드 | `chat_approval_card.dart:11-104` | "{곳} 통화" 머리줄 + [자세히 보기](`chat-approval-detail`) + 대기 수 + 밝은 테마의 기존 `ApprovalCard` |
| 승인 카드 진동 | `app/lib/features/calls/presentation/widgets/approval_card.dart:89-91` | 카드가 처음 그려질 때 `HapticFeedback.heavyImpact()`. 대화 자리에 올 때도 이미 진동함 → 이 SPEC은 진동을 더하지 않음 |
| 승인 단호 알림 | `assistant_screen.dart:194-226` | 머리 승인이 처음 오면 "승인 요청: {곳} — {질문}" 단호 알림 한 번 |
| 초점 승인 | `app/lib/shell/chat_approvals.dart:15-38` | `(taskId, approvalId)` 쌍, `set` 뒤 한 번 알림(`takeAnnounce`) |
| 대화 카드 등록부 | `app/lib/shell/chat_cards.dart:185-250` | 기능끼리 가져오지 않으려고 셸이 카드 빌더를 모음. `taskStatus` 빌더는 `onHungUp`만 넘김(`:236-240`) |
| 하나뿐인 출입구 | `chat_call_start.dart:21-62`, `.create(`는 `:38` | 신뢰 안내 → `beginStart` → `create` → `finishStart`. 성공 시 가벼운 진동(`:39`) |
| 출입구 시험 | `app/test/chat_test.dart:806-825` | `presentation/chat/` 폴더 안에서 `.create(`는 `chat_call_start.dart`에만, `openTask`는 `task_status_card.dart`에만 |
| 대화 제어기 `show` | `app/lib/features/assistant/conversation.dart:171-184` | 보내는 중이면 `null`. 대기 카드가 있으면 "앞의 부탁은 걸지 않고 새 부탁으로 넘어갔어요" 요약을 남기고 바꿈 |
| 시작 기록 순서 | `conversation.dart:220-235` | `ChatTaskStatus` 다음 `Summary.started` 순서로 저장 |
| 저장 종류 | `packages/kolbi_core/lib/src/chat/chat_entries.dart:23-38`, `:143-206` | 넷(`userSaid`·`assistantSaid`·`summary`·`taskStatus`), 요약 틀 열하나, 스키마 1 |
| 업무 스냅숏 | `packages/kolbi_core/lib/src/models/call_models.dart:260-281` | `phoneNumber`, `status`, `transcript`, `approvals`, `outcome`, `connectedAt`, `endedAt` |
| 결과 | `call_models.dart:51-60`, `:147-176` | `OutcomeResult` 넷과 한국어 표지, `CallOutcome.summary`·`keyFacts`·`followUps`·`appointment` |
| 번호·시간 서식 | `packages/kolbi_core/lib/src/format/formatters.dart:8-26`, `:28-32` | `formatPhone`(`+82`만 바꿈), `formatDuration`(mm:ss) |
| 다시 걸기(기존) | `app/lib/features/calls/presentation/widgets/follow_up_actions.dart:87-96` | 업무 상세에서 `PlanDraft.fromTask`로 계획 카드 경로로 감 |
| `PlanDraft.fromTask` | `packages/kolbi_core/lib/src/models/intake_models.dart:46-53` | 곳·번호·목표·참고·언어, `PhoneSource.previousCall` |
| 확인 카드 빈 칸 | `app/lib/features/calls/presentation/chat/confirm_card.dart:43-74` | 곳이 없으면 편집 상태로 열림, 번호가 없으면 묻는 칸, [이대로 시작]은 곳·번호 8자리·목표 5자·이름이 있어야 켜짐 |
| 카운트다운이 가려지면 | `countdown_card.dart:94`, `:123` | 다른 경로(시트 포함)가 위에 있으면 멈춤 |
| 복사 | `follow_up_actions.dart:25`, `app/lib/features/places/place_detail_sheet.dart:86` | Flutter `Clipboard` 사용 중(새 의존 없음) |
| `url_launcher` | `app/lib/features/routines/alarms/platform_url_opener.dart:1-5` | 반복 알림 기능 파일 하나만 가져옴(SPEC-ROUTINE-001 REQ-023) |
| 반복 알림 시트 | `app/lib/features/routines/routine_sheet.dart:31-35`, 셸 내보내기 `app/lib/shell/routine_feed.dart:21` | `showRoutineSheet(context, {draft, editing})`. 0.1.2에서 [+]의 [반복 알림 만들기]를 빼서(감사 Q1) 이 SPEC은 쓰지 않음 |
| 토큰 | `packages/kolbi_ui/lib/src/theme/tokens.dart:9-57` | 간격 4~32, 모서리 12·16·20·pill, 움직임 150·250·400·1100ms, Midnight Indigo 색 |
| 넓은 화면 | `packages/kolbi_ui/lib/src/widgets/common.dart:8-28` | `ResponsiveBody` 기본 최대 너비 720 |
| 흐림·그림 비교 | 저장소 전체 검색 | `BackdropFilter`·`ImageFilter`·`matchesGoldenFile`를 쓰는 곳 없음 |

## R2. 참고 화면 분석

참고 화면: 소유자가 2026-11-30에 준 휴대폰 화면 한 장(세로, 어두운 테마). 위에서부터:

1. **떠 있는 상단 막대.** 내용이 막대 밑으로 지나가며 흐려진다. 왼쪽 둥근 메뉴 단추(안 읽음 점), 가운데 비서의 둥근 얼굴 그림과 그 아래 이름 알약("단무지"), 오른쪽 알약 단추("초대").
2. **가운데 작은 날짜·시각 구분**("11월 23일 오후 2:23").
3. **사용자 말풍선.** 오른쪽, 밝은 민트 채움, 어두운 글자, 큰 모서리.
4. **비서 말풍선.** 왼쪽, 어두운 회색. 공감과 할 일을 한 문장에 담고 번호를 되말함("…070-4413-9566으로 전화해서 사고접수 진행할게요").
5. **업무 카드.** 어두운 둥근 상자. 머리줄: 전화 아이콘 칸, 요청에서 지은 제목("자동차 사고접수 전화"), 그 아래 번호, 오른쪽 파형 + 지난 시간("1:46"). 안에 한 칸 들어간 통화 글 창(위쪽 가장자리 흐림, 스크롤): 상대 말은 왼쪽 회색 알약 + 작은 파형, AI 말은 오른쪽 + 비서 얼굴.
6. **통화 뒤 비서의 긴 요약.** 누구와 무엇을 확인했고 왜 끝나지 못했는지, 그리고 다음에 무엇을 할지 묻는 문장.
7. **떠 있는 알약 입력.** [+], "메시지 보내기", 마이크, 오른쪽 흰 원 전화 단추.
8. **떠 있는 둥근 맨 아래 단추**(아래 꺾쇠), 오른쪽 가장자리.
9. **떠 있는 알약 아래 탭**(대화·탐색·받은 함·내 정보, 대화가 켜짐) — 대화가 첫 화면.

## R3. 참고 화면과 다르게 하는 것과 그 까닭

| 참고 화면 | 이 SPEC | 까닭 |
|---|---|---|
| 캐릭터 얼굴 그림 | 콜비 Orb(`KolbiOrb`), 상태(듣는 중·처리 중)를 그대로 그림 | 그림은 남의 것. Orb는 D-14 Agent 부품이고 상태를 보여 준다 |
| 왼쪽 메뉴 + 안 읽음 점 | 왼쪽 닫기 | 비서는 셸 밖에 쌓인 경로라 닫기가 필요(`app_router.dart:121-123`). 대화 목록이 없어 안 읽음 점이 가리킬 것이 없음(OD-2) |
| 오른쪽 "초대" | 오른쪽 대화 메뉴(비서 설정·대화 모두 지우기) | 공유 대화가 없음. 기존 `chat-menu` 키와 동작을 살림(OD-2) |
| 민트 사용자 말풍선 | Periwinkle 채움 + Midnight 글자 | 디자인 시스템 안에서 같은 밝기 대비(OD-5) |
| 공감하는 자유로운 비서 말 | 정해진 틀("{곳}에 전화를 시작했어요")을 비서 말풍선으로 | 기기 안 규칙표만 쓰고 AI로 말을 짓지 않음(SPEC-CHAT-001 OD-5). 저장 문구 틀도 그대로 |
| 요청에서 지은 업무 제목 | "{곳} 통화" | 업무 모델에 제목 필드가 없음(`call_models.dart:260-287`). 지은 제목은 서버나 AI가 필요 |
| 카드 안 통화 글: 모든 줄 스크롤 창, AI 쪽 얼굴 | 같은 모양의 창, 규칙은 마지막 3줄 + [전체 보기], 이름 표시는 기존 `TranscriptView`("콜비") | 2026-11-30 소유자 결정(CHAT-002 OD-2 (A))과 기존 시험(`chat_call_test.dart:160-195`가 "콜비" 이름을 셈). 목록 안 두 번째 스크롤을 피함(OD-4) |
| 통화 뒤 긴 요약 + 다음 행동 질문 | 서버의 `outcome.summary` 말풍선 + [다시 걸기]·[자세히 보기] | 요약은 서버가 이미 보냄. 쟁점·후속 질문·버튼 묶음은 CHAT-003(OD-6) |
| 확인·카운트다운 없이 바로 거는 듯한 흐름 | 확인·카운트다운 카드는 지금처럼 입력 바로 위 자리 | 하나뿐인 출입구와 85% 규칙, 승인 우선 규칙(CHAT-001·002)을 지킴. 버튼이 늘 화면에 보임 |
| 전화 단추가 무엇을 하는지 알 수 없음 | 빈 확인 카드를 자리에 엶 | 실수로 걸리지 않게(OD-8) |
| 떠 있는 알약 아래 탭, 대화가 첫 화면 | 하지 않음 | CHAT-003 범위, 그 SPEC에 소유자 결정이 이미 있음(OD-1) |

## R4. 차별화로 고른 것(작은 편의와 직관성)

오케스트레이터 제안을 코드에 비춰 고르고 다듬은 결과다.

| 제안 | 결정 | 근거 |
|---|---|---|
| 업무 카드 한 장의 생애(해석 → 카운트다운 → 거는 중 → 통화 → 승인 → 끝) | **다듬어 채택**: 카드는 업무가 만들어진 뒤(준비 → 통화 → 승인 대기 → 끝)를 맡고, 해석은 점 세 개, 확인·카운트다운은 자리 카드 그대로 | 카운트다운·확인을 기록 안 카드로 옮기면 "버튼이 늘 보임"(CHAT-001 REQ-022)과 85% 규칙이 깨짐 |
| 승인과 카드의 시각적 연결 | **채택**: 카드 테두리·"승인 대기" 칩(기존)·[승인하러 가기](초점 승인 + 강조 + 초점 이동), 승인 카드 머리줄을 누르면 업무 카드로 | 초점 승인 장치(`chat_approvals.dart`)를 다시 씀, 서버 변경 없음 |
| 기기에서 짓는 받는 말·결과 요약 | **다듬어 채택**: 받는 말은 기존 시작 요약을 비서 말풍선으로, 결과는 서버 `outcome.summary`, 결과 없는 실패만 정해진 틀 | 새 저장 문구를 만들지 않음(REQ-020). CHAT-003과의 경계는 OD-6 |
| 번호·시각·금액 칩 | **채택**: 번호 [복사]·[콜비에게 전화 부탁], 시각·금액 [복사] | 일정 추가는 날짜가 확실할 때만 의미(FOLLOWUP의 `offersCalendarDraft`) → CHAT-003. `tel:`은 새 셸 포트가 필요(OD-7) |
| 똑똑한 자동 스크롤 + "새 메시지 N" | **채택** | 통화 중 통화 글이 늘 때마다 위를 읽던 사용자가 끌려 내려가는 문제를 막음 |
| ⋮ 대신 길게 누르기·올려 보기 | **채택 + [복사] 더함** | CHAT-004 검토 지적. 사용자 동작은 그대로라 화면 낭독기 길은 남음 |
| 점 세 개 | **채택** | 참고 화면과 메신저 관례. 화면 낭독기 이름은 지금 문장 |
| 묶음(1분)과 날짜 구분 | **채택 + 1시간 시간 구분선** | 참고 화면의 "날짜 + 시각" 구분 |
| 입력 막대 전화 단추 | **채택**: 빈 확인 카드 | 안전(OD-8) |
| 승인 도착 진동·알림 | **더하지 않음** | 승인 카드가 그려질 때 이미 진동(`approval_card.dart:91`)하고 단호 알림이 있음(`assistant_screen.dart:218-224`). 두 번 울리지 않게 |
| (새로 더함) 통화 끝 공손 알림 | 채택(REQ-017) | 화면 낭독기 사용자가 통화가 끝난 것을 알 길이 없었음(새 줄은 알리지 않으므로) |
| (새로 더함) 끝 단추가 상황에 따라 전화/보내기 | 채택 | 참고 화면의 단추 수를 늘리지 않으면서 기존 보내기 키를 지킴 |
| (새로 더함) [+]의 부탁 예시 | 0.1.2에서 뺌(감사 Q1, 오케스트레이터 결정) | [+]는 소유자 목록 넷(첨부 셋 + 앱·서비스 연결)만 두어 "첨부 입구"라는 메신저 관례를 지킴. 예시는 지금처럼 빈 대화 첫 화면의 예시 칩에만 있음 |
| (소유자 결정, 0.1.1) [+]의 첨부·앱·서비스 연결 | 채택(OD-3, OD-11): 첨부는 기기 안 단계까지, 연결은 시트와 상태까지 | 참고 화면의 [+]가 메신저 관례대로 첨부 입구라는 소유자 판단. AI 읽기·서버는 SRV-002, 실제 연결은 INTG-001 |
| (새로 더함) 넓은 화면 말풍선 너비 상한 560 | 채택(REQ-022) | 지금은 화면 너비 기준이라 웹 1456에서 말풍선이 지나치게 넓어질 수 있음(`chat_bubble.dart:41`) |

## R5. 기존 시험 영향(읽기로 판정)

`app/test`와 `packages/*/test`에서 `KolbiChatBubble`, `more_vert`, `chat-entry-menu`, `chat-day-menu`, `assistant-status-chip`, `통화 글 보기`, `chat-thread`, `chat-live-`, `ChatThread`, `ChatInputArea`, `chat-menu`, `AI 비서`, `KolbiChatNote`, `전체 보기`, `chat-hangup`, `부탁을 살펴보고 있어요`, `메시지 메뉴`, `날짜 메뉴`, `chat-task-`, `chat-pending-slot`, `무엇을 도와드릴까요`, `intake-send`, `byType(Scrollable)`, `assistant-orb`을 찾아 읽었다.

**바뀌는 것**(`acceptance.md` AC-023 표):

1. `app/test/chat_storage_test.dart:319-322` `deleteEntry` 도우미 — ⋮(`chat-entry-menu-{ID}`)를 누름 → 항목 길게 누르기. 이 도우미를 부르는 시험은 모두 이 한 곳을 거치므로 도우미만 바꾼다.
2. `chat_storage_test.dart:324-327` `openDayDelete` 도우미 — `chat-day-menu-{날}` → 하루 머리줄 길게 누르기.
3. `app/test/chat_approval_test.dart:878-881` — 되읽기 줄을 지우려고 `chat-entry-menu-{ID}`를 누름 → 길게 누르기.
4. `app/test/chat_test.dart:277`, `:286` — 작업 줄 문장 `find.text('부탁을 살펴보고 있어요')` → `find.byKey(Key('chat-typing'))`.

**그대로 통과해야 하는 것**(이 SPEC이 지키는 이유):

- `chat_approval_test.dart:540-563` 자리·입력 배치(1456×839, 800×2400): 입력 막대를 열 맨 아래에 그대로 두고 `ChatInputArea` 이름을 지킴.
- `chat_approval_test.dart:567-600` 상태 칩: 키 `assistant-status-chip`을 위 막대 알약에서 같은 조건으로 그림, `assistant-orb` 하나.
- `chat_test.dart:742-761` 보낸 뒤 맨 아래: 사용자 말은 언제나 맨 아래, 첫 `Scrollable`은 기록 목록.
- `chat_test.dart:283` 보내는 중 보내기 키: 보내는 중이면 끝 단추는 보내기.
- `chat_test.dart:669-700`, `:1094-1099`, `chat_call_test.dart:204-210` 카드 안 상태 글자 한 번.
- `chat_call_test.dart:160-230` 통화 글: 키·"전체 보기"·"접기"·"통화 글 보기 (N줄)"·"콜비" 그대로(OD-4 (A)).
- `chat_test.dart:707`, `chat_storage_test.dart:469-485` 업무가 없을 때 문장 그대로.
- `chat_countdown_test.dart:498`, `chat_storage_test.dart:455`, `:553` "라 파스타에 전화를 시작했어요" 문구 그대로(모양만 말풍선).
- `assistant_test.dart:160-180`, `:540-580`, `:705-760` 첫 화면(음성·글): 앱 막대 "AI 비서"·Orb 크기 그대로(대화 모드만 바뀜).
- `accessibility_test.dart:569`, `assistant_test.dart:570` 툴팁 "보내기": 글 모드 첫 화면(`RequestBox`)이라 그대로.
- `packages/kolbi_ui/test/chat_widgets_test.dart:56-80`: 기존 생성자 셋과 `KolbiChatNote` 그대로, 밝은 테마 사용자 말풍선 색 그대로, 오른쪽·왼쪽 정렬 그대로. `:125-128`의 목록 셋은 고치지 않음(새 부품은 새 시험 파일에서).
- `shell_test.dart:335-350` 글 모드 첫 화면 보내기 → 확인 카드: 그대로.

## R6. 검토한 다른 안

- **입력 막대를 목록 위에 겹쳐 띄우기(참고 화면 그대로):** 목록 아래 여백을 입력 높이로 재야 하고, 자리 카드의 높이 규칙(85%, 틈 1 미만)을 겹침 위에서 다시 정의해야 한다. 같은 느낌을 알약 모양 + 흐림 띠로 내는 쪽이 기존 시험을 지킨다.
- **⋮을 투명하게 남겨 시험을 그대로 두기:** 보이지 않는 단추가 누를 곳을 차지해 화면 낭독기와 터치 모두 혼란스럽다. 도우미 두 개와 한 줄을 고치는 편이 정직하다.
- **결과 요약을 비서 말로 저장하기:** 앱을 다시 켜도 남지만, 요약에 이름·번호 뒷자리 같은 개인 정보가 있을 수 있어(참고 화면도 "연락처 뒷자리(2936)") 저장 정책(CHAT-004 REQ-003의 취지)과 부딪힌다. 업무 목록에 업무가 있는 동안은 스냅숏으로 다시 그려지므로 저장하지 않는다.
- **카드에서 바로 [다시 걸기] → 카운트다운:** 자동 진행 설정이면 5초 뒤 걸린다. 끝난 결과를 보고 고칠 일이 많아 확인 카드가 맞다.

## R7. 확인하지 못한 것

- 시험을 돌리지 않았다. R5의 판정은 읽기로만 했다. run M1에서 기준선(`flutter test` 앱·`kolbi_ui`, `dart test` `kolbi_core`)을 재고 시작한다.
- `surfaceContainerHigh`(어두운 테마, `ColorScheme.fromSeed` 값) 위 Periwinkle 칩 글자의 실제 대비. `design.md` §7에서 run이 재도록 했다.
- 반투명 흐림 위 글자에 대한 `textContrastGuideline`의 판정(겹친 그림을 어떻게 재는지). 일반·고대비 두 경우를 모두 시험하도록 했다.
- 웹(CanvasKit)에서 `BackdropFilter`의 성능. 소유자 웹 검토에서 본다.
- 실제 `outcome.summary`의 길이 분포. 아주 긴 요약은 접는 규칙이 필요할 수 있다(지금은 그대로 다 보임).
- 실제 통화 글·요약의 번호·시각 꼴. 칩 찾기 규칙은 예시 표로 고정하고, 확신하지 못하면 칩을 만들지 않는다.

## R8. 첨부와 연결 시트를 위한 확인(0.1.1)

### R8.1 코드 사실

| 무엇 | 위치 | 사실 |
|---|---|---|
| 의존 목록 | `app/pubspec.yaml` | `geolocator`, `permission_handler`, `share_plus`, `shared_preferences`, `url_launcher`(정확히 `6.3.3`), `flutter_local_notifications`(정확히 `22.3.3`) 등. `image_picker`·`file_picker` 없음 |
| `path_provider` | 작업 공간 뿌리 `pubspec.lock:568-575` | 간접 의존 2.1.6(`getApplicationCacheDirectory`가 있음, pub 캐시의 `path_provider-2.1.6/lib/path_provider.dart:133`) |
| pub 캐시 | `~/.pub-cache/hosted/pub.dev` | `image_picker`·`file_picker`가 없어 오프라인으로는 더할 수 없음 → run M5는 네트워크가 필요 |
| 위치 권한 | `app/lib/features/places/location/platform_location_reader.dart:14-84` | `geolocator`로 `access()`(묻지 않음)·`request()`·`readOnce()`·`openSettings()`. iOS·Android에서만 플러그인을 부르고 웹·데스크톱·시험 호스트는 `unavailable` |
| 위치 상태 값 | `app/lib/features/places/location/location_reader.dart:2-8` | `notDetermined`, `granted`, `denied`, `deniedForever`, `unavailable` |
| 위치 포트 공급자 | `app/lib/shell/place_search.dart:15-18` | `locationReaderProvider`("근처" 요청용, 시험은 가짜로 바꿈). 비서 기능은 이미 셸을 가져옴(`assistant_screen.dart:16-21`) |
| 위치 목적 안내 | `app/lib/features/places/location_consent_sheet.dart:8` | "근처 가게를 찾으려면 지금 위치가 필요해요. … 콜비는 위치를 저장하지 않아요." 묻기는 이 안내 뒤에만 → 연결 시트는 묻지 않음 |
| iOS 문구 | `app/ios/Runner/Info.plist:69-74` | `NSMicrophoneUsageDescription`, `NSSpeechRecognitionUsageDescription`, `NSLocationWhenInUseUsageDescription`. 사진·카메라 문구 없음 |
| Android 권한 | `app/android/app/src/main/AndroidManifest.xml:2-9` | `INTERNET`, `RECORD_AUDIO`, `ACCESS_COARSE_LOCATION`, `RECEIVE_BOOT_COMPLETED`. `CAMERA`·저장소 권한 없음 |
| 의존 경계 시험 | `app/test/architecture_test.dart:189-315` | 받아쓰기·권한 패키지는 `features/assistant/speech/`, `geolocator`는 `features/places/location/`, 알림·`url_launcher`는 반복 알림 포트 안. 플랫폼 문구도 시험함 → 첨부도 같은 꼴로 |
| 기록 저장 | `app/lib/core/chat/device_conversation_store.dart:35-140` | `SharedPreferences` 키 `chatHistory.<프로필>`, 모두 지우기는 접두사 키 전부. 레코드 256KB·1,000개 |
| 기록 변화 길 | `app/lib/core/chat/conversation_store.dart:46-84` | `ChatHistory`의 `purge`·`remove`·`clearAll`·`start`가 지우기 길을 모음 → 첨부 파일 정리를 여기 한 곳에 붙임 |
| 모르는 종류 | `packages/kolbi_core/lib/src/chat/chat_entries.dart:40-50`, `conversation_store.dart:113`, `:139-142` | 읽기는 모르는 종류를 건너뜀(`chat_store_test.dart:165`가 고정) → 같은 스키마 안에서 종류 하나를 더해도 읽기가 깨지지 않음 |
| 가리기 | `packages/kolbi_core/lib/src/chat/chat_retention.dart:98-99` | `sanitizeForStorage`가 저장 종류마다 `switch` → 첨부 경우를 더해야 함(sealed라 빠지면 분석 오류) |
| 연결 서비스 | `app/lib` 검색 | 연락처·캘린더 연결·메일·지도 열기 코드 없음. 캘린더는 업무 상세의 일정 파일 공유(`follow_up_actions.dart:109-112`)뿐 → 연결 시트의 실제 상태는 위치 하나 |

### R8.2 패키지(공개 문서 기준, run M5에서 README로 다시 확인)

| 패키지 | 웹 | iOS | Android |
|---|---|---|---|
| `image_picker` | 갤러리 고르기는 파일 입력으로 됨. 카메라는 브라우저마다 다름(휴대폰 브라우저는 카메라, 데스크톱은 파일 창) → 웹에서 [카메라] 숨김 | `NSPhotoLibraryUsageDescription`, `NSCameraUsageDescription`, 동영상 녹음은 `NSMicrophoneUsageDescription`(이미 있으나 문구가 받아쓰기용이라, 0.1.2에서 [카메라]는 사진만 찍기로 함) | Android 13+ 사진 선택기, 카메라는 인텐트. 앱이 `CAMERA`를 선언하면 카메라 인텐트도 권한을 요구하므로, 0.1.2에서 `tools:node="remove"`로 병합 매니페스트에서도 빼기로 함 |
| `file_picker` | 바이트로만 받음(`withData: true`), 경로 없음 | 문서 선택기, 일반 파일은 문구 불필요(미디어 모드를 쓰면 사진 문구 필요) | 저장소 접근 프레임워크(SAF), 권한 불필요. 옛 버전이 병합 매니페스트에 저장소 권한을 더한 예가 있어 확인 필요 |
| `path_provider` | 앱 캐시 폴더 없음 → 웹은 메모리 어댑터 | 캐시 폴더는 iCloud 백업 대상 아님 | 캐시 폴더는 자동 백업 대상 아님 |

### R8.3 확인하지 못한 것

- `image_picker`·`file_picker`의 지금 안정판 번호와 그 버전의 README(네트워크 없이 확인할 수 없음). run M5 첫 단계.
- 병합된 Android 매니페스트에 플러그인이 더하는 권한(빌드해야 보임).
- iOS 플러그인이 Swift 패키지로 들어와 `Package.resolved` 두 파일이 바뀌는지.
- 운영체제가 앱 캐시를 실제로 얼마나 자주 비우는지.
- 동영상 첫 장면 그림을 얻는 방법(새 의존이 필요하고 웹 지원이 없는 경우가 많음) — 이 SPEC은 재생 표시 타일.
