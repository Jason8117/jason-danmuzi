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

## §E.3 Run-phase Audit-Ready Signal

_<run-phase 대기>_

## §E.4 Sync-phase Audit-Ready Signal

_<sync-phase 대기>_
