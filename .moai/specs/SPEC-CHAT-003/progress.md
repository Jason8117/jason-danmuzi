# SPEC-CHAT-003 진행 기록

## §E.1 Plan-phase Audit-Ready Signal

```yaml
plan_status: audit-ready
plan_audit: not-run   # plan-auditor 전
spec_version: "0.1.0"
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
  kolbi_core_changed: 3
  server_new: 2           # 소스 1 + 시험 1
  server_changed: 6       # 시험 두 파일 포함
  app_new: 10             # 소스 6 + 시험 4
  app_changed: 17         # 예상, plan §B.6 (home_screen.dart 지움 포함)
  app_tests_changed: 14   # 예상, plan §B.7
scope_split: 한 SPEC 권장(OD-10 (A)). 나누면 M3·M4 / M5·M6+M2 사이
server_change: additive (요약 결과 nextActions, features next_actions)
new_dependency: none
open_decisions: 10   # OD-1~OD-10 모두 권장값 (A), 소유자 결정 대기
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
