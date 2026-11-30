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
