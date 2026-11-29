# SPEC-CHAT-004 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_complete_at: 2026-11-29
version: 0.1.3
base_sha: 5a008d0   # run은 SPEC-CHAT-001 병합 뒤 그 SHA에서 시작
tier: M
artifacts: [spec.md, plan.md, acceptance.md, progress.md]
req_count: 16
ac_count: 16
planned_files: 16   # 새 파일 4, 고침 12 (그중 6개는 SPEC-CHAT-001이 만드는 파일)
server_change: none
new_dependency: none   # OD-2 결정: 이번에는 암호화하지 않음(Phase 0 계정 때 다시)
open_decisions: 0      # OD-1~OD-6 모두 2026-11-29 소유자 결정
plan_audit: "review-1 FAIL 0.79 → 0.1.2 반영; review-2 PASS-with-debt 0.87 (.moai/reports/plan-audit/SPEC-CHAT-004-review-2.md) → 0.1.3에서 MF-1·MF-2·S1~S6과 OD-6 소유자 결정 반영"
committed: false
```

- 작성: manager-spec, 2026-11-29. SPEC-CHAT-001 OD-3의 소유자 결정(기기 저장)으로 새로 뗀 SPEC. 순서는 CHAT-001 다음, CHAT-002 앞.
- 0.1.1(2026-11-29): 소유자 결정 반영. 날짜별 지우기 추가로 REQ·AC 12 → 13.
- 0.1.2(2026-11-29): plan-audit 1차 반영. 저장용 항목 꼴은 CHAT-001 것을 그대로 씀(M1), 저장소가 원본·바뀜 번호·불러오기 때 지우기(M2), 기존 시험 표 보강(M3), 상한 없는 긴 숫자 가리기(M4), 다른 ID 레코드 지우기(M5), 실제로 건 곳 이름만 저장(S1 소유자 결정 → OD-5), S2~S11. REQ·AC 13 → 16(Tier M 상한 16), 파일 14 → 16, Tier M 그대로.
- 0.1.3(2026-11-29): plan-audit 2차 반영. 원인을 담은 바뀜 신호와 `ref.listen`(MF-1), 보낸 직후부터 가린 값 표시(MF-2, 소유자 결정), OD-6 결정(숨김·덮어쓰지 않음·새 대화는 메모리만·설정 안내·보존 기간 미적용), 시작 함수(S1), 구분 기호와 예시 다섯 줄(S2), 가린 뒤 자름(S3), 보내는 중 모두 지우기(S5), 해석 결과 기억(S6). REQ·AC 16/16, 파일 16 그대로.
- 확인한 것: `app/pubspec.yaml`에 보안 저장소·파일 경로 패키지가 없음(`shared_preferences`만 있음), 설정 초기화·프로필 초기화 기능이 지금 없음(`settings_screen.dart`는 [저장]만), 앱 시작 지점 `app/lib/main.dart:11-28`, `_seoulDay`(`packages/kolbi_core/lib/src/tasks/task_groups.dart:42-45`), `clockProvider`(`app/lib/core/clock.dart:4`), `places_test.dart:500-545`·`:700-708`, `autopilot_test.dart:265`·`:1082`·`:1104`·`:1201`.
- 나중에 지킬 일: "이 기기 초기화"나 로그아웃을 만들 때 대화 기록 `clear()`를 부를 것, 계정 이동 중인 레코드는 시작 때 지우기의 예외로 정할 것(`plan.md` §A.6).

## §E.2 Run-phase Evidence

### 사전 확인과 기준선(2026-11-29)

- 작업 트리 `wt-chat-004`, 가지 `feat/SPEC-CHAT-004`, 기준 커밋 `0cb8e13`(SPEC-CHAT-001 병합). 방법론은 `.moai/config/sections/quality.yaml`의 `development_mode: tdd`.
- 기준선(출력 전문은 `.moai/state/verify/SPEC-CHAT-004/baseline/`):
  - `cd app && flutter --suppress-analytics test` → `00:23 +254: All tests passed!`, exit 0
  - `cd app && flutter --suppress-analytics analyze` → `1 issue found`(info `use_null_aware_elements`, `test/support/fakes.dart:54:5`)
  - `cd packages/kolbi_core && dart test` → `00:00 +134: All tests passed!`
  - `cd packages/kolbi_ui && flutter --suppress-analytics test` → `00:01 +75: All tests passed!`
  - `npm --prefix server test` → `Tests  469 passed (469)`, exit 0
- 의존 확인: `app/pubspec.yaml:25`에 `shared_preferences: ^2.5.6`이 이미 있다. 새 의존은 더하지 않았다.

### 계획과 실제 코드(0cb8e13)의 맞춤

plan은 SPEC-CHAT-001 구현 전에 쓰였다. 실제 코드는 `ConversationController.show()`가 `String?`을 돌려주고 보내는 중에는 거절하며, 진행 상태 항목 클래스 이름이 `ChatTaskStatus`, 포트는 `packages/kolbi_core/lib/src/chat/conversation_store.dart`의 `ConversationStore`(동기 `entries`, `add`, `remove`), 앱 core provider는 `app/lib/core/chat/conversation_store.dart`이다. 계획의 의도대로 이 파일들을 넓혔고, `chat_entries.dart`는 고치지 않았다.

### 마일스톤과 커밋

| 마일스톤 | 커밋 | 내용 |
|---|---|---|
| M1 | `eefc130` | `chat_retention.dart`(보존 기간, 가리기, 서울 날짜, 상한, 날짜 머리줄 문구), 포트 넓히기, 레코드 읽기 규칙, 내보내기·받아들이기, 메모리 어댑터가 같은 규칙을 따름, 포트 공통 시험. spec.md `status: draft → in-progress` |
| M2 | `1ca0c23` | 기기 어댑터 `DeviceConversationStore`, `localProfileId`, 원인을 담은 바뀜 신호 `chatStoreChangeProvider`, 이력 연산 `ChatHistory`, 제어기의 `ref.listen`과 불러오기 때 지우기, `startChatHistory`와 `main.dart` 호출, 기존 시험 키 목록 단언 수정(AC-016 표) |
| M3 | `2c4a743` | 설정 "대화 기록" 칸(보존 기간 바로 저장·바로 지우기, 높은 버전 안내), 시작 때 지우기 시험. M2에서 `dart format`이 `app_settings.dart`의 무관한 줄 4곳을 다시 감싼 것을 되돌림 |
| M4 | `0d01053` | 설정의 [대화 기록 모두 지우기], 대화 메뉴의 [대화 모두 지우기], 항목마다 ⋮·길게 누르기·맞춤 동작 [이 메시지 지우기], 날짜 머리줄과 [이 날짜 지우기], 공용 확인 창 |

### RED 증거(정직하게 적음)

- M1: 시험을 먼저 쓰고 실행 → 컴파일 실패(포트·함수 없음), `red/m1_core_red.txt`. 구현 뒤 `+174: All tests passed!`.
- M2~M4: 구현 파일을 먼저 쓰고 같은 마일스톤 안에서 시험을 썼다(test-after). 대신 새 시험이 실제로 동작을 잡는지 "앞 마일스톤 코드로 되돌려 실행"으로 확인했다.
  - M2: 기존 시험 전체를 먼저 돌려 깨지는 것이 AC-016 표의 `chat_countdown_test.dart` 장소 경로 시험 하나뿐임을 확인(`red/m2_app_existing_red.txt`). 저장소 provider를 메모리 어댑터로 되돌려 `chat_storage_test.dart` M2 묶음을 돌림 → 다시 켜기·레코드 시험 11개 실패(`red/m2_storage_red_memory_store.txt`).
  - M3: 설정 화면을 M2 커밋 상태로 되돌려 M3 묶음 실행 → `+3 -4`(`red/m3_red_without_settings_section.txt`).
  - M4: `chat_thread.dart`·`assistant_screen.dart`·`settings_screen.dart`를 M3 상태로 되돌려 M4 묶음 실행 → `+0 -12`(`red/m4_red_without_delete_ui.txt`).
  - 화면 낭독기 맞춤 동작 단언은 기대 이름을 일부러 틀리게 바꿔 실패하는지 확인한 뒤 되돌림.

### AC 결과표

시험 파일: 앱 `app/test/chat_storage_test.dart`(이하 S), core `packages/kolbi_core/test/chat_store_test.dart`(이하 C), 포트 공통 묶음 `packages/kolbi_core/test/support/conversation_store_contract.dart`(이하 P, C와 S가 각각 메모리·기기 어댑터로 돌림).

| AC | 결과 | 시험 |
|---|---|---|
| AC-001 | PASS | S "AC-001: one record per profile ID, version 1; another ID is never shown", "AC-001: the controller adds one entry at a time, never the list" |
| AC-002 | PASS | S "AC-002: the history comes back in order; the task status is read again"(불러오는 중·못 읽음·지워진 업무 셋), "AC-002: a counting countdown never comes back; 0 requests 10 s after restart" |
| AC-003 | PASS | S "AC-003: only the place actually called is stored, in the status and its summary", "AC-003: a place chosen, then cancelled, leaves no name at all"(포트 시그니처 단언 포함), "AC-003: a task's transcript and approval are never stored" |
| AC-004 | PASS | C "maskForStorage (AC-004)" 예시 19줄 + 구분 기호 `– — − ·`, P "every stored string is masked, then cut to 2,000 characters", S "AC-004: the bubble shows the masked value at once; the server got the original", "AC-004: assistant lines and names are masked when stored" |
| AC-005 | PASS | C "record read rules (AC-005)", S "AC-005: broken records open as an empty conversation and are rewritten", "AC-005: an unknown kind is skipped and dropped on the next write", "AC-005: a newer record is hidden, kept as is, and only clearing lifts it", S "AC-010: settings clears every record after the confirmation"(안내가 사라지고 다시 저장됨) |
| AC-006 | PASS | P "at most 1,000 entries", "the record stays within 256KB", "every stored string is masked, then cut", "purge keeps … anything from the future", "export carries … UTC times", C "limitForStorage drops the oldest …", S "AC-006: a 3,000-character line is stored and shown as 2,000" |
| AC-007 | PASS | C "parse: no value and unknown values read as 30 days", S "AC-007: 30 days until chosen; a choice is stored at once, not by [저장]", "AC-007: \"대화 기록\" meets the four guidelines and fits 360x640 at x2" |
| AC-008 | PASS | C "entriesToKeep …", S "AC-008: app start keeps 29 days and drops 31 days at the default", "AC-008: a shorter retention purges at once; \"until deleted\" keeps 400 days", "AC-008: shortened with the assistant open, the old line goes and never comes back", "AC-008: left running 31 days, reopening the assistant purges" |
| AC-009 | PASS | S "AC-009: app start removes other profiles' records only" |
| AC-010 | PASS | S "AC-010: settings clears every record after the confirmation", "AC-010: cleared under an open assistant: empty, nothing pending", "AC-010: cleared while sending, the late answer adds the status and summary only", "AC-010: the conversation menu stops the countdown; nothing is created" |
| AC-011 | PASS | S "AC-011: one message goes, by ⋮ or by long press, and stays gone", "AC-011: deleting a message keeps a paused countdown and a sending mark", "AC-011: a status card goes, its task stays, and the notice is not stored", "AC-011 / AC-012: the screen reader has both delete actions; four guidelines" |
| AC-012 | PASS | C "Seoul days (AC-012)", S "AC-012: Seoul day headers, also with a UTC clock and in another year", "AC-012: a day delete pauses the countdown for good; the card and the task stay", 위 맞춤 동작 시험 |
| AC-013 | PASS | S "AC-013: no delete touches settings, the profile, tasks or reminders" |
| AC-014 | PASS | P "import round-trips, skips known IDs, rebinds the profile, refuses other versions", "import merges by time, drops unknown kinds, masks and applies the retention"(메모리·기기 두 어댑터), C "archive (AC-014)" |
| AC-015 | PASS | C "memory adapter port suite (AC-015)", S "device adapter port suite (AC-015)". CHAT-001 시험의 가짜 저장소 `RecordingStore`는 `MemoryConversationStore`를 상속해 같은 규칙을 따른다. `chat_entries.dart` diff 빈 출력(아래) |
| AC-016 | PASS | 서버·의존·`chat_entries.dart` diff 빈 출력, 전체 회귀 통과. 고친 기존 시험 파일은 표의 셋(`chat_test.dart`, `chat_countdown_test.dart`, `places_test.dart`)뿐 |

합계 16/16 PASS.

### 계획과 다른 점

1. 포트: `importAll`은 `importAll(archive, {required now, required retention})`이다(계획은 `importAll(archive) → bool`). 보존 기간 적용(REQ-014)에 지금 시각과 보존 기간이 필요하고, 사용자 ID처럼 생성자에 묶을 값이 아니어서 인자로 받았다. 포트에 `hiddenNewerRecord` 읽기를 더했다(설정 화면이 core provider만으로 안내를 보이게). 메모리 어댑터는 늘 거짓.
2. `ChatArchive.entries`는 저장용 JSON 목록이다(`StoredChatEntry` 목록이 아님). 받아들이는 쪽이 모르는 종류를 건너뛰려면 원본 JSON이 필요하다.
3. 저장 항목은 SPEC-CHAT-001 `toJson` 그대로라 항목마다 `schemaVersion`도 들어 있다(계획 §A.1 예시에는 없음). `chat_entries.dart`를 고치지 않기 위해서다.
4. 날짜 머리줄 문구는 `intl`의 `ko` 형식 대신 core의 `chatDayLabel`(요일 표를 직접 둠)로 만들었다. 위젯 시험은 `main()`을 거치지 않아 `ko` 날짜 자료가 초기화되지 않은 시험 파일(`chat_test.dart` 등)에서 머리줄이 예외를 내기 때문이고, 순수 함수로 core에서 시험할 수 있다. 문구는 계획과 같다("11월 29일 일요일", "2025년 12월 31일 수요일").
5. 파일 수 16 → 18: 포트 공통 시험 `packages/kolbi_core/test/support/conversation_store_contract.dart`(앱 시험이 상대 경로로 가져옴, `test`·`expect`를 인자로 받아 시험 패키지에 묶이지 않음)와 공용 확인 창 `app/lib/core/chat/chat_delete_dialog.dart`(설정·비서가 서로 가져오지 않게 core에 둠)를 더했다.
6. 이력 연산(하나·여럿 지우기, 모두 지우기, 보존 기간 지우기, 시작)은 앱 core `conversation_store.dart`의 `ChatHistory`(`chatHistoryProvider`)에 모았다. 저장소를 바꾼 뒤 바뀜 신호를 보내는 일을 한곳에서 한다. 제어기의 자기 변경(`add`)은 신호 없이 바로 다시 읽는다.
7. 비서 화면을 열 때의 지우기는 첫 프레임 뒤에 한다. Riverpod은 위젯이 그려지는 동안 provider 상태를 바꾸지 못하게 한다. 그래서 며칠 켜 둔 앱에서 비서를 열면 지난 항목이 한 프레임 보였다가 사라질 수 있다. 제어기 `build`의 첫 읽기는 지우기 뒤에 읽으므로 앱 시작 직후에는 이런 일이 없다.
8. 2,000자는 코드 포인트 기준이며 글자(grapheme)를 쪼개지 않는다(기존 `truncateToCodePoints` 재사용).
9. 메모리 어댑터도 가리기·상한·보존 기간을 똑같이 따른다(REQ-015 "같은 결과"). CHAT-001 시험에는 영향이 없었다.
10. AC-003의 후보 이름: 시험용 가짜 장소 저장소의 후보는 "라 파스타·파스타 하우스·봉골레 키친·응급 파스타"라 "트라토리아" 대신 이것들로 단언했다. 위도·경도는 키 이름(`latitude`, `longitude`)이 없는지로 단언했다.
11. AC-013 "이름을 지우고 [저장]": 이름이 비면 양식 검사가 저장을 막는다. 시험은 빈 이름으로 [저장](막힘)과 다른 이름으로 [저장]을 둘 다 하고, 두 경우 모두 대화 레코드와 `chatRetention`이 그대로임을 단언한다.
12. AC-010의 "확인 창이 뜬 순간 카운트다운이 멈춤": 대화 메뉴는 아래 시트(경로)라서 시트가 뜰 때 이미 멈춘다. 확인 창이 떠 있는 6초 동안 요청 0개, 지운 뒤 10초 동안 0개를 단언했다.
13. `localProfileId`는 저장소 provider를 처음 읽을 때(비서를 열 때) 만들어진다. AC-001은 "보내면 생긴다"로 적혀 있고 시험은 보낸 뒤 32자 16진임을 단언한다.
14. `chat_test.dart`의 AC-001 시험은 `RecordingStore`(메모리)를 주입하므로 대화 키가 생기지 않는다. 그래도 AC-016 표대로 "대화 키 밖의 키 목록 + 대화 키 값에 주소·번호·좌표 없음" 꼴로 바꿨다.
15. 서식: 새 파일과 기준 커밋에서 서식이 맞던 고친 파일만 `dart format`. `settings_screen.dart`와 `app_settings.dart`는 기준에서 서식이 맞지 않아(120자 줄) 서식을 적용하지 않고 손으로 맞춰 고쳤다.

OD-6: spec.md §5에 2026-11-29 소유자 결정(숨김·덮어쓰지 않음·새 대화는 메모리만·설정 안내·보존 기간 미적용)으로 이미 적혀 있어 그대로 구현했다. 추가 소유자 확인은 받지 않았다.

### 최종 검증(HEAD `0d01053`, 출력 전문 `.moai/state/verify/SPEC-CHAT-004/final/`)

```
$ cd app && flutter --suppress-analytics test
00:25 +294: All tests passed!
exit 0

$ cd app && flutter --suppress-analytics analyze
   info • Use the null-aware marker '?' rather than a null check via an 'if'. Try using '?' • test/support/fakes.dart:54:5 • use_null_aware_elements
1 issue found. (ran in 2.0s)

$ cd packages/kolbi_core && dart test
00:00 +174: All tests passed!

$ cd packages/kolbi_ui && flutter --suppress-analytics test
00:01 +75: All tests passed!

$ npm --prefix server test
 Test Files  23 passed (23)
      Tests  469 passed (469)

$ git diff 0cb8e13..HEAD --stat -- server
(빈 출력)

$ git diff 0cb8e13..HEAD --stat -- app/pubspec.yaml packages/kolbi_core/pubspec.yaml packages/kolbi_ui/pubspec.yaml pubspec.yaml app/pubspec.lock pubspec.lock packages/kolbi_core/lib/src/chat/chat_entries.dart
(빈 출력)

$ grep -rn "\.create(" app/lib/features/calls/presentation/chat
app/lib/features/calls/presentation/chat/chat_call_start.dart:38:    final created = await calls.create(request(settings));
```

- 앱 시험 254 → 294(+40, 모두 `chat_storage_test.dart`), core 134 → 174(+40), kolbi_ui·서버 그대로. analyze는 기준선의 1건뿐(새 경고 없음).
- 웹 빌드: `cd app && flutter --suppress-analytics build web --dart-define=CALLMATE_SERVER_URL=http://127.0.0.1:8797` → `Compiling lib/main.dart for the Web... 30.7s` / `✓ Built build/web`, exit 0.
- 범위(coverage, 줄 기준, 새·고친 파일): `cd app && flutter test --coverage test/chat_storage_test.dart test/chat_test.dart test/chat_countdown_test.dart test/places_test.dart`(`+126`), `cd packages/kolbi_core && flutter test --coverage test/chat_store_test.dart test/chat_commands_test.dart`(`+120`)의 `lcov.info`를 파일별로 셈(`final/coverage_app.txt`, `final/coverage_core.txt`).

| 파일 | 줄 범위 |
|---|---|
| `packages/kolbi_core/lib/src/chat/chat_retention.dart` | 43/43 = 100.0% |
| `packages/kolbi_core/lib/src/chat/conversation_store.dart` | 84/86 = 97.7% |
| `app/lib/core/chat/conversation_store.dart` | 29/29 = 100.0% |
| `app/lib/core/chat/device_conversation_store.dart` | 68/68 = 100.0% |
| `app/lib/core/chat/chat_delete_dialog.dart` | 10/10 = 100.0% |
| `app/lib/features/assistant/conversation.dart` | 95/101 = 94.1% |
| `app/lib/features/assistant/chat_thread.dart` | 146/150 = 97.3% |
| `app/lib/core/config/app_settings.dart` | 48/52 = 92.3% |
| `app/lib/features/assistant/assistant_screen.dart` | 313/355 = 88.2%(파일 전체) |
| `app/lib/features/settings/settings_screen.dart` | 105/125 = 84.0%(파일 전체, 고치지 않은 연결 시험 부분 포함) |

`main.dart`의 `startChatHistory` 호출 한 줄은 위젯 시험이 `main()`을 거치지 않아 시험되지 않는다(웹 빌드로 컴파일만 확인).

### 남은 위험(웹 검토 때 볼 것)

- 말풍선마다 ⋮ 단추(48dp)가 붙어 말풍선 폭이 줄고 화면이 다소 빽빽해 보일 수 있다. 사용자 말풍선은 ⋮ 왼쪽에 놓인다.
- 날짜 머리줄은 하루짜리 대화에도 첫 항목 위에 하나 붙는다.
- 웹에서는 `localStorage`의 `flutter.chatHistory.<ID>`에 암호화 없이 남는다(spec §4, 개발 검토용).
- 보내는 중 모두 지우기: 보내는 중 카드가 바로 사라지고, 응답이 오면 진행 상태 카드와 요약이 빈 대화에 나타난다(REQ-010대로).
- 며칠 켜 둔 앱에서 비서를 열 때 지난 항목이 한 프레임 보일 수 있다(다른 점 7).

## §E.3 Run-phase Audit-Ready Signal

```yaml
run_status: audit-ready
run_complete_at: 2026-11-30
base_sha: 0cb8e13
head_sha: 0d01053
commits: [eefc130, 1ca0c23, 2c4a743, 0d01053]
ac_pass: 16/16
app_tests: "+294 All tests passed"
core_tests: "+174 All tests passed"
kolbi_ui_tests: "+75 All tests passed"
server_tests: "469 passed"
analyze: "baseline 1 info only"
server_diff: empty
dependency_change: none
chat_entries_diff: empty
files_changed: 18   # 계획 16 + 포트 공통 시험 1 + 공용 확인 창 1
pushed: false
```

## §E.4 Sync-phase Audit-Ready Signal

_<sync-phase 대기>_
