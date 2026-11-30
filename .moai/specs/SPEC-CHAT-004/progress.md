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

```yaml
sync_complete_at: 2026-11-30
sync_commit_sha: 0963bc7   # 뒤이은 문서 보강 커밋 포함
sync_status: implemented   # completed로 올리는 일은 sync 감사 뒤 오케스트레이터(소유자 규칙)
sync_audit: audit-1 PASS-with-debt 0.895
spec_version: 0.1.4
run_start_sha: 0cb8e13   # 코드 기준선(main, PR #6 SPEC-CHAT-001 병합). 계획 문서는 이미 main에 있음
run_commit_sha: 1d0e01f   # run 증거와 run 신호(문서만). 코드는 0d01053(M4)에서 끝남. 이 sync 커밋 직전 HEAD
milestone_commits: [eefc130 (M1), 1ca0c23 (M2), 2c4a743 (M3), 0d01053 (M4), 1d0e01f (run 증거)]
route: B   # 작업 폴더 /Users/jason/Documents/Jason-Danmuzi/wt-chat-004의 feat/SPEC-CHAT-004, PR은 아직(병합은 소유자)
pushed_state: not-pushed
measured_by: "run 단계 기록에서 옮김(§E.2 최종 확인, M4 트리 0d01053). 오케스트레이터가 HEAD 1d0e01f(0d01053 위 문서 커밋)에서 다시 돌려 같은 수를 확인함. manager-docs는 시험을 다시 돌리지 않았고 .moai/state/verify/SPEC-CHAT-004/final/의 출력 끝줄과 git diff만 직접 읽음. sync는 문서만 바꿈"
server_tests_at_sync: "npm --prefix server test -> Tests 469 passed (469) (기준선과 같음)"
server_diff_at_sync: "git diff --stat 0cb8e13..1d0e01f -- server -> 출력 없음(서버 변경 0)"
app_tests_at_sync: "flutter --suppress-analytics test -> 00:25 +294: All tests passed! (기준 +254)"
app_analyze_at_sync: "flutter analyze -> 1 issue found. (기존 info test/support/fakes.dart:54:5 use_null_aware_elements, 새 문제 0)"
kolbi_core_tests_at_sync: "dart test -> +174: All tests passed! (기준 +134)"
kolbi_ui_tests_at_sync: "flutter test -> +75: All tests passed! (기준 +75, 바뀐 파일 없음)"
web_build_at_sync: "flutter build web --dart-define=CALLMATE_SERVER_URL=http://127.0.0.1:8797 -> ✓ Built build/web (final/web_build.txt). 소유자 웹 검토는 오케스트레이터가 127.0.0.1:8790에서 띄운 빌드로 함"
ios_simulator_build_at_sync: "하지 않음(run·sync 모두). 실기기 확인은 owner_checks_pending"
create_call_sites: "grep -rn '\\.create(' app/lib/features/calls/presentation/chat -> chat_call_start.dart:38 하나뿐(대화의 단일 출입구 그대로)"
acceptance_distinct_ac_ids: 16   # AC-001~AC-016, REQ/AC 16/16
ac_result: "16 / 16 PASS (§E.2 AC 결과표)"
coverage: "새·고친 lib 파일 줄 커버리지(final/coverage_app.txt, coverage_core.txt): chat_retention.dart 100.0%, core conversation_store.dart 97.7%, 앱 conversation_store.dart 100.0%, device_conversation_store.dart 100.0%, chat_delete_dialog.dart 100.0%, chat_thread.dart 97.3%, conversation.dart 94.1%, app_settings.dart 92.3%, assistant_screen.dart 88.2%(파일 전체), settings_screen.dart 84.0%(파일 전체). main.dart의 startChatHistory 한 줄은 시험되지 않음"
frontmatter_status_transitions:
  spec.md: in-progress -> implemented   # version 0.1.3 -> 0.1.4, updated 2026-11-30, HISTORY 0.1.4 행
spec_body_annotation:   # 본문 요구사항·인수 기준은 바꾸지 않음
  spec.md: "HISTORY 0.1.4 행만(sync 기록, AC 결과, 마일스톤 커밋 넷, 계획과 다른 점 요약, 소유자 웹 검토와 CHAT-002로 넘긴 열린 항목)"
  acceptance.md: "완료 정의 뒤 sync 주석 7줄(AC 결과, test-after와 되돌림 확인, OD-6, 웹 검토로 본 AC-004·AC-002, 범위 밖 잔여 위험 '부탁할 일' 칸, 알려진 한계, 실기기 미확인)"
other_spec_touched:
  SPEC-CHAT-002/spec.md: "0.0.3 -> 0.0.4, HISTORY 행과 §1.2 범위 메모(카운트다운 카드 '부탁할 일' 칸의 카드 번호 노출과 원문 전송, 소유자 결정 대기). 요약 문서 그대로, status draft 그대로"
changelog_entry_position: not-applicable   # 저장소에 CHANGELOG.md 없음. 사용자에게 보이는 변화는 README「대화로 부탁하기」의 대화 기록 줄에 적음
mx_scan: skipped   # 문서만 바꾼 sync. run이 단 @MX:ANCHOR(앱 core conversation_store.dart ChatHistory)와 @MX:NOTE(chat_retention.dart 긴 숫자 정규식)는 그대로
divergence:
  planned_vs_changed_files: "git diff --name-status 0cb8e13..0d01053 (.moai/specs 제외) -> 18개(추가 6, 고침 12) = plan §B 16개 + 포트 공통 시험 conversation_store_contract.dart + 공용 확인 창 chat_delete_dialog.dart(§E.2 다른 점 5). 그 밖의 계획 밖 파일 0"
  protected_paths: "server 변경 0, pubspec.yaml·pubspec.lock 변경 0, packages/kolbi_core/lib/src/chat/chat_entries.dart 변경 0, packages/kolbi_ui 변경 0(final/server_diff.txt, pubspec_entries_diff.txt)"
  plan_deviations:   # 전문은 §E.2 "계획과 다른 점" 1~15
    - "1 포트: importAll(archive, {required now, required retention})(계획은 importAll(archive)), 포트에 hiddenNewerRecord 읽기를 더함(메모리 어댑터는 늘 거짓)"
    - "2 ChatArchive.entries는 저장용 JSON 목록(모르는 종류를 건너뛰려고)"
    - "3 저장 항목마다 schemaVersion이 들어 있음(CHAT-001 toJson 그대로, chat_entries.dart를 고치지 않으려고)"
    - "4 날짜 머리줄 문구는 intl ko 형식 대신 core chatDayLabel(위젯 시험에서 ko 날짜 자료가 초기화되지 않음). 문구는 계획과 같음"
    - "5 파일 16 -> 18(포트 공통 시험, 공용 확인 창 chat_delete_dialog.dart)"
    - "6 이력 연산(하나·여럿 지우기, 모두 지우기, 보존 기간 지우기, 시작)을 앱 core ChatHistory(chatHistoryProvider)에 모음. 제어기 자신의 add는 신호 없이 바로 다시 읽음"
    - "7 비서를 열 때의 지우기는 첫 프레임 뒤(Riverpod은 그리는 중 provider 상태를 바꾸지 못함). 며칠 켜 둔 앱에서 지난 항목이 한 프레임 보일 수 있음"
    - "8 2,000자는 코드 포인트 기준(truncateToCodePoints 재사용)"
    - "9 메모리 어댑터도 가리기·상한·보존 기간을 똑같이 따름(REQ-015)"
    - "10 AC-003 후보 이름은 시험용 가짜 장소 저장소의 이름으로 단언, 좌표는 키 이름이 없는지로 단언"
    - "11 AC-013 '이름을 지우고 [저장]'은 양식 검사가 막으므로 빈 이름(막힘)과 다른 이름 둘 다로 단언"
    - "12 AC-010 확인 창이 뜬 순간의 멈춤은 대화 메뉴 아래 시트가 뜰 때 이미 멈춤. 6초·10초 동안 요청 0개로 단언"
    - "13 localProfileId는 저장소 provider를 처음 읽을 때 생김. 시험은 보낸 뒤 32자 16진임을 단언"
    - "14 chat_test.dart AC-001은 RecordingStore(메모리)라 대화 키가 없지만 AC-016 표의 꼴로 바꿈"
    - "15 서식은 새 파일과 기준에서 서식이 맞던 고친 파일만. settings_screen.dart·app_settings.dart는 손으로 맞춤"
  test_notes:
    - "M1은 시험 먼저(red/m1_core_red.txt). M2~M4는 같은 마일스톤 안에서 구현 뒤 시험을 쓰고, 앞 마일스톤 코드로 되돌려 실패를 확인함(red/m2_*, m3_red_without_settings_section.txt, m4_red_without_delete_ui.txt)"
owner_decisions:
  - "OD-1~OD-6 모두 결정(2026-11-29 소유자, spec HISTORY 0.1.1~0.1.3). OD-6은 spec §5의 결정대로 구현, 추가 확인 없음"
  - "plan-audit: review-1 FAIL 0.79 -> 0.1.2 반영 -> review-2 PASS-with-debt 0.87 -> 0.1.3 반영"
  - "서버 다루기: run·sync는 server/.env를 읽지 않음. sync는 서버를 띄우거나 멈추지 않음. 소유자 웹 검토의 연습 서버는 오케스트레이터가 다룸"
  - "열린 결정(소유자 결정 대기, SPEC-CHAT-002로 넘김): 카운트다운 카드 '부탁할 일' 칸의 카드 번호 노출과 원문의 서버 전송을 어떻게 할지(아래 owner_screen_review 셋째 항목)"
owner_screen_review:   # 2026-11-30, 소유자가 웹 빌드(127.0.0.1:8790)와 연습 서버로 봄
  - note: "부탁에 카드 번호를 넣어 보내면 보낸 말풍선에 바로 '카드 ••••'로 보임. 기기 저장(localStorage flutter.chatHistory.*)에는 가린 값만 있고 '4111'이 없음"
    decision: "동작 확인(REQ-004, AC-004). 코드 변경 없음"
  - note: "다시 불러오면 말풍선, 진행 상태 카드('라파스타 · 통화 중'), 요약이 돌아옴. 카운트다운은 이어지지 않음"
    decision: "동작 확인(REQ-002, AC-002). 소유자가 변경 요청 없이 '이어서 진행'"
  - note: "카운트다운 카드의 '부탁할 일' 칸(countdown_card.dart:300-304, _draft.goal을 그대로 보임)에 카드 번호 전체가 보이고, 그 원문이 통화 목표(goal)로 서버에 감(SPEC-CHAT-001 접수 동작)"
    decision: "이 SPEC에서 고치지 않음(범위는 저장뿐, REQ-004·OD-4는 저장할 때만 가림, 서버에 가는 요청은 가리지 않음). 소유자 결정 대기 항목으로 SPEC-CHAT-002(대화 속 카드 재작업)로 넘김. SPEC-CHAT-002 spec.md 0.0.4 §1.2에 범위 메모"
known_limits:
  - "말풍선마다 ⋮ 단추(48dp)가 붙어 말풍선 폭이 줄고 대화가 빽빽해 보임(소유자 검토 메모)"
  - "날짜 머리줄은 하루짜리 대화에도 첫 항목 위에 붙음"
  - "웹에서는 localStorage flutter.chatHistory.<ID>에 암호화 없이 남음(spec §4, OD-2). 모바일도 SharedPreferences라 암호화하지 않음"
  - "비서를 열 때의 보존 기간 지우기는 첫 프레임 뒤라 며칠 켜 둔 앱에서 지난 항목이 한 프레임 보일 수 있음(다른 점 7)"
  - "보내는 중 모두 지우기 뒤 응답이 오면 진행 상태 카드와 요약이 빈 대화에 나타남(REQ-010대로)"
  - "카운트다운 카드의 '부탁할 일' 칸은 가리지 않은 원문을 보이고 서버에도 원문이 감(SPEC-CHAT-002로 넘김)"
  - "높은 버전 레코드가 있으면 새 대화는 메모리에만 있고 설정의 '대화 기록' 칸에 안내만 함(OD-6)"
  - "'이 기기 초기화'·로그아웃이 아직 없어 그때 clear()를 부를 일이 남음(§E.1)"
debt_carried:
  - "실기기(iOS·Android)에서 다시 켜기·지우기·보존 기간 미확인(위젯 시험과 웹 검토만)"
  - "main.dart의 startChatHistory 호출은 시험되지 않음(웹 빌드와 웹 검토로만 확인)"
  - "계정·서버 저장으로 옮기는 일(importAll/exportAll의 실제 쓰임)은 Phase 0 계정 때"
owner_checks_pending: ["실기기에서 앱을 다시 켜면 대화가 돌아오는지", "실기기에서 보존 기간을 줄였을 때 바로 지워지는지", "실기기 화면 낭독기로 [이 메시지 지우기]·[이 날짜 지우기] 맞춤 동작", "카운트다운 카드 '부탁할 일' 칸의 카드 번호 처리 방향(SPEC-CHAT-002 계획 때 결정)"]
docs_updated: [".moai/project/structure.md", ".moai/project/tech.md", ".moai/project/codemaps/{modules,dependencies,data-flow,entry-points}.md", ".moai/specs/EPIC-KOLBI-APP/overview.md", ".moai/specs/SPEC-CHAT-002/spec.md", "README.md"]
```

## §E.5 Sync 감사

- 감사 1차: PASS-with-debt, 조화 평균 0.895(Functionality 0.92, Security 0.88, Craft 0.88, Consistency 0.90). 반드시 고칠 것 없음. 보고서: 기본 체크아웃 `.moai/reports/sync-audit/SPEC-CHAT-004-audit-1.md`. 감사자가 HEAD `75bc8bc`에서 다시 돌린 출력은 `.moai/state/verify/SPEC-CHAT-004/audit/`.
- S1 고침: `codemaps/modules.md`의 CHAT-001 포트 행 문구.
- 알려진 한계로 둔 것:
  - N1: 가리기 정규식은 밑줄 구분 기호(`4111_1111_1111_1111`)와 다른 숫자 체계를 가리지 않는다. 사양 정규식 그대로이며 다음 SPEC에서 소유자에게 묻는다.
  - N2: 날짜 지우기는 확인 창을 띄우기 전에 지울 목록을 정한다. 창이 떠 있는 동안 늦은 응답으로 생긴 같은 날 항목은 남는다(추론, 재현 안 함).
  - N3: 항목을 더할 때마다 레코드 전체(최대 256KB)를 다시 인코딩한다(측정 안 함).
  - N4: 저장소 쓰기 Future를 기다리지 않아 쓰기 실패가 드러나지 않을 수 있다(가설).
- 상태 `completed`(0.1.5).
