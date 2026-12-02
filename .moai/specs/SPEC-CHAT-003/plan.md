# SPEC-CHAT-003 실행 계획

검토 순서 안내: 바뀔 가능성이 큰 결정(OD-1 탭·경로, OD-5 서버 `nextActions`, OD-8 다른 곳 업무)이 닿는 마일스톤(M2·M3·M4)과 바뀌는 기존 시험(§B.7)을 먼저 보고, 칩·카드 그리기와 접근성 같은 비교적 기계적인 일은 뒤에 둔다. 줄 번호는 모두 base `664015d`(main, INTG-001 completed 병합) 기준이며 이 작업 트리에서 읽어 확인했다(`research.md` R1).

## §A 마일스톤

| M | 이름 | 내용 | 끝났다는 기준 |
|---|---|---|---|
| M1 | kolbi_core 순수 계산 | `chatPinnedStatus`(띠 숫자, REQ-005), `followUpChipsFor`(칩 고르기, REQ-013), `CallOutcome.nextActions`·`NextAction` 읽기, 기록 항목 `ChatRoutine`(종류 `routine`)과 요약 틀 `calendarAdded`(REQ-024), 낱말 집합 고정 시험(REQ-023) | kolbi_core 시험 통과, `dart analyze` 문제 없음 |
| M2 | 서버 `nextActions` | 요약 스키마·지시문·검사(`server/src/domain/nextActions.ts` 새), `features` `next_actions`, 로그 개수만, 평가 세트 예시(REQ-019·020) | 서버 vitest·`tsc --noEmit`·`npm run eval -- --offline` 통과 |
| M3 | 대화를 첫 칸으로 | 경로(대화 칸 가지, 옛 `/assistant` 넘김), 떠 있는 알약 탭 막대 네 칸, 키보드 때 숨김, 대화 칸 다시 누르면 맨 아래, `AssistantScreen` 칸 방식(닫기 없음), 빈 대화 첫 모습(오늘 화면 내용 흡수), 연습 서버 알약·연결 끊김 줄, `HomeScreen` 없앰, 바뀌는 시험 고침(REQ-001~004) | 앱 `flutter test` 통과, §B.7의 M3 행 반영 |
| M4 | 고정 띠와 도착 위치 | 띠 위젯·목록 시트·"그 업무로" 이동, 다른 곳에서 만든 업무의 진행 상태 항목(셸 연결 함수), 다시 켰을 때·예약 통화 알림·[답하기] 도착, 대화 칸 새 결과 점과 "새 결과 N"(REQ-006~010) | 위젯 시험 통과 |
| M5 | 결과와 후속 | 결과 블록, 후속 칩 줄과 실행(캘린더·다시 걸기·조건 바꿔 다시·공유·지도), 캘린더 없음 시트, 요약 "캘린더에 일정을 넣었어요"(REQ-011~017) | 위젯 시험 통과 |
| M6 | 알림 카드·회귀·문서 | 반복 알림 양식 카드(양식 칸 위젯을 시트와 함께 씀), [알림 만들기] 칩, 대화 알림 카드, 접근성·대비, 개인 정보·AI 우선 고정 시험, 문서 개정(03 §5.1, 04 화면 트리·SCR-H01, 06 DR-2·DR-4, 11 §4.9 새, 12 §1 표·§2.13, 에픽 overview), 연습 서버 + 웹 검토(REQ-018·021·022·023·024·025) | §D 전체 명령 통과, 소유자 웹 검토 |

나누기(OD-10 (B))를 고르면 M1의 띠 계산·M3·M4가 CHAT-003, M1의 칩·기록 항목·M2·M5·M6이 새 SPEC이 된다.

### §A.1 서버 확인 방법(에픽 D-11)

- 소유자 개발 서버는 실제 통화를 건다. run은 그 서버를 쓰거나 다시 시작하지 않는다. `server/.env`는 읽지 않는다.
- 리뷰 서버 8797/8790도 건드리지 않는다.
- 연습 서버는 이 작업 트리에서 따로 띄운다(INTG-001과 같은 방식, `env -i`로 셸 프로필의 모델 키·KAT 설정을 물려받지 않고 `--env-file`을 쓰지 않음): `cd /Users/jason/Documents/Jason-Danmuzi/wt-chat-003/server && env -i PATH="$PATH" HOME="$HOME" PORT=8901 HOST=127.0.0.1 CALL_PROVIDER=simulated SCHEDULER_ENABLED=false DATA_FILE=<스크래치>/chat003-tasks.json npx tsx src/index.ts`. AI 키가 없으므로 규칙 해석기가 요약하고 `nextActions`는 나오지 않는다. 앱 쪽 연습 서버 확인은 구조 대체 칩(다시 걸기·약속 없으면 캘린더 없음·공유)만 보인다.
- AI 경로(`nextActions`가 있는 결과)는 가짜 `TextModel`을 쓰는 서버 단위 시험과, 가짜 업무 목록에 `nextActions`를 넣은 앱 위젯 시험으로 확인한다. 소유자 웹 검토에서 AI 칩을 보려면 테스트용 업무 데이터 파일(`DATA_FILE`)에 `nextActions`가 든 끝난 업무를 넣어 연습 서버를 띄운다(plan §D 완료 확인).
- 연습 서버 데이터 예(감사 N8): 웹 검토용 `DATA_FILE`의 끝난 업무 `outcome`은 `{"result":"success","source":"llm","summary":…,"keyFacts":[…],"followUps":[…],"appointment":{"title":"강남치과 진료","startsAt":"2026-12-05T15:00:00+09:00"},"nextActions":[…]}`처럼 `source: "llm"`·`result: success`·`appointment`가 있어야 [캘린더에 넣기] 칩이 보인다(`offersCalendarDraft`, `follow_up.dart:45-50`). 서버는 `DATA_FILE`을 검사 없이 읽고(`server/src/store/taskStore.ts:101`) `publicTask`가 `outcome`을 그대로 내보낸다.
- 병합 뒤 소유자 서버(`tsx watch`)가 다시 시작되며 진행 중 통화가 끝날 수 있다. 병합은 통화가 없는 때 소유자에게 알린 뒤 한다.

### §A.2 결정 기본값

열린 결정 10개는 결정 대기다. run은 소유자 결정을 spec §5에 적은 뒤 시작한다. 결정이 권장값과 다르면 manager-spec이 spec·plan·acceptance·design을 먼저 고친다.

### §A.3 run 첫 확인(코드를 쓰기 전, 결과를 progress에 적음)

1. 기준선: 앱 `flutter test`, `kolbi_core` `dart test`, `kolbi_ui` `flutter test`, 서버 `npx vitest run`, 루트 `flutter analyze`. INTG-001 sync 측정(앱 +603, kolbi_core +412, kolbi_ui +95, 서버 801, analyze 기준선 info 1건 `app/test/support/fakes.dart:67:5`)과 같은지 이 트리에서 다시 잰다.
2. go_router 18에서 `StatefulShellRoute` 가지 안에 대화 칸과 그 아래 경로(`/plan`·`/places`·`/calls/new`·`/chat/settings`)를 둘 때 옛 `/assistant/...` 넘김이 `extra`를 잃는지. 잃으면 채울 문장(`fill`)과 계획 초안은 셸 provider(`pendingChatFillProvider`)로 넘긴다(design §2).
3. 탭 막대를 셸 바탕 위에 띄울 때(`Stack`) 기존 `TabScaffold`의 높이 계산(`tab_scaffold.dart:113-127`)과 "지금 할 일" 자리 85% 상한이 그대로 맞는지 360×640·키보드 열림에서.
4. 하단 시트를 루트 Navigator로 띄웠을 때(REQ-001 (g)) 시트 안에서 셸 provider와 `context`를 쓰는 곳이 깨지지 않는지: 14곳 시트 각각의 빌더가 `ScaffoldMessenger.of(context)`·`TabScrollScope`·`GoRouter.of(context)`·가지 전용 `InheritedWidget`을 쓰는지 grep하고, 쓰면 루트 `scaffoldMessengerKey`·`routerProvider`로 바꿀지 결과를 progress에 적는다. Riverpod provider는 앱 전체 `ProviderScope` 아래라 그대로 읽힌다고 본다(확인 대상). `showDialog`·`showDatePicker`·`showTimePicker`의 `useRootNavigator` 기본값이 이 Flutter 판에서 참인지도 소스로 확인한다.

## §B 파일 목록

### §B.1 kolbi_core — 새 파일 (소스 2, 시험 3)

| 파일 | 내용 |
|---|---|
| `packages/kolbi_core/lib/src/chat/pinned_status.dart` | `ChatPinnedStatus`(진행 중·승인 대기·예정 수, 가장 이른 예정 시각, 하나뿐인 업무 ID)와 `chatPinnedStatus(TaskGroups, {Set<String> chatApprovalTaskIds})` |
| `packages/kolbi_core/lib/src/chat/follow_up_chips.dart` | `FollowUpChip`(종류·글·알림 초안), `followUpChipsFor(CallTask)`(인자는 업무 하나, 캘린더 연결은 받지 않음, design §5.2) |
| `packages/kolbi_core/test/pinned_status_test.dart` | 띠 표 시험 |
| `packages/kolbi_core/test/follow_up_chips_test.dart` | 칩 표 시험(서버 제안, 구조 대체, 조건) |
| `packages/kolbi_core/test/chat_rules_frozen_test.dart` | 낱말 집합 셋의 지금 모양 고정(REQ-023) |

### §B.2 kolbi_core — 고치는 파일 (6)

| 파일 | 바꿈 |
|---|---|
| `packages/kolbi_core/lib/src/models/call_models.dart` | `CallOutcome.nextActions`(`NextAction`: `kind`(모르는 값은 버림)·`label`·`followUp`·`reminderTitle`·`reminderSchedule`), `:238-279` 근처 |
| `packages/kolbi_core/lib/src/chat/chat_entries.dart` | `ChatRoutine`(종류 `routine`, `routineId`·`title`), `SummaryKind.calendarAdded`, `fromJson` 분기(`:53` 근처) |
| `packages/kolbi_core/lib/src/follow_up.dart` | `buildShareText`에 업체(`business`) 상대 번호 줄, 글 안에서 번호 꼴을 찾아 가림(조사·괄호가 붙어도, 상대 번호는 남김), 카드 번호 가림(design §6.4, OD-11). 상세 화면 [공유]와 [요약 복사](`follow_up_actions.dart:163-166`)도 같은 글을 쓰므로 함께 바뀜(의도, 감사 3회차 N3). 기존 `app/test/follow_up_test.dart`의 공유 글 단언 중 번호 줄이 더해지는 업체 상대 예시는 §B.7 |
| `packages/kolbi_core/lib/src/chat/chat_retention.dart`, `packages/kolbi_core/lib/src/approval_comment.dart` | 같은 꼴의 `_phonePiece`(`:47`)·`_phoneToken`(`:43`)을 한 조각 판정 함수 `isPhoneToken`으로 모음. 두 곳의 동작은 그대로(기존 시험이 지킴). 함수에 주석 "// Paired with the server approvalComment.ts and the CHAT-004 storage/display masks; do not widen." 을 단다(감사 3회차 N2). 공유 글의 "글 안에서 찾기"는 이 함수를 쓰지 않고 `follow_up.dart` 곁에 같은 숫자 꼴로 따로 둔다(감사 3회차 S1) |
| `packages/kolbi_core/lib/kolbi_core.dart` | 새 파일 내보내기 |

### §B.3 서버 — 새 파일 (소스 2, 시험 1)

| 파일 | 내용 |
|---|---|
| `server/src/domain/nextActions.ts` | `NextAction` 타입, `sanitizeNextActions(raw, {result, hasAppointment, followUpCount})`: 종류·길이·개수·`followUp` 범위·가림·`RoutineScheduleBody` 검사 |
| `server/src/domain/nextActions.test.ts` | 검사 표 시험 |
| `server/src/routines/schedule.ts` | `RoutineScheduleBody`를 `http/schemas.ts:101`에서 옮겨 내보냄(감사 N2: `domain`이 `http`에 기대지 않게). 동작 그대로 |

### §B.4 서버 — 고치는 파일 (8)

| 파일 | 바꿈 |
|---|---|
| `server/src/domain/types.ts` | `CallOutcome.nextActions?`(`:90-110` 근처) |
| `server/src/brain/prompts.ts` | `SUMMARY_SYSTEM_PROMPT`에 `nextActions` 설명(`:130-138` 근처) |
| `server/src/brain/aiBrain.ts` | 요약 스키마에 `nextActions: z.unknown().optional()`(`:45-52` 근처, 잘못된 값이 결과 전체를 실패시키지 않게 `appointment`와 같은 방식), `:220-224`에서 `sanitizeNextActions` |
| `server/src/http/app.ts` | `features`에 `next_actions`(`:208-218`) |
| `server/src/brain/models/eval.ts` | 요약 평가 예시에 `nextActions` 기대(오프라인 표) |
| `server/src/services/callService.ts` | 요약 저장(`:937`) 뒤 `nextActions`가 있으면 정보 로그 한 줄 "Next actions suggested" `{taskId, nextActions: {종류: 개수}}`(감사 S5, REQ-020) |
| `server/src/http/schemas.ts` | `RoutineScheduleBody`를 `routines/schedule.ts`에서 가져옴 |
| `server/src/services/callService.test.ts`(또는 같은 자리의 기존 시험) | 로그 줄 단언(가짜 로거) |
| `server/src/brain/aiBrain.test.ts`, `server/src/http/app.test.ts` | 요약 결과·`features` 단언 |


### §B.5 앱 — 새 파일 (소스 6, 시험 4)

| 파일 | 내용 |
|---|---|
| `app/lib/shell/chat_tab.dart` | 대화 칸 묶음: `pendingChatFillProvider`, 새 결과 점 상태(`chatUnseenResultsProvider`), 다른 곳 업무 기록 `recordTaskInChat`, "그 업무로" `showTaskInChat` |
| `app/lib/shell/chat_pinned_bar.dart` | 고정 상태 띠와 목록 시트(셸이 업무 묶음을 가짐) |
| `app/lib/features/assistant/chat_welcome.dart` | 빈 대화 첫 모습의 날짜·인사·최근 장소 칩·이름 안내(오늘 화면에서 옮긴 `todayDateLabel`·`todayGreeting` 포함) |
| `app/lib/features/calls/presentation/chat/task_result_block.dart` | 결과 블록과 후속 칩 줄(칩 실행은 `ChatTaskActions`의 새 콜백) |
| `app/lib/features/routines/routine_form_fields.dart` | 양식 칸 위젯(시트와 카드가 함께 씀). 날짜 `DropdownButton`(지금 `routine_sheet.dart:282`)은 대화 칸 "지금 할 일" 자리(가지 Navigator 안)에서 목록이 알약 밑에 깔릴 수 있으므로, M6에서 루트 오버레이에 띄우는 선택(루트로 여는 선택 시트)이나 펼쳐지지 않는 고르기(`SegmentedButton`·칩)로 바꿈(감사 3회차 N1, AC-021) |
| `app/lib/features/routines/chat_routine_cards.dart` | 반복 알림 양식 카드(대기 카드)와 알림 카드(기록 항목) |
| `app/test/chat_first_screen_test.dart` | REQ-001~004·009 |
| `app/test/chat_pinned_test.dart` | REQ-005~008·010 |
| `app/test/chat_follow_up_test.dart` | REQ-011~018 |
| `app/test/chat_routine_test.dart` | REQ-021·022 |

### §B.6 앱 — 고치는 파일 (예상 21)

| 파일 | 바꿈 |
|---|---|
| `app/lib/shell/app_router.dart` | 첫 가지 `/`를 대화 칸으로, `/places`·`/chat/settings` 더함, `/assistant`와 아래 경로를 넘김으로(`:35-61`, `:117-169`) |
| `app/lib/shell/routes.dart` | `AppTab.chat`(`today` 대신), 새 경로 이름(`:36-45`) |
| `app/lib/shell/navigation.dart` | 새 `isChatOnTop(router)` = 셸의 고른 가지가 대화 그리고 `router.state.uri.path == '/'`(`router.canPop()` 쓰지 않음, 시트는 세지 않음, 감사 1회차 M1·2회차 S1). `openAssistant`는 `goBranch(chatIndex, initialLocation: true)`로 대화 가지만 첫 화면으로(`router.pop()` 되풀이 없음, 셸이 없으면 `router.go('/')`, OD-12, 감사 2회차 S2). `openAssistantForApproval`은 `isChatOnTop`이면 그대로, 아니면 같은 `goBranch`(`:59-77`의 `startsWith('$assistant/')` 대신). `closeAssistant` 없앰. 비서 아래 경로 넷의 경로 이름(`:93-108`). `openSettings`(`:110-114`)도 `startsWith(namedLocation(assistant))`로 "비서 위"를 가르므로 "고른 가지 = 대화"로 바꿈(대화 칸 위면 `/chat/settings`, 아니면 `/settings`) |
| `app/lib/shell/tab_scaffold.dart` | 떠 있는 알약 네 칸(`Stack`, 알약은 마지막 자식), 비서 단추 없앰, 알약이 보이는 동안만 알약 높이 + 안전 영역을 모든 칸의 `MediaQuery.padding.bottom`으로(키보드로 숨은 동안은 기기 값, 감사 2회차 S3)(지금 `removePadding(removeBottom: true)` 대신, 감사 S2), 넓은 화면 가운데 480, 키보드 때 숨김, 대화 칸 다시 누르면 맨 아래, 대화 칸 점, 대화 칸일 때 짙은 테마(`:61-363`) |
| 하단 시트 14곳(감사 2회차 M1′, REQ-001 (g)) | `useRootNavigator: true`를 더함: `app/lib/features/assistant/chat_menus.dart:23`·`:49`·`:76`·`:130`·`:182`·`:211`, `app/lib/features/assistant/contacts/contacts_consent_sheet.dart:9`, `app/lib/features/calls/presentation/chat/schedule_time_sheet.dart:13`, `app/lib/features/places/place_detail_sheet.dart:29`, `app/lib/features/connections/connection_detail_sheet.dart:21`, `app/lib/features/connections/calendar_consent_sheet.dart:11`, `app/lib/core/widgets/trust_notice.dart:29`, `app/lib/shell/connections.dart:579`·`:742`. 이미 루트인 3곳(`routine_sheet.dart:37`, `routine_detail_screen.dart:115`, `notification_consent_sheet.dart:88`)과 대화 상자 5곳(`chat_delete_dialog.dart:13`, `call_detail_screen.dart:96`·`:112`, `task_status_card.dart:346`, `connection_detail_sheet.dart:92`, 기본값이 루트)은 그대로. 이 SPEC이 새로 만드는 시트도 같은 규칙 |
| `app/test/architecture_test.dart` | 구조 시험 하나 더함: 모든 `showModalBottomSheet(` 호출에 `useRootNavigator: true`, 대화 상자 호출에 `useRootNavigator: false` 없음, `showBottomSheet(` 호출 없음(AC-001 (g), 감사 3회차 N1) |
| `app/lib/shell/chat_cards.dart` | 등록부에 결과 블록 콜백·알림 양식 카드·알림 카드(`:221-256`) |
| `app/lib/shell/routine_feed.dart` | 예약 통화 알림 탭이 `showTaskInChat`(`:93-96`) |
| `app/lib/features/assistant/assistant_screen.dart` | 칸 방식(닫기 없음, 위 막대의 연습 서버 알약, 연결 끊김 줄), 빈 모습에 `chat_welcome`, 고정 띠 자리, 알림 부탁이 양식 카드로(`:628-634`), `_taskActions`에 후속 콜백(`:311-319`) |
| `app/lib/features/assistant/chat_thread.dart` | 위 막대 아래 띠 자리 인자 하나, "새 결과 N"용 인자 `unseenTaskIds`와 카드가 보이면 알리는 콜백(기존 `_unread`와 따로 셈, 감사 N4), 자리 상한을 `height − padding.bottom`으로(`:335`). 자리 배치 `:479-486`는 그대로 |
| `app/lib/features/assistant/conversation.dart` | `recordTask`(이미 있으면 안 더함), `calendarAdded` 요약, 알림 카드 항목 더하기, `openConfirm`에 "부탁할 일 고치는 중" 선택(`:190`) |
| `app/lib/features/calls/presentation/chat/task_status_card.dart` | 끝난 카드 아래 결과 블록(`:276-319`) |
| `app/lib/features/calls/presentation/chat/confirm_card.dart` | 처음부터 "부탁할 일" 칸을 고치는 상태로 여는 인자(`:53` 근처) |
| `app/lib/features/calls/presentation/new_call_screen.dart`, `plan_card_screen.dart` | 만든 뒤 `recordTaskInChat`(`new_call_screen.dart:70`, `plan_card_screen.dart:104`) |
| `app/lib/features/calls/presentation/home_screen.dart` | 지움(내용은 `chat_welcome.dart`로) |
| `app/lib/features/routines/routine_sheet.dart` | 칸을 `routine_form_fields.dart`로 뽑음(동작 그대로) |
| `app/lib/shell/connections.dart` | 캘린더 없음 시트(연결 상세 열기·`.ics`), `openCalendarAddSheet`에 넣기 성공 콜백 인자(`:738-746`). 지도: 상대 이름으로 `Place`를 만들어 `openPlaceInMap`에 출처 없이 넘김 → 카카오 장소 ID가 없으므로 검색 링크(`:545-567`, 감사 N7) |
| `app/lib/features/connections/calendar_add_sheet.dart` | [추가] 성공 때 부르는 콜백 인자(대화의 "캘린더에 일정을 넣었어요" 요약용, 감사 N7). 지금 동작·문장 그대로 |
| `app/lib/features/calls/presentation/approval_listener.dart` | **반드시 고침(감사 M1)**: `_assistantOnTop`(`:45`)과 대화 승인 건너뛰기(`:75`)를 `isChatOnTop(router)`로. 경로 문자열 비교를 쓰지 않음. 라우터 변화와 함께 고른 가지 변화에도 다시 확인(`_scheduleRecheck`를 셸의 가지 변화에도 걸음) |
| 다른 칸의 아래 여백 | `inbox_screen.dart`·`history_screen.dart`·`me_screen.dart`·`settings_screen.dart`·`connections_screen.dart`·`call_detail_screen.dart`·`routine_detail_screen.dart` 가운데 `padding.bottom`을 쓰지 않는 목록·아래 단추가 있으면 그 여백을 더함(run M3 첫 확인에서 파일별로 정함, AC-001 (c)) |

### §B.7 바뀌는 기존 앱 시험(예상, M3에서 확정)

`research.md` R5에서 센 곳이다. 뜻이 바뀌는 단언만 고친다.

| 파일 | 바뀌는 것 |
|---|---|
| `app/test/support/shell_support.dart` | `tabToday`·`assistantButton`·`todayScreen` 키(`:227-234`) → `tabChat`·(없앰)·`chatScreen` |
| `app/test/shell_test.dart` | 탭 순서·비서 단추·닫기(탭 8개 시험 중 해당 줄) |
| `app/test/today_test.dart` | 대시보드 순서·바로가기 시험을 빈 대화 첫 모습 시험으로 새로 씀(시험 4개) |
| `app/test/assistant_test.dart` | 비서 단추로 열기, 닫기, 오늘 브리핑·바로가기 단언 |
| `app/test/accessibility_test.dart` | 탭 순서 읽기(`tabToday`) |
| `app/test/routines_test.dart`, `places_test.dart`, `live_call_test.dart`, `chat_approval_test.dart` | `tabToday`·`assistantButton`로 들어가던 시작 줄 |
| `chat_test.dart`, `chat_design_test.dart`, `chat_countdown_test.dart`, `chat_attachment_test.dart`, `chat_storage_test.dart` | `assistant-close`로 닫던 줄(합 12곳, 8파일) |
| `app/test/routines_test.dart` | 비서의 알림 부탁이 시트 대신 양식 카드(ROUTINE-001 REQ-017 단언) |
| `app/test/schedule_test.dart` | 예약 통화 알림 탭이 대화 칸의 그 업무로 |
| 경로 단언(감사 S1) | `grep -rn "'/assistant" app/test` 38줄·11파일: `shell_test`, `chat_approval_test`, `routines_test`, `chat_test`, `chat_countdown_test`(9줄), `places_test`(11줄), `assistant_test`, `accessibility_test`, `autopilot_test`(`:378-379`), `intake_flow_test`(`:42`), `chat_task_card_test`(`:320`). 고치는 규칙: `expect(currentPath(tester), '/assistant…')`는 새 경로(`/`, `/plan`, `/places`, `/calls/new`, `/chat/settings`)로 바꾸고, `/assistant…`로 들어가던 시작 줄은 `openAssistant`·대화 칸 고르기로 바꾼다. 옛 주소 넘김은 `chat_first_screen_test.dart`의 넘김 시험(AC-002) 하나만 `/assistant…`를 쓴다 |
| `app/test/chat_approval_test.dart` | 비서가 열려 있을 때 띠 없음 시험이 `/assistant` 경로로 들어감 → 대화 칸(`isChatOnTop`)으로. 단언의 뜻(자리의 승인은 띠 없음)은 그대로, AC-002 띠 행 넷을 더함 |
| `app/test/follow_up_test.dart`(공유 글, `buildShareText` 시험이 여기 있음) | 업체 상대 예시에 "전화 …" 줄이 더해짐, 카드 번호·다른 번호 가림 행 더함(OD-11) |

## §C TDD 차례(마일스톤 안)

1. M1: 띠 표 시험(빨강) → `chatPinnedStatus` → 칩 표 시험(빨강) → `followUpChipsFor` → `nextActions` 읽기 시험(모르는 종류 버림) → `ChatRoutine`·요약 틀 왕복 시험(옛 앱은 건너뜀) → 낱말 집합 고정 시험(지금 값으로 초록).
2. M2: `sanitizeNextActions` 표 시험(빨강) → 구현 → `aiBrain` 요약 시험(가짜 모델이 `nextActions`를 줌·깨진 값을 줌·실패 결과) → `features` 시험 → 지시문 시험 → 평가 예시.
3. M3: 경로 시험(앱을 열면 대화 칸, 옛 주소 넘김, `fill`)을 빨강으로 → 경로·탭 막대 → 빈 대화 첫 모습 시험 → 연습 서버 알약 → 바뀌는 시험(§B.7) 고침 → `HomeScreen` 지움.
4. M4: 띠 위젯 시험 → 띠 → "그 업무로" 세 갈래 시험 → 다른 곳 업무 기록 시험 → 도착 위치 시험(알림 탭, [답하기], 다시 켜기) → 새 결과 점 시험.
5. M5: 결과 블록 시험(약속·3줄·N개 더·해야 할 일에서 칩 것 뺌·미확인 줄) → 칩 실행 시험(가짜 캘린더·가짜 공유·가짜 지도·확인 카드 열림·조건 바꿔 다시 편집 상태) → 캘린더 없음 시트.
6. M6: 양식 칸 뽑기 전후로 `routines_test.dart` 그대로 통과 → 양식 카드 시험 → 알림 카드 시험 → [알림 만들기] 칩 시험 → 접근성·대비 시험 → 개인 정보 시험(저장된 JSON에 결과 글 없음).

## §D 검증 명령과 완료 확인

progress의 AC 결과표는 AC 행 단위(AC-001 (a)~(g), AC-002의 띠 행 등 기호·행 번호)로 적는다. REQ-002(M3 경로 + M4 띠·[답하기])·REQ-009(M4)·REQ-016(M1 공유 글 + M5 칩)처럼 여러 마일스톤에 걸친 AC는 마일스톤마다 통과한 행과 남은 행을 나눠 적는다(감사 2회차 N3).

```bash
cd /Users/jason/Documents/Jason-Danmuzi/wt-chat-003
(cd packages/kolbi_core && dart test && dart analyze)
(cd packages/kolbi_ui && flutter test)
(cd app && flutter test)
flutter analyze
(cd server && npx vitest run && npx tsc --noEmit && npm run eval -- --offline)
# AI 우선·개인 정보 고정(REQ-023·024)
# (AI 우선 글 규칙 없음은 grep이 아니라 kolbi_core·앱 구조 시험이 파일 전체의 `RegExp(`·`.contains(`를 봄, AC-023, 감사 N6)
git diff 664015d -- packages/kolbi_core/lib/src/chat/chat_commands.dart packages/kolbi_core/lib/src/chat/chat_approval.dart packages/kolbi_core/lib/src/routines/reminder_intent.dart   # 빈 출력
git diff 664015d --stat -- app/pubspec.yaml server/package.json   # 빈 출력(새 의존 없음)
```

완료 확인(번호 없음): §A.1의 연습 서버에 `nextActions`가 든 끝난 업무를 넣은 `DATA_FILE`로 띄우고, 디버그 웹 빌드(Chrome)에서 소유자가 본다: 앱을 열면 대화 칸, 네 칸 알약, 빈 대화 첫 모습, 연습 서버 알약, 업무를 만들면 고정 띠, 띠를 누르면 그 카드로, 업무 탭에서 만든 업무가 대화에 나타남, 끝난 카드의 결과 블록과 칩, [다시 걸기]·[조건 바꿔 다시]가 확인 카드를 엶, [결과 공유] 안내 줄, 알림 부탁이 양식 카드, 저장 뒤 알림 카드의 켜기·끄기. 웹에는 기기 캘린더가 없으므로 캘린더 칩은 INTG-001 가짜 모드(`--dart-define=KOLBI_FAKE_CONNECTIONS=true`)로 본다.

## §E 위험(실행)

| 위험 | 대응 |
|---|---|
| 경로 옮기기에서 옛 주소의 `extra`가 사라짐 | §A.3-2에서 먼저 확인, 셸 provider로 넘김 |
| `assistant_screen.dart`(1543줄)를 여러 마일스톤이 고쳐 충돌 | 마일스톤마다 한 번에 하나의 영역(M3 칸 방식, M4 띠 자리, M5 `_taskActions`, M6 알림 부탁)만 고침 |
| 서버 변경이 소유자 개발 서버를 다시 시작함 | §A.1, 병합 시각 협의 |
| 칩 줄이 좁은 화면·큰 글자에서 넘침 | 줄 바꿈(`Wrap`), 360 폭·배율 1.5 시험(AC-025) |
| 알림 양식 칸을 뽑다 ROUTINE-001 동작이 바뀜 | 뽑기 전후 `routines_test.dart` 그대로 통과를 M6 첫 단계로 |
