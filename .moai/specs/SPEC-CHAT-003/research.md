# SPEC-CHAT-003 조사 기록

모든 줄 번호는 base `664015d`(main) 기준이며 이 작업 트리(`wt-chat-003`)에서 직접 읽거나 grep으로 확인했다. 외부 페이지는 읽지 않았다(이 SPEC은 새 의존이 없다).

## R1. 코드에서 확인한 지금 상태

### R1.1 셸과 경로

- 탭은 `AppTab` 네 값 `today('/')`·`tasks('/inbox')`·`history('/history')`·`me('/me')`(`app/lib/shell/routes.dart:36-45`). 탭 막대는 오늘·업무·[비서 단추]·기록·내 정보(`app/lib/shell/tab_scaffold.dart:196-229`), 비서 단추 키 `assistant-button`(`:321`), 라벨 배율 상한 1.3(`:143`), 업무 배지는 `taskGroupsProvider.badgeCount`(`:104`, 읽기 문장 `:211`).
- `TabScaffold`는 `Scaffold`가 아닌 `Material` + `Column`이고, 위 칸에 실제 높이를 `MediaQuery`로 넘긴다(`:107-127`). 승인 자리 높이 규칙이 이 높이를 쓴다.
- 라우터: `StatefulShellRoute` 네 가지, 첫 가지에 `/`(오늘)·`/calls/new`·`/plan`(`app/lib/shell/app_router.dart:35-61`), 비서는 셸 밖 `/assistant`와 아래 `plan`·`places`·`dial`(넘김)·`settings`·`new`(`:117-169`).
- 승인 알림 띠(`app/lib/features/calls/presentation/approval_listener.dart`): "비서가 맨 위"를 `router.state.uri.path == assistantLocation(router)`로 판정한다(`_assistantOnTop` `:45`, 대화 승인 건너뛰기 `:75`). 띠는 12초·`SnackBarBehavior.floating`·`HapticFeedback.heavyImpact`(`:84-89`). `openAssistantForApproval`은 `startsWith('$assistant/')`로 "비서 아래 경로"를 가른다(`navigation.dart:59-77`). 대화를 `/`로 옮기면 두 판정이 모두 근거를 잃으므로 셸 판정 `isChatOnTop`으로 바꾼다(감사 1회차 M1, design §2).
- 하단 시트(감사 2회차 M1′, `grep -rn "showModalBottomSheet" app/lib`): 17곳, 그중 `useRootNavigator: true`는 3곳(`routine_sheet.dart`, `routine_detail_screen.dart`, `notification_consent_sheet.dart`)뿐이고 14곳은 부른 화면의 가지 Navigator에 뜬다. 대화 상자 5곳(`showDialog`)은 Flutter 기본값으로 루트에 뜬다(이 판의 기본값은 run 첫 확인). 대화 화면은 지금 셸 밖(루트)이라 `chat_menus.dart`의 시트 여섯이 전체 화면 위에 떴지만, 대화 칸이 셸 안으로 들어오면 떠 있는 알약과 처음 겹친다. 그래서 모든 하단 시트를 루트로 연다(design §3).
- 대화 기록은 동기로 읽힌다(`app/lib/features/assistant/conversation.dart:64-69`). 꺼진 앱 알림에서 기다릴 것은 업무 목록과 대화 칸 스크롤러뿐이다.
- 대화 보존 기간 기본값은 30일(`ChatRetention.days30`, `packages/kolbi_core/lib/src/chat/chat_retention.dart:11`, 모르는 값도 30일 `:24`).
- 이동 함수는 `navigation.dart`에만: `openTask`(`:20-28`), `openTab`(`:40-47`), `openAssistant`(`:51-56`), `openAssistantForApproval`(`:60-80`), `closeAssistant`(`:84-90`), 비서 아래 경로 넷(`:96-111`).

### R1.2 오늘 화면

- `HomeScreen`(`app/lib/features/calls/presentation/home_screen.dart:20`, 키 `today-screen` `:29`): 앱 막대(글자표, 실시간 점 `_LiveIndicator` `:105`, 설정), 날짜·인사(`todayDateLabel` `:91`, `todayGreeting` `:94-103`), 브리핑 카드(`today-briefing` `:199`, `:213`), 바로가기 넷(`:261-267`, 일정 관리·메일 확인은 누를 수 없음), 시뮬레이션 띠(`:350`), 이름 안내(`:376`), 확인이 필요해요·진행 중 각 2줄(`:224-239`), 최근 장소(`:135`, 누르면 `openAssistant(fill:)` `:48`).

### R1.3 대화 화면

- `AssistantScreen`(`app/lib/features/assistant/assistant_screen.dart`, 1543줄): 늘 짙은 테마(`KolbiTheme.immersive()` `:1141` 근처), 대화가 비면 지금의 음성·글 방식, 있으면 `_chatMode`(`:1224`). 닫기 `_close`(`:1123`), 위 막대(`:1190-1221`), 상태 칩은 "할 일이 있을 때만"(`_chipLabel` `:1167-1176`, 소유자 결정 2026-11-30).
- 알림 부탁: `reminderDraftFor(text)`면 시트를 엶(`:628-634`). 명령 해석 `chatCommandFor`(`:596`), 승인 중 해석 `chatApprovalCommandFor`(`:373`).
- 업무 카드 동작 묶음 `_taskActions`(`:311-319`): `redial: _chat.openConfirm`.
- "지금 할 일" 자리 한 칸과 85% 상한(`app/lib/features/assistant/chat_thread.dart:60`, `:335`, `:479-486`).
- 대화 제어기(`app/lib/features/assistant/conversation.dart`): `openConfirm`(`:190`), `finishStart`가 `ChatTaskStatus`를 더함(`:266-276`), `summary`(`:129`).

### R1.4 업무 카드와 후속

- `ChatTaskStatusCard`(`app/lib/features/calls/presentation/chat/task_status_card.dart:32`): 끝나면 [다시 걸기](`chat-task-redial-{ID}` `:279`)·[자세히 보기](`chat-task-detail-{ID}` `:105`)·요약 말풍선(`chat-task-result-{ID}` `:302`). 결과 글은 `maskCardNumbersForDisplay`를 지남(`:291`).
- 업무 상세의 후속(`app/lib/features/calls/presentation/widgets/follow_up_actions.dart:62-152`): [다시 걸기]·[요약 복사]·[공유]·[캘린더에 추가](INTG-001, 연결된 캘린더가 있을 때 `:131-145`)·[캘린더 파일 보내기].
- 결과 모델 `CallOutcome`(`packages/kolbi_core/lib/src/models/call_models.dart:238-279`): `result`·`source`·`summary`·`keyFacts`·`followUps`·`appointment`·`entities`. `followUps`는 글 목록이라 앱이 실행할 수 있는 모양이 아니다.
- `offersCalendarDraft`(`packages/kolbi_core/lib/src/follow_up.dart:45-50`), `buildShareText`(`:20-42`, 번호·통화 글·승인 의견·요청자 이름 없음).
- INTG-001 셸 함수: `openPlaceInMap`(`app/lib/shell/connections.dart:545`), `hasConnectedCalendarProvider`(`:445`), `openCalendarAddSheet`(`:738`).
- 업무에는 장소 주소·카카오 장소 ID가 없다(`call_models.dart`의 `CallTask` 필드). 지도 칩은 상대 이름으로 검색 링크를 연다.

### R1.5 반복 알림

- 시트 `showRoutineSheet`(`app/lib/features/routines/routine_sheet.dart:31`), 저장 검사(`:120-175`: 요일 하나 이상, `openUrlCheck`, 409·`routine_limit` 문장), 저장 뒤 알림 권한 안내 `afterRoutineCreated`(`app/lib/features/routines/notification_consent_sheet.dart:72`).
- 제어기 `pause`·`resume`(`app/lib/features/routines/routines_controller.dart:110-112`), 다음 시각 `nextOccurrence`(`packages/kolbi_core/lib/src/routines/next_occurrence.dart:18`).
- 알림 탭: 예약 통화 알림은 `openAssistant`(`app/lib/shell/routine_feed.dart:93-96`), 반복 알림은 정한 곳 열기 또는 반복 상세(`:98-133`).

### R1.6 기록과 저장

- 진행 상태 항목은 `taskId`·`targetName`만 저장(`packages/kolbi_core/lib/src/chat/chat_entries.dart:255-274`). 요약 틀 `SummaryKind`(`:187-203`).
- 모르는 종류·깨진 항목은 읽을 때 건너뜀(`packages/kolbi_core/lib/src/chat/conversation_store.dart:113`, `:141`). 새 종류를 더해도 옛 앱이 깨지지 않는다.

### R1.7 업무 만들기 자리

- `createWithOneResend`(`app/lib/features/calls/presentation/chat/chat_call_start.dart:41`)를 부르는 곳 셋: 대화(`:93`), 계획 카드 화면(`app/lib/features/calls/presentation/plan_card_screen.dart:104`), 직접 만들기(`app/lib/features/calls/presentation/new_call_screen.dart:70`). 대화 밖 두 곳은 대화 기록에 아무것도 남기지 않는다.

### R1.8 서버

- 요약 스키마 `OutcomeSchema`(`server/src/brain/aiBrain.ts:45-55`), `appointment`는 `z.unknown()`이라 깨져도 요약 전체가 실패하지 않음(`:50-51`, 확정 `:71-72`, `:220-224`). 지시문 `SUMMARY_SYSTEM_PROMPT`(`server/src/brain/prompts.ts:130`). 결과 타입(`server/src/domain/types.ts:90-104`). `features`(`server/src/http/app.ts:208-218`). 반복 일정 검사 `RoutineScheduleBody`(`server/src/http/schemas.ts:138`). 전화번호 가림 `maskPhoneNumbers`(`server/src/domain/intake.ts:31`).
- 규칙 해석기의 `followUps`는 정해진 문장(`server/src/brain/heuristicBrain.ts:78`, `:95`)이다.

## R2. 소유자 요청과 참고 화면

- 소유자 요청(2026-11-30, CHAT-005 계획 때): 대화와 비서가 처리한 업무를 채팅창 안에서, UI의 세세한 편의성·직관성으로 차별화.
- 참고 화면(CHAT-005 `research.md` R2): 9번 "떠 있는 알약 아래 탭(대화·탐색·받은 함·내 정보, 대화가 켜짐) — 대화가 첫 화면", 6번 "통화 뒤 비서의 긴 요약 + 다음에 무엇을 할지 묻는 문장". CHAT-005는 9번과 6번의 "다음 행동"을 이 SPEC으로 넘겼다(CHAT-005 `research.md` R3 표, `spec.md:68-69`).
- 2026-11-29 소유자 결정: 아래 탭 막대 유지, 첫 칸 "오늘"을 대화로(요약 문서 0.0.2 OD-1). 이 SPEC OD-1 (A)는 그 결정 안에서 가운데 비서 단추를 없애는 안이다. 참고 화면에도 가운데 단추가 없다.

## R3. AI 우선 원칙과 이 SPEC의 경계

- 12 §1.2: 의도·엔티티·요약은 서버 AI, 앱 규칙은 안전·개인 정보·돈 관문만. 옮길 규칙 표의 세 낱말표(`chatCommandFor`·`chatApprovalCommandFor`·`reminderDraftFor`)는 SRV-002 대상.
- 그래서 이 SPEC은 (1) 낱말표를 늘리지 않고(REQ-023, AC-023 diff 빔), (2) "해야 할 일" 글에서 실행할 행동을 알아내는 일을 앱 규칙이 아니라 서버 요약 AI에 맡긴다(`nextActions`, OD-5 (A)). 결정적 코드는 실행 조건(약속 있음, 연결, 상대 종류, 끝난 상태)과 관문(가림, 승인, 통화 관문, 공유 확인)에만 쓴다.
- 서버 요약은 이미 끝난 통화마다 한 번 부르므로 필드를 더해도 호출 수는 같다. 출력이 조금 길어지는 비용은 12 §4 R-21의 대응(평가 세트, 제한 시간)으로 본다.

## R4. 승인 등급(12 §2.13)

| 후속 | 등급 | 확인 단계 | 근거 |
|---|---|---|---|
| 캘린더에 넣기 | R1 | INTG-001 미리 보기의 [추가] | 12 §2.12·§2.13, INTG-001 OD-7 |
| 다시 걸기·조건 바꿔 다시 | (통화 관문) | 확인 카드 → 카운트다운 → `startCallFromChat` | CHAT-001 |
| 알림 만들기 | R1 | 양식 카드 [저장] | ROUTINE-001 |
| 결과 공유 | R2 | 운영체제 공유 시트에서 사용자가 받는 곳을 고르고 보냄 | 12 §2.13 "공유·보내기 R2". 앱이 직접 보내는 경로가 없음 |
| 지도에서 보기 | R0 | 없음(밖으로 나가는 것은 검색어뿐) | INTG-001 REQ-011 |
| 문자·메일 보내기 | R2 | — | MSG-001(이 SPEC 밖) |

## R5. 바뀌는 시험의 크기(grep, `app/test`)

| 키·이름 | 시험 파일(지원 파일 제외) | 곳 |
|---|---|---|
| `tabToday` | `shell_test`, `routines_test`, `places_test`, `assistant_test`, `accessibility_test` | 15 |
| `assistantButton` | `shell_test`, `live_call_test`, `chat_approval_test`, `assistant_test` | 10 |
| `todayScreen` | `shell_test`, `today_test`, `assistant_test` | 7 |
| `assistant-close` | `shell_test`, `chat_approval_test`, `chat_design_test`, `chat_countdown_test`, `chat_test`, `assistant_test`, `chat_attachment_test`, `chat_storage_test` | 12 |
| `today-briefing`, `shortcut-` | `assistant_test`, `today_test` | — |
| `openAssistant(` | 10 파일 | (함수 이름이 그대로면 고치지 않음) |
| `'/assistant` 경로(감사 1회차 S1) | `shell_test`, `chat_approval_test`, `routines_test`, `chat_test`, `chat_countdown_test`(9), `places_test`(11), `assistant_test`, `accessibility_test`, `autopilot_test`, `intake_flow_test`, `chat_task_card_test` | 38 |

`grep -rn "'/assistant" app/test | wc -l` = 38(이 작업 트리, 2026-12-03). `app/test/support/shell_support.dart:227-234`의 상수 셋을 바꾸면 대부분의 시작 줄이 따라온다. 뜻이 바뀌는 단언(탭 순서, 닫기, 오늘 대시보드 순서, 바로가기)은 plan §B.7에 적었다.

## R6. 이미 된 것(다시 만들지 않음)

| SPEC | 이 SPEC이 그대로 쓰는 것 |
|---|---|
| CHAT-001 | 확인·카운트다운 카드, "지금 할 일" 자리, 요약 틀, `openConfirm` |
| CHAT-002 | 승인 카드 우선, 초점 승인, [답하기] → 대화 |
| CHAT-004 | 기록 저장·보존·가림·지우기, 모르는 종류 건너뜀 |
| CHAT-005 | 위 막대, 알약 입력, 업무 카드 생애, 요약 말풍선, 똑똑한 스크롤·"새 메시지 N", `showTask` |
| SRV-001 | AI 요약·`appointment`·`entities`·`failureCode`, `features` 협상 |
| SCHED-001 | 예정 묶음, 예약 통화 알림, [시간 바꾸기]·[취소] |
| INTG-001 | 연결 관문, 캘린더 미리 보기·넣은 업무 기록, 지도 열기, `.ics` |
| FOLLOWUP-001 | `buildShareText`, `offersCalendarDraft` |
| ROUTINE-001 | 양식 칸·검사, 권한 안내, 반복 알림 탭 처리, `pause`·`resume` |

## R7. 확인하지 못한 것

- 시험 실행 기준선(run §A.3-1에서 잰다).
- 꺼진 앱을 알림으로 켤 때 업무 목록·대화 기록이 실제로 몇 초 안에 준비되는지(2초 한도가 충분한지).
- 다른 칸 화면 가운데 `padding.bottom`을 쓰지 않는 곳의 정확한 목록(run M3 첫 확인).
- go_router 18에서 옛 `/assistant/...` 넘김의 `extra` 보존(run §A.3-2).
- 떠 있는 탭 막대와 키보드·85% 자리의 실제 배치(run §A.3-3, 360×640).
- 실제 AI 모델이 `nextActions`를 얼마나 알맞게 고르는지(가짜 모델 시험만 함, 소유자 `--live` 평가는 SRV-001 OD-2처럼 병합 뒤).
