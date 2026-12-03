# SPEC-CHAT-003 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_audit: review-1 FAIL 0.80 → 0.1.1 전부 반영; review-2 FAIL 0.85 (must-pass M1′ 하나, should S1~S4, nice N1~N5) → 0.1.2 전부 반영, review-3 PASS 0.88 → 0.1.3 조건 반영(S1, N1~N4)
spec_version: "0.1.3"
plan_complete_at: 2026-12-03
base_sha: 664015d   # main, Merge pull request #14 (INTG-001 completed)
branch: feat/SPEC-CHAT-003
worktree: wt-chat-003
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 25   # Tier L 상한과 같음
ac_count: 25    # AC 번호 = REQ 번호. 연습 서버·웹 검토는 plan §D 완료 확인(번호 없음)
milestones: 6   # M1 kolbi_core 순수 계산, M2 서버 nextActions, M3 대화를 첫 칸으로, M4 고정 띠·도착 위치, M5 결과·후속, M6 알림 카드·회귀·문서
planned_files:
  kolbi_core_new: 5       # 소스 2 + 시험 3
  kolbi_core_changed: 6   # follow_up.dart(공유 글 가림), chat_retention.dart·approval_comment.dart(번호 꼴 함수 하나로) 더함
  server_new: 3           # 소스 2(routines/schedule.ts 더함) + 시험 1
  server_changed: 8       # callService.ts·http/schemas.ts 더함, 시험 포함
  app_new: 10             # 소스 6 + 시험 4
  app_changed: 28         # 예상, plan §B.6 (0.1.1의 21 + 하단 시트를 루트로 여는 새 파일 7(14곳, connections.dart는 이미 셈), home_screen.dart 지움 포함). 시험 architecture_test.dart는 app_tests_changed에
  app_tests_changed: 18   # 예상, plan §B.7 (경로 단언 38곳·11파일, follow_up_test, architecture_test 더함)
scope_split: 한 SPEC 권장(OD-10 (A)). 나누면 M3·M4 / M5·M6+M2 사이
server_change: additive (요약 결과 nextActions, features next_actions)
new_dependency: none
open_decisions: 12   # OD-1(일부 2026-11-29 결정)~OD-12, 권장값: OD-11만 (B), 나머지 (A). 소유자 결정 대기
dev_server_coordination: required (D-11) — run은 따로 띄운 연습 서버만, 병합 때 소유자 tsx watch 재시작
committed: true
```

- 작성: manager-spec, 2026-12-03. 작업 트리 `wt-chat-003`(브랜치 `feat/SPEC-CHAT-003`, base `664015d`).
- 입력: 요약 문서 0.0.2; `docs/product/12_IMPLEMENTATION_PLAN.md` §1 표, §1.2(AI 우선과 옮길 규칙 표), §2.12, §2.13, §2.14, §2.17, §4(R-11·R-19·R-20·R-21), §5; `docs/product/11_ARCHITECTURE.md` §4.6~§4.8; 에픽 overview(CHAT-003 행, 실행 순서, D-1·D-6·D-11); SPEC-CHAT-005 spec·research·plan·progress(OD-1 (A)·OD-6 (A), 참고 화면 R2), SPEC-CHAT-002 spec·acceptance·progress("지금 할 일" 자리, 기다릴 때 상태 칩 숨김 결정), SPEC-CHAT-001 spec(REQ-002·003), SPEC-INTG-001 spec·plan·progress(모양, D-11 확인 방법); 앱 `shell/*`(라우터·경로·이동·탭·등록부·연결·반복 알림 탭), `home_screen.dart`, `assistant_screen.dart`, `chat_thread.dart`, `conversation.dart`, `task_status_card.dart`, `follow_up_actions.dart`, `confirm_card.dart`, `routine_sheet.dart`, `routines_controller.dart`, `new_call_screen.dart`, `plan_card_screen.dart`, `chat_call_start.dart`, `architecture_test.dart`, `support/shell_support.dart`; kolbi_core `call_models.dart`, `follow_up.dart`, `chat_entries.dart`, `conversation_store.dart`, `task_groups.dart`, `reminder_intent.dart`, `chat_commands.dart`, `chat_approval.dart`; 서버 `aiBrain.ts`, `prompts.ts`, `types.ts`, `app.ts`, `schemas.ts`, `intake.ts`, `heuristicBrain.ts`, `eval.ts`, `package.json`.
- 소유자 의도(오케스트레이터가 전달): 참고 화면처럼 대화와 처리한 업무를 채팅창 안에서, 세세한 편의성·직관성, AI 우선(앱 규칙 엔진 없음, 낱말표 셋을 늘리지 않음), 서버 변경 허용, 확인은 따로 띄운 연습 서버로만(D-11), 2026-11-29 결정(아래 탭 막대 유지, 첫 칸을 대화로).
- 확인한 것: `research.md` R1의 줄 번호·이름(이 작업 트리에서 읽고 grep), R5의 시험 키 개수(grep).
- 확인하지 못한 것: 시험 실행 기준선, go_router 옛 주소 넘김의 `extra` 보존, 떠 있는 탭 막대와 키보드·85% 자리 배치, 실제 AI의 `nextActions` 품질(`research.md` R7).
- 하지 않은 것: `server/.env` 읽기, 서버 시작, 패키지 받기, `.moai/config/gate.yaml` 수정, 기본 체크아웃 접근, push.
- 함께 고친 문서: 에픽 overview의 CHAT-003 행, 12 §1 표의 CHAT-003 행과 §2.13 상태 줄(계획 중, draft).

## 감사 1회차 반영(0.1.1, 2026-12-03)

- 입력: `.moai/reports/plan-audit/SPEC-CHAT-003-audit-1.md`(기본 체크아웃의 보고서, FAIL 0.80).
- 확인한 것(이 작업 트리에서 읽고 grep): `approval_listener.dart:45`·`:75`·`:84-89`, `navigation.dart:62`·`:111`(경로 접두 판정 둘), `chat_thread.dart:190-206`(`_unread`), `grep -rn "'/assistant" app/test` 38줄·11파일, `callService.ts:937`(요약 저장)·`this.log`, `http/schemas.ts:101` `RoutineScheduleBody`(내보내지 않음), `chat_retention.dart:56` `maskCardNumbersForDisplay`, `buildShareText` 시험은 `app/test/follow_up_test.dart`, `calendar_add_sheet.dart:25`, `server/src/store/taskStore.ts:101`.
- REQ·AC 수: 25·25 그대로(지적은 REQ-001·002·006·009·010·013·016·020에 합침). OD 10 → 12(OD-11 공유 글 전화번호, OD-12 `openAssistant`가 닫는 범위). OD-10은 (A) 그대로.
- 지적별 반영 위치는 spec HISTORY 0.1.1 행.
- 처리하지 않은 것: 없음. N1(한 REQ에 동작 여럿)은 REQ를 나누지 않고 REQ-001에 (a)~(f) 기호를 달아 AC 행과 짝지었다(상한 25 때문).
- 확인하지 못한 것: `SemanticsService` 공손한 알림을 위젯 시험에서 기록하는 방법(AC-006, Flutter 판에 따름), go_router 넘김의 `extra` 보존, 알약 배치 실측, 시험 기준선(모두 run 첫 확인).

## 감사 2회차 반영(0.1.2, 2026-12-03)

- 입력: `.moai/reports/plan-audit/SPEC-CHAT-003-audit-2.md`(FAIL 0.85, must-pass M1′ 하나).
- 확인한 것(이 작업 트리에서 grep): `showModalBottomSheet` 17곳(루트 3, 가지 14)의 파일·줄, 대화 상자 5곳, `showDatePicker`·`showTimePicker` 각 1곳(`schedule_time_sheet.dart:50`·`:68`, `routine_sheet.dart:18`), `_phonePiece`(`chat_retention.dart:47`)와 `_phoneToken`(`approval_comment.dart:43`)이 같은 꼴, `TargetKind`의 `business`·`person`·`unknown`(`intake_models.dart:26-29`), 보존 기간 기본값 `days30`(`chat_retention.dart:11`·`:24`).
- REQ·AC 수: 25·25 그대로(REQ-001 (c)·(d)·(g), REQ-002, REQ-009, REQ-016, REQ-019, REQ-023에 합침). OD 12 그대로, OD-1(대가에 시트 14곳)·OD-11(업체 판정 `business`만, 하이픈 없는 번호의 남는 위험) 문구만 바뀜.
- 지적별 반영 위치: spec HISTORY 0.1.2 행. 처리하지 않은 것 없음.
- 확인하지 못한 것: 루트로 띄운 시트 안의 `context`·셸 provider 사용(plan §A.3-4, run 첫 확인), `showDialog` 기본값의 이 Flutter 판 소스 확인, `goBranch` 직후 동작의 실행 확인.

## 계획 감사 3회차 PASS 0.88, 조건 반영(0.1.3, 2026-12-03)

- 입력: `.moai/reports/plan-audit/SPEC-CHAT-003-audit-3.md`(PASS 0.88, 계획 재작성 결함 없음).
- 반영: S1 공유 글 번호는 글 안에서 찾아 가림(조사·괄호 포함), N1 `showBottomSheet(` 금지와 양식 카드 날짜 드롭다운, N2 `isPhoneToken` "넓히지 말 것" 주석, N3 [요약 복사]도 같은 가림(의도), N4 통화 화면 위 `openAssistant`는 통화 화면을 닫음(통화는 계속, 대화 칸 카드에서 다시 봄). 위치는 spec HISTORY 0.1.3 행.
- 확인한 것: `follow_up_actions.dart:163-166` `_copy`가 `buildShareText`를 클립보드로 넘김(grep·읽기).
- REQ 25·AC 25·OD 12 그대로. 열린 결정 12개는 run 전에 소유자가 정한다(plan §A.2).

## §E.2 Run-phase Evidence

### 소유자 결정(2026-12-03)

| OD | 결정 | 요지 |
|---|---|---|
| OD-1 | (A) | 떠 있는 알약 네 칸(대화·업무·기록·내 정보), 비서 단추 없앰, 대화 칸 = 비서(닫기 없음), `/assistant`는 옛 주소, 하단 시트 14곳 루트 Navigator |
| OD-2 | (A) | 빈 대화 첫 모습에 날짜·인사·최근 장소 칩·이름 안내, 진행·승인은 고정 띠, 바로가기 넷 없앰, 위 막대 "연습 서버" 알약 |
| OD-3 | (A) | 결과 블록은 업무 카드 아래 |
| OD-4 | (A) | 후속 여섯(캘린더 R1·다시 걸기·조건 바꿔 다시·알림 R1·공유 R2·지도 R0) |
| OD-5 | (A) | 서버 AI `nextActions` 최대 3개 + 구조 대체 |
| OD-6 | (A) | 반복 알림은 "지금 할 일" 자리 양식 카드, 저장 뒤 알림 카드 |
| OD-7 | (A) | 고정 띠는 할 일 있을 때만 |
| OD-8 | (A) | 대화 밖에서 만든 업무도 대화에 기록 |
| OD-9 | (A) | 알림을 누르면 그 업무 카드로 |
| OD-10 | (A) | 한 SPEC |
| OD-11 | (B) | 업체(`business`)만 "전화 {상대 번호}" 줄·글 속 그 번호 남김·다른 번호 가림, 사람·모름은 모두 가림, 카드 번호는 늘 가림 |
| OD-12 | (A) | `openAssistant`는 대화 가지만 처음 위치로 |

### 진행 표

| 단계 | 상태 | 커밋 |
|---|---|---|
| 결정 기록(문서) | 끝 | c018992 |
| run 첫 확인(§A.3) + 기준선 | 끝 | M1 커밋에 기록 |
| M1 kolbi_core | 끝 | 6f5c869 |
| M2 서버 `nextActions` | 끝 | b2bf9bd |
| M3 대화를 첫 칸으로 | 끝 | 566964b |
| M4 고정 띠·도착 위치 | 끝 | f981a13 |
| M5 결과·후속 | 끝 | ac03a20 |
| M6 알림 카드·회귀·문서 | 끝 | d579478 |

### 기준선(HEAD c018992, 이 트리, 2026-12-03)

원문: `.moai/state/verify/SPEC-CHAT-003/baseline/`.

| 명령 | 결과 |
|---|---|
| `cd packages/kolbi_core && dart test` | `+412: All tests passed!` exit 0 |
| `cd packages/kolbi_core && dart analyze` | `No issues found!` exit 0 |
| `cd packages/kolbi_ui && flutter test` | `+95: All tests passed!` exit 0 |
| `cd app && flutter test` | `+603: All tests passed!` exit 0 |
| `cd server && npx vitest run` | `Test Files 42 passed (42)`, `Tests 801 passed (801)` exit 0 |
| 루트 `flutter analyze` | `1 issue found` info `app/test/support/fakes.dart:67:5 use_null_aware_elements` (exit 1, 기준선과 같음) |

INTG-001 sync 측정값(앱 +603, kolbi_core +412, kolbi_ui +95, 서버 801, analyze info 1건)과 같다.

### run 첫 확인(plan §A.3)

1. 기준선: 위 표. 같음.
2. go_router 18.1.4 넘김의 `extra`: `configuration.dart` `_getNewMatches`가 `findMatch(uri)`로 새 경로를 만들며 `extra`를 넘기지 않는다(`~/.pub-cache/hosted/pub.dev/go_router-18.1.4/lib/src/configuration.dart:571-580`). 넘김에서 `extra`는 잃는다. 계획이 미리 정한 대로(design §2) 채울 문장은 `pendingChatFillProvider`로 넘기고, 옛 `/assistant/plan`의 초안은 대화 칸으로만 보낸다(AC-002는 초안 없는 넘김만 요구). 계획과 맞음.
3. 알약 배치 실측: M3에서 위젯 시험(AC-001 (c)·(d), AC-025 승인 높이)으로 잰다(아래 M3 기록).
4. 루트로 띄우는 시트 14곳의 빌더: `Navigator.of(context).pop`·`Navigator.pop(context, …)`만 쓰고(시트 자신의 `context`라 루트 Navigator를 찾음), `ScaffoldMessenger.of`·`TabScrollScope`·`GoRouter.of`·가지 전용 `InheritedWidget`을 쓰는 곳은 없다(grep). 바꿀 것 없음. `showDialog`(`dialog.dart:1628`·`:1713`), `showDatePicker`(`date_picker.dart:211`), `showTimePicker`(`time_picker.dart:3253`)의 `useRootNavigator` 기본값은 이 Flutter 3.50.1에서 `true`, `showModalBottomSheet`는 `false`(`bottom_sheet.dart:1298`).
5. `SemanticsService` 알림 기록: 앱은 `SemanticsService.sendAnnouncement`를 쓰고, `flutter_test`의 `tester.takeAnnouncements()`(`binding.dart:1652-1660` `CapturedAccessibilityAnnouncement`)로 시험에서 읽을 수 있다.
6. 꺼진 앱 2초 한도: `routine_feed.dart`의 `reminderListWait`(2초)를 그대로 쓴다(M4).
7. 아래 여백이 필요한 화면: M3에서 화면별로 정해 아래에 적는다.

blocker 없음.

### M3 기록

- 아래 여백이 필요한 화면(§A.3-7, 실측): 목록이 `padding.bottom`을 쓰지 않던 `me_screen.dart`·`history_screen.dart`·`inbox_screen.dart`·`settings_screen.dart`·`connections_screen.dart`·`new_call_screen.dart`·`place_search_screen.dart`에 `MediaQuery.paddingOf(context).bottom`을 더함. `call_detail_screen.dart`·`plan_card_screen.dart`·`routine_detail_screen.dart`는 아래 막대·`SafeArea`가 이미 여백을 씀. 업무 상세의 고정 승인 자리 상한도 `높이 − padding.bottom`으로 잼(2배 글자 360×640에서 승인 띠가 화면 밖으로 밀리는 문제를 시험이 잡음).
- "지금 할 일" 자리 85% 상한: 대화 칸 몸통이 `SafeArea` 안이라 `ChatThread`의 `LayoutBuilder` 높이가 이미 알약 여백을 뺀 값이다. `chat_thread.dart:335`는 바꾸지 않음(시험 `chat_design_test` 세 크기에서 `room = 높이 − 68`으로 확인).
- 알약 실측: 높이 60 + 아래 간격 8 = 68(+ 기기 아래 안전 영역). 360×640에서 대화 입력 막대 아래 끝 572, 알약 572~632.
- 시험 고친 곳(지운 시험 없음): 경로 단언 `/assistant…` → `/`·`/plan`·`/places`·`/chat/settings`, `assistantButton` → `openChat`(= `openAssistant`), `assistant-close` → 업무 칸 누르기, `tabToday`·`todayScreen` → `tabChat`·`chatScreen`, 오늘 화면을 보던 시험(`today_test` 둘, `approval_flow_test` 둘, `assistant_test` "today hands…", `accessibility_test` 넷, `font_overflow_test`, `inbox_test`, `shell_test` 셋)은 빈 대화 첫 모습·업무 칸 기준으로 바꿈. 시험 경우를 뺀 곳 둘(이유): `assistant_test` "stopping or leaving"의 (3) 시스템 뒤로 — 대화 칸은 가지의 첫 화면이라 닫을 화면이 없음. `chat_countdown_test`의 시스템 뒤로 두 경우는 "앱이 뒤로 감(paused)"을 함께 보내도록 바꿈(안드로이드에서 첫 화면 뒤로 = 앱이 배경으로).
- 새 시험: `app/test/chat_first_screen_test.dart`(20개), `architecture_test.dart` 루트 시트 구조 시험 1개.

### M4 기록

- RED: `.moai/state/verify/SPEC-CHAT-003/red/m4_pinned.txt`(`recordTask` 없음으로 컴파일 실패). GREEN: `app/test/chat_pinned_test.dart` 20개.
- 띠(`shell/chat_pinned_bar.dart`), 목록 시트(루트 Navigator), "그 업무로" `showTaskInChat`(`shell/chat_tab.dart`), 다른 곳 업무 기록 `recordTaskInChat`(`new_call_screen.dart`·`plan_card_screen.dart`, 상세 [다시 걸기]는 계획 카드를 지나므로 같은 길), 예약 통화 알림 탭이 `showTaskInChat`, 새 결과 점(`chatResultDotProvider`)과 "새 결과 N"(`chatUnseenResultsProvider`, `ChatThread`의 `_unread`와 따로).
- 꺼진 앱 알림: 기록(동기)에 항목이 있으면 목록을 기다리지 않고 스크롤 요청(`chatScrollRequestProvider`), 목록은 `reminderListWait`(2초)까지 기다려 승인 대기면 초점 승인. 없으면 2초 뒤 상세(시험 둘).
- AC-002 띠 행(메뉴 시트 위 띠 없음, 계획 카드 위 띠와 [답하기], 다른 칸 띠 한 번)은 M3에서 이미 구현돼 시험이 처음부터 초록(회귀 고정).

### M5 기록

- RED: `.moai/state/verify/SPEC-CHAT-003/red/m5_follow_up.txt`(15개 실패). GREEN: `app/test/chat_follow_up_test.dart` 15개.
- 결과 블록·칩 줄 `features/calls/presentation/chat/task_result_block.dart`(업무 카드 요약 말풍선 아래), 칩 실행: 캘린더(연결 있으면 INTG-001 미리 보기, 없으면 [캘린더 연결하기]·[일정 파일 받기] 시트, 넣은 뒤 요약 `calendarAdded`·칩 "캘린더에 넣음"), [다시 걸기]·[조건 바꿔 다시](확인 카드, `ConfirmPrompt.editGoal`로 부탁할 일 칸이 열리고 커서 끝), 공유(첫 번만 안내 줄, `chat.shareNoticeSeen`, "대화 모두 지우기"에서 지움), 지도(상대 이름 검색 링크).
- 칩의 읽기 문장 "{label}, 단추"가 대화 항목의 의미 노드에 합쳐져 따로 읽히지 않던 것을 시험이 잡아 칩·머리줄 `Semantics`에 `container: true`.
- "+N개 더"는 카드의 [자세히 보기]와 같은 `openTask`를 카드에서 넘겨받음(기존 `chat_test`의 "chat 폴더에서 openTask는 task_status_card.dart 하나" 단언 유지).

### M6 기록

- RED: `.moai/state/verify/SPEC-CHAT-003/red/m6_routine.txt`(7개 실패). GREEN: `app/test/chat_routine_test.dart` 10개.
- 양식 칸 뽑기: `routine_sheet.dart`의 칸·검사·문장을 `routine_form_fields.dart`의 `RoutineForm`으로 옮기고 시트는 그것을 감쌈. 뽑은 뒤 `routines_test.dart` 그대로 11개 통과(뽑기 직후 실행). 날짜 고르기는 `DropdownButton` 대신 루트 Navigator로 여는 고르기 시트(`routine-day-sheet`, 칩 31개).
- 양식 카드는 대화 제어기의 대기 항목이 아니라 대화 칸 화면 메모리(`_routineForm`)에 둠(이유는 §E.2 다른 점 7). 승인 카드가 먼저, 새 부탁·[취소]면 요약 `cancelled`, 저장하면 `afterRoutineCreated` 뒤 기록에 `routine` 항목.
- AC-023 구조 시험(`architecture_test.dart`): `follow_up_chips.dart`·`task_result_block.dart`에 `RegExp(` 없음, `.contains(`는 칩이 짝지은 번호 집합(`paired`) 하나뿐, `startsWith(`·`endsWith(`·`indexOf(`·`split(` 없음.
- AC-024: kolbi_core `chat_routine_entry_test.dart`에 보존 기간(30일·7일)·날짜별·모두 지우기·제목 숫자 가림 시험 둘 더함.
- AC-025: `chat_follow_up_test.dart`에 지침 셋(띠·칩·알약, 짙은 대화 테마)과 360 폭 1.5배 칩 줄 바꿈 시험. 승인 카드 높이 시험(`chat_approval_test.dart` AC-017 "360x640 at x2")은 알약·띠가 있는 대화 칸에서 그대로 통과.
- 시험 고친 곳: `routines_test` "the assistant opens the routine sheet…" → 양식 카드(ROUTINE-001 REQ-017 단언), `chat_test`·`chat_countdown_test`의 알림 부탁 시트 단언 → 양식 카드. 시트를 닫으면 입력칸에 문장이 돌아오던 단언은 [취소] 뒤 요약 줄 단언으로 바꿈.
- 문서 개정: 03 §5.1 개정 메모, 04 §6 탭 칸 줄·§17.2 SCR-H01 없앰, 06 DR-2·DR-4 개정과 DR-17 새 행·화면 표, 11 §4.9 새, 12 §1 표 행·§2.13 상태 줄, 에픽 overview CHAT-003 행.

### 마지막 확인(HEAD d579478, 원문 `.moai/state/verify/SPEC-CHAT-003/final/`)

| 명령 | 결과 | 기준선 |
|---|---|---|
| `npm --prefix server test`(1회차) | `Test Files 43 passed (43)`, `Tests 822 passed (822)` exit 0 | 42 파일·801 |
| `npm --prefix server test`(2회차) | `Test Files 43 passed (43)`, `Tests 822 passed (822)` exit 0 | |
| `cd server && npx tsc --noEmit` | exit 0 | |
| `npm --prefix server run eval -- --offline` | summarize 12/12(새 `nextActions` 두 행), intake 17/19(SRV-001부터의 `callAt` 오탐 1·놓침 1), exit 0 | summarize 10/10 |
| `cd packages/kolbi_core && dart test` | `+445: All tests passed!` | +412 |
| `cd packages/kolbi_core && dart analyze` | `No issues found!` | 같음 |
| `cd packages/kolbi_ui && flutter test` | `+95: All tests passed!` | +95 |
| `cd app && flutter test` | `+677: All tests passed!` | +603 |
| 루트 `flutter analyze` | `1 issue found` — `app/test/support/fakes.dart:67:5` info 하나(exit 1) | 같음 |
| `git diff 664015d -- chat_commands.dart chat_approval.dart reminder_intent.dart` | 0 바이트 | |
| `git diff 664015d --stat -- app/pubspec.yaml server/package.json server/package-lock.json pubspec.lock packages/*/pubspec.yaml` | 0 바이트(새 의존 없음) | |

연습 서버 확인(8901, `env -i … CALL_PROVIDER=simulated PORT=8901 HOST=127.0.0.1 SCHEDULER_ENABLED=false DATA_FILE=<스크래치>/chat3-run/data.json npx tsx src/index.ts`, 확인 뒤 멈춤): `/v1/config` `realCalls: false`, `features`에 `next_actions`. 웹 검토용 데이터 `chat003-review-tasks.json`(끝난 업무 둘: 강남치과 `source: llm`·`result: success`·`appointment`·`nextActions` [add_calendar, set_reminder, share_result], 해피동물병원 `partial`·[call_again_changed, open_map, share_result])을 `GET /v1/tasks`가 그대로 내보냄을 확인.

### AC 결과표

| AC | 결과 | 시험(파일: 이름) |
|---|---|---|
| AC-001 기본 | PASS | `chat_first_screen_test`: "four tabs, the conversation first, no centre button"; `shell_test`: "tab bar shows four tabs, the conversation first, no centre button" |
| AC-001 (a) | PASS | `chat_first_screen_test`: "(a) the tasks badge reads its approvals" |
| AC-001 (b) | PASS | "(b) 360 wide at 1.5x: one-line labels, no overflow"; `accessibility_test` "shell screens…" 탭 라벨 1.5배 이하 |
| AC-001 (c) | PASS | "(c) the last row of every tab ends above the pill"(업무·내 정보), "(c) the approval alert floats above the pill" |
| AC-001 (d) | PASS | "(d) a keyboard hides the pill and keeps the device padding"(대화·내 정보), "(d) with a keyboard the input sits on it" |
| AC-001 (e) | PASS(부분) | "(e) tapping the selected chat tab goes to the newest line" — 다시 누르기 신호(`chatTabReselectProvider`)를 확인, 대화 목록 맨 아래 이동은 `ChatThreadScroller.toBottom` 연결로만 확인 |
| AC-001 (f) | PASS | "(f) wide screens centre a pill of at most 480" |
| AC-001 (g) 구조 | PASS | `architecture_test`: "every bottom sheet opens on the root navigator (SPEC-CHAT-003 AC-001 (g))"(RED `red/m3_root_sheets.txt`) |
| AC-001 (g) 시트 | PASS(부분) | "(g) a sheet covers the pill; tapping there keeps the tab"(메뉴 시트, 360×640·1.5배). 예약 시각·연락처 동의·캘린더 미리 보기 시트 각각의 단추 위치 행은 시험하지 않음 |
| AC-002 경로 | PASS | `chat_first_screen_test` AC-002 그룹 다섯(상세 유지, 계획 카드 닫힘·`fill`, 옛 주소 다섯, 닫기 없음·메뉴, `isChatOnTop` 단위) |
| AC-002 띠 행 | PASS | `chat_pinned_test` "AC-002 the approval alert follows isChatOnTop" 셋; `chat_approval_test` AC-011 "opened by its button, the head's banner closes" |
| AC-003 | PASS | `chat_first_screen_test` AC-003 둘, `today_test` "the empty conversation keeps date, greeting and recent places"·"a recent place fills the input without sending" |
| AC-004 | PASS | `chat_first_screen_test` AC-004 셋 |
| AC-005 | PASS | kolbi_core `pinned_status_test` 7개 |
| AC-006 | PASS(부분) | `chat_pinned_test` AC-006 다섯(없음, 순서, 승인 강조, 스크롤해도 제자리, 공손한 알림 한 번). 화면 읽기 순서 순회 행은 시험하지 않음(띠는 `OrdinalSortKey(0.5)`로 위 막대 다음) |
| AC-007 | PASS | `chat_pinned_test` AC-007 넷 |
| AC-008 | PASS | `chat_pinned_test` AC-008 둘 |
| AC-009 | PASS(부분) | `chat_pinned_test` AC-009 넷(알림 탭 카드·상세, 꺼진 앱 카드 대기 없이·없으면 2초 뒤 상세). 30줄 다시 켜기 맨 아래·승인 카드 자리·반복 알림 URL은 기존 시험(`chat_storage_test`, `chat_approval_test`, `routines_test`)으로만 |
| AC-010 | PASS(부분) | `chat_pinned_test` AC-010 둘(점·읽기 문장·"새 결과 1"·누르면 사라짐, 기록 밖·대화 칸 위에서는 점 없음). 계획 카드 위에서 끝난 경우·지우면 사라짐 행은 코드(`trackChatResults`)로만 |
| AC-011 | PASS | `chat_follow_up_test` AC-011 넷 |
| AC-012 | PASS | `chat_follow_up_test` "the stored entry keeps only the id and the name", 기존 `chat_task_card_test`(지워진 업무) |
| AC-013 | PASS | kolbi_core `follow_up_chips_test` 15개, `chat_follow_up_test` AC-013 둘 |
| AC-014 | PASS | `chat_follow_up_test` AC-014 둘("이미 넣은 일정" 흐름은 `calendar_add_test` 그대로) |
| AC-015 | PASS | `chat_follow_up_test` AC-015 셋(승인 카드가 자리에 있을 때 기다림 행은 CHAT-002 기존 시험으로만) |
| AC-016 | PASS | `follow_up_test` "share text masking (SPEC-CHAT-003 AC-016)" 다섯, `chat_follow_up_test` AC-016 |
| AC-017 | PASS | `chat_follow_up_test` AC-017 둘(열기 실패 뒤 웹 지도는 기존 `openPlaceInMap` 시험) |
| AC-018 | PASS | `chat_routine_test` "fills the form from the server; saving makes one" |
| AC-019 | PASS | `server/src/domain/nextActions.test.ts` 12개, `aiBrain.test.ts` "AiBrain summary nextActions" 넷 |
| AC-020 | PASS | `app.test.ts`(features·`GET /v1/tasks/:id`), `callService.test.ts` "next actions log" 둘, `prompts.test.ts` "summary prompt next actions", eval offline |
| AC-021 | PASS | `chat_routine_test` AC-021 일곱, `routines_test` 시트 시험 그대로 |
| AC-022 | PASS | `chat_routine_test` AC-022 둘 |
| AC-023 | PASS | 낱말표 diff 0 바이트, kolbi_core `chat_rules_frozen_test` 셋, `architecture_test` "the chip chooser and the result block hold no text rules" |
| AC-024 | PASS | kolbi_core `chat_routine_entry_test` 여덟 |
| AC-025 | PASS | `chat_follow_up_test` AC-025 둘, `chat_approval_test` AC-017(360×640·2배, 띠·알약 있는 대화 칸) |

### 계획과 다른 점

1. 채울 문장·글 방식 요청은 `pendingChatFillProvider`가 아니라 라우터에 붙은 `chatRequestsOf(router)`(`ValueNotifier`)로 넘김. `navigation.dart`의 이동 함수는 라우터만 받기 때문이고, 넘김(`/assistant`)도 같은 길을 씀.
2. `RouteNames`: `today` → `chat`, 비서 아래 이름 다섯을 없애고 `places`·`chatSettings`를 더함. `AppTab.today` → `AppTab.chat`.
3. 계획에 없던 `RootCoverObserver`·`isRouteShown`(`shell/route_cover.dart`): 대화 칸이 가지 안으로 들어가자 루트로 뜬 시트·대화 상자·다른 칸이 대화 칸 경로의 `isCurrent`를 바꾸지 않아, 카운트다운이 시트 밑에서 계속 세어 전화를 거는 일이 시험으로 드러남(`chat_storage_test` AC-010·012). 카운트다운 틱·말 승인 2초 타이머·장소 자동 고르기가 이 판정을 씀. 가려지면 다음 틱이 아니라 바로 멈춤.
4. 대화 칸을 떠날 때·돌아올 때 옛 "닫기·열기"가 하던 일: 받아쓰기 멈춤, 본 승인 목록 비움(꺼진 동안 만료 요약 없음), 보내지 않은 첨부 버림, 돌아오면 보존 기간 지우기와 승인 대기열 다시 확인.
5. 음성: 첫 칸이라 앱을 열 때 듣기 시작하지 않음(글 방식). `openAssistant(text: false)`는 빈 대화에서만 듣기. `AssistantController.start`가 글 방식에서 듣기로 갈 때 먼저 `idle`로 둠.
6. `chat_thread.dart:335` 85% 상한은 바꾸지 않음: 대화 칸 몸통이 `SafeArea` 안이라 이미 알약 여백을 뺀 높이를 받음.
7. 반복 알림 양식 카드는 kolbi_core의 대기 항목(`PendingEntry`)이 아니라 대화 칸 화면 메모리에 둠. 대기 항목은 `ChatPromptKind`가 필요하고, 그 값을 더하면 `chat_commands.dart`의 빠짐없는 `switch`를 고쳐야 해 낱말표 파일 diff 0 조건을 깸.
8. 이름 안내 카드를 요청 상자 아래로 둠: 360×640·2배 글자에서 날짜·인사 아래 이름 카드가 입력칸을 화면 밖으로 밀어 냄(`chat_test` 접근성 시험).
9. 업무 상세의 고정 승인 자리 상한을 `높이 − padding.bottom`으로(계획의 "아래 여백" 목록 밖). 2배 글자 360×640에서 승인 띠가 화면 밖으로 밀리는 것을 시험이 잡음.
10. kolbi_core 새 시험 파일 `chat_routine_entry_test.dart`(계획의 `chat_rules_frozen_test` 등 셋 외): `ChatRoutine`·`calendarAdded`·`isPhoneToken`·AC-024.
11. [조건 바꿔 다시]는 `ConfirmPrompt.editGoal`(kolbi_core `chat_entries.dart`)로 넘김(계획은 `confirm_card.dart` 인자).
12. INTG-001의 "지시문에 캘린더 말 없음" 서버 시험(`prompts.test.ts`)이 요약 지시문의 `add_calendar` 종류 이름만은 빼고 검사하도록 바꿈(캘린더 자료가 아니라 단추 종류 이름).
13. TDD 순서: M3은 루트 시트 구조 시험만 RED를 남기고 나머지 M3 시험(`chat_first_screen_test`)은 구현 뒤에 씀. M4의 AC-002 띠 행 셋은 M3 구현으로 처음부터 초록. M1·M2·M4·M5·M6은 RED 증거 있음(`red/`).
14. 서버 파일은 서식을 돌리지 않음: 서버에 서식 설정·스크립트가 없음. 앱·kolbi_core는 base에서 서식이 맞던 파일만 `dart format`(맞지 않던 파일을 돌리면 새 lint가 생겨 되돌림).
15. 시스템 뒤로: 대화 칸은 가지의 첫 화면이라 닫을 화면이 없음. `assistant_test` "stopping or leaving"의 (3) 경우를 뺐고, `chat_countdown_test` 두 곳은 뒤로 뒤 앱이 배경으로 가는(paused) 흐름으로 바꿈.
16. 시험 조정: `chat_task_card_test` 두 승인 시험 화면 높이 844 → 920(알약만큼), 장소 카드는 칸을 오가도 결과가 남음(옛 "닫고 다시 열면 결과 없음" 대신), `pumpDesign`에 `device` 인자, 결과 블록 줄은 개체 칩을 그리지 않음(서버 개체 구간은 요약 글에만 있음, 요약 말풍선은 그대로 칩).
17. "+N개 더"는 카드의 [자세히 보기]와 같은 `openTask`를 카드에서 받음(기존 `chat_test`의 "chat 폴더의 openTask는 task_status_card.dart 하나" 단언 유지).
18. 첫 커밋의 결정 기록은 INTG-001처럼 spec §5 표 상태와 HISTORY에 적음.
19. M3 첫 커밋 시도가 `git add` 실패로 삭제 한 개만 담겨 `git reset --soft HEAD~1`로 되돌린 뒤 다시 커밋함(밀어 넣지 않은 로컬 커밋, 작업 내용 손실 없음).

### 확인하지 못한 것

- 실기기(안드로이드 시스템 뒤로·키보드·떠 있는 알약 그림자, iOS 안전 영역), 실제 AI 키로 `nextActions` 품질(AC-019는 가짜 모델·녹음 답만), 웹 디버그 빌드로 소유자 화면 검토(오케스트레이터 몫).
- AC 표에서 "부분"으로 적은 행의 남은 줄.

## §E.3 Run-phase Audit-Ready Signal

```yaml
run_status: audit-ready
run_complete_at: 2026-12-03
head: d579478
commits: [c018992, 6f5c869, b2bf9bd, 566964b, f981a13, ac03a20, d579478]
ac: 25/25 PASS (부분 6행: AC-001 (e)·(g) 시트, AC-006, AC-009, AC-010 — 표 참고)
tests: {server: 822, kolbi_core: 445, kolbi_ui: 95, app: 677}
analyze: baseline info 1 (app/test/support/fakes.dart:67:5)
new_dependency: none
word_rule_diff: empty
review_data: /private/tmp/claude-501/-Users-jason-Documents-Jason-Danmuzi/f47de845-0cb4-4022-8df9-ac0384089423/scratchpad/chat3-run/chat003-review-tasks.json
```

## §E.2 보충 — 오케스트레이터 웹 검토 뒤 고침(2026-12-03, 커밋 2f6d577)

웹 검토 지적 둘을 시험부터 고쳤습니다. RED: `.moai/state/verify/SPEC-CHAT-003/red/review-server.txt`(서버 3개 실패), `red/review-app.txt`(앱 2개 실패). 확인 원문: `.moai/state/verify/SPEC-CHAT-003/review-fix/`.

1. `set_reminder`는 반복 알림만
   - 요약 지시문(`prompts.ts`)에 다음을 넣었습니다: "set_reminder is only for a REPEATING reminder the transcript asks for …; a one-time reminder before an appointment is not set_reminder — the appointment goes to add_calendar", label에 반복을 드러낼 것("매주 월요일 알림"), schedule은 반드시 넣을 것.
   - `sanitizeNextActions`는 이제 schedule이 없거나 반복 일정 검사(`RoutineScheduleBody`)를 통과하지 못한 `set_reminder`를 통째로 버립니다. 기존 시험 행 "schedule이 틀리면 schedule만 빠지고 제목은 남음"을 이 행으로 바꿨습니다.
   - 평가 세트에 s13("약속 전날 한 번 안내" 사례)을 더했습니다. 녹음 답에는 schedule 없는 `set_reminder`가 섞여 있고, 서버 검사가 이를 버려 기대 `[add_calendar]`와 맞습니다. summarize 13/13.
   - 대화 양식 카드에 "정한 날마다 되풀이해 알려 드려요. 한 번만 알릴 일정은 캘린더에 넣어 주세요." 줄(`chat-routine-repeat-note`)을 더했습니다. 제목 "반복 알림 만들기"는 그대로입니다.
   - 웹 검토용 예시 데이터(스크래치 원본 `chat003-review-tasks.json`)의 강남치과 `set_reminder`를 label "매달 검진 알림", monthly·5일·09:00으로 고쳤습니다.
   - **spec과 다른 점**: acceptance AC-019의 "`reminder.schedule`이 검사를 통과하지 못함 → `schedule`만 빠지고 제목은 남음" 행, REQ-018·AC-018의 "일정이 없으면 양식 기본값"과 어긋납니다.
     - 앱의 `followUpChipsFor`는 그대로 두어, 옛 데이터의 일정 없는 제안도 기본값 양식으로 엽니다.
     - spec·acceptance 문구는 manager-spec이 고쳐야 합니다(manager-develop은 본문을 고치지 않음).
2. 고정 띠 폭
   - design에는 띠 폭을 따로 정한 곳이 없습니다(design §4.3은 글과 누르기만 정함).
   - 그래서 대화 목록과 같은 `ResponsiveBody`(가운데, 최대 720)로 감쌌습니다. 시험은 1456×839에서 폭이 720 이하이고 가운데인지 봅니다.

확인 결과는 아래와 같습니다.

| 명령 | 결과 |
|---|---|
| `npx vitest run` | 43 파일·823 통과 |
| `tsc --noEmit` | exit 0 |
| `npm run eval -- --offline` | summarize 13/13, intake 17/19(기존과 같음) |
| 앱 `flutter test` | +679 통과 |
| 루트 `flutter analyze` | 기준선 info 1건 |

## §E.4 Sync-phase Audit-Ready Signal

```yaml
sync_complete_at: 2026-12-03
sync_commit_sha: e5d2f20
sync_status: completed
sync_audit: "audit-2 PASS 0.89 → completed"   # 고침 커밋 e830ad3, 기록은 아래 "sync 감사 1차 후속"
spec_version: 0.1.6
run_start_sha: 664015d   # 코드 기준선(main, INTG-001 completed 병합). 계획 커밋은 a999d56까지, 결정 기록 c018992
run_commit_sha: 0be63fb   # 웹 검토 고침 뒤 문서 맞춤(0.1.5). 이 sync 커밋 직전 HEAD
milestone_commits: [c018992 (소유자 결정), 6f5c869 (M1), b2bf9bd (M2), 566964b (M3), f981a13 (M4), ac03a20 (M5), d579478 (M6), 3fc85da (run 증거), 2f6d577 (웹 검토 고침), 3f4708c (고침 기록), 0be63fb (spec·design·acceptance 맞춤)]
route: B   # 작업 폴더 /Users/jason/Documents/Jason-Danmuzi/wt-chat-003의 feat/SPEC-CHAT-003, PR은 아직(병합은 소유자)
pushed_state: not-pushed
measured_by: "run 단계 기록에서 옮김. manager-docs는 시험을 다시 돌리지 않았고 .moai/state/verify/SPEC-CHAT-003/final/(head.txt = d579478)과 review-fix/(2f6d577 작업 트리)의 출력 끝줄, git diff, grep만 직접 읽음. 2f6d577은 app/lib 2·app/test 2·server 9 파일만 바꿔 kolbi_core·kolbi_ui 측정은 final/ 값 그대로. 2f6d577 뒤 커밋은 문서만 바꿈. sync도 문서만 바꿈"
server_tests_at_sync: "npx vitest run -> Test Files 43 passed (43), Tests 823 passed (823), exit 0 (review-fix/server_test.txt). 고침 전 final/server_test_1·2.txt 822 두 번, 기준 801"
server_typecheck_at_sync: "tsc --noEmit -> exit 0 (review-fix/server_tsc.txt, final/server_tsc.txt)"
server_eval_offline_at_sync: "npm run eval -- --offline -> exit 0 (review-fix/server_eval.txt). summarize 13/13(새 s13 '약속 전날 한 번 안내' 행 포함, 고침 전 12/12, 기준 10/10), intake 17/19(SRV-001부터 recorded/synthetic에 일부러 넣은 callAt 오탐 1·놓침 1), intake: contactQueries first: 4/4"
app_tests_at_sync: "flutter test -> 00:37 +679: All tests passed!, exit 0 (review-fix/app_test.txt; 고침 전 final/app_test.txt +677, 기준 +603)"
app_analyze_at_sync: "루트 flutter analyze -> 1 issue found, exit 1 (기준선 info app/test/support/fakes.dart:67:5 use_null_aware_elements 그대로, 새 문제 0; review-fix/analyze.txt, final/analyze.txt)"
kolbi_core_tests_at_sync: "dart test -> 00:01 +445: All tests passed!, exit 0 (final/kolbi_core_test.txt, 기준 +412). dart analyze -> No issues found!, exit 0 (final/kolbi_core_analyze.txt)"
kolbi_ui_tests_at_sync: "flutter test -> 00:02 +95: All tests passed!, exit 0 (final/kolbi_ui_test.txt, 기준 +95). kolbi_ui 변경 없음"
acceptance_distinct_ac_ids: 25   # AC-001~AC-025, REQ/AC 25/25
ac_result: "25 / 25 PASS (§E.2 AC 결과표). 시험으로 확인하지 못한 행: AC-001 (e) 맨 아래 이동·(g) 시트별 단추 위치, AC-006 화면 읽기 순서, AC-009 일부(기존 시험으로만), AC-010 일부(코드로만). acceptance.md 끝 sync 주석"
coverage: "재지 않음. 서버에 coverage 패키지가 없고 Dart 쪽도 없음(SRV-001·SCHED-001·INTG-001과 같음). 새 소스마다 전용 시험 파일이 있음(§E.2 AC 표)"
frontmatter_status_transitions:
  spec.md: in-progress -> implemented   # version 0.1.5 -> 0.1.6, updated 2026-12-03, HISTORY 0.1.6 행
spec_body_annotation:   # sync 커밋은 본문 요구사항·인수 기준을 바꾸지 않음
  spec.md: "HISTORY 0.1.6 행만(sync 기록, AC 결과, 측정, 의존, 커밋, 계획과 다른 점 19개 요약과 RootCoverObserver, 웹 검토 반영, 웹 검토, 알려진 한계)"
  acceptance.md: "끝에 sync 주석(AC 결과, 시험으로 확인하지 못한 행 다섯, AC-018·019 고침 행, 계획과 다른 점, 웹 검토로 본 AC, 알려진 한계)"
changelog_entry_position: not-applicable   # 저장소에 CHANGELOG.md 없음. 사용자에게 보이는 변화는 README「화면 구성」「대화로 부탁하기」「결과와 후속 행동」「반복 알림」에 적음
mx_scan: skipped   # 문서만 바꾼 sync. run이 단 @MX 표지(nextActions.ts sanitizeNextActions의 @MX:NOTE·@MX:SPEC 등)는 그대로
divergence:
  changed_files: "git diff --name-status 664015d..0be63fb (.moai 제외) -> 111개(추가 20, 지움 1(app/lib/features/calls/presentation/home_screen.dart), 고침 90), 6198 더함·1604 뺌. 영역별: server/src 19, server/eval 2, packages/kolbi_core 15, packages/kolbi_ui 0, app/lib 44, app/test 26, docs 5(03·04·06·11·12, run M6에서 고침). .moai 포함 118개, 7458 더함·1639 뺌"
  protected_paths: "git diff 664015d..0be63fb -- app/pubspec.yaml pubspec.lock server/package.json server/package-lock.json packages/*/pubspec.yaml -> 0 바이트(새 의존 없음, final/deps_diff.txt와 같음)"
  word_rules: "git diff 664015d..0be63fb -- packages/kolbi_core/lib/src/chat/chat_commands.dart packages/kolbi_core/lib/src/chat/chat_approval.dart packages/kolbi_core/lib/src/routines/reminder_intent.dart -> 0 바이트(final/wordrules_diff.txt와 같음, AC-023)"
  plan_deviations: 19   # 전문은 §E.2 "계획과 다른 점" 1~19. 웹 검토 고침 둘은 §E.2 보충
  notable_addition: "RootCoverObserver·isRouteShown(shell/route_cover.dart, 계획 밖). 루트 Navigator 관찰자로 루트 시트·대화 상자·다른 칸이 대화 칸을 가렸는지 판단해 카운트다운 틱·말 승인 2초 타이머·장소 자동 고르기를 바로 멈춤. 안전 쪽 보강이며 기준은 바꾸지 않음"
  test_notes:
    - "M3은 루트 시트 구조 시험만 RED, 나머지 M3 시험은 구현 뒤. M4의 AC-002 띠 행 셋은 처음부터 초록(회귀 고정). M1·M2·M4·M5·M6·웹 검토 고침은 RED 증거 있음(red/)"
    - "assistant_test 'stopping or leaving'의 시스템 뒤로 경우를 뺌(대화 칸은 가지의 첫 화면), chat_countdown_test 두 곳은 뒤로 뒤 paused 흐름으로 바꿈"
owner_decisions:
  - "OD-1~OD-12: 2026-12-03 소유자 결정, OD-11만 (B), 나머지 (A)(spec HISTORY 0.1.4)"
  - "plan-audit: 1회차 FAIL 0.80 -> 0.1.1, 2회차 FAIL 0.85 -> 0.1.2, 3회차 PASS 0.88(조건 반영) -> 0.1.3"
  - "웹 검토(2026-12-03): 지적 둘(set_reminder 뜻, 띠 폭)을 2f6d577에서 고친 뒤 다시 확인. 소유자 \"이어서 진행\", 고칠 것 없음"
  - "서버 다루기: run·sync는 server/.env를 읽지 않음. sync는 서버를 띄우거나 멈추지 않음. 검토용 연습 서버(8797)와 웹 앱(8790)은 오케스트레이터가 다룸. 소유자 개발 서버 8787은 건드리지 않음"
owner_screen_review:   # 2026-12-03, AI 키 없는 연습 서버, Chrome 1456×839, 예시 업무 데이터 파일. 화면 내용은 오케스트레이터가 확인해 전함
  - note: "첫 칸이 대화, 알약 네 칸(대화·업무·기록·내 정보), 위 막대 왼쪽 '연습 서버' 알약, 빈 대화 첫 모습(날짜·인사·최근 장소·예문)"
    decision: "확인(REQ-001·003·004, AC-001·AC-003·AC-004)"
  - note: "새 통화에서 고정 띠 '승인 대기 1' -> 승인 -> 통화가 끝나면 띠가 사라지고 결과 블록('알아낸 내용')과 구조 대체 칩 [결과 공유]"
    decision: "확인(REQ-005~007·011·013, AC-005~AC-007·AC-011·AC-013)"
  - note: "검토 탭에서만 대화 기록에 예시 업무 둘(강남치과, 해피동물병원)을 끼워 결과 블록(약속 줄·알아낸 내용 3줄 + '+2개 더'·해야 할 일)과 AI 칩(12월 5일 캘린더에 넣기·매달 검진 알림·결과 공유 / 월요일로 다시 걸기·지도에서 보기·결과 공유)"
    decision: "확인(REQ-011·013, AC-011·AC-013). 제품 코드는 바꾸지 않음. 연습 서버는 AI 요약이 없어 실제 업무로는 AI 칩이 보이지 않음"
  - note: "검토 중 발견: '하루 전 알림' 칩이 매일 반복 양식을 여는 뜻 불일치, 고정 띠가 화면 전체 폭"
    decision: "2f6d577에서 고침(set_reminder는 반복 알림만·schedule 필수·서버가 틀린 항목을 통째로 버림, 띠 폭은 대화 목록과 같게 ResponsiveBody 가운데 최대 720). 0be63fb에서 spec·design·acceptance를 맞춤(0.1.5)"
  - note: "다시 확인: [매달 검진 알림] -> 매월 5일 오전 9:00 양식과 반복 안내 줄 -> [저장] -> 대화 알림 카드('매월 5일 오전 9:00', '다음 알림 12월 5일(토) 오전 9:00', 켜짐 스위치, [고치기])"
    decision: "확인(REQ-018·022, AC-018·AC-022)"
known_limits:
  - "안드로이드 첫 화면의 시스템 뒤로(대화 칸이 가지의 첫 화면이라 앱이 배경으로 감, 기기 확인 전)"
  - "실기기 키보드·떠 있는 알약 그림자·iOS 안전 영역(위젯 시험 크기로만 확인)"
  - "실제 AI nextActions 품질(AC-019는 가짜 모델·녹음 답만)"
  - "키 없는 연습 서버에서는 AI 칩이 보이지 않음(구조 대체 칩만)"
  - "서버 변경이 main에 병합되면 소유자 tsx watch가 다시 시작됨"
  - "구분자 없이 붙여 쓴 번호는 공유 글에서 가리지 못함(OD-11 대가, design §6.4)"
  - "OD-11 (B)로 FOLLOWUP-001 OD-4('공유 글에 번호 없음')가 업체 상대에 한해 바뀜, 상세 화면 [공유]·[요약 복사]도 같이 바뀜"
  - "커버리지 수치 없음"
debt_carried:
  - "실제 AI 요약이 있는 서버로 nextActions 칩을 화면으로 본 적 없음(예시 데이터를 끼운 검토 탭만)"
handoff:
  - "SPEC-SRV-002: 낱말표 셋(chat_commands·chat_approval·reminder_intent)은 이 SPEC에서 늘리지 않음(12 §1.2 표 그대로). 대화 맥락 해석의 intent로 바꾸는 일은 SRV-002"
  - "소유자: 실기기 확인(시스템 뒤로·키보드·알약·안전 영역), 실제 AI 키로 nextActions 확인, 서버 병합 때 tsx watch 재시작"
owner_checks_pending: ["안드로이드 첫 화면 시스템 뒤로", "실기기 키보드·알약·안전 영역", "실기기 안전 영역에서의 하단 시트 가장자리", "실제 AI nextActions 품질", "서버 병합 때 tsx watch 재시작"]
docs_updated: [".moai/project/structure.md", ".moai/project/tech.md", ".moai/project/codemaps/{modules,dependencies,data-flow,entry-points}.md", ".moai/specs/EPIC-KOLBI-APP/overview.md", "docs/product/10_PRODUCT_PLAN.md", "docs/product/11_ARCHITECTURE.md", "docs/product/12_IMPLEMENTATION_PLAN.md", "README.md"]
```

### sync 감사 1차 후속(2026-12-03, 고침 커밋 e830ad3)

감사 보고서 `.moai/reports/sync-audit/SPEC-CHAT-003-audit-1.md`(HEAD 026f940, FAIL 0.84, Functionality 0.81)의 지적을 고쳤다. 시험을 먼저 쓰고 실패를 확인한 뒤 고쳤다(RED 원문 `.moai/state/verify/SPEC-CHAT-003/red/audit1-{m1,n1,n2,n3}.txt`). 확인 출력은 `.moai/state/verify/SPEC-CHAT-003/audit1-fix/`(`head.txt` = e830ad3)에 있다.

| 지적 | 고친 내용 | 시험 |
|---|---|---|
| M1 대화의 [다시 걸기]·[조건 바꿔 다시]에서 사람 상대가 사라짐 | `openConfirm`이 초안의 `targetKind`를 `ConfirmPrompt.targetKind`로 넘기고, 확인 카드는 `widget.prompt.targetKind ?? _draft.targetKind`를 씀(요청·`_currentDraft()`·[자세히 보기] 모두) | `chat_follow_up_test` "redial/changed, person/business: the request keeps the kind" 넷(캘린더 연결 가짜에 바쁜 일정 1개, `busy_times` 서버): 사람은 `targetKind == person`이고 `busyTimes` 없음, 업체는 `business`이고 `busyTimes` 있음. "[자세히 보기] to the plan card keeps a person a person". RED: 네 시험 모두 `Actual: <null>` |
| S1 AC-015 행이 초안만 봄 | 같은 시험이 [이대로 시작] 뒤 나가는 요청의 `targetKind`까지 봄 | "a person stays a person in the new draft" |
| S1 시험으로 확인하지 못한 행 | AC-001 (e) 목록이 실제로 맨 아래로 감, AC-001 (g) 예약 시각·연락처 동의·캘린더 미리 보기 시트의 단추(360×640, 1.5배), AC-006 화면 읽기 순서, AC-010 계획 카드 위에서 끝남·지우기·대화 모두 지우기 | `chat_first_screen_test` "(e) scrolled up, a tap on the chat tab brings the newest line", 새 `chat_sheet_buttons_test.dart` 셋, `chat_pinned_test` "screen reader order: top bar, line, list, input, tabs", "ended under a plan card: the dot, gone when the card closes", "delete: the dot goes", "clear all: the dot goes". (e)와 읽기 순서 시험은 연결을 끊는 변이(`toBottom` 호출 제거, 띠 `OrdinalSortKey(0.5)`→`9`)에서 실패함을 확인하고 되돌림 |
| S2 코드맵·structure에 지운 `home_screen.dart` | `codemaps/modules.md`의 "쓰는 곳" 다섯 칸과 presentation 설명, `structure.md:216`의 예를 지금 코드에 맞춤(지금 `presentation`은 `data`를 직접 가져오지 않고, 직접 쓰는 곳은 `shell/`의 공급자) | 문서 |
| README:98 | 대화의 [다시 걸기]·[조건 바꿔 다시]와 거기서 연 계획 카드도 사람 상대를 이어받는다고 고침(고친 동작과 맞음) | 문서 |
| N1 칩 글의 카드 번호 | `task_result_block.dart` `_label`이 `maskCardNumbersForDisplay`를 거침 | "a card number in a server label is masked on the chip". RED: 칩에 "1234 5678 9012 3456"이 보임 |
| N2 모르는 종류만 오면 칩 없음 | `followUpChipsFor`가 읽은 목록이 비면(모두 모르는 종류) 구조 대체를 씀 | `follow_up_chips_test` "only unknown kinds from the server: the structural fallback". RED: `Actual: []` |
| N3 공백·점으로 나눈 번호 | `_phoneInText`가 하이픈·공백·점 가운데 한 가지로 일관되게 나눈 번호를 잡음(`0\d{1,2}([-. ])\d{3,4}\1\d{4}`, 앞뒤 숫자 아님). 업체의 자기 번호는 그대로 남김. 날짜 "2026.12.05"·시각은 꼴이 달라 잡히지 않음. 붙여 쓴 번호는 여전히 남는 한계로 README·11_ARCHITECTURE에 적음 | `follow_up_test` "numbers with spaces or dots are masked as well". RED: "010 9876 5432"가 그대로 나감 |
| N4 `/assistant` 넘김의 부수 효과 | 옮기지 않음. go_router 18.1.4의 최상위 `onEnter`로 옮기자 첫 탐색까지 모든 탐색이 onEnter 처리기를 지나며 셸 시험 11개가 Scaffold 없는 상태에서 리스너가 돌아 실패함(`audit1-fix/n4-onenter-attempt.txt`, 같은 시험은 원래 코드에서 `+28: All tests passed!`). 이유를 `app_router.dart`의 넘김 옆 주석에 적음. 두 번 올려도 대화 칸이 한 번 읽고 비우므로(`assistant_screen.dart` `_onChatRequest`의 `_requests.value = null`) 해가 없음 | 기존 `assistant_test`·`chat_test`·`shell_test` |

AC-001 (g) 시트 단추 행의 판정 방법: 세 시트 모두 단추가 화면 안이다. 예약 시각 시트 [적용]과 캘린더 미리 보기 [추가]는 알약과 같은 높이(예: 단추 572~624, 알약 572~632)에 있지만, 루트 시트가 셸 위에 그려져 알약은 시트 밑에 깔린다. 그래서 사각형 겹침 대신 "단추 가운데를 누르면 그 단추에 닿고 알약에는 닿지 않음"을 단언하고 한 번 누르면 동작이 한 번 일어남(적용된 시각, `contacts.requests == 1`, `inserted` 1개)을 본다. acceptance의 "알약과 겹치지 않음(`getRect`)"을 글자 그대로 재면 두 시트는 겹친다. 이것은 기준 본문을 바꾸지 않고 여기 적어 두며 재감사 판단에 맡긴다.

확인(`audit1-fix/`, 고침 커밋 e830ad3 기준): 서버 `npm --prefix server test` 두 번 모두 `Test Files 43 passed (43)`·`Tests 823 passed (823)`·exit 0, `npx tsc --noEmit` exit 0, `npm --prefix server run eval -- --offline` exit 0(summarize 13/13, intake 17/19, contactQueries first 4/4), 앱 `flutter test` `+694: All tests passed!`(감사 때 +679), kolbi_core `+446: All tests passed!`(+445)·`dart analyze` `No issues found!`, kolbi_ui `+95: All tests passed!`, 루트 `flutter analyze` `1 issue found`(기준선 info `app/test/support/fakes.dart:67:5`만, exit 1). 서버 코드는 바꾸지 않았다. 새 의존 없음, 낱말표 세 파일·`createWithOneResend`·확인 카드 관문·카운트다운은 그대로다.

## sync 감사 2차 PASS 0.89 → completed (0.1.7, 2026-12-03)

- 입력: `.moai/reports/sync-audit/SPEC-CHAT-003-audit-2.md`(PASS 0.89, 1차 FAIL 0.84). M1·S1·S2·N1-N3 fixed, N4 유지, 문서 N5·N6 정리.
- 최신 측정(감사 2차 보고 기준): 서버 vitest 823, 앱 `flutter test` +694, kolbi_core +446, kolbi_ui +95. 이 정리 커밋은 문서만 고쳐 다시 재지 않았다.
- N5: REQ-016·design §6.4에 넓어진 번호 꼴(하이픈·공백·점 가운데 한 가지로 끝까지 나눈 번호, 날짜·시각 제외, 업체 자기 번호는 숫자 비교로 남김). 알려진 한계는 "구분자 없이 붙여 쓴 번호는 가리지 못함"으로.
- N6: AC-001 (g) 판정 방법을 acceptance 본문에, 실기기 안전 영역의 시트 가장자리를 실기기 확인 목록에.
- 상태: spec `status: completed`(0.1.7), 에픽 overview·12 §1 표·§2.13 completed.
