# SPEC-CHAT-001 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_complete_at: 2026-11-29
base_sha: 5a008d0
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 23
ac_count: 23
planned_files: 33   # 새 파일 19, 고침 13, 삭제 1 (plan.md §B)
server_change: none
new_dependency: none
open_decisions: 0   # OD-1~OD-13 모두 2026-11-29 소유자 결정(OD-3은 권장안과 다름: 기기 저장 → SPEC-CHAT-004)
version: 0.1.3
plan_audit: "review-1 FAIL 0.82 → 0.1.2 반영; review-2 PASS-with-debt 0.90 (.moai/reports/plan-audit/SPEC-CHAT-001-review-2.md) → 0.1.3에서 N1~N5 반영(3차 감사 불요 판단, 감사자 의견)"
committed: false    # 계획 산출물은 아직 커밋하지 않음
```

- 작성: manager-spec, 2026-11-29. 기준 작업 트리 `main` `5a008d0`(AUTOPILOT-001 병합 직후).
- 나누기: 소유자 결정의 네 영역과 첫 화면 전환을 세 SPEC으로 나눔(OD-1 확정). 0.1.1에서 OD-3이 "기기 저장"으로 바뀌어 저장·보존·지우기를 작은 SPEC-CHAT-004(Tier M, 전체 문서)로 떼어 이 SPEC 바로 다음에 둠. SPEC-CHAT-002·003은 요약 문서.
- 0.1.3(2026-11-29): plan-audit 2차 반영. 실패 뒤에는 사용자가 다시 눌러야만 다음 요청·`network` 오류 안내와 목록 새로 읽기(N1), 낭독기 꺼짐→켜짐만(N2), 지워진 뒤 늦은 결과(N3), 수·줄 번호(N4), 도우미 복사(N5). 파일 33, REQ·AC 23/23 그대로.
- 0.1.2(2026-11-29): plan-audit 1차(FAIL 0.82) 반영. 보내는 중·결과를 대화 제어기로(M1), 입력칸 비우기와 입력·듣기 중 멈춤(M2), 기존 시험 변경표 보강(M3), SPEC-CHAT-004와 저장용 항목 약속 통일(M4), S1~S11. 파일 31 → 33개(`intake_flow_test.dart`, `request_intake.dart`), REQ·AC 23/23 그대로, Tier L 그대로.
- 0.1.1(2026-11-29): OD 13개 모두 결정 반영, REQ-001에 저장소 포트·직렬화·다시 그릴 때 안전 상태 추가, 파일 29 → 31개, REQ·AC는 23/23 그대로.
- 확인한 것: 인용한 줄 번호는 `5a008d0` 작업 트리에서 직접 읽어 맞춤. 시험은 돌리지 않음(계획 단계). 기존 시험 영향은 시험 파일을 읽어 판정함(`research.md` R4, `acceptance.md` AC-023 표 1).
- 확인하지 못한 것: 기존 시험 판정의 실행 확인, 대화 위로 계획 카드를 열었다 돌아올 때의 위젯 수명(`research.md` R6), 실기기 받아쓰기 지연.
- 읽지 않은 것: `server/.env`(규칙대로 읽지 않음). 개발 서버는 건드리지 않음.

## §E.2 Run-phase Evidence

### 사전 확인(pre-flight, 2026-11-29)

- 작업 트리 `wt-chat-001`, 가지 `feat/SPEC-CHAT-001`, `git rev-parse HEAD` → `454b630a61b641cf67b44f1dea557fb2cc1c0e00`, `git status --short` → 빈 출력.
- 기준선(출력 전문은 `.moai/state/verify/SPEC-CHAT-001/baseline/`):
  - `cd server && npm test` → `Tests  469 passed (469)`, exit 0
  - `cd app && flutter --suppress-analytics test` → `00:23 +202: All tests passed!`, exit 0
  - `cd app && flutter --suppress-analytics analyze` → `1 issue found` (info `use_null_aware_elements`, `test/support/fakes.dart:54:5`, 기준선 그대로)
  - `cd packages/kolbi_core && dart test` → `+54: All tests passed!`; `dart analyze` → `No issues found!`
  - `cd packages/kolbi_ui && flutter --suppress-analytics test` → `+72: All tests passed!`

### M1 — 명령 규칙표와 대화 항목(kolbi_core)

- RED: `dart test test/chat_commands_test.dart` → 컴파일 실패(`Type 'ChatCandidate' not found` 등), `.moai/state/verify/SPEC-CHAT-001/red/m1_chat_commands_red.txt`.
- GREEN: 같은 명령 → `+80: All tests passed!`(예시 표 68줄 + 직렬화·저장소 시험). `dart test` 전체 `+134`, `dart analyze` `No issues found!`.
- 이름 차이(설계와 다른 점): 진행 상태 저장 항목의 Dart 클래스 이름은 `ChatTaskStatus`다. `kolbi_core`에 작업 상태 열거형 `TaskStatus`가 이미 있어 같은 이름을 쓸 수 없다. JSON의 `kind`는 설계대로 `taskStatus`이고 필드(`taskId`, `targetName`)도 같다. `Summary`의 틀 종류 필드는 `template`이다(부모의 `kind` 문자열과 겹치지 않게). 생성자 인자 이름은 `kind`로 그대로 둔다.
- 이름으로 고르기: 설계 §4.3 예시 11("라 파스타로" → 두 곳 되묻기)을 맞추려고, 후보 이름 전체와 같으면 고르고, 짧은 낱말이 둘 이상의 이름에 들어 있으면 되묻고, 한 이름에만 들어 있으면 새 부탁으로 둔다(넓게 고르지 않는 쪽).

### M2 — 출입구, 대화 제어기, 카운트다운 카드, kolbi_ui 대화 틀

- 만든 파일: `app/lib/core/chat/conversation_store.dart`, `app/lib/shell/chat_cards.dart`(등록부·손잡이·콜백·결과 타입), `app/lib/features/assistant/conversation.dart`(`ConversationController`, 자동 해제 안 함, `beginStart`/`finishStart`/`claimFirstPresentation`), `app/lib/features/calls/presentation/chat/chat_call_start.dart`(단일 출입구 `startCallFromChat`), `.../chat/countdown_card.dart`, `packages/kolbi_ui/lib/src/widgets/chat_bubble.dart`·`chat_card.dart`(계획상 M3이던 kolbi_ui 틀을 카운트다운 카드가 쓰므로 M2로 당김; `KolbiChatNote`는 같은 `chat_bubble.dart` 안에 둠, 파일 수 그대로).
- kolbi_ui: RED `flutter test test/chat_widgets_test.dart` → `Method not found: 'KolbiChatCard'`(`red/m2_kolbi_ui_red.txt`), GREEN `+3`, 전체 `+75`.
- 정직하게 적음 — 카운트다운 카드 시험은 test-after였다: `chat_countdown_test.dart`의 카드 단위 시험(14개)은 구현 파일을 먼저 쓴 뒤 작성했다. 대신 안전 규칙마다 돌연변이 시험으로 "시험이 그 규칙을 실제로 잡는지"를 확인했다(구현의 한 줄을 지우고 시험이 실패하는지 본 뒤 되돌림). 출력: `red/m2_mutation_covered.txt`(가려짐 판정 삭제 → "a sheet or dialog over the card" 실패), `m2_mutation_gate_notice.txt`(출입구 안내 검사 삭제 → "the first call waits for the trust notice" 실패), `m2_mutation_begin_start.txt`(보내는 중 검사 삭제 → "the sending mark lets one request through" 실패), `m2_mutation_reader_transition.txt`(꺼짐→켜짐 조건 삭제 → 화면 낭독기 시험 실패). 처음 돌연변이 두 개(보내는 중, 낭독기)는 시험이 잡지 못해 시험을 보강한 뒤 다시 확인했다.
- M2 시점 검증: `flutter test` 전체 `+216: All tests passed!`, `flutter analyze` 기준선과 같은 1건.
- 계획과 다른 점: M2 시험은 비서 화면을 거치지 않는 카드 단위 시험(시험 안의 작은 호스트 위젯)이다. 비서 화면을 거치는 흐름 시험(이식 표 2)은 비서 화면 연결(M3) 뒤 같은 파일에 더한다.

### M3 — 대화 화면, 보내기 갈래, 확인·진행 상태·이름 양식·장소 후보 카드

- RED: `flutter test test/chat_test.dart` → 컴파일 실패 없이 16개 중 15개 실패(`red/m3_chat_test_red.txt`; 대화 배치·확인 카드 키가 없음). GREEN 뒤 16개 통과.
- 만든·고친 파일: `assistant_screen.dart`(`_submit`을 A.3대로: 사용자 말 → 입력칸 비움 → 명령표 → 새 부탁이면 `moveOn` → 알림 → 이름 양식 → 접수와 갈래; 빈 대화면 지금 화면, 아니면 대화 배치; 다시 열면 받아쓰기를 저절로 시작하지 않음; 비서 말·요약·대기 카드 머리 문장 알림), `chat_thread.dart`, `profile_card.dart`, `confirm_card.dart`, `task_status_card.dart`, `places/chat/place_candidates_card.dart`, `shell/request_intake.dart`(`requestIntakeResult` 추가, 기존 `requestIntake`는 감쌈), `shell/chat_cards.dart`(등록부에 카드 셋 추가).
- 계획과 다른 점(정직하게 적음): 장소 후보 카드를 M4가 아니라 M3에서 만들었다. 비서가 장소 선택 화면 대신 장소 카드를 열게 바꾸는 순간 `places_test.dart`의 도우미와 `:161`·`:500`이 깨지므로, 커밋마다 전체 시험을 통과시키려면 카드와 그 시험 변경을 같은 커밋에 둬야 했다. M4에는 장소 선택 화면의 자동 고르기 삭제와 장소 쪽 이식 시험이 남는다. 또 `autopilot_test.dart`의 M3·M4 묶음과 `:1406`의 SCR-A02 부분은 이 커밋에서 지웠다(SCR-A02가 아직 있어도 비서가 더는 그 화면을 열지 않아 깨지므로). 비서 경로의 이식 시험은 이 커밋에서 `chat_countdown_test.dart`의 "intake path" 묶음으로 옮겼고, 장소 경로 이식은 M4에서 한다.
- 기존 시험 판정(M1에서 하기로 한 "표 1이 맞는지" 확인을 실행으로 함): 비서 화면을 바꾼 직후, 시험을 고치기 전에 전체를 돌린 결과 깨진 시험은 `assistant_test` 8개(표의 `:206`·`:250`·`:354`·`:525`·`:588`·`:632`·`:680`·`:994`와 정확히 같음), `intake_flow_test` 3개(`:73`·`:96`·`:166`, `:182`는 통과), `shell_test` 1개(`:310`), `places_test`는 도우미 `openPlaces`를 쓰는 시험 전부(표의 도우미 변경으로 해결), `autopilot_test`는 표의 M3·M4·M5·`:307`. `routines_test.dart:411`은 수정 없이 통과. 표 밖의 시험 파일은 깨지지 않았다 → blocker 없음.
- 고친 기존 시험: 표 1의 줄만. `places_test.dart`의 도우미는 비서 입력칸에 문장을 적은 뒤(보내지 않음) `/assistant/places`를 시작값과 함께 엶 — 그래서 `:267`의 "[고치기] 뒤 입력칸에 문장" 단언이 수정 없이 통과한다. `autopilot_test.dart`는 import `:11`과 그 때문에 쓰지 않게 된 import 둘(`location_reader.dart`, `kolbi_ui`)을 지움.
- 이식 시험(`chat_countdown_test.dart` intake path 14개)은 이미 있던 단언을 옮긴 것이라 구현 뒤에 썼다(test-after). 처음 실행에서 모두 통과했다.
- M3 시점 검증: `flutter test` → `00:19 +229: All tests passed!`(`.moai/state/verify/SPEC-CHAT-001/m3_app_test.txt`), `flutter analyze` → 기준선 1건만.
- 서식: 새 파일과, 기준 커밋에서 서식이 맞던 고친 파일만 `dart format`. `intake_flow_test.dart`는 기준 커밋에서 이미 서식이 맞지 않아(`--set-exit-if-changed` 1) 서식을 적용하지 않음(D-5).

### M4 — 장소 선택 화면의 자동 고르기 삭제, 장소 경로 이식

- RED: 장소 경로 시험 9개를 `chat_countdown_test.dart`에 더한 뒤 실행 → "place selection opened directly never auto-picks" 1개 실패(장소 선택 화면이 아직 스스로 골라 SCR-A02를 엶), `red/m4_place_path_red.txt`. 나머지 8개는 M3에서 만든 장소 카드에 대한 시험이라 처음부터 통과(test-after, 이식한 단언).
- GREEN: `place_search_screen.dart`에서 `_autoPicked`, `_userActs`와 그 증가·비교, `onPointerDown` 감싸기, `_maybeAutoPick`, `currentServerInfo` 호출, 쓰지 않게 된 import 둘(`app_settings.dart`, `server_info.dart`)을 지움. `Listener`를 벗기면서 들여쓰기가 바뀌어 줄 수가 크게 보인다(동작 변경은 자동 고르기 삭제뿐).
- 검증: `flutter test` → `00:20 +237: All tests passed!`(`m4_app_test.txt`), `flutter analyze` 기준선 1건만.

### M5 — SCR-A02 삭제, 접근성, 남은 인수 기준, 연습 서버 시연 대본

- RED: `chat_test.dart`에 M5 묶음 3개를 더한 뒤 실행 → "SCR-A02 is gone"(파일이 아직 있음)과 "every chat card …"(목록 번호 글자 대비 1.17, 360×640·2.0에서 이름 양식 26px 넘침, 시험 쪽 실수 둘 — 0.5초 뒤 "5초" 문장, `paused→resumed` 잘못된 수명 주기 전이) 실패, `red/m5_red.txt`.
- GREEN: `auto_dial_screen.dart` 삭제, `navigation.dart`의 SCR-A02 이동 함수 넷 삭제, `app_router.dart`의 `assistant-dial`은 화면 없이 `/assistant`로 보내는 redirect만, `routes.dart` 주석. 접근성: 장소 후보 번호를 대비가 맞는 표(primaryContainer)로, `KolbiChatCard`는 머리·상태·본문을 함께 스크롤하고 버튼 줄만 고정, `ChatThread`는 대기 자리와 입력줄을 합쳐 높이의 85% 안에 두고 입력줄을 먼저 잰다(카드가 남은 자리를 씀).
- 접근성 시험의 범위(정직하게 적음): 네 지침은 800×2400·1.0에서 대화 배치·카드 4종·진행 상태 카드에 대해 통과한다. 360×640·2.0에서는 넘침 없음과 [취소] `hitTestable`만 단언한다. 그 크기에서는 카드 본문이 짧은 스크롤이 되고, 대비 지침이 스크롤 가장자리에서 잘린 글자를 그 아래 버튼 줄(인디고 배경)과 함께 재어 실패한다(실제 글자 색 대비 문제가 아님을 위치 디버그로 확인). `assistant_test.dart`의 몰입형 접근성 시험도 작은 크기에서는 지침을 건너뛰는 같은 나눔이다. AC-022 첫째 줄(네 지침)은 크기를 정하지 않고, 둘째 줄(360×640·2.0)은 넘침과 [취소]만 요구하므로 이 나눔으로 맞춘다.
- AC-011 넷째 줄에 맞춘 코드 변경: 대화 입력줄의 마이크 단추는 장소 카드의 "사용자 행동"으로 세지 않는다(REQ-019가 꼽는 것은 입력과 명령). 그래서 자동 고르기 대기 중 듣기 시작 → 카운트다운이 멈춤으로 열린다. 마이크는 여전히 세는 카운트다운을 멈춘다.
- 남은 인수 기준 시험을 더함: AC-007(7자리 번호, 1,001자), AC-009(확인 카드의 `network` 오류), AC-020(두 작업 중 하나만 바뀜, 불러오는 중, 불러오지 못함 — 저장소에 진행 상태 항목을 미리 넣어 확인), AC-011(자동 고르기 대기 중 듣기), AC-013(첫 통화 기기에서 음성 "걸어").
- 시연 대본 검증: 직접 띄운 연습 서버(`env -i PATH="$PATH" HOME="$HOME" CALL_PROVIDER=simulated PORT=8899 HOST=127.0.0.1 DATA_FILE=<scratchpad>/data.json npx tsx src/index.ts`, 끝난 뒤 종료하고 `lsof -iTCP:8899`·`pgrep`이 빈 출력임을 확인)에 `/v1/config`·`/v1/intake`·`/v1/places/search`·`/v1/tasks`를 보내 응답을 기록했다(`final/demo_server_probe.txt`). 그 응답을 그대로 가짜 저장소에 넣은 위젯 시험 3개("practice-server demo script")가 통과한다. 위젯 시험은 실제 HTTP를 쓰지 못하므로(`TestWidgetsFlutterBinding`) 앱이 실제 서버에 붙은 상태의 화면은 확인하지 않았다.

### 최종 검증(2026-11-29, 출력 전문 `.moai/state/verify/SPEC-CHAT-001/final/`)

| 명령 | 결과(마지막 줄 그대로) |
|---|---|
| `cd server && npm test` | `Tests  469 passed (469)`, exit 0 |
| `git diff --stat 5a008d0 -- server/` | 빈 출력(`lines: 0`) |
| `cd app && flutter --suppress-analytics test --coverage` | `00:22 +248: All tests passed!`, exit 0 |
| `cd app && flutter --suppress-analytics analyze` | `1 issue found`(기준선의 `fakes.dart:54` info 하나, 새 경고 없음) |
| `cd packages/kolbi_core && dart test` / `dart analyze` | `+134: All tests passed!` / `No issues found!` |
| `cd packages/kolbi_ui && flutter --suppress-analytics test` / `analyze` | `+75: All tests passed!` / `No issues found!` |
| `cd app && flutter build ios --simulator --debug` | `✓ Built build/ios/iphonesimulator/Runner.app`, exit 0 |
| `git diff --stat 5a008d0 -- packages/kolbi_core/lib/src/autopilot/` | 빈 출력 |
| `git diff --name-only 5a008d0 -- */pubspec.yaml` | 빈 출력 |
| `grep -rn "AutoDialScreen\|openAssistantDial\|editAutoDial\|cancelAutoDial\|replaceAutoDialWithPlan" app/lib` | 빈 출력 |
| `grep -rn "\.create(" app/lib/features/calls/presentation/chat` | `chat_call_start.dart:38` 한 곳 |
| `grep -rn "openTask" app/lib/features/calls/presentation/chat` | `task_status_card.dart:76` 한 곳 |

- 바뀐 파일: 코드·시험 33개(새 19, 고침 13, 삭제 1, `plan.md` §B와 같음) + SPEC 문서. 고친 기존 시험 파일은 `assistant_test`·`intake_flow_test`·`places_test`·`shell_test`·`autopilot_test` 다섯뿐(`final/boundary.txt`). `architecture_test.dart`와 §B.8의 손대지 않는 파일은 diff가 빔.
- 새·고친 앱 파일 줄 커버리지(`final/coverage_new_files.txt`): 합계 1297/1356 = 95.6%. 가장 낮은 것은 `request_intake.dart` 75.0%(감싼 `requestIntake`를 이제 부르는 곳이 없음), `chat_cards.dart` 84.8%(빈 카드 대체 경로). `kolbi_core`의 커버리지는 재지 않았다(도구 없음, 80개 시험이 세 파일을 모두 부름).

### AC 대응 표(23/23)

| AC | 시험(파일: 이름) |
|---|---|
| AC-001 | `chat_commands_test.dart`: stored entries 묶음 전부, memory store; `chat_test.dart`: "history and the pending card survive closing the assistant, not the app"(저장소 호출 `add`만, 저장용 항목만, SharedPreferences 키 그대로, 호출 기록 intake·list·create만, 새 앱은 빈 대화) |
| AC-002 | `assistant_test.dart:160`(수정 없음); `chat_test.dart`: "sending clears the input; working line…"(대화 배치·예시 칩 없음), "history … survive…"(다시 열면 듣기 0회) |
| AC-003 | `chat_test.dart`: "a new request closes the waiting card…"; `chat_countdown_test.dart`: "cancel and back from an auto-picked place"(저장 항목에 "라 파스타" 없음), "edit from an auto-picked place, then a hand pick…"(시작 요약·`targetName`만 이름); `architecture_test.dart`(수정 없음) |
| AC-004 | `chat_test.dart`: "reminders first, then the name form, then intake", "sending clears the input…", "a spoken request leaves the input empty", "a new request closes…"; `chat_countdown_test.dart`: "a sentence sent while placing the call changes nothing"; `routines_test.dart:411`(수정 없음) |
| AC-005 | `chat_test.dart`: "reminders first, then the name form, then intake"(빈 이름 "저장" 되묻기, 저장 키, 안내·방식 값 그대로, intake 1회) |
| AC-006 | `chat_test.dart`: "branches: countdown, confirm, places, blank, errors"; `chat_countdown_test.dart`: "a settled request counts down…"(2초 대기), "unsettled requests open the confirm card or the place card"; `intake_flow_test.dart:182`(수정 없음) |
| AC-007 | `chat_test.dart`: "fields, the start rule, and the same request as the plan card", "AC-007: a 7-digit number or a 1,001-character goal…", "branches…"(번호 없는 초안의 번호 칸) |
| AC-008 | `chat_test.dart`: "fields, the start rule…"(`toJson` 같음), "a late answer after closing lands as one task line", "number errors stay on the card; other errors are said", "[자세히 보기] hands over…" |
| AC-009 | `chat_countdown_test.dart`: "counts five seconds and starts the same call…", "[지금 걸기] sends once; sending disables every button", "cancel and edit create nothing…", "a failed start falls back to the confirm card, never resent", "no answer: \"may have called\"…", "a failed start goes to the confirm card; only a new tap sends again"; `chat_test.dart`: "AC-009: no answer from the confirm card…" |
| AC-010 | `chat_countdown_test.dart`: "nothing is created before 0 s, whatever ends the countdown (AC-010)", "a late answer after closing lands once…", "a result after the card is gone still lands, once", "drawn again before sending, the card starts paused", "a sheet or dialog over the card pauses it for good", "the sending mark lets one request through per card" |
| AC-011 | `chat_countdown_test.dart`: "typing, the microphone, and a busy input pause it (AC-011)", "listening while the auto-pick waits…", "spoken \"걸어\" on the confirm card counts…", "leaving the app stops the countdown for good", "a busy input opens the card paused" |
| AC-012 | `chat_countdown_test.dart`: "screen readers wait for a tap; reduced motion still counts", "one polite announcement when the card opens, none per second" |
| AC-013 | `chat_countdown_test.dart`: "the first call waits for the trust notice", "every start waits for the trust notice; words never acknowledge it", "spoken \"걸어\" on a first-call device waits for the notice"; `chat_test.dart`: "SCR-A02 is gone…"(`.create(` 한 곳) |
| AC-014 | `chat_countdown_test.dart`: "every start waits for the trust notice; words never acknowledge it"; `chat_test.dart`: "the trust notice is never acknowledged by words", "reminders first…"(이름 저장 뒤 안내 값 그대로) |
| AC-015 | `chat_countdown_test.dart`: "the countdown starts the same call as the plan card, in the conversation"; `chat_test.dart`: "history … survive…"(`/assistant`), "SCR-A02 is gone…"(`openTask` 한 곳) |
| AC-016 | `chat_commands_test.dart`: 예시 표 68줄; `chat_countdown_test.dart`: "numbered candidates, commands…"("두 번째 거", "다섯 번째"), "spoken \"걸어\" … spoken \"취소\" cancels"; `chat_test.dart`: "fillers and approvals are asked back…" |
| AC-017 | `chat_countdown_test.dart`: "typed \"걸어 줘\" counts down again; \"지금 걸어\" while counting…", "screen readers wait…"(낭독기 켜짐에서 "걸어", 다른 의존 변화에도 유지); `chat_test.dart`: "\"걸어\" counts down with the edited number", "fillers and approvals…"(`decide` 0회) |
| AC-018 | `chat_countdown_test.dart`: "numbered candidates, commands, uncallable ones, the full list", "the first search result is picked once…"(근처 안내·읽기 0회), "confirm mode keeps the confirm card and the place card" |
| AC-019 | `chat_countdown_test.dart`: "the first search result is picked once, only from the automatic search", "a late server answer is waited for…", "acting during the wait keeps the list…", "guarded results keep the place list", "place selection opened directly never auto-picks" |
| AC-020 | `chat_test.dart`: "follows its own task over the live channel and opens the detail", "[자세히 보기] opens the task on the tasks tab", "AC-020: each status card follows its own task; loading and failure read differently" |
| AC-021 | 최종 검증 표(서버 diff 빔, `autopilot/` diff 빔); `live_call_test.dart:166`(수정 없음); `autopilot_test.dart` M2 `:269`(수정 없음)·`:307`(끝 단락만) |
| AC-022 | `chat_test.dart`: "every chat card meets the guidelines and keeps [취소] in view at 360x640 x2", "a place flow announces in order, never the user lines", "assistant lines and summaries are announced once…", "reduced motion: a new line is at the bottom one frame later", "the conversation meets the guidelines"; `chat_widgets_test.dart`(kolbi_ui) |
| AC-023 | `chat_test.dart`: "SCR-A02 is gone; the old link goes to the assistant"; `autopilot_test.dart`: "a direct /assistant/dial link…"; 전체 회귀 `+248`; 표 1의 바뀐 시험만 고침(M3 기록), 표 2의 이식은 `chat_countdown_test.dart`의 "countdown card (M2)"·"intake path"·"place path" 묶음 |

표 2 이식 대응: `:386`→"everyone starts in auto mode…", `:444`→"confirm mode keeps…", `:479`→"a settled request counts down…", `:533`→"unsettled requests open…", `:649`→"the countdown starts the same call…"·"counts five seconds…", `:735`→"nothing is created before 0 s…"·"a late answer after closing…", `:805`·`:831`→"cancel and edit create nothing and leave no counting text", `:852`→"screen readers wait for a tap…", `:932`→"leaving the app stops the countdown for good", `:959`→"the first call waits for the trust notice", `:1008`→"a failed start falls back…"·"a failed start goes to the confirm card…", `:1045`→"reminders and the name form come first…", `:1077`→"the first search result is picked once…"(키 목록 단언 포함), `:1206`→"a late server answer…", `:1252`→"acting during the wait keeps the list…", `:1289`→"guarded results keep the place list", `:1341`→"cancel and back from an auto-picked place", `:1369`→"edit from an auto-picked place…", `:1406`의 SCR-A02 부분→`chat_test.dart` "every chat card meets the guidelines…". 빠진 줄 0.

### 연습 서버 시연 대본(소유자 웹 검토용)

연습 서버(`CALL_PROVIDER=simulated`, OpenAI 없음 → 휴리스틱 해석)에서 비서(가운데 버튼)를 열고 차례로 보낸다. 설정의 "전화 거는 방식"은 기본값 "자동 진행".

1. `라파스타에 전화해서 금요일 7시 2명 예약해 줘 02-123-4567` → 대화 안 카운트다운 카드("라파스타에 5초 뒤 전화할게요"). 세는 중 `취소` → "취소했어요. 전화는 걸지 않았어요", 전화 없음.
2. 같은 문장을 다시 보내고 입력칸에 아무 글자나 쓰면 "잠시 멈췄어요…". 그 글을 지우고 `걸어` → 새 5초 뒤 연습 통화가 만들어지고 대화에 진행 상태 카드(라파스타 · 상태 칩). [자세히 보기]로 업무 상세.
3. `강남역 파스타집 금요일 7시 2명 예약해 줘` → 장소 후보 카드에 "연습용 강남역 파스타집 가/나/다"(1·2·3번, 연습 서버라 저절로 고르지 않음). `두 번째 거` → "장소를 골랐어요" + "연습용 강남역 파스타집 나에 5초 뒤 전화할게요". `수정` → 같은 검색어로 다시 찾은 후보 카드. `그만` → 취소.
4. 그 밖에 해 볼 말: 대기 카드가 있을 때 `좋아`(되묻기), `승인`("승인 요청은 업무 화면에서 답할 수 있어요"), `확인했어요`(안내 버튼으로만 확인), 확인 카드에서 `고칠래`(칸 펼치기). 설정에서 "직접 확인"으로 바꾸면 1번 문장은 확인 카드로 열린다.
- 첫 통화 안내를 아직 확인하지 않은 기기에서는 1·2번에서 안내 창이 먼저 뜨고 [확인했어요]를 눌러야 센다.
- 위 1~3은 실제 연습 서버 응답을 기록해 위젯 시험으로 확인했다(`chat_test.dart` "practice-server demo script"). 웹 화면 자체는 확인하지 못했다.

## §E.3 Run-phase Audit-Ready Signal

```yaml
run_status: audit-ready
run_complete_at: 2026-11-29
cycle_type: tdd
base_sha: 5a008d0
commits: [a57c349 M1, be42019 M2, c6df2bb M3, adf9e04 M4, M5는 이 커밋]
ac_covered: 23/23
files_changed: 33   # 새 19, 고침 13, 삭제 1
server_change: none
new_dependency: none
existing_tests_changed: [assistant_test(8), intake_flow_test(3), places_test(도우미+3), shell_test(1), autopilot_test(표 1 줄)]
test_after_disclosed: [M2 카운트다운 카드 시험(돌연변이 확인 4건), M3·M4 이식 시험, M4 장소 카드 시험 8개]
blockers: none
```

- 미검증: 실기기·웹에서의 화면(위젯 시험만), 실기기 받아쓰기 지연, `kolbi_core` 커버리지 수치, 360×640·2.0에서의 네 지침(넘침과 [취소]만 확인).
- 남은 위험: `acceptance.md` 잔여 위험 그대로. 추가로 — 장소 카드의 "목록 바뀜" 판정은 검색 중(불러오는 중 → 결과)도 바뀜으로 센다(결과가 오기 전에 입력을 시작하면 "두 번째"가 되묻기가 됨, 안전한 쪽). 이름으로 고르기는 후보 이름 전체가 맞을 때만 고르고, 짧은 낱말이 둘 이상의 이름에 들어 있을 때만 되묻는다.

## §E.4 Sync-phase Audit-Ready Signal

```yaml
sync_complete_at: 2026-11-29
sync_commit_sha: f721fe4   # sync 문서 커밋. 감사 1차 후속 커밋(a2207b7)에서 채움
sync_status: implemented   # completed로 올리는 일은 sync 감사 뒤 오케스트레이터(소유자 규칙)
sync_audit: audit-2 PASS-with-debt   # 2026-11-29, 1차 FAIL 86.3(M1) → a2207b7·4f36de5 수정 → 2차 91.2(Functionality 92·Security 92·Craft 90·Consistency 91). 후속 N1은 f0930e7에서 고침
spec_version: 0.1.4
run_start_sha: 454b630   # 계획 커밋. 코드 기준선은 부모 5a008d0(main, PR #5 병합)
run_commit_sha: 6edb151   # M5(SCR-A02 삭제·접근성·남은 AC·run 증거). 이 sync 커밋 직전 HEAD
milestone_commits: [a57c349 (M1), be42019 (M2), c6df2bb (M3), adf9e04 (M4), 6edb151 (M5 + run 증거)]
route: B   # 작업 폴더 /Users/jason/Documents/Jason-Danmuzi/wt-chat-001의 feat/SPEC-CHAT-001, PR은 아직(병합은 소유자)
pushed_state: not-pushed
measured_by: "run 단계 기록에서 옮김(§E.2 최종 확인, M5 트리). 오케스트레이터가 M5 트리에서 다시 돌려 같은 수를 확인함. manager-docs는 시험을 다시 돌리지 않았고 .moai/state/verify/SPEC-CHAT-001/final/의 출력 끝줄과 git diff만 직접 읽음. sync는 문서만 바꿈"
server_tests_at_sync: "npm test -> Tests 469 passed (469) (기준선과 같음)"
server_diff_at_sync: "git diff --stat 5a008d0..6edb151 -- server -> 출력 없음(서버 변경 0)"
app_tests_at_sync: "flutter --suppress-analytics test --coverage -> 00:22 +248: All tests passed! (기준 +202)"
app_analyze_at_sync: "flutter analyze -> 1 issue found. (기존 info test/support/fakes.dart:54:5, 새 문제 0)"
kolbi_core_tests_at_sync: "dart test -> +134: All tests passed! (기준 +54); dart analyze -> No issues found!"
kolbi_ui_tests_at_sync: "flutter test -> +75: All tests passed! (기준 +72); analyze -> No issues found!"
ios_simulator_build_at_sync: "flutter build ios --simulator --debug -> ✓ Built build/ios/iphonesimulator/Runner.app"
web_build_at_sync: "오케스트레이터 확인: 웹 빌드 성공(소유자 웹 검토에 씀). manager-docs는 출력을 직접 보지 않음"
acceptance_distinct_ac_ids: 23   # AC-001~AC-023, REQ/AC 23/23
ac_result: "23 / 23 PASS (§E.2 AC 대응 표)"
coverage: "새·고친 앱 파일 줄 커버리지 1297/1356 = 95.6% (final/coverage_new_files.txt). 가장 낮은 것 request_intake.dart 75.0%(감싼 requestIntake를 부르는 곳이 없음), chat_cards.dart 84.8%. kolbi_core 커버리지는 재지 않음"
frontmatter_status_transitions:
  spec.md: in-progress -> implemented   # version 0.1.3 -> 0.1.4, updated 2026-11-29, HISTORY 0.1.4 행
spec_body_annotation:   # 본문 요구사항·인수 기준은 바꾸지 않음
  spec.md: "HISTORY 0.1.4 행만(sync 기록, AC 결과, 계획과 다른 점, 소유자 웹 검토 세 건과 CHAT-002로 넘긴 결정)"
  acceptance.md: "잔여 위험 뒤 sync 주석 4줄(잔여 위험 그대로, run에서 더 드러난 장소 카드 판정, 승인 알림 띠·업무 탭 승인 카드, 웹에서 확인 못 한 AC-011), 완료 정의 뒤 sync 주석 5줄"
other_spec_touched:
  SPEC-CHAT-002/spec.md: "0.0.2 -> 0.0.3, HISTORY 행과 §1.1 범위 메모(소유자 웹 검토 결정), OD-3 행에 확정 표시. 요약 문서 그대로, status draft 그대로"
changelog_entry_position: not-applicable   # 저장소에 CHANGELOG.md 없음. 사용자에게 보이는 변화는 README「대화로 부탁하기」에 적음
mx_scan: skipped   # 문서만 바꾼 sync. run이 단 @MX:ANCHOR(chat_call_start.dart startCallFromChat)는 그대로
divergence:
  planned_vs_changed_files: "git diff --name-status 454b630..6edb151 (.moai/specs 제외) -> 33개(추가 19, 고침 13, 삭제 1) = plan §B와 같음. 계획 밖 파일 0"
  protected_paths: "server 변경 0, packages/kolbi_core/lib/src/autopilot/ 변경 0, pubspec.yaml 변경 0, architecture_test.dart 변경 0(§E.2 최종 확인 표)"
  plan_deviations:
    - "진행 상태 저장 항목의 Dart 이름은 설계의 TaskStatus 대신 ChatTaskStatus(kolbi_core의 작업 상태 열거형 TaskStatus와 겹침). JSON kind는 taskStatus, 필드(taskId, targetName) 그대로. Summary의 틀 필드 이름은 template"
    - "kolbi_ui 대화 틀(KolbiChatBubble·KolbiChatNote·KolbiChatCard)을 M3에서 M2로 당김(카운트다운 카드가 씀). 파일 수 그대로"
    - "장소 후보 카드를 M4가 아니라 M3에서 만듦. 비서가 장소 카드를 여는 순간 places_test.dart가 깨지므로 커밋마다 전체 시험을 통과시키려고 카드와 시험 변경을 한 커밋에 둠"
    - "autopilot_test.dart 정리를 M3(비서 경로 묶음, SCR-A02 부분)와 M4(장소 경로)에 나눔. 이식 시험은 chat_countdown_test.dart로"
    - "대화 입력줄의 마이크는 장소 카드의 '사용자 행동'으로 세지 않음(REQ-019가 꼽는 것은 입력과 명령, AC-011 넷째 줄). 자동 고르기 대기 중 듣기 시작 → 카운트다운이 멈춤으로 열림. 마이크는 세는 카운트다운을 여전히 멈춤"
    - "접근성 시험을 나눔: 네 지침은 800×2400·1.0에서, 360×640·2.0에서는 넘침 없음과 [취소] hitTestable만(그 크기에서 대비 지침이 스크롤 가장자리의 잘린 글자를 버튼 줄 배경과 함께 재어 실패함, 실제 대비 문제 아님을 위치 디버그로 확인). AC-022 두 줄에 맞춤"
  test_notes:
    - "구현 뒤에 쓴 시험: M2 카운트다운 카드 시험 14개(돌연변이 확인 4건 red/m2_mutation_*.txt, 처음 둘은 시험이 못 잡아 보강 뒤 재확인), M3·M4 이식 시험, M4 장소 카드 시험 8개"
owner_decisions:
  - "OD-1~OD-13 모두 결정(2026-11-29 소유자, spec HISTORY 0.1.1). OD-3은 권장안과 달리 기기 저장 → SPEC-CHAT-004로 떼어 냄. 이 SPEC은 저장 포트와 메모리 구현까지"
  - "plan-audit: review-1 FAIL 0.82 -> 0.1.2 반영 -> review-2 PASS-with-debt 0.90 -> 0.1.3 반영"
  - "서버 다루기(AUTOPILOT-001의 D-11과 같은 규칙): run·sync는 server/.env를 읽지 않고 개발 서버를 띄우지 않음(run의 시연 대본 검증은 env -i로 띄운 임시 연습 서버 8899를 끝낸 뒤 비었음을 확인, §E.2 M5). sync는 서버를 띄우거나 멈추지 않음"
owner_screen_review:   # 2026-11-29, 소유자가 웹 빌드와 연습 서버로 봄
  - note: "카운트다운 카드가 대화 안에 뜨고, 5초 뒤 대화 속 진행 상태 카드('라파스타 · 통화 중')가 나타남"
    decision: "동작 확인. 코드 변경 없음"
  - note: "통화 중 승인 알림 띠('…예약금 결제가 필요합니다. 진행할까요?', 소유자 기록 [보기], 코드의 버튼 이름은 [답하기] approval_listener.dart:40)가 대화 입력줄을 덮고, 누르면 업무 상세로 감. 업무 탭 승인 카드도 누르면 업무 상세로 감. 소유자가 모두 화면 이동 없이 대화 안으로 모으기를 요청"
    decision: "SPEC-CHAT-002에서 처리(이 SPEC 범위 밖, REQ-020은 통화 글·승인을 다루지 않음). 대화 안 승인 카드(빠른 조건 칩, 조건 입력 선택, [거절]/[승인], 남은 초), 실시간 통화 글, 대화 안 통화 끊기. 업무 탭 승인 카드와 알림 띠를 누르면 업무 상세 대신 대화 승인 카드로. 업무 상세는 [자세히 보기] 뒤에만. SPEC-CHAT-002 spec.md 0.0.3 §1.1에 범위 메모"
  - note: "'입력하면 카운트다운이 멈춤'을 브라우저에서 확인하지 못함(보낸 뒤 입력칸 초점이 빠지고 알림 띠가 입력칸을 덮음)"
    decision: "자동 시험 AC-011('typing, the microphone, and a busy input pause it')이 근거. 실기기 확인은 소유자 확인으로 남김"
known_limits:
  - "대화 기록은 앱 메모리뿐이라 앱을 다시 켜면 비어 있음(기기 저장은 SPEC-CHAT-004)"
  - "network 실패(응답 없음·20초 초과) 뒤 사용자가 업무 탭을 보지 않고 다시 누르면 같은 곳에 두 번 걸 수 있음. 앱은 안내 문장과 목록 한 번 새로 읽기만 함"
  - "통화 중 승인은 아직 알림 띠·업무 상세에서 함(SPEC-CHAT-002 전까지). 알림 띠가 대화 입력줄을 덮음"
  - "규칙표에 없는 자연스러운 말은 새 부탁으로 접수됨(OD-5)"
  - "장소 카드의 '목록 바뀜' 판정은 검색 중도 바뀜으로 셈(결과 전에 입력을 시작하면 '두 번째'가 되묻기)"
  - "가려짐 판정은 틱마다라 창이 뜬 뒤 다음 틱까지(1초 안) 숫자가 그대로 보임(발신으로 이어지지 않음)"
  - "360×640·2.0에서는 네 접근성 지침 가운데 넘침과 [취소]만 자동 확인"
  - "통화 첫마디 AI 고지와 통화 중 승인(D-7)의 법률 검토 표시는 바뀌지 않음"
debt_carried:
  - "실제 전화 서버에서 장소 카드의 자동 고르기 미확인(연습 서버에서는 꺼짐, AUTOPILOT-001에서 이어짐)"
  - "실기기 화면·받아쓰기 지연·수명 주기 전환 미확인(위젯 시험만)"
  - "kolbi_core 커버리지 수치 없음"
owner_checks_pending: ["실기기에서 입력·마이크로 카운트다운이 멈추는지", "실제 전화 서버에서 장소 카드의 첫 후보 자동 고르기", "실기기에서 앱 벗어남(전화 수신·알림 센터) 멈춤", "실기기 마이크 '취소' 받아쓰기 지연"]
docs_updated: [".moai/project/structure.md", ".moai/project/tech.md", ".moai/project/codemaps/{modules,entry-points,dependencies,data-flow}.md", "docs/product/{10_PRODUCT_PLAN,11_ARCHITECTURE,12_IMPLEMENTATION_PLAN}.md", "docs/planning/{03_SERVICE_FEATURE_PLAN,04_DESIGN_PLAN,06_DESIGN_DECISIONS}.md", ".moai/specs/EPIC-KOLBI-APP/overview.md", ".moai/specs/EPIC-ASSISTANT-UX/overview.md", ".moai/specs/SPEC-CHAT-002/spec.md", "README.md"]
docs_new_ids: ["04 §17.3 CMP-40 대화 말풍선, CMP-41 대화 카드 틀(plan §G의 '새 컴포넌트 ID'를 이 sync에서 번호를 매김)", "06 DR-16(대화 안 카드로, DR-4·DR-15의 SCR-A02 개정)"]
```

## §E.5 Sync 감사 1차 후속 (2026-11-29)

감사 보고서: `.moai/reports/sync-audit/SPEC-CHAT-001-audit-1.md`(FAIL, 반드시 고칠 것 M1). 수정 커밋 `a2207b7`(코드·시험), 이 기록은 그 뒤 문서 커밋. status는 `implemented` 그대로이고, 재감사를 기다린다.

| 지적 | 내용 | 고친 것 | 시험(`app/test/chat_countdown_test.dart` 「sync audit 1 follow-ups」) |
|------|------|---------|------|
| M1 | 접수를 기다리는 동안 마이크로 말한 문장이 두 번째 접수로 나가고, `show()`가 보내는 중 카드를 바꿔 `sending`을 풀어 만들기 요청 2건 | (1) `_submit`이 `_sending`이면 문장을 처리하지 않고 "부탁을 살펴보고 있어요. 끝나면 다시 말씀해 주세요"라고 말한 뒤 문장을 입력칸에 되돌림(보내는 중 거절과 같은 모양). (2) 대화 입력줄 마이크는 접수 중 꺼짐(이미 받아쓰는 중이면 끝내기 위해 켜 둠). (3) `ConversationController.show()`가 `sending`이면 거절하고 null을 돌려줌 | 감사 재현(접수 1 대기 중 마이크 → 접수 1개, 만들기 1개, 보내는 중 유지), 접수 중에 끝난 받아쓰기는 거절·되돌림, `show()` 보내는 중 거절 |
| F2 | `show()`가 앞 대기 카드를 요약 없이 버림 | 보내는 중이 아닌 대기 카드를 바꿀 때 `moveOn`과 같은 "앞의 부탁은 걸지 않고 새 부탁으로 넘어갔어요" 요약을 남김 | `show()` 교체 시 `movedOn` 요약 1개 |
| F1 | "걸어" 명령으로 뜬 신뢰 안내 중 앱을 벗어나도 돌아와 [확인했어요]를 누르면 바로 셈 | 카운트다운 카드가 안내 창이 떠 있는 동안(`_noticeUp`)이면 단계와 관계없이 앱 벗어남을 기록하고, 확인 뒤 멈춤으로 시작. 안내를 열 때마다 기록을 새로 시작 | "걸어" 안내 중 앱 벗어남 → 확인 뒤 멈춤, 10초 동안 요청 0, [지금 걸기]로 1건 |
| F3 | 감싼 `requestIntake`를 부르는 곳이 없음 | 앱·시험에서 참조가 없음을 grep으로 확인하고 지움(쓰지 않게 된 `material_ui` import도) | — |
| F4 | 이어진 빚 | 바꾸지 않음(§E.4 `known_limits`·`debt_carried` 그대로) | — |

시험은 실패를 먼저 확인한 뒤 고쳤다(다섯 개 모두 고치기 전 실패: 마이크 켜짐, 두 번째 접수, `show()`가 ID를 돌려줌, 요약 없음, 안내 확인 뒤 바로 셈).

수정 뒤 확인(`a2207b7` 트리):

```
$ cd app && flutter test
00:21 +253: All tests passed!        (감사 기준 +248, 새 시험 5)
$ cd app && flutter analyze
   info • ... • test/support/fakes.dart:54:5 • use_null_aware_elements
1 issue found.                        (기준선 info 1건뿐)
$ cd packages/kolbi_core && dart test
00:00 +134: All tests passed!
$ cd packages/kolbi_ui && flutter test
00:01 +75: All tests passed!
$ git diff 5a008d0..HEAD --stat -- server
(출력 없음)
$ git diff --name-only 5a008d0 -- '*pubspec.yaml' '*pubspec.lock'
(출력 없음)
$ grep -rn "\.create(" app/lib/features/calls/presentation/chat
app/lib/features/calls/presentation/chat/chat_call_start.dart:38:    final created = await calls.create(request(settings));
```

- 커버리지는 다시 재지 않았다(§E.4 `coverage` 값은 감사 전 트리 기준이고, `request_intake.dart`의 안 쓰이던 함수는 이제 없음).
- `acceptance.md` 엣지 케이스 둘째 줄("두 번째 보내기는 첫 접수가 끝날 때까지 막힌다")은 이제 음성에서도 맞다. 본문은 바꾸지 않았다.

### E.6 sync 감사 2차와 후속 (2026-11-29)

- 감사 2차: PASS-with-debt, 조화 평균 91.2(가중 91.4). 반드시 고칠 것 없음. 보고서: 기본 체크아웃 `.moai/reports/sync-audit/SPEC-CHAT-001-audit-2.md`.
- 후속 N1(낮음): 받아쓰기가 요청을 살펴보는 중에 끝나 거절되면, 그 문장을 입력칸에 되돌리면서 사용자가 그사이 입력한 글을 덮었다. f0930e7에서 거절 경로가 입력칸을 비우지 않고, `_finish`는 입력칸이 비었을 때만 문장을 되돌리게 고쳤다. 회귀 시험 1건 추가(먼저 실패를 확인함: 기대 "내일 2시", 실제 "다른 곳 예약해 줘").
- 검증(f0930e7): 앱 `flutter test` `00:21 +254: All tests passed!`, `flutter analyze` 기준선 1건(`test/support/fakes.dart:54:5`)만.
- 남긴 것(정보): `show()`가 null을 돌려줄 때 호출하는 쪽의 대비(N2, 지금은 도달할 수 없음), `chat_cards.dart` 빈 카드 대체 시험(F3'), 감사 1차의 이월 부채(F4)는 그대로.
- 상태: completed.
