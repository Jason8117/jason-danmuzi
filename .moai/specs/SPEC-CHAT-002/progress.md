# SPEC-CHAT-002 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_complete_at: 2026-11-30
base_sha: ef52458   # main, SPEC-CHAT-004 병합(PR #7) 직후
tier: L
artifacts: [spec.md, plan.md, acceptance.md, design.md, research.md, progress.md]
req_count: 19
ac_count: 19
planned_files: 27   # 새 파일 7, 고침 20 (plan.md §B). OD-9 (A)로 서버 목표 가림 파일 셋 빠짐, 0.1.2에서 chat_thread.dart 더함(감사 M1)
server_change: none
new_dependency: none
open_decisions: 0   # OD-3 2026-11-29, 나머지 2026-11-30 소유자 결정. OD-1 (C), OD-8 (B), OD-9 (A), 나머지 권장 기본값
owner_decisions_applied: 2026-11-30
version: 0.1.3
plan_audit: review-1 FAIL 0.84 → 0.1.2; review-2 FAIL 0.87 (M1 only) → 0.1.3; review-3 PASS-with-debt 0.90 → 0.1.4 S1·N1~N5 반영(4차 감사 불요, 감사자 의견)   # .moai/reports/plan-audit/SPEC-CHAT-002-review-{1,2}.md
committed: true
```

- 작성: manager-spec, 2026-11-30. 작업 트리 `wt-chat-002`(브랜치 `feat/SPEC-CHAT-002`, base `ef52458`).
- 0.0.4 요약 문서를 전체 계획으로 바꿈. §1.1 소유자 결정은 REQ-001~REQ-013으로, §1.2 카드 번호는 OD-9·REQ-015, SPEC-CHAT-004 sync 감사 N1은 OD-10·REQ-016으로.
- 0.1.0의 요구사항은 권장 기본값으로 적었고, 0.1.1에서 소유자 결정으로 고쳤다(맨 아래 줄).
- 확인한 것: 인용한 줄 번호는 `ef52458` 작업 트리에서 직접 읽어 맞춤(`research.md`). 승인 모델에 종류·금액 필드가 없음(`call_models.dart:115-144`, 서버 `types.ts:43-52`). 저장 가리기 정규식이 밑줄을 일부러 잇지 않음(`chat_retention.dart:36-38`). 서버는 승인 코멘트만 가리고 통화 목표는 가리지 않음(`callService.ts:377`, `prompts.ts:25`). 등록부의 `taskStatus` 빌더를 부르는 시험이 없음. 기존 시험 영향은 시험 파일을 읽어 판정함(`research.md` R5, `acceptance.md` AC-018 표).
- 확인하지 못한 것: 기존 시험 판정의 실행 확인(시험을 돌리지 않음), 통화 AI가 원문 카드 번호를 상대에게 말하는지(OD-9 (A) 잔여 위험), 실제 승인 질문의 금액 표현 꼴, 밝은 승인 카드의 실제 모양, 실기기 단호한 알림.
- 읽지 않은 것: `server/.env`(규칙대로). 개발 서버는 건드리지 않음.
- 2026-11-30 소유자 결정 반영(0.1.1, manager-spec): OD-1 (C) 말로도 확정(승인 말 표 여덟과 전체 일치, 대화 승인 하나·카드 2초 이상·보내는 중 아님·물음표 아님, 되읽기 줄은 메모리만), OD-8 (B) 금액 칩(질문 문장 읽기, 확신 없으면 칩 없음, 대화 승인 카드에만), OD-9 (A) 화면만 가림(서버로는 원문, `chat_storage_test.dart:631` 그대로), OD-2·OD-4~OD-7·OD-10·OD-11 권장 기본값. REQ-005·REQ-015 고쳐 씀, REQ-019·AC-019 새로 둠(19/19). 계획 파일 29 → 26. plan audit-ready 상태 유지(plan_audit는 아직 돌리지 않음).
- 2026-11-30 plan-audit 1 반영(0.1.2, manager-spec): 감사 결과 FAIL 0.84(Tier L 기준 0.85, `.moai/reports/plan-audit/SPEC-CHAT-002-review-1.md`). 소유자 결정(OD-1 (C), OD-8 (B), OD-9 (A), 나머지 기본값)은 그대로 두고 오케스트레이터 결정에 따라 고침. 고치기 전 코드에서 다시 확인한 사실은 `research.md` R3.1.
  - M1: `chat_thread.dart`에 선택 인자 `afterEntry` 하나(기본 `null`이면 지금과 같음)를 더해 되읽기 줄을 요약 바로 아래에 그림. 파일 26 → 27, PRESERVE는 그 파일의 나머지 전부로 좁힘. 입력줄 위에 몇 초 보이는 안은 REQ-005 문장과 타이머 시험이 더 바뀌어 고르지 않음.
  - M2: 2초 조건은 머리 승인 ID가 바뀔 때 거는 2초 `Timer`(`_settledApprovalId`). AC-005는 `tester.pump(Duration)`으로 적음.
  - M3: 초점을 (작업 ID, 승인 ID) 쌍으로. 비우는 주체 없이 비교만으로 끝난 초점이 빠짐. "같은 스냅숏에서 A 만료·B 도착"을 AC-010·엣지 케이스·`kolbi_core` 대기열 표에 더함.
  - S1 승인 ID 키(AC-001), S2 입력 시작 때의 머리 승인 ID(`changed`, AC-005), S3 승인 말 규칙과 물음표 어디든 금지(design §5, 예시 표 40줄), S4 가려진 동안 생긴 카운트다운의 첫 표시 소비(REQ-002, AC-002), S5 카드 번호 꼴 표시 가림 `maskCardNumbersForDisplay`(REQ-015, design §3.4, AC-015), S6 띠 닫기와 생략한 띠의 재알림(REQ-011, AC-011), S7 `chatCommandFor(..., {bool liveCall = false})`와 `ChatAskReason.hangUp`(REQ-009, AC-009).
  - 반영한 N: N1(물음표가 든 거절 → 되묻기), N3(조건 칸 수명, design §1.2), N4(줄 번호), N5(REQ-005의 잔여 위험을 acceptance로), N6(초점으로 열면 알림 하나, AC-017), N7(금액 표지의 공백·범위 문구), N10(위험 표에 M3·S1·S4), N11(옛 앱의 영구 손실), N9(M2·S2·S3로 해소).
  - 두고 간 N: N2(게이트에 "남은 초 > 0") — 남은 초를 재려면 다시 실제 시계나 주입 시계가 필요해 M2에서 피한 문제가 돌아오고, 만료 직후 409는 기존 오류 띠와 AC-005의 409 줄로 이미 덮임(잔여 위험에 적음). N8(`requestedAt` 없을 때 `DateTime.now()`) — 서버가 늘 보내므로 실제 영향이 작고 모델 파일(`call_models.dart`)은 PRESERVE.
  - S5 표시 가림의 위쪽 한계: 오케스트레이터 안은 13~19자리였으나, 19자리를 넘는 카드 번호+유효기간 꼴("4111 1111 1111 1111 1228")이 화면에 그대로 보이게 되므로 위쪽 한계를 두지 않고 전화번호·날짜 꼴 조각을 빼는 규칙으로 정함(전화번호 둘·날짜 범위는 그 규칙으로 빠짐). 확인이 필요하면 2차 감사나 오케스트레이터가 볼 것.
  - S3에 감사 권고 (2)를 함께 반영: 규칙 밖이지만 "승인"이 든 짧은 말(숫자·부정·조건 표지 없음)은 조건 칸 대신 버튼 안내.
  - 요구사항 19개, 인수 기준 19개 그대로. plan_status는 audit-ready 유지.
- 2026-11-30 plan-audit 2 반영(0.1.3, manager-spec): 감사 결과 FAIL 0.87(must-pass 일곱 모두 통과, must-fix M1 하나, `.moai/reports/plan-audit/SPEC-CHAT-002-review-2.md`). 고치기 전 코드에서 다시 확인한 사실은 `research.md` R3.2.
  - M1: design §3.3의 "원" 바로 뒤 경계를 "끝·공백·문장부호·조사"로 되돌림. 공백 0~1개 건너뛰기는 대략·한계 표지에만. 규칙을 Dart로 옮겨 예시 표 26줄을 돌림: `0.1.3 rule (space allowed): 26/26 match`(0.1.2 문구는 22/26, 감사와 같은 네 줄이 어긋남).
  - S1: 2초 타이머는 비서가 지금 화면(`isCurrent`, 카운트다운 `_covered`와 같은 판정)이고 앱이 앞에 있을 때(0.1.4: 처음 값·`resumed`·`inactive`)만 흐르고, 가려지면 끊고 다시 보일 때 새로 2초(REQ-005 (b), design §5.2, plan §A.3, AC-005 새 줄, 시험 D 12).
  - S2: 승인 카드가 자리에 있는 동안의 첫 표시 미리 소비를 대기 카드 전부로 넓힘. 장소 후보 카드는 [다시 찾기]로 시작하고 자동 선택하지 않음(`place_candidates_card.dart:63-69`, REQ-002, AC-002 새 줄, 시험 D 11).
  - S3: `ChatApprovalCard`의 선택 인자 `now`를 `ApprovalCard(now:)`(`approval_card.dart:14`)로 넘기고, AC-004 (2)를 카드를 직접 그려 시계를 옮기는 시험으로 고침.
  - 반영한 N: N1(공백 없는 날짜 범위·빗금 전화번호 둘·공백 띄운 전화번호 둘·전각 꼴을 잔여 위험과 design §3.4에 적음, 규칙은 그대로), N2(띠를 승인 ID별 컨트롤러와 `onVisible` 판정으로 그 띠만 닫음, `hideCurrentSnackBar()` 안 씀), N3(앱 시작 때 대화 제어기가 만들어짐을 plan §A.7에 적고 `chat_storage_test.dart:786-881`을 run M1 확인 목록에), N4(AC 공통 문단에 `settle` 0.8초, AC-005 (6)은 `tester.pump()`만), N5(0줄이면 묶음 없음, AC-008), N8(AC-009·AC-018 표에 "새 묶음").
  - 두고 간 N: N6(조건 칸이 가득 차 입력칸에 되돌린 문장은 `_seenApprovalId`를 적지 않음) — 그 문장은 조건 칸 갈래라 승인 말일 수 없어 안전 영향이 없고 기록만 함. N7("승인 없음" 문장을 비대화 승인이 띠로 떠 있을 때 달리 말하기) — 동작 변화가 없는 문구 개선인데 `chatCommandFor`에 승인 대기 정보를 더 넘겨야 하고 기존 시험 문장(`chat_test.dart:603`)도 갈래가 생겨, 띠가 바로 보이는 상황이라 이번에는 넣지 않음.
  - 요구사항 19개, 인수 기준 19개, 파일 27개 그대로. plan_status는 audit-ready.

## §E.2 Run-phase Evidence

### 사전 확인과 기준선(2026-11-30)

- 작업 트리 `wt-chat-002`, 가지 `feat/SPEC-CHAT-002`, 시작 커밋 `ffb5d35`(계획 커밋 다섯 개, 기준 `ef52458` 위). 방법론은 TDD(manager-develop, cycle_type=tdd). `git status --short` 빈 출력.
- 기준선(출력 전문은 `.moai/state/verify/SPEC-CHAT-002/baseline/`):
  - `cd app && flutter --suppress-analytics test` → `00:36 +294: All tests passed!`, exit 0
  - `cd app && flutter --suppress-analytics analyze` → `1 issue found`(info `use_null_aware_elements`, `test/support/fakes.dart:54:5`)
  - `cd packages/kolbi_core && dart test` → `00:01 +174: All tests passed!`
  - `cd packages/kolbi_ui && flutter --suppress-analytics test` → `00:08 +75: All tests passed!`
  - `npm --prefix server test` → `Test Files 23 passed (23)`, `Tests 469 passed (469)`, exit 0
- AC-018의 "그대로 통과 예상" 시험을 실행으로 확인했다(`baseline/m1_confirmation.txt`, `+8: All tests passed!`): `chat_storage_test.dart`의 "AC-003: a task's transcript and approval are never stored"(`:599-621`), "AC-004: the bubble shows the masked value at once; the server got the original"(`:623-636`), "AC-008" 보존 시험 넷(`:786-881`), `chat_test.dart`의 "follows its own task over the live channel and opens the detail"(`:657-709`). `ApprovalListener`가 대화 승인 대기열을 듣게 된 M4 뒤에도 같은 묶음이 `+8: All tests passed!`(`red/m4_confirmation_after.txt`)라 blocker는 없었다.

### 마일스톤과 커밋

| 마일스톤 | 커밋 | 내용 |
|---|---|---|
| M1 | `135a87a` | `kolbi_core` `chat_approval.dart`(대기열, 승인 명령 규칙과 승인 말 규칙, `spokenApproveGate`, 금액 읽기와 칩 문구), `SummaryKind` 넷, 승인 없음 문장과 `liveCall`·`ChatAskReason.hangUp`, 밑줄 구분 기호, `maskCardNumbersForDisplay`. `chat_test.dart:603` 문장. spec.md `status: draft → in-progress` |
| M2 | `697a176` | 셸 대기열·초점·`chatLiveCallProvider`, 등록부 승인 카드 자리(`ChatApprovalLink`), `ChatApprovalCard`, `ApprovalCard` 선택 인자, 비서 화면의 자리 우선·첫 표시 소비·승인 갈래·2초 타이머·입력 시작 머리·단호한 알림·만료 요약·되읽기 줄, 대화 제어기 요약과 `spokenEchoes`, `ChatThread.afterEntry`, 알림 띠의 대화 승인 생략과 띠 수명 |
| M3 | `1ceb8b9` | `ChatCallTranscript`, 진행 상태 카드의 묶음과 [통화 끊기], 등록부 `onHungUp`, 비서 화면의 `liveCall` 넘김 |
| M4 | `514abd7` | `openAssistantForApproval`, `openApprovalInChat`, 띠 [답하기]와 업무 탭 승인 행 → 대화, AC-018 표의 `live_call_test.dart` (4)(5)와 `shell_test.dart` (5) |
| M5 | `d5022be` | 카운트다운·확인 카드의 카드 번호 표시 가림과 안내 줄, AC-015·AC-016·AC-017 시험 |

### RED 증거(정직하게 적음)

모든 마일스톤에서 시험을 먼저 쓰고 구현 전에 돌렸다. 출력 전문은 `.moai/state/verify/SPEC-CHAT-002/red/`.

- M1 `red/m1_core_red.txt`: 컴파일 실패(`Type 'ChatApprovalItem' not found` 등, `+0 -3`). 처음 실행에서 시험 도우미의 `CallTask(isSimulated:)` 누락도 함께 드러나 시험 쪽을 고쳤다. 구현 뒤 `red/m1_core_green.txt` `+286`.
- M2 `red/m2_app_red.txt`: 컴파일 실패(`chat_approval_card.dart` 없음). 구현 뒤 두 가지 돌연변이로 시험이 실제로 잡는지 확인했다.
  - `red/m2_mutation_gate_off.txt`: `settled`·`sameAsSeen`을 늘 참으로 바꾸면 AC-005 시험 넷이 실패(`+9 -4`).
  - `red/m2_mutation_no_claim.txt`: 승인 카드가 자리를 가진 동안의 첫 표시 소비를 빼면 AC-002 시험 둘이 실패(`+5 -2`).
- M3 `red/m3_app_red.txt`: `+3 -5`. 미리 통과한 셋은 "끝난 통화에는 단추 없음", "통화 글은 저장하지 않음", "대화 통화가 없으면 '지금 진행 중인 통화가 없어요'"로, 앞의 둘은 고치기 전 코드에도 해당 화면 요소가 없어서이고 셋째는 M1의 `liveCall` 기본값(`false`)이 이미 그 답을 내서다.
- M4 `red/m4_app_red.txt`: `+45 -10`. 띠 생략·띠 수명 시험(AC-011 넷)과 AC-013 [자세히 보기]는 M2에서 이미 구현되어 통과했다(아래 "계획과 다른 점" 2, 5).
- M5 `red/m5_app_red.txt`: `+4 -2`. 실패한 것은 AC-015 표시 가림 둘. AC-015의 날짜·전화번호 시험, AC-016(밑줄은 M1), AC-017 지침·360×640 시험은 앞 마일스톤 코드로 이미 통과했다.

### AC 결과표

시험 파일: 앱 `app/test/chat_approval_test.dart`(이하 A), `app/test/chat_call_test.dart`(이하 C), core `packages/kolbi_core/test/chat_approval_rules_test.dart`(이하 R), `chat_commands_test.dart`(이하 CC), `chat_store_test.dart`(이하 S).

| AC | 결과 | 시험 |
|---|---|---|
| AC-001 | PASS | A "AC-001: a chat task's approval shows the whole card", "AC-001: oldest first, one waiting line; the next comes when it ends"(조건 칸이 다음 승인으로 넘어가지 않음 포함), "AC-001: another task's approval does not come by itself (OD-4 (A))", "AC-001: answered elsewhere, the card goes", R "chatApprovalQueue (AC-001)" 5개 |
| AC-002 | PASS | A "AC-002: a counting countdown stops; it comes back paused and never counts by itself", "AC-002: a countdown made under the approval card starts paused", "AC-002: a place card made under the approval card never searches or picks", "AC-002: a create request out when the approval comes still lands". 빈 대화에서 승인만 있을 때의 대화 배치는 A "AC-010: [답하기] on today opens the assistant on that approval"(대화 기록 없음) |
| AC-003 | PASS | A "AC-003: a chip, then [승인]; [거절] with nothing", "AC-003: everything is disabled while sending; a second tap sends nothing", "AC-003: a 409 keeps the card and the condition; no summary" |
| AC-004 | PASS | A "AC-004: expiry leaves one summary and sends nothing", "AC-004: expired while the assistant was closed: no summary", "AC-004: the chat card passes its clock; 30 s and 10 s are read once each" |
| AC-005 | PASS | A "AC-005: \"승인\" after 3 s presses [승인] with the condition; the echo shows once, not stored", "AC-005: each spoken-rule sentence approves exactly once", "AC-005: agreement, question marks and \"승인하자\" never approve", "AC-005: conditions and negations go to the field", "AC-005: two approvals, too soon, sending: nothing; 2 s pass, then one", "AC-005: a sentence begun on A never approves B", "AC-005: spoken: listening began on A, the final words come on B", "AC-005: covered by the plan card, the menu sheet or the background: the 2 s start again", "AC-005: a 409 leaves no summary and no echo", R "spoken approval rule (AC-005, design.md §5.1)", "chatApprovalCommandFor" 40줄 표, "spokenApproveGate" 6줄 |
| AC-006 | PASS | A "AC-006: \"거절\" by text and voice; sending; asked back", "AC-006: without an approval card \"승인\"/\"거절\" have nothing to answer", R 표의 거절·되묻기 줄과 "거절하고 다른 데 찾아 줘" |
| AC-007 | PASS | A "AC-007: another sentence goes to the field, never to intake or the record", "AC-007: a full field sends the sentence back to the input" |
| AC-008 | PASS | C "planning: none; on a call: the last 3, all, then 3 again", "a new line shows and is not announced; the status text stays single", "after the call: one folded line that opens; no \"(0줄)\" button", "the transcript is never stored" |
| AC-009 | PASS | C "one cancel, no dialog, disabled while sending, one summary", "an ended call has no button", "\"끊어\" by text and voice only answers"(승인 카드 갈래 포함), "no chat call: \"지금 진행 중인 통화가 없어요\"; the confirm card stays", CC "hang-up words (SPEC-CHAT-002 AC-009)" 12줄 |
| AC-010 | PASS | A "AC-010: [답하기] on today opens the assistant on that approval", "AC-010: from another task's screen, it closes first", "AC-010: the opened one goes first, the chat one waits", "AC-010: an approval that ended before [답하기]", "AC-010: the focus is the pair: B on the same task is not the focus", `live_call_test.dart` "approval alerts from the live and assistant screens" (4), `shell_test.dart` "opening a task switches to the tasks tab" (5) |
| AC-011 | PASS | A "AC-011: open assistant: no banner for a chat approval, one for another task", "AC-011: with the plan card over the assistant, [답하기] closes it", "AC-011: opened by its button, the head's banner closes; another stays", "AC-011: skipped while open, the banner comes once the assistant closes", `live_call_test.dart` (5)와 같은 시험의 같은 업무 띠 없음 단언(그대로) |
| AC-012 | PASS | A "AC-012: the tasks tab's in-call approval row opens the conversation"(통화 중 승인 행 → 대화, `awaiting_approval` 행 → 업무 상세). 오늘 화면 행은 `shell_test.dart`·`approval_flow_test.dart` 수정 없이 통과 |
| AC-013 | PASS | A "AC-013: [자세히 보기] on the approval card opens the task screen", 수정하지 않은 `chat_test.dart`(진행 상태 카드 [자세히 보기]), `live_call_test.dart` AC-011 (1)~(3)·AC-012, `approval_card_test.dart`, `approval_flow_test.dart` 통과 |
| AC-014 | PASS | A "AC-014: what stays after a restart is the fixed summary only"(저장 값에 질문·금액·조건·통화 글·칩 문구·승인 ID 없음, `{"template":"approvalApproved"}`만), A AC-005 첫 시험의 저장 단언(되읽기 줄·질문 없음, 요약과 사용자 말 "승인" 있음), C "the transcript is never stored"와 끊기 요약(`hungUp`), CC "approval and hang-up summaries (SPEC-CHAT-002)"(왕복과 `sanitizeForStorage` 불변, `targetName` 없음) |
| AC-015 | PASS | A "AC-015: the countdown hides the card number; the server gets the original", "AC-015: the confirm card hides it when read, shows it when edited, sends it as is", "AC-015: dates and phone numbers stay readable, without the notice", S "maskCardNumbersForDisplay (SPEC-CHAT-002 AC-015)" 12줄, 수정하지 않은 `chat_storage_test.dart` "AC-004: …the server got the original" 통과 |
| AC-016 | PASS | S "maskForStorage (AC-004)"의 밑줄 줄과 기존 19줄, A "AC-016: a stored underscore number is not masked again; new lines are" |
| AC-017 | PASS | A "AC-017: one assertive line per approval; reopening does not repeat it"(카드는 살아 있는 영역 아님), "AC-010: [답하기] on today…"의 초점 알림 하나, "AC-017: the approval card and the call bundle meet the four guidelines", "AC-017: 360x640 at x2: no overflow, both buttons reachable, the input on screen", C "a new line shows and is not announced…" |
| AC-018 | PASS | 서버·의존·`kolbi_ui` diff 빈 출력, 전체 회귀 통과(아래). 바뀐 기존 시험 파일은 AC-018 표의 다섯(`chat_test.dart`, `live_call_test.dart`, `shell_test.dart`, `chat_commands_test.dart`, `chat_store_test.dart`)뿐 |
| AC-019 | PASS | A "AC-019: the amount chip comes first and only fills the field", "AC-019: no amount, or two: no chip", R "approvalAmountFor and approvalAmountLabel (AC-019, design.md §3.3)" 26줄과 문구. 업무 상세·통화 중 화면은 `ApprovalCard`의 `leadingQuickReply` 기본값(`null`)이라 칩이 없고 그 화면 시험은 수정 없이 통과 |

합계 19/19 PASS.

### 계획과 다른 점

1. `chat_test.dart:603`(AC-018 표)을 M2 대신 M1에서 고쳤다. M1의 core 문장 바꿈이 그 시험을 깨므로, 커밋마다 전체 시험이 통과하도록 같은 커밋에 넣었다.
2. 알림 띠 규칙 일부를 M4에서 M2로 앞당겼다: 비서가 지금 화면일 때 대화 승인의 띠를 띄우지 않음(알린 것으로 치지 않음), 승인 ID별 컨트롤러, 비서가 지금 화면이 되면 머리 승인의 띠를 닫음, 위치·대기열이 바뀌면 다시 판정. M2 위젯 시험에서 떠 있는 띠가 보내기 단추를 덮어 누름이 [답하기]로 가는 일이 생겼기 때문이다. 그래서 `navigation.dart`의 `assistantLocation`도 M2에 들어갔다. [답하기]·업무 탭 이동과 `openAssistantForApproval`은 계획대로 M4.
3. "그 승인 요청은 이미 끝났어요"는 셸의 `takeEndedNotice()` 표시 대신 `openApprovalInChat`이 대화 제어기의 `say`로 바로 남긴다. 비서가 이미 열려 있든 닫혀 있든 한 번만 남고 정해진 비서 말이라 저장해도 된다. 초점 승인의 단호한 알림은 초점 제어기의 `takeAnnounce()` 한 번 쓰는 표시로 처리했다.
4. 승인 카드 손잡이의 이름과 모양: 셸 `chat_cards.dart`에 `ChatApprovalLink`(비서가 가짐)와 `ChatApprovalTarget`(카드 상태가 구현)을 두고, `ApprovalCard`의 선택 인자 이름은 `link`다(계획은 `handle`). 기능끼리 가져오지 않으려면 손잡이 형식이 셸에 있어야 해서다. `leadingQuickReply`는 `(label, text)`에 `key`를 더한 레코드다(`chat-approval-amount` 키를 위해).
5. 대화 승인 카드의 [자세히 보기]는 카드가 `openTask`를 직접 부르지 않고 셸 등록부가 넘기는 `onDetail`로 연다. 기존 시험 `chat_test.dart:818`("chat 폴더에서 `openTask`는 `task_status_card.dart`만")이 AC-018 표 밖이라 고칠 수 없어서다.
6. 만료 요약은 대기열 알림 안에서 바로 쓰지 않고 `Future.microtask`로 미룬다. provider가 다시 계산되는 중에 대화 제어기를 바꾸지 않기 위해서다.
7. 비서를 열 때 대화 승인이 있으면 대화 기록이 없어도 글 방식으로 시작한다(듣기를 저절로 시작하지 않음). 계획에 적히지 않은 세부다.
8. AC-015 (2): 확인 카드는 한 번 연 고치기 칸을 닫는 동작이 없어서 "사용자가 적은 뒤 읽기 표시로 돌아옴"을 그대로 재현할 수 없다. 접수 응답의 부탁 문장으로 읽기 표시를 만들고, 읽기 표시는 가려지고, 고치기 칸은 원문이며, [이대로 시작]의 `goal`은 원문임을 단언했다.
9. 셸의 `chat_cards.dart`와 `chat_approvals.dart`가 비서 기능의 `conversation.dart`를 가져온다(`conversation.dart`도 `chat_cards.dart`를 가져오는 순환 import). 셸이 기능을 가져오는 것은 이미 있는 구조이고 `architecture_test.dart`는 통과한다.
10. 시험 보정: 대화 목록은 게으르게 그려지므로 비서 말 문장은 화면 찾기 대신 대화 제어기 상태로 셌다. 현재 Flutter의 `SnackBar`는 동작 단추가 있으면 저절로 사라지지 않아(`persist`), 시험 두 곳에서 사용자가 띠를 치우는 것처럼 직접 닫았다(타이머 시험 하나, 초점 순서 시험 하나).
11. 서식: `approval_card.dart`와 `approval_listener.dart`는 기준 커밋에서 `dart format` 결과와 달라(줄 폭 120) 서식을 돌리지 않고 손으로 맞췄다. 나머지 고친 파일과 새 파일은 `dart format`으로 맞췄고 무관한 줄은 바뀌지 않았다.
12. 소유자 웹 검토: `chat_thread.dart`의 자리 배치(PRESERVE)에서 "지금 할 일" 자리의 `ResponsiveBody`에 `shrinkHeight: true`를 더했고, `ChatInputArea.statusLabel`을 null 허용으로 바꿨다. `assistant_test.dart`(PRESERVE)의 기다림 칩 단언 두 곳을 고쳤다. 아래 "소유자 웹 검토 반영" 참고.

### 최종 검증(HEAD `d5022be`, 출력 전문 `.moai/state/verify/SPEC-CHAT-002/final/`)

```
$ cd app && flutter --suppress-analytics test
00:32 +350: All tests passed!
exit=0

$ cd app && flutter --suppress-analytics analyze
   info • Use the null-aware marker '?' rather than a null check via an 'if'. Try using '?' • test/support/fakes.dart:54:5 • use_null_aware_elements
1 issue found. (ran in 1.8s)

$ cd packages/kolbi_core && dart test
00:01 +286: All tests passed!
exit=0

$ cd packages/kolbi_core && dart analyze
No issues found!

$ cd packages/kolbi_ui && flutter --suppress-analytics test
00:03 +75: All tests passed!
exit=0

$ npm --prefix server test
 Test Files  23 passed (23)
      Tests  469 passed (469)
exit=0

$ git diff --stat ef52458..HEAD -- server '*pubspec.yaml' '*package.json' packages/kolbi_ui
(빈 출력)

$ grep -rn "\.create(" app/lib/features/calls/presentation/chat
app/lib/features/calls/presentation/chat/chat_call_start.dart:38:    final created = await calls.create(request(settings));
```

- 앱 시험 294 → 350(+56: `chat_approval_test.dart` 48, `chat_call_test.dart` 8), core 174 → 286(+112), kolbi_ui·서버 그대로. analyze는 기준선의 1건뿐(새 경고 없음).
- 실행 단계에서 바뀐 파일은 27개로 `plan.md` §B 목록과 같다(`final/run_files.txt`).
- 범위(coverage, 줄 기준): `cd app && flutter test --coverage`(전체), `cd packages/kolbi_core && flutter test --coverage test/chat_approval_rules_test.dart test/chat_commands_test.dart test/chat_store_test.dart`의 `lcov.info`를 파일별로 셈(`final/coverage.txt`).

| 파일 | 줄 범위 |
|---|---|
| `packages/kolbi_core/lib/src/chat/chat_approval.dart` | 121/121 = 100.0% |
| `packages/kolbi_core/lib/src/chat/chat_commands.dart` | 89/89 = 100.0% |
| `packages/kolbi_core/lib/src/chat/chat_entries.dart` | 92/98 = 93.9% |
| `packages/kolbi_core/lib/src/chat/chat_retention.dart` | 67/67 = 100.0% |
| `app/lib/shell/chat_approvals.dart` | 42/42 = 100.0% |
| `app/lib/shell/chat_cards.dart` | 45/51 = 88.2%(파일 전체) |
| `app/lib/shell/navigation.dart` | 52/55 = 94.5%(파일 전체) |
| `app/lib/features/calls/presentation/chat/chat_approval_card.dart` | 38/38 = 100.0% |
| `app/lib/features/calls/presentation/chat/chat_call_transcript.dart` | 37/37 = 100.0% |
| `app/lib/features/calls/presentation/chat/task_status_card.dart` | 61/61 = 100.0% |
| `app/lib/features/calls/presentation/widgets/approval_card.dart` | 114/118 = 96.6%(파일 전체) |
| `app/lib/features/calls/presentation/approval_listener.dart` | 51/51 = 100.0% |
| `app/lib/features/calls/presentation/chat/countdown_card.dart` | 189/189 = 100.0% |
| `app/lib/features/calls/presentation/chat/confirm_card.dart` | 187/202 = 92.6%(파일 전체) |
| `app/lib/features/inbox/inbox_screen.dart` | 76/78 = 97.4%(파일 전체) |
| `app/lib/features/assistant/assistant_screen.dart` | 488/504 = 96.8%(파일 전체) |
| `app/lib/features/assistant/conversation.dart` | 110/113 = 97.3%(파일 전체) |
| `app/lib/features/assistant/chat_thread.dart` | 149/151 = 98.7%(파일 전체) |

### 확인하지 못한 것

- AC-014의 "다시 켠 뒤"는 저장소 값(다시 켤 때 읽는 값)으로 단언했고, 승인·통화 글·끊기를 한 시험에서 모두 거친 뒤 앱을 실제로 다시 띄우는 시험은 쓰지 않았다. 다시 켠 뒤 승인 카드가 스냅숏에서 그려지는 것은 저장된 진행 상태 항목과 스냅숏으로 시작하는 모든 A 시험이 같은 경로를 지난다.
- 웹 빌드와 실기기(iOS·Android)는 돌리지 않았다. 개발 서버는 띄우지 않았고 `server/.env`는 읽지 않았다.

### 남은 위험(웹 검토 때 볼 것)

- 띠가 사라지지 않음: 동작 단추가 있는 `SnackBar`는 현재 Flutter에서 저절로 닫히지 않는다. 비서 위에 계획 카드가 덮인 동안 뜬 대화 승인의 띠는, 그 승인이 머리가 아니게 되면(만료 등) 비서로 돌아와도 닫히지 않고 입력줄을 덮을 수 있다(REQ-011은 머리 승인의 띠만 닫음).
- 앱 시작 때 대화 제어기 생성: `ApprovalListener`가 대화 승인 대기열을 들으므로 대화 기록을 앱 시작 때 읽는다(보존 기간 지우기 포함). 시험상 차이는 없었다.
- 말 승인(OD-1 (C)): 받아쓰기 오인식으로 승인 말 규칙의 문장이 나오면 결제가 승인될 수 있다. 앱은 정해진 말·물음표 없음·대화 승인 하나·머리로 2초·입력 시작 때의 머리와 같음·되읽기로 줄일 뿐이다.
- 밝은 승인 카드가 어두운 대화 위에 놓인다(통화 중 화면과 같은 선택). 360×640·2.0에서 카드 몸통 스크롤로 버튼에 닿는 것은 시험했지만 실제 모양은 웹에서 볼 것.
- 표시 가림의 한계(공백 없는 날짜 범위, 빗금·공백으로 이은 전화번호 둘, 전각 날짜)와 서버로 가는 원문 카드 번호(OD-9 (A))는 `acceptance.md` 잔여 위험 그대로다.
- 옛 앱으로 내리면 새 요약 틀 넷은 읽지 못해 버려진다.
- 실기기의 단호한 알림 동작은 위젯 시험이 지나지 않는다.

### 소유자 웹 검토 반영(2026-11-30, 코드 커밋 `421ef79`)

1. 상태 칩: 입력줄 위 상태 칩은 무언가 진행 중일 때(듣는 중, 처리 중, 글로 보낸 부탁을 해석하는 중)만 보이고, 기다리는 상태에서는 칩을 숨기고 오브만 남긴다(소유자 결정). `assistant_screen.dart`의 `_chipLabel`이 듣기·처리 단계에서는 기존 문구를, 보내는 중(`_sending`)에는 "처리하고 있어요"를 주고, 그 밖에는 null을 준다. `ChatInputArea`(`chat_thread.dart`)의 `statusLabel`은 null을 받을 수 있게 됐고, 첫 화면(말하기 모드)의 칩도 같은 규칙을 따른다. 상태 바뀜 알림(`_announce`)은 그대로라서 기다림으로 돌아올 때도 화면 읽기 프로그램에는 알린다. 동의·설정 안내 같은 다른 단계는 안내 문장이 따로 보이므로 칩을 보이지 않는다.
2. 승인 카드 위치: 1456×839 웹에서 "지금 할 일" 자리의 카드가 대화 영역 위쪽에 그려져 진행 상태 카드를 덮고, 카드 아래와 입력줄 사이가 크게 비었다. 원인은 자리(`Flexible`) 안의 `ResponsiveBody`가 `Align`(`heightFactor` 없음)이라 남은 높이(85% 상한까지)를 모두 차지하고 카드를 위에 붙인 것이다. `shrinkHeight: true`로 카드 높이만 차지하게 해 입력줄 바로 위에 붙였다. 상한보다 긴 카드는 지금처럼 카드 몸통이 스크롤된다. `chat_thread.dart`의 자리 배치는 PRESERVE이지만 버그가 그 배치에 있어 인자 하나만 바꿨다(계획과 다른 점 12).
3. 시험: `chat_approval_test.dart`에 "web review" 시험 셋을 더했다(1456×839·800×2400에서 카드 아래 = 입력줄 위, 자리 높이 = 카드 높이, 자리+입력 ≤ 85%; 칩이 기다릴 때 없고 보내는 중·듣는 중에만 보임). `assistant_test.dart`의 기다림 칩 단언 두 곳(인식 실패 뒤, 앱 복귀 뒤)을 "칩 없음"으로 바꿨다(AC-018 표 밖의 PRESERVE 시험이지만 소유자 결정으로 바뀐 동작).
4. RED 증거: `.moai/state/verify/SPEC-CHAT-002/red/web-review-approval-slot.txt`(간격 140.55 / 1467.4, 기대 < 1), `.moai/state/verify/SPEC-CHAT-002/red/web-review-status-chip.txt`(기다림에서 칩 1개 발견). 고친 뒤 출력 전문은 `.moai/state/verify/SPEC-CHAT-002/web-review/`.

```
$ cd app && flutter --suppress-analytics test
00:29 +353: All tests passed!

$ cd app && flutter --suppress-analytics analyze
   info • Use the null-aware marker '?' rather than a null check via an 'if'. Try using '?' • test/support/fakes.dart:54:5 • use_null_aware_elements
1 issue found. (ran in 2.9s)

$ cd packages/kolbi_core && dart test
00:00 +286: All tests passed!
```

## §E.3 Run-phase Audit-Ready Signal

```yaml
run_status: audit-ready
run_complete_at: 2026-11-30
base_sha: ef52458
plan_head_sha: ffb5d35
head_sha: 421ef79   # 이 문서 커밋 직전의 마지막 코드 커밋(소유자 웹 검토 반영)
commits: [135a87a, 697a176, 1ceb8b9, 514abd7, d5022be, 421ef79]
ac_pass: 19/19
app_tests: "+353 All tests passed"     # 기준 +294 (웹 검토 +3)
core_tests: "+286 All tests passed"    # 기준 +174
kolbi_ui_tests: "+75 All tests passed"
server_tests: "469 passed (23 files)"
analyze: "1 issue (baseline info, test/support/fakes.dart:54:5); kolbi_core no issues"
server_diff: empty
dependency_change: none
kolbi_ui_diff: empty
create_gate: "app/lib/features/calls/presentation/chat/chat_call_start.dart:38 only"
files_changed: 27   # plan.md §B와 같음 (새 파일 7, 고침 20)
evidence: .moai/state/verify/SPEC-CHAT-002/{baseline,red,final,web-review}/
deviations: 12      # §E.2 "계획과 다른 점"
```

## §E.4 Sync-phase Audit-Ready Signal

```yaml
sync_complete_at: 2026-11-30
sync_commit_sha: 4c84d2d   # sync 커밋(뒤 커밋에서 채움)
sync_status: implemented   # completed로 올리는 일은 sync 감사 뒤 오케스트레이터(소유자 규칙)
sync_audit: "audit-1 PASS-with-debt 0.890, S1·S2 fixed → completed 0.1.6"   # .moai/reports/sync-audit/SPEC-CHAT-002-audit-1.md (주 작업 폴더)
spec_version: 0.1.5
run_start_sha: ef52458   # 코드 기준선(main, PR #7 SPEC-CHAT-004 병합). 계획 커밋 940532f~ffb5d35는 이 위
run_commit_sha: 8026b9e   # 웹 검토 기록(문서만). 코드는 421ef79(웹 검토 수정)에서 끝남. 이 sync 커밋 직전 HEAD
milestone_commits: [135a87a (M1), 697a176 (M2), 1ceb8b9 (M3), 514abd7 (M4), d5022be (M5), 39dfe92 (run 증거), 421ef79 (웹 검토 수정), 8026b9e (웹 검토 기록)]
route: B   # 작업 폴더 /Users/jason/Documents/Jason-Danmuzi/wt-chat-002의 feat/SPEC-CHAT-002, PR은 아직(병합은 소유자)
pushed_state: not-pushed
measured_by: "run 단계 기록에서 옮김(§E.2 최종 확인 d5022be, 웹 검토 수정 뒤 421ef79). manager-docs는 시험을 다시 돌리지 않았고 .moai/state/verify/SPEC-CHAT-002/{final,web-review}/의 출력 끝줄과 git diff만 직접 읽음. sync는 문서만 바꿈"
server_tests_at_sync: "npm --prefix server test -> Tests 469 passed (469), Test Files 23 (final/server_test.txt, 기준선과 같음)"
server_diff_at_sync: "git diff --stat ef52458..8026b9e -- server '*pubspec.yaml' '*package.json' packages/kolbi_ui -> 출력 없음(서버·의존·kolbi_ui 변경 0)"
app_tests_at_sync: "flutter --suppress-analytics test -> 00:29 +353: All tests passed! (web-review/app-test.txt, 421ef79 뒤. d5022be에서는 +350(final/app_test.txt), 기준 +294)"
app_analyze_at_sync: "flutter analyze -> 1 issue found. (기존 info test/support/fakes.dart:54:5 use_null_aware_elements, 새 문제 0; final/app_analyze.txt, web-review/app-analyze.txt)"
kolbi_core_tests_at_sync: "dart test -> +286: All tests passed! (final/core_test.txt, web-review/core-test.txt, 기준 +174). dart analyze -> No issues found!"
kolbi_ui_tests_at_sync: "flutter test -> +75: All tests passed! (final/ui_test.txt, 기준 +75, 바뀐 파일 없음)"
web_build_at_sync: "run 단계는 웹 빌드를 하지 않음. 소유자 웹 검토는 오케스트레이터가 띄운 웹 빌드와 연습 서버로 함(빌드 출력은 verify 폴더에 없음)"
ios_simulator_build_at_sync: "하지 않음(run·sync 모두). 실기기 확인은 owner_checks_pending"
create_call_sites: "grep -rn '\\.create(' app/lib/features/calls/presentation/chat -> chat_call_start.dart:38 하나뿐(final/create_grep.txt, 대화의 단일 출입구 그대로)"
acceptance_distinct_ac_ids: 19   # AC-001~AC-019, REQ/AC 19/19
ac_result: "19 / 19 PASS (§E.2 AC 결과표)"
coverage: "새·고친 lib 파일 줄 커버리지(final/coverage.txt, d5022be): chat_approval.dart 100.0%, chat_commands.dart 100.0%, chat_entries.dart 93.9%, chat_retention.dart 100.0%, chat_approvals.dart 100.0%, chat_cards.dart 88.2%, navigation.dart 94.5%, chat_approval_card.dart 100.0%, chat_call_transcript.dart 100.0%, task_status_card.dart 100.0%, approval_card.dart 96.6%, approval_listener.dart 100.0%, countdown_card.dart 100.0%, confirm_card.dart 92.6%, inbox_screen.dart 97.4%, assistant_screen.dart 96.8%, conversation.dart 97.3%, chat_thread.dart 98.7%(앱 파일은 파일 전체). 421ef79 뒤에는 다시 재지 않음"
frontmatter_status_transitions:
  spec.md: in-progress -> implemented   # version 0.1.4 -> 0.1.5, updated 2026-11-30, HISTORY 0.1.5 행
spec_body_annotation:   # 본문 요구사항·인수 기준은 바꾸지 않음
  spec.md: "HISTORY 0.1.5 행만(sync 기록, AC 결과, 커밋, 계획과 다른 점 12개 요약, 소유자 웹 검토와 넘긴 일, 알려진 한계)"
  acceptance.md: "완료 정의 뒤 sync 주석 8줄(AC 결과, RED 증거, OD 결정, 웹 검토로 본 AC, 웹 검토 수정, 범위 밖 발견과 넘긴 일, 알려진 한계, 실기기 미확인)"
changelog_entry_position: not-applicable   # 저장소에 CHANGELOG.md 없음. 사용자에게 보이는 변화는 README「대화로 부탁하기」에 적음
mx_scan: skipped   # 문서만 바꾼 sync. run이 단 @MX 표지는 그대로
divergence:
  planned_vs_changed_files: "git diff --name-status ef52458..8026b9e (.moai 제외) -> 28개(추가 7, 고침 21) = plan §B 27개(final/run_files.txt와 같음) + 웹 검토 수정의 app/test/assistant_test.dart(PRESERVE 시험, 기다림 칩 단언 둘). 그 밖의 계획 밖 파일 0. git diff --stat ef52458..8026b9e 전체는 35개(.moai/specs 7개 포함, 5536 더함, 114 뺌)"
  protected_paths: "server 변경 0, pubspec.yaml·package.json 변경 0, packages/kolbi_ui 변경 0(final/diff_forbidden.txt 빈 출력, sync 때 git diff로 다시 확인)"
  plan_deviations:   # 전문은 §E.2 "계획과 다른 점" 1~12
    - "1 chat_test.dart:603(AC-018 표)을 M2 대신 M1에서 고침(M1 문장 바꿈이 그 시험을 깨므로)"
    - "2 알림 띠 규칙 일부(비서가 지금 화면이면 띠 없음, 승인 ID별 컨트롤러, 머리 승인의 띠 닫기, 다시 판정)와 assistantLocation을 M4에서 M2로 앞당김"
    - "3 '그 승인 요청은 이미 끝났어요'는 openApprovalInChat이 대화 제어기 say로 바로 남김. 초점 승인 알림은 takeAnnounce() 한 번 쓰는 표시"
    - "4 손잡이: 셸 chat_cards.dart의 ChatApprovalLink·ChatApprovalTarget, ApprovalCard 선택 인자 이름 link(계획은 handle), leadingQuickReply는 (label, text, key) 레코드"
    - "5 대화 승인 카드 [자세히 보기]는 셸 등록부가 넘기는 onDetail로 엶(chat_test.dart:818 openTask 단언 때문)"
    - "6 만료 요약은 Future.microtask로 미룸(provider 재계산 중 제어기를 바꾸지 않으려고)"
    - "7 대화 승인이 있으면 대화 기록이 없어도 비서를 글 방식으로 엶"
    - "8 AC-015 (2)는 접수 응답의 부탁 문장으로 읽기 표시를 만들어 단언"
    - "9 셸 chat_cards.dart·chat_approvals.dart가 conversation.dart를 가져옴(순환 import, architecture_test.dart 통과)"
    - "10 시험 보정: 비서 말은 제어기 상태로 셈, 동작 단추가 있는 SnackBar는 저절로 닫히지 않아 두 시험에서 직접 닫음"
    - "11 approval_card.dart·approval_listener.dart는 손으로 서식을 맞춤(기준 커밋이 dart format 결과와 다름)"
    - "12 웹 검토: chat_thread.dart(PRESERVE) 자리의 ResponsiveBody에 shrinkHeight: true, ChatInputArea.statusLabel null 허용, assistant_test.dart 단언 둘"
  test_notes:
    - "M1은 시험 먼저(red/m1_core_red.txt). M2~M5는 red/m*_app_red.txt에 실패 수를 적었고, 앞 마일스톤 코드로 이미 통과한 시험은 §E.2 'RED 증거'에 적음. 웹 검토 수정은 red/web-review-approval-slot.txt(간격 140.55, 기대 < 1)와 red/web-review-status-chip.txt(기다림에서 칩 1개)"
owner_decisions:
  - "OD-3 2026-11-29, OD-1 (C) 말로도 확정·OD-8 (B) 금액 칩·OD-9 (A) 화면만 가림·OD-10 (B) 밑줄 구분 기호, 나머지 권장 기본값(2026-11-30 소유자, spec HISTORY 0.1.1)"
  - "plan-audit: review-1 FAIL 0.84 -> 0.1.2, review-2 FAIL 0.87 -> 0.1.3, review-3 PASS-with-debt 0.90 -> 0.1.4"
  - "웹 검토(2026-11-30): 기다리는 상태의 상태 칩을 숨김(소유자 요청, 421ef79)"
  - "웹 검토(2026-11-30): 예약·사람 대상 부탁이 바로 걸리는 동작은 지금 그대로 두고, 이 SPEC 바로 뒤 새 SPEC으로 예약 통화와 사람 대상(기기 연락처, 없으면 번호를 물음)을 다룸. 서버 변경 허용"
  - "웹 검토(2026-11-30): 참고 이미지에 따른 대화 화면 시각 재설계를 다음 SPEC으로 요청(넘김만)"
  - "서버 다루기: run·sync는 server/.env를 읽지 않음. sync는 서버를 띄우거나 멈추지 않음. 소유자 웹 검토의 연습 서버는 오케스트레이터가 다룸"
owner_screen_review:   # 2026-11-30, 소유자가 웹 빌드와 연습 서버로 봄, 브라우저 1456x839
  - note: "대화 속 확인 카드에서 통화가 시작됨. 통화 글이 [통화 끊기]와 함께 대화 안에 보임. 승인 카드가 '지금 할 일' 자리에 옴"
    decision: "동작 확인(REQ-001, REQ-008, AC-001, AC-008)"
  - note: "글로 보낸 '승인'으로 승인됨. 요약 '승인 요청에 답했어요(승인)'과 되읽기 줄이 남음. 통화가 끝나면 '통화 글 보기 (14줄)'로 접힘. 기기 저장에는 요약 approvalApproved만 있고 질문·통화 글이 없음"
    decision: "동작 확인(REQ-005, REQ-008, REQ-014, AC-005, AC-008, AC-014)"
  - note: "입력줄 위 '기다리고 있어요' 칩이 기다리는 상태에도 보임"
    decision: "소유자 요청으로 숨김. 듣는 중·처리 중·글로 보낸 부탁을 보내는 중에만 칩(assistant_screen.dart _chipLabel, chat_thread.dart ChatInputArea.statusLabel null 허용). 상태 알림은 그대로. 421ef79"
  - note: "승인 카드가 대화 영역 위쪽에 그려져 진행 상태 카드를 덮고 입력줄과 사이가 크게 빔(오케스트레이터 발견)"
    decision: "'지금 할 일' 자리의 ResponsiveBody에 shrinkHeight: true(chat_thread.dart). 브라우저에서 다시 확인: 카운트다운 카드와 승인 카드가 입력줄 바로 위에 붙음. 421ef79"
  - note: "'내일 오전 10시에 단무지에게 모닝콜해줘'가 바로 걸림: 장소 검색 '단무지' -> 사용자가 연습 장소를 고름 -> 자동 진행 5초 카운트다운"
    decision: "이 SPEC 범위 밖. 지금 동작 유지(알려진 한계). 이 SPEC 바로 뒤 새 SPEC: 예약 통화와 사람 대상(기기 연락처, 없으면 번호를 물음), 서버 변경 허용"
  - note: "참고 이미지에 따른 대화 화면 시각 재설계 요청"
    decision: "다음 SPEC으로 넘김(이 SPEC에서는 기록만)"
known_limits:
  - "브라우저에서 한글 입력기 상태로 Enter를 누르면 '승인'이 보내지지 않음(보내기 단추는 됨). 원인 미확인(입력기 조합 상태와 Enter 처리로 짐작만 함)"
  - "동작 단추가 있는 띠(SnackBar)는 현재 Flutter에서 저절로 닫히지 않음(§E.2 다른 점 10, 남은 위험 첫 줄)"
  - "말 승인 오인식으로 결제가 승인될 수 있음(OD-1 (C), acceptance 잔여 위험)"
  - "카드 번호는 화면에서만 가림. 접수 문장과 통화 목표는 원문으로 서버·통화 AI에 감(OD-9 (A))"
  - "옛 앱으로 내리면 새 요약 틀 넷(approvalApproved·approvalRejected·approvalExpired·hungUp)을 읽지 못해 버림"
  - "예약·사람 대상 부탁('내일 오전 10시에 단무지에게 모닝콜해줘')은 예약 없이 장소 검색과 자동 진행으로 바로 걸림(다음 SPEC)"
  - "밝은 승인 카드가 어두운 대화 위에 놓임(통화 중 화면과 같은 선택)"
debt_carried:
  - "실기기(iOS·Android)의 단호한 알림, 화면 낭독기 동작 미확인(위젯 시험과 웹 검토만)"
  - "AC-014의 '다시 켠 뒤'는 저장소 값으로 단언(앱을 실제로 다시 띄우는 시험 없음)"
  - "421ef79 뒤 커버리지는 다시 재지 않음"
handoff:
  - "다음 SPEC(이 SPEC 바로 뒤, 소유자 결정 2026-11-30): 예약 통화와 사람 대상(기기 연락처, 없으면 번호를 물음), 서버 변경 허용"
  - "다음 SPEC: 참고 이미지에 따른 대화 화면 시각 재설계"
  - "한글 입력기 Enter 보내기 원인 조사"
owner_checks_pending: ["실기기에서 승인 카드의 단호한 알림과 화면 낭독기 동작", "[거절]·말 거절·금액 칩·[통화 끊기]를 웹이나 실기기에서 직접 눌러 보기(이번 웹 검토 기록에 없음)", "알림 띠 [답하기]와 업무 탭 승인 행이 대화로 가는 이동을 화면으로 보기"]
docs_updated: [".moai/project/structure.md", ".moai/project/tech.md", ".moai/project/codemaps/{modules,dependencies,data-flow,entry-points}.md", ".moai/specs/EPIC-KOLBI-APP/overview.md", "docs/product/11_ARCHITECTURE.md", "docs/product/12_IMPLEMENTATION_PLAN.md", "README.md"]
sync_audit_1_followup:   # sync 감사 1차 후속(2026-11-30)
  findings_fixed:
    - "S1: 승인·거절(말 승인 포함)을 보내는 중에 비서를 닫거나 [자세히 보기]로 떠나면, 응답은 서버에 갔는데 비서 화면의 ref를 써서 StateError가 나고 요약·되읽기 줄이 사라졌음. 카드를 그릴 때 대화 제어기를 잡아 _onApprovalDecided에 넘김([통화 끊기]와 같은 방식). 알림만 mounted일 때"
    - "N1: 보내는 중에 명령이 아닌 문장을 보내면 '조건 칸이 가득 찼어요' 대신 '이미 답을 보내고 있어요'라고 하고 문장을 입력칸에 되돌림"
    - "S2: codemaps/modules.md의 chat_call_transcript.dart 설명 끝 옛 조각('통화 글·승인은 없음')을 지움"
    - "N5: acceptance.md sync 주석에 한 줄(공통 문단의 resumed는 처음 값·resumed·inactive로 읽음). 기준 본문은 바꾸지 않음"
  tests_added: ["audit S1: closing the assistant while [승인] is sent keeps one summary, no error", "audit S1: closing the assistant while a spoken \"승인\" is sent keeps the summary and its echo", "audit S1: [자세히 보기] while [거절] is sent keeps one summary, no error", "audit N1: a sentence while sending says \"already sending\""]   # app/test/chat_approval_test.dart
  red: ".moai/state/verify/SPEC-CHAT-002/red/audit1-s1.txt (고치기 전 코드: 넷 모두 실패, S1 셋은 Bad state: Using \"ref\" when a widget is about to or has been unmounted is unsafe.)"
  green: ".moai/state/verify/SPEC-CHAT-002/audit1-fix/ — app flutter test +357 All tests passed!, flutter analyze 1 issue(기존 info fakes.dart:54:5만), kolbi_core dart test +286 All tests passed!"
  commit: 6c1ba05   # 코드와 시험. 문서는 이 기록을 담은 다음 커밋
  left_as_notes: ["N2 inactive를 앞에 있음으로 봄(설계 선택)", "N3 거절·조건 덧붙임이 손잡이의 승인 ID를 머리와 대조하지 않음(추론, 재현 안 함)", "N4 조건을 ' / '로 이은 뒤 가림(화면만 더 가리는 쪽)", "N6 대화 메뉴 시트 위에서는 띠 생략·[답하기]가 시트를 닫지 않음", "N7 spokenEchoes가 요약이 지워져도 메모리에 남음"]
```

## §F Phase 4 Mode Selection

- 입력: Tier L, 파일 27개, 도메인 셋(`kolbi_core` 순수 함수, 앱 기능 넷), Dart 코드 중심, 파일 사이 의존이 큼(셸 provider ↔ 비서 화면 ↔ 통화 카드), 병렬 이득 낮음(코드 작업).
- 평가: `direct` 아님(여러 파일의 의미 있는 변경), `fanout` 아님(연구가 아닌 코드 작업), `sweep` 아님(한 가지 기계적 변환이 아님), `serial` 선택.
- Decision: serial (Tier L, coding-heavy, single manager-develop)
- 까닭: 마일스톤이 앞 마일스톤의 provider와 손잡이에 기대고, 같은 파일(`assistant_screen.dart`, `approval_listener.dart`, `chat_approval_test.dart`)을 여러 마일스톤이 고치므로 하나씩 순서대로 진행했다.
