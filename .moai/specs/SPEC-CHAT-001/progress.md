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

_<sync-phase 대기>_
